import 'package:flutter/services.dart';

/// Ana ekran widget'ıyla paylaşılan klasör (App Group) ve widget'ı yenileme.
class PoyrazWidget {
  static const _ch = MethodChannel('poyraz_widget');

  /// Paylaşılan klasörün yolu; App Group yoksa (ör. imzasız derleme) null.
  static Future<String?> dir() async {
    try {
      return await _ch.invokeMethod<String>('dir');
    } catch (_) {
      return null;
    }
  }

  /// Widget'ların zaman çizelgesini yeniden yükle.
  static Future<void> reload() async {
    try {
      await _ch.invokeMethod('reload');
    } catch (_) {}
  }
}
