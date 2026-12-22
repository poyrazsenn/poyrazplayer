import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';

import 'api.dart';
import 'nav.dart';
import 'push.dart' show navKey;
import 'util.dart';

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
  bool _playerOpen = false;
  final _info = StreamController<String>.broadcast();

  /// "Ayşe katıldı" gibi kısa bilgiler (oynatıcıda şerit olarak)
  Stream<String> get info => _info.stream;

  Api get _a => Api.I;

  // ───────── bağlantı ─────────

  Future<void> _connect() async {
    if (_ws != null) return;
    final base = _a.url.replaceFirst(RegExp(r'^http'), 'ws');
    final ws = await WebSocket.connect('$base/socket?api_key=${_a.token}&deviceId=${Uri.encodeComponent(_a.deviceId)}')
        .timeout(const Duration(seconds: 10));
    _ws = ws;
    ws.listen(_onMsg, onDone: _closed, onError: (_) => _closed(), cancelOnError: true);
    _keep = Timer.periodic(const Duration(seconds: 25), (_) => _send('KeepAlive'));
    await _syncClock();
    _clock = Timer.periodic(const Duration(seconds: 60), (_) => _syncClock());
  }

  void _closed() {
    _keep?.cancel();
    _clock?.cancel();
    _ws = null;
    // odadaysak yeniden bağlan
    if (active) {
      Future.delayed(const Duration(seconds: 2), () async {
        try {
          await _connect();
        } catch (_) {}
      });
    }
  }

  void _send(String type, [Object? data]) {
    try {
      _ws?.add(jsonEncode({'MessageType': type, if (data != null) 'Data': data}));
    } catch (_) {}
  }

  /// Sunucu saatiyle aradaki fark (NTP benzeri)
  Future<void> _syncClock() async {
    try {
      final t0 = DateTime.now().toUtc();
      final r = await _a.get('/GetUtcTime');
      final t3 = DateTime.now().toUtc();
      final t1 = DateTime.parse('${r['RequestReceptionTime']}').toUtc();
      final t2 = DateTime.parse('${r['ResponseTransmissionTime']}').toUtc();
      _offset = Duration(microseconds: ((t1.difference(t0).inMicroseconds + t2.difference(t3).inMicroseconds) / 2).round());
      final ping = t3.difference(t0).inMilliseconds;
      unawaited(_a.post('/SyncPlay/Ping', {'Ping': ping}).catchError((_) {}));
    } catch (_) {}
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
        if (data is Map) {
          group.value = Map<String, dynamic>.from(data);
          participants.value = ((data['Participants'] as List?) ?? const []).map((e) => '$e').toList();
        }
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
    playlistItemId = '${list[i]['PlaylistItemId']}';
    final changed = itemId != this.itemId;
    this.itemId = itemId;
    final start = (q['StartPositionTicks'] as num?)?.toInt() ?? 0;
    if (!_playerOpen || changed) _openPlayer(itemId, start);
  }

  Future<void> _openPlayer(String id, int startTicks) async {
    final ctx = navKey.currentContext;
    if (ctx == null) return;
    try {
      final it = await _a.get('/Users/${_a.uid}/Items/$id') as Map;
      final item = Map<String, dynamic>.from(it);
      // odadaki konumdan başla
      item['UserData'] = {...((item['UserData'] as Map?) ?? const {}), 'PlaybackPositionTicks': startTicks};
      if (_playerOpen) navKey.currentState?.pop();
      final c = navKey.currentContext;
      if (c != null && c.mounted) unawaited(openPlayer(c, item));
    } catch (_) {}
  }

  void _reset() {
    group.value = null;
    participants.value = const [];
    itemId = '';
    playlistItemId = '';
    _keep?.cancel();
    _clock?.cancel();
    try {
      _ws?.close();
    } catch (_) {}
    _ws = null;
  }

  // ───────── oda işlemleri ─────────

  /// Açık odalar
  Future<List<J>> rooms() async {
    final r = await _a.get('/SyncPlay/List');
    return (r is List ? r : const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  /// Bu yapımla oda aç (kaldığı yerden), oynatıcıyı aç
  Future<void> create(J it) async {
    await _connect();
    final name = tf('{n} ile izle', {'n': _a.name});
    await _a.post('/SyncPlay/New', {'GroupName': name});
    // GroupJoined gelsin
    for (var i = 0; i < 30 && !active; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    final pos = (it['UserData']?['PlaybackPositionTicks'] as num?)?.toInt() ?? 0;
    await _a.post('/SyncPlay/SetNewQueue', {
      'PlayingQueue': ['${it['Id']}'],
      'PlayingItemPosition': 0,
      'StartPositionTicks': pos,
    });
  }

  Future<void> join(String groupId) async {
    await _connect();
    await _a.post('/SyncPlay/Join', {'GroupId': groupId});
  }

  Future<void> leave() async {
    try {
      await _a.post('/SyncPlay/Leave');
    } catch (_) {}
    _reset();
  }

  // ───────── oynatıcıdan ─────────

  void playerOpened() => _playerOpen = true;

  /// Oynatıcı kapandı: odadan çık
  void playerClosed() {
    _playerOpen = false;
    if (active) unawaited(leave());
  }

  Future<void> requestPause() => _a.post('/SyncPlay/Pause').catchError((_) {});
  Future<void> requestUnpause() => _a.post('/SyncPlay/Unpause').catchError((_) {});
  Future<void> requestSeek(int ticks) => _a.post('/SyncPlay/Seek', {'PositionTicks': ticks}).catchError((_) {});

  Future<void> ready(int ticks, bool playing) => _a.post('/SyncPlay/Ready', {
        'When': _iso(serverNow()),
        'PositionTicks': ticks,
        'IsPlaying': playing,
        'PlaylistItemId': playlistItemId,
      }).catchError((_) {});

  Future<void> buffering(int ticks, bool playing) => _a.post('/SyncPlay/Buffering', {
        'When': _iso(serverNow()),
        'PositionTicks': ticks,
        'IsPlaying': playing,
        'PlaylistItemId': playlistItemId,
      }).catchError((_) {});
}
