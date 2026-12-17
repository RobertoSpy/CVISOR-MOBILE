import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'pa_icon_paths.dart';
import 'extra_icons.dart';

/// The stroke icons of the web app (PaIcon.tsx): the same SVG paths, 24px grid, stroke 1.8, round caps.
/// The colour follows the surrounding text colour unless one is given, as `currentColor` does on the web.
class PaIcon extends StatelessWidget {
  const PaIcon(this.name, {super.key, this.size = 22, this.color, this.strokeWidth = 1.8, this.fill = false});

  final String name;
  /// `style={{ fill: "currentColor" }}`: the shape is filled with the stroke colour (a saved heart).
  final bool fill;
  final double size;
  final Color? color;
  final double strokeWidth;

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  @override
  Widget build(BuildContext context) {
    final path = paIconPaths[name] ?? extraIconPaths[name];
    assert(path != null, 'Unknown icon "$name"');
    final c = color ?? DefaultTextStyle.of(context).style.color ?? const Color(0xFF132A63);
    final opacity = c.a;
    final svg = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="${fill ? _hex(c) : 'none'}" fill-opacity="${fill ? opacity : 0}" stroke="${_hex(c)}" stroke-opacity="$opacity" '
        'stroke-width="$strokeWidth" stroke-linecap="round" stroke-linejoin="round"><path d="${path ?? ''}"/></svg>';
    return SizedBox(width: size, height: size, child: SvgPicture.string(svg, width: size, height: size));
  }
}
