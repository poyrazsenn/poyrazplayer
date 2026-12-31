import 'dart:async';
import 'dart:math' show max, min;
import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'nav.dart';
import 'preview.dart';
import 'tv.dart';
import 'util.dart';
import 'l10n.dart';

/// Yalnızca ekran görüntüsü testi doldurur (test/home_preview_test.dart): ağ yerine yerel görseller
ImageProvider? Function(String url)? debugNetImage;

Widget netImg(String? url,
    {BoxFit fit = BoxFit.cover, Alignment align = Alignment.center, Widget? error}) {
  if (url == null || url.isEmpty) return error ?? const SizedBox.shrink();
  final dbg = debugNetImage?.call(url);
  if (dbg != null) return Image(image: dbg, fit: fit, alignment: align);
  return CachedNetworkImage(
    imageUrl: url,
    fit: fit,
    alignment: align,
    fadeInDuration: const Duration(milliseconds: 200),
    placeholder: (_, __) => const SizedBox.shrink(),
    errorWidget: (_, __, ___) => error ?? const SizedBox.shrink(),
  );
}

/// Poyraz Player işareti: kalın P, içindeki boşluk sıcak renkli oynat üçgeni.
class PMark extends StatelessWidget {
  final double size;
  final Color color;
  final bool warm;
  const PMark({super.key, this.size = 24, this.color = const Color(0xFFF5F5F7), this.warm = true});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _PMarkPainter(color, warm ? kAccent : null));
}

class _PMarkPainter extends CustomPainter {
  final Color color;
  final Color? tri;
  _PMarkPainter(this.color, this.tri);
  @override
  void paint(Canvas c, Size s) {
    final k = s.width / 100;
    final p = Path()
      ..fillType = PathFillType.evenOdd
      ..moveTo(22 * k, 14 * k)
      ..lineTo(56 * k, 14 * k)
      ..arcToPoint(Offset(56 * k, 66 * k), radius: Radius.circular(26 * k))
      ..lineTo(40 * k, 66 * k)
      ..lineTo(40 * k, 86 * k)
      ..lineTo(22 * k, 86 * k)
      ..close()
      ..moveTo(44 * k, 27 * k)
      ..lineTo(69 * k, 40 * k)
      ..lineTo(44 * k, 53 * k)
      ..close();
    c.drawPath(p, Paint()..color = color);
    if (tri != null) {
      c.drawPath(
          Path()
            ..moveTo(47 * k, 32.5 * k)
            ..lineTo(61.5 * k, 40 * k)
            ..lineTo(47 * k, 47.5 * k)
            ..close(),
          Paint()..color = tri!);
    }
  }

  @override
  bool shouldRepaint(covariant _PMarkPainter o) => o.color != color || o.tri != tri;
}

/// İşaret + "Poyraz" yazısı
class Logo extends StatelessWidget {
  final double size;
  const Logo({super.key, this.size = 22});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        PMark(size: size * 1.25),
        SizedBox(width: size * .3),
        T('Poyraz', style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -.5, color: Color(0xFFFFFFFF))),
      ]);
}

/// Buğulu cam yüzey (A · Cam)
class Glass extends StatelessWidget {
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color color;
  final double blur;
  const Glass({super.key, required this.child, this.radius = 20, this.padding, this.color = kGlass, double blur = 22})
      : blur = kTv ? 0 : blur; // TV kutularının ekran kartına bulanıklık ağır geliyor
  @override
  Widget build(BuildContext context) {
    if (blur <= 0) {
      // Bulanıklıksız: video gibi her karede değişen bir şeyin üstünde pil yemesin
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: kTv && color.r > .6 ? Color.alphaBlend(color, const Color(0xE626262C)) : color.withAlpha(0xD9),
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: Color(0xFFFFFFFF).withAlpha(30)),
        ),
        child: child,
      );
    }
    return ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(color: Color(0xFFFFFFFF).withAlpha(30)),
            ),
            child: child,
          ),
        ),
      );
  }
}

/// Basınca hafifçe küçülen dokunma alanı (dalga efekti yerine, iOS gibi)
class Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool haptic;

  /// TV: sayfa açılınca odak buraya gelsin; [inside] kenarı kırpılan satırlar; [ring] çerçevenin köşesi
  final bool first, prefer, inside;
  final double? ring;
  final FocusNode? node;
  const Pressable(
      {super.key, required this.child, this.onTap, this.onLongPress, this.haptic = false, this.first = false, this.prefer = false, this.inside = false, this.ring, this.node});
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool down = false;
  @override
  Widget build(BuildContext context) => kTv
      ? TvFocus(
          onTap: widget.onTap, onLongPress: widget.onLongPress, first: widget.first, prefer: widget.prefer, inside: widget.inside, radius: widget.ring, node: widget.node, child: _touch())
      : _touch();

  Widget _touch() => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => down = true),
        onTapCancel: () => setState(() => down = false),
        onTapUp: (_) => setState(() => down = false),
        onTap: widget.onTap == null
            ? null
            : () {
                if (widget.haptic) HapticFeedback.lightImpact();
                widget.onTap!();
              },
        onLongPress: widget.onLongPress == null
            ? null
            : () {
                HapticFeedback.mediumImpact();
                widget.onLongPress!();
              },
        child: AnimatedScale(
          scale: down ? .96 : 1,
          duration: const Duration(milliseconds: 120),
          child: AnimatedOpacity(opacity: down ? .75 : 1, duration: const Duration(milliseconds: 120), child: widget.child),
        ),
      );
}

/// Detay sayfasındaki simge düğmeleri (Listem, İzlendi, Fragman…). Sığıyorsa eşit aralıkla yayılır; sığmıyorsa
/// telefonda yana kaydırılır, iPad'de alt satıra geçer. Düz bir Row'da "Fragman" ya da "Baştan" da çıkınca
/// sondaki "Birlikte izle" ve "Sezon indir" ekranın dışında kalıyordu.
class ActionStrip extends StatelessWidget {
  final List<Widget> children;
  const ActionStrip(this.children, {super.key});

  @override
  Widget build(BuildContext context) => isSplit(context)
      ? LayoutBuilder(builder: (_, c) {
          // iki sütunlu yatay iPad'de eşit aralıklı ızgara
          final n = max(2, c.maxWidth ~/ (kTv ? 90 : 100));
          return Wrap(runSpacing: 18, children: [for (final x in children) SizedBox(width: c.maxWidth / n, child: Center(child: x))]);
        })
      : LayoutBuilder(
          builder: (_, c) => SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            clipBehavior: Clip.none, // kayarken ekranın kenarına kadar görünsün
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: c.maxWidth),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: children),
            ),
          ),
        );
}

/// Cam yuvarlak simge düğmesi
class GlassIcon extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final double size;
  const GlassIcon(this.icon, {super.key, required this.onTap, this.tooltip, this.size = 40});
  @override
  Widget build(BuildContext context) => kTv && (tooltip == 'Geri' || tooltip == 'Kapat')
      ? const SizedBox.shrink() // TV'de kumandanın geri tuşu var
      : Semantics(
        button: true,
        label: tooltip == null ? null : tx(tooltip!),
        child: Pressable(
          onTap: onTap,
          child: Glass(
            radius: size / 2,
            child: SizedBox(width: size, height: size, child: Icon(icon, size: size * .45, color: Color(0xFFFFFFFF))),
          ),
        ),
      );
}

/// Sade ses düğmesi (tema müziği / fragman): kenarlıksız, yarı saydam koyu daire, ince hoparlör simgesi.
class MuteButton extends StatelessWidget {
  final bool on;
  final VoidCallback onTap;
  final double size;
  /// Ses yerine başka bir simge (örn. fragmanı yeniden oynat)
  final IconData? icon;
  final String? label;
  const MuteButton({super.key, required this.on, required this.onTap, this.size = 32, this.icon, this.label});
  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: tx(label ?? (on ? 'Sesi kapat' : 'Sesi aç')),
        child: Pressable(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: const BoxDecoration(color: Color(0x59000000), shape: BoxShape.circle),
            child: Icon(icon ?? (on ? CupertinoIcons.speaker_2_fill : CupertinoIcons.speaker_slash_fill),
                size: size * .44, color: const Color(0xE6FFFFFF)),
          ),
        ),
      );
}

/// Beyaz kapsül düğme (Oynat / Devam et)
class PillButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final bool expand;
  final bool busy;
  final bool first; // TV: sayfa açılınca odak burada
  const PillButton(this.label, {super.key, this.icon, required this.onTap, this.height = 48, this.expand = false, this.busy = false, this.first = true});
  @override
  Widget build(BuildContext context) => Pressable(
        haptic: true,
        first: first,
        ring: height / 2,
        // TV: beklerken düğme odağını yitirmesin
        onTap: busy ? (kTv ? () {} : null) : onTap,
        child: Container(
          height: height,
          width: expand ? double.infinity : null,
          padding: const EdgeInsets.symmetric(horizontal: 22),
          decoration: BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(height / 2)),
          child: Row(mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (busy) const CupertinoActivityIndicator(color: kInk, radius: 10),
            if (icon != null && !busy) ...[Icon(icon, color: kInk, size: 24), const SizedBox(width: 6)],
            if (!busy)
            Flexible(
              child: T(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kInk, fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ]),
        ),
      );
}

class AgeBadge extends StatelessWidget {
  final String? rating;
  final double size;
  const AgeBadge(this.rating, {super.key, this.size = 22});
  @override
  Widget build(BuildContext context) {
    final k = ageKey(rating);
    if (k == null) return const SizedBox.shrink();
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Color(0x73000000),
        border: Border.all(color: Color(0xFFFFFFFF), width: size * .09),
      ),
      child: k == 'all'
          ? Icon(CupertinoIcons.person_2_fill, size: size * .6, color: Color(0xFFFFFFFF))
          : Padding(
              padding: EdgeInsets.all(size * .13),
              child: FittedBox(
                child: T('$k+',
                    style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFFFFFFF), height: 1)),
              ),
            ),
    );
  }
}

class DescIcon extends StatelessWidget {
  final String k;
  final double size;
  const DescIcon(this.k, {super.key, this.size = 22});
  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
            shape: BoxShape.circle, border: Border.all(color: Color(0xB3FFFFFF), width: 1)),
        child: ClipOval(child: Image.asset('assets/desc_$k.png', fit: BoxFit.cover)),
      );
}

/// Yatay (16:9) kart — A · Cam: yuvarlak köşe, çerçevesiz, ilerleme çubuğu içeride
class WideCard extends StatelessWidget {
  final J item;
  final double width;
  final bool text;
  final VoidCallback? onTap;
  const WideCard(this.item, {super.key, required this.width, this.text = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final w = wideImg(item);
    final ep = item['Type'] == 'Episode';
    final season = item['Type'] == 'Season';
    final name = season && item['SeriesName'] != null ? '${item['SeriesName']} · ${item['Name'] ?? ''}' : '${item['Name'] ?? ''}';
    // sezonda ad ("Dizi · 2. Sezon") yazılır; logo da çizilince ikisi üst üste biniyordu
    final lg = (!w.art && !ep && !season && !text) ? logoUrl(item, w: 360) : null;
    final showT = !text && (ep || season || (!w.art && lg == null));
    final p = ((item['UserData']?['PlayedPercentage']) as num?)?.toDouble() ?? 0;
    final r = width > 180 ? 14.0 : 12.0;
    Widget title() => T(name,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, shadows: [Shadow(blurRadius: 8)]));

    return Pressable(
      onTap: onTap ?? () => openItem(context, item),
      onLongPress: canPreview(item) ? () => showPreview(context, item) : null,
      child: SizedBox(
        width: width,
        height: width * 9 / 16,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: kCard,
            borderRadius: BorderRadius.circular(r),
            boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 16, offset: Offset(0, 8))],
          ),
          child: Stack(fit: StackFit.expand, children: [
            netImg(w.url, align: w.poster ? const Alignment(0, -.5) : Alignment.center),
            if (lg != null || showT || (p > 0 && p < 100))
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      begin: Alignment.bottomCenter, end: Alignment.center, colors: [Color(0xB3000000), Color(0x00000000)]),
                ),
              ),
            if (lg != null)
              Positioned(
                left: width * .07,
                bottom: width * .07,
                width: width * .6,
                height: width * .19,
                child: netImg(lg,
                    fit: BoxFit.contain, align: Alignment.bottomLeft, error: Align(alignment: Alignment.bottomLeft, child: title())),
              ),
            if (showT) Positioned(left: 10, right: 10, bottom: (p > 0 && p < 100) ? 20 : 10, child: title()),
            if (p > 0 && p < 100)
              Positioned(
                left: 10,
                right: 10,
                bottom: 10,
                height: 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearBar(value: p / 100, color: kBlue, backgroundColor: const Color(0x40FFFFFF)),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// "İzlemeye devam et" kartı: büyük görsel, altında başlık ve kalan süre
class ResumeCard extends StatelessWidget {
  final J item;
  final double width;
  const ResumeCard(this.item, {super.key, required this.width});

  @override
  Widget build(BuildContext context) {
    final ep = item['Type'] == 'Episode';
    final s = item['ParentIndexNumber'], e = item['IndexNumber'];
    final left = ((item['RunTimeTicks'] as num?) ?? 0) - ((item['UserData']?['PlaybackPositionTicks'] as num?) ?? 0);
    final l = left > 0 ? rt(left) : '';
    final title = ep ? '${item['SeriesName'] ?? item['Name'] ?? ''}' : '${item['Name'] ?? ''}';
    final sub = [
      if (ep && s != null && e != null) epMark(item) else if (!ep) tx('Film'),
      if (l.isNotEmpty) tf('{t} kaldı', {'t': l}),
    ].join(' · ');
    return SizedBox(
      width: width,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        WideCard(item, width: width, text: true, onTap: () => openPlayer(context, item)),
        const SizedBox(height: 8),
        T(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        T(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
      ]),
    );
  }
}

/// Başlıklı yatay sıra
class Shelf extends StatelessWidget {
  final String title;
  final List<J> items;
  final bool resume;
  final VoidCallback? more;
  const Shelf(this.title, this.items, {super.key, this.resume = false, this.more});

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context);
    final sw = MediaQuery.sizeOf(context).width;
    final cw = resume ? (sw > kWide ? cardWidth(context) * 1.25 : sw * .56) : cardWidth(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad + 4 - (kTv ? 10 : 0), 22, pad, 2),
        child: Pressable(
          onTap: more,
          child: Padding(
            padding: kTv ? const EdgeInsets.symmetric(horizontal: 10, vertical: 2) : EdgeInsets.zero,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
            T(title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
            if (more != null) const Icon(CupertinoIcons.chevron_right, size: 24, color: Color(0x99F5F5F7)),
          ])),
        ),
      ),
      SizedBox(
        height: cw * 9 / 16 + (resume ? 74 : 30),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.fromLTRB(pad, 10, pad, 18),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 12),
          itemBuilder: (c, i) => resume ? ResumeCard(items[i], width: cw) : WideCard(items[i], width: cw),
        ),
      ),
    ]);
  }
}

/// Disney+ stüdyo kutusu
class BrandTile extends StatelessWidget {
  final String title;
  final String? image;
  final IconData? icon;
  final double width;
  final VoidCallback onTap;
  const BrandTile(
      {super.key, required this.title, this.image, this.icon, required this.width, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final txt = Padding(
      padding: const EdgeInsets.all(8),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) Padding(padding: const EdgeInsets.only(right: 8), child: Icon(icon, size: 20)),
        Flexible(
          child: T(title.toUpperCase(),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.1, fontSize: 13)),
        ),
      ]),
    );
    return Pressable(
      onTap: onTap,
      child: Container(
        width: width,
        height: width * 9 / 16,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Color(0xFFFFFFFF).withAlpha(26), width: 2),
          gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF30323E), Color(0xFF1E1F2A)]),
          boxShadow: const [BoxShadow(color: Color(0xDD000000), blurRadius: 14, offset: Offset(0, 8))],
        ),
        alignment: Alignment.center,
        child: image == null
            ? txt
            : Padding(
                padding: EdgeInsets.all(width * .12),
                child: CachedNetworkImage(
                    imageUrl: image!, fit: BoxFit.contain, errorWidget: (_, __, ___) => txt)),
      ),
    );
  }
}

/// Kenarları görünen, kendiliğinden dönen vitrin
/// A · Cam vitrini: kenardan kenara görsel, aşağı doğru zemine karışan kararma,
/// beyaz "Oynat", cam "+" ve sayfa noktaları. Üst kısma başlık çubuğu bindirilir.
class HeroCarousel extends StatefulWidget {
  final List<J> items;
  const HeroCarousel(this.items, {super.key});
  static double heightFor(BuildContext c) {
    final w = MediaQuery.sizeOf(c).width;
    if (kTv) return (MediaQuery.sizeOf(c).height * .76).roundToDouble();
    return w > kWide ? heroHeight(c, .60, .60) : min(w * 1.28, 560.0).roundToDouble(); // kesirli yükseklikte resmin altında ince bir çizgi kalıyor
  }

  @override
  State<HeroCarousel> createState() => _HeroCarouselState();
}

class _HeroCarouselState extends State<HeroCarousel> {
  static const big = 100000;
  late final PageController pc;
  Timer? t;
  int page = 0;
  DateTime touched = DateTime.fromMillisecondsSinceEpoch(0);
  final Map<String, bool> favs = {};

  int get n => widget.items.length;

  @override
  void initState() {
    super.initState();
    page = n > 1 ? (big ~/ 2) - ((big ~/ 2) % n) : 0;
    pc = PageController(initialPage: page);
    if (n > 1) {
      t = Timer.periodic(const Duration(seconds: 8), (_) {
        if (!mounted || (!kTv && !pc.hasClients)) return;
        // görünmüyorsa (başka sekme, üstte sayfa ya da oynatıcı açık) boşuna kaydırıp resim çözmesin
        if (playerOpen.value || !TickerMode.of(context) || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
        if (DateTime.now().difference(touched).inSeconds < 7) return;
        if (kTv) return setState(() => page++);
        pc.nextPage(duration: const Duration(milliseconds: 800), curve: Curves.easeInOutCubic);
      });
    }
  }

  @override
  void dispose() {
    t?.cancel();
    pc.dispose();
    super.dispose();
  }

  Future<void> _fav(J it) async {
    final id = '${it['Id']}';
    final now = !(favs[id] ?? ((it['UserData'] as Map?)?['IsFavorite'] == true));
    setState(() => favs[id] = now);
    HapticFeedback.selectionClick();
    try {
      final api = Api.I;
      now ? await api.post('/Users/${api.uid}/FavoriteItems/$id') : await api.delete('/Users/${api.uid}/FavoriteItems/$id');
      refreshBus.value++;
    } catch (_) {
      if (mounted) setState(() => favs[id] = !now);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = HeroCarousel.heightFor(context);
    if (n == 0) return SizedBox(height: MediaQuery.paddingOf(context).top + 64);
    final w = MediaQuery.sizeOf(context).width;
    final wide = w > kWide;
    final pad = wide ? 56.0 : 20.0;
    if (kTv) return _tv(h);
    return SizedBox(
      height: h,
      child: Stack(children: [
        NotificationListener<ScrollStartNotification>(
          onNotification: (_) {
            touched = DateTime.now();
            return false;
          },
          child: PageView.builder(
            controller: pc,
            itemCount: n > 1 ? big : 1,
            onPageChanged: (i) => setState(() => page = i),
            itemBuilder: (c, i) {
              final it = widget.items[i % n];
              final lg = logoUrl(it, w: 600);
              final isFav = favs['${it['Id']}'] ?? ((it['UserData'] as Map?)?['IsFavorite'] == true);
              final meta = [
                tx(it['Type'] == 'Series' ? 'Dizi' : 'Film'),
                ...((it['Genres'] as List?) ?? const []).take(2).map((e) => '$e'),
                if (it['ProductionYear'] != null) '${it['ProductionYear']}',
              ].join(' · ');
              return GestureDetector(
                onTap: () => openItem(c, it),
                child: Stack(fit: StackFit.expand, children: [
                  netImg(backdrop(it), align: wide ? const Alignment(.4, -.3) : const Alignment(0, -.2)),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0xCC0B0B0D), kBg],
                        stops: [0, .22, .5, .82, 1],
                      ),
                    ),
                  ),
                  if (wide)
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(colors: [Color(0xB30B0B0D), Color(0x000B0B0D)], stops: [0, .55]),
                      ),
                    ),
                  Positioned(
                    left: pad,
                    right: wide ? w * .5 : pad,
                    bottom: wide ? 56 : 30,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                      SizedBox(
                        height: wide ? 110 : 84,
                        width: wide ? w * .4 : w * .7,
                        child: lg != null
                            ? netImg(lg, fit: BoxFit.contain, align: Alignment.bottomLeft, error: _heroTitle(it, wide))
                            : _heroTitle(it, wide),
                      ),
                      const SizedBox(height: 10),
                      T(meta, style: const TextStyle(fontSize: 13, color: Color(0xB8F5F5F7))),
                      const SizedBox(height: 14),
                      Row(children: [
                        PillButton(it['Type'] == 'Series' ? 'Göz at' : 'Oynat',
                            icon: it['Type'] == 'Series' ? null : CupertinoIcons.play_fill,
                            height: 46,
                            onTap: () => it['Type'] == 'Series' ? openItem(c, it) : openPlayer(c, it)),
                        const SizedBox(width: 10),
                        GlassIcon(isFav ? CupertinoIcons.checkmark : CupertinoIcons.add,
                            size: 46, tooltip: isFav ? 'Listemden çıkar' : 'Listeme ekle', onTap: () => _fav(it)),
                      ]),
                    ]),
                  ),
                ]),
              );
            },
          ),
        ),
        if (n > 1)
          Positioned(
            right: pad,
            bottom: wide ? 72 : 46,
            child: IgnorePointer(
              child: Row(children: [
                for (var k = 0; k < n; k++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.only(left: 5),
                    width: k == page % n ? 18 : 5,
                    height: 5,
                    decoration: BoxDecoration(
                        color: k == page % n ? Color(0xFFFFFFFF) : Color(0x61FFFFFF), borderRadius: BorderRadius.circular(3)),
                  ),
              ]),
            ),
          ),
      ]),
    );
  }

  void _step(int d) {
    touched = DateTime.now();
    setState(() => page += d);
  }

  /// TV: görsel sağda, yazı ve düğmeler solda. Sağ/sol düğmelerin sonunda bir sonraki yapıma geçer.
  Widget _tv(double h) {
    final it = widget.items[page % n];
    final lg = logoUrl(it, w: 600), fav = favs['${it['Id']}'] ?? ((it['UserData'] as Map?)?['IsFavorite'] == true), series = it['Type'] == 'Series';
    final meta = [
      tx(series ? 'Dizi' : 'Film'),
      ...((it['Genres'] as List?) ?? const []).take(2).map((e) => '$e'),
      if (it['ProductionYear'] != null) '${it['ProductionYear']}',
    ].join(' · ');
    return SizedBox(
      height: h,
      child: Stack(fit: StackFit.expand, children: [
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 600),
          child: SizedBox.expand(key: ValueKey('${it['Id']}'), child: netImg(backdrop(it), align: const Alignment(.4, -.3))),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x99000000), Color(0x00000000), Color(0x00000000), Color(0xCC0B0B0D), kBg],
              stops: [0, .22, .5, .82, 1],
            ),
          ),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xCC0B0B0D), Color(0x000B0B0D)], stops: [0, .6])),
        ),
        Positioned(
          left: hPad(context) + 4,
          bottom: 34,
          width: 520,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: 96,
              width: 380,
              child: lg != null
                  ? netImg(lg, fit: BoxFit.contain, align: Alignment.bottomLeft, error: _heroTitle(it, false))
                  : _heroTitle(it, false),
            ),
            const SizedBox(height: 12),
            T(meta, style: const TextStyle(fontSize: 14, color: Color(0xD9F5F5F7))),
            if ('${it['Overview'] ?? ''}'.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('${it['Overview']}',
                  maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, height: 1.45, color: Color(0xB8F5F5F7))),
            ],
            const SizedBox(height: 18),
            TvKeys(
              onEdge: (d) {
                if (n < 2 || (d != TraversalDirection.left && d != TraversalDirection.right)) return false;
                _step(d == TraversalDirection.right ? 1 : -1);
                return true;
              },
              child: Row(children: [
                PillButton(series ? 'Göz at' : 'Oynat',
                    icon: series ? null : CupertinoIcons.play_fill, height: 46, onTap: () => series ? openItem(context, it) : openPlayer(context, it)),
                const SizedBox(width: 14),
                GlassIcon(CupertinoIcons.info, size: 46, tooltip: 'Ayrıntılar', onTap: () => openItem(context, it)),
                const SizedBox(width: 14),
                GlassIcon(fav ? CupertinoIcons.checkmark : CupertinoIcons.add,
                    size: 46, tooltip: fav ? 'Listemden çıkar' : 'Listeme ekle', onTap: () => _fav(it)),
              ]),
            ),
          ]),
        ),
        if (n > 1)
          Positioned(
            right: hPad(context) + 8,
            bottom: 50,
            child: Row(children: [
              for (var k = 0; k < n; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.only(left: 6),
                  width: k == page % n ? 20 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                      color: k == page % n ? const Color(0xFFFFFFFF) : const Color(0x61FFFFFF), borderRadius: BorderRadius.circular(3)),
                ),
            ]),
          ),
      ]),
    );
  }

  Widget _heroTitle(J it, bool wide) => Align(
        alignment: Alignment.bottomLeft,
        child: T('${it['Name'] ?? ''}',
            maxLines: 2,
            style: TextStyle(fontSize: wide ? 52 : 36, height: 1, fontWeight: FontWeight.w800, letterSpacing: -1)),
      );
}

class Loading extends StatelessWidget {
  const Loading({super.key});
  @override
  Widget build(BuildContext context) =>
      const Center(child: CupertinoActivityIndicator());
}

class ErrorView extends StatelessWidget {
  final String text;
  final VoidCallback? retry;
  const ErrorView(this.text, {super.key, this.retry});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(CupertinoIcons.wifi_slash, size: 42, color: kMuted),
            const SizedBox(height: 12),
            T(text, textAlign: TextAlign.center, style: const TextStyle(color: kMuted)),
            if (retry != null) ...[
              const SizedBox(height: 16),
              PillButton('Tekrar dene', onTap: retry!, height: 42),
            ],
          ]),
        ),
      );
}

/// iOS büyük başlıklı üst çubuk (sliver)
Widget iosNav(String title, {String? back = 'Geri', Widget? trailing}) => CupertinoSliverNavigationBar(
      largeTitle: T(title, style: const TextStyle(color: Color(0xFFF5F5F7))),
      backgroundColor: const Color(0xCC0B0B0D),
      border: null,
      automaticallyImplyLeading: !kTv, // TV'de kumandanın geri tuşu var
      previousPageTitle: back == null || kTv ? null : tx(back),
      trailing: trailing,
    );

/// Cam metin kutusu (Material çizgili alan yerine)
class IosField extends StatelessWidget {
  final TextEditingController controller;
  final String placeholder;
  final bool obscure;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction? action;
  final bool first; // TV: sayfa açılınca odak burada
  const IosField(this.controller, this.placeholder,
      {super.key, this.obscure = false, this.keyboardType, this.onSubmitted, this.action, this.first = false});
  @override
  Widget build(BuildContext context) => kTv
      ? TvField(
          first: first,
          builder: (_, node, editing, on, done) => _field(
              node: node,
              readOnly: !editing,
              on: on,
              submit: (v) {
                done();
                // "Sonraki": bir alttaki kutuya, son kutuda işi başlat
                action == TextInputAction.next ? tvMove(TraversalDirection.down) : onSubmitted?.call(v);
              }),
        )
      : _field(submit: onSubmitted);

  Widget _field({FocusNode? node, bool readOnly = false, bool on = false, ValueChanged<String>? submit}) => CupertinoTextField(
        controller: controller,
        focusNode: node,
        readOnly: readOnly,
        showCursor: node == null ? null : !readOnly,
        // TV: klavye kapanınca odak kutuda kalsın
        onEditingComplete: node == null ? null : controller.clearComposing,
        placeholder: tx(placeholder),
        obscureText: obscure,
        keyboardType: keyboardType,
        textInputAction: action,
        onSubmitted: submit,
        autocorrect: false,
        cursorColor: kAccent,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        style: const TextStyle(color: Color(0xFFF5F5F7), fontSize: 16),
        placeholderStyle: const TextStyle(color: Color(0x73F5F5F7), fontSize: 16),
        decoration: BoxDecoration(
          color: Color(0xFFFFFFFF).withAlpha(22),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: on ? const Color(0xFFFFFFFF) : Color(0xFFFFFFFF).withAlpha(20), width: on ? 2 : 1),
        ),
      );
}

// ---------------- iOS bildirimi (Material SnackBar yerine) ----------------
OverlayEntry? _toastEntry;

/// iOS gibi üstten kayarak inen cam kapsül; birkaç saniye sonra kendiliğinden çekilir,
/// yukarı itince kapanır. Eski SnackBar çağrıları da buraya yönlenir.
void iosToast(BuildContext context, String text,
        {Duration duration = const Duration(milliseconds: 2800), String? action, VoidCallback? onAction}) =>
    // metin Türkçe kalır (simge seçimi buna bakar), ekrana çizilirken çevrilir
    showIosToast(context, text, duration: duration, actionLabel: action, onAction: onAction);

void showIosToast(BuildContext context, String text,
    {Duration duration = const Duration(milliseconds: 2800), String? actionLabel, VoidCallback? onAction}) {
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  _toastEntry?.remove();
  _toastEntry = null;
  final low = text.toLowerCase();
  final bad = RegExp(r'amadı|emedi|hata|başarısız|couldn|failed|error|fehl|nicht erreichbar|konnte nicht').hasMatch(low);
  final info = !bad && RegExp(r'zaten|henüz|bekle|already|not yet|bereits|noch nicht').hasMatch(low);
  final icon = bad
      ? CupertinoIcons.exclamationmark_circle_fill
      : info
          ? CupertinoIcons.info_circle_fill
          : CupertinoIcons.checkmark_circle_fill;
  final color = bad ? const Color(0xFFFF6961) : (info ? const Color(0xFFF5F5F7) : kAccent);
  late OverlayEntry e;
  e = OverlayEntry(
    builder: (_) => _IosToast(
      text: text,
      icon: icon,
      color: color,
      duration: duration > const Duration(seconds: 6) ? const Duration(seconds: 6) : duration,
      actionLabel: actionLabel,
      onAction: onAction,
      onDone: () {
        if (_toastEntry == e) _toastEntry = null;
        if (e.mounted) e.remove();
      },
    ),
  );
  _toastEntry = e;
  overlay.insert(e);
  HapticFeedback.lightImpact();
}

class _IosToast extends StatefulWidget {
  final String text;
  final IconData icon;
  final Color color;
  final Duration duration;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDone;
  const _IosToast({required this.text, required this.icon, required this.color, required this.duration, this.actionLabel, this.onAction, required this.onDone});
  @override
  State<_IosToast> createState() => _IosToastState();
}

class _IosToastState extends State<_IosToast> with SingleTickerProviderStateMixin {
  late final AnimationController a = AnimationController(vsync: this, duration: const Duration(milliseconds: 520), reverseDuration: const Duration(milliseconds: 300));
  Timer? t;
  double drag = 0;

  @override
  void initState() {
    super.initState();
    a.forward();
    t = Timer(widget.duration, _close);
  }

  Future<void> _close() async {
    t?.cancel();
    if (!mounted) return;
    await a.reverse();
    widget.onDone();
  }

  @override
  void dispose() {
    t?.cancel();
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 8;
    final w = MediaQuery.sizeOf(context).width;
    return Positioned(
      top: top,
      left: 0,
      right: 0,
      child: Center(
        child: AnimatedBuilder(
          animation: a,
          builder: (_, child) {
            final k = Curves.easeOutBack.transform(a.value.clamp(0.0, 1.0));
            return Transform.translate(
              offset: Offset(0, (1 - k) * -(top + 80) + drag.clamp(-200.0, 12.0)),
              child: Opacity(opacity: a.value.clamp(0.0, 1.0), child: child),
            );
          },
          child: GestureDetector(
            onVerticalDragUpdate: (d) => setState(() => drag += d.delta.dy),
            onVerticalDragEnd: (d) {
              if (drag < -20 || (d.primaryVelocity ?? 0) < -300) {
                _close();
              } else {
                setState(() => drag = 0);
              }
            },
            child: DefaultTextStyle.merge(
              style: const TextStyle(decoration: TextDecoration.none),
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: min(w - 24, 520)),
                child: Glass(
                  radius: 26,
                  color: const Color(0xD92C2C32),
                  padding: const EdgeInsets.fromLTRB(16, 12, 14, 12),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(widget.icon, size: 22, color: widget.color),
                    const SizedBox(width: 10),
                    Flexible(
                      child: T(
                        widget.text,
                        style: const TextStyle(color: Color(0xFFF5F5F7), fontSize: 14.5, fontWeight: FontWeight.w500, height: 1.3, letterSpacing: -.1),
                      ),
                    ),
                    if (widget.actionLabel != null) ...[
                      const SizedBox(width: 10),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minSize: 30,
                        borderRadius: BorderRadius.circular(15),
                        color: const Color(0x33FFFFFF),
                        onPressed: () {
                          widget.onAction?.call();
                          _close();
                        },
                        child: T(widget.actionLabel!, style: const TextStyle(color: Color(0xFFF5F5F7), fontSize: 13.5, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------- Profil fotoğrafı ----------------
/// Jellyfin'deki profil fotoğrafı; yoksa adın baş harfi. Fotoğraf değişince kendini yeniler.
class Avatar extends StatelessWidget {
  final double size;
  final double fontSize;
  const Avatar({super.key, this.size = 38, this.fontSize = 15});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Api.I.avatarBus,
      builder: (_, __, ___) {
        final api = Api.I;
        final letter = Center(
          child: T(api.name.isEmpty ? '?' : api.name[0].toUpperCase(),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: fontSize, color: const Color(0xFFF5F5F7))),
        );
        final u = api.avatarUrl(w: (size * 3).round());
        return SizedBox(
          width: size,
          height: size,
          child: u == null
              ? letter
              : ClipOval(
                  child: CachedNetworkImage(
                    imageUrl: u,
                    httpHeaders: api.headers,
                    fit: BoxFit.cover,
                    fadeInDuration: const Duration(milliseconds: 200),
                    placeholder: (_, __) => letter,
                    errorWidget: (_, __, ___) => letter,
                  ),
                ),
        );
      },
    );
  }
}

// ---------------- iOS bileşenleri (Material'ın yerine) ----------------

/// İnce ilerleme çubuğu (LinearProgressIndicator yerine)
class LinearBar extends StatelessWidget {
  final double? value;
  final Color? color;
  final Color? backgroundColor;
  final double minHeight;
  final BorderRadius? borderRadius;
  const LinearBar({super.key, this.value, this.color, this.backgroundColor, this.minHeight = 4, this.borderRadius});

  @override
  Widget build(BuildContext context) {
    final r = borderRadius ?? BorderRadius.circular(minHeight);
    return ClipRRect(
      borderRadius: r,
      child: SizedBox(
        height: minHeight,
        child: Stack(fit: StackFit.expand, children: [
          ColoredBox(color: backgroundColor ?? const Color(0x33FFFFFF)),
          FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: (value ?? 0).clamp(0.0, 1.0),
            child: ColoredBox(color: color ?? const Color(0xFFFFFFFF)),
          ),
        ]),
      ),
    );
  }
}

/// Dairesel ilerleme halkası (CircularProgressIndicator yerine); değer yoksa iOS dönen göstergesi
class RingProgress extends StatelessWidget {
  final double? value;
  final double strokeWidth;
  final Color color;
  const RingProgress({super.key, this.value, this.strokeWidth = 2, this.color = const Color(0xFFFFFFFF)});

  @override
  Widget build(BuildContext context) => value == null
      ? CupertinoActivityIndicator(color: color)
      : CustomPaint(painter: _RingPainter(value!.clamp(0.0, 1.0), strokeWidth, color), child: const SizedBox.expand());
}

class _RingPainter extends CustomPainter {
  final double v, w;
  final Color c;
  _RingPainter(this.v, this.w, this.c);
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromLTWH(w / 2, w / 2, s.width - w, s.height - w);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(r, 0, 6.2832, false, p..color = c.withAlpha(60));
    canvas.drawArc(r, -1.5708, 6.2832 * v, false, p..color = c);
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.v != v || o.c != c || o.w != w;
}

/// Dokununca hafifçe aydınlanan satır (iOS menüleri gibi; InkWell yerine)
class HighlightTap extends StatefulWidget {
  final VoidCallback onTap;
  final Widget child;
  final Color color;
  final bool first; // TV: açılınca odak burada
  const HighlightTap({super.key, required this.onTap, required this.child, this.color = const Color(0x1AFFFFFF), this.first = false});
  @override
  State<HighlightTap> createState() => _HighlightTapState();
}

class _HighlightTapState extends State<HighlightTap> {
  bool down = false;
  @override
  Widget build(BuildContext context) => TvFocus(
        onTap: widget.onTap,
        first: widget.first,
        inside: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => down = true),
          onTapCancel: () => setState(() => down = false),
          onTapUp: (_) => setState(() => down = false),
          onTap: widget.onTap,
          child: ColoredBox(color: down ? widget.color : const Color(0x00000000), child: widget.child),
        ),
      );
}

/// İnce ayırıcı çizgi (Divider yerine)
class Hairline extends StatelessWidget {
  final double height;
  final double thickness;
  final Color color;
  const Hairline({super.key, this.height = 1, this.thickness = .5, this.color = const Color(0x1FFFFFFF)});
  @override
  Widget build(BuildContext context) =>
      SizedBox(height: height, child: Center(child: Container(height: thickness, color: color)));
}

/// Oynatıcıdaki zaman çubuğu: iOS gibi düğmesiz kapsül; sürüklerken kalınlaşır.
/// Kenarlardan 12 boşluk bırakır (önizleme küçük resmi bu boşluğa göre hizalanır).
class SeekBar extends StatefulWidget {
  final double value, max;
  final bool active;
  final ValueChanged<double>? onChangeStart, onChanged, onChangeEnd;
  const SeekBar(
      {super.key, required this.value, required this.max, this.active = false, this.onChangeStart, this.onChanged, this.onChangeEnd});
  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _v;
  double _at(Offset p, double w) => ((p.dx - 12) / (w - 24)).clamp(0.0, 1.0) * widget.max;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, cs) {
        final w = cs.maxWidth;
        void start(Offset p) {
          _v = _at(p, w);
          widget.onChangeStart?.call(_v!);
        }

        void move(Offset p) {
          _v = _at(p, w);
          widget.onChanged?.call(_v!);
        }

        void end() {
          if (_v != null) widget.onChangeEnd?.call(_v!);
          _v = null;
        }

        final f = widget.max <= 0 ? 0.0 : (widget.value / widget.max).clamp(0.0, 1.0);
        final h = widget.active ? 8.0 : 4.0;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (d) => start(d.localPosition),
          onHorizontalDragUpdate: (d) => move(d.localPosition),
          onHorizontalDragEnd: (_) => end(),
          onHorizontalDragCancel: end,
          onTapDown: (d) => start(d.localPosition),
          onTapUp: (_) => end(),
          child: SizedBox(
            height: 28,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  height: h,
                  child: LinearBar(value: f, minHeight: h, color: const Color(0xFFFFFFFF), backgroundColor: const Color(0x3DFFFFFF)),
                ),
              ),
            ),
          ),
        );
      });
}

/// Seçenek listesi: iPhone'da alttan açılan iOS listesi, TV'de ortada kumandayla gezilen kutu
/// (geri tuşu kapattığı için orada "Vazgeç" yok).
class PickSheet extends StatelessWidget {
  final Widget? title, message;
  final List<CupertinoActionSheetAction> actions;
  final CupertinoActionSheetAction? cancelButton;
  const PickSheet({super.key, this.title, this.message, required this.actions, this.cancelButton});

  @override
  Widget build(BuildContext context) => !kTv
      ? CupertinoActionSheet(title: title, message: message, actions: actions, cancelButton: cancelButton)
      : _TvBox(title: title, message: message, rows: [
          for (final a in actions) (a.child, a.onPressed, a.isDestructiveAction, a.isDefaultAction),
        ]);
}

/// Soru kutusu: iPhone'da iOS uyarısı, TV'de aynı kutu
class AskBox extends StatelessWidget {
  final Widget? title, content;
  final List<CupertinoDialogAction> actions;
  const AskBox({super.key, this.title, this.content, required this.actions});

  @override
  Widget build(BuildContext context) => !kTv
      ? CupertinoAlertDialog(title: title, content: content, actions: actions)
      : _TvBox(title: title, message: content, rows: [
          for (final a in actions) (a.child, a.onPressed, a.isDestructiveAction, a.isDefaultAction),
        ]);
}

class _TvBox extends StatelessWidget {
  final Widget? title, message;

  /// (yazı, basınca, silme gibi geri dönüşsüz iş mi, şu an seçili olan mı)
  final List<(Widget, VoidCallback?, bool, bool)> rows;
  const _TvBox({this.title, this.message, required this.rows});

  @override
  Widget build(BuildContext context) {
    final base = CupertinoTheme.of(context).textTheme.textStyle;
    final at = rows.indexWhere((r) => r.$4);
    return Center(
      child: Container(
        width: 440,
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .8),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: const Color(0xFF222226),
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 40, offset: Offset(0, 16))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (title != null || message != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 6),
              child: Column(children: [
                if (title != null)
                  DefaultTextStyle(
                      style: base.copyWith(fontSize: 18, fontWeight: FontWeight.w700, color: const Color(0xFFF5F5F7), decoration: TextDecoration.none),
                      textAlign: TextAlign.center,
                      child: title!),
                if (message != null) ...[
                  const SizedBox(height: 4),
                  DefaultTextStyle(
                      style: base.copyWith(fontSize: 14, color: const Color(0x99F5F5F7), decoration: TextDecoration.none),
                      textAlign: TextAlign.center,
                      child: message!),
                ],
              ]),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < rows.length; i++)
                  TvFocus(
                    first: i == (at < 0 ? 0 : at),
                    inside: true,
                    onTap: rows[i].$2,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: DefaultTextStyle(
                        style: base.copyWith(
                            fontSize: 17, color: rows[i].$3 ? const Color(0xFFFF6961) : const Color(0xFFF5F5F7), decoration: TextDecoration.none),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        child: rows[i].$1,
                      ),
                    ),
                  ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Alttan açılan iOS sayfası (showModalBottomSheet yerine): yuvarlak köşe, tutamaç, aşağı çekince kapanır.
Future<T?> showIosSheet<T>(BuildContext context,
    {required WidgetBuilder builder, double maxWidth = 640, double maxHeightFactor = .92}) {
  HapticFeedback.selectionClick();
  return showCupertinoModalPopup<T>(
    context: context,
    builder: (c) => _IosSheet(maxWidth: maxWidth, maxHeightFactor: maxHeightFactor, child: Builder(builder: builder)),
  );
}

class _IosSheet extends StatefulWidget {
  final Widget child;
  final double maxWidth, maxHeightFactor;
  const _IosSheet({required this.child, required this.maxWidth, required this.maxHeightFactor});
  @override
  State<_IosSheet> createState() => _IosSheetState();
}

class _IosSheetState extends State<_IosSheet> {
  double drag = 0;
  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: mq.viewInsets.bottom),
        child: Transform.translate(
          offset: Offset(0, drag),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: widget.maxWidth, maxHeight: mq.size.height * widget.maxHeightFactor),
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(color: kSheet, borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
              clipBehavior: Clip.antiAlias,
              child: DefaultTextStyle(
                style: CupertinoTheme.of(context).textTheme.textStyle,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  // tutamaç: aşağı çekince kapanır
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onVerticalDragUpdate: (d) => setState(() => drag = (drag + d.delta.dy).clamp(0.0, 600.0)),
                    onVerticalDragEnd: (d) {
                      if (drag > 90 || (d.primaryVelocity ?? 0) > 700) {
                        Navigator.of(context).pop();
                      } else {
                        setState(() => drag = 0);
                      }
                    },
                    child: SizedBox(
                      width: double.infinity,
                      height: 22,
                      child: Center(
                        child: Container(
                          width: 36,
                          height: 5,
                          decoration: BoxDecoration(color: const Color(0x3CFFFFFF), borderRadius: BorderRadius.circular(3)),
                        ),
                      ),
                    ),
                  ),
                  Flexible(child: SafeArea(top: false, child: widget.child)),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Yuvarlak profil resmi kabı (CircleAvatar yerine)
class CircleBox extends StatelessWidget {
  final double radius;
  final Color backgroundColor;
  final Widget? child;
  const CircleBox({super.key, required this.radius, required this.backgroundColor, this.child});
  @override
  Widget build(BuildContext context) => Container(
        width: radius * 2,
        height: radius * 2,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: backgroundColor, shape: BoxShape.circle),
        child: child,
      );
}
