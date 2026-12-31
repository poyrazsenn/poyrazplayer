import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'discover.dart';
import 'downloads.dart';
import 'downloads_screen.dart';
import 'explore.dart';
import 'nav.dart';
import 'person.dart';
import 'theme_music.dart';
import 'trailer.dart';
import 'tv.dart';
import 'util.dart';
import 'widgets.dart';
import 'remote.dart';
import 'together.dart';
import 'youtube.dart';
import 'l10n.dart';

class DetailScreen extends StatefulWidget {
  final String id;
  final num? season; // açılışta seçili olacak sezon
  const DetailScreen({super.key, required this.id, this.season});
  @override
  State<DetailScreen> createState() => _DetailScreenState();
}

class _DetailScreenState extends State<DetailScreen> {
  final api = Api.I;
  J? it;
  J? pit; // oynatılacak öğe (dizide devam edilecek bölüm)
  List<J> eps = [], similar = [], extras = [], simMissing = [];
  String? trailerId;
  bool simBusy = true;
  ({J box, List<J> items})? order;
  J? nextEp;
  int? topNo; // bugünkü Top 10'daki sırası
  num? season;
  String tab = '';
  String err = '';
  bool moreText = false;
  bool hasTheme = false, themeTried = false;
  /// fragmanın kendi ses düğmesi görünüyor mu (görünüyorsa tema düğmesi gizlenir)
  final trailerBtn = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    load();
    refreshBus.addListener(_soft);
    resumeBus.addListener(_soft);
    Downloads.I.addListener(_dl);
  }

  void _dl() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    refreshBus.removeListener(_soft);
    resumeBus.removeListener(_soft);
    Downloads.I.removeListener(_dl);
    ThemeMusic.I.stop(ifOwner: widget.id);
    super.dispose();
  }

  void _soft() => load();

  Future<List<J>> safe(Future<List<J>> f) async {
    try {
      return await f;
    } catch (_) {
      return <J>[];
    }
  }

  Future<void> load() async {
    final u = api.uid, id = widget.id;
    try {
      final x = await api.item(id);
      final r = await Future.wait<List<J>>([
        x['Type'] == 'Series'
            ? safe(api.items('/Shows/$id/Episodes?UserId=$u&IsMissing=false&Fields=Overview'))
            : Future.value(<J>[]),
        safe(api.items('/Items/$id/Similar?UserId=$u&Limit=40&Fields=$kFields')),
        localTrailers(id),
        specialFeatures(id),
      ]);
      final e = r[0];
      final J p = nextToPlay(e) ?? x;
      if (!mounted) return;
      setState(() {
        it = x;
        eps = e;
        pit = p;
        extras = [...r[2], ...r[3]];
        trailerId = pickTrailer(r[2]);
        season ??= widget.season ?? (p['ParentIndexNumber'] as num?) ?? (e.isNotEmpty ? e.first['ParentIndexNumber'] as num? : null);
        if (tab.isEmpty) tab = e.isNotEmpty ? 'eps' : 'sim';
        err = '';
      });
      Discover.I.similar(x, r[1]).then((v) {
        if (!mounted) return;
        setState(() {
          similar = v.have;
          simMissing = v.missing;
          simBusy = false;
        });
      }).catchError((_) {
        if (mounted) setState(() => simBusy = false);
      });
      Discover.I.rank(x).then((n) {
        if (mounted && n != topNo) setState(() => topNo = n);
      }).catchError((_) {});
      if (x['Type'] == 'Series' && nextEp == null) {
        Discover.I.nextEpisode(x).then((n) {
          if (mounted && n != null) setState(() => nextEp = n);
        }).catchError((_) {});
      }
      if ((x['Type'] == 'Movie' || x['Type'] == 'Series') && order == null) {
        Discover.I.seriesOrder(id).then((o) {
          if (mounted && o != null) setState(() => order = o);
        }).catchError((_) {});
      }
      if (!themeTried) {
        themeTried = true;
        ThemeMusic.I.start(widget.id).then((has) {
          if (mounted) setState(() => hasTheme = has);
        });
      }
    } catch (e) {
      // sessiz yenileme başarısız olduysa açık sayfa hata ekranına dönmesin
      if (mounted && it == null) setState(() => err = tf('Yüklenemedi.\n{e}', {'e': e}));
    }
  }

  Future<void> flag(String kind, bool on) async {
    final x = it!;
    final path = kind == 'fav' ? '/Users/${api.uid}/FavoriteItems/${x['Id']}' : '/Users/${api.uid}/PlayedItems/${x['Id']}';
    final key = kind == 'fav' ? 'IsFavorite' : 'Played';
    setState(() => (x['UserData'] ??= <String, dynamic>{})[key] = on);
    try {
      on ? await api.post(path) : await api.delete(path);
      if (kind == 'seen') load();
      refreshBus.value++;
    } catch (_) {
      if (mounted) setState(() => x['UserData'][key] = !on);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget bare(Widget body) => CupertinoPageScaffold(
          backgroundColor: kBg,
          child: Stack(children: [
            Positioned.fill(child: body),
            Positioned(
              left: 14,
              top: MediaQuery.paddingOf(context).top + 8,
              child: GlassIcon(CupertinoIcons.chevron_back, tooltip: 'Geri', onTap: () => Navigator.of(context).maybePop()),
            ),
          ]),
        );
    if (err.isNotEmpty) return bare(ErrorView(err, retry: load));
    final x = it;
    if (x == null) return bare(const Loading());
    final w = MediaQuery.sizeOf(context).width;
    final pad = hPad(context);
    final p = pit ?? x;
    final ud = (p['UserData'] as Map?) ?? const {};
    final resTicks = (ud['PlaybackPositionTicks'] as num?) ?? 0;
    final res = resTicks > 0 && ud['Played'] != true;
    final isSeries = x['Type'] == 'Series';
    final lg = logoUrl(x, w: 800);
    final tr = ((x['RemoteTrailers'] as List?) ?? const []).isNotEmpty ? '${x['RemoteTrailers'][0]['Url']}' : null;

    // kalite etiketleri
    final sts = ((x['MediaSources'] as List?)?.isNotEmpty == true)
        ? ((x['MediaSources'][0]['MediaStreams'] as List?) ?? const [])
        : const [];
    final vs = sts.cast<Map>().where((s) => s['Type'] == 'Video').toList();
    final width = vs.isNotEmpty ? ((vs.first['Width'] as num?) ?? 0) : 0;
    var ch = 0;
    for (final s in sts.cast<Map>()) {
      if (s['Type'] == 'Audio' && ((s['Channels'] as num?) ?? 0) > ch) ch = (s['Channels'] as num).toInt();
    }
    final chips = [
      if (width >= 3500) '4K UHD' else if (width >= 1200) 'HD',
      if (vs.isNotEmpty && vs.first['VideoRange'] == 'HDR') 'HDR',
      if (sts.cast<Map>().any((s) => s['Type'] == 'Subtitle')) 'CC',
      if (ch >= 8) '7.1' else if (ch >= 6) '5.1',
    ];
    final seasons = eps.map((e) => e['ParentIndexNumber'] as num?).toSet().toList();
    final tabs = [
      if (eps.isNotEmpty) ['eps', 'Bölümler'],
      if (order != null) ['col', 'Koleksiyon'],
      ['sim', 'Benzerleri'],
      if (extras.isNotEmpty) ['ext', 'Ekstralar'],
      ['det', 'Detaylar'],
    ];
    if (!tabs.any((t) => t[0] == tab)) tab = tabs.first[0];
    final fav = x['UserData']?['IsFavorite'] == true;
    final seen = x['UserData']?['Played'] == true;
    final top = MediaQuery.paddingOf(context).top;
    final epOf = isSeries && p['IndexNumber'] != null ? epMark(p) : '';
    final runT = ((p['RunTimeTicks'] as num?) ?? 0);
    final people = ((x['People'] as List?) ?? const []).cast<Map>();
    final actors = people.where((q) => q['Type'] == 'Actor').take(3).map((q) => '${q['Name']}').toList();
    final directors = people.where((q) => q['Type'] == 'Director').take(2).map((q) => '${q['Name']}').toList();
    final overview = isSeries && '${p['Overview'] ?? ''}'.isNotEmpty && p != x ? '${p['Overview']}' : '${x['Overview'] ?? ''}';
    final canDl = !kTv && (isSeries ? p != x && p['Type'] == 'Episode' : (x['MediaSources'] as List?)?.isNotEmpty == true);
    final age = ageLabel(x['OfficialRating']);

    Widget badge(String t, {bool fill = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          decoration: BoxDecoration(
            color: fill ? Color(0xFFFFFFFF).withAlpha(46) : null,
            border: fill ? null : Border.all(color: const Color(0x80F5F5F7), width: 1),
            borderRadius: BorderRadius.circular(4),
          ),
          child: T(t, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xE6F5F5F7))),
        );

    Widget dlPill() {
      final b = dlButton('${p['Id']}');
      final d = Downloads.I.of('${p['Id']}');
      final done = d?.state == DlState.done;
      final what = epOf.isNotEmpty ? ' $epOf' : '';
      final text = b.frac != null
          ? '${tx('İndiriliyor')}$what${b.frac! > 0 ? ' · ${pct(b.frac!)}' : ''}'
          : done
              ? '${tx('İndirildi')}$what'
              : '${tx('İndir')}$what';
      return Semantics(
        button: true,
        label: text,
        child: Pressable(
          onTap: () {
            HapticFeedback.selectionClick();
            d == null ? askDownload(context, [p]) : dlActions(context, d);
          },
          child: Container(
            height: 48,
            decoration: BoxDecoration(color: Color(0xFFFFFFFF).withAlpha(36), borderRadius: BorderRadius.circular(24)),
            child: Stack(children: [
              if (b.frac != null && b.frac! > 0)
                FractionallySizedBox(
                  widthFactor: b.frac!,
                  child: Container(decoration: BoxDecoration(color: Color(0xFFFFFFFF).withAlpha(40), borderRadius: BorderRadius.circular(24))),
                ),
              Center(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(done ? CupertinoIcons.checkmark : CupertinoIcons.arrow_down_to_line, size: 22, color: const Color(0xFFF5F5F7)),
                  const SizedBox(width: 8),
                  T(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                ]),
              ),
            ]),
          ),
        ),
      );
    }

    final metaW = Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (x['ProductionYear'] != null) T('${x['ProductionYear']}', style: const TextStyle(fontSize: 14, color: Color(0xD9F5F5F7))),
        if (age != null) badge(age, fill: true),
        if (isSeries)
          (() {
            final n = eps.map((e) => e['ParentIndexNumber']).where((v) => v != 0 && v != null).toSet().length;
            return n > 0 ? T(tf('{n} Sezon', {'n': n}), style: const TextStyle(fontSize: 14, color: Color(0xD9F5F5F7))) : const SizedBox.shrink();
          })()
        else if (rt(x['RunTimeTicks']).isNotEmpty)
          T(rt(x['RunTimeTicks']), style: const TextStyle(fontSize: 14, color: Color(0xD9F5F5F7))),
        for (final c in chips) badge(c),
        if (x['CommunityRating'] != null)
          T('★ ${(x['CommunityRating'] as num).toStringAsFixed(1)}', style: const TextStyle(fontSize: 13, color: Color(0xD9F5F5F7))),
      ]);
    final playW = PillButton(res ? 'Devam et' : 'Oynat', icon: CupertinoIcons.play_fill, height: 48, expand: true, onTap: () => openPlayer(context, p));
    final epW = <Widget>[
      if (epOf.isNotEmpty) ...[
        const SizedBox(height: 16),
        T(tf('{a} {b}. Bölüm: {c}', {'a': epOf, 'b': p['IndexNumber'], 'c': p['Name'] ?? ''}),
            maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
      ],
      if (res && runT > 0) ...[
        SizedBox(height: epOf.isNotEmpty ? 8 : 14),
        Row(children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearBar(
                value: (resTicks / runT).clamp(0, 1).toDouble(),
                minHeight: 4,
                backgroundColor: Color(0xFFFFFFFF).withAlpha(51),
                color: kBlue,
              ),
            ),
          ),
          const SizedBox(width: 12),
          T(tf('{t} kaldı', {'t': rt(runT - resTicks)}), style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
        ]),
      ],
    ];
    final textW = <Widget>[
      if (overview.isNotEmpty) ...[
        if (kTv) const SizedBox(height: 12),
        TvFocus(
          // kısa açıklamada açılacak bir şey yok: kumanda orada oyalanmasın
          onTap: overview.length > 260 ? () => setState(() => moreText = !moreText) : null,
          radius: 8,
          child: GestureDetector(
            onTap: () => setState(() => moreText = !moreText),
            child: Padding(
              padding: const EdgeInsets.only(top: kTv ? 2 : 14),
              child: T(overview,
                  maxLines: moreText ? null : 4,
                  overflow: moreText ? null : TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 15, height: 1.45)),
            ),
          ),
        ),
      ],
    ];
    final peopleW = <Widget>[
      if (actors.isNotEmpty)
        GestureDetector(
          onTap: () => setState(() => tab = 'det'),
          child: Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text.rich(
              TextSpan(children: [
                TextSpan(text: tf('Oyuncular: {a}', {'a': actors.join(', ')})),
                TextSpan(text: ' … ${tx('daha fazla')}', style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xCCF5F5F7))),
              ]),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: Color(0x8CF5F5F7)),
            ),
          ),
        ),
      if (directors.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: T(tf('Yönetmen: {a}', {'a': directors.join(', ')}),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0x8CF5F5F7))),
        ),
    ];
    final actionsW = ActionStrip([
        _act(fav ? CupertinoIcons.checkmark : CupertinoIcons.add, 'Listem', () => flag('fav', !fav)),
        _act(seen ? CupertinoIcons.eye_fill : CupertinoIcons.eye, seen ? 'İzlendi' : 'İzlenmedi', () => flag('seen', !seen)),
        if (trailerId != null || tr != null)
          _act(CupertinoIcons.film, 'Fragman', () => trailerId != null
              ? openPlayer(context, {'Id': trailerId, 'Name': '${x['Name'] ?? ''}'})
              : openTrailer(context, tr!, title: '${x['Name'] ?? ''}')),
        if (res) _act(CupertinoIcons.arrow_counterclockwise, 'Baştan', () => openPlayer(context, p, restart: true)),
        if (!kTv) _act(CupertinoIcons.tv, 'Cihazda oynat', () => playOnDevice(context, p)),
        _act(CupertinoIcons.person_2, 'Birlikte izle', () => watchTogether(context, p)),
        if (!kTv && isSeries && season != null)
          _act(CupertinoIcons.arrow_down_circle, season == 0 ? 'Özeller' : tf('Sezon {n}', {'n': season}), () {
            final todo = eps.where((e) => e['ParentIndexNumber'] == season && Downloads.I.of('${e['Id']}') == null).toList();
            if (todo.isEmpty) {
              iosToast(context, 'Bu sezonun bölümleri zaten indirildi ya da sırada.');
              return;
            }
            askDownload(context, todo, title: tf('{n} bölümü indir', {'n': todo.length}));
          }),
      ]);
    final topW = <Widget>[
      if (topNo != null) ...[const SizedBox(height: 13), TopRank(topNo!, series: isSeries)],
    ];
    final info = <Widget>[
      metaW,
      ...topW,
      const SizedBox(height: 16),
      playW,
      if (canDl) ...[const SizedBox(height: 10), dlPill()],
      ...epW,
      ...textW,
      ...peopleW,
      if (nextEp != null) NextEpisodeRow(nextEp!),
      const SizedBox(height: 18),
      actionsW,
      const SizedBox(height: 10),
    ];

    // Sekmeler: altı çizili yazılar, seçilinin üstünde ince çizgi
    final tabBar = SizedBox(
      height: 50,
      child: ListView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        children: [
          for (final t in tabs)
            Semantics(
              button: true,
              selected: tab == t[0],
              label: tx(t[1]),
              child: TvFocus(
                prefer: tab == t[0],
                onTap: () => setState(() => tab = t[0]),
                // TV: sekmenin üstüne gelince içeriği hemen görünsün
                onFocus: (on) {
                  if (on && tab != t[0]) setState(() => tab = t[0]);
                },
                inside: true,
                child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  HapticFeedback.selectionClick();
                  setState(() => tab = t[0]);
                },
                child: Padding(
                  padding: kTv ? const EdgeInsets.symmetric(horizontal: 14) : const EdgeInsets.only(right: 24),
                  child: IntrinsicWidth(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 3,
                        decoration: BoxDecoration(
                          color: tab == t[0] ? kBlue : Color(0x00000000),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 12),
                      T(t[1],
                          style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: tab == t[0] ? const Color(0xFFF5F5F7) : const Color(0x73F5F5F7))),
                    ]),
                  ),
                ),
              )),
            ),
        ],
      ),
    );

    Widget titleW({double size = 30}) => lg != null
        ? Align(
            alignment: Alignment.centerLeft,
            child: SizedBox(
              height: size * 2,
              width: w > kWide ? 360 : w * .7,
              child: CachedNetworkImage(
                  imageUrl: lg,
                  fit: BoxFit.contain,
                  alignment: Alignment.centerLeft,
                  errorWidget: (_, __, ___) => Text('${x['Name'] ?? ''}',
                      style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -.8))),
            ),
          )
        : Text('${x['Name'] ?? ''}', style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -.8, height: 1.1));

    Widget themeBtn() => ValueListenableBuilder<bool>(
          valueListenable: trailerBtn,
          builder: (_, up, __) => up
              ? const SizedBox.shrink()
              : MuteButton(on: api.themeOn, onTap: () {
                  setState(() => api.themeOn = !api.themeOn);
                  api.themeOn ? ThemeMusic.I.start(widget.id) : ThemeMusic.I.stop(ifOwner: widget.id);
                }),
        );

    // iPad: tam ekran. Üstte boydan boya görsel, altında iki sütun bilgi, sonra sekmeler bütün genişlikte.
    if (wideLayout(context)) {
      final heroH = heroHeight(context, .60, kTv ? .60 : .54);
      const side = 48.0;
      return CupertinoPageScaffold(
        backgroundColor: kBg,
        child: Stack(children: [
          CustomScrollView(physics: const BouncingScrollPhysics(), slivers: [
            SliverToBoxAdapter(
              child: SizedBox(
                height: heroH,
                child: Stack(fit: StackFit.expand, children: [
                  TrailerBackdrop(
                    buttonShown: trailerBtn,
                    itemId: widget.id,
                    trailerId: trailerId,
                    height: heroH,
                    buttonPad: const EdgeInsets.fromLTRB(0, 0, side, 64),
                    image: netImg(backdrop(x, w: 1920), align: const Alignment(.2, -.5)),
                  ),
                  const IgnorePointer(child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0x800B0B0D), Color(0x000B0B0D), Color(0x000B0B0D), kBg],
                        stops: [0, .25, .55, 1],
                      ),
                    ),
                  )),
                  const IgnorePointer(child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [Color(0x990B0B0D), Color(0x000B0B0D)],
                        stops: [0, .6],
                      ),
                    ),
                  )),
                  Positioned(left: side, right: side, bottom: 22, child: titleW(size: 44)),
                ]),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(side, 6, side, 0),
              sliver: SliverList.list(children: [
                if (!isSplit(context)) ...[
                  metaW,
                  ...topW,
                  const SizedBox(height: 18),
                  Row(children: [
                    Expanded(child: playW),
                    if (canDl) ...[const SizedBox(width: 12), Expanded(child: dlPill())],
                  ]),
                  ...epW,
                  ...textW,
                  ...peopleW,
                  if (nextEp != null) NextEpisodeRow(nextEp!),
                  const SizedBox(height: 26),
                  actionsW,
                ] else Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    flex: 3,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      metaW,
                      ...topW,
                      const SizedBox(height: 18),
                      Row(children: [
                        Expanded(child: playW),
                        if (canDl) ...[const SizedBox(width: 12), Expanded(child: dlPill())],
                      ]),
                      ...epW,
                      ...textW,
                    ]),
                  ),
                  const SizedBox(width: 48),
                  Expanded(
                    flex: 2,
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      ...peopleW,
                      if (nextEp != null) NextEpisodeRow(nextEp!),
                      const SizedBox(height: 22),
                      actionsW,
                    ]),
                  ),
                ]),
                const SizedBox(height: 28),
                tabBar,
                const SizedBox(height: 10),
              ]),
            ),
            ..._tabBody(context, x, seasons, side, area: w),
            const SliverToBoxAdapter(child: SizedBox(height: 60)),
          ]),
          Positioned(
            top: top + 8,
            left: 28,
            child: GlassIcon(CupertinoIcons.chevron_back, size: 44, tooltip: 'Geri', onTap: () => Navigator.of(context).maybePop()),
          ),
          if (hasTheme) Positioned(top: top + 8, right: 28, child: themeBtn()),
        ]),
      );
    }

    final imgH = w > kWide ? w * .5 : w * 9 / 16;
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: CustomScrollView(physics: const BouncingScrollPhysics(), slivers: [
        SliverToBoxAdapter(
          child: SizedBox(
            height: top + imgH,
            child: Stack(children: [
              Positioned(
                left: 0,
                right: 0,
                top: top,
                height: imgH,
                child: Stack(fit: StackFit.expand, children: [
                  TrailerBackdrop(
                    buttonShown: trailerBtn,
                    itemId: widget.id,
                    trailerId: trailerId,
                    height: top + imgH,
                    buttonPad: const EdgeInsets.fromLTRB(0, 0, 14, 14),
                    image: netImg(backdrop(x), align: const Alignment(.3, -.4)),
                  ),
                  const IgnorePointer(child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0x00000000), Color(0x00000000), Color(0x990B0B0D)],
                          stops: [0, .7, 1]),
                    ),
                  )),
                ]),
              ),
              Positioned(
                top: top + 10,
                left: 14,
                child: GlassIcon(CupertinoIcons.chevron_back, tooltip: 'Geri', onTap: () => Navigator.of(context).maybePop()),
              ),
              if (hasTheme) Positioned(right: 14, top: top + imgH - 46, child: themeBtn()),
            ]),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, 14, pad, 0),
          sliver: SliverList.list(children: [
            titleW(),
            const SizedBox(height: 10),
            ...info,
            tabBar,
            const SizedBox(height: 10),
          ]),
        ),
        ..._tabBody(context, x, seasons, pad),
        const SliverToBoxAdapter(child: SizedBox(height: 40)),
      ]),
    );
  }

  /// Simge + altında yazı (Listem, İzlendi, Fragman, Sezonu indir…)
  Widget _act(IconData i, String label, VoidCallback onTap) => Semantics(
        button: true,
        label: tx(label),
        excludeSemantics: true,
        onTap: onTap,
        child: Pressable(
          onTap: () {
            HapticFeedback.selectionClick();
            onTap();
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 62, maxWidth: 112),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(i, size: 28, color: const Color(0xFFF5F5F7)),
              const SizedBox(height: 6),
              T(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );

  List<Widget> _tabBody(BuildContext context, J x, List<num?> seasons, double pad, {double? area}) {
    final w = area ?? MediaQuery.sizeOf(context).width;
    final cols = w > kSplit ? 4 : (w > kWide ? 3 : 2);
    SliverPadding grid(List<J> list, {bool play = false}) => SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          sliver: SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols, mainAxisSpacing: 14, crossAxisSpacing: 12, childAspectRatio: 16 / 9),
            delegate: SliverChildBuilderDelegate(
              (c, i) => LayoutBuilder(
                builder: (c, cs) => WideCard(list[i],
                    width: cs.maxWidth, text: play, onTap: play ? () => openPlayer(context, list[i]) : null),
              ),
              childCount: list.length,
            ),
          ),
        );

    switch (tab) {
      case 'eps':
        final list = eps.where((e) => e['ParentIndexNumber'] == season).toList();
        return [
          if (seasons.length > 1)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(pad, 6, pad, 6),
                  children: [
                    for (final s in seasons)
                      Padding(
                        padding: const EdgeInsets.only(right: kTv ? 12 : 8),
                        child: Pressable(
                          prefer: s == season,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() => season = s);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: s == season ? kBlue : const Color(0x1FFFFFFF),
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: T(s == null || s == 0 ? 'Özel' : tf('Sezon {n}', {'n': s}),
                                style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: s == season ? kInk : const Color(0xFFF5F5F7))),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          if (!kTv) SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 6, pad, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Pressable(
                  onTap: () {
                    final todo = list.where((e) => Downloads.I.of('${e['Id']}') == null).toList();
                    if (todo.isEmpty) {
                      iosToast(context, 'Bu sezonun bölümleri zaten indirildi ya da sırada.');
                      return;
                    }
                    askDownload(context, todo, title: tf('{n} bölümü indir', {'n': todo.length}));
                  },
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(17)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(CupertinoIcons.arrow_down, size: 16, color: Color(0xFFF5F5F7)),
                      const SizedBox(width: 6),
                      T(season == null || season == 0 ? 'Özel bölümleri indir' : tf('Sezon {n} indir', {'n': season}),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(pad - (kTv ? 9 : 0), 8, pad - (kTv ? 9 : 0), 0),
            sliver: SliverList.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: kTv ? 2 : 14),
              itemBuilder: (c, i) => _episode(c, list[i]),
            ),
          ),
        ];
      case 'sim':
        if (simBusy && similar.isEmpty) {
          return [const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(28), child: Center(child: CupertinoActivityIndicator())))];
        }
        return [
          if (similar.isEmpty)
            SliverToBoxAdapter(child: Padding(padding: EdgeInsets.symmetric(horizontal: pad, vertical: 20), child: const T('Sunucunda benzer yapım yok.', style: TextStyle(color: kMuted))))
          else ...[const SliverToBoxAdapter(child: SizedBox(height: 6)), posterGrid(similar, pad, w)],
          if (simMissing.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 22),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    child: const T('Sunucunda olmayan benzerleri', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, letterSpacing: -.3)),
                  ),
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, 3, pad, 10),
                    child: const T('Beğendiğini aç, Seerr\'den iste.', style: TextStyle(fontSize: 13, color: kMuted)),
                  ),
                  SizedBox(
                    height: 210,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: pad),
                      itemCount: simMissing.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, i) => SeerrPoster(simMissing[i], width: 112),
                    ),
                  ),
                ]),
              ),
            ),
        ];
      case 'col':
        final o = order;
        if (o == null) return [];
        return [
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(pad, 4, pad, 12),
              child: Pressable(
                onTap: () => openItem(context, o.box),
                child: Row(children: [
                  Expanded(
                    child: Text('${o.box['Name'] ?? ''} · ${tf('{n} yapım', {'n': o.items.length})} · ${tx('çıkış sırasıyla')}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0x99F5F5F7))),
                  ),
                  const T('Tümü', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  const Icon(CupertinoIcons.chevron_right, size: 20),
                ]),
              ),
            ),
          ),
          posterGrid(o.items, pad, w, numbered: true, current: '${x['Id']}'),
        ];
      case 'ext':
        return [grid(extras, play: true)];
      default:
        return [SliverToBoxAdapter(child: Padding(padding: EdgeInsets.symmetric(horizontal: pad), child: _details(x)))];
    }
  }

  Widget _episode(BuildContext c, J e) {
    final ud = (e['UserData'] as Map?) ?? const {};
    final pr = ((ud['PlayedPercentage'] as num?) ?? 0).toDouble();
    final img = ((e['ImageTags'] as Map?)?['Primary']) != null
        ? api.image(e['Id'], 'Primary', tag: e['ImageTags']['Primary'], w: 400)
        : backdrop(e, w: 400);
    return Pressable(
      inside: true,
      ring: 18,
      onTap: () => openPlayer(c, e),
      child: Padding(
        padding: kTv ? const EdgeInsets.all(9) : EdgeInsets.zero,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          width: wideLayout(context) ? 184 : 150,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(fit: StackFit.expand, children: [
                Container(color: kCard),
                netImg(img),
                if (pr > 0 && pr < 100)
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 8,
                    height: 4,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: LinearBar(value: pr / 100, color: kBlue, backgroundColor: const Color(0x40FFFFFF)),
                    ),
                  ),
              ]),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${e['IndexNumber'] ?? ''}. ${e['Name'] ?? ''}',
                maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
            const SizedBox(height: 3),
            T([rt(e['RunTimeTicks']), if (ud['Played'] == true) 'İzlendi ✓'].where((s) => s.isNotEmpty).join(' · '),
                style: const TextStyle(color: kMuted, fontSize: 12)),
            const SizedBox(height: 4),
            Text('${e['Overview'] ?? ''}',
                maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7), height: 1.4)),
          ]),
        ),
        if (!kTv) _epDl(c, e),
      ])),
    );
  }

  Widget _epDl(BuildContext c, J e) {
    final d = Downloads.I.of('${e['Id']}');
    final b = dlButton('${e['Id']}');
    return SizedBox(
      width: 40,
      height: 40,
      child: Stack(alignment: Alignment.center, children: [
        if (b.frac != null)
          SizedBox(
              width: 26,
              height: 26,
              child: RingProgress(value: b.frac == 0 ? null : b.frac, strokeWidth: 2, color: kBlue)),
        Semantics(
          button: true,
          label: tx(b.label),
          child: Pressable(
            onTap: () => d == null ? askDownload(c, [e]) : dlActions(c, d),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(
                  b.frac != null
                      ? CupertinoIcons.stop_fill
                      : d?.state == DlState.done
                          ? CupertinoIcons.checkmark_circle_fill
                          : CupertinoIcons.arrow_down_circle,
                  size: b.frac != null ? 14 : 24,
                  color: d?.state == DlState.done ? kBlue : const Color(0xB3F5F5F7)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _details(J x) {
    final people = ((x['People'] as List?) ?? const []).cast<Map>();
    String names(bool Function(Map) f, [int n = 10]) => people.where(f).take(n).map((p) => '${p['Name']}').join(', ');
    final rows = <List<String>>[
      ['Yönetmen', names((p) => p['Type'] == 'Director')],
      ['Senaryo', names((p) => p['Type'] == 'Writer')],
      ['Türler', ((x['Genres'] as List?) ?? const []).join(', ')],
      ['Stüdyo', ((x['Studios'] as List?) ?? const []).map((s) => '${s['Name']}').join(', ')],
      ['Yaş sınırı', ageText(x['OfficialRating'])],
      ['İçerik işaretleri', descs(x).map((k) => kDesc[k]).join(', ')],
      ['Yayın', trDate(x['PremiereDate'])],
      ['Süre', rt(x['RunTimeTicks'])],
    ].where((r) => r[1].isNotEmpty).toList();
    final cast = people.where((p) => p['Type'] == 'Actor' || p['Type'] == 'Director').take(24).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (cast.isNotEmpty) ...[
        const T('Oyuncular ve ekip', style: TextStyle(color: kMuted, fontSize: 12)),
        const SizedBox(height: 8),
        SizedBox(
          height: 128,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: cast.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (c, i) {
              final p = cast[i];
              final tag = p['PrimaryImageTag'];
              return Pressable(
                onTap: () => Navigator.of(c).push(
                    CupertinoPageRoute(builder: (_) => PersonScreen(id: '${p['Id']}', name: '${p['Name']}'))),
                child: SizedBox(
                  width: 76,
                  child: Column(children: [
                    ClipOval(
                      child: Container(
                        width: 64,
                        height: 64,
                        color: kCard,
                        child: tag == null
                            ? const Icon(CupertinoIcons.person_fill, color: kMuted)
                            : netImg(Api.I.image('${p['Id']}', 'Primary', tag: '$tag', w: 160)),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text('${p['Name']}',
                        maxLines: 2, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                    Text(p['Type'] == 'Director' ? tx('Yönetmen') : '${p['Role'] ?? ''}',
                        maxLines: 1, textAlign: TextAlign.center, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10, color: kMuted)),
                  ]),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 16),
      ],
      if (((x['Taglines'] as List?) ?? const []).isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: T('"${x['Taglines'][0]}"', style: const TextStyle(fontStyle: FontStyle.italic, color: Color(0xFFCFD5EA))),
        ),
      for (final r in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(r[0], style: const TextStyle(color: kMuted, fontSize: 12)),
            const SizedBox(height: 2),
            T(r[1], style: const TextStyle(fontSize: 14)),
          ]),
        ),
    ]);
  }
}
