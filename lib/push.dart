import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import 'announce.dart';
import 'api.dart';
import 'l10n.dart';
import 'nav.dart';
import 'notifications.dart';
import 'splash.dart';
import 'update.dart';
import 'version.dart';

/// Uygulamanın tek Navigator'ı: bildirime dokunulunca içerik buradan açılır.
final navKey = GlobalKey<NavigatorState>();

/// Poyraz Push geçidi. Asıl adres uzaktan ayardan (config.json → pushGateway) gelir, böylece adres
/// değişirse uygulama güncellemesi gerekmez; derlemedeki değer (--dart-define=PUSH_GW) yalnızca yedektir.
const kPushGateway = String.fromEnvironment('PUSH_GW');

String get pushGateway {
  final r = '${RemoteConfig.I.data['pushGateway'] ?? ''}'.trim();
  var g = r.startsWith('https://') ? r : kPushGateway;
  while (g.endsWith('/')) {
    g = g.substring(0, g.length - 1);
  }
  return g.startsWith('https://') ? g : '';
}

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
  bool get supported => kStore;

  /// Bu cihazda açık mı (varsayılan açık; ilk açılışta iOS izni sorulur)
  bool get enabled => Api.I.prefs.getBool('push') ?? true;
  final status = ValueNotifier<String>('unknown'); // granted | denied | unknown | off
  bool _started = false;
  String _who = ''; // bildirim kaydının yazıldığı hesap (sunucu|kullanıcı)

  String get _dev => Api.I.deviceId.length > 12 ? Api.I.deviceId.substring(0, 12) : Api.I.deviceId;
  String get _key => 'g_$_dev';
  String get _legacyKey => 't_$_dev'; // eski sürüm: ham jeton (artık yazılmıyor, görülürse silinir)

  /// Girişten sonra bir kez çağrılır.
  Future<void> start() async {
    if (!supported) return;
    final who = '${Api.I.url}|${Api.I.uid}';
    if (_started) {
      // uygulama kapanmadan başka hesaba geçildi: bu cihazı yeni hesaba da yaz
      if (who != _who) {
        _who = who;
        if (enabled) await register();
      }
      return;
    }
    _started = true;
    _who = who;
    if (RemoteConfig.I.data.isEmpty) await RemoteConfig.I.fetch();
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
        Splash.done.then((_) => _open(launch));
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
    await Api.I.prefs.remove('push_who');
  }

  /// Bu telefondan kaldırılan profil: bildirimleri artık buraya gelmesin
  Future<void> removeFrom(Account a) async {
    if (!supported || a.token.isEmpty) return;
    await Api.I.setCustomPref(_key, null, on: a);
  }

  /// Bu cihazın kaydı tek hesapta dursun. "Profil ekle" ile girilince ya da uygulama geçiş sırasında kapanınca
  /// önceki hesapta kalabiliyordu; o zaman iki hesabın bildirimi birden geliyordu.
  Future<void> _onlyHere() async {
    final p = Api.I.prefs, now = '${Api.I.url}|${Api.I.uid}', old = p.getString('push_who');
    if (old == now) return;
    if (old != null) {
      final a = Api.I.accounts.where((x) => '${x.url}|${x.uid}' == old).firstOrNull;
      if (a != null) await removeFrom(a);
    }
    await p.setString('push_who', now);
  }

  /// Geçitteki kaydı sil (bildirimler kapatıldı): bu cihazın anahtarı artık hiçbir sunucuda işe yaramaz.
  Future<void> _forget() async {
    final c = Api.I.prefs.getString('pgw_c');
    final g = Api.I.prefs.getString('pgw_g') ?? pushGateway;
    await Api.I.prefs.remove('pgw_c');
    await Api.I.prefs.remove('pgw_t');
    await Api.I.prefs.remove('pgw_g');
    if (c == null || g.isEmpty) return;
    try {
      await http.delete(Uri.parse('$g/v1/devices'), headers: {'Authorization': 'Bearer $c'}).timeout(const Duration(seconds: 10));
    } catch (_) {}
  }

  /// Bu jeton için geçitten alınmış "kimlik.anahtar"; jeton değiştiyse yeniden kaydolur.
  /// Aynı anda iki yerden (açılış + Apple'ın jeton bildirimi) çağrılabilir; tek kayıt yapılsın diye paylaşılır.
  Future<String?>? _credJob;
  bool _verified = false;

  Future<String?> _cred(String token) {
    final j = _credJob;
    if (j != null) return j;
    return _credJob = _credOnce(token).whenComplete(() => _credJob = null);
  }

  Future<String?> _credOnce(String token) async {
    final p = Api.I.prefs;
    final g = pushGateway;
    if (g.isEmpty) return null;
    final c = p.getString('pgw_c');
    // jeton ya da geçit değiştiyse yeniden kaydol
    if (c != null && p.getString('pgw_t') == token && p.getString('pgw_g') == g) {
      if (_verified) return c;
      // açılışta bir kez: anahtar geçitte hâlâ geçerli mi (silindiyse ya da başka kayıtla değiştiyse yenile)
      try {
        final r = await http
            .get(Uri.parse('$g/v1/devices'), headers: {'Authorization': 'Bearer $c'}).timeout(const Duration(seconds: 10));
        if (r.statusCode != 401) {
          _verified = true;
          return c;
        }
      } catch (_) {
        return c; // geçide ulaşılamadı: eldekini kullan
      }
    }
    try {
      final r = await http
          .post(Uri.parse('$g/v1/devices'),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode({'token': token}))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode != 200) return null;
      final m = jsonDecode(r.body) as Map<String, dynamic>;
      final cred = '${m['id']}.${m['key']}';
      await p.setString('pgw_c', cred);
      await p.setString('pgw_t', token);
      await p.setString('pgw_g', g);
      _verified = true;
      await _dropPrevious(cred, g);
      return cred;
    } catch (_) {
      return null;
    }
  }

  /// Yeni kayıt alındı: bu telefonun önceki kaydını (uygulama silinip yeniden kurulduysa yerel ayarlarda
  /// yoktur, anahtarlıkta durur) geçitten ve Jellyfin'deki cihaz listesinden sil; yenisini anahtarlığa yaz.
  /// Biçim: kimlik.anahtar \t geçit \t sunucu \t kullanıcı \t cihaz anahtarı
  Future<void> _dropPrevious(String cred, String g) async {
    try {
      final old = await _ch.invokeMethod<String>('kcGet');
      final o = (old ?? '').split('\t');
      if (o.length == 5 && o[0] != cred) {
        try {
          await http.delete(Uri.parse('${o[1]}/v1/devices'), headers: {'Authorization': 'Bearer ${o[0]}'}).timeout(const Duration(seconds: 10));
        } catch (_) {}
        if (o[2] == Api.I.url && o[3] == Api.I.uid && o[4] != _key) {
          await Api.I.setCustomPref(o[4], null);
        }
      }
      await _ch.invokeMethod('kcSet', [cred, g, Api.I.url, Api.I.uid, _key].join('\t'));
    } catch (_) {}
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
    // son alan: saat dilimi (dakika) — yaklaşan bölüm bildiriminde saat telefonun saatine göre yazılsın
    final v = '$cred|${DateTime.now().millisecondsSinceEpoch ~/ 86400000}|${L.lang}|${DateTime.now().timeZoneOffset.inMinutes}';
    final a = Api.I.me;
    await Api.I.setCustomPref(_key, v, on: a);
    await Api.I.setCustomPref(_legacyKey, null, on: a);
    await _onlyHere();
    // başka bir cihaz aynı anda yazıp sildiyse birkaç saniye sonra yeniden yaz (bu arada profil değiştiyse değil)
    Future.delayed(const Duration(seconds: 8), () {
      if (enabled && Api.I.uid == a.uid && Api.I.url == a.url && Api.I.token.isNotEmpty) Api.I.setCustomPref(_key, v, on: a);
    });
  }

  void _open(dynamic a) {
    final m = a is Map ? Map<String, dynamic>.from(a) : const <String, dynamic>{};
    final id = '${m['item'] ?? ''}';
    final c = navKey.currentContext;
    if (c == null) return;
    // duyuru: sunucuda henüz olmayan yapım → tanıtım sayfası
    final tmdb = m['tmdb'] is num ? (m['tmdb'] as num).toInt() : int.tryParse('${m['tmdb'] ?? ''}');
    if (id.isEmpty && tmdb != null && tmdb > 0) {
      Announce.openTmdb(c, tmdb, '${m['mt'] ?? 'movie'}');
      return;
    }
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
