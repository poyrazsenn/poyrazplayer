import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'util.dart';

/// 4.0 açılış animasyonu (10 Aralık'ta onaylanan tasarım, ~2,6 sn):
/// P'nin gövdesi aşağıdan yukarı çizilir, kavisi kayarak gelir, oynat üçgeni sıcak ışıkla
/// yerine oturur (hafif titreşim), sonra kamera üçgenin içine dalar ve uygulama belirir.
/// Uygulama arkada yüklenmeye devam eder; animasyon beklemeyi gizler.
class SplashGate extends StatefulWidget {
  final Widget child;
  const SplashGate({super.key, required this.child});
  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  bool done = false, buzzed = false;

  @override
  void initState() {
    super.initState();
    a.addListener(() {
      if (!buzzed && a.value >= .46) {
        buzzed = true;
        HapticFeedback.mediumImpact();
      }
    });
    // Bitişi durumdan dinle: dokunup geçince forward()'ın future'ı iptal olur ve hiç tamamlanmaz;
    // o zaman görünmez katman ekranda kalıp bütün dokunuşları yutuyordu.
    a.addStatusListener((st) {
      if (st == AnimationStatus.completed) _finish();
    });
    a.forward();
    // ne olursa olsun takılı kalmasın
    Future.delayed(const Duration(milliseconds: 4000), _finish);
  }

  void _finish() {
    if (mounted && !done) setState(() => done = true);
  }

  void _skip() {
    if (done) return;
    if (a.value >= .8) {
      _finish();
      return;
    }
    a.animateTo(1, duration: const Duration(milliseconds: 350));
  }

  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Positioned.fill(child: widget.child),
      if (!done)
        Positioned.fill(
          child: AnimatedBuilder(
            animation: a,
            builder: (_, __) {
              final t = a.value;
              final bg = 1 - _seg(t, .80, 1, Curves.easeIn);
              // son kısımda uygulama görünmeye başlıyor: dokunuşlar artık ona gitsin
              return IgnorePointer(
                ignoring: t >= .8,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  // dokununca beklemeden geç
                  onTap: _skip,
                  child: ColoredBox(
                    color: kBg.withOpacity(bg),
                    child: Center(child: CustomPaint(size: const Size.square(110), painter: _IntroPainter(t))),
                  ),
                ),
              );
            },
          ),
        ),
    ]);
  }
}

/// t'nin [a, b] aralığındaki ilerlemesi (0–1), eğriyle
double _seg(double t, double a, double b, [Curve c = Curves.linear]) => c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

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
