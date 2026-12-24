import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';

import 'api.dart';
import 'downloads.dart';
import 'l10n.dart';
import 'util.dart';

/// Hesaptaki diğer Poyraz Player cihazları ve onlara gönderilen indirmeler.
///
/// Her cihaz kendini Jellyfin'deki "poyraz" ayarlarına `dv_<cihaz>` olarak yazar (tür, son açılış).
/// Başka bir cihaza indirme göndermek, onun `dq_<cihaz>` sırasına öğe eklemektir; o cihaz açılınca
/// (ya da öne gelince) sırasını alıp kendi indirmelerine ekler ve sırayı boşaltır. Sunucuda Poyraz Tema
/// varsa cihaza "indirme isteği" bildirimi de gider.
class MyDevices {
  MyDevices._();
  static final I = MyDevices._();

  /// Başka cihazdan gelip bu cihazda sıraya eklenen indirme sayısı (bilgi şeridi için)
  final incoming = ValueNotifier<int>(0);
  bool _started = false;
  bool _checking = false;

  String get dev => Api.I.deviceId.length > 12 ? Api.I.deviceId.substring(0, 12) : Api.I.deviceId;
  static const _dp = '/DisplayPreferences/poyraz?client=poyraz';

  bool get _tablet {
    final v = WidgetsBinding.instance.platformDispatcher.views.first;
    return v.physicalSize.shortestSide / v.devicePixelRatio > 600;
  }

  Future<Map<String, dynamic>> _prefs() async {
    final d = await Api.I.get('$_dp&userId=${Api.I.uid}');
    return Map<String, dynamic>.from(((d is Map ? d['CustomPrefs'] : null) as Map?) ?? const {});
  }

  Future<void> start() async {
    if (Api.I.token.isEmpty) return;
    if (!_started) {
      _started = true;
      resumeBus.addListener(check);
    }
    await _announce();
    await check();
    others().ignore(); // "İndir" sayfası hazır bulsun
  }

  /// Bu cihazı listeye yaz (6 saatte bir yeter)
  Future<void> _announce() async {
    final p = Api.I.prefs;
    final at = p.getInt('dv_at') ?? 0;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - at < 6 * 3600 * 1000 && p.getString('dv_uid') == Api.I.uid) return;
    await Api.I.setCustomPref('dv_$dev', jsonEncode({'m': _tablet ? 'iPad' : 'iPhone', 't': now}));
    await p.setInt('dv_at', now);
    await p.setString('dv_uid', Api.I.uid);
  }

  List<({String key, String name, DateTime seen})>? _others;
  DateTime _othersAt = DateTime(2000);
  String _othersWho = '';

  /// Hesaptaki diğer cihazlar (son 60 günde açılmış), en son açılan önce. 10 dakika saklanır:
  /// "İndir"e basınca sayfa sunucuyu beklemesin.
  Future<List<({String key, String name, DateTime seen})>> others() async {
    final who = '${Api.I.url}|${Api.I.uid}';
    final c = _others;
    if (c != null && _othersWho == who && DateTime.now().difference(_othersAt).inMinutes < 10) return c;
    final l = await _readOthers();
    _others = l;
    _othersWho = who;
    _othersAt = DateTime.now();
    return l;
  }

  Future<List<({String key, String name, DateTime seen})>> _readOthers() async {
    final cp = await _prefs();
    final out = <({String key, String model, DateTime seen})>[];
    final limit = DateTime.now().subtract(const Duration(days: 60));
    cp.forEach((k, v) {
      if (!k.startsWith('dv_') || k == 'dv_$dev') return;
      try {
        final m = jsonDecode('$v') as Map;
        final seen = DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt());
        if (seen.isBefore(limit)) return;
        out.add((key: k.substring(3), model: '${m['m'] ?? 'iPhone'}', seen: seen));
      } catch (_) {}
    });
    out.sort((a, b) => b.seen.compareTo(a.seen));
    // aynı türden birden çok cihaz: "iPad", "iPad 2"
    final count = <String, int>{};
    return [
      for (final d in out)
        (key: d.key, name: () {
          final n = (count[d.model] ?? 0) + 1;
          count[d.model] = n;
          return n == 1 ? d.model : '${d.model} $n';
        }(), seen: d.seen),
    ];
  }

  /// Seçilen cihazların indirme sırasına ekle
  Future<void> sendTo(List<String> devs, List<J> items, String quality) async {
    if (devs.isEmpty || items.isEmpty) return;
    final cp = await _prefs();
    for (final d in devs) {
      List<dynamic> q;
      try {
        q = jsonDecode('${cp['dq_$d'] ?? '[]'}') as List;
      } catch (_) {
        q = [];
      }
      final have = q.map((e) => '${(e as Map)['i']}').toSet();
      for (final it in items) {
        if (have.contains('${it['Id']}')) continue;
        q.add({'i': '${it['Id']}', 'q': quality, 'n': _short(it)});
      }
      if (q.length > 200) q = q.sublist(q.length - 200);
      await Api.I.setCustomPref('dq_$d', jsonEncode(q));
    }
  }

  static String _short(J it) => it['Type'] == 'Episode'
      ? '${it['SeriesName'] ?? ''} · ${epMark(it)}'
      : '${it['Name'] ?? ''}';

  /// Bu cihaza gönderilenleri al, indirmelere ekle, sırayı boşalt
  Future<void> check() async {
    if (_checking || Api.I.token.isEmpty) return;
    _checking = true;
    try {
      final cp = await _prefs();
      final raw = cp['dq_$dev'];
      if (raw == null || '$raw'.isEmpty || '$raw' == '[]') return;
      final q = (jsonDecode('$raw') as List).cast<Map>();
      final byQ = <String, List<String>>{};
      for (final e in q) {
        byQ.putIfAbsent('${e['q'] ?? 'orig'}', () => []).add('${e['i']}');
      }
      var n = 0;
      for (final entry in byQ.entries) {
        for (var i = 0; i < entry.value.length; i += 40) {
          final ids = entry.value.skip(i).take(40).join(',');
          final items = await Api.I.items('/Users/${Api.I.uid}/Items?Ids=$ids&Fields=$kFields,MediaSources');
          final fresh = items.where((it) => Downloads.I.of('${it['Id']}') == null).toList();
          if (fresh.isNotEmpty) {
            Downloads.I.add(fresh, entry.key, remember: false);
            n += fresh.length;
          }
        }
      }
      await Api.I.setCustomPref('dq_$dev', null);
      if (n > 0) incoming.value = n;
    } catch (_) {
    } finally {
      _checking = false;
    }
  }
}
