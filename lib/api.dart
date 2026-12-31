import 'home_widget.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tv.dart';
import 'version.dart';
import 'l10n.dart';

typedef J = Map<String, dynamic>;

/// Oynatıcı kapanınca ana sayfa / detay sayfası kendini yenilesin diye.
final refreshBus = ValueNotifier<int>(0);

/// Uygulamaya geri dönülünce: yalnızca izleme ilerlemesi gösteren ekranlar (ana sayfa, açık detay sayfası)
/// sessizce yenilensin; başka cihazda ya da Jellyfin web'de izlenenler hemen görünsün.
final resumeBus = ValueNotifier<int>(0);

/// Hesaptaki ortak ayarlar alındı: ayarlar sayfası açılışta, bunlar gelmeden çiziliyor
final sharedBus = ValueNotifier<int>(0);

class ApiError implements Exception {
  final int code;
  ApiError(this.code);
  @override
  String toString() =>
      code == 401 ? tx('Kullanıcı adı veya şifre hatalı (401)') : tf('Sunucu hatası ({c})', {'c': code});
}

class Account {
  String url, uid, name, token;
  Account({required this.url, required this.uid, required this.name, this.token = ''});
  J toJson() => {'url': url, 'uid': uid, 'name': name, 'token': token};
  static Account fromJson(J j) => Account(
      url: '${j['url'] ?? ''}',
      uid: '${j['uid'] ?? ''}',
      name: '${j['name'] ?? ''}',
      token: '${j['token'] ?? ''}');
}

class Api {
  Api._();
  static final Api I = Api._();

  late SharedPreferences prefs;
  String url = '', uid = '', token = '', name = '', deviceId = '';
  bool admin = false;


  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    deviceId = prefs.getString('dev') ?? '';
    if (deviceId.isEmpty) {
      final r = Random.secure();
      deviceId = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
      await prefs.setString('dev', deviceId);
    }
    final c = prefs.getString('cur');
    if (c != null) {
      for (final a in accounts) {
        if ('${a.url}|${a.uid}' == c) use(a);
      }
    }
  }

  // ---------- hesaplar / profiller ----------
  List<Account> get accounts {
    try {
      final l = jsonDecode(prefs.getString('acc') ?? '[]') as List;
      return l.map((e) => Account.fromJson(J.from(e as Map))).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAccounts(List<Account> a) =>
      prefs.setString('acc', jsonEncode(a.map((e) => e.toJson()).toList()));

  void use(Account a) {
    // başka profile geçiliyor: yetki ve fotoğraf öncekinden kalmasın (sunucuya ulaşılamazsa da)
    if (a.url != url || a.uid != uid) {
      admin = false;
      if (avatarTag.isNotEmpty) {
        avatarTag = '';
        avatarBus.value++;
      }
    }
    url = a.url;
    uid = a.uid;
    name = a.name;
    token = a.token;
  }

  /// Şu anki hesabın kopyası; uzun süren bir iş sırasında profil değişse de aynı hesapla sürsün diye
  Account get me => Account(url: url, uid: uid, name: name, token: token);

  bool get loggedIn => token.isNotEmpty && uid.isNotEmpty;

  Future<void> upsertCurrent() async {
    final a = accounts;
    final i = a.indexWhere((x) => x.url == url && x.uid == uid);
    final e = Account(url: url, uid: uid, name: name, token: token);
    if (i >= 0) {
      a[i] = e;
    } else {
      a.add(e);
    }
    await saveAccounts(a);
    await prefs.setString('cur', '$url|$uid');
  }

  Future<void> removeAccount(Account x) async {
    final a = accounts..removeWhere((e) => e.url == x.url && e.uid == x.uid);
    await saveAccounts(a);
    if (x.url == url && x.uid == uid) {
      token = '';
      uid = '';
    }
  }

  // ---------- HTTP ----------
  String get _auth =>
      'MediaBrowser Client="Poyraz Player", Device="$kDeviceName", DeviceId="$deviceId", Version="$kVersion"'
      '${token.isNotEmpty ? ', Token="$token"' : ''}';

  Map<String, String> get headers =>
      {'Content-Type': 'application/json', 'Authorization': _auth, 'X-Emby-Authorization': _auth};

  static String normalize(String s) {
    s = s.trim();
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    final u = Uri.tryParse(s);
    // Sadece IP yazıldıysa Jellyfin'in varsayılan portunu ekle
    if (u != null &&
        u.scheme == 'http' &&
        !u.hasPort &&
        RegExp(r'^\d+\.\d+\.\d+\.\d+$').hasMatch(u.host)) {
      s = 'http://${u.host}:8096${u.path}';
    }
    return s;
  }

  // Tek, kalıcı bağlantı havuzu: bağlantı kurulamazsa 8 sn'de vazgeçer, boşta kalan bağlantıyı 15 sn'de kapatır.
  static http.Client _newClient() => IOClient(HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..idleTimeout = const Duration(seconds: 15));
  http.Client _c = _newClient();

  /// Uygulama arka plandan dönünce: kopmuş olabilecek eski bağlantıları bırak.
  void resetConnections() {
    final old = _c;
    _c = _newClient();
    Future.delayed(const Duration(seconds: 30), () {
      try {
        old.close();
      } catch (_) {}
    });
  }

  static bool _transient(Object e) =>
      e is TimeoutException || e is SocketException || e is HttpException || e is http.ClientException || e is HandshakeException;

  Future<dynamic> _send(String m, String p, [Object? body]) async {
    final u = Uri.parse('$url$p');
    late http.Response r;
    // GET bir kez kendiliğinden yeniden denenir (yeni bağlantıyla); POST/DELETE tekrarlanmaz.
    for (var attempt = 0;; attempt++) {
      try {
        if (m == 'GET') {
          r = await _c.get(u, headers: headers).timeout(const Duration(seconds: 15));
        } else if (m == 'POST') {
          r = await _c
              .post(u, headers: headers, body: body == null ? null : jsonEncode(body))
              .timeout(const Duration(seconds: 20));
        } else {
          r = await _c.delete(u, headers: headers).timeout(const Duration(seconds: 20));
        }
        break;
      } catch (e) {
        if (m != 'GET' || attempt >= 1 || !_transient(e)) rethrow;
        resetConnections();
      }
    }
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
    if (r.bodyBytes.isEmpty) return null;
    try {
      return jsonDecode(utf8.decode(r.bodyBytes));
    } catch (_) {
      return null;
    }
  }

  Future<dynamic> get(String p) => _send('GET', p);

  Map<String, String> _headersOf(Account a) {
    final auth = 'MediaBrowser Client="Poyraz Player", Device="$kDeviceName", DeviceId="$deviceId", Version="$kVersion", Token="${a.token}"';
    return {'Content-Type': 'application/json', 'Authorization': auth, 'X-Emby-Authorization': auth};
  }

  /// Oturumu değiştirmeden başka bir kayıtlı hesapla oku ("Kim izliyor?" ekranı: henüz profil seçilmedi)
  Future<dynamic> getAs(Account a, String p) async {
    late http.Response r;
    for (var attempt = 0;; attempt++) {
      try {
        r = await _c.get(Uri.parse('${a.url}$p'), headers: _headersOf(a)).timeout(const Duration(seconds: 12));
        break;
      } catch (e) {
        if (attempt >= 1 || !_transient(e)) rethrow;
        resetConnections();
      }
    }
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
    return jsonDecode(utf8.decode(r.bodyBytes));
  }

  Future<void> postAs(Account a, String p, [Object? body]) async {
    final r = await _c
        .post(Uri.parse('${a.url}$p'), headers: _headersOf(a), body: body == null ? null : jsonEncode(body))
        .timeout(const Duration(seconds: 12));
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
  }
  Future<dynamic> post(String p, [Object? b]) => _send('POST', p, b);
  Future<dynamic> delete(String p) => _send('DELETE', p);

  Future<String> getText(String fullUrl) async {
    final r = await _c.get(Uri.parse(fullUrl), headers: headers).timeout(const Duration(seconds: 15));
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
    return utf8.decode(r.bodyBytes, allowMalformed: true);
  }

  /// Listeyi ya da {Items:[...]} döndüren uçlar için.
  Future<List<J>> items(String p) async {
    final r = await get(p);
    final List l = r is List ? r : ((r is Map ? r['Items'] : null) as List? ?? const []);
    return l.map((e) => J.from(e as Map)).toList();
  }

  Future<J> item(String id) async => J.from(await get('/Users/$uid/Items/$id') as Map);

  // ---------- oturum ----------
  Future<void> login(String server, String user, String pw) async {
    final old = me;
    url = normalize(server);
    token = '';
    try {
      final r = await post('/Users/AuthenticateByName', {'Username': user, 'Pw': pw});
      final u = J.from(r['User'] as Map);
      use(Account(url: url, uid: '${u['Id']}', name: '${u['Name'] ?? user}', token: '${r['AccessToken']}'));
      admin = u['Policy']?['IsAdministrator'] == true;
    } catch (_) {
      // yanlış şifre ya da adres: "Profil ekle"den dönülünce eski oturum çalışmaya devam etsin
      url = old.url;
      uid = old.uid;
      name = old.name;
      token = old.token;
      rethrow;
    }
    await upsertCurrent();
  }

  /// Kodla giriş (Jellyfin "Hızlı Bağlan"): sunucudan altı haneli kod alır. Sunucuda kapalıysa hata verir.
  Future<({String code, String secret})> quickStart(String server) async {
    final base = normalize(server);
    final h = {
      'Content-Type': 'application/json',
      'Authorization': 'MediaBrowser Client="Poyraz Player", Device="$kDeviceName", DeviceId="$deviceId", Version="$kVersion"',
    };
    var r = await _c.post(Uri.parse('$base/QuickConnect/Initiate'), headers: h).timeout(const Duration(seconds: 15));
    if (r.statusCode == 405) r = await _c.get(Uri.parse('$base/QuickConnect/Initiate'), headers: h).timeout(const Duration(seconds: 15)); // eski Jellyfin
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
    final m = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
    return (code: '${m['Code']}', secret: '${m['Secret']}');
  }

  /// Kod telefondan onaylandı mı? Onaylandıysa oturumu açar ve true döner.
  Future<bool> quickCheck(String server, String secret) async {
    final base = normalize(server);
    final r = await _c.get(Uri.parse('$base/QuickConnect/Connect?secret=${Uri.encodeQueryComponent(secret)}')).timeout(const Duration(seconds: 12));
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
    if ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['Authenticated'] != true) return false;
    final old = me;
    url = base;
    token = '';
    try {
      final a = await post('/Users/AuthenticateWithQuickConnect', {'Secret': secret});
      final u = J.from(a['User'] as Map);
      use(Account(url: url, uid: '${u['Id']}', name: '${u['Name']}', token: '${a['AccessToken']}'));
      admin = u['Policy']?['IsAdministrator'] == true;
    } catch (_) {
      url = old.url;
      uid = old.uid;
      name = old.name;
      token = old.token;
      rethrow;
    }
    await upsertCurrent();
    return true;
  }

  /// Profil fotoğrafı (Jellyfin kullanıcı görseli); değişince [avatarBus] artar
  String avatarTag = '';
  final avatarBus = ValueNotifier<int>(0);
  String? avatarUrl({int w = 160}) =>
      avatarTag.isEmpty ? null : '$url/Users/$uid/Images/Primary?tag=$avatarTag&maxWidth=$w&quality=90';

  /// Fotoğrafı Jellyfin'e yükler (gövde base64, Jellyfin'in istediği gibi)
  Future<void> uploadAvatar(List<int> bytes, String mime) async {
    final r = await _c
        .post(Uri.parse('$url/Users/$uid/Images/Primary'),
            headers: {...headers, 'Content-Type': mime}, body: base64Encode(bytes))
        .timeout(const Duration(seconds: 60));
    if (r.statusCode >= 400) throw ApiError(r.statusCode);
    await loadMe();
  }

  Future<void> removeAvatar() async {
    await delete('/Users/$uid/Images/Primary');
    await loadMe();
  }

  Future<void> loadMe() async {
    final who = '$url|$uid';
    final me = await get('/Users/$uid');
    if (who != '$url|$uid') return; // bu arada başka profile geçildi
    name = '${me['Name'] ?? name}';
    final tag = '${me['PrimaryImageTag'] ?? ''}';
    if (tag != avatarTag) {
      avatarTag = tag;
      avatarBus.value++;
    }
    admin = me['Policy']?['IsAdministrator'] == true;
    await upsertCurrent();
    unawaited(pullShared());
  }

  Future<void> logout() async {
    try {
      await post('/Sessions/Logout');
    } catch (_) {}
    final a = accounts;
    for (final x in a) {
      if (x.url == url && x.uid == uid) x.token = '';
    }
    await saveAccounts(a);
    token = '';
    HomeWidgetData.I.clear();
  }

  // ---------- tercihler ----------
  String get subLang => prefs.getString('psub') ?? 'tr';
  set subLang(String v) {
    prefs.setString('psub', v);
    sharedChanged('psub');
  }
  bool get autoSkip => prefs.getBool('auto') ?? false;
  set autoSkip(bool v) {
    prefs.setBool('auto', v);
    sharedChanged('auto');
  }
  bool get themeOn => prefs.getBool('theme') ?? true;
  set themeOn(bool v) {
    prefs.setBool('theme', v);
    sharedChanged('theme');
  }
  /// Detay sayfasında fragmanı kendiliğinden oynat: on, wifi, off
  String get trailerMode => prefs.getString('trailers') ?? 'wifi';
  set trailerMode(String v) => prefs.setString('trailers', v);
  /// Fragman sesi kapalı mı (son seçim hatırlanır)
  bool get trailerMuted => prefs.getBool('trailermute') ?? false;
  set trailerMuted(bool v) => prefs.setBool('trailermute', v);
  bool get compat => prefs.getBool('compat') ?? false;
  set compat(bool v) {
    prefs.setBool('compat', v);
    sharedChanged('compat');
  }
  double get subSize => prefs.getDouble('subsize') ?? 1.0;
  set subSize(double v) {
    prefs.setDouble('subsize', v);
    _ownChanged('subsize');
  }
  /// 0 beyaz, 1 sarı
  int get subColor => prefs.getInt('subcolor') ?? 0;
  set subColor(int v) {
    prefs.setInt('subcolor', v);
    _ownChanged('subcolor');
  }
  /// 0 gölge, 1 yarı saydam kutu, 2 siyah kutu
  int get subBg => prefs.getInt('subbg') ?? 0;
  set subBg(int v) {
    prefs.setInt('subbg', v);
    _ownChanged('subbg');
  }
  /// Ses kanalları: 0 orijinal, 1 en fazla 5.1, 2 stereo
  int get audioCh => prefs.getInt('ach') ?? 0;
  set audioCh(int v) {
    prefs.setInt('ach', v);
    _ownChanged('ach');
  }

  /// TV: görüntünün ekrana gittiği yol (kTvPaths). Cihaza özeldir, hesaba yazılmaz.
  int get tvPath => (prefs.getInt('tvPath') ?? 0).clamp(0, 1);
  set tvPath(int v) => prefs.setInt('tvPath', v);

  /// 0 alt, 1 biraz yukarı, 2 yukarı, 3 siyah bant
  int get subLift => prefs.getInt('sublift') ?? 0;
  set subLift(int v) {
    prefs.setInt('sublift', v);
    _ownChanged('sublift');
  }
  bool get autoNext => prefs.getBool('autonext') ?? true;
  set autoNext(bool v) {
    prefs.setBool('autonext', v);
    sharedChanged('autonext');
  }

  // ---------- ortak ayarlar (Jellyfin hesabında saklanır) ----------
  /// Telefonda, iPad'de ve yeni kurulumda aynı gelsin diye Jellyfin'in DisplayPreferences'ına yazılır.
  static const _shared = {
    'psub': 's', 'auto': 'b', 'autonext': 'b', 'theme': 'b', 'compat': 'b',
    if (!kTv) ..._own,
    'nseen': 's', 'nhide': 's', 'pmov': 'b', 'pep': 'b', 'pup': 'b',
  };

  /// Televizyonda bunlar o TV'nindir, hesaptan okunmaz ve hesaba yazılmaz: yazıya uzaktan bakılır, ses başka yerden çıkar.
  static const _own = {'subsize': 'd', 'subcolor': 'i', 'subbg': 'i', 'sublift': 'i', 'ach': 'i'};
  void _ownChanged(String key) {
    if (!kTv) sharedChanged(key);
  }

  /// Kilit ekranı bildirimleri: hangi türler gelsin (sunucudaki Poyraz Tema eklentisi okur)
  bool get pushMovies => prefs.getBool('pmov') ?? true;
  set pushMovies(bool v) {
    prefs.setBool('pmov', v);
    sharedChanged('pmov');
  }

  bool get pushEpisodes => prefs.getBool('pep') ?? true;
  set pushEpisodes(bool v) {
    prefs.setBool('pep', v);
    sharedChanged('pep');
  }

  /// Takip edilen dizinin sıradaki bölümü 24 saat içinde yayındaysa (TVmaze)
  bool get pushUpcoming => prefs.getBool('pup') ?? true;
  set pushUpcoming(bool v) {
    prefs.setBool('pup', v);
    sharedChanged('pup');
  }

  /// Bildirimler: en son ne zaman okundu ve kaydırılıp silinenler (cihazlar arası ortak)
  DateTime? get notesSeen => DateTime.tryParse(prefs.getString('nseen') ?? '');
  set notesSeen(DateTime? v) {
    if (v == null) return;
    prefs.setString('nseen', v.toIso8601String());
    sharedChanged('nseen');
  }

  Set<String> get notesHidden {
    try {
      return ((jsonDecode(prefs.getString('nhide') ?? '[]') as List).map((e) => '$e')).toSet();
    } catch (_) {
      return {};
    }
  }

  set notesHidden(Set<String> v) {
    final l = v.toList();
    prefs.setString('nhide', jsonEncode(l.length > 300 ? l.sublist(l.length - 300) : l));
    sharedChanged('nhide');
  }
  static const _dpPath = '/DisplayPreferences/poyraz?client=poyraz';
  Timer? _pushT;

  /// Bu cihazda değişip henüz hesaba yazılamayan ayarlar. Hesaba yalnızca bunlar yazılır: hepsi yazılsaydı uzun süre açık
  /// kalmış bir cihaz, başka cihazda yapılan yeni ayarları kendi eskileriyle ezerdi. Kalıcıdır, internetsizken yapılan da gider.
  Set<String> get _dirty => (prefs.getStringList('sdirty') ?? const []).toSet();
  set _dirty(Set<String> v) => prefs.setStringList('sdirty', v.toList());

  void sharedChanged(String key) {
    if (token.isEmpty) return;
    _dirty = _dirty..add(key);
    final a = me;
    _pushT?.cancel();
    _pushT = Timer(const Duration(seconds: 2), () {
      if (a.uid == uid && a.url == url) _pushDirty(); // bu arada profil değiştiyse yanlış hesaba yazma
    });
  }

  /// Özel değerler Jellyfin'de tek parça durur: oku, değiştir, tamamını geri yaz. Açılışta birkaç yer
  /// (bildirim kaydı, cihaz listesi, ayarlar) aynı anda yazınca biri öbürünün yazdığını siliyordu;
  /// bu yüzden değişiklikler sıraya girer.
  Future<void> _dpQueue = Future.value();
  Future<bool> _editCustom(Account a, bool Function(Map<String, dynamic> cp) change) {
    final job = _dpQueue.then((_) async {
      try {
        final d = await getAs(a, '$_dpPath&userId=${a.uid}');
        final m = d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
        final cp = Map<String, dynamic>.from((m['CustomPrefs'] as Map?) ?? const {});
        if (!change(cp)) return true;
        m
          ..['CustomPrefs'] = cp
          ..['Id'] = m['Id'] ?? 'poyraz'
          ..['Client'] = 'poyraz';
        await postAs(a, '$_dpPath&userId=${a.uid}', m);
        return true;
      } catch (_) {
        return false;
      }
    });
    _dpQueue = job;
    return job;
  }

  /// Bu cihazdaki bütün ortak ayarları yazar: hesapta hiç ayar yokken
  Future<void> pushShared() => _push(_shared.keys.toSet());

  Future<void> _pushDirty() => _push(null);

  Future<void> _push(Set<String>? all) async {
    final a = me, sent = <String, String>{};
    final ok = await _editCustom(a, (cp) {
      if (a.uid != uid || a.url != url) return false; // sıradayken profil değişti: değerler artık başka hesabın
      for (final k in all ?? _dirty) {
        final v = prefs.get(k);
        if (v != null) cp['p_$k'] = sent[k] = '$v';
      }
      if (all == null && sent.isEmpty) return false;
      cp['p_at'] = '${DateTime.now().millisecondsSinceEpoch}';
      return true;
    });
    // yazılırken yeniden değişen ayar sırada kalır
    if (ok && a.uid == uid && a.url == url) _dirty = _dirty..removeWhere((k) => sent[k] == '${prefs.get(k)}');
  }

  /// Hesaptaki tek bir özel değeri yaz (null → sil). Diğer ayarlara dokunmaz.
  /// [on]: şu anki değil, kayıtlı başka bir hesap (ör. bu telefondan kaldırılan profil)
  Future<void> setCustomPref(String key, String? value, {Account? on}) => _editCustom(on ?? me, (cp) {
        if (value == null) return cp.remove(key) != null;
        if (cp[key] == value) return false;
        cp[key] = value;
        return true;
      });

  /// Girişte: hesaptaki ayarları al. Hesapta hiç yoksa bu cihazdakileri yükle.
  Future<void> pullShared() async {
    try {
      // okunmuş / silinmiş bildirimler hesaba özeldir: başka profilinki bu hesaba geçmesin
      final who = '$url|$uid', prev = prefs.getString('sharedWho');
      if (prev != who) {
        if (prev != null) {
          await prefs.remove('nseen');
          await prefs.remove('nhide');
          await prefs.remove('sdirty');
        }
        await prefs.setString('sharedWho', who);
      }
      final d = await get('$_dpPath&userId=$uid');
      final cp = (d is Map ? d['CustomPrefs'] as Map? : null) ?? const {};
      if (!cp.keys.any((k) => '$k'.startsWith('p_'))) {
        await pushShared();
        return;
      }
      if (who != '$url|$uid') return; // bu arada başka profile geçildi
      for (final e in _shared.entries) {
        if (_dirty.contains(e.key)) continue; // burada değişti, hesaba yazılmayı bekliyor
        final v = cp['p_${e.key}'];
        if (v == null) continue;
        final t = '$v';
        switch (e.value) {
          case 's':
            await prefs.setString(e.key, t);
          case 'b':
            await prefs.setBool(e.key, t == 'true');
          case 'd':
            final x = double.tryParse(t);
            if (x != null) await prefs.setDouble(e.key, x);
          case 'i':
            final x = int.tryParse(t);
            if (x != null) await prefs.setInt(e.key, x);
        }
      }
      sharedBus.value++;
      if (_dirty.isNotEmpty) await _pushDirty();
    } catch (_) {}
  }

  // ---------- görseller ----------
  String image(String id, String type, {String? tag, int w = 640}) =>
      '$url/Items/$id/Images/$type?maxWidth=$w&quality=90${tag != null ? '&tag=$tag' : ''}';
  String avatar(Account a) => '${a.url}/Users/${a.uid}/Images/Primary?maxWidth=240';
}
