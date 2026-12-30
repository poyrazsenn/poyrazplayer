// 4.0'ın karşılama sayfası ve "Tüm yenilikler": kime ne zaman açılır, metinlerin simgesi ve çevirisi tam mı, her ekrana
// sığıyor mu. Ayarlar'daki satır hizası ve oynatıcıda bölüm şeridi açıkken altyazı da burada denenir.
// Çıktı: build/preview/yenilik-*.png, ayarlar*.png (.github/workflows/preview.yml)
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/hdr.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/l10n_de.dart';
import 'package:jellyplus/l10n_en.dart';
import 'package:jellyplus/licenses.dart';
import 'package:jellyplus/player.dart' show stripCue;
import 'package:jellyplus/settings.dart';
import 'package:jellyplus/update.dart';
import 'package:jellyplus/util.dart';
import 'package:jellyplus/version.dart';
import 'package:jellyplus/welcome.dart';
import 'package:jellyplus/whats_new.g.dart';
import 'package:shared_preferences/shared_preferences.dart';

final shotKey = GlobalKey();

Widget app(Widget home, {double scale = 1}) => RepaintBoundary(
      key: shotKey,
      child: CupertinoApp(
        key: UniqueKey(),
        debugShowCheckedModeBanner: false,
        theme: CupertinoThemeData(
          brightness: Brightness.dark,
          primaryColor: kAccent,
          scaffoldBackgroundColor: kBg,
          textTheme: const CupertinoTextThemeData(
            textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7)),
            navTitleTextStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -.4),
            navLargeTitleTextStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -.6),
            navActionTextStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 17, letterSpacing: -.4, color: kAccentDefault),
          ),
        ),
        builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: PadScale(child: w!)),
        home: home,
      ),
    );

/// Uygulamadaki gibi bir sayfanın üstüne açar
class Host extends StatelessWidget {
  final bool force;
  const Host({super.key, this.force = false});
  @override
  Widget build(BuildContext context) => CupertinoPageScaffold(
        child: Center(child: CupertinoButton(onPressed: () => showWhatsNew(context, force: force), child: const Text('AÇ'))),
      );
}

void view(WidgetTester t, Size s, {double top = 47, double bottom = 34}) {
  t.view.devicePixelRatio = 2;
  t.view.physicalSize = s * 2;
  t.view.padding = FakeViewPadding(top: top * 2, bottom: bottom * 2);
}

Future<void> shot(WidgetTester t, String name) => t.runAsync(() async {
      final img = await (shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
      final b = await img.toByteData(format: ui.ImageByteFormat.png);
      File('build/preview/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
    });

Future<void> prefs(Map<String, Object> v) async {
  final p = Api.I.prefs;
  await p.clear();
  for (final e in v.entries) {
    final x = e.value;
    x is bool ? await p.setBool(e.key, x) : await p.setString(e.key, '$x');
  }
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final tmp = Directory.systemTemp.createTempSync('yenilik');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    Directory('build/preview').createSync(recursive: true);
    final font = File('build/preview_font.ttf');
    if (font.existsSync()) {
      await (FontLoader('Onizleme')..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
    }
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')
          ..addFont(rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
        .load();
    SharedPreferences.setMockInitialValues({});
    await Api.I.init();
    Api.I.use(Account(url: 'http://127.0.0.1:9', uid: 'u', name: 'Deneme', token: 't'));
  });
  setUp(() => L.lang = 'tr');

  test('metinler: altı öne çıkan, simgeleri ve üç dilde karşılıkları var', () {
    expect(kBigVersion, '4.0');
    expect(kHighlights.length, 6);
    expect(newsCount, greaterThan(30));
    final rows = [...kHighlights, for (final (_, items, _) in kAllNews) ...items, ...kWhatsNew];
    expect([for (final x in rows) if (!newsIcons.containsKey(x[0])) x[0]], isEmpty, reason: 'simgesi yok');
    expect([for (final x in rows) if (x[1].isEmpty || x[2].isEmpty) x], isEmpty);
    final all = {
      kBigName,
      for (final x in rows) ...x.skip(1),
      for (final (name, _, note) in kAllNews) ...[name, if (note.isNotEmpty) note],
    };
    expect([for (final s in all) if (!kEn.containsKey(s)) s], isEmpty, reason: 'İngilizcesi yok');
    expect([for (final s in all) if (!kDe.containsKey(s)) s], isEmpty, reason: 'Almancası yok');
    // öne çıkan her özellik tam listede de olmalı
    for (final x in kHighlights) {
      expect(kAllNews.any((g) => g.$2.any((y) => y[1].startsWith(x[1]))), isTrue, reason: x[1]);
    }
  });

  test('yılbaşı satırı listede yalnızca kendi günlerinde durur', () {
    List<String> names(DateTime d) => [for (final (_, items, _) in newsOn(d)) ...items.map((x) => x[1])];
    final all = [for (final (_, items, _) in kAllNews) ...items.map((x) => x[1])];
    expect(names(DateTime(2026, 12, 24)), all);
    expect(names(DateTime(2027, 1, 3, 23, 59)), all);
    expect(names(DateTime(2027, 1, 4)), [for (final x in all) if (x != 'Yılbaşı animasyonu') x]);
    expect(names(DateTime(2027, 1, 20)).length, all.length - 1);
    expect(newsOn(DateTime(2027, 1, 20)).every((g) => g.$2.isNotEmpty), isTrue);
  });

  test('büyük harf Türkçeye göre', () {
    expect(upper('Bildirimler'), 'BİLDİRİMLER');
    expect(upper('Pazartesi, 28 Aralık'), 'PAZARTESİ, 28 ARALIK');
    L.lang = 'en';
    expect(upper('Notifications'), 'NOTIFICATIONS');
  });

  testWidgets('3.x\'ten gelene bir kez açılır, tam liste ve geri dönüş çalışır', (t) async {
    view(t, const Size(390, 844));
    await prefs({'seenver': '3.0.6', 'tour3': true});
    await t.pumpWidget(app(const Host()));
    await t.tap(find.text('AÇ'));
    await t.pumpAndSettle();
    expect(find.byType(BigNewsPage), findsOneWidget);
    expect(find.text('4.0’a hoş geldin'), findsOneWidget);
    await t.tap(find.text('Tüm yenilikler ($newsCount)'));
    await t.pumpAndSettle();
    expect(find.byType(AllNewsPage), findsOneWidget);
    expect(find.textContaining('$newsCount yenilik'), findsOneWidget);
    await t.drag(find.byType(CustomScrollView), const Offset(0, -9000));
    await t.pumpAndSettle();
    expect(find.text('Destekçi paketi').hitTestable(), findsOneWidget, reason: 'listenin sonuna inilebilmeli');
    await t.tap(find.text('Geri'));
    await t.pumpAndSettle();
    expect(find.byType(AllNewsPage), findsNothing);
    await t.tap(find.text('Devam'));
    await t.pumpAndSettle();
    expect(find.byType(BigNewsPage), findsNothing);
    expect(Api.I.prefs.getString('seenver'), kVersion);
    await t.tap(find.text('AÇ'));
    await t.pumpAndSettle();
    expect(find.byType(BigNewsPage), findsNothing, reason: 'ikinci kez açılmamalı');
  });

  testWidgets('uygulamayı yeni kurana açılmaz', (t) async {
    view(t, const Size(390, 844));
    await prefs({});
    await t.pumpWidget(app(const Host()));
    await t.tap(find.text('AÇ'));
    await t.pumpAndSettle();
    expect(find.byType(BigNewsPage), findsNothing);
    expect(find.text('Devam'), findsNothing);
    expect(Api.I.prefs.getString('seenver'), kVersion);
    expect(Api.I.prefs.getBool('tour4'), isTrue);
  });

  testWidgets('4.0\'ı görmüş olana yalnızca o sürümün yenilikleri; Ayarlar\'dan yeniden açılır', (t) async {
    view(t, const Size(390, 844));
    await prefs({'seenver': '4.0.0-beta.1', 'tour4': true});
    await t.pumpWidget(app(const Host()));
    await t.tap(find.text('AÇ'));
    await t.pumpAndSettle();
    expect(find.byType(BigNewsPage), findsNothing);
    if (kWhatsNew.isNotEmpty) {
      expect(find.text(kWhatsNew.first[1]), findsOneWidget);
      await shot(t, 'yenilik-kucuk');
      await t.tap(find.text('Devam'));
      await t.pumpAndSettle();
    }
    expect(find.text('Devam'), findsNothing);
    await t.pumpWidget(app(const Host(force: true)));
    await t.tap(find.text('AÇ'));
    await t.pumpAndSettle();
    expect(find.byType(BigNewsPage), findsOneWidget);
  });

  testWidgets('her ekranda ve dilde', (t) async {
    final turkish = RegExp('[ğışĞİŞ]');
    for (final (name, lang, size, top, bottom, scale) in [
      ('tr', 'tr', const Size(390, 844), 47.0, 34.0, 1.0),
      ('en', 'en', const Size(390, 844), 47.0, 34.0, 1.0),
      ('de', 'de', const Size(390, 844), 47.0, 34.0, 1.0),
      ('buyuk-tr', 'tr', const Size(440, 956), 62.0, 34.0, 1.0),
      ('se-tr', 'tr', const Size(375, 667), 20.0, 0.0, 1.0),
      ('se1-de', 'de', const Size(320, 568), 20.0, 0.0, 1.0),
      ('buyuk-yazi', 'tr', const Size(390, 844), 47.0, 34.0, 1.5),
      ('ipad', 'tr', const Size(820, 1180), 24.0, 20.0, 1.0),
      ('ipad-yatay-en', 'en', const Size(1180, 820), 24.0, 20.0, 1.0),
      ('ipad-mini-de', 'de', const Size(1133, 744), 24.0, 20.0, 1.0),
    ]) {
      debugPrint('· $name');
      L.lang = lang;
      view(t, size, top: top, bottom: bottom);
      await t.pumpWidget(app(const BigNewsPage(), scale: scale));
      await t.pumpAndSettle();
      await shot(t, 'yenilik-$name');
      final pos = t.state<ScrollableState>(find.byType(Scrollable).first).position;
      debugPrint('  kaydırma payı ${pos.maxScrollExtent}');
      if (size.width == 390 && scale == 1 || size.width > 700) {
        expect(pos.maxScrollExtent, 0, reason: '$name tek ekrana sığmalı');
      }
      final more = t.renderObject<RenderParagraph>(find.text(tf('Tüm yenilikler ({n})', {'n': newsCount})));
      expect(more.didExceedMaxLines, isFalse, reason: name);
      void check() {
        if (lang == 'tr') return;
        final left = [
          for (final w in t.widgetList<RichText>(find.byType(RichText, skipOffstage: false)))
            if (turkish.hasMatch(w.text.toPlainText())) w.text.toPlainText()
        ];
        expect(left, isEmpty, reason: '$name: Türkçe kalmış');
      }

      check();
      // tam liste baştan sona
      view(t, Size(size.width, 1500), top: top, bottom: bottom);
      await t.pumpWidget(app(const AllNewsPage(), scale: scale));
      await t.pumpAndSettle();
      final rest = t.state<ScrollableState>(find.byType(Scrollable).first).position.maxScrollExtent;
      view(t, Size(size.width, 1500 + (rest * PadScale.of(Size(size.width, 1500))).ceilToDouble()), top: top, bottom: bottom);
      await t.pumpAndSettle();
      expect(find.text(tx('Destekçi paketi')).hitTestable(), findsOneWidget);
      check();
      await shot(t, 'yenilik-tumu-$name');
    }
  });

  testWidgets('sırayla belirir, Hareketi Azalt açıksa hemen görünür', (t) async {
    view(t, const Size(390, 844));
    double seen(String s) =>
        t.widgetList<FadeTransition>(find.ancestor(of: find.text(s), matching: find.byType(FadeTransition))).fold(1.0, (a, f) => a * f.opacity.value);
    await t.pumpWidget(app(const BigNewsPage()));
    for (final (i, ms) in [350, 300, 300].indexed) {
      await t.pump(Duration(milliseconds: ms));
      await shot(t, 'yenilik-kare-${i + 1}');
      if (i == 0) expect(seen(kHighlights.first[1]), greaterThan(seen(kHighlights.last[1])));
    }
    await t.pumpAndSettle();
    expect(seen(kHighlights.last[1]), 1);
    await t.pumpWidget(MediaQuery(
      data: const MediaQueryData(disableAnimations: true, size: Size(390, 844)),
      child: CupertinoApp(useInheritedMediaQuery: true, home: const BigNewsPage()),
    ));
    await t.pump();
    expect(seen(kHighlights.last[1]), 1);
  });

  testWidgets('Ayarlar: değerler ve oklar sağda, Çıkış yap toplu', (t) async {
    for (final (name, lang, size) in [
      ('ayarlar', 'tr', const Size(390, 1750)),
      ('ayarlar-se1-de', 'de', const Size(320, 1900)),
      ('ayarlar-ipad', 'tr', const Size(820, 2150)),
    ]) {
      debugPrint('· $name');
      L.lang = lang;
      view(t, size);
      await prefs({});
      Hdr.supported = true; // iPhone'daki gibi: HDR satırı da görünsün
      await t.pumpWidget(app(const SettingsScreen()));
      await t.pump(const Duration(milliseconds: 600));
      expect(find.text(tx('HDR görüntü')), findsOneWidget);
      await shot(t, name);
      final right = [for (final e in find.byIcon(CupertinoIcons.chevron_right).evaluate()) t.getRect(find.byElementPredicate((x) => x == e)).right];
      expect(right.length, greaterThan(6));
      expect(right.every((x) => (x - (size.width - 30 * PadScale.of(size))).abs() < 1), isTrue, reason: '$name oklar: $right');
      final out = t.getSize(find.ancestor(of: find.text(tx('Çıkış yap')), matching: find.byType(Container)).first);
      expect(out.width, lessThan(240));
      expect(out.height, closeTo(44, .1));
    }
    // yenilikler satırı 4.0 sayfasını açar
    L.lang = 'tr';
    view(t, const Size(390, 1750));
    await t.pumpWidget(app(const SettingsScreen()));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('Bu sürümdeki yenilikler'));
    await t.pumpAndSettle();
    expect(find.byType(BigNewsPage), findsOneWidget);
  });

  testWidgets('Açık kaynak lisansları: oynatıcının kütüphaneleri listede, metin açılır', (t) async {
    L.lang = 'tr';
    view(t, const Size(390, 1750));
    await prefs({});
    registerLicenses();
    await t.pumpWidget(app(const SettingsScreen()));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('Açık kaynak lisansları'));
    for (var i = 0; i < 40 && find.text('FFmpeg').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.pump(const Duration(seconds: 1));
    await shot(t, 'lisanslar');
    for (final n in ['FFmpeg', 'dav1d', 'FreeType']) {
      expect(find.text(n), findsOneWidget, reason: n);
    }
    await t.ensureVisible(find.text('FFmpeg'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('FFmpeg'));
    await t.pumpAndSettle();
    expect(find.textContaining('LESSER GENERAL PUBLIC LICENSE'), findsWidgets);
    await shot(t, 'lisans-metin');
  });

  testWidgets('oynatıcı: bölüm şeridi açıkken altyazı boşluğa sığar', (t) async {
    view(t, const Size(844, 390), top: 0, bottom: 21);
    for (final (h, size) in [(62.0, 1.0), (62.0, 1.6), (40.0, 1.3), (160.0, 1.0)]) {
      await Api.I.prefs.setDouble('subsize', size);
      await t.pumpWidget(app(Center(
          child: SizedBox(
              key: const ValueKey('alan'), width: 760, height: h, child: stripCue('İki satırlık bir altyazı,\nşeridin arkasında kalmamalı.')))));
      await t.pump();
      final box = t.getRect(find.byKey(const ValueKey('alan'))), text = t.getRect(find.textContaining('şeridin'));
      expect(text.top >= box.top - .5 && text.bottom <= box.bottom + .5, isTrue, reason: '$h/$size: $text, alan $box');
      expect((text.bottom - box.bottom).abs(), lessThan(1), reason: 'boşluğun altında durmalı');
    }
  });
}
