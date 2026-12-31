import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'l10n.dart';
import 'supporter.dart';
import 'tv.dart';
import 'util.dart';
import 'widgets.dart';

/// Bir açılış animasyonu. Klasik dışındakiler shaders/acilis_<anahtar>.frag ile ekran kartında çizilir;
/// sesi assets/acilis/<anahtar>.mp3.
class SplashStyle {
  final String key, name;
  final int ms; // süre
  final double hit; // vuruş anı (sn): titreşim
  final double dive; // üçgene dalışın başı (sn)
  final bool free;
  const SplashStyle(this.key, this.name, this.ms, this.hit, this.dive, {this.free = false});
  bool get classic => key == 'klasik';
}

const kNewYearSplash = SplashStyle('yilbasi', 'Yılbaşı', 4500, .86, 3.46, free: true);

/// Seçilebilen animasyonlar. Yılbaşı ayrı: 24 Aralık – 3 Ocak arasında kendiliğinden oynar, o günler dışında Ayarlar'da da görünmez.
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

  static SplashStyle current(DateTime now) => kTv
      ? kSplashes[1] // TV kutularının ekran kartı gölgelendiricili animasyonları kaldırmayabilir
      : newYear && isNewYear(now)
          ? kNewYearSplash
          : selected;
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
Future<void> previewSplash(BuildContext context, SplashStyle s) => Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
      opaque: false,
      transitionDuration: const Duration(milliseconds: 180),
      reverseTransitionDuration: Duration.zero,
      pageBuilder: (c, _, __) => SplashView(style: s, onDone: () => Navigator.of(c).pop()),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));

class SplashView extends StatefulWidget {
  final SplashStyle style;
  final VoidCallback onDone;

  /// Dalışın ilerlemesi (0–1)
  final ValueNotifier<double>? dive;
  const SplashView({super.key, required this.style, required this.onDone, this.dive});
  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> with SingleTickerProviderStateMixin {
  late SplashStyle style = widget.style;
  late final a = AnimationController(vsync: this);
  ui.FragmentShader? shader;
  ui.Image? glyphs;
  bool started = false, over = false, buzzed = false, skipped = false;
  Timer? guard;

  double get sec => a.value * style.ms / 1000;
  double get _dive => ((sec - style.dive) / (style.ms / 1000 - .11 - style.dive)).clamp(0.0, 1.0);

  @override
  void initState() {
    super.initState();
    a.addListener(() {
      if (!buzzed && !skipped && sec >= style.hit) {
        buzzed = true;
        HapticFeedback.mediumImpact();
      }
      widget.dive?.value = _dive;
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
    Splash._ch.invokeMethod('splashStop').catchError((_) {});
    if (!started) return _finish();
    final d = style.dive * 1000 / style.ms;
    if (!style.classic && a.value < d) a.value = d;
    a.animateTo(1, duration: Duration(milliseconds: a.value > .9 ? 150 : 420));
  }

  @override
  void dispose() {
    guard?.cancel();
    a.dispose();
    shader?.dispose();
    glyphs?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: a,
        builder: (context, _) {
          final t = a.value, late = _dive > .6;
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
                      : Stack(fit: StackFit.expand, children: [
                          CustomPaint(painter: SplashPainter(shader!, t, kAccent, MediaQuery.devicePixelRatioOf(context))),
                          if (style.key == 'yilbasi') NewYearText(sec: sec, year: Splash.yearOf(DateTime.now())),
                        ]),
            ),
          );
        },
      );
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

/// Ayarlar → Açılış animasyonu. Yılbaşı kartı, anahtarı ve açıklaması yalnızca 24 Aralık – 3 Ocak arasında görünür.
class SplashScreen extends StatefulWidget {
  final DateTime? now; // yalnızca testler verir
  const SplashScreen({super.key, this.now});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  Future<void> _tap(SplashStyle s) async {
    HapticFeedback.selectionClick();
    final ok = s.free || Supporter.I.unlocked.value;
    if (ok && s.key != kNewYearSplash.key) {
      await Splash.select(s);
      if (!mounted) return;
      setState(() {});
    }
    await previewSplash(context, s);
    if (!ok && mounted) iosToast(context, 'Bu seçenek Destekçi paketiyle açılır.');
  }

  Widget _card(SplashStyle s, {required bool on, required bool lock, String? sub}) => Pressable(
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
                child: s.classic
                    ? const Center(child: PMark(size: 44))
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
          T(s.name,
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
    final cur = Splash.selected.key;
    final season = Splash.isNewYear(widget.now ?? DateTime.now());
    return ValueListenableBuilder<bool>(
      valueListenable: Supporter.I.unlocked,
      builder: (context, open, _) => Readable(child: CupertinoPageScaffold(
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
                if (season) _card(kNewYearSplash, on: false, lock: false, sub: '24 Ara – 3 Oca'),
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
                if (season) ...[
                  const Padding(padding: EdgeInsets.only(left: 16), child: Hairline(height: .5, thickness: .5, color: Color(0x1AFFFFFF))),
                  _switch('Yılbaşı animasyonu', Splash.newYear, (v) => Splash.newYear = v),
                ],
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: T(
                  season
                      ? 'Telefon sessizdeyken ya da başka bir uygulamada müzik çalarken ses çıkmaz. Klasik animasyonun sesi yoktur. '
                          'Yılbaşı animasyonu 24 Aralık ile 3 Ocak arasında seçtiğinin yerine kendiliğinden oynar.'
                      : 'Telefon sessizdeyken ya da başka bir uygulamada müzik çalarken ses çıkmaz. Klasik animasyonun sesi yoktur.',
                  style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0x73F5F5F7))),
            ),
          ]),
        ),
      )),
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
