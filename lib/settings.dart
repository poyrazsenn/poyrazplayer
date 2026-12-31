import 'dart:collection' show SplayTreeMap;
import 'dart:math' show max;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show LicenseEntry, LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'downloads.dart';
import 'hdr.dart';
import 'main.dart' show LoginScreen;
import 'nav.dart';
import 'player.dart' show subtitleText;
import 'profiles.dart';
import 'push.dart';
import 'scan.dart';
import 'seerr.dart';
import 'trailer.dart' show kTrailerModes;
import 'update.dart';
import 'remote.dart';
import 'splash.dart';
import 'supporter.dart';
import 'together.dart';
import 'tv.dart';
import 'util.dart';
import 'version.dart';
import 'widgets.dart';
import 'l10n.dart';

const kSubLangs = {
  'off': 'Kapalı',
  'tr': 'Türkçe',
  'en': 'İngilizce',
  'de': 'Almanca',
  'fr': 'Fransızca',
  'es': 'İspanyolca',
  'it': 'İtalyanca',
  'pt': 'Portekizce',
  'ru': 'Rusça',
  'ar': 'Arapça',
  'fa': 'Farsça',
};

// ---------------- iOS Ayarlar yapı taşları ----------------
const _rowH = 48.0;
const _groupBg = Color(0xFF1C1C21);
const _sep = Color(0x1AFFFFFF);

/// Ayarlar uygulamasındaki gibi renkli kare simge
Widget _tile(IconData i, Color c) => Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(8)),
      child: Icon(i, size: 18, color: Color(0xFFFFFFFF)),
    );

Widget _head(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(32, 22, 32, 7),
      child: T(t, style: const TextStyle(fontSize: 13, color: Color(0x8CF5F5F7), letterSpacing: .3)),
    );

Widget _foot(String t) => Padding(
      padding: const EdgeInsets.fromLTRB(32, 7, 32, 0),
      child: T(t, style: const TextStyle(fontSize: 12.5, height: 1.4, color: Color(0x73F5F5F7))),
    );

/// Yuvarlak köşeli grup; satırların arasına ince çizgi
Widget _group(List<Widget> rows) => Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(color: _groupBg, borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Padding(padding: EdgeInsets.only(left: 58), child: Hairline(height: .5, thickness: .5, color: _sep)),
          rows[i],
        ],
      ]),
    );

class _Row extends StatefulWidget {
  final Widget? lead;
  final String label;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final Color? color;
  const _Row({this.lead, required this.label, this.value, this.trailing, this.onTap, this.chevron = true, this.color});
  @override
  State<_Row> createState() => _RowState();
}

class _RowState extends State<_Row> {
  bool down = false;
  @override
  Widget build(BuildContext context) {
    final tap = widget.onTap;
    final labelStyle = TextStyle(fontSize: 16, color: widget.color ?? const Color(0xFFF5F5F7));
    return TvFocus(
      onTap: tap,
      inside: true,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: tap == null ? null : (_) => setState(() => down = true),
      onTapCancel: () => setState(() => down = false),
      onTapUp: (_) => setState(() => down = false),
      onTap: tap == null
          ? null
          : () {
              HapticFeedback.selectionClick();
              tap();
            },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        color: down ? const Color(0x14FFFFFF) : Color(0x00000000),
        constraints: const BoxConstraints(minHeight: _rowH),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: LayoutBuilder(
          builder: (context, box) => Row(children: [
            if (widget.lead != null) ...[widget.lead!, const SizedBox(width: 14)],
            Expanded(child: T(widget.label, style: labelStyle)),
            // değer sağa yaslanır ve addan artan yeri kullanır (iki esnek parça satırı ortadan bölüyor, değer satırın
            // ortasında kalıyordu)
            if (widget.value != null) ...[
              const SizedBox(width: 10),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: _valueWidth(context, box.maxWidth, labelStyle)),
                child: T(widget.value!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 16, color: Color(0x8CF5F5F7))),
              ),
            ],
            if (widget.trailing != null) widget.trailing!,
            if (widget.chevron && tap != null && widget.trailing == null)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Icon(CupertinoIcons.chevron_right, size: 17, color: Color(0x59F5F5F7)),
              ),
          ]),
        ),
      ),
    ));
  }

  /// Değere ad yazıldıktan sonra kalan yer; ad uzunsa en az yarısı (o zaman ad iki satıra iner)
  double _valueWidth(BuildContext context, double full, TextStyle style) {
    final p = TextPainter(
      text: TextSpan(text: tx(widget.label), style: DefaultTextStyle.of(context).style.merge(style)),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final rest = max(0.0, full - 10 - (widget.lead != null ? 44 : 0) - (widget.chevron && widget.onTap != null ? 23 : 0));
    final w = max(rest * .5, rest - p.width - 2);
    p.dispose();
    return w;
  }
}

Widget _toggle(Widget lead, String label, bool v, ValueChanged<bool> f) => _Row(
      lead: lead,
      label: label,
      chevron: false,
      onTap: kTv ? () => f(!v) : null,
      trailing: ExcludeFocus(
        excluding: kTv,
        child: CupertinoSwitch(value: v, activeColor: const Color(0xFF34C759), onChanged: (x) {
        HapticFeedback.selectionClick();
        f(x);
      })),
    );

/// Büyük başlıklı iOS sayfası; kaydırınca başlık küçülüp buğulu çubuğa yerleşir.
class _IosPage extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final bool back;
  const _IosPage({required this.title, required this.children, this.trailing, this.back = true});
  @override
  Widget build(BuildContext context) => Readable(child: CupertinoPageScaffold(
        backgroundColor: kBg,
        child: CustomScrollView(slivers: sideSlivers([
          CupertinoSliverNavigationBar(
            largeTitle: T(title, style: const TextStyle(color: Color(0xFFF5F5F7))),
            backgroundColor: const Color(0xCC0B0B0D),
            border: null,
            automaticallyImplyLeading: back && !kTv, // TV'de kumandanın geri tuşu var
            previousPageTitle: back && !kTv ? 'Geri' : null,
            trailing: trailing,
          ),
          if (!kTv)
            SliverList.list(children: [...children, const SizedBox(height: 40)])
          else
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: (MediaQuery.sizeOf(context).width - 780) / 2),
              sliver: SliverList.list(children: [...children, const SizedBox(height: 60)]),
            ),
        ])),
      ));
}

// ---------------- Profil ----------------
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});
  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final api = Api.I;

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    sharedBus.addListener(_refresh);
  }

  @override
  void dispose() {
    sharedBus.removeListener(_refresh);
    super.dispose();
  }

  void toRoot(Widget w) => Navigator.of(context, rootNavigator: true)
      .pushAndRemoveUntil(CupertinoPageRoute(builder: (_) => w), (_) => false);

  Future<void> push(Widget w) async {
    await Navigator.of(context).push(CupertinoPageRoute(builder: (_) => w));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(api.url)?.host ?? api.url;
    return _IosPage(
      title: 'Profil',
      back: false,
      trailing: GlassIcon(CupertinoIcons.xmark, size: 32, tooltip: 'Kapat', onTap: () => tabBus.value = 0),
      children: [
        const SizedBox(height: 6),
        // profil kartı
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          decoration: BoxDecoration(color: _groupBg, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Pressable(
              onTap: kTv ? null : () => _changePhoto(context),
              child: Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF34506B), Color(0xFF16222E)]),
                  ),
                  child: const Avatar(size: 52, fontSize: 22),
                ),
                if (!kTv) Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(color: const Color(0xFF3A3A3F), shape: BoxShape.circle, border: Border.all(color: _groupBg, width: 2)),
                    child: const Icon(CupertinoIcons.camera_fill, size: 11, color: Color(0xFFF5F5F7)),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                T(api.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                T('${api.admin ? '${tx('Yönetici')} · ' : ''}$host',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, color: Color(0x8CF5F5F7))),
              ]),
            ),
            Pressable(
              onTap: () => toRoot(const ProfilesScreen()),
              child: Container(
                height: 32,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: const Color(0x24FFFFFF), borderRadius: BorderRadius.circular(16)),
                child: const T('Profil değiştir', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
              ),
            ),
          ]),
        ),

        _head('DİL'),
        _group([
          _Row(
            lead: _tile(CupertinoIcons.globe, const Color(0xFF0A84FF)),
            label: 'Dil',
            value: L.choice == 'auto' ? '${tx('Otomatik')} (${L.langs[L.lang]})' : L.langs[L.choice],
            onTap: () => push(const _LangPage()),
          ),
        ]),

        _head('OYNATMA'),
        _group([
          _Row(
            lead: _tile(CupertinoIcons.captions_bubble_fill, const Color(0xFF0A84FF)),
            label: 'Altyazı dili',
            value: kSubLangs[api.subLang] ?? api.subLang,
            onTap: () => push(const _SubLangPage()),
          ),
          _Row(
            lead: _tile(CupertinoIcons.textformat, const Color(0xFF5E5CE6)),
            label: 'Altyazı görünümü',
            onTap: () => push(const _SubStylePage()),
          ),
          _Row(
            lead: _tile(CupertinoIcons.film_fill, const Color(0xFFFF375F)),
            label: 'Fragmanları otomatik oynat',
            value: kTrailerModes[api.trailerMode],
            onTap: () => push(const _TrailerPage()),
          ),
          _Row(
            lead: _tile(CupertinoIcons.speaker_3_fill, const Color(0xFF64D2FF)),
            label: 'Ses kanalları',
            value: kAudioChs[api.audioCh.clamp(0, 2)],
            onTap: () => push(const _AudioChPage()),
          ),
          _toggle(_tile(CupertinoIcons.forward_fill, const Color(0xFFFF9F0A)), 'Giriş ve jeneriği atla', api.autoSkip,
              (v) => setState(() => api.autoSkip = v)),
          _toggle(_tile(CupertinoIcons.forward_end_fill, const Color(0xFF30B0C7)), 'Sonraki bölümü başlat', api.autoNext,
              (v) => setState(() => api.autoNext = v)),
          if (Hdr.supported)
            _toggle(_tile(CupertinoIcons.sun_max_fill, const Color(0xFFFFB800)), 'HDR görüntü', Hdr.on,
                (v) => setState(() => Hdr.on = v)),
        ]),
        _foot('Sonraki bölüm, jenerik başlayınca 10 saniyelik geri sayımla kendiliğinden başlar.'),
        if (Hdr.supported) _foot('Açınca HDR filmler ekranın HDR parlaklığıyla oynar. Görüntü kasarsa kapat; film eskisi gibi oynar.'),

        if (!kTv) ...[
        _head('İNDİRMELER'),
        _group([
          _toggle(_tile(CupertinoIcons.cloud_download, const Color(0xFF34C759)), 'Arka planda indir', Downloads.I.bgOn,
              (v) => setState(() => Downloads.I.bgOn = v)),
          _toggle(_tile(CupertinoIcons.trash, const Color(0xFFFF453A)), 'İzleyince sil', Downloads.I.autoDelete,
              (v) => setState(() => Downloads.I.autoDelete = v)),
        ]),
        _foot('Arka planda indirme telefon kilitliyken de sürer. Sorun olursa kapat; o zaman uygulama açıkken iner.'),
        ],

        _head('SUNUCU'),
        _group([
          if (api.admin)
            ListenableBuilder(
              listenable: Scanner.I,
              builder: (context, _) {
                final p = Scanner.I.progress;
                return _Row(
                  lead: _tile(CupertinoIcons.doc_text_search, const Color(0xFF64D2FF)),
                  label: 'Kütüphaneyi tara',
                  value: p != null ? pct(p / 100) : (Scanner.I.error.isNotEmpty ? 'Hata' : null),
                  chevron: false,
                  trailing: p != null
                      ? const Padding(padding: EdgeInsets.only(left: 8), child: CupertinoActivityIndicator(radius: 9))
                      : null,
                  onTap: p != null ? null : Scanner.I.scanAll,
                );
              },
            ),
          _Row(
            lead: _tile(CupertinoIcons.plus, const Color(0xFFBF5AF2)),
            label: 'Seerr',
            value: Seerr.I.on ? 'Bağlı' : 'Bağlı değil',
            onTap: () => push(const SeerrSettingsScreen()),
          ),
          if (Seerr.I.on)
            _Row(
              lead: _tile(CupertinoIcons.checkmark, const Color(0xFFFF375F)),
              label: 'İsteklerim',
              onTap: () => push(const RequestsScreen()),
            ),
          if (!kTv) _Row(
            lead: _tile(CupertinoIcons.tv, const Color(0xFF30D158)),
            label: 'Uzaktan kumanda',
            onTap: () => push(const RemoteScreen()),
          ),
          _Row(
            lead: _tile(CupertinoIcons.person_2_fill, const Color(0xFF5E5CE6)),
            label: 'Birlikte izle',
            onTap: () => push(const TogetherScreen()),
          ),
        ]),

        if (!kTv) ...[
        _head('UYGULAMA'),
        _group([
          if (Push.I.supported)
            _Row(
              lead: _tile(CupertinoIcons.bell_fill, const Color(0xFFFF3B30)),
              label: 'Bildirimler',
              onTap: () => push(const _PushPage()),
            ),
          _Row(
            lead: _tile(CupertinoIcons.heart_fill, const Color(0xFFFF375F)),
            label: 'Geliştiriciyi destekle',
            onTap: () => push(const SupporterScreen()),
          ),
          _Row(
            lead: _tile(CupertinoIcons.play_rectangle_fill, const Color(0xFFFF9F0A)),
            label: 'Açılış animasyonu',
            value: Splash.selected.name,
            onTap: () => push(const SplashScreen()),
          ),
          _Row(
            lead: _tile(CupertinoIcons.sparkles, const Color(0xFF8E8E93)),
            label: 'Bu sürümdeki yenilikler',
            onTap: () => showWhatsNew(context, force: true),
          ),
          _Row(
            lead: _tile(CupertinoIcons.doc_text_fill, const Color(0xFF636366)),
            label: 'Açık kaynak lisansları',
            onTap: () => push(const _LicensesPage()),
          ),
          if (!kStore)
            _Row(
              lead: _tile(CupertinoIcons.arrow_down_circle, const Color(0xFF0A84FF)),
              label: 'Güncellemeleri denetle',
              onTap: () => checkUpdate(context, manual: true),
            ),
        ]),
        ],

        const SizedBox(height: 28),
        Center(
          child: Pressable(
            onTap: () async {
              await Push.I.remove();
              await api.logout();
              toRoot(api.accounts.isNotEmpty ? const ProfilesScreen() : const LoginScreen());
            },
            child: Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 26),
              decoration: BoxDecoration(color: const Color(0x24FF453A), borderRadius: BorderRadius.circular(22)),
              child: const Center(
                widthFactor: 1,
                child: T('Çıkış yap', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Color(0xFFFF6961))),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Center(child: PMark(size: 26)),
        const SizedBox(height: 6),
        const Center(child: T('Poyraz Player $kVersion', style: TextStyle(color: Color(0x66F5F5F7), fontSize: 12))),
        if (kTv) const Center(child: T('Android TV denemesi', style: TextStyle(color: Color(0x66F5F5F7), fontSize: 12))),
        const SizedBox(height: 4),
        const Center(
          child: T('Oynatma ve altyazı ayarların Jellyfin hesabına kaydedilir; iPad\'de ve yeni kurulumda aynı gelir.',
              textAlign: TextAlign.center, style: TextStyle(color: Color(0x4DF5F5F7), fontSize: 11)),
        ),
      ],
    );
  }
}

// ---------------- Altyazı dili ----------------
class _SubLangPage extends StatefulWidget {
  const _SubLangPage();
  @override
  State<_SubLangPage> createState() => _SubLangPageState();
}

class _SubLangPageState extends State<_SubLangPage> {
  @override
  Widget build(BuildContext context) {
    final api = Api.I;
    return _IosPage(title: 'Altyazı dili', children: [
      const SizedBox(height: 6),
      _group([
        for (final e in kSubLangs.entries)
          _Row(
            label: e.value,
            chevron: false,
            trailing: e.key == api.subLang ? Icon(CupertinoIcons.checkmark, size: 20, color: kAccent) : null,
            onTap: () => setState(() => api.subLang = e.key),
          ),
      ]),
      _foot('Oynatıcı bu dildeki altyazıyı kendiliğinden açar. Yoksa altyazı kapalı başlar.'),
    ]);
  }
}

// ---------------- Bildirimler ----------------
class _PushPage extends StatefulWidget {
  const _PushPage();
  @override
  State<_PushPage> createState() => _PushPageState();
}

class _PushPageState extends State<_PushPage> {
  @override
  Widget build(BuildContext context) {
    final api = Api.I;
    final p = Push.I;
    return ValueListenableBuilder<String>(
      valueListenable: p.status,
      builder: (context, st, _) {
        final on = p.enabled && st != 'denied';
        return _IosPage(title: 'Bildirimler', children: [
          const SizedBox(height: 6),
          _group([
            _toggle(_tile(CupertinoIcons.bell_fill, const Color(0xFFFF3B30)), 'Kilit ekranı bildirimleri', on, (v) async {
              await p.setEnabled(v);
              if (mounted) setState(() {});
            }),
          ]),
          if (st == 'denied')
            _foot('iOS bildirim iznini kapatmışsın. Açmak için iPhone Ayarlar → Poyraz → Bildirimler.'),
          if (on) ...[
            _head('NELER GELSİN'),
            _group([
              _toggle(_tile(CupertinoIcons.film_fill, const Color(0xFF0A84FF)), 'Yeni eklenen filmler', api.pushMovies,
                  (v) => setState(() => api.pushMovies = v)),
              _toggle(_tile(CupertinoIcons.tv, const Color(0xFF30D158)), 'Takip ettiğim dizilerin yeni bölümleri', api.pushEpisodes,
                  (v) => setState(() => api.pushEpisodes = v)),
              _toggle(_tile(CupertinoIcons.calendar, const Color(0xFFFF9F0A)), 'Yaklaşan bölümler', api.pushUpcoming,
                  (v) => setState(() => api.pushUpcoming = v)),
            ]),
            _foot('Yaklaşan bölümler: takip ettiğin bir dizinin yeni bölümü 24 saat içinde yayınlanacaksa haber verir; '
                'saat, yayın platformunun takvimine göre (TVmaze).'),
          ],
          _foot('Sunucuna yeni film ya da izlediğin, favorilediğin bir dizinin yeni bölümü eklenince kilit ekranına bildirim gelir. '
              'Bunun için sunucunda Poyraz Tema eklentisinin kurulu olması gerekir. Uygulama içindeki bildirim merkezi her zaman çalışır.'),
        ]);
      },
    );
  }
}

// ---------------- Fragmanlar ----------------
class _TrailerPage extends StatefulWidget {
  const _TrailerPage();
  @override
  State<_TrailerPage> createState() => _TrailerPageState();
}

class _TrailerPageState extends State<_TrailerPage> {
  @override
  Widget build(BuildContext context) {
    final api = Api.I;
    return _IosPage(title: 'Fragmanlar', children: [
      const SizedBox(height: 6),
      _group([
        for (final e in kTrailerModes.entries)
          _Row(
            label: e.value,
            chevron: false,
            trailing: e.key == api.trailerMode ? Icon(CupertinoIcons.checkmark, size: 20, color: kAccent) : null,
            onTap: () => setState(() => api.trailerMode = e.key),
          ),
      ]),
      _foot('Film ya da dizi sayfasını açınca önce 20 saniye tema müziği çalar; sonra müzik yavaşça kısılır ve fragman yumuşak bir geçişle sesli başlar. Sağ alttaki düğmeyle sesini kapatabilirsin. '
          'Fragmanlar sunucudaki Poyraz Tema eklentisiyle indirilir (eklenti ayarlarında "Fragmanları indir"). '
          '"Sadece Wi-Fi" mobil veriyi harcamaz.'),
    ]);
  }
}

// ---------------- Dil ----------------
class _LangPage extends StatefulWidget {
  const _LangPage();
  @override
  State<_LangPage> createState() => _LangPageState();
}

class _LangPageState extends State<_LangPage> {
  @override
  Widget build(BuildContext context) {
    return _IosPage(title: 'Dil', children: [
      const SizedBox(height: 6),
      _group([
        for (final e in L.langs.entries)
          _Row(
            label: e.key == 'auto' ? '${tx('Otomatik')} · ${tx(kTv ? 'Televizyonun dili' : 'Telefonun dili')}' : e.value,
            chevron: false,
            trailing: e.key == L.choice ? Icon(CupertinoIcons.checkmark, size: 20, color: kAccent) : null,
            onTap: () async {
              await L.set(e.key);
              Push.I.relang();
              if (mounted) setState(() {});
            },
          ),
      ]),
      _foot('Uygulamanın dili. Film ve dizi bilgileri (ad, özet) sunucunun metadata diline göre gelir; onu Jellyfin ayarlarından değiştirebilirsin.'),
    ]);
  }
}

// ---------------- Ses kanalları ----------------
const kAudioChs = ['Orijinal', "5.1'e kadar", 'Stereo'];

class _AudioChPage extends StatefulWidget {
  const _AudioChPage();
  @override
  State<_AudioChPage> createState() => _AudioChPageState();
}

class _AudioChPageState extends State<_AudioChPage> {
  @override
  Widget build(BuildContext context) {
    final api = Api.I;
    return _IosPage(title: 'Ses kanalları', children: [
      const SizedBox(height: 6),
      _group([
        for (var i = 0; i < kAudioChs.length; i++)
          _Row(
            label: kAudioChs[i],
            chevron: false,
            trailing: i == api.audioCh ? Icon(CupertinoIcons.checkmark, size: 20, color: kAccent) : null,
            onTap: () => setState(() => api.audioCh = i),
          ),
      ]),
      _foot('Orijinal: dosyadaki ses olduğu gibi, cihaz desteklemezse kendiliğinden indirgenir. '
          "5.1'e kadar: 7.1 ses 5.1'e indirilir. "
          'Stereo: çok kanallı ses iki kanala indirilir; kulaklıkta diyaloglar kısık geliyorsa bunu seç. '
          'Seçim bir sonraki oynatmada geçerli olur.'),
    ]);
  }
}

// ---------------- Altyazı görünümü ----------------
class _SubStylePage extends StatefulWidget {
  const _SubStylePage();
  @override
  State<_SubStylePage> createState() => _SubStylePageState();
}

class _SubStylePageState extends State<_SubStylePage> {
  Widget _seg(List<String> opts, int cur, ValueChanged<int> f) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: kTv
            ? Row(children: [
                for (var i = 0; i < opts.length; i++)
                  Expanded(
                    child: TvFocus(
                      inside: true,
                      prefer: i == cur,
                      onTap: () => setState(() => f(i)),
                      child: Container(
                        height: 42,
                        alignment: Alignment.center,
                        margin: const EdgeInsets.all(3),
                        decoration:
                            BoxDecoration(color: i == cur ? const Color(0xFF636366) : const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(11)),
                        child: T(opts[i], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFFF5F5F7))),
                      ),
                    ),
                  ),
              ])
            : SizedBox(
          width: double.infinity,
          child: CupertinoSlidingSegmentedControl<int>(
            groupValue: cur,
            backgroundColor: const Color(0x1FFFFFFF),
            thumbColor: const Color(0xFF636366),
            children: {
              for (var i = 0; i < opts.length; i++)
                i: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: T(opts[i], style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFFF5F5F7))),
                ),
            },
            onValueChanged: (v) {
              if (v == null) return;
              HapticFeedback.selectionClick();
              setState(() => f(v));
            },
          ),
        ),
      );

  /// TV: kaydırma çubuğu yerine küçült / büyüt düğmeleri
  Widget _sizeKey(double by) => Pressable(
        ring: 19,
        onTap: () => setState(() => Api.I.subSize = (Api.I.subSize + by).clamp(.7, 1.8)),
        child: Container(
          width: 38,
          height: 38,
          alignment: Alignment.center,
          decoration: const BoxDecoration(color: Color(0x24FFFFFF), shape: BoxShape.circle),
          child: Icon(by < 0 ? CupertinoIcons.minus : CupertinoIcons.plus, size: 18, color: const Color(0xFFF5F5F7)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final api = Api.I;
    return _IosPage(title: 'Altyazı görünümü', children: [
      const SizedBox(height: 6),
      // önizleme
      Container(
        height: 150,
        margin: const EdgeInsets.symmetric(horizontal: 16),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment(0, [0.78, 0.3, -0.18, 0.95][api.subLift.clamp(0, 3)]),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1D2B38), Color(0xFF3A4C5E), Color(0xFF6B5A48), Color(0xFF2A2018)],
          ),
        ),
        child: subtitleText('Altyazı böyle görünecek', scale: .8),
      ),
      _head('BOYUT'),
      _group([
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: kTv
              ? Row(children: [
                  _sizeKey(-.1),
                  const SizedBox(width: 16),
                  Expanded(child: LinearBar(value: (api.subSize - .7) / 1.1, color: const Color(0xFFF5F5F7))),
                  const SizedBox(width: 16),
                  _sizeKey(.1),
                ])
              : Row(children: [
            const T('A', style: TextStyle(fontSize: 13, color: Color(0xB3F5F5F7))),
            Expanded(
              child: CupertinoSlider(
                value: api.subSize.clamp(.7, 1.8),
                min: .7,
                max: 1.8,
                divisions: 11,
                activeColor: const Color(0xFFF5F5F7),
                onChanged: (v) => setState(() => api.subSize = v),
              ),
            ),
            const T('A', style: TextStyle(fontSize: 22, color: Color(0xB3F5F5F7))),
          ]),
        ),
      ]),
      _head('RENK'),
      _group([_seg(const ['Beyaz', 'Sarı'], api.subColor, (v) => api.subColor = v)]),
      _head('ARKA PLAN'),
      _group([_seg(const ['Gölge', 'Yarı saydam', 'Siyah kutu'], api.subBg, (v) => api.subBg = v)]),
      _head('KONUM'),
      _group([_seg(const ['Alt', 'Biraz yukarı', 'Yukarı', 'Siyah bant'], api.subLift, (v) => api.subLift = v)]),
      _foot('"Siyah bant": geniş ekran filmlerde altyazı görüntünün üstünde değil, alttaki siyah bantta durur. '
          'Görüntü ekranı dolduruyorsa en alta yakın görünür. Ayarlar hemen geçerli olur.'),
    ]);
  }
}

// ---------------- Profil fotoğrafı ----------------
/// Fotoğraf seç / çek / kaldır; Jellyfin'e yüklenir, web'de ve diğer uygulamalarda da görünür.
Future<void> _changePhoto(BuildContext context) async {
  final api = Api.I;
  final pick = await showCupertinoModalPopup<String>(
    context: context,
    builder: (c) => CupertinoActionSheet(
      title: const T('Profil fotoğrafı'),
      message: const T('Fotoğrafın Jellyfin\'de de görünür.'),
      actions: [
        CupertinoActionSheetAction(onPressed: () => Navigator.pop(c, 'gallery'), child: const T('Fotoğraflardan seç')),
        CupertinoActionSheetAction(onPressed: () => Navigator.pop(c, 'camera'), child: const T('Fotoğraf çek')),
        if (api.avatarTag.isNotEmpty)
          CupertinoActionSheetAction(isDestructiveAction: true, onPressed: () => Navigator.pop(c, 'remove'), child: const T('Fotoğrafı kaldır')),
      ],
      cancelButton: CupertinoActionSheetAction(onPressed: () => Navigator.pop(c), child: const T('Vazgeç')),
    ),
  );
  if (pick == null || !context.mounted) return;
  try {
    if (pick == 'remove') {
      await api.removeAvatar();
      if (context.mounted) showIosToast(context, 'Profil fotoğrafı kaldırıldı.');
      return;
    }
    final f = await ImagePicker().pickImage(
      source: pick == 'camera' ? ImageSource.camera : ImageSource.gallery,
      preferredCameraDevice: CameraDevice.front,
      maxWidth: 600,
      maxHeight: 600,
      imageQuality: 85,
    );
    if (f == null) return;
    final bytes = await f.readAsBytes();
    final mime = f.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg';
    if (context.mounted) showIosToast(context, 'Fotoğraf yükleniyor…', duration: const Duration(seconds: 2));
    await api.uploadAvatar(bytes, mime);
    if (context.mounted) showIosToast(context, 'Profil fotoğrafı güncellendi.');
  } catch (_) {
    if (context.mounted) showIosToast(context, 'Fotoğraf yüklenemedi. Sunucuya ulaşılamadı.');
  }
}

/// Uygulamanın içindeki açık kaynak parçalar; dokununca lisans metni açılır
class _LicensesPage extends StatefulWidget {
  const _LicensesPage();
  @override
  State<_LicensesPage> createState() => _LicensesPageState();
}

class _LicensesPageState extends State<_LicensesPage> {
  final all = SplayTreeMap<String, List<LicenseEntry>>((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  @override
  void initState() {
    super.initState();
    () async {
      await for (final e in LicenseRegistry.licenses) {
        for (final p in e.packages) {
          (all[p] ??= []).add(e);
        }
      }
      if (mounted) setState(() {});
    }();
  }

  @override
  Widget build(BuildContext context) => _IosPage(title: 'Açık kaynak lisansları', children: [
        const SizedBox(height: 6),
        if (all.isEmpty)
          const Padding(padding: EdgeInsets.all(40), child: CupertinoActivityIndicator())
        else
          _group([
            for (final e in all.entries)
              _Row(
                label: e.key,
                onTap: () => Navigator.of(context)
                    .push(CupertinoPageRoute(builder: (_) => _LicenseText(name: e.key, entries: e.value))),
              ),
          ]),
      ]);
}

class _LicenseText extends StatelessWidget {
  final String name;
  final List<LicenseEntry> entries;
  const _LicenseText({required this.name, required this.entries});

  @override
  Widget build(BuildContext context) => Readable(child: CupertinoPageScaffold(
        backgroundColor: kBg,
        navigationBar: CupertinoNavigationBar(
          middle: Text(name),
          previousPageTitle: tx('Geri'),
          backgroundColor: const Color(0xCC0B0B0D),
          border: null,
        ),
        child: SafeArea(
          bottom: false,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 40), children: [
            for (final (i, e) in entries.indexed) ...[
              if (i > 0) const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: Hairline(height: .5, thickness: .5, color: Color(0x33FFFFFF))),
              for (final p in e.paragraphs)
                Padding(
                  padding: EdgeInsets.only(top: 8, left: 12.0 * (p.indent < 0 ? 0 : p.indent)),
                  child: Text(p.text,
                      textAlign: p.indent < 0 ? TextAlign.center : null,
                      style: const TextStyle(fontSize: 12, height: 1.4, color: Color(0xB3F5F5F7))),
                ),
            ],
          ]),
        ),
      ));
}
