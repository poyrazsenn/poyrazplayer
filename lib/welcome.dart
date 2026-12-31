import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'splash.dart' show Splash;
import 'update.dart' show prettyVersion;
import 'util.dart';
import 'version.dart';
import 'widgets.dart';
import 'whats_new.g.dart';
import 'l10n.dart';

/// "Tüm yenilikler"de gösterilenler: kar taneli yılbaşı satırı da ayardaki gibi yalnızca 24 Aralık – 3 Ocak arasında durur
List<(String, List<List<String>>, String)> newsOn(DateTime d) => [
      for (final (name, items, note) in kAllNews) (name, [for (final x in items) if (x[0] != 'snow' || Splash.isNewYear(d)) x], note)
    ];

/// "Tüm yenilikler" sayfasındaki madde sayısı
int get newsCount => newsOn(DateTime.now()).fold(0, (n, g) => n + g.$2.length);

/// Vurgu renginin açık tonunda yuvarlak köşeli kare içinde simge
Widget _newsTile(String key, double size) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: kAccent.withAlpha(33), borderRadius: BorderRadius.circular(size * .28)),
      child: Icon(newsIcons[key] ?? CupertinoIcons.sparkles, size: size * .54, color: kAccent),
    );

/// Büyük sürümden (4.0) sonraki ilk açılışta tam ekran karşılama: altı öne çıkan özellik, "Devam" ve "Tüm yenilikler".
/// İçerik RELEASE_NOTES.md'deki "## Poyraz Player 4.0 · Birlikte" bölümünden gelir (tool/gen_whats_new.py).
class BigNewsPage extends StatefulWidget {
  const BigNewsPage({super.key});
  @override
  State<BigNewsPage> createState() => _BigNewsPageState();
}

class _BigNewsPageState extends State<BigNewsPage> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1250));

  /// Logo, başlık, maddeler ve düğmeler sırayla belirir
  late final steps = [
    for (var i = 0, n = kHighlights.length + 3; i < n; i++)
      CurvedAnimation(parent: a, curve: Interval(.16 + .5 * i / n, .5 + .5 * i / n, curve: Curves.easeOutCubic)),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (a.value > 0 || a.isAnimating) return;
    // iPhone'da "Hareketi Azalt" açıksa beklemeden görünür
    MediaQuery.disableAnimationsOf(context) ? a.value = 1 : a.forward();
  }

  @override
  void dispose() {
    for (final s in steps) {
      s.dispose();
    }
    a.dispose();
    super.dispose();
  }

  Widget _in(int i, Widget child) => FadeTransition(
        opacity: steps[i],
        child: AnimatedBuilder(
          animation: steps[i],
          builder: (_, c) => Transform.translate(offset: Offset(0, 18 * (1 - steps[i].value)), child: c),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final wide = wideLayout(context);
    final h = MediaQuery.sizeOf(context).height;
    // boşluklar ekranın boyuna göre: iPhone SE ve yatay iPad dar, uzun iPhone'lar geniş
    final short = wide ? h < 900 : h < 700, tall = !wide && h > 900;
    final gap = wide ? (short ? 10.0 : 24.0) : (short ? 14.0 : (tall ? 23.0 : 17.0));
    final list = SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(24, short ? 10 : (tall ? 26 : 17), 24, short && wide ? 12 : 24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _in(
          0,
          Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFF16171B),
                borderRadius: BorderRadius.circular(9),
                border: Border.all(color: const Color(0x14FFFFFF)),
              ),
              child: const Center(child: PMark(size: 24)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Poyraz Player $kBigVersion · ${tx(kBigName)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: .2, color: Color(0x99F5F5F7))),
            ),
          ]),
        ),
        SizedBox(height: short ? (wide ? 8 : 14) : 18),
        _in(
          1,
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              header: true,
              child: Text(tf('{v}’a hoş geldin', {'v': kBigVersion}),
                  style: TextStyle(fontSize: wide && short ? 30 : wide ? 42 : 34, height: 1.12, fontWeight: FontWeight.w800, letterSpacing: -1)),
            ),
            const SizedBox(height: 8),
            T('Şimdiye kadarki en büyük güncelleme. En çok fark edeceklerin:',
                style: TextStyle(fontSize: wide && !short ? 17 : 15, height: 1.45, color: const Color(0xADF5F5F7))),
          ]),
        ),
        SizedBox(height: short ? (wide ? 14 : 20) : (wide || tall ? 34 : 26)),
        for (final (i, x) in kHighlights.indexed)
          Padding(
            padding: EdgeInsets.only(bottom: i == kHighlights.length - 1 ? 0 : gap),
            child: _in(
              i + 2,
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _newsTile(x[0], wide ? (short ? 38 : 50) : 42),
                SizedBox(width: wide ? 18 : 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    T(x[1], style: TextStyle(fontSize: wide ? (short ? 16 : 18) : 15, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -.1)),
                    const SizedBox(height: 3),
                    T(x[2], style: TextStyle(fontSize: wide ? (short ? 14 : 15.5) : 13, height: 1.42, color: const Color(0xA8F5F5F7))),
                  ]),
                ),
              ]),
            ),
          ),
      ]),
    );
    final buttons = Padding(
      padding: EdgeInsets.fromLTRB(24, wide ? (short ? 6 : 18) : 0, 24, short ? 6 : 0),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        PillButton('Devam', height: 52, expand: true, onTap: () => Navigator.of(context).pop()),
        const SizedBox(height: 4),
        Pressable(
          haptic: true,
          onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const AllNewsPage())),
          child: SizedBox(
            height: 44,
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Flexible(
                child: Text(tf('Tüm yenilikler ({n})', {'n': newsCount}),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kAccent)),
              ),
              const SizedBox(width: 3),
              Icon(CupertinoIcons.chevron_right, size: 14, color: kAccent),
            ]),
          ),
        ),
      ]),
    );
    // sığmayan yazı düğmelerin üstünde keskin kesilmesin
    final body = Stack(children: [
      list,
      const Positioned(
        left: 0,
        right: 0,
        bottom: 0,
        height: 20,
        child: IgnorePointer(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000B0B0D), kBg]),
            ),
          ),
        ),
      ),
    ]);
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: wide ? (short ? 640 : 560) : double.infinity),
            // telefonda düğmeler altta durur, iPad'de hepsi ortada toplanır
            child: Column(mainAxisSize: wide ? MainAxisSize.min : MainAxisSize.max, children: [
              wide ? Flexible(child: body) : Expanded(child: body),
              _in(kHighlights.length + 2, buttons),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Büyük sürümle gelen her şey, bölüm bölüm. iPad'de iki sütun.
class AllNewsPage extends StatelessWidget {
  const AllNewsPage({super.key});

  Widget _row(List<String> x) => Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: _newsTile(x[0], 30)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              T(x[1], style: const TextStyle(fontSize: 15, height: 1.3, fontWeight: FontWeight.w600, letterSpacing: -.1)),
              const SizedBox(height: 2),
              T(x[2], style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0x9EF5F5F7))),
            ]),
          ),
        ]),
      );

  Widget _group((String, List<List<String>>, String) g) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 7),
          child: Semantics(
            header: true,
            child: Text(upper(tx(g.$1)),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, letterSpacing: .5, color: Color(0x8CF5F5F7))),
          ),
        ),
        Container(
          decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            for (final (i, x) in g.$2.indexed) ...[
              if (i > 0)
                const Padding(padding: EdgeInsets.only(left: 56), child: Hairline(height: .5, thickness: .5, color: Color(0x1AFFFFFF))),
              _row(x),
            ],
          ]),
        ),
        if (g.$3.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 7, 16, 0),
            child: T(g.$3, style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0x73F5F5F7))),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    const side = 16.0; // büyük başlıkla aynı hizada
    // iPad: gruplar sırayla, o an kısa kalan sütuna
    final cols = [for (var i = 0; i < (wideLayout(context) ? 2 : 1); i++) <Widget>[]];
    final filled = List.filled(cols.length, 0);
    for (final g in newsOn(DateTime.now())) {
      final c = filled.indexOf(filled.reduce((a, b) => a <= b ? a : b));
      cols[c].add(_group(g));
      filled[c] += g.$2.length * 2 + 1;
    }
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: CustomScrollView(slivers: [
        iosNav(tf('{v}’daki yenilikler', {'v': kBigVersion})),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 2, side, 40 + MediaQuery.paddingOf(context).bottom),
          sliver: SliverList.list(children: [
            Text('${tf('{n} yenilik', {'n': newsCount})} · Poyraz Player $kBigVersion · ${tx(kBigName)}',
                style: const TextStyle(fontSize: 14, color: Color(0x99F5F5F7))),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (i, c) in cols.indexed) ...[
                if (i > 0) const SizedBox(width: 20),
                Expanded(child: Column(children: c)),
              ],
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// Küçük güncellemelerde uygulamanın üstüne açılan yenilikler sayfası.
/// iOS'taki "Yenilikler" sayfası gibi: büyük ortalanmış başlık, solda dolgulu simgeler, altta Devam.
Future<void> showSmallWhatsNew(BuildContext context) {
  HapticFeedback.lightImpact();
  return showIosSheet(
    context,
    maxWidth: 560,
    builder: (c) {
      final ver = prettyVersion(kVersion);
      final major = ver.split(' ').first;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .88),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(32, 36, 32, 8),
              child: Column(children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: const Color(0xFF16171B), borderRadius: BorderRadius.circular(15)),
                  child: const Center(child: PMark(size: 42)),
                ),
                const SizedBox(height: 18),
                T(tf('{v} sürümünde yenilikler', {'v': major}),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 30, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.8)),
                const SizedBox(height: 6),
                T('Poyraz Player $ver', style: const TextStyle(fontSize: 13, color: Color(0x8CF5F5F7))),
                const SizedBox(height: 30),
                for (final w in kWhatsNew)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 22),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                        width: 44,
                        child: Icon(newsIcons[w[0]] ?? CupertinoIcons.sparkles, size: 32, color: kAccent),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          T(w[1], style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, letterSpacing: -.2)),
                          const SizedBox(height: 3),
                          T(w[2], style: const TextStyle(fontSize: 14.5, height: 1.4, color: Color(0xB3F5F5F7))),
                        ]),
                      ),
                    ]),
                  ),
              ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 8, 32, 20),
            child: PillButton('Devam', height: 54, expand: true, onTap: () => Navigator.pop(c)),
          ),
        ]),
      );
    },
  );
}

/// Yenilik simgeleri; anahtarları RELEASE_NOTES.md'de maddenin sonuna yazılır: <!--bell-->
const newsIcons = <String, IconData>{
  'phone': CupertinoIcons.device_phone_portrait,
  'inbox': CupertinoIcons.tray_fill,
  'sliders': CupertinoIcons.slider_horizontal_3,
  'clock': CupertinoIcons.clock_fill,
  'plus': CupertinoIcons.plus_circle_fill,
  'download': CupertinoIcons.arrow_down_circle_fill,
  'retry': CupertinoIcons.arrow_clockwise_circle_fill,
  'request': CupertinoIcons.plus_circle_fill,
  'preview': CupertinoIcons.rectangle_stack_fill,
  'next': CupertinoIcons.forward_end_fill,
  'subtitles': CupertinoIcons.captions_bubble_fill,
  'layout': CupertinoIcons.rectangle_grid_2x2_fill,
  'person': CupertinoIcons.person_crop_circle_fill,
  'library': CupertinoIcons.film_fill,
  'update': CupertinoIcons.sparkles,
  'snow': CupertinoIcons.snow,
  'sun': CupertinoIcons.sun_max_fill,
  'audio': CupertinoIcons.speaker_2_fill,
  'night': CupertinoIcons.moon_fill,
  'top': CupertinoIcons.star_circle_fill,
  'explore': CupertinoIcons.compass_fill,
  'sync': CupertinoIcons.arrow_2_circlepath,
  'calendar': CupertinoIcons.calendar,
  'people': CupertinoIcons.person_2_fill,
  'guest': CupertinoIcons.person_badge_plus,
  'order': CupertinoIcons.list_number,
  'speed': CupertinoIcons.speedometer,
  'trailer': CupertinoIcons.play_rectangle_fill,
  'heart': CupertinoIcons.heart_fill,
  'similar': CupertinoIcons.square_stack_3d_up_fill,
  'battery': CupertinoIcons.battery_full,
  'web': CupertinoIcons.globe,
  'language': CupertinoIcons.globe,
  'info': CupertinoIcons.info_circle_fill,
  'intro': CupertinoIcons.play_circle_fill,
  'photo': CupertinoIcons.camera_fill,
  'bell': CupertinoIcons.bell_fill,
  'grid': CupertinoIcons.square_grid_2x2_fill,
  'tv': CupertinoIcons.tv_fill,
  'devices': CupertinoIcons.device_phone_portrait,
  'filter': CupertinoIcons.line_horizontal_3_decrease_circle_fill,
  'settings': CupertinoIcons.gear_solid,
  'fix': CupertinoIcons.wrench_fill,
  'star': CupertinoIcons.star_fill,
};
