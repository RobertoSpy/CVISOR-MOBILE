import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../api/api.dart';
import '../theme/tokens.dart';

/// A tone of the paper covers (StudentCover.tsx TONES): ground gradient, four circles, wave fill.
class CoverTone {
  const CoverTone(this.from, this.to, this.c1, this.c2, this.c3, this.c4, this.wave);
  final Color from, to, c1, c2, c3, c4, wave;

  static const blue = CoverTone(Pa.b100, Pa.b300, Pa.b200, Pa.b300, Pa.b400, Pa.b600, Color(0xFFDDE8FF));
  static const deep = CoverTone(Pa.b200, Pa.b500, Pa.b300, Pa.b400, Pa.b600, Pa.b900, Color(0xFFC4D9FF));
  static const sky = CoverTone(Pa.b50, Pa.b200, Pa.b100, Pa.b200, Pa.b300, Pa.b500, Color(0xFFEEF4FF));
  static const amber = CoverTone(Color(0xFFFFF4DC), Color(0xFFFBBF24), Pa.a200, Color(0xFFFBBF24), Pa.a500, Color(0xFFD97706), Color(0xFFFFF4DC));
  static const em = CoverTone(Pa.e100, Pa.e300, Pa.e200, Pa.e300, Pa.e500, Pa.e800, Color(0xFFD1FAE5));

  /// toneFor(type) of the web app.
  static CoverTone forType(String? type) => switch (type) {
        'petrecere' => amber,
        'recrutare' => em,
        'anunt' => sky,
        'sedinta' => deep,
        _ => blue,
      };
}

int _hash(Object seed) {
  var h = 0;
  for (final ch in seed.toString().runes) {
    h = (h * 31 + ch) & 0xFFFFFFFF;
  }
  return h;
}

/// The paper cover of an event (StudentCover.tsx): the tone's ground, four nested circles toward the
/// right with a flat paper shadow, the two-layer wave on large covers, or the banner when there is one.
class PaCover extends StatelessWidget {
  const PaCover({super.key, this.tone = CoverTone.blue, this.height = 140, this.seed = 0, this.wave = false, this.banner, this.child, this.radius = 0});

  final CoverTone tone;
  final double height;
  final Object seed;
  final bool wave;
  final String? banner;
  final Widget? child;
  final double radius;

  static const _waveSvg =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 390 100" preserveAspectRatio="none">'
      '<path d="M0 46 C 70 20, 140 70, 210 44 S 330 18, 390 40 L390 100 L0 100 Z" fill="#FILL" fill-opacity=".9"/>'
      '<path d="M0 72 C 80 52, 170 92, 250 66 S 350 52, 390 64 L390 100 L0 100 Z" fill="#ffffff" fill-opacity=".55"/></svg>';

  @override
  Widget build(BuildContext context) {
    final size = (height * 1.05).roundToDouble();
    final shift = (_hash(seed) % 70) - 35;
    final waveFill = (tone.wave.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0');
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        height: height,
        child: LayoutBuilder(builder: (context, c) {
          double at(double offset) => c.maxWidth * 0.55 + shift + offset;
          Widget circle(double left, double top, double d, Color color) => Positioned(
                left: left, top: top, width: d, height: d,
                child: DecoratedBox(decoration: BoxDecoration(color: color, shape: BoxShape.circle,
                    boxShadow: const [BoxShadow(color: Color(0x14102878), offset: Offset(-6, 8))])),
              );
          return Stack(clipBehavior: Clip.hardEdge, children: [
            Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: cssLinearGradient(160, Size(c.maxWidth, height), [tone.from, tone.to])))),
            if (banner != null && banner!.isNotEmpty)
              Positioned.fill(child: Image.network(mediaUrl(banner), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()))
            else ...[
              circle(at(-size * 0.25), -size * 0.48, size, tone.c1),
              circle(at(-size * 0.1), -size * 0.21, size * 0.7, tone.c2),
              circle(at(size * 0.06), size * 0.02, size * 0.44, tone.c3),
              circle(at(size * 0.18), size * 0.19, size * 0.23, tone.c4),
            ],
            if (wave)
              Positioned(left: 0, right: 0, bottom: -1, height: height * 0.46,
                child: SvgPicture.string(_waveSvg.replaceFirst('FILL', waveFill), fit: BoxFit.fill)),
            ?child,
          ]);
        }),
      ),
    );
  }
}

/// A CSS `linear-gradient(<deg>, …)` on a box of [size]: the gradient line runs through the centre at
/// that angle and is as long as CSS makes it (|w·sin| + |h·cos|), so the colours fall where the browser puts them.
LinearGradient cssLinearGradient(double deg, Size size, List<Color> colors, [List<double>? stops]) {
  final a = deg * math.pi / 180;
  final dx = math.sin(a), dy = -math.cos(a);
  final half = (size.width * dx.abs() + size.height * dy.abs()) / 2;
  final ax = size.width == 0 ? 0.0 : dx * half / (size.width / 2);
  final ay = size.height == 0 ? 0.0 : dy * half / (size.height / 2);
  return LinearGradient(begin: Alignment(-ax, -ay), end: Alignment(ax, ay), colors: colors, stops: stops);
}

/// shared/components/app/PaCover.tsx: the cover of event cards in strips, shares and video posters
/// (not StudentCover): the kind's ground and three circles at a seeded offset, or the banner.
class AppCover extends StatelessWidget {
  const AppCover({super.key, this.type, required this.seed, this.banner, this.height = 128, this.child});
  final String? type;
  final Object seed;
  final String? banner;
  final double height;
  final Widget? child;

  static const _tones = {
    'autodezvoltare': [Pa.b100, Pa.b200, Pa.b300, Pa.b600],
    'recrutare': [Pa.e100, Pa.e200, Pa.e300, Pa.e500],
    'petrecere': [Color(0xFFFFF1D1), Pa.a200, Color(0xFFFBBF24), Pa.a500],
    'anunt': [Pa.b50, Pa.b100, Pa.b200, Pa.b500],
    'sedinta': [Pa.b200, Pa.b300, Pa.b500, Pa.b800],
  };

  @override
  Widget build(BuildContext context) {
    final t = _tones[type] ?? _tones['autodezvoltare']!;
    var h = 0;
    for (final ch in seed.toString().codeUnits) { h = (h * 31 + ch) & 0xFFFFFFFF; }
    final x = 40.0 + (h % 200);
    Widget circle(double left, double top, double d, Color c) => Positioned(left: left, top: top, width: d, height: d,
        child: DecoratedBox(decoration: BoxDecoration(color: c, shape: BoxShape.circle, boxShadow: const [BoxShadow(color: Color(0x14102878), offset: Offset(-6, 8))])));
    return SizedBox(
      height: height,
      child: ClipRect(child: Stack(clipBehavior: Clip.hardEdge, children: [
        Positioned.fill(child: ColoredBox(color: t[0])),
        if (banner != null && banner!.isNotEmpty)
          Positioned.fill(child: Image.network(mediaUrl(banner), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()))
        else ...[
          circle(x, -60, 180, t[1]),
          circle(x + 36, -16, 110, t[2]),
          circle(x + 64, 22, 58, t[3]),
        ],
        ?child,
      ])),
    );
  }
}

/// CSS `radial-gradient(<rx>% <ry>% at <x>% <y>%, …)`: an ellipse with radii rx·width and ry·height
/// centred at the given point of the box (Flutter's RadialGradient is a circle, so it is stretched).
class CssRadialGradient extends RadialGradient {
  CssRadialGradient({required Size size, required double rx, required double ry, required Alignment at, required super.colors, super.stops})
      : super(center: at, radius: ry * size.height / (size.shortestSide == 0 ? 1 : size.shortestSide),
          transform: _EllipseX(rx * size.width / (ry * size.height == 0 ? 1 : ry * size.height), at));
}

class _EllipseX extends GradientTransform {
  const _EllipseX(this.sx, this.at);
  final double sx;
  final Alignment at;
  @override
  Matrix4 transform(Rect bounds, {TextDirection? textDirection}) {
    final c = at.withinRect(bounds);
    return Matrix4.translationValues(c.dx, c.dy, 0)..multiply(Matrix4.diagonal3Values(sx, 1, 1))..multiply(Matrix4.translationValues(-c.dx, -c.dy, 0));
  }
}
