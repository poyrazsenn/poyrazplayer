import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'api.dart';
import 'l10n.dart';
import 'nav.dart';
import 'notifications.dart';
import 'version.dart';

/// Uygulamanın tek Navigator'ı: bildirime dokunulunca içerik buradan açılır.
final navKey = GlobalKey<NavigatorState>();

/// Poyraz Push geçidi (derlemede verilir: --dart-define=PUSH_GW=https://…)
const kPushGateway = String.fromEnvironment('PUSH_GW');

/// Kilit ekranı bildirimleri (APNs).
///
/// Apple jetonu yalnızca Poyraz Push geçidine gider; geçit karşılığında bu cihaza özel bir
/// "kimlik.anahtar" verir. Uygulama bunu kullanıcının Jellyfin hesabına yazar
/// (DisplayPreferences → CustomPrefs `g_<cihaz>`). Sunucudaki Poyraz Tema eklentisi yeni film/bölüm
/// eklenince bu anahtarla geçide yollar, geçit Apple'a iletir. Jeton Jellyfin'e hiç yazılmaz.
/// Sadece App Store / TestFlight sürümünde çalışır; SideStore imzası anlık bildirime izin vermez.
class Push {
  Push._();
  static final I = Push._();

  static const _ch = MethodChannel('poyraz_push');
  bool get supported => kStore && kPushGateway.startsWith('https://');

  /// Bu cihazda açık mı (varsayılan açık; ilk açılışta iOS izni sorulur)
  bool get enabled => Api.I.prefs.getBool('push') ?? true;
  final status = ValueNotifier<String>('unknown'); // granted | denied | unknown | off
  bool _started = false;

  String get _dev => Api.I.deviceId.length > 12 ? Api.I.deviceId.substring(0, 12) : Api.I.deviceId;
  String get _key => 'g_$_dev';
  String get _legacyKey => 't_$_dev'; // eski sürüm: ham jeton (artık yazılmıyor, görülürse silinir)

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
      await _forget();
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

  /// Geçitteki kaydı sil (bildirimler kapatıldı): bu cihazın anahtarı artık hiçbir sunucuda işe yaramaz.
  Future<void> _forget() async {
    final c = Api.I.prefs.getString('pgw_c');
    await Api.I.prefs.remove('pgw_c');
    await Api.I.prefs.remove('pgw_t');
    if (c == null) return;
    try {
      await http.delete(Uri.parse('$kPushGateway/v1/devices'), headers: {'Authorization': 'Bearer $c'}).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  /// Bu jeton için geçitten alınmış "kimlik.anahtar"; jeton değiştiyse yeniden kaydolur.
  Future<String?> _cred(String token) async {
    final p = Api.I.prefs;
    final c = p.getString('pgw_c');
    if (c != null && p.getString('pgw_t') == token) return c;
    try {
      final r = await http
          .post(Uri.parse('$kPushGateway/v1/devices'),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode({'token': token}))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final m = jsonDecode(r.body) as Map<String, dynamic>;
      final cred = '${m['id']}.${m['key']}';
      await p.setString('pgw_c', cred);
      await p.setString('pgw_t', token);
      return cred;
    } catch (_) {
      return null;
    }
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
    final cred = await _cred(token);
    if (cred == null) return; // geçide ulaşılamadı: bir sonraki açılışta yeniden denenir
    // kimlik.anahtar|gün|dil — dil: bildirimler bu cihaza hangi dilde gelsin (Poyraz Tema okur)
    final v = '$cred|${DateTime.now().millisecondsSinceEpoch ~/ 86400000}|${L.lang}';
    await Api.I.setCustomPref(_key, v);
    await Api.I.setCustomPref(_legacyKey, null);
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
