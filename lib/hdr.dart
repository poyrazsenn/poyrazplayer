import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:media_kit_hdr/media_kit_hdr.dart';

import 'api.dart';

/// iPhone'da gerçek HDR. HDR film mpv'nin Metal yüzeyinde (gpu-next) oynar ve ekranın parlaklık payını kullanır.
/// Ekranı HDR olmayan aygıtta, iOS 16 altında, ayar kapalıyken ve SDR dosyalarda görüntü eskisi gibi Flutter dokusundadır: orada HDR, SDR'a çevrilir.
class Hdr {
  Hdr._();

  /// Bu aygıtta yapılabiliyor mu: ekranı HDR iPhone/iPad ([hdrScreen]), iOS 16 ve üstü
  static bool supported = false;

  /// Son HDR filmde uygulama kapandığı için ayar kendiliğinden kapatıldı (açılışta bir kez söylenir)
  static bool turnedOff = false;

  /// Yüzey bu açılışta hiç görüntü veremedi: her filmde yeniden beklemeyelim, uygulama kapanana kadar eski görüntü
  static bool broken = false;

  /// Ekranı gerçekten HDR olan aygıtlar. LCD ekranda yüzey parlaklık katmaz, yalnızca telefonu yorar.
  /// iPhone: LCD olanlar bellidir (8, SE, XR, 11), sonraki hepsi OLED. iPad: mini-LED ve OLED iPad Pro'lar.
  static bool hdrScreen(String model) {
    final m = RegExp(r'^(iPhone|iPad)(\d+),(\d+)$').firstMatch(model);
    if (m == null) return false;
    final a = int.parse(m[2]!), b = int.parse(m[3]!);
    if (m[1] == 'iPhone') {
      if (a < 10) return false;
      return !const {'10,1', '10,2', '10,4', '10,5', '11,8', '12,1', '12,8', '14,6'}.contains('$a,$b');
    }
    return switch (a) {
      13 => b >= 8 && b <= 11, // iPad Pro 12,9 (5. nesil)
      14 => b == 5 || b == 6, // iPad Pro 12,9 (6. nesil)
      16 => b >= 3 && b <= 6, // iPad Pro (M4)
      17 => b >= 1 && b <= 4, // iPad Pro (M5)
      _ => false,
    };
  }

  static Future<bool> _eligible() async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return false;
    try {
      final model = await const MethodChannel('poyraz_push').invokeMethod<String>('model');
      return hdrScreen(model ?? '') && (await hdrSurfaceEligibility()).eligible;
    } catch (_) {
      return false;
    }
  }

  /// Kullanıcı Ayarlar'dan açar: OLED bir iPhone'da denenene kadar kendiliğinden açık gelmez
  static bool get on => supported && (Api.I.prefs.getBool('hdr') ?? false);
  static set on(bool v) {
    broken = false;
    Api.I.prefs.setBool('hdr', v);
  }

  static Future<void> init({@visibleForTesting bool? eligible}) async {
    supported = eligible ?? await _eligible();
    turnedOff = false;
    if (Api.I.prefs.getBool('hdrTry') ?? false) {
      // yüzey açılırken uygulama çöktü: bir daha aynı yerde çökmesin
      await Api.I.prefs.remove('hdrTry');
      await Api.I.prefs.setBool('hdr', false);
      turnedOff = supported;
    }
    // uygulamayı kullanıcı kapatırsa çökme sanılmasın
    if (supported) _life ??= AppLifecycleListener(onInactive: settled);
  }

  // ignore: unused_field
  static AppLifecycleListener? _life;

  /// Jellyfin'in video akışı bilgisine göre HDR mi (HDR10, HDR10+, HLG, Dolby Vision)
  static bool isHdr(J? video) {
    if (video == null) return false;
    final range = '${video['VideoRange'] ?? ''}'.toUpperCase(), type = '${video['VideoRangeType'] ?? ''}'.toUpperCase();
    if (type == 'SDR' || type == 'DOVIWITHSDR') return false;
    return range == 'HDR' || type.startsWith('HDR10') || type == 'HLG' || type.startsWith('DOVI');
  }

  /// Yüzey açılmadan önce işaret konur, görüntü birkaç saniye sorunsuz oynayınca ya da oynatıcı kapanınca kaldırılır.
  /// İşaret yerinde kaldıysa uygulama o sırada çökmüştür ([init]).
  static Future<void> begin() => Api.I.prefs.setBool('hdrTry', true);
  static void settled() {
    if (Api.I.prefs.containsKey('hdrTry')) Api.I.prefs.remove('hdrTry');
  }
}
