import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:video_player/video_player.dart';

import 'api.dart';
import 'nav.dart';
import 'theme_music.dart';
import 'tv.dart';
import 'widgets.dart';

const kTrailerModes = {'on': 'Açık', 'wifi': 'Sadece Wi-Fi', 'off': 'Kapalı'};

/// Detay sayfasının üst görseli. Önce tema müziği çalar; sunucuda yerel fragman varsa
/// (Poyraz Tema → trailers/) arkada hazırlanır, hazır olunca müzik kısılıp susar ve
/// fragman sesli başlar (Netflix gibi). Bitince görsel ve tema müziği geri gelir.
/// Sayfa görünmezken, oynatıcı açıkken ve uygulama arka plandayken durur.
class TrailerBackdrop extends StatefulWidget {
  final String itemId;
  final String? trailerId;
  final Widget image;
  final double height;
  final EdgeInsets buttonPad;
  /// Fragmanın kendi ses düğmesi görünürken true: sayfa tema müziği düğmesini gizler (üst üste binmesin)
  final ValueNotifier<bool>? buttonShown;

  /// Duyurulan yapımın fragmanı: Jellyfin öğesi olmadığı için adresi doğrudan verilir. Tema müziği de yoktur,
  /// o yüzden 20 saniye beklemeden başlar.
  final String? url;
  const TrailerBackdrop({super.key, required this.itemId, required this.trailerId, required this.image, required this.height,
      this.buttonPad = const EdgeInsets.all(14), this.buttonShown, this.url});
  @override
  State<TrailerBackdrop> createState() => _TrailerBackdropState();
}

class _TrailerBackdropState extends State<TrailerBackdrop> with WidgetsBindingObserver {
  VideoPlayerController? c;
  Timer? wait;
  bool shown = false, ended = false, active = true, starting = false;
  /// Sayfa açılınca tema müziği bu kadar çalsın, sonra fragman (Netflix gibi)
  Duration get musicFirst => Duration(seconds: widget.url == null ? 20 : 3);
  final DateTime opened = DateTime.now();
  Timer? ramp;
  ScrollPosition? pos;

  bool get muted => Api.I.trailerMuted;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    playerOpen.addListener(_sync);
    _schedule();
  }

  @override
  void didUpdateWidget(TrailerBackdrop old) {
    super.didUpdateWidget(old);
    if (old.trailerId != widget.trailerId && c == null) _schedule();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final p = Scrollable.maybeOf(context)?.position;
    if (p != pos) {
      pos?.removeListener(_sync);
      pos = p?..addListener(_sync);
    }
    _sync();
  }

  bool get _visible {
    if (!mounted || playerOpen.value || !TickerMode.of(context)) return false;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    final px = pos?.hasPixels == true ? pos!.pixels : 0.0;
    return px < widget.height * .6;
  }

  /// TV: film açılınca fragman çipin çözücüsünü bırakır. Küçük cihazlarda aynı anda iki çözücü olmayabiliyor; dolu
  /// bulan film işlemciyle çözülür ve kasar.
  void _free() {
    final v = c;
    if (v == null) return;
    v.removeListener(_tick);
    v.dispose();
    ramp?.cancel();
    setState(() {
      c = null;
      shown = false;
      ended = true;
    });
  }

  void _sync() {
    if (kTv && playerOpen.value) return _free();
    final v = c;
    if (v == null || !v.value.isInitialized || ended) return;
    final go = _visible && active;
    if (go && !v.value.isPlaying) {
      v.play();
      if (!muted) ThemeMusic.I.stop(ifOwner: widget.itemId);
    } else if (!go && v.value.isPlaying) {
      v.pause();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    active = s == AppLifecycleState.resumed;
    _sync();
  }

  Future<bool> _allowed() async {
    final m = Api.I.trailerMode;
    if (m == 'off') return false;
    if (m == 'on') return true;
    try {
      final r = await Connectivity().checkConnectivity();
      return r.contains(ConnectivityResult.wifi) || r.contains(ConnectivityResult.ethernet);
    } catch (_) {
      return true;
    }
  }

  void _schedule() {
    wait?.cancel();
    if (widget.trailerId == null) return;
    // fragman 20. saniyede başlar; birkaç saniye önceden arkada hazırlanır ki beklemesin
    final left = musicFirst - const Duration(seconds: 5) - DateTime.now().difference(opened);
    wait = Timer(left.isNegative ? Duration.zero : left, _start);
  }

  Future<void> _start() async {
    if (!mounted || c != null || starting || widget.trailerId == null) return;
    starting = true;
    try {
      if (!await _allowed() || !mounted) return;
      final api = Api.I;
      final v = VideoPlayerController.networkUrl(
        Uri.parse(widget.url ?? '${api.url}/Videos/${widget.trailerId}/stream.mp4?static=true&MediaSourceId=${widget.trailerId}&ApiKey=${api.token}'),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      try {
        await v.initialize().timeout(const Duration(seconds: 20));
      } catch (_) {
        v.dispose();
        return;
      }
      if (!mounted || (kTv && playerOpen.value)) {
        v.dispose();
        return;
      }
      await v.setVolume(0);
      v.addListener(_tick);
      setState(() => c = v);
      // 20. saniyeyi ve görünür olmayı bekle (başka sayfa açıksa ya da aşağı kaydırılmışsa)
      while (mounted && c == v && (!(_visible && active) || DateTime.now().difference(opened) < musicFirst)) {
        await Future.delayed(const Duration(milliseconds: 500));
      }
      if (!mounted || c != v) return;
      if (!muted) ThemeMusic.I.stop(ifOwner: widget.itemId, fadeMs: 2000); // müzik 2 sn'de kısılır, fragman yükselir
      await v.play();
      if (mounted) setState(() => shown = true);
      _fadeIn(v);
    } finally {
      starting = false;
    }
  }

  /// Ses birden patlamasın: müzik kısılırken fragmanın sesi 2 sn'de yükselir
  void _fadeIn(VideoPlayerController v) {
    ramp?.cancel();
    if (muted) return;
    final t0 = DateTime.now();
    ramp = Timer.periodic(const Duration(milliseconds: 50), (t) {
      final k = (DateTime.now().difference(t0).inMilliseconds / 2000).clamp(0.0, 1.0);
      if (c != v || muted) {
        t.cancel();
        return;
      }
      v.setVolume(Curves.easeIn.transform(k));
      if (k >= 1) t.cancel();
    });
  }

  void _tick() {
    final v = c;
    if (v == null || ended) return;
    final val = v.value;
    if (val.isInitialized && val.duration > Duration.zero && val.position >= val.duration - const Duration(milliseconds: 300) && !val.isPlaying) {
      setState(() {
        ended = true;
        shown = false;
      });
      // görsel ve tema müziği geri gelsin
      if (widget.url == null) ThemeMusic.I.start(widget.itemId);
    }
  }

  void _button() {
    final v = c;
    if (v == null) return;
    if (ended) {
      setState(() {
        ended = false;
        shown = true;
      });
      if (!muted) ThemeMusic.I.stop(ifOwner: widget.itemId);
      v.seekTo(Duration.zero);
      v.setVolume(0);
      v.play();
      _fadeIn(v);
      return;
    }
    setState(() => Api.I.trailerMuted = !muted);
    ramp?.cancel();
    v.setVolume(muted ? 0 : 1);
    if (!muted) ThemeMusic.I.stop(ifOwner: widget.itemId);
  }

  @override
  void dispose() {
    final n = widget.buttonShown;
    if (n != null && n.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          n.value = false;
        } catch (_) {} // sayfa da kapandıysa
      });
    }
    wait?.cancel();
    ramp?.cancel();
    pos?.removeListener(_sync);
    playerOpen.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
    c?.removeListener(_tick);
    c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = c;
    final btn = v != null && (shown || ended);
    final n = widget.buttonShown;
    if (n != null && n.value != btn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => n.value = btn);
    }
    return Stack(fit: StackFit.expand, children: [
      widget.image,
      if (v != null && v.value.isInitialized)
        AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: const Duration(milliseconds: 1800),
          curve: Curves.easeInOut,
          child: IgnorePointer(
            // hafif yakından başlayıp yerine oturur; taşan kısım kesilir
            child: ClipRect(
              child: AnimatedScale(
                scale: shown ? 1 : 1.08,
                duration: const Duration(milliseconds: 2600),
                curve: Curves.easeOutCubic,
                child: FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(width: v.value.size.width, height: v.value.size.height, child: VideoPlayer(v)),
                ),
              ),
            ),
          ),
        ),
      if (btn)
        Align(
          alignment: Alignment.bottomRight,
          child: Padding(
            padding: widget.buttonPad,
            child: MuteButton(
              on: !muted,
              icon: ended ? CupertinoIcons.arrow_counterclockwise : null,
              label: ended ? 'Fragmanı yeniden oynat' : (muted ? 'Fragmanın sesini aç' : 'Fragmanın sesini kapat'),
              onTap: _button,
            ),
          ),
        ),
    ]);
  }
}

/// Yerel fragmanlardan ilki (Poyraz Tema'nın indirdiği ya da elle konmuş)
String? pickTrailer(List<J> local) => local.isEmpty ? null : '${local.first['Id']}';

/// Yeni Jellyfin'de /Items/{id}/LocalTrailers; eskisinde /Users/{u}/Items/{id}/LocalTrailers
Future<List<J>> localTrailers(String id) async {
  final api = Api.I;
  for (final p in ['/Items/$id/LocalTrailers?userId=${api.uid}', '/Users/${api.uid}/Items/$id/LocalTrailers']) {
    try {
      return await api.items(p);
    } catch (_) {}
  }
  return const [];
}

Future<List<J>> specialFeatures(String id) async {
  final api = Api.I;
  for (final p in ['/Items/$id/SpecialFeatures?userId=${api.uid}', '/Users/${api.uid}/Items/$id/SpecialFeatures']) {
    try {
      return await api.items(p);
    } catch (_) {}
  }
  return const [];
}
