import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'devices.dart';
import 'downloads.dart';
import 'nav.dart';
import 'util.dart';
import 'widgets.dart';
import 'l10n.dart';

/// Kalite seçtirip indirmeyi kuyruğa ekler. Hesapta başka Poyraz Player cihazı varsa
/// "Başka cihaza indir…" ile seçilen cihazların sırasına da gönderilebilir.
Future<void> askDownload(BuildContext context, List<J> items, {String? title}) async {
  if (items.isEmpty) return;
  final dl = Downloads.I;
  var others = <({String key, String name, DateTime seen})>[];
  try {
    others = await MyDevices.I.others().timeout(const Duration(seconds: 3));
  } catch (_) {}
  if (!context.mounted) return;
  final q = await _quality(context, items, title: title, devices: others.isNotEmpty);
  if (q == null || !context.mounted) return;
  if (q == 'devices') {
    final pick = await _pickDevices(context, others);
    if (pick == null || !context.mounted) return;
    final q2 = await _quality(context, items, title: title, devices: false);
    if (q2 == null || !context.mounted) return;
    if (pick.self) dl.add(items, q2);
    await MyDevices.I.sendTo(pick.keys, items, q2);
    if (context.mounted) {
      final names = others.where((d) => pick.keys.contains(d.key)).map((d) => d.name).join(', ');
      iosToast(context, pick.keys.isEmpty ? 'İndirme sıraya eklendi.' : tf('{d} cihazına gönderildi. Orada açılınca iner.', {'d': names}),
          duration: const Duration(seconds: 3));
    }
    return;
  }
  dl.add(items, q);
  if (context.mounted) {
    iosToast(context, items.length == 1 ? 'İndirme sıraya eklendi.' : tf('{n} bölüm sıraya eklendi.', {'n': items.length}),
        duration: const Duration(seconds: 2));
  }
}

Future<String?> _quality(BuildContext context, List<J> items, {String? title, required bool devices}) {
  final dl = Downloads.I;
  final orig = dl.sizeOf(items, 'orig'), small = dl.sizeOf(items, 'small');
  return showCupertinoModalPopup<String>(
    context: context,
    builder: (c) {
      Widget opt(String k, String t, String sub) => CupertinoActionSheetAction(
            isDefaultAction: dl.defaultQuality == k,
            onPressed: () => Navigator.pop(c, k),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              T(t),
              const SizedBox(height: 2),
              T(sub, style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7), fontWeight: FontWeight.w400)),
            ]),
          );
      return CupertinoActionSheet(
        title: T(title ?? (items.length == 1 ? 'İndir' : tf('{n} bölümü indir', {'n': items.length}))),
        message: const T('İndirme telefon kilitliyken ve uygulama kapalıyken de sürer.'),
        actions: [
          opt('orig', 'Orijinal kalite', '${orig > 0 ? '${fmtBytes(orig)} · ' : ''}${tx('Kaldığı yerden devam eder')}'),
          opt('small', 'Küçük (720p)', '${small > 0 ? tf('yaklaşık {s} · ', {'s': fmtBytes(small)}) : ''}${tx('Yer kazandırır')}'),
          if (devices)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(c, 'devices'),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(CupertinoIcons.device_phone_portrait, size: 20),
                SizedBox(width: 8),
                T('Başka cihaza indir…'),
              ]),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
      );
    },
  );
}

/// Hangi cihazlara inecek: bu cihaz + hesaptaki diğer Poyraz Player cihazları
Future<({bool self, List<String> keys})?> _pickDevices(BuildContext context, List<({String key, String name, DateTime seen})> others) {
  var self = true;
  final sel = <String>{};
  final me = MediaQuery.sizeOf(context).shortestSide > 600 ? 'iPad' : 'iPhone';
  return showCupertinoModalPopup<({bool self, List<String> keys})>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) {
        Widget row(String name, String sub, bool on, VoidCallback tap) => CupertinoListTile(
              title: T(name),
              subtitle: T(sub),
              trailing: Icon(on ? CupertinoIcons.checkmark_circle_fill : CupertinoIcons.circle,
                  color: on ? kAccent : const Color(0x66F5F5F7), size: 24),
              onTap: () => set(tap),
            );
        return CupertinoActionSheet(
          title: const T('Nereye indirilsin?'),
          message: const T('Diğer cihazlar indirmeyi Poyraz Player açılınca başlatır.'),
          actions: [
            Material0(
              child: Column(children: [
                row(tf('Bu {d}', {'d': me}), tx('Şimdi iner'), self, () => self = !self),
                for (final d in others)
                  row(d.name, tf('Son açılış: {t}', {'t': ago(d.seen)}), sel.contains(d.key),
                      () => sel.contains(d.key) ? sel.remove(d.key) : sel.add(d.key)),
              ]),
            ),
            CupertinoActionSheetAction(
              isDefaultAction: true,
              onPressed: (self || sel.isNotEmpty) ? () => Navigator.pop(c, (self: self, keys: sel.toList())) : () {},
              child: const T('Devam'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
        );
      },
    ),
  );
}

/// "3 saat önce", "dün", "4 gün önce"
String ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 60) return tx('az önce');
  if (d.inHours < 24) return tf('{n} saat önce', {'n': d.inHours});
  if (d.inDays == 1) return tx('dün');
  return tf('{n} gün önce', {'n': d.inDays});
}

/// CupertinoListTile bir eylem sayfasında saydam zeminde dursun
class Material0 extends StatelessWidget {
  final Widget child;
  const Material0({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(color: const Color(0x00000000), padding: const EdgeInsets.symmetric(vertical: 4), child: child);
}

/// Detay sayfasındaki indirme düğmesinin simgesi / yazısı.
({IconData icon, String label, double? frac}) dlButton(String id) {
  final d = Downloads.I.of(id);
  if (d == null) return (icon: CupertinoIcons.arrow_down_to_line, label: 'İndir', frac: null);
  switch (d.state) {
    case DlState.done:
      return (icon: CupertinoIcons.checkmark_circle, label: 'İndirildi', frac: null);
    case DlState.running:
      return (icon: CupertinoIcons.arrow_down_circle, label: pct(d.frac), frac: d.frac);
    case DlState.queued:
      return (icon: CupertinoIcons.arrow_down_circle, label: 'Sırada', frac: 0);
    case DlState.paused:
      return (icon: CupertinoIcons.pause_circle, label: 'Duraklatıldı', frac: null);
    default:
      return (icon: CupertinoIcons.exclamationmark_circle, label: 'Hata', frac: null);
  }
}

/// İndirilmiş/inen bir öğeye dokununca: oynat, duraklat, sil…
Future<void> dlActions(BuildContext context, Dl d) async {
  final dl = Downloads.I;
  final a = await showCupertinoModalPopup<String>(
    context: context,
    builder: (c) => CupertinoActionSheet(
      title: T(d.isEpisode ? '${d.series} · ${epMark({'ParentIndexNumber': d.season, 'IndexNumber': d.index})}' : d.name),
      message: T(_status(d)),
      actions: [
        if (d.state == DlState.done)
          CupertinoActionSheetAction(isDefaultAction: true, onPressed: () => Navigator.pop(c, 'play'), child: const T('Oynat')),
        if (d.state == DlState.running || d.state == DlState.queued)
          CupertinoActionSheetAction(onPressed: () => Navigator.pop(c, 'pause'), child: const T('Duraklat')),
        if (d.state == DlState.paused || d.state == DlState.failed)
          CupertinoActionSheetAction(onPressed: () => Navigator.pop(c, 'resume'), child: const T('Devam et')),
        CupertinoActionSheetAction(
          isDestructiveAction: true,
          onPressed: () => Navigator.pop(c, 'del'),
          child: T(d.state == DlState.done ? 'İndirmeyi sil' : 'İptal et ve sil'),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
    ),
  );
  switch (a) {
    case 'play':
      if (context.mounted) await openPlayer(context, d.item);
      break;
    case 'pause':
      dl.pause(d);
      break;
    case 'resume':
      dl.resume(d);
      break;
    case 'del':
      await dl.remove(d);
      break;
  }
}

String _status(Dl d) {
  final q = d.quality == 'small' ? 'Küçük' : 'Orijinal';
  switch (d.state) {
    case DlState.done:
      final run = ((d.item['RunTimeTicks'] as num?) ?? 0);
      final left = run > 0 && d.posTicks > 0 ? ' · ${tf('{t} kaldı', {'t': rt(run - d.posTicks)})}' : '';
      return '${fmtBytes(d.got)} · ${tx(q)}${d.watched ? ' · ${tx('İzlendi')}' : left}';
    case DlState.running:
      return d.total > 0
          ? '${tx('İndiriliyor')} ${pct(d.frac)} · ${fmtBytes(d.got)} / ${d.quality == 'small' ? '~' : ''}${fmtBytes(d.total)}'
          : '${tx('İndiriliyor')} · ${fmtBytes(d.got)}';
    case DlState.queued:
      return '${tx('Sırada')} · ${tx(q)}';
    case DlState.paused:
      return '${tx('Duraklatıldı')} · ${fmtBytes(d.got)}';
    default:
      return d.err.isEmpty ? 'İndirilemedi' : d.err;
  }
}

const _muted = Color(0x8CF5F5F7);

Widget _sec(String t, double pad, {String? action, VoidCallback? onAction}) => Padding(
      padding: EdgeInsets.fromLTRB(pad + 4, 22, pad, 8),
      child: Row(children: [
        Expanded(child: T(t, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, letterSpacing: .5, color: _muted))),
        if (action != null)
          Pressable(
            onTap: onAction ?? () {},
            child: Container(
              height: 28,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(color: kAccent.withAlpha(36), borderRadius: BorderRadius.circular(14)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(CupertinoIcons.arrow_clockwise, size: 15, color: kAccent),
                const SizedBox(width: 5),
                T(action, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kAccent)),
              ]),
            ),
          ),
      ]),
    );

/// Başarısız indirmeleri yeniden dener ve kısa bir bildirim gösterir.
void _retry(BuildContext context, {String? seriesId, num? season}) {
  HapticFeedback.mediumImpact();
  final n = Downloads.I.retryAll(seriesId: seriesId, season: season);
  if (n > 0) showIosToast(context, n == 1 ? tx('İndirme yeniden denenecek.') : tf('{n} indirme yeniden denenecek.', {'n': n}));
}

Widget _thumb(String? path, {double w = 112, double h = 63, double r = 10, double prog = 0}) => ClipRRect(
      borderRadius: BorderRadius.circular(r),
      child: SizedBox(
        width: w,
        height: h,
        child: Stack(fit: StackFit.expand, children: [
          Container(color: kCard),
          if (path != null) Image.file(File(path), fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          if (prog > 0)
            Align(
              alignment: Alignment.bottomLeft,
              child: FractionallySizedBox(widthFactor: prog, child: Container(height: 3, color: kBlue)),
            ),
        ]),
      ),
    );

Widget _circle(IconData i, String label, VoidCallback f, {bool white = false}) => Semantics(
      button: true,
      label: tx(label),
      child: Pressable(
        onTap: () {
          HapticFeedback.selectionClick();
          f();
        },
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: white ? kBlue : Color(0xFFFFFFFF).withAlpha(20),
            border: white ? null : Border.all(color: Color(0xFFFFFFFF).withAlpha(46)),
          ),
          child: Icon(i, size: 18, color: white ? kInk : const Color(0xFFF5F5F7)),
        ),
      ),
    );

/// A · Cam İndirilenler: büyük başlık, depolama kartı, İNDİRİLİYOR / DİZİLER / FİLMLER
class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const pad = 16.0;
    return Readable(child: CupertinoPageScaffold(
      backgroundColor: kBg,
      child: ListenableBuilder(
        listenable: Downloads.I,
        builder: (context, _) {
          final dl = Downloads.I;
          final active = dl.list.where((d) => d.state != DlState.done).toList()..sort((a, b) => a.added.compareTo(b.added));
          final done = dl.list.where((d) => d.state == DlState.done).toList();
          final allMovies = done.where((d) => !d.isEpisode).toList()..sort((a, b) => b.added.compareTo(a.added));
          // en az iki filmi inmiş koleksiyonlar ayrı grupta; diğer filmler tek tek
          final byBox = <String, List<Dl>>{};
          for (final d in allMovies) {
            final b = d.item['_box'] as Map?;
            if (b != null) (byBox['${b['Id']}'] ??= []).add(d);
          }
          byBox.removeWhere((_, l) => l.length < 2);
          final inBox = {for (final l in byBox.values) ...l.map((d) => d.id)};
          final movies = allMovies.where((d) => !inBox.contains(d.id)).toList();
          final bySeries = <String, List<Dl>>{};
          for (final d in done.where((d) => d.isEpisode)) {
            (bySeries['${d.item['SeriesId'] ?? d.series}'] ??= []).add(d);
          }
          for (final l in bySeries.values) {
            l.sort((a, b) {
              final s = a.season.compareTo(b.season);
              return s != 0 ? s : a.index.compareTo(b.index);
            });
          }
          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: sideSlivers([
              const CupertinoSliverNavigationBar(
                largeTitle: T('İndirilenler', style: TextStyle(color: Color(0xFFF5F5F7))),
                backgroundColor: Color(0xCC0B0B0D),
                border: null,
                automaticallyImplyLeading: false,
              ),
              if (dl.list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(32, 0, 32, 120),
                    child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                            color: Color(0xFFFFFFFF).withAlpha(18), shape: BoxShape.circle, border: Border.all(color: Color(0xFFFFFFFF).withAlpha(30))),
                        child: const Icon(CupertinoIcons.arrow_down, size: 44, color: Color(0xFFF5F5F7)),
                      ),
                      const SizedBox(height: 18),
                      const T('Henüz indirilen yok', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      const T('Bir filmin ya da bölümün sayfasındaki indirme düğmesine bas; internet yokken buradan izlersin.',
                          textAlign: TextAlign.center, style: TextStyle(color: _muted, height: 1.4)),
                    ]),
                  ),
                )
              else ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 6, pad, 0),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 12, 12, 10),
                      decoration: BoxDecoration(
                        color: Color(0xFFFFFFFF).withAlpha(18),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Color(0xFFFFFFFF).withAlpha(20)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        T('${tf('{n} içerik', {'n': done.length})} · ${fmtBytes(dl.usedBytes)}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        Row(children: [
                          const Expanded(child: T('İzleyince sil', style: TextStyle(fontSize: 15))),
                          CupertinoSwitch(
                            value: dl.autoDelete,
                            activeColor: const Color(0xFF34C759),
                            onChanged: (v) {
                              HapticFeedback.selectionClick();
                              dl.autoDelete = v;
                            },
                          ),
                        ]),
                      ]),
                    ),
                  ),
                ),
                if (active.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Builder(builder: (c) {
                      final nf = dl.failedCount();
                      return _sec('İNDİRİLİYOR', pad,
                          action: nf > 0 ? (nf == 1 ? 'Yeniden dene' : tf('Hepsini yeniden dene ({n})', {'n': nf})) : null,
                          onAction: () => _retry(c));
                    }),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: SliverList.separated(
                      itemCount: active.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (c, i) => _ActiveTile(active[i]),
                    ),
                  ),
                ],
                if (bySeries.isNotEmpty) ...[
                  SliverToBoxAdapter(child: _sec('DİZİLER', pad)),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: SliverList.separated(
                      itemCount: bySeries.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (c, i) {
                        final e = bySeries.entries.elementAt(i);
                        return _SeriesCard(e.key, e.value);
                      },
                    ),
                  ),
                ],
                if (byBox.isNotEmpty) ...[
                  SliverToBoxAdapter(child: _sec('KOLEKSİYONLAR', pad)),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: SliverList.separated(
                      itemCount: byBox.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (c, i) {
                        final e = byBox.entries.elementAt(i);
                        return _BoxCard(e.key, e.value);
                      },
                    ),
                  ),
                ],
                if (movies.isNotEmpty) ...[
                  SliverToBoxAdapter(child: _sec('FİLMLER', pad)),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    sliver: SliverList.separated(
                      itemCount: movies.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 12),
                      itemBuilder: (c, i) => _DoneTile(movies[i]),
                    ),
                  ),
                ],
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 130)),
            ]),
          );
        },
      ),
    ));
  }
}

/// İnen / sıradaki / duran / hatalı
class _ActiveTile extends StatelessWidget {
  final Dl d;
  const _ActiveTile(this.d);

  @override
  Widget build(BuildContext context) {
    final dl = Downloads.I;
    final title = d.isEpisode ? '${d.series} · ${epMark({'ParentIndexNumber': d.season, 'IndexNumber': d.index})}' : d.name;
    final run = d.state == DlState.running || d.state == DlState.queued;
    final failed = d.state == DlState.failed;
    return Pressable(
      onTap: () => dlActions(context, d),
      child: Row(children: [
        _thumb(dl.abs(d.wide)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearBar(
                value: d.state == DlState.queued || (d.state == DlState.running && d.total == 0) ? null : d.frac,
                minHeight: 4,
                color: failed ? const Color(0xFFFF6B6B) : kBlue,
                backgroundColor: Color(0xFFFFFFFF).withAlpha(38),
              ),
            ),
            const SizedBox(height: 6),
            T(
              d.state == DlState.running ? '${_status(d)} · ${tx('Kilitliyken de sürer')}' : _status(d),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: failed ? const Color(0xFFFF8A8A) : _muted),
            ),
          ]),
        ),
        const SizedBox(width: 10),
        run
            ? _circle(CupertinoIcons.pause_fill, 'Duraklat', () => dl.pause(d))
            : _circle(CupertinoIcons.arrow_clockwise, 'Devam et', () => dl.resume(d)),
      ]),
    );
  }
}

/// Bitmiş film ya da bölüm satırı
class _DoneTile extends StatelessWidget {
  final Dl d;
  const _DoneTile(this.d);

  @override
  Widget build(BuildContext context) {
    final run = ((d.item['RunTimeTicks'] as num?) ?? 0);
    final prog = run > 0 && !d.watched ? (d.posTicks / run).clamp(0, 1).toDouble() : 0.0;
    final title = d.isEpisode ? '${d.index}. ${d.name}' : d.name;
    return Pressable(
      onTap: () => openPlayer(context, d.item),
      onLongPress: () => dlActions(context, d),
      child: Row(children: [
        _thumb(Downloads.I.abs(d.wide), prog: prog),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 3),
            T(_status(d), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: _muted)),
          ]),
        ),
        const SizedBox(width: 10),
        _circle(CupertinoIcons.play_fill, 'Oynat', () => openPlayer(context, d.item), white: true),
      ]),
    );
  }
}

/// DİZİLER: dizi başına tek kart → bölümler sayfası
class _SeriesCard extends StatelessWidget {
  final String sid;
  final List<Dl> eps;
  const _SeriesCard(this.sid, this.eps);

  @override
  Widget build(BuildContext context) {
    final f = eps.first;
    final size = eps.fold<int>(0, (a, d) => a + d.got);
    final poster = eps.map((d) => d.poster).firstWhere((p) => p != null, orElse: () => null);
    return Pressable(
      onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => _SeriesDlPage(sid, f.series))),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Color(0xFFFFFFFF).withAlpha(13), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          _thumb(Downloads.I.abs(poster), w: 52, h: 78, r: 8),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.series, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              T('${tf('{n} bölüm', {'n': eps.length})} · ${fmtBytes(size)}', style: const TextStyle(fontSize: 12, color: _muted)),
            ]),
          ),
          const Icon(CupertinoIcons.chevron_right, color: _muted),
        ]),
      ),
    );
  }
}

/// İndirilmiş filmlerden oluşan bir koleksiyon (seri); internetsiz açılır.
class _BoxCard extends StatelessWidget {
  final String bid;
  final List<Dl> films;
  const _BoxCard(this.bid, this.films);

  String get name => '${(films.first.item['_box'] as Map?)?['Name'] ?? 'Koleksiyon'}';

  @override
  Widget build(BuildContext context) {
    final size = films.fold<int>(0, (a, d) => a + d.got);
    final posters = films.map((d) => d.poster).whereType<String>().take(3).toList();
    return Pressable(
      onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => _BoxDlPage(bid, name))),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: Color(0xFFFFFFFF).withAlpha(13), borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          // üst üste duran afişler
          SizedBox(
            width: 52 + 14.0 * (posters.length - 1).clamp(0, 2),
            height: 78,
            child: Stack(children: [
              for (var i = posters.length - 1; i >= 0; i--)
                Positioned(left: 14.0 * i, child: _thumb(Downloads.I.abs(posters[i]), w: 52, h: 78, r: 8)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              T(name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              T('${tf('{n} film', {'n': films.length})} · ${fmtBytes(size)}', style: const TextStyle(fontSize: 12, color: _muted)),
            ]),
          ),
          const Icon(CupertinoIcons.chevron_right, color: _muted),
        ]),
      ),
    );
  }
}

class _BoxDlPage extends StatelessWidget {
  final String bid, name;
  const _BoxDlPage(this.bid, this.name);

  @override
  Widget build(BuildContext context) {
    const pad = 16.0;
    return Readable(child: CupertinoPageScaffold(
      backgroundColor: kBg,
      child: ListenableBuilder(
        listenable: Downloads.I,
        builder: (context, _) {
          final films = Downloads.I.list
              .where((d) => !d.isEpisode && d.state == DlState.done && '${(d.item['_box'] as Map?)?['Id']}' == bid)
              .toList()
            ..sort((a, b) => '${a.item['PremiereDate'] ?? a.item['ProductionYear'] ?? ''}'
                .compareTo('${b.item['PremiereDate'] ?? b.item['ProductionYear'] ?? ''}'));
          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: sideSlivers([
              CupertinoSliverNavigationBar(
                largeTitle: T(name, style: const TextStyle(color: Color(0xFFF5F5F7))),
                previousPageTitle: tx('İndirilenler'),
                backgroundColor: const Color(0xCC0B0B0D),
                border: null,
              ),
              if (films.isEmpty)
                const SliverFillRemaining(
                    hasScrollBody: false, child: Center(child: T('Bu koleksiyondan indirilen film kalmadı.', style: TextStyle(color: _muted)))),
              SliverToBoxAdapter(child: _sec('ÇIKIŞ SIRASIYLA', pad)),
              SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: pad),
                sliver: SliverList.separated(
                  itemCount: films.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (c, i) => _DoneTile(films[i]),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 130)),
            ]),
          );
        },
      ),
    ));
  }
}

class _SeriesDlPage extends StatelessWidget {
  final String sid, name;
  const _SeriesDlPage(this.sid, this.name);

  @override
  Widget build(BuildContext context) {
    const pad = 16.0;
    return Readable(child: CupertinoPageScaffold(
      backgroundColor: kBg,
      child: ListenableBuilder(
        listenable: Downloads.I,
        builder: (context, _) {
          final eps = Downloads.I.list
              .where((d) =>
                  d.isEpisode &&
                  (d.state == DlState.done || d.state == DlState.failed) &&
                  '${d.item['SeriesId'] ?? d.series}' == sid)
              .toList()
            ..sort((a, b) {
              final s = a.season.compareTo(b.season);
              return s != 0 ? s : a.index.compareTo(b.index);
            });
          final seasons = <num, List<Dl>>{};
          for (final d in eps) {
            (seasons[d.season] ??= []).add(d);
          }
          return CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: sideSlivers([
              CupertinoSliverNavigationBar(
                largeTitle: T(name, style: const TextStyle(color: Color(0xFFF5F5F7))),
                previousPageTitle: tx('İndirilenler'),
                backgroundColor: const Color(0xCC0B0B0D),
                border: null,
              ),
              if (eps.isEmpty)
                const SliverFillRemaining(
                    hasScrollBody: false, child: Center(child: T('Bu dizinin indirilen bölümü kalmadı.', style: TextStyle(color: _muted)))),
              if (Downloads.I.failedCount(seriesId: sid) > 1 && seasons.length > 1)
                SliverToBoxAdapter(
                  child: Builder(
                    builder: (c) => _sec('İNDİRİLEMEYENLER', pad,
                        action: tf('Dizinin hepsini yeniden dene ({n})', {'n': Downloads.I.failedCount(seriesId: sid)}),
                        onAction: () => _retry(c, seriesId: sid)),
                  ),
                ),
              for (final e in seasons.entries) ...[
                SliverToBoxAdapter(
                  child: Builder(builder: (c) {
                    final nf = e.value.where((d) => d.state == DlState.failed).length;
                    return _sec(e.key == 0 ? 'ÖZEL' : tf('SEZON {n}', {'n': e.key}), pad,
                        action: nf > 0 ? (nf == 1 ? 'Yeniden dene' : tf('Yeniden dene ({n})', {'n': nf})) : null,
                        onAction: () => _retry(c, seriesId: sid, season: e.key));
                  }),
                ),
                SliverPadding(
                  padding: EdgeInsets.symmetric(horizontal: pad),
                  sliver: SliverList.separated(
                    itemCount: e.value.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (c, i) => e.value[i].state == DlState.done ? _DoneTile(e.value[i]) : _ActiveTile(e.value[i]),
                  ),
                ),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 130)),
            ]),
          );
        },
      ),
    ));
  }
}
