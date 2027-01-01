import 'dart:async';

import 'package:flutter/cupertino.dart';

import 'announce.dart';
import 'api.dart';
import 'home_newyear.dart';
import 'home_themes.dart';
import 'home_widget.dart';
import 'discover.dart';
import 'nav.dart';
import 'notifications.dart';
import 'seerr.dart';
import 'supporter.dart';
import 'util.dart';
import 'widgets.dart';
import 'l10n.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _Studio {
  final String id, name;
  int n = 0;
  String? img;
  _Studio(this.id, this.name);
}

class _HomeScreenState extends State<HomeScreen> {
  final api = Api.I;
  bool loading = true;
  String err = '';
  List<J> res = [], fav = [], feat = [], cols = [], libs = [];
  List<List<J>> lat = []; // kütüphanelerin son eklenenleri, ne kadar eski olursa olsun
  List<List<J>> news = []; // onların gerçekten yeni olanları
  TopLists top = const TopLists();
  List<J> soon = [], ann = [], today = [], winter = [];
  final scrollY = ValueNotifier<double>(0);
  bool slow = false;
  Timer? _slowT;
  List<_Studio> studios = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => load());
    refreshBus.addListener(_silent);
    resumeBus.addListener(_silent);
    L.changed.addListener(_silent); // Seerr'den gelen adlar uygulamanın dilinde
    Seerr.I.changed.addListener(_discover); // Seerr bağlandı: Top 10 hemen gelsin
    Supporter.I.homeChanged.addListener(_theme);
  }

  @override
  void dispose() {
    refreshBus.removeListener(_silent);
    resumeBus.removeListener(_silent);
    L.changed.removeListener(_silent);
    Seerr.I.changed.removeListener(_discover);
    Supporter.I.homeChanged.removeListener(_theme);
    scrollY.dispose();
    _slowT?.cancel();
    super.dispose();
  }

  void _silent() => load(silent: true);

  /// Alınamazsa null: "boş" ile "sunucuya ulaşılamadı" karışmasın. Önceden sessiz yenilemede tek bir
  /// istek düşünce "İzlemeye devam et" satırı kayboluyor, ana ekran widget'ı da boşalıyordu.
  Future<List<J>?> safe(Future<List<J>> f) async {
    try {
      return await f;
    } catch (_) {
      return null;
    }
  }

  Future<void> load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        loading = true;
        err = '';
      });
    }
    final u = api.uid;
    _slowT?.cancel();
    if (!silent) {
      _slowT = Timer(const Duration(seconds: 10), () {
        if (mounted && loading) setState(() => slow = true);
      });
    }
    try {
      // 1) Önce ekranı dolduranlar: vitrin, devam et, kütüphaneler, Listem
      final r = await Future.wait<List<J>?>([
        safe(api.items('/Users/$u/Items/Resume?Limit=12&MediaTypes=Video&Fields=$kFields')),
        api.items('/Users/$u/Views'),
        safe(api.items('/Users/$u/Items?Filters=IsFavorite&Recursive=true&IncludeItemTypes=Movie,Series&Limit=30&Fields=$kFields')),
        silent && feat.isNotEmpty
            ? Future.value(feat)
            : safe(api.items('/Users/$u/Items?IncludeItemTypes=Movie,Series&Recursive=true&SortBy=Random&Limit=24&ImageTypes=Backdrop&Fields=$kFields')),
      ]);
      final views = r[1]!
          .where((v) => !['music', 'books', 'photos', 'playlists', 'livetv', 'boxsets', 'musicvideos'].contains(v['CollectionType']))
          .toList();
      if (!mounted) return;
      _slowT?.cancel();
      if (r[0] != null) HomeWidgetData.I.update(r[0]!);
      setState(() {
        res = r[0] ?? res;
        libs = views;
        fav = r[2] ?? fav;
        feat = r[3]?.where((x) => ((x['BackdropImageTags'] as List?) ?? const []).isNotEmpty).take(6).toList() ?? feat;
        err = ''; // internet gelince sessiz yenileme başarılı olsa da hata ekranı duruyordu
        loading = false;
        slow = false;
      });
      _discover();
      _rest(views);
    } catch (e) {
      _slowT?.cancel();
      if (!mounted) return;
      if (silent && libs.isNotEmpty) return; // sessiz yenileme başarısız: eldekini göstermeye devam
      setState(() {
        loading = false;
        slow = false;
        err = tf('Ana sayfa yüklenemedi.\n{e}', {'e': e});
      });
    }
  }

  /// 2) Sonra yavaş olabilenler: yeni eklenenler, koleksiyonlar, stüdyolar. Ana sayfayı bekletmez.
  Future<void> _rest(List<J> views) async {
    final u = api.uid;
    final latF = Future.wait(views.map((v) => safe(api.items('/Users/$u/Items/Latest?ParentId=${v['Id']}&Limit=16&Fields=$kFields,DateCreated,DateLastMediaAdded'))));
    final colsF = safe(api.items('/Users/$u/Items?IncludeItemTypes=BoxSet&Recursive=true&SortBy=SortName&Limit=30&Fields=$kFields'));
    final stF = safe(api.items('/Users/$u/Items?IncludeItemTypes=Movie,Series&Recursive=true&SortBy=DateCreated&SortOrder=Descending&Limit=300&Fields=Studios'));
    final latest = await latF;
    if (!mounted) return;
    final lists = [for (var i = 0; i < latest.length; i++) latest[i] ?? (i < lat.length ? lat[i] : <J>[])];
    final fresh = await Future.wait(lists.map(onlyNew));
    if (!mounted) return;
    setState(() {
      lat = lists;
      news = fresh;
    });
    final c = await colsF;
    if (!mounted) return;
    if (c != null) setState(() => cols = c);
    final recent = await stF;
    if (recent == null) return;
    // stüdyolar: kütüphanede en çok içeriği olanlar; görselleri sadece bu 10 stüdyo için istenir
    final m = <String, _Studio>{};
    for (final x in recent) {
      for (final s in (x['Studios'] as List? ?? const [])) {
        final id = '${s['Id']}';
        (m[id] ??= _Studio(id, '${s['Name']}')).n++;
      }
    }
    final st = (m.values.where((s) => s.n >= 2).toList()..sort((a, b) => b.n.compareTo(a.n))).take(10).toList();
    if (st.isNotEmpty) {
      final imgs = await safe(api.items('/Users/$u/Items?Ids=${st.map((s) => s.id).join(',')}&EnableImageTypes=Primary,Thumb')) ?? const <J>[];
      final tags = {for (final s in imgs) '${s['Id']}': (s['ImageTags'] as Map?) ?? const {}};
      for (final s in st) {
        final t = tags[s.id];
        if (t == null) continue;
        if (t['Primary'] != null) {
          s.img = api.image(s.id, 'Primary', tag: t['Primary'], w: 400);
        } else if (t['Thumb'] != null) {
          s.img = api.image(s.id, 'Thumb', tag: t['Thumb'], w: 400);
        }
      }
    }
    if (mounted) setState(() => studios = st);
  }

  /// Keşif sıraları ana sayfayı bekletmeden ayrıca gelir. Her satır kendi verisi gelince çizilir: duyurular,
  /// bütün dizilerin takvimine bakan "Yakında"yı beklemesin.
  void _discover() {
    void on<X>(Future<X> f, void Function(X) set) => f.then((v) {
          if (mounted) setState(() => set(v));
        }).catchError((_) {});
    on(Announce.today(), (v) => today = v ?? today);
    on(Announce.upcoming(), (v) => ann = v ?? ann);
    on(Discover.I.top10(), (v) => top = v);
    on(Discover.I.upcoming(), (v) => soon = v);
    _winter();
  }

  /// Kütüphanedeki yılbaşı ve Noel filmleri (yalnızca yılbaşı ekranında)
  Future<void> _winter() async {
    if (Supporter.I.homeNow != Supporter.newYearHome.$1 || winter.isNotEmpty) return;
    final l = await safe(api.items('/Users/${api.uid}/Items?IncludeItemTypes=Movie,Series&Recursive=true&SortBy=Random&Limit=24'
        '&Tags=${Uri.encodeQueryComponent(NewYearHero.tags.join('|'))}&Fields=$kFields'));
    if (!mounted || l == null) return;
    // sunucu etikete bakmadan hepsini döndürürse alakasız film "yılbaşı filmi" olmasın
    setState(() => winter = l.where(NewYearHero.isWinter).toList());
  }

  /// Yılbaşı ekranındaki öneriler: önce yılbaşı filmleri, yoksa vitrindekiler
  List<J> get _nightFilms {
    bool ok(J x) => x['Type'] == 'Movie' && ((x['BackdropImageTags'] as List?) ?? const []).isNotEmpty;
    final w = winter.where(ok).toList();
    if (w.isNotEmpty) return w;
    final f = feat.where(ok).toList();
    return f.isNotEmpty ? f : feat;
  }

  /// Yılbaşı: Cam'ın sıraları, araya yılbaşı filmleri
  List<Widget> _yilbasi() => _cam()..insert(2, Shelf('Yılbaşı filmleri', winter));

  static IconData _libIcon(Object? t) => t == 'movies'
      ? CupertinoIcons.film
      : t == 'tvshows'
          ? CupertinoIcons.tv
          : CupertinoIcons.folder;

  Widget _pill(String label, IconData? icon, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Pressable(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0x1FFFFFFF),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: const Color(0x1AFFFFFF)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[Icon(icon, size: 17, color: const Color(0xFFF5F5F7)), const SizedBox(width: 7)],
              T(label, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );

  /// Son 15 günde eklenen varsa yalnızca onlar, "Yeni: Filmler" başlığıyla. Yoksa sıra yerinde kalır ama eskiye "yeni" denmez.
  Widget _latestShelf(int i) {
    final some = news[i].isNotEmpty;
    return Shelf(some ? tf('Yeni: {n}', {'n': libs[i]['Name']}) : '${libs[i]['Name']}', some ? news[i] : lat[i],
        more: () => openLibrary(context, '${libs[i]['Name']}', '&ParentId=${libs[i]['Id']}'));
  }

  /// Aynı kural, kütüphaneler bir arada (Vitrin ve Akış)
  Widget _latestRow({required double width, int limit = 18}) {
    final l = mixLatest(news, limit: limit);
    if (l.isNotEmpty) {
      return PosterRow('Yeni eklenenler', l, width: width, more: () => openNew(context, [for (final v in libs) '${v['Id']}']));
    }
    return PosterRow('Son eklenenler', mixLatest(lat, limit: limit),
        width: width, more: () => openLibrary(context, 'Son eklenenler', '', sort: 'DateCreated|Descending'));
  }

  /// Kütüphane kısayolları: cam kapsüller
  Widget _libPills([double? inset]) {
    if (libs.isEmpty) return const SizedBox.shrink();
    final pad = inset ?? hPad(context);
    return SizedBox(
      height: 56,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: EdgeInsets.fromLTRB(pad, 6, pad, 6),
        children: [
          for (final v in libs)
            _pill('${v['Name']}', _libIcon(v['CollectionType']), () => openLibrary(context, '${v['Name']}', '&ParentId=${v['Id']}')),
        ],
      ),
    );
  }

  Widget _studioRow() {
    if (studios.isEmpty) return const SizedBox.shrink();
    final pad = hPad(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: EdgeInsets.fromLTRB(pad + 4, 22, pad, 10),
        child: const T('Stüdyolar', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.4)),
      ),
      SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: EdgeInsets.symmetric(horizontal: pad),
          children: [
            for (final st in studios)
              _pill(st.name, null, () => openLibrary(context, st.name, '&StudioIds=${st.id}')),
          ],
        ),
      ),
    ]);
  }

  /// Cam: herkese açık varsayılan düzen
  List<Widget> _cam() => [
        _libPills(),
        Shelf('İzlemeye devam et', res, resume: true),
        TodayShelf(today),
        AnnounceShelf(ann),
        Top10Shelf(top),
        UpcomingShelf(soon),
        Shelf('Listem', fav, more: () => tabBus.value = 2),
        for (var i = 0; i < libs.length && i < lat.length; i++) _latestShelf(i),
        Shelf('Koleksiyonlar', cols),
        _studioRow(),
      ];

  List<Widget> _vitrin() {
    final wide = wideLayout(context);
    return [
      ContinueRow('Sıradaki', res, width: wide ? 300 : 248),
      TodayShelf(today),
      _latestRow(width: wide ? 150 : 122),
      TopWideRow(top),
      AnnounceRow(ann),
      PosterRow('Listem', fav, width: wide ? 150 : 122, more: () => tabBus.value = 2),
      const SizedBox(height: 22),
      _libPills(hPad(context) + 4),
    ];
  }

  List<Widget> _bugun() {
    final side = wideLayout(context) ? (MediaQuery.sizeOf(context).width - TodayFeed.width) / 2 : 0.0;
    return [
      TodayFeed(res: res, today: today, ann: ann, lat: news, top: top),
      const SizedBox(height: 16),
      _libPills(hPad(context) + 4 + (side > 0 ? side : 0)),
    ];
  }

  List<Widget> _akis() {
    final wide = wideLayout(context);
    final pw = wide ? 140.0 : 112.0;
    return [
      ContinueRow('', res, width: wide ? 380 : 316),
      TodayShelf(today),
      _latestRow(width: pw, limit: 24),
      LibraryTiles(libs, lat),
      AnnounceRow(ann),
      TopWideRow(top),
      PosterRow('Listem', fav, width: pw, more: () => tabBus.value = 2),
      UpcomingShelf(soon),
      Shelf('Koleksiyonlar', cols),
      _studioRow(),
    ];
  }

  void _theme() {
    if (!mounted) return;
    setState(() {});
    _winter();
  }

  @override
  Widget build(BuildContext context) {
    final pad = hPad(context);
    final theme = Supporter.I.homeNow;
    final content = loading
          ? (slow
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CupertinoActivityIndicator(radius: 14),
                      const SizedBox(height: 18),
                      const T('Sunucu yavaş yanıt veriyor', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      const T('Bekleyebilir, yeniden deneyebilir ya da indirdiklerini izleyebilirsin.',
                          textAlign: TextAlign.center, style: TextStyle(color: Color(0x99F5F5F7), height: 1.4)),
                      const SizedBox(height: 18),
                      PillButton('Yeniden dene', onTap: () {
                        api.resetConnections();
                        load();
                      }),
                      const SizedBox(height: 10),
                      Pressable(
                        onTap: () => tabBus.value = 3,
                        child: const Padding(
                          padding: EdgeInsets.all(10),
                          child: T('İndirilenlere git', style: TextStyle(fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ]),
                  ),
                )
              : const Loading())
          : err.isNotEmpty
              ? ErrorView(err, retry: load)
              : NotificationListener<ScrollNotification>(
                  onNotification: (n) {
                    if (n.depth == 0) scrollY.value = n.metrics.pixels;
                    return false;
                  },
                  child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
                  slivers: [
                    SliverToBoxAdapter(
                      child: switch (theme) {
                        'vitrin' => VitrinHero(feat),
                        'bugun' => const BigTitle('Bugün', maxWidth: TodayFeed.width),
                        'akis' => const BigTitle('Ana Sayfa'),
                        'yilbasi' => NewYearHero(_nightFilms, scrollY: scrollY),
                        _ => HeroCarousel(feat),
                      },
                    ),
                    CupertinoSliverRefreshControl(onRefresh: () => load(silent: true)),
                    for (final w in switch (theme) {
                      'vitrin' => _vitrin(),
                      'bugun' => _bugun(),
                      'akis' => _akis(),
                      'yilbasi' => _yilbasi(),
                      _ => _cam(),
                    })
                      SliverToBoxAdapter(child: w),
                    const SliverToBoxAdapter(child: SizedBox(height: 120)),
                  ],
                ),
                );
    final safeTop = MediaQuery.paddingOf(context).top;
    return CupertinoPageScaffold(
      child: Stack(children: [
        Positioned.fill(child: content),
        // Logo ve profil kayan içeriğin dışında: sayfa kayarken/esnerken de dokunuş kaçmaz.
        if (!wideLayout(context) && !loading && err.isEmpty)
          Positioned(
            left: pad + 4,
            right: pad - 3,
            top: safeTop + 7,
            child: Row(children: [
              ValueListenableBuilder<double>(
                valueListenable: scrollY,
                builder: (_, y, child) => Opacity(opacity: (1 - y / 140).clamp(0, 1).toDouble(), child: child),
                child: theme == 'bugun' || theme == 'akis' ? const SizedBox.shrink() : const IgnorePointer(child: Logo(size: 21)),
              ),
              const Spacer(),
              const BellButton(size: 38),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                label: tx('Profil'),
                child: Pressable(
                  haptic: true,
                  onTap: () => tabBus.value = 4,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: Glass(
                        radius: 19,
                        child: const Avatar(size: 38),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
      ]),
    );
  }
}
