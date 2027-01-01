import 'dart:async';
import 'dart:convert';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_storekit/store_kit_2_wrappers.dart' show SK2Transaction;

import 'api.dart';
import 'home_themes.dart';
import 'l10n.dart';
import 'splash.dart';
import 'util.dart';
import 'version.dart';
import 'widgets.dart';

/// Beta sürümü mü (4.0.0-beta.17 gibi). App Store'a çıkan 4.0.0'da false.
final kBeta = kVersion.contains('-beta');

/// Destekçi paketi: tek seferlik satın alma; karşılığında yalnızca kozmetik ekstralar
/// (alternatif uygulama simgeleri, renk ve ana ekran temaları, ek açılış animasyonları). Hiçbir özellik kilitlenmez.
/// SideStore sürümünde App Store ödemesi olmadığı için ekstralar açık gelir. Apple alımı iade ederse paket kapanır.
class Supporter {
  Supporter._();
  static final I = Supporter._();

  static const productId = 'com.poyrazsenn.poyrazplayer.supporter';
  static const _ch = MethodChannel('poyraz_push');

  /// (anahtar, ad, renk) — ilki herkese açık varsayılan
  static const themes = [
    ('light', 'Işık', kAccentDefault),
    ('ice', 'Buz', Color(0xFF8FD3FF)),
    ('mint', 'Nane', Color(0xFF9BE7B4)),
    ('lavender', 'Lavanta', Color(0xFFC9B5FF)),
    ('rose', 'Gül', Color(0xFFFFAFC0)),
    ('gold', 'Altın', Color(0xFFE7C77A)),
  ];

  /// (iOS'taki alternatif simge adı ya da null, ad, önizleme)
  static const icons = [
    (null, 'Varsayılan', 'Varsayilan'),
    ('AppIcon-Gece', 'Gece', 'Gece'),
    ('AppIcon-Acik', 'Açık', 'Acik'),
    ('AppIcon-Orman', 'Orman', 'Orman'),
    ('AppIcon-Lavanta', 'Lavanta', 'Lavanta'),
    ('AppIcon-Altin', 'Altın', 'Altin'),
  ];

  /// Yılbaşı simgesi: herkese ücretsiz, 31 Aralık – 3 Ocak arasında kendiliğinden gelir; sonra önceki simge döner
  static const snow = ('AppIcon-Kar', 'Kar', 'Kar');

  /// Bugün: telefonun değil sunucunun saati; tarihi ileri alan simgeyi erken görmesin. Bilinmiyorsa null.
  DateTime? Function() clock = () => Api.serverNow;

  /// 31 Aralık – 3 Ocak. O güne kadar simge uygulamanın hiçbir yerinde görünmez (yılbaşı animasyonu 24 Aralık'ta başlar).
  bool get season {
    final d = clock();
    if (d == null) return false;
    return (d.month == 12 && d.day == 31) || (d.month == 1 && d.day <= 3);
  }

  static bool isFree(String? name) => name == null || name == snow.$1;

  /// (anahtar, ad) — Cam bugünkü ana sayfa, herkese açık
  static const homes = [
    ('cam', 'Cam'),
    ('vitrin', 'Vitrin'),
    ('bugun', 'Bugün'),
    ('akis', 'Akış'),
  ];

  /// Yılbaşı ana ekranı: herkese ücretsiz, 31 Aralık – 3 Ocak arasında Cam'ın yerine kendiliğinden gelir
  static const newYearHome = ('yilbasi', 'Yılbaşı');

  /// Ayarlar'da görünen ana ekranlar
  List<(String, String)> get shownHomes => [if (season) newYearHome, ...homes];

  /// O yılbaşı için Ayarlar'da yapılan seçim ("2028:1" yılbaşı, "2028:0" başka düzen). Denemede saklanmaz.
  String? _trialPick;
  bool _trial = false;
  String? get _nyPick => _trial ? _trialPick : Api.I.prefs.getString('homeNY');

  /// Şu an gösterilecek ana ekran. Paketten düzen seçmiş olana dokunulmaz; isterse listeden açar.
  String get homeNow {
    if (!season) return home.value;
    final y = Splash.yearOf(clock()!), p = _nyPick;
    final on = p == '$y:1' || (p != '$y:0' && home.value == 'cam');
    return on ? newYearHome.$1 : home.value;
  }

  /// Seçim değişince artar (seçili düzen aynı kalsa da ana sayfa yenilensin)
  final homeBus = ValueNotifier<int>(0);
  late final Listenable homeChanged = Listenable.merge([home, homeBus]);

  /// Yalnızca TestFlight: saati yeni yıla 40 saniye kalaya alır; uygulama yeniden açılınca biter
  void tryNewYear() {
    final y = DateTime.now().year, w = Stopwatch()..start();
    _trial = true;
    _trialPick = null;
    clock = () => DateTime(y, 12, 31, 23, 59, 20).add(w.elapsed);
    home.value = 'cam';
    homeBus.value++;
  }

  /// Seçili ana ekran teması (paket yoksa her zaman Cam)
  final home = ValueNotifier<String>('cam');

  final unlocked = ValueNotifier<bool>(false);
  final busy = ValueNotifier<bool>(false);
  final error = ValueNotifier<String>('');
  final icon = ValueNotifier<String?>(null);
  ProductDetails? product;
  StreamSubscription<List<PurchaseDetails>>? _sub;
  Completer<bool>? _restore;

  String get theme => Api.I.prefs.getString('accent') ?? 'light';

  /// Açılışta (runApp'ten önce): kilidi ve seçili rengi yükle, satın alma akışını dinle.
  Future<void> init() async {
    unlocked.value = !kStore || Api.I.prefs.getBool('sup') == true;
    _applyTheme(unlocked.value ? theme : 'light');
    // beta 7–8'deki eski ekranlar → en yakın yenisi
    final h = Api.I.prefs.getString('homeTheme') ?? 'cam';
    final hh = const {'sinema': 'vitrin', 'perde': 'bugun', 'afis': 'akis'}[h] ?? h;
    if (hh != h) await Api.I.prefs.setString('homeTheme', hh);
    home.value = unlocked.value && homes.any((x) => x.$1 == hh) ? hh : 'cam';
    try {
      icon.value = await _ch.invokeMethod<String>('icon');
    } catch (_) {}
    if (!kStore) return;
    _sub = InAppPurchase.instance.purchaseStream.listen(_onPurchases, onError: (_) => busy.value = false);
    // iade denetimi açılışı bekletmesin; simge değişirse iOS'un penceresi de animasyonun üstüne binmesin
    unawaited(Splash.done.then((_) => checkRefund()));
  }

  /// App Store'un bir alım için verdiği kayıt (StoreKit 2 JSON'u); iade edilmişse içinde revocationDate vardır
  static ({String id, bool refunded})? _record(String? json) {
    try {
      final m = jsonDecode(json ?? '') as Map<String, dynamic>;
      return (id: '${m['transactionId']}', refunded: m['revocationDate'] != null);
    } catch (_) {
      return null; // StoreKit 1 ya da boş kayıt
    }
  }

  /// Bu Apple hesabındaki paket alımları, iade edilenler de içinde (testler değiştirir)
  Future<List<String?>> Function() history =
      () async => [for (final t in await SK2Transaction.transactions()) if (t.productId == productId) t.jsonRepresentation];

  /// Apple'ın iade ettiği paketi kilitler. Emin olunamayan her durumda (çevrimdışı, eski iOS, kayıt yok, geçerli başka
  /// alım var) paket açık kalır: parasını veren yanlışlıkla kilitlenmesin. Her iade bir kez işlenir; iadeden sonra
  /// yeniden alan da eski kayıt yüzünden kilitlenmez.
  Future<void> checkRefund() async {
    if (!kStore || !unlocked.value) return;
    final List<({String id, bool refunded})> all;
    try {
      all = [for (final j in await history()) if (_record(j) case final r?) r];
    } catch (_) {
      return;
    }
    if (all.isEmpty || all.any((r) => !r.refunded)) return;
    final seen = Api.I.prefs.getStringList('supRefunds') ?? const <String>[];
    final fresh = [for (final r in all) if (!seen.contains(r.id)) r.id];
    if (fresh.isEmpty) return;
    await Api.I.prefs.setStringList('supRefunds', [...seen, ...fresh]);
    await lock();
  }

  /// Paketi bu telefonda kilitler; renk, ana ekran, açılış ve simge ücretsiz olanlara döner
  Future<void> lock() async {
    final p = Api.I.prefs;
    for (final k in const ['sup', 'accent', 'homeTheme']) {
      await p.remove(k);
    }
    if (kSplashes.any((s) => s.key == p.getString('splash') && !s.free)) await p.remove('splash');
    unlocked.value = false;
    error.value = '';
    home.value = 'cam';
    _applyTheme('light');
    rebuildAll();
    await p.remove('snowPrev'); // yılbaşından sonra paketin simgesine dönmesin
    if (!isFree(icon.value)) await setIcon(null);
  }

  void _applyTheme(String key) {
    accentColor.value = themes.firstWhere((t) => t.$1 == key, orElse: () => themes.first).$3;
  }

  Future<void> setTheme(String key) async {
    if (key != 'light' && !unlocked.value) return;
    await Api.I.prefs.setString('accent', key);
    _applyTheme(key);
    rebuildAll();
  }

  Future<void> setHome(String key) async {
    final ny = key == newYearHome.$1;
    if (ny ? !season : key != 'cam' && !unlocked.value) return;
    if (season) {
      final pick = '${Splash.yearOf(clock()!)}:${ny ? 1 : 0}';
      _trial ? _trialPick = pick : await Api.I.prefs.setString('homeNY', pick);
    }
    if (!ny) {
      await Api.I.prefs.setString('homeTheme', key);
      home.value = key;
    }
    homeBus.value++;
  }

  /// iOS bir onay penceresi gösterir ("Simgesini değiştirdin"); geri dönüş: başarılı mı
  Future<bool> setIcon(String? name) async {
    if (!isFree(name) && !unlocked.value) return false;
    final before = icon.value;
    try {
      final ok = await _ch.invokeMethod<bool>('setIcon', name) ?? false;
      if (!ok) return false;
      icon.value = name;
      if (name != snow.$1) {
        await Api.I.prefs.remove('snowPrev');
      } else if (before != name) {
        await Api.I.prefs.setString('snowPrev', before ?? '');
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Kar simgesinden önceki simge (paket kapandıysa varsayılan)
  Future<bool> _restoreIcon() {
    final prev = Api.I.prefs.getString('snowPrev') ?? '';
    return setIcon(unlocked.value && icons.any((i) => i.$1 == prev) ? prev : null);
  }

  bool _ending = false;

  /// Yılbaşı geçtiyse kar simgesinden önceki simgeye döner. Sunucunun saati bilinmiyorsa bekler, sonraki açılışta yeniden dener.
  Future<void> endSeason() async {
    if (_ending || clock() == null || season || icon.value != snow.$1) return;
    _ending = true;
    try {
      await _restoreIcon();
    } finally {
      _ending = false;
    }
  }

  /// Kar simgesi kendiliğinden gelsin mi (Ayarlar'daki anahtar; kapatan sonraki yıllarda da görmez)
  bool get snowAuto => Api.I.prefs.getBool('snowOn') ?? true;

  /// 31 Aralık'tan sonraki ilk açılışta varsayılan simgeyi kar simgesine çevirir. Yılbaşı başına bir kez: o günlerde
  /// varsayılana dönen yeniden kar görmez. Paketten simge seçmiş olana dokunmaz.
  Future<void> startSeason() async {
    if (defaultTargetPlatform != TargetPlatform.iOS || !season || !snowAuto || icon.value != null) return;
    final y = Splash.yearOf(clock()!);
    if (Api.I.prefs.getInt('snowYear') == y) return;
    if (await setIcon(snow.$1)) await Api.I.prefs.setInt('snowYear', y);
  }

  /// Ayarlar'daki anahtar
  Future<bool> setSnow(bool on) async {
    await Api.I.prefs.setBool('snowOn', on);
    if (on) return setIcon(snow.$1);
    return icon.value != snow.$1 || await _restoreIcon();
  }

  /// Fiyatı App Store'dan (ülkenin para birimiyle) al
  Future<ProductDetails?> load() async {
    if (product != null || !kStore) return product;
    try {
      if (!await InAppPurchase.instance.isAvailable()) return null;
      final r = await InAppPurchase.instance.queryProductDetails({productId});
      product = r.productDetails.where((p) => p.id == productId).firstOrNull;
    } catch (_) {}
    return product;
  }

  Future<void> buy() async {
    error.value = '';
    final p = await load();
    if (p == null) {
      error.value = tx('App Store\'a ulaşılamadı. Biraz sonra yeniden dene.');
      return;
    }
    busy.value = true;
    try {
      await InAppPurchase.instance.buyNonConsumable(purchaseParam: PurchaseParam(productDetails: p));
    } catch (_) {
      busy.value = false;
      error.value = tx('Satın alma başlatılamadı.');
    }
  }

  /// Satın alınanları geri yükle: bulunduysa true
  Future<bool> restore() async {
    error.value = '';
    busy.value = true;
    final c = _restore = Completer<bool>();
    try {
      await InAppPurchase.instance.restorePurchases();
    } catch (_) {
      if (!c.isCompleted) c.complete(false);
    }
    // App Store geri yüklenecek bir şey yoksa haber vermez: bir süre bekle
    final ok = await c.future.timeout(const Duration(seconds: 12), onTimeout: () => false);
    _restore = null;
    busy.value = false;
    if (!ok) error.value = tx('Bu Apple hesabında Destekçi paketi bulunamadı.');
    return ok;
  }

  Future<void> _onPurchases(List<PurchaseDetails> list) async {
    for (final p in list) {
      if (p.productID != productId) continue;
      switch (p.status) {
        case PurchaseStatus.purchased:
        case PurchaseStatus.restored:
          // iade haberi de buraya "purchased" olarak düşer
          if (_record(p.verificationData.localVerificationData)?.refunded ?? false) {
            busy.value = false;
            await checkRefund();
            break;
          }
          await Api.I.prefs.setBool('sup', true);
          unlocked.value = true;
          busy.value = false;
          error.value = '';
          final r = _restore;
          if (r != null && !r.isCompleted) r.complete(true);
        case PurchaseStatus.error:
          busy.value = false;
          error.value = tx('Satın alma tamamlanamadı.');
        case PurchaseStatus.canceled:
          busy.value = false;
        case PurchaseStatus.pending:
          // "Satın Almak İçin İste": aile yöneticisi onaylayınca akıştan 'purchased' gelir; düğme dönüp durmasın
          busy.value = false;
          error.value = tx('Satın alma onay bekliyor; onaylanınca kendiliğinden açılır.');
      }
      if (p.pendingCompletePurchase) {
        try {
          await InAppPurchase.instance.completePurchase(p);
        } catch (_) {}
      }
    }
  }

  void dispose() => _sub?.cancel();
}

/// Ayarlar → Geliştiriciyi destekle
class SupporterScreen extends StatefulWidget {
  final bool? beta; // yalnızca testler verir
  const SupporterScreen({super.key, this.beta});
  @override
  State<SupporterScreen> createState() => _SupporterScreenState();
}

class _SupporterScreenState extends State<SupporterScreen> {
  final s = Supporter.I;

  @override
  void initState() {
    super.initState();
    s.error.value = '';
    s.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  Widget _head(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(32, 22, 32, 8),
        child: T(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, letterSpacing: .5, color: Color(0x8CF5F5F7))),
      );

  Widget _card({required Widget child, EdgeInsets padding = const EdgeInsets.all(14)}) => Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        padding: padding,
        decoration: BoxDecoration(color: const Color(0x12FFFFFF), borderRadius: BorderRadius.circular(18)),
        child: child,
      );

  Future<void> _locked() async {
    HapticFeedback.selectionClick();
    iosToast(context, 'Bu seçenek Destekçi paketiyle açılır.');
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: s.unlocked,
      builder: (context, on, _) => Readable(child: CupertinoPageScaffold(
        backgroundColor: kBg,
        navigationBar: const CupertinoNavigationBar(
          middle: T('Geliştiriciyi destekle'),
          previousPageTitle: 'Geri',
          backgroundColor: Color(0xCC0B0B0D),
          border: null,
        ),
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.only(top: 12, bottom: 40), children: [
            _card(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset('assets/alt_icons/${[...Supporter.icons, Supporter.snow].firstWhere((i) => i.$1 == s.icon.value, orElse: () => Supporter.icons.first).$3}.png',
                      width: 60, height: 60),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    T(on ? 'Destekçisin, teşekkürler!' : 'Destekçi paketi',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    T(
                        on
                            ? 'Simgeler, renk ve ana ekran temaları, açılış animasyonları açık. Poyraz Player\'ı geliştirmeye devam etmemi sağlıyorsun.'
                            : 'Poyraz Player ücretsiz ve öyle kalacak. Bu paket tek seferlik bir teşekkür; uygulamayı kendine göre süslersin.',
                        style: const TextStyle(fontSize: 13, height: 1.4, color: Color(0xB3F5F5F7))),
                  ]),
                ),
              ]),
            ),

            _head(tx('UYGULAMA SİMGESİ')),
            _card(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
              child: ValueListenableBuilder<String?>(
                valueListenable: s.icon,
                builder: (context, cur, _) => GridView.count(
                  crossAxisCount: wideLayout(context) ? 6 : 3,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  childAspectRatio: wideLayout(context) ? 1.05 : 1.2,
                  children: [
                    for (final i in Supporter.icons)
                      Pressable(
                        onTap: () async {
                          if (!Supporter.isFree(i.$1) && !on) return _locked();
                          HapticFeedback.selectionClick();
                          await s.setIcon(i.$1);
                        },
                        // yalnızca TestFlight, gizli: Varsayılan'a basılı tutunca kar simgesi tarihi beklemeden denenir
                        // (uygulama yeniden açılınca geri döner)
                        onLongPress: i.$1 == null && (widget.beta ?? kBeta) ? () => s.setIcon(Supporter.snow.$1) : null,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Stack(clipBehavior: Clip.none, children: [
                            Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(17),
                                border: Border.all(color: cur == i.$1 ? kAccent : const Color(0x00000000), width: 2),
                              ),
                              padding: const EdgeInsets.all(2),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(14),
                                child: Image.asset('assets/alt_icons/${i.$3}.png', width: 60, height: 60),
                              ),
                            ),
                            if (!Supporter.isFree(i.$1) && !on)
                              const Positioned(
                                right: -4,
                                bottom: -4,
                                child: _Lock(),
                              ),
                          ]),
                          const SizedBox(height: 6),
                          T(i.$2,
                              style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: cur == i.$1 ? FontWeight.w700 : FontWeight.w500,
                                  color: cur == i.$1 ? const Color(0xFFF5F5F7) : const Color(0xB3F5F5F7))),
                        ]),
                      ),
                  ],
                ),
              ),
            ),

            if (s.season) ...[
              const SizedBox(height: 10),
              _card(
                child: ValueListenableBuilder<String?>(
                  valueListenable: s.icon,
                  builder: (context, cur, _) => Row(children: [
                    ClipRRect(borderRadius: BorderRadius.circular(9), child: Image.asset('assets/alt_icons/${Supporter.snow.$3}.png', width: 40, height: 40)),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        T('Yılbaşı simgesi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        SizedBox(height: 2),
                        T('3 Ocak\'tan sonra önceki simgen geri gelir.', style: TextStyle(fontSize: 12.5, height: 1.35, color: Color(0x8CF5F5F7))),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    CupertinoSwitch(
                      value: cur == Supporter.snow.$1,
                      activeTrackColor: const Color(0xFF34C759),
                      onChanged: (v) async {
                        HapticFeedback.selectionClick();
                        final ok = await s.setSnow(v);
                        if (!ok && context.mounted) iosToast(context, 'Simge değiştirilemedi.');
                      },
                    ),
                  ]),
                ),
              ),
            ],

            _head(tx('RENK TEMASI')),
            _card(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (final t in Supporter.themes)
                  Pressable(
                    onTap: () {
                      if (t.$1 != 'light' && !on) {
                        _locked();
                        return;
                      }
                      HapticFeedback.selectionClick();
                      s.setTheme(t.$1);
                    },
                    child: Column(children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: t.$3,
                          shape: BoxShape.circle,
                          border: Border.all(color: s.theme == t.$1 && (on || t.$1 == 'light') ? const Color(0xFFF5F5F7) : const Color(0x00000000), width: 2.5),
                        ),
                        child: t.$1 != 'light' && !on ? const Icon(CupertinoIcons.lock_fill, size: 14, color: Color(0xFF0B0B0D)) : null,
                      ),
                      const SizedBox(height: 6),
                      T(t.$2, style: const TextStyle(fontSize: 11, color: Color(0xB3F5F5F7))),
                    ]),
                  ),
              ]),
            ),
            _head(tx('ANA EKRAN')),
            _card(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              child: ListenableBuilder(
                listenable: s.homeChanged,
                builder: (context, _) {
                  final cur = s.homeNow;
                  bool free(String k) => k == 'cam' || k == Supporter.newYearHome.$1;
                  return Row(children: [
                  for (final h in s.shownHomes)
                    Expanded(
                      child: Pressable(
                        // yalnızca TestFlight, gizli: Cam'a basılı tutunca yılbaşı ekranı denenir
                        onLongPress: h.$1 == 'cam' && (widget.beta ?? kBeta) ? () {
                          HapticFeedback.mediumImpact();
                          s.tryNewYear();
                          setState(() {});
                        } : null,
                        onTap: () {
                          if (!free(h.$1) && !on) {
                            _locked();
                            return;
                          }
                          HapticFeedback.selectionClick();
                          s.setHome(h.$1);
                        },
                        child: Column(children: [
                          Stack(clipBehavior: Clip.none, children: [
                            Container(
                              width: 56,
                              height: 76,
                              decoration: BoxDecoration(
                                color: const Color(0x14FFFFFF),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: cur == h.$1 ? kAccent : const Color(0x1AFFFFFF), width: cur == h.$1 ? 2 : 1),
                              ),
                              child: HomeThemePreview(h.$1, on: cur == h.$1),
                            ),
                            if (!free(h.$1) && !on) const Positioned(right: -4, bottom: -4, child: _Lock()),
                          ]),
                          const SizedBox(height: 6),
                          T(h.$2,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: cur == h.$1 ? FontWeight.w700 : FontWeight.w500,
                                  color: cur == h.$1 ? const Color(0xFFF5F5F7) : const Color(0xB3F5F5F7))),
                        ]),
                      ),
                    ),
                ]);
                },
              ),
            ),
            const SizedBox(height: 12),
            Pressable(
              onTap: () => Navigator.of(context).push(CupertinoPageRoute(builder: (_) => const SplashScreen())),
              child: _card(
                child: Row(children: [
                  for (final k in const ['neon', 'altin', 'blok'])
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: Image.asset('assets/acilis/$k.jpg', width: 30, height: 46, fit: BoxFit.cover),
                      ),
                    ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      T('Açılış animasyonu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      SizedBox(height: 2),
                      T('Neon, Altın ve Blok; dokunup izle', style: TextStyle(fontSize: 12, color: Color(0x99F5F5F7))),
                    ]),
                  ),
                  const Icon(CupertinoIcons.chevron_right, size: 17, color: Color(0x59F5F5F7)),
                ]),
              ),
            ),

            const SizedBox(height: 26),
            if (!on && kStore) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ValueListenableBuilder<bool>(
                  valueListenable: s.busy,
                  builder: (context, b, _) => Pressable(
                    onTap: b ? null : s.buy,
                    child: Container(
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: kAccent, borderRadius: BorderRadius.circular(26)),
                      child: b
                          ? const CupertinoActivityIndicator(color: Color(0xFF0B0B0D))
                          : Text('${tx('Destekçi paketi')} · ${s.product?.price ?? '2,99 \$'}',
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Color(0xFF0B0B0D))),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Center(
                child: CupertinoButton(
                  onPressed: () => s.restore(),
                  child: const T('Satın alınanları geri yükle',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xBFF5F5F7))),
                ),
              ),
            ],
            // TestFlight: kilitli hâli ve satın almayı yeniden denemek için (4.0'ın App Store sürümünde yok)
            if (on && kStore && (widget.beta ?? kBeta)) ...[
              Center(
                child: CupertinoButton(
                  onPressed: () async {
                    HapticFeedback.selectionClick();
                    await s.lock();
                    if (context.mounted) iosToast(context, 'Paket sıfırlandı.');
                  },
                  child: const T('Paketi sıfırla',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xBFF5F5F7))),
                ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(32, 0, 32, 10),
                child: T('Yalnızca TestFlight sürümünde görünür. Yeniden satın almak ücretsizdir.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.4, color: Color(0x8CF5F5F7))),
              ),
            ],
            ValueListenableBuilder<String>(
              valueListenable: s.error,
              builder: (context, e, _) => e.isEmpty
                  ? const SizedBox()
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(32, 0, 32, 8),
                      child: Text(e, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: Color(0xFFFF6961))),
                    ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 32),
              child: T('Tek seferlik ödeme. Uygulamadaki hiçbir özellik kilitlenmez.',
                  textAlign: TextAlign.center, style: TextStyle(fontSize: 11, height: 1.4, color: Color(0x8CF5F5F7))),
            ),
          ]),
        ),
      )),
    );
  }
}

class _Lock extends StatelessWidget {
  const _Lock();
  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(color: const Color(0xFF2C2C31), shape: BoxShape.circle, border: Border.all(color: kBg, width: 2)),
        child: const Icon(CupertinoIcons.lock_fill, size: 11, color: Color(0xFFF5F5F7)),
      );
}
