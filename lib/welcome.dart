import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'update.dart' show prettyVersion;
import 'util.dart';
import 'version.dart';
import 'widgets.dart';
import 'whats_new.g.dart';
import 'l10n.dart';

class _Card {
  final String title, body;
  final List<Color> hero;
  final Widget Function() art;
  const _Card(this.title, this.body, this.hero, this.art);
}

/// 3.0: "Poyraz Player'a hoş geldin" turu (tam ekran, kaydırmalı kartlar)
class WelcomeTour extends StatefulWidget {
  const WelcomeTour({super.key});
  @override
  State<WelcomeTour> createState() => _WelcomeTourState();
}

class _WelcomeTourState extends State<WelcomeTour> {
  final pc = PageController();
  int i = 0;

  static Widget _glassBox(Widget child, {double w = 150, double h = 150, double r = 34}) => Container(
        width: w,
        height: h,
        decoration: BoxDecoration(
          color: const Color(0x8C16171B),
          borderRadius: BorderRadius.circular(r),
          border: Border.all(color: Colors.white.withAlpha(46)),
          boxShadow: const [BoxShadow(color: Color(0x80000000), blurRadius: 40, offset: Offset(0, 20))],
        ),
        child: Center(child: child),
      );

  late final cards = <_Card>[
    _Card('Poyraz Player’a hoş geldin',
        'Jelly+ artık Poyraz Player. Yeni isim, yeni logo ve baştan tasarlanmış sade bir arayüz.',
        const [Color(0xFF2F4A63), Color(0xFF1A2A3A)],
        () => _glassBox(const PMark(size: 104))),
    _Card('Tam bir iPhone uygulaması',
        'iOS anahtarları, cam menüler, havada duran alt bar. Dokunuşlarda hafif titreşim; dalga efektleri yok.',
        const [Color(0xFF3A3F57), Color(0xFF1B1D2A)],
        () => _glassBox(const Icon(Icons.phone_iphone_rounded, size: 76, color: Colors.white), w: 130, h: 180)),
    _Card('Yepyeni oynatıcı',
        'Sade kontroller, altta bölüm kartları. Sol tarafta kaydırarak parlaklık; karanlık sahneler için görüntü ayarları.',
        const [Color(0xFF3E352B), Color(0xFF1D1914)],
        () => _glassBox(
            const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(Icons.replay_10_rounded, size: 34, color: Colors.white),
              SizedBox(width: 18),
              Icon(Icons.pause_circle_filled_rounded, size: 64, color: Colors.white),
              SizedBox(width: 18),
              Icon(Icons.forward_10_rounded, size: 34, color: Colors.white),
            ]),
            w: 270,
            h: 150,
            r: 24)),
    _Card('Her şey yerinde',
        'Girişlerin, indirdiklerin, izleme geçmişin ve ayarların olduğu gibi duruyor. iPad\'de üstte sekme kapsülü ve iki sütunlu sayfalar seni bekliyor.',
        const [Color(0xFF34506B), Color(0xFF16222E)],
        () => Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                  color: Colors.white.withAlpha(26), shape: BoxShape.circle, border: Border.all(color: Colors.white.withAlpha(46))),
              child: const Icon(Icons.check_rounded, size: 72, color: Colors.white),
            )),
  ];

  void next() {
    HapticFeedback.selectionClick();
    if (i == cards.length - 1) {
      Navigator.of(context).pop();
    } else {
      pc.nextPage(duration: const Duration(milliseconds: 380), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = cards[i];
    final h = MediaQuery.sizeOf(context).height;
    return Scaffold(
      backgroundColor: kBg,
      body: Stack(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 450),
          height: h * .62,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomCenter,
              colors: [c.hero[0], c.hero[1], kBg],
              stops: const [0, .55, 1],
            ),
          ),
        ),
        Container(
          height: h * .62,
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment(.5, -.5),
              radius: .8,
              colors: [Color(0x4DFFD6AA), Color(0x00FFD6AA)],
            ),
          ),
        ),
        SafeArea(
          child: Column(children: [
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 16, 0),
                child: Opacity(
                  opacity: i == cards.length - 1 ? 0 : 1,
                  child: Pressable(
                    onTap: () => pc.animateToPage(cards.length - 1,
                        duration: const Duration(milliseconds: 450), curve: Curves.easeOutCubic),
                    child: Glass(
                      radius: 18,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      child: const T('Atla', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: pc,
                itemCount: cards.length,
                onPageChanged: (k) => setState(() => i = k),
                itemBuilder: (_, k) {
                  final x = cards[k];
                  return Column(children: [
                    Expanded(flex: 11, child: Center(child: x.art())),
                    Expanded(
                      flex: 9,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 28),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          T(x.title,
                              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.9, height: 1.1)),
                          const SizedBox(height: 12),
                          T(x.body, style: const TextStyle(fontSize: 15, height: 1.5, color: Color(0xB8F5F5F7))),
                        ]),
                      ),
                    ),
                  ]);
                },
              ),
            ),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var k = 0; k < cards.length; k++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: k == i ? 22 : 6,
                  height: 6,
                  decoration: BoxDecoration(color: k == i ? Colors.white : Colors.white30, borderRadius: BorderRadius.circular(3)),
                ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 22, 28, 18),
              child: PillButton(i == cards.length - 1 ? 'Başla' : 'Devam', height: 54, expand: true, onTap: next),
            ),
          ]),
        ),
      ]),
    );
  }
}

const _icons = {
  'download': Icons.download_for_offline_outlined,
  'request': Icons.playlist_add,
  'preview': Icons.view_carousel_outlined,
  'next': Icons.skip_next_outlined,
  'subtitles': Icons.subtitles_outlined,
  'layout': Icons.dashboard_outlined,
  'person': Icons.person_outline,
  'library': Icons.video_library_outlined,
  'update': Icons.new_releases_outlined,
  'audio': Icons.graphic_eq,
  'night': Icons.nightlight_outlined,
  'top': Icons.emoji_events_outlined,
  'explore': Icons.explore_outlined,
  'sync': Icons.sync_rounded,
  'calendar': Icons.calendar_month_outlined,
  'order': Icons.format_list_numbered_rounded,
  'speed': Icons.speed,
  'trailer': Icons.movie_filter_outlined,
  'similar': Icons.auto_awesome_motion_outlined,
  'battery': Icons.battery_charging_full_rounded,
  'web': Icons.language_rounded,
  'intro': Icons.play_circle_outline_rounded,
  'bell': Icons.notifications_none_rounded,
  'fix': Icons.build_rounded,
  'settings': Icons.tune_rounded,
  'grid': Icons.grid_view_rounded,
  'filter': Icons.filter_list_rounded,
  'photo': Icons.account_circle_outlined,
};

/// 3.1 ve sonrası: küçük güncellemelerde uygulamanın üstüne açılan cam yenilikler sayfası.
/// iOS'taki "Yenilikler" sayfası gibi: büyük ortalanmış başlık, solda dolgulu simgeler, altta Devam.
Future<void> showSmallWhatsNew(BuildContext context) {
  HapticFeedback.lightImpact();
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: kSheet,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
    clipBehavior: Clip.antiAlias,
    builder: (c) {
      final ver = prettyVersion(kVersion);
      final major = ver.split(' ').first;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .92, maxWidth: 560),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // tutamaç
          Container(
            margin: const EdgeInsets.only(top: 6),
            width: 36,
            height: 5,
            decoration: BoxDecoration(color: Colors.white.withAlpha(60), borderRadius: BorderRadius.circular(3)),
          ),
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
                        child: Icon(_cupIcons[w[0]] ?? CupertinoIcons.sparkles, size: 32, color: kAccent),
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

/// iOS tarzı (SF Symbols benzeri) dolgulu simgeler
const _cupIcons = <String, IconData>{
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
  'audio': CupertinoIcons.speaker_2_fill,
  'night': CupertinoIcons.moon_fill,
  'top': CupertinoIcons.star_circle_fill,
  'explore': CupertinoIcons.compass_fill,
  'sync': CupertinoIcons.arrow_2_circlepath,
  'calendar': CupertinoIcons.calendar,
  'order': CupertinoIcons.list_number,
  'speed': CupertinoIcons.speedometer,
  'trailer': CupertinoIcons.play_rectangle_fill,
  'similar': CupertinoIcons.square_stack_3d_up_fill,
  'battery': CupertinoIcons.battery_full,
  'web': CupertinoIcons.globe,
  'language': CupertinoIcons.globe,
  'info': CupertinoIcons.info_circle_fill,
  'intro': CupertinoIcons.play_circle_fill,
  'photo': CupertinoIcons.camera_fill,
  'bell': CupertinoIcons.bell_fill,
  'grid': CupertinoIcons.square_grid_2x2_fill,
  'filter': CupertinoIcons.line_horizontal_3_decrease_circle_fill,
  'settings': CupertinoIcons.gear_solid,
  'fix': CupertinoIcons.wrench_fill,
  'star': CupertinoIcons.star_fill,
};
