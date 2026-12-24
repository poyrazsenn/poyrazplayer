// Açılış filmini gerçek iOS oynatıcısıyla dener (simülatör, .github/workflows/acilis_sim.yml).
// Film, ses ve örnek ana ekran "film-2028" dalından assets/acilis/_* olarak kopyalanır; kayıt "film-sonuc" dalına yazılır.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/splash.dart';
import 'package:jellyplus/splash_film.dart';
import 'package:jellyplus/supporter.dart';
import 'package:path_provider/path_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Api.I.init();
  await L.init(Api.I.prefs);
  await Supporter.I.init();
  final d = Directory('${(await getApplicationSupportDirectory()).path}/acilis')..createSync(recursive: true);
  for (final n in ['film.mp4', 'ses.m4a', 'film.json']) {
    final b = await rootBundle.load('assets/acilis/_$n');
    File('${d.path}/deneme-$n').writeAsBytesSync(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
  }
  await Api.I.prefs.setString('acilisFilm', jsonEncode({'id': 'deneme', 'lang': L.lang}));
  await SplashFilms.I.init();
  final f = SplashFilms.I.ready.value;
  debugPrint('SIM film: ${f?.video} ses: ${f?.sound}');
  // kare süreleri: takılma var mı, dalışta kaç kare çiziliyor
  final w = Stopwatch(), all = <(int, FrameTiming)>[];
  SchedulerBinding.instance.addTimingsCallback((l) => all.addAll([for (final t in l) (w.elapsedMilliseconds, t)]));
  String ozet(int from, int to) {
    final l = [for (final (at, t) in all) if (at >= from && at < to) t];
    int p(Iterable<int> x, double q) {
      final s = x.toList()..sort();
      return s.isEmpty ? -1 : s[((s.length - 1) * q).round()];
    }

    return '${l.length} kare, çizim ms p50 ${p(l.map((t) => t.rasterDuration.inMilliseconds), .5)} p90 ${p(l.map((t) => t.rasterDuration.inMilliseconds), .9)}, '
        'hazırlık p90 ${p(l.map((t) => t.buildDuration.inMilliseconds), .9)}';
  }

  runApp(CupertinoApp(
    debugShowCheckedModeBanner: false,
    home: Builder(
      builder: (context) => Stack(fit: StackFit.expand, children: [
        Image.asset('assets/acilis/_ev.jpg', fit: BoxFit.cover),
        if (f != null) _Play(film: f, watch: w, onDone: (key) {
            final e = w.elapsedMilliseconds;
            Future<void>.delayed(const Duration(milliseconds: 1500), () {
              debugPrint('SIM bitti: $e ms, oynayan: $key');
              debugPrint('SIM önce (2 sn): ${ozet(e - 3600, e - 1600)}');
              debugPrint('SIM dalış (1,1 sn): ${ozet(e - 1100, e + 60)}');
              all.clear();
            });
          }),
      ]),
    ),
  ));
}

class _Play extends StatefulWidget {
  final SplashFilm film;
  final Stopwatch watch;
  final ValueChanged<String> onDone;
  const _Play({required this.film, required this.watch, required this.onDone});
  @override
  State<_Play> createState() => _PlayState();
}

class _PlayState extends State<_Play> {
  bool on = false;
  final key = GlobalKey();

  @override
  void initState() {
    super.initState();
    // kayıt başlasın diye biraz bekle; iki kez oynat
    Future<void>.delayed(const Duration(seconds: 4), _go);
  }

  void _go() {
    if (!mounted) return;
    widget.watch
      ..reset()
      ..start();
    setState(() => on = true);
  }

  var turn = 0;
  void _done() {
    final st = key.currentState as dynamic;
    widget.onDone('${st.style.key} film:${st.film != null}');
    setState(() => on = false);
    if (++turn < 2) Future<void>.delayed(const Duration(seconds: 3), _go);
  }

  @override
  Widget build(BuildContext context) => on ? SplashView(key: key, style: SplashStyle.ofFilm(widget.film), onDone: _done) : const SizedBox.shrink();
}
