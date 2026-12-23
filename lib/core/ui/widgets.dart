import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import '../api/api.dart';
import 'pa_icon.dart';
import 'motion.dart';

// One widget per component class of paper-app.css. Sizes, radii, colours and states are the CSS ones;
// the class each widget mirrors is named in its doc comment.

/// Press feedback (micro-ui rule 1): every pressable control sinks to [Motion.pressScale] while pressed and springs
/// back on release. Any [scale] other than 1 means "press"; 1 turns the feedback off for wrappers that press inside.
class PaPressable extends StatefulWidget {
  const PaPressable({super.key, required this.child, this.onTap, this.scale = Motion.pressScale, this.enabled = true, this.semanticLabel, this.button = true});
  final Widget child;
  final VoidCallback? onTap;
  final double scale;
  final bool enabled;
  final String? semanticLabel;
  final bool button;
  @override
  State<PaPressable> createState() => _PaPressableState();
}

class _PaPressableState extends State<PaPressable> {
  bool _down = false;
  int? _pointer;
  Offset? _downPos;

  void _release() {
    _pointer = null;
    _downPos = null;
    if (_down && mounted) setState(() => _down = false);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && widget.onTap != null;
    final animateScale = widget.scale != 1 && !MediaQuery.disableAnimationsOf(context);
    Widget content = animateScale
        ? AnimatedScale(
            scale: _down ? Motion.pressScale : 1,
            duration: _down ? Motion.pressDown : Motion.pressUp,
            curve: _down ? Curves.easeOut : Curves.easeOutBack,
            child: widget.child,
          )
        : widget.child;
    // Like aria-label: the given label replaces the text inside, or a screen reader says it twice.
    if (widget.semanticLabel != null) content = ExcludeSemantics(child: content);
    if (active && animateScale) {
      // Drive press scale straight from pointer events so buttons inside ScrollViews press
      // immediately on touch and never play a delayed double-bounce after finger lift.
      content = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (e) {
          if (_pointer != null) return;
          _pointer = e.pointer;
          _downPos = e.position;
          if (!_down) setState(() => _down = true);
        },
        onPointerMove: (e) {
          if (e.pointer == _pointer && _downPos != null && (e.position - _downPos!).distance > 10) {
            _release();
          }
        },
        onPointerUp: (e) { if (e.pointer == _pointer) _release(); },
        onPointerCancel: (e) { if (e.pointer == _pointer) _release(); },
        child: content,
      );
    }
    return Semantics(
      button: widget.button,
      enabled: active,
      label: widget.semanticLabel,
      child: MouseRegion(
        cursor: active ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: active ? () { _release(); HapticFeedback.selectionClick(); widget.onTap!(); } : null,
          child: content,
        ),
      ),
    );
  }
}

/// `.card` (radius 22, white, --shadow); `pad` adds `.card.pad` (16).
class PaCard extends StatelessWidget {
  const PaCard({super.key, required this.child, this.padding, this.pad = false, this.onTap, this.color = Colors.white, this.radius = 22, this.textColor = Pa.foreground});
  final Widget child;
  /// `.card` sets --foreground; cards that set their own colour (.hcard, .fycard, .evc) pass Pa.ink.
  final Color textColor;
  final EdgeInsetsGeometry? padding;
  final bool pad;
  final VoidCallback? onTap;
  final Color color;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding ?? (pad ? const EdgeInsets.all(16) : null),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), boxShadow: Pa.shadow),
      child: DefaultTextStyle.merge(style: TextStyle(color: textColor), child: child),
    );
    return onTap == null ? card : PaPressable(onTap: onTap, child: card);
  }
}

enum PaBtnKind { blue, soft, white, em, red, ghost, secondary }

/// `ui` is the web's `.ui-button` (44 tall, 20 side padding, 14/20); the others are the older `.btn` sizes.
enum PaBtnSize { sm, md, lg, ui }

/// `.btn` with `.btn-blue/-soft/-white/-em/-red/-ghost`, `.sm` (38) / default (46) / `.lg` (50), `.block`.
class PaButton extends StatelessWidget {
  const PaButton(this.label, {super.key, this.onTap, this.kind = PaBtnKind.blue, this.size = PaBtnSize.md, this.icon, this.block = false, this.busy = false, this.trailingIcon, this.trailing, this.padX, this.iconSize = 18, this.iconGap = 8});
  final double iconSize, iconGap;
  final String label;
  /// A widget after the label, `.btn .count` (a badge) for instance; spaced by the button's 8px gap.
  final Widget? trailing;
  /// Side padding; the CSS one (18, `.sm` 14) unless a tight cell (a three-column grid) needs less.
  final double? padX;
  final VoidCallback? onTap;
  final PaBtnKind kind;
  final PaBtnSize size;
  final String? icon;
  final String? trailingIcon;
  final bool block;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final h = switch (size) { PaBtnSize.sm => 38.0, PaBtnSize.md => 46.0, PaBtnSize.lg => 50.0, PaBtnSize.ui => 44.0 };
    final padX = this.padX ?? (size == PaBtnSize.sm ? 14.0 : size == PaBtnSize.ui ? 20.0 : 18.0);
    final fs = size == PaBtnSize.sm ? 13.0 : 14.0;
    final (Color? bg, Gradient? grad, Color fg, List<BoxShadow>? shadow, BoxBorder? border) = switch (kind) {
      // nx-theme `.ui-button-primary` (the .pa rule only changes its background): a 1px b600 ring, 0 10px 28px -8px b600 at 65%.
      PaBtnKind.blue when size == PaBtnSize.ui => (null, Pa.brandGradient, Colors.white, const [BoxShadow(color: Color(0x802563EB), spreadRadius: 1), BoxShadow(color: Color(0xA62563EB), blurRadius: 28, spreadRadius: -8, offset: Offset(0, 10))], null),
      PaBtnKind.blue => (null, Pa.brandGradient, Colors.white, const [BoxShadow(color: Color(0xB32563EB), blurRadius: 24, spreadRadius: -12, offset: Offset(0, 12))], null),
      PaBtnKind.soft => (Pa.b50, null, Pa.b700, null, null),
      PaBtnKind.white => (Colors.white, null, Pa.b700, Pa.shadow, null),
      PaBtnKind.em => (null, Pa.emeraldGradient, Colors.white, null, null),
      PaBtnKind.red => (Pa.dangerBg, null, Pa.danger, null, null),
      PaBtnKind.ghost => (Colors.white, null, Pa.b800, null, Border.all(color: Pa.b100)),
      // .ui-button-secondary: white, 1px slate-200, ink text, a 4% hairline shadow.
      PaBtnKind.secondary => (Colors.white, null, const Color(0xFF0F172A), const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))], Border.all(color: const Color(0xFFE2E8F0))),
    };
    final enabled = onTap != null && !busy;
    return Opacity(
      opacity: enabled || busy ? 1 : 0.55,
      child: PaPressable(
        onTap: enabled ? onTap : null,
        semanticLabel: label,
        child: Container(
          height: h,
          width: block ? double.infinity : null,
          padding: EdgeInsets.symmetric(horizontal: padX),
          decoration: BoxDecoration(color: bg, gradient: grad, borderRadius: BorderRadius.circular(999), boxShadow: shadow, border: border),
          child: Row(mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (busy) ...[SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg)), const SizedBox(width: 8)]
            else if (icon != null) ...[MorphIcon(child: PaIcon(icon!, key: ValueKey(icon), size: iconSize, color: fg)), SizedBox(width: iconGap)],
            Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(fs, weight: FontWeight.w600, color: fg, height: size == PaBtnSize.ui ? 20 / 14 : 1))), // `.ui-button` is text-sm: a 20px line
            if (trailingIcon != null) ...[SizedBox(width: iconGap), PaIcon(trailingIcon!, size: iconSize, color: fg)],
            if (trailing != null) ...[SizedBox(width: iconGap), trailing!],
          ]),
        ),
      ),
    );
  }
}

/// `.btn-link`: text-only action (13, 600, b700).
class PaLinkButton extends StatelessWidget {
  const PaLinkButton(this.label, {super.key, this.onTap, this.color = Pa.b700, this.size = 13, this.link = false, this.textAlign});
  final TextAlign? textAlign;
  final String label;
  /// An `<a class="btn-link">` (a Link), not a `<button>`: a block 36px tall whose text sits at its top.
  final bool link;
  final VoidCallback? onTap;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap,
        semanticLabel: label,
        // A <button> centres its label in the 36px min-height; a link (a block) leaves it at the top.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 36),
          child: Align(alignment: link ? Alignment.topCenter : Alignment.center, widthFactor: 1, heightFactor: 1, child: Text(label, textAlign: textAlign, style: PaType.text(size, weight: FontWeight.w600, color: color, height: PaType.normalGeist))),
        ),
      );
}

/// `.iconbtn` (44, radius 14, white + shadow), `.flat` (b50, no shadow), `.sm` (38, radius 12); `dot` = unread.
class PaIconButton extends StatelessWidget {
  const PaIconButton(this.icon, {super.key, this.onTap, this.flat = false, this.small = false, this.dot = false, this.label, this.color = Pa.ink, this.background, this.iconSize = 22, this.fill = false});
  final String icon;
  /// `<PaIcon size>` inside the button (22 unless the markup sets one) and its `fill: currentColor`.
  final double iconSize;
  final bool fill;
  final VoidCallback? onTap;
  final bool flat, small, dot;
  final String? label;
  final Color color;
  final Color? background;
  @override
  Widget build(BuildContext context) {
    final s = small ? 38.0 : 44.0;
    return PaPressable(
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        height: s,
        constraints: BoxConstraints(minWidth: s),
        decoration: BoxDecoration(color: background ?? (flat ? Pa.b50 : Colors.white), borderRadius: BorderRadius.circular(small ? 12 : 14), boxShadow: flat || background != null ? null : Pa.shadow),
        child: Stack(children: [
          RevealLabel(label: label, size: s, onTap: onTap, color: color, icon: MorphIcon(child: PaIcon(icon, key: ValueKey('$icon-$fill'), size: iconSize, color: color, fill: fill))),
          if (dot) const Positioned(top: 9, right: 10, child: PaDot()),
        ]),
      ),
    );
  }
}

/// `.dot`: 9px b600 with a 2px white ring.
class PaDot extends StatelessWidget {
  const PaDot({super.key});
  @override
  Widget build(BuildContext context) => Container(width: 9, height: 9,
      decoration: BoxDecoration(color: Pa.b600, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2)));
}

enum PaStTone { info, ok, isNew, off, warn, bad }

/// `.st` status pill: 12/700, radius 8, padding 4x9.
class PaStatus extends StatelessWidget {
  const PaStatus(this.label, {super.key, this.tone = PaStTone.info, this.counting = false});
  final String label;
  /// The label carries points or a place, which count to their value (rule 3). Not for dates.
  final bool counting;
  final PaStTone tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PaStTone.info => (Pa.b50, Pa.b700),
      PaStTone.ok => (Pa.e100, Pa.e700),
      PaStTone.isNew => (Pa.b600, Colors.white),
      PaStTone.off => (Pa.b50, Pa.soft),
      PaStTone.warn => (Pa.a50, Pa.a700),
      PaStTone.bad => (Pa.dangerBg, Pa.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: counting
          ? AnimatedNumberText(label, style: PaType.text(12, weight: FontWeight.w700, color: fg))
          : Text(label, style: PaType.text(12, weight: FontWeight.w700, color: fg)),
    );
  }
}

enum PaTagKind { brand, ok, plain, credit, white }

/// `.tag`: 12/600 pill, blue-to-emerald tint (`.ok`, `.plain`, `.cr`, `.wht` variants).
class PaTag extends StatelessWidget {
  const PaTag(this.label, {super.key, this.kind = PaTagKind.brand, this.icon});
  final String label;
  final PaTagKind kind;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    final (Color? bg, Gradient? grad, Color fg) = switch (kind) {
      PaTagKind.brand => (null, Pa.tagGradient, Pa.b800),
      PaTagKind.ok => (null, const LinearGradient(colors: [Pa.e100, Color(0xFFCCFBEF)]), Pa.e700),
      PaTagKind.plain => (Pa.b50, null, Pa.b700),
      PaTagKind.credit => (Pa.a50, null, const Color(0xFF92400E)),
      PaTagKind.white => (const Color(0x29FFFFFF), null, Colors.white),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, gradient: grad, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[PaIcon(icon!, size: 14, color: fg), const SizedBox(width: 5)],
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, weight: FontWeight.w600, color: fg))),
      ]),
    );
  }
}

/// `.seg` segmented control: b50 track (radius 16, padding 4, gap 4), sliding white pill thumb.
class PaSegmented extends StatelessWidget {
  const PaSegmented({super.key, required this.items, required this.index, required this.onChanged, this.mini = false, this.counting = false});
  final List<String> items;
  /// The labels carry counts, which count to their new value (rule 3).
  final bool counting;
  final int index;
  final ValueChanged<int> onChanged;
  final bool mini;
  @override
  Widget build(BuildContext context) {
    final count = items.length;
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
      child: LayoutBuilder(
        builder: (context, c) {
          const gap = 4.0;
          final slotW = count > 0 ? (c.maxWidth - gap * (count - 1)) / count : 0.0;
          final active = count > 0 ? index.clamp(0, count - 1) : 0;
          return Stack(
            children: [
              if (count > 0 && slotW > 0)
                AnimatedPositioned(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.curve,
                  left: active * (slotW + gap),
                  top: 0,
                  bottom: 0,
                  width: slotW,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(mini ? 10 : 12),
                      boxShadow: const [BoxShadow(color: Color(0x1A172B63), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              Row(children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  Expanded(child: Semantics(
                    selected: i == index,
                    child: PaPressable(
                      onTap: () { if (i != index) onChanged(i); },
                      semanticLabel: items[i],
                      child: Container(
                        constraints: BoxConstraints(minHeight: mini ? 32 : 42),
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        alignment: Alignment.center,
                        child: mini
                            ? FittedBox(fit: BoxFit.scaleDown, child: AnimatedDefaultTextStyle(
                                duration: Duration(milliseconds: reduced ? 0 : 180),
                                style: PaType.text(12, weight: FontWeight.w600, color: i == index ? Pa.b800 : Pa.soft, height: PaType.normalGeist),
                                child: Text(items[i], maxLines: 1, softWrap: false, textAlign: TextAlign.center)))
                            : AnimatedDefaultTextStyle(
                                duration: Duration(milliseconds: reduced ? 0 : 180),
                                style: PaType.text(13.5, weight: FontWeight.w600, color: i == index ? Pa.b800 : Pa.soft, height: PaType.normalGeist),
                                child: counting ? AnimatedNumberText(items[i], textAlign: TextAlign.center) : Text(items[i], textAlign: TextAlign.center)),
                      ),
                    ),
                  )),
                ],
              ]),
            ],
          );
        },
      ),
    );
  }
}

/// `.chip`: 40 tall white pill with a b100 border, 14/600 b800; pressed = brand gradient, white text.
class PaChip extends StatelessWidget {
  const PaChip(this.label, {super.key, this.selected = false, this.onTap, this.icon});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final String? icon;
  static const _whiteChipGrad = LinearGradient(
    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100),
    colors: [Colors.white, Colors.white, Colors.white], stops: [0, 0.55, 1],
  );
  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        child: PaPressable(
          onTap: onTap,
          scale: 0.96,
          semanticLabel: label,
          child: AnimatedContainer(
            duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180),
            curve: Curves.easeOut,
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              gradient: selected ? Pa.chipGradient : _whiteChipGrad,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? Colors.transparent : Pa.b100),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[PaIcon(icon!, size: 16, color: selected ? Colors.white : Pa.b800), const SizedBox(width: 6)],
              Text(label, style: PaType.text(14, weight: FontWeight.w600, color: selected ? Colors.white : Pa.b800, height: 1)),
            ]),
          ),
        ),
      );
}

/// `.tile` (min 70, radius 16, white + shadow; pressed = b600 border on b50): a number over a label.
class PaTile extends StatelessWidget {
  const PaTile({super.key, required this.value, required this.label, this.selected = false, this.onTap, this.valueColor});
  final String value, label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? valueColor;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap,
        scale: 0.96,
        child: Container(
          constraints: const BoxConstraints(minHeight: 70),
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: selected ? Pa.b50 : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? Pa.b600 : Colors.transparent, width: cssBorder(context, 1.5)),
            boxShadow: Pa.shadow,
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedNumberText(value, style: PaType.disp(24, height: 1, color: valueColor ?? Pa.ink, tracking: 0)),
            const SizedBox(height: 2),
            Text(label, style: PaType.text(11.5, weight: FontWeight.w600, color: Pa.muted, height: 1.2)),
          ]),
        ),
      );
}

/// `.kpis` / `.kpi`: three centred numbers on b50 (radius 14).
class PaKpis extends StatelessWidget {
  const PaKpis({super.key, required this.items, this.start = false});
  final List<(String, String)> items;
  /// `.cvstats`: the same cells, text from the left (no `.kpis` centring).
  final bool start;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
              AnimatedNumberText(items[i].$1, style: PaType.disp(22, height: 1, color: Pa.b700, tracking: 0)),
              const SizedBox(height: 3),
              Text(items[i].$2, textAlign: start ? TextAlign.start : TextAlign.center, style: PaType.text(11.5, color: Pa.muted)),
            ]),
          )),
        ],
      ]);
}

enum PaIcoTone { blue, em, amber, white }

/// `.ico`: 40 square, radius 13, b50 / b700 (`.em` e50/e600, `.am`, `.wht`).
class PaIco extends StatelessWidget {
  const PaIco(this.icon, {super.key, this.tone = PaIcoTone.blue, this.size = 40});
  final String icon;
  final PaIcoTone tone;
  final double size;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PaIcoTone.blue => (Pa.b50, Pa.b700),
      PaIcoTone.em => (Pa.e50, Pa.e600),
      PaIcoTone.amber => (Pa.a50, Pa.a700),
      PaIcoTone.white => (const Color(0x29FFFFFF), Colors.white),
    };
    return Container(width: size, height: size, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
        child: Center(child: PaIcon(icon, size: 20, color: fg)));
  }
}

/// A picture of a person or an organization, as UserAvatar loads it on the site: the thumbnail, then the
/// original if the thumbnail fails, then [fallback] (the initials).
Widget avatarImage(String url, {double? size, Widget fallback = const SizedBox(), bool original = false}) {
  // `original: true` for a large picture, where the 256px thumbnail would look soft.
  final full = mediaUrl(url), thumb = original ? full : avatarThumbUrl(url);
  Widget load(String src, Widget Function() onError) =>
      Image.network(src, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => onError(),
          // On a slow connection the initials stand in until the picture arrives, not an empty circle.
          frameBuilder: (_, child, frame, sync) => sync || frame != null
              ? child
              : SizedBox(width: size, height: size, child: Center(child: fallback)));
  return load(thumb, () => thumb == full ? fallback : load(full, () => fallback));
}

/// `.av`: initials on b600 (display face, 800), or the photo; radius 14 unless round.
class PaAvatar extends StatelessWidget {
  const PaAvatar({super.key, required this.name, this.url, this.size = 44, this.radius, this.color = Pa.b600});
  final String name;
  final String? url;
  final double size;
  final double? radius;
  final Color color;
  static String initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2);
    final s = parts.map((p) => p.characters.first.toUpperCase()).join();
    return s.isEmpty ? 'C' : s;
  }
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius ?? 14),
        child: Container(
          width: size, height: size, color: color, alignment: Alignment.center,
          child: url != null && url!.isNotEmpty
              ? avatarImage(url!, size: size, fallback: Text(initials(name), style: PaType.av(size * 0.36)))
              : Text(initials(name), style: PaType.av(size * 0.36)),
        ),
      );
}

/// `.row`: a list row (min 60, padding 10x16, gap 12) with a leading widget, title, sub and trailing chevron.
class PaRow extends StatelessWidget {
  const PaRow({super.key, this.leading, required this.title, this.sub, this.trailing, this.onTap, this.chevron = true, this.titleMaxLines = 1, this.subBlock = false});
  /// `span.sub` with `display:block` (the settings rows): its own 13/18.2 lines, no clamp.
  final bool subBlock;
  final Widget? leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;
  final int titleMaxLines;
  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: DefaultTextStyle.merge(style: const TextStyle(color: Pa.ink), child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          // 15 x 1.3 = 19.5px and, for a block sub, 13 x 1.4 = 18.2px lines: CssText keeps them, Text rounds each line.
          CssText(title, maxLines: titleMaxLines, ellipsis: true, style: PaType.text(15, weight: FontWeight.w600, height: 1.3)),
          // `.row .grow > span.sub` is inline in a 16/24 block: its lines take the parent's 24px line box.
          if (sub != null && sub!.isNotEmpty && subBlock) CssText(sub!, style: PaType.sub)
          else if (sub != null && sub!.isNotEmpty) Text(sub!, maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.sub.copyWith(height: 24 / 13, leadingDistribution: TextLeadingDistribution.even)),
        ])),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!]
        else if (chevron && onTap != null) ...[const SizedBox(width: 12), const PaIcon('chevron', size: 20, color: Pa.b300)],
      ])),
    );
    return onTap == null ? row : PressScale(child: Material(color: Colors.transparent, child: InkWell(onTap: onTap, hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent, child: row)));
  }
}

/// `.card.clip` with rows separated by `.sep` (1px line, inset 16).
class PaList extends StatelessWidget {
  /// `snap` paints the card and its separators on whole device pixels, as Chrome does. It is opt-in: on some
  /// screens it measured worse against the React app (see mobile parity notes), so each screen is judged on its own.
  const PaList({super.key, required this.children, this.snap = false});
  final List<Widget> children;
  final bool snap;
  @override
  Widget build(BuildContext context) {
    const separator = Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line));
    final card = PaCard(
      child: Column(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) snap ? const PixelSnap(child: separator) : separator,
          children[i],
        ],
      ]),
    );
    return snap ? PixelSnap(child: card) : card;
  }
}

/// `.count`: b600 pill with a white number.
class PaCount extends StatelessWidget {
  const PaCount(this.n, {super.key});
  final int n;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 28), height: 28, padding: const EdgeInsets.symmetric(horizontal: 8), alignment: Alignment.center,
        decoration: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(999)),
        child: AnimatedNumber(n, style: PaType.text(13, weight: FontWeight.w700, color: Colors.white)),
      );
}

/// `.fill` progress bar (12, `.thin` 8): b50 track, blue-to-emerald fill that grows in (pa-grow).
class PaFill extends StatelessWidget {
  const PaFill(this.value, {super.key, this.thin = false, this.track = Pa.b50});
  final double value;
  final bool thin;
  final Color track;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(thin ? 999 : 6),
        child: Container(
          height: thin ? 8 : 12, color: track,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1)),
            duration: const Duration(milliseconds: 1100), curve: Pa.ease,
            builder: (_, v, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v,
                child: const DecoratedBox(decoration: BoxDecoration(gradient: Pa.fillGradient))),
          ),
        ),
      );
}

enum PaNoteTone { em, blue, amber, red }

/// `.note`: 13px text on e50 / b50 / amber-50, radius 14, padding 12x14.
class PaNote extends StatelessWidget {
  const PaNote(this.text, {super.key, this.tone = PaNoteTone.em, this.child, this.icon});
  final String? text;
  final PaNoteTone tone;
  final Widget? child;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PaNoteTone.em => (Pa.e50, Pa.e800),
      PaNoteTone.blue => (Pa.b50, Pa.b800),
      PaNoteTone.amber => (Pa.a50, Pa.a700),
      PaNoteTone.red => (Pa.dangerBg, Pa.danger),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
      child: DefaultTextStyle(
        style: PaType.text(13, color: fg, height: 1.45),
        child: child ?? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (icon != null) ...[PaIcon(icon!, size: 16, color: fg), const SizedBox(width: 6)],
          Expanded(child: CssText(text ?? '', style: PaType.text(13, color: fg, height: 1.45))),
        ]),
      ),
    );
  }
}

/// `.search`: 48 tall white field (radius 16, shadow) with the search icon.
class PaSearchField extends StatelessWidget {
  const PaSearchField({super.key, required this.hint, this.controller, this.onChanged, this.trailing});
  final String hint;
  /// A control at the end of the field, after the 8px gap (`.search .iconbtn`, a clear button).
  final Widget? trailing;
  final TextEditingController? controller;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: Pa.shadow),
        child: Row(children: [
          const PaIcon('search', size: 20, color: Pa.soft),
          const SizedBox(width: 8),
          Expanded(child: TextField(
            controller: controller, onChanged: onChanged,
            style: PaType.text(15, weight: FontWeight.w500, height: PaType.normalGeist),
            decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: hint, hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: PaType.normalGeist)),
          )),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
        ]),
      );
}

/// `.field` + `.ctl`: a 14/600 label over a 48 tall input (radius 14, b100 border, #fbfdff; focus b600 + 3px b100 ring).
class PaTextField extends StatelessWidget {
  const PaTextField({super.key, this.required = false, this.label, this.hint, this.controller, this.obscure = false, this.keyboard, this.maxLines = 1, this.onChanged, this.autofill, this.error, this.suffix, this.textInputAction, this.onSubmitted, this.enabled = true, this.maxLength, this.ownCounter = false});
  final String? label, hint, error;
  /// The form writes its own "used/limit" next to the field: no second one under it.
  final bool ownCounter;
  /// Must be filled: a red asterisk after the label.
  final bool required;
  final TextEditingController? controller;
  final bool obscure;
  final TextInputType? keyboard;
  final int maxLines;
  /// The most characters typed (the site's maxLength).
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofill;
  final Widget? suffix;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (label != null) ...[Text.rich(TextSpan(text: label!, style: PaType.text(14, weight: FontWeight.w600), children: [
        if (required) TextSpan(text: ' *', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFFDC2626))),
      ])), const SizedBox(height: 6)],
      TextField(
        controller: controller, obscureText: obscure, keyboardType: keyboard, maxLines: obscure ? 1 : maxLines,
        onChanged: onChanged, autofillHints: autofill, textInputAction: textInputAction, onSubmitted: onSubmitted, enabled: enabled,
        maxLength: maxLength, buildCounter: ownCounter ? paNoCounter : paCounter,
        style: PaType.text(15, weight: FontWeight.w500, height: maxLines > 1 ? 1.5 : PaType.normalGeist),
        decoration: InputDecoration(
          hintText: hint, hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: maxLines > 1 ? 1.5 : PaType.normalGeist),
          filled: true, fillColor: const Color(0xFFFBFDFF), isDense: true,
          // `.pa .ctl`: min-height 48, padding 12px 14px; `textarea.ctl`: min-height 100.
          constraints: BoxConstraints(minHeight: maxLines > 1 ? 100 : 48),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: b(Pa.b100), enabledBorder: b(Pa.b100), focusedBorder: b(Pa.b600, 1.5), disabledBorder: b(Pa.b100),
          errorText: error, errorStyle: PaType.text(12.5, color: Pa.danger), errorBorder: b(Pa.danger), focusedErrorBorder: b(Pa.danger, 1.5),
          suffixIcon: suffix,
        ),
      ),
    ]);
  }
}

/// `.switch`: 52x32 track (b200, on b600) with a 24 knob.
class PaSwitch extends StatelessWidget {
  const PaSwitch({super.key, required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  @override
  Widget build(BuildContext context) => Semantics(
        toggled: value, label: label,
        child: PaPressable(
          onTap: onChanged == null ? null : () => onChanged!(!value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200), width: 52, height: 32, padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: value ? Pa.b600 : Pa.b200, borderRadius: BorderRadius.circular(999)),
            child: AnimatedAlign(
              duration: const Duration(milliseconds: 250), curve: Pa.ease,
              alignment: value ? Alignment.centerRight : Alignment.centerLeft,
              child: Container(width: 24, height: 24, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle,
                  boxShadow: [BoxShadow(color: Color(0x40132A63), blurRadius: 4, offset: Offset(0, 2))])),
            ),
          ),
        ),
      );
}

/// `.skel`: crisp diagonal shimmering placeholder (#E3ECFA -> #F8FBFF -> #E3ECFA, 1.3s).
class PaSkeleton extends StatefulWidget {
  const PaSkeleton({super.key, this.height = 120, this.radius = 22, this.width});
  final double height, radius;
  final double? width;
  @override
  State<PaSkeleton> createState() => _PaSkeletonState();
}

class _PaSkeletonState extends State<PaSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1300));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run = !MediaQuery.disableAnimationsOf(context) && TickerMode.valuesOf(context).enabled;
    if (run && !_c.isAnimating) {
      _c.repeat();
    } else if (!run && _c.isAnimating) {
      _c.stop();
    }
  }
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      return Container(
        height: widget.height, width: widget.width,
        decoration: BoxDecoration(color: const Color(0xFFE3ECFA), borderRadius: BorderRadius.circular(widget.radius)),
      );
    }
    return AnimatedBuilder(
      animation: _c,
      builder: (_, _) {
        final shift = -2.2 + _c.value * 4.4;
        return Container(
          height: widget.height, width: widget.width,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(shift - 1.1, -0.35),
              end: Alignment(shift + 1.1, 0.35),
              colors: const [Color(0xFFE3ECFA), Color(0xFFF8FBFF), Color(0xFFE3ECFA)],
              stops: const [0.15, 0.5, 0.85],
            ),
          ),
        );
      },
    );
  }
}

/// `.steps`: progress dots of a multi-step flow.
class PaSteps extends StatelessWidget {
  const PaSteps({super.key, required this.count, required this.current});
  final int count, current;
  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < count; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: AnimatedContainer(duration: const Duration(milliseconds: 260), curve: Curves.easeOut, height: 5,
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), gradient: i <= current ? const LinearGradient(colors: [Pa.b600, Pa.e500]) : const LinearGradient(colors: [Pa.b100, Pa.b100])))),
        ],
      ]);
}

/// A section header: `.h3` title with an optional `.btn-link` action on the right.
class PaSectionHead extends StatelessWidget {
  const PaSectionHead(this.title, {super.key, this.action, this.onAction});
  final String title;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(title, style: PaType.h3)),
        if (action != null) PaLinkButton(action!, onTap: onAction),
      ]);
}

/// `.mono`: Geist Mono label, uppercase, tracked .08em.
class PaMono extends StatelessWidget {
  const PaMono(this.text, {super.key, this.color = Pa.soft});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final style = PaType.monoLabel(color: color, weight: FontWeight.w500, height: 1.5); // .mono inherits the page's 1.5
    // 11 x 1.5 = 16.5px: Text rounds the line to 17px, which pushes everything under every section title down by half a pixel
    // (+1.9px at the bottom of the settings page). CssText keeps the half pixel, but needs a bounded width (not in a loose Row).
    return LayoutBuilder(builder: (context, c) => c.hasBoundedWidth ? CssText(text.toUpperCase(), style: style) : Text(text.toUpperCase(), style: style));
  }
}

/// The entry motion of `.enter` / `.list` children (pa-rise): fade in from 14px below, staggered by 50 ms.
class PaRise extends StatelessWidget {
  const PaRise({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  Widget build(BuildContext context) {
    final delay = (index.clamp(0, 4)) * 50;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + delay),
      curve: Interval(delay / (500 + delay), 1, curve: Pa.ease),
      builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(0, 14 * (1 - v)), child: c)),
      child: child,
    );
  }
}

/// A child that reaches past the page gutter on both sides (`margin: 0 -16px`): laid out [by] wider
/// on each side than its slot and shifted left, so it touches the screen edges.
class Bleed extends SingleChildRenderObjectWidget {
  const Bleed({super.key, required Widget super.child, this.by = 16});
  final double by;
  @override
  RenderObject createRenderObject(BuildContext context) => RenderBleed(by);
  @override
  void updateRenderObject(BuildContext context, RenderBleed renderObject) => renderObject.by = by;
}

class RenderBleed extends RenderShiftedBox {
  RenderBleed(this._by) : super(null);
  double _by;
  set by(double v) { if (v != _by) { _by = v; markNeedsLayout(); } }

  @override
  void performLayout() {
    final c = constraints;
    final w = c.maxWidth + _by * 2;
    child!.layout(BoxConstraints(minWidth: w, maxWidth: w, minHeight: c.minHeight, maxHeight: c.maxHeight), parentUsesSize: true);
    (child!.parentData as BoxParentData).offset = Offset(-_by, 0);
    size = c.constrain(Size(c.maxWidth, child!.size.height));
  }

  // The edges past the slot still take taps (a strip's first card, a cover's buttons).
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (position.dy < 0 || position.dy > size.height) return false;
    if (hitTestChildren(result, position: position)) {
      result.add(BoxHitTestEntry(this, position));
      return true;
    }
    return false;
  }
}

/// Paints its child on whole device pixels, as Chrome does: layout keeps fractional positions (a card at
/// y 259.48), but the browser snaps each box edge to the pixel grid when it paints. Flutter would draw the
/// 1px border across two rows (blurred, a different colour), which a pixel diff counts as a mismatch.
class PixelSnap extends SingleChildRenderObjectWidget {
  const PixelSnap({super.key, super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPixelSnap(MediaQuery.devicePixelRatioOf(context));
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) => (renderObject as _RenderPixelSnap).dpr = MediaQuery.devicePixelRatioOf(context);
}

class _RenderPixelSnap extends RenderProxyBox {
  _RenderPixelSnap(this._dpr);
  double _dpr;
  set dpr(double v) {
    if (v == _dpr) return;
    _dpr = v;
    markNeedsPaint();
  }

  /// The shift the enclosing PixelSnap already applied to everything it paints, so a nested box (a separator
  /// inside a card) snaps by its own position, not by the card's: the total shift of a box is snap(own) - own.
  static Offset _inherited = Offset.zero;

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    final global = localToGlobal(Offset.zero);
    // Blink lays out in 1/64 px units, truncated downwards, so a position that is .5 in Flutter's doubles
    // (259.48 there) rounds down in the browser: bias the rounding by a few 1/64ths.
    double snap(double v) => (v * _dpr - .03).roundToDouble() / _dpr;
    final total = Offset(snap(global.dx), snap(global.dy)) - global;
    final outer = _inherited;
    _inherited = total;
    context.paintChild(child, offset + (total - outer));
    _inherited = outer;
  }
}

/// Text whose box is exactly `lines × font size × height`, as CSS lays it out: Flutter rounds each line box
/// to whole pixels, which drifts a long list of fractional lines (13 × 1.4 = 18.2) by a pixel every few rows.
class CssText extends StatelessWidget {
  const CssText(this.text, {super.key, required this.style, this.textAlign, this.spans, this.snap = false, this.maxLines, this.ellipsis = false});
  final String text;
  /// At most this many lines; with [ellipsis] the last one ends in "…" (text-overflow: ellipsis).
  final int? maxLines;
  final bool ellipsis;
  final TextStyle style;
  final TextAlign? textAlign;
  /// Rich text: drawn and measured instead of [text]; [style] still gives the line height.
  final List<InlineSpan>? spans;
  /// Round the block's height to whole pixels: Chrome paints the boxes below a 58.5px paragraph snapped
  /// to the pixel grid, while Flutter would draw them on half pixels (every edge blurred over two rows).
  final bool snap;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final scaler = MediaQuery.textScalerOf(context);
        final effective = DefaultTextStyle.of(context).style.merge(style);
        final span = TextSpan(text: spans == null ? text : null, style: effective, children: spans);
        final tp = TextPainter(text: span, textDirection: TextDirection.ltr, textScaler: scaler, textAlign: textAlign ?? TextAlign.start,
            maxLines: maxLines, ellipsis: ellipsis ? '…' : null)
          ..layout(maxWidth: c.maxWidth);
        final lines = tp.computeLineMetrics().length;
        tp.dispose();
        final line = scaler.scale(effective.fontSize ?? 14) * (effective.height ?? 1.2);
        return SizedBox(
          height: snap ? (lines * line).roundToDouble() : lines * line,
          child: OverflowBox(alignment: Alignment.topLeft, maxHeight: double.infinity, child: Text.rich(TextSpan(text: spans == null ? text : null, style: style, children: spans), textAlign: textAlign,
              maxLines: maxLines, overflow: ellipsis ? TextOverflow.ellipsis : null, softWrap: maxLines != 1 || !ellipsis)),
        );
      });
}


/// A CSS border width as the browser paints it: snapped down to whole device pixels (at least one), so
/// 1.5px is 1px on a 1x screen and 1.33px on a 3x one.
double cssBorder(BuildContext context, double width) {
  final dpr = MediaQuery.devicePixelRatioOf(context);
  final px = (width * dpr).floorToDouble();
  return (px < 1 ? 1 : px) / dpr;
}

/// "used/limit" under a long field once it is 60% full, red near the limit (the web's CharCounter). Fields under
/// 100 characters have none: their limit is not something people reach.
Widget? paCounter(BuildContext context, {required int currentLength, required bool isFocused, required int? maxLength}) {
  if (maxLength == null || maxLength < 100 || !isFocused || currentLength < maxLength * .6) return null;
  return Text('$currentLength/$maxLength',
      style: PaType.text(12, weight: FontWeight.w600, color: currentLength >= maxLength * .95 ? Pa.danger : Pa.soft).copyWith(fontFeatures: const [FontFeature.tabularFigures()]));
}

/// For a field whose form writes its own "used/limit" next to it.
Widget? paNoCounter(BuildContext context, {required int currentLength, required bool isFocused, required int? maxLength}) => null;
