// Ana ekran düzenlerini sahte bir Jellyfin + Seerr sunucusuyla çizer, ekran görüntüsü alır.
// Yapımlar ve görseller uydurmadır. Çıktı: build/preview/*.png (.github/workflows/preview.yml)
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyplus/announce.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/detail.dart';
import 'package:jellyplus/discover.dart';
import 'package:jellyplus/explore.dart';
import 'package:jellyplus/home.dart';
import 'package:jellyplus/home_themes.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/library.dart';
import 'package:jellyplus/profiles.dart';
import 'package:jellyplus/supporter.dart';
import 'package:jellyplus/util.dart';
import 'package:jellyplus/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

const names = {
  'kuzey': 'Kuzey Hattı',
  'tuz': 'Tuz ve Taş',
  'liman': 'Sessiz Liman',
  'tren': 'Gece Treni',
  'mavi': 'Mavi Saat',
  'vagon': 'Son Vagon',
  'kar': 'Kar Yolu',
  'fener': 'Eski Fener',
};
const series = {'kuzey', 'liman', 'kar'};
const logos = {'kuzey', 'liman'};

J item(String k, {int days = 3, double pct = 0}) => {
      'Id': k,
      'Name': names[k],
      'Type': series.contains(k) ? 'Series' : 'Movie',
      'ProductionYear': 2026,
      'Genres': [series.contains(k) ? 'Gizem' : 'Gerilim'],
      'RunTimeTicks': series.contains(k) ? null : 111 * 60 * 10000000,
      'ProviderIds': {'Tmdb': '${1000 + names.keys.toList().indexOf(k)}'},
      'ImageTags': {'Primary': 'a', if (logos.contains(k)) 'Logo': 'a'},
      'BackdropImageTags': ['a'],
      'DateCreated': DateTime.now().subtract(Duration(days: days)).toUtc().toIso8601String(),
      'UserData': {'PlayedPercentage': pct, 'PlaybackPositionTicks': (111 * 60 * 10000000 * pct / 100).round(), 'IsFavorite': k == 'tuz'},
    };

J episode(String k, int s, int e, String name, double pct) => {
      'Id': '$k-ep',
      'Type': 'Episode',
      'Name': name,
      'SeriesName': names[k],
      'SeriesId': k,
      'SeriesPrimaryImageTag': 'a',
      'ParentIndexNumber': s,
      'IndexNumber': e,
      'RunTimeTicks': 46 * 60 * 10000000,
      'ImageTags': <String, String>{},
      'ParentBackdropItemId': k,
      'ParentBackdropImageTags': ['a'],
      if (logos.contains(k)) 'ParentLogoItemId': k,
      if (logos.contains(k)) 'ParentLogoImageTag': 'a',
      'UserData': {'PlayedPercentage': pct, 'PlaybackPositionTicks': (46 * 60 * 10000000 * pct / 100).round()},
    };

/// Günün listesi: 7 dizi, 5 film; eksikler popülerlerden tamamlanmalı
J seerr(String kind, int i) {
  final k = names.keys.elementAt(i % names.length);
  final own = i < names.length && series.contains(k) == (kind == 'tv');
  final d = '2026-0${1 + i % 9}-10';
  return {
    'mediaType': kind,
    'id': own ? 1000 + i : (kind == 'tv' ? 5000 : 7000) + i,
    kind == 'tv' ? 'name' : 'title': own ? names[k] : '${names[k]} ${i + 2}',
    kind == 'tv' ? 'firstAirDate' : 'releaseDate': d,
    'posterPath': '/$k-p.jpg',
    'backdropPath': '/$k-l.jpg',
    if (i == 4) 'mediaInfo': {'status': 3},
  };
}

/// Bugün eklenen film var mı
bool freshToday = false;

/// Kütüphaneye uzun süredir bir şey eklenmemiş
bool stale = false;

/// Duyurulan bir film bugün açıldı mı
bool releasedToday = false;

/// Detay sayfasında bütün düğmeler: fragman, yarım kalmış film, bölümlü dizi
bool fullDetail = false;

/// Sunucu bu adreslere hata versin (yenileme sırasında kopma)
bool Function(Uri)? broken;

/// Özel bölümü de olan dizi: 1. sezon izlendi, 2. sezonun 2. bölümü yarım
List<J> kuzeyEps() => [
      for (final (s, e, n, seen, pct) in [
        (0, 1, 'Kamera arkası', false, 0.0),
        (1, 1, 'Hat', true, 0.0),
        (1, 2, 'Makas', true, 0.0),
        (2, 1, 'Kar', true, 0.0),
        (2, 2, 'Tipi', false, 52.0),
        (2, 3, 'İstasyon', false, 0.0),
      ])
        episode('kuzey', s, e, n, pct)
          ..addAll({'Id': 'kuzey-s${s}e$e', 'Overview': 'Bölümün kısa özeti.'})
          ..['UserData'] = {
            'Played': seen,
            'PlayedPercentage': pct,
            'PlaybackPositionTicks': (46 * 60 * 10000000 * pct / 100).round(),
            if (seen || pct > 0) 'LastPlayedDate': '2026-12-${10 + s}T2$e:00:00Z',
          },
    ];

Object? answer(Uri u) {
  final p = u.path, q = u.queryParameters;
  if (p.startsWith('/api/v1/discover/')) {
    final page = int.parse(q['page'] ?? '1');
    if (p.endsWith('trending')) {
      return {
        'results': page > 1
            ? []
            : [
                for (var i = 0; i < 7; i++) ...[seerr('tv', i), if (i < 5) seerr('movie', i)],
                {'mediaType': 'person', 'id': 1}
              ]
      };
    }
    final tv = p.endsWith('/tv');
    return {
      'totalPages': 1,
      'results': [for (var i = 0; i < 20; i++) seerr(tv ? 'tv' : 'movie', i)..remove('mediaType')]
    };
  }
  if (p == '/api/v1/tv/8') {
    return {
      'id': 8,
      'name': 'Kar Yolu',
      'overview': 'Kapanan dağ yolunda mahsur kalan bir köyün ilk kışı.',
      'firstAirDate': '2024-11-02',
      'numberOfSeasons': 2,
      'genres': [{'name': 'Gizem'}],
      'backdropPath': '/kar-l.jpg',
      'mediaInfo': {'status': 5},
      'relatedVideos': [{'type': 'Trailer', 'url': 'https://www.youtube.com/watch?v=deneme12345'}],
    };
  }
  if (q['Tags'] != null) {
    // son ikisi etiketsiz: sunucu süzmeden döndürse de "yılbaşı filmi" sayılmamalı
    return {
      'Items': [
        for (final k in ['tren', 'tuz', 'vagon']) item(k)..addAll({'Tags': ['train', k == 'tuz' ? "New Year’s Eve" : 'Christmas']}),
        item('mavi')..['Tags'] = ['sea'],
        item('liman'),
      ]
    };
  }
  if (p.endsWith('/Items/Resume')) return {'Items': [episode('kuzey', 2, 4, 'Tipi', 52), item('tren', pct: 64), episode('kar', 1, 1, 'Yola çıkış', 6)]};
  if (p.endsWith('/Views')) {
    return {
      'Items': [
        {'Id': 'lf', 'Name': 'Filmler', 'CollectionType': 'movies'},
        {'Id': 'ld', 'Name': 'Diziler', 'CollectionType': 'tvshows'}
      ]
    };
  }
  if (p.endsWith('/Items/Latest')) {
    // gerçek sunucu gibi: tarihe bakmadan son eklenenler
    if (stale) return [for (final k in q['ParentId'] == 'lf' ? ['vagon', 'tuz', 'mavi', 'tren'] : ['liman', 'kar']) item(k, days: 90)];
    return q['ParentId'] == 'lf'
        ? [item('vagon', days: 0), item('tuz', days: 12), item('mavi', days: 45), item('tren', days: 200)]
        : [item('liman', days: 1), item('kar', days: 60)];
  }
  if (p == '/PoyrazTema/Announce/Today') return [if (releasedToday) {'Id': 'a0', 'ItemId': 'mavi', 'Title': 'Mavi Saat'}];
  if (p == '/PoyrazTema/Message/Mine') {
    return [{'Id': 'm1', 'Title': 'Mutlu yıllar! 🎉', 'Body': 'Yeni yılın bol film ve dizi dolu geçsin. İyi seyirler!', 'At': DateTime.now().toUtc().subtract(const Duration(minutes: 5)).toIso8601String()}];
  }
  if (p == '/PoyrazTema/Announce/Upcoming') {
    String day(int n) => DateTime.now().add(Duration(days: n)).toIso8601String().split('T').first;
    return [
      {'Id': 'a1', 'Title': 'Eski Fener', 'Kind': 'movie', 'TmdbId': 9, 'Date': day(3), 'BackdropPath': '/fener-l.jpg', 'PosterPath': '/fener-p.jpg', 'HasTrailer': true},
      {'Id': 'a2', 'Title': 'Kar Yolu', 'Kind': 'tv', 'TmdbId': 8, 'Date': day(11), 'PrevDate': day(4), 'BackdropPath': '/kar-l.jpg', 'PosterPath': '/kar-p.jpg'},
    ];
  }
  if (p == '/Shows/kuzey/Episodes' && fullDetail) return {'Items': kuzeyEps()};
  if (names.containsKey(p.split('/').last) && p.contains('/Items/')) return item(p.split('/').last, pct: fullDetail && p.endsWith('/tren') ? 64 : 0)..addAll({if (fullDetail) 'RemoteTrailers': [{'Url': 'https://www.youtube.com/watch?v=deneme12345'}]})..addAll({'Overview': 'Kasabaya gelen son trenin yolcuları, istasyonun yirmi yıldır kapalı olduğunu öğrenir.', 'CommunityRating': 7.8});
  if (p.endsWith('/Items')) {
    if (q['Filters'] == 'IsFavorite') return {'Items': [item('tuz'), item('liman'), item('kuzey'), item('kar')]};
    if (q['IncludeItemTypes'] == 'Movie' && q['SortBy'] == 'DateCreated') return {'Items': [if (freshToday) item('mavi', days: 0), item('tren', days: 5)]};
    if (q['IncludeItemTypes'] == 'Movie' && q['SortBy'] == 'Random') return {'Items': [for (final k in ['vagon', 'tuz', 'tren', 'mavi']) item(k)]};
    if (q['SortBy'] == 'Random') return {'Items': [for (final k in ['liman', 'tuz', 'vagon', 'mavi', 'kar']) item(k)]};
    if (q['Ids'] != null) return {'Items': [for (final k in q['Ids']!.split(',')) if (names.containsKey(k)) item(k)]};
    if ('${q['Fields']}'.contains('OriginalTitle')) return {'Items': [for (final k in names.keys) item(k)]};
  }
  return {'Items': []};
}

ImageProvider? fakeImage(String url) {
  final u = Uri.parse(url);
  String f;
  if (u.host == 'image.tmdb.org') {
    f = u.pathSegments.last;
  } else {
    final s = u.pathSegments; // Items/<id>/Images/<tür>
    if (s.length < 4 || s[0] != 'Items') return null;
    f = '${s[1].split('-').first}-${s[3] == 'Logo' ? 'logo.png' : s[3] == 'Primary' ? 'p.jpg' : 'l.jpg'}';
  }
  final file = File('tool/preview/img/$f');
  return file.existsSync() ? FileImage(file) : null;
}

void main() {
  testWidgets('ana ekran düzenleri', (tester) async {
    HttpOverrides.global = null;
    late HttpServer srv;
    final tmp = Directory.systemTemp.createTempSync('onizleme');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
    await tester.runAsync(() async {
      srv = await HttpServer.bind('127.0.0.1', 0);
      srv.listen((r) async {
        await r.drain<void>();
        r.response.headers.contentType = ContentType.json;
        if (broken?.call(r.uri) ?? false) {
          r.response.statusCode = 500;
        } else {
          r.response.write(jsonEncode(answer(r.uri)));
        }
        await r.response.close();
      });
      final text = File('build/preview_font.ttf');
      if (text.existsSync()) {
        final b = ByteData.sublistView(text.readAsBytesSync());
        await (FontLoader('Onizleme')..addFont(Future.value(b))).load();
      }
      await (FontLoader('packages/cupertino_icons/CupertinoIcons')
            ..addFont(rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
          .load();
      final url = 'http://127.0.0.1:${srv.port}';
      SharedPreferences.setMockInitialValues({'seerr': url, 'seerrkey': 'x', 'lang': 'tr', 'homeTheme': 'sinema'});
      final api = Api.I;
      await api.init();
      await L.init(api.prefs);
      api.use(Account(url: url, uid: 'u', name: 'Deneme', token: 't'));
      await Supporter.I.init();
    });
    expect(Supporter.I.home.value, 'vitrin', reason: 'eski Sinema seçimi Vitrin olmalı');
    debugNetImage = fakeImage;
    Directory('build/preview').createSync(recursive: true);

    final key = GlobalKey();
    Future<void> shot(String name, String theme, Size size, {double top = 47}) async {
      debugPrint('· $name');
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = size * 2;
      tester.view.padding = FakeViewPadding(top: top * 2, bottom: 34 * 2);
      await tester.runAsync(() => Supporter.I.setHome(theme));
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: CupertinoApp(
          key: ValueKey(name),
          debugShowCheckedModeBanner: false,
          builder: (_, w) => PadScale(child: w!),
          theme: CupertinoThemeData(
            brightness: Brightness.dark,
            primaryColor: kAccent,
            scaffoldBackgroundColor: kBg,
            textTheme: CupertinoTextThemeData(
              textStyle: const TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7)),
            ),
          ),
          home: const HomeScreen(),
        ),
      ));
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
        final b = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/preview/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 25));
    }

    for (final t in ['cam', 'vitrin', 'bugun', 'akis']) {
      await shot('$t-uzun', t, const Size(390, 1900));
      await shot('$t-telefon', t, const Size(375, 667), top: 20);
      await shot('$t-ipad', t, const Size(1024, 1366), top: 24);
    }

    // yılbaşı ekranı: 31 Aralık'ta geri sayım, yeni yılda "Mutlu yıllar"; Cam seçili olana kendiliğinden gelir
    final s = Supporter.I;
    final ilk = DateTime(2027, 12, 31, 20, 14, 30), yeni = DateTime(2028, 1, 1, 13, 5);
    s.clock = () => DateTime(2027, 12, 30, 23, 59);
    expect(s.homeNow, isNot('yilbasi'));
    expect(s.shownHomes.length, 4, reason: '31 Aralık\'a kadar gizli');
    for (final (ad, saat) in [('sayim', ilk), ('kutlama', yeni)]) {
      s.clock = () => saat;
      await shot('yilbasi-$ad', 'yilbasi', const Size(390, 844));
      await shot('yilbasi-$ad-ipad', 'yilbasi', const Size(1024, 1366), top: 24);
    }
    await shot('yilbasi-uzun', 'yilbasi', const Size(390, 1900));
    await shot('yilbasi-se', 'yilbasi', const Size(320, 568), top: 20);
    L.lang = 'de';
    s.clock = () => ilk;
    await shot('yilbasi-almanca', 'yilbasi', const Size(375, 812));
    L.lang = 'tr';
    await tester.runAsync(() async {
      await s.setHome('cam');
      expect(s.homeNow, 'cam', reason: 'elle Cam seçen o yılbaşı Cam\'da kalır');
      await s.setHome('yilbasi');
      expect(s.homeNow, 'yilbasi');
      expect(Api.I.prefs.getString('homeTheme'), 'cam', reason: 'kendi seçimi bozulmaz');
      await Api.I.prefs.remove('homeNY');
      expect(s.homeNow, 'yilbasi', reason: 'Cam kullanana kendiliğinden gelir');
      s.home.value = 'akis';
      expect(s.homeNow, 'akis', reason: 'başka düzen seçmiş olana dokunulmaz');
      s.home.value = 'cam';
      s.clock = () => DateTime(2028, 1, 4);
      expect(s.homeNow, 'cam');
      await s.setHome('yilbasi');
      expect(s.homeNow, 'cam');
      s.clock = () => null;
      expect(s.homeNow, 'cam', reason: 'sunucunun saati bilinmeden gelmez');
    });
    // gece yarısı ekran açıkken geri sayım kutlamaya döner
    var an = DateTime(2027, 12, 31, 23, 59, 58);
    s.clock = () => an;
    await tester.pumpWidget(CupertinoApp(
      theme: const CupertinoThemeData(
        brightness: Brightness.dark,
        textTheme: CupertinoTextThemeData(textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, color: Color(0xFFF5F5F7))),
      ),
      home: const HomeScreen(),
    ));
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('00:00:02'), findsOneWidget);
    expect([for (final x in tester.widgetList<Shelf>(find.byType(Shelf, skipOffstage: false))) if (x.title == 'Yılbaşı filmleri') for (final f in x.items) f['Id']], ['tren', 'tuz', 'vagon']);
    an = DateTime(2028, 1, 1, 0, 0, 1);
    await tester.pump(const Duration(milliseconds: 1100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Mutlu yıllar'), findsOneWidget);
    expect(find.text('2028'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 25));
    s.clock = () => Api.serverNow;

    // yenileme sırasında sunucu koparsa ana sayfadaki satırlar kalmalı
    await tester.pumpWidget(CupertinoApp(
      theme: const CupertinoThemeData(
        brightness: Brightness.dark,
        textTheme: CupertinoTextThemeData(textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, color: Color(0xFFF5F5F7))),
      ),
      home: const HomeScreen(),
    ));
    Future<void> settle(int n) async {
      for (var i = 0; i < n; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 40));
      }
    }

    await tester.runAsync(() => Supporter.I.setHome('cam'));
    await settle(25);
    expect(find.text('İzlemeye devam et'), findsOneWidget);
    broken = (u) => !u.path.endsWith('/Views');
    refreshBus.value++;
    await settle(20);
    expect(find.text('İzlemeye devam et'), findsOneWidget, reason: 'istek düşünce satır kaybolmamalı');
    broken = null;

    // "Yeni" yalnızca son 15 günde eklenenlere denir; hiç yoksa sıra kütüphanenin adıyla durur
    List<String> ids(List<J> l) => [for (final x in l) '${x['Id']}'];
    Map<String, List<String>> shelves() => {
          for (final s in tester.widgetList<Shelf>(find.byType(Shelf, skipOffstage: false))) s.title: ids(s.items),
          for (final s in tester.widgetList<PosterRow>(find.byType(PosterRow, skipOffstage: false))) s.title: ids(s.items),
        };
    final view = tester.view.physicalSize;
    tester.view.physicalSize = const Size(390, 2600) * 2;
    refreshBus.value++;
    await settle(20);
    expect(shelves()['Yeni: Filmler'], ['vagon', 'tuz']);
    expect(shelves()['Yeni: Diziler'], ['liman']);
    await tester.runAsync(() => Supporter.I.setHome('vitrin'));
    await settle(20);
    expect(shelves()['Yeni eklenenler'], ['vagon', 'liman', 'tuz']);
    stale = true;
    refreshBus.value++;
    await settle(20);
    expect(shelves().keys, isNot(contains('Yeni eklenenler')));
    expect(shelves()['Son eklenenler'], ['vagon', 'liman', 'tuz', 'kar', 'mavi', 'tren']);
    await tester.runAsync(() => Supporter.I.setHome('cam'));
    await settle(20);
    expect(shelves().keys.where((k) => k.startsWith('Yeni')), isEmpty);
    expect(shelves()['Filmler'], ['vagon', 'tuz', 'mavi', 'tren']);
    stale = false;
    await tester.pumpWidget(const SizedBox());

    // "Yeni eklenenler" sayfası: iki kütüphane bir arada, en yeni önce; filtre ve sıralama yok
    await tester.pumpWidget(CupertinoApp(
      theme: const CupertinoThemeData(
        brightness: Brightness.dark,
        textTheme: CupertinoTextThemeData(textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, color: Color(0xFFF5F5F7))),
      ),
      home: const LibraryScreen(title: 'Yeni eklenenler', extra: '', news: ['lf', 'ld']),
    ));
    await settle(20);
    expect([for (final x in tester.widgetList<LibPoster>(find.byType(LibPoster))) x.x['Id']], ['vagon', 'liman', 'tuz']);
    expect(find.text('3 içerik'), findsOneWidget);
    expect(find.text('Filtreler'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    tester.view.physicalSize = view;
    await tester.pump(const Duration(seconds: 25));

    final top = await tester.runAsync(() => Discover.I.top10());
    expect(top!.movies.length, 10);
    expect(top.series.length, 10);
    expect(top.series.first['Id'], 'kuzey', reason: 'sunucuda olan Jellyfin öğesi olmalı');
    expect(top.series.where((x) => !topMine(x)).length, 7);
    expect(top.movies.every((x) => topMine(x) || x['mediaType'] == 'movie'), isTrue);

    Discover.I.topKind.value = 'tv';
    L.lang = 'de';
    await shot('bugun-almanca', 'bugun', const Size(375, 1900));
    await shot('akis-almanca', 'akis', const Size(375, 1900));
    // Ayarlar'daki küçük şemalar
    tester.view.physicalSize = const Size(600, 200);
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: ColoredBox(
        color: kCard,
        child: Row(textDirection: TextDirection.ltr, mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          for (final h in Supporter.homes)
            Container(
              width: 56,
              height: 76,
              decoration: BoxDecoration(
                color: const Color(0x14FFFFFF),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: h.$1 == 'bugun' ? kAccent : const Color(0x1AFFFFFF)),
              ),
              child: HomeThemePreview(h.$1, on: h.$1 == 'bugun'),
            ),
        ]),
      ),
    ));
    await tester.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 4);
      final b = await img.toByteData(format: ui.ImageByteFormat.png);
      File('build/preview/semalar.png').writeAsBytesSync(b!.buffer.asUint8List());
    });
    // "Bugün yayında" satırı
    L.lang = 'tr';
    releasedToday = true;
    for (final t in ['cam', 'vitrin', 'bugun', 'akis']) {
      await shot('yayinda-$t', t, const Size(390, 1300));
    }
    releasedToday = false;

    // "Kim izliyor?": arkada dönen afişler
    Future<void> who(String name, Size size, int people, List<int> at, {String lang = 'tr', bool wall = true, double top = 47, bool film = false}) async {
      debugPrint('· $name');
      L.lang = lang;
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = size * 2;
      tester.view.padding = FakeViewPadding(top: top * 2, bottom: 34 * 2);
      final url = Api.I.url;
      await tester.runAsync(() async {
        await Api.I.prefs.remove('wall');
        await Api.I.saveAccounts([
          for (final (i, n) in ['Poyraz', 'Elif', 'Annem', 'Deniz', 'Misafir', 'Çocuklar', 'Salon'].take(people).indexed)
            Account(url: url, uid: i == 0 ? 'u' : 'u$i', name: n, token: wall ? 't' : '')
        ]);
      });
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: CupertinoApp(
          key: ValueKey(name),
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
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 20));
      }
      await tester.pump(const Duration(seconds: 9)); // açılış animasyonunu bekleme sınırı
      if (film) {
        final d = Directory('build/kare')..createSync(recursive: true);
        for (var i = 0; i < 300; i++) {
          await tester.runAsync(() async {
            final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
            final b = await img.toByteData(format: ui.ImageByteFormat.png);
            File('${d.path}/${'$i'.padLeft(4, '0')}.png').writeAsBytesSync(b!.buffer.asUint8List());
          });
          await tester.pump(const Duration(microseconds: 33333));
        }
      }
      var t = 0;
      for (final ms in at) {
        while (t < ms) {
          await tester.pump(const Duration(milliseconds: 50));
          t += 50;
        }
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
          final b = await img.toByteData(format: ui.ImageByteFormat.png);
          File('build/preview/$name${at.length > 1 ? '-$ms' : ''}.png').writeAsBytesSync(b!.buffer.asUint8List());
        });
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 25));
    }

    await who('kim', const Size(390, 844), 2, [350, 2300, 3700, 4100, 6400, 10400]);
    freshToday = true;
    await who('kim-yeni', const Size(390, 844), 2, [2300]);
    await who('kim-yeni-en', const Size(390, 844), 2, [2300], lang: 'en');
    freshToday = false;
    await who('kim-se', const Size(375, 667), 2, [2300], top: 20);
    await who('kim-kalabalik', const Size(390, 844), 7, [2300]);
    await who('kim-ipad', const Size(1024, 1366), 3, [2300], top: 24);
    await who('kim-ipad-yatay', const Size(1366, 1024), 3, [2300], top: 24);
    await who('kim-ipad11', const Size(820, 1180), 1, [2300], top: 24);
    await who('kim-ipad11-yatay', const Size(1180, 820), 1, [2300], top: 24);
    await who('kim-ipad11-yatay-kalabalik', const Size(1180, 820), 7, [2300], top: 24);
    await who('kim-ipad-mini', const Size(744, 1133), 7, [2300], top: 24);
    await who('kim-ipad-bos', const Size(1180, 820), 2, [2300], wall: false, top: 24);
    await who('kim-almanca', const Size(390, 844), 3, [2300], lang: 'de');
    await who('kim-bos', const Size(390, 844), 2, [2300], wall: false);
    // detay: Top 10 sırası, bütün düğmeler
    fullDetail = true;
    for (final (name, id, size, lang) in [
      ('detay-film', 'tren', const Size(390, 844), 'tr'),
      ('detay-dizi', 'kuzey', const Size(375, 667), 'de'),
      ('detay-ipad', 'tuz', const Size(1024, 1366), 'en'),
    ]) {
      debugPrint('· $name');
      L.lang = lang;
      Api.I.use(Account(url: 'http://127.0.0.1:${srv.port}', uid: 'u', name: 'Deneme', token: 't'));
      tester.view.physicalSize = size * 2;
      final n = await tester.runAsync(() async => Discover.I.rank(await Api.I.item(id)));
      debugPrint('$id sıra: $n');
      expect(n, isNotNull);
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: CupertinoApp(
          key: ValueKey(name),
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
          home: DetailScreen(id: id),
        ),
      ));
      for (var i = 0; i < 25; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(find.byType(TopRank), findsOneWidget);
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
        final b = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/preview/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
      if (name == 'detay-film') {
        // altı düğme telefona sığmaz: şerit kaydırılınca sonuncuya da ulaşılmalı
        expect(find.byType(ActionStrip), findsOneWidget);
        await tester.drag(find.byType(ActionStrip), const Offset(-400, 0));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.pump(const Duration(seconds: 2));
        final r = tester.getRect(find.text('Birlikte izle'));
        expect(r.right <= size.width && r.left > 0, isTrue, reason: '$r ekran dışında');
        await tester.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
          final b = await img.toByteData(format: ui.ImageByteFormat.png);
          File('build/preview/$name-serit.png').writeAsBytesSync(b!.buffer.asUint8List());
        });
      }
      if (name == 'detay-dizi') {
        expect(find.textContaining('Tipi'), findsWidgets, reason: 'özel bölüm değil, yarım kalan bölüm sürmeli');
      }
      if (name == 'detay-ipad') {
        for (final t in ['Listem', 'Watch together'].map(tx)) {
          expect(tester.getRect(find.text(t).first).right <= size.width, isTrue, reason: t);
        }
      }
      // açık sayfa, yenileme başarısız olunca hata ekranına dönmemeli
      broken = (_) => true;
      refreshBus.value++;
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 40));
      }
      expect(find.byType(ErrorView), findsNothing);
      expect(find.byType(TopRank), findsOneWidget);
      broken = null;
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 25));
    }
    // sunucuda olan dizinin yeni sezonu duyuruldu: tarih, altında diziyi açan düğme
    for (final (name, lang, id) in [('duyuru-yeni-sezon', 'tr', 'kar'), ('duyuru-yeni-sezon-de', 'de', 'kar'), ('duyuru-kilitli-dizi', 'tr', '')]) {
      debugPrint('· $name');
      L.lang = lang;
      tester.view.physicalSize = const Size(390, 844) * 2;
      final day = DateTime.now().add(const Duration(days: 11)).toIso8601String().split('T').first;
      await tester.pumpWidget(RepaintBoundary(
        key: key,
        child: CupertinoApp(
          key: ValueKey(name),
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
          home: SeerrDetailScreen(
              type: 'tv',
              id: '8',
              seed: Announce.seed({'Id': 'a2', 'Kind': 'tv', 'TmdbId': 8, 'Title': 'Kar Yolu', 'Date': day, 'Note': '3. sezon', if (id.isNotEmpty) 'SeriesId': id})),
        ),
      ));
      for (var i = 0; i < 15; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
        await tester.pump(const Duration(milliseconds: 40));
      }
      await tester.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
        final b = await img.toByteData(format: ui.ImageByteFormat.png);
        File('build/preview/$name.png').writeAsBytesSync(b!.buffer.asUint8List());
      });
      expect(find.text(tx('Diziyi aç')), id.isEmpty ? findsNothing : findsOneWidget);
      expect(find.text(tx('Oynat')), findsNothing);
      if (id.isNotEmpty) {
        expect(find.textContaining(lang == 'de' ? 'Neue Folgen · ' : 'Yeni bölümler · '), findsOneWidget);
        await tester.tap(find.text(tx('Diziyi aç')));
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 60));
        }
        expect(find.byType(DetailScreen), findsOneWidget, reason: 'dizinin sayfası açılmalı');
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 25));
    }
    L.lang = 'tr';
    // listede olmayan yapımda sıra çıkmamalı
    expect(await tester.runAsync(() => Discover.I.rank({'Type': 'Movie', 'Id': 'baska', 'ProviderIds': {'Tmdb': '424242'}})), isNull);
    await tester.runAsync(() => srv.close(force: true));
  }, timeout: const Timeout(Duration(minutes: 7)));
}
