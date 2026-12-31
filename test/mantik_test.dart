// Ekrana bağlı olmayan kurallar: sıradaki bölüm, gün hesapları, indirilen dosyanın altyazı sırası, hesaplar arası
// karışmalar. Sunucu yerine geçen küçük bir HTTP sunucusu kullanılır (preview.yml, TZ=Europe/Berlin ile çalışır).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:jellyplus/announce.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/discover.dart';
import 'package:jellyplus/downloads.dart';
import 'package:jellyplus/notifications.dart';
import 'package:jellyplus/preview.dart';
import 'package:jellyplus/profiles.dart';
import 'package:jellyplus/util.dart';
import 'package:shared_preferences/shared_preferences.dart';

J ep(int s, int e, {bool played = false, int pos = 0, String at = '', String? loc}) => {
      'Id': 's${s}e$e',
      'Type': 'Episode',
      'ParentIndexNumber': s,
      'IndexNumber': e,
      if (loc != null) 'LocationType': loc,
      'UserData': {'Played': played, 'PlaybackPositionTicks': pos, if (at.isNotEmpty) 'LastPlayedDate': at},
    };

String? pick(List<J> l) => nextToPlay(l)?['Id'] as String?;

J sub(int i, {bool text = true, bool ext = false, String codec = 'subrip'}) =>
    {'Type': 'Subtitle', 'Index': i, 'IsTextSubtitleStream': text, 'IsExternal': ext, 'Codec': codec};

void main() {
  group('Oynat hangi bölümü açar', () {
    test('özel bölümler listede başta olsa da dizi 1. sezondan başlar', () {
      expect(pick([ep(0, 1), ep(0, 2), ep(1, 1), ep(1, 2)]), 's1e1');
    });
    test('son izlenenden sonraki; aradaki atlanmış bölüme dönmez', () {
      expect(
          pick([
            ep(0, 1),
            ep(1, 1),
            ep(1, 2, played: true, at: '2026-12-01T20:00:00Z'),
            ep(1, 3, played: true, at: '2026-12-02T20:00:00Z'),
            ep(1, 4)
          ]),
          's1e4');
    });
    test('birden çok yarım bölümde en son izlenen', () {
      expect(pick([ep(1, 3, pos: 5, at: '2025-01-01T20:00:00Z'), ep(2, 5, pos: 9, at: '2026-12-20T20:00:00Z'), ep(2, 6)]), 's2e5');
    });
    test('eski yarım bölümden sonrası izlendiyse ona dönmez', () {
      expect(
          pick([
            ep(1, 3, pos: 5, at: '2025-01-01T20:00:00Z'),
            ep(1, 4, played: true, at: '2026-12-01T20:00:00Z'),
            ep(1, 5),
          ]),
          's1e5');
    });
    test('yarım bırakılan özel bölüm sürer', () {
      expect(pick([ep(0, 1, pos: 7, at: '2026-12-20T20:00:00Z'), ep(1, 1, played: true, at: '2026-12-19T20:00:00Z'), ep(1, 2)]), 's0e1');
    });
    test('hepsi izlendi: baştan; yeniden izlerken sıradaki', () {
      final l = [for (var i = 1; i <= 3; i++) ep(1, i, played: true, at: '2026-12-0${i}T20:00:00Z')];
      expect(pick(l), 's1e1');
      expect(pick([ep(1, 1, played: true, at: '2026-12-20T20:00:00Z'), ...l.skip(1)]), 's1e2');
    });
    test('yayınlanmamış bölüm açılmaz', () {
      expect(pick([ep(1, 1, played: true, at: '2026-12-01T20:00:00Z'), ep(1, 2, loc: 'Virtual')]), 's1e1');
      expect(nextToPlay([ep(1, 1, loc: 'Virtual')]), isNull);
      expect(nextToPlay([]), isNull);
    });
  });

  group('Günler', () {
    test('yaz saatine geçilen gün de bir gündür', () {
      for (final (a, b) in [
        (DateTime(2027, 3, 29), DateTime(2027, 3, 28)), // Almanya: 23 saatlik gün
        (DateTime(2027, 11, 1), DateTime(2027, 10, 31)), // 25 saatlik gün
        (DateTime(2026, 12, 25, 0, 5), DateTime(2026, 12, 24, 23, 55)),
      ]) {
        expect(dayDiff(a, b), 1, reason: '$a');
        expect(dayDiff(b, a), -1);
      }
      expect(dayDiff(DateTime(2026, 12, 24, 23), DateTime(2026, 12, 24)), 0);
    });
    test('Jellyfin tarihi saat dilimiyle kaymaz, gerçek saat çevrilir', () {
      expect(Discover.premiere({'PremiereDate': '2026-12-25T00:00:00.0000000Z'}), DateTime(2026, 12, 25));
      expect(Discover.premiere({'PremiereDate': '2026-12-25T20:00:00Z'}), DateTime.utc(2026, 12, 25, 20).toLocal());
      expect(Discover.premiere({}), isNull);
    });
    test('günü geçmiş duyuru gün adıyla görünmez', () {
      final n = DateTime.now();
      expect(dayLabel(DateTime(n.year, n.month, n.day - 2), short: true), 'Yakında');
      expect(dayLabel(n), 'Bugün');
      expect(dayLabel(DateTime(n.year, n.month, n.day + 1)), 'Yarın');
      String d(int x) => DateTime(n.year, n.month, n.day + x).toIso8601String().split('T').first;
      expect(Announce.overdue({'Date': d(-1)}), isTrue);
      expect(Announce.overdue({'Date': d(0)}), isFalse);
      expect(WallItem(title: '', poster: '', date: DateTime.parse(d(1))).days, 1);
    });
    test('takvimdeki bölüm önizlenip oynatılamaz', () {
      expect(canPreview({'Type': 'Episode', 'Id': 'x', '_soon': true}), isFalse);
      expect(canPreview({'Type': 'Episode', 'Id': 'x', 'LocationType': 'Virtual'}), isFalse);
      expect(canPreview({'Type': 'Episode', 'Id': 'x'}), isTrue);
    });
  });

  group('İndirilenler', () {
    J film(List<J> subs) => {
          'Id': 'f',
          'Type': 'Movie',
          'People': [for (var i = 0; i < 50; i++) {'Name': 'Oyuncu $i'}],
          'Chapters': [{}],
          'MediaStreams': subs,
          'MediaSources': [
            {
              'Id': 'm',
              'Size': 10,
              'Formats': [],
              'MediaStreams': [
                {'Type': 'Video', 'Index': 0},
                {'Type': 'Audio', 'Index': 1},
                ...subs
              ]
            }
          ],
        };
    List<J> streams(J it) => [for (final s in it['MediaSources'][0]['MediaStreams'] as List) J.from(s as Map)];

    test('dosyadaki resim altyazı gizlenir ama sırası korunur', () {
      final d = Dl('f', film([sub(2, text: false, codec: 'PGSSUB'), sub(3), sub(4, ext: true), sub(5, ext: true)]), 'orig', subs: {'5': 'f/sub_5.srt'});
      final s = streams(Downloads.I.localItem(d)).where((s) => s['Type'] == 'Subtitle').toList();
      expect(s.map((x) => x['Index']), [2, 3, 5], reason: 'telefona inmeyen dış altyazı yok');
      // oynatıcı gömülü altyazıyı sırasıyla eşliyor: 3 numara dosyadaki 2. altyazı
      expect(s.where((x) => x['IsExternal'] != true).toList().indexWhere((x) => x['Index'] == 3), 1);
      expect(s.first['_hide'], isTrue);
      expect(s.where((x) => x['_hide'] == true).length, 1);
    });
    test('kayıtta ağır alanlar yok, bozuk satır ötekileri götürmez', () {
      final raw = jsonEncode([
        Dl('a', film([sub(2)]), 'orig').toJson(),
        {'id': 'bozuk', 'item': 5},
        Dl('b', film([sub(2)]), 'small', state: DlState.done).toJson(),
      ]);
      final l = Downloads.parseList(raw);
      expect(l.map((d) => d.id), ['a', 'b']);
      expect(l.last.state, DlState.done);
      expect(l.first.item.containsKey('People'), isFalse);
      expect(l.first.item.containsKey('MediaStreams'), isFalse);
      expect(streams(l.first.item).length, 3, reason: 'kaynağın akışları durmalı');
      expect((l.first.item['MediaSources'][0] as Map).containsKey('Formats'), isFalse);
      expect(Downloads.parseList('bozuk'), isEmpty);
    });
    test('altyazı kendi biçiminde istenir', () {
      expect([for (final c in ['ass', 'SUBRIP', 'webvtt', 'PGSSUB', null]) subExt({'Codec': c})], ['ass', 'srt', 'vtt', 'sup', 'srt']);
    });
  });

  group('Hesaplar', () {
    late HttpServer srv;
    late String url;
    var kopuk = false;
    final prefsOf = <String, Map<String, dynamic>>{}; // kullanıcı → CustomPrefs
    final posts = <String>[];
    final films = <String, List<J>>{};
    List<J>? messages; // null: eklenti eski, adres yok

    setUp(() async {
      kopuk = false;
      prefsOf.clear();
      posts.clear();
      films.clear();
      messages = null;
      srv = await HttpServer.bind('127.0.0.1', 0);
      url = 'http://127.0.0.1:${srv.port}';
      srv.listen((r) async {
        final body = await utf8.decoder.bind(r).join();
        final p = r.uri.path, u = r.uri.queryParameters['userId'] ?? '';
        Object? out = {'Items': []};
        var code = 200;
        await Future<void>.delayed(const Duration(milliseconds: 20)); // gerçek sunucu gibi: okuma ile yazma arasında zaman geçer
        if (r.method == 'POST') posts.add('$p ${r.uri.query} ${r.headers.value('authorization')!.split('Token=').last}');
        if (p == '/Users/AuthenticateByName') {
          code = 401;
        } else if (kopuk) {
          code = 500;
        } else if (p.startsWith('/DisplayPreferences')) {
          if (r.method == 'POST') {
            prefsOf[u] = Map<String, dynamic>.from((jsonDecode(body) as Map)['CustomPrefs'] as Map);
          }
          out = {'Id': 'poyraz', 'CustomPrefs': prefsOf[u] ?? {}};
        } else if (RegExp(r'^/Users/\w+/Items$').hasMatch(p)) {
          out = {'Items': films[p.split('/')[2]] ?? []};
        } else if (RegExp(r'^/Users/\w+/Items/\w+$').hasMatch(p)) {
          out = {'Id': p.split('/').last, 'UserData': {}};
        }
        if (p == '/PoyrazTema/Message/Mine') {
          out = messages;
          code = messages == null ? 404 : 200;
        }
        r.response.statusCode = code;
        r.response.headers.contentType = ContentType.json;
        r.response.write(jsonEncode(out));
        await r.response.close();
      });
      SharedPreferences.setMockInitialValues({});
      final a = Api.I;
      await a.init();
      await a.prefs.clear();
      await a.saveAccounts([Account(url: url, uid: 'u1', name: 'Bir', token: 't1'), Account(url: url, uid: 'u2', name: 'İki', token: 't2')]);
      a.use(a.accounts.first);
    });
    tearDown(() => srv.close(force: true));

    test('aynı anda yazılan özel değerler birbirini silmez', () async {
      await Future.wait([
        Api.I.setCustomPref('g_cihaz', 'a'),
        Api.I.setCustomPref('dv_cihaz', 'b'),
        Api.I.pushShared(),
        Api.I.setCustomPref('t_cihaz', null),
      ]);
      expect(prefsOf['u1']!.keys, containsAll(['g_cihaz', 'dv_cihaz', 'p_at']));
    });
    test('ayar değişince hesaba yalnızca o yazılır; başka cihazın yenisi ezilmez', () async {
      prefsOf['u1'] = {'p_subsize': '1.0', 'p_autonext': 'true', 'g_cihaz': 'x'};
      await Api.I.pullShared();
      prefsOf['u1']!['p_subsize'] = '1.4'; // öteki cihaz değiştirdi, bu cihaz hâlâ 1.0 biliyor
      Api.I.autoNext = false;
      await Future<void>.delayed(const Duration(milliseconds: 2300));
      expect(prefsOf['u1'], containsPair('p_autonext', 'false'));
      expect(prefsOf['u1'], containsPair('p_subsize', '1.4'));
      expect(prefsOf['u1'], containsPair('g_cihaz', 'x'));
      await Api.I.pullShared();
      expect((Api.I.subSize, Api.I.autoNext), (1.4, false));
      posts.clear();
      await Api.I.pullShared();
      expect(posts, isEmpty, reason: 'yazılan bir daha yazılmaz');
    });
    test('sunucuya ulaşılamazken değişen ayar kaybolmaz', () async {
      prefsOf['u1'] = {'p_subsize': '1.0', 'p_autonext': 'true'};
      await Api.I.pullShared();
      kopuk = true;
      Api.I.subSize = 1.3;
      await Future<void>.delayed(const Duration(milliseconds: 2300));
      expect(prefsOf['u1'], containsPair('p_subsize', '1.0'));
      kopuk = false;
      prefsOf['u1']!['p_autonext'] = 'false';
      await Api.I.pullShared(); // sonraki açılış
      expect((Api.I.subSize, Api.I.autoNext), (1.3, false));
      expect(prefsOf['u1'], containsPair('p_subsize', '1.3'));
    });
    test('başka profilin kaydı, o profile geçmeden silinir', () async {
      prefsOf['u2'] = {'g_cihaz': 'x', 'p_auto': 'true'};
      await Api.I.setCustomPref('g_cihaz', null, on: Api.I.accounts.last);
      expect(prefsOf['u2'], {'p_auto': 'true'});
      expect(posts.single, contains('"t2"'));
    });
    test('yanlış şifre açık oturumu bozmaz', () async {
      await expectLater(Api.I.login(url, 'yeni', 'yanlis'), throwsA(isA<ApiError>()));
      expect((Api.I.uid, Api.I.token, Api.I.url), ('u1', 't1', url));
    });
    test('profil değişince yetki ve fotoğraf öncekinden kalmaz', () {
      Api.I
        ..admin = true
        ..avatarTag = 'foto';
      Api.I.use(Api.I.accounts.last);
      expect((Api.I.admin, Api.I.avatarTag), (false, ''));
    });
    test('okunmuş bildirimler başka profile geçmez', () async {
      await Api.I.pullShared();
      Api.I.notesHidden = {'n1'};
      Api.I.use(Api.I.accounts.last);
      await Api.I.pullShared();
      expect(Api.I.notesHidden, isEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 2300)); // zamanlanmış kayıt yanlış hesaba gitmemeli
      expect(prefsOf['u2']?['p_nhide'], isNull);
    });
    test('çevrimdışı ilerleme yalnızca kendi hesabına yazılır', () async {
      Downloads.I.progress('film', 50);
      Api.I.use(Api.I.accounts.last);
      await Downloads.I.sync();
      expect(posts.where((p) => p.contains('/UserItems/')), isEmpty, reason: 'ikinci profilin geçmişine yazılmamalı');
      Api.I.use(Api.I.accounts.first);
      await Downloads.I.sync();
      expect(posts.where((p) => p.contains('/UserItems/film/UserData')).length, 1);
      posts.clear();
      await Downloads.I.sync();
      expect(posts, isEmpty, reason: 'gönderilen bir daha gönderilmez');
    });
    String ago(int days) => DateTime.now().subtract(Duration(days: days)).toUtc().toIso8601String();
    test('bildirim merkezinde yalnızca son 15 günde eklenenler var', () async {
      // Jellyfin tarihe göre süzemediği için eskiler de gelir
      films['u1'] = [
        for (final d in [0, 5, 14, 16, 29, 400]) {'Id': 'f$d', 'Type': 'Movie', 'Name': 'f$d', 'DateCreated': ago(d)},
        {'Id': 'e90', 'Type': 'Episode', 'SeriesId': 'd', 'SeriesName': 'd', 'DateCreated': ago(90)},
      ];
      await Notes.I.refresh(force: true);
      expect([for (final n in Notes.I.items.value) n.id], ['f0', 'f5', 'f14']);
    });
    test('yöneticinin mesajı bildirim merkezinde tarih sırasında görünür, silinince gelmez', () async {
      films['u1'] = [
        for (final d in [0, 2]) {'Id': 'f$d', 'Type': 'Movie', 'Name': 'f$d', 'DateCreated': ago(d)},
      ];
      await Notes.I.refresh(force: true);
      expect(Notes.I.items.value.length, 2, reason: 'eski eklentide liste bozulmamalı');
      messages = [{'Id': 'm', 'Title': 'Mutlu yıllar!', 'Body': 'İyi seyirler', 'At': ago(1)}];
      await Notes.I.refresh(force: true);
      expect([for (final n in Notes.I.items.value) n.id], ['f0', 'msg-m', 'f2']);
      final m = Notes.I.items.value[1];
      expect([m.title, m.line, m.image], ['Mutlu yıllar!', 'İyi seyirler', null]);
      Notes.I.hide(m);
      await Notes.I.refresh(force: true);
      expect([for (final n in Notes.I.items.value) n.id], ['f0', 'f2']);
    });
    test('yeni eklenenler: eskide durur, sezonda son bölümün tarihine bakar', () async {
      J x(String id, String type, int days, {int? last}) =>
          {'Id': id, 'Type': type, 'DateCreated': ago(days), if (last != null) 'DateLastMediaAdded': ago(last)};
      List<String> ids(List<J> l) => [for (final e in l) '${e['Id']}'];
      expect(ids(await onlyNew([x('a', 'Movie', 1), x('b', 'Movie', 14), x('c', 'Movie', 16), x('d', 'Movie', 300)])), ['a', 'b']);
      expect(await onlyNew([x('c', 'Movie', 45), x('d', 'Movie', 300)]), isEmpty);
      expect(await onlyNew([]), isEmpty);
      // sezon klasörü 100 gün önce açılmış ama 2 gün önce yeni bölüm gelmiş
      films['u1'] = [{'Id': 'e', 'Type': 'Episode', 'DateCreated': ago(2)}];
      final l = await onlyNew([x('s', 'Season', 100), x('t', 'Series', 500, last: 3), x('e', 'Episode', 5), x('m', 'Movie', 60)]);
      expect(ids(l), ['s', 't', 'e']);
      expect(DateTime.now().difference(addedAt(l.first)!).inDays, 2);
      // Jellyfin 12 sezonda bu alana "0001" yılını yazar: sezonun kendi tarihi geçerli
      final z = x('s', 'Season', 4)..['DateLastMediaAdded'] = '0001-01-01T00:00:00.0000000Z';
      expect(DateTime.now().difference(addedAt(z)!).inDays, 4);
      // son bölümü de eskiyse ya da sunucu yanıt vermezse yeni sayılmaz
      films['u1'] = [{'Id': 'e', 'Type': 'Episode', 'DateCreated': ago(80)}];
      expect(await onlyNew([x('s', 'Season', 100)]), isEmpty);
      films['u1'] = [];
      expect(await onlyNew([x('s', 'Series', 100)]), isEmpty);
    });
    test('bölümün afişi dizininkidir', () {
      final u = posterUrl({'Id': 'b', 'Type': 'Episode', 'SeriesId': 'd', 'SeriesPrimaryImageTag': 'x', 'ImageTags': {'Primary': 'kare'}});
      expect(u, contains('/Items/d/Images/Primary'));
      expect(posterUrl({'Id': 'f', 'Type': 'Movie', 'ImageTags': {'Primary': 'a'}}), contains('/Items/f/Images/Primary'));
    });
    test('bildirim merkezi profil değişince sıfırlanır', () async {
      J movie(String id) => {'Id': id, 'Type': 'Movie', 'Name': id, 'DateCreated': DateTime.now().toUtc().toIso8601String()};
      films['u1'] = [movie('a'), movie('b')];
      films['u2'] = [movie('c')];
      await Notes.I.refresh(force: true);
      expect(Notes.I.unread.value, 2);
      Api.I.use(Api.I.accounts.last);
      final f = Notes.I.refresh(); // 2 dakika sınırı yeni profilde geçerli değil
      expect(Notes.I.items.value, isEmpty);
      await f;
      expect(Notes.I.items.value.single.id, 'c');
    });
  });
}
