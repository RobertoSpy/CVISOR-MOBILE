import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/ui/cover.dart' show CssRadialGradient;
import 'landing_motion.dart' show PaperEased, paperScreenTop, reducedMotion;

/// PaperRibbon.tsx with the `.sub-main` backdrop: a folded paper ribbon zig-zags down the page behind the content
/// and unrolls with the scroll. x runs 0..1000 across the width; y is in pixels of the page's height
/// (rounded to 50, at least 600), so the folds keep their size. Each leg is one flat face; neighbours alternate
/// tone and meet on a white crease. A narrower, darker strip runs over it on another rhythm.
class PaperBackdrop extends StatelessWidget {
  const PaperBackdrop({super.key, this.height, this.legs = true});
  /// The folded paper strips. Off, only the soft glow is left: nothing pokes out beside the cards of a
  /// narrow text page and nothing is repainted while it scrolls.
  final bool legs;
  /// The web page's <main> height when this page is still shorter than it: the ribbon is laid out for it
  /// (fold count, rhythm, the scroll reveal) and cut at the real bottom.
  final double? height;

  @override
  Widget build(BuildContext context) => !legs
      ? const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: Alignment(.56, -.7), radius: 1.1, colors: [Color(0xFFFFFFFF), Color(0xFFEEF4FF), Color(0x00F3F6FB)], stops: [0, .48, .82]))))
      : RepaintBoundary(child: _folded(context));

  Widget _folded(BuildContext context) => IgnorePointer(
        child: LayoutBuilder(builder: (context, c) {
          final real = c.biggest;
          final size = Size(real.width, height ?? real.height);
          // .sub-main: radial-gradient(70% 640px at 78% 260px, #fff 0%, #eef4ff 48%, transparent 82%)
          // Built outside PaperEased so scrolling never re-creates CssRadialGradient or repaints either layer.
          final glowLayer = Positioned.fill(
            child: RepaintBoundary(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: CssRadialGradient(
                    size: size,
                    rx: .7,
                    ry: size.height == 0 ? 1 : 640 / size.height,
                    at: Alignment(.56, size.height == 0 ? 0 : 260 / size.height * 2 - 1),
                    colors: const [Color(0xFFFFFFFF), Color(0xFFEEF4FF), Color(0x00F3F6FB)],
                    stops: const [0, .48, .82],
                  ),
                ),
              ),
            ),
          );
          final ribbonLayer = RepaintBoundary(
            child: CustomPaint(size: size, painter: const _RibbonPainter()),
          );
          final reduced = reducedMotion(context);
          return ClipRect(
            child: OverflowBox(
              alignment: Alignment.topCenter,
              minHeight: size.height,
              maxHeight: size.height,
              child: Stack(
                children: [
                  glowLayer,
                  if (reduced)
                    Positioned.fill(child: ribbonLayer)
                  else
                    Positioned.fill(
                      child: PaperEased(
                        scroll: Scrollable.maybeOf(context)?.position,
                        // PaperScroll: --rb = clamp((0.75 * viewport height - top of the flow) / flow height).
                        target: (context) {
                          final top = paperScreenTop(context.findRenderObject());
                          if (top == null) return null;
                          final vh = MediaQuery.sizeOf(context).height;
                          return (
                            size.height <= 0 ? 1.0 : ((vh * .75 - top) / size.height).clamp(0.0, 1.0),
                            top + size.height < 0 || top > vh,
                          );
                        },
                        builder: (context, rb) => ClipRect(
                          clipper: _TopFractionClipper(rb),
                          child: ribbonLayer,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
      );
}

class _TopFractionClipper extends CustomClipper<Rect> {
  const _TopFractionClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width, size.height * fraction.clamp(0.0, 1.0));

  @override
  bool shouldReclip(_TopFractionClipper oldClipper) => oldClipper.fraction != fraction;
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter();
  static const _hi = [790, 850, 860, 840, 850, 860, 845, 855, 850, 860];
  static const _lo = [160, 140, 150, 130, 150, 140, 160, 135, 150, 140];
  static const _hi2 = [900, 930, 910, 925, 905];
  static const _lo2 = [60, 90, 70, 100, 80];
  static const _a = [Color(0xFFE9F1FF), Color(0xFFD3E3FF)];
  static const _b = [Color(0xFFCFE0FF), Color(0xFFBCD4FF)];
  static const _c = [Color(0xFF8FB6FF), Color(0xFF6A9FFC)];
  static const _d = [Color(0xFF5B92F8), Color(0xFF3F80F6)];

  @override
  void paint(Canvas canvas, Size size) {
    // The ResizeObserver height: 50px steps, at least 600; the viewBox stretches to the real box.
    final h = math.max(600, (size.height / 50).round() * 50).toDouble();
    final sx = size.width / 1000, sy = size.height / h;
    final n = math.max(2, (h / 820).round());
    final step = h / n;
    final wide = <Offset>[], thin = <Offset>[];
    for (var i = 0; i <= n; i++) {
      final even = i % 2 == 0;
      wide.add(Offset((i == n ? 520 : even ? _hi[(i ~/ 2) % _hi.length] : _lo[((i - 1) ~/ 2) % _lo.length]).toDouble(), (i * step).roundToDouble()));
      thin.add(Offset((i == n ? 600 : even ? _lo2[(i ~/ 2) % _lo2.length] : _hi2[((i - 1) ~/ 2) % _hi2.length]).toDouble(), (i * step + step * .3).roundToDouble()));
    }
    _legs(canvas, sx, sy, wide, 70, _a, _b, .8);
    _legs(canvas, sx, sy, thin, 20, _c, _d, .6);
  }

  Path _face(double sx, double sy, Offset p0, Offset p1, double half, [double dx = 0, double dy = 0]) => Path()
    ..moveTo((p0.dx + dx) * sx, (p0.dy - half + dy) * sy)
    ..lineTo((p1.dx + dx) * sx, (p1.dy - half + dy) * sy)
    ..lineTo((p1.dx + dx) * sx, (p1.dy + half + dy) * sy)
    ..lineTo((p0.dx + dx) * sx, (p0.dy + half + dy) * sy)
    ..close();

  void _legs(Canvas canvas, double sx, double sy, List<Offset> points, double half, List<Color> gradA, List<Color> gradB, double crease) {
    final shadow = Paint()..color = const Color(0x12102878); // rgba(16,40,120,.07), offset down-left
    for (var i = 0; i < points.length - 1; i++) {
      canvas.drawPath(_face(sx, sy, points[i], points[i + 1], half, -7, 13), shadow);
    }
    for (var i = 0; i < points.length - 1; i++) {
      final path = _face(sx, sy, points[i], points[i + 1], half);
      // linearGradient x1=0 y1=0 x2=1 y2=1 in the face's bounding box
      final paint = Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: i.isOdd ? gradB : gradA).createShader(path.getBounds());
      canvas.drawPath(path, paint);
    }
    final line = Paint()..color = Colors.white.withValues(alpha: crease)..strokeWidth = 2.5;
    for (final p in points.sublist(1, points.length - 1)) {
      canvas.drawLine(Offset(p.dx * sx, (p.dy - half) * sy), Offset(p.dx * sx, (p.dy + half) * sy), line);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
