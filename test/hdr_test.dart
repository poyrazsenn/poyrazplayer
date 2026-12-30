// HDR görüntü: hangi dosya HDR sayılır, uygulama çökerse kendiliğinden kapanma. flutter test test/hdr_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/hdr.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('dosya türü Jellyfin bilgisinden doğru okunur', () {
    bool h(String? range, String? type) => Hdr.isHdr({'VideoRange': range, 'VideoRangeType': type});
    for (final t in ['HDR10', 'HDR10Plus', 'HLG', 'DOVI', 'DOVIWithHDR10', 'DOVIWithHLG', 'DOVIWithELHDR10Plus']) {
      expect(h('HDR', t), isTrue, reason: t);
      expect(h(null, t), isTrue, reason: '$t, yalnızca tür');
    }
    expect(h('HDR', null), isTrue);
    expect(h('SDR', 'SDR'), isFalse);
    expect(h('SDR', 'DOVIWithSDR'), isFalse);
    expect(h('Unknown', 'Unknown'), isFalse);
    expect(h(null, null), isFalse);
    expect(Hdr.isHdr(null), isFalse);
  });

  test('HDR yalnız ekranı HDR olan iPhone ve iPad\'lerde', () {
    for (final m in ['iPhone10,3', 'iPhone10,6', 'iPhone11,2', 'iPhone11,6', 'iPhone12,3', 'iPhone12,5', 'iPhone13,1', 'iPhone14,2',
      'iPhone14,7', 'iPhone15,4', 'iPhone17,5', 'iPhone19,1', 'iPad13,8', 'iPad14,5', 'iPad16,3', 'iPad17,1']) {
      expect(Hdr.hdrScreen(m), isTrue, reason: m);
    }
    for (final m in ['iPhone10,1', 'iPhone10,5', 'iPhone11,8', 'iPhone12,1', 'iPhone12,8', 'iPhone14,6', 'iPhone9,3', 'iPad11,3',
      'iPad13,1', 'iPad13,4', 'iPad13,18', 'iPad14,3', 'iPad14,8', 'iPad16,1', 'arm64', '']) {
      expect(Hdr.hdrScreen(m), isFalse, reason: m);
    }
  });

  test('yüzey açılırken uygulama kapanırsa HDR bir sonraki açılışta kapalı gelir, elle yeniden açılır', () async {
    SharedPreferences.setMockInitialValues({});
    await Api.I.init();
    await Hdr.init(eligible: true);
    expect(Hdr.on, isFalse, reason: 'kullanıcı açar');
    expect(Hdr.turnedOff, isFalse);
    Hdr.on = true;
    expect(Hdr.on, isTrue);
    // düzgün kapanan oynatıcı iz bırakmaz
    await Hdr.begin();
    Hdr.settled();
    await Hdr.init(eligible: true);
    expect(Hdr.on, isTrue);
    // çökme: işaret yerinde kalır
    await Hdr.begin();
    await Hdr.init(eligible: true);
    expect(Hdr.on, isFalse);
    expect(Hdr.turnedOff, isTrue);
    await Hdr.init(eligible: true);
    expect(Hdr.turnedOff, isFalse, reason: 'bir kez söylenir');
    Hdr.on = true;
    expect(Hdr.on, isTrue);
    // iOS 15 ve altı, Android
    await Hdr.init(eligible: false);
    expect(Hdr.on, isFalse);
  });
}
