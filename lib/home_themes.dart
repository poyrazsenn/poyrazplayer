import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'discover.dart';
import 'l10n.dart';
import 'nav.dart';
import 'util.dart';
import 'widgets.dart';

/// Destekçi paketi: ana ekran temaları. Cam bugünkü ana sayfa; Perde, Afiş duvarı ve Sinema paketle gelir.
/// Hepsi aynı veriyi (devam et, vitrin, kütüphaneler, yeni eklenenler) farklı düzende gösterir.

/// İzlemeye devam et öğesinin alt satırı: "S2 · B4 · 18 dk kaldı" / "Film · 41 dk kaldı"
String resumeSub(J it) {
  final ep = it['Type'] == 'Episode';
  final s = it['ParentIndexNumber'], e = it['IndexNumber'];
  final left = ((it['RunTimeTicks'] as num?) ?? 0) - ((it['UserData']?['PlaybackPositionTicks'] as num?) ?? 0);
  final l = left > 0 ? rt(left) : '';
  return [
    if (ep && s != null && e != null) 'S$s · B$e' else if (!ep) tx('Film'),
    if (l.isNotEmpty) tf('{t} kaldı', {'t': l}),
  ].join(' · ');
}

String resumeTitle(J it) => it['Type'] == 'Episode' ? '${it['SeriesName'] ?? it['Name'] ?? ''}' : '${it['Name'] ?? ''}';

double resumePct(J it) => ((it['UserData']?['PlayedPercentage'] as num?)?.toDouble() ?? 0).clamp(0, 100) / 100;

Widget _progress(double p, {double h = 3}) => Align(
      alignment: Alignment.bottomLeft,
      child: FractionallySizedBox(widthFactor: max(p, .02), child: Container(height: h, color: kAccent)),
    );

/// Bölüm adı ya da "Bugün", "Pazartesi akşamı" gibi kısa bir üst satır
String _eveningLine() {
  const days = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
  final now = DateTime.now();
  final part = now.hour < 12 ? 'sabahı' : now.hour < 18 ? 'öğleden sonrası' : 'akşamı';
  return '${tx(days[now.weekday - 1])} ${tx(part)}';
}

String _bigTitle() {
  final h = DateTime.now().hour;
  return h < 12 ? 'Bu sabah' : h < 18 ? 'Bugün' : 'Bu akşam';
}

// ───────────────────────────── Perde ─────────────────────────────

/// Perde: "Bu akşam" başlığı, köşeleri yuvarlak büyük kart (sıradaki ya da öne çıkan), numaralı "Sırada" listesi.
class PerdeTop extends StatelessWidget {
  final List<J> res, feat;
  const PerdeTop({super.key, required this.res, required this.feat});

  @override
  Widget build(BuildContext context) {
    final pad = hPad(context) + 4;
    final top = MediaQuery.paddingOf(context).top;
    final wide = wideLayout(context);
    final hero = res.isNotEmpty ? res.first : (feat.isNotEmpty ? feat.first : null);
    final queue = res.skip(hero == res.firstOrNull ? 1 : 0).take(4).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: top + 58),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          T(_eveningLine(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0x8CF5F5F7))),
          const SizedBox(height: 2),
          T(_bigTitle(), style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.6)),
        ]),
      ),
      if (hero != null) ...[
        const SizedBox(height: 14),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: _PerdeHero(hero, resume: res.isNotEmpty && hero == res.first, height: wide ? 340 : 232),
        ),
      ],
      if (queue.isNotEmpty) ...[
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 24, pad, 10),
          child: const T('Sırada', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
        ),
        for (var i = 0; i < queue.length; i++)
          Padding(
            padding: EdgeInsets.fromLTRB(pad, 0, pad, 10),
            child: Pressable(
              onTap: () => openPlayer(context, queue[i]),
              onLongPress: () => openItem(context, queue[i]),
              child: Row(children: [
                SizedBox(
                  width: 34,
                  child: Text((i + 1).toString().padLeft(2, '0'),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0x47F5F5F7))),
                ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 100,
                    height: 56,
                    child: Stack(fit: StackFit.expand, children: [
                      netImg(backdrop(queue[i], w: 400)),
                      _progress(resumePct(queue[i])),
                    ]),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(resumeTitle(queue[i]),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(resumeSub(queue[i]),
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
                  ]),
                ),
              ]),
            ),
          ),
      ],
    ]);
  }
}

class _PerdeHero extends StatelessWidget {
  final J it;
  final bool resume;
  final double height;
  const _PerdeHero(this.it, {required this.resume, required this.height});

  @override
  Widget build(BuildContext context) {
    final ep = it['Type'] == 'Episode';
    final label = resume ? (ep ? 'SIRADAKİ BÖLÜM' : 'KALDIĞIN YERDEN') : 'ÖNE ÇIKAN';
    final sub = resume ? resumeSub(it) : [
      it['Type'] == 'Series' ? tx('Dizi') : tx('Film'),
      if (it['ProductionYear'] != null) '${it['ProductionYear']}',
    ].join(' · ');
    return Pressable(
      onTap: () => openItem(context, it),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: SizedBox(
          height: height,
          child: Stack(fit: StackFit.expand, children: [
            netImg(backdrop(it, w: 1200)),
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x00000000), Color(0x00000000), Color(0xC0000000)],
                  stops: [0, .35, 1],
                ),
              ),
            ),
            if (resume) Positioned(left: 0, right: 0, bottom: 0, height: 3, child: _progress(resumePct(it))),
            Positioned(
              left: 18,
              right: 18,
              bottom: 16,
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    T(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .6, color: kAccent)),
                    const SizedBox(height: 2),
                    Text(resumeTitle(it),
                        maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, height: 1.1)),
                    const SizedBox(height: 3),
                    Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0xB3F5F5F7))),
                  ]),
                ),
                const SizedBox(width: 12),
                PillButton(
                  it['Type'] == 'Series' ? 'Göz at' : 'Oynat',
                  icon: it['Type'] == 'Series' ? null : CupertinoIcons.play_fill,
                  height: 40,
                  onTap: () => it['Type'] == 'Series' ? openItem(context, it) : openPlayer(context, it),
                ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

// ───────────────────────────── Afiş duvarı ─────────────────────────────

/// Afiş duvarı: "Arşiv" başlığı, kütüphane çipleri, ince "İzlemeye devam et" satırları.
class AfisTop extends StatelessWidget {
  final List<J> libs, res;
  const AfisTop({super.key, required this.libs, required this.res});

  @override
  Widget build(BuildContext context) {
    final pad = hPad(context) + 4;
    final top = MediaQuery.paddingOf(context).top;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(height: top + 58),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: pad),
        child: const T('Arşiv', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.6)),
      ),
      if (libs.isNotEmpty)
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: EdgeInsets.fromLTRB(pad - 4, 12, pad, 4),
            children: [
              for (final v in libs)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Pressable(
                    onTap: () => openLibrary(context, '${v['Name']}', '&ParentId=${v['Id']}'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(18)),
                      child: Text('${v['Name']}', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (res.isNotEmpty) ...[
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 18, pad, 8),
          child: const T('İZLEMEYE DEVAM ET',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: .5, color: Color(0x8CF5F5F7))),
        ),
        for (final it in res.take(3))
          Padding(
            padding: EdgeInsets.fromLTRB(pad - 4, 0, pad - 4, 8),
            child: Pressable(
              onTap: () => openPlayer(context, it),
              onLongPress: () => openItem(context, it),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: 56,
                  color: const Color(0x12FFFFFF),
                  child: Stack(children: [
                    Row(children: [
                      const SizedBox(width: 7),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: SizedBox(width: 30, height: 44, child: netImg(posterUrl(it, w: 120) ?? backdrop(it, w: 300))),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(resumeTitle(it),
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                          Text(resumeSub(it),
                              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
                        ]),
                      ),
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(color: kAccent, shape: BoxShape.circle),
                        child: const Icon(CupertinoIcons.play_fill, size: 15, color: Color(0xFF0B0B0D)),
                      ),
                      const SizedBox(width: 11),
                    ]),
                    Positioned(left: 0, right: 0, bottom: 0, height: 2, child: _progress(resumePct(it), h: 2)),
                  ]),
                ),
              ),
            ),
          ),
      ],
    ]);
  }
}

/// Afiş duvarı: bütün kütüphanelerin yeni eklenenleri, tarihe göre karışık, 3 (iPad'de daha çok) sütunlu ızgara.
class PosterWall extends StatelessWidget {
  final String title;
  final List<J> items;
  const PosterWall(this.title, this.items, {super.key});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context) + 4;
    final w = MediaQuery.sizeOf(context).width;
    final cols = w > 700 ? (w / 150).floor().clamp(4, 8) : 3;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad, 18, pad, 8),
        child: T(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: .5, color: Color(0x8CF5F5F7))),
      ),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: pad - 4),
        child: GridView.count(
          crossAxisCount: cols,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2 / 3,
          children: [for (final x in items) PosterTile(x)],
        ),
      ),
    ]);
  }
}

/// Kütüphanelerin "son eklenenler" listelerini sırayla iç içe karıştır (bir film, bir dizi…), tekrarları at.
List<J> mixLatest(List<List<J>> lat, {int limit = 18}) {
  final out = <J>[];
  final seen = <String>{};
  for (var i = 0; out.length < limit; i++) {
    var any = false;
    for (final l in lat) {
      if (i < l.length) {
        any = true;
        final id = '${l[i]['Id']}';
        if (seen.add(id)) out.add(l[i]);
        if (out.length >= limit) break;
      }
    }
    if (!any) break;
  }
  return out;
}

// ───────────────────────────── Sinema ─────────────────────────────

/// Sinema: ekranın üst yarısını kaplayan, ortalanmış başlıklı vitrin (Apple TV gibi).
class SinemaHero extends StatefulWidget {
  final List<J> items;
  const SinemaHero(this.items, {super.key});
  @override
  State<SinemaHero> createState() => _SinemaHeroState();
}

class _SinemaHeroState extends State<SinemaHero> {
  final pc = PageController();
  int page = 0;

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = size.width > 700;
    final h = wide ? size.width * .56 : min(size.height * .7, 640.0);
    final items = widget.items;
    if (items.isEmpty) return SizedBox(height: MediaQuery.paddingOf(context).top + 64);
    return SizedBox(
      height: h,
      child: Stack(children: [
        PageView.builder(
          controller: pc,
          itemCount: items.length,
          onPageChanged: (i) => setState(() => page = i),
          itemBuilder: (c, i) {
            final it = items[i];
            final lg = logoUrl(it, w: 700);
            final meta = [
              it['Type'] == 'Series' ? tx('Dizi') : tx('Film'),
              ...((it['Genres'] as List?) ?? const []).take(2).map((e) => '$e'),
              if (it['ProductionYear'] != null) '${it['ProductionYear']}',
            ].join(' · ');
            return GestureDetector(
              onTap: () => openItem(c, it),
              child: Stack(fit: StackFit.expand, children: [
                netImg(backdrop(it), align: const Alignment(0, -.3)),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x80000000), Color(0x00000000), Color(0x00000000), Color(0xE6000000), kBg],
                      stops: [0, .2, .42, .78, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 28,
                  right: 28,
                  bottom: 44,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    T('SUNUCUNDA', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: kAccent)),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: wide ? 120 : 96,
                      width: wide ? size.width * .5 : size.width * .78,
                      child: lg != null
                          ? CachedNetworkImage(imageUrl: lg, fit: BoxFit.contain, errorWidget: (_, __, ___) => _title(it))
                          : _title(it),
                    ),
                    const SizedBox(height: 10),
                    Text(meta, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0xB3F5F5F7))),
                    const SizedBox(height: 16),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      PillButton(
                        it['Type'] == 'Series' ? 'Göz at' : 'Oynat',
                        icon: it['Type'] == 'Series' ? null : CupertinoIcons.play_fill,
                        height: 46,
                        onTap: () => it['Type'] == 'Series' ? openItem(c, it) : openPlayer(c, it),
                      ),
                      const SizedBox(width: 10),
                      GlassIcon(CupertinoIcons.info, size: 46, tooltip: 'Ayrıntılar', onTap: () => openItem(c, it)),
                    ]),
                  ]),
                ),
              ]),
            );
          },
        ),
        if (items.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 18,
            child: IgnorePointer(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var k = 0; k < items.length; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: k == page ? 18 : 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: k == page ? kAccent : const Color(0x59FFFFFF),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }

  Widget _title(J it) => Center(
        child: Text('${it['Name'] ?? ''}',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1)),
      );
}

/// Ayarlar'daki küçük önizleme kutusu için tema simgesi
IconData homeThemeIcon(String key) => switch (key) {
      'perde' => CupertinoIcons.film,
      'afis' => CupertinoIcons.square_grid_3x2_fill,
      'sinema' => CupertinoIcons.tv_fill,
      _ => CupertinoIcons.rectangle_stack_fill,
    };

void homeHaptic() => HapticFeedback.selectionClick();
