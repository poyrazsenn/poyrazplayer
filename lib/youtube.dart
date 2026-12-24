import 'package:flutter/cupertino.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import 'api.dart';
import 'l10n.dart';
import 'nav.dart';
import 'theme_music.dart';
import 'tv.dart';
import 'widgets.dart';

/// YouTube bağlantısından video kimliği (watch?v=, youtu.be/, embed/, shorts/); değilse null.
String? youtubeId(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null) return null;
  final host = u.host.toLowerCase().replaceFirst(RegExp(r'^(www|m)\.'), '');
  String? id;
  if (host == 'youtu.be') {
    id = u.pathSegments.isNotEmpty ? u.pathSegments.first : null;
  } else if (host == 'youtube.com' || host == 'youtube-nocookie.com') {
    id = u.queryParameters['v'];
    if (id == null && u.pathSegments.length >= 2 && ['embed', 'shorts', 'v'].contains(u.pathSegments.first)) {
      id = u.pathSegments[1];
    }
  }
  return id != null && RegExp(r'^[A-Za-z0-9_-]{6,20}$').hasMatch(id) ? id : null;
}

/// Fragmanı uygulama içinde açar: YouTube ise kendi fragman ekranımızda (YouTube'un gömülü
/// oynatıcısı), değilse tarayıcıda. Tema müziği susar, sayfa fragmanı (yerel) durur.
Future<void> openTrailer(BuildContext c, String url, {String title = ''}) async {
  final id = youtubeId(url);
  if (id == null) {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    return;
  }
  ThemeMusic.I.stop(hard: true);
  if (kTv) {
    // TV'nin kendi YouTube uygulaması kumandayla çalışır; gömülü oynatıcı fare bekliyor
    final ok = await launchUrl(Uri.parse('https://www.youtube.com/watch?v=$id'), mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && c.mounted) iosToast(c, 'YouTube açılamadı.');
    return;
  }
  playerOpen.value = true;
  await Navigator.of(c, rootNavigator: true).push(PageRouteBuilder(
    opaque: true,
    fullscreenDialog: true,
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (_, __, ___) => YoutubeTrailerScreen(id: id, title: title),
    transitionsBuilder: (_, a, __, child) {
      final t = CurvedAnimation(parent: a, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
      return FadeTransition(opacity: t, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(t), child: child));
    },
  ));
  playerOpen.value = false;
}

/// Duyurunun sunucuya indirilmiş fragmanı: Poyraz Player'ın kendi oynatıcısında.
/// Duyurunun sunucuya indirilmiş fragmanı
String announceTrailerUrl(String id) => '${Api.I.url}/PoyrazTema/Announce/$id/Trailer?ApiKey=${Api.I.token}';

Future<void> openAnnounceTrailer(BuildContext c, String id, {String title = ''}) {
  return openPlayer(c, {
    'Id': 'announce-$id',
    'Name': title,
    '_url': announceTrailerUrl(id),
    'MediaSources': [
      {'Id': 'announce', 'MediaStreams': <Map>[]}
    ],
  });
}

class YoutubeTrailerScreen extends StatefulWidget {
  final String id;
  final String title;
  const YoutubeTrailerScreen({super.key, required this.id, this.title = ''});
  @override
  State<YoutubeTrailerScreen> createState() => _YoutubeTrailerScreenState();
}

class _YoutubeTrailerScreenState extends State<YoutubeTrailerScreen> {
  // YouTube gömülü oynatıcı, sayfanın bir kaynağı (Referer) olmadan açılmıyor (hata 153)
  static const _base = 'https://poyrazsenn.github.io/';
  late final WebViewController web;
  bool ready = false;

  @override
  void initState() {
    super.initState();
    final params = WebKitWebViewControllerCreationParams(
      allowsInlineMediaPlayback: true,
      mediaTypesRequiringUserAction: const <PlaybackMediaTypes>{},
    );
    web = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF000000))
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) {
          if (mounted) setState(() => ready = true);
        },
        onNavigationRequest: (r) {
          // Oynatıcının kendi içi serbest; YouTube logosu vb. ana sayfayı değiştirmek isterse YouTube'da aç
          if (!r.isMainFrame || r.url.startsWith(_base) || r.url == 'about:blank') return NavigationDecision.navigate;
          launchUrl(Uri.parse(r.url), mode: LaunchMode.externalApplication);
          return NavigationDecision.prevent;
        },
      ))
      ..loadHtmlString(_html(widget.id), baseUrl: _base);
  }

  static String _html(String id) => '''<!DOCTYPE html>
<html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no">
<style>html,body{margin:0;height:100%;background:#000;overflow:hidden}
.w{position:absolute;inset:0;display:flex;align-items:center;justify-content:center}
iframe{width:100%;aspect-ratio:16/9;max-height:100%;border:0}</style></head>
<body><div class="w"><iframe src="https://www.youtube-nocookie.com/embed/$id?autoplay=1&playsinline=1&rel=0&modestbranding=1&origin=${Uri.encodeComponent(_base.substring(0, _base.length - 1))}"
allow="autoplay; encrypted-media; picture-in-picture; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe></div></body></html>''';

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFF000000),
      child: Stack(children: [
        Positioned.fill(child: WebViewWidget(controller: web)),
        if (!ready) const Center(child: CupertinoActivityIndicator(radius: 14, color: Color(0xFFFFFFFF))),
        Positioned(
          top: top + 8,
          left: 12,
          right: 12,
          child: Row(children: [
            Pressable(
              onTap: () => Navigator.of(context).pop(),
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: Color(0x33FFFFFF), shape: BoxShape.circle),
                child: const Icon(CupertinoIcons.xmark, size: 18, color: Color(0xFFFFFFFF)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: widget.title.isEmpty
                  ? const T('Fragman', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700))
                  : Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFFFFFFFF))),
            ),
          ]),
        ),
      ]),
    );
  }
}
