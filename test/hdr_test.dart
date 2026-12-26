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

  test('yüzey açılırken uygulama kapanırsa HDR bir sonraki açılışta kapalı gelir, elle yeniden açılır', () async {
    SharedPreferences.setMockInitialValues({});
    await Api.I.init();
    await Hdr.init(eligible: true);
    expect(Hdr.on, isTrue);
    expect(Hdr.turnedOff, isFalse);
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
