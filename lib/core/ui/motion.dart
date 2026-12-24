import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../theme/type.dart';

// Micro-interaction primitives shared by every screen. The rules and timings are in
// `documentations/micro-ui.md` (web repo); they mirror frontend/src/shared/components/motion in the web app.

/// Motion tokens (rule timings).
abstract final class Motion {
  static const pressScale = 0.96;
  static const pressDown = Duration(milliseconds: 140);
  static const pressUp = Duration(milliseconds: 260);
  static const fast = Duration(milliseconds: 260);
  static const base = Duration(milliseconds: 420);
  static const count = Duration(milliseconds: 800);
  static const undoWindow = Duration(seconds: 5);
  static const curve = Cubic(0.22, 1, 0.36, 1);
  static const countCurve = Cubic(0.16, 1, 0.3, 1);

  /// Reduced motion (rule "Accessibility"): animations change at once.
  static bool reduced(BuildContext context) => MediaQuery.maybeDisableAnimationsOf(context) ?? false;
  /// Not zero: AnimatedSize with no duration at all changes itself while it is being laid out, which Flutter reports as an error.
  static Duration of(BuildContext context, Duration d) => reduced(context) ? const Duration(milliseconds: 1) : d;
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 1: press scale.

/// Sinks its child to [Motion.pressScale] while a pointer is down on it, and springs back on release. It only
/// listens, so it can wrap an InkWell, a GestureDetector or any button without taking its taps.
class PressScale extends StatefulWidget {
  const PressScale({super.key, required this.child, this.enabled = true, this.scale = Motion.pressScale});
  final Widget child;
  final bool enabled;
  final double scale;
  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;
  int? _pointer;
  Offset? _origin;

  void _set(bool down) {
    if (_down != down && mounted) setState(() => _down = down);
  }

  void _release() {
    _pointer = null;
    _origin = null;
    _set(false);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || widget.scale == 1 || Motion.reduced(context)) return widget.child;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (_pointer != null) return;
        _pointer = e.pointer;
        _origin = e.position;
        _set(true);
      },
      // A drag (a scroll) is not a press.
      onPointerMove: (e) {
        if (e.pointer == _pointer && _origin != null && (e.position - _origin!).distance > 10) _release();
      },
      onPointerUp: (e) { if (e.pointer == _pointer) _release(); },
      onPointerCancel: (e) { if (e.pointer == _pointer) _release(); },
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: _down ? Motion.pressDown : Motion.pressUp,
        curve: _down ? Curves.easeOut : Curves.easeOutBack,
        child: widget.child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 2: one sliding tab indicator.

/// A row of tabs whose selection is one indicator: position and width animate together when [index] changes,
/// and a new tab mid-move retargets from where it is (rule 12). Tabs keep their natural widths.
class SlidingTabIndicator extends StatefulWidget {
  const SlidingTabIndicator({super.key, required this.index, required this.tabs, this.indicator, this.spacing = 0, this.padding = EdgeInsets.zero, this.underline = false, this.flex});
  /// Flex per tab: the tabs share the whole width instead of keeping their own.
  final List<int>? flex;
  final int index;
  final List<Widget> tabs;
  /// The look of the indicator. Defaults to a white pill with a soft shadow (`.seg`).
  final Decoration? indicator;
  final double spacing;
  final EdgeInsets padding;
  /// A 3px line under the tab instead of a pill behind it.
  final bool underline;
  @override
  State<SlidingTabIndicator> createState() => _SlidingTabIndicatorState();
}

class _SlidingTabIndicatorState extends State<SlidingTabIndicator> {
  final _row = GlobalKey();
  late List<GlobalKey> _keys;
  Rect? _rect;

  @override
  void initState() {
    super.initState();
    _keys = List.generate(widget.tabs.length, (_) => GlobalKey());
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  @override
  void didUpdateWidget(SlidingTabIndicator old) {
    super.didUpdateWidget(old);
    if (old.tabs.length != widget.tabs.length) _keys = List.generate(widget.tabs.length, (_) => GlobalKey());
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    if (widget.index < 0 || widget.index >= _keys.length) {
      if (_rect != null) setState(() => _rect = null);
      return;
    }
    final row = _row.currentContext?.findRenderObject() as RenderBox?;
    final tab = _keys[widget.index].currentContext?.findRenderObject() as RenderBox?;
    if (row == null || tab == null || !row.hasSize || !tab.hasSize) return;
    final offset = tab.localToGlobal(Offset.zero, ancestor: row);
    final rect = offset & tab.size;
    if (rect != _rect) setState(() => _rect = rect);
  }

  @override
  Widget build(BuildContext context) {
    final rect = _rect;
    final duration = Motion.of(context, Motion.base);
    final decoration = widget.indicator ??
        (widget.underline
            ? BoxDecoration(color: const Color(0xFF2563EB), borderRadius: BorderRadius.circular(3))
            : BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), boxShadow: const [BoxShadow(color: Color(0x1A172B63), blurRadius: 6, offset: Offset(0, 2))]));
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) { WidgetsBinding.instance.addPostFrameCallback((_) => _measure()); return false; },
      child: SizeChangedLayoutNotifier(
        child: Padding(
          padding: widget.padding,
          child: Stack(key: _row, children: [
            if (rect != null)
              AnimatedPositioned(
                duration: duration,
                curve: Motion.curve,
                left: rect.left,
                top: widget.underline ? rect.bottom - 3 : rect.top,
                width: rect.width,
                height: widget.underline ? 3 : rect.height,
                child: DecoratedBox(decoration: decoration),
              ),
            Row(mainAxisSize: widget.flex == null ? MainAxisSize.min : MainAxisSize.max, children: [
              for (var i = 0; i < widget.tabs.length; i++) ...[
                if (i > 0) SizedBox(width: widget.spacing),
                if (widget.flex == null) KeyedSubtree(key: _keys[i], child: widget.tabs[i])
                else Expanded(flex: widget.flex![i], child: KeyedSubtree(key: _keys[i], child: widget.tabs[i])),
              ],
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Rule 2 for tabs that are not one row (wrapping chips, a grid): the same single indicator, drawn behind the tab
/// [index] of whatever layout [builder] makes. Wrap tab `i` with `tab(i, child)` and give the tabs no fill of their
/// own: [tabBackground] draws the resting look under the indicator.
class SlidingGroup extends StatefulWidget {
  const SlidingGroup({super.key, required this.index, required this.count, required this.indicator, this.tabBackground, required this.builder});
  final int index, count;
  final Decoration indicator;
  final Decoration? tabBackground;
  final Widget Function(BuildContext context, Widget Function(int i, Widget child) tab) builder;
  @override
  State<SlidingGroup> createState() => _SlidingGroupState();
}

class _SlidingGroupState extends State<SlidingGroup> {
  final _root = GlobalKey();
  late List<GlobalKey> _keys = List.generate(widget.count, (_) => GlobalKey());
  List<Rect> _rects = const [];

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(SlidingGroup old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count) _keys = List.generate(widget.count, (_) => GlobalKey());
    _schedule();
  }

  void _schedule() => WidgetsBinding.instance.addPostFrameCallback((_) => _measure());

  void _measure() {
    if (!mounted) return;
    final root = _root.currentContext?.findRenderObject() as RenderBox?;
    if (root == null || !root.hasSize) return;
    final rects = <Rect>[];
    for (final key in _keys) {
      final box = key.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) return;
      rects.add(box.localToGlobal(Offset.zero, ancestor: root) & box.size);
    }
    var same = rects.length == _rects.length;
    for (var i = 0; same && i < rects.length; i++) {
      same = rects[i] == _rects[i];
    }
    if (!same) setState(() => _rects = rects);
  }

  @override
  Widget build(BuildContext context) {
    final index = widget.index;
    final rest = widget.tabBackground;
    return NotificationListener<SizeChangedLayoutNotification>(
      onNotification: (_) { _schedule(); return true; },
      child: Stack(key: _root, fit: StackFit.passthrough, children: [
        if (rest != null)
          for (final r in _rects) Positioned.fromRect(rect: r, child: DecoratedBox(decoration: rest)),
        if (index >= 0 && index < _rects.length)
          AnimatedPositioned(
            key: const ValueKey('indicator'),
            duration: Motion.of(context, Motion.base),
            curve: Motion.curve,
            left: _rects[index].left,
            top: _rects[index].top,
            width: _rects[index].width,
            height: _rects[index].height,
            child: DecoratedBox(decoration: widget.indicator),
          ),
        KeyedSubtree(
          key: const ValueKey('tabs'),
          child: widget.builder(context, (i, child) => KeyedSubtree(key: _keys[i], child: SizeChangedLayoutNotifier(child: child))),
        ),
      ]),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 3: number counter.

/// Counts from its previous value to [value] (from 0 when it first appears), in tabular figures. A new value in
/// mid-count retargets from the number on screen.
class AnimatedNumber extends StatefulWidget {
  const AnimatedNumber(this.value, {super.key, this.style, this.format, this.from = 0, this.textAlign});
  final num value;
  final TextStyle? style;
  final String Function(num value)? format;
  final num from;
  final TextAlign? textAlign;
  @override
  State<AnimatedNumber> createState() => _AnimatedNumberState();
}

class _AnimatedNumberState extends State<AnimatedNumber> {
  late num _start = widget.from;
  num _shown = 0;

  @override
  void didUpdateWidget(AnimatedNumber old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _start = _shown;
  }

  String _text(num v) => widget.format?.call(v) ?? (widget.value is int ? v.round().toString() : v.toStringAsFixed(1));

  @override
  Widget build(BuildContext context) {
    final style = PaType.num(DefaultTextStyle.of(context).style.merge(widget.style));
    return Semantics(
      label: _text(widget.value),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: _start.toDouble(), end: widget.value.toDouble()),
        duration: Motion.of(context, Motion.count),
        curve: Motion.countCurve,
        builder: (_, v, _) {
          _shown = v;
          return Text(_text(v), style: style, textAlign: widget.textAlign);
        },
      ),
    );
  }
}

final _numberToken = RegExp(r'\d{1,3}(?:[.\u00a0 ]\d{3})+(?:,\d+)?|\d+(?:[.,]\d+)?');

/// One number found inside a text: its value and how it was written.
class _Token {
  _Token(this.start, this.end, this.value, this.group, this.point, this.decimals);
  final int start, end, decimals;
  final double value;
  final String group, point;

  String write(double v) {
    final fixed = v.toStringAsFixed(decimals).split('.');
    var whole = fixed[0];
    if (group.isNotEmpty) whole = whole.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => group);
    return decimals == 0 ? whole : '$whole$point${fixed[1]}';
  }
}

List<_Token> _tokens(String text) {
  // Times, dates and codes are not quantities.
  if (RegExp(r'\d:\d|\d\.\d{1,2}\.\d|\d-\d|[A-Za-z]\d').hasMatch(text)) return const [];
  final out = <_Token>[];
  for (final m in _numberToken.allMatches(text)) {
    final raw = m[0]!;
    if (raw.length > 15 || (raw.length > 1 && raw.startsWith('0') && !raw.startsWith(RegExp(r'0[.,]')))) return const [];
    var group = '', point = '.', body = raw;
    final grouped = RegExp(r'^\d{1,3}([.\u00a0 ])\d{3}(?:\1\d{3})*(,\d+)?$').firstMatch(raw);
    if (grouped != null) {
      group = grouped[1]!;
      point = ',';
      body = raw.replaceAll(group, '').replaceAll(',', '.');
    } else if (raw.contains(',')) {
      point = ',';
      body = raw.replaceAll(',', '.');
    }
    final dot = body.indexOf('.');
    out.add(_Token(m.start, m.end, double.parse(body), group, point, dot < 0 ? 0 : body.length - dot - 1));
  }
  return out.length > 3 ? const [] : out;
}

/// A text whose numbers count: "42", "#3", "-20%", "3/10", "1.250 credite". Each number counts from its old value
/// to the new one (from 0 on first appearance) and the rest of the text stays; a new value mid-count retargets.
class AnimatedNumberText extends StatefulWidget {
  const AnimatedNumberText(this.text, {super.key, this.style, this.textAlign, this.maxLines, this.overflow});
  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final int? maxLines;
  final TextOverflow? overflow;
  @override
  State<AnimatedNumberText> createState() => _AnimatedNumberTextState();
}

class _AnimatedNumberTextState extends State<AnimatedNumberText> {
  late List<_Token> _to = _tokens(widget.text);
  late List<double> _from = [for (final _ in _to) 0];
  late List<double> _shown = _from;
  int _run = 0;

  @override
  void didUpdateWidget(AnimatedNumberText old) {
    super.didUpdateWidget(old);
    if (old.text == widget.text) return;
    final next = _tokens(widget.text);
    _from = [for (var i = 0; i < next.length; i++) i < _shown.length ? _shown[i] : 0];
    _to = next;
    _run++;
  }

  String _at(double t) {
    if (t >= 1 || _to.isEmpty) {
      _shown = [for (final k in _to) k.value];
      return widget.text;
    }
    final out = StringBuffer();
    var last = 0;
    final shown = <double>[];
    for (var i = 0; i < _to.length; i++) {
      final k = _to[i];
      final v = _from[i] + (k.value - _from[i]) * t;
      shown.add(v);
      out..write(widget.text.substring(last, k.start))..write(k.write(v));
      last = k.end;
    }
    _shown = shown;
    out.write(widget.text.substring(last));
    return out.toString();
  }

  @override
  Widget build(BuildContext context) {
    final style = PaType.num(DefaultTextStyle.of(context).style.merge(widget.style));
    Widget text(String t) => Text(t, style: style, textAlign: widget.textAlign, maxLines: widget.maxLines, overflow: widget.overflow);
    if (_to.isEmpty || Motion.reduced(context)) return text(widget.text);
    return Semantics(
      label: widget.text,
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(_run),
        tween: Tween(begin: 0, end: 1),
        duration: Motion.count,
        curve: Motion.countCurve,
        builder: (_, t, _) => text(_at(t)),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 4: expanding cards.

/// The part of a card that "show more" reveals: it grows the card already on screen (height and fade), and
/// closing halfway reverses from the current height. When settled open, no clip wraps the child so rounded
/// card shadows stay clean and transparent in the corners.
class ExpandableSection extends StatefulWidget {
  const ExpandableSection({super.key, required this.open, required this.child, this.alignment = Alignment.topCenter});
  final bool open;
  final Widget child;
  final AlignmentGeometry alignment;
  @override
  State<ExpandableSection> createState() => _ExpandableSectionState();
}

class _ExpandableSectionState extends State<ExpandableSection> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Motion.base, value: widget.open ? 1 : 0);

  @override
  void didUpdateWidget(ExpandableSection old) {
    super.didUpdateWidget(old);
    if (widget.open == old.open) return;
    final d = Motion.of(context, Motion.base);
    _c.duration = d;
    if (Motion.reduced(context)) {
      _c.value = widget.open ? 1 : 0;
    } else if (widget.open) {
      _c.forward();
    } else {
      _c.reverse();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.child,
        builder: (context, child) {
          if (_c.isDismissed && !widget.open) return const SizedBox(width: double.infinity, height: 0);
          if (_c.isCompleted && widget.open) return child!;
          final t = Motion.curve.transform(_c.value).clamp(0.0, 1.0);
          return ClipRect(
            clipper: const _VerticalExpandClipper(),
            child: Align(
              alignment: widget.alignment,
              heightFactor: t,
              child: Opacity(opacity: t, child: child),
            ),
          );
        },
      );
}

class _VerticalExpandClipper extends CustomClipper<Rect> {
  const _VerticalExpandClipper();
  @override
  Rect getClip(Size size) => Rect.fromLTRB(-48, 0, size.width + 48, size.height);
  @override
  bool shouldReclip(_VerticalExpandClipper old) => false;
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 5: magnetic buttons (web and desktop).

/// Leans its child toward the mouse while the mouse moves over it (at most [max] px), never while a button is
/// held, and springs back when the mouse leaves. Touch input is ignored.
class Magnetic extends StatefulWidget {
  const Magnetic({super.key, required this.child, this.strength = 0.3, this.max = 6});
  final Widget child;
  final double strength, max;
  @override
  State<Magnetic> createState() => _MagneticState();
}

class _MagneticState extends State<Magnetic> {
  Offset _offset = Offset.zero;
  bool _pressed = false;

  void _lean(PointerEvent e) {
    if (e.kind != PointerDeviceKind.mouse || _pressed) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final d = (e.localPosition - box.size.center(Offset.zero)) * widget.strength;
    setState(() => _offset = Offset(d.dx.clamp(-widget.max, widget.max), d.dy.clamp(-widget.max, widget.max)));
  }

  void _rest() => setState(() => _offset = Offset.zero);

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    return MouseRegion(
      onHover: _lean,
      onExit: (_) => _rest(),
      child: Listener(
        onPointerDown: (_) { _pressed = true; _rest(); },
        onPointerUp: (_) => _pressed = false,
        onPointerCancel: (_) => _pressed = false,
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: _offset),
          duration: Motion.fast,
          curve: Curves.easeOutBack,
          builder: (_, o, child) => Transform.translate(offset: o, child: child),
          child: widget.child,
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 6: mouse spotlight.

/// Lights the exact point under the mouse: the gradient's center is the pointer position, with no easing.
class Spotlight extends StatefulWidget {
  const Spotlight({super.key, required this.child, this.color = const Color(0x2910B981), this.radius = 320, this.borderRadius});
  final Widget child;
  final Color color;
  final double radius;
  final BorderRadius? borderRadius;
  @override
  State<Spotlight> createState() => _SpotlightState();
}

class _SpotlightState extends State<Spotlight> {
  Offset? _at;
  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return widget.child;
    final at = _at;
    return MouseRegion(
      onHover: (e) { if (e.kind == PointerDeviceKind.mouse) setState(() => _at = e.localPosition); },
      onExit: (_) => setState(() => _at = null),
      child: Stack(clipBehavior: Clip.none, children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: widget.borderRadius ?? BorderRadius.zero,
              child: AnimatedOpacity(
                opacity: at == null ? 0 : 1,
                duration: Motion.fast,
                child: at == null ? const SizedBox() : CustomPaint(painter: _SpotPainter(at, widget.color, widget.radius)),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _SpotPainter extends CustomPainter {
  _SpotPainter(this.at, this.color, this.radius);
  final Offset at;
  final Color color;
  final double radius;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)], stops: const [0, 0.6]).createShader(Rect.fromCircle(center: at, radius: radius));
    canvas.drawRect(Offset.zero & size, paint);
  }
  @override
  bool shouldRepaint(_SpotPainter old) => old.at != at || old.color != color || old.radius != radius;
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 7: icon morphing.

/// An icon that changes meaning: the old one turns out to +45° while the new one turns in from -45°, cross-fading
/// with a slight scale. Give each icon a distinct key (`ValueKey('menu')`, `ValueKey('close')`).
class MorphIcon extends StatelessWidget {
  const MorphIcon({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: Motion.of(context, Motion.base),
        switchInCurve: Motion.curve,
        switchOutCurve: Motion.curve,
        layoutBuilder: (current, previous) => Stack(alignment: Alignment.center, children: [...previous, ?current]),
        transitionBuilder: (child, animation) {
          final incoming = child.key == this.child.key;
          final turn = Tween<double>(begin: incoming ? -45 / 360 : 45 / 360, end: 0).animate(animation);
          return FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.8, end: 1).animate(animation),
              child: RotationTransition(turns: turn, child: child),
            ),
          );
        },
        child: child,
      );
}

/// Rule 7 for a chevron: closed and open morph into each other. [child] is the closed (downward) icon.
class MorphChevron extends StatelessWidget {
  const MorphChevron({super.key, required this.open, required this.child});
  final bool open;
  final Widget child;
  @override
  Widget build(BuildContext context) => MorphIcon(child: RotatedBox(key: ValueKey(open), quarterTurns: open ? 2 : 0, child: child));
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 8: expanding buttons.

/// An icon button whose label appears only when someone needs it: on hover and on keyboard focus it widens and
/// the label fades in. The label is always its accessible name and its tooltip on touch.
class ExpandingIconButton extends StatefulWidget {
  const ExpandingIconButton({super.key, required this.icon, required this.label, required this.onTap, this.decoration, this.labelStyle, this.height = 44});
  final Widget icon;
  final String label;
  final VoidCallback? onTap;
  final Decoration? decoration;
  final TextStyle? labelStyle;
  final double height;
  @override
  State<ExpandingIconButton> createState() => _ExpandingIconButtonState();
}

class _ExpandingIconButtonState extends State<ExpandingIconButton> {
  bool _hover = false;
  bool _focus = false;
  @override
  Widget build(BuildContext context) {
    final open = _hover || (_focus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional);
    final d = Motion.of(context, Motion.fast);
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: Tooltip(
        message: widget.label,
        triggerMode: TooltipTriggerMode.longPress,
        child: FocusableActionDetector(
          enabled: widget.onTap != null,
          onShowHoverHighlight: (v) => setState(() => _hover = v),
          onShowFocusHighlight: (v) => setState(() => _focus = v),
          actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) { widget.onTap?.call(); return null; })},
          mouseCursor: SystemMouseCursors.click,
          child: PressScale(
            enabled: widget.onTap != null,
            child: GestureDetector(
              onTap: widget.onTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                height: widget.height,
                constraints: BoxConstraints(minWidth: widget.height),
                padding: const EdgeInsets.symmetric(horizontal: 11),
                decoration: widget.decoration,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  widget.icon,
                  AnimatedSize(
                    // Opening is slower and eases in, so the label is seen growing; closing stays quick.
                    duration: open ? Motion.of(context, const Duration(milliseconds: 450)) : d,
                    curve: open ? Curves.easeInOutCubic : Motion.curve,
                    child: AnimatedOpacity(
                      opacity: open ? 1 : 0,
                      duration: open ? Motion.of(context, const Duration(milliseconds: 450)) : d,
                      child: open
                          ? Padding(padding: const EdgeInsets.only(left: 8), child: Text(widget.label, maxLines: 1, softWrap: false, style: widget.labelStyle ?? PaType.text(14, weight: FontWeight.w600)))
                          : const SizedBox.shrink(),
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
}

/// The icon cell of an icon button: on mouse hover and keyboard focus the button widens and [label] fades in
/// (rule 8). On touch it stays an icon, with the label as a long-press tooltip.
class RevealLabel extends StatefulWidget {
  const RevealLabel({super.key, required this.icon, required this.label, required this.size, this.onTap, this.color, this.widen = false});
  final Widget icon;
  final String? label;
  final double size;
  final VoidCallback? onTap;
  final Color? color;
  /// Widens to show its label (an edit pen with room beside it). Otherwise the label is a tooltip over the page, so
  /// nothing next to the button moves.
  final bool widen;
  @override
  State<RevealLabel> createState() => _RevealLabelState();
}

class _RevealLabelState extends State<RevealLabel> {
  bool _hover = false;
  bool _focus = false;
  @override
  Widget build(BuildContext context) {
    final cell = SizedBox(width: widget.size, height: widget.size, child: Center(child: widget.icon));
    final label = widget.label;
    if (label == null || widget.onTap == null) return cell;
    final open = widget.widen && (_hover || (_focus && FocusManager.instance.highlightMode == FocusHighlightMode.traditional));
    final d = Motion.of(context, Motion.fast);
    return Tooltip(
      message: label,
      triggerMode: TooltipTriggerMode.longPress,
      excludeFromSemantics: true,
      child: FocusableActionDetector(
        onShowFocusHighlight: (v) => setState(() => _focus = v),
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) { widget.onTap?.call(); return null; })},
        child: MouseRegion(
          onEnter: (e) { if (e.kind == PointerDeviceKind.mouse) setState(() => _hover = true); },
          onExit: (_) => setState(() => _hover = false),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            cell,
            Flexible(child: AnimatedSize(
              duration: open ? Motion.of(context, const Duration(milliseconds: 450)) : d,
              curve: open ? Curves.easeInOutCubic : Motion.curve,
              alignment: Alignment.centerLeft,
              child: open
                  ? Padding(padding: const EdgeInsets.only(right: 12), child: ExcludeSemantics(child: Text(label,
                      maxLines: 1, softWrap: false, overflow: TextOverflow.clip, style: PaType.text(13, weight: FontWeight.w600, color: widget.color))))
                  : const SizedBox.shrink(),
            )),
          ]),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 9: slide direction.

Widget _directional(Animation<double> animation, Widget child, double from) {
  final curved = CurvedAnimation(parent: animation, curve: Motion.curve, reverseCurve: Motion.curve.flipped);
  return FadeTransition(
    opacity: curved,
    child: SlideTransition(position: Tween<Offset>(begin: Offset(from, 0), end: Offset.zero).animate(curved), child: child),
  );
}

/// A go_router page that slides in from the right when [forward] (a later tab, the next step), from the left
/// when going back.
Page<void> directionalPage({required LocalKey key, required Widget child, required bool forward}) => CustomTransitionPage<void>(
      key: key,
      child: child,
      transitionDuration: Motion.base,
      reverseTransitionDuration: Motion.base,
      transitionsBuilder: (context, animation, _, child) =>
          Motion.reduced(context) ? FadeTransition(opacity: animation, child: child) : _directional(animation, child, forward ? 0.3 : -0.3),
    );

/// In-page views (steps, panels) that slide in the direction of travel: a higher [index] comes in from the
/// right, a lower one from the left. The new view enters at once, even while the old one leaves.
class DirectionalSwitcher extends StatefulWidget {
  const DirectionalSwitcher({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  State<DirectionalSwitcher> createState() => _DirectionalSwitcherState();
}

class _HorizontalSlideClipper extends CustomClipper<Rect> {
  const _HorizontalSlideClipper();
  @override
  Rect getClip(Size size) => Rect.fromLTRB(-16, -48, size.width + 16, size.height + 64);
  @override
  bool shouldReclip(_HorizontalSlideClipper old) => false;
}

class _DirectionalSwitcherState extends State<DirectionalSwitcher> {
  int _direction = 1;
  bool _animating = false;
  Timer? _settle;

  @override
  void didUpdateWidget(DirectionalSwitcher old) {
    super.didUpdateWidget(old);
    if (widget.index != old.index) {
      _direction = widget.index > old.index ? 1 : -1;
      _settle?.cancel();
      final d = Motion.of(context, Motion.base);
      if (Motion.reduced(context)) {
        _animating = false;
      } else {
        _animating = true;
        _settle = Timer(d + const Duration(milliseconds: 40), () {
          if (mounted) setState(() => _animating = false);
        });
      }
    }
  }

  @override
  void dispose() {
    _settle?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRect(
        clipBehavior: _animating ? Clip.hardEdge : Clip.none,
        clipper: _animating ? const _HorizontalSlideClipper() : null,
        child: AnimatedSwitcher(
          duration: Motion.of(context, Motion.base),
          layoutBuilder: (current, previous) => Stack(alignment: Alignment.topCenter, fit: StackFit.passthrough, clipBehavior: Clip.none, children: [...previous, ?current]),
          transitionBuilder: (child, animation) {
            final incoming = child.key == ValueKey(widget.index);
            // The incoming view comes from the side of travel; the outgoing one leaves to the other side.
            final from = (incoming ? 0.3 : -0.3) * _direction;
            return _directional(animation, child, from);
          },
          child: KeyedSubtree(key: ValueKey(widget.index), child: widget.child),
        ),
      );
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 10 and 13: animated sorting and animated undo.

/// A column of keyed rows: when the order changes every row moves from its old place to the new one; a row that
/// leaves collapses and fades, and a row that comes back (undo) grows into the same spot.
class AnimatedReorderList<T> extends StatefulWidget {
  const AnimatedReorderList({super.key, required this.items, required this.keyOf, required this.itemBuilder, this.spacing = 0, this.separator});
  final List<T> items;
  final Object Function(T item) keyOf;
  final Widget Function(BuildContext context, T item) itemBuilder;
  final double spacing;
  final Widget? separator;
  @override
  State<AnimatedReorderList<T>> createState() => _AnimatedReorderListState<T>();
}

class _AnimatedReorderListState<T> extends State<AnimatedReorderList<T>> {
  final _keys = <Object, GlobalKey>{};
  final _offsets = <Object, double>{};
  Map<Object, double> _before = {};
  List<T> _leaving = [];
  final _leavingIndex = <Object, int>{};
  bool _first = true;

  GlobalKey _keyFor(Object k) => _keys.putIfAbsent(k, GlobalKey.new);

  Map<Object, double> _positions() {
    final out = <Object, double>{};
    final self = context.findRenderObject() as RenderBox?;
    if (self == null) return out;
    for (final e in _keys.entries) {
      final box = e.value.currentContext?.findRenderObject() as RenderBox?;
      if (box != null && box.attached && box.hasSize) out[e.key] = box.localToGlobal(Offset.zero, ancestor: self).dy;
    }
    return out;
  }

  @override
  void didUpdateWidget(AnimatedReorderList<T> old) {
    super.didUpdateWidget(old);
    _before = _positions();
    final now = {for (final i in widget.items) widget.keyOf(i)};
    for (var i = 0; i < old.items.length; i++) {
      final item = old.items[i];
      final k = widget.keyOf(item);
      if (!now.contains(k) && !_leaving.any((l) => widget.keyOf(l) == k)) {
        _leaving = [..._leaving, item];
        _leavingIndex[k] = i;
      }
    }
    _leaving = _leaving.where((l) => !now.contains(widget.keyOf(l))).toList();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || Motion.reduced(context)) return;
      final after = _positions();
      var changed = false;
      for (final e in after.entries) {
        final was = _before[e.key];
        if (was != null && (was - e.value).abs() > 0.5) {
          _offsets[e.key] = was - e.value;
          changed = true;
        }
      }
      if (changed) {
        setState(() {});
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) setState(_offsets.clear); });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    final rows = <(T, bool)>[for (final i in widget.items) (i, true)];
    for (final l in _leaving) {
      final at = (_leavingIndex[widget.keyOf(l)] ?? rows.length).clamp(0, rows.length);
      rows.insert(at, (l, false));
    }
    final children = <Widget>[];
    for (var i = 0; i < rows.length; i++) {
      final (item, present) = rows[i];
      final k = widget.keyOf(item);
      final offset = _offsets[k] ?? 0;
      children.add(KeyedSubtree(
        key: ValueKey(k),
        child: _Presence(
          present: present,
          appear: !_first,
          onGone: () => setState(() { _leaving = _leaving.where((l) => widget.keyOf(l) != k).toList(); _leavingIndex.remove(k); }),
          child: TweenAnimationBuilder<double>(
            tween: Tween(end: offset),
            duration: reduced || offset != 0 ? Duration.zero : Motion.base,
            curve: Motion.curve,
            builder: (_, dy, child) => Transform.translate(offset: Offset(0, dy), child: child),
            child: KeyedSubtree(key: _keyFor(k), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
              if (i > 0 && widget.separator != null) widget.separator!,
              if (i > 0 && widget.spacing > 0) SizedBox(height: widget.spacing),
              widget.itemBuilder(context, item),
            ])),
          ),
        ),
      ));
    }
    _first = false;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children);
  }
}

/// Grows in when it appears, collapses and fades when [present] turns false, then reports [onGone].
class _Presence extends StatefulWidget {
  const _Presence({required this.present, required this.child, required this.onGone, this.appear = true});
  final bool present, appear;
  final Widget child;
  final VoidCallback onGone;
  @override
  State<_Presence> createState() => _PresenceState();
}

class _PresenceState extends State<_Presence> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: Motion.base, value: widget.appear ? 0 : 1);

  @override
  void initState() {
    super.initState();
    _c.forward();
    _c.addStatusListener((s) { if (s == AnimationStatus.dismissed && !widget.present) widget.onGone(); });
  }

  @override
  void didUpdateWidget(_Presence old) {
    super.didUpdateWidget(old);
    if (widget.present != old.present) widget.present ? _c.forward() : _c.reverse();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) {
      if (!widget.present) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) widget.onGone(); });
      return widget.present ? widget.child : const SizedBox.shrink();
    }
    final curved = CurvedAnimation(parent: _c, curve: Motion.curve);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) => ClipRect(
        clipBehavior: _c.isCompleted ? Clip.none : Clip.hardEdge,
        clipper: _c.isCompleted ? null : const _VerticalExpandClipper(),
        child: Align(alignment: Alignment.topCenter, heightFactor: _c.isCompleted ? 1 : curved.value, child: child),
      ),
      child: FadeTransition(opacity: curved, child: ScaleTransition(scale: Tween<double>(begin: 0.96, end: 1).animate(curved), child: widget.child)),
    );
  }
}

// ---------------------------------------------------------------------------------------------------------------
// Rule 11: drag and drop.

/// The dragged row of a `ReorderableListView` lifts a little; the other rows already move out of its way while
/// it is dragged (Flutter does that), so use this as its `proxyDecorator`.
Widget reorderProxyDecorator(Widget child, int index, Animation<double> animation) => AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = Curves.easeOut.transform(animation.value);
        return Transform.scale(
          scale: 1 + 0.02 * t,
          child: Material(
            color: Colors.transparent,
            elevation: 0,
            child: DecoratedBox(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: Color.fromRGBO(30, 64, 175, 0.35 * t), blurRadius: 32, spreadRadius: -14, offset: const Offset(0, 16))]),
              child: child,
            ),
          ),
        );
      },
      child: child,
    );

// ---------------------------------------------------------------------------------------------------------------
// Rule 13: animated undo.

/// Deletes with an undo window. `remove` hides the item at once (an [AnimatedReorderList] collapses it) and shows
/// a snack bar with "Anulează"; undo brings it back into the same spot, because the list is only filtered. The
/// request [commit] runs when the window closes, or when [flush] is called (the screen is left).
class UndoableDelete<K> extends ChangeNotifier {
  UndoableDelete({this.undoLabel = 'Anulează'});
  final String undoLabel;
  final _hidden = <K>{};
  final _pending = <K, (Timer, Future<void> Function())>{};
  final _bars = <K, OverlayEntry>{};
  final _restores = <K, VoidCallback>{};
  bool _gone = false;

  void _closeBar(K key) => _bars.remove(key)?.remove();

  bool isHidden(K key) => _hidden.contains(key);
  List<T> visible<T>(Iterable<T> items, K Function(T) keyOf) => items.where((i) => !_hidden.contains(keyOf(i))).toList();

  void remove(BuildContext context, K key, {required String message, required Future<void> Function() commit, void Function(Object error)? onError, String? undoLabel, VoidCallback? restore, bool releaseOnCommit = false}) {
    if (_pending.containsKey(key)) return;
    if (restore != null) _restores[key] = restore;
    _hidden.add(key);
    notifyListeners();
    final messenger = ScaffoldMessenger.maybeOf(context);
    Future<void> run() async {
      final entry = _pending.remove(key);
      if (entry == null) return;
      entry.$1.cancel();
      _closeBar(key);
      _restores.remove(key);
      try {
        await commit();
        if (releaseOnCommit) {
          _hidden.remove(key);
          if (!_gone) notifyListeners();
        }
      } catch (e) {
        _hidden.remove(key);
        if (!_gone) notifyListeners();
        onError?.call(e);
      }
    }
    _pending[key] = (Timer(Motion.undoWindow, run), run);
    // A snack bar sits on the page, under a sheet or dialog: there the undo bar goes on the root overlay.
    if (ModalRoute.of(context) is PopupRoute) {
      final bar = OverlayEntry(builder: (context) => Positioned(left: 16, right: 16, bottom: 24 + MediaQuery.viewPaddingOf(context).bottom, child: Material(
        color: const Color(0xFF0B1F4D), borderRadius: BorderRadius.circular(999), elevation: 6,
        child: Padding(padding: const EdgeInsets.only(left: 20, right: 8), child: Row(children: [
          Expanded(child: Text(message, style: const TextStyle(color: Colors.white, fontSize: 14))),
          TextButton(onPressed: () => undo(key), child: Text(undoLabel ?? this.undoLabel, style: const TextStyle(color: Color(0xFFA7F3D0), fontWeight: FontWeight.w700))),
        ])),
      )));
      _bars[key] = bar;
      Overlay.of(context, rootOverlay: true).insert(bar);
      return;
    }
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text(message),
      behavior: SnackBarBehavior.floating,
      duration: Motion.undoWindow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
      backgroundColor: const Color(0xFF0B1F4D),
      action: SnackBarAction(label: undoLabel ?? this.undoLabel, textColor: const Color(0xFFA7F3D0), onPressed: () => undo(key)),
    ));
  }

  void undo(K key) {
    final entry = _pending.remove(key);
    if (entry == null) return;
    entry.$1.cancel();
    _closeBar(key);
    _hidden.remove(key);
    _restores.remove(key)?.call();
    notifyListeners();
  }

  /// Sends every pending delete now (call from `dispose`).
  void flush() {
    for (final entry in _pending.values.toList()) {
      entry.$2();
    }
  }

  @override
  void dispose() {
    _gone = true;
    flush();
    super.dispose();
  }
}

/// Gives a screen without state of its own an [UndoableDelete]; leaving it sends the pending deletes.
class UndoScope extends StatefulWidget {
  const UndoScope({super.key, required this.builder});
  final Widget Function(BuildContext context, UndoableDelete<Object> undo) builder;
  @override
  State<UndoScope> createState() => _UndoScopeState();
}

class _UndoScopeState extends State<UndoScope> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _undo);
}
