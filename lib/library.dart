import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'discover.dart' show posterUrl;
import 'nav.dart';
import 'preview.dart';
import 'scan.dart';
import 'tv.dart';
import 'util.dart';
import 'widgets.dart';
import 'l10n.dart';

/// Kütüphane / koleksiyon / stüdyo / tür / kişi / Listem sayfası — filtre ve sıralamalı ızgara.
class LibraryScreen extends StatefulWidget {
  final String title;
  final String extra; // ör. &ParentId=..., &StudioIds=..., &IsFavorite=true
  final bool root; // sekme kökü (geri düğmesi yok)
  final String? sort; // açılıştaki sıralama
  final List<String>? news; // yalnızca bu kütüphanelere yeni eklenenler, en yeni önce (sıralama ve filtre yok)
  const LibraryScreen({super.key, required this.title, required this.extra, this.root = false, this.sort, this.news});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final api = Api.I;
  final sc = ScrollController();
  static const sorts = {
    'SortName|Ascending': 'Ad (A-Z)',
    'DateCreated|Descending': 'Yeni eklenen',
    'PremiereDate|Descending': 'Yıl (yeni)',
    'CommunityRating|Descending': 'Puan',
  };
  String sort = 'SortName|Ascending', type = '', quality = '';
  bool unplayed = false, loading = false, first = true;
  Set<String> genres = {};
  String decade = '';
  List<J> allGenres = [];
  int get activeFilters => (type.isEmpty ? 0 : 1) + (quality.isEmpty ? 0 : 1) + (unplayed ? 1 : 0) + genres.length + (decade.isEmpty ? 0 : 1);

  static const decades = {'2020': "2020'ler", '2010': "2010'lar", '2000': "2000'ler", '1990': "90'lar", 'old': 'Daha eski'};

  String get _years {
    if (decade.isEmpty) return '';
    final ys = decade == 'old' ? [for (var y = 1900; y < 1990; y++) y] : [for (var y = int.parse(decade); y < int.parse(decade) + 10; y++) y];
    return '&Years=${ys.join(',')}';
  }
  List<J> list = [];
  int total = 0, tok = 0;
  String err = '';

  @override
  void initState() {
    super.initState();
    if (widget.extra.contains('IsFavorite')) sort = 'DateCreated|Descending';
    if (widget.sort != null) sort = widget.sort!;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load(true);
    });
    sc.addListener(() {
      if (sc.position.pixels > sc.position.maxScrollExtent - 600) load(false);
    });
    refreshBus.addListener(_refresh);
  }

  /// Film izleyip dönünce: aşağıya inilmişse yer kaybolmasın, liste aynı uzunlukta yenilensin
  void _refresh() => load(true, keep: true);

  @override
  void dispose() {
    refreshBus.removeListener(_refresh);
    sc.dispose();
    super.dispose();
  }

  Future<void> load(bool reset, {bool keep = false}) async {
    if (!reset && (loading || list.length >= total)) return;
    if (keep && list.length > 300) return; // çok uzun liste her dönüşte baştan indirilmesin
    final my = ++tok, limit = keep && list.length > 60 ? list.length : 60;
    setState(() {
      loading = true;
      if (reset) err = '';
    });
    if (widget.news != null) return _loadNew(my);
    final s = sort.split('|');
    final start = reset ? 0 : list.length;
    final p = '/Users/${api.uid}/Items?Recursive=true&IncludeItemTypes=${type.isEmpty ? 'Movie,Series' : type}'
        '${widget.extra}&SortBy=${s[0]}&SortOrder=${s[1]}${unplayed ? '&Filters=IsUnplayed' : ''}'
        '${genres.isEmpty ? '' : '&GenreIds=${genres.join('|')}'}$_years'
        '${quality == '4k' ? '&Is4K=true' : quality == 'hd' ? '&IsHD=true' : ''}'
        '&StartIndex=$start&Limit=$limit&Fields=$kFields,MediaSources&EnableTotalRecordCount=true';
    try {
      final r = await api.get(p);
      if (my != tok || !mounted) return;
      final items = ((r?['Items'] as List?) ?? const []).map((e) => J.from(e as Map)).toList();
      setState(() {
        list = reset ? items : [...list, ...items];
        total = (r?['TotalRecordCount'] as num?)?.toInt() ?? list.length;
        loading = false;
        first = false;
      });
    } catch (e) {
      if (my != tok || !mounted) return;
      setState(() {
        loading = false;
        first = false;
        // dolu listenin üstüne hata ekranı gelmesin; yarım kalan sayfa kaydırınca yeniden istenir
        if (list.isEmpty) err = tf('Yüklenemedi.\n{e}', {'e': e});
      });
    }
  }

  Future<void> _loadNew(int my) async {
    try {
      final r = await Future.wait([
        for (final id in widget.news!)
          api
              .items('/Users/${api.uid}/Items/Latest?ParentId=$id&Limit=100&Fields=$kFields,DateCreated,DateLastMediaAdded,MediaSources')
              .then(onlyNew),
      ]);
      if (my != tok || !mounted) return;
      setState(() {
        list = r.expand((l) => l).toList()..sort((a, b) => addedAt(b)!.compareTo(addedAt(a)!));
        total = list.length;
        loading = false;
        first = false;
      });
    } catch (e) {
      if (my != tok || !mounted) return;
      setState(() {
        loading = false;
        first = false;
        if (list.isEmpty) err = tf('Yüklenemedi.\n{e}', {'e': e});
      });
    }
  }

  Future<void> _sortSheet() async {
    HapticFeedback.selectionClick();
    final v = await showCupertinoModalPopup<String>(
      context: context,
      builder: (c) => PickSheet(
        title: const T('Sırala'),
        actions: [
          for (final e in sorts.entries)
            CupertinoActionSheetAction(
              isDefaultAction: e.key == sort,
              onPressed: () => Navigator.pop(c, e.key),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                T(e.value, style: TextStyle(fontWeight: e.key == sort ? FontWeight.w600 : FontWeight.w400)),
                if (e.key == sort) ...[const SizedBox(width: 8), const Icon(CupertinoIcons.checkmark, size: 18)],
              ]),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(isDefaultAction: true, onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
      ),
    );
    if (v != null && v != sort) {
      sort = v;
      load(true);
    }
  }

  Future<void> _scan() async {
    final id = RegExp(r'ParentId=([0-9a-f]+)').firstMatch(widget.extra)!.group(1)!;
    final ok = await Scanner.I.scanOne(id);
    if (!mounted) return;
    iosToast(context, ok ? 'Tarama başladı. Yeni dosyalar birkaç dakika içinde görünür.' : 'Tarama başlatılamadı.');
    if (ok) {
      Future.delayed(const Duration(seconds: 25), () {
        if (mounted) _refresh();
      });
    }
  }

  /// Başlığa dokununca: diğer kütüphanelere geç
  Future<void> _switchLibrary() async {
    HapticFeedback.selectionClick();
    List<J> views = [];
    try {
      views = (await api.items('/Users/${api.uid}/Views'))
          .where((v) => ['movies', 'tvshows'].contains(v['CollectionType']))
          .toList();
    } catch (_) {}
    if (!mounted) return;
    final pick = await showCupertinoModalPopup<(String, String)>(
      context: context,
      builder: (c) => PickSheet(
        actions: [
          for (final v in views)
            CupertinoActionSheetAction(
              isDefaultAction: widget.extra.contains('${v['Id']}'),
              onPressed: () => Navigator.pop(c, ('${v['Name']}', '&ParentId=${v['Id']}')),
              child: T('${v['Name']}', style: TextStyle(fontWeight: widget.extra.contains('${v['Id']}') ? FontWeight.w700 : FontWeight.w400)),
            ),
          CupertinoActionSheetAction(
            isDefaultAction: widget.extra.contains('IsFavorite'),
            onPressed: () => Navigator.pop(c, ('Listem', '&IsFavorite=true')),
            child: T('Listem', style: TextStyle(fontWeight: widget.extra.contains('IsFavorite') ? FontWeight.w700 : FontWeight.w400)),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(isDefaultAction: true, onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
      ),
    );
    if (pick == null || !mounted || pick.$2 == widget.extra) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (_, __, ___) => LibraryScreen(title: pick.$1, extra: pick.$2, root: widget.root),
      transitionsBuilder: (_, a, __, ch) => FadeTransition(opacity: a, child: ch),
    ));
  }

  Future<void> _filters() async {
    HapticFeedback.selectionClick();
    if (allGenres.isEmpty) {
      try {
        final pid = RegExp(r'ParentId=([0-9a-f]+)').firstMatch(widget.extra)?.group(1);
        allGenres = await api.items('/Genres?UserId=${api.uid}&SortBy=SortName${pid != null ? '&ParentId=$pid' : ''}'
            '&IncludeItemTypes=${type.isEmpty ? 'Movie,Series' : type}');
      } catch (_) {}
    }
    if (!mounted) return;
    await showCupertinoModalPopup(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        void upd(VoidCallback f) {
          HapticFeedback.selectionClick();
          set(f);
          setState(() {});
        }

        Widget chip(String label, bool on, VoidCallback tap) => Pressable(
              onTap: () => upd(tap),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: on ? const Color(0xFFF5F5F7) : const Color(0x1FFFFFFF),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: T(label,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: on ? const Color(0xFF0B0B0D) : const Color(0xFFF5F5F7))),
              ),
            );
        Widget head(String t) => Padding(
              padding: const EdgeInsets.fromLTRB(0, 18, 0, 10),
              child: T(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0x8CF5F5F7), letterSpacing: .3)),
            );
        final h = MediaQuery.sizeOf(c).height;
        return DefaultTextStyle.merge(
          style: const TextStyle(decoration: TextDecoration.none),
          child: Container(
            constraints: BoxConstraints(maxHeight: h * .78, maxWidth: kTv ? 640 : double.infinity),
            decoration: const BoxDecoration(
              color: Color(0xFF1C1C1F),
              borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
            ),
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const SizedBox(height: 8),
                Container(width: 36, height: 5, decoration: BoxDecoration(color: const Color(0x4DFFFFFF), borderRadius: BorderRadius.circular(3))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 10, 0),
                  child: Row(children: [
                    const T('Filtreler', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFFF5F5F7))),
                    const Spacer(),
                    if (activeFilters > 0)
                      _textButton(
                        () => upd(() {
                          type = '';
                          quality = '';
                          unplayed = false;
                          genres.clear();
                          decade = '';
                        }),
                        T('Temizle', style: TextStyle(color: kAccent, fontSize: 15)),
                      ),
                    // TV: kumandanın geri tuşu kapatır
                    if (!kTv) CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      onPressed: () => Navigator.pop(c),
                      child: const T('Bitti', style: TextStyle(color: Color(0xFFF5F5F7), fontWeight: FontWeight.w600, fontSize: 15)),
                    ),
                  ]),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      head('İÇERİK'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        chip('Hepsi', type.isEmpty, () => type = ''),
                        chip('Film', type == 'Movie', () => type = 'Movie'),
                        chip('Dizi', type == 'Series', () => type = 'Series'),
                      ]),
                      head('KALİTE'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        chip('Hepsi', quality.isEmpty, () => quality = ''),
                        chip('4K', quality == '4k', () => quality = '4k'),
                        chip('HD', quality == 'hd', () => quality = 'hd'),
                      ]),
                      head('DURUM'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        chip('Hepsi', !unplayed, () => unplayed = false),
                        chip('İzlemediklerim', unplayed, () => unplayed = true),
                      ]),
                      head('YIL'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        chip('Hepsi', decade.isEmpty, () => decade = ''),
                        for (final e in decades.entries) chip(e.value, decade == e.key, () => decade = decade == e.key ? '' : e.key),
                      ]),
                      if (allGenres.isNotEmpty) ...[
                        head('TÜR'),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final g in allGenres)
                            chip('${g['Name']}', genres.contains('${g['Id']}'), () {
                              final id = '${g['Id']}';
                              genres.contains(id) ? genres.remove(id) : genres.add(id);
                            }),
                        ]),
                      ],
                    ]),
                  ),
                ),
              ]),
            ),
          ),
        );
      }),
    );
    load(true);
  }

  Widget _textButton(VoidCallback tap, Widget label) => kTv
      ? Pressable(onTap: tap, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6), child: label))
      : CupertinoButton(padding: const EdgeInsets.symmetric(horizontal: 10), onPressed: tap, child: label);

  Widget _titleTap(Widget row) => kTv
      ? Align(alignment: Alignment.centerLeft, child: TvFocus(onTap: _switchLibrary, radius: 12, child: row))
      : GestureDetector(onTap: _switchLibrary, behavior: HitTestBehavior.opaque, child: row);

  Widget _pill({required Widget child, required VoidCallback onTap, String? label}) => Semantics(
        button: true,
        label: label == null ? null : tx(label),
        child: Pressable(
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(18)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [child]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final pad = hPad(context);
    final cols = w > kSplit ? 6 : (w > kWide ? 5 : 3);
    final canScan = Api.I.admin && RegExp(r'ParentId=([0-9a-f]+)').hasMatch(widget.extra);
    const ink = Color(0xFFF5F5F7);
    final top = MediaQuery.paddingOf(context).top;
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: CustomScrollView(
        controller: sc,
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        slivers: [
          CupertinoSliverRefreshControl(onRefresh: () => load(true)),
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, top + (widget.root ? 12 : 4), pad, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (!widget.root)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: GlassIcon(CupertinoIcons.chevron_back, size: 38, tooltip: 'Geri', onTap: () => Navigator.maybePop(context)),
                  ),
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: '${tx(widget.title)}, ${tx('kütüphane değiştir')}',
                      child: _titleTap(
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                            child: T(widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800, letterSpacing: -.8, color: ink)),
                          ),
                          const SizedBox(width: 4),
                          const Icon(CupertinoIcons.chevron_down, size: 28, color: Color(0x99F5F5F7)),
                        ]),
                      ),
                    ),
                  ),
                  if (canScan) ...[
                    GlassIcon(CupertinoIcons.doc_text_search, size: 36, tooltip: 'Bu kütüphaneyi tara', onTap: _scan),
                    const SizedBox(width: 8),
                  ],
                  if (widget.news == null) _pill(
                    label: 'Filtreler',
                    onTap: _filters,
                    child: Row(children: [
                      const Icon(CupertinoIcons.line_horizontal_3_decrease, size: 18, color: ink),
                      const SizedBox(width: 6),
                      T(activeFilters > 0 ? '${tx('Filtreler')} · $activeFilters' : 'Filtreler',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink)),
                    ]),
                  ),
                ]),
                const SizedBox(height: 2),
                T(first ? ' ' : (total > 0 ? tf('{n} içerik', {'n': total}) : 'Sonuç yok'), style: const TextStyle(color: Color(0x8CF5F5F7), fontSize: 14)),
                const SizedBox(height: 12),
                if (widget.news == null) _pill(
                  label: '${tx('Sırala')}: ${tx(sorts[sort]!)}',
                  onTap: _sortSheet,
                  child: Row(children: [
                    T(sorts[sort]!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink)),
                    const SizedBox(width: 4),
                    const Icon(CupertinoIcons.chevron_down, size: 20, color: ink),
                  ]),
                ),
                const SizedBox(height: 14),
              ]),
            ),
          ),
          if (err.isNotEmpty) SliverFillRemaining(hasScrollBody: false, child: ErrorView(err, retry: () => load(true))),
          if (first) const SliverFillRemaining(hasScrollBody: false, child: Loading()),
          SliverPadding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            sliver: SliverGrid(
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 10, childAspectRatio: 2 / 3),
              delegate: SliverChildBuilderDelegate((c, i) => LibPoster(list[i], first: i == 0), childCount: list.length),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(height: widget.root ? 130 : 60, child: loading && !first ? const Center(child: CupertinoActivityIndicator()) : null),
          ),
        ],
      ),
    );
  }
}

/// Kütüphane afişi: köşede kalite rozeti (4K/HD/SD), izlendiyse yeşil tik, yarım kaldıysa ilerleme çubuğu.
class LibPoster extends StatelessWidget {
  final J x;
  final bool first; // TV: sayfa açılınca odak ilk afişte
  const LibPoster(this.x, {super.key, this.first = false});

  static String? quality(J x) {
    if (x['Type'] != 'Movie' && x['Type'] != 'Episode') return null;
    var w = (x['Width'] as num?)?.toInt() ?? 0;
    if (w == 0) {
      for (final s in ((x['MediaSources'] as List?)?.firstOrNull?['MediaStreams'] as List?) ?? const []) {
        if (s['Type'] == 'Video') {
          w = (s['Width'] as num?)?.toInt() ?? 0;
          break;
        }
      }
    }
    if (w == 0) return null;
    return w >= 3200 ? '4K' : (w >= 1200 ? 'HD' : 'SD');
  }

  @override
  Widget build(BuildContext context) {
    final img = posterUrl(x);
    final ud = x['UserData'] as Map?;
    final seen = ud?['Played'] == true;
    final pct = ((ud?['PlayedPercentage'] as num?) ?? 0).toDouble();
    final q = quality(x);
    return Semantics(
      button: true,
      label: '${x['Name'] ?? ''}${q != null ? ', $q' : ''}${seen ? ', ${tx('İzlendi')}' : ''}',
      child: Pressable(
        first: first,
        onTap: () => openItem(context, x),
        onLongPress: canPreview(x) ? () => showPreview(context, x) : null,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: kCard, borderRadius: BorderRadius.circular(12)),
          child: Stack(fit: StackFit.expand, children: [
            if (img != null)
              netImg(img)
            else
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: T('${x['Name'] ?? ''}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
            if (q != null)
              Positioned(
                left: 6,
                top: 6,
                child: Glass(
                  radius: 7,
                  blur: 10,
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: T(q, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFF5F5F7), letterSpacing: .2)),
                ),
              ),
            if (seen)
              Positioned(
                right: 6,
                top: 6,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(color: Color(0xE630D158), shape: BoxShape.circle),
                  child: const Icon(CupertinoIcons.checkmark, size: 15, color: Color(0xFFFFFFFF)),
                ),
              ),
            if (!seen && pct > 1)
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: Stack(children: [
                    Container(height: 3, color: const Color(0x59FFFFFF)),
                    FractionallySizedBox(widthFactor: (pct / 100).clamp(0, 1), child: Container(height: 3, color: const Color(0xFFF5F5F7))),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}
