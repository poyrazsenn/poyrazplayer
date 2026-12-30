// Bütün ekranlar iPad boyutlarında: görüntüler build/ipad/<aygıt>/, taşan bir yer varsa deneme düşer.
// flutter test test/ipad_test.dart
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/detail.dart';
import 'package:jellyplus/discover.dart';
import 'package:jellyplus/explore.dart';
import 'package:jellyplus/guest.dart';
import 'package:jellyplus/hdr.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/library.dart';
import 'package:jellyplus/main.dart';
import 'package:jellyplus/nav.dart';
import 'package:jellyplus/notifications.dart';
import 'package:jellyplus/person.dart';
import 'package:jellyplus/preview.dart';
import 'package:jellyplus/remote.dart';
import 'package:jellyplus/search.dart';
import 'package:jellyplus/seerr.dart';
import 'package:jellyplus/settings.dart';
import 'package:jellyplus/splash.dart';
import 'package:jellyplus/supporter.dart';
import 'package:jellyplus/together.dart';
import 'package:jellyplus/util.dart';
import 'package:jellyplus/welcome.dart';
import 'package:jellyplus/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'home_preview_test.dart' as sahte;

const boy = {
  '11-dikey': Size(820, 1180),
  '11-yatay': Size(1180, 820),
  '13-dikey': Size(1032, 1376),
  '13-yatay': Size(1376, 1032),
  'mini-dikey': Size(744, 1133),
};

void main() {
  test('ölçek: iPhone ve dar pencere aynı kalır, iPad ekranla büyür', () {
    for (final s in const [Size(390, 844), Size(956, 440), Size(507, 1180), Size(1180, 600)]) {
      expect(PadScale.of(s), 1, reason: '$s');
    }
    expect(PadScale.of(const Size(744, 1133)), 1.1);
    expect(PadScale.of(const Size(1180, 820)), closeTo(1.18, .001));
    expect(PadScale.of(const Size(1032, 1376)), 1.3);
    for (final s in boy.values) {
      final w = s.width / PadScale.of(s);
      expect(w > kWide, isTrue, reason: '$s üst çubuklu düzen');
      expect(w >= kSplit, s.width > s.height, reason: '$s iki sütun yalnız yatayda');
    }
  });

  testWidgets('iPad ekranları', (t) async {
    HttpOverrides.global = null;
    late HttpServer srv;
    final tmp = Directory.systemTemp.createTempSync('ipad');
    final msg = t.binding.defaultBinaryMessenger;
    msg.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    msg.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['wifi']);
    msg.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity_status'), (_) async => null);
    await t.runAsync(() async {
      srv = await HttpServer.bind('127.0.0.1', 0);
      srv.listen((r) async {
        await r.drain<void>();
        r.response.headers.contentType = ContentType.json;
        r.response.write(jsonEncode(cevap(r.uri)));
        await r.response.close();
      });
      final font = File('build/preview_font.ttf');
      if (font.existsSync()) await (FontLoader('Onizleme')..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
      await (FontLoader('packages/cupertino_icons/CupertinoIcons')..addFont(rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
          .load();
      final url = 'http://127.0.0.1:${srv.port}';
      SharedPreferences.setMockInitialValues({'seerr': url, 'seerrkey': 'x', 'lang': 'tr', 'homeTheme': 'cam', 'tour4': true});
      await Api.I.init();
      await L.init(Api.I.prefs);
      Api.I.use(Account(url: url, uid: 'u', name: 'Deneme', token: 't'));
      await Supporter.I.init();
      Notes.I.start(); // 15 dakikalık sayacı gerçek saatte kurulsun, denemenin sonunda asılı kalmasın
    });
    sahte.fullDetail = true;
    debugNetImage = sahte.fakeImage;
    Hdr.supported = true;

    final bad = <String>[];
    var now = '';
    final old = FlutterError.onError;
    FlutterError.onError = (d) {
      final s = '${d.exception}'.split('\n').first;
      if (s.contains('overflowed') || s.contains('RenderFlex')) {
        bad.add('$now: $s ${d.context ?? ''}');
      } else {
        debugPrint('! $now: $s');
      }
    };

    final root = GlobalKey();
    Future<void> settle([int n = 12]) async {
      for (var i = 0; i < n; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 35)));
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    for (final (dev, size) in [for (final e in boy.entries) (e.key, e.value)]) {
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = size * 2;
      t.view.padding = const FakeViewPadding(top: 48, bottom: 40);
      Future<void> save(String name) async {
        now = '$dev/$name';
        await t.runAsync(() async {
          final img = await (root.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1);
          final b = await img.toByteData(format: ui.ImageByteFormat.png);
          File('build/ipad/$dev/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(b!.buffer.asUint8List());
        });
      }

      Widget app(String k, Widget home) => RepaintBoundary(
            key: root,
            child: CupertinoApp(
              key: ValueKey('$dev$k'),
              debugShowCheckedModeBanner: false,
              theme: CupertinoThemeData(
                brightness: Brightness.dark,
                primaryColor: kAccent,
                scaffoldBackgroundColor: kBg,
                textTheme: CupertinoTextThemeData(
                  textStyle: const TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7)),
                  navTitleTextStyle: const TextStyle(fontFamily: 'Onizleme', fontSize: 17, fontWeight: FontWeight.w600, color: Color(0xFFF5F5F7)),
                  navLargeTitleTextStyle:
                      const TextStyle(fontFamily: 'Onizleme', fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -.8, color: Color(0xFFF5F5F7)),
                  navActionTextStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 17, color: kAccent),
                ),
              ),
              builder: (_, w) => IconTheme(data: const IconThemeData(color: Color(0xFFF5F5F7)), child: PadScale(child: w!)),
              home: home,
            ),
          );

      now = '$dev/ana';
      for (final th in ['akis', 'bugun', 'vitrin', 'cam']) {
        await t.runAsync(() => Supporter.I.setHome(th));
        now = '$dev/ana-$th';
        await t.pumpWidget(app(th, const Shell()));
        await settle(24);
        await save('ana-$th');
        if (th != 'cam') {
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 25));
        }
      }
      for (final (tab, name) in [(5, 'kesfet'), (2, 'listem'), (3, 'indirilenler'), (4, 'ayarlar'), (1, 'ara')]) {
        now = '$dev/$name';
        tabBus.value = tab;
        await settle(20);
        await save(name);
      }
      now = '$dev/ara-sonuc';
      await t.enterText(find.descendant(of: find.byType(SearchScreen), matching: find.byType(EditableText)), 'a');
      await settle(24);
      FocusManager.instance.primaryFocus?.unfocus();
      await save('ara-sonuc');
      // ayarların alt sayfaları, listeden dokunarak
      tabBus.value = 4;
      await settle(6);
      for (final (label, name) in [
        ('Altyazı görünümü', 'altyazi'),
        ('Ses kanalları', 'ses'),
        ('Fragmanları otomatik oynat', 'fragman'),
        ('Seerr', 'seerr-ayar'),
      ]) {
        now = '$dev/$name';
        final f = find.descendant(of: find.byType(SettingsScreen), matching: find.text(tx(label)));
        await t.ensureVisible(f.first);
        await settle(3);
        await t.tap(f.first, warnIfMissed: false);
        await settle(14);
        await save(name);
        Navigator.of(t.element(find.byType(SettingsScreen, skipOffstage: false))).popUntil((r) => r.isFirst);
        await settle(12);
      }
      tabBus.value = 0;
      await settle(6);
      final ctx = t.element(find.byType(Shell));
      final inner = keysOf(t);
      for (final (name, page) in <(String, Widget)>[
        ('film', const DetailScreen(id: 'tren')),
        ('dizi', const DetailScreen(id: 'kuzey')),
        ('kutuphane', const LibraryScreen(title: 'Filmler', extra: '&IncludeItemTypes=Movie')),
        ('kisi', const PersonScreen(id: 'tuz', name: 'Tuz ve Taş')),
        ('takvim', const UpcomingScreen()),
        ('koleksiyon', const CollectionScreen(id: 'tuz')),
        ('iste', const SeerrDetailScreen(type: 'tv', id: '8')),
        ('isteklerim', const RequestsScreen()),
        ('bildirimler', const NotificationsScreen()),
        ('destekci', const SupporterScreen()),
        ('acilis-sec', const SplashScreen()),
        ('birlikte', const TogetherScreen()),
        ('misafir', const GuestScreen()),
        ('kumanda', const RemoteScreen()),
      ]) {
        now = '$dev/$name';
        inner.push(CupertinoPageRoute<void>(builder: (_) => page));
        await settle(22);
        await save(name);
        inner.popUntil((r) => r.isFirst);
        await settle(10);
      }
      now = '$dev/basili';
      showPreview(inner.context, sahte.item('tren', pct: 64));
      await settle(14);
      await save('basili');
      Navigator.of(ctx, rootNavigator: true).popUntil((r) => r.isFirst);
      await settle(8);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 25));

      now = '$dev/giris';
      await t.pumpWidget(app('giris', const LoginScreen()));
      await settle();
      await save('giris');
      now = '$dev/yenilik';
      await t.pumpWidget(app('yenilik', const BigNewsPage()));
      await settle(50);
      await save('yenilik');
      await t.pumpWidget(app('tumu', const AllNewsPage()));
      await settle();
      await save('yenilik-tumu');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 25));
    }
    FlutterError.onError = old;
    sahte.fullDetail = false;
    debugNetImage = null;
    await t.runAsync(() => srv.close(force: true));
    expect(bad, isEmpty, reason: bad.toSet().join('\n'));
  }, timeout: const Timeout(Duration(minutes: 14)));
}

const _hepsi = ['tren', 'tuz', 'vagon', 'mavi', 'kuzey', 'liman', 'kar'];

/// Dolu sayfalar: arama, kütüphane, istekler, benzerler, koleksiyon
Object? cevap(Uri u) {
  final p = u.path, q = u.queryParameters;
  List<J> cok(int n) => [for (var i = 0; i < n; i++) sahte.item(_hepsi[i % _hepsi.length])];
  if (p.startsWith('/api/v1/request')) {
    return {
      'results': [
        for (var i = 0; i < 7; i++)
          {
            'id': i + 1,
            'type': 'tv',
            'status': i == 0 ? 1 : 2,
            'createdAt': '2026-12-2${7 - i}T10:00:00Z',
            'media': {
              'tmdbId': 8,
              'mediaType': 'tv',
              'status': [2, 3, 5, 5, 4, 5, 5][i],
              'downloadStatus': [if (i == 1) {'size': 100, 'sizeLeft': 36}]
            },
          }
      ]
    };
  }
  if (p == '/api/v1/search') return {'results': [for (var i = 0; i < 6; i++) sahte.seerr(i.isEven ? 'tv' : 'movie', i + 1)]};
  if (p.endsWith('/Similar')) return {'Items': cok(9)};
  if (p.endsWith('/Items')) {
    if (q['searchTerm'] != null) return {'Items': cok(8)};
    if (q['ParentId'] == 'tuz' || q['PersonIds'] != null) return {'Items': cok(7)};
    if (q['StartIndex'] != null || q['SortBy'] == 'SortName' || q['Filters'] == 'IsFavorite') return {'Items': cok(17), 'TotalRecordCount': 17};
  }
  if (p.endsWith('/Genres')) return {'Items': [for (final g in ['Aksiyon', 'Animasyon', 'Bilim Kurgu', 'Dram', 'Gerilim', 'Gizem', 'Komedi', 'Korku']) {'Name': g, 'Id': g}]};
  return sahte.answer(u);
}

/// Ana sayfa sekmesinin gezgini
NavigatorState keysOf(WidgetTester t) =>
    t.state<NavigatorState>(find.descendant(of: find.byType(Shell), matching: find.byType(Navigator, skipOffstage: false), skipOffstage: false).first);
