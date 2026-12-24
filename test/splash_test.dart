// Açılış animasyonlarını gerçek uygulama koduyla çizer. Çıktı: build/preview/acilis-*.png
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/splash.dart';
import 'package:jellyplus/splash_film.dart';
import 'package:jellyplus/supporter.dart';
import 'package:jellyplus/util.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

/// Test makinesinde video oynatılamaz: filmin yerine tek karesi gösterilir
class _FakeVideo extends VideoPlayerPlatform {
  _FakeVideo(this.frame, {this.fail = false});
  final Widget frame;
  final bool fail;
  final log = <String>[];
  @override
  Future<void> init() async {}
  @override
  Future<int?> create(DataSource d) async => 7;
  @override
  Future<int?> createWithOptions(VideoCreationOptions o) async => 7;
  @override
  Stream<VideoEvent> videoEventsFor(int id) => fail
      ? Stream.error(PlatformException(code: 'VideoError', message: 'açılamadı'))
      : Stream.value(VideoEvent(eventType: VideoEventType.initialized, duration: const Duration(milliseconds: 5200), size: const Size(1080, 2338)));
  @override
  Future<void> play(int id) async => log.add('play');
  @override
  Future<void> pause(int id) async {}
  @override
  Future<Duration> getPosition(int id) async => Duration(milliseconds: log.contains('play') ? 24 : 0);
  @override
  Future<void> setVolume(int id, double v) async => log.add('ses $v');
  @override
  Future<void> setLooping(int id, bool v) async {}
  @override
  Future<void> setPlaybackSpeed(int id, double v) async {}
  @override
  Future<void> setMixWithOthers(bool v) async => log.add('karış $v');
  @override
  Future<void> dispose(int id) async => log.add('dispose');
  @override
  Widget buildView(int id) => frame;
  @override
  Widget buildViewWithOptions(VideoViewOptions o) => frame;
}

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

  group('yılın filmi', () {
    final film = SplashFilm.parse(File('test/acilis/film.json').readAsStringSync(), video: '/tmp/film.mp4', sound: '/tmp/ses.m4a')!;
    const kareler = [240, 258, 266, 274, 282, 290]; // filmden örnek kareler (60 kare/sn)

    Future<ui.Image> img(String f) async {
      final c = await ui.instantiateImageCodec(File(f).readAsBytesSync());
      return (await c.getNextFrame()).image;
    }

    Future<_FakeVideo> run(WidgetTester tester, GlobalKey key, VoidCallback onDone,
        {bool fail = false, Size size = const Size(390, 844), ValueNotifier<int>? kare}) async {
      await setup(tester);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.reset);
      final f = <ui.Image>[];
      late ui.Image ev;
      await tester.runAsync(() async {
        for (final n in kareler) {
          f.add(await img('test/acilis/$n.jpg'));
        }
        ev = await img('test/acilis/ev.jpg');
      });
      final v = _FakeVideo(ValueListenableBuilder<int>(valueListenable: kare ?? ValueNotifier(0), builder: (_, i, __) => RawImage(image: f[i], fit: BoxFit.fill)), fail: fail);
      VideoPlayerPlatform.instance = v;
      await tester.pumpWidget(app(
          key,
          Stack(children: [
            Positioned.fill(child: RawImage(image: ev, fit: BoxFit.cover)),
            Positioned.fill(child: SplashView(style: SplashStyle.ofFilm(film), onDone: onDone)),
          ])));
      await settle(tester);
      // film, konumu ilerleyince başlar (sahte saatle beklenir)
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 5));
      }
      return v;
    }

    testWidgets('oynar, üçgen pencereye dönüşür ve içinden uygulama görünür', (tester) async {
      final key = GlobalKey(), kare = ValueNotifier(0);
      var done = 0;
      final v = await run(tester, key, () => done++, kare: kare);
      expect(calls, containsAllInOrder(['splashPrep', 'splashPlay']));
      expect(v.log, containsAllInOrder(['ses 0.0', 'play']));
      final st = tester.state(find.byType(SplashView)) as dynamic;
      var at = st.sec as double;
      for (var i = 0; i < kareler.length; i++) {
        final t = kareler[i] / 60;
        kare.value = i;
        await tester.pump(Duration(microseconds: ((t - at) * 1e6).round()));
        at = t;
        await save(tester, key, 'film-gecis-${kareler[i]}', ratio: 2);
      }
      expect(done, 0);
      // ışığın iskeleti: üç köşe ve karın kıvrımları, birbirine çok yakın nokta yok
      final o = film.window.outline;
      expect(o.length, lessThan(film.window.shape.length));
      for (var i = 0; i < o.length; i++) {
        expect((o[(i + 1) % o.length] - o[i]).distance, greaterThan(film.window.radius * .1));
      }
      // pencere kapanmadan bütün ekranı kaplamış olmalı
      final w = FilmWindowView.of(film, 5.05, Offset.zero, 390 / 1080)!;
      for (final c in const [Offset.zero, Offset(390, 0), Offset(0, 844), Offset(390, 844)]) {
        expect(w.path.contains(c), isTrue, reason: '$c');
      }
      await tester.pump(Duration(milliseconds: 5260 - (at * 1000).round()));
      expect(done, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 12));
      expect(done, 1);
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await tester.pump();
      expect(v.log, contains('dispose'));
    });

    testWidgets('dokununca geçilir', (tester) async {
      var done = 0;
      await run(tester, GlobalKey(), () => done++);
      await tester.tapAt(const Offset(100, 100));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump();
      expect(done, 1);
      expect(calls, contains('splashStop'));
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 12));
    });

    for (final (ad, fail, size) in [('açılamazsa', true, const Size(390, 844)), ('iPad ekranında', false, const Size(820, 1180))]) {
      testWidgets('$ad uygulamanın kendi animasyonu oynar', (tester) async {
        final key = GlobalKey();
        var done = 0;
        await run(tester, key, () => done++, fail: fail, size: size);
        expect(find.byType(CustomPaint), findsWidgets);
        expect((tester.state(find.byType(SplashView)) as dynamic).style.key, kNewYearSplash.key);
        await tester.pump(Duration(milliseconds: kNewYearSplash.ms));
        await tester.pump();
        expect(done, 1);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 12));
      });
    }

    test('ayardan seçilir, inince saklanır, yalnız kendi yılbaşında oynar', () async {
      SharedPreferences.setMockInitialValues({'lang': 'tr'});
      await Api.I.init();
      await L.init(Api.I.prefs);
      final dir = Directory.systemTemp.createTempSync('acilis');
      addTearDown(() => dir.deleteSync(recursive: true));
      final bilgi = File('test/acilis/film.json').readAsBytesSync();
      final mp4 = [0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70, ...List.filled(2000, 1)], jpg = [0xFF, 0xD8, ...List.filled(200, 1)];
      final asked = <String>[];
      final web = MockClient((r) async {
        asked.add(r.url.pathSegments.last);
        return http.Response.bytes(r.url.path.endsWith('.jpg') ? jpg : r.url.path.endsWith('.json') ? bilgi : mp4, 200);
      });
      final cfg = {
        'acilis': [
          {
            'yil': 2028, 'indir': '2027-12-10', 'yol': 'https://ornek.test/2028/', 'surum': 1, 'diller': ['tr', 'en'],
          }
        ]
      };
      final f = SplashFilms.I;
      await f.init(dir: dir);
      expect(f.ready.value, isNull);
      await f.sync(cfg, now: DateTime(2027, 12, 1), client: web, wifi: () async => true);
      expect(asked, isEmpty, reason: 'günü gelmedi');
      await f.sync(cfg, now: DateTime(2027, 12, 11), client: web, wifi: () async => false);
      expect(asked, isEmpty, reason: 'Wi-Fi yok');
      await f.sync(cfg, now: DateTime(2027, 12, 11), client: web, wifi: () async => true);
      expect(asked, ['film.json', 'ses.m4a', 'tr.jpg', 'tr.mp4']);
      expect(File(f.ready.value!.video).lengthSync(), mp4.length);
      expect(Splash.current(DateTime(2027, 12, 20)).film, isNull);
      expect(Splash.current(DateTime(2027, 12, 24)).film?.year, 2028);
      expect(Splash.current(DateTime(2028, 1, 3)).film?.year, 2028);
      expect(Splash.current(DateTime(2028, 12, 24)).key, 'yilbasi', reason: 'yeni film gelmediyse kendi animasyonumuz yeni yılla');
      // ikinci kez inmez; uygulama yeniden açılınca bulunur
      await f.sync(cfg, now: DateTime(2027, 12, 12), client: web, wifi: () async => true);
      expect(asked.length, 4);
      f.ready.value = null;
      await f.init(dir: dir);
      expect(f.ready.value?.dive, film.dive);
      // bozuk dosya: eldeki kalır
      final bad = MockClient((_) async => http.Response('yok', 404));
      await f.sync({
        'acilis': [
          {...(cfg['acilis']!.first), 'surum': 2}
        ]
      }, now: DateTime(2027, 12, 13), client: bad, wifi: () async => true);
      expect(f.ready.value?.year, 2028);
      f.ready.value = null;
      expect(jsonDecode(Api.I.prefs.getString('acilisFilm')!)['id'], '2028-tr-1');
    });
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
    for (final l in ['tr', 'de']) {
      L.lang = l;
      final key = GlobalKey();
      await tester.pumpWidget(app(key, const SplashScreen()));
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(milliseconds: 100));
      await save(tester, key, 'acilis-ayar-$l', ratio: 2);
      await tester.pumpWidget(const SizedBox());
    }
    L.lang = 'tr';
  });
}
