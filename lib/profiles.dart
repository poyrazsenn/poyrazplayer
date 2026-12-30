import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'home_widget.dart';
import 'l10n.dart';
import 'main.dart' show LoginScreen, Shell;
import 'push.dart';
import 'seerr.dart';
import 'splash.dart';
import 'util.dart';
import 'widgets.dart';

/// "Kim izliyor?" ekranının arkasında dönen afiş
class WallItem {
  final String title, sub, poster;

  /// Duyurulan yapımın sunucuya geliş günü (arşivdekilerde boş)
  final DateTime? date;
  final bool late;

  /// Sunucuya eklenme anı; yalnızca yeni eklenen filmlerde dolu
  final DateTime? added;
  const WallItem({required this.title, required this.poster, this.sub = '', this.date, this.late = false, this.added});

  /// Bugün ya da son 24 saatte eklendi (gece eklenen film sabah da görünsün)
  static bool isNew(DateTime d) {
    final n = DateTime.now(), x = d.toLocal();
    return n.difference(x).inHours < 24 || (x.year == n.year && x.month == n.month && x.day == n.day);
  }

  J toJson() => {'t': title, 's': sub, 'p': poster, if (date != null) 'd': date!.toIso8601String(), if (late) 'l': true, if (added != null) 'a': added!.toIso8601String()};
  static WallItem fromJson(J j) => WallItem(
      title: '${j['t'] ?? ''}', sub: '${j['s'] ?? ''}', poster: '${j['p'] ?? ''}', date: DateTime.tryParse('${j['d'] ?? ''}'), late: j['l'] == true, added: DateTime.tryParse('${j['a'] ?? ''}'));

  int? get days {
    final d = date;
    if (d == null) return null;
    return dayDiff(d, DateTime.now());
  }

  static const _months = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

  /// "Yayın tarihi: 26 Aralık"
  String? get label {
    if (added != null) return tx('Yeni eklendi');
    final n = days;
    if (n == null) return null;
    if (n <= 0) return tx('Bugün yayında');
    if (n == 1) return tx('Yarın yayında');
    final m = tx(_months[date!.month - 1]);
    final d = switch (L.lang) { 'en' => '$m ${date!.day}', 'de' => '${date!.day}. $m', _ => '${date!.day} $m' };
    return tf(late ? 'Yeni tarih: {d}' : 'Yayın tarihi: {d}', {'d': d});
  }
}

typedef WallLists = ({List<WallItem> fresh, List<WallItem> ann, List<WallItem> lib});

/// Afiş listesi: bugün eklenen filmler en başta, sonra duyurular + arşivden rastgele filmler. Son liste telefonda saklanır; ekran açılır açılmaz
/// oradan gösterilir, yenisi bir sonraki açılış için hazırlanır (afişler gözünün önünde değişmesin).
class PosterWall {
  PosterWall._();

  static Account? _account() {
    final a = Api.I.accounts;
    return a.where((x) => x.token.isNotEmpty && x.url == Api.I.url && x.uid == Api.I.uid).firstOrNull ??
        a.where((x) => x.token.isNotEmpty).firstOrNull;
  }

  static const _none = (fresh: <WallItem>[], ann: <WallItem>[], lib: <WallItem>[]);

  static WallLists cached() {
    try {
      final j = J.from(jsonDecode(Api.I.prefs.getString('wall') ?? '{}') as Map);
      if (!Api.I.accounts.any((a) => '${a.url}|${a.uid}' == j['acc'])) return _none;
      List<WallItem> l(String k) => [for (final e in (j[k] as List? ?? const [])) WallItem.fromJson(J.from(e as Map))];
      return (
        fresh: l('new').where((x) => x.added != null && WallItem.isNew(x.added!)).toList(),
        ann: l('ann').where((x) => (x.days ?? -1) >= 0).toList(),
        lib: l('lib'),
      );
    } catch (_) {
      return _none;
    }
  }

  static Future<WallLists?> fetch() async {
    final a = _account();
    if (a == null) return null;
    Future<List<J>> list(String p) async {
      try {
        final r = await Api.I.getAs(a, p);
        final l = r is List ? r : (r is Map ? r['Items'] as List? : null) ?? const [];
        return [for (final e in l) if (e is Map) J.from(e)];
      } catch (_) {
        return const [];
      }
    }

    // sunucuya ulaşılamadıysa hepsi boş döner ve aşağıda eldeki liste korunur
    final r = await Future.wait([
      list('/PoyrazTema/Announce/Upcoming'),
      list('/Users/${a.uid}/Items?IncludeItemTypes=Movie&Recursive=true&SortBy=Random&Limit=14&ImageTypes=Primary&EnableImageTypes=Primary&EnableUserData=false&Fields=Tags'),
      list('/Users/${a.uid}/Items?IncludeItemTypes=Movie&Recursive=true&SortBy=DateCreated&SortOrder=Descending&Limit=12&ImageTypes=Primary&EnableImageTypes=Primary&EnableUserData=false&Fields=DateCreated,Tags'),
    ]);
    WallItem film(J x, [DateTime? added]) => WallItem(
          title: '${x['Name'] ?? ''}',
          sub: '${x['ProductionYear'] ?? ''}',
          poster: '${a.url}/Items/${x['Id']}/Images/Primary?tag=${(x['ImageTags'] as Map)['Primary']}&maxWidth=500&quality=88',
          added: added,
        );
    // günü gelmemiş duyurunun filmi: herkese kilitli ama yönetici görür. Bu ekrana evdeki herkes baktığı için
    // yönetici son kullanılan profilse de "Yeni eklendi" diye çıkmasın, sürpriz bozulmasın.
    bool held(J x) => ((x['Tags'] as List?) ?? const []).any((t) => '$t'.toLowerCase() == 'poyrazyakinda');
    bool pic(J x) => x['ImageTags'] is Map && (x['ImageTags'] as Map)['Primary'] != null && !held(x);
    final fresh = [
      for (final x in r[2])
        if (pic(x))
          if (DateTime.tryParse('${x['DateCreated'] ?? ''}') case final d? when WallItem.isNew(d)) film(x, d),
    ].take(6).toList();
    final have = {for (final x in fresh) x.poster};
    final ann = [
      for (final x in r[0])
        if ('${x['PosterPath'] ?? ''}'.isNotEmpty && DateTime.tryParse('${x['Date'] ?? ''}') != null)
          WallItem(
            title: '${x['Title'] ?? ''}',
            sub: '${x['Note'] ?? ''}'.isEmpty ? 'Yakında sunucunda' : '${x['Note']}',
            poster: Seerr.poster(x['PosterPath'], 500),
            date: DateTime.parse('${x['Date']}'),
            late: (DateTime.tryParse('${x['PrevDate'] ?? ''}'))?.isBefore(DateTime.parse('${x['Date']}')) ?? false,
          ),
    ].where((x) => x.days! >= 0).take(8).toList();
    final lib = [
      for (final x in r[1])
        if (pic(x))
          if (film(x) case final f when !have.contains(f.poster)) f,
    ];
    if (fresh.isEmpty && ann.isEmpty && lib.isEmpty) return null;
    await Api.I.prefs.setString('wall', jsonEncode({
      'acc': '${a.url}|${a.uid}',
      'new': [for (final x in fresh) x.toJson()],
      'ann': [for (final x in ann) x.toJson()],
      'lib': [for (final x in lib) x.toJson()],
    }));
    return (fresh: fresh, ann: ann, lib: lib);
  }

  /// Yeni eklenenler ilk sırada. Her duyurudan sonra iki arşiv filmi; duyuru çoksa araları daralır. Halka boş kalmasın diye en az 7 afiş.
  static List<WallItem> mix(WallLists w) {
    final ann = w.ann, out = <WallItem>[...w.fresh];
    final have = {for (final x in w.fresh) x.poster};
    final l = w.lib.where((x) => !have.contains(x.poster)).toList();
    for (final x in ann) {
      out.add(x);
      for (var i = 0; i < 2 && l.isNotEmpty; i++) {
        out.add(l.removeAt(0));
      }
    }
    while (l.isNotEmpty && out.length < 14) {
      out.add(l.removeAt(0));
    }
    if (out.isEmpty) return out;
    final one = [...out];
    while (out.length < 7) {
      out.addAll(one);
    }
    return out;
  }

  /// Afişin baskın, canlı rengi: arkadaki ışık için
  static Future<Color?> tint(ImageProvider p) async {
    final c = Completer<ui.Image?>();
    final s = ResizeImage(p, width: 12, height: 18).resolve(ImageConfiguration.empty);
    late final ImageStreamListener l;
    l = ImageStreamListener((i, _) {
      if (!c.isCompleted) c.complete(i.image.clone());
      i.dispose();
    }, onError: (_, __) {
      if (!c.isCompleted) c.complete(null);
    });
    s.addListener(l);
    final img = await c.future.timeout(const Duration(seconds: 20), onTimeout: () => null);
    s.removeListener(l);
    if (img == null) return null;
    final b = await img.toByteData();
    img.dispose();
    if (b == null) return null;
    var r = 0.0, g = 0.0, bl = 0.0, w = 0.0;
    for (var i = 0; i + 3 < b.lengthInBytes; i += 4) {
      final x = b.getUint8(i), y = b.getUint8(i + 1), z = b.getUint8(i + 2);
      final hi = math.max(x, math.max(y, z)), lo = math.min(x, math.min(y, z));
      final k = .02 + (hi - lo) / 255 * (hi / 255); // canlı pikseller ağır bassın
      r += x * k;
      g += y * k;
      bl += z * k;
      w += k;
    }
    final h = HSLColor.fromColor(Color.fromARGB(255, (r / w).round(), (g / w).round(), (bl / w).round()));
    return h.withSaturation((h.saturation * 1.25).clamp(0.0, .8)).withLightness(h.lightness.clamp(.30, .50)).toColor();
  }
}

// ======================= Dönen afişler =======================
/// Afişler dik duran bir halkanın üstünde döner: öndeki büyük, yanlardakiler halkayla birlikte kıvrılır.
/// Kendiliğinden ilerler, parmakla da çevrilir.
class PosterCarousel extends StatefulWidget {
  final List<WallItem> items;
  final double posterW;

  /// Üstteki güvenli alan: ışık oraya taşar, afişler taşmaz
  final double top;

  /// Afişin altındaki ad satırının yüksekliği
  final double cap;

  /// Sağda profillere ayrılan yer (iPad yatayken): afişler kalan alanın ortasında durur, ışık bütün ekrana yayılır
  final double right;
  const PosterCarousel({super.key, required this.items, required this.posterW, this.top = 0, this.cap = 44, this.right = 0});
  @override
  State<PosterCarousel> createState() => _PosterCarouselState();
}

class _PosterCarouselState extends State<PosterCarousel> with SingleTickerProviderStateMixin {
  static const _step = 4.0; // bir afişin önde kalma süresi (sn)
  final pos = ValueNotifier<double>(0);
  final front = ValueNotifier<int>(0);
  final tints = ValueNotifier<Map<String, Color>>({});
  late final Ticker ticker = createTicker(_tick);
  Duration last = Duration.zero;
  double from = 0, to = 0, k = 1, len = 1; // yerine oturma
  double phase = _rest; // öndeki afişin süresi (0–1)
  int base = 0;
  bool drag = false, still = false;

  // beklerken de çok yavaş kayar, sonra bir sonrakine geçer
  static const _hold = .66, _rest = _hold / 2, _drift = .07;

  @override
  void initState() {
    super.initState();
    pos.addListener(() {
      final n = widget.items.length;
      if (n > 0) front.value = pos.value.round() % n;
    });
    pos.value = -4;
    _settle(0, 0); // açılış animasyonu bitene kadar yerinde bekler
    from = -4;
    k = 0;
    len = 1e9;
    Splash.done.then((_) {
      if (mounted && !drag) _settle(0, 2.1);
    });
    ticker.start();
    _loadTints();
  }

  @override
  void didUpdateWidget(PosterCarousel o) {
    super.didUpdateWidget(o);
    if (o.items == widget.items) return;
    _loadTints();
    // başa yeni bir film geldiyse halka ona dönsün
    if (len < 1e9 && !drag && o.items.firstOrNull?.poster != widget.items.firstOrNull?.poster) {
      pos.value = -2;
      _settle(0, still ? 0 : 1.4);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  }

  Future<void> _loadTints() async {
    for (final x in widget.items.toSet()) {
      if (tints.value.containsKey(x.poster)) continue;
      final c = await PosterWall.tint(debugNetImage?.call(x.poster) ?? CachedNetworkImageProvider(x.poster)).catchError((_) => null);
      if (!mounted) return;
      if (c != null) tints.value = {...tints.value, x.poster: c};
    }
  }

  void _settle(double target, double sec) {
    from = pos.value;
    to = target;
    k = 0;
    len = math.max(sec, .001);
  }

  void _tick(Duration now) {
    final dt = math.min((now - last).inMicroseconds / 1e6, .1);
    last = now;
    if (drag) return;
    if (k < 1) {
      k = math.min(1, k + dt / len);
      pos.value = from + (to - from) * Curves.easeOutQuart.transform(k);
      if (k >= 1) {
        base = to.round();
        phase = _rest;
      }
      return;
    }
    if (still) return;
    phase += dt / _step;
    if (phase >= 1) {
      phase -= 1;
      base++;
    }
    pos.value = base +
        (phase < _hold
            ? -_drift + 2 * _drift * phase / _hold
            : _drift + (1 - 2 * _drift) * Curves.easeInOutCubic.transform((phase - _hold) / (1 - _hold)));
  }

  @override
  void dispose() {
    ticker.dispose();
    pos.dispose();
    front.dispose();
    tints.dispose();
    super.dispose();
  }

  Widget _poster(WallItem x) {
    final w = widget.posterW, label = x.label;
    return RepaintBoundary(
      child: SizedBox(
        width: w,
        height: w * 1.5,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: const Color(0xFF1C1C21),
            borderRadius: BorderRadius.circular(w * .075),
            boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 26, offset: Offset(0, 14))],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(w * .075),
            child: Stack(fit: StackFit.expand, children: [
              netImg(x.poster),
              if (label != null) ...[
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        begin: Alignment(0, .35), end: Alignment.bottomCenter, colors: [Color(0x000B0B0D), Color(0xD90B0B0D)]),
                  ),
                ),
                Positioned(
                  left: w * .06,
                  right: w * .06,
                  bottom: w * .07,
                  child: Center(
                    child: Container(
                      padding: EdgeInsets.symmetric(horizontal: w * .06, vertical: w * .033),
                      decoration: BoxDecoration(color: x.added != null ? const Color(0xFF34C759) : kAccent, borderRadius: BorderRadius.circular(w * .1)),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(label,
                            maxLines: 1,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                                fontSize: w * .068, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -.2, color: const Color(0xFF0B0B0D))),
                      ),
                    ),
                  ),
                ),
              ],
              // ince parlak kenar
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(w * .075),
                  border: Border.all(color: const Color(0x2EFFFFFF), width: .8),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items, w = widget.posterW, cap = widget.cap;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onHorizontalDragStart: (_) => drag = true,
      onHorizontalDragUpdate: (d) => pos.value -= d.delta.dx / (w * 1.02),
      onHorizontalDragCancel: () {
        drag = false;
        _settle(pos.value.roundToDouble(), .4);
      },
      onHorizontalDragEnd: (d) {
        drag = false;
        final v = -(d.primaryVelocity ?? 0) / (w * 1.02);
        _settle((pos.value + (v * .22).clamp(-4.0, 4.0)).roundToDouble(), .75);
        HapticFeedback.selectionClick();
      },
      child: ExcludeSemantics(
        child: Stack(fit: StackFit.expand, children: [
          Positioned.fill(child: CustomPaint(painter: _GlowPainter(pos, tints, items, widget.right))),
          Positioned.fill(right: widget.right, child: Column(children: [
            SizedBox(height: widget.top),
            Expanded(
              child: Flow(
                clipBehavior: Clip.none,
                delegate: _RingDelegate(pos, w),
                children: [for (final x in items) _poster(x)],
              ),
            ),
            ValueListenableBuilder<int>(
              valueListenable: front,
              builder: (_, i, __) {
                final x = items[i % items.length];
                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  child: SizedBox(
                    key: ValueKey('$i'),
                    height: cap,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Column(children: [
                        Text(x.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(fontSize: cap * .39, height: 1.25, fontWeight: FontWeight.w700, letterSpacing: -.3)),
                        if (x.sub.isNotEmpty)
                          T(x.sub,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textScaler: TextScaler.noScaling,
                              style: TextStyle(fontSize: cap * .30, height: 1.35, color: const Color(0x99F5F5F7))),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ])),
          // sağdaki afişler profillerin altına girerken kararır
          if (widget.right > 0)
            Positioned(
              top: 0,
              bottom: 0,
              right: 0,
              width: widget.right * 1.3,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [kBg.withOpacity(0), kBg.withOpacity(.94), kBg.withOpacity(.94)], stops: const [0, .34, 1])),
                ),
              ),
            ),
        ]),
      ),
    );
  }
}

class _RingDelegate extends FlowDelegate {
  final ValueNotifier<double> pos;
  final double w;
  _RingDelegate(this.pos, this.w) : super(repaint: pos);

  @override
  BoxConstraints getConstraintsForChild(int i, BoxConstraints c) => BoxConstraints.tight(Size(w, w * 1.5));

  @override
  void paintChildren(FlowPaintingContext context) {
    final n = context.childCount;
    if (n == 0) return;
    final size = context.size, h = w * 1.5, r = w * 1.62;
    final l = <(int, double)>[];
    for (var i = 0; i < n; i++) {
      var o = (i - pos.value) % n;
      if (o > n / 2) o -= n;
      if (o.abs() < 3.1) l.add((i, o));
    }
    // arkadakiler önce
    l.sort((a, b) => b.$2.abs().compareTo(a.$2.abs()));
    for (final (i, o) in l) {
      final a = o * .60;
      final near = 1 - Curves.easeInOut.transform(o.abs().clamp(0.0, 1.0)); // öndeyse 1
      final k = .84 + .16 * near;
      final m = Matrix4.identity()
        ..translate(size.width / 2, size.height - 20 - h / 2 + 3 * math.sin(pos.value * math.pi + i) * (1 - near))
        ..multiply(Matrix4.identity()..setEntry(3, 2, 1 / (w * 3.4)))
        ..translate(math.sin(a) * r, 0.0, (1 - math.cos(a)) * r)
        ..rotateY(-a * .95)
        ..scale(k, k, 1.0)
        ..translate(-w / 2, -h / 2);
      context.paintChild(i, transform: m, opacity: ((3.1 - o.abs()) / .8).clamp(0.0, 1.0) * (.52 + .48 * near));
    }
  }

  @override
  bool shouldRepaint(covariant _RingDelegate o) => o.w != w || o.pos != pos;
  @override
  bool shouldRelayout(covariant _RingDelegate o) => o.w != w;
}

/// Öndeki afişin rengi arkada ışık olur; halka dönerken bir sonrakinin rengine akar
class _GlowPainter extends CustomPainter {
  final ValueNotifier<double> pos;
  final ValueNotifier<Map<String, Color>> tints;
  final List<WallItem> items;
  final double right;
  _GlowPainter(this.pos, this.tints, this.items, this.right) : super(repaint: Listenable.merge([pos, tints]));

  @override
  void paint(Canvas canvas, Size s) {
    final n = items.length;
    if (n == 0) return;
    final p = pos.value, i = p.floor(), f = p - i;
    Color at(int k) => tints.value[items[k % n].poster] ?? const Color(0xFF4A3426);
    final c = Color.lerp(at(i), at(i + 1), Curves.easeInOut.transform(f))!;
    final r = Offset.zero & s;
    canvas.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.radial(Offset((s.width - right) / 2, s.height * .34), math.max(s.width, s.height) * .78,
              [c.withOpacity(.62), c.withOpacity(.26), c.withOpacity(0)], const [0, .45, 1]));
    // iki yandan ve alttan karanlığa karışır
    canvas.drawRect(
        r,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, s.height * .55), Offset(0, s.height), [kBg.withOpacity(0), kBg]));
  }

  @override
  bool shouldRepaint(covariant _GlowPainter o) => o.items != items || o.right != right;
}

// ======================= Kim izliyor? =======================
class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({super.key});
  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  bool edit = false;
  Account? busy;
  List<WallItem> wall = const [];
  static const colors = [Color(0xFF3E5C77), Color(0xFF6B5A48), Color(0xFF2E4B3C), Color(0xFF4A3F6B), Color(0xFF5B3A2E), Color(0xFF3A3F57)];

  @override
  void initState() {
    super.initState();
    _loadWall();
  }

  Future<void> _loadWall() async {
    final c = PosterWall.cached();
    wall = PosterWall.mix(c);
    final f = await PosterWall.fetch().catchError((_) => null);
    if (f == null || !mounted) return;
    String sig(List<WallItem> l) => jsonEncode([for (final x in l) x.toJson()]);
    if (wall.isEmpty) {
      setState(() => wall = PosterWall.mix(f));
    } else if (sig([...c.fresh, ...c.ann]) != sig([...f.fresh, ...f.ann])) {
      // yeni film eklenmiş ya da duyuru değişmiş: onlar hep güncel olsun, arşiv afişleri aynı kalsın
      setState(() => wall = PosterWall.mix((fresh: f.fresh, ann: f.ann, lib: c.lib.isEmpty ? f.lib : c.lib)));
    }
  }

  /// Telefondan kaldırılan profil: bildirimleri buraya gelmeye devam etmesin, sunucudaki oturumu da kapansın
  static Future<void> _forget(Account a) async {
    if (a.token.isEmpty) return;
    await Push.I.removeFrom(a);
    try {
      await Api.I.postAs(a, '/Sessions/Logout');
    } catch (_) {}
  }

  Future<void> pick(Account a) async {
    final api = Api.I;
    if (busy != null) return;
    if (edit) {
      final mine = a.url == api.url && a.uid == api.uid;
      await api.removeAccount(a);
      unawaited(_forget(a));
      if (mine) unawaited(HomeWidgetData.I.clear()); // widget kaldırılan profilin filmlerini göstermesin
      if (api.accounts.isEmpty && mounted) {
        Navigator.of(context).pushAndRemoveUntil(CupertinoPageRoute(builder: (_) => const LoginScreen()), (_) => false);
        return;
      }
      if (mounted) {
        unawaited(_loadWall());
        setState(() {});
      }
      return;
    }
    if (a.token.isEmpty) {
      Navigator.of(context).push(CupertinoPageRoute(builder: (_) => LoginScreen(server: a.url, user: a.name)));
      return;
    }
    setState(() => busy = a);
    // önceki hesabın bildirimleri bu telefona gelmeye devam etmesin
    if (api.loggedIn && (a.url != api.url || a.uid != api.uid)) {
      await Push.I.remove().timeout(const Duration(seconds: 3), onTimeout: () {});
    }
    api.use(a);
    try {
      await api.loadMe();
    } catch (e) {
      if (e is ApiError && e.code == 401 && mounted) {
        setState(() => busy = null);
        Navigator.of(context).push(CupertinoPageRoute(builder: (_) => LoginScreen(server: a.url, user: a.name)));
        return;
      }
      // ağ hatası: yine de devam et, ana sayfa hata gösterir
    }
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(CupertinoPageRoute(builder: (_) => const Shell()), (_) => false);
  }

  bool _busy(Account a) => busy != null && busy!.url == a.url && busy!.uid == a.uid;

  Widget _profile(Account a, int i, double size, double name) => Pressable(
        haptic: true,
        onTap: () => pick(a),
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: busy == null || _busy(a) ? 1 : .35,
          child: SizedBox(
            width: size + 10,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Stack(children: [
                CircleBox(
                  radius: size / 2,
                  backgroundColor: colors[i % colors.length],
                  child: ClipOval(
                    child: SizedBox.expand(
                      child: Stack(fit: StackFit.expand, children: [
                        Center(
                            child: Text(a.name.isEmpty ? '?' : a.name[0].toUpperCase(),
                                textScaler: TextScaler.noScaling,
                                style: TextStyle(fontSize: size * .42, height: 1.2, fontWeight: FontWeight.w700, color: const Color(0xFFFFFFFF)))),
                        netImg(Api.I.avatar(a)),
                      ]),
                    ),
                  ),
                ),
                if (edit || _busy(a))
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0x8A000000)),
                      child: edit
                          ? Icon(CupertinoIcons.xmark, size: size * .36)
                          : const CupertinoActivityIndicator(radius: 13, color: Color(0xFFFFFFFF)),
                    ),
                  ),
              ]),
              const SizedBox(height: 8),
              Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: name, height: 1.3, color: const Color(0xCCF5F5F7))),
            ]),
          ),
        ),
      );

  Widget _panel(List<Account> acc, double size, {double title = 28, double name = 14, double button = 15}) => Column(mainAxisSize: MainAxisSize.min, children: [
        T(edit ? 'Profilleri düzenle' : 'Kim izliyor?',
            textAlign: TextAlign.center, style: TextStyle(fontSize: title, height: 1.2, fontWeight: FontWeight.w800, letterSpacing: -.8)),
        const SizedBox(height: 18),
        Wrap(spacing: 12, runSpacing: 16, alignment: WrapAlignment.center, children: [
          for (var i = 0; i < acc.length; i++) _profile(acc[i], i, size, name),
          Pressable(
            onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const LoginScreen())),
            child: SizedBox(
              width: size + 10,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                CircleBox(
                    radius: size / 2,
                    backgroundColor: const Color(0x1FFFFFFF),
                    child: Icon(CupertinoIcons.add, size: size * .38, color: const Color(0xFFFFFFFF))),
                const SizedBox(height: 8),
                FittedBox(
                    fit: BoxFit.scaleDown,
                    child: T('Profil ekle', maxLines: 1, style: TextStyle(fontSize: name, height: 1.3, color: const Color(0xCCF5F5F7)))),
              ]),
            ),
          ),
        ]),
        const SizedBox(height: 8),
        Pressable(
          onTap: () => setState(() => edit = !edit),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            width: 260,
            child: T(edit ? 'Bitti' : 'Profilleri düzenle',
                style: TextStyle(fontSize: button, fontWeight: FontWeight.w600, color: edit ? kAccent : const Color(0x99F5F5F7))),
          ),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final acc = Api.I.accounts;
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: LayoutBuilder(builder: (context, c) {
        final safe = MediaQuery.paddingOf(context);
        final wide = c.maxWidth > 700 && c.maxHeight > 600;
        final side = wide && c.maxWidth > c.maxHeight * 1.1; // iPad yatay: afiş solda, profiller sağda
        // iPad'de her şey ekranla büyür: 11 inçte 1, 13 inçte 1,25
        final u = wide ? (math.min(c.maxWidth, c.maxHeight) / 820).clamp(1.0, 1.28) : 1.0;
        final rightW = side ? c.maxWidth * .37 : 0.0;
        final size = !wide ? (acc.length > 2 ? 66.0 : 80.0) : (side && acc.length > 5 ? 96.0 : 128.0) * u;
        final title = wide ? 42 * u : 28.0, name = wide ? 18 * u : 14.0, button = wide ? 18 * u : 15.0;
        final cap = wide ? 74 * u : 44.0, logoH = wide ? 26 * u : 19.0, logo = wide ? 56 * u : 44.0;
        final panel = SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, side ? safe.top + 14 : 14, 20, safe.bottom + 6),
          child: _panel(acc, size, title: title, name: name, button: button),
        );
        if (wall.isEmpty) {
          return DecoratedBox(
            decoration: const BoxDecoration(
                gradient: RadialGradient(center: Alignment(.5, -1.1), radius: 1.2, colors: [Color(0x38FFD6AA), Color(0x000B0B0D)])),
            child: Center(child: panel),
          );
        }
        Widget ring(double w) => TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: const Duration(milliseconds: 500),
              builder: (_, v, child) => Opacity(opacity: v, child: child),
              child: Stack(children: [
                Positioned.fill(child: PosterCarousel(items: wall, posterW: w, top: safe.top, cap: cap, right: rightW)),
                Positioned(top: safe.top + 12, left: 0, right: rightW, child: IgnorePointer(child: Center(child: Logo(size: logoH)))),
              ]),
            );
        if (side) {
          final foot = safe.bottom + 20;
          final w = math.min((c.maxWidth - rightW) * .54, (c.maxHeight - foot - safe.top - logo - cap - 34) / 1.5);
          return Stack(children: [
            Positioned.fill(bottom: foot, child: ring(w)),
            Positioned(top: 0, bottom: 0, right: 0, width: rightW, child: Center(child: panel)),
          ]);
        }
        // panelin yüksekliği: başlık + profil satırları + düğme; ekranın yarısını geçerse kendi içinde kayar
        final perRow = math.max(1, ((c.maxWidth - 40 + 12) / (size + 22)).floor());
        final rows = ((acc.length + 1) / perRow).ceil();
        final need = 14 + title * 1.2 + 1 + 18 + rows * (size + 8 + name * 1.3 + 1) + (rows - 1) * 16 + 8 + 44 + safe.bottom + 6 + 6;
        final ph = math.min(need, c.maxHeight * .5);
        final ringH = c.maxHeight - ph;
        // üstte logo, afişin altında ad satırı
        final w = math.min(c.maxWidth * (wide ? .56 : .58), (ringH - safe.top - logo - cap - 34) / 1.5);
        return Column(children: [
          SizedBox(height: ringH, child: ring(w)),
          SizedBox(height: ph, child: panel),
        ]);
      }),
    );
  }
}
