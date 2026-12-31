import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'discover.dart' show posterUrl;
import 'nav.dart';
import 'util.dart';
import 'widgets.dart';
import 'l10n.dart';

/// 4.0 bildirim merkezi (beta 2): sunucuya yeni eklenenler.
/// Okundu bilgisi Jellyfin'deki ortak ayarlarda durur; iPhone'da okunan iPad'de de okunmuş olur.
class Notes {
  Notes._();
  static final I = Notes._();

  /// Listedeki bildirimler (yeniden eskiye) ve okunmamış sayısı
  final items = ValueNotifier<List<Note>>([]);
  final unread = ValueNotifier<int>(0);
  DateTime? _at;
  Timer? _timer;
  String _who = ''; // listedekiler hangi hesabın

  void start() {
    _timer ??= Timer.periodic(const Duration(minutes: 15), (_) => refresh());
    refresh();
  }

  DateTime get seen {
    final v = Api.I.notesSeen;
    // ilk kez: son 2 günü yeni say
    return v ?? DateTime.now().subtract(const Duration(days: 2));
  }

  Future<void> refresh({bool force = false}) async {
    final api = Api.I, who = '${Api.I.url}|${Api.I.uid}';
    if (who != _who) {
      // profil değişti: öncekinin bildirimleri görünmesin, yenileri hemen gelsin
      _who = who;
      _at = null;
      items.value = [];
      unread.value = 0;
    }
    if (!force && _at != null && DateTime.now().difference(_at!).inMinutes < 2) return;
    if (api.uid.isEmpty || api.token.isEmpty) return;
    _at = DateTime.now();
    final messages = _messages();
    try {
      // Jellyfin eklenme tarihine göre süzemez (öyle bir ayarı yok, gönderilse de yok sayar): son 120 dosya gelir,
      // eskiler aşağıda ayıklanır. Yoksa bütün kütüphane "Sunucuna eklendi" diye sıralanıyordu.
      final r = await api.items('/Users/${api.uid}/Items?Recursive=true&IncludeItemTypes=Movie,Episode'
          '&SortBy=DateCreated&SortOrder=Descending&Limit=120'
          '&Fields=DateCreated,SeriesPrimaryImageTag,ParentIndexNumber,IndexNumber&EnableUserData=false');
      if (who != _who) return; // istek sürerken profil değişti
      final hidden = api.notesHidden;
      final out = <Note>[];
      final bySeries = <String, Note>{};
      for (final j in r) {
        final at = DateTime.tryParse('${j['DateCreated']}')?.toLocal();
        if (at == null || !isRecent(at)) continue;
        if (j['Type'] == 'Episode' && j['SeriesId'] != null) {
          // aynı gün aynı diziye eklenen bölümler tek satır
          final key = '${j['SeriesId']}|${at.year}-${at.month}-${at.day}';
          final n = bySeries[key];
          if (n != null) {
            n.episodes.add(j);
            continue;
          }
          final nn = Note(key, j, at)..episodes.add(j);
          bySeries[key] = nn;
          out.add(nn);
        } else {
          out.add(Note('${j['Id']}', j, at));
        }
      }
      out.addAll(await messages);
      if (who != _who) return;
      out.sort((a, b) => b.at.compareTo(a.at));
      final list = out.where((n) => !hidden.contains(n.id)).take(60).toList();
      items.value = list;
      unread.value = list.where((n) => n.at.isAfter(seen)).length;
    } catch (_) {
      if (who == _who) _at = null; // ulaşılamadı: 2 dakika bekleme
    }
  }

  /// Yöneticinin yazdığı mesajlar ("Mutlu yıllar!"): Poyraz Tema 1.16+; eskisinde ya da eklenti yoksa boş
  Future<List<Note>> _messages() async {
    try {
      final r = await Api.I.get('/PoyrazTema/Message/Mine');
      return [
        if (r is List)
          for (final m in r)
            if (m is Map && DateTime.tryParse('${m['At']}') != null)
              Note('msg-${m['Id']}', {'Type': 'Message', 'Name': m['Title'], 'Body': m['Body']}, DateTime.parse('${m['At']}').toLocal()),
      ];
    } catch (_) {
      return [];
    }
  }

  void markAllRead() {
    Api.I.notesSeen = DateTime.now();
    unread.value = 0;
    items.value = [...items.value];
  }

  void hide(Note n) {
    Api.I.notesHidden = {...Api.I.notesHidden, n.id};
    items.value = items.value.where((x) => x.id != n.id).toList();
    unread.value = items.value.where((x) => x.at.isAfter(seen)).length;
  }
}

class Note {
  final String id;
  final J item;
  final DateTime at;
  final List<J> episodes = [];
  Note(this.id, this.item, this.at);

  bool get isEpisode => item['Type'] == 'Episode';
  bool get isMessage => item['Type'] == 'Message';
  String get title => isEpisode ? '${item['SeriesName'] ?? ''}' : '${item['Name'] ?? ''}';
  String get line {
    if (isMessage) return '${item['Body'] ?? ''}';
    if (!isEpisode) return 'Sunucuna eklendi';
    if (episodes.length > 1) return tf('{n} yeni bölüm eklendi', {'n': episodes.length});
    final s = item['ParentIndexNumber'], e = item['IndexNumber'];
    return '${tx('Yeni bölüm')}${s != null && e != null ? ': ${epMark(item)}' : ''} · ${item['Name'] ?? ''}';
  }

  String? get image {
    if (isMessage) return null;
    if (isEpisode && item['SeriesId'] != null && item['SeriesPrimaryImageTag'] != null) {
      return '${Api.I.url}/Items/${item['SeriesId']}/Images/Primary?tag=${item['SeriesPrimaryImageTag']}&maxWidth=200&quality=85';
    }
    return posterUrl(item, w: 200);
  }

  J get target => isEpisode ? {'Id': item['SeriesId'], 'Type': 'Series', 'Name': item['SeriesName']} : item;
}

/// Ana sayfa ve iPad üst çubuğundaki zil; okunmamış varsa turuncu sayı
class BellButton extends StatelessWidget {
  final double size;
  const BellButton({super.key, this.size = 38});
  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: Notes.I.unread,
      builder: (_, n, __) => Semantics(
        button: true,
        label: n > 0 ? '${tx('Bildirimler')}, ${tf('{n} okunmamış', {'n': n})}' : tx('Bildirimler'),
        child: Pressable(
          haptic: true,
          onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const NotificationsScreen())),
          child: SizedBox(
            width: size + 6,
            height: size + 6,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
              Glass(
                radius: size / 2,
                child: SizedBox(
                  width: size,
                  height: size,
                  child: Icon(n > 0 ? CupertinoIcons.bell_fill : CupertinoIcons.bell, size: size * .5, color: const Color(0xFFF5F5F7)),
                ),
              ),
              if (n > 0)
                Positioned(
                  right: -1,
                  top: -1,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: kAccent, borderRadius: BorderRadius.circular(9), border: Border.all(color: kBg, width: 1.5)),
                    child: T(n > 99 ? '99+' : '$n', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF0B0B0D))),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final DateTime seenAtOpen = Notes.I.seen;

  @override
  void initState() {
    super.initState();
    Notes.I.refresh(force: true);
    // ekran açılınca okundu sayılır; "yeni" vurgusu bu ziyarette kalır
    WidgetsBinding.instance.addPostFrameCallback((_) => Notes.I.markAllRead());
  }

  String _group(DateTime d) {
    final diff = dayDiff(DateTime.now(), d);
    if (diff <= 0) return 'Bugün';
    if (diff == 1) return 'Dün';
    if (diff < 7) return 'Bu hafta';
    return 'Daha önce';
  }

  String _time(DateTime d) {
    final m = DateTime.now().difference(d).inMinutes;
    if (m < 1) return 'şimdi';
    if (m < 60) return '$m ${tx('dk')}';
    if (m < 60 * 24) return '${m ~/ 60} ${tx('sa')}';
    return '${d.day} ${tx(kTrMonths[d.month - 1]).substring(0, 3)}';
  }

  @override
  Widget build(BuildContext context) {
    const pad = 16.0;
    return Readable(child: CupertinoPageScaffold(
      backgroundColor: kBg,
      child: ValueListenableBuilder<List<Note>>(
        valueListenable: Notes.I.items,
        builder: (_, list, __) {
          final rows = <Widget>[];
          String? last;
          for (final n in list) {
            final g = _group(n.at);
            if (g != last) {
              rows.add(Padding(
                padding: EdgeInsets.fromLTRB(pad, rows.isEmpty ? 4 : 22, pad, 8),
                child: T(g, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, letterSpacing: -.3)),
              ));
              last = g;
            }
            rows.add(_row(n, pad));
          }
          return CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
            slivers: sideSlivers([
              CupertinoSliverNavigationBar(
                largeTitle: const T('Bildirimler', style: TextStyle(color: Color(0xFFF5F5F7))),
                backgroundColor: const Color(0xCC0B0B0D),
                border: null,
                previousPageTitle: 'Geri',
              ),
              CupertinoSliverRefreshControl(onRefresh: () => Notes.I.refresh(force: true)),
              if (list.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(CupertinoIcons.bell, size: 44, color: Color(0x59F5F5F7)),
                        SizedBox(height: 12),
                        T('Yeni bir şey yok', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                        SizedBox(height: 6),
                        T('Sunucuna film ya da bölüm eklendiğinde burada görünür.',
                            textAlign: TextAlign.center, style: TextStyle(color: Color(0x8CF5F5F7))),
                      ]),
                    ),
                  ),
                )
              else
                SliverList(delegate: SliverChildListDelegate([...rows, const SizedBox(height: 120)])),
            ]),
          );
        },
      ),
    ));
  }

  Widget _row(Note n, double pad) {
    final isNew = n.at.isAfter(seenAtOpen);
    final img = n.image;
    return Dismissible(
      key: ValueKey(n.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: const Color(0xFFFF453A),
        child: const Icon(CupertinoIcons.trash, color: Color(0xFFFFFFFF)),
      ),
      onDismissed: (_) {
        HapticFeedback.lightImpact();
        Notes.I.hide(n);
      },
      child: Pressable(
        onTap: n.isMessage ? null : () => openItem(context, n.target),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad, vertical: 8),
          child: Row(children: [
            SizedBox(
              width: 10,
              child: isNew
                  ? Container(width: 8, height: 8, decoration: BoxDecoration(color: kAccent, shape: BoxShape.circle))
                  : null,
            ),
            const SizedBox(width: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: n.isMessage
                  ? Container(width: 54, height: 54, color: kCard, child: Icon(CupertinoIcons.envelope_fill, size: 24, color: kAccent))
                  : SizedBox(width: 54, height: 80, child: img != null ? netImg(img) : Container(color: kCard)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(n.title, maxLines: n.isMessage ? 3 : 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                if (n.isMessage)
                  Text(n.line, style: const TextStyle(fontSize: 14, height: 1.35, color: Color(0xB3F5F5F7)))
                else
                  T(n.line, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, color: Color(0xB3F5F5F7))),
              ]),
            ),
            const SizedBox(width: 8),
            T(_time(n.at), style: const TextStyle(fontSize: 13, color: Color(0x73F5F5F7))),
          ]),
        ),
      ),
    );
  }
}
