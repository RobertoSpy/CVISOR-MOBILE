import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// The celebration behind the badge and season cards (canvas-confetti on the web), made bigger for the phone:
// a burst from the middle, a cannon from each side and a short rain, then rays and rings around the medal.

const _colors = [Color(0xFF3B82F6), Color(0xFF60A5FA), Color(0xFFFFFFFF), Color(0xFFFFD700), Color(0xFFFF8C00), Color(0xFF10B981), Color(0xFFEC4899)];

enum _Shape { paper, dot, streamer, star }

class _Piece {
  _Piece(math.Random r, {required this.from, required double angle, required double speed, required this.delay})
      : vx = math.cos(angle) * speed,
        vy = math.sin(angle) * speed,
        color = _colors[r.nextInt(_colors.length)],
        shape = switch (r.nextInt(10)) { < 5 => _Shape.paper, < 7 => _Shape.dot, < 9 => _Shape.streamer, _ => _Shape.star },
        size = 6 + r.nextDouble() * 7,
        spin = (r.nextDouble() - .5) * 14,
        flip = 4 + r.nextDouble() * 9,
        sway = 6 + r.nextDouble() * 18,
        phase = r.nextDouble() * math.pi * 2,
        drag = 1.5 + r.nextDouble() * 1.3;

  /// Launch point as a fraction of the screen.
  final Offset from;
  final double vx, vy, delay, size, spin, flip, sway, phase, drag;
  final Color color;
  final _Shape shape;
}

List<_Piece> _pieces() {
  final r = math.Random();
  double between(double a, double b) => a + r.nextDouble() * (b - a);
  double deg(double d) => d * math.pi / 180;
  return [
    // the burst behind the medal
    for (var i = 0; i < 110; i++)
      _Piece(r, from: const Offset(.5, .34), angle: between(0, math.pi * 2), speed: between(250, 1150), delay: between(.18, .26)),
    // two volleys from the lower corners
    for (var volley = 0; volley < 2; volley++)
      for (var i = 0; i < 80; i++)
        _Piece(r,
            from: Offset(i.isEven ? -.02 : 1.02, .78),
            angle: deg(i.isEven ? between(-80, -45) : between(-135, -100)),
            speed: between(900, 2100),
            delay: volley * .75 + between(0, .18)),
    // and what is left drifts down from the top
    for (var i = 0; i < 70; i++) _Piece(r, from: Offset(r.nextDouble(), -.04), angle: deg(between(60, 120)), speed: between(20, 120), delay: between(1, 2.6)),
  ];
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.time) : super(repaint: time);
  final List<_Piece> pieces;
  final Animation<double> time;

  static final Path _star = () {
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5, radius = i.isEven ? 1.0 : .45;
      final p = Offset(math.cos(a) * radius, math.sin(a) * radius);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }();

  @override
  void paint(Canvas canvas, Size size) {
    const gravity = 900.0;
    final now = time.value * _Celebration.seconds;
    final paint = Paint();
    for (final p in pieces) {
      final t = now - p.delay;
      if (t <= 0) continue;
      // thrown with air drag: fast at first, then floating down at gravity / drag
      final decay = (1 - math.exp(-p.drag * t)) / p.drag;
      final x = p.from.dx * size.width + p.vx * decay + math.sin(p.phase + t * 3) * p.sway * math.min(1, t);
      final y = p.from.dy * size.height + (p.vy - gravity / p.drag) * decay + gravity / p.drag * t;
      final fade = math.min(1.0, (_Celebration.seconds - now) / .9);
      if (y > size.height + 30 || fade <= 0) continue;
      final side = math.cos(p.phase + t * p.flip);
      // the back of the paper is darker, which reads as tumbling
      paint
        ..color = (side < 0 ? Color.lerp(p.color, const Color(0xFF1E3A8A), .28)! : p.color).withValues(alpha: fade)
        ..style = PaintingStyle.fill;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(p.phase + t * p.spin);
      switch (p.shape) {
        case _Shape.paper:
          canvas.scale(1, side.abs().clamp(.12, 1.0));
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: p.size * 1.25, height: p.size * .8), const Radius.circular(1.5)), paint);
        case _Shape.dot:
          canvas.scale(side.abs().clamp(.2, 1.0), 1);
          canvas.drawCircle(Offset.zero, p.size * .46, paint);
        case _Shape.streamer:
          final wave = math.sin(t * p.flip) * p.size * .7;
          canvas.drawPath(
              Path()
                ..moveTo(-p.size * 1.6, 0)
                ..cubicTo(-p.size * .6, wave, p.size * .6, -wave, p.size * 1.6, 0),
              paint
                ..style = PaintingStyle.stroke
                ..strokeCap = StrokeCap.round
                ..strokeWidth = p.size * .32);
        case _Shape.star:
          canvas.scale(p.size * .8);
          canvas.drawPath(_star, paint);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.pieces != pieces;
}

/// Confetti over [child], with two taps of haptics. Nothing moves when the system asks for reduced motion.
class Celebration extends StatefulWidget {
  const Celebration({super.key, required this.child});
  final Widget child;
  @override
  State<Celebration> createState() => _Celebration();
}

class _Celebration extends State<Celebration> with SingleTickerProviderStateMixin {
  static const seconds = 5.0;
  late final AnimationController _time = AnimationController(vsync: this, duration: const Duration(seconds: 5));
  late final List<_Piece> _confetti = _pieces();
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started || MediaQuery.disableAnimationsOf(context)) return;
    _started = true;
    _time.forward();
    HapticFeedback.heavyImpact();
    // the second volley: a ticker listener, so closing the card leaves no timer behind
    var tapped = false;
    _time.addListener(() {
      if (tapped || _time.value * seconds < .8) return;
      tapped = true;
      HapticFeedback.mediumImpact();
    });
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        widget.child,
        if (_started) IgnorePointer(child: RepaintBoundary(child: CustomPaint(painter: _ConfettiPainter(_confetti, _time), size: Size.infinite))),
      ]);
}

class _RaysPainter extends CustomPainter {
  _RaysPainter(this.time) : super(repaint: time);
  final Animation<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero), radius = size.width / 2;
    final t = time.value * 12; // seconds
    final grow = Curves.easeOutCubic.transform((t / .9).clamp(0.0, 1.0));
    final rays = Paint()
      ..shader = RadialGradient(colors: [const Color(0x66FBBF24), const Color(0x2660A5FA), const Color(0x0060A5FA)], stops: const [.25, .65, 1])
          .createShader(Rect.fromCircle(center: center, radius: radius));
    for (var i = 0; i < 14; i++) {
      final a = i * math.pi / 7 + t * .35;
      canvas.drawPath(
          Path()
            ..moveTo(center.dx, center.dy)
            ..arcTo(Rect.fromCircle(center: center, radius: radius * grow), a, math.pi / 16, false)
            ..close(),
          rays);
    }
    for (var i = 0; i < 3; i++) {
      final wave = (t - .25 - i * .3) / 1.1;
      if (wave <= 0 || wave >= 1) continue;
      canvas.drawCircle(
          center,
          radius * (.3 + .7 * Curves.easeOut.transform(wave)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * (1 - wave)
            ..color = (i.isEven ? const Color(0xFF3B82F6) : const Color(0xFFFBBF24)).withValues(alpha: 1 - wave));
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => false;
}

/// The medal of a celebration card: it spins in with a bounce, over turning rays and expanding rings.
class CelebrationMedal extends StatefulWidget {
  const CelebrationMedal({super.key, required this.child, this.size = 112});
  final Widget child;
  final double size;
  @override
  State<CelebrationMedal> createState() => _CelebrationMedalState();
}

class _CelebrationMedalState extends State<CelebrationMedal> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(vsync: this, duration: const Duration(seconds: 12));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = .2;
    } else if (!_time.isAnimating && _time.value == 0) {
      _time.forward();
    }
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: widget.size,
        child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
          Positioned.fill(
            left: -widget.size * .6,
            right: -widget.size * .6,
            top: -widget.size * .6,
            bottom: -widget.size * .6,
            child: IgnorePointer(child: CustomPaint(painter: _RaysPainter(_time))),
          ),
          AnimatedBuilder(
            animation: _time,
            child: widget.child,
            builder: (context, child) {
              final t = _time.value * 12;
              final pop = ((t - .2) / 1.0).clamp(0.0, 1.0);
              final scale = Curves.elasticOut.transform(pop);
              // a full turn around the vertical axis on the way in, then a slow float
              final turn = (1 - Curves.easeOutCubic.transform(pop)) * math.pi * 2;
              return Transform.translate(
                offset: Offset(0, math.sin(t * 2.2) * 4 * pop),
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, .0015)
                    ..rotateY(turn)
                    ..scaleByDouble(scale, scale, scale, 1),
                  child: child,
                ),
              );
            },
          ),
        ]),
      );
}

/// A line of a celebration card that rises into place after [delay] milliseconds.
class CelebrationRise extends StatelessWidget {
  const CelebrationRise({super.key, required this.delay, required this.child});
  final int delay;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: delay + 420),
      curve: Interval(delay / (delay + 420), 1, curve: Curves.easeOutBack),
      child: child,
      builder: (context, v, child) => Opacity(opacity: v.clamp(0.0, 1.0), child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: child)),
    );
  }
}
