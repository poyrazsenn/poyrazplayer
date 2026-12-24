import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'api.dart';
import 'l10n.dart';
import 'splash_film.dart';
import 'supporter.dart';
import 'util.dart';
import 'widgets.dart';

/// Bir açılış animasyonu. Klasik dışındakiler shaders/acilis_<anahtar>.frag ile ekran kartında çizilir;
/// sesi assets/acilis/<anahtar>.mp3. Yılın filmi (film) ise önceden çizilmiş bir videodur, bkz. splash_film.dart.
class SplashStyle {
  final String key, name;
  final int ms; // süre
  final double hit; // vuruş anı (sn): titreşim
  final double dive; // üçgene dalışın başı (sn)
  final bool free;
  final SplashFilm? film;
  const SplashStyle(this.key, this.name, this.ms, this.hit, this.dive, {this.free = false, this.film});
  SplashStyle.ofFilm(SplashFilm f) : this('film', '${tx('Yılbaşı')} ${f.year}', f.ms, f.hit, f.dive, free: true, film: f);
  bool get classic => key == 'klasik';
}

/// Uygulamanın içindeki yılbaşı animasyonunun ilk oynadığı yılbaşı
const kNewYearFirst = 2027;
const kNewYearSplash = SplashStyle('yilbasi', 'Yılbaşı', 4500, .86, 3.46, free: true);

/// Seçilebilen animasyonlar. Yılbaşı ayrı: 24 Aralık – 3 Ocak arasında kendiliğinden oynar.
const kSplashes = [
  SplashStyle('parlama', 'Parlama', 2950, .66, 2.05, free: true),
  SplashStyle('klasik', 'Klasik', 2600, 1.2, 1.7, free: true),
  SplashStyle('neon', 'Neon', 3100, .66, 2.20),
  SplashStyle('altin', 'Altın', 3400, .66, 2.48),
  SplashStyle('blok', 'Blok', 2750, .66, 1.92),
];

class Splash {
  Splash._();
  static const _ch = MethodChannel('poyraz_push');
  static final _done = Completer<void>();

  /// Açılış animasyonu bitince tamamlanır (bildirim, bağlantı ve pencereler bunu bekler)
  static Future<void> get done => _done.future.timeout(const Duration(seconds: 9), onTimeout: () {});

  static bool get sound => Api.I.prefs.getBool('splashSound') ?? true;
  static set sound(bool v) => Api.I.prefs.setBool('splashSound', v);
  static bool get newYear => Api.I.prefs.getBool('splashNewYear') ?? true;
  static set newYear(bool v) => Api.I.prefs.setBool('splashNewYear', v);

  static SplashStyle get selected {
    final k = Api.I.prefs.getString('splash');
    final s = kSplashes.firstWhere((x) => x.key == k, orElse: () => kSplashes.first);
    return s.free || Supporter.I.unlocked.value ? s : kSplashes.first;
  }

  static Future<void> select(SplashStyle s) => Api.I.prefs.setString('splash', s.key);

  /// 24 Aralık – 3 Ocak
  static bool isNewYear(DateTime d) => (d.month == 12 && d.day >= 24) || (d.month == 1 && d.day <= 3);

  /// Kutlanan yıl
  static int yearOf(DateTime d) => d.month >= 7 ? d.year + 1 : d.year;

  static SplashStyle current(DateTime now) {
    if (!newYear || !isNewYear(now)) return selected;
    final f = SplashFilms.I.of(yearOf(now));
    return f == null ? kNewYearSplash : SplashStyle.ofFilm(f);
  }
}

/// Uygulamanın üstünde açılış animasyonunu oynatır. Uygulama arkada yüklenmeye devam eder;
/// sonunda oynat üçgeni bir pencereye dönüşür ve içinden uygulama görünür.
class SplashGate extends StatefulWidget {
  final Widget child;
  const SplashGate({super.key, required this.child});
  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  bool done = false;
  final dive = ValueNotifier<double>(0);
  late final style = Splash.current(DateTime.now());

  void _finish() {
    if (!Splash._done.isCompleted) Splash._done.complete();
    dive.value = 1;
    if (mounted && !done) setState(() => done = true);
  }

  @override
  void dispose() {
    dive.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          child: ValueListenableBuilder<double>(
            valueListenable: dive,
            // pencereden geçerken uygulama hafifçe yaklaşır
            builder: (_, v, child) => Transform.scale(scale: done ? 1 : .9 + .1 * Curves.easeOutCubic.transform(v), child: child),
            child: widget.child,
          ),
        ),
        if (!done) Positioned.fill(child: SplashView(style: style, dive: dive, onDone: _finish)),
      ]);
}

/// Ayarlar'dan önizleme: aynı animasyon, sonunda açık olan sayfaya döner
Future<void> previewSplash(BuildContext context, SplashStyle s, {int? year}) => Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (c, _, __) => SplashView(style: s, year: year, onDone: () => Navigator.of(c).pop()),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));

class SplashView extends StatefulWidget {
  final SplashStyle style;
  final VoidCallback onDone;

  /// Dalışın ilerlemesi (0–1)
  final ValueNotifier<double>? dive;

  /// Yılbaşı animasyonundaki yıl (boşsa kutlanan yıl)
  final int? year;
  const SplashView({super.key, required this.style, required this.onDone, this.dive, this.year});
  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> with SingleTickerProviderStateMixin {
  late SplashStyle style = widget.style;
  late final a = AnimationController(vsync: this);
  ui.FragmentShader? shader;
  ui.Image? glyphs;
  VideoPlayerController? film;
  final _filmKey = GlobalKey();
  double skipAt = 0; // dokunulduğu an (0–1)
  bool started = false, over = false, buzzed = false, skipped = false;
  Timer? guard;

  double get sec => a.value * style.ms / 1000;
  /// Filmde dokunup geçince: 0–1 (film silinir, uygulama yerine oturur)
  double get _leave => skipped && style.film != null ? ((a.value - skipAt) / math.max(1 - skipAt, .001)).clamp(0.0, 1.0) : 0;
  double get _dive => ((sec - style.dive) / (style.ms / 1000 - .11 - style.dive)).clamp(0.0, 1.0);

  @override
  void initState() {
    super.initState();
    a.addListener(() {
      if (!buzzed && !skipped && sec >= style.hit) {
        buzzed = true;
        HapticFeedback.mediumImpact();
      }
      widget.dive?.value = skipped && style.film != null ? math.max(_leave, _dive) : _dive;
    });
    // Bitişi durumdan dinle: dokunup geçince forward()'ın future'ı iptal olur ve hiç tamamlanmaz;
    // o zaman görünmez katman ekranda kalıp bütün dokunuşları yutuyordu.
    a.addStatusListener((st) {
      if (st == AnimationStatus.completed) _finish();
    });
    // ne olursa olsun takılı kalmasın
    guard = Timer(Duration(milliseconds: style.ms + 3500), _finish);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted) return;
    // "Hareketi Azalt" açıksa ışık patlaması olmayan sade animasyon
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) style = kSplashes[1];
    if (style.film != null) {
      if (await _startFilm(style.film!)) return;
      if (!mounted || over) return;
      style = kNewYearSplash; // film oynatılamadı: uygulamanın kendi yılbaşı animasyonu
    }
    var snd = false;
    if (!style.classic) {
      try {
        await _load().timeout(const Duration(milliseconds: 1800));
      } catch (_) {
        shader = null;
        style = kSplashes[1];
      }
    }
    if (!style.classic && Splash.sound) {
      try {
        snd = await Splash._ch.invokeMethod<bool>('splashPrep', 'assets/acilis/${style.key}.mp3') ?? false;
      } catch (_) {}
    }
    if (!mounted || over) return;
    if (snd) unawaited(Splash._ch.invokeMethod('splashPlay').catchError((_) {}));
    a.duration = Duration(milliseconds: style.ms);
    setState(() => started = true);
    a.forward();
  }

  /// Yılın filmi. Görüntü akmaya başlayınca ses ve geçiş saati ona göre kurulur; oynamıyorsa false.
  Future<bool> _startFilm(SplashFilm f) async {
    // film dik telefon ekranına göre çizildi (iPad ve yatay ekran: kendi animasyonumuz)
    final s = MediaQuery.sizeOf(context);
    if (s.height < s.width * 1.6) return false;
    final c = VideoPlayerController.file(File(f.video), videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true));
    var snd = false;
    try {
      await c.initialize().timeout(const Duration(milliseconds: 2000));
      await c.setVolume(0); // ses ayrı çalar: telefon sessizdeyken susar, başka uygulamanın müziğini kesmez
      if (Splash.sound && f.sound.isNotEmpty) {
        try {
          snd = await Splash._ch.invokeMethod<bool>('splashPrep', f.sound) ?? false;
        } catch (_) {}
      }
      await c.play();
      var at = Duration.zero;
      for (var i = 0; at <= Duration.zero; i++) {
        if (i > 110) throw TimeoutException('film başlamadı');
        await Future<void>.delayed(const Duration(milliseconds: 8));
        at = await c.position ?? Duration.zero;
      }
      if (!mounted || over) {
        if (snd) unawaited(Splash._ch.invokeMethod('splashStop').catchError((_) {}));
        unawaited(c.dispose());
        return true;
      }
      if (snd) unawaited(Splash._ch.invokeMethod('splashPlay').catchError((_) {}));
      film = c;
      a.duration = Duration(milliseconds: f.ms);
      a.value = at.inMilliseconds / f.ms;
      setState(() => started = true);
      unawaited(a.forward());
      return true;
    } catch (e) {
      debugPrint('açılış filmi oynatılamadı: $e');
      unawaited(c.dispose());
      return false;
    }
  }

  Widget _filmView() => LayoutBuilder(builder: (context, box) {
        final c = film!, f = style.film!, z = box.biggest, u = _leave;
        // ekranı doldur; kısa ekranda üstteki yazı kesilmesin diye alttan kırp
        const align = Alignment(0, -.35);
        final k = math.max(z.width / f.size.width, z.height / f.size.height);
        final w = FilmWindowView.of(f, skipped ? skipAt * f.ms / 1000 : sec, align.alongOffset(Offset(z.width - f.size.width * k, z.height - f.size.height * k)), k);
        Widget view = FittedBox(
          key: _filmKey,
          fit: BoxFit.cover,
          alignment: align,
          clipBehavior: Clip.hardEdge,
          child: SizedBox.fromSize(size: c.value.size, child: VideoPlayer(c)),
        );
        view = Stack(fit: StackFit.expand, children: [
          ClipPath(clipper: _OutsideWindow(w != null && w.open > 0 ? w : null), child: view),
          if (w != null) CustomPaint(painter: _WindowPainter(w)),
        ]);
        return u <= 0 ? view : Opacity(opacity: 1 - Curves.easeOut.transform(u), child: Transform.scale(scale: 1 + .14 * u, child: view));
      });

  Future<void> _load() async {
    final p = await ui.FragmentProgram.fromAsset('shaders/acilis_${style.key}.frag');
    final data = await rootBundle.load('assets/acilis/yazi.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
    final g = (await codec.getNextFrame()).image;
    codec.dispose();
    if (!mounted) {
      g.dispose();
      return;
    }
    glyphs = g;
    shader = p.fragmentShader()..setImageSampler(0, g, filterQuality: FilterQuality.low);
    // ilk kare ekran kartı programı derlenirken takılmasın: küçük bir kareyi önceden çiz
    final w = SplashPainter.frame(shader!, const Size(16, 32), .5, kAccent);
    try {
      (await w.toImage(16, 32)).dispose();
    } finally {
      w.dispose();
    }
  }

  void _finish() {
    if (over) return;
    over = true;
    guard?.cancel();
    if (mounted) widget.onDone();
  }

  /// Dokununca beklemeden geç: doğrudan üçgenin içinden
  void _skip() {
    if (over || skipped) return;
    skipped = true;
    skipAt = a.value;
    Splash._ch.invokeMethod('splashStop').catchError((_) {});
    if (!started) return _finish();
    final d = style.dive * 1000 / style.ms;
    if (style.film == null && !style.classic && a.value < d) a.value = d;
    a.animateTo(1, duration: Duration(milliseconds: a.value > .9 ? 150 : style.film != null ? 340 : 420));
  }

  @override
  void dispose() {
    guard?.cancel();
    a.dispose();
    shader?.dispose();
    film?.dispose();
    glyphs?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        builder: (context, _) {
          final t = a.value, late = _dive > .6 || _leave > .4;
          return IgnorePointer(
            // son kısımda uygulama görünmeye başlıyor: dokunuşlar artık ona gitsin
            ignoring: late,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _skip,
              child: !started
                  ? ColoredBox(color: kBg, child: const SizedBox.expand())
                  : style.classic
                      ? ColoredBox(
                          color: kBg.withOpacity(1 - _seg(t, .80, 1, Curves.easeIn)),
                          child: Center(child: CustomPaint(size: const Size.square(110), painter: _IntroPainter(t))),
                        )
                      : film != null
                      ? _filmView()
                      : Stack(fit: StackFit.expand, children: [
                          CustomPaint(painter: SplashPainter(shader!, t, kAccent, MediaQuery.devicePixelRatioOf(context))),
                          if (style.key == 'yilbasi') NewYearText(sec: sec, year: widget.year ?? Splash.yearOf(DateTime.now())),
                        ]),
            ),
          );
        },
      );
}

/// Filmdeki pencerenin bir andaki hali (ekran koordinatlarında)
class FilmWindowView {
  final List<Offset> outline;
  final Path path;
  final Offset center;

  /// radius: iç yarıçap; solid: ışığın doluluğu; open: uygulamanın görünürlüğü; edge: kenar ışığı; flash: parlama
  final double radius, solid, open, edge, flash;
  FilmWindowView(List<Offset> points, this.outline, this.center, this.radius, this.solid, this.open, this.edge, this.flash) : path = Path()..addPolygon(points, true);

  static double _s(double a, double b, double x) {
    final q = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return q * q * (3 - 2 * q);
  }

  /// Öteki açılışlardaki "pencere" ile aynı düzen: önce ışık doldurur, dalışta içinden uygulama görünür
  static FilmWindowView? of(SplashFilm f, double t, Offset origin, double k) {
    final fill = _s(f.light - .13, f.light + .03, t);
    if (fill <= 0) return null;
    final v = ((t - f.dive) / (f.ms / 1000 - .11 - f.dive)).clamp(0.0, 1.0);
    final m = f.window.at(t), open = _s(.20, .56, v);
    Offset at(Offset p) => origin + Offset(m[0] * p.dx + m[1], m[2] - m[0] * p.dy) * k;
    return FilmWindowView([for (final p in f.window.shape) at(p)], [for (final p in f.window.outline) at(p)], at(f.window.center), f.window.radius * m[0] * k,
        fill * math.pow(1 - open, .6), open, 1 - _s(.62, .98, v), math.exp(-math.max(t - f.light, 0) * 4.5));
  }
}

/// Filmi pencerenin dışında bırakır: içinden alttaki uygulama görünür
class _OutsideWindow extends CustomClipper<Path> {
  final FilmWindowView? w;
  _OutsideWindow(this.w);

  @override
  Path getClip(Size size) {
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    final v = w;
    if (v == null) return p;
    // kenarda çizgi kalmasın: bir piksel içeriden kes
    final s = 1 - 1 / math.max(v.radius, 4), d = v.center * (1 - s);
    return p..addPath(v.path, Offset.zero, matrix4: Float64List.fromList([s, 0, 0, 0, 0, s, 0, 0, 0, 0, 1, 0, d.dx, d.dy, 0, 1]));
  }

  @override
  bool shouldReclip(covariant _OutsideWindow o) => o.w != null || w != null;
}

/// Pencereyi dolduran ışık ve kenarındaki parıltı (tool/acilis/2028/son.py içindeki "pencere" ile aynı)
class _WindowPainter extends CustomPainter {
  final FilmWindowView w;
  _WindowPainter(this.w);

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;

  @override
  void paint(Canvas canvas, Size size) {
    final r = w.radius;
    if (w.solid > .003) {
      final a = math.min(1.0, w.open * 1.7);
      final c0 = _mix(_mix(const Color(0xFFFFF6DB), const Color(0xFFFFFFFF), w.flash * .6), const Color(0xFFFFAD52), a);
      final c1 = _mix(const Color(0xFFFFCC80), const Color(0xFFFF7826), a);
      canvas.drawPath(w.path, Paint()..shader = ui.Gradient.radial(w.center, r * 1.9, [c0.withOpacity(w.solid), c1.withOpacity(w.solid)]));
    }
    final e = w.open * w.edge;
    if (e < .003) return;
    // Kenar ışığı: bulanık çizgi yerine rengi dışa ve içe doğru sönen üçgen şeridi. Bulanıklık, pencere ekrandan
    // büyüdükçe ekran kartını yoruyordu; bunun yükü sabit.
    final p = w.outline, n = p.length, u = math.min(r / 130, 1.0);
    var area = 0.0;
    for (var i = 0; i < n; i++) {
      final a = p[i], b = p[(i + 1) % n];
      area += a.dx * b.dy - b.dx * a.dy;
    }
    Offset normal(Offset a, Offset b) {
      final d = b - a, l = math.max(d.distance, .001);
      return Offset(d.dy, -d.dx) / (area > 0 ? l : -l);
    }

    final out = <Offset>[];
    for (var i = 0; i < n; i++) {
      final a = normal(p[(i + n - 1) % n], p[i]), b = normal(p[i], p[(i + 1) % n]);
      final m = a + b, l = math.max(m.distance, .2), dir = m / l;
      out.add(dir / math.max(dir.dx * a.dx + dir.dy * a.dy, .42));
    }
    final pos = <Offset>[], col = <Color>[], idx = <int>[];
    for (var j = 0; j < _rings.length; j++) {
      final (d, o) = _rings[j];
      final c = const Color(0xFFFFD39A).withOpacity(o * e);
      for (var i = 0; i < n; i++) {
        pos.add(p[i] + out[i] * (d * u));
        col.add(c);
        if (j == 0) continue;
        final k = (i + 1) % n, x = (j - 1) * n, y = j * n;
        idx.addAll([x + i, x + k, y + i, x + k, y + k, y + i]);
      }
    }
    canvas.drawVertices(ui.Vertices(ui.VertexMode.triangles, pos, colors: col, indices: idx), BlendMode.dst, Paint()..blendMode = BlendMode.plus);
  }

  /// Kenardan uzaklık (pt, içeri eksi) ve ışığın gücü: iki yumuşak çizginin (dar ve geniş) toplamı. İçeride daha
  /// çabuk söner; köşelerde şerit kendi üstüne katlanmaz.
  static final _rings = [
    for (final d in const [-26.0, -21.0, -16.5, -12.5, -9.0, -6.0, -3.5, -1.5, 0.0, 2.0, 4.0, 7.0, 11.0, 16.0, 22.0, 29.0, 37.0, 46.0])
      (d, d > 45 ? 0.0 : (.40 * _band(d, 5, 4) + .44 * _band(d, 22, 16)) * (d < 0 ? 1 - d * d / 676 : 1))
  ];

  /// width genişliğindeki çizginin sigma kadar bulanıkken d uzaklığındaki değeri
  static double _band(double d, double width, double sigma) {
    double cdf(double x) => 1 / (1 + math.exp(-1.702 * x));
    return cdf((d + width / 2) / sigma) - cdf((d - width / 2) / sigma);
  }

  @override
  bool shouldRepaint(covariant _WindowPainter o) => true;
}

/// Shader'ı uygun çözünürlükte bir resme çizip ekrana büyütür: 3x ekranlarda her pikseli hesaplamak
/// eski telefonları yorar, ışık ve kar yumuşak olduğu için fark görünmez.
class SplashPainter extends CustomPainter {
  final ui.FragmentShader shader;
  final double t, dpr;
  final Color accent;
  SplashPainter(this.shader, this.t, this.accent, this.dpr);

  static const _budget = 1150000.0;

  static ui.Picture frame(ui.FragmentShader s, Size px, double t, Color c) {
    s
      ..setFloat(0, px.width)
      ..setFloat(1, px.height)
      ..setFloat(2, t)
      ..setFloat(3, c.r)
      ..setFloat(4, c.g)
      ..setFloat(5, c.b);
    final rec = ui.PictureRecorder();
    Canvas(rec).drawRect(Offset.zero & px, Paint()..shader = s);
    return rec.endRecording();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final k = math.min(dpr, math.sqrt(_budget / (size.width * size.height)));
    final w = (size.width * k).round(), h = (size.height * k).round();
    final pic = frame(shader, Size(w.toDouble(), h.toDouble()), t, accent);
    final img = pic.toImageSync(w, h);
    pic.dispose();
    canvas.drawImageRect(img, Offset.zero & Size(w.toDouble(), h.toDouble()), Offset.zero & size, Paint()..filterQuality = FilterQuality.low);
    img.dispose();
  }

  @override
  bool shouldRepaint(covariant SplashPainter o) => o.t != t || o.accent != accent || o.shader != shader;
}

/// Yılbaşı animasyonunda yazının altında beliren satır; uygulamanın dilinde
class NewYearText extends StatelessWidget {
  final double sec;
  final int year;
  const NewYearText({super.key, required this.sec, required this.year});

  @override
  Widget build(BuildContext context) {
    final u = ((sec - 2.05) / .8).clamp(0.0, 1.0);
    final out = 1 - ((sec - 3.42) / .16).clamp(0.0, 1.0);
    if (u <= 0 || out <= 0) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, c) {
      final k = math.min(c.maxWidth / 390, c.maxHeight / 760);
      return Center(
        child: Transform.translate(
          offset: Offset(0, 32 * k),
          child: Opacity(
            opacity: out,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (r) => LinearGradient(
                colors: const [Color(0xFFFFFFFF), Color(0x00FFFFFF)],
                stops: [(u * 1.25 - .25).clamp(0.0, 1.0), (u * 1.25).clamp(0.001, 1.0)],
              ).createShader(r),
              child: Text(
                '${tx('Mutlu yıllar')} $year',
                textScaler: TextScaler.noScaling,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 21 * k,
                  fontWeight: FontWeight.w500,
                  letterSpacing: .4 * k,
                  color: const Color(0xFFFFF2DC),
                  decoration: TextDecoration.none,
                  shadows: const [Shadow(color: Color(0x99FF9A4D), blurRadius: 14)],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// Ayarlar → Açılış animasyonu
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Future<void> _tap(SplashStyle s) async {
    HapticFeedback.selectionClick();
    final ok = s.free || Supporter.I.unlocked.value;
    if (ok && s.key != kNewYearSplash.key && s.film == null) {
      await Splash.select(s);
      if (!mounted) return;
      setState(() {});
    }
    // yılın filmi geldiyse uygulamanın içindeki animasyon 2027'nin hatırası
    await previewSplash(context, s, year: SplashFilms.I.ready.value == null ? null : kNewYearFirst);
    if (!ok && mounted) iosToast(context, 'Bu seçenek Destekçi paketiyle açılır.');
  }

  Widget _card(SplashStyle s, {required bool on, required bool lock, String? sub, String? name}) => Pressable(
        onTap: () => _tap(s),
        child: Column(children: [
          Expanded(
            child: Stack(clipBehavior: Clip.none, fit: StackFit.expand, children: [
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF0B0B0D),
                  borderRadius: BorderRadius.circular(16),
                ),
                foregroundDecoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: on ? kAccent : const Color(0x24FFFFFF), width: on ? 2.5 : 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: s.classic || (s.film != null && s.film!.cover.isEmpty)
                    ? const Center(child: PMark(size: 44))
                    : s.film != null
                    ? Image.file(File(s.film!.cover), fit: BoxFit.cover)
                    : Image.asset('assets/acilis/${s.key}.jpg', fit: BoxFit.cover),
              ),
              if (sub != null)
                Positioned(
                  left: 6,
                  right: 6,
                  bottom: 8,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: const Color(0xA6000000), borderRadius: BorderRadius.circular(10)),
                      child: FittedBox(fit: BoxFit.scaleDown, child: T(sub, maxLines: 1, style: const TextStyle(fontSize: 10, height: 1.3, fontWeight: FontWeight.w600))),
                    ),
                  ),
                ),
              if (lock)
                Positioned(
                  right: 7,
                  top: 7,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: const BoxDecoration(color: Color(0xB3000000), shape: BoxShape.circle),
                    child: const Icon(CupertinoIcons.lock_fill, size: 12, color: Color(0xFFF5F5F7)),
                  ),
                )
              else if (on)
                Positioned(
                  right: 7,
                  top: 7,
                  child: Icon(CupertinoIcons.checkmark_circle_fill, size: 24, color: kAccent),
                ),
            ]),
          ),
          const SizedBox(height: 7),
          T(name ?? s.name,
              maxLines: 1,
              style: TextStyle(
                  fontSize: 13,
                  height: 1.2,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                  color: on ? const Color(0xFFF5F5F7) : const Color(0xB3F5F5F7))),
        ]),
      );

  Widget _switch(String label, bool v, ValueChanged<bool> f) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          Expanded(child: T(label, style: const TextStyle(fontSize: 16))),
          CupertinoSwitch(
              value: v,
              activeColor: const Color(0xFF34C759),
              onChanged: (x) {
                HapticFeedback.selectionClick();
                setState(() => f(x));
              }),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final cur = Splash.selected.key, film = SplashFilms.I.ready.value;
    return ValueListenableBuilder<bool>(
      valueListenable: Supporter.I.unlocked,
      builder: (context, open, _) => CupertinoPageScaffold(
        backgroundColor: kBg,
        navigationBar: const CupertinoNavigationBar(
          middle: T('Açılış animasyonu'),
          previousPageTitle: 'Geri',
          backgroundColor: Color(0xCC0B0B0D),
          border: null,
        ),
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 40), children: [
            GridView.extent(
              maxCrossAxisExtent: 150,
              mainAxisSpacing: 16,
              crossAxisSpacing: 12,
              childAspectRatio: .56,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              children: [
                for (final s in kSplashes) _card(s, on: s.key == cur, lock: !s.free && !open),
                if (film == null)
                  _card(kNewYearSplash, on: false, lock: false, sub: '24 Ara – 3 Oca')
                else ...[
                  _card(SplashStyle.ofFilm(film), on: false, lock: false, sub: '24 Ara – 3 Oca'),
                  _card(kNewYearSplash, on: false, lock: false, name: '${tx('Yılbaşı')} $kNewYearFirst'),
                ],
              ],
            ),
            const SizedBox(height: 10),
            const T('Dokununca seçilir ve oynar. Oynarken bir daha dokunursan geçilir.',
                textAlign: TextAlign.center, style: TextStyle(fontSize: 12.5, height: 1.4, color: Color(0x80F5F5F7))),
            const SizedBox(height: 22),
            DecoratedBox(
              decoration: BoxDecoration(color: const Color(0xFF1C1C21), borderRadius: BorderRadius.circular(14)),
              child: Column(children: [
                _switch('Animasyon sesi', Splash.sound, (v) => Splash.sound = v),
                const Padding(padding: EdgeInsets.only(left: 16), child: Hairline(height: .5, thickness: .5, color: Color(0x1AFFFFFF))),
                _switch('Yılbaşı animasyonu', Splash.newYear, (v) => Splash.newYear = v),
              ]),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: T(
                  'Telefon sessizdeyken ya da başka bir uygulamada müzik çalarken ses çıkmaz. Klasik animasyonun sesi yoktur. '
                  'Yılbaşı animasyonu 24 Aralık ile 3 Ocak arasında seçtiğinin yerine kendiliğinden oynar.',
                  style: TextStyle(fontSize: 12.5, height: 1.4, color: Color(0x73F5F5F7))),
            ),
          ]),
        ),
      ),
    );
  }
}

/// t'nin [a, b] aralığındaki ilerlemesi (0–1), eğriyle
double _seg(double t, double a, double b, [Curve c = Curves.linear]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

/// Klasik (10 Aralık'ta onaylanan ilk tasarım): gövde çizilir, kavis kayarak gelir, üçgen yerine oturur, kamera içine dalar
class _IntroPainter extends CustomPainter {
  final double t;
  _IntroPainter(this.t);

  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 100;
    const ink = Color(0xFFF5F5F7);
    // kamera: üçgenin ortasına doğru dalış
    final zoom = _seg(t, .62, 1, Curves.easeInCubic);
    final fade = 1 - _seg(t, .86, 1);
    if (fade <= 0) return;
    final center = Offset(53 * k, 40 * k);
    c.save();
    c.translate(center.dx, center.dy);
    c.scale(1 + zoom * 27);
    c.translate(-center.dx, -center.dy);

    // 1) gövde: aşağıdan yukarı
    final stem = _seg(t, .10, .27, Curves.easeOutCubic);
    if (stem > 0) {
      final top = 86 * k - (72 * k) * stem;
      c.drawRect(Rect.fromLTRB(22 * k, top, 40 * k, 86 * k), Paint()..color = ink.withOpacity(fade));
    }
    // 2) kavis (içinde üçgen boşluğu): soldan kayarak
    final bowl = _seg(t, .21, .40, Curves.easeOutCubic);
    if (bowl > 0) {
      c.save();
      c.translate(-10 * k * (1 - bowl), 0);
      final p = Path()
        ..fillType = PathFillType.evenOdd
        ..moveTo(39.5 * k, 14 * k)
        ..lineTo(56 * k, 14 * k)
        ..arcToPoint(Offset(56 * k, 66 * k), radius: Radius.circular(26 * k))
        ..lineTo(39.5 * k, 66 * k)
        ..close()
        ..moveTo(44 * k, 27 * k)
        ..lineTo(69 * k, 40 * k)
        ..lineTo(44 * k, 53 * k)
        ..close();
      c.drawPath(p, Paint()..color = ink.withOpacity(bowl * fade));
      c.restore();
    }
    // 3) sıcak ışık
    final glow = _seg(t, .40, .55, Curves.easeOut) * (1 - _seg(t, .55, .70));
    if (glow > 0) {
      c.drawCircle(
          center,
          20 * k,
          Paint()
            ..color = kAccent.withOpacity(.55 * glow * fade)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12 * k));
    }
    // 4) oynat üçgeni: yaylanarak yerine oturur
    final tri = _seg(t, .385, .56, Curves.elasticOut);
    if (tri > 0) {
      final tc = Offset(52 * k, 40 * k);
      c.save();
      c.translate(tc.dx, tc.dy);
      c.scale(tri);
      c.translate(-tc.dx, -tc.dy);
      c.drawPath(
          Path()
            ..moveTo(47 * k, 32.5 * k)
            ..lineTo(61.5 * k, 40 * k)
            ..lineTo(47 * k, 47.5 * k)
            ..close(),
          Paint()..color = kAccent.withOpacity(fade));
      c.restore();
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _IntroPainter o) => o.t != t;
}
