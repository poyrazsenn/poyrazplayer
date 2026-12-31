// App Store ekran görüntülerinin içi: gerçek uygulama ekranları, sahte Jellyfin + Seerr sunucusu, uydurma yapımlar.
// Çıktı: build/store/<dil>/<cihaz>-<ekran>.png (.github/workflows/store_shots.yml); çerçeve tool/store/frame.py'de.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/explore.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/main.dart';
import 'package:jellyplus/nav.dart';
import 'package:jellyplus/profiles.dart';
import 'package:jellyplus/search.dart';
import 'package:jellyplus/seerr.dart';
import 'package:jellyplus/splash.dart';
import 'package:jellyplus/supporter.dart';
import 'package:jellyplus/util.dart';
import 'package:jellyplus/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

const names = {
  'kuzey': ['North Ridge', 'Kuzey Hattı', 'Nordgrat'],
  'tuz': ['Salt and Stone', 'Tuz ve Taş', 'Salz und Stein'],
  'liman': ['Quiet Harbor', 'Sessiz Liman', 'Stiller Hafen'],
  'tren': ['The 2:40 Train', '02.40 Treni', 'Der Zug um 2:40'],
  'mavi': ['Blue Hour Radio', 'Mavi Saat Radyosu', 'Radio Blaue Stunde'],
  'vagon': ['The Red Corridor', 'Kırmızı Koridor', 'Der rote Gang'],
  'kar': ['Snowbound Road', 'Karlı Yol', 'Verschneite Straße'],
  'fener': ['The Lantern Keeper', 'Fener Bekçisi', 'Der Lichtwärter'],
  'gecit': ['Above the Pass', 'Geçidin Üstü', 'Über dem Pass'],
  'orman': ['Violet Woods', 'Mor Orman', 'Violetter Wald'],
  'oda': ['The Green Room', 'Yeşil Oda', 'Das grüne Zimmer'],
  'kor': ['Ember Coast', 'Kor Kıyısı', 'Küste aus Glut'],
};
const shows = {'kuzey', 'liman', 'kar', 'orman', 'mavi'};
const own = {'kuzey', 'tuz', 'liman', 'tren', 'mavi', 'vagon', 'kar'};
const mystery = ['Mystery', 'Gizem', 'Mystery'], thriller = ['Thriller', 'Gerilim', 'Thriller'], drama = ['Drama', 'Dram', 'Drama'];
const plot = [
  'The last keeper of a storm-worn lighthouse finds a signal in the fog that should have stopped forty years ago.',
  'Fırtınaların yıprattığı bir fenerin son bekçisi, siste kırk yıl önce susmuş olması gereken bir işaret görür.',
  'Der letzte Wärter eines sturmgepeitschten Leuchtturms entdeckt im Nebel ein Signal, das seit vierzig Jahren verstummt sein sollte.',
];

int get li => L.lang == 'tr' ? 1 : L.lang == 'de' ? 2 : 0;
String name(String k) => names[k]![li];
int tmdb(String k) => 1000 + names.keys.toList().indexOf(k);
String key(int id) => names.keys.elementAt(id - 1000);

J item(String k, {double pct = 0}) => {
      'Id': k,
      'Name': name(k),
      'Type': shows.contains(k) ? 'Series' : 'Movie',
      'ProductionYear': 2026,
      'Genres': [(shows.contains(k) ? mystery : thriller)[li]],
      'RunTimeTicks': shows.contains(k) ? null : 111 * 60 * 10000000,
      'ProviderIds': {'Tmdb': '${tmdb(k)}'},
      'ImageTags': {'Primary': 'a', 'Logo': 'a'},
      'BackdropImageTags': ['a'],
      'DateCreated': DateTime.now().subtract(const Duration(days: 1)).toUtc().toIso8601String(),
      'UserData': {'PlayedPercentage': pct, 'PlaybackPositionTicks': (111 * 60 * 10000000 * pct / 100).round()},
    };

J episode(String k, int s, int e, double pct) => {
      'Id': '$k-ep',
      'Type': 'Episode',
      'Name': name(k),
      'SeriesName': name(k),
      'SeriesId': k,
      'SeriesPrimaryImageTag': 'a',
      'ParentIndexNumber': s,
      'IndexNumber': e,
      'RunTimeTicks': 46 * 60 * 10000000,
      'ImageTags': <String, String>{},
      'ParentBackdropItemId': k,
      'ParentBackdropImageTags': ['a'],
      'ParentLogoItemId': k,
      'ParentLogoImageTag': 'a',
      'UserData': {'PlayedPercentage': pct, 'PlaybackPositionTicks': (46 * 60 * 10000000 * pct / 100).round()},
    };

J seerr(String k) {
  final tv = shows.contains(k);
  return {
    'mediaType': tv ? 'tv' : 'movie',
    'id': tmdb(k),
    tv ? 'name' : 'title': name(k),
    tv ? 'firstAirDate' : 'releaseDate': '2026-0${1 + tmdb(k) % 9}-14',
    'posterPath': '/$k-p.jpg',
    'backdropPath': '/$k-l.jpg',
    'voteAverage': 7.2 + (tmdb(k) % 7) / 5,
    if (own.contains(k)) 'mediaInfo': {'status': 5, 'tmdbId': tmdb(k)},
    if (k == 'orman') 'mediaInfo': {'status': 3, 'tmdbId': tmdb(k)},
  };
}

bool hit(String k, String? q) => name(k).toLowerCase().contains('$q'.toLowerCase());

Object? answer(Uri u) {
  final p = u.path, q = u.queryParameters;
  if (p.startsWith('/api/v1/')) {
    final s = p.substring(8);
    List<J> l(List<String> k) => k.map(seerr).toList();
    if (s.startsWith('discover/')) {
      if ((q['page'] ?? '1') != '1') return {'results': [], 'totalPages': 1};
      return {
        'totalPages': 1,
        'results': switch (s) {
          'discover/trending' => l(['fener', 'orman', 'tuz', 'kor', 'kuzey', 'oda', 'liman', 'gecit', 'mavi', 'vagon', 'kar', 'tren']),
          'discover/movies' => l(['oda', 'vagon', 'gecit', 'tren', 'kor', 'tuz', 'fener']),
          'discover/tv' => l(['liman', 'kar', 'orman', 'mavi', 'kuzey']),
          _ => l(s.contains('tv') ? ['orman', 'kar'] : ['kor', 'gecit', 'oda']),
        },
      };
    }
    if (s == 'search') return {'results': l([for (final k in ['fener', 'kor', 'oda', 'gecit', 'orman']) if (hit(k, q['query'])) k])};
    if (s == 'request') {
      String day(int n) => DateTime.utc(2026, 12, 20 - n).toIso8601String();
      J r(String k, int st, int media, int n, [List<J>? dl]) => {
            'id': n + 1,
            'type': shows.contains(k) ? 'tv' : 'movie',
            'status': st,
            'createdAt': day(n),
            'media': {'tmdbId': tmdb(k), 'mediaType': shows.contains(k) ? 'tv' : 'movie', 'status': media, 'downloadStatus': dl ?? []},
          };
      return {
        'results': [
          r('fener', 1, 2, 0),
          r('orman', 2, 3, 1, [
            {'size': 100, 'sizeLeft': 36}
          ]),
          r('kor', 2, 3, 2),
          r('liman', 2, 5, 5),
          r('vagon', 2, 5, 8),
          r('kar', 2, 4, 9),
          r('mavi', 2, 5, 12),
        ]
      };
    }
    final m = RegExp(r'^(movie|tv)/(\d+)$').firstMatch(s);
    if (m != null) {
      final k = key(int.parse(m[2]!));
      return {
        ...seerr(k),
        'genres': [
          {'name': mystery[li]},
          {'name': drama[li]}
        ],
        'runtime': 118,
        'overview': plot[li],
        'relatedVideos': [
          {'type': 'Trailer', 'url': 'https://www.youtube.com/watch?v=xxxxxxxxxxx'}
        ],
      };
    }
    return {'results': []};
  }
  if (p.endsWith('/Items/Resume')) return {'Items': [episode('kuzey', 2, 4, 52), item('tren', pct: 64), episode('kar', 1, 1, 18)]};
  if (p.endsWith('/Views')) {
    return {
      'Items': [
        {'Id': 'lf', 'Name': const ['Movies', 'Filmler', 'Filme'][li], 'CollectionType': 'movies'},
        {'Id': 'ld', 'Name': const ['Shows', 'Diziler', 'Serien'][li], 'CollectionType': 'tvshows'}
      ]
    };
  }
  if (p.endsWith('/Items/Latest')) return [for (final k in q['ParentId'] == 'lf' ? ['vagon', 'tuz', 'tren'] : ['liman', 'kar', 'mavi']) item(k)];
  if (p == '/PoyrazTema/Announce/Upcoming') return [];
  if (p.endsWith('/Items')) {
    if (q['searchTerm'] != null) return {'Items': [for (final k in own) if (hit(k, q['searchTerm'])) item(k)]};
    // "Kim izliyor?" ekranının afişleri: bugün eklenen en başta, arkasında arşiv
    if (q['IncludeItemTypes'] == 'Movie' && q['SortBy'] == 'DateCreated') return {'Items': [item('tuz')..['Id'] = 'tuzust'..['DateCreated'] = DateTime.now().toUtc().toIso8601String()]};
    if (q['IncludeItemTypes'] == 'Movie' && q['SortBy'] == 'Random') return {'Items': [for (final k in ['liman', 'vagon', 'kar', 'mavi', 'kuzey', 'tren']) item(k)]};
    if (q['SortBy'] == 'Random') return {'Items': [for (final k in ['tuz', 'liman', 'vagon', 'kuzey', 'kar']) item(k)]};
    if (q['Ids'] != null) return {'Items': [for (final k in q['Ids']!.split(',')) if (names.containsKey(k)) item(k)]};
    if ('${q['Fields']}'.contains('OriginalTitle')) return {'Items': [for (final k in own) item(k)]};
  }
  return {'Items': []};
}

ImageProvider? fakeImage(String url) {
  final u = Uri.parse(url), s = u.pathSegments;
  String f;
  if (u.host == 'image.tmdb.org') {
    f = s.last;
  } else {
    if (s.length < 4 || s[0] != 'Items') return null;
    f = '${s[1].split('-').first}-${s[3] == 'Logo' ? 'logo.png' : s[3] == 'Primary' ? 'p.jpg' : 'l.jpg'}';
  }
  final file = File('build/storeimg/${f.endsWith('-l.jpg') ? '' : '${L.lang}/'}$f');
  return file.existsSync() ? FileImage(file) : null;
}

void main() {
  testWidgets('App Store ekranları', (tester) async {
    HttpOverrides.global = null;
    late HttpServer srv;
    final tmp = Directory.systemTemp.createTempSync('magaza');
    final msg = tester.binding.defaultBinaryMessenger;
    msg.setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    msg.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['wifi']);
    msg.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity_status'), (_) async => null);
    await tester.runAsync(() async {
      srv = await HttpServer.bind('127.0.0.1', 0);
      srv.listen((r) async {
        await r.drain<void>();
        // oturum bilgisi yok: açılıştaki güncelleme/bildirim adımları başlamaz
        final me = r.uri.path == '/Users/Me' || r.uri.path == '/Users/u';
        if (me) r.response.statusCode = 404;
        r.response.headers.contentType = ContentType.json;
        r.response.write(me ? '{}' : jsonEncode(answer(r.uri)));
        await r.response.close();
      });
      await (FontLoader('Onizleme')..addFont(Future.value(ByteData.sublistView(File('build/fonts/Inter.ttf').readAsBytesSync())))).load();
      await (FontLoader('packages/cupertino_icons/CupertinoIcons')
            ..addFont(rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
          .load();
      final url = 'http://127.0.0.1:${srv.port}';
      SharedPreferences.setMockInitialValues({'seerr': url, 'seerrkey': 'x', 'lang': 'en'});
      await Api.I.init();
      await L.init(Api.I.prefs);
      Api.I.use(Account(url: url, uid: 'u', name: 'Mia', token: 't'));
      await Supporter.I.init();
    });
    debugNetImage = fakeImage;

    final root = GlobalKey();
    Future<void> settle([int n = 24]) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    Future<void> save(String name) => tester.runAsync(() async {
          final img = await (root.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: tester.view.devicePixelRatio);
          final b = await img.toByteData(format: ui.ImageByteFormat.png);
          File('build/store/${L.lang}/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(b!.buffer.asUint8List());
          debugPrint('· ${L.lang} $name');
        });

    for (final lang in ['en', 'tr', 'de']) {
      L.lang = lang;
      for (final (dev, size, dpr, top) in [('iphone', const Size(390, 844), 3.0, 47.0), ('ipad', const Size(1032, 1376), 2.0, 24.0)]) {
        tester.view.devicePixelRatio = dpr;
        tester.view.physicalSize = size * dpr;
        tester.view.padding = FakeViewPadding(top: top * dpr, bottom: (dev == 'iphone' ? 34 : 20) * dpr);
        await tester.pumpWidget(RepaintBoundary(
          key: root,
          child: CupertinoApp(
            key: ValueKey('$lang$dev'),
            debugShowCheckedModeBanner: false,
            builder: (_, w) => PadScale(child: w!),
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
            home: const Shell(),
          ),
        ));
        await settle(30);
        await save('$dev-home');
        if (dev == 'iphone') {
          await tester.drag(find.byType(CustomScrollView).first, const Offset(0, -648));
          await settle(8);
          await save('$dev-top10');
        }

        tabBus.value = 5;
        await settle(30);
        await save('$dev-explore');
        final ctx = tester.element(find.byType(ExploreScreen));
        openSeerr(ctx, seerr('fener'));
        await settle();
        await save('$dev-request');
        Navigator.of(ctx).pop();
        await settle(12);
        Navigator.of(ctx).push(CupertinoPageRoute<void>(builder: (_) => const RequestsScreen()));
        await settle();
        await save('$dev-status');

        tabBus.value = 1;
        await settle(8);
        await tester.enterText(find.descendant(of: find.byType(SearchScreen), matching: find.byType(EditableText)), const ['the', 'or', 'de'][li]);
        await settle(24);
        FocusManager.instance.primaryFocus?.unfocus();
        await settle(6);
        await save('$dev-search');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 25));

        // "Kim izliyor?": öndeki afiş yerine otursun diye halka biraz döndürülür
        await tester.runAsync(() async {
          await Api.I.prefs.remove('wall');
          await Api.I.saveAccounts([
            for (final (i, n) in [['Mia', 'Leo', 'Ava'], ['Mina', 'Can', 'Defne'], ['Mia', 'Leon', 'Emma']][li].indexed)
              Account(url: Api.I.url, uid: i == 0 ? 'u' : 'u$i', name: n, token: 't')
          ]);
        });
        await tester.pumpWidget(RepaintBoundary(
          key: root,
          child: CupertinoApp(
            key: ValueKey('$lang$dev-who'),
            debugShowCheckedModeBanner: false,
            builder: (_, w) => PadScale(child: w!),
            theme: CupertinoThemeData(
              brightness: Brightness.dark,
              primaryColor: kAccent,
              scaffoldBackgroundColor: kBg,
              textTheme: const CupertinoTextThemeData(
                textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7)),
              ),
            ),
            home: const ProfilesScreen(),
          ),
        ));
        await settle(30);
        await tester.pump(const Duration(seconds: 9)); // açılış animasyonunu bekleme sınırı
        for (var i = 0; i < 46; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        await save('$dev-who');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 25));

        // açılış animasyonu: ışığın patladığı an
        const ses = MethodChannel('poyraz_push');
        msg.setMockMethodCallHandler(ses, (c) async => c.method == 'splashPrep' ? true : null);
        final sp = kSplashes.first;
        await tester.pumpWidget(RepaintBoundary(
          key: root,
          child: CupertinoApp(
            key: ValueKey('$lang$dev-splash'),
            debugShowCheckedModeBanner: false,
            theme: CupertinoThemeData(brightness: Brightness.dark, scaffoldBackgroundColor: kBg),
            home: SplashView(style: sp, onDone: () {}),
          ),
        ));
        for (var i = 0; i < 14; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump();
        }
        await tester.pump(Duration(milliseconds: (sp.hit * 1000).round() + 60));
        await save('$dev-splash');
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
        msg.setMockMethodCallHandler(ses, null);
      }
    }
    debugNetImage = null;
    await tester.runAsync(() => srv.close(force: true));
  }, timeout: const Timeout(Duration(minutes: 8)));
}
