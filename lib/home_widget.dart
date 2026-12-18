import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:http/http.dart' as http;
import 'package:poyraz_widget/poyraz_widget.dart';

import 'api.dart';
import 'detail.dart';
import 'l10n.dart';

/// Ana ekran widget'ı: "İzlemeye devam et" listesini ve küçük görselleri ortak klasöre (App Group) yazar.
/// Widget yalnızca bu dosyaları okur; sunucuya kendisi bağlanmaz, anahtar görmez.
class HomeWidgetData {
  HomeWidgetData._();
  static final I = HomeWidgetData._();

  String _last = '';
  bool _busy = false;

  /// Ana sayfa yüklenince çağrılır. Liste değişmediyse bir şey yapmaz.
  Future<void> update(List<J> resume) async {
    if (_busy) return;
    final items = resume.take(4).toList();
    final sig = '${L.lang}|${items.map((e) => '${e['Id']}:${(e['UserData']?['PlayedPercentage'] as num?)?.round()}').join(',')}';
    if (sig == _last) return;
    _busy = true;
    try {
      final dir = await PoyrazWidget.dir();
      if (dir == null) return;
      final api = Api.I;
      final keep = <String>{'widget.json'};
      final out = <Map<String, dynamic>>[];
      for (final it in items) {
        final id = '${it['Id']}';
        final ep = it['Type'] == 'Episode';
        final sid = '${it['SeriesId'] ?? id}';
        // dikey afiş: film → kendi, bölüm → dizinin; yatay: arka plan görseli
        final poster = await _save(dir, '${id}_p.jpg', api.image(ep ? sid : id, 'Primary', w: 300));
        final bdId = ep ? '${it['ParentBackdropItemId'] ?? sid}' : id;
        final hasBd = ep || ((it['BackdropImageTags'] as List?) ?? const []).isNotEmpty;
        final backdrop = hasBd ? await _save(dir, '${id}_b.jpg', api.image(bdId, 'Backdrop', w: 600)) : null;
        if (poster != null) keep.add(poster);
        if (backdrop != null) keep.add(backdrop);
        final s = it['ParentIndexNumber'], e = it['IndexNumber'];
        final sub = ep
            ? [if (s != null && e != null) tf('S{s}:B{e}', {'s': s, 'e': e}), if (it['Name'] != null) '${it['Name']}'].join(' · ')
            : (it['ProductionYear'] != null ? '${it['ProductionYear']}' : null);
        out.add({
          'id': id,
          'title': ep ? '${it['SeriesName'] ?? it['Name'] ?? ''}' : '${it['Name'] ?? ''}',
          'sub': sub,
          'p': (((it['UserData']?['PlayedPercentage']) as num?)?.toDouble() ?? 0) / 100,
          'poster': poster,
          'backdrop': backdrop,
          'url': ep
              ? 'poyrazplayer://open/item/$sid?season=${s ?? ''}'
              : 'poyrazplayer://open/item/$id',
        });
      }
      final data = {
        'title': tx('İzlemeye devam et'),
        'empty': tx('Yarım kalan bir şey yok. Bir film ya da bölüm başlatınca burada görünür.'),
        'items': out,
      };
      await File('$dir/widget.json').writeAsString(jsonEncode(data));
      // artık listede olmayanların görsellerini sil
      for (final f in Directory(dir).listSync().whereType<File>()) {
        final n = f.uri.pathSegments.last;
        if (!keep.contains(n)) {
          try {
            f.deleteSync();
          } catch (_) {}
        }
      }
      await PoyrazWidget.reload();
      _last = sig;
    } catch (_) {
      // widget olmadan da uygulama çalışır
    } finally {
      _busy = false;
    }
  }

  /// Çıkış yapınca: widget başka hesabın içeriğini göstermesin
  Future<void> clear() async {
    _last = '';
    final dir = await PoyrazWidget.dir();
    if (dir == null) return;
    try {
      for (final f in Directory(dir).listSync().whereType<File>()) {
        f.deleteSync();
      }
    } catch (_) {}
    await PoyrazWidget.reload();
  }

  Future<String?> _save(String dir, String name, String url) async {
    final f = File('$dir/$name');
    try {
      if (f.existsSync() && DateTime.now().difference(f.lastModifiedSync()).inDays < 3) return name;
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 15));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty || r.bodyBytes.length > 2 * 1024 * 1024) return f.existsSync() ? name : null;
      await f.writeAsBytes(r.bodyBytes);
      return name;
    } catch (_) {
      return f.existsSync() ? name : null;
    }
  }
}

/// Widget'tan gelen bağlantı: poyrazplayer://open/item/<id>[?season=N] ya da poyrazplayer://open/home.
/// Flutter derin bağlantıyı rota adı olarak verir (bazı sürümlerde tam adres, bazılarında yalnızca yol).
Route<dynamic>? widgetRoute(RouteSettings s) {
  final name = s.name ?? '';
  final u = Uri.tryParse(name);
  if (u == null) return null;
  final seg = [if (u.host.isNotEmpty) u.host, ...u.pathSegments];
  final i = seg.indexOf('item');
  if (i < 0 || i + 1 >= seg.length) return null; // ana sayfa ya da bilinmeyen: onUnknownRoute (hiçbir şey açma)
  final id = seg[i + 1];
  if (!RegExp(r'^[0-9a-fA-F-]{32,36}$').hasMatch(id)) return null;
  final season = num.tryParse(u.queryParameters['season'] ?? '');
  return CupertinoPageRoute(settings: s, builder: (_) => DetailScreen(id: id, season: season));
}
