import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/motion.dart';

// Pieces shared by the student_more screens (profile, parcurs, contracts, organization, CV preview):
// the react-icons/fi and heroicons glyphs those pages draw, the `.av` and `.row` of paper-app.css with
// their exact sizes, and their layout helpers.

/// FEATURES.ENABLE_VOLUNTEER_CONTRACTS (NEXT_PUBLIC_FEATURE_VOLUNTEER_CONTRACTS): built, not launched.
/// Turn on with --dart-define=FEATURE_VOLUNTEER_CONTRACTS=true, as the backend's own switch.
export '../../core/features.dart' show volunteerContractsEnabled;

/// Feather (react-icons/fi) and heroicons paths these pages use that PaIcon does not have.
const moreIconPaths = <String, String>{
  'fiEdit3': 'M12 20h9M16.5 3.5a2.121 2.121 0 0 1 3 3L7 19l-4 1 1-4L16.5 3.5z',
  'fiEdit2': 'M17 3a2.828 2.828 0 1 1 4 4L7.5 20.5 2 22l1.5-5.5L17 3z',
  'fiCalendar': 'M5 4h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2zM16 2v4M8 2v4M3 10h18',
  'fiChevronLeft': 'M15 18l-6-6 6-6',
  'fiChevronRight': 'M9 18l6-6-6-6',
  'fiChevronDown': 'M6 9l6 6 6-6',
  'fiUser': 'M20 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2M12 3a4 4 0 1 0 0 8 4 4 0 0 0 0-8z',
  'fiBriefcase': 'M4 7h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V9a2 2 0 0 1 2-2zM16 21V5a2 2 0 0 0-2-2h-4a2 2 0 0 0-2 2v16',
  'fiBookOpen': 'M2 3h6a4 4 0 0 1 4 4v14a3 3 0 0 0-3-3H2zM22 3h-6a4 4 0 0 0-4 4v14a3 3 0 0 1 3-3h7z',
  'fiGlobe': 'M12 2a10 10 0 1 0 0 20 10 10 0 0 0 0-20zM2 12h20M12 2a15.3 15.3 0 0 1 4 10 15.3 15.3 0 0 1-4 10 15.3 15.3 0 0 1-4-10 15.3 15.3 0 0 1 4-10z',
  'fiCheckCircle': 'M22 11.08V12a10 10 0 1 1-5.93-9.14M22 4L12 14.01l-3-3',
  'fiVideo': 'M23 7l-7 5 7 5V7zM3 5h11a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2z',
  'fiMapPin': 'M21 10c0 7-9 13-9 13s-9-6-9-13a9 9 0 0 1 18 0zM12 7a3 3 0 1 0 0 6 3 3 0 0 0 0-6z',
  'fiAward': 'M12 15a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM8.21 13.89L7 23l5-3 5 3-1.21-9.12',
  'fiMail': 'M4 4h16c1.1 0 2 .9 2 2v12c0 1.1-.9 2-2 2H4c-1.1 0-2-.9-2-2V6c0-1.1.9-2 2-2zM22 6l-10 7L2 6',
  'fiPhone': 'M22 16.92v3a2 2 0 0 1-2.18 2 19.79 19.79 0 0 1-8.63-3.07 19.5 19.5 0 0 1-6-6 19.79 19.79 0 0 1-3.07-8.67A2 2 0 0 1 4.11 2h3a2 2 0 0 1 2 1.72 12.84 12.84 0 0 0 .7 2.81 2 2 0 0 1-.45 2.11L8.09 9.91a16 16 0 0 0 6 6l1.27-1.27a2 2 0 0 1 2.11-.45 12.84 12.84 0 0 0 2.81.7A2 2 0 0 1 22 16.92z',
  'fiStar': 'M12 2l3.09 6.26L22 9.27l-5 4.87 1.18 6.88L12 17.77l-6.18 3.25L7 14.14 2 9.27l6.91-1.01L12 2z',
  'fiSearch': 'M11 3a8 8 0 1 0 0 16 8 8 0 0 0 0-16zM21 21l-4.35-4.35',
  'fiX': 'M18 6L6 18M6 6l12 12',
  'fiShare': 'M18 2a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM6 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM18 16a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM8.59 13.51l6.83 3.98M15.41 6.51l-6.82 3.98',
  'heroCamera': 'M3 9a2 2 0 0 1 2-2h.93a2 2 0 0 0 1.664-.89l.812-1.22A2 2 0 0 1 10.07 4h3.86a2 2 0 0 1 1.664.89l.812 1.22A2 2 0 0 0 18.07 7H19a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V9zM15 13a3 3 0 1 1-6 0 3 3 0 0 1 6 0z',
  'heroTrash': 'M19 7l-.867 12.142A2 2 0 0 1 16.138 21H7.862a2 2 0 0 1-1.995-1.858L5 7M10 11v6M14 11v6M15 7V4a1 1 0 0 0-1-1h-4a1 1 0 0 0-1 1v3M4 7h16',
};

/// A glyph of [moreIconPaths] (Feather / heroicons: stroke 2), or a PaIcon name.
class MoreIcon extends StatelessWidget {
  const MoreIcon(this.name, {super.key, this.size = 16, this.color, this.strokeWidth = 2});
  final String name;
  final double size;
  final Color? color;
  final double strokeWidth;
  @override
  Widget build(BuildContext context) {
    final path = moreIconPaths[name];
    if (path == null) return PaIcon(name, size: size, color: color, strokeWidth: strokeWidth);
    final c = color ?? DefaultTextStyle.of(context).style.color ?? Pa.ink;
    final hex = '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-opacity="${c.a}" '
        'stroke-width="$strokeWidth" stroke-linecap="round" stroke-linejoin="round"><path d="$path"/></svg>';
    return SizedBox(width: size, height: size, child: SvgPicture.string(svg, width: size, height: size));
  }
}

/// StudentHomeSections.initials: the first letters of the first two words, "C" when empty.
String moreInitials(String name) {
  final s = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p.characters.first.toUpperCase()).join();
  return s.isEmpty ? 'C' : s;
}

/// `.av` with a given box and font size (display face 800, white on [color], radius 14), photo on top.
class MoreAv extends StatelessWidget {
  const MoreAv({super.key, required this.name, this.url, this.size = 44, this.fontSize = 15, this.color = Pa.b600, this.radius = 14, this.border});
  final String name;
  final String? url;
  final double size, fontSize, radius;
  final Color color;
  final BoxBorder? border;
  @override
  Widget build(BuildContext context) {
    final letters = Text(moreInitials(name), style: PaType.disp(fontSize, height: 1, color: Colors.white, tracking: 0));
    return Container(
      width: size, height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), border: border),
      child: Stack(fit: StackFit.expand, children: [
        Center(child: letters),
        if (url != null && url!.isNotEmpty) Image.network(mediaUrl(url), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
      ]),
    );
  }
}

/// `.row` (link or `.static`): leading, a `.title` (15/700) over a `.sub`, trailing (the chevron for a link).
class MoreRow extends StatelessWidget {
  const MoreRow({super.key, this.leading, required this.title, this.sub, this.trailing, this.onTap, this.titleWeight = FontWeight.w700, this.subMaxLines, this.subBlock = false});
  /// The web's `span.sub` with `display: block` keeps its own 13/18.2 lines instead of the parent's 24px.
  final bool subBlock;
  final Widget? leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  final VoidCallback? onTap;
  final FontWeight titleWeight;
  final int? subMaxLines;
  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text(title, style: PaType.text(15, weight: titleWeight, color: Pa.ink, height: 1.3)),
          if (sub != null && sub!.isNotEmpty) Text(sub!, maxLines: subMaxLines, overflow: subMaxLines == null ? null : TextOverflow.ellipsis,
              // inline `span.sub` in a 16/24 block: 24px lines
              style: subBlock ? PaType.sub : PaType.sub.copyWith(height: 24 / 13, leadingDistribution: TextLeadingDistribution.even)),
        ])),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!]
        else if (onTap != null) ...[const SizedBox(width: 12), const PaIcon('chevron', size: 20, color: Pa.b300)],
      ]),
    );
    if (onTap == null) return row;
    return Material(color: Colors.transparent, child: PressScale(child: InkWell(onTap: onTap, hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent, child: row)));
  }
}

/// `.card.clip` holding rows split by `.sep`.
class MoreList extends StatelessWidget {
  const MoreList({super.key, required this.children, this.border});
  final List<Widget> children;
  final BoxBorder? border;
  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow, border: border),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 16), color: Pa.line),
            children[i],
          ],
        ]),
      );
}

/// Text painted with the `.grad` gradient (95deg b700, b600 45%, e500).
class MoreGradText extends StatelessWidget {
  const MoreGradText(this.text, {super.key, required this.style, this.block = false});
  final String text;
  final TextStyle style;
  /// A block element (`h2.disp.grad`): the gradient runs across the whole line, not just the words.
  final bool block;
  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(95), colors: [Pa.b700, Pa.b600, Pa.e500], stops: [0, .45, 1])
            .createShader(Rect.fromLTWH(0, 0, r.width, r.height)),
        child: block
            ? SizedBox(width: double.infinity, child: Text(text, style: style.copyWith(color: Colors.white)))
            : Text(text, style: style.copyWith(color: Colors.white)),
      );
}

/// A box painted with a CSS `radial-gradient(rx% ry% at x% y%, …)` (an ellipse sized from the box), with
/// rounded corners and an optional shadow; the child sits on top.
class MoreRadialBox extends StatelessWidget {
  const MoreRadialBox({super.key, required this.child, required this.rx, required this.ry, required this.at, required this.colors, required this.stops,
      this.radius = 22, this.shadow, this.padding = EdgeInsets.zero, this.border});
  final Widget child;
  final double rx, ry;
  /// The centre as fractions of the box (CSS `at 50% 0%` = Offset(.5, 0)).
  final Offset at;
  final List<Color> colors;
  final List<double> stops;
  final double radius;
  final List<BoxShadow>? shadow;
  final EdgeInsets padding;
  final BoxBorder? border;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(radius), boxShadow: shadow, border: border),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius),
          child: CustomPaint(painter: _RadialPainter(rx, ry, at, colors, stops), child: Padding(padding: padding, child: child)),
        ),
      );
}

class _RadialPainter extends CustomPainter {
  _RadialPainter(this.rx, this.ry, this.at, this.colors, this.stops);
  final double rx, ry;
  final Offset at;
  final List<Color> colors;
  final List<double> stops;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.last);
    canvas.save();
    canvas.translate(size.width * at.dx, size.height * at.dy);
    canvas.scale(rx * size.width, ry * size.height);
    final shader = RadialGradient(colors: colors, stops: stops).createShader(Rect.fromCircle(center: Offset.zero, radius: 1));
    canvas.drawRect(const Rect.fromLTWH(-4, -4, 8, 8), Paint()..shader = shader);
    canvas.restore();
  }
  @override
  bool shouldRepaint(_RadialPainter old) => old.rx != rx || old.ry != ry || old.at != at || old.colors != colors;
}

