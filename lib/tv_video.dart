import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Android TV'de filmin ekrana gittiği yollar (oynatıcı → Ses ve altyazı → Görüntü yolu).
///
/// Oynatma motorunun Android'deki kendi seçimi ("auto-safe") her kareyi çipin çözücüsünden işlemciyle belleğe
/// kopyalar, sonra ekran kartına yükler. Mi Stick 4K'da 10 Mb/sn'lik 1080p bir film bile bu yüzden kasıyordu.
/// Doğrudan yolda kareyi çözücü kendisi ekrana verir; ne işlemci ne ekran kartı kareye dokunur. Kopyalama yolu, çipin
/// çözemediği dosyalar için duruyor.
/// (Motorun üçüncü bir yolu daha var: hwdec=mediacodec + vo=gpu. Android 11'de görüntü siyah kaldı, uygulama kapandı.)
const kTvPaths = ['Doğrudan', 'Kopyalama'];

/// Doğrudan yolun katmanı: arayüzün arkasında duran görünüm (Android tarafı: tool/android/kur.py → Film).
class TvSurface {
  TvSurface._();
  static const _ch = MethodChannel('poyraz_film');
  static bool _bound = false;
  static Object? _owner;

  /// Katmanın oynatma motoruna verilen adresi; 0 = katman yok (kapalı ya da uygulama arkada)
  static final ref = ValueNotifier<int>(0);

  /// Bu açılışta doğrudan yolda oynamayanlar → onların yolu. Çipin çözemediği kodek: 1 (kopyalama); çözücünün iki kez
  /// takıldığı film (öğe kimliğiyle): 2 (işlemci)
  static final failed = <String, int>{};

  /// Çözücünün bir kez takıldığı filmler
  static final stuck = <String>{};

  /// Katmanı açar, yüzeyi hazır olana kadar bekler. [shape] en/boy oranı, [fps] filmin kare hızı.
  static Future<bool> open(Object owner, double shape, double fps) async {
    if (!_bound) {
      _bound = true;
      _ch.setMethodCallHandler((c) async {
        if (c.method == 'yuzey') ref.value = (c.arguments as num).toInt();
      });
    }
    _owner = owner;
    try {
      final id = await _ch.invokeMethod<int>('ac', {'oran': shape, 'hiz': fps}) ?? 0;
      if (id != 0) ref.value = id;
    } catch (e) {
      debugPrint('doğrudan yol açılamadı: $e');
      return false;
    }
    for (var i = 0; i < 60 && ref.value == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return ref.value != 0;
  }

  /// Görüntünün gerçek en/boy oranı dosyada yazandan farklı çıktıysa
  static Future<void> shape(double shape) async {
    try {
      await _ch.invokeMethod('oran', shape);
    } catch (_) {}
  }

  static Future<void> close(Object owner) async {
    if (!identical(_owner, owner)) return; // yerine yeni bir oynatıcı açılmış
    _owner = null;
    ref.value = 0;
    try {
      await _ch.invokeMethod('kapat');
    } catch (_) {}
  }
}
