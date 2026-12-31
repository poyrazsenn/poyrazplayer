import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:http/http.dart' as http;

import 'api.dart';
import 'explore.dart' show openSeerr;
import 'nav.dart';
import 'preview.dart';
import 'seerr.dart';
import 'util.dart';
import 'widgets.dart';
import 'l10n.dart';

const _muted = Color(0x8CF5F5F7);

/// Top 10 listeleri: filmler ve diziler ayrı
class TopLists {
  final List<J> movies, series;

  /// Aynı sırayla TMDB numaraları (sunucudaki öğeyle değiştirilenlerin de)
  final List<String> movieIds, seriesIds;
  const TopLists([this.movies = const [], this.series = const [], this.movieIds = const [], this.seriesIds = const []]);
  bool get isEmpty => movies.isEmpty && series.isEmpty;
  List<J> of(String kind) => kind == 'tv' ? series : movies;
}

/// 3.0 keşif: Top 10, Yakında, Seri sırası
class Discover {
  Discover._();
  static final Discover I = Discover._();
  Api get api => Api.I;

  TopLists? _top;
  String _topUid = '';
  DateTime _topAt = DateTime(2000);
  List<J>? _lib;
  String _libUid = '';
  DateTime _libAt = DateTime(2000);

  /// Top 10'da seçili sekme: movie | tv (hatırlanır)
  late final ValueNotifier<String> topKind = ValueNotifier<String>(api.prefs.getString('top10kind') == 'tv' ? 'tv' : 'movie')
    ..addListener(() => api.prefs.setString('top10kind', topKind.value));

  /// Son durum (ana sayfada açıklama göstermek için): '', seerr, err
  String topNote = '';

  /// Dünyada bugün en çok konuşulan 10 film ve 10 dizi (TMDB, Seerr üzerinden).
  /// Sunucunda olanlar Jellyfin öğesi olarak gelir, olmayanlar Seerr bilgisiyle ('mediaType' dolu).
  /// Eşleşme Jellyfin'deki TMDB numarasıyla yapılır, Seerr'in kendi kütüphane taramasına güvenilmez.
  Future<TopLists> top10() async {
    final u = api.uid;
    final who = '$u|${L.lang}'; // adlar uygulamanın dilinde gelir
    final old = _topUid == who ? _top : null;
    if (old != null && DateTime.now().difference(_topAt).inMinutes < 30) return old;
    topNote = '';
    if (!Seerr.I.on) {
      topNote = 'seerr';
      return const TopLists();
    }
    Future<List<J>?> tryGet(Future<List<J>> f) => f.then<List<J>?>((l) => l).catchError((_) => null);
    final pages = await Future.wait([for (var p = 1; p <= 4; p++) tryGet(Seerr.I.trending(page: p))]);
    if (pages.every((p) => p == null)) {
      topNote = 'err';
      return old ?? const TopLists();
    }
    final all = pages.whereType<List<J>>().expand((l) => l).toList();
    Future<List<J>> pick(String kind) async {
      final seen = <String>{};
      final out = all.where((r) => r['mediaType'] == kind && seen.add('${r['id']}')).take(10).toList();
      if (out.length < 10) {
        // günün listesinde bir türden az varsa popülerlerle tamamla
        final more = await tryGet(Seerr.I.discover(kind == 'tv' ? '/discover/tv' : '/discover/movies').then((r) => r.items));
        out.addAll((more ?? const <J>[]).where((r) => seen.add('${r['id']}')).take(10 - out.length));
      }
      return out;
    }

    final movies = await pick('movie'), series = await pick('tv');
    List<J> lib;
    try {
      lib = await _library();
    } catch (_) {
      lib = const [];
    }
    final byTmdb = <String, J>{};
    final byName = <String, J>{};
    for (final x in lib) {
      final t = (x['ProviderIds'] as Map?)?['Tmdb'];
      final kind = x['Type'] == 'Series' ? 'tv' : 'movie';
      if (t != null && '$t'.isNotEmpty) byTmdb['$kind$t'] = x;
      // kimliği olmayanlar için ad + yıl (yılı bilinmeyen eşleşmez)
      if (x['ProductionYear'] == null) continue;
      byName['$kind|${_norm('${x['Name'] ?? ''}')}|${x['ProductionYear']}'] = x;
      if ('${x['OriginalTitle'] ?? ''}'.isNotEmpty) {
        byName.putIfAbsent('$kind|${_norm('${x['OriginalTitle']}')}|${x['ProductionYear']}', () => x);
      }
    }
    J? mine(J r) {
      final kind = '${r['mediaType']}';
      final year = '${r['releaseDate'] ?? r['firstAirDate'] ?? ''}'.split('-').first;
      return byTmdb['$kind${r['id']}'] ??
          byName['$kind|${_norm('${r['title'] ?? r['name'] ?? ''}')}|$year'] ??
          byName['$kind|${_norm('${r['originalTitle'] ?? r['originalName'] ?? ''}')}|$year'];
    }

    // ayrıntı ve görseller sadece listeye giren yapımlar için
    final ids = [...movies, ...series].map(mine).whereType<J>().map((j) => '${j['Id']}').toSet();
    final full = <String, J>{};
    if (ids.isNotEmpty) {
      try {
        for (final j in await api.items('/Users/$u/Items?Ids=${ids.join(',')}&Fields=$kFields')) {
          full['${j['Id']}'] = j;
        }
      } catch (_) {}
    }
    J merge(J r) => full['${mine(r)?['Id']}'] ?? r;
    List<String> nos(List<J> l) => [for (final r in l) '${r['id']}'];
    _top = TopLists(movies.map(merge).toList(), series.map(merge).toList(), nos(movies), nos(series));
    _topUid = who;
    _topAt = DateTime.now();
    return _top!;
  }

  /// Bu Jellyfin öğesi bugün Top 10'da kaçıncı (1–10)? Listede değilse ya da Seerr bağlı değilse null.
  Future<int?> rank(J x) async {
    final tv = x['Type'] == 'Series';
    if (!tv && x['Type'] != 'Movie') return null;
    final t = await top10();
    final list = tv ? t.series : t.movies, ids = tv ? t.seriesIds : t.movieIds;
    final tmdb = '${(x['ProviderIds'] as Map?)?['Tmdb'] ?? ''}';
    var i = list.indexWhere((e) => topMine(e) && e['Id'] == x['Id']);
    if (i < 0 && tmdb.isNotEmpty) {
      i = ids.indexOf(tmdb);
      // liste hazırlandıktan sonra eklenmiş: ana sayfadaki Top 10 da bir sonraki yenilemede onu sunucudan göstersin
      if (i >= 0 && !topMine(list[i])) {
        _lib = null;
        _topAt = DateTime(2000);
      }
    }
    return i < 0 ? null : i + 1;
  }

  /// Sunucudaki tüm film ve diziler, sadece kimliklerle (hafif; 1 saat saklanır)
  Future<List<J>> _library() async {
    if (_lib == null || _libUid != api.uid || DateTime.now().difference(_libAt).inMinutes >= 60) {
      _lib = await api.items('/Users/${api.uid}/Items?IncludeItemTypes=Movie,Series&Recursive=true'
          '&Fields=ProviderIds,OriginalTitle&EnableImages=false&EnableUserData=false');
      _libUid = api.uid;
      _libAt = DateTime.now();
    }
    return _lib!;
  }

  /// Sunucundaki film ya da dizinin kimliği, TMDB numarasıyla. Dizinde yoksa (yeni eklenmiş olabilir) dizin tazelenir.
  Future<String?> idOf(String kind, String tmdb) async {
    for (var i = 0; i < 2; i++) {
      for (final x in await _library()) {
        if ((x['Type'] == 'Series') == (kind == 'tv') && '${(x['ProviderIds'] as Map?)?['Tmdb'] ?? ''}' == tmdb) return '${x['Id']}';
      }
      if (DateTime.now().difference(_libAt).inMinutes < 1) break;
      _lib = null;
    }
    return null;
  }

  static Set<String> _genres(J j) => ((j['Genres'] as List?) ?? const []).map((g) => '$g'.toLowerCase().trim()).toSet();
  static bool _anim(Set<String> g) => g.any((x) => x.startsWith('anim'));

  /// Neredeyse her yapımda olan, tek başına benzerlik sayılmayan türler
  static const _generic = {
    'drama', 'dram', 'action', 'aksiyon', 'adventure', 'macera', 'action & adventure', 'aksiyon & macera',
    'aksiyon ve macera', 'action/adventure', 'thriller', 'gerilim',
  };
  static Set<String> _specific(Set<String> g) => g.where((x) => !_generic.contains(x)).toSet();

  /// İki tür kümesinin örtüşmesi (0–1): ortak / toplam
  static double _jac(Set a, Set b) => a.isEmpty || b.isEmpty ? 0 : a.intersection(b).length / a.union(b).length;

  /// Romantik yapım, romantik olmayan aksiyon/savaş/korku yapımına önerilmez
  static bool _romanceClash(Set<String> src, Set<String> cand) {
    bool rom(Set<String> g) => g.any((x) => x.startsWith('roman'));
    bool hard(Set<String> g) => g.any((x) => x.startsWith('action') || x.startsWith('aksiyon') || x.startsWith('war') || x.startsWith('savaş') || x.startsWith('horror') || x.startsWith('korku') || x.contains('science') || x.contains('bilim'));
    return rom(cand) && !rom(src) && hard(src);
  }

  static bool _romanceClashIds(Set src, Set cand) => cand.contains(10749) && !src.contains(10749) && src.any((g) => const {28, 10752, 10759, 27, 878, 10765}.contains(g));

  /// Benzerleri: TMDB önerileri (Seerr) + Jellyfin'in benzerleri, tek puanla sıralı.
  /// Şart: en az bir ortak tür; animasyon ile canlı çekim karışmaz.
  /// [missing]: sunucunda olmayan, Seerr'den istenebilecek benzerler.
  Future<({List<J> have, List<J> missing})> similar(J x, List<J> jf) async {
    final u = api.uid, me = '${x['Id']}';
    final kind = x['Type'] == 'Series' ? 'tv' : 'movie';
    final g0 = _genres(x);
    final items = <String, J>{};
    final score = <String, double>{};
    final tmdbBacked = <String>{}; // TMDB'nin de önerdiği yapımlar
    for (var i = 0; i < jf.length; i++) {
      final id = '${jf[i]['Id']}';
      if (id == me) continue;
      items[id] = jf[i];
      score[id] = (score[id] ?? 0) + 2 * (jf.length - i) / jf.length;
    }
    final missing = <J>[];
    final tm = (x['ProviderIds'] as Map?)?['Tmdb'];
    if (Seerr.I.on && tm != null && '$tm'.isNotEmpty) {
      try {
        final f = await Future.wait<dynamic>([
          Seerr.I.recommendations(kind, '$tm'),
          Seerr.I.details(kind, '$tm').then<J?>((d) => d).catchError((_) => null),
          _library(),
        ]);
        final recs = f[0] as List<J>;
        final det = f[1] as J?;
        final lib = f[2] as List<J>;
        final tg = (((det?['genres']) as List?) ?? const []).map((g) => (g as Map)['id']).toSet();
        final byTmdb = <String, J>{};
        for (final j in lib) {
          final t = (j['ProviderIds'] as Map?)?['Tmdb'];
          if (t != null && '$t'.isNotEmpty) byTmdb['${j['Type'] == 'Series' ? 'tv' : 'movie'}$t'] = j;
        }
        final need = <String>[];
        for (var i = 0; i < recs.length; i++) {
          final r = recs[i];
          final rg = ((r['genreIds'] as List?) ?? const []).toSet();
          if (tg.isNotEmpty && rg.isNotEmpty) {
            if (rg.intersection(tg).isEmpty) continue; // ortak tür yok
            if (tg.contains(16) != rg.contains(16)) continue; // animasyon ↔ canlı çekim
            if (_jac(tg, rg) < .25 || _romanceClashIds(tg, rg)) continue; // türleri çok farklı
          }
          final s = 4 + 3 * (recs.length - i) / recs.length + (r['src'] == 'recommendations' ? 1 : 0);
          final j = byTmdb['$kind${r['id']}'];
          if (j != null) {
            final id = '${j['Id']}';
            if (id == me) continue;
            score[id] = (score[id] ?? 0) + s;
            tmdbBacked.add(id);
            if (!items.containsKey(id)) need.add(id);
          } else if (missing.length < 20 && (r['mediaInfo']?['status'] as num? ?? 0) < 5) {
            missing.add(r);
          }
        }
        if (need.isNotEmpty) {
          final full = await api.items('/Users/$u/Items?Ids=${need.take(40).join(',')}&Fields=$kFields');
          for (final j in full) {
            items['${j['Id']}'] = j;
          }
        }
      } catch (_) {}
    }
    final out = <J>[];
    final sp0 = _specific(g0);
    for (final e in items.entries) {
      final g = _genres(e.value);
      var s = score[e.key] ?? 0;
      final backed = tmdbBacked.contains(e.key);
      if (g0.isNotEmpty && g.isNotEmpty) {
        final shared = g.intersection(g0).length;
        if (shared == 0) continue; // savaş filmine romantik komedi önerme
        if (_anim(g0) != _anim(g)) continue;
        if (_romanceClash(g0, g)) continue; // Avengers → Eternal Sunshine olmasın
        if (!backed) {
          // Sadece Jellyfin önerdiyse sıkı ol: aynı tür (film/dizi) ve "Dram, Aksiyon" gibi
          // genel türler dışında en az bir ortak tür şart (Reacher → Band of Brothers olmasın)
          if (e.value['Type'] != x['Type']) continue;
          if (_jac(g0, g) < .5) continue; // türlerinin en az yarısı ortak olmalı
          final sp = _specific(g);
          if (sp0.isNotEmpty && sp.intersection(sp0).isEmpty) continue;
          if (sp0.isEmpty && shared < 2) continue;
        }
        s += _specific(g).intersection(sp0).length * 2 + shared;
      } else if (!backed) {
        continue; // türü bilinmeyen ve TMDB'nin de önermediği yapım
      }
      s += ((e.value['CommunityRating'] as num?) ?? 6) / 20;
      score[e.key] = s;
      out.add(e.value);
    }
    out.sort((a, b) => (score['${b['Id']}'] ?? 0).compareTo(score['${a['Id']}'] ?? 0));
    return (have: out.take(24).toList(), missing: missing);
  }

  static String _norm(String s) => s.toLowerCase().replaceAll(RegExp(r'[^a-z0-9çğıöşü]'), '');

  /// dizi id → (ne zaman alındı, hangi dilde, sıradaki bölüm). Telefonda saklanır: her açılışta bütün diziler
  /// için takvime yeniden bakılmasın.
  late final Map<String, (DateTime, String, J?)> _next = _readNext();

  Map<String, (DateTime, String, J?)> _readNext() {
    final out = <String, (DateTime, String, J?)>{};
    try {
      (jsonDecode(api.prefs.getString('nextep') ?? '{}') as Map).forEach((k, v) {
        final at = DateTime.fromMillisecondsSinceEpoch((v[0] as num).toInt());
        if (DateTime.now().difference(at).inHours < 6) out['$k'] = (at, '${v[1]}', v[2] == null ? null : J.from(v[2] as Map));
      });
    } catch (_) {}
    return out;
  }

  void _putNext(String sid, J? ep) {
    _next[sid] = (DateTime.now(), L.lang, ep);
    _next.removeWhere((_, v) => DateTime.now().difference(v.$1).inHours >= 6);
    api.prefs.setString('nextep', jsonEncode({for (final e in _next.entries) e.key: [e.value.$1.millisecondsSinceEpoch, e.value.$2, e.value.$3]}));
  }

  /// 6 saat geçerli; bölüm bugün yarın çıkacaksa sunucuya her an düşebilir, o zaman yarım saat
  static bool _fresh((DateTime, String, J?) c) {
    final age = DateTime.now().difference(c.$1), d = c.$3 == null ? null : premiere(c.$3!);
    if (c.$2 != L.lang) return false;
    return d != null && dayDiff(d, DateTime.now()) <= 1 ? age.inMinutes < 30 : age.inHours < 6;
  }

  /// dizi id → TVmaze id (null: TVmaze'de yok). Bulunanlar telefonda saklanır.
  late final Map<String, int?> _maze = () {
    try {
      return <String, int?>{for (final e in (jsonDecode(api.prefs.getString('maze') ?? '{}') as Map).entries) '${e.key}': (e.value as num).toInt()};
    } catch (_) {
      return <String, int?>{};
    }
  }();

  final _mazeAt = <DateTime>[];

  /// TVmaze 10 saniyede 20 isteğe izin verir; sınıra gelince sırasını bekler
  Future<void> _mazeSlot(int cost) async {
    while (true) {
      final now = DateTime.now();
      _mazeAt.removeWhere((t) => now.difference(t) > const Duration(seconds: 10));
      if (_mazeAt.length + cost <= 18) {
        for (var i = 0; i < cost; i++) {
          _mazeAt.add(now);
        }
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10100) - now.difference(_mazeAt.first));
    }
  }

  /// null: gerçekten yok (404). Sınır aşımı ya da ağ hatası istisna fırlatır; önceden ikisi de "yok" sayılıp
  /// akılda tutuluyor, çok dizili kütüphanede bazı diziler "Yakında"da hiç çıkmıyordu.
  Future<dynamic> _mazeGet(String path) async {
    for (var i = 0;; i++) {
      await _mazeSlot(path.startsWith('/lookup') ? 2 : 1); // aramada bir de yönlendirme var
      final r = await http.get(Uri.parse('https://api.tvmaze.com$path')).timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) return jsonDecode(utf8.decode(r.bodyBytes));
      if (r.statusCode == 404) return null;
      if (r.statusCode != 429 || i >= 2) throw ApiError(r.statusCode);
      await Future<void>.delayed(const Duration(seconds: 5));
    }
  }

  /// TVmaze: yayın günleri platforma göre doğru (ör. Paramount+ Cuma); anahtar gerekmez.
  Future<List<J>?> _mazeEpisodes(J series) async {
    final sid = '${series['Id']}';
    final pid = (series['ProviderIds'] as Map?) ?? const {};
    if (!_maze.containsKey(sid)) {
      int? id;
      for (final q in [
        if (pid['Imdb'] != null) 'imdb=${pid['Imdb']}',
        if (pid['Tvdb'] != null) 'thetvdb=${pid['Tvdb']}',
      ]) {
        final r = await _mazeGet('/lookup/shows?$q');
        if (r is Map && r['id'] != null) {
          id = (r['id'] as num).toInt();
          break;
        }
      }
      _maze[sid] = id;
      api.prefs.setString('maze', jsonEncode({for (final e in _maze.entries) if (e.value != null) e.key: e.value}));
    }
    final id = _maze[sid];
    if (id == null) return null;
    final l = await _mazeGet('/shows/$id/episodes');
    return l is List ? l.map((e) => J.from(e as Map)).toList() : null;
  }

  /// Bir dizinin sıradaki bölümü. Tarih TVmaze'den (yoksa Seerr/TMDB'den),
  /// Türkçe ad ve görsel Seerr'den. Sunucunda zaten olan bölümler atlanır.
  Future<J?> nextEpisode(J series) async {
    final sid = '${series['Id']}';
    final c = _next[sid];
    if (c != null && _fresh(c)) return c.$3;
    final tmdb = (series['ProviderIds'] as Map?)?['Tmdb'];
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);

    final have = <String>{};
    try {
      final l = await api.items('/Shows/$sid/Episodes?UserId=${api.uid}&IsMissing=false&Fields=');
      for (final e in l) {
        if (e['LocationType'] == 'Virtual') continue;
        // tek dosyada iki bölüm (S01E01-E02) olabilir
        final a = (e['IndexNumber'] as num?)?.toInt(), b = (e['IndexNumberEnd'] as num?)?.toInt() ?? a;
        for (var n = a ?? 0; n <= (b ?? 0) && n - (a ?? 0) < 20; n++) {
          have.add('${e['ParentIndexNumber']}x$n');
        }
      }
    } catch (_) {}

    int? sn, en;
    String? when, name, still;
    var ok = false;
    // 1) TVmaze
    try {
      final eps = await _mazeEpisodes(series);
      if (eps != null) {
        ok = true;
        for (final e in eps) {
          final at = DateTime.tryParse('${e['airstamp'] ?? ''}')?.toLocal();
          if (at == null || at.isBefore(start)) continue;
          if (e['number'] == null || have.contains('${e['season']}x${e['number']}')) continue;
          sn = (e['season'] as num?)?.toInt();
          en = (e['number'] as num?)?.toInt();
          when = at.toIso8601String();
          name = '${e['name'] ?? ''}';
          final im = e['image'] as Map?;
          if (im?['original'] != null) still = '${im!['original']}';
          break;
        }
      }
    } catch (_) {}
    // 2) Seerr: TVmaze bulamadıysa tarih, bulduysa Türkçe ad ve görsel
    if (Seerr.I.on && tmdb != null && '$tmdb'.isNotEmpty) {
      try {
        if (!ok) {
          final d = await Seerr.I.tv('$tmdb');
          final n = d?['nextEpisodeToAir'] as Map?;
          if (n != null) {
            ok = true;
            final s0 = (n['seasonNumber'] as num?)?.toInt() ?? 0;
            for (final e in [J.from(n), ...await Seerr.I.season('$tmdb', s0).catchError((_) => <J>[])]) {
              final at = DateTime.tryParse('${e['airDate'] ?? ''}');
              if (at == null || at.isBefore(start)) continue;
              if (have.contains('${e['seasonNumber'] ?? s0}x${e['episodeNumber']}')) continue;
              sn = (e['seasonNumber'] as num?)?.toInt() ?? s0;
              en = (e['episodeNumber'] as num?)?.toInt();
              when = '${e['airDate']}';
              name = '${e['name'] ?? ''}';
              if ('${e['stillPath'] ?? ''}'.isNotEmpty) still = 'https://image.tmdb.org/t/p/w780${e['stillPath']}';
              break;
            }
          }
        } else if (sn != null && en != null) {
          for (final e in await Seerr.I.season('$tmdb', sn)) {
            if ((e['episodeNumber'] as num?)?.toInt() != en) continue;
            if ('${e['name'] ?? ''}'.isNotEmpty) name = '${e['name']}';
            if ('${e['stillPath'] ?? ''}'.isNotEmpty) still = 'https://image.tmdb.org/t/p/w780${e['stillPath']}';
            break;
          }
        }
      } catch (_) {}
    }
    if (!ok) return null; // ikisine de ulaşılamadı: önbelleğe yazma, sonra yeniden dene
    J? out;
    if (when != null && en != null) {
      out = <String, dynamic>{
        'Type': 'Episode',
        'Id': sid,
        'SeriesId': sid,
        'SeriesName': series['Name'],
        'Name': name,
        'ParentIndexNumber': sn,
        'IndexNumber': en,
        'PremiereDate': when,
        '_soon': true, // henüz sunucuda yok: önizleyip oynatılamaz
        'ImageTags': {if ((series['ImageTags'] as Map?)?['Thumb'] != null) 'Thumb': series['ImageTags']['Thumb']},
        'BackdropImageTags': series['BackdropImageTags'] ?? const [],
        'SeriesPrimaryImageTag': (series['ImageTags'] as Map?)?['Primary'],
        if (still != null) '_img': still,
      };
    }
    _putNext(sid, out);
    return out;
  }

  Future<List<J>>? _upJob;
  String _upWho = '';

  /// Kütüphanendeki devam eden dizilerin çıkacak bölümleri.
  /// Tarihler TVmaze'den (yoksa Seerr/TMDB'den) gelir; Jellyfin'in bildiği gelecek bölümler de eklenir.
  /// Süren bir tarama varsa onu bekler (ana sayfa açılışta iki kez yenilenebiliyor).
  Future<List<J>> upcoming() {
    final who = '${api.url}|${api.uid}', old = _upJob;
    if (old != null && _upWho == who) return old;
    _upWho = who;
    late final Future<List<J>> job;
    job = _upcoming().whenComplete(() {
      if (identical(_upJob, job)) _upJob = null;
    });
    return _upJob = job;
  }

  Future<List<J>> _upcoming() async {
    final u = api.uid;
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    final r = await Future.wait<List<J>>([
      api
          .items('/Shows/Upcoming?UserId=$u&Limit=80&Fields=$kFields,PremiereDate,LocationType'
              '&EnableImageTypes=Primary,Backdrop,Thumb&ImageTypeLimit=1')
          .catchError((_) => <J>[]),
      api
          .items('/Users/$u/Items?IncludeItemTypes=Series&Recursive=true&SeriesStatus=Continuing'
              '&Fields=ProviderIds,$kFields&EnableImageTypes=Primary,Backdrop,Thumb&ImageTypeLimit=1'), // alınamazsa hata: eldeki satır kalsın
    ]);
    final fromSeerr = <J>[];
    final shows = r[1];
    for (var i = 0; i < shows.length; i += 8) {
      final part = shows.sublist(i, i + 8 > shows.length ? shows.length : i + 8);
      final got = await Future.wait(part.map(nextEpisode));
      fromSeerr.addAll(got.whereType<J>());
    }
    final seen = <String>{};
    final all = <J>[];
    for (final e in [...r[0].where((e) => e['LocationType'] == 'Virtual' || e['LocationType'] == null), ...fromSeerr]) {
      final d = premiere(e);
      if (d == null || d.isBefore(start)) continue;
      if (!seen.add('${e['SeriesId']}|${e['ParentIndexNumber']}|${e['IndexNumber']}')) continue;
      all.add(e);
    }
    return all..sort((a, b) => premiere(a)!.compareTo(premiere(b)!));
  }

  /// Yayın günü. Jellyfin saati bilmez, günü gece yarısı (UTC) olarak verir; yerel saate çevrilince
  /// Amerika'da bir gün erken görünüyordu. TVmaze'den gelenler gerçek saatlidir, onlar çevrilir.
  static DateTime? premiere(J e) {
    final s = '${e['PremiereDate'] ?? ''}';
    final d = DateTime.tryParse(s);
    if (d == null) return null;
    return RegExp(r'T00:00:00(\.0+)?Z$').hasMatch(s) ? DateTime(d.year, d.month, d.day) : d.toLocal();
  }

  // ---------- seri sırası ----------
  Map<String, String>? _boxOf; // film id → koleksiyon id
  Map<String, J> _boxes = {};
  Future<void>? _indexing;

  bool _boxPartial = false; // bazı koleksiyonların içi okunamadı

  Future<void> _index() async {
    var partial = false;
    final u = api.uid;
    final boxes = await api.items('/Users/$u/Items?IncludeItemTypes=BoxSet&Recursive=true&Limit=500');
    final map = <String, String>{};
    _boxes = {for (final b in boxes) '${b['Id']}': b};
    final ids = boxes.map((b) => '${b['Id']}').toList();
    for (var i = 0; i < ids.length; i += 8) {
      final part = ids.sublist(i, i + 8 > ids.length ? ids.length : i + 8);
      await Future.wait(part.map((bid) async {
        try {
          final kids = await api.items('/Users/$u/Items?ParentId=$bid&Limit=200');
          for (final k in kids) {
            map.putIfAbsent('${k['Id']}', () => bid);
          }
        } catch (_) {
          partial = true;
        }
      }));
    }
    _boxPartial = partial;
    _boxOf = map;
    _indexedAt = DateTime.now();
  }

  DateTime _indexedAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// Verilen filmlerin koleksiyonları: film id → (koleksiyon id, adı). İndirilenleri gruplamak için.
  /// Koleksiyonların tamamı okunamadıysa null: eksik bilgiyle "koleksiyonu yok" denmesin.
  Future<Map<String, ({String id, String name})>?> boxesFor(Iterable<String> ids) async {
    await seriesOrder(''); // dizini hazırla / eskiyse tazele
    if (_boxOf == null || _boxPartial) return null;
    final out = <String, ({String id, String name})>{};
    for (final id in ids) {
      final bid = _boxOf?[id];
      if (bid == null) continue;
      out[id] = (id: bid, name: '${_boxes[bid]?['Name'] ?? 'Koleksiyon'}');
    }
    return out;
  }

  /// Bu filmin bağlı olduğu koleksiyon ve içindekiler, çıkış sırasına göre.
  Future<({J box, List<J> items})?> seriesOrder(String id) async {
    // koleksiyonlar sonradan oluşabilir / yeni filmler eklenebilir: 10 dk'dan eskiyse yeniden oku
    if (_boxOf != null && DateTime.now().difference(_indexedAt) > const Duration(minutes: 10)) {
      _boxOf = null;
      _indexing = null;
    }
    if (_boxOf == null) {
      _indexing ??= _index().catchError((_) {
        _indexing = null;
      });
      await _indexing;
    }
    final bid = _boxOf?[id];
    if (bid == null) return null;
    final films = await collectionItems(bid);
    if (films.length < 2) return null;
    return (box: _boxes[bid] ?? <String, dynamic>{'Id': bid, 'Name': 'Seri'}, items: films);
  }

  /// Koleksiyonun içindekiler, çıkış sırasıyla
  Future<List<J>> collectionItems(String bid) async {
    final kids = await api.items('/Users/${api.uid}/Items?ParentId=$bid&Fields=$kFields,PremiereDate'
        '&SortBy=PremiereDate,ProductionYear,SortName&SortOrder=Ascending&Limit=200');
    return kids.where((k) => k['Type'] == 'Movie' || k['Type'] == 'Series').toList();
  }
}

// =================== Top 10 ===================
/// Listedeki öğe sunucuda mı? Olmayanlar Seerr bilgisidir.
bool topMine(J x) => x['mediaType'] == null;
String topTitle(J x) => '${x['Name'] ?? x['title'] ?? x['name'] ?? ''}';

/// "Polisiye · 2026"
String topMeta(J x) => [
      ...((x['Genres'] as List?) ?? const []).take(1).map((g) => '$g'),
      '${x['ProductionYear'] ?? '${x['releaseDate'] ?? x['firstAirDate'] ?? ''}'.split('-').first}',
    ].where((s) => s.isNotEmpty).join(' · ');

/// Yatay görsel (16:9)
String topWide(J x) {
  if (topMine(x)) return wideImg(x).url;
  final b = Seerr.poster(x['backdropPath'], 780);
  return b.isNotEmpty ? b : Seerr.poster(x['posterPath'], 500);
}

/// Sunucundaysa kendi sayfası, değilse Seerr sayfası (oradan istenir)
void openTop(BuildContext c, J x) => topMine(x) ? openItem(c, x) : openSeerr(c, x);

/// Sunucunda olanlarda ✓, istenmişlerde saat; Keşfet'teki işaretlerin aynısı
class TopBadge extends StatelessWidget {
  final J x;
  final double size;
  const TopBadge(this.x, {super.key, this.size = 24});

  @override
  Widget build(BuildContext context) {
    final mine = topMine(x);
    final st = ((x['mediaInfo'] as Map?)?['status'] as num?)?.toInt() ?? 1;
    if (!mine && st != 2 && st != 3) return const SizedBox.shrink();
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: mine ? const Color(0xFF34C759) : const Color(0xE6000000), shape: BoxShape.circle),
      child: Icon(mine ? CupertinoIcons.checkmark : CupertinoIcons.clock, size: size * .62, color: const Color(0xFFFFFFFF)),
    );
  }
}

/// Detay sayfası: "TOP 10  Filmlerde 5 numara"
class TopRank extends StatelessWidget {
  final int n;
  final bool series;
  const TopRank(this.n, {super.key, this.series = false});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        builder: (_, v, child) => Opacity(opacity: v, child: child),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            decoration: BoxDecoration(color: kAccent, borderRadius: BorderRadius.circular(6)),
            child: const Text('TOP 10',
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: 11, height: 1.1, fontWeight: FontWeight.w900, letterSpacing: .2, color: Color(0xFF0B0B0D))),
          ),
          const SizedBox(width: 9),
          Flexible(
            child: Text(tf(series ? 'Dizilerde {n} numara' : 'Filmlerde {n} numara', {'n': n}),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -.2)),
          ),
        ]),
      );
}

/// Filmler | Diziler
class TopTabs extends StatelessWidget {
  final TopLists top;
  const TopTabs(this.top, {super.key});

  @override
  Widget build(BuildContext context) {
    if (top.movies.isEmpty || top.series.isEmpty) return const SizedBox.shrink();
    final kind = Discover.I.topKind;
    Widget tab(String k, String label, bool on) => Semantics(
          button: true,
          selected: on,
          child: Pressable(
            haptic: true,
            onTap: () => kind.value = k,
            child: SizedBox(
              height: 44,
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 32,
                  padding: const EdgeInsets.symmetric(horizontal: 13),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: on ? const Color(0x2EFFFFFF) : const Color(0x00FFFFFF),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: T(label,
                      maxLines: 1,
                      style: TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600, color: on ? const Color(0xFFF5F5F7) : const Color(0x99F5F5F7))),
                ),
              ),
            ),
          ),
        );
    return ValueListenableBuilder<String>(
      valueListenable: kind,
      builder: (_, k, __) => Row(mainAxisSize: MainAxisSize.min, children: [
        tab('movie', 'Filmler', k == 'movie'),
        tab('tv', 'Diziler', k == 'tv'),
      ]),
    );
  }
}

/// Seçili sekmenin listesi; biri boşsa öbürü
class TopPick extends StatelessWidget {
  final TopLists top;
  final Widget Function(BuildContext, String kind, List<J>) builder;
  const TopPick(this.top, {super.key, required this.builder});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: Discover.I.topKind,
        builder: (c, k, _) {
          final kk = top.of(k).isNotEmpty ? k : (k == 'tv' ? 'movie' : 'tv');
          return builder(c, kk, top.of(kk));
        },
      );
}

/// Seerr bağlı değilse ya da ulaşılamıyorsa kısa not
class TopNote extends StatelessWidget {
  const TopNote({super.key});

  @override
  Widget build(BuildContext context) {
    final note = Discover.I.topNote;
    if (note.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 22, pad, 0),
      child: Pressable(
        onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const SeerrSettingsScreen())),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0x0DFFFFFF), borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Icon(CupertinoIcons.rosette, color: kAccent),
            const SizedBox(width: 12),
            Expanded(
              child: T(
                  note == 'seerr'
                      ? 'Top 10 listesi Seerr üzerinden gelir. Profil → Seerr\'den bağlayınca burada görünür.'
                      : 'Top 10 için Seerr\'e ulaşılamadı. Profil → Seerr\'den bağlantıyı dene.',
                  style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xB8F5F5F7))),
            ),
            const Icon(CupertinoIcons.chevron_right, color: _muted),
          ]),
        ),
      ),
    );
  }
}

class Top10Shelf extends StatelessWidget {
  final TopLists top;
  const Top10Shelf(this.top, {super.key});

  @override
  Widget build(BuildContext context) {
    if (top.isEmpty) return const TopNote();
    final pad = hPad(context);
    final w = MediaQuery.sizeOf(context).width > kWide ? 150.0 : 122.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad + 4, 14, pad - 4, 0),
        child: Row(children: [
          const Expanded(
            child: T('Bugün Top 10',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
          ),
          TopTabs(top),
        ]),
      ),
      SizedBox(
        height: w * 1.5 + 60,
        child: TopPick(top,
            builder: (_, k, l) => ListView.separated(
                  key: PageStorageKey('top-$k'),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
                  itemCount: l.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 14),
                  itemBuilder: (c, i) => _TopCard(l[i], i + 1, w),
                )),
      ),
    ]);
  }
}

String? posterUrl(J x, {int w = 400}) {
  final t = (x['ImageTags'] as Map?)?['Primary'], st = x['SeriesPrimaryImageTag'];
  // bölümün kendi resmi yatay bir karedir, dikey afiş dizininkidir
  if (t != null && !(x['Type'] == 'Episode' && st != null)) return Api.I.image('${x['Id']}', 'Primary', tag: '$t', w: w);
  if (st != null && x['SeriesId'] != null) return Api.I.image('${x['SeriesId']}', 'Primary', tag: '$st', w: w);
  return null;
}

class _TopCard extends StatelessWidget {
  final J x;
  final int n;
  final double w;
  const _TopCard(this.x, this.n, this.w);

  @override
  Widget build(BuildContext context) {
    final mine = topMine(x);
    final img = mine ? posterUrl(x) : Seerr.poster(x['posterPath'], 342);
    final meta = topMeta(x);
    return Semantics(
      button: true,
      label: '$n. ${topTitle(x)}${mine ? ', ${tx('sunucunda var')}' : ''}',
      child: Pressable(
        onTap: () => openTop(context, x),
        onLongPress: mine ? () => showPreview(context, x) : null,
        child: SizedBox(
          width: w,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: w,
              height: w * 1.5,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(12),
                boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 8))],
              ),
              child: Stack(fit: StackFit.expand, children: [
                if (img == null || img.isEmpty)
                  Center(child: Padding(padding: const EdgeInsets.all(8), child: Text(topTitle(x), textAlign: TextAlign.center)))
                else
                  netImg(img),
                Positioned(right: 6, top: 6, child: TopBadge(x)),
              ]),
            ),
            const SizedBox(height: 8),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(
                width: n >= 10 ? 34 : 22,
                child: T('$n',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1, letterSpacing: -1, color: kAccent)),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(topTitle(x),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  T(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: _muted)),
                ]),
              ),
            ]),
          ]),
        ),
      ),
    );
  }
}

// =================== Yakında ===================
const _days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
const _months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

String dayLabel(DateTime d, {bool short = false}) {
  final now = DateTime.now();
  final x = DateTime(d.year, d.month, d.day);
  final diff = dayDiff(x, now);
  if (diff < 0) return 'Yakında'; // günü geçmiş duyuru: "Cuma" yazınca önümüzdeki cuma sanılıyordu
  if (diff == 0) return 'Bugün';
  if (diff == 1) return 'Yarın';
  if (short && diff < 7) return _days[x.weekday - 1];
  return '${tx(_days[x.weekday - 1])}, ${x.day} ${tx(_months[x.month - 1])}';
}

String _epLine(J e) => [
      if (e['ParentIndexNumber'] != null && e['IndexNumber'] != null) epMark(e),
      if ('${e['Name'] ?? ''}'.isNotEmpty && !'${e['Name']}'.startsWith('Episode') && !'${e['Name']}'.startsWith('Bölüm'))
        '${e['Name']}',
    ].join(' · ');

class UpcomingShelf extends StatelessWidget {
  final List<J> items;
  const UpcomingShelf(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context);
    final sw = MediaQuery.sizeOf(context).width;
    final cw = sw > kWide ? cardWidth(context) : sw * .56;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad + 4, 22, pad, 2),
        child: Pressable(
          onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => UpcomingScreen(initial: items))),
          child: const Row(mainAxisSize: MainAxisSize.min, children: [
            T('Yakında', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
            Icon(CupertinoIcons.chevron_right, size: 24, color: Color(0x99F5F5F7)),
          ]),
        ),
      ),
      SizedBox(
        height: cw * 9 / 16 + 74,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 18),
          itemCount: items.length > 12 ? 12 : items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (c, i) {
            final e = items[i];
            final d = Discover.premiere(e)!;
            return SizedBox(
              width: cw,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Stack(children: [
                  WideCard(e, width: cw, text: true),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: Glass(
                      radius: 10,
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      child: T(dayLabel(d, short: true), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ),
                ]),
                const SizedBox(height: 8),
                Text('${e['SeriesName'] ?? e['Name'] ?? ''}',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                T(_epLine(e), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _muted)),
              ]),
            );
          },
        ),
      ),
    ]);
  }
}

/// Tam sayfa takvim: günlere göre gruplu
class UpcomingScreen extends StatefulWidget {
  final List<J>? initial;
  const UpcomingScreen({super.key, this.initial});
  @override
  State<UpcomingScreen> createState() => _UpcomingScreenState();
}

class _UpcomingScreenState extends State<UpcomingScreen> {
  late List<J>? list = widget.initial;
  String err = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final l = await Discover.I.upcoming();
      if (mounted) setState(() => list = l);
    } catch (e) {
      if (mounted && list == null) setState(() => err = tf('Takvim alınamadı.\n{e}', {'e': e}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = 16.0;
    final l = list;
    final groups = <String, List<J>>{};
    for (final e in l ?? const <J>[]) {
      (groups[dayLabel(Discover.premiere(e)!)] ??= []).add(e);
    }
    return Readable(child: CupertinoPageScaffold(
      backgroundColor: kBg,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: sideSlivers([
          iosNav('Yakında', back: 'Ana sayfa'),
          CupertinoSliverRefreshControl(onRefresh: load),
          if (err.isNotEmpty)
            SliverFillRemaining(hasScrollBody: false, child: ErrorView(err, retry: load))
          else if (l == null)
            const SliverFillRemaining(hasScrollBody: false, child: Loading())
          else if (l.isEmpty)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: EdgeInsets.fromLTRB(40, 0, 40, 120),
                child: Center(
                  child: T(
                      'Yakında çıkacak bölüm yok. Kütüphanendeki devam eden dizilerin yeni bölüm tarihi açıklanınca burada görünür.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: _muted, height: 1.4)),
                ),
              ),
            )
          else
            for (final g in groups.entries) ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad + 4, 20, pad, 8),
                  child: Text(upper(tx(g.key)),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: .5, color: _muted)),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                sliver: SliverList.separated(
                  itemCount: g.value.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (c, i) {
                    final e = g.value[i];
                    return Pressable(
                      onTap: () => openItem(c, e),
                      child: Row(children: [
                        WideCard(e, width: 112, text: true, onTap: () => openItem(c, e)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${e['SeriesName'] ?? ''}',
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            T(_epLine(e), maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _muted)),
                          ]),
                        ),
                      ]),
                    );
                  },
                ),
              ),
            ],
          const SliverToBoxAdapter(child: SizedBox(height: 60)),
        ]),
      ),
    ));
  }
}

/// Dizi sayfası: "Yeni bölüm · Cuma, 27 Kasım"
class NextEpisodeRow extends StatelessWidget {
  final J ep;
  const NextEpisodeRow(this.ep, {super.key});

  @override
  Widget build(BuildContext context) {
    final d = Discover.premiere(ep)!;
    final days = dayDiff(d, DateTime.now());
    final when = dayLabel(d);
    final left = days >= 2 ? tf('{n} gün sonra', {'n': days}) : '';
    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Color(0xFFFFFFFF).withAlpha(18),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Color(0xFFFFFFFF).withAlpha(20)),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: kAccent.withAlpha(36), borderRadius: BorderRadius.circular(12)),
          child: Icon(CupertinoIcons.calendar, size: 20, color: kAccent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(tf('Yeni bölüm · {w}', {'w': when}), style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            T([_epLine(ep), if (left.isNotEmpty) left].where((x) => x.isNotEmpty).join(' · '),
                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _muted)),
          ]),
        ),
      ]),
    );
  }
}

// =================== Poster ızgarası (Koleksiyon / Benzerleri) ===================
class PosterTile extends StatelessWidget {
  final J x;
  final int? n;
  final bool current;
  const PosterTile(this.x, {super.key, this.n, this.current = false});

  @override
  Widget build(BuildContext context) {
    final img = posterUrl(x);
    final seen = x['UserData']?['Played'] == true;
    return Semantics(
      button: true,
      label: '${n != null ? '$n. ' : ''}${x['Name'] ?? ''}${current ? ', ${tx('şu an açık')}' : ''}',
      child: Pressable(
        onTap: current ? null : () => openItem(context, x),
        onLongPress: canPreview(x) ? () => showPreview(context, x) : null,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(10),
            border: current ? Border.all(color: kBlue, width: 2) : null,
          ),
          child: Stack(fit: StackFit.expand, children: [
            if (img != null)
              netImg(img)
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Text('${x['Name'] ?? ''}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            if (n != null)
              Positioned(
                left: 6,
                top: 6,
                child: Container(
                  height: 22,
                  constraints: const BoxConstraints(minWidth: 22),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: current ? kBlue : const Color(0xB3000000), borderRadius: BorderRadius.circular(11)),
                  child: T('$n', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: current ? kInk : Color(0xFFFFFFFF))),
                ),
              ),
            if (seen)
              const Positioned(right: 6, top: 6, child: Icon(CupertinoIcons.checkmark_circle_fill, size: 20, color: Color(0xFFFFFFFF))),
            if (((x['UserData']?['PlayedPercentage'] as num?) ?? 0) > 0 && !seen)
              Positioned(
                left: 6,
                right: 6,
                bottom: 6,
                height: 3,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearBar(
                      value: (x['UserData']['PlayedPercentage'] as num) / 100, color: kBlue, backgroundColor: const Color(0x40FFFFFF)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

int posterCols(double w) => w > kSplit ? 6 : (w > kWide ? 5 : 3);

SliverPadding posterGrid(List<J> list, double pad, double w, {bool numbered = false, String? current}) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: posterCols(w), mainAxisSpacing: 10, crossAxisSpacing: 10, childAspectRatio: 2 / 3),
        delegate: SliverChildBuilderDelegate(
          (c, i) => PosterTile(list[i], n: numbered ? i + 1 : null, current: '${list[i]['Id']}' == current),
          childCount: list.length,
        ),
      ),
    );

// =================== Koleksiyon sayfası ===================
class CollectionScreen extends StatefulWidget {
  final String id;
  const CollectionScreen({super.key, required this.id});
  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  J? box;
  List<J>? items;
  String err = '';

  @override
  void initState() {
    super.initState();
    load();
    refreshBus.addListener(load);
  }

  @override
  void dispose() {
    refreshBus.removeListener(load);
    super.dispose();
  }

  Future<void> load() async {
    try {
      final r = await Future.wait<dynamic>([Api.I.item(widget.id), Discover.I.collectionItems(widget.id)]);
      if (mounted) {
        setState(() {
          box = r[0] as J;
          items = r[1] as List<J>;
          err = '';
        });
      }
    } catch (e) {
      // yenileme başarısızsa açık sayfa kalsın
      if (mounted && items == null) setState(() => err = tf('Koleksiyon yüklenemedi.\n{e}', {'e': e}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final top = MediaQuery.paddingOf(context).top;
    final pad = hPad(context);
    final b = box, l = items;
    Widget back() => Positioned(
          left: 14,
          top: top + 8,
          child: GlassIcon(CupertinoIcons.chevron_back, tooltip: 'Geri', onTap: () => Navigator.of(context).maybePop()),
        );
    if (err.isNotEmpty || b == null || l == null) {
      return CupertinoPageScaffold(
        backgroundColor: kBg,
        child: Stack(children: [
          Positioned.fill(child: err.isNotEmpty ? ErrorView(err, retry: load) : const Loading()),
          back(),
        ]),
      );
    }
    if (l.isEmpty) {
      return CupertinoPageScaffold(
        backgroundColor: kBg,
        child: Stack(children: [
          const Center(child: T('Sonuç yok', style: TextStyle(color: _muted))),
          back(),
        ]),
      );
    }
    bool played(J v) => v['UserData']?['Played'] == true;
    num pos(J v) => (v['UserData']?['PlaybackPositionTicks'] as num?) ?? 0;
    final seen = l.where(played).length;
    final next = l.firstWhere((v) => pos(v) > 0 && !played(v), orElse: () => l.firstWhere((v) => !played(v), orElse: () => l.first));
    final idx = l.indexOf(next) + 1;
    final label = pos(next) > 0 && !played(next)
        ? tf('Devam et · {i}. {n}', {'i': idx, 'n': next['Name'] ?? ''})
        : seen == 0
            ? 'Sırayla izle'
            : seen == l.length
                ? 'Baştan izle'
                : tf('Sıradaki · {i}. {n}', {'i': idx, 'n': next['Name'] ?? ''});
    final heroH = w > kWide ? heroHeight(context, .46) : (w * 9 / 16 + top).roundToDouble();
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: Stack(children: [
        CustomScrollView(physics: const BouncingScrollPhysics(), slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: heroH,
              child: Stack(fit: StackFit.expand, children: [
                netImg(backdrop(b), align: const Alignment(.3, -.4)),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x660B0B0D), Color(0x000B0B0D), kBg],
                        stops: [0, .45, 1]),
                  ),
                ),
              ]),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 0),
            sliver: SliverList.list(children: [
              Text('${b['Name'] ?? ''}', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, letterSpacing: -.8, height: 1.1)),
              const SizedBox(height: 6),
              T('${tf('Koleksiyon · {n} yapım', {'n': l.length})} · ${seen == 0 ? tx('hiçbiri izlenmedi') : tf('{n} tanesi izlendi', {'n': seen})}',
                  style: const TextStyle(fontSize: 13, color: Color(0xB8F5F5F7))),
              if (seen > 0) ...[
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearBar(
                      value: seen / l.length, minHeight: 4, color: kBlue, backgroundColor: Color(0xFFFFFFFF).withAlpha(38)),
                ),
              ],
              const SizedBox(height: 16),
              PillButton(label, icon: CupertinoIcons.play_fill, height: 50, expand: true, onTap: () {
                if (next['Type'] == 'Series') {
                  openItem(context, next);
                } else {
                  openPlayer(context, next, restart: seen == l.length);
                }
              }),
              if ('${b['Overview'] ?? ''}'.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('${b['Overview']}', style: const TextStyle(fontSize: 14, height: 1.5, color: Color(0xD9F5F5F7))),
              ],
              const SizedBox(height: 22),
              const T('Çıkış sırasıyla', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
              const SizedBox(height: 12),
            ]),
          ),
          posterGrid(l, pad, w, numbered: true),
          const SliverToBoxAdapter(child: SizedBox(height: 60)),
        ]),
        back(),
      ]),
    );
  }
}
