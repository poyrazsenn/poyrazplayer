// Gerçek oynatıcı iPhone benzetiminde: PlayerScreen gerçek dosyalarla açılır, ilerler, sarar, altyazı gösterir, kapanır.
// flutter test integration_test/oynatici_test.dart -d <aygıt> --dart-define=SRV=http://127.0.0.1:8099 [--dart-define=HDR=true]
// Ekran görüntülerini dışarıdaki betik alır ("EKRAN <ad>" satırlarına bakar).
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/downloads.dart';
import 'package:jellyplus/hdr.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/player.dart';
import 'package:jellyplus/util.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

const srv = String.fromEnvironment('SRV');
const hdrOn = bool.fromEnvironment('HDR');
const repeat = int.fromEnvironment('TEKRAR'); // yalnızca art arda aç kapa, bu kadar kez

Map<String, dynamic> item(String file, String range, String type, String codec) => {
      'Id': file,
      'Name': file,
      'Type': 'Movie',
      '_url': '$srv/$file',
      'MediaSources': [
        {
          'Id': file,
          'Container': 'mkv',
          'DefaultAudioStreamIndex': 1,
          'MediaStreams': [
            {'Type': 'Video', 'Index': 0, 'Codec': codec, 'VideoRange': range, 'VideoRangeType': type},
            {'Type': 'Audio', 'Index': 1, 'Codec': 'aac', 'Channels': 6, 'Language': 'eng'},
            {'Type': 'Audio', 'Index': 2, 'Codec': 'aac', 'Channels': 2, 'Language': 'tur'},
            {'Type': 'Subtitle', 'Index': 3, 'Codec': 'subrip', 'Language': 'tur', 'IsTextSubtitleStream': true, 'IsDefault': true},
          ],
        }
      ],
    };

void main() {
  // kareler testin adımlarını beklemeden, telefondaki gibi aksın
  IntegrationTestWidgetsFlutterBinding.ensureInitialized().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  var opened = 0, onSurface = 0;

  Future<bool> until(WidgetTester t, bool Function() ok, {int seconds = 30}) async {
    final end = DateTime.now().add(Duration(seconds: seconds));
    while (DateTime.now().isBefore(end)) {
      if (ok()) return true;
      await t.pump(const Duration(milliseconds: 150));
    }
    return ok();
  }

  Future<void> rest(WidgetTester t, int ms) => until(t, () => false, seconds: 0).then((_) async {
        final end = DateTime.now().add(Duration(milliseconds: ms));
        while (DateTime.now().isBefore(end)) {
          await t.pump(const Duration(milliseconds: 100));
        }
      });

  Future<void> play(WidgetTester t, String file, String range, String type, String codec, {int w = 0, int h = 0, bool background = false, bool short = false}) async {
    final nav = GlobalKey<NavigatorState>();
    await t.pumpWidget(CupertinoApp(navigatorKey: nav, builder: (_, w) => PadScale(child: w!), home: const ColoredBox(color: Color(0xFF202020))));
    nav.currentState!.push(CupertinoPageRoute(builder: (_) => PlayerScreen(item: item(file, range, type, codec))));
    for (var i = 0; i < 40 && find.byType(PlayerScreen).evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 16));
    }
    final st = t.state(find.byType(PlayerScreen)) as dynamic;
    // mpv'nin kendi günlüğü en baştan: sorun çıkarsa sebebi buradan okunur
    final log = File('${Directory.systemTemp.path}/mpv-${DateTime.now().millisecondsSinceEpoch}.log');
    (st.player.platform as dynamic).setProperty('log-file', log.path);
    await t.pump(const Duration(milliseconds: 500));
    Future<String> prop(String k) async {
      try {
        return '${await (st.player.platform as dynamic).getProperty(k)}';
      } catch (e) {
        return '?';
      }
    }

    var logAt = 0;
    void dump(String why) {
      if (!log.existsSync()) return;
      final all = log.readAsLinesSync();
      final part = all.skip(logAt).where((l) => !RegExp(r'shader|Set property|\[mkv\]|hwupload|\[demux\]|playlist|swscaler|SwScaler|glsl|spirv|\[vf\]|\[af\]|\[ad\]|\[t\]\[').hasMatch(l)).toList();
      logAt = all.length;
      // ignore: avoid_print
      print('GÜNLÜK $why: ${part.length} satır');
      for (final l in part.length > 170 ? [...part.take(110), '…', ...part.skip(part.length - 60)] : part) {
        // ignore: avoid_print
        print('  mpv| ${l.length > 230 ? l.substring(0, 230) : l}');
      }
    }

    final ok = await until(t, () => (st.pos as Duration) > const Duration(seconds: 2) || (st.err as String).isNotEmpty, seconds: 60);
    if (await prop('vo-configured') != 'yes') dump('$file: 2. saniyede görüntü yok');
    // ignore: avoid_print
    if ((st.hdrHeals as int) > 0) print('BİLGİ $file: görüntü ${st.hdrHeals} kez yeniden açıldı, günlük ${log.path.split('/').last}');
    // ignore: avoid_print
    print('BİLGİ $file: hata="${st.err}" konum=${st.pos} yüzey=${st.hctl != null ? 'HDR' : st.vctl != null ? 'doku' : 'yok'} '
        'vo=${await prop('current-vo')} çözücü=${await prop('hwdec-current')} gama=${await prop('video-params/gamma')} '
        'çıkış=${await prop('video-out-params/gamma')} ${await prop('video-params/w')}x${await prop('video-params/h')} '
        'ses=${await prop('audio-params/channel-count')} kare=${await prop('estimated-frame-number')} düşen=${await prop('frame-drop-count')} '
        '${await prop('mpv-version')} ffmpeg ${await prop('ffmpeg-version')}');
    expect(st.err, '');
    expect(ok, isTrue, reason: 'oynamadı');
    if (short) {
      opened++;
      if (st.hctl != null) onSurface++;
      expect(await prop('vo-configured'), 'yes', reason: 'görüntü yok');
    } else {
      expect(st.hctl != null, hdrOn && range == 'HDR');
    }
    if (w > 0) {
      expect(st.player.state.width, w);
      expect(st.player.state.height, h);
    }
    // altyazı
    expect(await until(t, () => st.shownCue != null, seconds: 15), isTrue, reason: 'altyazı gelmedi');
    expect('${st.shownCue}', contains('Altyazı'));
    // ignore: avoid_print
    print('EKRAN $file');
    await rest(t, 2500);
    if (short) {
      nav.currentState!.pop();
      return rest(t, 3000);
    }
    // dokununca kontroller gelir (HDR yüzeyi dokunuşu yutmamalı)
    if (st.ui as bool) {
      await t.tapAt(const Offset(300, 120));
      await rest(t, 700);
    }
    expect(st.ui, isFalse);
    await t.tapAt(const Offset(300, 120));
    await rest(t, 700);
    expect(st.ui, isTrue, reason: 'dokununca kontroller gelmedi');
    // ignore: avoid_print
    print('EKRAN $file-kontroller');
    await rest(t, 1800);
    // bir işten sonra görüntünün yeniden ilerlemesi kaç ms sürüyor
    Future<int> moving(String what, {int seconds = 20}) async {
      final w = Stopwatch()..start();
      final from = st.pos as Duration;
      final ok = await until(t, () => ((st.pos as Duration) - from).abs() > const Duration(milliseconds: 250), seconds: seconds);
      // ignore: avoid_print
      print('SÜRE $file${background ? ' (arkadan dönünce)' : ''} $what: ${w.elapsedMilliseconds} ms${ok ? '' : ' İLERLEMEDİ'} '
          'konum=${st.pos} oynuyor=${st.playing} önbellek=${await prop('demuxer-cache-duration')} bekliyor=${await prop('paused-for-cache')} ses=${await prop('current-ao')} düşen=${await prop('frame-drop-count')} avsync=${await prop('avsync')}');
      expect(ok, isTrue, reason: '$what sonrası ilerlemedi');
      return w.elapsedMilliseconds;
    }

    // arkaya alıp dönme: dışarıdaki betik Safari'yi açar, sonra uygulamayı öne getirir
    if (background) {
      // ignore: avoid_print
      print('ARKAYA $file');
      final seen = <AppLifecycleState>{};
      final life = AppLifecycleListener(onStateChange: seen.add);
      await until(t, () => seen.contains(AppLifecycleState.resumed), seconds: 40);
      life.dispose();
      await rest(t, 1500);
      // ignore: avoid_print
      print('BİLGİ $file: arkaya alındı $seen, dönünce oynuyor=${st.playing} vo=${await prop('current-vo')}');
      expect(seen, contains(AppLifecycleState.paused));
      await st.player.play();
      await moving('oynat');
      await rest(t, 1200);
      expect(await prop('current-vo'), st.hctl != null ? 'gpu-next' : 'libmpv');
      // ignore: avoid_print
      print('EKRAN $file-dönüş');
      await rest(t, 2200);
      // ignore: avoid_print
      print('EKRAN $file-dönüş-sonra');
      await rest(t, 1800);
      expect(await prop('avsync'), isNotEmpty, reason: 'arkadan dönünce görüntü yok, yalnızca ses sürüyor');
      // ileri ve geri sarma
      for (final s in [20, 3]) {
        await st.player.seek(Duration(seconds: s));
        expect(await until(t, () => ((st.pos as Duration) - Duration(seconds: s)).inMilliseconds.abs() < 900, seconds: 15), isTrue, reason: '$s. saniyeye sarmadı: ${st.pos}');
        await moving('$s. saniyeye sar');
      }
    }
    // sarma
    await st.player.seek(const Duration(seconds: 12));
    expect(await until(t, () => (st.pos as Duration) > const Duration(seconds: 13), seconds: 20), isTrue, reason: 'sarınca sürmedi: ${st.pos}');
    // oynatıcının kullandığı mpv ayarları yeni sürümde de geçerli
    for (final (k, v) in [('brightness', '10'), ('contrast', '5'), ('sub-delay', '0.500'), ('audio-channels', 'stereo')]) {
      await (st.player.platform as dynamic).setProperty(k, v);
      await moving(k);
    }
    // gece modu: menüdeki anahtardan açılır, ses kesilmez
    if (!(st.ui as bool)) {
      await t.tapAt(const Offset(300, 120));
      await rest(t, 600);
    }
    st.tracksOpen = true;
    st.setState(() {});
    await rest(t, 600);
    for (var i = 0; i < 4 && !(st.night as bool); i++) {
      st.tracksOpen = true;
      st.setState(() {});
      await rest(t, 500);
      await t.tap(find.byType(CupertinoSwitch).first);
      await rest(t, 400);
    }
    expect(st.night, isTrue);
    await moving('gece modu');
    // ignore: avoid_print
    print('EKRAN $file-gece');
    await rest(t, 2000);
    expect(await prop('ad-lavc-ac3drc'), startsWith('1'));
    expect(await prop('af'), contains('equalizer'));
    expect(await prop('audio-out-params/channel-count'), '2');
    expect(await prop('current-ao'), isNotEmpty, reason: 'gece modunda ses kesildi');
    expect(await prop('avsync'), isNotEmpty, reason: 'gece modunda ses kesildi');
    if (log.existsSync() && log.readAsStringSync().contains(RegExp('No such filter|filter initialized failed|Error creating filters'))) {
      dump('$file: gece modu süzgeci açılmadı');
      fail('gece modu süzgeci açılmadı');
    }
    st.tracksOpen = false;
    st.viewOpen = true;
    st.setState(() {});
    await rest(t, 500);
    // ignore: avoid_print
    print('EKRAN $file-görüntü paneli');
    await rest(t, 1800);
    st.viewOpen = false;
    st.setState(() {});
    await st.player.setRate(1.5);
    await moving('hız');
    final p0 = st.pos as Duration, w0 = Stopwatch()..start();
    await rest(t, 2500);
    final p1 = st.pos as Duration;
    final x = (p1 - p0).inMilliseconds / w0.elapsedMilliseconds;
    // ignore: avoid_print
    print('SÜRE $file${background ? ' (arkadan dönünce)' : ''}: ölçülen hız $x, düşen=${await prop('frame-drop-count')} mistimed=${await prop('mistimed-frame-count')} avsync=${await prop('avsync')}');
    expect(x, greaterThan(1.1), reason: '1,5 hız');
    expect(await prop('brightness'), startsWith('10'));
    // ignore: avoid_print
    print('BİLGİ $file: ses çıkışı ${await prop('audio-out-params/channel-count')} kanal, hız ${await prop('speed')}, altyazı gecikmesi ${await prop('sub-delay')}, süzgeç ${await prop('af')}');
    // duraklat / sürdür
    await st.player.pause();
    await rest(t, 600);
    final q0 = st.pos as Duration;
    await rest(t, 800);
    expect(((st.pos as Duration) - q0).inMilliseconds.abs(), lessThan(150), reason: 'duraklamadı');
    await st.player.play();
    expect(await until(t, () => (st.pos as Duration) > q0 + const Duration(milliseconds: 400), seconds: 10), isTrue, reason: 'sürmedi');
    // görüntü giderse (mpv yüzeye çizemezse vid=no olur) oynatıcı kendisi toparlar: önce yeniden açar, sonra bildiğimiz görüntüye geçer
    if (background && st.hctl != null) {
      for (final after in ['HDR yüzeyi', 'doku']) {
        final at = st.pos as Duration;
        // ikincisinde yüzey hiç açılamasın: çizeceği katman yok
        if (after == 'doku') await (st.player.platform as dynamic).setProperty('wid', '0');
        await (st.player.platform as dynamic).setProperty('vid', 'no');
        final w = Stopwatch()..start();
        var back = false;
        while (!back && w.elapsedMilliseconds < 20000) {
          await rest(t, 200);
          back = await prop('vo-configured') == 'yes' && (after == 'doku') == (st.hctl == null);
        }
        // ignore: avoid_print
        print('BİLGİ $file görüntü kesildi: ${w.elapsedMilliseconds} ms sonra ${st.hctl != null ? 'HDR yüzeyi' : 'doku'} vo=${await prop('current-vo')} konum=$at → ${st.pos}');
        if (!back) dump('$file: toparlanmadı ($after)');
        expect(back, isTrue, reason: 'görüntü geri gelmedi ($after)');
        await moving('toparlandıktan sonra ($after)');
        await rest(t, 1500);
        // ignore: avoid_print
        print('EKRAN $file-toparlandı-$after');
        await rest(t, 1800);
      }
      expect(Hdr.broken, isTrue);
      Hdr.broken = false;
    }
    // sonraki bölüm: aynı oynatıcıda başka dosya, sonra yine ilki. Uygulamadaki sırayla (_open), en sonda bir de çıplak open
    if (background) {
      final other = file == 'sdr.mkv' ? 'hdr10.mkv' : 'sdr.mkv';
      for (final (next, bare) in [(other, false), (file, false), (other, true)]) {
        dump('$next açılmadan önce');
        if (bare) {
          await st.player.open(Media('$srv/$next'));
        } else {
          await st.player.open(Media('$srv/$next'), play: false);
          expect(await until(t, () => (st.player.state.duration as Duration) > Duration.zero && (st.player.state.tracks.audio as List).length > 2, seconds: 20), isTrue);
          await st.player.setAudioTrack((st.player.state.tracks.audio as List<AudioTrack>).where((a) => a.id != 'auto' && a.id != 'no').first);
          await st.player.setRate(1.0);
          await st.player.play();
        }
        expect(await until(t, () => (st.pos as Duration) > Duration.zero && (st.pos as Duration) < const Duration(seconds: 3), seconds: 15), isTrue, reason: '$next açılmadı');
        await moving('$next açılınca');
        await rest(t, 1500);
        // ignore: avoid_print
        print('BİLGİ $file ardından $next${bare ? ' (çıplak)' : ''}: vo=${await prop('current-vo')} gama=${await prop('video-params/gamma')} ${await prop('video-params/w')} '
            'aid=${await prop('aid')} ses=${await prop('current-ao')} avsync=${await prop('avsync')} düşen=${await prop('frame-drop-count')}');
        final sound = (await prop('current-ao')).isNotEmpty;
        if (!sound) dump('$next: ses yok');
        expect(await prop('current-vo'), st.hctl != null ? 'gpu-next' : 'libmpv');
        if (!bare) expect(sound, isTrue, reason: 'sonraki bölümde ses yok');
        // ignore: avoid_print
        print('EKRAN $file-ardından-$next');
        await rest(t, 1800);
      }
    }
    nav.currentState!.pop();
    await rest(t, 3000);
  }

  testWidgets('oynatıcı', (t) async {
    MediaKit.ensureInitialized();
    SharedPreferences.setMockInitialValues({'lang': 'tr', 'subLang': 'tur'});
    await Api.I.init();
    await L.init(Api.I.prefs);
    await Downloads.I.init();
    await Hdr.init();
    // ignore: avoid_print
    print('BİLGİ HDR yüzeyi bu aygıtta: ${Hdr.supported}');
    if (Hdr.supported) Hdr.on = hdrOn;
    if (repeat == 0) await play(t, 'sdr.mkv', 'SDR', 'SDR', 'h264', w: 1280, h: 720);
    if (repeat == 0) {
      await play(t, 'hdr10.mkv', 'HDR', 'HDR10', 'hevc', w: 1920, h: 1080);
      await play(t, 'hdr10.mkv', 'HDR', 'HDR10', 'hevc', background: true);
      await play(t, 'hlg.mkv', 'HDR', 'HLG', 'hevc', w: 1280, h: 720);
      await play(t, 'sdr.mkv', 'SDR', 'SDR', 'h264', background: true);
    }
    // art arda aç kapa: yüzey bir kez siyah açılmıştı
    for (var i = 0; i < (repeat > 0 ? repeat : 3); i++) {
      await play(t, 'hdr10.mkv', 'HDR', 'HDR10', 'hevc', w: 1920, h: 1080, short: true);
    }
    // ignore: avoid_print
    print('BİLGİ art arda açılış: $opened kez, HDR yüzeyinde $onSurface');
    expect(onSurface, hdrOn ? opened : 0);
    expect(Api.I.prefs.getBool('hdrTry'), isNull);
    // ignore: avoid_print
    print('TAMAM');
  }, timeout: const Timeout(Duration(minutes: 16)));
}
