// AirPlay yolu iPhone benzetiminde, gerçek Jellyfin'le. Benzetimde AirPlay aygıtı olmadığı için televizyon seçilmiş
// gibi yapılır: film mpv'den AVPlayer'a geçer, sarılır, altyazı/ses değişir, "bağlantı kesilince" mpv'ye döner.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jellyplus/airplay.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/downloads.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/player.dart';
import 'package:jellyplus/util.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

const srv = String.fromEnvironment('SRV'), tok = String.fromEnvironment('JTOK'), uid = String.fromEnvironment('JUID');
final ids = {for (final p in const String.fromEnvironment('IDS').split(',')) p.split(':').first: p.split(':').last};

// ignore: avoid_print
void say(String s) => print(s);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  Future<bool> until(WidgetTester t, bool Function() ok, {int seconds = 40}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      if (ok()) return true;
      await t.pump(const Duration(milliseconds: 150));
    }
    return ok();
  }

  Future<void> rest(WidgetTester t, int ms) async {
    final end = DateTime.now().add(Duration(milliseconds: ms));
    while (DateTime.now().isBefore(end)) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<List> sessions() async {
    final c = HttpClient();
    final q = await c.getUrl(Uri.parse('$srv/Sessions'));
    q.headers.set('Authorization', 'MediaBrowser Client="t", Device="t", DeviceId="t", Version="1", Token="$tok"');
    final r = await q.close();
    return jsonDecode(await r.transform(utf8.decoder).join()) as List;
  }

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    MediaKit.ensureInitialized();
    await Api.I.init();
    await L.init(Api.I.prefs);
    await Downloads.I.init();
    Api.I
      ..url = srv
      ..token = tok
      ..uid = uid;
    AirPlay.local = true;
  });

  testWidgets('art arda 10 geçiş takılmaz', (t) async {
    AirPlay.I.route.value = null;
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(CupertinoApp(navigatorKey: nav, builder: (_, w) => PadScale(child: w!), home: const ColoredBox(color: Color(0xFF202020))));
    nav.currentState!.push(CupertinoPageRoute(builder: (_) => PlayerScreen(item: {'Id': ids['Dts'], 'Name': 'Dts', 'Type': 'Movie'})));
    await until(t, () => find.byType(PlayerScreen).evaluate().isNotEmpty);
    final st = t.state(find.byType(PlayerScreen)) as dynamic;
    expect(await until(t, () => st.pos > const Duration(seconds: 1)), isTrue);
    final took = <int>[];
    for (var n = 0; n < 10; n++) {
      await st.player.seek(Duration(seconds: 15 + n * 11));
      await until(t, () => st.pos > Duration(seconds: 15 + n * 11));
      final at = st.pos as Duration;
      final w = Stopwatch()..start();
      AirPlay.I.route.value = 'Salon';
      expect(await until(t, () => st.cast == true && st.ready == true && st.pos > at, seconds: 90), isTrue, reason: '$n. geçiş açılmadı');
      took.add(w.elapsedMilliseconds);
      expect((st.pos - at as Duration).inMilliseconds.abs(), lessThan(4000), reason: '$n: $at → ${st.pos}');
      AirPlay.I.route.value = null;
      expect(await until(t, () => st.cast == false && st.ready == true && st.pos > at), isTrue, reason: '$n. dönüş');
    }
    say('BİLGİ geçiş süreleri (ms): $took');
    nav.currentState!.pop();
    await rest(t, 2000);
  }, timeout: const Timeout(Duration(minutes: 12)));

  for (final film in ['Dts', 'Hevc', 'Hdr']) {
    testWidgets('$film: telefondan televizyona ve geri', (t) async {
      AirPlay.I.route.value = null;
      final nav = GlobalKey<NavigatorState>();
      await t.pumpWidget(CupertinoApp(navigatorKey: nav, builder: (_, w) => PadScale(child: w!), home: const ColoredBox(color: Color(0xFF202020))));
      nav.currentState!.push(CupertinoPageRoute(builder: (_) => PlayerScreen(item: {'Id': ids[film], 'Name': film, 'Type': 'Movie'})));
      await until(t, () => find.byType(PlayerScreen).evaluate().isNotEmpty);
      final st = t.state(find.byType(PlayerScreen)) as dynamic;
      Duration pos() => st.pos as Duration;
      final errs = <String>[];
      final es = AirPlay.I.errors.listen(errs.add);
      expect(await until(t, () => pos() > const Duration(seconds: 2)), isTrue, reason: 'mpv başlamadı: ${st.err}');
      await st.player.seek(const Duration(seconds: 30));
      expect(await until(t, () => pos() > const Duration(seconds: 31)), isTrue);
      say('EKRAN $film-telefon');
      await rest(t, 2000);

      // televizyon seçildi
      var at = pos();
      final w = Stopwatch()..start();
      AirPlay.I.route.value = 'Salon';
      expect(await until(t, () => st.cast == true && st.ready == true && pos() > at, seconds: 90), isTrue, reason: 'geçmedi: ${st.cast} ${st.ready} $errs');
      say('BİLGİ $film: televizyona geçiş ${w.elapsedMilliseconds} ms, $at → ${pos()}, süre ${st.dur}');
      expect((pos() - at).inMilliseconds.abs(), lessThan(4000), reason: 'yerinden sürmedi');
      await rest(t, 2500);
      var i = await AirPlay.I.info();
      say('BİLGİ $film: akış $i');
      expect('${i['codecs']}', anyOf(contains('hvc1'), contains('avc1')));
      expect((i['subs'] as List), isNotEmpty);
      expect('${i['sub']}', isNotEmpty, reason: 'altyazı seçilmedi');
      say('EKRAN $film-televizyon');
      await rest(t, 2000);
      final s = (await sessions()).where((x) => x['NowPlayingItem'] != null && x['PlayState']?['PositionTicks'] != null).toList();
      say('BİLGİ $film: sunucuda ${[for (final x in s) '${x['PlayState']['PositionTicks'] ~/ 10000000}. sn ${jsonEncode(x['TranscodingInfo'])}']}');
      expect(s, isNotEmpty, reason: 'sunucu izlendiğini bilmiyor');

      // durdur, sar, sürdür
      st.togglePlayForTest();
      expect(await until(t, () => st.playing == false, seconds: 5), isTrue, reason: 'durmadı');
      st.togglePlayForTest();
      expect(await until(t, () => st.playing == true, seconds: 5), isTrue);
      w.reset();
      await AirPlay.I.seek(const Duration(seconds: 70));
      expect(await until(t, () => pos() > const Duration(seconds: 71)), isTrue, reason: 'sarınca sürmedi ${pos()} $errs');
      say('BİLGİ $film: sarma ${w.elapsedMilliseconds} ms → ${pos()}');

      // altyazıyı kapat, öbür sese geç: aynı yerden
      at = pos();
      st.subIdx = null;
      st.audioIdx = 2;
      await st.reopenForTest();
      expect(await until(t, () => st.cast == true && st.ready == true && pos() > at, seconds: 90), isTrue, reason: 'ses değişince sürmedi $errs');
      expect((pos() - at).inMilliseconds.abs(), lessThan(4000));
      i = await AirPlay.I.info();
      say('BİLGİ $film: altyazısız, ikinci ses $i');
      expect('${i['sub']}', isEmpty);

      // televizyon bırakıldı
      at = pos();
      w.reset();
      AirPlay.I.route.value = null;
      expect(await until(t, () => st.cast == false && st.ready == true && pos() > at), isTrue, reason: 'telefona dönmedi: ${st.err}');
      say('BİLGİ $film: telefona dönüş ${w.elapsedMilliseconds} ms, $at → ${pos()}');
      expect((pos() - at).inMilliseconds.abs(), lessThan(4000));
      await rest(t, 1500);
      say('EKRAN $film-dönüş');
      await rest(t, 2000);

      // görüntü almayan aygıt (HomePod) ya da açılamayan akış: telefonda sürer
      at = pos();
      final keep = Api.I.token;
      AirPlay.I.route.value = 'Salon';
      await until(t, () => st.cast == true && st.ready == true, seconds: 90);
      await AirPlay.I.start('$srv/yok.m3u8', Duration.zero);
      expect(await until(t, () => st.cast == false && st.ready == true && pos() > at), isTrue, reason: 'hatadan sonra dönmedi');
      say('BİLGİ $film: hata "${errs.isEmpty ? '' : errs.last.replaceAll(keep, '…')}", sonra telefonda ${pos()}');
      await es.cancel();
      nav.currentState!.pop();
      await rest(t, 2500);
      expect((await sessions()).where((x) => x['NowPlayingItem'] != null), isEmpty, reason: 'sunucuda açık kaldı');
    }, timeout: const Timeout(Duration(minutes: 6)));
  }
}
