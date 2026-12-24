import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'api.dart';
import 'l10n.dart';

/// Filmde P'nin üçgen açıklığı: dalışta uygulamaya açılan pencere. Şekli sabittir (üstündeki kar dahil),
/// kamera yaklaştıkça büyüyüp kayar; her karedeki ölçeği ve yeri çizimden çıkarılmıştır.
class FilmWindow {
  final List<Offset> shape;
  final Offset center;
  final double radius, t0, fps;

  /// Kare başına [ölçek, x, y]: film pikseli = (ölçek·x + x0, −ölçek·y + y0)
  final List<List<double>> path;
  FilmWindow({required this.shape, required this.center, required this.radius, required this.t0, required this.fps, required this.path});

  /// Kenar ışığının iskeleti: yuvarlatılmış köşeler tek noktada birleşir, ışık köşelerde katlanmaz
  late final List<Offset> outline = () {
    final n = shape.length;
    Offset p(int i) => shape[i % n];
    final long = [for (var i = 0; i < n; i++) if ((p(i + 1) - p(i)).distance > radius * .12) i];
    if (long.length < 3) return shape;
    return [
      for (var k = 0; k < long.length; k++)
        () {
          final i = long[k], j = long[(k + 1) % long.length];
          if ((i + 1) % n == j) return p(j);
          // araya kısa kenarlar girmiş: iki uzun kenarın kesiştiği yer
          final a = p(i), u = p(i + 1) - a, b = p(j), v = p(j + 1) - b, d = u.dx * v.dy - u.dy * v.dx;
          return d.abs() < 1e-9 ? b : a + u * (((b.dx - a.dx) * v.dy - (b.dy - a.dy) * v.dx) / d);
        }()
    ];
  }();

  List<double> at(double t) {
    final f = ((t - t0) * fps).clamp(0.0, path.length - 1.0), i = math.min(f.floor(), path.length - 2), k = f - i;
    return [for (var j = 0; j < 3; j++) path[i][j] + (path[i + 1][j] - path[i][j]) * k];
  }

  static FilmWindow? parse(dynamic m) {
    if (m is! Map) return null;
    double d(dynamic x) => (x as num).toDouble();
    final path = [for (final x in m['yol'] as List) [for (final y in x as List) d(y)]];
    final shape = [for (final x in m['sekil'] as List) Offset(d((x as List)[0]), d(x[1]))];
    if (path.length < 2 || shape.length < 3 || path.any((x) => x.length != 3)) return null;
    final c = m['orta'] as List;
    return FilmWindow(shape: shape, center: Offset(d(c[0]), d(c[1])), radius: d(m['yaricap']), t0: d(m['t0']), fps: d(m['kare']), path: path);
  }
}

/// Bir yılın açılış filmi (önceden çizilmiş video + ses). Dosyalar telefonda.
class SplashFilm {
  final int year, ms;

  /// Saniye: vuruş, açıklığın ışıkla dolması, dalış
  final double hit, light, dive;
  final Size size;
  final FilmWindow window;

  /// Telefondaki tam yollar; ses ve kapak olmayabilir
  final String video, sound, cover;
  const SplashFilm(
      {required this.year,
      required this.ms,
      required this.hit,
      required this.light,
      required this.dive,
      required this.size,
      required this.window,
      required this.video,
      this.sound = '',
      this.cover = ''});

  /// film.json (tool/acilis/2028/bilgi.py üretir)
  static SplashFilm? parse(String json, {required String video, String sound = '', String cover = ''}) {
    try {
      final m = jsonDecode(json) as Map;
      double d(String k) => (m[k] as num).toDouble();
      final w = FilmWindow.parse(m['pencere']), ms = m['ms'] as int;
      if (w == null || ms < 1500 || ms > 9000 || d('dalis') * 1000 >= ms - 300 || d('isik') > d('dalis') || d('en') <= 0 || d('boy') <= 0) return null;
      return SplashFilm(
          year: m['yil'] as int, ms: ms, hit: d('vurus'), light: d('isik'), dive: d('dalis'), size: Size(d('en'), d('boy')), window: w, video: video, sound: sound, cover: cover);
    } catch (_) {
      return null;
    }
  }
}

/// Yılbaşı filmleri uygulamanın içinde değil: GitHub'daki ayar dosyasında (config.json → "acilis") tanımlıdır ve
/// günü yaklaşınca Wi-Fi'de sessizce indirilir. Uygulama büyümez, her yılın filmi güncelleme beklemeden gelir.
///
/// "acilis": [{"yil": 2028, "indir": "2027-12-10", "yol": "https://…/acilis/2028/", "surum": 1, "diller": ["tr", "en", "de"]}]
/// Klasörde: film.json, ses.m4a, <dil>.mp4, <dil>.jpg (Ayarlar'daki kapak).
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
    final d = _dir, id = '${m['id'] ?? ''}';
    if (d == null || id.isEmpty) return null;
    // uygulama güncellenince klasörün yolu değişir: yalnız filmin adı saklanır
    String p(String n) => File('${d.path}/$id-$n').existsSync() ? '${d.path}/$id-$n' : '';
    final v = p('film.mp4'), j = p('film.json');
    return v.isEmpty || j.isEmpty ? null : SplashFilm.parse(File(j).readAsStringSync(), video: v, sound: p('ses.m4a'), cover: p('kapak.jpg'));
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
      final langs = pick['diller'], base = '${pick['yol'] ?? ''}';
      if (langs is! List || langs.isEmpty || !base.startsWith('https://')) return;
      final lang = langs.contains(L.lang) ? L.lang : langs.contains('en') ? 'en' : '${langs.first}';
      final id = '${pick['yil']}-$lang-${pick['surum'] is int ? pick['surum'] : 1}';
      final old = jsonDecode(Api.I.prefs.getString(_key) ?? '{}') as Map;
      if (old['id'] == id && old['lang'] == L.lang && ready.value != null) return;
      if (!await (wifi ?? _wifi)()) return;

      final d = _dir!..createSync(recursive: true);
      Future<void> get(String name, String as, int max, bool Function(Uint8List) ok) async {
        final r = await c.get(Uri.parse('$base$name')).timeout(const Duration(minutes: 3));
        if (r.statusCode != 200 || r.bodyBytes.length > max || !ok(r.bodyBytes)) throw HttpException('$name: ${r.statusCode}');
        final f = File('${d.path}/$id-$as');
        await File('${f.path}.tmp').writeAsBytes(r.bodyBytes, flush: true);
        await File('${f.path}.tmp').rename(f.path);
      }

      bool mp4(Uint8List b) => b.length > 1000 && b[4] == 0x66 && b[5] == 0x74 && b[6] == 0x79 && b[7] == 0x70; // "ftyp"
      await get('film.json', 'film.json', 1 << 18, (b) => SplashFilm.parse(utf8.decode(b), video: '') != null);
      await get('ses.m4a', 'ses.m4a', 4 << 20, mp4);
      await get('$lang.jpg', 'kapak.jpg', 2 << 20, (b) => b.length > 100 && b[0] == 0xFF && b[1] == 0xD8);
      await get('$lang.mp4', 'film.mp4', 40 << 20, mp4);
      final m = {'id': id, 'lang': L.lang};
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
