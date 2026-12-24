import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'api.dart';
import 'nav.dart';
import 'push.dart' show navKey;
import 'l10n.dart';

/// Birlikte izle: Jellyfin SyncPlay. Bir oda açılır, aynı sunucudaki başka kullanıcılar katılır;
/// oynat, duraklat ve sarma odadaki herkeste aynı anda olur. Komutlar sunucunun WebSocket'inden
/// gelir; "When" sunucu saatine göredir, bu yüzden sunucu saatiyle aradaki fark ölçülür.
class SyncCmd {
  final String command; // Unpause, Pause, Seek, Stop
  final DateTime when; // yerel saate çevrilmiş
  final int positionTicks;
  final String playlistItemId;
  SyncCmd(this.command, this.when, this.positionTicks, this.playlistItemId);
}

class SyncPlay {
  SyncPlay._();
  static final I = SyncPlay._();

  /// Odadaysak oda bilgisi (GroupId, GroupName, Participants…)
  final group = ValueNotifier<J?>(null);
  final participants = ValueNotifier<List<String>>(const []);
  final _cmds = StreamController<SyncCmd>.broadcast();
  Stream<SyncCmd> get commands => _cmds.stream;

  /// Odadaki çalma sırasındaki şu anki öğe
  String playlistItemId = '';
  String itemId = '';
  bool get active => group.value != null;

  WebSocket? _ws;
  Timer? _keep, _clock;
  Duration _offset = Duration.zero; // sunucu - yerel
  Object? _player; // açık oynatıcı ekranı
  bool _pushing = false; // oynatıcı açılıyor, ekranı daha kaydolmadı
  int _seq = 0;
  int _retries = 0;

  /// Odayı bu cihaz mı açtı (bölüm bitince sonrakine geçişi yalnızca o ister)
  bool host = false;

  final _loads = StreamController<(J, int)>.broadcast();

  /// Oda başka bir yapıma geçti: açık oynatıcı bunu (şu konumdan) yüklesin
  Stream<(J, int)> get loads => _loads.stream;
  final _info = StreamController<String>.broadcast();

  /// "Ayşe katıldı" gibi kısa bilgiler (oynatıcıda şerit olarak)
  Stream<String> get info => _info.stream;

  Api get _a => Api.I;

  // ───────── bağlantı ─────────

  Future<void> _connect() async {
    if (_ws != null) return;
    final base = _a.url.replaceFirst(RegExp(r'^http'), 'ws');
    // Kimlik diğer isteklerle aynı başlıkla gider ki sunucu ikisini aynı oturum saysın.
    // (Eski "api_key" sorgu adı yeni Jellyfin'de kapalı; geçerli ad "ApiKey".)
    final ws = await WebSocket.connect(
      '$base/socket?ApiKey=${_a.token}&deviceId=${Uri.encodeComponent(_a.deviceId)}',
      headers: {'Authorization': _a.headers['Authorization']!},
    ).timeout(const Duration(seconds: 10));
    _ws = ws;
    ws.listen(_onMsg, onDone: () => _closed(ws), onError: (_) => _closed(ws), cancelOnError: true);
    _keep = Timer.periodic(const Duration(seconds: 25), (_) => _send('KeepAlive'));
    _marks.clear();
    for (var i = 0; i < 4; i++) {
      if (!await _syncClock()) break;
    }
    if (!identical(_ws, ws)) throw const SocketException('bağlantı açılır açılmaz kapandı');
    _clock = Timer.periodic(const Duration(seconds: 60), (_) => _syncClock());
  }

  /// Son ölçümler: (gidiş dönüş, fark)
  final _marks = <(Duration, Duration)>[];

  void _closed(WebSocket ws) {
    if (!identical(ws, _ws)) return; // eski bağlantı
    _keep?.cancel();
    _clock?.cancel();
    _ws = null;
    if (active) _reconnect();
  }

  bool _reconnecting = false;

  /// Odadayken bağlantı koptu: yeniden bağlan ve odaya geri gir
  Future<void> _reconnect() async {
    if (_reconnecting) return;
    _reconnecting = true;
    try {
      await _rejoin();
    } finally {
      _reconnecting = false;
    }
  }

  Future<void> _rejoin() async {
    while (active && _ws == null) {
      if (++_retries > 5) {
        _info.add(tx('Odayla bağlantı koptu.'));
        _reset();
        return;
      }
      await Future.delayed(const Duration(seconds: 2));
      final id = group.value?['GroupId'];
      if (id == null || _ws != null) return;
      try {
        await _connect();
        await _a.post('/SyncPlay/Join', {'GroupId': id});
        _retries = 0;
      } catch (_) {
        // bağlandı ama odaya giremedi: açık kalan bağlantı "odadayım" sanılmasın, baştan dene
        _drop();
      }
    }
  }

  void _drop() {
    _keep?.cancel();
    _clock?.cancel();
    final ws = _ws;
    _ws = null;
    try {
      ws?.close();
    } catch (_) {}
  }

  void _send(String type, [Object? data]) {
    try {
      _ws?.add(jsonEncode({'MessageType': type, if (data != null) 'Data': data}));
    } catch (_) {}
  }

  /// Sunucu saatiyle aradaki fark (NTP benzeri). Ölçülemezse false.
  Future<bool> _syncClock() async {
    try {
      final t0 = DateTime.now().toUtc();
      final r = await _a.get('/GetUtcTime');
      final t3 = DateTime.now().toUtc();
      final t1 = DateTime.parse('${r['RequestReceptionTime']}').toUtc();
      final t2 = DateTime.parse('${r['ResponseTransmissionTime']}').toUtc();
      // Tek ölçüm mobil veride yüzlerce ms yanılabiliyor. Son 8 ölçümden en hızlı gidip geleni en doğrusudur.
      _marks.add((t3.difference(t0), Duration(microseconds: ((t1.difference(t0).inMicroseconds + t2.difference(t3).inMicroseconds) / 2).round())));
      if (_marks.length > 8) _marks.removeAt(0);
      _offset = _marks.reduce((a, b) => b.$1 < a.$1 ? b : a).$2;
      final ping = t3.difference(t0).inMilliseconds;
      unawaited(_a.post('/SyncPlay/Ping', {'Ping': ping}).catchError((_) => null));
      return true;
    } catch (_) {
      return false;
    }
  }

  DateTime serverNow() => DateTime.now().toUtc().add(_offset);
  DateTime _local(DateTime server) => server.subtract(_offset).toLocal();
  String _iso(DateTime t) => t.toUtc().toIso8601String();

  void _onMsg(dynamic raw) {
    Map m;
    try {
      m = jsonDecode('$raw') as Map;
    } catch (_) {
      return;
    }
    final type = m['MessageType'];
    final d = m['Data'];
    if (type == 'ForceKeepAlive') {
      _send('KeepAlive');
    } else if (type == 'SyncPlayCommand' && d is Map) {
      final when = DateTime.tryParse('${d['When']}');
      _cmds.add(SyncCmd('${d['Command']}', when == null ? DateTime.now() : _local(when),
          (d['PositionTicks'] as num?)?.toInt() ?? 0, '${d['PlaylistItemId'] ?? ''}'));
    } else if (type == 'SyncPlayGroupUpdate' && d is Map) {
      _onGroup(d);
    }
  }

  void _onGroup(Map d) {
    final t = d['Type'];
    final data = d['Data'];
    switch (t) {
      case 'GroupJoined':
        if (data is Map) _joined(data);
      case 'UserJoined':
        participants.value = {...participants.value, '$data'}.toList();
        _info.add(tf('{n} katıldı', {'n': '$data'}));
      case 'UserLeft':
        participants.value = participants.value.where((p) => p != '$data').toList();
        _info.add(tf('{n} ayrıldı', {'n': '$data'}));
      case 'GroupLeft':
      case 'NotInGroup':
      case 'GroupDoesNotExist':
        _reset();
      case 'LibraryAccessDenied':
        _info.add(tx('Odadaki biri bu yapıma erişemiyor.'));
      case 'PlayQueue':
        if (data is Map) _onQueue(data);
    }
  }

  void _onQueue(Map q) {
    final list = ((q['Playlist'] as List?) ?? const []).whereType<Map>().toList();
    final i = (q['PlayingItemIndex'] as num?)?.toInt() ?? 0;
    if (list.isEmpty || i < 0 || i >= list.length) return;
    final itemId = '${list[i]['ItemId']}'.replaceAll('-', '');
    final slot = '${list[i]['PlaylistItemId']}', same = slot == playlistItemId;
    playlistItemId = slot;
    final changed = itemId != this.itemId;
    this.itemId = itemId;
    final start = (q['StartPositionTicks'] as num?)?.toInt() ?? 0;
    // odadaki biri sıraya bir şey ekledi ya da tekrar/karışık ayarını değiştirdi: oynayan aynı, durdurup sarma
    if (_player != null && !changed && same && !const {'NewPlaylist', 'SetCurrentItem', 'null'}.contains('${q['Reason']}')) return;
    if (_player != null && !changed) {
      // aynı yapım, yeni sıra: konuma git ve yeniden hazır de
      _cmds.add(SyncCmd('Requeue', DateTime.now(), start, playlistItemId));
    } else if (changed || !_pushing) {
      unawaited(_show(itemId, start));
    }
  }

  /// Odadaki yapımı oynatıcıda aç; oynatıcı zaten açıksa içinde değiştir
  Future<void> _show(String id, int startTicks) async {
    final seq = ++_seq;
    try {
      final item = await _a.item(id);
      if (seq != _seq || !active) return;
      for (var i = 0; i < 30 && _pushing; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      if (seq != _seq || !active) return;
      if (_player != null) {
        _loads.add((item, startTicks));
        return;
      }
      final c = navKey.currentState?.overlay?.context;
      if (c == null || !c.mounted) return;
      _pushing = true;
      unawaited(openPlayer(c, {...item, '_syncTicks': startTicks}));
    } catch (_) {
      _pushing = false;
      if (seq == _seq && active && _player == null) await leave();
    }
  }

  void _reset() {
    group.value = null;
    participants.value = const [];
    itemId = '';
    playlistItemId = '';
    host = false;
    _pushing = false;
    _retries = 0;
    _seq++;
    _drop();
  }

  // ───────── oda işlemleri ─────────

  /// Açık odalar
  Future<List<J>> rooms() async {
    final r = await _a.get('/SyncPlay/List');
    return (r is List ? r : const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Bu yapımla oda aç (kaldığı yerden); oynatıcı odanın sırası gelince açılır
  Future<void> create(J it) async {
    try {
      await _connect();
      final g = await _a.post('/SyncPlay/New', {'GroupName': tf('{n} ile izle', {'n': _a.name})});
      // oda bilgisi hem yanıtta (yeni Jellyfin) hem bağlantıdan (GroupJoined) gelir
      if (g is Map && !active) _joined(g);
      for (var i = 0; i < 30 && !active; i++) {
        await Future.delayed(const Duration(milliseconds: 100));
      }
      if (!active) throw TimeoutException('GroupJoined');
      host = true;
      await setItem(it, (it['UserData']?['PlaybackPositionTicks'] as num?)?.toInt() ?? 0);
    } catch (_) {
      await leave();
      rethrow;
    }
  }

  void _joined(Map g) {
    group.value = Map<String, dynamic>.from(g);
    participants.value = ((g['Participants'] as List?) ?? const []).map((e) => '$e').toList();
  }

  /// Odadaki herkes bu yapıma geçsin
  Future<void> setItem(J it, int startTicks) => _a.post('/SyncPlay/SetNewQueue', {
        'PlayingQueue': ['${it['Id']}'],
        'PlayingItemPosition': 0,
        'StartPositionTicks': startTicks,
      });

  Future<void> join(String groupId) async {
    try {
      await _connect();
      await _a.post('/SyncPlay/Join', {'GroupId': groupId});
    } catch (_) {
      _reset();
      rethrow;
    }
  }

  Future<void> leave() async {
    try {
      await _a.post('/SyncPlay/Leave');
    } catch (_) {}
    _reset();
  }

  // ───────── oynatıcıdan ─────────

  void playerOpened(Object p) {
    _player = p;
    _pushing = false;
  }

  /// Oynatıcı kapandı: odadan çık
  void playerClosed(Object p) {
    if (!identical(_player, p)) return;
    _player = null;
    if (active) unawaited(leave());
  }

  Future<void> requestPause() => _a.post('/SyncPlay/Pause').catchError((_) => null);
  Future<void> requestUnpause() => _a.post('/SyncPlay/Unpause').catchError((_) => null);
  Future<void> requestSeek(int ticks) => _a.post('/SyncPlay/Seek', {'PositionTicks': ticks}).catchError((_) => null);

  Future<void> ready(int ticks, bool playing) => _a.post('/SyncPlay/Ready', {
        'When': _iso(serverNow()),
        'PositionTicks': ticks,
        'IsPlaying': playing,
        'PlaylistItemId': playlistItemId,
      }).catchError((_) => null);

  Future<void> buffering(int ticks, bool playing) => _a.post('/SyncPlay/Buffering', {
        'When': _iso(serverNow()),
        'PositionTicks': ticks,
        'IsPlaying': playing,
        'PlaylistItemId': playlistItemId,
      }).catchError((_) => null);
}
