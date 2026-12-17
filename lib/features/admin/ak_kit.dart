import 'dart:math' as math;
import 'dart:ui' as ui;
import '../../core/ui/gap.dart';
export '../../core/ui/gap.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'ak_icon_paths.dart';
import '../../core/ui/motion.dart';

// The admin app kit (shared/components/app-kit: kit.tsx, Sheet.tsx, Select.tsx, DateField.tsx,
// Combobox.tsx and app-kit.css). One widget per `ak-*` class; sizes, radii and colours are the CSS ones.

/// Colours of `.ak` that the shared tokens do not carry.
abstract final class Ak {
  static const am400 = Color(0xFFFBBF24);
  static const am800 = Color(0xFF92400E);
  static const redBg = Color(0xFFFDECEC);
  /// --grad: linear-gradient(100deg, b700 0%, b600 50%, e500 130%)
  static const grad = Pa.brandGradient;
  /// Flat white gradient matching `grad` stops so AnimatedContainer lerps smoothly without flashing transparent.
  static const _whiteGrad = LinearGradient(
    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100),
    colors: [Colors.white, Colors.white, Colors.white], stops: [0, 0.5, 1],
  );
  /// .ak-tag.ok: linear-gradient(95deg, e100, #ccfbef)
  static const okGrad = LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(95), colors: [Pa.e100, Color(0xFFCCFBEF)]);
  /// .ak-tag: linear-gradient(95deg, tint-blue, tint-em)
  static const tagGrad = LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(95), colors: [Pa.tintBlue, Pa.tintEmerald]);
}

// ── Text helpers ──────────────────────────────────────────────────────────────

/// `.disp`: display face, 800, tracking -.02em.
TextStyle akDisp(double size, {double? height = PaType.inherit, Color color = Pa.ink}) => PaType.disp(size, height: height, color: color, tracking: -0.02);
/// h1-h3 inside `.ak`: tracking -.025em.
TextStyle akH(double size, {double? height = PaType.inherit, Color color = Pa.ink}) => PaType.disp(size, height: height, color: color);
TextStyle get akLbl => PaType.text(14, weight: FontWeight.w600, color: Pa.ink);
TextStyle get akSub => PaType.text(13, color: Pa.muted, height: 1.5); // .ak .sub inherits the kit's 1.5
TextStyle get akHint => PaType.text(12, color: Pa.soft, height: 1.4);
TextStyle get akKicker => PaType.text(13, weight: FontWeight.w600, color: Pa.soft);

final _ro = NumberFormat.decimalPattern('ro');
/// `value.toLocaleString("ro-RO")`.
String roNum(num v) => _ro.format(v);

/// kit.tsx initials: the first letters of two words, "?" without a name.
String akInitials(String? name) {
  final s = (name ?? '').trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p.characters.first.toUpperCase()).join();
  return s.isEmpty ? '?' : s;
}

/// kit.tsx timeAgo: "acum", "acum 12 min", "acum 3 h", "ieri", then the date.
String timeAgo(Object? value) {
  final d = value is DateTime ? value : DateTime.tryParse('$value');
  if (d == null) return '';
  final minutes = (DateTime.now().difference(d).inSeconds / 60).round();
  if (minutes < 1) return 'acum';
  if (minutes < 60) return 'acum $minutes min';
  final hours = (minutes / 60).round();
  if (hours < 24) return 'acum $hours h';
  if (hours < 48) return 'ieri';
  return fmtDate(d.toUtc(), 'd MMM', 'ro', capitalize: false);
}

/// A date of the API as `toLocaleDateString("ro-RO", …)` writes it (Bucharest time).
String roDate(Object? value, String pattern) {
  if (value == null || '$value'.isEmpty) return '';
  final d = DateTime.tryParse('$value');
  if (d == null) return '';
  return fmtDate('$value'.length == 10 ? '$value' : d.toUtc(), pattern, 'ro', capitalize: false);
}

/// getErrorMessage: the API's message (with its field details), else the fallback.
String errMsg(Object e, String fallback) {
  if (e is ApiError) {
    final data = e.data;
    if (data is Map && data['errors'] is List && (data['errors'] as List).isNotEmpty) {
      final details = (data['errors'] as List).map((x) => x is Map ? (x['field'] != null ? '${x['field']}: ${x['message']}' : x['message']) : null).where((x) => x != null && '$x'.isNotEmpty).join(', ');
      if (details.isNotEmpty) return '${e.message.isNotEmpty ? e.message : 'Date invalide'}: $details';
    }
    if (e.message.isNotEmpty && e.message != 'Something went wrong') return e.message;
    return fallback;
  }
  return fallback;
}

// ── Icons ─────────────────────────────────────────────────────────────────────

/// A Remix icon (react-icons/ri) drawn as its fill path, in the colour of the text around it unless given.
class AkIcon extends StatelessWidget {
  const AkIcon(this.name, {super.key, this.size = 22, this.color});
  final String name;
  final double size;
  final Color? color;
  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  @override
  Widget build(BuildContext context) {
    final path = akIconPaths[name];
    assert(path != null, 'Unknown icon "$name"');
    final c = color ?? DefaultTextStyle.of(context).style.color ?? Pa.ink;
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path fill="${_hex(c)}" fill-opacity="${c.a}" d="${path ?? ''}"/></svg>';
    return SizedBox(width: size, height: size, child: SvgPicture.string(svg, width: size, height: size));
  }
}

/// The chevron of Select.tsx (`M5 7.5l5 5 5-5`, stroke 2, 18px).
class AkChevronDown extends StatelessWidget {
  const AkChevronDown({super.key, this.color = Pa.soft});
  final Color color;
  @override
  Widget build(BuildContext context) => SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20"><path d="M5 7.5l5 5 5-5" fill="none" stroke="${AkIcon._hex(color)}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/></svg>',
      width: 18, height: 18);
}

// ── Paper ─────────────────────────────────────────────────────────────────────

/// `.ak-card` (white, radius 22, --shadow); `pad` = `.pad` (16). [flat] is the inline
/// `border: 1px solid var(--line); box-shadow: none` used inside sheets.
class AkCard extends StatelessWidget {
  const AkCard({super.key, required this.child, this.pad = false, this.padding, this.flat = false, this.color = Colors.white, this.border, this.radius = 22});
  final Widget child;
  final bool pad, flat;
  final EdgeInsetsGeometry? padding;
  final Color color;
  final BoxBorder? border;
  final double radius;
  @override
  Widget build(BuildContext context) => PixelSnap(
        child: Container(
          padding: padding ?? (pad ? const EdgeInsets.all(16) : null),
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius),
              boxShadow: flat ? null : Pa.shadow, border: border ?? (flat ? Border.all(color: Pa.line) : null)),
          child: DefaultTextStyle.merge(style: const TextStyle(color: Pa.ink), child: child),
        ),
      );
}

/// `.ak-card.clip` with its rows separated by `.ak-sep`.
class AkList extends StatelessWidget {
  const AkList({super.key, required this.children, this.flat = false, this.title, this.link, this.onLink});
  final List<Widget> children;
  final bool flat;
  /// `.ak-panel`: the list's title (`.lbl`) and its "all" link inside the card, as on Activitate.
  final String? title, link;
  final VoidCallback? onLink;
  @override
  Widget build(BuildContext context) => AkCard(
        flat: flat,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null) Padding(
            // .ak-panel-h: padding 6px 16px 0; the link's 44 tap height sets the row
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
            child: Row(children: [
              Expanded(child: Text(title!, style: akLbl)),
              if (link != null) ...[
                const SizedBox(width: 12),
                PaPressable(onTap: onLink, semanticLabel: link,
                    child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Center(widthFactor: 1, child: Text(link!, style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700))))),
              ],
            ]),
          ),
          for (var i = 0; i < children.length; i++) ...[if (i > 0) const AkSep(), children[i]],
        ]),
      );
}

/// `.ak-sep`: 1px line, 16 in from both sides.
class AkSep extends StatelessWidget {
  const AkSep({super.key});
  @override
  Widget build(BuildContext context) => PixelSnap(child: Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 16), color: Pa.line));
}

enum AkTone { blue, em, am, red }

/// `.ak-ico`: 40 square, radius 13, its tone's ground and colour, a 20px icon.
class AkIco extends StatelessWidget {
  const AkIco(this.icon, {super.key, this.tone = AkTone.blue});
  final String icon;
  final AkTone tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      AkTone.blue => (Pa.b50, Pa.b700),
      AkTone.em => (Pa.e100, Pa.e700),
      AkTone.am => (Pa.a50, Pa.a700),
      AkTone.red => (Ak.redBg, Pa.danger),
    };
    return Container(width: 40, height: 40, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
        child: Center(child: AkIcon(icon, size: 20, color: fg)));
  }
}

/// `.ak-av` (42, radius 14, initials 800 14 on b600) and `.ak-av.lg` (72, radius 22, 24).
class AkAvatar extends StatelessWidget {
  const AkAvatar({super.key, required this.name, this.url, this.color = Pa.b600, this.large = false, this.size, this.radius, this.child, this.text});
  final String? name;
  final String? url;
  final Color color;
  final bool large;
  final double? size, radius;
  final Widget? child;
  /// The letters shown without a photo (initials of [name] unless given).
  final String? text;
  @override
  Widget build(BuildContext context) {
    final s = size ?? (large ? 72.0 : 42.0);
    // .ak-av: font 800 var(--display), no font-stretch here, so the face keeps its normal width
    final letters = Text(text ?? akInitials(name), style: PaType.disp(large ? 24 : 14, height: large ? 28 / 24 : 1 /* `.lg`: line-height normal, 28px */, color: Colors.white, tracking: 0)
        .copyWith(fontVariations: [const FontVariation('wght', 800), const FontVariation('wdth', 100), FontVariation('opsz', large ? 24 : 14)]));
    return Container(
      width: s, height: s, clipBehavior: Clip.antiAlias, alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius ?? (large ? 22 : 14))),
      child: url != null && url!.isNotEmpty
          ? Image.network(mediaUrl(url), width: s, height: s, fit: BoxFit.cover, errorBuilder: (_, _, _) => child ?? letters)
          : child ?? letters,
    );
  }
}

enum AkTagKind { brand, ok, am, red, plain }

/// `.ak-tag`: 12/600 pill (padding 4x10), blue-to-emerald tint; `.ok`, `.am`, `.red`, `.plain`.
class AkTag extends StatelessWidget {
  const AkTag(this.label, {super.key, this.kind = AkTagKind.brand, this.icon, this.iconColor, this.background, this.color});
  final String label;
  final AkTagKind kind;
  final String? icon;
  final Color? iconColor, background, color;
  @override
  Widget build(BuildContext context) {
    final (Color? bg, Gradient? grad, Color fg) = switch (kind) {
      AkTagKind.brand => (null, Ak.tagGrad, Pa.b800),
      AkTagKind.ok => (null, Ak.okGrad, Pa.e700),
      AkTagKind.am => (Pa.a50, null, Ak.am800),
      AkTagKind.red => (Ak.redBg, null, Pa.danger),
      AkTagKind.plain => (Pa.b50, null, Pa.b700),
    };
    final c = color ?? fg;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: background ?? bg, gradient: background != null ? null : grad, borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[AkIcon(icon!, size: 12, color: iconColor ?? c), const SizedBox(width: 6)],
        Text(label, maxLines: 1, style: PaType.text(12, weight: FontWeight.w600, color: c)),
      ]),
    );
  }
}

/// `.ak-row`: min 58, padding 10x16, gap 12; a title (`.t` 15/600, `.b` 700), a line (`.s` 13 muted) and
/// the trailing chevron. Tappable rows light up b50 while pressed; `.static` rows do not.
class AkRow extends StatelessWidget {
  const AkRow({super.key, this.leading, this.title, this.sub, this.trailing, this.onTap, this.chevron = false, this.bold = false, this.clipTitle = false, this.clipSub = false,
      this.danger = false, this.subColor, this.body, this.crossStart = false, this.minHeight = 58, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10)});
  final Widget? leading, trailing, body;
  final String? title, sub;
  final VoidCallback? onTap;
  final bool chevron, bold, clipTitle, clipSub, danger, crossStart;
  final Color? subColor;
  final double minHeight;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: padding,
      child: Row(crossAxisAlignment: crossStart ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(child: body ?? Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          // .t 15/22.5 and .s 13/19.5 per line. CssText keeps the half pixels, so a two-line sub is 39px, not 40.
          if (title != null) CssText(title!, maxLines: clipTitle ? 1 : null, ellipsis: clipTitle,
              style: PaType.text(15, weight: bold ? FontWeight.w700 : FontWeight.w600, color: danger ? Pa.danger : Pa.ink, height: 1.5)),
          if (sub != null && sub!.isNotEmpty) CssText(sub!, maxLines: clipSub ? 1 : null, ellipsis: clipSub,
              style: PaType.text(13, color: subColor ?? Pa.muted, height: 1.5)),
        ])),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        if (chevron) ...[const SizedBox(width: 12), const AkIcon('ArrowRightSLine', size: 22, color: Pa.soft)],
      ]),
    );
    if (onTap == null) return row;
    return Material(color: Colors.transparent, child: PressScale(child: InkWell(onTap: onTap, highlightColor: Pa.b50, hoverColor: Pa.b50, splashColor: Colors.transparent, child: row)));
  }
}

/// `.ak-stat` in a card: a number (display 800 28/1) over a line (12 muted); `.blue` / `.em` colour the number.
class AkStat extends StatelessWidget {
  const AkStat(this.value, this.label, {super.key, this.color = Pa.ink, this.flat = false, this.extra});
  final String value, label;
  final Color color;
  final bool flat;
  final String? extra;
  @override
  Widget build(BuildContext context) => AkCard(
        flat: flat,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedNumberText(value, style: PaType.disp(28, height: 1, color: color, tracking: 0)),
          const SizedBox(height: 4),
          Text(label, style: PaType.text(12, color: Pa.muted)),
          if (extra != null) Text(extra!, style: PaType.text(12, color: Pa.muted)),
        ]),
      );
}

/// A grid of equal cells (`.ak-grid2`: two columns, gap 10).
class AkGrid extends StatelessWidget {
  const AkGrid({super.key, required this.children, this.columns = 2, this.gap = 10, this.fillLast = false});
  /// `.ak-grid2.five>:last-child`: a last cell left alone on its row takes the whole row.
  final bool fillLast;
  final List<Widget> children;
  final int columns;
  final double gap;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += columns) {
      if (rows.isNotEmpty) rows.add(SizedBox(height: gap));
      if (fillLast && i == children.length - 1) {
        rows.add(children[i]);
        break;
      }
      rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var j = 0; j < columns; j++) ...[
          if (j > 0) SizedBox(width: gap),
          Expanded(child: i + j < children.length ? children[i + j] : const SizedBox()),
        ],
      ])));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

// ── Buttons ───────────────────────────────────────────────────────────────────

enum AkBtnKind { primary, em, ghost, soft, danger, dangerSoft }

/// `.ak-btn`: 48 tall pill (`.sm` 40), 600 15/1 (`.sm` 14), an 18px icon 8 before the label.
class AkButton extends StatelessWidget {
  const AkButton(this.label, {super.key, this.onTap, this.kind = AkBtnKind.primary, this.small = false, this.icon, this.trailingIcon, this.block = false, this.enabled = true, this.semanticLabel});
  final String label;
  final VoidCallback? onTap;
  final AkBtnKind kind;
  final bool small, block, enabled;
  final String? icon, trailingIcon, semanticLabel;
  @override
  Widget build(BuildContext context) {
    final (Color? bg, Gradient? grad, Color fg, List<BoxShadow>? shadow, BoxBorder? border) = switch (kind) {
      AkBtnKind.primary => (null, Ak.grad, Colors.white, const [BoxShadow(color: Color(0xB32563EB), blurRadius: 24, spreadRadius: -12, offset: Offset(0, 12))], null),
      AkBtnKind.em => (null, Pa.emeraldGradient, Colors.white, null, null),
      AkBtnKind.ghost => (Colors.white, null, Pa.b800, null, Border.all(color: Pa.b100)),
      AkBtnKind.soft => (Pa.b50, null, Pa.b700, null, null),
      AkBtnKind.danger => (Pa.danger, null, Colors.white, null, null),
      AkBtnKind.dangerSoft => (Ak.redBg, null, Pa.danger, null, null),
    };
    final active = enabled && onTap != null;
    return Opacity(
      opacity: enabled ? 1 : .55,
      child: PaPressable(
        onTap: active ? onTap : null,
        semanticLabel: semanticLabel ?? label,
        child: Container(
          height: small ? 40 : 48,
          width: block ? double.infinity : null,
          padding: EdgeInsets.symmetric(horizontal: small ? 14 : 20),
          decoration: BoxDecoration(color: bg, gradient: grad, borderRadius: BorderRadius.circular(999), boxShadow: shadow, border: border),
          child: Row(mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (icon != null) MorphIcon(child: AkIcon(icon!, key: ValueKey(icon), size: 18, color: fg)),
            if (icon != null && label.isNotEmpty) const SizedBox(width: 8),
            if (label.isNotEmpty) Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(small ? 14 : 15, weight: FontWeight.w600, color: fg, height: 1))),
            if (trailingIcon != null) ...[const SizedBox(width: 8), AkIcon(trailingIcon!, size: 18, color: fg)],
          ]),
        ),
      ),
    );
  }
}

/// `.ak-round`: 44 square, radius 14, white with the shadow (`.primary`: the gradient), a 22px icon.
class AkRound extends StatelessWidget {
  const AkRound(this.icon, {super.key, this.onTap, this.label, this.primary = false, this.dot = false, this.dotTop = 10, this.dotRight = 11});
  final String icon;
  final VoidCallback? onTap;
  final String? label;
  final bool primary, dot;
  final double dotTop, dotRight;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap, semanticLabel: label,
        child: Container(
          height: 44,
          constraints: const BoxConstraints(minWidth: 44),
          decoration: BoxDecoration(color: primary ? null : Colors.white, gradient: primary ? Ak.grad : null, borderRadius: BorderRadius.circular(14), boxShadow: Pa.shadow),
          child: Stack(children: [
            RevealLabel(label: label, size: 44, onTap: onTap, color: primary ? Colors.white : Pa.ink, icon: MorphIcon(child: AkIcon(icon, key: ValueKey(icon), size: 22, color: primary ? Colors.white : Pa.ink))),
            if (dot) Positioned(top: dotTop, right: dotRight, child: const PaDot()),
          ]),
        ),
      );
}

/// The back button of a sub-screen (`.ak-round` with RiArrowLeftSLine): a plain Link to [href], as on the web
/// (e.g. leadership/page.tsx:96, users/[id]/page.tsx:371), not a step back in history.
class AkBack extends StatelessWidget {
  const AkBack({super.key, required this.href, required this.label});
  final String href, label;
  @override
  Widget build(BuildContext context) => AkRound('ArrowLeftSLine', label: label, onTap: () => context.go(href));
}

/// `.ak-ib`: 44 square, radius 12, transparent, a 22px ink icon.
class AkIconButton extends StatelessWidget {
  const AkIconButton(this.icon, {super.key, this.onTap, this.label, this.enabled = true, this.color = Pa.ink});
  final String icon;
  final VoidCallback? onTap;
  final String? label;
  final bool enabled;
  final Color color;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .45,
        child: PaPressable(
          onTap: enabled ? onTap : null, semanticLabel: label, scale: .94,
          child: RevealLabel(label: label, size: 44, onTap: enabled ? onTap : null, color: color, icon: MorphIcon(child: AkIcon(icon, key: ValueKey(icon), size: 22, color: color))),
        ),
      );
}

// ── Choosing ──────────────────────────────────────────────────────────────────

/// `.ak-seg` (b50 track, radius 16, padding 4, gap 4; buttons 44 tall, `.sm` 34): sliding white pill thumb.
class AkSeg<T> extends StatelessWidget {
  const AkSeg({super.key, required this.value, required this.options, required this.onChanged, this.small = false, this.fit = false});
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final bool small;
  /// Columns follow their labels (and the font drops to 12 on narrow phones), so no label is cut.
  final bool fit;
  @override
  Widget build(BuildContext context) {
    final count = options.length;
    final activeIdx = options.indexWhere((o) => o.$1 == value);
    final reduced = MediaQuery.disableAnimationsOf(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
      child: LayoutBuilder(
        builder: (context, c) {
          const gap = 4.0;
          final avail = c.maxWidth - gap * (count - 1);
          final fontSize = small || (fit && c.maxWidth < 320) ? 12.0 : 14.0;
          var widths = List<double>.filled(count, count > 0 ? avail / count : 0);
          if (fit && count > 0) {
            // CSS `grid-auto-columns: auto`: each label's width plus an equal share of the free space.
            final labels = [
              for (final o in options)
                (TextPainter(
                  text: TextSpan(text: o.$2, style: PaType.text(fontSize, weight: FontWeight.w600, height: PaType.normalGeist)),
                  textDirection: ui.TextDirection.ltr,
                  textScaler: MediaQuery.textScalerOf(context),
                  maxLines: 1,
                )..layout()).width.ceilToDouble() + 4,
            ];
            final total = labels.fold(0.0, (a, b) => a + b);
            widths = [for (final w in labels) total < avail ? w + (avail - total) / count : w * avail / total];
          }
          final activeLeft = activeIdx > 0 ? widths.take(activeIdx).fold(0.0, (a, b) => a + b + gap) : 0.0;
          final slotW = activeIdx >= 0 ? widths[activeIdx] : 0.0;
          return Stack(
            children: [
              if (count > 0 && activeIdx >= 0 && slotW > 0)
                AnimatedPositioned(
                  duration: Duration(milliseconds: reduced ? 0 : 240),
                  curve: const Cubic(0.2, 0.85, 0.25, 1),
                  left: activeLeft,
                  top: 0,
                  bottom: 0,
                  width: slotW,
                  child: const DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.all(Radius.circular(12)),
                      boxShadow: [BoxShadow(color: Color(0x1A172B63), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              Row(children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  SizedBox(width: widths[i], child: Semantics(
                    selected: options[i].$1 == value,
                    child: PaPressable(
                      onTap: () { if (options[i].$1 != value) onChanged(options[i].$1); },
                      semanticLabel: options[i].$2,
                      child: Container(
                        height: small ? 34 : 44,
                        padding: EdgeInsets.symmetric(horizontal: fit ? 2 : 8),
                        alignment: Alignment.center,
                        child: AnimatedDefaultTextStyle(
                          duration: Duration(milliseconds: reduced ? 0 : 180),
                          style: PaType.text(fontSize, weight: FontWeight.w600, color: options[i].$1 == value ? Pa.b800 : Pa.soft, height: PaType.normalGeist),
                          child: Text(options[i].$2, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center),
                        ),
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

/// `.ak-chip`: 40 tall white pill with a b100 border, 600 14 b800; pressed: the gradient, white.
class AkChip extends StatelessWidget {
  const AkChip(this.label, {super.key, this.selected = false, this.onTap, this.icon, this.height = 40, this.padX = 16, this.fontSize = 14});
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final String? icon;
  final double height, padX, fontSize;
  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : Pa.b800;
    return Semantics(
      selected: selected,
      child: PaPressable(
        onTap: onTap, scale: .96, semanticLabel: label,
        child: AnimatedContainer(
          duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180),
          curve: Curves.easeOut,
          constraints: BoxConstraints(minHeight: height),
          padding: EdgeInsets.symmetric(horizontal: padX),
          decoration: BoxDecoration(gradient: selected ? Ak.grad : Ak._whiteGrad, borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? Colors.transparent : Pa.b100)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[AkIcon(icon!, size: fontSize, color: fg), const SizedBox(width: 6)],
            Flexible(child: Text(label, style: PaType.text(fontSize, weight: FontWeight.w600, color: fg, height: PaType.normalGeist))),
          ]),
        ),
      ),
    );
  }
}

/// `.ak-chips`: wrapping chips, gap 8.
class AkChips extends StatelessWidget {
  const AkChips({super.key, required this.children, this.center = false});
  final List<Widget> children;
  final bool center;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, alignment: center ? WrapAlignment.center : WrapAlignment.start, children: children);
}

/// Rule 2 single-select wrapping chips: one sliding gradient pill glides between the chosen chip and the next.
class AkSlidingChips<T> extends StatelessWidget {
  const AkSlidingChips({super.key, required this.value, required this.options, required this.onChanged, this.height = 40, this.padX = 16, this.fontSize = 14, this.center = false});
  final T? value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final double height, padX, fontSize;
  final bool center;
  @override
  Widget build(BuildContext context) {
    final activeIdx = value == null ? -1 : options.indexWhere((o) => o.$1 == value);
    return SlidingGroup(
      index: activeIdx,
      count: options.length,
      indicator: BoxDecoration(gradient: Ak.grad, borderRadius: BorderRadius.circular(999)),
      tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
      builder: (context, tab) => Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: center ? WrapAlignment.center : WrapAlignment.start,
        children: [
          for (var i = 0; i < options.length; i++) () {
            final o = options[i];
            final selected = i == activeIdx;
            return tab(
              i,
              Semantics(
                selected: selected,
                child: PaPressable(
                  onTap: () { if (!selected) onChanged(o.$1); },
                  scale: .96,
                  semanticLabel: o.$2,
                  child: Container(
                    constraints: BoxConstraints(minHeight: height),
                    padding: EdgeInsets.symmetric(horizontal: padX),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Flexible(
                        child: AnimatedDefaultTextStyle(
                          duration: Motion.of(context, Motion.fast),
                          curve: Motion.curve,
                          style: PaType.text(fontSize, weight: FontWeight.w600, color: selected ? Colors.white : Pa.b800, height: PaType.normalGeist),
                          child: Text(o.$2),
                        ),
                      ),
                    ]),
                  ),
                ),
              ),
            );
          }(),
        ],
      ),
    );
  }
}

/// `.ak-switch`: the 52x32 switch (the app's PaSwitch, same geometry).
class AkSwitch extends StatelessWidget {
  const AkSwitch({super.key, required this.value, required this.onChanged, this.label});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? label;
  @override
  Widget build(BuildContext context) => PaSwitch(value: value, onChanged: onChanged, label: label);
}

/// kit.tsx SwitchRow: a `.ak-row` with an icon, the title and line, and the switch; the whole row toggles.
class AkSwitchRow extends StatelessWidget {
  const AkSwitchRow({super.key, required this.title, this.sub, required this.value, required this.onChanged, this.icon, this.tone = AkTone.blue, this.enabled = true});
  final String title;
  final String? sub;
  final bool value, enabled;
  final ValueChanged<bool> onChanged;
  final String? icon;
  final AkTone tone;
  @override
  Widget build(BuildContext context) => AkRow(
        onTap: enabled ? () => onChanged(!value) : null,
        leading: icon == null ? null : AkIco(icon!, tone: tone),
        title: title, sub: sub,
        trailing: IgnorePointer(child: AkSwitch(value: value, onChanged: enabled ? onChanged : null, label: title)),
      );
}

/// `.ak-check`: a bordered row (min 56, padding 10x14, radius 16) with a label, a hint and the switch.
class AkCheck extends StatelessWidget {
  const AkCheck({super.key, required this.title, this.hint, required this.value, required this.onChanged, this.enabled = true});
  final String title;
  final String? hint;
  final bool value, enabled;
  final ValueChanged<bool> onChanged;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .55,
        child: PaPressable(
          onTap: enabled ? () => onChanged(!value) : null, semanticLabel: title,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pa.b100)),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: akLbl),
                if (hint != null) Text(hint!, style: akHint),
              ])),
              const SizedBox(width: 12),
              IgnorePointer(child: AkSwitch(value: value, onChanged: enabled ? onChanged : null)),
            ]),
          ),
        ),
      );
}

/// `.ak-tile`: a count over its label (padding 10x12, radius 16, b100 border); pressed: the gradient.
class AkTile extends StatelessWidget {
  const AkTile({super.key, required this.value, required this.label, required this.color, required this.selected, required this.onTap, this.transparent = false});
  final String value, label;
  final Color color;
  final bool selected, transparent;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        child: PaPressable(
          onTap: onTap, semanticLabel: label,
          child: AnimatedContainer(
            duration: Motion.of(context, const Duration(milliseconds: 180)),
            curve: Motion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: transparent
                ? null
                : BoxDecoration(gradient: selected ? Ak.grad : Ak._whiteGrad, borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: selected ? Colors.transparent : Pa.b100)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedNumberText(value, style: PaType.disp(22, height: 1, color: selected ? Colors.white : color, tracking: 0), maxLines: 1),
              const SizedBox(height: 2),
              // no text-overflow on the web: a long label runs to the tile's edge instead of an ellipsis
              Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.visible, style: PaType.text(12, weight: FontWeight.w600, color: selected ? Colors.white : Pa.soft, height: PaType.normalGeist)),
            ]),
          ),
        ),
      );
}

// ── Fields ────────────────────────────────────────────────────────────────────

/// `.ak-search`: 48 tall white field (radius 16, shadow) with RiSearchLine.
class AkSearch extends StatelessWidget {
  const AkSearch({super.key, required this.controller, required this.hint, this.onChanged});
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: Pa.shadow),
        child: Row(children: [
          const AkIcon('SearchLine', size: 20, color: Pa.soft),
          const SizedBox(width: 8),
          Expanded(child: TextField(
            controller: controller, onChanged: onChanged, textInputAction: TextInputAction.search,
            style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink, height: PaType.normalGeist),
            decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: hint,
                hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: PaType.normalGeist)),
          )),
        ]),
      );
}

/// `.ak-field`: a label (14/600) over its control, gap 6.
class AkField extends StatelessWidget {
  const AkField({super.key, this.label, required this.child, this.hint, this.hintColor, this.extra = const []});
  final String? label;
  final Widget child;
  final String? hint;
  final Color? hintColor;
  final List<Widget> extra;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        if (label != null) ...[Text(label!, style: akLbl), const SizedBox(height: 6)],
        child,
        for (final e in extra) ...[const SizedBox(height: 6), e],
        if (hint != null) ...[const SizedBox(height: 6), Text(hint!, style: akHint.copyWith(color: hintColor))],
      ]);
}

OutlineInputBorder _ctlBorder(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));

/// `.ak-ctl`: 48 tall input (padding 12x14, radius 14, b100 border on #fbfdff, 500 15); focus: b600.
/// [lines] > 1 is the textarea (min 110, line-height 1.5, grows with its text).
class AkInput extends StatelessWidget {
  const AkInput({super.key, required this.controller, this.hint, this.lines = 1, this.minHeight, this.keyboard, this.maxLength, this.onChanged, this.enabled = true,
      this.mono = false, this.formatters, this.compact = false, this.semanticLabel, this.capitalize = TextCapitalization.sentences});
  final TextEditingController controller;
  final String? hint, semanticLabel;
  final int lines;
  final double? minHeight;
  final TextInputType? keyboard;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final bool enabled, mono, compact;
  final List<TextInputFormatter>? formatters;
  final TextCapitalization capitalize;
  @override
  Widget build(BuildContext context) {
    final area = lines > 1;
    final h = area ? 1.5 : PaType.normalGeist;
    final base = mono
        ? const TextStyle(fontFamily: PaType.mono, fontSize: 15, fontWeight: FontWeight.w500, color: Pa.ink, height: PaType.normalGeist, fontVariations: [FontVariation('wght', 500)])
        : PaType.text(15, weight: FontWeight.w500, color: Pa.ink, height: h);
    final minH = minHeight ?? (area ? 110.0 : (compact ? 40.0 : 48.0));
    return Semantics(
      label: semanticLabel,
      textField: true,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: minH),
        child: TextField(
          controller: controller, enabled: enabled, onChanged: onChanged, keyboardType: keyboard ?? (area ? TextInputType.multiline : null),
          textInputAction: area ? null : TextInputAction.next,
          minLines: area ? ((minH - 24) / (15 * 1.5)).floor().clamp(1, 20) : 1, maxLines: area ? null : 1,
          inputFormatters: [if (maxLength != null) LengthLimitingTextInputFormatter(maxLength), ...?formatters],
          textCapitalization: capitalize,
          style: base,
          decoration: InputDecoration(
            hintText: hint, hintStyle: base.copyWith(color: Pa.soft),
            filled: true, fillColor: const Color(0xFFFBFDFF), isDense: true,
            contentPadding: EdgeInsets.symmetric(horizontal: compact ? 10 : 14, vertical: compact ? 9 : 13),
            border: _ctlBorder(Pa.b100), enabledBorder: _ctlBorder(Pa.b100), focusedBorder: _ctlBorder(Pa.b600), disabledBorder: _ctlBorder(Pa.b100),
          ),
        ),
      ),
    );
  }
}

/// The `.ak-ctl.pk` button of Select / DateField: the value (or the placeholder in soft) and an icon.
class _PickButton extends StatelessWidget {
  const _PickButton({required this.text, required this.placeholder, required this.icon, required this.onTap, this.enabled = true});
  final String text;
  final bool placeholder, enabled;
  final Widget icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: enabled ? 1 : .55,
        child: PaPressable(
          onTap: enabled ? onTap : null, semanticLabel: text,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFFBFDFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: Pa.b100)),
            child: Row(children: [
              Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: PaType.text(15, weight: FontWeight.w500, color: placeholder ? Pa.soft : Pa.ink, height: PaType.normalGeist))),
              const SizedBox(width: 8),
              icon,
            ]),
          ),
        ),
      );
}

/// Select.tsx: a field that opens a sheet with the choices; the sheet's title is the field's label.
class AkSelect extends StatelessWidget {
  const AkSelect({super.key, required this.value, required this.options, required this.onChanged, required this.title, this.enabled = true});
  final String value;
  /// (value, label, disabled)
  final List<(String, String, bool)> options;
  final ValueChanged<String> onChanged;
  final String title;
  final bool enabled;
  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.$1 == value).firstOrNull;
    final empty = current == null || current.$1.isEmpty;
    return _PickButton(
      text: current?.$2 ?? (options.isNotEmpty ? options.first.$2 : ''), placeholder: empty, enabled: enabled,
      icon: const AkChevronDown(),
      onTap: () async {
        final picked = await showAkSheet<String>(context, builder: (ctx) => AkSheet(title: title, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final o in options) Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Opacity(
                opacity: o.$3 ? .45 : 1,
                child: PaPressable(
                  onTap: o.$3 ? null : () => Navigator.of(ctx).pop(o.$1), semanticLabel: o.$2,
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(color: o.$1 == value ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                    child: Row(children: [
                      Expanded(child: Text(o.$2, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink, height: 1.3))),
                      if (o.$1 == value) ...[const SizedBox(width: 12), const AkIcon('CheckLine', size: 20, color: Pa.b600)],
                    ]),
                  ),
                ),
              ),
            ),
          ]),
        ]));
        if (picked != null && picked != value) onChanged(picked);
      },
    );
  }
}

String _iso(int y, int m, int d) => '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
String todayIso() { final n = DateTime.now(); return _iso(n.year, n.month, n.day); }
String _longDay(String iso) => iso.length < 10 ? '' : DateFormat('d MMMM y', 'ro').format(DateTime(int.parse(iso.substring(0, 4)), int.parse(iso.substring(5, 7)), int.parse(iso.substring(8, 10))));

/// DateField.tsx: the date in words; a tap opens the month calendar in a sheet (YYYY-MM-DD values).
class AkDateField extends StatelessWidget {
  const AkDateField({super.key, required this.value, required this.onChanged, required this.title, this.min, this.max, this.required = false});
  final String value;
  final ValueChanged<String> onChanged;
  final String title;
  final String? min, max;
  final bool required;
  @override
  Widget build(BuildContext context) {
    final label = value.length >= 10 ? _longDay(value.substring(0, 10)) : '';
    return _PickButton(
      text: label.isNotEmpty ? label : 'Alege data', placeholder: label.isEmpty,
      icon: const AkIcon('Calendar2Line', size: 18, color: Pa.soft),
      onTap: () async {
        final picked = await showAkSheet<String>(context, builder: (_) => _Calendar(value: value, min: min, max: max, clearable: !required, title: title));
        if (picked != null) onChanged(picked);
      },
    );
  }
}

class _Calendar extends StatefulWidget {
  const _Calendar({required this.value, required this.min, required this.max, required this.clearable, required this.title});
  final String value, title;
  final String? min, max;
  final bool clearable;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late int _y, _m;
  String? get _minIso => widget.min == null || widget.min!.length < 10 ? null : widget.min!.substring(0, 10);
  String? get _maxIso => widget.max == null || widget.max!.length < 10 ? null : widget.max!.substring(0, 10);
  bool _outside(String c) => (_minIso != null && c.compareTo(_minIso!) < 0) || (_maxIso != null && c.compareTo(_maxIso!) > 0);

  @override
  void initState() {
    super.initState();
    final today = todayIso();
    final start = widget.value.length >= 10 ? widget.value
        : (_minIso != null && _minIso!.compareTo(today) > 0) ? _minIso! : (_maxIso != null && _maxIso!.compareTo(today) < 0) ? _maxIso! : today;
    _y = int.parse(start.substring(0, 4));
    _m = int.parse(start.substring(5, 7));
  }

  void _move(int delta) => setState(() {
        final d = DateTime(_y, _m + delta, 1);
        _y = d.year;
        _m = d.month;
      });

  @override
  Widget build(BuildContext context) {
    final today = todayIso();
    final lead = (DateTime(_y, _m, 1).weekday + 6) % 7;
    final count = DateTime(_y, _m + 1, 0).day;
    final month = DateFormat('MMMM y', 'ro').format(DateTime(_y, _m, 1));
    final monthCap = month.isEmpty ? month : month[0].toUpperCase() + month.substring(1);
    const weekdays = ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final cells = <Widget>[
      for (final w in weekdays) Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Text(w, textAlign: TextAlign.center, style: PaType.text(12, weight: FontWeight.w600, color: Pa.soft))),
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var d = 1; d <= count; d++) _day(d, today),
    ];
    final rows = <Widget>[];
    for (var i = 0; i < cells.length; i += 7) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 4));
      rows.add(Row(children: [
        for (var j = 0; j < 7; j++) ...[if (j > 0) const SizedBox(width: 4), Expanded(child: i + j < cells.length ? cells[i + j] : const SizedBox())],
      ]));
    }
    return AkSheet(
      title: widget.title,
      footer: [
        if (widget.clearable && widget.value.isNotEmpty) AkButton('Șterge', kind: AkBtnKind.ghost, onTap: () => Navigator.of(context).pop('')),
        AkButton('Azi', kind: AkBtnKind.soft, enabled: !_outside(today), onTap: () => Navigator.of(context).pop(today)),
      ],
      children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            AkIconButton('ArrowLeftSLine', label: 'Luna anterioară', onTap: () => _move(-1)),
            Expanded(child: Text(monthCap, textAlign: TextAlign.center, style: PaType.text(17, weight: FontWeight.w700, color: Pa.ink))),
            AkIconButton('ArrowRightSLine', label: 'Luna următoare', onTap: () => _move(1)),
          ]),
          const SizedBox(height: 10),
          DirectionalSwitcher(
            index: _y * 12 + _m,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
          ),
        ]),
      ],
    );
  }

  Widget _day(int d, String today) {
    final c = _iso(_y, _m, d);
    final chosen = widget.value.length >= 10 && c == widget.value.substring(0, 10);
    final off = _outside(c);
    return AspectRatio(
      aspectRatio: 1,
      child: Opacity(
        opacity: off ? .35 : 1,
        child: PaPressable(
          onTap: off ? null : () => Navigator.of(context).pop(c), scale: .92, semanticLabel: _longDay(c),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            alignment: Alignment.center,
            decoration: BoxDecoration(gradient: chosen ? Ak.grad : null, borderRadius: BorderRadius.circular(14),
                border: !chosen && c == today ? Border.all(color: Pa.b200, width: 2) : null),
            child: Text('$d', style: PaType.text(15, weight: FontWeight.w600, color: chosen ? Colors.white : off ? Pa.soft : Pa.ink, height: PaType.normalGeist)),
          ),
        ),
      ),
    );
  }
}

/// TimeField.tsx: HH:mm (24h); a tap opens a sheet to pick the hour and minutes.
class AkTimeField extends StatelessWidget {
  const AkTimeField({super.key, required this.value, required this.onChanged, required this.title, this.step = 5, this.required = false, this.enabled = true});
  final String value;
  final ValueChanged<String> onChanged;
  final String title;
  final int step;
  final bool required, enabled;

  static (int, int)? _parse(String v) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(v.trim());
    if (m == null) return null;
    return (int.parse(m[1]!).clamp(0, 23), int.parse(m[2]!).clamp(0, 59));
  }

  static String _pad(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) {
    final cur = _parse(value);
    final label = cur != null ? '${_pad(cur.$1)}:${_pad(cur.$2)}' : 'Alege ora';
    return _PickButton(
      text: label,
      placeholder: cur == null,
      enabled: enabled,
      icon: const AkIcon('TimeLine', size: 18, color: Pa.soft),
      onTap: () async {
        final picked = await showAkSheet<String>(
          context,
          builder: (_) => _TimeSheet(initial: cur ?? (10, 0), step: step, title: title, clearable: !required && cur != null),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// TimeField.tsx's round clock in its sheet, for any area: the picked `HH:mm`, '' when cleared, null when closed.
Future<String?> showTimeDial(BuildContext context, {required String value, required String title, int step = 5, bool required = false}) {
  final cur = AkTimeField._parse(value);
  return showAkSheet<String>(context, builder: (_) => _TimeSheet(initial: cur ?? (10, 0), step: step, title: title, clearable: !required && cur != null));
}

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({required this.initial, required this.step, required this.title, required this.clearable});
  final (int, int) initial;
  final int step;
  final String title;
  final bool clearable;
  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late int _h = widget.initial.$1;
  late int _m = widget.initial.$2;
  bool _minutes = false;
  bool _dragging = false;

  static String _pad(int n) => n.toString().padLeft(2, '0');

  /// The value under the finger: the angle gives the position, the distance from the centre the ring (for hours).
  void _pick(Offset local, double side) {
    final x = local.dx / side * _ClockPainter.size - _ClockPainter.c;
    final y = local.dy / side * _ClockPainter.size - _ClockPainter.c;
    final turn = ((math.atan2(y, x) + math.pi / 2 + 2 * math.pi) % (2 * math.pi)) / (2 * math.pi);
    setState(() {
      if (!_minutes) {
        final index = (turn * 12).round() % 12;
        final inner = math.sqrt(x * x + y * y) < (_ClockPainter.outer + _ClockPainter.inner) / 2;
        _h = inner ? (index == 0 ? 0 : index + 12) : (index == 0 ? 12 : index);
      } else {
        _m = ((turn * 60 / widget.step).round() * widget.step) % 60;
      }
    });
  }

  void _release() {
    if (!_dragging) return;
    _dragging = false;
    if (!_minutes) setState(() => _minutes = true);
  }

  @override
  Widget build(BuildContext context) {
    // .ak-clock-read: 700 40/1 Geist, tabular figures, soft; each part a button (8×14, radius 16), the active one on --grad.
    final read = PaType.num(PaType.text(40, weight: FontWeight.w700, height: 1, color: _soft));
    Widget part(String text, bool on, VoidCallback onTap) => PaPressable(
          onTap: onTap, semanticLabel: text,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.curve,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              gradient: on
                  ? Ak.grad
                  : const LinearGradient(
                      begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100),
                      colors: [_blue50, _blue50, _blue50], stops: [0, 0.5, 1],
                    ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(text, style: read.copyWith(color: on ? Colors.white : Pa.ink)),
          ),
        );
    return AkSheet(
      title: widget.title,
      footer: [
        if (widget.clearable) AkButton('Șterge', kind: AkBtnKind.ghost, onTap: () => Navigator.of(context).pop('')),
        AkButton('Gata', onTap: () => Navigator.of(context).pop('${_pad(_h)}:${_pad(_m)}')),
      ],
      children: [
        Column(children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            part(_pad(_h), !_minutes, () => setState(() => _minutes = false)),
            const SizedBox(width: 6),
            Text(':', style: read),
            const SizedBox(width: 6),
            part(_pad(_m), _minutes, () => setState(() => _minutes = true)),
          ]),
          const SizedBox(height: 12),
          // .ak-clock-dial: min(100%, 300px), square.
          LayoutBuilder(builder: (context, box) {
            final side = math.min(box.maxWidth, 300.0);
            final target = _minutes ? _ClockPainter.at(_m / 5, _ClockPainter.outer)
                : _ClockPainter.at((_h % 12).toDouble(), _h == 0 || _h > 12 ? _ClockPainter.inner : _ClockPainter.outer);
            return Semantics(
              slider: true, label: _minutes ? 'Minutele' : 'Ora', value: _minutes ? '$_m' : '$_h',
              child: Listener(
                onPointerDown: (e) { _dragging = true; _pick(e.localPosition, side); },
                onPointerMove: (e) { if (_dragging) _pick(e.localPosition, side); },
                onPointerUp: (_) => _release(),
                onPointerCancel: (_) => _release(),
                child: SizedBox.square(dimension: side, child: TweenAnimationBuilder<Offset>(
                  // .hand / .knob: transition .25s cubic-bezier(.22,1.12,.36,1)
                  tween: Tween(end: target), duration: Motion.of(context, const Duration(milliseconds: 250)), curve: const Cubic(.22, 1.12, .36, 1),
                  builder: (context, knob, _) => Stack(fit: StackFit.expand, children: [
                    CustomPaint(painter: _ClockPainter(knob: knob)),
                    // .nums: a new set scales in from .9 (.28s).
                    TweenAnimationBuilder<double>(
                      key: ValueKey(_minutes), tween: Tween(begin: 0, end: 1), duration: Motion.of(context, const Duration(milliseconds: 280)), curve: const Cubic(.22, 1.12, .36, 1),
                      builder: (context, t, _) => Opacity(opacity: t.clamp(0, 1), child: Transform.scale(scale: .9 + .1 * t,
                          child: CustomPaint(painter: _ClockNumbers(minutes: _minutes, h: _h, m: _m)))),
                    ),
                  ]),
                )),
              ),
            );
          }),
          const SizedBox(height: 12),
          Text(_minutes ? 'Alege minutele.' : 'Alege ora, apoi minutele.', textAlign: TextAlign.center, style: PaType.text(13, color: _soft)),
        ]),
      ],
    );
  }
}

const _blue50 = Color(0xFFEEF4FF); // .ak --blue-50
const _soft = Color(0xFF5B6C92); // .ak --soft

/// TimeField.tsx's dial in its own 260 × 260 coordinates: the face, the hand, the pivot and the knob.
class _ClockPainter extends CustomPainter {
  _ClockPainter({required this.knob});
  final Offset knob;
  static const size = 260.0, c = size / 2, outer = 104.0, inner = 70.0;
  static Offset at(double index, double radius) {
    final a = index / 12 * 2 * math.pi - math.pi / 2;
    return Offset(c + radius * math.cos(a), c + radius * math.sin(a));
  }

  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / size);
    const blue = Color(0xFF2563EB);
    canvas.drawCircle(const Offset(c, c), c - 4, Paint()..color = _blue50);
    canvas.drawLine(const Offset(c, c), knob, Paint()..color = blue..strokeWidth = 2.5..strokeCap = StrokeCap.round);
    canvas.drawCircle(const Offset(c, c), 4, Paint()..color = blue);
    canvas.drawCircle(knob, 17, Paint()..color = blue);
  }

  @override
  bool shouldRepaint(_ClockPainter old) => old.knob != knob;
}

/// The numbers: 1–12 outside and 13–00 inside for the hour, 00–55 for the minutes; the chosen one white on the knob.
class _ClockNumbers extends CustomPainter {
  _ClockNumbers({required this.minutes, required this.h, required this.m});
  final bool minutes;
  final int h, m;

  void _text(Canvas canvas, String t, Offset at, {required bool on, bool inner = false}) {
    final tp = TextPainter(
      text: TextSpan(text: t, style: PaType.text(inner ? 12 : 15, weight: FontWeight.w600, color: on ? Colors.white : inner ? _soft : Pa.ink, height: 1)),
      textDirection: ui.TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  void paint(Canvas canvas, Size s) {
    canvas.scale(s.width / _ClockPainter.size);
    String pad(int n) => n.toString().padLeft(2, '0');
    for (var i = 0; i < 12; i++) {
      if (minutes) {
        _text(canvas, pad(i * 5), _ClockPainter.at(i.toDouble(), _ClockPainter.outer), on: m == i * 5);
      } else {
        final o = i == 0 ? 12 : i, n = i == 0 ? 0 : i + 12;
        _text(canvas, '$o', _ClockPainter.at(i.toDouble(), _ClockPainter.outer), on: h == o);
        _text(canvas, pad(n), _ClockPainter.at(i.toDouble(), _ClockPainter.inner), on: h == n, inner: true);
      }
    }
  }

  @override
  bool shouldRepaint(_ClockNumbers old) => old.minutes != minutes || old.h != h || old.m != m;
}

/// An option of Combobox.tsx.
typedef ComboOption = ({String value, String? sub});

String _fold(String s) {
  const from = 'ăâîșşțţáàäéèëíìïóòöúùüçñĂÂÎȘŞȚŢ';
  const to = 'aaissttaaaeeeiiiooouuucnAAISSTT';
  final b = StringBuffer();
  for (final ch in s.characters) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().toLowerCase();
}

/// Combobox.tsx: a text field that suggests from a list while it is typed in (at most 8, those that
/// start with the text first). `strict` puts the last chosen value back when the text is not in the list.
class AkCombobox extends StatefulWidget {
  const AkCombobox({super.key, required this.value, required this.onChanged, required this.options, this.onPick, this.hint, this.strict = false, this.maxLength});
  final String value;
  final ValueChanged<String> onChanged;
  final List<ComboOption> options;
  final ValueChanged<ComboOption>? onPick;
  final String? hint;
  final bool strict;
  final int? maxLength;
  @override
  State<AkCombobox> createState() => _AkComboboxState();
}

class _AkComboboxState extends State<AkCombobox> {
  late final _c = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  bool _open = false;
  late String _committed = widget.value;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (_focus.hasFocus) {
        setState(() => _open = true);
      } else {
        _settle();
      }
    });
  }

  @override
  void didUpdateWidget(AkCombobox old) {
    super.didUpdateWidget(old);
    if (widget.value != _c.text) _c.value = TextEditingValue(text: widget.value, selection: TextSelection.collapsed(offset: widget.value.length));
    if (!_open) _committed = widget.value;
  }

  @override
  void dispose() { _c.dispose(); _focus.dispose(); super.dispose(); }

  List<ComboOption> get _matches {
    final q = _fold(widget.value.trim());
    final list = q.isEmpty ? widget.options : widget.options.where((o) => _fold(o.value).contains(q) || _fold(o.sub ?? '').contains(q)).toList();
    final sorted = [...list]..sort((a, b) => (_fold(b.value).startsWith(q) ? 1 : 0) - (_fold(a.value).startsWith(q) ? 1 : 0));
    return sorted.take(8).toList();
  }

  void _pick(ComboOption o) {
    _committed = o.value;
    widget.onChanged(o.value);
    widget.onPick?.call(o);
    setState(() => _open = false);
    _focus.unfocus();
  }

  void _settle() {
    setState(() => _open = false);
    if (!widget.strict) return;
    final typed = widget.value.trim();
    if (typed.isEmpty) { _committed = ''; return; }
    final exact = widget.options.where((o) => _fold(o.value) == _fold(typed)).firstOrNull;
    if (exact != null) {
      if (exact.value != widget.value) widget.onChanged(exact.value);
      _committed = exact.value;
      return;
    }
    if (typed != _committed) widget.onChanged(_committed);
  }

  @override
  Widget build(BuildContext context) {
    final matches = _matches;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      TextField(
        controller: _c, focusNode: _focus, autocorrect: false,
        inputFormatters: [if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength)],
        onChanged: (v) { widget.onChanged(v); setState(() => _open = true); },
        onSubmitted: (_) { if (matches.isNotEmpty) _pick(matches.first); },
        style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink, height: PaType.normalGeist),
        decoration: InputDecoration(
          hintText: widget.hint, hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: PaType.normalGeist),
          filled: true, fillColor: const Color(0xFFFBFDFF), isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          border: _ctlBorder(Pa.b100), enabledBorder: _ctlBorder(Pa.b100), focusedBorder: _ctlBorder(Pa.b600),
        ),
      ),
      ExpandableSection(
        open: _open,
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            constraints: const BoxConstraints(maxHeight: 260),
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pa.b100),
                boxShadow: const [BoxShadow(color: Color(0x73172B63), blurRadius: 34, spreadRadius: -20, offset: Offset(0, 18))]),
            child: matches.isEmpty
                ? Padding(padding: const EdgeInsets.all(12), child: Text(widget.strict ? 'Nu există în listă.' : 'Nicio sugestie.', style: PaType.text(14, color: Pa.soft)))
                : ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
                    for (var i = 0; i < matches.length; i++) PaPressable(
                      onTap: () => _pick(matches[i]), semanticLabel: matches[i].value,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(color: i == 0 ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text(matches[i].value, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink, height: 1.3)),
                          if (matches[i].sub != null && matches[i].sub!.isNotEmpty) Text(matches[i].sub!, style: PaType.text(13, color: Pa.soft, height: 1.3)),
                        ]),
                      ),
                    ),
                  ]),
          ),
        ),
      ),
    ]);
  }
}

/// `.ak-choice`: a radio card (padding 14, radius 18, 1.5 border b100; chosen: b600 on b50).
class AkChoice extends StatelessWidget {
  const AkChoice({super.key, required this.title, required this.hint, required this.selected, required this.onTap});
  final String title, hint;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    // border: 1.5px; the browser snaps a border down to whole device pixels (1px on a 1x screen).
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final border = (1.5 * dpr).floorToDouble() / dpr;
    return Semantics(
        selected: selected, inMutuallyExclusiveGroup: true,
        child: PaPressable(
          onTap: onTap, semanticLabel: title,
          child: PixelSnap(child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.curve,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: selected ? Pa.b50 : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: selected ? Pa.b600 : Pa.b100, width: border)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.only(top: 3),
                // Chrome's native radio at 18px (accent-color b600): a 1px ring; checked, a 2px white gap and a 10px dot.
                child: AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.curve,
                  width: 18, height: 18,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: selected ? Pa.b600 : const Color(0xFF767676), width: 1)),
                  child: Center(
                    child: MorphIcon(
                      child: selected
                          ? Container(key: const ValueKey('on'), width: 10, height: 10, decoration: const BoxDecoration(shape: BoxShape.circle, color: Pa.b600))
                          : const SizedBox.shrink(key: ValueKey('off')),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CssText(title, style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink, height: 1.5)),
                const SizedBox(height: 2),
                CssText(hint, style: PaType.text(13, color: Pa.muted, height: 1.5)),
              ])),
            ]),
          )),
        ),
      );
  }
}

/// A square checkbox (accent b600, 18px) with its label, as the native `<input type="checkbox">`.
class AkCheckbox extends StatelessWidget {
  const AkCheckbox({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: () => onChanged(!value), semanticLabel: label,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.curve,
            width: 18, height: 18,
            decoration: BoxDecoration(color: value ? Pa.b600 : Colors.white, borderRadius: BorderRadius.circular(3), border: Border.all(color: value ? Pa.b600 : const Color(0xFF767676), width: value ? 0 : 1.5)),
            child: MorphIcon(child: value ? const Icon(Icons.check_rounded, key: ValueKey('on'), size: 14, color: Colors.white) : const SizedBox(key: ValueKey('off'))),
          ),
          const SizedBox(width: 8),
          Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
        ]),
      );
}

// ── Bars, notes, states ───────────────────────────────────────────────────────

/// `.ak-bar`: 8 tall b100 track with the b600 → e500 fill.
class AkBar extends StatelessWidget {
  const AkBar(this.value, {super.key, this.height = 8});
  final double value;
  final double height;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: height, color: Pa.b100,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1)), duration: Motion.of(context, Motion.base), curve: Motion.curve,
            builder: (_, v, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v,
                child: Container(decoration: BoxDecoration(gradient: Pa.fillGradient, borderRadius: BorderRadius.circular(999)))),
          ),
        ),
      );
}

/// `.ak-note`: b50 / b800, 13/1.45, radius 16, padding 12x14, an optional 18px icon.
class AkNote extends StatelessWidget {
  const AkNote({super.key, this.text, this.icon, this.child});
  final String? text;
  final String? icon;
  final Widget? child;
  @override
  Widget build(BuildContext context) => PixelSnap(
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
          child: DefaultTextStyle(
            style: PaType.text(13, color: Pa.b800, height: 1.45),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (icon != null) ...[Padding(padding: const EdgeInsets.only(top: 1), child: AkIcon(icon!, size: 18, color: Pa.b800)), const SizedBox(width: 10)],
              Expanded(child: child ?? CssText(text ?? '', style: PaType.text(13, color: Pa.b800, height: 1.45))),
            ]),
          ),
        ),
      );
}

/// `.ak-alert`: danger-bg / danger, 14/500, radius 18, padding 14x16 ([amber] = the inline am50 / am800 variant).
class AkAlert extends StatelessWidget {
  const AkAlert(this.text, {super.key, this.amber = false, this.action});
  final String text;
  final bool amber;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(color: amber ? Pa.a50 : Pa.dangerBg, borderRadius: BorderRadius.circular(18)),
        child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 12, children: [
          Text(text, style: PaType.text(14, weight: FontWeight.w500, color: amber ? Ak.am800 : Pa.danger)),
          ?action,
        ]),
      );
}

/// kit.tsx LoadFailed: the message and "Reîncearcă".
class AkLoadFailed extends StatelessWidget {
  const AkLoadFailed({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: AkAlert(message, action: AkButton('Reîncearcă', small: true, kind: AkBtnKind.ghost, onTap: onRetry)),
      );
}

/// kit.tsx Skeletons: [count] shimmering cards [height] tall, gap 12.
class AkSkeletons extends StatelessWidget {
  const AkSkeletons({super.key, this.count = 3, this.height = 72});
  final int count;
  final double height;
  @override
  Widget build(BuildContext context) => Gap(gap: 12, children: [for (var i = 0; i < count; i++) PaSkeleton(height: height, radius: 22)]);
}

/// kit.tsx Empty: a card with the text centred (padding 28x18, muted 15) and an optional action.
class AkEmpty extends StatelessWidget {
  const AkEmpty(this.text, {super.key, this.action, this.card = true});
  final String text;
  final Widget? action;
  final bool card;
  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(text, textAlign: TextAlign.center, style: PaType.text(15, color: Pa.muted)),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ]),
    );
    return card ? AkCard(child: SizedBox(width: double.infinity, child: body)) : SizedBox(width: double.infinity, child: body);
  }
}

// ── Page parts ────────────────────────────────────────────────────────────────

/// `.ak-head`: an optional back button, the h1 (34/.95, 800; or [size]) with its `.lead` line, an action.
class AkHead extends StatelessWidget {
  const AkHead({super.key, required this.title, this.lead, this.back, this.trailing, this.size = 34});
  final String title;
  final String? lead;
  final Widget? back, trailing;
  final double size;
  @override
  Widget build(BuildContext context) => Row(children: [
        if (back != null) ...[back!, const SizedBox(width: 12)],
        Expanded(child: Semantics(
          header: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            CssText(title, style: akH(size, height: .95)),
            // `.lead` is a block span inside the h1: it inherits line-height .95 (a 13.3px line box, glyphs centred in it).
            if (lead != null) ...[const SizedBox(height: 6), CssText(lead!, style: PaType.text(14, weight: FontWeight.w500, color: Pa.muted, height: .95).copyWith(leadingDistribution: TextLeadingDistribution.even))],
          ]),
        )),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ]);
}

/// `.ak-sec`: a kicker (or a header row) and its content, gap 8.
class AkSec extends StatelessWidget {
  const AkSec({super.key, this.kicker, this.link, this.onLink, this.head, required this.children});
  final String? kicker, link;
  final VoidCallback? onLink;
  final Widget? head;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Gap(gap: 8, children: [
        if (head != null) head!
        else if (kicker != null && link != null) ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(children: [
            Expanded(child: CssText(kicker!, style: akKicker)),
            const SizedBox(width: 12),
            PaPressable(onTap: onLink, semanticLabel: link,
                child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Center(widthFactor: 1, child: Text(link!, style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700))))),
          ]),
        )
        else if (kicker != null) CssText(kicker!, style: akKicker),
        ...children,
      ]);
}

/// `.ak-stage`: the light hero card (radius 26, padding 18, gap 8, white → b50 at 150deg, b100 border).
class AkStage extends StatelessWidget {
  const AkStage({super.key, required this.children, this.onTap});
  final List<Widget> children;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final card = LayoutBuilder(builder: (context, c) => Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(26), border: Border.all(color: Pa.b100), boxShadow: Pa.shadow,
            gradient: _cssGradient(150, Size(c.maxWidth, 160), const [Colors.white, Colors.white, Pa.b50], const [0, .35, 1]),
          ),
          child: DefaultTextStyle.merge(style: const TextStyle(color: Pa.ink), child: Gap(gap: 8, children: children)),
        ));
    return onTap == null ? card : PaPressable(onTap: onTap, scale: .99, child: card);
  }
}

LinearGradient _cssGradient(double deg, Size size, List<Color> colors, List<double> stops) => cssLinearGradient(deg, size, colors, stops);

/// `.ak-cover`: the paper discs of an event without a banner (ground c0, a 120 disc c1 at right -30 /
/// top -40, a 56 disc c2 at right 16 / top 12), or the banner over them.
class AkCover extends StatelessWidget {
  const AkCover({super.key, required this.c0, required this.c1, required this.c2, this.banner, this.width, this.height, this.radius = 0, this.child});
  final Color c0, c1, c2;
  final String? banner;
  final double? width, height;
  final double radius;
  final Widget? child;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: SizedBox(
          width: width, height: height,
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned.fill(child: ColoredBox(color: c0)),
            Positioned(right: -30, top: -40, width: 120, height: 120, child: DecoratedBox(decoration: BoxDecoration(color: c1, shape: BoxShape.circle))),
            Positioned(right: 16, top: 12, width: 56, height: 56, child: DecoratedBox(decoration: BoxDecoration(color: c2, shape: BoxShape.circle))),
            if (banner != null && banner!.isNotEmpty)
              Positioned.fill(child: Image.network(mediaUrl(banner), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())),
            ?child,
          ]),
        ),
      );
}

/// `.ak-legend`: 12 muted, a 10px swatch (radius 3) before each series.
class AkLegend extends StatelessWidget {
  const AkLegend({super.key, required this.items});
  final List<(String, Color)> items;
  @override
  Widget build(BuildContext context) => Wrap(spacing: 12, runSpacing: 4, children: [
        for (final it in items) Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: it.$2, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(it.$1, style: PaType.text(12, color: Pa.muted)),
        ]),
      ]);
}

// ── Sheet ─────────────────────────────────────────────────────────────────────

/// Sheet.tsx: slides up (0.48 s, a little overshoot), radius 28 on top, the grab, the title (26/1, 800)
/// with its actions and the close button, the content (gap 14) and sticky footer buttons (flex 1, gap 10).
/// `.ak-sheet`: on a phone or tablet a bottom sheet across the width; from 900px a centered modal
/// (560 wide, 820 for a `.wide` one such as a full profile), 86% of the height at most, no grab handle.
Future<T?> showAkSheet<T>(BuildContext context, {required WidgetBuilder builder, bool wide = false}) {
  final size = MediaQuery.sizeOf(context);
  if (size.width >= 900) {
    return showGeneralDialog<T>(
      context: context, useRootNavigator: true, barrierDismissible: true, barrierLabel: 'Închide',
      barrierColor: const Color(0x61132A63), transitionDuration: const Duration(milliseconds: 320),
      transitionBuilder: (context, a, _, child) {
        final t = CurvedAnimation(parent: a, curve: const Cubic(0.22, 1.12, 0.36, 1), reverseCurve: Curves.easeIn);
        return FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(t), child: child));
      },
      pageBuilder: (context, a, b) => SafeArea(child: Center(child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: (wide ? 820.0 : 560.0).clamp(0, size.width - 48), maxHeight: size.height * .86),
        child: _AkCentered(child: Builder(builder: builder)),
      ))),
    );
  }
  return showModalBottomSheet<T>(
    context: context, useRootNavigator: true, isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.transparent,
    barrierColor: const Color(0x61132A63),
    constraints: BoxConstraints(maxWidth: size.width, maxHeight: size.height * 0.9),
    sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 480), curve: Cubic(0.22, 1.12, 0.36, 1), reverseDuration: Duration(milliseconds: 260)),
    builder: builder,
  );
}

/// Marks a sheet shown as a centered modal (desktop): all corners rounded, no grab, 24 gutters.
class _AkCentered extends InheritedWidget {
  const _AkCentered({required super.child});
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_AkCentered>() != null;
  @override
  bool updateShouldNotify(_AkCentered oldWidget) => false;
}

class AkSheet extends StatelessWidget {
  const AkSheet({super.key, required this.title, required this.children, this.footer, this.actions = const []});
  final String title;
  final List<Widget> children;
  final List<Widget>? footer;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final centered = _AkCentered.of(context);
    final bottom = centered ? 0.0 : MediaQuery.paddingOf(context).bottom;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final gutter = centered ? 24.0 : 16.0;
    return Padding(
      padding: EdgeInsets.only(bottom: keyboard),
      child: Material(
        color: Colors.white,
        borderRadius: centered ? BorderRadius.circular(28) : const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: DefaultTextStyle.merge(
          style: const TextStyle(color: Pa.ink),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: EdgeInsets.fromLTRB(gutter, centered ? 22 : 10, gutter, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!centered) ...[
                  Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Pa.b200, borderRadius: BorderRadius.circular(999)))),
                  const SizedBox(height: 14),
                ],
                Row(children: [
                  Expanded(child: Semantics(header: true, child: Text(title, style: akH(26, height: 1)))),
                  ...actions.map((a) => Padding(padding: const EdgeInsets.only(left: 12), child: a)),
                  const SizedBox(width: 12),
                  AkIconButton('CloseLine', label: 'Închide', onTap: () => Navigator.of(context).pop()),
                ]),
              ]),
            ),
            Flexible(child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(gutter, 14, gutter, footer == null ? (centered ? 24 : 22 + bottom) : 4),
              child: Gap(gap: 14, children: children),
            )),
            if (footer != null && footer!.isNotEmpty)
              Container(
                color: Colors.white,
                padding: EdgeInsets.fromLTRB(gutter, 10, gutter, centered ? 24 : 4 + 18 + bottom),
                child: Row(children: [
                  for (var i = 0; i < footer!.length; i++) ...[if (i > 0) const SizedBox(width: 10), Expanded(child: _blockify(footer![i]))],
                ]),
              ),
          ]),
        ),
      ),
    );
  }

  Widget _blockify(Widget w) => w is AkButton
      ? AkButton(w.label, onTap: w.onTap, kind: w.kind, small: w.small, icon: w.icon, trailingIcon: w.trailingIcon, block: true, enabled: w.enabled)
      : w;
}

/// The page column of `.ak-main` (16 gutters, gap 16, children rising in, 120 at the bottom for the tab bar).
class AkPage extends StatelessWidget {
  const AkPage({super.key, required this.children, this.onRefresh});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  @override
  Widget build(BuildContext context) => PaPage(onRefresh: onRefresh, children: children);
}

/// Whether the page is under the floating tab bar (kept for screens that build their own scroll view).
bool akHasTabbar(BuildContext context) => ShellScope.tabbarOf(context);
