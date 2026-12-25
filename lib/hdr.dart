import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:media_kit_hdr/media_kit_hdr.dart';

import 'api.dart';

/// iPhone'da gerçek HDR. HDR film mpv'nin Metal yüzeyinde (gpu-next) oynar ve ekranın parlaklık payını kullanır.
/// iOS 16 altında, ayar kapalıyken ve SDR dosyalarda görüntü eskisi gibi Flutter dokusundadır: orada HDR, SDR'a çevrilir.
class Hdr {
  Hdr._();

  /// Bu aygıtta yapılabiliyor mu (iPhone/iPad, iOS 16 ve üstü)
  static bool supported = false;

  /// Son HDR filmde uygulama kapandığı için ayar kendiliğinden kapatıldı (açılışta bir kez söylenir)
  static bool turnedOff = false;

  /// Yüzey bu açılışta hiç görüntü veremedi: her filmde yeniden beklemeyelim, uygulama kapanana kadar eski görüntü
  static bool broken = false;

  static bool get on => supported && (Api.I.prefs.getBool('hdr') ?? true);
  static set on(bool v) {
    broken = false;
    Api.I.prefs.setBool('hdr', v);
  }

  static Future<void> init({@visibleForTesting bool? eligible}) async {
    supported = eligible ?? (defaultTargetPlatform == TargetPlatform.iOS && (await hdrSurfaceEligibility()).eligible);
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
