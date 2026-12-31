import 'dart:async';
import 'dart:math';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_hdr/media_kit_hdr.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'api.dart';
import 'downloads.dart';
import 'hdr.dart';
import 'main.dart' show allowAppOrientations;
import 'syncplay.dart';
import 'tv.dart';
import 'tv_video.dart';
import 'util.dart';
import 'widgets.dart';
import 'l10n.dart';

class _Seg {
  final String type;
  final Duration a, b;
  bool done = false;
  _Seg(this.type, this.a, this.b);
}

const _lmap = {
  'tr': ['tur', 'tr'],
  'en': ['eng', 'en'],
  'fa': ['per', 'fas', 'fa'],
  'ar': ['ara', 'ar'],
  'de': ['ger', 'deu', 'de'],
  'fr': ['fre', 'fra', 'fr'],
  'es': ['spa', 'es'],
  'it': ['ita', 'it'],
  'pt': ['por', 'pt'],
  'ru': ['rus', 'ru'],
};

/// TV: açılan filmin ilk karesi (bkz. _firstFrame)
enum _First { ok, software, stuck }

class PlayerScreen extends StatefulWidget {
  final J item;
  final bool restart;
  const PlayerScreen({super.key, required this.item, this.restart = false});
  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

/// Oynatıcı: mpv (media_kit). MKV dahil dosyalar sunucuda dönüştürülmeden doğrudan oynar;
/// altyazı ve ses dosyanın kendi zamanlamasıyla gelir. Sadece resim altyazılar (PGS vb.)
/// için sunucu altyazıyı videoya gömer (HLS).
class _PlayerScreenState extends State<PlayerScreen> {
  final api = Api.I;
  static const _mpvLog = bool.fromEnvironment('MPVLOG'); // yalnızca deneme derlemesi
  AppLifecycleListener? _life; // yalnızca TV
  static Player _newPlayer() =>
      Player(configuration: PlayerConfiguration(bufferSize: 64 * 1024 * 1024, logLevel: _mpvLog ? MPVLogLevel.v : MPVLogLevel.error));
  late Player player = _newPlayer();
  final _pSubs = <StreamSubscription>[]; // oynatıcının kendi olayları (TV'de yol değişince oynatıcı yenilenir)
  // görüntünün çizildiği yer, ilk dosyada seçilir (bkz. _pickOutput): Flutter dokusu ya da HDR yüzeyi
  VideoController? vctl;
  HdrVideoController? hctl;
  Future<void>? _output;
  bool _hdrShown = false; // HDR yüzeyi görüntü verdi
  double headroom = 1; // ekranın şu an beyazın kaç katı parlayabildiği
  Timer? _hdrT, _hdrW;
  bool _hdrBusy = false;
  int hdrHeals = 0; // görüntü kaç kez yeniden açıldı (deneme bakar)
  int _hdrBad = 0;
  /// mpv'nin kullandığı çözücü: videotoolbox = donanım (az pil), boş/no = yazılım (çok pil)
  String hw = '';
  Object? _lastSeg;
  final List<StreamSubscription> subs = [];

  J? it, ms;
  Dl? loc; // indirilmiş dosyadan oynatılıyorsa
  J? tp; // trickplay bilgisi
  String tpW = '';
  Timer? cdT; // sonraki bölüm geri sayımı
  int cd = 0;
  String? cdOff; // geri sayımı iptal edilen bölüm
  // 3.0: bölüm şeridi, görüntü paneli, parlaklık
  bool epsOpen = false, viewOpen = false, tracksOpen = false, night = false, dragBright = false, hud = false, brightTouched = false;
  num? epsSeason;
  double? bright;
  Timer? hudT;
  final eq = <String, double>{'brightness': 0, 'contrast': 0, 'saturation': 0, 'gamma': 0};
  static const _eqNames = {'brightness': 'Parlaklık', 'contrast': 'Kontrast', 'saturation': 'Doygunluk', 'gamma': 'Gama'};
  String sid = '';
  bool transcode = false, burn = false, closed = false, ready = false;
  int? audioIdx, subIdx, defAudio;
  List<_Seg> segs = [];
  List<J> eps = [];
  J? nextEp;
  String err = '';
  bool ui = true, ended = false, showAge = false, dragging = false;
  double dragV = 0;
  Duration pos = Duration.zero, dur = Duration.zero, painted = Duration.zero;
  bool playing = false, buffering = true;
  Timer? hideT, repT, ageT;
  Duration subDelay = Duration.zero; // + geç, − erken
  Timer? _repeat; // zamanlama düğmesine basılı tutma
  String? shownCue;
  Offset tapAt = Offset.zero;
  double speed = 1;
  int openTok = 0;

  /// Jellyfin öğesi olmayan doğrudan video (ör. duyurunun sunucuya indirilmiş fragmanı):
  /// item['_url'] oynatılır; kaldığın yer, atlama noktaları, bölümler ve altyazı arama yok.
  bool get _ext => widget.item['_url'] != null;

  List<J> get streams =>
      ((ms?['MediaStreams'] as List?) ?? const []).map((e) => J.from(e as Map)).toList();

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations([DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    WakelockPlus.enable();
    if (kTv) {
      HardwareKeyboard.instance.addHandler(_anyKey);
      // ana ekran tuşuna basılınca film arkada çalmaya devam etmesin
      _life = AppLifecycleListener(
        onStateChange: (s) {
          if (_mpvLog) debugPrint('tuş yaşam=$s oynuyor=${player.state.playing} odak=${FocusManager.instance.primaryFocus}');
        },
        onHide: () {
          if (player.state.playing) _togglePlay();
        },
        // dönünce odak boşta kalabiliyor: orta tuş yine oynatsın
        onResume: () => Future.delayed(const Duration(milliseconds: 250), () {
          if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
          final f = FocusManager.instance.primaryFocus;
          if (f == null || f is FocusScopeNode) _root.requestFocus();
        }),
      );
    }
    if (_sync) {
      SyncPlay.I.playerOpened(this);
      subs.add(SyncPlay.I.commands.listen(_onSyncCmd));
      subs.add(SyncPlay.I.loads.listen((x) => _start(x.$1, syncTicks: x.$2)));
      subs.add(SyncPlay.I.info.listen((m) {
        if (!mounted) return;
        setState(() => syncNote = m);
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted && syncNote == m) setState(() => syncNote = null);
        });
      }));
    }
    if (kTv) {
      TvSurface.ref.addListener(_onSurface);
      _watchT = Timer.periodic(const Duration(seconds: 5), (_) => _watch());
    }
    _listenPlayer();
    _start(widget.item, restart: widget.restart, syncTicks: (widget.item['_syncTicks'] as num?)?.toInt());
  }

  void _listenPlayer() {
    if (_mpvLog) _pSubs.add(player.stream.log.listen((l) => debugPrint('mpv ${l.prefix} ${l.level}: ${l.text}')));
    _pSubs.addAll([
      player.stream.position.listen((p) {
        pos = p;
        _onPos();
      }),
      player.stream.duration.listen((d) => dur = d),
      player.stream.playing.listen((p) {
        if (p == playing) return;
        playing = p;
        if (p && hw.isEmpty) {
          Future.delayed(const Duration(seconds: 2), () async {
            try {
              if (kTv && !await _alive()) return;
              final v = await (player.platform as dynamic).getProperty('hwdec-current');
              if (mounted) setState(() => hw = '$v');
            } catch (_) {}
          });
        }
        if (ready) _report('/Progress');
        if (mounted) setState(() {});
        if (p) _armHide();
      }),
      player.stream.buffering.listen((b) {
        if (mounted) setState(() => buffering = b);
        _syncBuffer(b);
      }),
      player.stream.completed.listen((c) {
        if (c && ready && !ended) {
          ended = true;
          _onEnded();
        }
      }),
      player.stream.subtitle.listen((l) {
        final t = l.where((s) => s.trim().isNotEmpty).join('\n').trim();
        final v = t.isEmpty ? null : t;
        if (v != shownCue && mounted) setState(() => shownCue = v);
      }),
      player.stream.error.listen((e) {
        if (!mounted) return;
        // altyazı dosyası açılamadı: video sürsün, altyazı kapansın
        if (e.contains('/Subtitles/') || RegExp(r'\.(srt|ass|ssa|vtt|sup|sub)\b', caseSensitive: false).hasMatch(e) && !e.contains('/stream')) {
          _subFailed();
          return;
        }
        // TV: çipin çözemediği filmi motor işlemciyle, doğrudan yolun açamadığını _firstFrame öteki yolla açar
        if (kTv && RegExp(r'open codec|video chain|video_out|hwdec').hasMatch(e)) return;
        if (!ready && err.isEmpty) setState(() => err = '${tx('Video açılamadı.')}\n\n${_redact(e)}\n\n${_info()}');
      }),
    ]);
  }

  @override
  void dispose() {
    if (kTv) {
      HardwareKeyboard.instance.removeHandler(_anyKey);
      TvSurface.ref.removeListener(_onSurface);
      _statT?.cancel();
      _pathT?.cancel();
      _watchT?.cancel();
    }
    _life?.dispose();
    _scrubT?.cancel();
    _root.dispose();
    _panel.dispose();
    _strip.dispose();
    _capNode.dispose();
    _repeat?.cancel();
    hideT?.cancel();
    repT?.cancel();
    ageT?.cancel();
    cdT?.cancel();
    hudT?.cancel();
    _syncT?.cancel();
    _bufT?.cancel();
    _hdrT?.cancel();
    _hdrW?.cancel();
    if (brightTouched) ScreenBrightness().resetScreenBrightness().catchError((_) {});
    for (final s in [...subs, ..._pSubs]) {
      s.cancel();
    }
    if (!closed) _stopCurrent();
    SyncPlay.I.playerClosed(this);
    final h = hctl;
    if (h == null) {
      if (!_dead) player.dispose();
    } else {
      // HDR yüzeyi, oynatıcı kapanmadan önce çözülmeli
      Hdr.begin();
      h.detach().then((_) => player.dispose()).whenComplete(Hdr.settled);
    }
    if (kTv) TvSurface.close(this);
    WakelockPlus.disable();
    Downloads.I.cleanupWatched();
    Downloads.I.sync();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    allowAppOrientations();
    super.dispose();
  }

  void _onPos() {
    if (!mounted) return;
    // giriş / jenerik otomatik atla
    final s = _activeSeg();
    if (s != null && api.autoSkip && !s.done && ready) {
      s.done = true;
      // birlikte izlerken tek başına atlamak odayı koparır: yalnızca odayı açanın ayarı geçerli, herkes birlikte atlar
      if (!_sync || SyncPlay.I.host) _seekTo(s.b, exact: true);
    }
    _checkCountdown(s);
    // ekranı en fazla ~4 kez/sn yenile; kontroller gizliyken hiç yenileme (pil)
    if (dragging) return;
    final shown = ui || epsOpen || viewOpen || tracksOpen;
    if (!shown && identical(s, _lastSeg)) return;
    _lastSeg = s;
    if ((pos - painted).abs() >= const Duration(milliseconds: 250) || pos < painted) {
      painted = pos;
      setState(() {});
    }
  }

  // =================== akış ===================
  String _newSid() {
    final r = Random();
    return List.generate(16, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Bölüm değiştir: birlikte izlerken odadaki herkes geçer
  void _goTo(J ep, {bool restart = false}) {
    if (_sync) {
      final at = restart ? 0 : (ep['UserData']?['PlaybackPositionTicks'] as num?)?.toInt() ?? 0;
      SyncPlay.I.setItem(ep, at).catchError((_) {});
    } else {
      _start(ep, restart: restart);
    }
  }

  int _startTok = 0;

  Future<void> _start(J base, {bool restart = false, int? syncTicks}) async {
    // art arda iki seçim (ya da geri sayımla bitiş aynı anda): yalnızca sonuncusu açılsın
    final tok = ++_startTok;
    ended = true;
    await _stopCurrent();
    if (!mounted || tok != _startTok) return;
    cdT?.cancel();
    cdT = null;
    setState(() {
      tp = null;
      err = '';
      ended = false;
      segs = [];
      nextEp = null;
      buffering = true;
      pos = Duration.zero;
      dur = Duration.zero;
      burn = false;
      shownCue = null;
    });
    J full;
    final id0 = '${base['Id']}';
    loc = _ext ? null : Downloads.I.doneFor(id0);
    if (_ext) {
      full = base;
    } else if (loc != null) {
      // indirilmiş dosya: sunucuya hiç gitmeden oynar; internet varsa sadece kaldığın yeri sor
      full = Downloads.I.localItem(loc!);
      try {
        final srv = await api.item(id0).timeout(const Duration(seconds: 4));
        if (srv['UserData'] != null) full['UserData'] = srv['UserData'];
      } catch (_) {}
    } else {
      try {
        full = await api.item(id0);
      } catch (_) {
        full = base;
      }
    }
    if (!mounted || tok != _startTok) return;
    final sources = (full['MediaSources'] as List?) ?? const [];
    if (sources.isEmpty) {
      setState(() => err = 'Bu içerik oynatılamıyor (medya kaynağı yok).');
      return;
    }
    it = full;
    ms = J.from(sources.first as Map);
    sid = _newSid();
    final aud = streams.where((s) => s['Type'] == 'Audio').toList();
    defAudio = (ms!['DefaultAudioStreamIndex'] as num?)?.toInt() ??
        (aud.isNotEmpty ? (aud.first['Index'] as num).toInt() : null);
    audioIdx = defAudio;
    subIdx = _autoSub();
    final startAt = syncTicks != null
        ? Duration(microseconds: syncTicks ~/ 10)
        : restart ? Duration.zero : ticks((full['UserData'] as Map?)?['PlaybackPositionTicks'] ?? 0);
    if (!_ext) _setupTrickplay();
    await _open(startAt);
    if (_ext || !mounted || tok != _startTok) return;
    _loadSegments();
    _loadEpisodes();
    // Netflix/Disney+ tarzı yaş kartı
    ageT?.cancel();
    if (mounted) setState(() => showAge = true);
    ageT = Timer(const Duration(seconds: 8), () {
      if (mounted) setState(() => showAge = false);
    });
  }

  J? get _video {
    for (final s in streams) {
      if (s['Type'] == 'Video') return s;
    }
    return null;
  }

  /// Görüntünün nereye çizileceği ilk dosyada seçilir ve oynatıcı kapanana kadar değişmez:
  /// HDR film HDR yüzeyinde (iPhone, iOS 16+), gerisi Flutter dokusunda.
  Future<void> _pickOutput() async {
    final hdr = Hdr.on && !Hdr.broken && !transcode && loc?.quality != 'small' && Hdr.isHdr(_video);
    if (!hdr) return _useTexture();
    final h = HdrVideoController(player);
    subs.add(h.display.listen((d) => headroom = d.edrHeadroom, onError: (_) {}));
    await Hdr.begin();
    if (!mounted) return;
    setState(() => hctl = h); // yüzey ekranda olmadan bağlanamaz
    final r = await h.attach();
    if (!mounted) return; // film açılmadan kapatıldı
    if (r != HdrAttachResult.attached) {
      Hdr.broken = true;
      return _leaveHdr();
    }
    // Yüzey ekrana yerleşip boyut alsın: kare hattı en çok iki kare önden gider, dördüncü karede ilki çizilmiştir
    for (var i = 0; i < 4 && mounted && _front; i++) {
      await WidgetsBinding.instance.endOfFrame.timeout(const Duration(milliseconds: 250), onTimeout: () {});
    }
  }

  void _useTexture() {
    if (!mounted || vctl != null) return;
    setState(() => vctl =
        VideoController(player, configuration: const VideoControllerConfiguration(enableHardwareAcceleration: true)));
  }

  /// HDR yüzeyi açılamadı: film bildiğimiz görüntüyle sürer
  Future<void> _leaveHdr() async {
    Hdr.settled();
    _hdrW?.cancel();
    _hdrW = null;
    await hctl?.detach();
    if (!mounted) return;
    // HDR yüzeyinin açtığı ağır görüntü ayarları dokuda gerekmez (media_kit'in kendi değerleri)
    for (final (k, v) in const [('scale', 'bilinear'), ('dscale', 'bilinear'), ('dither', 'no'), ('correct-downscaling', 'no'),
        ('linear-downscaling', 'no'), ('sigmoid-upscaling', 'no'), ('hdr-compute-peak', 'no')]) {
      try {
        await (player.platform as dynamic).setProperty(k, v);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() => hctl = null);
    _useTexture();
  }

  bool get _front {
    final s = WidgetsBinding.instance.lifecycleState;
    return s != AppLifecycleState.hidden && s != AppLifecycleState.paused && s != AppLifecycleState.detached;
  }

  /// Görüntü HDR yüzeyine gelene kadar bekler. İlk kare, yüzey ekrana yerleşip boyut almadan gelirse mpv "0x0, gizli pencere"
  /// deyip görüntüyü bırakır (vid=no) ve kendisi bir daha denemez: ses sürer, ekran siyah kalır. Yerleşince yeniden açmak yeter.
  /// false: yüzey 3 saniyede de açılmadı, film bildiğimiz görüntüyle sürmeli.
  Future<bool> _hdrStart(HdrVideoController h, int tok) async {
    final w = Stopwatch()..start();
    // arkadayken görüntüyü yüzey kendisi kapatır, dönünce kendisi açar: karışma
    while (mounted && tok == openTok && _front) {
      if (await _mpvGet('vo-configured') == 'yes') return true;
      if (await _mpvGet('vid') == 'no') {
        if (w.elapsedMilliseconds > 3000) return false;
        await Future.delayed(const Duration(milliseconds: 100));
        if (!mounted || tok != openTok || !_front) return true;
        hdrHeals++;
        await h.setOption('vid', 'auto');
      } else if (w.elapsedMilliseconds > 5000) {
        return true; // yavaş ağ: film yine başlasın, gerisini _checkHdr izler
      }
      await Future.delayed(const Duration(milliseconds: 50));
    }
    return true;
  }

  /// Oynarken görüntü giderse yeniden açılır; açılamıyorsa film bildiğimiz görüntüyle kaldığı yerden sürer.
  Future<void> _checkHdr() async {
    final h = hctl, tok = openTok;
    if (h == null || !ready || closed || _hdrBusy || !_front) {
      _hdrBad = 0;
      return;
    }
    _hdrBusy = true;
    try {
      final gone = await _mpvGet('vid') == 'no';
      if (!mounted || closed || tok != openTok || hctl != h || !_front) return;
      _hdrBad = gone ? _hdrBad + 1 : 0;
      if (_hdrBad < 3) return;
      _hdrBad = 0;
      if (await _hdrStart(h, tok) || !mounted || closed || tok != openTok) return;
      Hdr.broken = true;
      final at = pos;
      await _leaveHdr();
      if (mounted && !closed && tok == openTok) await _open(at);
    } finally {
      _hdrBusy = false;
    }
  }

  Future<void> _open(Duration startAt) async {
    final tok = ++openTok;
    final id = '${it!['Id']}', msId = '${ms!['Id']}';
    transcode = burn && loc == null;
    final q = 'MediaSourceId=$msId&DeviceId=${api.deviceId}&ApiKey=${api.token}&PlaySessionId=$sid';
    final url = transcode
        ? '${api.url}/Videos/$id/master.m3u8?$q&VideoCodec=h264&AudioCodec=aac&TranscodingMaxAudioChannels=${api.audioCh == 1 ? 6 : 2}'
            '&SegmentContainer=ts&MinSegments=1&BreakOnNonKeyFrames=True&MaxStreamingBitrate=20000000'
            '${audioIdx != null ? '&AudioStreamIndex=$audioIdx' : ''}'
            '${subIdx != null ? '&SubtitleStreamIndex=$subIdx&SubtitleMethod=Encode' : ''}'
        : _ext
            ? '${widget.item['_url']}'
        : loc != null
            ? Downloads.I.path(loc!)
            : '${api.url}/Videos/$id/stream?static=true&$q';
    ready = false;
    _bufT?.cancel();
    _bufSent = false;
    _syncT?.cancel();
    if (mounted) setState(() => buffering = true);
    kTv ? await _bindPath() : await (_output ??= _pickOutput());
    if (!mounted || tok != openTok) return;
    try {
      await (player.platform as dynamic).setProperty('audio-channels', const ['auto-safe', '5.1,stereo,mono', 'stereo'][api.audioCh.clamp(0, 2)]);
    } catch (_) {}
    if (kTv && _path != 0) {
      // televizyonların ekran kartı telefonunkinden zayıf: ağır ölçekleme süzgeçleri kapalı
      for (final e in const {
        'scale': 'bilinear',
        'cscale': 'bilinear',
        'dscale': 'bilinear',
        'correct-downscaling': 'no',
        'linear-downscaling': 'no',
        'sigmoid-upscaling': 'no',
        'hdr-compute-peak': 'no',
        // yalnızca deneme derlemesi: benzeticinin çizim katmanı, mpv'nin istediği bağlamı bu bayrak olmadan açmıyor
        if (_mpvLog) 'gpu-debug': 'yes',
      }.entries) {
        try {
          await (player.platform as dynamic).setProperty(e.key, e.value);
        } catch (_) {}
      }
    }
    // TV: film doğrudan kaldığı yerden açılır. Önce baştan açıp sonra sarmak ilk kareyi gösteriyor, küçük cihazda saniyeler sürüyor.
    // Açılışta tam kare aranmaz, en yakın ana kareden başlar: aradaki kareleri çözüp atmak hem bekletiyor hem de Android 11'in
    // simülatöründe çipin çözücüsünü takıyordu. Birlikte izlerken herkes aynı karede olmalı, orada tam kare aranır.
    final from = kTv && startAt > const Duration(seconds: 1) ? startAt : null;
    if (kTv) await _mpv({'hr-seek': from != null && !_sync ? 'no' : 'yes'});
    try {
      await player.open(Media(url, start: from), play: false);
      // media_kit, görüntü yüzeyi gelince "o anki konuma" sarıyor; konum daha bilinmiyorsa bu, filmin başı demek
      if (from != null) player.platform?.state = player.state.copyWith(position: from);
    } catch (e) {
      if (mounted && tok == openTok) setState(() => err = '${tx('Video açılamadı.')}\n\n${_redact('$e')}\n\n${_info()}');
      return;
    }
    if (kTv && _video != null) {
      final r = await _firstFrame();
      if (!mounted || closed || tok != openTok) return;
      if (r != _First.ok) {
        r == _First.stuck ? _stuck() : TvSurface.failed[_codec] = 1;
        return _open(startAt);
      }
      await _mpv({'hr-seek': 'yes'});
    }
    // süre gelene kadar bekle (dosya açıldı demektir)
    if (player.state.duration <= Duration.zero) {
      try {
        await player.stream.duration.firstWhere((d) => d > Duration.zero).timeout(const Duration(seconds: kTv ? 5 : 30)); // TV'de _firstFrame zaten bekledi
      } catch (_) {}
    }
    if (!mounted || tok != openTok) return;
    if (player.state.duration <= Duration.zero) {
      // ekranda motorun kendi hatası varsa o kalsın (eskiden aşağıda siliniyor, siyah ekran kalıyordu)
      if (err.isEmpty) setState(() => err = '${tx('Video açılamadı (sunucudan cevap gelmedi).')}\n\n${_info()}');
      return;
    }
    // parça listesi gelsin
    if (player.state.tracks.audio.length <= 2) {
      try {
        await player.stream.tracks.firstWhere((t) => t.audio.length > 2).timeout(const Duration(seconds: 4));
      } catch (_) {}
    }
    if (!mounted || tok != openTok) return;
    final h = hctl;
    if (h != null) {
      final shown = await _hdrStart(h, tok);
      if (!mounted || tok != openTok) return;
      if (!shown) {
        Hdr.broken = true;
        await _leaveHdr();
        if (!mounted || tok != openTok) return;
        return _open(startAt);
      }
      if (!_hdrShown) {
        _hdrShown = true;
        _hdrT = Timer(const Duration(seconds: 8), Hdr.settled);
        _hdrW = Timer.periodic(const Duration(milliseconds: 700), (_) => _checkHdr());
      }
    }
    if (from == null && startAt > const Duration(seconds: 1)) await player.seek(startAt);
    if (!transcode) await _applyAudio();
    await _applySub();
    await _applyDelay();
    await player.setRate(_sync ? 1 : speed); // odada herkes aynı hızda
    if (!mounted || tok != openTok) return;
    // mpv'nin açılışta verdiği ölümcül olmayan hata ("ses aygıtı", "altyazı") oynayan videonun üstünü kapatmasın
    if (err.isNotEmpty) setState(() => err = '');
    if (_sync) {
      // birlikte izle: herkes hazır olunca sunucu "oynat" der
      await player.pause();
      ready = true;
      unawaited(SyncPlay.I.ready(startAt.inMicroseconds * 10, false));
    } else {
      await player.play();
      ready = true;
    }
    _report('', at: startAt); // sarma bitmemiş olabilir: konum 0 diye kaydedilmesin
    repT?.cancel();
    repT = Timer.periodic(const Duration(seconds: 10), (_) => _report('/Progress'));
    _armHide();
  }

  // ---- Jellyfin akış sırası → mpv parça sırası (aynı dosya, aynı sıra) ----
  List<J> _embedded(String type) =>
      streams.where((s) => s['Type'] == type && s['IsExternal'] != true).toList();

  Future<void> _applyAudio() async {
    final k = _embedded('Audio').indexWhere((s) => s['Index'] == audioIdx);
    final real = player.state.tracks.audio.where((t) => t.id != 'auto' && t.id != 'no').toList();
    if (k >= 0 && k < real.length) await player.setAudioTrack(real[k]);
  }

  /// Hata metinlerinde erişim anahtarını gizle (ekran görüntüsü paylaşılabilir)
  static String _redact(String e) =>
      e.replaceAllMapped(RegExp(r'((?:api_?key|access_?token|token)=)[^&\s]+', caseSensitive: false), (m) => '${m[1]}•••');

  bool _subWarned = false;
  void _subFailed() {
    if (!mounted) return;
    setState(() {
      subIdx = null;
      shownCue = null;
    });
    player.setSubtitleTrack(SubtitleTrack.no());
    if (!_subWarned) {
      _subWarned = true;
      iosToast(context, 'Altyazı yüklenemedi; başka bir altyazı seçebilirsin.', duration: const Duration(seconds: 3));
    }
  }

  Future<void> _applySub() async {
    if (burn || subIdx == null) {
      await player.setSubtitleTrack(SubtitleTrack.no());
      if (mounted) setState(() => shownCue = null);
      return;
    }
    final s = streams.firstWhere((x) => x['Index'] == subIdx, orElse: () => <String, dynamic>{});
    if (s.isEmpty) return;
    if (s['IsExternal'] == true) {
      // yan dosya altyazı: indirildiyse telefondan, yoksa sunucudan
      await player.setSubtitleTrack(SubtitleTrack.uri(
        (loc == null ? null : Downloads.I.subPath(loc!, subIdx!)) ??
            '${api.url}/Videos/${it!['Id']}/${ms!['Id']}/Subtitles/$subIdx/0/Stream.${subExt(s)}?ApiKey=${api.token}',
        title: '${s['DisplayTitle'] ?? s['Title'] ?? 'Altyazı'}',
        language: '${s['Language'] ?? ''}',
      ));
    } else {
      final k = _embedded('Subtitle').indexWhere((x) => x['Index'] == subIdx);
      final real = player.state.tracks.subtitle.where((t) => t.id != 'auto' && t.id != 'no').toList();
      if (k >= 0 && k < real.length) await player.setSubtitleTrack(real[k]);
    }
  }

  Future<void> _applyDelay() async {
    try {
      await (player.platform as dynamic).setProperty('sub-delay', (subDelay.inMilliseconds / 1000).toStringAsFixed(3));
    } catch (_) {}
  }

  /// Oynatıcıdaki "Dosya bilgisi" satırları
  List<(String, String)> _infoRows() {
    final v = _video, m = ms;
    String up(dynamic x) => '${x ?? ''}'.toUpperCase();
    String mbps(dynamic b) => b is num && b > 0 ? '${(b / 1e6).toStringAsFixed(b >= 1e7 ? 0 : 1)} Mb/sn' : '';
    String size(dynamic b) => b is num && b > 0
        ? (b >= 1e9 ? '${(b / 1e9).toStringAsFixed(1)} GB' : '${(b / 1e6).round()} MB')
        : '';
    final ai = audioIdx ?? defAudio;
    final a = streams.where((x) => x['Type'] == 'Audio' && x['Index'] == ai).firstOrNull ??
        streams.where((x) => x['Type'] == 'Audio').firstOrNull;
    final sub = subIdx == null ? null : streams.where((x) => x['Index'] == subIdx).firstOrNull;
    String ch(dynamic c) => c == 2 ? 'Stereo' : c == 6 ? '5.1' : c == 8 ? '7.1' : c == 1 ? 'Mono' : c != null ? tf('{n} kanal', {'n': c}) : '';
    final how = loc != null
        ? '${tx('İndirilen dosya')}${loc!.quality == 'small' ? ' (${tx('küçük kopya')})' : ''}'
        : transcode
            ? 'Sunucuda dönüştürülüyor'
            : 'Doğrudan oynatma';
    return [
      ('Oynatma', how),
      if (m?['Container'] != null) ('Kapsayıcı', up(m?['Container'])),
      if (v != null)
        ('Video', [
          up(v['Codec']),
          if (v['Width'] != null) '${v['Width']}×${v['Height']}',
          if (v['VideoRangeType'] != null && '${v['VideoRangeType']}' != 'SDR') '${v['VideoRangeType']}',
          if (v['BitDepth'] != null) '${v['BitDepth']} bit',
          mbps(v['BitRate']),
        ].where((e) => e.isNotEmpty).join(' · ')),
      if ((player.state.width ?? 0) > 0) ('Ekranda', '${player.state.width}×${player.state.height}'),
      if (Hdr.supported && Hdr.isHdr(v))
        ('HDR çıkışı', hctl == null
            ? 'Kapalı, SDR’a çevriliyor'
            : headroom > 1.05 ? tf('Açık · {n} kat parlaklık', {'n': headroom.toStringAsFixed(1)}) : 'Açık (HDR)'),
      if (a != null)
        ('Ses', [
          up(a['Codec']),
          ch(a['Channels']),
          if (a['Language'] != null) '${a['Language']}',
          mbps(a['BitRate']),
        ].where((e) => e.isNotEmpty).join(' · ')),
      ('Altyazı', sub == null ? 'Kapalı' : [up(sub['Codec']), if (sub['Language'] != null) '${sub['Language']}'].join(' · ')),
      if (hw.isNotEmpty) ('Çözücü', hw == 'no' ? 'Yazılım' : tf('Donanım ({h})', {'h': hw})),
      if (size(m?['Size']).isNotEmpty) ('Boyut', size(m?['Size'])),
      if (mbps(m?['Bitrate']).isNotEmpty) ('Bit hızı', mbps(m?['Bitrate'])),
      ('Ses çıkışı', kAudioChLabel[api.audioCh.clamp(0, 2)]),
    ];
  }

  static const kAudioChLabel = ['Orijinal', "5.1'e kadar", 'Stereo'];

  String _info() {
    final v = _video, m = ms;
    final a = streams.where((s) => s['Index'] == audioIdx).toList();
    final src = [
      if (hw.isNotEmpty) '${tx('Çözücü')}: ${hw == 'no' ? tx('Yazılım') : tf('Donanım ({h})', {'h': hw})}',
      '${m?['Container'] ?? '?'}'.toUpperCase(),
      '${v?['Codec'] ?? '?'}'.toUpperCase(),
      if (v?['Width'] != null) '${v?['Width']}×${v?['Height']}',
      if (v?['VideoRangeType'] != null) '${v?['VideoRangeType']}',
      if (a.isNotEmpty) '${tx('Ses')}: ${'${a.first['Codec'] ?? ''}'.toUpperCase()} ${a.first['Channels'] ?? ''}ch',
    ].join(' • ');
    final how = loc != null
        ? '${tx('İndirilen dosya')}${loc!.quality == 'small' ? ' (${tx('küçük kopya')})' : ''}'
        : tx(transcode ? 'Sunucuda dönüştürülüyor' : 'Doğrudan oynatma');
    return '${tx('Dosya')}: $src\n${tx('Oynatma')}: $how'
        '\n${tx('Ekranda')}: ${player.state.width ?? 0}×${player.state.height ?? 0}';
  }

  Future<void> _report(String kind, {Duration? at}) async {
    final i = it;
    if (i == null || !ready || _ext) return;
    final ticks = (at ?? player.state.position).inMicroseconds * 10;
    if (loc != null) Downloads.I.progress('${i['Id']}', ticks);
    final body = <String, dynamic>{
      'ItemId': i['Id'],
      'MediaSourceId': ms?['Id'],
      'PlaySessionId': sid,
      'PositionTicks': ticks,
      'IsPaused': !player.state.playing,
      'CanSeek': true,
      'PlayMethod': transcode ? 'Transcode' : 'DirectPlay',
      if (audioIdx != null) 'AudioStreamIndex': audioIdx,
      // telefona sonradan inen altyazının sırası sunucuda yok
      if (subIdx != null && subIdx! < Downloads.localSub) 'SubtitleStreamIndex': subIdx,
    };
    try {
      await api.post('/Sessions/Playing$kind', body);
    } catch (_) {}
  }

  Future<void> _stopCurrent() async {
    repT?.cancel();
    if (it == null) return;
    // konum, video durmadan önce okunur; sonrası sunucuyu en fazla 2 saniye bekler. Önceden sunucuya
    // ulaşılamadığında (internetsiz indirilen izlerken) kapat düğmesi 8–20 saniye tepkisiz kalıyordu.
    final told = _report('/Stopped');
    ready = false;
    if (kTv && !await _alive()) return; // çözücü takılmış: motor hiçbir isteğe dönmez, beklenirse sayfa da kapanmaz
    try {
      await player.pause();
    } catch (_) {}
    await told.timeout(const Duration(seconds: 2), onTimeout: () {});
    if (transcode) {
      api.delete('/Videos/ActiveEncodings?DeviceId=${api.deviceId}&PlaySessionId=$sid').catchError((_) {});
    }
    try {
      await player.stop();
    } catch (_) {}
  }

  /// Sunucu tarafı gömme açılıp kapanınca akışı kaldığı yerden yeniden aç
  Future<void> _reopen() async {
    final at = player.state.position;
    await _report('/Stopped').timeout(const Duration(seconds: 2), onTimeout: () {});
    if (transcode) {
      api.delete('/Videos/ActiveEncodings?DeviceId=${api.deviceId}&PlaySessionId=$sid').catchError((_) {});
    }
    sid = _newSid();
    await _open(at);
  }

  _Seg? _activeSeg() {
    for (final s in segs) {
      if (pos >= s.a && pos < s.b - const Duration(seconds: 1)) return s;
    }
    return null;
  }

  // =================== altyazı / ses seçimi ===================
  int? _autoSub() {
    final codes = _lmap[api.subLang];
    if (codes == null) return null;
    final a = streams.where((s) => s['Index'] == audioIdx).toList();
    if (a.isNotEmpty && codes.contains('${a.first['Language']}'.toLowerCase())) return null;
    final c = streams
        .where((s) =>
            s['Type'] == 'Subtitle' &&
            s['IsTextSubtitleStream'] == true &&
            codes.contains('${s['Language']}'.toLowerCase()) &&
            s['IsForced'] != true)
        .toList();
    if (c.isEmpty) return null;
    final sdh = RegExp(r'sdh|hearing|\bhi\b', caseSensitive: false);
    final pick = c.firstWhere((s) => s['IsDefault'] == true,
        orElse: () => c.firstWhere((s) => !sdh.hasMatch('${s['DisplayTitle'] ?? s['Title'] ?? ''}'),
            orElse: () => c.first));
    return (pick['Index'] as num).toInt();
  }

  Future<void> _selectSub(int? idx) async {
    final s = idx == null ? null : streams.firstWhere((x) => x['Index'] == idx, orElse: () => <String, dynamic>{});
    final needBurn = s != null && s.isNotEmpty && s['IsTextSubtitleStream'] != true;
    final wasBurn = burn;
    setState(() {
      subIdx = idx;
      burn = needBurn;
    });
    if (needBurn || wasBurn) {
      await _reopen(); // resim altyazı (PGS vb.) → sunucu videoya gömer; ya da gömmeden çık
    } else {
      await _applySub();
    }
    _report('/Progress');
  }

  Future<void> _selectAudio(int idx) async {
    if (idx == audioIdx) return;
    setState(() => audioIdx = idx);
    if (transcode) {
      await _reopen();
    } else {
      await _applyAudio(); // mpv'de anında değişir
    }
    _report('/Progress');
  }

  // =================== giriş/jenerik, bölümler ===================
  Future<void> _loadSegments() async {
    final id = '${it!['Id']}';
    var s = <_Seg>[];
    try {
      final r = await api.get('/MediaSegments/$id');
      s = ((r?['Items'] as List?) ?? const [])
          .map((x) => J.from(x as Map))
          .where((x) => x['Type'] == 'Intro' || x['Type'] == 'Outro')
          .map((x) => _Seg('${x['Type']}', ticks(x['StartTicks']), ticks(x['EndTicks'])))
          .toList();
    } catch (_) {}
    if (s.isEmpty) {
      try {
        final r = await api.get('/Episode/$id/IntroTimestamps/v1');
        if (r?['Valid'] == true) {
          s = [
            _Seg('Intro', Duration(milliseconds: ((r['IntroStart'] as num) * 1000).round()),
                Duration(milliseconds: ((r['IntroEnd'] as num) * 1000).round()))
          ];
        }
      } catch (_) {}
    }
    if (mounted && '${it?['Id']}' == id) setState(() => segs = s);
  }

  Future<void> _loadEpisodes() async {
    final i = it!;
    if (i['Type'] != 'Episode' || i['SeriesId'] == null) return;
    try {
      final a = (await api.items('/Shows/${i['SeriesId']}/Episodes?UserId=${api.uid}&IsMissing=false&Fields=Overview'))
          .where((e) => e['LocationType'] != 'Virtual')
          .toList();
      final k = a.indexWhere((e) => e['Id'] == i['Id']);
      if (mounted && it?['Id'] == i['Id']) {
        setState(() {
          eps = a;
          nextEp = (k >= 0 && k + 1 < a.length) ? a[k + 1] : null;
        });
      }
    } catch (_) {
      // çevrimdışı: sıradaki indirilmiş bölüm
      final n = Downloads.I.nextDownloaded(i);
      if (mounted && it?['Id'] == i['Id']) setState(() => nextEp = n);
    }
  }

  // =================== sahne önizlemesi (Jellyfin trickplay) ===================
  void _setupTrickplay() {
    tp = null;
    if (loc != null) return;
    final m = it?['Trickplay'];
    if (m is! Map || m.isEmpty) return;
    final byMs = (m['${ms?['Id']}'] ?? m.values.first);
    if (byMs is! Map || byMs.isEmpty) return;
    // ~320 piksele en yakın genişlik
    String best = '';
    var diff = 1 << 30;
    for (final k in byMs.keys) {
      final w = int.tryParse('$k') ?? 0;
      if (w > 0 && (w - 320).abs() < diff) {
        diff = (w - 320).abs();
        best = '$k';
      }
    }
    if (best.isEmpty || byMs[best] is! Map) return;
    tp = J.from(byMs[best] as Map);
    tpW = best;
  }

  Widget _thumb(double secs) {
    final t = tp!;
    int n(String k, int d) => (t[k] as num?)?.toInt() ?? d;
    final interval = max(1, n('Interval', 10000)), tw = max(1, n('TileWidth', 10)), th = max(1, n('TileHeight', 10));
    final cnt = max(1, n('ThumbnailCount', 1));
    final w = n('Width', 320).toDouble(), h = max(1, n('Height', 180)).toDouble();
    final k = ((secs * 1000) ~/ interval).clamp(0, cnt - 1);
    final per = tw * th, tile = k ~/ per, col = (k % per) % tw, row = (k % per) ~/ tw;
    const dw = 176.0;
    final sc = dw / w, dh = h * sc;
    final url = '${api.url}/Videos/${it!['Id']}/Trickplay/$tpW/$tile.jpg?MediaSourceId=${ms!['Id']}&ApiKey=${api.token}';
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Container(
        width: dw + 4,
        height: dh + 4,
        decoration: BoxDecoration(
            color: Color(0xFF000000), border: Border.all(color: Color(0x8AFFFFFF)), borderRadius: BorderRadius.circular(12)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(11),
          child: OverflowBox(
            alignment: Alignment.topLeft,
            minWidth: 0,
            minHeight: 0,
            maxWidth: double.infinity,
            maxHeight: double.infinity,
            child: Transform.translate(
              offset: Offset(-col * w * sc, -row * h * sc),
              child: SizedBox(
                width: tw * w * sc,
                height: th * h * sc,
                child: CachedNetworkImage(
                  imageUrl: url,
                  fit: BoxFit.fitWidth,
                  alignment: Alignment.topLeft,
                  fadeInDuration: Duration.zero,
                  placeholder: (_, __) => const SizedBox.shrink(),
                  errorWidget: (_, __, ___) => const SizedBox.shrink(),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      T(fmt(Duration(milliseconds: (secs * 1000).round())),
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, shadows: [Shadow(blurRadius: 4)])),
    ]);
  }

  // =================== sonraki bölüm geri sayımı ===================
  void _checkCountdown(_Seg? seg) {
    final n = nextEp, i = it;
    if (n == null || i == null || !ready || dur <= Duration.zero) return;
    if (_sync && !SyncPlay.I.host) return; // sonraki bölümü odayı açan başlatır; ötekilerde sayaç boşuna dönüyordu
    final left = dur - pos;
    final want = seg?.type == 'Outro' || left < const Duration(seconds: 15);
    if (!want) {
      if (cdT != null) {
        cdT!.cancel();
        cdT = null;
      }
      return;
    }
    if (cdT != null || !api.autoNext || cdOff == '${i['Id']}' || !playing) return;
    cd = min(10, max(1, left.inSeconds));
    cdT = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      if (!playing) return;
      if (--cd <= 0) {
        t.cancel();
        cdT = null;
        final nx = nextEp;
        if (nx != null && (!_sync || SyncPlay.I.host)) _goTo(nx, restart: true);
        return;
      }
      setState(() {});
    });
  }

  void _cancelCountdown() {
    cdT?.cancel();
    cdT = null;
    cdOff = '${it?['Id']}';
    setState(() {});
  }

  void _onEnded() {
    if (nextEp != null) {
      // birlikte izlerken geçişi yalnızca odayı açan ister, yoksa herkes ayrı ayrı baştan başlatır
      if (!_sync || SyncPlay.I.host) _goTo(nextEp!, restart: true);
    } else {
      _close();
    }
  }

  Future<void> _close() async {
    if (closed) return;
    closed = true;
    await _stopCurrent();
    if (!mounted) return;
    if (_clear) setState(() => _clear = false); // kapanış geçişinde arkadaki katman görünmesin
    Navigator.of(context).pop();
  }

  // =================== kontroller ===================
  void _armHide() {
    hideT?.cancel();
    hideT = Timer(const Duration(seconds: 4), () {
      if (kTv && epsOpen) return;
      if (mounted && playing && !dragging && !tracksOpen) {
        setState(() => ui = false);
        if (kTv) _root.requestFocus();
      }
    });
  }

  // =================== TV: görüntünün yolu ===================
  /// Bu oynatıcının bağlandığı yol (kTvPaths sırası); null = henüz bağlanmadı (iPhone'da hep null)
  int? _path;

  /// Doğrudan yol açık: sayfanın zemini saydam, arkadaki film katmanı görünür
  bool _clear = false;
  Future<void> _pathQ = Future.value(); // bağlama işleri üst üste binmesin
  Timer? _pathT, _statT, _watchT;

  /// Motor takıldı: ona bir daha dokunulmaz (kapatma isteği bile sonsuza dek bekler)
  bool _dead = false;

  Future<void> _mpv(Map<String, String> m) async {
    for (final e in m.entries) {
      try {
        await (player.platform as dynamic).setProperty(e.key, e.value);
      } catch (_) {}
    }
  }

  Future<String> _mpvGet(String k) async {
    try {
      return '${await (player.platform as dynamic).getProperty(k)}';
    } catch (_) {
      return '';
    }
  }

  String get _codec => '${_video?['Codec']} ${_video?['BitDepth'] ?? 8}';

  /// Film açılmadan önce: oynatıcıyı istenen yola bağlar
  Future<void> _bindPath() => _pathQ = _pathQ.then((_) => _bind()).catchError((Object e) => debugPrint('görüntü yolu: $e'));

  Future<void> _bind() async {
    if (!mounted || closed) return;
    // 0 doğrudan, 1 kopyalama, 2 işlemci (yalnızca çözücü takılınca)
    var want = max(api.tvPath, max(TvSurface.failed[_codec] ?? 0, TvSurface.failed['${it?['Id']}'] ?? 0));
    if (_path != null && (_path != want || _dead)) await _swapPlayer();
    if (!mounted) return;
    if (want == 0) {
      double n(dynamic x) => x is num ? x.toDouble() : 0;
      final v = _video, w = n(v?['Width']), h = n(v?['Height']);
      final fps = n(v?['RealFrameRate'] ?? v?['AverageFrameRate']);
      final open = await TvSurface.open(this, w > 0 && h > 0 ? w / h : 16 / 9, fps);
      if (!mounted) return;
      if (open) {
        if (_path == null) {
          _path = 0;
          await _mpv(_tvCache);
          await _attach();
        }
        unawaited(_reveal());
        return;
      }
      if (_path == 0) await _swapPlayer();
      want = 1;
    }
    if (_path != null || !mounted) return;
    unawaited(TvSurface.close(this));
    await _mpv(_tvCache);
    // benzeticide de cihazdakiyle aynı seçim yapılsın diye hwdec açıkça yazılır
    vctl = VideoController(player, configuration: VideoControllerConfiguration(hwdec: want == 2 ? 'no' : 'auto-safe'));
    setState(() {
      _path = want;
      _clear = false;
    });
  }

  /// Küçük cihazların belleği 1–2 GB: geriye doğru saklanan bölüm kısa tutulur
  static const _tvCache = {'demuxer-max-back-bytes': '16777216'};

  /// Sayfa açılırken saydam olursa altındaki sayfa görünür: önce geçişin bitmesi beklenir
  Future<void> _reveal() async {
    final a = ModalRoute.of(context)?.animation;
    for (var i = 0; i < 20 && a != null && !a.isCompleted; i++) {
      await Future.delayed(const Duration(milliseconds: 50));
      if (!mounted) return;
    }
    if (!closed && _path == 0 && !_clear) setState(() => _clear = true);
  }

  /// Motoru arkadaki katmana bağlar. Katman kapanmışsa (uygulama arkada) görüntü bırakılır, ses ve konum kalır.
  /// [at]: açık filme dönülüyorsa kaldığı yer.
  Future<void> _attach({Duration? at}) async {
    final id = TvSurface.ref.value;
    await _mpv({'vid': 'no', 'vo': 'null'});
    if (id == 0) return;
    await _mpv({
      'hwdec': 'mediacodec',
      'hwdec-codecs': 'h264,hevc,mpeg4,mpeg2video,vp8,vp9,av1',
      'wid': '$id',
      'vo': 'mediacodec_embed',
    });
    // Katman değişince görüntü parçası yeniden seçilmeli, yoksa çözücü eski katmana çizer. Motor, sonradan seçilen görüntüyü
    // kaldığı yere yetiştirmek için aradaki kareleri çözüp atıyor (Android 11'in simülatöründe çözücü burada takılıyordu);
    // hemen arkasından gelen sarma onu ana kareden başlatır. İki istek beklemeden yollanır ki motor ikisini birlikte alsın.
    final p = player.platform as dynamic;
    await Future.wait<void>([
      p.command(['set', 'vid', 'auto']) as Future<void>,
      if (at != null) p.command(['seek', _sec(at), _sync ? 'absolute+exact' : 'absolute+keyframes']) as Future<void>,
    ]).timeout(const Duration(seconds: 4), onTimeout: () => const []); // takılırsa _watch yakalar, sıradakini bekletmesin
  }

  static String _sec(Duration d) => (d.inMilliseconds / 1000).toStringAsFixed(3);

  /// Uygulama arkaya gidince Android katmanı siler, dönünce yenisini verir
  void _onSurface() {
    if (_path != 0 || closed) return;
    _pathQ = _pathQ.then((_) async {
      if (!mounted || closed || _path != 0 || !await _alive()) return;
      await _attach(at: ready ? player.state.position : null);
    }).catchError((Object e) => debugPrint('görüntü katmanı: $e'));
  }

  /// Filmin ilk karesi geldi mi, doğrudan yoldaysa çipten mi geldi? Motora soru sorulmaz (getProperty): çözücü takılırsa
  /// cevap hiç gelmez, arayüz de donar. Motorun kendiliğinden yolladığı haber beklenir.
  Future<_First> _firstFrame() async {
    final c = Completer<_First>();
    void see(VideoParams v) {
      if (c.isCompleted || (v.pixelformat ?? '').isEmpty) return; // kare gelmeden de yalnızca boyut bildirilebiliyor
      if (_path != 0) return c.complete(_First.ok);
      if (v.pixelformat != 'mediacodec') return c.complete(_First.software); // çip çözemiyor, işlemci çözdü
      if ((v.aspect ?? 0) > .3) unawaited(TvSurface.shape(v.aspect!));
      c.complete(_First.ok);
    }

    final a = player.stream.videoParams.listen(see);
    final b = player.stream.log.listen((l) {
      if (_path == 0 && !c.isCompleted && l.level == 'error' && RegExp('open codec|video chain').hasMatch(l.text)) c.complete(_First.software);
    });
    see(player.state.videoParams);
    _waitFirst = true;
    final r = await c.future.timeout(const Duration(seconds: 5), onTimeout: () async {
      // yavaş ağ mı, takılan çözücü mü? Motor cevap veriyorsa ağdır: beklemeye devam
      for (var i = 0; i < 15 && mounted && !closed && !c.isCompleted && err.isEmpty; i++) {
        if (!await _alive()) return _First.stuck;
        await Future.delayed(const Duration(seconds: 2));
      }
      if (c.isCompleted) return await c.future;
      return _First.ok; // sayfa kapandı ya da dosya açılamadı (hatayı _open gösterir)
    });
    _waitFirst = false;
    a.cancel();
    b.cancel();
    if (r != _First.ok) debugPrint('görüntü yolu $_path olmadı: $_codec $r');
    return r;
  }

  /// Motor cevap veriyor mu? Çipin çözücüsü takılınca motorun çözme döngüsü sonsuza dek bekliyor (FFmpeg 6.0,
  /// mediacodec_receive_frame) ve hiçbir isteğe dönmüyor.
  Future<bool> _alive() async {
    if (_dead) return false;
    try {
      await (player.platform as dynamic).setRate(_sync ? 1.0 : speed, synchronized: false).timeout(const Duration(seconds: 4));
      return true;
    } on TimeoutException {
      debugPrint('oynatma motoru cevap vermiyor');
      return !(_dead = true);
    } catch (_) {
      return true;
    }
  }

  /// Çözücü takıldı. İlkinde yeni motor ve yeni katmanla aynı yoldan sürer; aynı film yine takılırsa işlemciyle çözülür.
  void _stuck() {
    final id = '${it?['Id']}';
    if (!TvSurface.stuck.add(id)) TvSurface.failed[id] = 2;
  }

  /// Film ilerlemiyorsa (oynarken, duraklatılmışken ya da açılırken) motoru yoklar; takılmışsa filmi aynı yerden yeniden açar
  Duration _seen = Duration.zero;
  bool _waitFirst = false;
  Future<void> _watch() async {
    final p = player.state.position, still = p == _seen;
    _seen = p;
    if (!still || closed || it == null || _path == null || _waitFirst || err.isNotEmpty) return;
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    final tok = openTok, paused = ready && !playing;
    if (await _alive() || !mounted || closed || tok != openTok) return;
    _stuck();
    await _reopen();
    if (paused && mounted && !closed) await player.pause(); // duraklatılmışken sarınca takılmıştı
  }

  /// Motorun görüntü çıkışı çalışırken değişmiyor: yol değişince oynatıcı yenilenir
  Future<void> _swapPlayer() async {
    final old = player;
    for (final s in _pSubs) {
      s.cancel();
    }
    _pSubs.clear();
    if (await _alive()) {
      try {
        await old.stop();
      } catch (_) {}
      unawaited(old.dispose());
    } else {
      // takılan motor sonradan açılırsa yeni oynatıcının üstüne ses vermesin: ilk işi durmak olsun
      unawaited(((old.platform as dynamic).command(['stop']) as Future<void>).catchError((Object _) {}));
    }
    if (!mounted) return;
    final dead = _dead;
    player = _newPlayer();
    _path = null;
    _dead = false;
    if (dead) await TvSurface.close(this); // takılan çözücü katmanı bırakmıyor: yeni motora yeni katman açılır
    if (!mounted) return;
    playing = false; // yeni oynatıcının ilk "oynuyor" haberi yutulmasın
    hw = '';
    _listenPlayer();
    if (night) await _setNight(true);
  }

  void _nextPath() {
    api.tvPath = (api.tvPath + 1) % kTvPaths.length;
    TvSurface.failed.clear();
    TvSurface.stuck.clear();
    setState(() {});
    // art arda basınca her seferinde yeniden açılmasın
    _pathT?.cancel();
    _pathT = Timer(const Duration(milliseconds: 1200), () {
      if (mounted && !closed && it != null) _reopen();
    });
  }

  // ---- oynatma bilgisi: ekranın köşesinde, saniyede bir yenilenir ----
  Map<String, String> _stats = const {};

  void _toggleStats() {
    if (_statT != null) {
      _statT!.cancel();
      return setState(() {
        _statT = null;
        _stats = const {};
      });
    }
    setState(() => _statT = Timer.periodic(const Duration(seconds: 1), (_) => _readStats()));
    _readStats();
  }

  Future<void> _readStats() async {
    if (!await _alive()) return;
    final m = <String, String>{};
    for (final k in const ['hwdec-current', 'current-vo', 'container-fps', 'estimated-vf-fps', 'frame-drop-count', 'decoder-frame-drop-count', 'vo-delayed-frame-count', 'avsync', 'demuxer-cache-duration']) {
      m[k] = await _mpvGet(k);
    }
    if (mounted && _statT != null) setState(() => _stats = m);
  }

  Widget _statCard() {
    String num_(String k, [int d = 0]) {
      final v = double.tryParse(_stats[k] ?? '');
      return v == null ? '–' : v.toStringAsFixed(d).replaceAll('.', ',');
    }

    final info = {for (final r in _infoRows()) r.$1: r.$2};
    final hd = _stats['hwdec-current'] ?? '';
    final rows = [
      ('Yol', '${const ['Doğrudan', 'Kopyalama', 'İşlemci'][_path ?? 0]} · ${_stats['current-vo'] ?? ''}'),
      ('Çözücü', hd.isEmpty || hd == 'no' ? 'Yazılım (işlemci)' : 'Çip ($hd)'),
      ('Video', info['Video'] ?? '–'),
      ('Kare hızı', '${num_('container-fps', 2)} · gelen ${num_('estimated-vf-fps', 1)}'),
      ('Atlanan kare', '${num_('frame-drop-count')} · çözücüde ${num_('decoder-frame-drop-count')} · geciken ${num_('vo-delayed-frame-count')}'),
      ('Ses', info['Ses'] ?? '–'),
      ('Ses farkı', '${num_('avsync', 3)} sn'),
      ('Arabellek', '${num_('demuxer-cache-duration')} sn'),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(color: const Color(0xCC000000), borderRadius: BorderRadius.circular(14)),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 104, child: T(r.$1, style: const TextStyle(fontSize: 13, color: Color(0x99F5F5F7)))),
              Expanded(child: Text(r.$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
            ]),
          ),
      ]),
    );
  }

  // =================== TV: kumanda ===================
  // Odak çoğunlukla oynatıcının kendisindedir: orta tuş oynatır/duraklatır, sağ/sol sarar, yukarı ses ve altyazıya
  // çıkar. Paneller açılınca odak onların içine girer; geri tuşu bir adım geri alır.
  late final _root = FocusNode(debugLabel: 'oynatıcı', skipTraversal: true);
  final _panel = FocusScopeNode(debugLabel: 'ses ve altyazı');
  final _strip = FocusScopeNode(debugLabel: 'bölümler');
  final _capNode = FocusNode(debugLabel: 'ses düğmesi');
  Timer? _scrubT;
  int _held = 0;
  DateTime _lastStep = DateTime(0);
  bool _okDown = false;

  /// Kumandaya dokunuldukça kontroller ekranda kalsın
  bool _anyKey(KeyEvent e) {
    if (_mpvLog) debugPrint('tuş ${e.logicalKey.keyLabel} ${e.runtimeType} odak=${FocusManager.instance.primaryFocus}');
    // deneme derlemesi: tam kareye sarma (Android 11'in simülatöründe çözücüyü takar, kurtulma böyle deneniyor)
    if (_mpvLog && e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.f9) player.seek(player.state.position - const Duration(seconds: 15));
    if (mounted && ui && (ModalRoute.of(context)?.isCurrent ?? true)) _armHide();
    return false;
  }

  void _tvFocus(FocusScopeNode s) => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) tvFocusFirst(s);
      });

  /// Ekranda görünen kısayol: girişi atla ya da sonraki bölüm
  VoidCallback? get _shortcut {
    final seg = _activeSeg();
    final nearEnd = dur > Duration.zero && dur - pos < const Duration(seconds: 40);
    if (nextEp != null && (nearEnd || seg?.type == 'Outro' || cdT != null)) return () => _goTo(nextEp!, restart: true);
    return seg == null ? null : () => _seekTo(seg.b, exact: true);
  }

  KeyEventResult _tvKey(FocusNode n, KeyEvent e) {
    final k = e.logicalKey;
    if (k == LogicalKeyboardKey.mediaFastForward || k == LogicalKeyboardKey.mediaRewind) {
      if (e is! KeyUpEvent) _scrub(k == LogicalKeyboardKey.mediaFastForward ? 1 : -1, e);
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent) {
      if (k == LogicalKeyboardKey.mediaPlayPause ||
          (k == LogicalKeyboardKey.mediaPlay && !playing) ||
          (k == LogicalKeyboardKey.mediaPause && playing)) {
        _togglePlay();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.mediaStop) {
        _close();
        return KeyEventResult.handled;
      }
      if (k == LogicalKeyboardKey.mediaTrackNext && nextEp != null) {
        _goTo(nextEp!, restart: true);
        return KeyEventResult.handled;
      }
    }
    if (!_root.hasPrimaryFocus) return KeyEventResult.ignored;
    if (isOk(e)) {
      if (e is KeyDownEvent) _okDown = true;
      if (e is KeyUpEvent && _okDown) {
        _okDown = false;
        final s = _shortcut;
        if (err.isNotEmpty) {
          _close();
        } else if (_scrubT != null) {
          _commitScrub();
        } else if (!ui && s != null) {
          s();
        } else {
          _togglePlay();
        }
      }
      return KeyEventResult.handled;
    }
    final d = arrowOf(e);
    if (d == null) return KeyEventResult.ignored;
    if (e is KeyUpEvent) return KeyEventResult.handled;
    switch (d) {
      case TraversalDirection.left:
        _scrub(-1, e);
      case TraversalDirection.right:
        _scrub(1, e);
      case TraversalDirection.up:
        _showUI();
        _capNode.requestFocus();
      case TraversalDirection.down:
        _showUI();
        if (eps.length > 1) {
          if (!epsOpen) _toggleEps();
        } else {
          _capNode.requestFocus();
        }
    }
    return KeyEventResult.handled;
  }

  /// Sağ/sol: her basış 10 saniye; basılı tutulursa adım büyür. Kısa bir aradan sonra oraya sarılır.
  void _scrub(int dir, KeyEvent e) {
    if (dur <= Duration.zero) return;
    final now = DateTime.now();
    if (e is KeyRepeatEvent) {
      if (now.difference(_lastStep) < const Duration(milliseconds: 120)) return;
      _held++;
    } else {
      _held = 0;
    }
    _lastStep = now;
    final step = _held > 16 ? 60 : _held > 6 ? 30 : 10;
    final from = dragging ? dragV : player.state.position.inMilliseconds / 1000;
    hideT?.cancel();
    setState(() {
      ui = true;
      dragging = true;
      dragV = (from + dir * step).clamp(0, dur.inMilliseconds / 1000).toDouble();
    });
    _scrubT?.cancel();
    _scrubT = Timer(const Duration(milliseconds: 650), _commitScrub);
  }

  void _commitScrub() {
    _scrubT?.cancel();
    _scrubT = null;
    if (!mounted) return;
    pos = Duration(milliseconds: (dragV * 1000).round());
    _seekTo(pos);
    setState(() => dragging = false);
    _armHide();
  }

  void _closeTracks() {
    setState(() => tracksOpen = false);
    if (kTv) _root.requestFocus();
  }

  void _tvBack() {
    if (_scrubT != null) {
      _scrubT?.cancel();
      _scrubT = null;
      setState(() => dragging = false);
      _armHide();
    } else if (tracksOpen) {
      setState(() => tracksOpen = false);
      _capNode.requestFocus();
      _armHide();
    } else if (epsOpen) {
      _toggleEps();
    } else if (ui && playing && err.isEmpty) {
      _root.requestFocus();
      setState(() => ui = false);
    } else {
      _close();
    }
  }

  void _showUI() {
    setState(() => ui = true);
    _armHide();
  }

  void _togglePlay() {
    if (_sync) {
      player.state.playing ? SyncPlay.I.requestPause() : SyncPlay.I.requestUnpause();
    } else {
      player.playOrPause();
    }
    _showUI();
  }

  void _seekBy(int s) {
    var t = player.state.position + Duration(seconds: s);
    if (t < Duration.zero) t = Duration.zero;
    if (dur > Duration.zero && t > dur) t = dur;
    _seekTo(t);
    _showUI();
  }

  /// Sarma: birlikte izlerken odaya sorulur, herkes birlikte sarar
  void _seekTo(Duration t, {bool exact = false}) {
    if (_sync) {
      SyncPlay.I.requestSeek(t.inMicroseconds * 10);
    } else if (kTv && !exact) {
      _keySeek(t);
    } else {
      player.seek(t);
    }
  }

  /// TV: kumandayla sarma en yakın ana kareye gider. Tam kareyi bulmak için aradaki kareler çözülüp atılır; bu, küçük
  /// cihazda saniyeler sürüyor, Android 11'in simülatöründe de çipin çözücüsünü takıyordu.
  Future<void> _keySeek(Duration t) async {
    final was = player.state.position, p = player, tok = openTok;
    await (p.platform as dynamic).command(['seek', _sec(t), 'absolute+keyframes']);
    if (t <= was) return;
    // ana kareler seyrekse ileri sarma yerinde sayabilir: o zaman hedeften sonraki ana kareye
    await Future.delayed(const Duration(milliseconds: 700));
    if (!mounted || closed || tok != openTok || p != player) return;
    final at = p.state.position;
    if (at <= was + const Duration(seconds: 1)) await (p.platform as dynamic).command(['seek', _sec(t - at), 'relative+keyframes']);
  }

  bool get _sync => SyncPlay.I.active;
  String? syncNote;
  Timer? _syncT, _bufT;
  bool _bufSent = false;

  /// Arabellek durumu odaya: yalnızca gerçekten takılınca (0,7 sn+). Sarma ve duraklatmadaki anlık
  /// doluşlar bildirilmez, yoksa sunucunun "duraklat" cevabı yeni bir doluş başlatır ve döngüye girer.
  void _syncBuffer(bool b) {
    if (!_sync || !ready) return;
    _bufT?.cancel();
    int at() => player.state.position.inMicroseconds * 10;
    if (b) {
      _bufT = Timer(const Duration(milliseconds: 700), () {
        if (!mounted || !_sync || !ready) return;
        _bufSent = true;
        SyncPlay.I.buffering(at(), player.state.playing);
      });
    } else if (_bufSent) {
      _bufSent = false;
      SyncPlay.I.ready(at(), player.state.playing);
    }
  }

  /// Odadan gelen komut: "When" anında uygula
  Future<void> _onSyncCmd(SyncCmd c) async {
    if (!mounted || !ready) return;
    _syncT?.cancel();
    final to = Duration(microseconds: c.positionTicks ~/ 10);
    Duration off() => (player.state.position - to).abs();
    switch (c.command) {
      case 'Pause':
        void doPause() {
          player.pause();
          if (off() > const Duration(milliseconds: 250)) player.seek(to);
        }
        final wait = c.when.difference(DateTime.now());
        wait > Duration.zero ? _syncT = Timer(wait, doPause) : doPause();
      case 'Unpause':
        if (!player.state.playing && off() > const Duration(milliseconds: 400)) await player.seek(to);
        final wait = c.when.difference(DateTime.now());
        if (wait > Duration.zero) {
          _syncT = Timer(wait, player.play);
        } else {
          // geç kaldık: fark büyükse olması gereken yere atla
          final due = to - wait;
          if ((player.state.position - due).abs() > const Duration(milliseconds: 400)) await player.seek(due);
          await player.play();
        }
      case 'Seek':
      case 'Requeue':
        await player.pause();
        await player.seek(to);
        ended = false;
        unawaited(SyncPlay.I.ready(c.positionTicks, false));
      case 'Stop':
        await player.pause();
        if (mounted) unawaited(_close());
    }
  }

  void _toggleTracks() {
    setState(() {
      tracksOpen = !tracksOpen;
      viewOpen = false;
      ui = true;
    });
    if (tracksOpen) {
      hideT?.cancel();
      if (kTv) _tvFocus(_panel);
    } else {
      _armHide();
      if (kTv) _root.requestFocus();
    }
  }

  /// Altyazının alttan uzaklığı. "Siyah bant": geniş ekran filmlerde altyazı görüntünün altındaki siyah banda iner.
  double _subBottom(BuildContext context) {
    if (ui) return kTv && epsOpen ? 300 : 110; // TV: bölüm şeridinin arkasında kalmasın
    final l = api.subLift.clamp(0, 3);
    if (l < 3) return 30 + const [0.0, 50.0, 100.0][l];
    final sz = MediaQuery.sizeOf(context);
    final w = player.state.width ?? 0, h = player.state.height ?? 0;
    if (w <= 0 || h <= 0 || sz.width <= 0) return 30;
    final shown = sz.width * h / w; // görüntünün ekrandaki yüksekliği
    final bar = (sz.height - shown) / 2; // alttaki siyah bandın yüksekliği
    if (bar < 8) return 12; // bant yok (görüntü ekranı dolduruyor): en alta yakın
    return (bar / 2 - 18).clamp(4.0, bar);
  }

  /// Gece modu: konuşma öne çıkar, patlama ve kalın sesler kısılır.
  /// · çok kanallı ses, konuşmanın olduğu orta kanal ağır basacak şekilde stereoya iner (mpv'nin kendi dönüştürücüsü)
  /// · Dolby (AC3/EAC3) seste yayıncının kendi dinamik aralık sıkıştırması açılır
  /// · kalın sesler kısılır. libmpv'mizde ses süzgeci olarak yalnızca equalizer var; başkasını yazma: açılmaz, açıkken
  ///   geçilen sonraki bölüm de tamamen sessiz kalır. Süzgeç floatp ister, dönüşümü önündeki format yaptırır.
  static const nightProps = {
    'audio-swresample-o': ('clev=2,slev=0.5,rematrix_maxval=1', ''),
    'ad-lavc-ac3drc': ('1', '0'),
    'af': ('format=format=floatp:channels=stereo,lavfi=[equalizer=f=50:t=o:w=1.4:g=-12]', ''),
  };

  Future<void> _setNight(bool v) async {
    setState(() => night = v);
    for (final MapEntry(:key, value: (on, off)) in nightProps.entries) {
      try {
        await (player.platform as dynamic).setProperty(key, v ? on : off);
      } catch (_) {}
    }
  }

  static const _speeds = [.75, 1.0, 1.25, 1.5, 2.0];
  static String _num(double v) => (v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v').replaceAll('.', ',');

  /// A · Cam: kapsülün altında açılan iki sütunlu cam menü (Ses | Altyazı)
  Widget _tracksPanel() {
    final auds = streams.where((s) => s['Type'] == 'Audio').toList();
    final subs = streams.where((s) => s['Type'] == 'Subtitle' && s['_hide'] != true).toList();
    String lbl(J s) => '${s['DisplayTitle'] ?? s['Language'] ?? tf('Parça {n}', {'n': s['Index']})}';
    const head = TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1, color: Color(0x80F5F5F7));
    const div = Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Hairline(height: 1, thickness: 1, color: Color(0x14FFFFFF)));
    Widget h(String t) => Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 8), child: T(t, style: head));
    Widget row(Widget left, {Widget? right, VoidCallback? onTap}) => Pressable(
          inside: true,
          onTap: onTap == null
              ? null
              : () {
                  HapticFeedback.selectionClick();
                  onTap();
                },
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            color: Color(0x00000000),
            child: Row(children: [Expanded(child: left), if (right != null) right]),
          ),
        );
    Widget opt(String t, bool sel, VoidCallback f, {String? sub}) => row(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            T(t, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
            if (sub != null) T(sub, style: const TextStyle(fontSize: 11, color: Color(0x80F5F5F7))),
          ]),
          right: sel ? const Icon(CupertinoIcons.checkmark, size: 18, color: Color(0xFFF5F5F7)) : null,
          onTap: f,
        );
    Widget val(String t) => T(t, style: const TextStyle(fontSize: 14, color: Color(0x8CF5F5F7)));
    // basılı tutunca tekrar eder (büyük kaymaları hızla düzeltmek için)
    Widget step(IconData i, String l, VoidCallback f) => Semantics(
          button: true,
          label: tx(l),
          child: GestureDetector(
            onLongPressStart: (_) {
              _repeat?.cancel();
              var n = 0;
              _repeat = Timer.periodic(const Duration(milliseconds: 110), (_) {
                if (n++ % 5 == 0) HapticFeedback.selectionClick();
                f();
              });
            },
            onLongPressEnd: (_) => _repeat?.cancel(),
            onLongPressCancel: () => _repeat?.cancel(),
            child: Pressable(
              onTap: () {
                HapticFeedback.selectionClick();
                f();
              },
              child: Container(
                width: 28,
                height: 28,
                margin: const EdgeInsets.only(left: 6),
                decoration: BoxDecoration(color: Color(0xFFFFFFFF).withAlpha(30), shape: BoxShape.circle),
                child: Icon(i, size: 16, color: const Color(0xFFF5F5F7)),
              ),
            ),
          ),
        );
    final ms = subDelay.inMilliseconds;
    final delay = ms == 0 ? '0 ${tx('sn')}' : '${ms > 0 ? '+' : '−'}${_num((ms.abs() / 1000))} ${tx('sn')}';
    void adj(int d) {
      setState(() => subDelay += Duration(milliseconds: d));
      _applyDelay();
    }

    final scr = MediaQuery.sizeOf(context);
    final w = min(440.0, scr.width - 32);
    return Positioned(
      right: scr.width > kWide ? 52 : 16,
      top: MediaQuery.paddingOf(context).top + (kTv ? 92 : 74),
      width: w,
      child: GestureDetector(
        onTap: () {},
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: scr.height - MediaQuery.paddingOf(context).top - (kTv ? 130 : 90)),
          child: Container(
            decoration: const BoxDecoration(
              borderRadius: BorderRadius.all(Radius.circular(22)),
              boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 50, offset: Offset(0, 20))],
            ),
            child: Glass(
              blur: 0,
              radius: 22,
              color: const Color(0xDB202026),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        h('SES'),
                        for (final a in auds)
                          opt(lbl(a), a['Index'] == audioIdx, () {
                            _closeTracks();
                            _armHide();
                            _selectAudio((a['Index'] as num).toInt());
                          }),
                        if (auds.isEmpty) row(val('Tek ses parçası')),
                        div,
                        if (!_sync) row(const T('Hız', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                            right: val('${_num(speed)}×'), onTap: () {
                          final k = _speeds.indexOf(speed);
                          speed = _speeds[(k + 1) % _speeds.length];
                          player.setRate(speed);
                          setState(() {});
                        }),
                        row(const T('Gece modu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                            onTap: kTv ? () => _setNight(!night) : null, // TV'de bütün satır basılır
                            right: SizedBox(
                              height: 28,
                              child: FittedBox(
                                child: ExcludeFocus(
                                  excluding: kTv,
                                  child: CupertinoSwitch(value: night, activeColor: const Color(0xFF34C759), onChanged: _setNight),
                                ),
                              ),
                            )),
                        row(const T('Giriş/jenerik atla', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                            onTap: kTv ? () => setState(() => api.autoSkip = !api.autoSkip) : null,
                            right: SizedBox(
                              height: 28,
                              child: FittedBox(
                                child: ExcludeFocus(
                                  excluding: kTv,
                                  child: CupertinoSwitch(
                                      value: api.autoSkip,
                                      activeColor: const Color(0xFF34C759),
                                      onChanged: (v) => setState(() => api.autoSkip = v)),
                                ),
                              ),
                            )),
                        if (kTv) ...[
                          row(const T('Görüntü yolu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                              right: val(kTvPaths[api.tvPath]), onTap: _nextPath),
                          row(const T('Oynatma bilgisi', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                              right: val(_statT == null ? 'Kapalı' : 'Açık'), onTap: _toggleStats),
                        ],
                        const SizedBox(height: 8),
                      ]),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      decoration: const BoxDecoration(border: Border(left: BorderSide(color: Color(0x14FFFFFF)))),
                      child: SingleChildScrollView(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        h('ALTYAZI'),
                        opt('Kapalı', subIdx == null, () {
                          _closeTracks();
                          _armHide();
                          _selectSub(null);
                        }),
                        for (final x in subs)
                          opt(lbl(x), x['Index'] == subIdx, () {
                            _closeTracks();
                            _armHide();
                            _selectSub((x['Index'] as num).toInt());
                          }, sub: x['IsTextSubtitleStream'] == true ? null : 'Resim altyazı'),
                        div,
                        row(const T('Zamanlama', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                            right: Row(mainAxisSize: MainAxisSize.min, children: [
                              val(delay),
                              step(CupertinoIcons.minus, 'Altyazıyı erken göster', () => adj(-100)),
                              step(CupertinoIcons.add, 'Altyazıyı geç göster', () => adj(100)),
                            ]),
                            onTap: ms == 0
                                ? null
                                : () {
                                    setState(() => subDelay = Duration.zero);
                                    _applyDelay();
                                  }),
                        if (!_ext) row(
                          Row(children: [
                            Icon(CupertinoIcons.search, size: 17, color: kAccent),
                            SizedBox(width: 8),
                            Flexible(
                              child: T('Altyazı ara ve indir',
                                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: kAccent)),
                            ),
                          ]),
                          onTap: () {
                            _closeTracks();
                            _subSearch();
                          },
                        ),
                        const SizedBox(height: 8),
                      ]),
                    ),
                    ),
                  ),
                ]),
            ),
          ),
        ),
      ),
    );
  }

  static const _langs = {
    'tr': 'Türkçe', 'en': 'English', 'fa': 'Farsça', 'ar': 'Arapça', 'de': 'Almanca', 'fr': 'Fransızca',
    'es': 'İspanyolca', 'it': 'İtalyanca', 'pt': 'Portekizce', 'ru': 'Rusça', 'all': 'Tüm diller',
  };

  /// Subtitle Downloader eklentisi (web istemcisiyle aynı uçlar)
  Future<void> _subSearch() async {
    hideT?.cancel();
    final id = '${it?['Id']}';
    var lang = _langs.containsKey(api.subLang) ? api.subLang : 'tr';
    final q = TextEditingController();
    var res = <J>[];
    var msg = 'Aranıyor…';
    var started = false;
    String? loadingId;
    await showIosSheet(
      context,
      maxWidth: 760,
      builder: (c) => StatefulBuilder(builder: (c, set) {
        Future<void> search() async {
          set(() {
            msg = 'Aranıyor…';
            res = [];
          });
          try {
            final r = await api.get(
                '/SubtitleDownloader/Search?itemId=$id&language=$lang&query=${Uri.encodeQueryComponent(q.text.trim())}');
            final l = ((r?['results'] as List?) ?? const []).map((e) => J.from(e as Map)).toList();
            int b(dynamic x) => x == true ? 1 : 0;
            l.sort((x, y) {
              final h = b(y['IsHashMatch']) - b(x['IsHashMatch']);
              return h != 0 ? h : b(y['IsReleaseMatch']) - b(x['IsReleaseMatch']);
            });
            if (!c.mounted) return;
            set(() {
              res = l.take(50).toList();
              msg = l.isEmpty ? 'Bu dil için sonuç yok. Başka bir dil ya da başlık dene.' : '';
            });
          } catch (e) {
            if (!c.mounted) return;
            set(() => msg = e is ApiError && e.code == 404
                ? 'Subtitle Downloader eklentisi sunucuda bulunamadı. Eklentiyi kurup sunucuyu yeniden başlat.'
                : tf('Altyazı aranamadı ({e}).', {'e': e}));
          }
        }

        Future<void> download(J x) async {
          set(() => loadingId = '${x['Id']}');
          try {
            final r = await api.post('/SubtitleDownloader/Download', {
              'ItemId': id,
              'SubtitleId': x['Id'],
              'Provider': x['Provider'],
              'Format': x['Format'] ?? 'srt',
              'Language': x['Language'] ?? lang,
              'DownloadUrl': x['DownloadUrl'],
              'FileId': x['FileId'],
            });
            if (r?['Success'] != true) throw Exception(r?['Message'] ?? 'indirilemedi');
            // yeni altyazı akışını görmek için öğeyi tazele (oynatmayı kesmeden)
            final full = await api.item(id);
            final srcs = (full['MediaSources'] as List?) ?? const [];
            final src = srcs.isEmpty ? null : J.from(srcs.first as Map);
            var idx = (r['StreamIndex'] as num?)?.toInt();
            final d = loc;
            if (d != null) {
              // indirilmiş film dosyadan oynuyor: altyazı da telefona insin (internetsiz de dursun)
              final st = ((src?['MediaStreams'] as List?) ?? const []).whereType<Map>().where((s) => s['Index'] == idx).firstOrNull;
              idx = st == null ? null : await Downloads.I.addSub(d, '${src!['Id']}', J.from(st));
              if (idx != null && mounted && '${it?['Id']}' == id) {
                final ud = it?['UserData'];
                setState(() {
                  it = Downloads.I.localItem(d)..['UserData'] = ud;
                  ms = J.from((it!['MediaSources'] as List).first as Map);
                });
              }
            } else if (mounted && src != null && '${it?['Id']}' == id) {
              setState(() {
                it = full;
                ms = src;
              });
            }
            if (c.mounted) Navigator.pop(c);
            if (idx != null) await _selectSub(idx);
            if (mounted) {
              iosToast(context, idx != null ? 'Altyazı indirildi ve açıldı.' : 'Altyazı indirildi; listeden seçebilirsin.',
                  duration: const Duration(seconds: 2));
            }
          } catch (e) {
            if (c.mounted) {
              set(() {
                loadingId = null;
                msg = tf('İndirilemedi: {e}', {'e': e});
              });
            }
          }
        }

        if (!started) {
          started = true;
          Future.microtask(search);
        }
        const muted = TextStyle(color: Color(0x8CF5F5F7), fontSize: 12);
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.viewInsetsOf(c).bottom),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const T('Altyazı ara', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22, letterSpacing: -.5)),
              const SizedBox(height: 12),
              if (kTv)
                TvField(
                  builder: (_, node, editing, on, done) => TvHint(
                    on: on,
                    child: CupertinoTextField(
                      controller: q,
                      focusNode: node,
                      readOnly: !editing,
                      showCursor: editing,
                      placeholder: tx('Başlık (boş bırak: otomatik bulur)'),
                      style: const TextStyle(color: Color(0xFFF5F5F7), fontSize: 16),
                      placeholderStyle: const TextStyle(color: Color(0x8CF5F5F7), fontSize: 16),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(12)),
                      onEditingComplete: () {
                        done();
                        search();
                        tvMove(TraversalDirection.down);
                      },
                    ),
                  ),
                )
              else CupertinoSearchTextField(
                controller: q,
                placeholder: 'Başlık (boş bırak: otomatik bulur)',
                style: const TextStyle(color: Color(0xFFF5F5F7)),
                backgroundColor: Color(0xFFFFFFFF).withAlpha(26),
                onSubmitted: (_) => search(),
              ),
              const SizedBox(height: 10),
              SizedBox(
                height: 34,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final e in _langs.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: kTv ? 12 : 8),
                      child: Pressable(
                        first: lang == e.key,
                        prefer: lang == e.key,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          lang = e.key;
                          search();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: lang == e.key ? kBlue : Color(0xFFFFFFFF).withAlpha(31),
                            borderRadius: BorderRadius.circular(17),
                          ),
                          child: T(e.value,
                              style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: lang == e.key ? kInk : const Color(0xFFF5F5F7))),
                        ),
                      ),
                    ),
                ]),
              ),
              if (msg == 'Aranıyor…')
                const Padding(padding: EdgeInsets.all(24), child: CupertinoActivityIndicator())
              else if (msg.isNotEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 18), child: T(msg, style: muted)),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.only(top: 8, bottom: 12),
                  itemCount: res.length,
                  separatorBuilder: (_, __) => const Hairline(height: 1, color: Color(0x14FFFFFF)),
                  itemBuilder: (_, i) {
                    final x = res[i];
                    final tags = <String?>[
                      x['IsHashMatch'] == true ? 'Tam senkron' : (x['IsReleaseMatch'] == true ? 'Sürüm eşleşti' : null),
                      '${x['Provider'] ?? ''}',
                      '${x['LanguageName'] ?? x['Language'] ?? ''}',
                      if (x['HearingImpaired'] == true) 'İşitme engelli',
                      if (x['DownloadCount'] != null) '${x['DownloadCount']} indirme',
                    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
                    final me = loadingId == '${x['Id']}';
                    return Pressable(
                      inside: true,
                      onTap: loadingId == null ? () => download(x) : null,
                      child: Container(
                        color: Color(0x00000000),
                        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: kTv ? 14 : 0),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${x['ReleaseName'] ?? ''}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
                              const SizedBox(height: 3),
                              T(tags,
                                  style: x['IsHashMatch'] == true
                                      ? TextStyle(color: kAccent, fontSize: 12)
                                      : muted),
                            ]),
                          ),
                          const SizedBox(width: 10),
                          me
                              ? const CupertinoActivityIndicator()
                              : const Icon(CupertinoIcons.arrow_down_circle, size: 24, color: Color(0xB3F5F5F7)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
            ]),
          ),
        );
      }),
    );
    q.dispose();
    _armHide();
  }

  // =================== çizim ===================
  @override
  Widget build(BuildContext context) {
    final i = it;
    final seg = _activeSeg();
    final nearEnd = dur > Duration.zero && dur - pos < const Duration(seconds: 40);
    final showNext = nextEp != null && (nearEnd || seg?.type == 'Outro' || cdT != null);
    final title = i == null
        ? '${widget.item['Name'] ?? ''}'
        : (i['Type'] == 'Episode' ? '${i['SeriesName'] ?? ''}' : '${i['Name'] ?? ''}');
    final sub = i != null && i['Type'] == 'Episode'
        ? '${epMark(i)}  ${i['Name'] ?? ''}'
        : '';
    final cue = shownCue;
    final maxV = max(1.0, dur.inMilliseconds / 1000.0);
    final curV = dragging ? dragV : min(maxV, pos.inMilliseconds / 1000.0);

    final body = CupertinoPageScaffold(
      backgroundColor: _clear ? const Color(0x00000000) : const Color(0xFF000000),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          if (viewOpen) return setState(() => viewOpen = false);
          if (tracksOpen) {
            setState(() => tracksOpen = false);
            return _armHide();
          }
          ui ? setState(() => ui = false) : _showUI();
        },
        onDoubleTapDown: (d) => tapAt = d.localPosition,
        onDoubleTap: () => _seekBy(tapAt.dx < MediaQuery.sizeOf(context).width / 2 ? -10 : 10),
        child: Stack(children: [
          // video
          // (TV'nin doğrudan yolunda film bu sayfanın arkasındaki katmandadır)
          if (!kTv || (_path ?? 0) > 0)
            Positioned.fill(
              child: hctl != null
                  // dokunuşlar oynatıcıya kalsın
                  ? IgnorePointer(child: HdrVideo(controller: hctl!))
                  : vctl != null
                      ? Video(
                          key: ObjectKey(vctl),
                          controller: vctl!,
                          controls: NoVideoControls,
                          fill: Color(0xFF000000),
                          subtitleViewConfiguration: SubtitleViewConfiguration(visible: false),
                        )
                      : const ColoredBox(color: Color(0xFF000000)),
            ),
          if (kTv && _stats.isNotEmpty) Positioned(left: 44, top: 104, width: 400, child: IgnorePointer(child: _statCard())),
          // birlikte izle: kaç kişi, kim katıldı
          if (_sync)
            Positioned(
              top: MediaQuery.paddingOf(context).top + 14,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: AnimatedOpacity(
                    opacity: ui || syncNote != null ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: ValueListenableBuilder<List<String>>(
                      valueListenable: SyncPlay.I.participants,
                      builder: (_, ps, __) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        decoration: BoxDecoration(color: const Color(0xB31C1C1E), borderRadius: BorderRadius.circular(16)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(CupertinoIcons.person_2_fill, size: 15, color: kAccent),
                          const SizedBox(width: 6),
                          Text(syncNote ?? tf('Birlikte izleniyor · {n} kişi', {'n': ps.length}),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // altyazı (bölüm şeridi açıkken şeridin üstündeki boşlukta, aşağıda)
          if (cue != null && (kTv || !(ui && epsOpen)))
            AnimatedPositioned(
              duration: const Duration(milliseconds: 200),
              left: 48,
              right: 48,
              bottom: _subBottom(context),
              child: Center(child: subtitleText(cue)),
            ),
          if (buffering && err.isEmpty) const Center(child: CupertinoActivityIndicator()),
          // yaş kartı
          if (i != null)
            Positioned(
              left: 40,
              top: 76,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: showAge && (ageKey(i['OfficialRating']) != null || descs(i).isNotEmpty) ? 1 : 0,
                  duration: const Duration(milliseconds: 600),
                  child: _ageCard(i),
                ),
              ),
            ),
          // kontroller (A · Cam)
          IgnorePointer(
            ignoring: !ui,
            child: AnimatedOpacity(
              opacity: ui ? 1 : 0,
              duration: const Duration(milliseconds: 250),
              child: Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      const Color(0x99000000),
                      const Color(0x33000000),
                      const Color(0x33000000),
                      epsOpen ? const Color(0xEB000000) : const Color(0xB3000000),
                    ],
                    stops: const [0, .3, .55, 1],
                  ),
                ),
                child: SafeArea(
                  child: Padding(
                    padding: kTv ? const EdgeInsets.fromLTRB(44, 26, 44, 30) : const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(children: [
                      Row(children: [
                        GlassIcon(CupertinoIcons.xmark, tooltip: 'Kapat', onTap: _close),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            T(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                            if (sub.isNotEmpty)
                              T(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xB3F5F5F7), fontSize: 12)),
                          ]),
                        ),
                        Glass(
              blur: 0,
                          radius: 24,
                          padding: const EdgeInsets.all(4),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (epsOpen)
                              _capBtn(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, playing ? 'Duraklat' : 'Oynat', _togglePlay),
                            if (!kTv) _capBtn('sun', 'Görüntü', _openView, on: viewOpen),
                            _capBtn('cc', 'Ses ve altyazı', _toggleTracks, on: tracksOpen, node: kTv ? _capNode : null),
                            if (eps.length > 1) _capBtn('eps', 'Bölümler', _toggleEps, on: epsOpen),
                          ]),
                        ),
                      ]),
                      Expanded(
                        child: epsOpen
                            ? (kTv || cue == null ? const SizedBox() : stripCue(cue))
                            : kTv
                                ? Center(
                                    child: AnimatedOpacity(
                                      opacity: playing || buffering ? 0 : 1,
                                      duration: const Duration(milliseconds: 160),
                                      child: const Icon(CupertinoIcons.play_fill, size: 72, color: Color(0xE6FFFFFF)),
                                    ),
                                  )
                                : Center(
                                child: Row(mainAxisSize: MainAxisSize.min, children: [
                                  _seekBtn(-10),
                                  const SizedBox(width: 52),
                                  Semantics(
                                    button: true,
                                    label: tx(playing ? 'Duraklat' : 'Oynat'),
                                    child: Pressable(
                                      haptic: true,
                                      onTap: _togglePlay,
                                      child: Glass(
              blur: 0,
                                        radius: 42,
                                        color: const Color(0x7326262C),
                                        child: SizedBox(
                                          width: 84,
                                          height: 84,
                                          child: Icon(playing ? CupertinoIcons.pause_fill : CupertinoIcons.play_fill, size: 44, color: Color(0xFFFFFFFF)),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 52),
                                  _seekBtn(10),
                                ]),
                              ),
                      ),
                      _scrubber(maxV, curV),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (c, a) => SizeTransition(
                          sizeFactor: a,
                          axisAlignment: -1,
                          child: FadeTransition(opacity: a, child: c),
                        ),
                        child: epsOpen
                            ? KeyedSubtree(
                                key: const ValueKey('eps'),
                                child: kTv ? FocusScope(node: _strip, child: TvKeys(onEdge: (_) => true, child: _epsStrip())) : _epsStrip())
                            : const SizedBox(width: double.infinity),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
          if (!kTv) _pop(viewOpen, _viewPanel()),
          _pop(tracksOpen && ui, _tracksPanel()),
          // giriş atla / sonraki bölüm
          Positioned(
            right: 40,
            bottom: ui ? 96 : 34,
            child: Row(children: [
              if (seg != null && !(showNext && seg.type == 'Outro'))
                TvHint(on: !ui && !showNext, child: _pill(seg.type == 'Intro' ? 'Girişi atla' : 'Jeneriği atla', () => _seekTo(seg.b, exact: true))),
              if (showNext && cdT != null) ...[
                const SizedBox(width: 10),
                _pill('İzlemeye devam', _cancelCountdown),
                const SizedBox(width: 10),
                TvHint(on: !ui, child: _pill('${tx('Sonraki bölüm')}  $cd', () => _goTo(nextEp!, restart: true), primary: true)),
              ] else if (showNext) ...[
                const SizedBox(width: 10),
                TvHint(on: !ui, child: _pill('Sonraki bölüm  ›', () => _goTo(nextEp!, restart: true), primary: true)),
              ],
            ]),
          ),
          if (err.isNotEmpty)
            Container(
              color: Color(0xDD000000),
              alignment: Alignment.center,
              padding: const EdgeInsets.all(30),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Flexible(child: SingleChildScrollView(child: T(err, textAlign: TextAlign.center))),
                const SizedBox(height: 18),
                TvHint(on: true, child: PillButton('Kapat', onTap: _close)),
              ]),
            ),
        ]),
      ),
    );
    if (!kTv) return body;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _tvBack();
      },
      child: Focus(
        focusNode: _root,
        autofocus: true,
        onKeyEvent: _tvKey,
        // düğmelerden aşağı ya da yana çıkınca kumanda yine oynatıcıyı yönetir
        child: TvKeys(
          onEdge: (_) {
            if (!_root.hasPrimaryFocus) _root.requestFocus();
            return true;
          },
          child: body,
        ),
      ),
    );
  }

  Widget _pill(String t, VoidCallback f, {bool primary = false}) => Pressable(
        haptic: true,
        onTap: f,
        child: primary
            ? Container(
                height: 42,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(21)),
                child: T(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: kInk)),
              )
            : Glass(
              blur: 0,
                radius: 21,
                color: const Color(0x9926262C),
                child: Container(
                  height: 42,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  alignment: Alignment.center,
                  child: T(t, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: Color(0xFFFFFFFF))),
                ),
              ),
      );

  // =================== 3.0 oynatıcı parçaları ===================
  Widget _capBtn(Object i, String label, VoidCallback f, {bool on = false, FocusNode? node}) => Semantics(
        button: true,
        label: tx(label),
        child: Pressable(
          node: node,
          onTap: () {
            HapticFeedback.selectionClick();
            f();
          },
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: on ? kBlue : Color(0x00000000), borderRadius: BorderRadius.circular(19)),
            child: i is IconData
                ? Icon(i, size: 20, color: on ? kInk : Color(0xFFFFFFFF))
                : CustomPaint(painter: _CapIcon(i as String, on ? kInk : Color(0xFFFFFFFF))),
          ),
        ),
      );

  /// iOS menüleri gibi: sağ üstten büyüyerek açılır, küçülerek kapanır.
  Widget _pop(bool open, Widget panel) {
    final p = panel as Positioned;
    return Positioned(
      left: p.left,
      top: p.top,
      right: p.right,
      bottom: p.bottom,
      width: p.width,
      height: p.height,
      child: IgnorePointer(
        ignoring: !open,
        child: AnimatedOpacity(
          opacity: open ? 1 : 0,
          duration: Duration(milliseconds: open ? 180 : 140),
          child: AnimatedScale(
            scale: open ? 1 : .9,
            alignment: Alignment.topRight,
            duration: Duration(milliseconds: open ? 280 : 160),
            curve: open ? Curves.easeOutBack : Curves.easeInCubic,
            child: ExcludeSemantics(
              excluding: !open,
              // TV: kapalı panelin satırlarına odaklanılmasın; açıkken odak dışarı çıkmasın
              child: kTv
                  ? ExcludeFocus(excluding: !open, child: FocusScope(node: _panel, child: TvKeys(onEdge: (_) => true, child: p.child)))
                  : p.child,
            ),
          ),
        ),
      ),
    );
  }

  Widget _seekBtn(int s) => Semantics(
        button: true,
        label: tx(s < 0 ? '10 saniye geri' : '10 saniye ileri'),
        child: Pressable(
          onTap: () {
            HapticFeedback.selectionClick();
            _seekBy(s);
          },
          child: SizedBox(
            width: 56,
            height: 56,
            child: Icon(s < 0 ? CupertinoIcons.gobackward_10 : CupertinoIcons.goforward_10, size: 42, color: Color(0xFFFFFFFF)),
          ),
        ),
      );

  Widget _scrubber(double maxV, double curV) => LayoutBuilder(
        builder: (context, cs) => Stack(clipBehavior: Clip.none, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            SeekBar(
                value: curV.clamp(0, maxV).toDouble(),
                max: maxV,
                active: dragging,
                onChangeStart: (v) {
                  hideT?.cancel();
                  HapticFeedback.selectionClick();
                  setState(() {
                    dragging = true;
                    dragV = v;
                  });
                },
                onChanged: (v) => setState(() => dragV = v),
                onChangeEnd: (v) {
                  _seekTo(Duration(milliseconds: (v * 1000).round()));
                  setState(() => dragging = false);
                  _armHide();
                },
            ),
            const SizedBox(height: 6),
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              T(fmt(dragging ? Duration(milliseconds: (dragV * 1000).round()) : pos),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xCCF5F5F7))),
              T('-${fmt(dur - (dragging ? Duration(milliseconds: (dragV * 1000).round()) : pos))}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xCCF5F5F7))),
            ]),
          ]),
          if (dragging && tp != null)
            Positioned(
              bottom: 40,
              left: ((dragV / maxV).clamp(0.0, 1.0) * (cs.maxWidth - 24) + 12 - 90).clamp(0.0, max(0.0, cs.maxWidth - 180)),
              child: IgnorePointer(child: _thumb(dragV)),
            ),
        ]),
      );

  void _toggleEps() {
    hideT?.cancel();
    setState(() {
      epsOpen = !epsOpen;
      epsSeason = null;
    });
    if (!epsOpen) _armHide();
    if (kTv) {
      _epsScroll = null;
      epsOpen ? _tvFocus(_strip) : _root.requestFocus();
    }
  }

  ScrollController? _epsScroll;

  Widget _epsStrip() {
    final seasons = eps.map((e) => e['ParentIndexNumber'] as num?).toSet().toList();
    final s = epsSeason ?? (it?['ParentIndexNumber'] as num?);
    final list = eps.where((e) => e['ParentIndexNumber'] == s).toList();
    return SizedBox(
      height: kTv ? 212 : 196,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 8),
        SizedBox(
          height: 32,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final x in seasons)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Pressable(
                  onTap: () => setState(() => epsSeason = x),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: x == s ? kBlue : Color(0xFFFFFFFF).withAlpha(26),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: T(x == null || x == 0 ? 'Özel' : tf('{n}. Sezon', {'n': x}),
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: x == s ? kInk : Color(0xFFFFFFFF))),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: ListView.separated(
            // TV: şerit oynayan bölümden açılsın
            controller: kTv ? (_epsScroll ??= ScrollController(initialScrollOffset: max(0, list.indexWhere((e) => e['Id'] == it?['Id']) - 1) * 188.0)) : null,
            clipBehavior: kTv ? Clip.none : Clip.hardEdge,
            padding: kTv ? const EdgeInsets.fromLTRB(7, 6, 7, 10) : null, // çerçeve kırpılmasın
            scrollDirection: Axis.horizontal,
            itemCount: list.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, k) {
              final e = list[k];
              final now = e['Id'] == it?['Id'];
              final ud = (e['UserData'] as Map?) ?? const {};
              final seen = ud['Played'] == true;
              final run = (e['RunTimeTicks'] as num?) ?? 0;
              final pt = (ud['PlaybackPositionTicks'] as num?) ?? 0;
              final frac = now
                  ? (dur.inMilliseconds > 0 ? pos.inMilliseconds / dur.inMilliseconds : 0.0)
                  : (seen ? 1.0 : (run > 0 ? pt / run : 0.0));
              final tag = (e['ImageTags'] as Map?)?['Primary'];
              return Pressable(
                first: now,
                ring: 12,
                onTap: () {
                  if (now) return kTv ? _toggleEps() : null;
                  kTv ? _toggleEps() : setState(() => epsOpen = false);
                  _goTo(e, restart: seen);
                },
                child: SizedBox(
                  width: 176,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 176,
                      height: 99,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: kCard,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: now ? Color(0xFFFFFFFF) : Color(0x1FFFFFFF), width: now ? 2 : 1),
                      ),
                      child: Stack(fit: StackFit.expand, children: [
                        if (tag != null) netImg(api.image('${e['Id']}', 'Primary', tag: '$tag', w: 360)),
                        if (now)
                          Positioned(
                            left: 8,
                            top: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(color: kBlue, borderRadius: BorderRadius.circular(10)),
                              child: const T('Oynatılıyor', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kInk)),
                            ),
                          ),
                        if (seen && !now)
                          Positioned(
                            right: 8,
                            top: 8,
                            child: Container(
                              width: 22,
                              height: 22,
                              decoration: BoxDecoration(color: const Color(0xBF26262C), borderRadius: BorderRadius.circular(11)),
                              child: const Icon(CupertinoIcons.checkmark, size: 14, color: Color(0xFFFFFFFF)),
                            ),
                          ),
                        Align(
                          alignment: Alignment.bottomLeft,
                          child: FractionallySizedBox(
                            widthFactor: frac.clamp(0.0, 1.0).toDouble(),
                            child: Container(height: 3, color: Color(0xFFFFFFFF)),
                          ),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 6),
                    Text('${e['IndexNumber'] ?? ''}. ${e['Name'] ?? ''}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    T(rt(e['RunTimeTicks']), style: const TextStyle(fontSize: 11, color: Color(0x8CF5F5F7))),
                  ]),
                ),
              );
            },
          ),
        ),
      ]),
    );
  }

  Future<void> _ensureBright() async {
    if (bright != null) return;
    try {
      bright = await ScreenBrightness().current;
    } catch (_) {
      bright = .5;
    }
  }

  Future<void> _setBright(double v) async {
    bright = v.clamp(0.0, 1.0);
    brightTouched = true;
    try {
      await ScreenBrightness().setScreenBrightness(bright!);
    } catch (_) {}
  }

  void _eq(String k, double v) {
    eq[k] = v;
    try {
      (player.platform as dynamic).setProperty(k, '${v.round()}');
    } catch (_) {}
  }

  Future<void> _openView() async {
    hideT?.cancel();
    await _ensureBright();
    if (!mounted) return;
    setState(() {
      viewOpen = true;
      ui = false;
    });
  }

  Future<void> _resetView() async {
    for (final k in eq.keys.toList()) {
      _eq(k, 0);
    }
    if (brightTouched) {
      try {
        await ScreenBrightness().resetScreenBrightness();
      } catch (_) {}
      brightTouched = false;
      bright = null;
      await _ensureBright();
    }
    if (mounted) setState(() {});
  }

  Widget _viewSlider(String label, String value, double v, double lo, double hi, ValueChanged<double> f) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            T(label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            T(value, style: const TextStyle(fontSize: 13, color: Color(0x99F5F5F7))),
          ]),
          SizedBox(
            width: double.infinity,
            child: CupertinoSlider(
                value: v.clamp(lo, hi), min: lo, max: hi, onChanged: f, activeColor: const Color(0xFFFFFFFF), thumbColor: const Color(0xFFFFFFFF)),
          ),
        ]),
      );

  Widget _viewPanel() {
    String sign(double v) => v > 0 ? '+${v.round()}' : '${v.round()}';
    return Positioned(
      right: 16,
      top: 12,
      bottom: 12,
      width: 320,
      child: SafeArea(
        left: false,
        child: GestureDetector(
          onTap: () {},
          child: Glass(
              blur: 0,
            radius: 26,
            color: const Color(0xD920202A),
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 8),
            child: ListView(padding: EdgeInsets.zero, children: [
              Row(children: [
                const Expanded(child: T('Görüntü', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
                Pressable(
                  onTap: _resetView,
                  child: Container(
                    height: 30,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: Color(0xFFFFFFFF).withAlpha(26), borderRadius: BorderRadius.circular(15)),
                    child: const T('Sıfırla', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ),
                ),
              ]),
              const SizedBox(height: 10),
              const T('EKRAN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1, color: Color(0x80F5F5F7))),
              const SizedBox(height: 6),
              _viewSlider('Ekran parlaklığı', pct(bright ?? .5), bright ?? .5, 0, 1, (v) {
                _setBright(v);
                setState(() {});
              }),
              const SizedBox(height: 4),
              const T('VİDEO', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1, color: Color(0x80F5F5F7))),
              const SizedBox(height: 6),
              for (final k in eq.keys)
                _viewSlider(_eqNames[k]!, sign(eq[k]!), eq[k]!, -50, 50, (v) {
                  _eq(k, v);
                  setState(() {});
                }),
              const SizedBox(height: 10),
              const T('DOSYA BİLGİSİ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, letterSpacing: 1, color: Color(0x80F5F5F7))),
              const SizedBox(height: 6),
              for (final r in _infoRows())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 92,
                      child: T(r.$1, style: const TextStyle(fontSize: 13, color: Color(0x99F5F5F7))),
                    ),
                    Expanded(child: T(r.$2, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
                  ]),
                ),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _ageCard(J i) {
    final a = ageLabel(i['OfficialRating']);
    final ds = descs(i);
    final line = [if (a != null) a, ...ds.map((d) => kDesc[d]!)].join(' · ');
    return Glass(
              blur: 0,
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      child: T(line, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
    );
  }
}

/// Bölüm şeridi açıkken altyazı: şeritle üst çubuğun arasında kalan boşluğun altında, sığmazsa küçülerek.
Widget stripCue(String text) => LayoutBuilder(
      builder: (_, c) => Align(
        alignment: Alignment.bottomCenter,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: c.maxWidth - 64), child: subtitleText(text)),
        ),
      ),
    );

/// Ayarlardaki altyazı görünümüyle (boyut, renk, arka plan) altyazı satırı. Ayarlar ekranındaki önizleme de bunu kullanır.
Widget subtitleText(String text, {double scale = 1}) {
  final api = Api.I;
  final bg = api.subBg;
  final t = T(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontSize: (kTv ? 28 : 21) * api.subSize * scale, // televizyona uzaktan bakılır
      fontWeight: FontWeight.w600,
      color: api.subColor == 1 ? const Color(0xFFFFE14D) : Color(0xFFFFFFFF),
      height: 1.25,
      shadows: bg == 0
          ? const [
              Shadow(blurRadius: 4, color: Color(0xFF000000)),
              Shadow(blurRadius: 2, color: Color(0xFF000000), offset: Offset(1, 1)),
              Shadow(blurRadius: 2, color: Color(0xFF000000), offset: Offset(-1, -1)),
            ]
          : null,
    ),
  );
  if (bg == 0) return t;
  return Container(
    padding: EdgeInsets.symmetric(horizontal: 10 * scale, vertical: 4 * scale),
    decoration: BoxDecoration(
      color: bg == 1 ? const Color(0x99000000) : Color(0xFF000000),
      borderRadius: BorderRadius.circular(4),
    ),
    child: t,
  );
}

/// Tasarımdaki çizgisel simgeler (24'lük ızgara): Görüntü, Ses ve altyazı, Bölümler
class _CapIcon extends CustomPainter {
  final String kind;
  final Color color;
  const _CapIcon(this.kind, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final k = (kind == 'sun' ? 19 : 20) / 24;
    canvas.translate((size.width - 24 * k) / 2, (size.height - 24 * k) / 2);
    canvas.scale(k);
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void line(double a, double b, double c, double d) => canvas.drawLine(Offset(a, b), Offset(c, d), pen);
    switch (kind) {
      case 'sun':
        canvas.drawCircle(const Offset(12, 12), 4, pen);
        line(12, 2, 12, 4);
        line(12, 20, 12, 22);
        line(2, 12, 4, 12);
        line(20, 12, 22, 12);
        line(4.9, 4.9, 6.3, 6.3);
        line(17.7, 17.7, 19.1, 19.1);
        line(4.9, 19.1, 6.3, 17.7);
        line(17.7, 6.3, 19.1, 4.9);
      case 'cc':
        canvas.drawRRect(RRect.fromLTRBR(3, 5, 21, 19, const Radius.circular(3)), pen);
        line(7, 13, 11, 13);
        line(13, 13, 17, 13);
        line(7, 16, 17, 16);
      case 'eps':
        canvas.drawRRect(RRect.fromLTRBR(3, 6, 16, 18, const Radius.circular(2)), pen);
        line(19, 8, 19, 16);
        line(22, 9.5, 22, 14.5);
    }
  }

  @override
  bool shouldRepaint(_CapIcon o) => o.kind != kind || o.color != color;
}
