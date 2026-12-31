// Açılış animasyonlarını gerçek uygulama koduyla çizer. Çıktı: build/preview/acilis-*.png
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/splash.dart';
import 'package:jellyplus/supporter.dart';
import 'package:jellyplus/util.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final calls = <String>[];

  Future<void> setup(WidgetTester tester, [Map<String, Object> prefs = const {}]) async {
    calls.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('poyraz_push'), (c) async {
      calls.add(c.method);
      return c.method == 'splashPrep' ? true : null;
    });
    await tester.runAsync(() async {
      final text = File('build/preview_font.ttf');
      if (text.existsSync()) {
        await (FontLoader('Onizleme')..addFont(Future.value(ByteData.sublistView(text.readAsBytesSync())))).load();
      }
      await (FontLoader('packages/cupertino_icons/CupertinoIcons')
            ..addFont(rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
          .load();
      SharedPreferences.setMockInitialValues({'lang': 'tr', ...prefs});
      await Api.I.init();
      await L.init(Api.I.prefs);
      await Supporter.I.init();
    });
    Directory('build/preview').createSync(recursive: true);
  }

  Widget app(GlobalKey key, Widget home) => RepaintBoundary(
        key: key,
        child: CupertinoApp(
          debugShowCheckedModeBanner: false,
          theme: CupertinoThemeData(
            brightness: Brightness.dark,
            primaryColor: kAccent,
            scaffoldBackgroundColor: kBg,
            textTheme: const CupertinoTextThemeData(
                textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7))),
          ),
          home: home,
        ),
      );

  Future<void> save(WidgetTester tester, GlobalKey key, String name, {double ratio = 1}) => tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: ratio);
        final b = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/preview/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
      });

  /// Shader ve yazı dosyası gerçek zamanda yüklenir
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump();
    }
  }

  for (final s in [...kSplashes, kNewYearSplash]) {
    testWidgets('animasyon: ${s.key}', (tester) async {
      await setup(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final key = GlobalKey();
      var done = 0;
      await tester.pumpWidget(app(
          key,
          Stack(children: [
            const ColoredBox(color: Color(0xFF2A9D5C), child: SizedBox.expand()),
            SplashView(style: s, onDone: () => done++),
          ])));
      await settle(tester);
      if (!s.classic) expect(calls, containsAllInOrder(['splashPrep', 'splashPlay']), reason: 'shader yüklenmeli, ses başlamalı');
      var at = 0;
      for (final ms in [600, (s.hit * 1000).round() + 60, 1300, (s.dive * 1000).round() - 100, (s.dive * 1000).round() + 560]) {
        await tester.pump(Duration(milliseconds: ms - at));
        at = ms;
        await save(tester, key, 'acilis-${s.key}-$ms');
      }
      expect(done, 0);
      await tester.pump(Duration(milliseconds: s.ms - at + 50));
      expect(done, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      expect(done, 1);
    });
  }

  testWidgets('dokununca geçilir ve uygulama dokunuşları alır', (tester) async {
    await setup(tester, {'splashNewYear': false});
    var taps = 0;
    await tester.pumpWidget(app(GlobalKey(), SplashGate(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++, child: const SizedBox.expand()))));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tapAt(const Offset(100, 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(taps, 0);
    expect(calls, contains('splashStop'));
    expect(find.byType(SplashView), findsNothing);
    await tester.tapAt(const Offset(100, 100));
    expect(taps, 1);
    await tester.pump(const Duration(seconds: 12));
  });

  test('yılbaşı günleri', () {
    expect(Splash.isNewYear(DateTime(2026, 12, 23)), isFalse);
    expect(Splash.isNewYear(DateTime(2026, 12, 24)), isTrue);
    expect(Splash.isNewYear(DateTime(2027, 1, 3, 23)), isTrue);
    expect(Splash.isNewYear(DateTime(2027, 1, 4)), isFalse);
    expect(Splash.yearOf(DateTime(2026, 12, 31)), 2027);
    expect(Splash.yearOf(DateTime(2027, 1, 2)), 2027);
  });

  testWidgets('ayar sayfası', (tester) async {
    await setup(tester);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.reset);
    for (final (l, now) in [('tr', DateTime(2027, 1, 3, 23)), ('de', DateTime(2026, 12, 24)), ('tr', DateTime(2027, 1, 4)), ('de', DateTime(2026, 12, 23))]) {
      L.lang = l;
      final key = GlobalKey();
      final season = Splash.isNewYear(now);
      await tester.pumpWidget(app(key, SplashScreen(now: now)));
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(milliseconds: 100));
      // yılbaşı kartı, anahtarı ve açıklaması yalnızca kendi günlerinde
      expect(find.text(tx('Yılbaşı')), season ? findsOneWidget : findsNothing);
      expect(find.text(tx('Yılbaşı animasyonu')), season ? findsOneWidget : findsNothing);
      expect(find.textContaining(l == 'tr' ? 'Yılbaşı' : 'Neujahr'), season ? findsNWidgets(3) : findsNothing);
      expect(find.text(tx('Animasyon sesi')), findsOneWidget);
      expect(find.byType(CupertinoSwitch), findsNWidgets(season ? 2 : 1));
      expect(find.byType(Image), findsNWidgets(season ? 5 : 4)); // Klasik'in resmi yok
      await save(tester, key, 'acilis-ayar-$l${season ? '' : '-sonra'}', ratio: 2);
      await tester.pumpWidget(const SizedBox());
    }
    L.lang = 'tr';
  });
}
