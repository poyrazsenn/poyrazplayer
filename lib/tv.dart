import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

/// Android TV derlemesi (--dart-define=TV=true). iPhone derlemesinde her zaman false olan bir sabittir: bu
/// dosyadaki hiçbir şey oraya girmez.
const kTv = bool.fromEnvironment('TV');

/// Sunucuya ve öteki cihazlara görünen ad
const kDeviceName = kTv ? 'Android TV' : 'iPhone';

// ======================= Ekran =======================

/// TV'ler kendini 960×540 noktalık bir ekran olarak tanıtır; iPad düzeni bu kadar alçak bir ekrana sığmıyor.
/// Uygulama 1120×630 noktaya çizilip ekrana büyütülür (yazılar yine ekranın kendi çözünürlüğünde çizilir).
class TvFrame extends StatelessWidget {
  final Widget child;
  const TvFrame({super.key, required this.child});
  static const width = 1120.0;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    if (mq.size.isEmpty) return child;
    final k = mq.size.width / width;
    final size = Size(width, mq.size.height / k);
    return FittedBox(
      fit: BoxFit.fill,
      child: SizedBox.fromSize(
        size: size,
        child: MediaQuery(
          data: mq.copyWith(
            size: size,
            devicePixelRatio: mq.devicePixelRatio * k,
            padding: EdgeInsets.zero,
            viewPadding: EdgeInsets.zero,
            viewInsets: mq.viewInsets / k,
          ),
          child: TvKeys(onEdge: (_) => true, child: child), // en dışta: Flutter'ın kendi yön kuralı hiç çalışmasın
        ),
      ),
    );
  }
}

/// Açık sayfa kaydırılmış mı: üst çubuğun zemini koyulaşır, altından geçen yazılar logoya karışmaz
final tvScrolled = ValueNotifier<bool>(false);

/// Açılan kutularda (filtreler, altyazı arama) ilk düğme kendiliğinden seçili gelsin
class TvPopups extends NavigatorObserver {
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is! PopupRoute) return;
    Future.delayed(const Duration(milliseconds: 350), () {
      final c = route.isCurrent ? route.subtreeContext : null;
      if (c == null || !c.mounted) return;
      final s = FocusScope.of(c, createDependency: false);
      if (s.focusedChild == null) tvFocusFirst(s);
    });
  }
}

// ======================= Yön tuşları =======================

final _arrows = {
  LogicalKeyboardKey.arrowUp: TraversalDirection.up,
  LogicalKeyboardKey.arrowDown: TraversalDirection.down,
  LogicalKeyboardKey.arrowLeft: TraversalDirection.left,
  LogicalKeyboardKey.arrowRight: TraversalDirection.right,
};

TraversalDirection? arrowOf(KeyEvent e) => _arrows[e.logicalKey];

/// Kumandanın orta tuşu
final _ok = {
  LogicalKeyboardKey.select,
  LogicalKeyboardKey.enter,
  LogicalKeyboardKey.numpadEnter,
  LogicalKeyboardKey.gameButtonA,
};
bool isOk(KeyEvent e) => _ok.contains(e.logicalKey);

/// Yön tuşlarını dinler: odak o yöndeki en uygun yere geçer, gidecek yer yoksa sayfa kayar, o da yoksa [onEdge].
class TvKeys extends StatelessWidget {
  final Widget child;
  final bool Function(TraversalDirection d)? onEdge;
  const TvKeys({super.key, required this.child, this.onEdge});

  @override
  Widget build(BuildContext context) => !kTv
      ? child
      : Focus(
          canRequestFocus: false,
          skipTraversal: true,
          onKeyEvent: (_, e) {
            final d = arrowOf(e);
            if (d == null || e is KeyUpEvent) return KeyEventResult.ignored;
            // yazarken sağ/sol imleci oynatır
            if ((d == TraversalDirection.left || d == TraversalDirection.right) && _typing) return KeyEventResult.ignored;
            if (tvMove(d) || (onEdge?.call(d) ?? false)) return KeyEventResult.handled;
            return KeyEventResult.ignored;
          },
          child: child,
        );
}

bool get _typing {
  final e = FocusManager.instance.primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>();
  return e != null && !e.readOnly;
}

bool _usable(FocusNode n) {
  final c = n.context;
  if (c == null || !n.canRequestFocus || n.skipTraversal || n is FocusScopeNode) return false;
  final r = c.findRenderObject();
  return r is RenderBox && r.attached && r.hasSize && !r.size.isEmpty;
}

Rect _rect(FocusNode n) {
  final r = n.context!.findRenderObject()! as RenderBox;
  return MatrixUtils.transformRect(r.getTransformTo(null), Offset.zero & r.size);
}

/// Odağı [d] yönüne taşır. Flutter'ın kendi kuralı satırın sonunda başka satırdaki, ekran dışındaki bir karta
/// atlayabiliyor; burada sağ/sol yalnızca aynı satırda, yukarı/aşağı en yakın satırda aranır.
bool tvMove(TraversalDirection d) {
  final f = FocusManager.instance.primaryFocus;
  final scope = f?.nearestScope;
  if (f == null || scope == null || f.context == null) return false;
  if (scope.focusedChild == null) return tvFocusFirst(scope);
  if (!_usable(f)) return _scroll(f.context!, d);

  final cur = _rect(f);
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final screen = Offset.zero & (view.physicalSize / view.devicePixelRatio);
  final all = [
    for (final n in scope.traversalDescendants)
      if (n != f && _usable(n)) (n, _rect(n)),
  ];
  (FocusNode, Rect)? best;
  if (d == TraversalDirection.left || d == TraversalDirection.right) {
    double gap(Rect r) => d == TraversalDirection.right ? r.left - cur.left : cur.right - r.right;
    for (final x in all) {
      final r = x.$2;
      final over = math.min(r.bottom, cur.bottom) - math.max(r.top, cur.top);
      if (over < math.min(r.height, cur.height) * .35) continue; // aynı satırda değil
      if (d == TraversalDirection.right ? r.center.dx <= cur.center.dx + 1 : r.center.dx >= cur.center.dx - 1) continue;
      if (gap(r) <= 1) continue;
      if (best == null || gap(r) < gap(best.$2)) best = x;
    }
  } else {
    final down = d == TraversalDirection.down;
    double gap(Rect r) => down ? r.top - cur.bottom : cur.top - r.bottom;
    final l = [
      for (final x in all)
        if (gap(x.$2) > -math.min(cur.height, x.$2.height) * .35)
          // yan yana kayan satırların ekran dışındaki kartlarına inilmesin
          if (math.min(x.$2.right, screen.right) - math.max(x.$2.left, screen.left) > x.$2.width * .4) x,
    ];
    if (l.isNotEmpty) {
      final near = l.map((x) => gap(x.$2)).reduce(math.min);
      // geniş bir satırdan (Oynat düğmesi, ayar satırı) çıkarken ortası değil sol başı esas alınır
      final from = cur.width > screen.width * .35 ? cur.left + 40 : cur.center.dx;
      double side(Rect r) => r.left <= from && r.right >= from ? 0 : math.min((r.left - from).abs(), (r.right - from).abs());
      for (final x in l) {
        if (gap(x.$2) > near + 26) continue; // daha uzaktaki satır
        if (x.$1 is _TvNode && (x.$1 as _TvNode).prefer) {
          best = x; // satırdaki seçili sekme ya da sezon
          break;
        }
        if (best == null || side(x.$2) < side(best.$2)) best = x;
      }
      // sayfanın ana düğmesi (Oynat) aşağı inerken yanındaki, az daha yukarıda başlayan simgelere yenilmesin
      if (down && !(best!.$1 is _TvNode && (best!.$1 as _TvNode).prefer)) {
        final main = [
          for (final x in l)
            if (x.$1 is _TvNode && (x.$1 as _TvNode).first && gap(x.$2) <= near + 44) x,
        ]..sort((a, b) => side(a.$2).compareTo(side(b.$2)));
        if (main.isNotEmpty) best = main.first;
      }
    }
  }
  if (best == null) return _scroll(f.context!, d);
  best.$1.requestFocus();
  tvReveal(best.$1.context!);
  return true;
}

/// Sayfadaki ilk uygun yere odaklan: önce [TvFocus.first] işaretliler (Oynat gibi), yoksa sol üstteki
bool tvFocusFirst(FocusScopeNode scope) {
  final l = [for (final n in scope.traversalDescendants) if (_usable(n)) n];
  if (l.isEmpty) return false;
  final main = l.where((n) => n is _TvNode && n.first).toList();
  final from = main.isNotEmpty ? main : l;
  from.sort((a, b) {
    final x = _rect(a), y = _rect(b);
    return (x.top - y.top).abs() > 12 ? x.top.compareTo(y.top) : x.left.compareTo(y.left);
  });
  from.first.requestFocus();
  tvReveal(from.first.context!);
  return true;
}

/// Gidilecek düğme kalmadıysa sayfayı kaydır (uzun açıklama, sayfanın en üstündeki resim)
bool _scroll(BuildContext c, TraversalDirection d) {
  if (d == TraversalDirection.left || d == TraversalDirection.right) return false;
  final p = Scrollable.maybeOf(c, axis: Axis.vertical)?.position;
  if (p == null || !p.hasContentDimensions) return false;
  final to = (p.pixels + (d == TraversalDirection.down ? .6 : -.6) * p.viewportDimension).clamp(p.minScrollExtent, p.maxScrollExtent);
  if ((to - p.pixels).abs() < 2) return false;
  p.animateTo(to, duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
  return true;
}

/// Odaklanan yer ekranda rahat görünsün: kenara yapışmasın, satırın başlığı ve sıradaki kart da görünsün.
void tvReveal(BuildContext c) {
  final target = c.findRenderObject();
  if (target == null || !target.attached) return;
  for (var s = Scrollable.maybeOf(c); s != null; s = Scrollable.maybeOf(s.context)) {
    final p = s.position;
    final vp = _viewportOf(target, s);
    if (vp == null || !p.hasContentDimensions) continue;
    final wide = p.axis == Axis.horizontal;
    final box = target is RenderBox ? target.size : Size.zero;
    final room = math.max(0.0, p.viewportDimension - (wide ? box.width : box.height));
    final a = wide ? math.min(room * .5, p.viewportDimension * .22) : math.min(room * .5, 150.0);
    final b = wide ? a : math.min(room * .5, 110.0);
    final lead = vp.getOffsetToReveal(target, 0, axis: p.axis).offset - a;
    final trail = vp.getOffsetToReveal(target, 1, axis: p.axis).offset + b;
    var to = p.pixels;
    if (to < trail) to = trail;
    if (to > lead) to = lead;
    // sayfanın en üstünden de rahat görünüyorsa oraya dön (vitrin ve başlık resmi yarım kalmasın)
    if (!wide && trail <= p.minScrollExtent) to = p.minScrollExtent;
    to = to.clamp(p.minScrollExtent, p.maxScrollExtent);
    if ((to - p.pixels).abs() > 1) {
      p.animateTo(to, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
    }
  }
}

RenderAbstractViewport? _viewportOf(RenderObject target, ScrollableState s) {
  final stop = s.context.findRenderObject();
  RenderObject? o = target;
  RenderAbstractViewport? last;
  while (o != null && o != stop) {
    if (o is RenderAbstractViewport) last = o;
    o = o.parent;
  }
  return last;
}

// ======================= Odaklanabilen yer =======================

class _TvNode extends FocusNode {
  bool first = false, prefer = false;
  _TvNode() : super(debugLabel: 'tv');
}

/// Kumandayla seçilebilen yer: odaklanınca çerçevesi parlar ve hafifçe büyür, orta tuş dokunmanın yerini tutar.
/// iPhone'da çocuğunu olduğu gibi döndürür.
class TvFocus extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap, onLongPress;

  /// Sayfa açılınca odak buraya gelsin (Oynat gibi asıl düğme)
  final bool first;

  /// Satıra yukarıdan ya da aşağıdan gelince odak buraya gelsin (seçili sekme, seçili sezon)
  final bool prefer;

  /// Kenarları kırpılan satırlar (ayarlar, menüler): çerçeve içeride kalır, büyümez
  final bool inside;
  final double? radius;
  final ValueChanged<bool>? onFocus;
  final FocusNode? node;
  const TvFocus(
      {super.key, required this.child, this.onTap, this.onLongPress, this.first = false, this.prefer = false, this.inside = false, this.radius, this.onFocus, this.node});

  @override
  Widget build(BuildContext context) => !kTv || (onTap == null && onLongPress == null)
      ? child
      : _TvFocus(
          onTap: onTap, onLongPress: onLongPress, first: first, prefer: prefer, inside: inside, radius: radius, onFocus: onFocus, node: node, child: child);
}

class _TvFocus extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap, onLongPress;
  final bool first, prefer, inside;
  final double? radius;
  final ValueChanged<bool>? onFocus;
  final FocusNode? node;
  const _TvFocus(
      {required this.child, this.onTap, this.onLongPress, required this.first, required this.prefer, required this.inside, this.radius, this.onFocus, this.node});
  @override
  State<_TvFocus> createState() => _TvFocusState();
}

class _TvFocusState extends State<_TvFocus> {
  final _TvNode _own = _TvNode();
  bool on = false, held = false, long = false;
  double grow = 1;

  FocusNode get node => widget.node ?? _own;

  @override
  void initState() {
    super.initState();
    _own.first = widget.first;
    _own.prefer = widget.prefer;
  }

  @override
  void didUpdateWidget(_TvFocus old) {
    super.didUpdateWidget(old);
    _own.first = widget.first;
    _own.prefer = widget.prefer;
  }

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (!isOk(e)) return KeyEventResult.ignored;
    // Seçim tuş bırakılınca olur: basılıyken açılan sayfa aynı tuşun devamını kendine basılmış sanmasın
    if (e is KeyDownEvent) {
      held = true;
      long = false;
    } else if (e is KeyRepeatEvent) {
      if (held && !long && widget.onLongPress != null) {
        long = true;
        widget.onLongPress!();
      }
    } else if (e is KeyUpEvent) {
      final tap = held && !long;
      held = false;
      if (tap) widget.onTap?.call();
    }
    return KeyEventResult.handled;
  }

  void _focus(bool v) {
    if (!mounted) return;
    if (!v) held = false;
    if (v) {
      final p = Scrollable.maybeOf(context, axis: Axis.vertical)?.position;
      if (p != null && p.hasPixels) tvScrolled.value = p.pixels > 24;
    }
    // sayfa açılırken odak, ölçüler daha hesaplanmadan gelebilir: büyüme bir kare sonra
    final r = context.findRenderObject();
    final s = r is RenderBox && r.hasSize ? r.size : null;
    if (v && s == null) WidgetsBinding.instance.addPostFrameCallback((_) => mounted && on ? _focus(true) : null);
    setState(() {
      on = v;
      // kart belirgin, küçük düğme ve geniş satır azıcık büyür: yanındakinin üstüne binmesin
      grow = v && !widget.inside && s != null && !s.isEmpty ? 1 + math.min(.05, (s.height > 64 ? 12 : 5) / s.longestSide) : 1;
    });
    widget.onFocus?.call(v);
  }

  @override
  Widget build(BuildContext context) => Focus(
        focusNode: node,
        autofocus: widget.first,
        onKeyEvent: _key,
        onFocusChange: _focus,
        child: AnimatedScale(
          scale: grow,
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOutCubic,
          child: CustomPaint(foregroundPainter: on ? _Ring(widget.radius, widget.inside) : null, child: widget.child),
        ),
      );
}

class _Ring extends CustomPainter {
  final double? radius;
  final bool inside;
  const _Ring(this.radius, this.inside);

  @override
  void paint(Canvas c, Size s) {
    final r = Offset.zero & s;
    // hap ve yuvarlak düğmelerde tam yuvarlak, kartlarda kart köşesi
    final rad = radius ?? (s.height <= 64 ? (s.width > s.height * 7 ? 12.0 : s.height / 2) : 14.0);
    if (inside) {
      final rr = RRect.fromRectAndRadius(r.deflate(3), Radius.circular(radius ?? 11));
      c.drawRRect(rr, Paint()..color = const Color(0x24FFFFFF));
      c.drawRRect(
          rr,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xF2FFFFFF));
      return;
    }
    final rr = RRect.fromRectAndRadius(r.inflate(3.5), Radius.circular(rad + 3.5));
    c.drawRRect(
        rr.inflate(1),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..color = const Color(0x66000000));
    c.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = const Color(0xFFFFFFFF));
  }

  @override
  bool shouldRepaint(_Ring o) => o.radius != radius || o.inside != inside;
}

/// Odak başka yerdeyken bile orta tuşun yapacağı işi gösteren çerçeve (oynatıcıda "Girişi atla")
class TvHint extends StatelessWidget {
  final bool on;
  final Widget child;
  const TvHint({super.key, required this.on, required this.child});
  @override
  Widget build(BuildContext context) => kTv ? CustomPaint(foregroundPainter: on ? const _Ring(null, false) : null, child: child) : child;
}

// ======================= Metin kutusu =======================

/// TV'de metin kutusu önce düğme gibi durur; orta tuşa basınca klavye açılır. Yoksa yanından geçerken bile
/// ekranın yarısını klavye kaplıyor ve aşağı tuşu kutudan çıkamıyordu.
class TvField extends StatefulWidget {
  /// (odak, yazılabilir mi, odakta mı, yazma bitti)
  final Widget Function(BuildContext c, FocusNode node, bool editing, bool focused, VoidCallback done) builder;
  final bool first;
  const TvField({super.key, required this.builder, this.first = false});
  @override
  State<TvField> createState() => _TvFieldState();
}

class _TvFieldState extends State<TvField> {
  late final node = FocusNode(debugLabel: 'tv-metin', onKeyEvent: _key);
  bool editing = false, on = false, held = false;

  @override
  void initState() {
    super.initState();
    node.addListener(_changed);
    if (widget.first) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && FocusScope.of(context).focusedChild == null) node.requestFocus();
      });
    }
  }

  void _changed() {
    if (!mounted || node.hasFocus == on) return;
    setState(() {
      on = node.hasFocus;
      if (!on) editing = held = false;
    });
  }

  KeyEventResult _key(FocusNode n, KeyEvent e) {
    if (isOk(e)) {
      if (editing) return KeyEventResult.ignored;
      if (e is KeyDownEvent) held = true;
      if (e is KeyUpEvent && held) {
        held = false;
        setState(() => editing = true);
      }
      return KeyEventResult.handled;
    }
    final d = arrowOf(e);
    if (d == null || e is KeyUpEvent) return KeyEventResult.ignored;
    if (editing && (d == TraversalDirection.left || d == TraversalDirection.right)) return KeyEventResult.ignored; // imleç
    if (editing) setState(() => editing = false);
    return tvMove(d) ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  void _done() {
    if (mounted) setState(() => editing = false);
  }

  @override
  void dispose() {
    node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, node, editing, on, _done);
}
