import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform, visibleForTesting;
import 'package:flutter/services.dart';

import 'api.dart';

/// Televizyondaki oynatmanın durumu
class CastState {
  final Duration pos, dur;
  final bool playing, buffering, external, ready;
  const CastState(this.pos, this.dur, {this.playing = false, this.buffering = false, this.external = false, this.ready = false});
}

/// AirPlay (yalnızca iPhone ve iPad). Televizyon seçilince film iOS'un kendi oynatıcısıyla, sunucunun HLS akışından oynar:
/// görüntü ve ses uygunsa olduğu gibi paketlenir, değilse sunucu dönüştürür. Apple TV akışı sunucudan kendisi çeker.
class AirPlay {
  AirPlay._();
  static final I = AirPlay._();
  static const _ch = MethodChannel('poyraz_airplay'), _ev = EventChannel('poyraz_airplay/events');

  static bool get supported => defaultTargetPlatform == TargetPlatform.iOS;

  /// Benzetim denemesi: iPhone benzetiminde AirPlay yok, film AVPlayer'da yerelde oynar
  @visibleForTesting
  static bool local = false;

  /// Seçili AirPlay aygıtının adı; yoksa null
  final route = ValueNotifier<String?>(null);
  final _state = StreamController<CastState>.broadcast();
  final _ended = StreamController<void>.broadcast();
  final _error = StreamController<String>.broadcast();
  Stream<CastState> get state => _state.stream;
  Stream<void> get ended => _ended.stream;
  Stream<String> get errors => _error.stream;
  StreamSubscription? _sub;

  void listen() {
    if (!supported || _sub != null) return;
    _sub = _ev.receiveBroadcastStream().listen((e) {
      final m = e as Map;
      switch (m['type']) {
        case 'route':
          if (!local) route.value = m['on'] == true ? '${m['name']}' : null;
        case 'state':
          _state.add(CastState(Duration(milliseconds: m['pos'] as int), Duration(milliseconds: m['dur'] as int),
              playing: m['playing'] == true, buffering: m['buffering'] == true, external: local || m['external'] == true, ready: m['ready'] == true));
        case 'ended':
          _ended.add(null);
        case 'error':
          _error.add('${m['msg']}');
      }
    }, onError: (_) {});
  }

  Future<void> start(String url, Duration at, {bool sub = false}) =>
      _ch.invokeMethod('start', {'url': url, 'pos': at.inMilliseconds, 'sub': sub});
  Future<void> play() => _ch.invokeMethod('play');
  Future<void> pause() => _ch.invokeMethod('pause');
  Future<void> seek(Duration t) => _ch.invokeMethod('seek', {'pos': t.inMilliseconds});
  Future<String> why() async => '${await _ch.invokeMethod('why')}';
  Future<Map> info() async => await _ch.invokeMethod('info') as Map;
  Future<void> stop() async {
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
  }

  /// Apple'ın oynatıcısının açabildikleri. HEVC ve Dolby (AC3/EAC3) dönüştürülmeden geçer; DTS ve TrueHD ses AAC'ye
  /// çevrilir; metin altyazı akışın içinde gider, resim altyazı (PGS) görüntüye gömülür.
  /// [safe]: her televizyonun açtığı biçim (H.264 + AAC), ilk deneme açılmazsa
  static Map<String, Object> profile({bool safe = false}) => {
    'Name': 'Poyraz AirPlay',
    'MaxStreamingBitrate': safe ? 20000000 : 120000000,
    'DirectPlayProfiles': <Object>[],
    'TranscodingProfiles': [
      {
        'Type': 'Video',
        'Context': 'Streaming',
        'Protocol': 'hls',
        'Container': 'mp4',
        'VideoCodec': safe ? 'h264' : 'hevc,h264',
        'AudioCodec': safe ? 'aac' : 'eac3,ac3,aac',
        'MaxAudioChannels': '6',
        'MinSegments': 2,
        'BreakOnNonKeyFrames': false,
      }
    ],
    // HDR türleri bildirilir: sunucu listeyi doğru etiketler (PQ/HLG), H.264'e çevirirken renkleri SDR'a indirir
    'CodecProfiles': [
      for (final (codec, range) in const [
        ('hevc', 'SDR|HDR10|HDR10Plus|HLG|DOVI|DOVIWithHDR10|DOVIWithHDR10Plus|DOVIWithHLG|DOVIWithSDR|DOVIWithEL|DOVIWithELHDR10Plus'),
        ('h264', 'SDR'),
      ])
        {
          'Type': 'Video',
          'Codec': codec,
          'Conditions': [
            {'Condition': 'EqualsAny', 'Property': 'VideoRangeType', 'Value': range, 'IsRequired': false}
          ],
        },
    ],
    'SubtitleProfiles': [
      {'Format': 'vtt', 'Method': 'Hls'},
      {'Format': 'pgssub', 'Method': 'Encode'},
      {'Format': 'dvdsub', 'Method': 'Encode'},
      {'Format': 'dvbsub', 'Method': 'Encode'},
    ],
  };

  /// Sunucudan akış adresi: (adres, oturum kimliği, altyazı akışın içinde mi)
  static Future<(String, String, bool)?> stream(String id, String msId, {int? audio, int? sub, bool safe = false}) async {
    final api = Api.I;
    final r = await api.post('/Items/$id/PlaybackInfo?UserId=${api.uid}', {
      'UserId': api.uid,
      'MediaSourceId': msId,
      if (audio != null) 'AudioStreamIndex': audio,
      'SubtitleStreamIndex': sub ?? -1,
      'MaxStreamingBitrate': safe ? 20000000 : 120000000,
      'EnableDirectPlay': false,
      'EnableDirectStream': true,
      'EnableTranscoding': true,
      'AllowVideoStreamCopy': true,
      'AllowAudioStreamCopy': true,
      'AutoOpenLiveStream': false,
      'DeviceProfile': profile(safe: safe),
    });
    final list = (r is Map ? r['MediaSources'] as List? : null) ?? const [];
    if (list.isEmpty) return null;
    final u = (list.first as Map)['TranscodingUrl'];
    if (u == null) return null;
    return ('${api.url}$u', '${r['PlaySessionId'] ?? ''}', sub != null && '$u'.contains('SubtitleMethod=Hls'));
  }
}

/// iOS'un cihaz seçicisini açan düğme (Apple'ın kendi simgesiyle)
class AirPlayButton extends StatelessWidget {
  final double size;
  const AirPlayButton({super.key, this.size = 38});
  @override
  Widget build(BuildContext context) => SizedBox(width: size, height: size, child: const UiKitView(viewType: 'poyraz_airplay/button'));
}
