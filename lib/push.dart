import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'l10n.dart';
import 'nav.dart';
import 'notifications.dart';
import 'version.dart';

/// Uygulamanın tek Navigator'ı: bildirime dokunulunca içerik buradan açılır.
final navKey = GlobalKey<NavigatorState>();

/// Kilit ekranı bildirimleri (APNs).
///
/// Uygulama cihaz jetonunu kullanıcının Jellyfin hesabına (DisplayPreferences → CustomPrefs `t_<cihaz>`) yazar.
/// Sunucudaki Poyraz Push servisi yeni film/bölüm eklenince bu jetonlara Apple üzerinden bildirim yollar.
/// Sadece App Store / TestFlight sürümünde çalışır; SideStore imzası anlık bildirime izin vermez.
class Push {
  Push._();
  static final I = Push._();

  static const _ch = MethodChannel('poyraz_push');
  bool get supported => kStore;

  /// Bu cihazda açık mı (varsayılan açık; ilk açılışta iOS izni sorulur)
  bool get enabled => Api.I.prefs.getBool('push') ?? true;
  final status = ValueNotifier<String>('unknown'); // granted | denied | unknown | off
  bool _started = false;

  String get _key => 't_${Api.I.deviceId.length > 12 ? Api.I.deviceId.substring(0, 12) : Api.I.deviceId}';

  /// Girişten sonra bir kez çağrılır.
  Future<void> start() async {
    if (!supported || _started) return;
    _started = true;
    _ch.setMethodCallHandler((c) async {
      switch (c.method) {
        case 'open':
          _open(c.arguments);
        case 'received':
          Notes.I.refresh(force: true);
        case 'token':
          if (enabled) await _save('${c.arguments}');
      }
      return null;
    });
    try {
      final launch = await _ch.invokeMethod('listen');
      if (launch != null) {
        // açılış animasyonu ve ana ekran otursun
        Future.delayed(const Duration(milliseconds: 2800), () => _open(launch));
      }
    } catch (_) {}
    if (enabled) {
      await register();
    } else {
      status.value = 'off';
    }
  }

  /// İzin ister ve jetonu hesaba yazar. İzin verilmezse false.
  Future<bool> register() async {
    if (!supported) return false;
    try {
      final t = await _ch.invokeMethod<String>('register');
      if (t == null || t.isEmpty) {
        status.value = await _ch.invokeMethod<String>('status') ?? 'denied';
        return false;
      }
      status.value = 'granted';
      await _save(t);
      return true;
    } catch (_) {
      status.value = 'unknown';
      return false;
    }
  }

  Future<void> setEnabled(bool v) async {
    await Api.I.prefs.setBool('push', v);
    if (v) {
      await register();
    } else {
      status.value = 'off';
      await remove();
      try {
        await _ch.invokeMethod('unregister');
      } catch (_) {}
    }
  }

  /// Çıkış yapmadan önce: bu cihaza artık bu hesabın bildirimi gelmesin.
  Future<void> remove() async {
    if (!supported || Api.I.token.isEmpty) return;
    await Api.I.setCustomPref(_key, null);
  }

  String? _token;

  /// Dil değişti: jetonu yeni dille yeniden yaz
  void relang() {
    final tk = _token;
    if (supported && enabled && tk != null) _save(tk);
  }

  Future<void> _save(String token) async {
    if (Api.I.token.isEmpty) return;
    _token = token;
    // jeton|gün|dil — dil: bildirimler bu cihaza hangi dilde gelsin (Poyraz Push okur)
    final v = '$token|${DateTime.now().millisecondsSinceEpoch ~/ 86400000}|${L.lang}';
    await Api.I.setCustomPref(_key, v);
    // girişteki ayar eşitlemesiyle çakışıp silindiyse birkaç saniye sonra yeniden yaz
    Future.delayed(const Duration(seconds: 8), () => Api.I.setCustomPref(_key, v));
  }

  void _open(dynamic a) {
    final m = a is Map ? Map<String, dynamic>.from(a) : const <String, dynamic>{};
    final id = '${m['item'] ?? ''}';
    final c = navKey.currentContext;
    if (c == null) return;
    if (id.isEmpty) {
      // toplu bildirim (birden çok film) → bildirim merkezi
      navKey.currentState?.push(CupertinoPageRoute(builder: (_) => const NotificationsScreen()));
      return;
    }
    final type = '${m['type'] ?? 'Movie'}';
    final season = m['season'] is num ? m['season'] as num : num.tryParse('${m['season'] ?? ''}');
    openItem(c, {
      'Id': id,
      'Type': type,
      if (season != null) ...{'Type': 'Season', 'SeriesId': id, 'IndexNumber': season},
    });
  }
}
