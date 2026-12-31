import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'guest.dart';
import 'l10n.dart';
import 'syncplay.dart';
import 'util.dart';
import 'widgets.dart';
import 'tv.dart';

/// Detay sayfasından: bu yapımla oda aç; oynatıcı odanın sırası gelince kendiliğinden açılır.
Future<void> watchTogether(BuildContext context, J it) async {
  HapticFeedback.selectionClick();
  try {
    // dizi ya da sezonun kendi videosu yok: sıradaki (yoksa ilk) bölüm
    if (it['Type'] == 'Series' || it['Type'] == 'Season') {
      final sid = it['Type'] == 'Season' ? it['SeriesId'] : it['Id'];
      var eps = await Api.I.items('/Shows/NextUp?SeriesId=$sid&UserId=${Api.I.uid}&Limit=1');
      if (eps.isEmpty) eps = await Api.I.items('/Shows/$sid/Episodes?UserId=${Api.I.uid}&Limit=1');
      if (eps.isEmpty) {
        if (context.mounted) iosToast(context, 'Oynatılacak bölüm bulunamadı.');
        return;
      }
      it = eps.first;
    }
    await SyncPlay.I.create(it);
    if (context.mounted) {
      iosToast(context, 'Oda açıldı. Arkadaşın Ayarlar → Birlikte izle\'den katılabilir.', duration: const Duration(seconds: 4));
    }
  } catch (e) {
    if (context.mounted) {
      iosToast(
          context,
          e is ApiError
              ? (e.code == 403 ? 'Bu hesabın birlikte izleme izni yok.' : tf('Oda açılamadı (hata {c}).', {'c': e.code}))
              : 'Oda açılamadı: sunucuyla canlı bağlantı kurulamadı.',
          duration: const Duration(seconds: 4));
    }
  }
}

/// Ayarlar → Birlikte izle: sunucudaki açık odalar, katıl
class TogetherScreen extends StatefulWidget {
  const TogetherScreen({super.key});
  @override
  State<TogetherScreen> createState() => _TogetherScreenState();
}

class _TogetherScreenState extends State<TogetherScreen> {
  List<J>? rooms;
  String err = '';
  Timer? t;
  String? joining;

  @override
  void initState() {
    super.initState();
    _load();
    t = Timer.periodic(const Duration(seconds: 4), (_) => _load());
  }

  @override
  void dispose() {
    t?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await SyncPlay.I.rooms();
      if (mounted) setState(() => rooms = r);
    } catch (e) {
      if (mounted && rooms == null) {
        setState(() => err = e is ApiError && e.code == 403 ? tx('Bu hesabın birlikte izleme izni yok.') : tx('Odalar alınamadı.'));
      }
    }
  }

  Future<void> _join(J r) async {
    setState(() => joining = '${r['GroupId']}');
    try {
      await SyncPlay.I.join('${r['GroupId']}');
      // oynatıcı odanın sırası gelince açılır
    } catch (_) {
      if (mounted) iosToast(context, 'Odaya katılınamadı.');
    }
    if (mounted) setState(() => joining = null);
  }

  @override
  Widget build(BuildContext context) {
    final r = rooms;
    return Readable(child: CupertinoPageScaffold(
      backgroundColor: kBg,
      navigationBar: const CupertinoNavigationBar(
          middle: T('Birlikte izle'), previousPageTitle: kTv ? null : 'Geri', automaticallyImplyLeading: !kTv, border: null),
      child: SafeArea(
        child: ListView(padding: EdgeInsets.fromLTRB(formPad(context), 12, formPad(context), 40), children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: BorderRadius.circular(16)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(CupertinoIcons.person_2_fill, color: kAccent, size: 26),
              const SizedBox(width: 12),
              const Expanded(
                child: T(
                    'Bir film ya da dizi sayfasında "Birlikte izle"ye dokunarak oda aç. Arkadaşın buradan katılır; oynat, duraklat ve sarma ikinizde aynı anda olur.',
                    style: TextStyle(fontSize: 14, height: 1.4, color: Color(0xCCF5F5F7))),
              ),
            ]),
          ),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.only(left: 16, bottom: 8),
            child: T('AÇIK ODALAR', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .5, color: Color(0x8CF5F5F7))),
          ),
          if (r == null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: err.isNotEmpty ? Text(err, textAlign: TextAlign.center) : const CupertinoActivityIndicator()),
            )
          else if (r.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: T('Şu an açık oda yok.', textAlign: TextAlign.center, style: TextStyle(color: Color(0x99F5F5F7))),
            )
          else
            for (final g in r)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                  decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: BorderRadius.circular(16)),
                  child: Row(children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${g['GroupName'] ?? ''}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(((g['Participants'] as List?) ?? const []).join(', '),
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0x99F5F5F7))),
                      ]),
                    ),
                    joining == '${g['GroupId']}'
                        ? const Padding(padding: EdgeInsets.all(12), child: CupertinoActivityIndicator())
                        : PillButton('Katıl', height: 40, onTap: () => _join(g)),
                  ]),
                ),
              ),
          if (Api.I.admin) ...[
            const SizedBox(height: 20),
            Pressable(
              onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const GuestScreen())),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: BorderRadius.circular(16)),
                child: const Row(children: [
                  Icon(CupertinoIcons.person_badge_plus, size: 24),
                  SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      T('Misafir hesabı', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                      SizedBox(height: 2),
                      T('Sunucunda hesabı olmayan bir arkadaşın için geçici hesap aç',
                          style: TextStyle(fontSize: 13, color: Color(0x99F5F5F7))),
                    ]),
                  ),
                  Icon(CupertinoIcons.chevron_right, size: 18, color: Color(0x66F5F5F7)),
                ]),
              ),
            ),
          ],
        ]),
      ),
    ));
  }
}
