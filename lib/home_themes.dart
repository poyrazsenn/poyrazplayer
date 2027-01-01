import 'dart:math';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'announce.dart';
import 'api.dart';
import 'discover.dart';
import 'l10n.dart';
import 'nav.dart';
import 'preview.dart';
import 'seerr.dart';
import 'util.dart';
import 'widgets.dart';

/// Destekçi paketi: ana ekran temaları. Cam herkese açık ana sayfadır; Vitrin, Bugün ve Akış paketle gelir.
///  - Vitrin: tek yapımı öne çıkaran tam boy görsel, altında sıralar
///  - Bugün:  yana kayan sıra yok; aşağı akan büyük kartlar, her kart tek bir şey söyler
///  - Akış:   büyük başlık, geniş "devam et" kartları, küçük afişler, kütüphane kutuları
/// Vurgu rengi yalnızca ilerleme çubuklarında; oynat düğmeleri beyaz.

const _sub = Color(0xFFA0A0A9);

String resumeTitle(J it) => it['Type'] == 'Episode' ? '${it['SeriesName'] ?? it['Name'] ?? ''}' : '${it['Name'] ?? ''}';

double resumePct(J it) => ((it['UserData']?['PlayedPercentage'] as num?)?.toDouble() ?? 0).clamp(0, 100) / 100;

String resumeLeft(J it) {
  final left = ((it['RunTimeTicks'] as num?) ?? 0) - ((it['UserData']?['PlaybackPositionTicks'] as num?) ?? 0);
  return left > 0 ? rt(left) : '';
}

/// "2. sezon, 4. bölüm" / "Film"
String resumeWhere(J it) {
  if (it['Type'] != 'Episode') return tx('Film');
  final s = it['ParentIndexNumber'], e = it['IndexNumber'];
  if (s == null || e == null) return '${it['Name'] ?? ''}';
  return tf('{s}. sezon, {e}. bölüm', {'s': s, 'e': e});
}

/// Vitrin düğmesi: film hemen oynar, dizide sıradaki bölüm bulunur
Future<void> playAny(BuildContext c, J it) async {
  if (it['Type'] != 'Series') return openPlayer(c, it);
  J? ep;
  try {
    ep = (await Api.I.items('/Shows/NextUp?UserId=${Api.I.uid}&SeriesId=${it['Id']}&Limit=1&Fields=$kFields')).firstOrNull;
  } catch (_) {}
  if (!c.mounted) return;
  await (ep != null ? openPlayer(c, ep) : openItem(c, it));
}

/// En son eklenen (kütüphaneler arası tarihe göre)
J? newest(List<List<J>> lat) {
  J? best;
  for (final x in lat.expand((l) => l)) {
    final d = addedAt(x);
    if (d == null) continue;
    if (best == null || d.isAfter(addedAt(best)!)) best = x;
  }
  return best;
}

String _addedLine(J x) {
  final d = addedAt(x)?.toLocal();
  if (d == null) return tx('Yeni eklendi');
  final days = dayDiff(DateTime.now(), d);
  return days <= 0 ? tx('Bugün eklendi') : days == 1 ? tx('Dün eklendi') : tf('{n} gün önce eklendi', {'n': days});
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

// ───────────────────────────── Ortak parçalar ─────────────────────────────

/// Yapımın logosu; yoksa adı
Widget itemLogo(J it, {required double h, required double size, Alignment align = Alignment.center}) {
  final center = align.x == 0;
  final name = Align(
    alignment: align,
    child: Text(resumeTitle(it),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        textAlign: center ? TextAlign.center : TextAlign.start,
        style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -1, height: 1)),
  );
  return SizedBox(height: h, child: netImg(logoUrl(it, w: 700), fit: BoxFit.contain, align: align, error: name));
}

class _Row extends StatelessWidget {
  final String title;
  final VoidCallback? more;
  final double height, gap;
  final int count;
  final IndexedWidgetBuilder item;
  const _Row(this.title, {this.more, required this.height, this.gap = 12, required this.count, required this.item});

  @override
  Widget build(BuildContext context) {
    if (count == 0) return const SizedBox.shrink();
    final pad = hPad(context) + 4;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (title.isEmpty)
        const SizedBox(height: 4)
      else
        Padding(
          padding: EdgeInsets.fromLTRB(pad, 28, pad, 12),
          child: Pressable(
            onTap: more,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: T(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
              ),
              if (more != null) ...[const SizedBox(width: 6), const Icon(CupertinoIcons.chevron_right, size: 18, color: _sub)],
            ]),
          ),
        ),
      SizedBox(
        height: height,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: pad),
          itemCount: count,
          separatorBuilder: (_, __) => SizedBox(width: gap),
          itemBuilder: item,
        ),
      ),
    ]);
  }
}

Widget _pic(String url, {required double w, required double h, double r = 14, List<Widget> over = const [], Alignment align = Alignment.center}) =>
    ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: SizedBox(
        width: w,
        height: h,
        child: Stack(fit: StackFit.expand, children: [const ColoredBox(color: kCard), netImg(url, align: align), ...over]),
      ),
    );

Widget _shade(double from, double a) => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0x00000000), Color.fromRGBO(0, 0, 0, a)],
          stops: [from, 1],
        ),
      ),
    );

const _t1 = TextStyle(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: -.2);
const _t2 = TextStyle(fontSize: 13, color: _sub);
Widget _line(String s, TextStyle st) => Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: st);

/// Devam et kartı: ilerleme çubuğu ve kalan süre görselin içinde
class _Continue extends StatelessWidget {
  final J it;
  final double w;
  const _Continue(this.it, this.w);

  @override
  Widget build(BuildContext context) {
    final left = resumeLeft(it);
    return Pressable(
      onTap: () => openPlayer(context, it),
      onLongPress: canPreview(it) ? () => showPreview(context, it) : null,
      child: SizedBox(
        width: w,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _pic(wideImg(it).url, w: w, h: w * 9 / 16, over: [
            _shade(.52, .66),
            Positioned(
              left: 12,
              right: 12,
              bottom: 10,
              child: Row(children: [
                const Icon(CupertinoIcons.play_fill, size: 15, color: Color(0xFFFFFFFF)),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: SizedBox(
                      height: 4,
                      child: LinearBar(value: resumePct(it), color: kAccent, backgroundColor: const Color(0x57FFFFFF)),
                    ),
                  ),
                ),
                if (left.isNotEmpty) ...[
                  const SizedBox(width: 9),
                  Text(left, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                ],
              ]),
            ),
          ]),
          const SizedBox(height: 9),
          _line(resumeTitle(it), _t1),
          const SizedBox(height: 2),
          _line(resumeWhere(it), _t2),
        ]),
      ),
    );
  }
}

class ContinueRow extends StatelessWidget {
  final String title;
  final List<J> items;
  final double width;
  const ContinueRow(this.title, this.items, {super.key, required this.width});
  @override
  Widget build(BuildContext context) =>
      _Row(title, height: width * 9 / 16 + 54, count: items.length, item: (_, i) => _Continue(items[i], width));
}

/// Yalnız afişlerden oluşan sıra
class PosterRow extends StatelessWidget {
  final String title;
  final List<J> items;
  final double width;
  final VoidCallback? more;
  const PosterRow(this.title, this.items, {super.key, required this.width, this.more});
  @override
  Widget build(BuildContext context) => _Row(
        title,
        more: more,
        height: width * 1.5,
        gap: 10,
        count: items.length,
        item: (c, i) {
          final x = items[i];
          final img = posterUrl(x);
          return Semantics(
            button: true,
            label: resumeTitle(x),
            child: Pressable(
              onTap: () => openItem(c, x),
              onLongPress: canPreview(x) ? () => showPreview(c, x) : null,
              child: _pic(img ?? '', w: width, h: width * 1.5, r: 12, over: [
                if (img == null)
                  Center(child: Padding(padding: const EdgeInsets.all(8), child: Text(resumeTitle(x), textAlign: TextAlign.center))),
              ]),
            ),
          );
        },
      );
}

/// Top 10: yatay görsel, altında büyük sıra numarası
class TopWideRow extends StatelessWidget {
  final TopLists top;
  const TopWideRow(this.top, {super.key});

  @override
  Widget build(BuildContext context) {
    if (top.isEmpty) return const TopNote();
    final pad = hPad(context) + 4;
    final w = wideLayout(context) ? 260.0 : 210.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad, 18, pad - 8, 2),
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
        height: w * 9 / 16 + 56,
        child: TopPick(top,
            builder: (_, k, l) => ListView.separated(
                  key: PageStorageKey('topw-$k'),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  itemCount: l.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (c, i) {
                    final x = l[i];
                    return Semantics(
                      button: true,
                      label: '${i + 1}. ${topTitle(x)}',
                      child: Pressable(
                        onTap: () => openTop(c, x),
                        child: SizedBox(
                          width: w,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            _pic(topWide(x), w: w, h: w * 9 / 16, over: [Positioned(right: 8, top: 8, child: TopBadge(x))]),
                            const SizedBox(height: 9),
                            Row(children: [
                              Text('${i + 1}', style: const TextStyle(fontSize: 40, height: 1, fontWeight: FontWeight.w800, letterSpacing: -2)),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  _line(topTitle(x), _t1),
                                  const SizedBox(height: 1),
                                  _line(topMeta(x), _t2),
                                ]),
                              ),
                            ]),
                          ]),
                        ),
                      ),
                    );
                  },
                )),
      ),
    ]);
  }
}

String annImg(J a) {
  final b = Seerr.poster(a['BackdropPath'], 780);
  return b.isNotEmpty ? b : Seerr.poster(a['PosterPath'], 500);
}

/// "25 Aralık Cuma"
String _longDay(DateTime d) => '${d.day} ${tx(kTrMonths[d.month - 1])} ${tx(kTrDays[d.weekday - 1])}';

/// Duyurular: yatay görsel, altında tarih ve fragman
class AnnounceRow extends StatelessWidget {
  final List<J> items;
  const AnnounceRow(this.items, {super.key});

  @override
  Widget build(BuildContext context) => _Row(
        'Yakında sunucunda',
        height: 140 + 54,
        count: items.length,
        item: (c, i) {
          final a = items[i];
          final d = Announce.date(a);
          final trailer = Announce.hasTrailer(a);
          return SizedBox(
            width: 248,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Pressable(
                onTap: () => Announce.open(c, a),
                child: _pic(annImg(a), w: 248, h: 140, over: [
                  _shade(.45, .72),
                  Positioned(
                    left: 14,
                    right: 14,
                    bottom: 12,
                    child: Text('${a['Title'] ?? ''}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 21, height: 1.05, fontWeight: FontWeight.w800, letterSpacing: -.5)),
                  ),
                ]),
              ),
              Pressable(
                onTap: () => trailer ? Announce.trailer(c, a) : Announce.open(c, a),
                child: SizedBox(
                  width: 248,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const SizedBox(height: 9),
                    _line(d == null || Announce.overdue(a) ? tx('Yakında') : _longDay(d), _t1),
                    const SizedBox(height: 2),
                    _line(
                        [
                          if (Announce.late(a)) tx('Ertelendi'),
                          if (trailer) tx('Fragmanı izle') else if ('${a['Note'] ?? ''}'.isNotEmpty) '${a['Note']}',
                        ].join(' · '),
                        _t2),
                  ]),
                ),
              ),
            ]),
          );
        },
      );
}

/// Bugün ve Akış'ın büyük başlığı; sağdaki zil ve profil ana sayfanın sabit düğmeleridir
class BigTitle extends StatelessWidget {
  final String title;
  final double? maxWidth; // iPad'de kart sütunuyla hizalı
  const BigTitle(this.title, {super.key, this.maxWidth});
  @override
  Widget build(BuildContext context) {
    final wide = wideLayout(context);
    var pad = hPad(context) + 4;
    if (wide && maxWidth != null) pad += max(0, (MediaQuery.sizeOf(context).width - maxWidth!) / 2);
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, MediaQuery.paddingOf(context).top + 7, wide ? pad : 130, 14),
      child: SizedBox(
        height: 44,
        child: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: T(title, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -1, height: 1.1)),
          ),
        ),
      ),
    );
  }
}

// ───────────────────────────── Vitrin ─────────────────────────────

class VitrinHero extends StatefulWidget {
  final List<J> items;
  const VitrinHero(this.items, {super.key});
  @override
  State<VitrinHero> createState() => _VitrinHeroState();
}

class _VitrinHeroState extends State<VitrinHero> {
  final pc = PageController();
  final favs = <String, bool>{};
  int page = 0;
  bool busy = false;

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  bool _isFav(J it) => favs['${it['Id']}'] ?? (it['UserData']?['IsFavorite'] == true);

  Future<void> _fav(J it) async {
    final id = '${it['Id']}', now = !_isFav(it), api = Api.I;
    setState(() => favs[id] = now);
    HapticFeedback.selectionClick();
    try {
      now ? await api.post('/Users/${api.uid}/FavoriteItems/$id') : await api.delete('/Users/${api.uid}/FavoriteItems/$id');
      refreshBus.value++;
    } catch (_) {
      if (mounted) setState(() => favs[id] = !now);
    }
  }

  Future<void> _play(J it) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await playAny(context, it);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final wide = wideLayout(context);
    final items = widget.items;
    if (items.isEmpty) return SizedBox(height: MediaQuery.paddingOf(context).top + 64);
    return SizedBox(
      height: wide ? heroHeight(context, .64, .68) : min(size.height * .76, 660.0).roundToDouble(),
      child: Stack(children: [
        PageView.builder(
          controller: pc,
          itemCount: items.length,
          onPageChanged: (i) => setState(() => page = i),
          itemBuilder: (c, i) {
            final it = items[i];
            final meta = [
              it['Type'] == 'Series' ? tx('Dizi') : tx('Film'),
              ...((it['Genres'] as List?) ?? const []).take(1).map((e) => '$e'),
              if (it['ProductionYear'] != null) '${it['ProductionYear']}',
              if (it['Type'] != 'Series' && rt(it['RunTimeTicks'] as num?).isNotEmpty) rt(it['RunTimeTicks'] as num?),
            ].join(' · ');
            final fav = _isFav(it);
            return GestureDetector(
              onTap: () => openItem(c, it),
              child: Stack(fit: StackFit.expand, children: [
                netImg(backdrop(it)),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x66000000), Color(0x00000000), Color(0x00000000), Color(0xDB0B0B0D), kBg],
                      stops: [0, .2, .46, .84, 1],
                    ),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 44,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        itemLogo(it, h: wide ? 120 : 92, size: 40, align: Alignment.bottomCenter),
                        const SizedBox(height: 12),
                        Text(meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: Color(0xD1FFFFFF))),
                        const SizedBox(height: 18),
                        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          SizedBox(
                            width: 196,
                            child: PillButton('Oynat',
                                icon: CupertinoIcons.play_fill, height: 48, expand: true, busy: busy && i == page, onTap: () => _play(it)),
                          ),
                          const SizedBox(width: 12),
                          Semantics(
                            button: true,
                            label: tx(fav ? 'Listemden çıkar' : 'Listeme ekle'),
                            child: Pressable(
                              onTap: () => _fav(it),
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: const BoxDecoration(color: Color(0x40FFFFFF), shape: BoxShape.circle),
                                child: Icon(fav ? CupertinoIcons.checkmark : CupertinoIcons.add, size: 24, color: const Color(0xFFFFFFFF)),
                              ),
                            ),
                          ),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ]),
            );
          },
        ),
        if (items.length > 1)
          Positioned(
            left: 0,
            right: 0,
            bottom: 16,
            child: IgnorePointer(
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var k = 0; k < items.length; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3.5),
                    width: k == page ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: k == page ? const Color(0xFFFFFFFF) : const Color(0x61FFFFFF),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }
}

// ───────────────────────────── Bugün ─────────────────────────────

/// Bugün'ün kartları. Gösterecek bir şeyi olmayan kart hiç çıkmaz.
class TodayFeed extends StatelessWidget {
  final List<J> res, ann, today;
  final List<List<J>> lat; // yalnızca yeni eklenenler
  final TopLists top;
  static const width = 760.0; // iPad'de kart sütunu
  const TodayFeed({super.key, required this.res, required this.ann, required this.lat, required this.top, this.today = const []});

  @override
  Widget build(BuildContext context) {
    final wide = wideLayout(context);
    final cur = res.firstOrNull;
    final a = ann.firstOrNull;
    final fresh = newest(lat);
    final cards = <Widget>[
      if (cur != null) _resume(context, cur, wide),
      for (final x in today.take(2)) _fresh(context, x, wide, today: true),
      if (a != null) _announce(context, a, wide),
      if (!top.isEmpty) _TopCardList(top),
      if (fresh != null && !today.any((x) => x['Id'] == fresh['Id']) && resumeTitle(fresh) != (cur == null ? null : resumeTitle(cur))) _fresh(context, fresh, wide),
    ];
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? width : double.infinity),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad(context) + 4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < cards.length; i++) ...[if (i > 0) const SizedBox(height: 20), cards[i]],
            if (cards.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 80),
                child: T('Bir şeyler izlemeye başlayınca burası dolacak.', textAlign: TextAlign.center, style: TextStyle(color: _sub)),
              ),
          ]),
        ),
      ),
    );
  }

  static Widget _round(VoidCallback onTap) => Semantics(
        button: true,
        label: tx('Oynat'),
        child: Pressable(
          haptic: true,
          onTap: onTap,
          child: Container(
            width: 52,
            height: 52,
            decoration: const BoxDecoration(color: Color(0xFFFFFFFF), shape: BoxShape.circle),
            child: const Padding(padding: EdgeInsets.only(left: 3), child: Icon(CupertinoIcons.play_fill, size: 24, color: kInk)),
          ),
        ),
      );

  Widget _resume(BuildContext c, J it, bool wide) {
    final left = resumeLeft(it);
    final name = '${it['Name'] ?? ''}';
    return _BigCard(
      img: backdrop(it),
      height: wide ? 420 : 430,
      over: left.isEmpty ? '' : tf('{t} kaldı', {'t': left}),
      title: 'Kaldığın yerden devam',
      logo: itemLogo(it, h: 70, size: 34, align: Alignment.bottomLeft),
      sub: it['Type'] == 'Episode' && it['IndexNumber'] != null && name.isNotEmpty ? '${resumeWhere(it)}: $name' : resumeWhere(it),
      progress: resumePct(it),
      onTap: () => openItem(c, it),
      action: _round(() => openPlayer(c, it)),
    );
  }

  Widget _announce(BuildContext c, J a, bool wide) {
    final d = Announce.date(a);
    final n = d == null ? null : dayDiff(d, DateTime.now());
    final title = n == null || n > 6 || n < 0
        ? tx('Yakında sunucunda')
        : n == 0
            ? tx('Bugün sunucunda')
            : n == 1
                ? tx('Yarın sunucunda')
                : tf('{d} günü sunucunda', {'d': tx(kTrDays[d!.weekday - 1])});
    return _BigCard(
      img: annImg(a),
      height: wide ? 320 : 236,
      over: [
        if (Announce.late(a)) tx('Ertelendi'),
        if (n != null && n > 6) _longDay(d!),
        if (n != null && n > 0) tf('{n} gün kaldı', {'n': n}),
      ].join(' · '),
      title: title,
      logo: Text('${a['Title'] ?? ''}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 26, height: 1.05, fontWeight: FontWeight.w800, letterSpacing: -.8)),
      sub: a['Kind'] == 'tv' ? tx('Dizi') : tx('Film'),
      onTap: () => Announce.open(c, a),
      action: !Announce.hasTrailer(a)
          ? null
          : Pressable(
              onTap: () => Announce.trailer(c, a),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0x4DFFFFFF), borderRadius: BorderRadius.circular(22)),
                child: const T('Fragman', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              ),
            ),
    );
  }

  Widget _fresh(BuildContext c, J it, bool wide, {bool today = false}) {
    final ep = it['Type'] == 'Episode', series = it['Type'] == 'Series';
    final time = series || ep ? '' : rt(it['RunTimeTicks'] as num?);
    return _BigCard(
      img: backdrop(it),
      height: wide ? 420 : 430,
      over: today ? tx('Yeni eklendi') : _addedLine(it),
      title: today ? 'Bugün yayında' : 'Arşivine yeni geldi',
      logo: itemLogo(it, h: 70, size: 34, align: Alignment.bottomLeft),
      sub: [
        if (ep) resumeWhere(it) else tx(series ? 'Dizi' : 'Film'),
        if (time.isNotEmpty) time,
      ].join(' · '),
      onTap: () => openItem(c, it),
      action: _round(() => playAny(c, it)),
    );
  }
}

class _BigCard extends StatelessWidget {
  final String img, over, title, sub;
  final double height;
  final Widget logo;
  final Widget? action;
  final double? progress;
  final VoidCallback onTap;
  const _BigCard({
    required this.img,
    required this.height,
    required this.over,
    required this.title,
    required this.logo,
    required this.sub,
    required this.onTap,
    this.action,
    this.progress,
  });

  @override
  Widget build(BuildContext context) => Pressable(
        onTap: onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
            height: height,
            child: Stack(fit: StackFit.expand, children: [
              const ColoredBox(color: kCard),
              netImg(img),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xA6000000), Color(0x1A000000), Color(0x00000000), Color(0xD1000000)],
                    stops: [0, .38, .52, 1],
                  ),
                ),
              ),
              Positioned(
                left: 20,
                right: 20,
                top: 18,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (over.isNotEmpty) ...[
                    _line(over, const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xDBFFFFFF))),
                    const SizedBox(height: 3),
                  ],
                  T(title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 25, height: 1.08, fontWeight: FontWeight.w700, letterSpacing: -.8)),
                ]),
              ),
              Positioned(
                left: 20,
                right: 20,
                bottom: 20,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: logo),
                      const SizedBox(height: 8),
                      _line(sub, const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: Color(0xD6FFFFFF))),
                    ]),
                  ),
                  if (action != null) ...[const SizedBox(width: 14), action!],
                ]),
              ),
              if (progress != null)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 5,
                  child: LinearBar(value: progress, color: kAccent, backgroundColor: const Color(0x38FFFFFF), minHeight: 5),
                ),
            ]),
          ),
        ),
      );
}

/// Top 10 kartı: ilk üç, istenirse hepsi
class _TopCardList extends StatefulWidget {
  final TopLists top;
  const _TopCardList(this.top);
  @override
  State<_TopCardList> createState() => _TopCardListState();
}

class _TopCardListState extends State<_TopCardList> {
  bool all = false;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: const Color(0xFF18181C), borderRadius: BorderRadius.circular(24)),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
        child: AnimatedSize(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const T('Dünyada en çok konuşulanlar',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFA6A6AF))),
            const SizedBox(height: 3),
            const T('Bugün Top 10', style: TextStyle(fontSize: 25, height: 1.08, fontWeight: FontWeight.w700, letterSpacing: -.8)),
            Transform.translate(offset: const Offset(-4, 0), child: TopTabs(widget.top)),
            TopPick(widget.top, builder: (c, _, l) {
              final n = all ? l.length : min(3, l.length);
              return Column(children: [
                for (var i = 0; i < n; i++) _row(c, l[i], i + 1, i == n - 1 && l.length <= 3),
                if (l.length > 3)
                  Pressable(
                    onTap: () => setState(() => all = !all),
                    child: SizedBox(
                      height: 48,
                      child: Center(
                        child: T(all ? 'Daha az göster' : 'Tümünü göster', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ),
              ]);
            }),
          ]),
        ),
      );

  Widget _row(BuildContext c, J x, int n, bool last) => Semantics(
        button: true,
        child: Pressable(
          onTap: () => openTop(c, x),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: last ? null : const BoxDecoration(border: Border(bottom: BorderSide(color: Color(0x1AFFFFFF)))),
            child: Row(children: [
              _pic(topWide(x), w: 92, h: 52, r: 9),
              const SizedBox(width: 11),
              SizedBox(
                width: 30,
                child: Text('$n', textAlign: TextAlign.center, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -1)),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _line(topTitle(x), const TextStyle(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -.3)),
                  const SizedBox(height: 1),
                  _line(topMeta(x), _t2),
                ]),
              ),
              const SizedBox(width: 8),
              TopBadge(x, size: 20),
            ]),
          ),
        ),
      );
}

// ───────────────────────────── Akış ─────────────────────────────

/// Kütüphane kutuları (Filmler, Diziler…): arka planda o kütüphanenin son eklenenlerinden bir görsel
class LibraryTiles extends StatelessWidget {
  final List<J> libs;
  final List<List<J>> lat;
  const LibraryTiles(this.libs, this.lat, {super.key});

  @override
  Widget build(BuildContext context) {
    if (libs.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context) + 4;
    final cols = wideLayout(context) ? libs.length.clamp(2, 4) : 2;
    final w = (MediaQuery.sizeOf(context).width - 2 * pad - 12 * (cols - 1)) / cols;
    String img(int i) {
      final x = i < lat.length
          ? lat[i].where((x) => ((x['BackdropImageTags'] as List?) ?? const []).isNotEmpty || ((x['ParentBackdropImageTags'] as List?) ?? const []).isNotEmpty).firstOrNull
          : null;
      return x == null ? wideImg(libs[i]).url : backdrop(x, w: 640);
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 28, pad, 0),
      child: Wrap(spacing: 12, runSpacing: 12, children: [
        for (var i = 0; i < libs.length; i++)
          Pressable(
            onTap: () => openLibrary(context, '${libs[i]['Name']}', '&ParentId=${libs[i]['Id']}'),
            child: _pic(img(i), w: w.floorToDouble(), h: 95, over: [
              const ColoredBox(color: Color(0x5C000000)),
              Positioned(
                left: 14,
                right: 10,
                bottom: 12,
                child: _line(tx('${libs[i]['Name']}'), const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, letterSpacing: -.4)),
              ),
            ]),
          ),
      ]),
    );
  }
}

// ───────────────────────────── Ayarlar önizlemesi ─────────────────────────────

/// Ayarlar'daki küçük kutu: her düzenin şeması
class HomeThemePreview extends StatelessWidget {
  final String k;
  final bool on;
  const HomeThemePreview(this.k, {super.key, required this.on});
  @override
  Widget build(BuildContext context) => CustomPaint(painter: _PreviewPainter(k, on ? kAccent : const Color(0xFFF5F5F7)));
}

class _PreviewPainter extends CustomPainter {
  final String k;
  final Color c;
  _PreviewPainter(this.k, this.c);

  @override
  void paint(Canvas canvas, Size s) {
    const m = 6.0;
    final w = s.width - 2 * m;
    void box(double x, double y, double bw, double bh, double a, [double r = 3]) => canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(m + x, m + y, bw, bh), Radius.circular(r)), Paint()..color = c.withAlpha((a * 255).round()));
    switch (k) {
      case 'vitrin': // tam boy görsel, ortada düğme, altında sıra
        canvas.drawRRect(RRect.fromRectAndCorners(Rect.fromLTWH(0, 0, s.width, 48), topLeft: const Radius.circular(11), topRight: const Radius.circular(11)),
            Paint()..color = c.withAlpha(70));
        box(w / 2 - 11, 32, 22, 6, .95);
        for (var i = 0; i < 2; i++) {
          box(i * (w / 2 + 2), 47, w / 2 - 2, 13, .4);
        }
      case 'bugun': // başlık, iki büyük kart
        box(0, 1, 20, 5, .9, 2);
        box(0, 11, w, 31, .4, 5);
        box(0, 46, w, 18, .4, 5);
      case 'yilbasi': // ışıklar, çamlar, kart
        for (var i = 0; i < 5; i++) {
          canvas.drawCircle(Offset(m + w * (i + .5) / 5, m + 3 + (i.isOdd ? 3 : 0)), 1.6, Paint()..color = c);
        }
        for (final (x, h) in [(6.0, 18.0), (16.0, 12.0), (w - 6, 18.0), (w - 16, 12.0)]) {
          canvas.drawPath(Path()..moveTo(m + x, m + 32 - h)..lineTo(m + x + 6, m + 32)..lineTo(m + x - 6, m + 32)..close(), Paint()..color = c.withAlpha(130));
        }
        box(0, 33, w, 20, .6, 4);
        box(0, 57, w / 2 - 1, 7, .4);
        box(w / 2 + 1, 57, w / 2 - 1, 7, .4);
      case 'akis': // başlık, geniş kart, afişler, kutular
        box(0, 1, 26, 5, .9, 2);
        box(0, 11, w, 20, .4);
        for (var i = 0; i < 4; i++) {
          box(i * (w + 2) / 4, 35, (w + 2) / 4 - 2, 14, .4, 2);
        }
        box(0, 53, w / 2 - 1, 11, .4);
        box(w / 2 + 1, 53, w / 2 - 1, 11, .4);
      default: // Cam: vitrin, kapsüller, sıra
        box(0, 0, w, 32, .4);
        box(3, 23, 14, 5, .95);
        for (var i = 0; i < 3; i++) {
          box(i * (w + 2) / 3, 36, (w + 2) / 3 - 2, 6, .4);
        }
        box(0, 47, w / 2 - 1, 17, .4);
        box(w / 2 + 1, 47, w / 2 - 1, 17, .4);
    }
  }

  @override
  bool shouldRepaint(_PreviewPainter o) => o.k != k || o.c != c;
}
