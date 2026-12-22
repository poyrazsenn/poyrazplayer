import 'package:flutter/cupertino.dart';

import 'api.dart';
import 'discover.dart';
import 'explore.dart';
import 'l10n.dart';
import 'seerr.dart';
import 'util.dart';
import 'widgets.dart';
import 'youtube.dart';

/// Yönetici duyuruları ("21 Aralık günü yayında"): Poyraz Tema eklentisi (1.9+) tutar.
/// Eklenti yoksa ya da eskiyse liste boş gelir, satır görünmez.
class Announce {
  Announce._();

  static Future<List<J>> upcoming() async {
    try {
      final r = await Api.I.get('/PoyrazTema/Announce/Upcoming');
      return r is List ? r.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <J>[];
    } catch (_) {
      return <J>[];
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
    };
  }

  static Future<void> open(BuildContext c, J a) => openSeerr(c, seed(a));

  static bool hasTrailer(J a) => a['HasTrailer'] == true || youtubeId('${a['TrailerUrl'] ?? ''}') != null;

  /// Fragman: sunucuya indirildiyse bizim oynatıcıda, değilse gömülü YouTube ekranında
  static Future<void> trailer(BuildContext c, J a) => a['HasTrailer'] == true
      ? openAnnounceTrailer(c, '${a['Id']}', title: '${a['Title'] ?? ''}')
      : openTrailer(c, '${a['TrailerUrl']}', title: '${a['Title'] ?? ''}');

  static DateTime? date(J a) => DateTime.tryParse('${a['Date'] ?? ''}');

  /// Tarihi ileri alındı mı (Poyraz Tema 1.10.3+)
  static bool late(J a) {
    final d = date(a), prev = DateTime.tryParse('${a['PrevDate'] ?? ''}');
    return d != null && prev != null && d.isAfter(prev);
  }

  /// Bildirimden: yalnızca TMDB kimliği ve tür gelir
  static Future<void> openTmdb(BuildContext c, int tmdb, String mt) async {
    // duyuru hâlâ duruyorsa onun bilgileriyle (fragman dahil) aç
    final a = (await upcoming().timeout(const Duration(seconds: 4), onTimeout: () => <J>[]))
        .where((x) => x['TmdbId'] == tmdb)
        .firstOrNull;
    if (!c.mounted) return;
    await Navigator.of(c).push(CupertinoPageRoute(
        builder: (_) => SeerrDetailScreen(
            type: mt == 'tv' ? 'tv' : 'movie', id: '$tmdb', seed: a != null ? seed(a) : {'mediaType': mt, 'id': tmdb, '_ann': true})));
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
    final w = sw > 700 ? 150.0 : 118.0;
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
                            : Image.network(img, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const ColoredBox(color: Color(0xFF1C1C21))),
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
                  T('${a['Title'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  if ('${a['Note'] ?? ''}'.isNotEmpty)
                    T('${a['Note']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
                ]),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
