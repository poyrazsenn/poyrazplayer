import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'l10n.dart';
import 'util.dart';
import 'widgets.dart';

/// Uzaktan kumanda: aynı hesapla açık başka bir Jellyfin cihazını (TV uygulaması, web, Jellyfin Media Player…)
/// telefondan yönet. Jellyfin'in oturum uç noktalarını kullanır; sunucuda ek bir şey gerekmez.
class Remote {
  static Api get _a => Api.I;

  /// Yönetilebilen oturumlar (bu cihaz hariç), son 30 dakikada etkin olanlar
  static Future<List<J>> sessions() async {
    final r = await _a.get('/Sessions?ControllableByUserId=${_a.uid}&ActiveWithinSeconds=1800');
    final l = (r is List ? r : const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    return l
        .where((s) => s['DeviceId'] != _a.deviceId && s['SupportsRemoteControl'] == true && s['Client'] != 'Poyraz Player')
        .toList();
  }

  static Future<J?> session(String id) async => (await sessions()).where((s) => s['Id'] == id).firstOrNull;

  static Future<void> playing(String sid, String cmd, [String q = '']) => _a.post('/Sessions/$sid/Playing/$cmd$q');

  static Future<void> general(String sid, String name, [Map<String, String> args = const {}]) =>
      _a.post('/Sessions/$sid/Command', {'Name': name, 'Arguments': args});

  /// Öğeyi o cihazda oynat (kaldığı yerden)
  static Future<void> play(String sid, J it) {
    final pos = (it['UserData']?['PlaybackPositionTicks'] as num?)?.toInt() ?? 0;
    return _a.post('/Sessions/$sid/Playing?playCommand=PlayNow&itemIds=${it['Id']}${pos > 0 ? '&startPositionTicks=$pos' : ''}');
  }

  static String deviceName(J s) => '${s['DeviceName'] ?? s['Client'] ?? ''}';
  static String clientName(J s) => '${s['Client'] ?? ''}';

  static IconData icon(J s) {
    final t = '${s['Client']} ${s['DeviceName']}'.toLowerCase();
    if (t.contains('tv') || t.contains('android tv') || t.contains('fire') || t.contains('roku') || t.contains('kodi')) {
      return CupertinoIcons.tv;
    }
    if (t.contains('ipad') || t.contains('tablet')) return CupertinoIcons.device_laptop;
    if (t.contains('iphone') || t.contains('android')) return CupertinoIcons.device_phone_portrait;
    return CupertinoIcons.desktopcomputer;
  }
}

/// Detay sayfasından: cihaz seç, öğeyi orada oynat, kumandayı aç
Future<void> playOnDevice(BuildContext context, J it) async {
  List<J> list;
  try {
    list = await Remote.sessions();
  } catch (_) {
    if (context.mounted) iosToast(context, 'Cihazlar alınamadı.');
    return;
  }
  if (!context.mounted) return;
  if (list.isEmpty) {
    await showCupertinoDialog<void>(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: const T('Açık cihaz yok'),
        content: const T('TV\'de ya da bilgisayarda Jellyfin\'i aynı hesapla aç; burada görünür.'),
        actions: [CupertinoDialogAction(onPressed: () => Navigator.pop(c), child: const T('Tamam'))],
      ),
    );
    return;
  }
  final s = await showCupertinoModalPopup<J>(
    context: context,
    builder: (c) => CupertinoActionSheet(
      title: const T('Cihazda oynat'),
      actions: [
        for (final s in list)
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(c, s),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Remote.icon(s), size: 20),
              const SizedBox(width: 8),
              Text(Remote.deviceName(s)),
            ]),
          ),
      ],
      cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
    ),
  );
  if (s == null || !context.mounted) return;
  try {
    await Remote.play('${s['Id']}', it);
  } catch (_) {
    if (context.mounted) iosToast(context, 'Cihaza gönderilemedi.');
    return;
  }
  if (context.mounted) {
    await Navigator.of(context).push(CupertinoPageRoute(builder: (_) => RemoteControlScreen(sessionId: '${s['Id']}')));
  }
}

/// Ayarlar → Uzaktan kumanda: açık cihazların listesi
class RemoteScreen extends StatefulWidget {
  const RemoteScreen({super.key});
  @override
  State<RemoteScreen> createState() => _RemoteScreenState();
}

class _RemoteScreenState extends State<RemoteScreen> {
  List<J>? list;
  String err = '';
  Timer? t;

  @override
  void initState() {
    super.initState();
    _load();
    t = Timer.periodic(const Duration(seconds: 5), (_) => _load());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final l = await Remote.sessions();
      if (mounted) setState(() => list = l);
    } catch (_) {
      if (mounted && list == null) setState(() => err = tx('Cihazlar alınamadı.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = list;
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      navigationBar: const CupertinoNavigationBar(middle: T('Uzaktan kumanda'), previousPageTitle: 'Geri', border: null),
      child: SafeArea(
        child: l == null
            ? (err.isNotEmpty ? Center(child: Text(err)) : const Center(child: CupertinoActivityIndicator()))
            : l.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(CupertinoIcons.tv, size: 44, color: Color(0x66F5F5F7)),
                        SizedBox(height: 14),
                        T('Açık cihaz yok', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        SizedBox(height: 6),
                        T('TV\'de ya da bilgisayarda Jellyfin\'i aynı hesapla aç; burada görünür.',
                            textAlign: TextAlign.center, style: TextStyle(color: Color(0x99F5F5F7), height: 1.4)),
                      ]),
                    ),
                  )
                : ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
                    for (final s in l)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Pressable(
                          onTap: () => Navigator.of(context)
                              .push(CupertinoPageRoute(builder: (_) => RemoteControlScreen(sessionId: '${s['Id']}'))),
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: BorderRadius.circular(16)),
                            child: Row(children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(12)),
                                child: Icon(Remote.icon(s), color: kAccent),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(Remote.deviceName(s), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                                  const SizedBox(height: 2),
                                  Text(
                                    s['NowPlayingItem'] != null
                                        ? '${tx('Oynatılıyor')}: ${_title(s['NowPlayingItem'] as Map)}'
                                        : Remote.clientName(s),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 13, color: Color(0x99F5F5F7)),
                                  ),
                                ]),
                              ),
                              const Icon(CupertinoIcons.chevron_right, size: 18, color: Color(0x66F5F5F7)),
                            ]),
                          ),
                        ),
                      ),
                  ]),
      ),
    );
  }
}

String _title(Map it) => it['Type'] == 'Episode'
    ? '${it['SeriesName'] ?? ''} · S${it['ParentIndexNumber'] ?? '?'} B${it['IndexNumber'] ?? '?'}'
    : '${it['Name'] ?? ''}';

/// Bir cihazın kumandası: ne oynadığı, oynat/duraklat, sarma, ses ve altyazı, ses seviyesi
class RemoteControlScreen extends StatefulWidget {
  final String sessionId;
  const RemoteControlScreen({super.key, required this.sessionId});
  @override
  State<RemoteControlScreen> createState() => _RemoteControlScreenState();
}

class _RemoteControlScreenState extends State<RemoteControlScreen> {
  J? s;
  bool gone = false;
  Timer? t;
  double? drag; // sürüklenen konum (0..1)
  String? streamsFor;
  List<J> streams = [];

  String get sid => widget.sessionId;
  J? get np => (s?['NowPlayingItem'] as Map?)?.cast<String, dynamic>();
  J get ps => ((s?['PlayState'] as Map?) ?? const {}).cast<String, dynamic>();

  @override
  void initState() {
    super.initState();
    _poll();
    t = Timer.periodic(const Duration(milliseconds: 1500), (_) => _poll());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    try {
      final x = await Remote.session(sid);
      if (!mounted) return;
      setState(() {
        s = x ?? s;
        gone = x == null;
      });
      final id = np?['Id'];
      if (id != null && id != streamsFor) {
        streamsFor = '$id';
        final it = await Api.I.get('/Users/${Api.I.uid}/Items/$id');
        final ms = ((it is Map ? it['MediaStreams'] : null) as List?) ?? const [];
        if (mounted) setState(() => streams = ms.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList());
      }
    } catch (_) {}
  }

  Future<void> _do(Future<void> Function() f) async {
    HapticFeedback.selectionClick();
    try {
      await f();
    } catch (_) {
      if (mounted) iosToast(context, 'Komut gönderilemedi.');
    }
    Future.delayed(const Duration(milliseconds: 400), _poll);
  }

  int get _pos => (ps['PositionTicks'] as num?)?.toInt() ?? 0;
  int get _len => (np?['RunTimeTicks'] as num?)?.toInt() ?? 0;

  void _seekBy(int seconds) {
    final to = (_pos + seconds * 10000000).clamp(0, _len > 0 ? _len : 1 << 62);
    _do(() => Remote.playing(sid, 'Seek', '?seekPositionTicks=$to'));
  }

  String _clock(int ticks) {
    final s = ticks ~/ 10000000;
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    String two(int v) => v.toString().padLeft(2, '0');
    return h > 0 ? '$h:${two(m)}:${two(sec)}' : '$m:${two(sec)}';
  }

  Future<void> _pickStream(String type) async {
    final list = streams.where((m) => m['Type'] == type).toList();
    final cur = (type == 'Audio' ? ps['AudioStreamIndex'] : ps['SubtitleStreamIndex']) as num?;
    final pick = await showCupertinoModalPopup<int>(
      context: context,
      builder: (c) => CupertinoActionSheet(
        title: T(type == 'Audio' ? 'Ses' : 'Altyazı'),
        actions: [
          if (type == 'Subtitle')
            CupertinoActionSheetAction(
              isDefaultAction: cur == null || cur == -1,
              onPressed: () => Navigator.pop(c, -1),
              child: const T('Kapalı'),
            ),
          for (final m in list)
            CupertinoActionSheetAction(
              isDefaultAction: cur == m['Index'],
              onPressed: () => Navigator.pop(c, (m['Index'] as num).toInt()),
              child: Text('${m['DisplayTitle'] ?? m['Language'] ?? m['Index']}', textAlign: TextAlign.center),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
      ),
    );
    if (pick == null) return;
    await _do(() => Remote.general(sid, type == 'Audio' ? 'SetAudioStreamIndex' : 'SetSubtitleStreamIndex', {'Index': '$pick'}));
  }

  Widget _btn(IconData i, String label, VoidCallback onTap, {double size = 56, double icon = 26, bool fill = false}) => Semantics(
        button: true,
        label: label,
        child: Pressable(
          onTap: onTap,
          child: Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: fill ? kAccent : const Color(0x14FFFFFF), shape: BoxShape.circle),
            child: Icon(i, size: icon, color: fill ? const Color(0xFF0B0B0D) : const Color(0xFFF5F5F7)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final x = s;
    final it = np;
    final paused = ps['IsPaused'] == true;
    final muted = ps['IsMuted'] == true;
    final frac = drag ?? (_len > 0 ? (_pos / _len).clamp(0.0, 1.0) : 0.0);
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      navigationBar: CupertinoNavigationBar(
        middle: Text(x != null ? Remote.deviceName(x) : tx('Uzaktan kumanda')),
        previousPageTitle: tx('Geri'),
        border: null,
      ),
      child: SafeArea(
        child: x == null
            ? Center(child: gone ? const T('Cihaz artık açık değil.') : const CupertinoActivityIndicator())
            : ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 40), children: [
                if (gone)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: T('Cihaz artık açık değil.', textAlign: TextAlign.center, style: TextStyle(color: Color(0xFFFF6961))),
                  ),
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: it == null
                        ? Container(
                            color: const Color(0x12FFFFFF),
                            alignment: Alignment.center,
                            child: Icon(Remote.icon(x), size: 48, color: const Color(0x66F5F5F7)),
                          )
                        : netImg(backdrop(it, w: 1000)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(it == null ? tx('Şu an bir şey oynamıyor') : _title(it),
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(it == null ? tx('Detay sayfasındaki "Cihazda oynat" ile buraya gönderebilirsin.') : '${it['Name'] ?? ''}',
                    textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0x99F5F5F7))),
                if (it != null) ...[
                  const SizedBox(height: 18),
                  CupertinoSlider(
                    value: frac.toDouble(),
                    activeColor: kAccent,
                    onChanged: _len > 0 ? (v) => setState(() => drag = v) : null,
                    onChangeEnd: (v) {
                      final to = (v * _len).round();
                      setState(() => drag = null);
                      _do(() => Remote.playing(sid, 'Seek', '?seekPositionTicks=$to'));
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(children: [
                      Text(_clock(drag != null ? (drag! * _len).round() : _pos),
                          style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7), fontFeatures: [FontFeature.tabularFigures()])),
                      const Spacer(),
                      Text('-${_clock(_len - (drag != null ? (drag! * _len).round() : _pos))}',
                          style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7), fontFeatures: [FontFeature.tabularFigures()])),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                    _btn(CupertinoIcons.backward_end_fill, 'Önceki', () => _do(() => Remote.playing(sid, 'PreviousTrack')), size: 48, icon: 20),
                    _btn(CupertinoIcons.gobackward_10, '10 sn geri', () => _seekBy(-10)),
                    _btn(paused ? CupertinoIcons.play_fill : CupertinoIcons.pause_fill, paused ? 'Oynat' : 'Duraklat',
                        () => _do(() => Remote.playing(sid, paused ? 'Unpause' : 'Pause')),
                        size: 76, icon: 34, fill: true),
                    _btn(CupertinoIcons.goforward_30, '30 sn ileri', () => _seekBy(30)),
                    _btn(CupertinoIcons.forward_end_fill, 'Sonraki', () => _do(() => Remote.playing(sid, 'NextTrack')), size: 48, icon: 20),
                  ]),
                  const SizedBox(height: 24),
                  Row(children: [
                    Expanded(
                      child: PillButton('Ses', icon: CupertinoIcons.waveform, height: 46, onTap: () => _pickStream('Audio')),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PillButton('Altyazı', icon: CupertinoIcons.captions_bubble, height: 46, onTap: () => _pickStream('Subtitle')),
                    ),
                  ]),
                ],
                const SizedBox(height: 24),
                Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                  _btn(CupertinoIcons.speaker_1_fill, 'Sesi kıs', () => _do(() => Remote.general(sid, 'VolumeDown')), size: 52, icon: 22),
                  _btn(muted ? CupertinoIcons.speaker_slash_fill : CupertinoIcons.speaker_fill, muted ? 'Sesi aç' : 'Sessiz',
                      () => _do(() => Remote.general(sid, 'ToggleMute')), size: 52, icon: 22),
                  _btn(CupertinoIcons.speaker_3_fill, 'Sesi aç', () => _do(() => Remote.general(sid, 'VolumeUp')), size: 52, icon: 22),
                  if (it != null) _btn(CupertinoIcons.stop_fill, 'Durdur', () => _do(() => Remote.playing(sid, 'Stop')), size: 52, icon: 22),
                ]),
              ]),
      ),
    );
  }
}
