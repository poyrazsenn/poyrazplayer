// Destekçi paketi: satın alınca açılır, Apple iade edince kapanır, emin olunamayan durumda açık kalır; beta sürümde
// "Paketi sıfırla". App Store derlemesi gibi çalıştır: flutter test --dart-define=STORE=true test/paket_test.dart
// Çıktı: build/preview/paket-*.png
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:in_app_purchase_platform_interface/in_app_purchase_platform_interface.dart';
import 'package:jellyplus/api.dart';
import 'package:jellyplus/l10n.dart';
import 'package:jellyplus/splash.dart';
import 'package:jellyplus/supporter.dart';
import 'package:jellyplus/util.dart';
import 'package:jellyplus/version.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// StoreKit 2'nin verdiği kayıt; iade edilmişse revocationDate'i vardır
String record(String id, {bool refunded = false}) => jsonEncode({
      'transactionId': id,
      'productId': Supporter.productId,
      'type': 'Non-Consumable',
      'purchaseDate': 1798200000000,
      'environment': 'Sandbox',
      if (refunded) 'revocationDate': 1798203600000,
      if (refunded) 'revocationReason': 0,
    });

PurchaseDetails event(String json, {PurchaseStatus status = PurchaseStatus.purchased}) => PurchaseDetails(
      productID: Supporter.productId,
      purchaseID: '1',
      verificationData: PurchaseVerificationData(localVerificationData: json, serverVerificationData: '', source: 'app_store'),
      transactionDate: '1798200000000',
      status: status,
    )..pendingCompletePurchase = status == PurchaseStatus.purchased;

class FakeStore extends InAppPurchasePlatform {
  final events = StreamController<List<PurchaseDetails>>.broadcast();
  String next = '';
  int finished = 0;
  @override
  Stream<List<PurchaseDetails>> get purchaseStream => events.stream;
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<ProductDetailsResponse> queryProductDetails(Set<String> identifiers) async => ProductDetailsResponse(productDetails: [
        ProductDetails(id: Supporter.productId, title: 'Paket', description: '', price: '99,99 ₺', rawPrice: 99.99, currencyCode: 'TRY')
      ], notFoundIDs: []);
  @override
  Future<bool> buyNonConsumable({required PurchaseParam purchaseParam}) async {
    events.add([event(next)]);
    return true;
  }

  @override
  Future<void> completePurchase(PurchaseDetails purchase) async => finished++;
}

final s = Supporter.I;
final store = FakeStore();
final icons = <String?>[]; // iOS'a gönderilen simge istekleri
String? icon;

Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));

/// Paketi alıp her şeyi süslemiş biri
Future<void> decorated() async {
  await Api.I.prefs.clear();
  s.unlocked.value = false;
  store.events.add([event(record('1'))]);
  await tick();
  expect(s.unlocked.value, isTrue);
  await s.setTheme('mint');
  await s.setHome('vitrin');
  await Splash.select(kSplashes.firstWhere((x) => x.key == 'altin'));
  expect(await s.setIcon('AppIcon-Gece'), isTrue);
  icons.clear();
}

void expectLocked() {
  expect(s.unlocked.value, isFalse);
  expect(Api.I.prefs.getBool('sup'), isNull);
  expect(accentColor.value, kAccentDefault);
  expect(s.home.value, 'cam');
  expect(Splash.selected.key, 'parlama');
  expect(s.icon.value, isNull);
  expect(icons, [null], reason: 'simge varsayılana dönmeli');
}

void expectOpen() {
  expect(s.unlocked.value, isTrue);
  expect(Api.I.prefs.getBool('sup'), isTrue);
  expect(s.theme, 'mint');
  expect(s.home.value, 'vitrin');
  expect(Splash.selected.key, 'altin');
  expect(icons, isEmpty);
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    expect(kStore, isTrue, reason: '--dart-define=STORE=true ile çalıştır');
    binding.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('poyraz_push'), (c) async {
      switch (c.method) {
        case 'icon':
          return icon;
        case 'setIcon':
          icon = c.arguments as String?;
          icons.add(icon);
          return true;
      }
      return null;
    });
    final font = File('build/preview_font.ttf');
    if (font.existsSync()) await (FontLoader('Onizleme')..addFont(Future.value(ByteData.sublistView(font.readAsBytesSync())))).load();
    await (FontLoader('packages/cupertino_icons/CupertinoIcons')
          ..addFont(rootBundle.load('packages/cupertino_icons/assets/CupertinoIcons.ttf')))
        .load();
    Directory('build/preview').createSync(recursive: true);
    // gerçek mağaza eklentisi yüklenmesin, yerine sahtesi geçsin
    debugDefaultTargetPlatformOverride = TargetPlatform.fuchsia;
    InAppPurchase.instance;
    debugDefaultTargetPlatformOverride = null;
    InAppPurchasePlatform.instance = store;
    SharedPreferences.setMockInitialValues({'lang': 'tr'});
    await Api.I.init();
    await L.init(Api.I.prefs);
    s.history = () async => [];
    await s.init();
  });

  setUp(() {
    L.lang = 'tr';
    s.history = () async => [];
    store.finished = 0;
  });

  test('satın alınca açılır', () async {
    await Api.I.prefs.clear();
    s.unlocked.value = false;
    store.next = record('1');
    await s.buy();
    await tick();
    expect(s.unlocked.value, isTrue);
    expect(Api.I.prefs.getBool('sup'), isTrue);
    expect(s.busy.value, isFalse);
    expect(store.finished, 1);
  });

  test('açılışta iade edilmiş alım görünürse kapanır', () async {
    await decorated();
    s.history = () async => [record('1', refunded: true)];
    await s.checkRefund();
    expectLocked();
  });

  test('uygulama açıkken gelen iade haberi paketi kapatır, yeniden açmaz', () async {
    await decorated();
    s.history = () async => [record('1', refunded: true)];
    store.events.add([event(record('1', refunded: true))]);
    await tick();
    expectLocked();
    expect(store.finished, 2, reason: 'kayıt bitirilmeli, yoksa her açılışta yeniden gelir');
    // aynı haber bir daha gelirse
    store.events.add([event(record('1', refunded: true))]);
    await tick();
    expect(s.unlocked.value, isFalse);
  });

  test('emin olunamayan durumda açık kalır', () async {
    for (final h in <Future<List<String?>> Function()>[
      () async => [], // kayıt yok (başka Apple hesabı, TestFlight'tan App Store'a geçiş)
      () async => throw MissingPluginException(), // iOS 14 ve altı
      () async => throw PlatformException(code: 'x'),
      () async => [null, '', 'bozuk', '[]'],
      () async => [record('1')],
      () async => [record('1', refunded: true), record('2')], // iadeden sonra yeniden almış
      () async => [record('2'), record('1', refunded: true)],
    ]) {
      await decorated();
      s.history = h;
      await s.checkRefund();
      expectOpen();
    }
  });

  test('iadeden sonra yeniden alan, eski kayıt yüzünden bir daha kilitlenmez', () async {
    await decorated();
    s.history = () async => [record('1', refunded: true)];
    await s.checkRefund();
    expectLocked();
    store.next = record('2');
    await s.buy();
    await tick();
    expect(s.unlocked.value, isTrue);
    // yeni alım geçmişe hemen yansımasa bile
    await s.checkRefund();
    expect(s.unlocked.value, isTrue);
    // ama ikinci alım da iade edilirse kapanır
    s.history = () async => [record('1', refunded: true), record('2', refunded: true)];
    await s.checkRefund();
    expect(s.unlocked.value, isFalse);
  });

  group('yılbaşı simgesi', () {
    const kar = 'AppIcon-Kar';
    final yilbasi = DateTime(2027, 12, 31, 21), sonra = DateTime(2028, 1, 4, 9);
    setUp(() async {
      await Api.I.prefs.clear();
      s.unlocked.value = false;
      s.clock = () => yilbasi;
      await s.setIcon(null);
      icons.clear();
    });
    tearDown(() => s.clock = () => Api.serverNow);

    test('telefonun tarihine değil sunucunun saatine bakar', () async {
      s.clock = () => Api.serverNow;
      expect(s.season, isFalse, reason: 'sunucudan yanıt gelmeden başlamaz');
      await s.setIcon(kar);
      await s.endSeason();
      expect(s.icon.value, kar, reason: 'saat bilinmeden geri de dönmez');
      Api.stampServer('Fri, 31 Dec 2027 12:00:00 GMT');
      expect(s.season, isTrue);
      Api.stampServer('bozuk');
      expect(s.season, isTrue);
      Api.stampServer('Thu, 01 Jul 2027 12:00:00 GMT');
      expect(s.season, isFalse);
      await s.endSeason();
      expect(s.icon.value, isNull);
    });

    test('paketi olmayan da kullanır, süre bitince varsayılana döner', () async {
      expect(await s.setIcon('AppIcon-Gece'), isFalse);
      expect(await s.setIcon(kar), isTrue);
      await s.endSeason();
      expect(s.icon.value, kar, reason: 'süre bitmeden dönmemeli');
      s.clock = () => sonra;
      await s.endSeason();
      expect(s.icon.value, isNull);
      expect(icons, [kar, null]);
      await s.endSeason();
      expect(icons.length, 2, reason: 'bir kez dönmeli');
    });

    test('destekçinin kendi simgesi geri gelir', () async {
      s.unlocked.value = true;
      await s.setIcon('AppIcon-Gece');
      await s.setIcon(kar);
      await s.setIcon(kar);
      s.clock = () => sonra;
      await s.endSeason();
      expect(s.icon.value, 'AppIcon-Gece');
    });

    test('kar simgesindeyken paket iade edilirse kar kalır, sonra varsayılana döner', () async {
      s.unlocked.value = true;
      await s.setIcon('AppIcon-Gece');
      await s.setIcon(kar);
      await s.lock();
      expect(s.icon.value, kar);
      s.clock = () => sonra;
      await s.endSeason();
      expect(s.icon.value, isNull);
    });

    Future<void> ios(Future<void> Function() f) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        await f();
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    }

    test('o günlerde kendiliğinden gelir, varsayılana dönene o yıl yeniden gelmez', () => ios(() async {
          s.clock = () => DateTime(2027, 12, 30, 23, 59);
          await s.startSeason();
          expect(s.icon.value, isNull);
          s.clock = () => yilbasi;
          await s.startSeason();
          expect(s.icon.value, kar);
          await s.setIcon(null);
          s.clock = () => DateTime(2028, 1, 2);
          await s.startSeason();
          expect(s.icon.value, isNull, reason: 'aynı yılbaşı');
          s.clock = () => DateTime(2028, 12, 31);
          await s.startSeason();
          expect(s.icon.value, kar);
        }));

    test('paketten simge seçmiş olana dokunmaz', () => ios(() async {
          s.unlocked.value = true;
          await s.setIcon('AppIcon-Gece');
          await s.startSeason();
          expect(s.icon.value, 'AppIcon-Gece');
          expect(await s.setSnow(true), isTrue);
          expect(s.icon.value, kar);
          expect(await s.setSnow(false), isTrue);
          expect(s.icon.value, 'AppIcon-Gece');
        }));

    test('anahtarı kapatan sonraki yıl da görmez', () => ios(() async {
          await s.startSeason();
          await s.setSnow(false);
          expect(s.icon.value, isNull);
          s.clock = () => DateTime(2028, 12, 31);
          await s.startSeason();
          expect(s.icon.value, isNull);
        }));

    test('Android\'de denenmez', () async {
      await s.startSeason();
      expect(icons, isEmpty);
    });

    testWidgets('Ayarlar\'daki anahtar; o günler dışında görünmez', (t) async {
      t.view.devicePixelRatio = 2;
      t.view.physicalSize = const Size(780, 1688);
      addTearDown(t.view.reset);
      final key = GlobalKey();
      Widget app() => RepaintBoundary(
        key: key,
        child: CupertinoApp(
          debugShowCheckedModeBanner: false,
          theme: const CupertinoThemeData(
            brightness: Brightness.dark,
            primaryColor: kAccentDefault,
            scaffoldBackgroundColor: kBg,
            textTheme: CupertinoTextThemeData(
                textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7))),
          ),
          home: const SupporterScreen(beta: false),
        ),
      );
      s.clock = () => DateTime(2027, 12, 30, 23, 59);
      await t.pumpWidget(app());
      await t.pump();
      expect(find.text('Yılbaşı simgesi'), findsNothing, reason: '31 Aralık\'a kadar gizli');
      s.clock = () => yilbasi;
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(app());
      await t.pump();
      Future<void> shot(String name) async {
        await t.runAsync(() async {
          for (final e in find.byType(Image).evaluate()) {
            await precacheImage((e.widget as Image).image, e);
          }
        });
        await t.pump(const Duration(milliseconds: 500));
        await t.runAsync(() async {
          final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
          File('build/preview/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
        });
      }

      expect(find.text('Yılbaşı simgesi'), findsOneWidget);
      await t.tap(find.byType(CupertinoSwitch).first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(s.icon.value, kar);
      await shot('kar-ayarlar');
      s.clock = () => sonra;
      await t.pumpWidget(const SizedBox());
      await t.pumpWidget(app());
      await t.pump();
      expect(find.text('Yılbaşı simgesi'), findsNothing);
    });
  });

  testWidgets('beta sürümde "Paketi sıfırla" görünür ve kilitler; App Store sürümünde yoktur', (t) async {
    expect(kBeta, kVersion.contains('beta'));
    await t.runAsync(decorated);
    t.view.devicePixelRatio = 2;
    t.view.physicalSize = const Size(780, 2500);
    addTearDown(t.view.reset);
    final key = GlobalKey();
    Widget app(bool beta) => RepaintBoundary(
          key: key,
          child: CupertinoApp(
            key: ValueKey(beta),
            debugShowCheckedModeBanner: false,
            theme: const CupertinoThemeData(
              brightness: Brightness.dark,
              primaryColor: kAccentDefault,
              scaffoldBackgroundColor: kBg,
              textTheme: CupertinoTextThemeData(
                  textStyle: TextStyle(fontFamily: 'Onizleme', fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7))),
            ),
            home: SupporterScreen(beta: beta),
          ),
        );
    Future<void> shot(String name) async {
      await t.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await t.pump(const Duration(milliseconds: 300));
      await t.runAsync(() async {
        final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 2);
        File('build/preview/$name.png').writeAsBytesSync((await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List());
      });
    }

    await t.pumpWidget(app(false));
    await t.pump();
    expect(find.text('Paketi sıfırla'), findsNothing);
    expect(find.text('Satın alınanları geri yükle'), findsNothing);

    await t.pumpWidget(app(true));
    await t.pump();
    expect(find.text('Paketi sıfırla'), findsOneWidget);
    await shot('paket-acik');
    await t.tap(find.text('Paketi sıfırla'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expectLocked();
    expect(find.text('Paketi sıfırla'), findsNothing);
    expect(find.text('Destekçi paketi · 99,99 ₺'), findsOneWidget);
    expect(find.text('Satın alınanları geri yükle'), findsOneWidget);
    await shot('paket-sifirlandi');
    await t.pump(const Duration(seconds: 5)); // bildirim çekilsin
    await t.pump(const Duration(seconds: 1));

    // sıfırladıktan sonra yeniden almak paketi geri açar
    store.next = record('1');
    await t.tap(find.text('Destekçi paketi · 99,99 ₺'));
    await t.pump();
    await t.runAsync(tick); // mağazanın yanıtı gerçek zamanda gelir
    await t.pump(const Duration(milliseconds: 100));
    expect(s.unlocked.value, isTrue);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}
