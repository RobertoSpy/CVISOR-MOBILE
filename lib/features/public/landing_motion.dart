import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/motion.dart';

double phase(double value, double start, double end) =>
    ((value - start) / (end - start)).clamp(0, 1).toDouble();
bool reducedMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context);

/// React `.rec` (`@keyframes pt-blink { to { visibility: hidden } }` 1.2s steps(2, start) infinite).
class BlinkingRecDot extends StatefulWidget {
  const BlinkingRecDot({super.key, this.size = 9});
  final double size;
  @override
  State<BlinkingRecDot> createState() => _BlinkingRecDotState();
}

class _BlinkingRecDotState extends State<BlinkingRecDot>
    with SingleTickerProviderStateMixin {
  late final _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final run =
        !reducedMotion(context) && TickerMode.valuesOf(context).enabled;
    if (run && !_ctrl.isAnimating) {
      _ctrl.repeat();
    } else if (!run && _ctrl.isAnimating) {
      _ctrl.stop();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: AnimatedBuilder(
    animation: _ctrl,
    builder: (context, child) => Opacity(
      opacity: reducedMotion(context) || _ctrl.value < .5 ? 1 : 0,
      child: child,
    ),
    child: Container(
      width: widget.size,
      height: widget.size,
      decoration: const BoxDecoration(
        color: Color(0xFFEF4444),
        shape: BoxShape.circle,
      ),
    ),
  ));
}

/// React `.uni`: 4 paper-cut university layers rising at parallax depths 30/60/90/120px on scroll.
class LandingFacultyMotion extends StatelessWidget {
  const LandingFacultyMotion({super.key, required this.scroll});
  final ScrollController scroll;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 340),
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < 4; i++)
            PaperReveal(
              scroll: scroll,
              depth: (i + 1) * .85,
              child: SvgPicture.asset(
                'assets/images/landing-faculty-$i.svg',
                fit: BoxFit.contain,
              ),
            ),
        ],
      ),
    ),
  );
}

/// React PartnersStrip + partners.module.css:
/// Vanishing-point racetrack with 14 straight+curved rails, rushing blue/emerald dashes,
/// 16 outward speed streaks, CVisor bulb at the vanishing point, and 8 racers (organizations
/// in blue, discount partners in emerald) arriving from behind the camera, braking with
/// their logo & dark pill name, then speeding off into the distance. Press/hold freezes the track.
class LandingPartnerMotion extends StatefulWidget {
  const LandingPartnerMotion({
    super.key,
    required this.scroll,
    this.names = const [],
    this.items = const [],
    this.orgLabel,
    this.partnerLabel,
  });
  final ScrollController scroll;
  final List<String> names;
  final List<Map<String, dynamic>> items;
  final String? orgLabel, partnerLabel;
  @override
  State<LandingPartnerMotion> createState() => _PartnerMotionState();
}

class _RacerEntry {
  const _RacerEntry({
    required this.name,
    required this.logoUrl,
    required this.isPartner,
  });
  final String name;
  final String logoUrl;
  final bool isPartner;
}

class _PartnerMotionState extends State<LandingPartnerMotion>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  // 16s master lap — dashes (0.5s) and streaks (~1.1s) derive from the same ticker so only 1 vsync runs.
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  );
  bool _resumed = true;
  bool _held = false;

  void _update() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final visible =
        top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
    final run =
        _resumed &&
        !_held &&
        visible &&
        !reducedMotion(context) &&
        TickerMode.valuesOf(context).enabled;
    if (run && !_controller.isAnimating) {
      _controller.repeat();
    }
    if (!run && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.scroll.addListener(_update);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _update());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _update();
  }

  @override
  void didUpdateWidget(LandingPartnerMotion old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll.removeListener(_update);
      widget.scroll.addListener(_update);
    }
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_update);
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  List<_RacerEntry> _buildRacers() {
    if (widget.items.isNotEmpty) {
      final partners = widget.items
          .where((e) => str(e['kind']) == 'partner')
          .toList();
      final orgs = widget.items
          .where((e) => str(e['kind']) != 'partner')
          .toList();
      final field = <_RacerEntry>[];
      var oi = 0, pi = 0;
      while (field.length < 8 && (oi < orgs.length || pi < partners.length)) {
        Map<String, dynamic>? next;
        if (field.length.isEven) {
          next = oi < orgs.length
              ? orgs[oi++]
              : (pi < partners.length ? partners[pi++] : null);
        } else {
          next = pi < partners.length
              ? partners[pi++]
              : (oi < orgs.length ? orgs[oi++] : null);
        }
        if (next != null) {
          field.add(
            _RacerEntry(
              name: str(next['name']),
              logoUrl: str(next['logoUrl']),
              isPartner: str(next['kind']) == 'partner',
            ),
          );
        }
      }
      if (field.isEmpty) return const [];
      return [for (var i = 0; i < 8; i++) field[i % field.length]];
    }
    if (widget.names.isEmpty) return const [];
    return [
      for (var i = 0; i < 8; i++)
        _RacerEntry(
          name: widget.names[i % widget.names.length],
          logoUrl: '',
          isPartner: i.isOdd,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final racers = _buildRacers();
    if (reducedMotion(context) || racers.isEmpty) {
      return const SizedBox.shrink();
    }
    // Exact React PartnersStrip LANES: (start, stop, drift, end, tailAngleDeg)
    const lanes = [
      (Offset(-.14, 1.18), Offset(.28, .70), Offset(.31, .66), Offset(.49, .47), 145.0),
      (Offset(1.16, -.22), Offset(.72, .24), Offset(.69, .27), Offset(.51, .45), -35.0),
      (Offset(1.18, 1.16), Offset(.72, .71), Offset(.69, .67), Offset(.51, .47), 35.0),
      (Offset(-.16, -.20), Offset(.29, .25), Offset(.32, .28), Offset(.49, .45), -145.0),
    ];
    const arriveCurve = Cubic(0.16, 1.0, 0.3, 1.0);
    const driftCurve = Cubic(0.37, 0.0, 0.63, 1.0);
    const departCurve = Cubic(0.7, 0.0, 0.84, 0.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.orgLabel != null && widget.partnerLabel != null) ...[
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 20,
            runSpacing: 8,
            children: [
              _LegendDot(color: const Color(0xFF2563EB), label: widget.orgLabel!),
              _LegendDot(color: const Color(0xFF10B981), label: widget.partnerLabel!),
            ],
          ),
          const SizedBox(height: 20),
        ],
        ExcludeSemantics(
          child: PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
            onTapDown: (_) {
              _held = true;
              _update();
            },
            onTapUp: (_) {
              _held = false;
              _update();
            },
            onTapCancel: () {
              _held = false;
              _update();
            },
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(36),
                border: Border.all(color: const Color(0x4794A3B8)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x592563EB),
                    blurRadius: 60,
                    spreadRadius: -36,
                    offset: Offset(0, 32),
                  ),
                ],
              ),
              child: SizedBox(
                height: 340,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(30),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFFEEF3FB), Color(0xFFF7F9FD), Color(0xFFE9F1FB)],
                        stops: [0, .46, 1],
                      ),
                    ),
                    child: LayoutBuilder(
                      builder: (context, box) {
                        final av = (box.maxWidth * .09).clamp(54.0, 82.0);
                        // Its own layer: the 16s race repaints only itself, not the page around it.
                        return RepaintBoundary(child: AnimatedBuilder(
                          animation: _controller,
                          builder: (context, _) {
                            final lap = _controller.value; // 0..1 over 16s
                            return Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: _PartnerTrackPainter(lap),
                                  ),
                                ),
                                // Vanishing point bulb mark
                                Positioned(
                                  left: box.maxWidth * .5 - 16,
                                  top: box.maxHeight * .46 - 24,
                                  child: Opacity(
                                    opacity: .9,
                                    child: Image.asset(
                                      'assets/images/logo-bulb.png',
                                      width: 32,
                                      height: 48,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                                for (var i = 0; i < racers.length; i++)
                                  Builder(
                                    builder: (context) {
                                      // Exact React race keyframes (16s lap, staggered by i/8 = 2s):
                                      // 0..3.75% arrive, 3.75..11.88% drift, 11.88..15.94% depart, >15.94% hidden
                                      final p = (lap - i / 8 + 1) % 1;
                                      if (p > .162) return const SizedBox.shrink();
                                      final lane = lanes[i % lanes.length];
                                      final racer = racers[i];
                                      final ring = racer.isPartner
                                          ? const Color(0xD910B981)
                                          : const Color(0xD92563EB);

                                      late final Offset pos;
                                      late final double sc;
                                      late final double op;
                                      if (p < .0375) {
                                        final k = arriveCurve.transform(p / .0375);
                                        pos = Offset.lerp(lane.$1, lane.$2, k)!;
                                        sc = 2.8 + (1.0 - 2.8) * k;
                                        op = k;
                                      } else if (p < .1188) {
                                        final k = driftCurve.transform((p - .0375) / (.1188 - .0375));
                                        pos = Offset.lerp(lane.$2, lane.$3, k)!;
                                        sc = 1.0 + (.9 - 1.0) * k;
                                        op = 1.0;
                                      } else {
                                        final k = departCurve.transform(((p - .1188) / (.1594 - .1188)).clamp(0, 1));
                                        pos = Offset.lerp(lane.$3, lane.$4, k)!;
                                        sc = .9 + (.06 - .9) * k;
                                        op = (1 - k).clamp(0, 1);
                                      }
                                      if (op <= 0.01) return const SizedBox.shrink();

                                      // Exact React raceTail: 0%: 0.9 -> 3.75%: 0 -> 11.56%: 0 -> 13.5%: 0.85 -> 15.94%: 0
                                      final double tailOp;
                                      if (p < .0375) {
                                        tailOp = .9 * (1 - p / .0375);
                                      } else if (p < .1156) {
                                        tailOp = 0;
                                      } else if (p < .135) {
                                        tailOp = .85 * ((p - .1156) / (.135 - .1156));
                                      } else {
                                        tailOp = (.85 * (1 - (p - .135) / (.1594 - .135))).clamp(0, 1);
                                      }

                                      // Exact React raceName: 4.06%..5.31% in, 5.31%..10.94% hold, 10.94%..12.19% out
                                      final double nameOp;
                                      if (p < .0406 || p > .1219) {
                                        nameOp = 0;
                                      } else if (p < .0531) {
                                        nameOp = (p - .0406) / (.0531 - .0406);
                                      } else if (p <= .1094) {
                                        nameOp = 1;
                                      } else {
                                        nameOp = 1 - (p - .1094) / (.1219 - .1094);
                                      }

                                      final initials = racer.name
                                          .split(RegExp(r'\s+'))
                                          .where((w) => w.isNotEmpty)
                                          .take(2)
                                          .map((w) => w[0].toUpperCase())
                                          .join();

                                      return Positioned(
                                        left: pos.dx * box.maxWidth - av / 2,
                                        top: pos.dy * box.maxHeight - av / 2,
                                        child: Opacity(
                                          opacity: op,
                                          child: Transform.scale(
                                            scale: sc,
                                            child: SizedBox(
                                              width: av,
                                              height: av,
                                              child: Stack(
                                                clipBehavior: Clip.none,
                                                alignment: Alignment.center,
                                                children: [
                                                  // Motion tail pointing back along lane
                                                  if (tailOp > 0.02)
                                                    Positioned(
                                                      left: av / 2,
                                                      top: av * .27,
                                                      child: Transform(
                                                        alignment: Alignment.centerLeft,
                                                        transform: Matrix4.rotationZ(lane.$5 * math.pi / 180),
                                                        child: Opacity(
                                                          opacity: tailOp,
                                                          child: Container(
                                                            width: av * 2.2,
                                                            height: av * .46,
                                                            decoration: BoxDecoration(
                                                              borderRadius: BorderRadius.circular(999),
                                                              gradient: LinearGradient(
                                                                colors: [ring, ring.withValues(alpha: 0)],
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  // Circular ringed avatar
                                                  Container(
                                                    width: av,
                                                    height: av,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: Colors.white,
                                                      boxShadow: [
                                                        const BoxShadow(color: Colors.white, spreadRadius: 2),
                                                        BoxShadow(color: ring, spreadRadius: 4),
                                                        BoxShadow(color: ring.withValues(alpha: .5), blurRadius: 20, spreadRadius: -2),
                                                        const BoxShadow(color: Color(0x590F172A), blurRadius: 20, spreadRadius: -8, offset: Offset(0, 12)),
                                                      ],
                                                    ),
                                                    child: ClipOval(
                                                      child: racer.logoUrl.isNotEmpty
                                                          ? Image.network(
                                                              mediaUrl(racer.logoUrl),
                                                              fit: BoxFit.cover,
                                                              errorBuilder: (_, _, _) => _RacerFallback(initials: initials, isPartner: racer.isPartner),
                                                            )
                                                          : _RacerFallback(initials: initials, isPartner: racer.isPartner),
                                                    ),
                                                  ),
                                                  // Dark name pill below avatar during brake/drift
                                                  if (nameOp > 0.02)
                                                    Positioned(
                                                      top: av + 10,
                                                      child: Opacity(
                                                        opacity: nameOp,
                                                        child: Container(
                                                          constraints: const BoxConstraints(maxWidth: 168),
                                                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                                                          decoration: BoxDecoration(
                                                            color: const Color(0xE60F172A),
                                                            borderRadius: BorderRadius.circular(999),
                                                          ),
                                                          child: Text(
                                                            racer.name,
                                                            maxLines: 1,
                                                            overflow: TextOverflow.ellipsis,
                                                            style: PaType.text(12, weight: FontWeight.w600, color: Colors.white, height: 1.25),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                              ],
                            );
                          },
                        ));
                      },
                    ),
                  ),
                ),
              ),
            ),
          )),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 11,
        height: 11,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 7),
      Text(label, style: PaType.text(13.5, weight: FontWeight.w600, color: const Color(0xFF475569))),
    ],
  );
}

class _RacerFallback extends StatelessWidget {
  const _RacerFallback({required this.initials, required this.isPartner});
  final String initials;
  final bool isPartner;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isPartner
            ? const [Color(0xFF6EE7B7), Color(0xFF059669)]
            : const [Pa.b400, Pa.b700],
      ),
    ),
    child: Center(
      child: Text(
        initials.isEmpty ? 'C' : initials,
        style: PaType.text(16, weight: FontWeight.w800, color: Colors.white),
      ),
    ),
  );
}

class _PartnerTrackPainter extends CustomPainter {
  const _PartnerTrackPainter(this.lap);
  final double lap; // 0..1 over 16s

  // Exact React PartnersStrip RAILS normalized to 1000x600: (ctrlX, ctrlY, endX, endY), null ctrl = line
  static const _rails = [
    (null, null, 0.0, 600.0),
    (null, null, 260.0, 600.0),
    (null, null, 740.0, 600.0),
    (null, null, 1000.0, 600.0),
    (null, null, 0.0, 0.0),
    (null, null, 1000.0, 0.0),
    (null, null, 0.0, 470.0),
    (null, null, 1000.0, 470.0),
    (470.0, 430.0, 120.0, 600.0),
    (540.0, 430.0, 880.0, 600.0),
    (440.0, 120.0, 150.0, 0.0),
    (560.0, 120.0, 850.0, 0.0),
    (380.0, 300.0, 0.0, 380.0),
    (620.0, 250.0, 1000.0, 170.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 1000;
    final sy = size.height / 600;
    final vx = 500 * sx;
    final vy = 276 * sy;

    // Vanishing point soft radial flare
    final flareR = size.width * .34;
    canvas.drawCircle(
      Offset(vx, vy),
      flareR,
      Paint()
        ..shader = const RadialGradient(
          colors: [
            Color(0xF2FFFFFF),
            Color(0x5960A5FA),
            Color(0x1F10B981),
            Color(0x00FFFFFF),
          ],
          stops: [0, .45, .7, 1],
        ).createShader(Rect.fromCircle(center: Offset(vx, vy), radius: flareR)),
    );

    final railPaint = Paint()
      ..color = const Color(0x292563EB)
      ..strokeWidth = 1
      ..style = PaintingStyle.stroke;

    final sec = lap * 16.0;
    // 14 rails + rushing blue/green dashes (0.5s rush period)
    for (var i = 0; i < _rails.length; i++) {
      final (cx, cy, ex, ey) = _rails[i];
      final path = Path()..moveTo(vx, vy);
      if (cx != null && cy != null) {
        path.quadraticBezierTo(cx * sx, cy * sy, ex * sx, ey * sy);
      } else {
        path.lineTo(ex * sx, ey * sy);
      }
      canvas.drawPath(path, railPaint);

      final dashPaint = Paint()
        ..color = i % 3 == 1
            ? const Color(0xB310B981)
            : const Color(0xBF2563EB)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;

      final metrics = path.computeMetrics();
      final phaseShift = ((sec + i * 0.07) / 0.5) % 1.0;
      for (final m in metrics) {
        final len = m.length;
        const period = 0.12; // dash 1.5 + gap 10.5 out of 100
        const dashFrac = 0.018;
        for (double f = phaseShift * period; f < 1.0; f += period) {
          final start = f * len;
          final end = math.min(len, (f + dashFrac) * len);
          canvas.drawPath(m.extractPath(start, end), dashPaint);
        }
      }
    }

    // 16 outward speed streaks from vanishing point
    const streakCurve = Cubic(0.55, 0.0, 1.0, 0.45);
    for (var i = 0; i < 16; i++) {
      final angle = (i * 22.5 + ((i * 37) % 13) - 6) * math.pi / 180;
      final speed = 0.9 + ((i * 7) % 5) * 0.12;
      final delay = (i * 0.37) % 1.4;
      final t = ((sec + delay) / speed) % 1.0;
      final k = streakCurve.transform(t);
      final op = t < .25 ? t / .25 : (1 - (t - .25) / .75);
      if (op <= 0.02) continue;
      final base = size.width * (.04 + .58 * k);
      final streakLen = size.width * .14 * (.15 + 1.45 * k);
      final color = i % 3 == 2
          ? Color.fromRGBO(16, 185, 129, 0.8 * op)
          : Color.fromRGBO(37, 99, 235, 0.75 * op);
      final p1 = Offset(vx + math.cos(angle) * base, vy + math.sin(angle) * base);
      final p2 = Offset(
        vx + math.cos(angle) * (base + streakLen),
        vy + math.sin(angle) * (base + streakLen),
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..shader = LinearGradient(
            colors: [color.withValues(alpha: 0), color],
          ).createShader(Rect.fromPoints(p1, p2))
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_PartnerTrackPainter old) => old.lap != lap;
}

/// React `.tide`: 3-layer parallax wave tide rising at 140/200/260px depths into the footer.
class LandingPaperWaves extends StatelessWidget {
  const LandingPaperWaves({super.key, required this.scroll});
  final ScrollController scroll;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 150,
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < 3; i++)
          PaperReveal(
            scroll: scroll,
            depth: 1.4 + i * .7,
            child: CustomPaint(painter: _WaveLayer(i)),
          ),
      ],
    ),
  );
}

class _WaveLayer extends CustomPainter {
  _WaveLayer(this.layer);
  final int layer;
  @override
  void paint(Canvas canvas, Size size) {
    final y = 32.0 + layer * 30;
    final path = Path()
      ..moveTo(0, y)
      ..cubicTo(
        size.width * .25,
        y - 34,
        size.width * .65,
        y + 36,
        size.width,
        y - 12,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawShadow(path, const Color(0x38102878), 10, true);
    canvas.drawPath(path, Paint()..color = [Pa.b100, Pa.b300, Pa.b700][layer]);
  }

  @override
  bool shouldRepaint(_WaveLayer old) => old.layer != layer;
}

/// A box's top on screen, or null while it or an ancestor is not laid out yet (a page transition has just been put
/// above it): `localToGlobal` throws then.
double? _screenTop(RenderObject? box) {
  for (RenderObject? node = box; node != null; node = node.parent) {
    if (node is RenderBox && !node.hasSize) return null;
  }
  return box is RenderBox ? box.localToGlobal(Offset.zero).dy : null;
}

/// Like PaperScroll: progress follows geometry, works backwards and reacts only to scrolling.
class PaperScene extends StatelessWidget {
  const PaperScene({
    super.key,
    required this.scroll,
    required this.screens,
    required this.builder,
    this.reducedChild,
  });
  final ScrollController scroll;
  final double screens;
  final Widget Function(BuildContext, double) builder;
  final Widget? reducedChild;
  @override
  Widget build(BuildContext context) {
    if (reducedMotion(context)) return reducedChild ?? builder(context, 1);
    final height = math.max(500.0, MediaQuery.sizeOf(context).height - 104);
    return SizedBox(
      height: height * screens,
      child: LayoutBuilder(
        builder: (anchor, constraints) => AnimatedBuilder(
          animation: scroll,
          builder: (context, _) {
            final top = _screenTop(anchor.findRenderObject()) ?? 96.0;
            final travel = height * (screens - 1);
            final offset = (96 - top).clamp(0.0, travel).toDouble();
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: offset,
                  left: 0,
                  right: 0,
                  height: height,
                  child: RepaintBoundary(child: ClipRect(child: builder(context, offset / travel))),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class PaperReveal extends StatefulWidget {
  const PaperReveal({
    super.key,
    required this.scroll,
    required this.child,
    this.horizontal = false,
    this.fromRight = false,
    this.depth = 1,
  });
  final ScrollController scroll;
  final Widget child;
  final bool horizontal;
  final bool fromRight;
  final double depth;
  @override
  State<PaperReveal> createState() => _PaperRevealState();
}

/// Rebuilds only when its own reveal progress changes (not on every scroll frame of the page):
/// once fully shown, or while far off screen, scrolling costs it nothing.
class _PaperRevealState extends State<PaperReveal> {
  double _progress = 0;

  void _sync() {
    if (!mounted) return;
    final height = MediaQuery.sizeOf(context).height;
    final top = _screenTop(context.findRenderObject());
    if (top == null) return;
    final p = phase(height - top, 0, height * .6);
    if ((p - _progress).abs() >= .004 || (p != _progress && (p == 0 || p == 1))) setState(() => _progress = p);
  }

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_sync);
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didUpdateWidget(PaperReveal old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll.removeListener(_sync);
      widget.scroll.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_sync);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (reducedMotion(context)) return widget.child;
    final progress = _progress;
    final dir = widget.fromRight ? 1.0 : -1.0;
    return Opacity(
      opacity: widget.horizontal ? (.3 + .7 * progress) : progress,
      child: Transform.translate(
        offset: Offset(
          widget.horizontal ? dir * 40 * widget.depth * (1 - progress) : 0,
          widget.horizontal ? 0 : 42 * widget.depth * (1 - progress),
        ),
        child: widget.child,
      ),
    );
  }
}

class LandingHeroMotion extends StatelessWidget {
  const LandingHeroMotion({
    super.key,
    required this.scroll,
    required this.d,
    required this.onEvents,
  });
  final ScrollController scroll;
  final Dict d;
  final VoidCallback onEvents;
  @override
  Widget build(BuildContext context) => PaperScene(
    scroll: scroll,
    screens: 3,
    reducedChild: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AspectRatio(
          aspectRatio: 1440 / 900,
          child: SvgPicture.asset(
            'assets/images/landing-tunnel.svg',
            fit: BoxFit.contain,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          '${d.t('landing.who.before')} ${d.t('landing.who.accent')}${d.t('landing.who.after')}',
          style: PaType.disp(28),
        ),
        const SizedBox(height: 12),
        Text(d.t('landing.who.text'), style: PaType.text(16, height: 1.6)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final text in (d.node('landing.hero.orbit') as List? ?? []))
              PaTag('$text'),
          ],
        ),
        const SizedBox(height: 12),
        Magnetic(child: PaButton(d.t('landing.hero.eventsChip'), onTap: onEvents)),
      ],
    ),
    builder: (context, p) {
      final a = phase(p, 0, .48), b = phase(p, .32, .7), c = phase(p, .62, 1);
      return Semantics(
        label: d.t('landing.who.sign'),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(28),
                  gradient: const RadialGradient(
                    center: Alignment(.5, -.1),
                    colors: [Colors.white, Color(0xFF9ABEFF), Pa.b700],
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Opacity(
                  opacity: 1 - b,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      for (var i = 8; i >= 0; i--)
                        Transform.scale(
                          scale: 1 + a * (1.5 + i * .5),
                          alignment: const Alignment(.5, -.11),
                          child: SvgPicture.asset(
                            'assets/images/landing-layer-$i.svg',
                            fit: BoxFit.cover,
                          ),
                        ),
                      Transform.translate(
                        offset: Offset(0, a * 150),
                        child: Transform.scale(
                          scale: 1 - a * .55,
                          child: SvgPicture.asset(
                            'assets/images/landing-crew.svg',
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (b > 0)
              Opacity(
                opacity: b,
                child: Transform.scale(
                  scale: .3 + b * .7,
                  child: Container(
                    width: 200,
                    transform: Matrix4.translationValues(0, -100 * c, 0),
                    height: 200,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.white.withValues(alpha: .8),
                          blurRadius: 90,
                          spreadRadius: 40,
                        ),
                      ],
                    ),
                    child: Image.asset(
                      'assets/images/logo-bulb.png',
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
            if (b > 0)
              Positioned.fill(
                child: Padding(
                  padding: EdgeInsets.all(34 - 14 * b),
                  child: CustomPaint(painter: _Viewfinder(b)),
                ),
              ),
            if (c > 0)
              Positioned(
                left: 20,
                right: 20,
                bottom: 28,
                child: Opacity(
                  opacity: c,
                  child: Transform.translate(
                    offset: Offset(0, 32 * (1 - c)),
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .96),
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${d.t('landing.who.before')} ${d.t('landing.who.accent')}${d.t('landing.who.after')}',
                            style: PaType.disp(28),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            d.t('landing.who.text'),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 6,
                            runSpacing: 6,
                            children: [
                              for (final text
                                  in (d.node('landing.hero.orbit') as List? ??
                                      []))
                                PaTag('$text'),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Magnetic(child: PaButton(
                            d.t('landing.hero.eventsChip'),
                            onTap: onEvents,
                          )),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (p < .25)
              Positioned(
                bottom: 24,
                child: Text(
                  '↓ ${d.t('landing.hero.hudFrame')}',
                  style: PaType.text(14, color: Colors.white),
                ),
              ),
          ],
        ),
      );
    },
  );
}

class _Viewfinder extends CustomPainter {
  _Viewfinder(this.progress);
  final double progress;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFEB4A54).withValues(alpha: progress)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    for (final x in [0.0, size.width]) {
      for (final y in [0.0, size.height]) {
        canvas.drawPath(
          Path()
            ..moveTo(x, y + (y == 0 ? 22 : -22))
            ..lineTo(x, y)
            ..lineTo(x + (x == 0 ? 22 : -22), y),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Viewfinder old) => old.progress != progress;
}

/// React Act II (`HowStory.tsx` + `paper.css`):
/// Pinned 4-screen scroll story: on phone, the animated CV + Event card visual sits ON TOP
/// while only the active step appears inside the rounded `.storybox` below with a blue→emerald
/// gradient progress bar. Step 1: event arrives; Step 2: viewfinder turns green & "Înscrie-te"
/// flips to "✓ Confirmat"; Step 3: event shrinks and lands inside the dashed CV slot as a
/// green verified line; Step 4: public link & PDF pills rise in.
class LandingHowMotion extends StatelessWidget {
  const LandingHowMotion({super.key, required this.scroll, required this.d});
  final ScrollController scroll;
  final Dict d;

  Widget _cvLine(String title, String meta, {bool landedStyle = false}) => Container(
    margin: landedStyle ? EdgeInsets.zero : const EdgeInsets.only(top: 7),
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
    decoration: BoxDecoration(
      color: landedStyle ? const Color(0xFFECFDF5) : const Color(0xFFF7FAFF),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: landedStyle ? const Color(0xFFA7F3D0) : const Color(0xFFE3EDFF),
      ),
    ),
    child: Row(
      children: [
        Container(
          width: 24,
          height: 24,
          decoration: const BoxDecoration(
            color: Color(0xFF10B981),
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_rounded, size: 15, color: Colors.white),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PaType.text(13.5, weight: FontWeight.w700, color: const Color(0xFF0B1630), height: 1.25),
              ),
              Text(
                meta,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PaType.text(12, color: const Color(0xFF475673), height: 1.25),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final steps = asList(d.node('landing.how.steps'));
    if (steps.isEmpty) return const SizedBox.shrink();
    final sample = asList(d.node('landing.events.mock')).firstOrNull ?? const <String, dynamic>{};
    final cvEntries = asList(d.node('landing.cv.entries')).take(2).toList();
    final cvName = d.t('landing.cv.name');
    final initials = cvName
        .split(' ')
        .where((p) => p.isNotEmpty)
        .take(2)
        .map((p) => p[0])
        .join();

    Widget stepRow(int i, {required bool active, required bool done, bool compact = false}) => Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 6 : 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedContainer(
            duration: Duration(milliseconds: reducedMotion(context) ? 0 : 300),
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? Pa.b600 : done ? Pa.b50 : Colors.white,
              boxShadow: active ? null : Pa.shadow,
            ),
            alignment: Alignment.center,
            child: Text(
              done ? '✓' : '${i + 1}',
              style: PaType.text(
                15,
                weight: FontWeight.w700,
                color: active ? Colors.white : done ? Pa.b700 : const Color(0xFF6B7A99),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  str(steps[i]['title']),
                  style: PaType.disp(
                    compact ? 21 : 22,
                    height: 1.08,
                    color: active ? const Color(0xFF0B1630) : const Color(0xFF6B7A99),
                  ),
                ),
                if (active || reducedMotion(context)) ...[
                  const SizedBox(height: 6),
                  Text(
                    str(steps[i]['text']),
                    style: PaType.text(14.5, height: 1.48, color: const Color(0xFF475673)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );

    if (reducedMotion(context)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: Pa.shadow,
        ),
        child: Column(
          children: [
            for (var i = 0; i < steps.length; i++) ...[
              if (i > 0) const Divider(height: 1, color: Color(0xFFE3E9F4)),
              stepRow(i, active: true, done: true),
            ],
          ],
        ),
      );
    }

    return PaperScene(
      scroll: scroll,
      screens: 4,
      builder: (context, p) {
        final active = math.min(steps.length - 1, (p * steps.length).floor());
        // Exact React PaperScroll segment phases k0..k3
        final k0 = phase(p, 0, .25);
        final k1 = phase(p, .25, .5);
        final k2 = phase(p, .5, .75);
        final k3 = phase(p, .75, 1.0);

        final cvo = (k2 * 1.6).clamp(0.0, 1.0);
        final eIn = (.35 + k0).clamp(0.0, 1.0);
        final eOut = (k2 * 1.5).clamp(0.0, 1.0);
        final evOpacity = (eIn - eOut).clamp(0.0, 1.0);
        final doneOpacity = ((k1 - .3) * 3).clamp(0.0, 1.0);
        final landedIn = (k2 * 2 - .6).clamp(0.0, 1.0);
        final shareIn = (k3 * 1.6).clamp(0.0, 1.0);
        final greenCorners = active >= 1;

        return LayoutBuilder(
          builder: (context, box) {
            final wide = box.maxWidth >= 760;

            final viz = MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: 370,
                  height: 365,
                  child: Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      // Stacked tilted pale-blue backing sheets behind CV (.cvs::before, ::after)
                      Opacity(
                        opacity: .45 + .55 * cvo,
                        child: Transform.scale(
                          scale: .94 + .06 * cvo,
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned.fill(
                                child: Transform.rotate(
                                  angle: 2 * math.pi / 180,
                                  child: Transform.translate(
                                    offset: const Offset(8, 8),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFDDE8FF),
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: Pa.shadow,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: Transform.rotate(
                                  angle: -3 * math.pi / 180,
                                  child: Transform.translate(
                                    offset: const Offset(-8, 6),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEEF4FF),
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: Pa.shadow,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              // Main CV white sheet (.cvs)
                              Container(
                                width: 350,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  boxShadow: Pa.shadow,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: [Pa.b300, Pa.b600],
                                            ),
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            initials,
                                            style: PaType.text(14, weight: FontWeight.w700, color: Colors.white),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(cvName, style: PaType.text(15.5, weight: FontWeight.w700, color: const Color(0xFF0B1630))),
                                              Text(
                                                d.t('landing.cv.headline'),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: PaType.text(12, color: const Color(0xFF475673)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFF7E6),
                                            borderRadius: BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            d.t('landing.cv.exampleTag'),
                                            style: PaType.text(11, weight: FontWeight.w600, color: const Color(0xFF92400E)),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      d.t('landing.cv.experienceTitle'),
                                      style: PaType.text(13, weight: FontWeight.w600, color: const Color(0xFF0B1630)),
                                    ),
                                    for (final entry in cvEntries)
                                      _cvLine(
                                        str(entry['role']),
                                        '${str(entry['org'])} · ${str(entry['date'])}',
                                      ),
                                    // Dashed .slot .ghost morphing into landed emerald CV line
                                    const SizedBox(height: 7),
                                    Stack(
                                      children: [
                                        Opacity(
                                          opacity: (1 - k2).clamp(0.0, 1.0),
                                          child: CustomPaint(
                                            painter: _DashedBorderPainter(),
                                            child: Container(
                                              height: 54,
                                              padding: const EdgeInsets.symmetric(horizontal: 12),
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                d.t('landing.cv.slotGhost'),
                                                style: PaType.text(12.5, color: const Color(0xFF5B6A8A)),
                                              ),
                                            ),
                                          ),
                                        ),
                                        if (landedIn > 0.01)
                                          Opacity(
                                            opacity: landedIn,
                                            child: Transform.scale(
                                              scale: .9 + .1 * landedIn,
                                              child: _cvLine(
                                                str(sample['title']),
                                                '${str(sample['org'])} · ${str(sample['date'])}',
                                                landedStyle: true,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    // Share pills rising at k3
                                    const SizedBox(height: 12),
                                    Opacity(
                                      opacity: shareIn,
                                      child: Transform.translate(
                                        offset: Offset(0, (1 - shareIn) * 12),
                                        child: Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: Pa.b600,
                                                borderRadius: BorderRadius.circular(999),
                                              ),
                                              child: Text(
                                                d.t('landing.cv.floatPublic'),
                                                style: PaType.text(12.5, weight: FontWeight.w600, color: Colors.white),
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius: BorderRadius.circular(999),
                                                boxShadow: Pa.shadow,
                                              ),
                                              child: Text(
                                                d.t('landing.cv.floatPdf'),
                                                style: PaType.text(12.5, weight: FontWeight.w600, color: const Color(0xFF0B1630)),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // Floating Event card (.evc) with viewfinder corners + join->confirmed pill
                      if (evOpacity > 0.01)
                        Opacity(
                          opacity: evOpacity,
                          child: Transform.translate(
                            offset: Offset(0, -16 + (1 - eIn) * 40 + eOut * 110),
                            child: Transform.scale(
                              scale: 1 - eOut * .4,
                              child: SizedBox(
                                width: 326,
                                child: CustomPaint(
                                  foregroundPainter: _EvcCornersPainter(
                                    greenCorners ? const Color(0xFF10B981) : Pa.b600,
                                  ),
                                  child: Container(
                                    padding: const EdgeInsets.all(14),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(22),
                                      boxShadow: [
                                        ...Pa.shadow,
                                        const BoxShadow(
                                          color: Color(0x80172B63),
                                          blurRadius: 48,
                                          spreadRadius: -24,
                                          offset: Offset(0, 24),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          height: 62,
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(14),
                                            gradient: const LinearGradient(
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                              colors: [Pa.b200, Pa.b500],
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        Text(
                                          str(sample['title']),
                                          style: PaType.disp(19, height: 1.08, color: const Color(0xFF0B1630)),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          '${str(sample['org'])} · ${str(sample['date'])}',
                                          style: PaType.text(13, color: const Color(0xFF475673)),
                                        ),
                                        const SizedBox(height: 10),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            PaTag(str(sample['category'])),
                                            // Join pill that morphs into green ✓ Confirmat
                                            Stack(
                                              alignment: Alignment.centerRight,
                                              children: [
                                                Container(
                                                  height: 36,
                                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                                  decoration: BoxDecoration(
                                                    color: Pa.b600,
                                                    borderRadius: BorderRadius.circular(999),
                                                  ),
                                                  alignment: Alignment.center,
                                                  child: Text(
                                                    d.t('landing.how.join'),
                                                    style: PaType.text(13, weight: FontWeight.w600, color: Colors.white),
                                                  ),
                                                ),
                                                if (doneOpacity > 0.01)
                                                  Opacity(
                                                    opacity: doneOpacity,
                                                    child: Container(
                                                      height: 36,
                                                      padding: const EdgeInsets.symmetric(horizontal: 14),
                                                      decoration: BoxDecoration(
                                                        color: const Color(0xFF10B981),
                                                        borderRadius: BorderRadius.circular(999),
                                                      ),
                                                      child: Row(
                                                        mainAxisSize: MainAxisSize.min,
                                                        children: [
                                                          const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                                                          const SizedBox(width: 5),
                                                          Text(
                                                            d.t('landing.how.confirmed'),
                                                            style: PaType.text(13, weight: FontWeight.w600, color: Colors.white),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );

            // Gradient progress bar (.prog > i)
            final progBar = ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Container(
                height: 4,
                color: Pa.b100,
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: p.clamp(0.02, 1.0),
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [Pa.b600, Color(0xFF10B981)]),
                    ),
                  ),
                ),
              ),
            );

            final storyBox = Container(
              padding: EdgeInsets.symmetric(horizontal: wide ? 22 : 16, vertical: wide ? 18 : 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .9),
                borderRadius: BorderRadius.circular(26),
                boxShadow: Pa.shadow,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  progBar,
                  const SizedBox(height: 6),
                  if (wide)
                    for (var i = 0; i < steps.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: Color(0xFFE3E9F4)),
                      stepRow(i, active: i == active, done: i < active),
                    ]
                  else
                    // Mobile 1:1 with paper.css lines 435-437: ONLY active step shown in .storybox below visual
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      child: KeyedSubtree(
                        key: ValueKey(active),
                        child: stepRow(active, active: true, done: false, compact: true),
                      ),
                    ),
                ],
              ),
            );

            if (wide) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 9, child: storyBox),
                  const SizedBox(width: 28),
                  Expanded(flex: 11, child: Center(child: viz)),
                ],
              );
            }
            // Phone layout (paper.css .viz { order: -1 }): visual ON TOP, active step .storybox BELOW
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: Center(child: viz)),
                const SizedBox(height: 12),
                storyBox,
              ],
            );
          },
        );
      },
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Pa.b200
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke;
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14));
    final path = Path()..addRRect(rrect);
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 10) {
        canvas.drawPath(m.extractPath(d, math.min(d + 5, m.length)), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => false;
}

class _EvcCornersPainter extends CustomPainter {
  const _EvcCornersPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const o = 10.0, l = 24.0, r = 8.0;
    // Top-left
    canvas.drawPath(Path()..moveTo(-o, l - o)..lineTo(-o, r - o)..quadraticBezierTo(-o, -o, r - o, -o)..lineTo(l - o, -o), p);
    // Top-right
    canvas.drawPath(Path()..moveTo(size.width + o - l, -o)..lineTo(size.width + o - r, -o)..quadraticBezierTo(size.width + o, -o, size.width + o, r - o)..lineTo(size.width + o, l - o), p);
    // Bottom-left
    canvas.drawPath(Path()..moveTo(-o, size.height + o - l)..lineTo(-o, size.height + o - r)..quadraticBezierTo(-o, size.height + o, r - o, size.height + o)..lineTo(l - o, size.height + o), p);
    // Bottom-right
    canvas.drawPath(Path()..moveTo(size.width + o - l, size.height + o)..lineTo(size.width + o - r, size.height + o)..quadraticBezierTo(size.width + o, size.height + o, size.width + o, size.height + o - r)..lineTo(size.width + o, size.height + o - l), p);
  }

  @override
  bool shouldRepaint(_EvcCornersPainter old) => old.color != color;
}

/// React `EventFan.tsx` + `paper.css`:
/// True 3D perspective + rotateY(±22deg) fan with horizontal swipe and animated expanding pill dots.
class LandingEventFan extends StatefulWidget {
  const LandingEventFan({super.key, required this.cards});
  final List<Widget> cards;
  @override
  State<LandingEventFan> createState() => _FanState();
}

class _FanState extends State<LandingEventFan> with WidgetsBindingObserver {
  Timer? _timer, _resume;
  /// A manual pick pauses the auto-rotation, which resumes 6 s after the last pick.
  void _pauseAuto() {
    _paused = true;
    _resume?.cancel();
    _resume = Timer(const Duration(seconds: 6), () { if (mounted) _paused = false; });
  }
  int _front = 0;
  bool _paused = false, _active = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      if (!mounted ||
          _paused ||
          !_active ||
          widget.cards.length < 2 ||
          reducedMotion(context) ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final box = context.findRenderObject();
      if (box is! RenderBox || !box.hasSize) return;
      final top = box.localToGlobal(Offset.zero).dy;
      if (top > MediaQuery.sizeOf(context).height ||
          top + box.size.height < 0) {
        return;
      }
      setState(() => _front = (_front + 1) % widget.cards.length);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
  }

  @override
  void didUpdateWidget(LandingEventFan old) {
    super.didUpdateWidget(old);
    if (_front >= widget.cards.length) _front = 0;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _resume?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _step(int delta) {
    if (widget.cards.length < 2) return;
    _pauseAuto();
    setState(() => _front = (_front + delta + widget.cards.length) % widget.cards.length);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cards.isEmpty) return const SizedBox.shrink();
    final screenW = MediaQuery.sizeOf(context).width;
    final phone = screenW < 640;
    final cardW = math.min(310.0, screenW * .76);
    final reduced = reducedMotion(context);

    // Build sorted draw order: furthest cards first, front card last (highest z-index)
    final indices = List.generate(widget.cards.length, (i) => i);
    int offsetFor(int i) {
      var o = (i - _front + widget.cards.length) % widget.cards.length;
      if (o > widget.cards.length / 2) o -= widget.cards.length;
      return o;
    }
    indices.sort((a, b) => offsetFor(b).abs().compareTo(offsetFor(a).abs()));

    return Column(
      children: [
        GestureDetector(
          onHorizontalDragEnd: (d) {
            final vx = d.primaryVelocity ?? 0;
            if (vx < -180) _step(1);
            if (vx > 180) _step(-1);
          },
          child: SizedBox(
            height: 365,
            child: Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                for (final i in indices)
                  Builder(
                    builder: (context) {
                      final offset = offsetFor(i);
                      final absOff = offset.abs();
                      final isFront = offset == 0;
                      final hidden = phone ? absOff >= 2 : absOff >= 3;
                      final tx = offset == 0
                          ? 0.0
                          : offset.sign *
                              cardW *
                              (absOff == 1 ? (phone ? .40 : .62) : 1.12);
                      final rotY = offset == 0
                          ? 0.0
                          : -offset.sign * (absOff == 1 ? 22.0 : 32.0) * math.pi / 180;
                      final sc = absOff == 0
                          ? 1.0
                          : absOff == 1
                          ? (phone ? .84 : .88)
                          : .76;
                      final op = hidden ? 0.0 : (absOff == 2 ? .75 : 1.0);
                      final m = Matrix4.identity()
                        ..setEntry(3, 2, 0.0007)
                        ..translateByDouble(tx, 0, 0, 1)
                        ..rotateY(rotY)
                        ..scaleByDouble(sc, sc, 1, 1);

                      return AnimatedOpacity(
                        key: ValueKey(i),
                        duration: Duration(milliseconds: reduced ? 0 : 700),
                        curve: const Cubic(.2, .8, .2, 1),
                        opacity: op,
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: reduced ? 0 : 750),
                          curve: const Cubic(.2, .8, .2, 1),
                          transformAlignment: Alignment.center,
                          transform: m,
                          child: ExcludeSemantics(
                            excluding: !isFront,
                            child: ExcludeFocus(
                              excluding: !isFront,
                              child: IgnorePointer(
                                ignoring: !isFront,
                                child: SizedBox(width: cardW, child: widget.cards[i]),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
        ),
        if (widget.cards.length > 1) ...[
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 2,
            children: [
              for (var i = 0; i < widget.cards.length; i++)
                Semantics(
                  button: true,
                  selected: i == _front,
                  label: '${i + 1} / ${widget.cards.length}',
                  child: PressScale(child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () { _pauseAuto(); setState(() => _front = i); },
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: AnimatedContainer(
                          duration: Duration(milliseconds: reduced ? 0 : 300),
                          curve: const Cubic(.2, .8, .2, 1),
                          width: i == _front ? 28 : 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: i == _front
                                ? Colors.white
                                : Colors.white.withValues(alpha: .42),
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ),
                  )),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// React `.act4` & `.band`: blue gradient band with rolling 115deg diagonal stripes (`pt-stripes 14s`).
class LandingStripedBand extends StatefulWidget {
  const LandingStripedBand({
    super.key,
    this.scroll,
    required this.child,
    this.radius = 36,
    this.padding = const EdgeInsets.fromLTRB(16, 40, 16, 40),
  });
  final ScrollController? scroll;
  final Widget child;
  final double radius;
  final EdgeInsetsGeometry padding;
  @override
  State<LandingStripedBand> createState() => _LandingStripedBandState();
}

class _LandingStripedBandState extends State<LandingStripedBand>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );
  bool _resumed = true;

  void _sync() {
    if (!mounted) return;
    final top = _screenTop(context.findRenderObject());
    final box = context.findRenderObject();
    final h = box is RenderBox && box.hasSize ? box.size.height : 400.0;
    final visible = widget.scroll == null ||
        (top != null && top < MediaQuery.sizeOf(context).height && top + h > 0);
    final run =
        _resumed &&
        visible &&
        !reducedMotion(context) &&
        TickerMode.valuesOf(context).enabled;
    if (run && !_ctrl.isAnimating) _ctrl.repeat();
    if (!run && _ctrl.isAnimating) _ctrl.stop();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.scroll?.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _sync());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _sync();
  }

  @override
  void didUpdateWidget(LandingStripedBand old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll?.removeListener(_sync);
      widget.scroll?.addListener(_sync);
    }
  }

  @override
  void dispose() {
    widget.scroll?.removeListener(_sync);
    WidgetsBinding.instance.removeObserver(this);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(widget.radius),
    child: DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2563EB), Color(0xFF1D4ED8), Color(0xFF1E40AF)],
          stops: [0, .65, 1],
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x99172B63),
            blurRadius: 60,
            spreadRadius: -30,
            offset: Offset(0, 30),
          ),
        ],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              // Its own layer: the rolling stripes repaint without repainting the band's content.
              child: RepaintBoundary(child: AnimatedBuilder(
                animation: _ctrl,
                builder: (_, _) =>
                    CustomPaint(painter: _RollingStripesPainter(_ctrl.value)),
              )),
            ),
          ),
          Padding(padding: widget.padding, child: widget.child),
        ],
      ),
    ),
  );
}

class _RollingStripesPainter extends CustomPainter {
  const _RollingStripesPainter(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: .07);
    const period = 110.0, stripe = 34.0;
    final shift = (t * period * 2) % period;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(25 * math.pi / 180);
    final diag = math.sqrt(size.width * size.width + size.height * size.height);
    for (double x = -diag + shift; x < diag; x += period) {
      canvas.drawRect(Rect.fromLTWH(x, -diag, stripe, diag * 2), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RollingStripesPainter old) => old.t != t;
}
