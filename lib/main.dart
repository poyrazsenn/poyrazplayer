import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'api.dart';
import 'downloads.dart';
import 'downloads_screen.dart';
import 'explore.dart';
import 'hdr.dart';
import 'home.dart';
import 'library.dart';
import 'licenses.dart';
import 'nav.dart';
import 'player.dart' show subtitleText;
import 'profiles.dart';
import 'scan.dart';
import 'search.dart';
import 'settings.dart';
import 'notifications.dart';
import 'devices.dart';
import 'push.dart';
import 'splash.dart';
import 'supporter.dart';
import 'seerr.dart';
import 'theme_music.dart';
import 'tv.dart';
import 'update.dart';
import 'util.dart';
import 'version.dart';
import 'widgets.dart';
import 'home_widget.dart';
import 'l10n.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  registerLicenses();
  await Api.I.init();
  await L.init(Api.I.prefs);
  await Supporter.I.init();
  await Hdr.init();
  try {
    await Downloads.I.init();
  } catch (_) {}
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  final v = WidgetsBinding.instance.platformDispatcher.views.first;
  isTablet = v.physicalSize.shortestSide / v.devicePixelRatio > 600;
  await allowAppOrientations();
  runApp(const JellyPlus());
}

bool isTablet = false;

/// Uygulama telefonda dikey; oynatıcı kendi içinde yatay yapar.
Future<void> allowAppOrientations() => SystemChrome.setPreferredOrientations(kTv
    ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
    : isTablet
        ? DeviceOrientation.values
        : [DeviceOrientation.portraitUp]);

class JellyPlus extends StatelessWidget {
  const JellyPlus({super.key});

  static final _observers = <NavigatorObserver>[if (kTv) TvPopups()];

  @override
  Widget build(BuildContext context) {
    final a = Api.I;
    final Widget start;
    if (a.accounts.length > 1 || (a.accounts.isNotEmpty && !a.loggedIn)) {
      start = const ProfilesScreen();
    } else if (a.loggedIn) {
      start = const Shell();
    } else {
      start = const LoginScreen();
    }
    return CupertinoApp(
      navigatorKey: navKey,
      navigatorObservers: _observers,
      title: 'Poyraz Player',
      debugShowCheckedModeBanner: false,
      theme: CupertinoThemeData(
        brightness: Brightness.dark,
        primaryColor: kAccent,
        scaffoldBackgroundColor: kBg,
        barBackgroundColor: Color(0xCC0B0B0D),
        textTheme: CupertinoTextThemeData(
          primaryColor: kAccent,
          textStyle: TextStyle(
              fontFamily: kTv ? 'Inter' : null, fontSize: 14, height: 1.43, letterSpacing: -.1, color: Color(0xFFF5F5F7)),
        ),
      ),
      // simgeler varsayılan olarak turuncu değil, beyaz olsun
      builder: (context, child) => IconTheme(
        data: const IconThemeData(color: Color(0xFFF5F5F7)),
        child: kTv
            ? TvFrame(child: SplashGate(child: child ?? const SizedBox()))
            : SplashGate(child: isTablet ? PadScale(child: child ?? const SizedBox()) : child ?? const SizedBox()),
      ),
      home: start,
      // ana ekran widget'ından gelen bağlantılar (poyrazplayer://open/item/…)
      onGenerateRoute: widgetRoute,
      onUnknownRoute: (s) => PageRouteBuilder(
          opaque: false,
          pageBuilder: (c, _, __) {
            WidgetsBinding.instance.addPostFrameCallback((_) => Navigator.of(c).maybePop());
            return const SizedBox.shrink();
          }),
      // soğuk açılış: bağlantıyı açılış animasyonundan sonra aç (giriş/ana sayfa hazır olsun)
      onGenerateInitialRoutes: (initial) {
        if (initial.contains('item')) {
          Splash.done.then((_) => navKey.currentState?.pushNamed(initial));
        }
        return [CupertinoPageRoute(builder: (_) => start)];
      },
    );
  }
}

// ======================= Giriş =======================
class LoginScreen extends StatefulWidget {
  final String? server, user;
  const LoginScreen({super.key, this.server, this.user});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  /// TV: solda sunucu adresi ve kodla giriş, sağda kullanıcı adı ve şifre. Klavye ekranın altını kaplar,
  /// o yüzden sayfa yukarıdan başlar ve kayar.
  Widget _tv() {
    Widget head(String t, String s) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          T(t, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700, letterSpacing: -.3)),
          const SizedBox(height: 4),
          T(s, style: const TextStyle(fontSize: 14, color: Color(0x99F5F5F7))),
          const SizedBox(height: 14),
        ]);
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: DecoratedBox(
        decoration: const BoxDecoration(
            gradient: RadialGradient(center: Alignment(.6, -1), radius: 1.1, colors: [Color(0x40FFD6AA), Color(0x00FFD6AA)])),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(80, 44, 80, 40 + MediaQuery.viewInsetsOf(context).bottom),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              PMark(size: 46),
              SizedBox(width: 12),
              T('Poyraz Player', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.8)),
            ]),
            const SizedBox(height: 30),
            IosField(srv, 'Sunucu adresi (http://sunucu:8096)', keyboardType: TextInputType.url, action: TextInputAction.next, first: srv.text.isEmpty),
            const SizedBox(height: 30),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  head('Telefonla gir', 'Şifre yazmadan: ekrandaki kodu telefonda onayla.'),
                  if (code.isEmpty)
                    PillButton('Kod al', height: 50, expand: true, busy: busy, first: srv.text.isNotEmpty, onTap: _byCode)
                  else ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: kAccent.withAlpha(34), borderRadius: BorderRadius.circular(16)),
                      child: Text(code,
                          style: TextStyle(fontSize: 44, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: 10, color: kAccent)),
                    ),
                    const SizedBox(height: 12),
                    const T('Telefonda Jellyfin\'i tarayıcıdan aç, profil menüsünden "Hızlı Bağlan"a gir ve bu kodu yaz. Onaylayınca burası kendiliğinden açılır.',
                        style: TextStyle(fontSize: 14, height: 1.45, color: Color(0xCCF5F5F7))),
                  ],
                ]),
              ),
              const SizedBox(width: 56),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  head('Kullanıcı adıyla gir', 'Kumandayla yazman gerekir.'),
                  IosField(usr, 'Kullanıcı adı', action: TextInputAction.next),
                  const SizedBox(height: 10),
                  IosField(pwd, 'Şifre', obscure: true, action: TextInputAction.go, onSubmitted: (_) => _tvGo()),
                  const SizedBox(height: 14),
                  PillButton('Giriş yap', height: 50, expand: true, busy: busy && code.isEmpty, first: false, onTap: _tvGo),
                ]),
              ),
            ]),
            if (err.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 20), child: T(err, style: const TextStyle(color: Color(0xFFFF8A8A)))),
          ]),
        ),
      ),
    );
  }

  late final srv = TextEditingController(
      text: widget.server ?? (Api.I.accounts.isNotEmpty ? Api.I.accounts.last.url : ''));
  late final usr = TextEditingController(text: widget.user ?? '');
  final pwd = TextEditingController();
  bool busy = false;
  String err = '';

  // TV: telefondan onaylanan kod
  String code = '';
  Timer? _codeT;

  /// Adres yazılmadıysa söyle
  bool _noAddress() {
    if (srv.text.trim().isNotEmpty) return false;
    setState(() => err = tx('Önce sunucunun adresini yaz.'));
    return true;
  }

  void _tvGo() {
    if (!_noAddress()) go();
  }

  Future<void> _byCode() async {
    if (busy || _noAddress()) return;
    setState(() {
      busy = true;
      err = code = '';
    });
    _codeT?.cancel();
    try {
      final q = await Api.I.quickStart(srv.text);
      if (!mounted) return;
      setState(() => code = q.code);
      final end = DateTime.now().add(const Duration(minutes: 9));
      var asking = false;
      _codeT = Timer.periodic(const Duration(seconds: 3), (t) async {
        if (asking) return;
        asking = true;
        try {
          if (DateTime.now().isAfter(end)) throw ApiError(404);
          if (await Api.I.quickCheck(srv.text, q.secret)) {
            t.cancel();
            if (mounted) Navigator.of(context).pushAndRemoveUntil(CupertinoPageRoute(builder: (_) => const Shell()), (_) => false);
          }
        } on ApiError {
          t.cancel();
          if (mounted) {
            setState(() {
              code = '';
              err = tx('Kodun süresi doldu. Yeni bir kod al.');
            });
          }
        } catch (_) {
          // ağ bir an koptu: sonraki turda yeniden sorulur
        } finally {
          asking = false;
        }
      });
    } catch (e) {
      if (mounted) {
        setState(() => err = e is ApiError
            ? tx('Sunucun kodla girişe izin vermiyor. Kullanıcı adı ve şifreyle gir.')
            : tf('Sunucuya ulaşılamadı. Adresi kontrol et.\n({e})', {'e': e}));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  void dispose() {
    _codeT?.cancel();
    srv.dispose();
    usr.dispose();
    pwd.dispose();
    super.dispose();
  }

  Future<void> go() async {
    if (busy) return;
    setState(() {
      busy = true;
      err = '';
    });
    try {
      await Api.I.login(srv.text, usr.text.trim(), pwd.text);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(CupertinoPageRoute(builder: (_) => const Shell()), (_) => false);
    } catch (e) {
      if (mounted) setState(() => err = e is ApiError ? '$e' : tf('Sunucuya ulaşılamadı. Adresi kontrol et.\n({e})', {'e': e}));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (kTv) return _tv();
    final canBack = Navigator.of(context).canPop();
    return CupertinoPageScaffold(
      backgroundColor: kBg,
      child: Stack(children: [
        Container(
          height: 420,
          decoration: const BoxDecoration(
            gradient: RadialGradient(center: Alignment(.6, -1), radius: 1.1, colors: [Color(0x40FFD6AA), Color(0x00FFD6AA)]),
          ),
        ),
        SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Center(child: PMark(size: 72)),
                  const SizedBox(height: 18),
                  const T('Poyraz Player', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: -.8)),
                  const SizedBox(height: 6),
                  const T('Jellyfin sunucuna giriş yap', textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 15, color: Color(0x99F5F5F7))),
                  const SizedBox(height: 30),
                  IosField(srv, 'Sunucu adresi (http://sunucu:8096)', keyboardType: TextInputType.url, action: TextInputAction.next),
                  const SizedBox(height: 10),
                  IosField(usr, 'Kullanıcı adı', action: TextInputAction.next),
                  const SizedBox(height: 10),
                  IosField(pwd, 'Şifre', obscure: true, action: TextInputAction.go, onSubmitted: (_) => go()),
                  if (err.isNotEmpty)
                    Padding(padding: const EdgeInsets.only(top: 14), child: T(err, style: const TextStyle(color: Color(0xFFFF8A8A)))),
                  const SizedBox(height: 22),
                  PillButton('Giriş yap', height: 54, expand: true, busy: busy, onTap: go),
                ]),
              ),
            ),
          ),
        ),
        if (canBack)
          Positioned(
            left: 14,
            top: MediaQuery.paddingOf(context).top + 8,
            child: GlassIcon(CupertinoIcons.chevron_back, tooltip: 'Geri', onTap: () => Navigator.of(context).maybePop()),
          ),
      ]),
    );
  }
}

// ======================= Ana çerçeve (sekmeler) =======================
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int tab = 0;
  static const dlTab = 3;
  final keys = List.generate(6, (_) => GlobalKey<NavigatorState>());
  // Sekmelerin ekrandaki sırası → IndexedStack içindeki yeri (Keşfet 5'te)
  static const order = [0, 5, 1, 2, 3];
  bool offline = false;
  DateTime? _pausedAt;
  StreamSubscription<List<ConnectivityResult>>? _net;

  static bool _isOff(List<ConnectivityResult> r) => r.isEmpty || r.every((x) => x == ConnectivityResult.none);

  void _incoming() {
    final n = MyDevices.I.incoming.value;
    if (n <= 0 || !mounted) return;
    MyDevices.I.incoming.value = 0;
    iosToast(context, tf('Başka cihazından {n} indirme sıraya eklendi.', {'n': n}), duration: const Duration(seconds: 3));
  }

  @override
  void initState() {
    super.initState();
    MyDevices.I.incoming.addListener(_incoming);
    WidgetsBinding.instance.addObserver(this);
    tabBus.addListener(_onTabBus);
    // Netflix gibi: internet kesildiği an İndirilenler'e geç
    Connectivity().checkConnectivity().then((r) {
      if (_isOff(r)) _goOffline();
    }).catchError((_) {});
    _net = Connectivity().onConnectivityChanged.listen((r) {
      _isOff(r) ? _goOffline() : _goOnline();
    }, onError: (_) {});
    _boot(first: true);
  }

  bool _booted = false, _booting = false;
  Timer? _bootT;

  /// Hesap bilgisi alınınca bildirim merkezi, bildirim kaydı ve cihaz listesi başlar. Uygulama sunucu
  /// kapalıyken açıldıysa bunlar o oturumda hiç başlamıyordu; internet gelince ya da geri dönünce yeniden denenir.
  Future<void> _boot({bool first = false}) async {
    if (!mounted || _booted || _booting || Api.I.token.isEmpty) return;
    _booting = true;
    try {
      await Api.I.loadMe();
    } catch (e) {
      if (!mounted) return;
      if (e is ApiError && e.code == 401) {
        Navigator.of(context).pushAndRemoveUntil(
            CupertinoPageRoute(builder: (_) => LoginScreen(server: Api.I.url, user: Api.I.name)), (_) => false);
      } else if (first && e is! ApiError && Downloads.I.hasDone) {
        // sunucuya ulaşılamıyor: indirilenlerle devam
        setState(() => tab = dlTab);
        iosToast(context, 'Sunucuya ulaşılamadı. İndirdiklerini izleyebilirsin.', duration: const Duration(seconds: 4));
      }
      if (!(e is ApiError && e.code == 401)) {
        _bootT?.cancel();
        _bootT = Timer(const Duration(seconds: 30), () => _boot());
      }
      return;
    } finally {
      _booting = false;
    }
    _booted = true;
    _online();
    if (!first) refreshBus.value++; // sunucu sonradan geldi: hata ekranında kalan sayfalar dolsun
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      Notes.I.start();
      if (kTv) return; // TV'de bildirim, indirme ve App Store güncellemesi yok
      unawaited(Push.I.start());
      unawaited(MyDevices.I.start());
      if (await checkRequired(context)) return; // eski sürüm: geçilemeyen güncelleme sayfası
      await Splash.done; // yenilikler penceresi animasyonun altında açılmasın
      if (!mounted) return;
      await showWhatsNew(context);
      if (Hdr.turnedOff && mounted) {
        Hdr.turnedOff = false;
        iosToast(context, 'HDR görüntü kapatıldı: son HDR filmde uygulama kapandı.', duration: const Duration(seconds: 6));
      }
      if (mounted) await checkUpdate(context);
    });
    // geç başladıysa kare beklemesin
    WidgetsBinding.instance.scheduleFrame();
  }

  // TV: üstteki sekmeler kendi odak grubunda; içerikten yukarı çıkınca seçili sekmeye gelinir
  final _bar = FocusScopeNode(debugLabel: 'sekmeler');
  final _barTabs = List.generate(7, (_) => FocusNode(debugLabel: 'sekme'));

  /// Yukarıda gidecek yer kalmadı: seçili sekme
  bool _toBar(TraversalDirection d) {
    if (d != TraversalDirection.up) return false;
    _barTabs[tab].requestFocus();
    return true;
  }

  /// Sekmelerden aşağı: açık sayfada en son kalınan yer, yoksa ilk düğme
  bool _toPage(TraversalDirection d) {
    if (d != TraversalDirection.down) return false;
    final nav = keys[tab].currentState;
    if (nav == null) return false;
    final scopes = nav.focusNode.descendants.whereType<FocusScopeNode>().where((s) => s.canRequestFocus && s.traversalDescendants.isNotEmpty);
    if (scopes.isEmpty) return false;
    final s = scopes.last, f = s.focusedChild;
    if (f != null && f.canRequestFocus && f.context != null) {
      f.requestFocus();
      return true;
    }
    return tvFocusFirst(s);
  }

  /// Geri tuşu: önce açık sayfa kapanır, sonra sekmelere çıkılır, sonra Ana sayfa, en son uygulama kapanır
  Future<void> _tvBack() async {
    if (await (keys[tab].currentState?.maybePop() ?? Future.value(false))) return;
    if (!mounted) return;
    if (!_bar.hasFocus) {
      _barTabs[tab].requestFocus();
    } else if (tab != 0) {
      _goTab(0);
      _barTabs[0].requestFocus();
    } else {
      await SystemNavigator.pop();
    }
  }

  void _goTab(int i) {
    if (i == tab) {
      keys[i].currentState?.popUntil((r) => r.isFirst);
    } else {
      ThemeMusic.I.stop();
      tvScrolled.value = false;
      setState(() => tab = i);
      if (i == 4 && Api.I.admin) Scanner.I.check(); // web'den başlatılmış bir tarama sürüyor mu
    }
  }

  void _onTabBus() {
    final t = tabBus.value;
    if (t == null) return;
    tabBus.value = null;
    _goTab(t);
  }

  /// A · Cam: ekranın altında havada duran buğulu cam şerit. Profil sağ üstteki düğmeden açılır.
  Widget _glassBar(BuildContext context) {
    const items = [
      [CupertinoIcons.house, CupertinoIcons.house_fill, 'Ana sayfa'],
      [CupertinoIcons.compass, CupertinoIcons.compass_fill, 'Keşfet'],
      [CupertinoIcons.search, CupertinoIcons.search, 'Ara'],
      [CupertinoIcons.bookmark, CupertinoIcons.bookmark_fill, 'Listem'],
      [CupertinoIcons.arrow_down_to_line, CupertinoIcons.arrow_down_to_line, 'İndirilenler'],
    ];
    final wide = MediaQuery.sizeOf(context).width > kWide;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 460 : 420),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: Glass(
              radius: 32,
              color: const Color(0xC726262C),
              child: SizedBox(
                height: 62,
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceAround, children: [
                  for (var i = 0; i < items.length; i++)
                    Semantics(
                      button: true,
                      selected: tab == order[i],
                      label: tx(items[i][2] as String),
                      child: Pressable(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          _goTab(order[i]);
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          width: 54,
                          height: 44,
                          decoration: BoxDecoration(
                            color: tab == order[i] ? Color(0xFFFFFFFF).withAlpha(42) : Color(0x00000000),
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Icon((tab == order[i] ? items[i][1] : items[i][0]) as IconData,
                              size: 25, color: tab == order[i] ? Color(0xFFFFFFFF) : const Color(0x99F5F5F7)),
                        ),
                      ),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// iPad: üstte logo, ortada cam sekme kapsülü, sağda profil.
  Widget _topBar(BuildContext context) {
    const labels = ['Ana sayfa', 'Keşfet', 'Ara', 'Listem', if (!kTv) 'İndirilenler'];
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(36, 8, 36, 0),
        child: SizedBox(
          height: 50,
          child: Stack(alignment: Alignment.center, children: [
            Row(children: [
              const Logo(size: 20),
              const Spacer(),
              const BellButton(size: 40),
              const SizedBox(width: 10),
              Semantics(
                button: true,
                selected: tab == 4,
                label: tx('Profil'),
                child: Pressable(
                  node: kTv ? _barTabs[4] : null,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _goTab(4);
                  },
                  child: Glass(
                    radius: 20,
                    color: tab == 4 ? const Color(0x52FFFFFF) : kGlass,
                    child: const Avatar(size: 40),
                  ),
                ),
              ),
            ]),
            // dik duran iPad'de logoya ve düğmelere değmesin
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 72 - 2 * 116),
              child: FittedBox(fit: BoxFit.scaleDown, child: Glass(
              radius: 26,
              color: const Color(0xB326262C),
              padding: const EdgeInsets.all(5),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                for (var i = 0; i < labels.length; i++)
                  Semantics(
                    button: true,
                    selected: tab == order[i],
                    label: tx(labels[i]),
                    child: Pressable(
                      node: kTv ? _barTabs[order[i]] : null,
                      onTap: () {
                        HapticFeedback.selectionClick();
                        _goTab(order[i]);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 38,
                        padding: EdgeInsets.symmetric(horizontal: isSplit(context) ? 18 : 13),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: tab == order[i] ? Color(0xFFFFFFFF).withAlpha(46) : Color(0x00000000),
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: T(labels[i],
                            style: TextStyle(
                                fontSize: 14,
                                fontWeight: tab == order[i] ? FontWeight.w600 : FontWeight.w500,
                                color: tab == order[i] ? const Color(0xFFF5F5F7) : const Color(0xB3F5F5F7))),
                      ),
                    ),
                  ),
              ]),
            ))),
          ]),
        ),
      ),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    MyDevices.I.incoming.removeListener(_incoming);
    tabBus.removeListener(_onTabBus);
    _net?.cancel();
    _bootT?.cancel();
    _bar.dispose();
    for (final f in _barTabs) {
      f.dispose();
    }
    super.dispose();
  }

  void _goOffline() {
    if (!mounted || offline || kTv) return; // TV'de indirilenler yok
    ThemeMusic.I.stop(hard: true);
    setState(() {
      offline = true;
      tab = dlTab;
    });
    keys[dlTab].currentState?.popUntil((r) => r.isFirst);
  }

  void _goOnline() {
    if (!mounted || !offline) return;
    setState(() => offline = false);
    _boot();
    _online();
    // çevrimdışı açıldıysa açılıştaki sürüm denetimi yapılamamıştı: şimdi yap
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkRequired(context);
    });
    refreshBus.value++;
    iosToast(context, 'İnternet geri geldi.',
        duration: const Duration(seconds: 4),
        action: tab == 0 ? null : 'Ana sayfa',
        onAction: () => setState(() => tab = 0));
  }

  /// Sunucuya ulaşılınca: bekleyen çevrimdışı ilerlemeyi yaz, yarım indirmeleri sürdür.
  void _online() {
    Downloads.I.sync();
    Downloads.I.retryFailed();
    Downloads.I.syncBoxes();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused) _pausedAt = DateTime.now();
    if (s == AppLifecycleState.resumed) {
      // 30 sn'den uzun arka planda kaldıysa eski bağlantılar ölmüş olabilir
      final away = _pausedAt == null ? 0 : DateTime.now().difference(_pausedAt!).inSeconds;
      if (away > 30) Api.I.resetConnections();
      _pausedAt = null;
      // başka yerde izlenenler (Jellyfin web, başka cihaz) ana sayfaya ve açık sayfaya gelsin
      if (away >= 10 && Api.I.token.isNotEmpty) resumeBus.value++;
      _boot();
      _online();
      Notes.I.refresh();
      if (mounted) checkRequired(context);
      // TV: odak boşta kaldıysa kaldığı yere
      if (kTv) {
        Future.delayed(const Duration(milliseconds: 250), () {
          final f = FocusManager.instance.primaryFocus;
          if (mounted && (ModalRoute.of(context)?.isCurrent ?? false) && (f == null || f is FocusScopeNode)) _toPage(TraversalDirection.down);
        });
      }
    }
  }

  Widget tabNav(int i, Widget root) => Navigator(
        key: keys[i],
        onGenerateRoute: (_) => CupertinoPageRoute(builder: (_) => root),
      );

  @override
  Widget build(BuildContext context) {
    final tablet = wideLayout(context);
    final mq = MediaQuery.of(context);
    // Görünmeyen sekmelerde animasyonlar ve zamanlayıcılar durur (pil)
    Widget tx(int i, Widget w) => TickerMode(enabled: tab == i, child: tabNav(i, w));
    final stack = IndexedStack(index: tab, children: [
      tx(0, const HomeScreen()),
      tx(1, const SearchScreen()),
      tx(2, const LibraryScreen(title: 'Listem', extra: '&IsFavorite=true', root: true)),
      tx(3, const DownloadsScreen()),
      tx(4, const SettingsScreen()),
      tx(5, const ExploreScreen()),
    ]);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        kTv ? _tvBack() : keys[tab].currentState?.maybePop();
      },
      child: CupertinoPageScaffold(
        backgroundColor: kBg,
        child: Column(children: [
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: !tablet,
              child: tablet
            ? Stack(children: [
                // sayfalar, üst çubuğun altından başlasın diye üst boşluk büyütülür
                MediaQuery(
                  data: mq.copyWith(
                    padding: mq.padding.copyWith(top: mq.padding.top + (kTv ? 72 : 60)),
                    viewPadding: mq.viewPadding.copyWith(top: mq.viewPadding.top + (kTv ? 72 : 60)),
                  ),
                  child: TvKeys(
                    onEdge: _toBar,
                    child: !kTv
                        ? stack
                        : NotificationListener<ScrollUpdateNotification>(
                            onNotification: (n) {
                              if (n.metrics.axis == Axis.vertical) tvScrolled.value = n.metrics.pixels > 24;
                              return false;
                            },
                            child: stack,
                          ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  child: kTv
                      ? FocusScope(
                          node: _bar,
                          child: TvKeys(
                            onEdge: _toPage,
                            child: ValueListenableBuilder<bool>(
                              valueListenable: tvScrolled,
                              builder: (_, on, bar) => AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                padding: const EdgeInsets.fromLTRB(12, 10, 12, 34),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: on
                                          ? const [Color(0xFF0B0B0D), Color(0xF20B0B0D), Color(0x000B0B0D)]
                                          : const [Color(0xCC0B0B0D), Color(0x800B0B0D), Color(0x000B0B0D)],
                                      stops: const [0, .66, 1]),
                                ),
                                child: bar,
                              ),
                              child: _topBar(context),
                            ),
                          ),
                        )
                      : _topBar(context),
                ),
              ])
            : stack,
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            child: offline
                ? Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(20, 0, 20, 2),
                    decoration: BoxDecoration(color: const Color(0xFF26262C), borderRadius: BorderRadius.circular(14)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(children: [
                      const Icon(CupertinoIcons.wifi_slash, size: 16, color: Color(0xB3FFFFFF)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: T(
                            Downloads.I.hasDone ? 'Çevrimdışısın. İndirdiklerini izleyebilirsin.' : 'Çevrimdışısın. İnternet yokken indirdiklerin burada olur.',
                            style: const TextStyle(fontSize: 12, color: Color(0xB3FFFFFF))),
                      ),
                    ]),
                  )
                : const SizedBox(width: double.infinity),
          ),
          if (!tablet) _glassBar(context) else SizedBox(height: mq.padding.bottom),
        ]),
      ),
    );
  }
}

