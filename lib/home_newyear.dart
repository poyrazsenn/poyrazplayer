import 'dart:async';
import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'home_themes.dart';
import 'l10n.dart';
import 'nav.dart';
import 'splash.dart';
import 'supporter.dart';
import 'util.dart';
import 'widgets.dart';

/// Yılbaşı ana ekranı (31 Aralık – 3 Ocak): karlı gece, geri sayım ya da "Mutlu yıllar", altında bu gecenin filmi.
/// Devamındaki sıralar Cam ile aynıdır.
class NewYearHero extends StatefulWidget {
  final List<J> films;

  /// Sayfanın kaydırması: sahne ekrandan çıkınca kar durur
  final ValueNotifier<double> scrollY;
  const NewYearHero(this.films, {super.key, required this.scrollY});

  /// Jellyfin etiketi (TMDB anahtar sözcükleri) yılbaşını ya da Noel'i anlatan yapımlar
  static const tags = ['christmas', 'christmas eve', 'christmas party', 'christmas tree', 'santa claus', 'new year', "new year's day", "new year's eve"];
  static bool isWinter(J x) => ((x['Tags'] as List?) ?? const []).any((t) => tags.contains('$t'.toLowerCase().replaceAll('’', "'")));

  @override
  State<NewYearHero> createState() => _NewYearHeroState();
}

class _NewYearHeroState extends State<NewYearHero> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(seconds: 20));
  Timer? _tick;
  int pick = 0;
  bool busy = false, still = false;
  double _height = 600;

  DateTime get now => Supporter.I.clock() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    widget.scrollY.addListener(_run);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.disableAnimationsOf(context);
    _run();
    _schedule();
  }

  /// Yeni yıl girince "Mutlu yıllar"a geçsin; bitiş saati de güncel kalsın
  void _schedule() {
    _tick?.cancel();
    final n = now, toMinute = 60 - n.second;
    _tick = Timer(Duration(seconds: toMinute), () {
      if (!mounted) return;
      setState(() {});
      _schedule();
    });
  }

  void _run() {
    final on = !still && widget.scrollY.value < _height;
    if (on && !a.isAnimating) {
      a.repeat();
    } else if (!on && a.isAnimating) {
      a.stop();
    }
  }

  @override
  void dispose() {
    widget.scrollY.removeListener(_run);
    _tick?.cancel();
    a.dispose();
    super.dispose();
  }

  Future<void> _play(J it) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await playAny(context, it);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wide = wideLayout(context);
    final top = MediaQuery.paddingOf(context).top;
    final width = MediaQuery.sizeOf(context).width;
    final pad = hPad(context);
    final cardW = min(width - 2 * pad, wide ? 620.0 : 560.0);
    final sky = top + (wide ? 420.0 : 312.0); // kartın üst kenarı
    final films = widget.films;
    final it = films.isEmpty ? null : films[pick % films.length];
    _height = sky + (it == null ? 70 : cardW * 10 / 16 + 26);
    final eve = now.month == 12;
    return SizedBox(
      height: _height,
      child: Stack(children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _ScenePainter(ground: sky + (it == null ? -30 : 34))))),
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(child: CustomPaint(painter: _AirPainter(a, lights: top + (wide ? 76 : 62), fireworks: !eve, sky: sky))),
          ),
        ),
        Positioned(
          left: pad,
          right: pad,
          top: top + (wide ? 150 : 118),
          child: eve ? _Countdown(wide: wide, onDone: () => setState(() {})) : _Greeting(year: Splash.yearOf(now), wide: wide),
        ),
        if (it != null)
          Positioned(
            top: sky,
            left: (width - cardW) / 2,
            width: cardW,
            child: _Film(
              it,
              title: eve ? 'Bu gecenin filmi' : 'Yeni yılın ilk filmi',
              busy: busy,
              now: now,
              onPlay: () => _play(it),
              onNext: films.length < 2
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      setState(() => pick++);
                    },
            ),
          ),
      ]),
    );
  }
}

const _gold = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFFFFF3D6), Color(0xFFFFC46B)]);
const _glow = [Shadow(color: Color(0x66FFB45E), blurRadius: 26)];

class _Countdown extends StatefulWidget {
  final bool wide;
  final VoidCallback onDone;
  const _Countdown({required this.wide, required this.onDone});
  @override
  State<_Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<_Countdown> {
  late final Timer t;

  @override
  void initState() {
    super.initState();
    t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if ((Supporter.I.clock() ?? DateTime.now()).month != 12) {
        HapticFeedback.heavyImpact();
        widget.onDone();
      } else {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = Supporter.I.clock() ?? DateTime.now();
    final left = DateTime(n.year + 1).difference(n);
    String two(int v) => '$v'.padLeft(2, '0');
    final s = left.isNegative ? 0 : left.inSeconds;
    return Column(children: [
      const T('Yeni yıla kalan', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xE6F5F5F7))),
      const SizedBox(height: 4),
      FittedBox(
        child: Text('${two(s ~/ 3600)}:${two(s ~/ 60 % 60)}:${two(s % 60)}',
            maxLines: 1,
            style: TextStyle(
                fontSize: widget.wide ? 92 : 66,
                height: 1.1,
                fontWeight: FontWeight.w700,
                letterSpacing: -2,
                color: const Color(0xFFFFE3B0),
                shadows: _glow,
                fontFeatures: const [FontFeature.tabularFigures()])),
      ),
    ]);
  }
}

class _Greeting extends StatelessWidget {
  final int year;
  final bool wide;
  const _Greeting({required this.year, required this.wide});
  @override
  Widget build(BuildContext context) => Column(children: [
        FittedBox(
          child: ShaderMask(
            shaderCallback: _gold.createShader,
            child: T('Mutlu yıllar',
                maxLines: 1,
                style: TextStyle(fontSize: wide ? 76 : 52, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -1.8, color: const Color(0xFFFFFFFF))),
          ),
        ),
        Text('$year', style: TextStyle(fontSize: wide ? 30 : 22, fontWeight: FontWeight.w600, letterSpacing: 4, color: const Color(0xE6F5F5F7), shadows: _glow)),
      ]);
}

/// "Bu gecenin filmi": şimdi başlanırsa kaçta biteceği de yazar
class _Film extends StatelessWidget {
  final J it;
  final String title;
  final bool busy;
  final DateTime now;
  final VoidCallback onPlay;
  final VoidCallback? onNext;
  const _Film(this.it, {required this.title, required this.busy, required this.now, required this.onPlay, this.onNext});

  String _ends() {
    final ticks = ((it['RunTimeTicks'] as num?) ?? 0) - ((it['UserData']?['PlaybackPositionTicks'] as num?) ?? 0);
    if (it['Type'] != 'Movie' || ticks <= 0) return '${it['ProductionYear'] ?? ''}';
    final e = now.add(Duration(microseconds: ticks ~/ 10));
    return tf('Şimdi başlarsan {t} gibi biter', {'t': '${e.hour}'.padLeft(2, '0') + (L.lang == 'tr' ? '.' : ':') + '${e.minute}'.padLeft(2, '0')});
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x73050614), blurRadius: 30, offset: Offset(0, 14))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Pressable(
          onTap: () => openItem(context, it),
          child: AspectRatio(
            aspectRatio: 16 / 10,
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: kCard),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 350),
                child: SizedBox.expand(key: ValueKey('${it['Id']}'), child: netImg(backdrop(it))),
              ),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0x8C000000), Color(0x00000000), Color(0x26000000), Color(0xE0000000)],
                    stops: [0, .32, .5, 1],
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 10,
                top: 8,
                child: Row(children: [
                  Expanded(
                    child: T(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: -.2)),
                  ),
                  if (onNext != null)
                    Semantics(
                      button: true,
                      label: tx('Başka bir film öner'),
                      child: Pressable(
                        onTap: onNext,
                        child: const SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(color: Color(0x40FFFFFF), shape: BoxShape.circle),
                              child: SizedBox(width: 34, height: 34, child: Icon(CupertinoIcons.shuffle, size: 17, color: Color(0xFFFFFFFF))),
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    const SizedBox(height: 44),
                ]),
              ),
              Positioned(
                left: 16,
                right: 14,
                bottom: 14,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      itemLogo(it, h: 54, size: 26, align: Alignment.bottomLeft),
                      const SizedBox(height: 8),
                      Text(_ends(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, height: 1.25, fontWeight: FontWeight.w500, color: Color(0xD9FFFFFF))),
                    ]),
                  ),
                  const SizedBox(width: 12),
                  Semantics(
                    button: true,
                    label: tx('Oynat'),
                    child: Pressable(
                      haptic: true,
                      onTap: busy ? null : onPlay,
                      child: Container(
                        width: 54,
                        height: 54,
                        decoration: const BoxDecoration(color: Color(0xFFFFFFFF), shape: BoxShape.circle),
                        child: busy
                            ? const CupertinoActivityIndicator(color: Color(0xFF0B0B0D))
                            : const Icon(CupertinoIcons.play_fill, size: 23, color: Color(0xFF0B0B0D)),
                      ),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Duran sahne: gece, yıldızlar, çamlar, kar
class _ScenePainter extends CustomPainter {
  final double ground; // karın başladığı yer
  const _ScenePainter({required this.ground});

  @override
  void paint(Canvas c, Size s) {
    final w = s.width, r = Random(12);
    c.drawRect(
        Rect.fromLTWH(0, 0, w, min(s.height, ground + 24)), // kar en alttaki kenarda tek başına: altından gece sızmasın
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF070816), Color(0xFF15133A), Color(0xFF3A2455), Color(0xFF2B2E5C)],
            stops: [0, .5, .86, 1],
          ).createShader(Rect.fromLTWH(0, 0, w, ground)));
    for (var i = 0; i < 90 * w / 390; i++) {
      c.drawCircle(Offset(r.nextDouble() * w, r.nextDouble() * ground * .72), .5 + r.nextDouble() * .8,
          Paint()..color = Color.fromRGBO(255, 255, 255, .25 + r.nextDouble() * .5));
    }
    double wave(double x, double p, double amp) => sin(x / w * pi * 2 * .8 + p) * amp;
    Path hill(double y, double p, double amp) {
      final h = Path()..moveTo(0, s.height);
      for (double x = 0; x <= w + 8; x += 8) {
        h.lineTo(x, y + wave(x, p, amp));
      }
      return h..lineTo(w + 8, s.height)..close();
    }

    void pine(double x, double y, double h, Color col, Color? snow) {
      final bw = h * .44;
      for (var k = 0; k < 4; k++) {
        final t = y - h + h * .2 * k, b = t + h * .36, hw = bw * (.34 + .22 * k) / 2 * 1.25;
        c.drawPath(Path()..moveTo(x, t)..lineTo(x + hw, b)..quadraticBezierTo(x, b - h * .05, x - hw, b)..close(), Paint()..color = col);
        if (snow != null) {
          c.drawPath(
              Path()
                ..moveTo(x - hw, b)
                ..quadraticBezierTo(x, b - h * .05, x + hw, b)
                ..lineTo(x + hw * .72, b - h * .085)
                ..quadraticBezierTo(x, b - h * .11, x - hw * .72, b - h * .085)
                ..close(),
              Paint()..color = snow);
        }
      }
      c.drawRect(Rect.fromLTWH(x - h * .025, y - h * .06, h * .05, h * .1), Paint()..color = col);
    }

    final n = (w / 26).round();
    for (var i = 0; i <= n; i++) {
      final x = (i + r.nextDouble() * .7 - .3) * w / n;
      pine(x, ground - 46 + wave(x, 1, 6), 44 + r.nextDouble() * 30, const Color(0xFF26264F), null);
    }
    c.drawPath(hill(ground - 52, 1, 6), Paint()..color = const Color(0xFF343B6E));
    // yakın çamlar kenarlarda sık, ortada seyrek: yazının altı açık kalsın
    final m = (w / 44).round();
    for (var i = 0; i <= m; i++) {
      final u = i / m, edge = (u - .5).abs() * 2;
      if (edge < .34) continue;
      final x = (u + (r.nextDouble() - .5) * .05) * w;
      pine(x, ground + 4 + wave(x, 3.4, 9), 58 + 62 * edge * (.7 + r.nextDouble() * .5), const Color(0xFF0E1024), const Color(0x8C9AA6DC));
    }
    c.drawPath(
        hill(ground, 3.4, 9),
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Color(0xFFDDE1F8), Color(0xFF9AA2D2), Color(0xFF3B3F66), kBg],
            stops: const [0, .22, .66, 1],
          ).createShader(Rect.fromLTRB(0, ground - 9, w, s.height)));
  }

  @override
  bool shouldRepaint(_ScenePainter o) => o.ground != ground;
}

/// Hareketli katman: ışık dizisi, kar ve yeni yıl girince havai fişekler
class _AirPainter extends CustomPainter {
  final Animation<double> a;
  final double lights, sky;
  final bool fireworks;
  _AirPainter(this.a, {required this.lights, required this.fireworks, required this.sky}) : super(repaint: a);

  static const _bulbs = [Color(0xFFFF5A5F), Color(0xFFFFC24B), Color(0xFF4FD08A), Color(0xFF5BB8FF)];
  static final _flakes = () {
    final r = Random(5);
    // (x, y, boy, hız: döngüde kaç ekran, sallanma evresi)
    return [for (var i = 0; i < 70; i++) (r.nextDouble(), r.nextDouble(), r.nextDouble(), 1 + r.nextInt(3), r.nextDouble())];
  }();

  void _burst(Canvas c, Offset o, double r, double t, List<Color> cols) {
    if (t <= 0 || t >= 1) return;
    final grow = 1 - pow(1 - t, 3).toDouble(), fade = t < .45 ? 1.0 : (1 - t) / .55;
    for (var i = 0; i < 30; i++) {
      final an = pi * 2 * i / 30 + .1, len = r * (i.isEven ? 1 : .72) * grow, col = cols[i % cols.length];
      final d = Offset(cos(an), sin(an)), g = Offset(0, 26 * t * t);
      c.drawLine(o + d * len * (.35 + .5 * t) + g * .6, o + d * len + g,
          Paint()
            ..color = col.withAlpha((fade * 170).round())
            ..strokeWidth = 1.6
            ..strokeCap = StrokeCap.round);
      c.drawCircle(o + d * len + g, 1.7, Paint()..color = col.withAlpha((fade * 255).round()));
    }
  }

  @override
  void paint(Canvas c, Size s) {
    final t = a.value, w = s.width;
    if (fireworks) {
      // 20 saniyede dört patlama; hareket kapalıyken biri donmuş görünür
      final still = !a.isAnimating && t == 0;
      for (final (i, x, y, r, cols) in [
        (0, .82, .33, 64.0, const [Color(0xFFFFE0A3), Color(0xFFFFB45E)]),
        (1, .17, .36, 58.0, const [Color(0xFFFF9DB0), Color(0xFFFFD6DC)]),
        (2, .60, .24, 58.0, const [Color(0xFF9FD4FF), Color(0xFFE3F2FF)]),
        (3, .32, .26, 74.0, const [Color(0xFFB9F2C8), Color(0xFFFFE9B8)]),
      ]) {
        _burst(c, Offset(x * w, y * sky), r, still ? (i == 0 ? .42 : 0) : ((t * 4 - i) * 5 / 2.6).clamp(0, 1).toDouble(), cols);
      }
    }
    // ışık dizisi
    final n = max(2, (w / 200).round()), seg = w / n, wire = Path()..moveTo(0, lights);
    for (var k = 0; k < n; k++) {
      wire.quadraticBezierTo((k + .5) * seg, lights + 38, (k + 1) * seg, lights);
    }
    c.drawPath(wire, Paint()..color = const Color(0xB31A1C38)..style = PaintingStyle.stroke..strokeWidth = 2);
    for (var k = 0; k < n; k++) {
      for (var i = 0; i < 6; i++) {
        final u = (i + .5) / 6, y = lights + 2 * u * (1 - u) * 38 + 5, o = Offset((k + u) * seg, y), id = k * 6 + i;
        final on = .62 + .38 * sin(2 * pi * (t * 8 + id * .27));
        final col = _bulbs[id % 4];
        c.drawCircle(o, 13, Paint()..color = col.withAlpha((34 * on).round()));
        c.drawCircle(o, 7.5, Paint()..color = col.withAlpha((62 * on).round()));
        c.drawOval(Rect.fromCenter(center: o, width: 6, height: 8.5), Paint()..color = Color.lerp(col, const Color(0xFFFFFFFF), .35 * on)!);
      }
    }
    // kar
    final many = (_flakes.length * min(1.0, w / 800 + .5)).round();
    for (final (x, y, z, v, p) in _flakes.take(many)) {
      final yy = ((y + t * v) % 1) * (s.height + 12) - 6;
      final xx = (x * w + sin(2 * pi * (t * 2 + p)) * (6 + 10 * z)) % w;
      final fade = ((s.height - yy) / 90).clamp(0, 1).toDouble();
      c.drawCircle(Offset(xx, yy), .9 + 2.1 * z * z, Paint()..color = Color.fromRGBO(255, 255, 255, (.35 + .5 * (1 - z)) * fade));
    }
  }

  @override
  bool shouldRepaint(_AirPainter o) => o.lights != lights || o.fireworks != fireworks || o.sky != sky;
}
