// Açılış filmini gerçek iOS oynatıcısıyla dener (simülatör, .github/workflows/acilis_sim.yml).
// Film, ses ve örnek ana ekran "film-deneme" dalından assets/acilis/_* olarak kopyalanır; kayıt "film-sonuc" dalına yazılır.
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
  for (final n in ['film.mp4', 'ses.m4a']) {
    final b = await rootBundle.load('assets/acilis/_$n');
    File('${d.path}/$n').writeAsBytesSync(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
  }
  await Api.I.prefs.setString('acilisFilm',
      jsonEncode({'id': 'x', 'lang': L.lang, 'year': 2028, 'ms': 5200, 'hit': 1.5, 'dive': 4.4, 'video': 'film.mp4', 'sound': 'ses.m4a'}));
  await SplashFilms.I.init();
  final f = SplashFilms.I.ready.value;
  debugPrint('SIM film: ${f?.video} ses: ${f?.sound}');
  // kare süreleri: takılma var mı
  var n = 0, slow = 0;
  SchedulerBinding.instance.addTimingsCallback((l) {
    for (final t in l) {
      n++;
      if (t.totalSpan.inMilliseconds > 34) slow++;
    }
  });
  final w = Stopwatch();
  runApp(CupertinoApp(
    debugShowCheckedModeBanner: false,
    home: Builder(
      builder: (context) => Stack(fit: StackFit.expand, children: [
        Image.asset('assets/acilis/_ev.jpg', fit: BoxFit.cover),
        if (f != null) _Play(film: f, watch: w, onDone: (key) => debugPrint('SIM bitti: ${w.elapsedMilliseconds} ms, oynayan: $key, kare $n, yavaş $slow')),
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
