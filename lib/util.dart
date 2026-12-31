import 'package:flutter/cupertino.dart';

import 'api.dart';
import 'l10n.dart';
import 'tv.dart';

// Poyraz Player · A · Cam tasarım sistemi
const kBg = Color(0xFF0B0B0D); // zemin
const kBar = Color(0xF20B0B0D);
const kCard = Color(0xFF1C1C21); // kart / görsel yer tutucu
const kSheet = Color(0xFF1C1C21); // alttan açılan sayfalar
const kBlue = Color(0xFFF5F5F7); // birincil (beyaz düğmeler, ilerleme)
const kInk = Color(0xFF0B0B0D); // beyaz zemin üstündeki yazı
/// Vurgu rengi (logo üçgeni, düğmeler, seçili satırlar). Varsayılan sıcak ışık; Destekçi paketiyle değişebilir.
const kAccentDefault = Color(0xFFFFC98F);
final accentColor = ValueNotifier<Color>(kAccentDefault);
Color get kAccent => accentColor.value;

/// Renk teması değişti: ekrandaki her şeyi yeniden çiz (sayfalar ve gezinme yerinde kalır).
void rebuildAll() {
  void r(Element e) {
    e.markNeedsBuild();
    e.visitChildren(r);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(r);
}
const kMuted = Color(0xFF9C9CA6);
const kGlass = Color(0x9926262C); // buğulu cam dolgusu

/// iPad düzeninin başladığı ve iki sütuna geçilen genişlik ([PadScale] uygulandıktan sonra)
const kWide = 600.0, kSplit = 900.0;

/// iPad'de bütün arayüz ekranla birlikte büyür: yazılar, simgeler, afişler, düğmeler ve açılan pencereler.
/// iPhone boyutundaki tasarım 11 inçte 1,18, 13 inçte 1,3 kat çizilir; dar pencerede (yan yana iki uygulama) olduğu gibi kalır.
/// Uygulama açıkken ağacın yapısı değişmesin diye iPad'de her zaman sarılır, iPhone'da hiç sarılmaz.
class PadScale extends StatelessWidget {
  final Widget child;
  const PadScale({super.key, required this.child});

  static double of(Size s) => s.shortestSide < 700 ? 1 : (1.18 * s.shortestSide / 820).clamp(1.1, 1.3);

  @override
  Widget build(BuildContext context) {
    final m = MediaQuery.of(context), w = (m.size.width / of(m.size)).roundToDouble(); // tam sayı: kaydırmalı sayfalarda yuvarlama hatası birikmesin
    final k = m.size.width / w, size = Size(w, m.size.height / k);
    return MediaQuery(
      data: m.copyWith(
        size: size,
        devicePixelRatio: m.devicePixelRatio * k,
        padding: m.padding / k,
        viewPadding: m.viewPadding / k,
        viewInsets: m.viewInsets / k,
        systemGestureInsets: m.systemGestureInsets / k,
      ),
      child: FittedBox(fit: BoxFit.fill, child: SizedBox.fromSize(size: size, child: child)),
    );
  }
}

/// Liste sayfaları geniş ekranda uçtan uca uzamasın: içerik en çok [max] genişlikte, ortada durur; kaydırma yine bütün ekranda.
/// İki yandaki boşluk güvenli alan gibi verilir; başlık çubuğu ve SafeArea buna kendiliğinden uyar, listeler [sideSlivers] ile.
class Readable extends StatelessWidget {
  final Widget child;
  final double max;
  const Readable({super.key, required this.child, this.max = 680});

  @override
  Widget build(BuildContext context) {
    final m = MediaQuery.of(context), side = (m.size.width - max) / 2;
    if (kTv || side < 24) return child; // TV'de bu sayfaların kendi dar sütunu var
    return MediaQuery(data: m.copyWith(padding: m.padding.copyWith(left: m.padding.left + side, right: m.padding.right + side)), child: child);
  }
}

List<Widget> sideSlivers(List<Widget> l) => [
      for (final s in l)
        s is CupertinoSliverNavigationBar || s is CupertinoSliverRefreshControl ? s : SliverSafeArea(top: false, bottom: false, sliver: s),
    ];

/// Büyük başlığı içerikle aynı hizaya getirir (iPad'de kenar payı 28, sistemin başlığı 16'da)
class TitleInset extends StatelessWidget {
  final Widget child;
  const TitleInset({super.key, required this.child});
  @override
  Widget build(BuildContext context) {
    final m = MediaQuery.of(context), d = hPad(context) - 16;
    return MediaQuery(data: m.copyWith(padding: m.padding.copyWith(left: m.padding.left + d, right: m.padding.right + d)), child: child);
  }
}

/// Ekranın tam pikseline oturtur: ölçekli iPad'de kesirli yükseklik resmin altında ince, açık bir çizgi bırakıyor
double snapPx(BuildContext c, double v) {
  final d = MediaQuery.devicePixelRatioOf(c);
  return (v * d / 2).round() * 2 / d;
}

/// Üstteki büyük görselin yüksekliği: dik iPad'de genişliğe, yatay iPad'de ekranın yarısına göre
double heroHeight(BuildContext c, double byWidth, [double byHeight = .52]) {
  final s = MediaQuery.sizeOf(c), a = s.width * byWidth, b = s.height * byHeight;
  return snapPx(c, a < b ? a : b);
}

/// iPad (ya da geniş pencere): üst sekme kapsülü
bool wideLayout(BuildContext c) => MediaQuery.sizeOf(c).width > kWide;

/// Yatay iPad: iki sütunlu detay sayfası
bool isSplit(BuildContext c) => MediaQuery.sizeOf(c).width >= kSplit;

/// Ayar benzeri düz sayfaların yan boşluğu: TV'de içerik ortada, okunur genişlikte durur
double formPad(BuildContext c) => kTv ? (MediaQuery.sizeOf(c).width - 780) / 2 + 16 : 16;

double hPad(BuildContext c) => kTv
    ? 44 // bazı TV'ler görüntünün kenarını kırpar
    : MediaQuery.sizeOf(c).width > kWide
        ? 28
        : 16;

/// Bir sırada kaç kart görünsün: telefon ~2.15, iPad ~3.3, geniş ~5.25
double cardWidth(BuildContext c) {
  final w = MediaQuery.sizeOf(c).width;
  final per = w > kSplit ? (kTv ? 5.25 : 4.25) : (w > kWide ? 3.3 : 2.15);
  return (w - 2 * hPad(c) - 12 * per.floor()) / per;
}

String rt(num? ticks) {
  if (ticks == null || ticks == 0) return '';
  final m = (ticks / 6e8).round();
  return m >= 60 ? '${m ~/ 60} ${tx('sa')} ${m % 60} ${tx('dk')}' : '$m ${tx('dk')}';
}

String fmt(Duration d) {
  final s = d.inSeconds.abs();
  final h = s ~/ 3600, m = (s % 3600) ~/ 60, x = s % 60;
  String two(int v) => v.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(x)}' : '$m:${two(x)}';
}

Duration ticks(dynamic t) => Duration(microseconds: ((t is num ? t : 0) / 10).round());

// ---------- "yeni" ne demek ----------

/// Sunucuya en çok bu kadar gün önce eklenene "yeni" denir (bildirimler ve ana sayfadaki "Yeni" sıraları).
const kNewDays = 15;

/// Eklenme anı: dizide son bölümün, ötekilerde kendisinin. Jellyfin 12 sezonda bu alanı boş bırakmaz, "0001" yılını yazar.
DateTime? addedAt(J x) {
  final d = DateTime.tryParse('${x['DateLastMediaAdded'] ?? ''}');
  return d != null && d.year > 1970 ? d : DateTime.tryParse('${x['DateCreated'] ?? ''}');
}

bool isRecent(DateTime? d) => d != null && DateTime.now().difference(d) < const Duration(days: kNewDays);

/// Jellyfin'in "son eklenenler" listesi tarihe bakmaz: her zaman en son 16 yapımı verir, küçük kütüphanede hepsini.
/// Buradan yalnızca gerçekten yeni olanlar çıkar. Liste yeniden eskiye sıralıdır, ilk eskide durulur.
Future<List<J>> onlyNew(List<J> latest) async {
  final out = <J>[];
  for (final x in latest) {
    var d = addedAt(x);
    // sezonun kendi tarihi ilk bölümünde kalır (dizininki de geri kalmış olabilir): son bölümünkine bak
    if (!isRecent(d) && (x['Type'] == 'Season' || x['Type'] == 'Series')) {
      d = await _lastEpisodeAdded('${x['Id']}');
      if (isRecent(d)) x['DateLastMediaAdded'] = d!.toUtc().toIso8601String();
    }
    if (!isRecent(d)) break;
    out.add(x);
  }
  return out;
}

Future<DateTime?> _lastEpisodeAdded(String id) async {
  try {
    final r = await Api.I.items('/Users/${Api.I.uid}/Items?ParentId=$id&Recursive=true&IncludeItemTypes=Episode'
        '&SortBy=DateCreated&SortOrder=Descending&Limit=1&Fields=DateCreated&EnableUserData=false&EnableImages=false');
    return r.isEmpty ? null : addedAt(r.first);
  } catch (_) {
    return null;
  }
}

// ---------- yaş sınırı ----------
String? ageKey(String? r) {
  final s = (r ?? '').trim().toUpperCase();
  if (s.isEmpty) return null;
  if (RegExp(r'^(G|TV-G|TV-Y|U|ALL|GENEL|0|TR-?GENEL|TR-?ALL)$').hasMatch(s)) return 'all';
  if (RegExp(r'^(TV-Y7|TV-Y7-FV|PG|TV-PG|7\+?|TR-?7\+?|6|8|9|10)$').hasMatch(s)) return '7';
  if (RegExp(r'^(PG-13|TV-14|12A?|12\+?|13\+?|14\+?|15\+?|16\+?|TR-?(13|15)\+?)$').hasMatch(s)) return '13';
  if (RegExp(r'^(R|NC-17|TV-MA|X|18\+?|TR-?18\+?|NR18|ADULT)$').hasMatch(s)) return '18';
  final m = RegExp(r'^\d+').firstMatch(s);
  if (m == null) return null;
  final n = int.parse(m.group(0)!);
  return n <= 0 ? 'all' : (n <= 9 ? '7' : (n <= 17 ? '13' : '18'));
}

/// Apple TV gibi düz yaş etiketi: 13+, Genel
String? ageLabel(String? r) {
  final k = ageKey(r);
  if (k == null) return null;
  return k == 'all' ? 'Genel' : '$k+';
}

const kAgeText = {
  'all': 'Genel izleyici kitlesi',
  '7': '7 yaş ve üzeri',
  '13': '13 yaş ve üzeri',
  '18': '18 yaş ve üzeri'
};

// ---------- içerik işaretleri (web istemcisiyle aynı etiketler: jp-siddet ...) ----------
const kDesc = {
  'siddet': 'Şiddet / Korku',
  'cinsellik': 'Cinsellik',
  'olumsuz': 'Olumsuz örnek olabilecek davranışlar'
};

List<String> descs(J? it) {
  final tags = (it?['Tags'] as List?) ?? const [];
  return tags
      .map((e) => '$e')
      .where((t) => t.startsWith('jp-') && kDesc.containsKey(t.substring(3)))
      .map((t) => t.substring(3))
      .toList();
}

// ---------- görsel seçimi ----------
class WideImg {
  final String url;
  final bool art; // görselin içinde zaten film adı/logosu var
  final bool poster;
  const WideImg(this.url, {this.art = false, this.poster = false});
}

WideImg wideImg(J it) {
  final a = Api.I;
  if ('${it['_img'] ?? ''}'.isNotEmpty) return WideImg('${it['_img']}');
  final t = (it['ImageTags'] as Map?) ?? const {};
  final bdt = (it['BackdropImageTags'] as List?) ?? const [];
  final pbdt = (it['ParentBackdropImageTags'] as List?) ?? const [];
  if (it['Type'] == 'Episode' && t['Primary'] != null) {
    return WideImg(a.image(it['Id'], 'Primary', tag: t['Primary']));
  }
  if (t['Thumb'] != null) return WideImg(a.image(it['Id'], 'Thumb', tag: t['Thumb']), art: true);
  if (it['ParentThumbImageTag'] != null && it['ParentThumbItemId'] != null) {
    return WideImg(a.image(it['ParentThumbItemId'], 'Thumb', tag: it['ParentThumbImageTag']), art: true);
  }
  if (bdt.isNotEmpty) return WideImg(a.image(it['Id'], 'Backdrop', tag: bdt.first));
  if (pbdt.isNotEmpty && it['ParentBackdropItemId'] != null) {
    return WideImg(a.image(it['ParentBackdropItemId'], 'Backdrop', tag: pbdt.first));
  }
  if (t['Primary'] != null) return WideImg(a.image(it['Id'], 'Primary', tag: t['Primary'], w: 500), poster: true);
  if (it['SeriesPrimaryImageTag'] != null && it['SeriesId'] != null) {
    return WideImg(a.image(it['SeriesId'], 'Primary', tag: it['SeriesPrimaryImageTag'], w: 500), poster: true);
  }
  return const WideImg('');
}

String? logoUrl(J it, {int w = 500}) {
  final t = (it['ImageTags'] as Map?) ?? const {};
  if (t['Logo'] != null) return Api.I.image(it['Id'], 'Logo', tag: t['Logo'], w: w);
  if (it['ParentLogoImageTag'] != null && it['ParentLogoItemId'] != null) {
    return Api.I.image(it['ParentLogoItemId'], 'Logo', tag: it['ParentLogoImageTag'], w: w);
  }
  return null;
}

String backdrop(J it, {int w = 1600}) {
  final a = Api.I;
  final bdt = (it['BackdropImageTags'] as List?) ?? const [];
  final pbdt = (it['ParentBackdropImageTags'] as List?) ?? const [];
  final t = (it['ImageTags'] as Map?) ?? const {};
  if (bdt.isNotEmpty) return a.image(it['Id'], 'Backdrop', tag: bdt.first, w: w);
  if (pbdt.isNotEmpty && it['ParentBackdropItemId'] != null) {
    return a.image(it['ParentBackdropItemId'], 'Backdrop', tag: pbdt.first, w: w);
  }
  if (t['Primary'] != null) return a.image(it['Id'], 'Primary', tag: t['Primary'], w: w);
  return '';
}

const kFields = 'Overview,Genres,OfficialRating,Tags';

/// [a] ile [b] arasındaki gün sayısı (takvim günü). Yerel saatle hesaplanırsa yaz saatine geçilen
/// 23 saatlik günde bir gün eksik çıkıyordu; bu yüzden tarihler UTC gün olarak karşılaştırılır.
int dayDiff(DateTime a, DateTime b) =>
    DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays;

/// Dizide "Oynat" hangi bölümü açsın?
///  1. En son bırakılan yarım bölüm (birden çok yarım bölüm varsa sıradaki ilk değil, en son izlenen)
///  2. Son izlenen bölümden sonraki izlenmemiş bölüm
///  3. İlk izlenmemiş bölüm; hepsi izlendiyse son izlenenin ardı ya da baştan
/// Özel bölümler (sezon 0) listede en başta gelir ama yalnızca yarım bırakıldıysa açılır.
/// Dosyası olmayan (yayınlanmamış) bölümler hiç açılmaz.
J? nextToPlay(List<J> eps) {
  Map ud(J e) => (e['UserData'] as Map?) ?? const {};
  bool played(J e) => ud(e)['Played'] == true;
  bool half(J e) => !played(e) && ((ud(e)['PlaybackPositionTicks'] as num?) ?? 0) > 0;
  String at(J e) => '${ud(e)['LastPlayedDate'] ?? ''}';
  J? latest(Iterable<J> l) {
    J? best;
    for (final e in l) {
      if (!played(e) && !half(e)) continue;
      if (best == null || at(e).compareTo(at(best)) >= 0) best = e;
    }
    return best;
  }

  final all = eps.where((e) => e['LocationType'] != 'Virtual').toList();
  if (all.isEmpty) return null;
  final any = latest(all);
  if (any != null && half(any)) return any;
  final regular = all.where((e) => (e['ParentIndexNumber'] as num?) != 0).toList();
  final l = regular.isEmpty ? all : regular;
  final last = latest(l);
  if (last != null && half(last)) return last;
  final i = last == null ? -1 : l.indexOf(last);
  for (final e in l.skip(i + 1)) {
    if (!played(e)) return e;
  }
  for (final e in l) {
    if (!played(e)) return e;
  }
  return i >= 0 && i + 1 < l.length ? l[i + 1] : l.first;
}

/// Yan dosya altyazıyı sunucudan kendi biçiminde iste: SRT'ye çevrilemeyen ASS/VTT/PGS da açılsın.
String subExt(Map s) {
  final c = '${s['Codec'] ?? ''}'.toLowerCase();
  return switch (c) {
    'ass' => 'ass',
    'ssa' => 'ssa',
    'webvtt' || 'vtt' => 'vtt',
    'pgssub' || 'pgs' || 'sup' => 'sup',
    _ => 'srt',
  };
}

const kTrDays = ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma', 'Cumartesi', 'Pazar'];
const kTrMonths = ['Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', 'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık'];

/// "2025-03-07T00:00:00Z" → "7 Mart 2025" (saat dilimi kaymasın diye sadece tarih kısmı)
String trDate(dynamic v) {
  final d = DateTime.tryParse('$v'.split('T').first);
  return d == null ? '' : '${d.day} ${tx(kTrMonths[d.month - 1])} ${d.year}';
}

/// "TR-13+" → "13 yaş ve üzeri", "TR-G" → "Genel izleyici kitlesi"; tanınmazsa olduğu gibi
String ageText(dynamic r) {
  final k = ageKey(r == null ? null : '$r');
  if (k == null) return '${r ?? ''}';
  if (k == 'all') return kAgeText['all']!;
  // gerçek yaşı koru (TR-16+ → 16 yaş ve üzeri); harf etiketlerde (R, TV-MA) gruba düş
  final n = RegExp(r'\d+').firstMatch('$r');
  return n != null ? tf('{n} yaş ve üzeri', {'n': n.group(0)}) : tx(kAgeText[k]!);
}
