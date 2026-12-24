import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'l10n.dart';

/// Bir yılın açılış filmi (önceden çizilmiş video + ses). Dosyalar telefonda.
class SplashFilm {
  final int year, ms;
  final double hit, dive;

  /// Telefondaki tam yollar; ses olmayabilir
  final String video, sound, cover;
  const SplashFilm({required this.year, required this.ms, required this.hit, required this.dive, required this.video, this.sound = '', this.cover = ''});
}

/// Yılbaşı filmleri uygulamanın içinde değil: GitHub'daki ayar dosyasında (config.json → "acilis") tanımlıdır ve
/// günü yaklaşınca Wi-Fi'de sessizce indirilir. Uygulama büyümez, her yılın filmi güncelleme beklemeden gelir.
///
/// "acilis": [{"yil": 2028, "indir": "2027-12-10", "yol": "https://…/acilis/2028/", "surum": 1, "ms": 5200,
///   "vurus": 1.5, "dalis": 4.4, "film": {"tr": "tr.mp4", "en": "en.mp4", "de": "de.mp4"}, "ses": "ses.m4a",
///   "kapak": {"tr": "tr.jpg", "en": "en.jpg", "de": "de.jpg"}}]
///
/// Film yoksa, inmediyse ya da oynatılamıyorsa uygulamanın kendi yılbaşı animasyonu yeni yılın numarasıyla oynar.
class SplashFilms {
  SplashFilms._();
  static final I = SplashFilms._();
  static const _key = 'acilisFilm';

  Directory? _dir;
  bool _busy = false;

  /// Hazır (indirilmiş) film; en yenisi tutulur
  final ready = ValueNotifier<SplashFilm?>(null);

  /// Açılışta: indirilmiş film yerinde mi
  Future<void> init({Directory? dir}) async {
    try {
      _dir = dir ?? Directory('${(await getApplicationSupportDirectory()).path}/acilis');
      final m = jsonDecode(Api.I.prefs.getString(_key) ?? '{}') as Map;
      ready.value = m['lang'] == L.lang ? _read(m) : null;
    } catch (_) {
      ready.value = null;
    }
  }

  /// O gün oynayacak film
  SplashFilm? of(int year) => ready.value?.year == year ? ready.value : null;

  SplashFilm? _read(Map m) {
    final d = _dir;
    if (d == null) return null;
    // uygulama güncellenince klasörün yolu değişir: yalnız dosya adları saklanır
    String p(String k) {
      final n = '${m[k] ?? ''}';
      if (n.isEmpty) return '';
      final f = File('${d.path}/$n');
      return f.existsSync() ? f.path : '';
    }

    final v = p('video');
    final year = m['year'], ms = m['ms'], hit = m['hit'], dive = m['dive'];
    if (v.isEmpty || year is! int || ms is! int || hit is! num || dive is! num) return null;
    if (ms < 1500 || ms > 9000 || dive * 1000 >= ms - 200 || hit < 0) return null;
    return SplashFilm(year: year, ms: ms, hit: hit.toDouble(), dive: dive.toDouble(), video: v, sound: p('sound'), cover: p('cover'));
  }

  /// Ayar dosyasında zamanı gelen yeni bir film varsa Wi-Fi'de indirir
  Future<void> sync(Map<String, dynamic> cfg, {DateTime? now, http.Client? client, Future<bool> Function()? wifi}) async {
    if (_busy || _dir == null) return;
    _busy = true;
    final own = client == null;
    final c = client ?? http.Client();
    try {
      final t = now ?? DateTime.now();
      final list = cfg['acilis'];
      if (list is! List) return;
      Map? pick;
      for (final x in list) {
        if (x is! Map || x['yil'] is! int) continue;
        final from = DateTime.tryParse('${x['indir'] ?? ''}');
        if (from == null || t.isBefore(from) || t.isAfter(DateTime(x['yil'] as int, 1, 4))) continue;
        if (pick == null || (x['yil'] as int) > (pick['yil'] as int)) pick = x;
      }
      if (pick == null) return;
      final films = pick['film'], base = '${pick['yol'] ?? ''}';
      if (films is! Map || !base.startsWith('https://')) return;
      final lang = films.containsKey(L.lang) ? L.lang : 'en';
      final file = films[lang];
      if (file is! String) return;
      final id = '${pick['yil']}-$lang-${pick['surum'] ?? 1}';
      final old = jsonDecode(Api.I.prefs.getString(_key) ?? '{}') as Map;
      if (old['id'] == id && old['lang'] == L.lang && ready.value != null) return;
      if (!await (wifi ?? _wifi)()) return;

      final d = _dir!..createSync(recursive: true), kapak = pick['kapak'];
      Future<String> get(String? name, String as, int max, bool Function(Uint8List) ok) async {
        if (name == null || name.isEmpty) return '';
        final r = await c.get(Uri.parse('$base$name')).timeout(const Duration(minutes: 3));
        if (r.statusCode != 200 || r.bodyBytes.length > max || !ok(r.bodyBytes)) throw HttpException('$name: ${r.statusCode}');
        final f = File('${d.path}/$id-$as');
        await File('${f.path}.tmp').writeAsBytes(r.bodyBytes, flush: true);
        await File('${f.path}.tmp').rename(f.path);
        return '$id-$as';
      }

      bool mp4(Uint8List b) => b.length > 1000 && b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70; // "ftyp"
      final m = {
        'id': id,
        'lang': L.lang,
        'year': pick['yil'],
        'ms': pick['ms'],
        'hit': pick['vurus'],
        'dive': pick['dalis'],
        'video': await get(file, 'film.mp4', 40 << 20, mp4),
        'sound': await get(pick['ses'] as String?, 'ses.m4a', 4 << 20, mp4),
        'cover': await get(kapak is Map ? kapak[lang] as String? : kapak as String?, 'kapak.jpg', 2 << 20, (b) => b.length > 100 && b[0] == 0xFF && b[1] == 0xD8),
      };
      final f = _read(m);
      if (f == null) return;
      await Api.I.prefs.setString(_key, jsonEncode(m));
      ready.value = f;
      // eskileri sil: yalnız son yılın filmi kalır
      for (final e in d.listSync().whereType<File>()) {
        if (!e.uri.pathSegments.last.startsWith('$id-')) e.deleteSync();
      }
    } catch (e) {
      debugPrint('açılış filmi: $e');
    } finally {
      if (own) c.close();
      _busy = false;
    }
  }

  static Future<bool> _wifi() async {
    final r = await Connectivity().checkConnectivity();
    return r.contains(ConnectivityResult.wifi) || r.contains(ConnectivityResult.ethernet);
  }
}
