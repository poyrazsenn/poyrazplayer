import 'package:flutter/cupertino.dart';

import 'api.dart';
import 'discover.dart';
import 'explore.dart';
import 'nav.dart';
import 'l10n.dart';
import 'seerr.dart';
import 'util.dart';
import 'widgets.dart';
import 'youtube.dart';

/// Yönetici duyuruları ("21 Aralık günü yayında"): Poyraz Tema eklentisi (1.9+) tutar.
/// Eklenti yoksa ya da eskiyse liste boş gelir, satır görünmez.
class Announce {
  Announce._();

  /// Sunucuya ulaşılamazsa null (boş liste "duyuru yok" demek).
  static Future<List<J>?> upcoming() async {
    try {
      final r = await Api.I.get('/PoyrazTema/Announce/Upcoming');
      return r is List ? r.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <J>[];
    } on ApiError catch (e) {
      return e.code >= 500 ? null : <J>[];
    } catch (_) {
      return null;
    }
  }

  /// Bugün açılan duyurular, sunucundaki öğeler olarak ("Bugün yayında"). Poyraz Tema 1.13+; eskisinde boş gelir.
  static Future<List<J>?> today() async {
    try {
      final r = await Api.I.get('/PoyrazTema/Announce/Today');
      final ids = [if (r is List) for (final e in r) if (e is Map && '${e['ItemId'] ?? ''}'.isNotEmpty) '${e['ItemId']}'];
      if (ids.isEmpty) return <J>[];
      return await Api.I.items('/Users/${Api.I.uid}/Items?Ids=${ids.join(',')}&Fields=$kFields,DateCreated');
    } on ApiError catch (e) {
      return e.code >= 500 ? null : <J>[];
    } catch (_) {
      return null;
    }
  }

  /// Seerr sayfası için başlangıç bilgisi (Seerr uygulamada bağlı olmasa da sayfa bununla açılır)
  static J seed(J a) {
    final tv = a['Kind'] == 'tv';
    return {
      'mediaType': tv ? 'tv' : 'movie',
      'id': a['TmdbId'],
      tv ? 'name' : 'title': a['Title'],
      'posterPath': a['PosterPath'],
      if ('${a['BackdropPath'] ?? ''}'.isNotEmpty) 'backdropPath': a['BackdropPath'],
      'overview': a['Overview'],
      tv ? 'firstAirDate' : 'releaseDate': a['Date'],
      '_ann': true,
      // duyurudaki sunucuya geliş tarihi (TMDB'deki vizyon tarihi değil)
      '_annDate': a['Date'],
      if ('${a['PrevDate'] ?? ''}'.isNotEmpty) '_annPrev': a['PrevDate'],
      if ('${a['TrailerUrl'] ?? ''}'.isNotEmpty) '_trailer': a['TrailerUrl'],
      // fragman sunucuya indirildiyse bizim oynatıcıda oynar
      if (a['HasTrailer'] == true) '_local': a['Id'],
      // yalnızca yeni bölümleri duyurulan, sunucunda zaten olan dizi (Poyraz Tema 1.14+)
      if ('${a['SeriesId'] ?? ''}'.isNotEmpty) '_series': a['SeriesId'],
    };
  }

  static Future<void> open(BuildContext c, J a) => openSeerr(c, seed(a));

  static bool hasTrailer(J a) => a['HasTrailer'] == true || youtubeId('${a['TrailerUrl'] ?? ''}') != null;

  /// Fragman: sunucuya indirildiyse bizim oynatıcıda, değilse gömülü YouTube ekranında
  static Future<void> trailer(BuildContext c, J a) => a['HasTrailer'] == true
      ? openAnnounceTrailer(c, '${a['Id']}', title: '${a['Title'] ?? ''}')
      : openTrailer(c, '${a['TrailerUrl']}', title: '${a['Title'] ?? ''}');

  static DateTime? date(J a) => DateTime.tryParse('${a['Date'] ?? ''}');

  /// Günü geçti ama yapım sunucuya hâlâ eklenmedi (eklenti 30 gün daha listede tutar): tarih gösterilmez
  static bool overdue(J a) {
    final d = date(a);
    return d != null && dayDiff(d, DateTime.now()) < 0;
  }

  /// Tarihi ileri alındı mı (Poyraz Tema 1.10.3+)
  static bool late(J a) {
    final d = date(a), prev = DateTime.tryParse('${a['PrevDate'] ?? ''}');
    return d != null && prev != null && d.isAfter(prev);
  }

  /// Bildirimden: yalnızca TMDB kimliği ve tür gelir
  static Future<void> openTmdb(BuildContext c, int tmdb, String mt) async {
    // duyuru hâlâ duruyorsa onun bilgileriyle (fragman dahil) aç
    final a = (await upcoming().timeout(const Duration(seconds: 4), onTimeout: () => null) ?? const <J>[])
        .where((x) => x['TmdbId'] == tmdb && (x['Kind'] == 'tv') == (mt == 'tv')) // film ve dizi kimlikleri çakışabilir
        .firstOrNull;
    if (!c.mounted) return;
    await Navigator.of(c).push(CupertinoPageRoute(
        builder: (_) => SeerrDetailScreen(
            type: mt == 'tv' ? 'tv' : 'movie', id: '$tmdb', seed: a != null ? seed(a) : {'mediaType': mt, 'id': tmdb, '_ann': true})));
  }
}

/// Yeşil "Yeni eklendi" etiketi
class NewTag extends StatelessWidget {
  const NewTag({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xFF34C759), borderRadius: BorderRadius.circular(9)),
        child: const T('Yeni eklendi',
            maxLines: 1, style: TextStyle(fontSize: 11, height: 1.2, fontWeight: FontWeight.w800, color: Color(0xFF0B0B0D))),
      );
}

/// Ana sayfadaki "Bugün yayında" satırı: duyurulan ve bugün açılan yapımlar
class TodayShelf extends StatelessWidget {
  final List<J> items;
  const TodayShelf(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context);
    final wide = MediaQuery.sizeOf(context).width > kWide;
    final w = wide ? 360.0 : items.length == 1 ? MediaQuery.sizeOf(context).width - pad * 2 : 290.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad + 4, 22, pad, 10),
        child: const T('Bugün yayında', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
      ),
      SizedBox(
        height: w * 9 / 16,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: pad),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (c, i) {
            final x = items[i];
            return Semantics(
              button: true,
              label: '${x['Name'] ?? ''}',
              child: Pressable(
                onTap: () => openItem(c, x),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    width: w,
                    child: Stack(fit: StackFit.expand, children: [
                      const ColoredBox(color: Color(0xFF1C1C21)),
                      netImg(backdrop(x)),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                              begin: Alignment(0, -.1), end: Alignment.bottomCenter, colors: [Color(0x000B0B0D), Color(0xCC0B0B0D)]),
                        ),
                      ),
                      const Positioned(left: 12, top: 12, child: NewTag()),
                      Positioned(
                        left: 14,
                        right: 14,
                        bottom: 12,
                        child: Text('${x['Name'] ?? ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 22, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -.5)),
                      ),
                    ]),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}

/// Ana sayfadaki "Yakında sunucunda" satırı
class AnnounceShelf extends StatelessWidget {
  final List<J> items;
  const AnnounceShelf(this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context);
    final sw = MediaQuery.sizeOf(context).width;
    final w = sw > kWide ? 150.0 : 118.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad + 4, 22, pad, 2),
        child: const T('Yakında sunucunda', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
      ),
      SizedBox(
        height: w * 1.5 + 58,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 10),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (c, i) {
            final a = items[i];
            final d = DateTime.tryParse('${a['Date'] ?? ''}');
            // tarihi ileri alındıysa (Poyraz Tema 1.10.3+): "Ertelendi"
            final prev = DateTime.tryParse('${a['PrevDate'] ?? ''}');
            final late = d != null && prev != null && d.isAfter(prev);
            final img = Seerr.poster(a['PosterPath'], 342);
            return Pressable(
              onTap: () => Announce.open(c, a),
              child: SizedBox(
                width: w,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Stack(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox(
                        width: w,
                        height: w * 1.5,
                        child: img.isEmpty
                            ? const ColoredBox(color: Color(0xFF1C1C21))
                            : netImg(img, error: const ColoredBox(color: Color(0xFF1C1C21))),
                      ),
                    ),
                    if (d != null)
                      Positioned(
                        left: 6,
                        top: 6,
                        child: Glass(
                          radius: 9,
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          child: T(dayLabel(d, short: true), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    if (late)
                      Positioned(
                        left: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                          decoration: BoxDecoration(color: const Color(0xE6FF9F0A), borderRadius: BorderRadius.circular(9)),
                          child: const T('Ertelendi', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0B0B0D))),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 7),
                  Text('${a['Title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  if ('${a['Note'] ?? ''}'.isNotEmpty)
                    Text('${a['Note']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
