import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'util.dart';
import 'version.dart';
import 'whats_new.g.dart';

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

  int pre(String v) {
    final i = v.indexOf('-');
    if (i < 0) return 1 << 30; // kararlı
    final m = RegExp(r'(\d+)$').firstMatch(v.substring(i));
    return m == null ? 0 : int.parse(m.group(1)!);
  }

  final x = nums(a), y = nums(b);
  for (var i = 0; i < 3; i++) {
    if (x[i] != y[i]) return x[i].compareTo(y[i]);
  }
  return pre(a).compareTo(pre(b));
}

const _icons = {
  'download': Icons.download_for_offline_outlined,
  'request': Icons.playlist_add,
  'preview': Icons.view_carousel_outlined,
  'next': Icons.skip_next_outlined,
  'subtitles': Icons.subtitles_outlined,
  'layout': Icons.dashboard_outlined,
  'person': Icons.person_outline,
  'library': Icons.video_library_outlined,
  'update': Icons.new_releases_outlined,
  'audio': Icons.graphic_eq,
  'speed': Icons.speed,
};

/// Güncellemeden sonraki ilk açılışta bir kez "Yenilikler".
Future<void> showWhatsNew(BuildContext context, {bool force = false}) async {
  final p = Api.I.prefs;
  if (!force && p.getString('seenver') == kVersion) return;
  await p.setString('seenver', kVersion);
  // sürüm notlarında "Yenilikler" yoksa (sadece düzeltme) pencere çıkmaz
  if (kWhatsNew.isEmpty) return;
  if (!context.mounted) return;
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: const Color(0xFF0E1328),
      title: Text('Jelly+ $kVersion yenilikleri'),
      content: SizedBox(
        width: 420,
        child: ListView(shrinkWrap: true, children: [
          for (final w in kWhatsNew)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(_icons[w[0]] ?? Icons.star_outline, color: kBlue),
              title: Text(w[1], style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(w[2], style: const TextStyle(color: kMuted, fontSize: 12)),
            ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tamam'))],
    ),
  );
}

/// Sunucudaki web klasörüne konan jellyplus-version.json'a bakar:
/// {"ios": "2.0.0", "notes": "…", "url": "https://…"}
Future<void> checkUpdate(BuildContext context) async {
  final api = Api.I;
  J j;
  try {
    j = J.from(jsonDecode(await api.getText('${api.url}/web/jellyplus-version.json')) as Map);
  } catch (_) {
    return; // dosya yok ya da çevrimdışı: sessiz geç
  }
  final latest = '${j['ios'] ?? ''}';
  if (latest.isEmpty || compareVersions(latest, kVersion) <= 0) return;
  if (api.prefs.getString('skipver') == latest) return;
  if (!context.mounted) return;
  final url = '${j['url'] ?? ''}';
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      backgroundColor: const Color(0xFF0E1328),
      title: const Text('Yeni sürüm var'),
      content: Text(
        'Jelly+ $latest çıktı (sende $kVersion).'
        '${'${j['notes'] ?? ''}'.isNotEmpty ? '\n\n${j['notes']}' : ''}'
        '\n\nYeni IPA\'yı Sideloadly ile aynı şekilde kurman yeterli; girişlerin ve indirdiklerin silinmez.',
      ),
      actions: [
        TextButton(
          onPressed: () {
            api.prefs.setString('skipver', latest);
            Navigator.pop(c);
          },
          child: const Text('Bu sürümü atla'),
        ),
        TextButton(onPressed: () => Navigator.pop(c), child: const Text('Sonra')),
        if (url.isNotEmpty)
          FilledButton(
            onPressed: () {
              Navigator.pop(c);
              launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
            },
            child: const Text('İndir'),
          ),
      ],
    ),
  );
}

// ---------------- Zorunlu güncelleme (2.1.2) ----------------
/// GitHub'daki ayar dosyası; "minVersion"dan eski sürümler geçilemeyen güncelleme sayfasında kalır.
const _kRepo = 'poyrazsenn/poyrazplayer';
const _kRemoteConfig = 'https://raw.githubusercontent.com/$_kRepo/sidestore/config.json';

/// Sadece dosya o an internetten okunabildiğinde engeller: çevrimdışıyken indirdiklerin izlenebilir.
Future<bool> checkRequired(BuildContext context) async {
  Map cfg;
  try {
    final r = await http
        .get(Uri.parse('$_kRemoteConfig?t=${DateTime.now().millisecondsSinceEpoch ~/ 60000}'))
        .timeout(const Duration(seconds: 6));
    if (r.statusCode != 200) return false;
    cfg = jsonDecode(utf8.decode(r.bodyBytes)) as Map;
  } catch (_) {
    return false;
  }
  final min = '${cfg['minVersion'] ?? ''}';
  if (min.isEmpty || compareVersions(kVersion, min) >= 0 || !context.mounted) return false;
  await Navigator.of(context, rootNavigator: true).push(PageRouteBuilder(
    opaque: true,
    pageBuilder: (_, __, ___) => _UpdateRequired(min: min, note: '${cfg['minNote'] ?? ''}'),
    transitionsBuilder: (_, a, __, c) => FadeTransition(opacity: a, child: c),
  ));
  return true;
}

String _pretty(String v) {
  final t = v.replaceFirst(RegExp(r'^v'), '');
  final core = t.split('-').first.split('.');
  final short = core.length >= 3 && core[2] == '0' ? '${core[0]}.${core[1]}' : core.join('.');
  return t.contains('-') ? '$short ${t.substring(t.indexOf('-') + 1).replaceAll('.', ' ')}' : short;
}

class _UpdateRequired extends StatelessWidget {
  final String min, note;
  const _UpdateRequired({required this.min, required this.note});
  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0B0D),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 32),
            child: Column(children: [
              const Spacer(flex: 3),
              const Icon(Icons.system_update_rounded, size: 72, color: Color(0xFFFFC98F)),
              const SizedBox(height: 24),
              const Text('Güncelleme gerekli',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFFF5F5F7), fontSize: 28, fontWeight: FontWeight.w700)),
              const SizedBox(height: 12),
              Text(
                note.isNotEmpty
                    ? note
                    : 'Sende Jelly+ $kVersion var. Bu sürüm artık desteklenmiyor; devam etmek için '
                        'Poyraz Player ${_pretty(min)} ya da daha yenisini kur. Girişlerin ve indirdiklerin silinmez.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0x99F5F5F7), fontSize: 16, height: 1.45),
              ),
              const Spacer(flex: 4),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFFF5F5F7),
                    foregroundColor: const Color(0xFF0B0B0D),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () async {
                    final ok = await launchUrl(Uri.parse('sidestore://'), mode: LaunchMode.externalApplication).catchError((_) => false);
                    if (!ok) await launchUrl(Uri.parse('https://github.com/$_kRepo/releases'), mode: LaunchMode.externalApplication);
                  },
                  child: const Text("SideStore'da güncelle", style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: () => launchUrl(Uri.parse('https://github.com/$_kRepo/releases'), mode: LaunchMode.externalApplication),
                child: const Text("IPA'yı GitHub'dan indir", style: TextStyle(color: Color(0x99F5F5F7), fontSize: 15)),
              ),
              const SizedBox(height: 20),
            ]),
          ),
        ),
      ),
    );
  }
}
