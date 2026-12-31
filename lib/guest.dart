import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import 'api.dart';
import 'l10n.dart';
import 'util.dart';
import 'widgets.dart';
import 'tv.dart';

/// Misafir hesabı (yönetici): sunucuda hesabı olmayan bir arkadaş için yalnızca izleyebilen,
/// süresi dolunca kendiliğinden silinen geçici hesap. Sunucuda Poyraz Tema gerekir.
class GuestScreen extends StatefulWidget {
  const GuestScreen({super.key});
  @override
  State<GuestScreen> createState() => _GuestScreenState();
}

class _GuestScreenState extends State<GuestScreen> {
  List<J>? guests;
  String err = '';
  bool busy = false;
  J? created; // az önce açılan (şifresiyle)

  static const _store = 'https://apps.apple.com/app/id6846407249';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await Api.I.get('/PoyrazTema/Guest');
      if (mounted) {
        setState(() {
          guests = (r is List ? r : const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          err = '';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => err = e is ApiError && e.code == 404
            ? tx('Bu özellik için sunucuda Poyraz Tema eklentisinin güncel sürümü gerekiyor.')
            : tx('Misafir hesapları alınamadı.'));
      }
    }
  }

  Future<void> _create() async {
    final hours = await showCupertinoModalPopup<int>(
      context: context,
      builder: (c) => PickSheet(
        title: const T('Misafir hesabı ne kadar açık kalsın?'),
        message: const T('Süre dolunca hesap kendiliğinden silinir.'),
        actions: [
          for (final h in const [(3, '3 saat'), (24, '1 gün'), (72, '3 gün'), (168, '1 hafta')])
            CupertinoActionSheetAction(onPressed: () => Navigator.pop(c, h.$1), child: T(h.$2)),
        ],
        cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
      ),
    );
    if (hours == null) return;
    setState(() => busy = true);
    try {
      final r = await Api.I.post('/PoyrazTema/Guest', {'Hours': hours});
      if (mounted) setState(() => created = Map<String, dynamic>.from(r as Map));
      await _load();
    } catch (_) {
      if (mounted) iosToast(context, 'Misafir hesabı açılamadı.');
    }
    if (mounted) setState(() => busy = false);
  }

  Future<void> _delete(J g) async {
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (c) => AskBox(
        title: Text(tf('{n} silinsin mi?', {'n': '${g['Name']}'})),
        content: const T('Hesap hemen kapanır, misafir artık giriş yapamaz.'),
        actions: [
          CupertinoDialogAction(onPressed: () => Navigator.pop(c, false), child: const T('Vazgeç')),
          CupertinoDialogAction(isDestructiveAction: true, onPressed: () => Navigator.pop(c, true), child: const T('Sil')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Api.I.delete('/PoyrazTema/Guest/${g['UserId']}');
      if (created?['UserId'] == g['UserId']) created = null;
    } catch (_) {}
    await _load();
  }

  String _until(String iso) {
    final t = DateTime.tryParse(iso)?.toLocal();
    if (t == null) return '';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.day}.${two(t.month)} ${two(t.hour)}:${two(t.minute)}';
  }

  String _invite(J c) => [
        tx('Poyraz Player\'da birlikte izleyelim!'),
        '${tx('Uygulama')}: $_store',
        '${tx('Sunucu')}: ${Api.I.url}',
        '${tx('Kullanıcı adı')}: ${c['Name']}',
        '${tx('Şifre')}: ${c['Password']}',
        tf('{t} tarihine kadar geçerli.', {'t': _until('${c['Expires']}')}),
      ].join('\n');

  Widget _line(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          SizedBox(width: 110, child: T(k, style: const TextStyle(fontSize: 14, color: Color(0x99F5F5F7)))),
          Expanded(child: Text(v, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final g = guests;
    final c = created;
    return Readable(child: CupertinoPageScaffold(
      backgroundColor: kBg,
      navigationBar: const CupertinoNavigationBar(
          middle: T('Misafir hesabı'), previousPageTitle: kTv ? null : 'Geri', automaticallyImplyLeading: !kTv, border: null),
      child: SafeArea(
        child: ListView(padding: EdgeInsets.fromLTRB(formPad(context), 12, formPad(context), 40), children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 16),
            child: T(
                'Arkadaşın sunucunda hesabı olmadan Poyraz Player\'la giriş yapıp seninle birlikte izleyebilir. Misafir yalnızca izleyebilir: indiremez, silemez, ayarları değiştiremez. Süre dolunca hesap silinir.',
                style: TextStyle(fontSize: 14, height: 1.45, color: Color(0xCCF5F5F7))),
          ),
          if (c != null)
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0x12FFFFFF),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: kAccent.withAlpha(120)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const T('Misafir hesabı hazır', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                _line(tx('Sunucu'), Api.I.url),
                _line(tx('Kullanıcı adı'), '${c['Name']}'),
                _line(tx('Şifre'), '${c['Password']}'),
                _line(tx('Geçerli'), tf('{t} tarihine kadar', {'t': _until('${c['Expires']}')})),
                const SizedBox(height: 12),
                if (!kTv) PillButton('Davet metnini kopyala', icon: CupertinoIcons.doc_on_doc, height: 46, onTap: () {
                  Clipboard.setData(ClipboardData(text: _invite(c)));
                  HapticFeedback.selectionClick();
                  iosToast(context, 'Kopyalandı. Arkadaşına mesajla gönder.');
                }),
                if (!kTv) const SizedBox(height: 8),
                const T(kTv ? 'Şifre bir daha gösterilmez.' : 'Şifre bir daha gösterilmez; şimdi kopyala.',
                    style: TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
              ]),
            ),
          if (err.isNotEmpty)
            Padding(padding: const EdgeInsets.all(16), child: Text(err, textAlign: TextAlign.center))
          else ...[
            busy
                ? const Padding(padding: EdgeInsets.all(14), child: CupertinoActivityIndicator())
                : PillButton('Yeni misafir hesabı', icon: CupertinoIcons.person_badge_plus, height: 50, onTap: _create),
            const SizedBox(height: 20),
            if (g != null && g.isNotEmpty) ...[
              const Padding(
                padding: EdgeInsets.only(left: 16, bottom: 8),
                child: T('AÇIK MİSAFİR HESAPLARI',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .5, color: Color(0x8CF5F5F7))),
              ),
              for (final x in g)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
                    decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      const Icon(CupertinoIcons.person_crop_circle, size: 26, color: Color(0x99F5F5F7)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${x['Name']}', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          Text(tf('{t} tarihine kadar', {'t': _until('${x['Expires']}')}),
                              style: const TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
                        ]),
                      ),
                      Pressable(
                        onTap: () => _delete(x),
                        child: const Padding(padding: EdgeInsets.all(8), child: Icon(CupertinoIcons.trash, size: 20, color: Color(0xFFFF6961))),
                      ),
                    ]),
                  ),
                ),
            ],
          ],
        ]),
      ),
    ));
  }
}
