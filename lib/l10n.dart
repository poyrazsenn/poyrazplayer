import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n_de.dart';
import 'l10n_en.dart';

/// Uygulamanın dili.
///
/// Yazılar kaynak kodda Türkçe durur ve ekrana çizilirken çevrilir: `T('Ayarlar')` ya da `t('Ayarlar')`.
/// Çeviriler Türkçe metnin kendisiyle anahtarlanır (l10n_en.dart, l10n_de.dart). Çevirisi olmayan metin Türkçe kalır;
/// film adı gibi sunucudan gelen yazılar sözlükte olmadığı için olduğu gibi görünür.
class L {
  L._();

  static const langs = {'auto': 'Otomatik', 'tr': 'Türkçe', 'en': 'English', 'de': 'Deutsch'};

  /// Etkin dil: tr | en | de
  static String lang = 'tr';

  /// Dil değişince bütün uygulama yeniden çizilir
  static final changed = ValueNotifier<int>(0);

  /// Ayardaki seçim: auto | tr | en | de
  static String choice = 'auto';

  static SharedPreferences? _p;

  static Future<void> init(SharedPreferences p) async {
    _p = p;
    choice = p.getString('lang') ?? 'auto';
    lang = _resolve(choice);
  }

  static String _resolve(String c) {
    if (c != 'auto') return c;
    final d = ui.PlatformDispatcher.instance.locale.languageCode;
    return d == 'tr' || d == 'de' ? d : 'en';
  }

  static Future<void> set(String c) async {
    choice = c;
    await _p?.setString('lang', c);
    final n = _resolve(c);
    if (n != lang) {
      lang = n;
      changed.value++;
      // const widget'lar dahil her şey yeniden çizilsin
      await WidgetsBinding.instance.reassembleApplication();
    }
  }

  /// Sunucu tarafına (Poyraz Push) ve Jellyfin'e iletilecek dil kodu
  static String get code => lang;

  static Locale get locale => Locale(lang);
}

Map<String, String> get _dict => L.lang == 'de' ? kDe : (L.lang == 'en' ? kEn : const {});

/// Türkçe metnin etkin dildeki karşılığı (yoksa kendisi).
String t(String tr) {
  if (L.lang == 'tr' || tr.isEmpty) return tr;
  final d = _dict;
  var v = d[tr];
  if (v == null && L.lang == 'de') v = kEn[tr]; // Almancası yoksa İngilizcesi
  if (v == null) return tr;
  final bar = v.indexOf('|');
  return bar < 0 ? v : v.substring(bar + 1); // "tekil|çoğul": sayısız kullanımda çoğul
}

/// Değişkenli metin: tf('{n} bölüm', {'n': 3}). Çeviride "tekil|çoğul" varsa n'ye göre seçilir.
String tf(String tr, Map<String, Object?> args) {
  String v = tr;
  if (L.lang != 'tr') {
    var x = _dict[tr];
    if (x == null && L.lang == 'de') x = kEn[tr];
    if (x != null) {
      final bar = x.indexOf('|');
      if (bar >= 0) {
        final n = args['n'];
        x = (n is num && n == 1) ? x.substring(0, bar) : x.substring(bar + 1);
      }
      v = x;
    }
  }
  args.forEach((k, a) => v = v.replaceAll('{$k}', '${a ?? ''}'));
  return v;
}

/// Ekrana çizilirken çevrilen Text. `const T('Ayarlar')` yazılabilir.
class T extends StatelessWidget {
  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  final TextScaler? textScaler;
  final String? semanticsLabel;
  const T(this.data,
      {super.key, this.style, this.maxLines, this.overflow, this.textAlign, this.softWrap, this.textScaler, this.semanticsLabel});

  @override
  Widget build(BuildContext context) => Text(
        t(data),
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
        softWrap: softWrap,
        textScaler: textScaler,
        semanticsLabel: semanticsLabel == null ? null : t(semanticsLabel!),
      );
}

/// t() ile aynı; `t` adlı bir yerel değişkenin gölgelediği yerlerde kullanılır.
String tx(String tr) => t(tr);

/// "S2:B4" / "S2:E4" / "S2:F4"
String epMark(Map it) => tf('S{s}:B{e}', {'s': it['ParentIndexNumber'] ?? '?', 'e': it['IndexNumber'] ?? '?'});

/// 0–1 → "%64" / "64%" / "64 %"
String pct(num f) {
  final n = (f * 100).round();
  return L.lang == 'tr' ? '%$n' : L.lang == 'de' ? '$n %' : '$n%';
}

/// Büyük harfe çevirir. Türkçede i → İ ve ı → I; Dart'ın toUpperCase'i "Pazartesi"yi "PAZARTESI" yapıyordu.
String upper(String s) => (L.lang == 'tr' ? s.replaceAll('i', 'İ').replaceAll('ı', 'I') : s).toUpperCase();
