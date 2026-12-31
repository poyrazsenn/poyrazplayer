import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'util.dart';
import 'version.dart';
import 'welcome.dart';
import 'whats_new.g.dart';
import 'l10n.dart';

/// "1.2.3-beta.4" → karşılaştırılabilir parçalar. Ön sürüm, aynı numaralı kararlı sürümden eskidir.
int compareVersions(String a, String b) {
  List<int> nums(String v) {
    final core = v.trim().replaceFirst(RegExp(r'^v'), '').split('-').first;
    final p = core.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    while (p.length < 3) {
      p.add(0);
    }
    return p;
  }

  // alpha < beta < rc < kararlı; aynı etikette sondaki sayı
  int pre(String v) {
    final i = v.indexOf('-');
    if (i < 0) return 1 << 30; // kararlı
    final tail = v.substring(i + 1).toLowerCase();
    final rank = tail.startsWith('rc') ? 3 : tail.startsWith('beta') ? 2 : tail.startsWith('alpha') ? 1 : 0;
    final m = RegExp(r'(\d+)$').firstMatch(tail);
    return rank * 100000 + (m == null ? 0 : int.parse(m.group(1)!));
  }

  final x = nums(a), y = nums(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return pre(a).compareTo(pre(b));
}

/// Güncellemeden sonraki ilk açılışta bir kez: 4.0'a yeni geçene tam ekran karşılama, sonraki küçük güncellemelerde
/// o sürümün yenilikleri. Uygulamayı yeni kurana açılmaz, onun için zaten her şey yeni.
/// Ayarlar → "Bu sürümdeki yenilikler" [force] ile açar.
Future<void> showWhatsNew(BuildContext context, {bool force = false}) async {
  final p = Api.I.prefs;
  final seen = p.getString('seenver') ?? '';
  if (!force && seen == kVersion) return;
  final tour = 'tour${kVersion.split('.').first}';
  final first = !(p.getBool(tour) ?? false);
  await p.setString('seenver', kVersion);
  await p.setBool(tour, true);
  if (!force && seen.isEmpty) return;
  if (!context.mounted) return;
  final current = prettyVersion(kVersion).split(' ').first == kBigVersion; // 4.0 ve betaları
  if (kHighlights.isNotEmpty && (force ? current || kWhatsNew.isEmpty : first)) {
    await Navigator.of(context, rootNavigator: true)
        .push(CupertinoPageRoute(fullscreenDialog: true, builder: (_) => const BigNewsPage()));
  } else if (kWhatsNew.isNotEmpty) {
    await showSmallWhatsNew(context);
  }
}

const kRepo = 'poyrazsenn/poyrazplayer';

/// "v3.0.0-beta.16" → "3.0 beta 16"
String prettyVersion(String v) {
  final t = v.replaceFirst(RegExp(r'^v'), '');
  final core = t.split('-').first.split('.');
  final short = core.length >= 3 && core[2] == '0' ? '${core[0]}.${core[1]}' : core.join('.');
  final pre = t.contains('-') ? t.substring(t.indexOf('-') + 1).replaceFirst('.', ' ').replaceFirst(RegExp(r'^rc'), 'RC') : '';
  return pre.isEmpty ? short : '$short $pre';
}

/// Uygulama açılınca (6 saatte bir) ve Profil → Güncellemeleri denetle'den:
/// GitHub'daki sürümlere bakar. Beta kullanıyorsan betaları da gösterir.
Future<void> checkUpdate(BuildContext context, {bool manual = false}) async {
  if (kStore) return; // App Store / TestFlight güncellemeyi kendisi yapar
  final api = Api.I;
  final p = api.prefs;
  final now = DateTime.now().millisecondsSinceEpoch;
  if (!manual && now - (p.getInt('updAt') ?? 0) < 6 * 3600 * 1000) return;
  String? tag, ipa, body;
  try {
    final r = await http.get(Uri.parse('https://api.github.com/repos/$kRepo/releases?per_page=20'),
        headers: {'Accept': 'application/vnd.github+json'}).timeout(const Duration(seconds: 15));
    if (r.statusCode != 200) throw Exception('GitHub ${r.statusCode}');
    final beta = kVersion.contains('-');
    for (final x in (jsonDecode(utf8.decode(r.bodyBytes)) as List).cast<Map>()) {
      if (x['draft'] == true || (!beta && x['prerelease'] == true)) continue;
      final t = '${x['tag_name'] ?? ''}';
      if (t.isEmpty || !t.startsWith('v')) continue; // tema-v… gibi eklenti sürümlerini atla
      if (tag == null || compareVersions(t, tag) > 0) {
        tag = t;
        body = '${x['body'] ?? ''}';
        ipa = ((x['assets'] as List?) ?? const [])
            .cast<Map>()
            .map((a) => '${a['browser_download_url'] ?? ''}')
            .firstWhere((u) => u.endsWith('.ipa'), orElse: () => '${x['html_url'] ?? ''}');
      }
    }
    await p.setInt('updAt', now);
  } catch (_) {
    if (manual && context.mounted) {
      await _say(context, 'Denetlenemedi', 'GitHub\'a ulaşılamadı. İnternet bağlantını kontrol edip tekrar dene.');
    }
    return;
  }
  if (!context.mounted) return;
  if (tag == null || compareVersions(tag, kVersion) <= 0) {
    if (manual) await _say(context, 'Güncelsin', tf('Poyraz Player {v} en yeni sürüm.', {'v': prettyVersion(kVersion)}));
    return;
  }
  if (!manual && p.getString('skipver') == tag) return;
  // sadece bu sürümün "Yenilikler" bölümü (önceki betalarınkiler değil)
  var sec = body ?? '';
  final yi = sec.indexOf('**Yenilikler**');
  if (yi >= 0) {
    sec = sec.substring(yi + 14);
    final end = sec.indexOf('\n**');
    if (end >= 0) sec = sec.substring(0, end);
  }
  final news = RegExp(r'^- \*\*(.+?):?\*\*', multiLine: true)
      .allMatches(sec)
      .map((m) => m.group(1)!.replaceAll(RegExp(r':$'), ''))
      .take(4)
      .toList();
  final t = tag;
  final dl = ipa ?? '';
  await showCupertinoDialog(
    context: context,
    builder: (c) => CupertinoAlertDialog(
      title: T(tf('Poyraz Player {v} hazır', {'v': prettyVersion(t)})),
      content: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: T(
          'Sende ${prettyVersion(kVersion)} var.'
          '${news.isNotEmpty ? '\n\nYenilikler:\n${news.map((n) => '• $n').join('\n')}' : ''}'
          '\n\nSideStore kullanıyorsan: SideStore → My Apps\'ta güncelle. '
          'Ya da "İndir"e bas, IPA\'yı SideStore\'da + ile veya Sideloadly ile kur. Girişlerin ve indirdiklerin silinmez.',
          textAlign: TextAlign.left,
        ),
      ),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () {
            Navigator.pop(c);
            if (dl.isNotEmpty) launchUrl(Uri.parse(dl), mode: LaunchMode.externalApplication);
          },
          child: const T('İndir'),
        ),
        CupertinoDialogAction(onPressed: () => Navigator.pop(c), child: const T('Sonra')),
        CupertinoDialogAction(
          isDestructiveAction: true,
          onPressed: () {
            p.setString('skipver', t);
            Navigator.pop(c);
          },
          child: const T('Bu sürümü atla'),
        ),
      ],
    ),
  );
}

Future<void> _say(BuildContext context, String title, String msg) => showCupertinoDialog(
      context: context,
      builder: (c) => CupertinoAlertDialog(
        title: T(title),
        content: T(msg),
        actions: [CupertinoDialogAction(isDefaultAction: true, onPressed: () => Navigator.pop(c), child: const T('Tamam'))],
      ),
    );

// ---------------- Uzaktan ayar ve zorunlu güncelleme ----------------
/// GitHub'daki küçük ayar dosyası (sidestore dalında, derleme tetiklemez).
/// {"minVersion": "3.0.0", ...} — ileride Wrapped gibi özelliklerin anahtarları da burada.
/// App Store sayfası: güncelleme gerekince buraya yönlendirilir.
const kAppStore = 'https://apps.apple.com/app/id6846407249';

const kRemoteConfig = 'https://raw.githubusercontent.com/$kRepo/sidestore/config.json';

class RemoteConfig {
  RemoteConfig._();
  static final I = RemoteConfig._();
  Map<String, dynamic> data = {};
  /// Son fetch internetten mi geldi (false: önbellekten)
  bool live = false;

  /// Son okunan ayar (internet yoksa bir önceki).
  Future<Map<String, dynamic>> fetch() async {
    final p = Api.I.prefs;
    try {
      final r = await http
          .get(Uri.parse('$kRemoteConfig?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}'))
          .timeout(const Duration(seconds: 6));
      if (r.statusCode == 200) {
        data = (jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast<String, dynamic>();
        live = true;
        await p.setString('rcfg', jsonEncode(data));
        return data;
      }
    } catch (_) {}
    live = false;
    try {
      data = (jsonDecode(p.getString('rcfg') ?? '{}') as Map).cast<String, dynamic>();
    } catch (_) {}
    return data;
  }
}

/// Yüklü sürüm, ayar dosyasındaki "minVersion"dan eskiyse geçilemeyen güncelleme sayfası.
/// Sadece internetten o an okunabildiğinde engeller: çevrimdışıyken indirdiklerin hep izlenebilir.
bool _requiredShown = false;

Future<bool> checkRequired(BuildContext context) async {
  if (_requiredShown) return true; // sayfa zaten açık
  final cfg = await RemoteConfig.I.fetch();
  final fresh = RemoteConfig.I.live && cfg.isNotEmpty;
  // App Store sürümü kendi alt sınırına bakar (eski SideStore sürümleri minVersion'a)
  final min = '${cfg[kStore ? 'minStoreVersion' : 'minVersion'] ?? ''}';
  if (!fresh || min.isEmpty || compareVersions(kVersion, min) >= 0 || !context.mounted || _requiredShown) return false;
  _requiredShown = true;
  await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    opaque: true,
    pageBuilder: (_, __, ___) => _UpdateRequired(min: min, note: '${cfg['minNote'] ?? ''}'),
    transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
  ));
  return true;
}

class _UpdateRequired extends StatelessWidget {
  final String min, note;
  const _UpdateRequired({required this.min, required this.note});
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: CupertinoPageScaffold(
        backgroundColor: const Color(0xFF0B0B0D),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(children: [
              const Spacer(flex: 3),
              const Icon(CupertinoIcons.arrow_down_circle_fill, size: 72, color: Color(0xFFFFC98F)),
              const SizedBox(height: 24),
              const T('Güncelleme gerekli',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFF5F5F7), fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.5)),
              const SizedBox(height: 12),
              T(
                note.isNotEmpty
                    ? note
                    : '${tf('Sende Poyraz Player {v} var. Bu sürüm artık desteklenmiyor.', {'v': prettyVersion(kVersion)})} '
                        '${kStore ? tx('Devam etmek için App Store\'dan güncelle.') : tx('Poyraz Player artık App Store\'da: güncel sürümü oradan ücretsiz indirebilirsin.')}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0x99F5F5F7), fontSize: 16, height: 1.45),
              ),
              const Spacer(flex: 4),
              SizedBox(
                width: double.infinity,
                child: CupertinoButton(
                  color: const Color(0xFFF5F5F7),
                  borderRadius: BorderRadius.circular(28),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  onPressed: () {
                    final u = '${RemoteConfig.I.data['storeUrl'] ?? ''}';
                    launchUrl(Uri.parse(u.startsWith('https://') ? u : kAppStore), mode: LaunchMode.externalApplication);
                  },
                  child: T(kStore ? "App Store'da güncelle" : "App Store'dan indir",
                      style: const TextStyle(color: Color(0xFF0B0B0D), fontSize: 17, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 14),
              if (!kStore)
                const T(
                'App Store sürümü ayrı bir uygulama olarak kurulur. Giriş yapınca ayarların Jellyfin hesabından geri gelir; '
                'indirdiğin bölümleri yeniden indirmen gerekir. Kurduktan sonra bu uygulamayı silebilirsin.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0x66F5F5F7), fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 20),
            ]),
          ),
        ),
      ),
    );
  }
}
