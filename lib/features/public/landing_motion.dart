import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/widgets.dart';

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

/// React `.uni`: 4 paper-cut university layers, each still 30/60/90/120px low until the whole `.fac` block is in view.
class LandingFacultyMotion extends StatelessWidget {
  const LandingFacultyMotion({super.key, required this.progress});
  final double progress;
  static final List<Widget> _layers = List<Widget>.generate(
    4,
    (i) => RepaintBoundary(
      child: SvgPicture.asset('assets/images/landing-faculty-$i.svg', fit: BoxFit.contain),
    ),
  );
  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          for (var i = 0; i < 4; i++)
            Transform.translate(
              offset: Offset(0, (1 - progress) * (i + 1) * 30),
              child: _layers[i],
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
  bool _hovered = false;
  // The first lap starts empty: each racer appears when its turn comes, as the web's delays do.
  bool _lapped = false;
  double _lap = 0;

  void _update() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final top = paperScreenTop(box);
    if (top == null || box is! RenderBox || !box.hasSize) return;
    final visible =
        top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
    final run =
        _resumed &&
        !_held &&
        !_hovered &&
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
      final logos = widget.items.where((e) => str(e['logoUrl']).isNotEmpty);
      final partners = logos
          .where((e) => str(e['kind']) == 'partner')
          .toList();
      final orgs = logos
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
    if (racers.isEmpty) {
      return const SizedBox.shrink();
    }
    final reduced = reducedMotion(context);
    if (reduced) {
      // partners.module.css @media (prefers-reduced-motion: reduce):
      // Still track backdrop (rails + flare + bulb, no moving racers/streaks) + wrapped roster of partner chips.
      final unique = <_RacerEntry>[];
      final seen = <String>{};
      for (final r in racers) {
        if (seen.add('${r.name}|${r.isPartner}')) unique.add(r);
      }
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
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: .55),
                borderRadius: BorderRadius.circular(36),
                border: Border.all(color: const Color(0x4794A3B8)),
                boxShadow: const [
                  BoxShadow(color: Color(0x592563EB), blurRadius: 60, spreadRadius: -36, offset: Offset(0, 32)),
                ],
              ),
              child: SizedBox(
                height: 220,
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
                      builder: (context, box) => Stack(
                        children: [
                          const Positioned.fill(
                            child: RepaintBoundary(
                              child: CustomPaint(painter: _PartnerTrackStaticPainter()),
                            ),
                          ),
                          Positioned(
                            left: box.maxWidth * .5 - 16,
                            top: box.maxHeight * .46 - 24,
                            child: Opacity(
                              opacity: .9,
                              child: Image.asset(
                                'assets/images/logo-bulb.png',
                                width: 32,
                                height: 48,
                                cacheWidth: 180,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final r in unique)
                Container(
                  padding: const EdgeInsets.fromLTRB(5, 5, 14, 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: const Color(0x4D94A3B8)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: r.isPartner ? const Color(0xD910B981) : const Color(0xD92563EB),
                            width: 2,
                          ),
                        ),
                        child: ClipOval(
                          child: r.logoUrl.isNotEmpty
                              ? Image.network(
                                  mediaUrl(r.logoUrl),
                                  cacheWidth: 160,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => _RacerFallback(
                                    initials: r.name.isEmpty ? 'C' : r.name[0].toUpperCase(),
                                    isPartner: r.isPartner,
                                  ),
                                )
                              : _RacerFallback(
                                  initials: r.name.isEmpty ? 'C' : r.name[0].toUpperCase(),
                                  isPartner: r.isPartner,
                                ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(r.name, style: PaType.text(13, weight: FontWeight.w600, color: const Color(0xFF0F172A))),
                    ],
                  ),
                ),
            ],
          ),
        ],
      );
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
          child: MouseRegion(
            onEnter: (_) {
              _hovered = true;
              _update();
            },
            onExit: (_) {
              _hovered = false;
              _update();
            },
            child: GestureDetector(behavior: HitTestBehavior.opaque, 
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
                        // Pre-build each racer's static ringed avatar in its own RepaintBoundary so
                        // animation frames only update GPU transform + opacity.
                        final avatarLayers = [
                          for (final racer in racers)
                            RepaintBoundary(
                              child: _RacerAvatar(racer: racer, size: av),
                            ),
                        ];
                        // Split static rails/glows, canvas-only dashes/streaks (via repaint listenable),
                        // static bulb, and moving racers into isolated layers.
                        return RepaintBoundary(
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              const Positioned.fill(
                                child: RepaintBoundary(
                                  child: CustomPaint(painter: _PartnerTrackStaticPainter()),
                                ),
                              ),
                              Positioned.fill(
                                child: RepaintBoundary(
                                  child: CustomPaint(
                                    painter: _PartnerTrackDynamicPainter(controller: _controller),
                                  ),
                                ),
                              ),
                              // Vanishing point bulb mark (static — never rebuilt on animation ticks)
                              Positioned(
                                left: box.maxWidth * .5 - 16,
                                top: box.maxHeight * .46 - 24,
                                child: RepaintBoundary(
                                  child: Opacity(
                                    opacity: .9,
                                    child: Image.asset(
                                      'assets/images/logo-bulb.png',
                                      width: 32,
                                      height: 48,
                                      cacheWidth: 180,
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                              ),
                              Positioned.fill(
                                child: AnimatedBuilder(
                                  animation: _controller,
                                  builder: (context, _) {
                                    final lap = _controller.value; // 0..1 over 16s
                                    if (lap < _lap) _lapped = true;
                                    _lap = lap;
                                    return Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        for (var i = 0; i < racers.length; i++)
                                          () {
                                            // Exact React race keyframes (16s lap, staggered by i/8 = 2s):
                                            // 0..3.75% arrive, 3.75..11.88% drift, 11.88..15.94% depart, >15.94% hidden
                                            final p = (lap - i / 8 + 1) % 1;
                                            if (p > .162 || (!_lapped && lap < i / 8)) return const SizedBox.shrink();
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
                                              tailOp = .9 * (1 - Curves.ease.transform(p / .0375));
                                            } else if (p < .1156) {
                                              tailOp = 0;
                                            } else if (p < .135) {
                                              tailOp = .85 * Curves.ease.transform((p - .1156) / (.135 - .1156));
                                            } else {
                                              tailOp = .85 * (1 - Curves.ease.transform(((p - .135) / (.1594 - .135)).clamp(0, 1)));
                                            }

                                            // Exact React raceName: 4.06%..5.31% in, 5.31%..10.94% hold, 10.94%..12.19% out
                                            final double nameOp;
                                            if (p < .0406 || p > .1219) {
                                              nameOp = 0;
                                            } else if (p < .0531) {
                                              nameOp = Curves.ease.transform((p - .0406) / (.0531 - .0406));
                                            } else if (p <= .1094) {
                                              nameOp = 1;
                                            } else {
                                              nameOp = 1 - Curves.ease.transform((p - .1094) / (.1219 - .1094));
                                            }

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
                                                                  width: av * 2.4,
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
                                                        // Cached circular ringed avatar
                                                        avatarLayers[i],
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
                                          }(),
                                      ],
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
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

class _RacerAvatar extends StatelessWidget {
  const _RacerAvatar({required this.racer, required this.size});
  final _RacerEntry racer;
  final double size;
  @override
  Widget build(BuildContext context) {
    final ring = racer.isPartner ? const Color(0xD910B981) : const Color(0xD92563EB);
    final initials = racer.name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      width: size,
      height: size,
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
                cacheWidth: 160,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _RacerFallback(initials: initials, isPartner: racer.isPartner),
              )
            : _RacerFallback(initials: initials, isPartner: racer.isPartner),
      ),
    );
  }
}

// Exact React PartnersStrip RAILS normalized to 1000x600: (ctrlX, ctrlY, endX, endY), null ctrl = line
const _partnerRails = [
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

/// Static backdrop for the partners racetrack: ambient glows, vanishing-point flare, and 14 rails.
/// Lives in its own RepaintBoundary and paints once per layout (shouldRepaint => false).
class _PartnerTrackStaticPainter extends CustomPainter {
  const _PartnerTrackStaticPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 1000;
    final sy = size.height / 600;
    final vx = 500 * sx;
    final vy = 276 * sy;

    // Ambient radial glows on track (partners.module.css .track background)
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.08),
          radius: 0.7,
          colors: [Color(0x292563EB), Color(0x002563EB)],
          stops: [0, 0.7],
        ).createShader(Offset.zero & size),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.08),
          radius: 0.4,
          colors: [Color(0xF2FFFFFF), Color(0x00FFFFFF)],
          stops: [0, 0.7],
        ).createShader(Offset.zero & size),
    );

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

    for (final (cx, cy, ex, ey) in _partnerRails) {
      if (cx != null && cy != null) {
        final path = Path()
          ..moveTo(vx, vy)
          ..quadraticBezierTo(cx * sx, cy * sy, ex * sx, ey * sy);
        canvas.drawPath(path, railPaint);
      } else {
        canvas.drawLine(Offset(vx, vy), Offset(ex * sx, ey * sy), railPaint);
      }
    }
  }

  @override
  bool shouldRepaint(_PartnerTrackStaticPainter old) => false;
}

/// Dynamic dashes + speed streaks on the partners racetrack. Uses cached uniform arc-length
/// samples & `canvas.drawLine` (zero `computeMetrics`/`extractPath` per frame) and repaints
/// directly via `super(repaint: controller)` with zero widget rebuilds.
class _PartnerTrackDynamicPainter extends CustomPainter {
  _PartnerTrackDynamicPainter({required this.controller}) : super(repaint: controller);
  final Animation<double> controller;

  static const _streakCurve = Cubic(0.55, 0.0, 1.0, 0.45);
  static final _blueDashPaint = Paint()
    ..color = const Color(0xBF2563EB)
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;
  static final _greenDashPaint = Paint()
    ..color = const Color(0xB310B981)
    ..strokeWidth = 2
    ..strokeCap = StrokeCap.round;

  static final List<({double cosA, double sinA, double speed, double delay, bool isGreen})> _streaks = List.generate(
    16,
    (i) {
      final angle = (i * 22.5 + ((i * 37) % 13) - 6) * math.pi / 180;
      return (
        cosA: math.cos(angle),
        sinA: math.sin(angle),
        speed: 0.9 + ((i * 7) % 5) * 0.12,
        delay: (i * 0.37) % 1.4,
        isGreen: i % 3 == 2,
      );
    },
  );

  static Size? _cachedSize;
  static List<List<Offset>>? _cachedRails;

  static List<List<Offset>> _railsFor(Size size) {
    if (_cachedSize == size && _cachedRails != null) return _cachedRails!;
    final sx = size.width / 1000;
    final sy = size.height / 600;
    final p0 = Offset(500 * sx, 276 * sy);
    const samples = 64;
    final result = <List<Offset>>[];
    for (final (cx, cy, ex, ey) in _partnerRails) {
      final p2 = Offset(ex * sx, ey * sy);
      if (cx == null || cy == null) {
        result.add([p0, p2]);
        continue;
      }
      final p1 = Offset(cx * sx, cy * sy);
      final raw = List<Offset>.filled(samples + 1, Offset.zero);
      final cum = List<double>.filled(samples + 1, 0.0);
      raw[0] = p0;
      for (var s = 1; s <= samples; s++) {
        final t = s / samples;
        final mt = 1.0 - t;
        final pt = Offset(
          mt * mt * p0.dx + 2 * mt * t * p1.dx + t * t * p2.dx,
          mt * mt * p0.dy + 2 * mt * t * p1.dy + t * t * p2.dy,
        );
        raw[s] = pt;
        cum[s] = cum[s - 1] + (pt - raw[s - 1]).distance;
      }
      final total = cum[samples];
      if (total <= 0) {
        result.add([p0, p2]);
        continue;
      }
      final uniform = List<Offset>.filled(samples + 1, Offset.zero);
      uniform[0] = p0;
      uniform[samples] = p2;
      var seg = 0;
      for (var k = 1; k < samples; k++) {
        final target = total * (k / samples);
        while (seg < samples - 1 && cum[seg + 1] < target) {
          seg++;
        }
        final span = cum[seg + 1] - cum[seg];
        final local = span > 0 ? (target - cum[seg]) / span : 0.0;
        uniform[k] = Offset.lerp(raw[seg], raw[seg + 1], local)!;
      }
      result.add(uniform);
    }
    _cachedSize = size;
    _cachedRails = result;
    return result;
  }

  static Offset _sampleRail(List<Offset> pts, double f) {
    final c = f.clamp(0.0, 1.0);
    if (pts.length == 2) return Offset.lerp(pts[0], pts[1], c)!;
    final scaled = c * (pts.length - 1);
    final idx = scaled.floor();
    if (idx >= pts.length - 1) return pts.last;
    return Offset.lerp(pts[idx], pts[idx + 1], scaled - idx)!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final rails = _railsFor(size);
    final sec = controller.value * 16.0;
    const period = 0.12; // dash 1.5 + gap 10.5 out of 100
    const dashFrac = 0.018;

    for (var i = 0; i < rails.length; i++) {
      final pts = rails[i];
      final paint = i % 3 == 1 ? _greenDashPaint : _blueDashPaint;
      final phaseShift = ((sec + i * 0.07) / 0.5) % 1.0;
      for (double f = phaseShift * period; f < 1.0; f += period) {
        canvas.drawLine(
          _sampleRail(pts, f),
          _sampleRail(pts, math.min(1.0, f + dashFrac)),
          paint,
        );
      }
    }

    // 16 outward speed streaks from vanishing point
    final vx = size.width * 0.5;
    final vy = size.height * (276.0 / 600.0);
    final streakPaint = Paint()
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (final s in _streaks) {
      final t = ((sec + s.delay) / s.speed) % 1.0;
      final k = _streakCurve.transform(t);
      final op = t < .25 ? _streakCurve.transform(t / .25) : 1 - _streakCurve.transform((t - .25) / .75);
      if (op <= 0.02) continue;
      final base = size.width * (.04 + .58 * k);
      final streakLen = size.width * .14 * (.15 + 1.45 * k);
      final color = s.isGreen
          ? Color.fromRGBO(16, 185, 129, 0.8 * op)
          : Color.fromRGBO(37, 99, 235, 0.75 * op);
      final p1 = Offset(vx + s.cosA * base, vy + s.sinA * base);
      final p2 = Offset(vx + s.cosA * (base + streakLen), vy + s.sinA * (base + streakLen));
      streakPaint.shader = ui.Gradient.linear(p1, p2, [color.withValues(alpha: 0), color]);
      canvas.drawLine(p1, p2, streakPaint);
    }
  }

  @override
  bool shouldRepaint(_PartnerTrackDynamicPainter old) => old.controller != controller;
}

/// A box's top on screen, or null while it or an ancestor is not laid out yet (a page transition has just been put
/// above it): `localToGlobal` throws then.
double? paperScreenTop(RenderObject? box) {
  for (RenderObject? node = box; node != null; node = node.parent) {
    if (node is RenderBox && !node.hasSize) return null;
  }
  return box is RenderBox ? box.localToGlobal(Offset.zero).dy : null;
}

/// `ease` of PaperScroll.tsx: a scroll-linked value takes 14% of the way to its target each 60Hz frame. It jumps on
/// the first measure, while off screen and with reduced motion. [target] returns (value, off screen).
class PaperEased extends StatefulWidget {
  const PaperEased({super.key, required this.scroll, required this.target, required this.builder});
  final Listenable? scroll;
  final (double, bool)? Function(BuildContext context) target;
  final Widget Function(BuildContext context, double value) builder;
  @override
  State<PaperEased> createState() => _PaperEasedState();
}

class _PaperEasedState extends State<PaperEased> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _value = 0;
  bool _seen = false;

  void _set(double value) {
    if (mounted && value != _value) setState(() => _value = value);
  }

  void _sync() {
    if (!mounted) return;
    final next = widget.target(context);
    if (next == null) return;
    final (target, offscreen) = next;
    final reduced = reducedMotion(context);
    final tickers = TickerMode.valuesOf(context).enabled;
    if (!_seen || offscreen || reduced || !tickers) {
      _seen = true;
      _ticker.stop();
      _set(target);
    } else if (target != _value && !_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration elapsed) {
    if (!mounted) {
      _ticker.stop();
      return;
    }
    final frames = elapsed == _last
        ? 1.0
        : ((elapsed - _last).inMicroseconds / 16667).clamp(0.0, 10.0);
    _last = elapsed;
    final next = widget.target(context);
    if (next == null) return;
    var value = _value + (next.$1 - _value) * (1 - math.pow(.86, frames));
    if ((next.$1 - value).abs() < .0005) {
      value = next.$1;
      _ticker.stop();
    }
    _set(value);
  }

  void _later() => WidgetsBinding.instance.addPostFrameCallback((_) => _sync());

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    widget.scroll?.addListener(_sync);
    _later();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _later();
  }

  @override
  void didUpdateWidget(PaperEased old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll?.removeListener(_sync);
      widget.scroll?.addListener(_sync);
    }
    _later();
  }

  @override
  void dispose() {
    widget.scroll?.removeListener(_sync);
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _value);
}

/// Like PaperScroll: progress follows geometry, eases towards it and works backwards too.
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
    final viewport = MediaQuery.sizeOf(context).height;
    final height = math.max(500.0, viewport - 104);
    return SizedBox(
      height: height * screens,
      child: LayoutBuilder(
        builder: (anchor, constraints) {
          final travel = height * (screens - 1);
          final easedStage = RepaintBoundary(
            child: ClipRect(
              child: PaperEased(
                scroll: scroll,
                target: (_) {
                  final top = paperScreenTop(anchor.findRenderObject());
                  if (top == null) return null;
                  return (
                    (96 - top).clamp(0.0, travel) / travel,
                    top + height * screens < 0 || top > viewport,
                  );
                },
                builder: builder,
              ),
            ),
          );
          return AnimatedBuilder(
            animation: scroll,
            child: easedStage,
            builder: (context, child) {
              final top = paperScreenTop(anchor.findRenderObject()) ?? 96.0;
              // The pin itself follows the finger exactly (sticky); only what it shows is eased.
              final offset = (96 - top).clamp(0.0, travel).toDouble();
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    top: offset,
                    left: 0,
                    right: 0,
                    height: height,
                    child: child!,
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

/// `[data-reveal]`: --r = how far the block has come into view, over 60% of the screen.
class PaperRevealProgress extends StatelessWidget {
  const PaperRevealProgress({super.key, required this.scroll, required this.builder});
  final ScrollController scroll;
  final Widget Function(BuildContext context, double progress) builder;
  @override
  Widget build(BuildContext context) => reducedMotion(context)
      ? builder(context, 1)
      : PaperEased(
          scroll: scroll,
          target: (context) {
            final box = context.findRenderObject();
            final top = paperScreenTop(box);
            if (top == null) return null;
            final height = MediaQuery.sizeOf(context).height;
            return (phase(height - top, 0, height * .6), top + (box! as RenderBox).size.height < 0 || top > height);
          },
          builder: builder,
        );
}

/// `.rise` (60px up and fading in) by default; the role halves slide in from a side ([dx], a fraction of the width).
class PaperReveal extends StatelessWidget {
  const PaperReveal({super.key, required this.scroll, required this.child, this.dy = 60, this.dx = 0, this.from = 0});
  final ScrollController scroll;
  final Widget child;
  final double dy, dx, from;
  @override
  Widget build(BuildContext context) {
    final cached = RepaintBoundary(child: child);
    return RepaintBoundary(
      child: PaperRevealProgress(
        scroll: scroll,
        builder: (context, progress) => Opacity(
          opacity: (from + (1 - from) * progress).clamp(0.0, 1.0),
          child: FractionalTranslation(
            translation: Offset(dx * (1 - progress), 0),
            child: Transform.translate(offset: Offset(0, dy * (1 - progress)), child: cached),
          ),
        ),
      ),
    );
  }
}

/// React `Reveal`: not scroll-linked. A block below the fold glides up with a crisp spring-like
/// deceleration the first time it enters view; supports optional [delay] for staggered groups.
class RevealOnce extends StatefulWidget {
  const RevealOnce({
    super.key,
    required this.scroll,
    required this.child,
    this.delay = Duration.zero,
    this.dy = 20,
    this.scale = 0.985,
  });
  final ScrollController scroll;
  final Widget child;
  final Duration delay;
  final double dy;
  final double scale;
  @override
  State<RevealOnce> createState() => _RevealOnceState();
}

class _RevealOnceState extends State<RevealOnce> {
  static const _springCurve = Cubic(0.16, 1.0, 0.3, 1.0);
  bool? _hidden;
  Timer? _delayTimer;

  void _reveal() {
    if (!mounted || _hidden == false) return;
    if (widget.delay == Duration.zero || reducedMotion(context)) {
      setState(() => _hidden = false);
      return;
    }
    _delayTimer ??= Timer(widget.delay, () {
      _delayTimer = null;
      if (mounted && _hidden != false) setState(() => _hidden = false);
    });
  }

  void _check() {
    if (!mounted || _hidden == false) return;
    final top = paperScreenTop(context.findRenderObject());
    if (top == null) return;
    final height = MediaQuery.sizeOf(context).height;
    if (_hidden == null) {
      if (top >= height * .92) {
        setState(() => _hidden = true);
      } else {
        setState(() => _hidden = false);
      }
    } else if (top < height * .96) {
      _reveal();
    }
  }

  @override
  void initState() {
    super.initState();
    widget.scroll.addListener(_check);
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  @override
  void didUpdateWidget(RevealOnce old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll.removeListener(_check);
      widget.scroll.addListener(_check);
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    widget.scroll.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduced = reducedMotion(context);
    final hidden = _hidden == true && !reduced;
    return RepaintBoundary(
      child: TweenAnimationBuilder<double>(
        tween: Tween(end: hidden ? 0 : 1),
        duration: Duration(milliseconds: hidden || reduced ? 0 : 680),
        curve: _springCurve,
        builder: (_, t, child) {
          final clamped = t.clamp(0.0, 1.0);
          final sc = widget.scale + (1.0 - widget.scale) * t;
          return Opacity(
            opacity: clamped,
            child: Transform.translate(
              offset: Offset(0, widget.dy * (1 - t)),
              child: Transform.scale(scale: sc, child: child),
            ),
          );
        },
        child: RepaintBoundary(child: widget.child),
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
                      cacheWidth: 180,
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
        final dx = x == 0 ? 1.0 : -1.0, dy = y == 0 ? 1.0 : -1.0;
        canvas.drawPath(
          Path()
            ..moveTo(x, y + dy * 22)
            ..lineTo(x, y + dy * 8)
            ..quadraticBezierTo(x, y, x + dx * 8, y)
            ..lineTo(x + dx * 22, y),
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

  Widget _heading(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 640;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(d.t('landing.how.title'), textAlign: TextAlign.center, style: PaType.disp(34, height: .95, color: const Color(0xFF0B1630))),
        if (wide) ...[
          const SizedBox(height: 18),
          Text(d.t('landing.how.lead'), textAlign: TextAlign.center, style: PaType.text(17, height: 1.55, color: Pa.muted)),
        ],
      ],
    );
  }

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
            duration: Motion.of(context, const Duration(milliseconds: 350)),
            curve: Motion.curve,
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: active ? Pa.b600 : done ? Pa.b50 : Colors.white,
              boxShadow: active ? null : Pa.shadow,
            ),
            alignment: Alignment.center,
            child: MorphIcon(
              child: Text(
                done ? '✓' : '${i + 1}',
                key: ValueKey(done ? 'done-$i' : 'num-$i'),
                style: PaType.text(
                  15,
                  weight: FontWeight.w700,
                  color: active ? Colors.white : done ? Pa.b700 : const Color(0xFF6B7A99),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedDefaultTextStyle(
                  duration: Motion.of(context, const Duration(milliseconds: 350)),
                  curve: Motion.curve,
                  style: PaType.disp(
                    compact ? 21 : 22,
                    height: 1.08,
                    color: active ? const Color(0xFF0B1630) : const Color(0xFF6B7A99),
                  ),
                  child: Text(str(steps[i]['title'])),
                ),
                if (compact || reducedMotion(context)) ...[
                  if (active || reducedMotion(context)) ...[
                    const SizedBox(height: 6),
                    Text(
                      str(steps[i]['text']),
                      style: PaType.text(14.5, height: 1.48, color: const Color(0xFF475673)),
                    ),
                  ],
                ] else
                  ExpandableSection(
                    open: active,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        str(steps[i]['text']),
                        style: PaType.text(14.5, height: 1.48, color: const Color(0xFF475673)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );

    if (reducedMotion(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _heading(context),
          const SizedBox(height: 24),
          Container(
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
          ),
        ],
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
                      RepaintBoundary(
                        child: Opacity(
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
                      ),
                      // Floating Event card (.evc) with viewfinder corners + join->confirmed pill
                      if (evOpacity > 0.01)
                        RepaintBoundary(
                          child: Opacity(
                            opacity: evOpacity,
                            child: Transform.translate(
                              offset: Offset(0, -16 + (1 - eIn) * 40 + eOut * 110),
                              child: Transform.scale(
                                scale: 1 - eOut * .4,
                                child: SizedBox(
                                  width: 326,
                                  child: TweenAnimationBuilder<Color?>(
                                    tween: ColorTween(
                                      begin: Pa.b600,
                                      end: greenCorners ? const Color(0xFF10B981) : Pa.b600,
                                    ),
                                    duration: Motion.of(context, const Duration(milliseconds: 400)),
                                    curve: Motion.curve,
                                    builder: (_, cornerColor, cardChild) => CustomPaint(
                                      foregroundPainter: _EvcCornersPainter(cornerColor ?? Pa.b600),
                                      child: cardChild,
                                    ),
                                    child: RepaintBoundary(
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
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(14),
                                          child: Container(
                                            height: 62,
                                            decoration: const BoxDecoration(
                                              gradient: LinearGradient(
                                                begin: Alignment.topLeft,
                                                end: Alignment.bottomRight,
                                                colors: [Pa.b200, Pa.b500],
                                              ),
                                            ),
                                            child: const DecoratedBox(
                                              decoration: BoxDecoration(
                                                gradient: RadialGradient(
                                                  center: Alignment(-0.5, 0.5),
                                                  radius: 0.75,
                                                  colors: [Color(0xA6FFFFFF), Color(0x00FFFFFF)],
                                                  stops: [0, 0.7],
                                                ),
                                              ),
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
                  widthFactor: p.clamp(0.0, 1.0),
                  child: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(colors: [Pa.b600, Color(0xFF10B981)]),
                    ),
                  ),
                ),
              ),
            );

            final storyBox = RepaintBoundary(
              child: Container(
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
                      // Phone: directional slide between story steps (Rule 9).
                      AnimatedSize(
                        duration: Motion.of(context, Motion.fast),
                        curve: Motion.curve,
                        alignment: Alignment.topCenter,
                        clipBehavior: Clip.none,
                        child: DirectionalSwitcher(
                          index: active,
                          child: stepRow(active, active: true, done: false, compact: true),
                        ),
                      ),
                  ],
                ),
              ),
            );

            if (wide) {
              return Column(
                children: [
                  _heading(context),
                  const SizedBox(height: 24),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(flex: 9, child: storyBox),
                        const SizedBox(width: 28),
                        Expanded(flex: 11, child: Center(child: viz)),
                      ],
                    ),
                  ),
                ],
              );
            }
            // Phone layout (paper.css .viz { order: -1 }): visual ON TOP, active step .storybox BELOW
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _heading(context),
                const SizedBox(height: 14),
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

/// Where one card of the fan stands. Interpolated continuously from the integer stops
/// so both finger drags and spring settles glide smoothly in 3D without losing perspective.
@immutable
class _FanPose {
  const _FanPose(this.x, this.angle, this.scale, this.opacity, this.saturation);

  /// `.pos-*` of paper.css; [phone] is its `max-width: 900px` variant, where the outer pair is hidden.
  factory _FanPose.at(int offset, double cardW, {required bool phone}) {
    final far = offset.abs();
    if (far == 0) return const _FanPose(0, 0, 1, 1, 1);
    final side = offset.sign.toDouble();
    if (far == 1) return _FanPose(side * cardW * (phone ? .40 : .62), -side * 22, phone ? .84 : .88, 1, .85);
    if (far == 2) return _FanPose(side * cardW * 1.12, -side * 32, .76, phone ? 0 : .75, .7);
    return _FanPose(side * cardW * 1.35, -side * 36, .7, 0, .7);
  }

  /// Continuous pose for fractional [offset] in (-count/2, count/2].
  factory _FanPose.atContinuous(double offset, double cardW, {required bool phone}) {
    final far = offset.abs();
    if (far <= 0.0001) return const _FanPose(0, 0, 1, 1, 1);
    final side = offset < 0 ? -1 : 1;
    if (far <= 1.0) {
      return _FanPose.lerp(
        const _FanPose(0, 0, 1, 1, 1),
        _FanPose.at(side, cardW, phone: phone),
        far,
      );
    }
    if (far <= 2.0) {
      return _FanPose.lerp(
        _FanPose.at(side, cardW, phone: phone),
        _FanPose.at(side * 2, cardW, phone: phone),
        far - 1.0,
      );
    }
    // Fade smoothly out past +/-2 so cards never pop when crossing the back seam.
    final outer = _FanPose.at(side * 2, cardW, phone: phone);
    final fade = (1.0 - (far - 2.0) * 2.0).clamp(0.0, 1.0);
    return _FanPose(outer.x, outer.angle, outer.scale, outer.opacity * fade, outer.saturation);
  }

  final double x, angle, scale, opacity, saturation;
  static _FanPose lerp(_FanPose a, _FanPose b, double t) {
    double f(double from, double to) => from + (to - from) * t;
    return _FanPose(f(a.x, b.x), f(a.angle, b.angle), f(a.scale, b.scale), f(a.opacity, b.opacity).clamp(0, 1), f(a.saturation, b.saturation));
  }
}

/// CSS `filter: saturate(s)`.
ColorFilter _saturate(double s) {
  const r = .213, g = .715, b = .072;
  return ColorFilter.matrix([
    r + (1 - r) * s, g - g * s, b - b * s, 0, 0,
    r - r * s, g + (1 - g) * s, b - b * s, 0, 0,
    r - r * s, g - g * s, b + (1 - b) * s, 0, 0,
    0, 0, 0, 1, 0,
  ]);
}

/// The `.ev` card of the fan: photo (or the tone's gradient) with the kind of event, title, who and where,
/// then date and places.
class LandingFanCard extends StatelessWidget {
  const LandingFanCard({super.key, required this.title, required this.subtitle, required this.date, required this.spots, required this.category, this.banner = '', this.tone = 4, this.onTap});
  final String title, subtitle, date, spots, category, banner;
  final int tone;
  final VoidCallback? onTap;

  static const _tones = [
    [Color(0xFFC4D9FF), Color(0xFF3F80F6)],
    [Color(0xFFDDE8FF), Color(0xFF6A9FFC)],
    [Color(0xFF97BDFF), Color(0xFF1D4ED8)],
    [Color(0xFFEEF4FF), Color(0xFF97BDFF)],
    [Color(0xFF6A9FFC), Color(0xFF1E40AF)],
  ];

  @override
  Widget build(BuildContext context) => PressScale(
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Spotlight(
        borderRadius: BorderRadius.circular(26),
        child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [BoxShadow(color: Color(0x8C050F3C), blurRadius: 60, spreadRadius: -24, offset: Offset(0, 30))],
        ),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(height: 170, child: Stack(fit: StackFit.expand, children: [
              DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: const Alignment(-.5, -.87), end: const Alignment(.5, .87), colors: _tones[tone]))),
              if (banner.isNotEmpty) Image.network(mediaUrl(banner), cacheWidth: 600, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox.shrink()),
              const DecoratedBox(decoration: BoxDecoration(gradient: RadialGradient(center: Alignment(-.5, .5), radius: .75, colors: [Color(0xA6FFFFFF), Color(0x00FFFFFF)], stops: [0, .7]))),
              Positioned(left: 12, top: 12, right: 12, child: Align(alignment: Alignment.centerLeft, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: const Color(0xEBFFFFFF), borderRadius: BorderRadius.circular(999)),
                child: Text(category, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700)),
              ))),
            ])),
          ),
          Padding(padding: const EdgeInsets.fromLTRB(4, 14, 4, 6), child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.disp(22, height: 1.08))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(13.5, color: Pa.muted))),
          Padding(padding: const EdgeInsets.fromLTRB(4, 12, 4, 2), child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Flexible(child: Text(date, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(13, weight: FontWeight.w600, color: const Color(0xFF2A3754)))),
            const SizedBox(width: 8),
            Flexible(child: Text(spots, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(13, weight: FontWeight.w600, color: const Color(0xFF2A3754)))),
          ])),
        ]),
        ),
      ),
    ),
  );
}

/// React `EventFan.tsx` + `paper.css`: a 3D fan whose front card turns every 1.8 s (4 s with reduced motion),
/// follows horizontal drags 1:1 and settles with a spring; picking a dot or dragging stops the auto-turning.
class LandingEventFan extends StatefulWidget {
  const LandingEventFan({super.key, required this.cards});
  final List<Widget> cards;
  @override
  State<LandingEventFan> createState() => _FanState();
}

class _FanState extends State<LandingEventFan>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _settleSpring = SpringDescription(mass: 1.0, stiffness: 210.0, damping: 24.0);
  static const _autoSpring = SpringDescription(mass: 1.0, stiffness: 120.0, damping: 20.0);

  late final AnimationController _ctrl = AnimationController.unbounded(vsync: this);
  final ValueNotifier<int> _activeIndex = ValueNotifier<int>(0);
  late List<Widget> _cachedCards;

  Timer? _timer;
  bool _paused = false;
  bool _active = true;
  bool _dragging = false;
  double _dragStartPos = 0.0;
  bool? _lastReduced;

  void _rebuildCardCache() {
    _cachedCards = [
      for (final card in widget.cards) RepaintBoundary(child: card),
    ];
  }

  void _syncActiveIndex() {
    final count = widget.cards.length;
    if (count == 0) return;
    final idx = ((_ctrl.value.round() % count) + count) % count;
    if (_activeIndex.value != idx) _activeIndex.value = idx;
  }

  @override
  void initState() {
    super.initState();
    _rebuildCardCache();
    _ctrl.addListener(_syncActiveIndex);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final r = reducedMotion(context);
    if (_lastReduced != r) {
      _lastReduced = r;
      if (r && _ctrl.isAnimating) {
        _ctrl.stop();
        _ctrl.value = _ctrl.value.roundToDouble();
      }
      _timer?.cancel();
      _start(r);
    }
  }

  void _start(bool reduced) {
    if (!mounted) return;
    _timer = Timer.periodic(Duration(milliseconds: reduced ? 4000 : 1800), (_) {
      if (!mounted ||
          _paused ||
          !_active ||
          _dragging ||
          widget.cards.length < 2 ||
          !TickerMode.valuesOf(context).enabled) {
        return;
      }
      final box = context.findRenderObject();
      final top = paperScreenTop(box);
      if (top == null || box is! RenderBox || !box.hasSize) return;
      if (top > MediaQuery.sizeOf(context).height || top + box.size.height < 0) return;
      final target = _ctrl.value.roundToDouble() + 1.0;
      if (reduced) {
        _ctrl.value = target;
      } else {
        _ctrl.animateWith(
          SpringSimulation(_autoSpring, _ctrl.value, target, _ctrl.velocity.clamp(-4.0, 4.0)),
        );
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
    if (!_active && _ctrl.isAnimating) {
      _ctrl.stop();
      _ctrl.value = _ctrl.value.roundToDouble();
    }
  }

  @override
  void didUpdateWidget(LandingEventFan old) {
    super.didUpdateWidget(old);
    if (old.cards != widget.cards) {
      _rebuildCardCache();
      final count = widget.cards.length;
      if (count == 0) {
        _ctrl.value = 0;
        _activeIndex.value = 0;
      } else if (_activeIndex.value >= count) {
        _ctrl.value = 0;
        _activeIndex.value = 0;
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.removeListener(_syncActiveIndex);
    _ctrl.dispose();
    _activeIndex.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _pick(int index) {
    final count = widget.cards.length;
    if (count == 0) return;
    _paused = true;
    final current = _ctrl.value;
    final curMod = ((current % count) + count) % count;
    var delta = (index - curMod) % count;
    if (delta > count / 2) delta -= count;
    if (delta < -count / 2) delta += count;
    final target = (current + delta).roundToDouble();
    if (reducedMotion(context)) {
      _ctrl.stop();
      _ctrl.value = target;
      return;
    }
    _ctrl.animateWith(
      SpringSimulation(_settleSpring, current, target, _ctrl.velocity.clamp(-5.0, 5.0)),
    );
  }

  void _onDragStart(DragStartDetails _) {
    if (widget.cards.length < 2) return;
    _paused = true;
    _dragging = true;
    _ctrl.stop();
    _dragStartPos = _ctrl.value;
  }

  void _onDragUpdate(DragUpdateDetails details, double cardW) {
    if (!_dragging || widget.cards.length < 2) return;
    _ctrl.value -= details.delta.dx / cardW;
  }

  void _onDragEnd(DragEndDetails details, double cardW) {
    if (!_dragging) return;
    _dragging = false;
    final vCards = -(details.primaryVelocity ?? 0.0) / cardW;
    final current = _ctrl.value;
    final double target;
    if (vCards.abs() > 0.55) {
      target = (vCards > 0 ? (current + 0.05).ceil() : (current - 0.05).floor()).toDouble();
    } else if ((current - _dragStartPos).abs() > 0.2) {
      target = (current > _dragStartPos ? _dragStartPos.round() + 1 : _dragStartPos.round() - 1).toDouble();
    } else {
      target = current.roundToDouble();
    }
    if (reducedMotion(context)) {
      _ctrl.value = target;
      return;
    }
    _ctrl.animateWith(
      SpringSimulation(_settleSpring, current, target, vCards.clamp(-6.0, 6.0)),
    );
  }

  void _onDragCancel() {
    if (!_dragging) return;
    _dragging = false;
    final target = _ctrl.value.roundToDouble();
    if (reducedMotion(context)) {
      _ctrl.value = target;
    } else {
      _ctrl.animateWith(SpringSimulation(_settleSpring, _ctrl.value, target, 0.0));
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.cards.length;
    if (count == 0) return const SizedBox.shrink();
    final screenW = MediaQuery.sizeOf(context).width;
    // paper.css @media (max-width: 640px) hides pos-p2/pos-m2 and tightens pos-p1/pos-m1 to 40%.
    final compact = screenW <= 640;
    final cardW = math.min(320.0, screenW * .78);
    final reduced = reducedMotion(context);

    double offsetFor(int i, double pos) {
      var o = ((i - pos) % count + count) % count;
      if (o > count / 2) o -= count;
      return o;
    }

    return Column(
      children: [
        RepaintBoundary(
          child: GestureDetector(
            onHorizontalDragStart: count >= 2 ? _onDragStart : null,
            onHorizontalDragUpdate: count >= 2 ? (d) => _onDragUpdate(d, cardW) : null,
            onHorizontalDragEnd: count >= 2 ? (d) => _onDragEnd(d, cardW) : null,
            onHorizontalDragCancel: count >= 2 ? _onDragCancel : null,
            child: SizedBox(
              height: compact ? 420 : 460,
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  final pos = _ctrl.value;
                  // Painting order stands in for z-index: furthest first, front-most card last.
                  final order = List.generate(count, (i) => i)
                    ..sort((a, b) => offsetFor(b, pos).abs().compareTo(offsetFor(a, pos).abs()));

                  return Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      for (final i in order)
                        () {
                          final off = offsetFor(i, pos);
                          final pose = _FanPose.atContinuous(off, cardW, phone: compact);
                          if (pose.opacity <= 0.01) return const SizedBox.shrink();
                          final isFront = off.abs() < 0.5;
                          final card = SizedBox(width: cardW, child: _cachedCards[i]);
                          final interactive = isFront
                              ? card
                              : pose.opacity > 0.1
                                  ? GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () => _pick(i),
                                      child: IgnorePointer(child: card),
                                    )
                                  : IgnorePointer(child: card);
                          final accessible = ExcludeSemantics(
                            excluding: !isFront,
                            child: ExcludeFocus(excluding: !isFront, child: interactive),
                          );
                          // Drop expensive ColorFiltered offscreen saveLayer on the front active card.
                          final toned = (!isFront && pose.saturation < 0.99)
                              ? ColorFiltered(
                                  colorFilter: _saturate(pose.saturation),
                                  child: accessible,
                                )
                              : accessible;
                          return KeyedSubtree(
                            key: ValueKey(i),
                            child: Opacity(
                              opacity: pose.opacity,
                              child: Transform(
                                alignment: Alignment.center,
                                transform: Matrix4.identity()
                                  ..setEntry(3, 2, -1 / 1600)
                                  ..translateByDouble(pose.x, 0, 0, 1)
                                  ..rotateY(pose.angle * math.pi / 180)
                                  ..scaleByDouble(pose.scale, pose.scale, 1, 1),
                                child: toned,
                              ),
                            ),
                          );
                        }(),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
        if (count > 1) ...[
          const SizedBox(height: 12),
          ValueListenableBuilder<int>(
            valueListenable: _activeIndex,
            builder: (context, front, _) => Wrap(
              alignment: WrapAlignment.center,
              spacing: 4,
              children: [
                for (var i = 0; i < count; i++)
                  Semantics(
                    button: true,
                    selected: i == front,
                    label: '${i + 1} / $count',
                    child: PressScale(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _pick(i),
                        child: SizedBox(
                          width: 44,
                          height: 44,
                          child: Center(
                            child: AnimatedContainer(
                              duration: Duration(milliseconds: reduced ? 0 : 300),
                              curve: Motion.curve,
                              width: i == front ? 28 : 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: i == front ? Colors.white : Colors.white.withValues(alpha: .4),
                                borderRadius: BorderRadius.circular(6),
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
    this.bleed = 0,
  });
  /// Above zero the band breaks out of the page column by this much on each side and gets the web's torn
  /// paper edges (`.act4 .edge-t / .edge-b`) instead of rounded corners.
  final double bleed;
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
    final top = paperScreenTop(context.findRenderObject());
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

  Widget _band(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(widget.bleed > 0 ? 0 : widget.radius),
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
              // Its own layer: the rolling stripes repaint directly on canvas via repaint listenable.
              child: RepaintBoundary(
                child: CustomPaint(painter: _RollingStripesPainter(_ctrl)),
              ),
            ),
          ),
          Padding(padding: widget.padding, child: widget.child),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.bleed <= 0) return _band(context);
    final width = MediaQuery.sizeOf(context).width;
    return LayoutBuilder(builder: (context, box) {
      final extra = math.max(widget.bleed, (width - box.maxWidth) / 2);
      return LandingBleed(
        extra: extra,
        child: Stack(children: [
          _band(context),
          const Positioned(left: 0, right: 0, top: -1, height: 40, child: IgnorePointer(child: CustomPaint(painter: _TornEdgePainter(top: true)))),
          const Positioned(left: 0, right: 0, bottom: -1, height: 40, child: IgnorePointer(child: CustomPaint(painter: _TornEdgePainter(top: false)))),
        ]),
      );
    });
  }
}

/// Lets its child be [extra] wider on each side than the column it sits in, keeping the child's own height.
class LandingBleed extends SingleChildRenderObjectWidget {
  const LandingBleed({super.key, required this.extra, required super.child});
  final double extra;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderBleed(extra);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) {
    (renderObject as _RenderBleed).extra = extra;
  }
}

class _RenderBleed extends RenderShiftedBox {
  _RenderBleed(this._extra) : super(null);
  double _extra;
  set extra(double value) {
    if (value == _extra) return;
    _extra = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth + _extra * 2;
    child!.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    size = constraints.constrain(Size(constraints.maxWidth, child!.size.height));
    (child!.parentData! as BoxParentData).offset = Offset(-_extra, 0);
  }

  // The parts that stick out of the column must still take taps.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) {
    if (!hitTestChildren(result, position: position)) return false;
    result.add(BoxHitTestEntry(this, position));
    return true;
  }
}

/// `BAND_EDGE_TOP` / `BAND_EDGE_BOTTOM` of the web (1440 x 90), in the page colour; the bottom one is mirrored.
class _TornEdgePainter extends CustomPainter {
  const _TornEdgePainter({required this.top});
  final bool top;
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(0, 0)..lineTo(1440, 0);
    if (top) {
      path..lineTo(1440, 38)..cubicTo(1360, 60, 1270, 70, 1180, 56)..cubicTo(1080, 40, 990, 18, 880, 26)
        ..cubicTo(770, 34, 690, 66, 580, 68)..cubicTo(470, 70, 380, 40, 280, 34)..cubicTo(180, 28, 90, 46, 0, 60);
    } else {
      path..lineTo(1440, 44)..cubicTo(1350, 64, 1260, 66, 1160, 50)..cubicTo(1060, 34, 980, 20, 870, 30)
        ..cubicTo(760, 40, 680, 70, 560, 66)..cubicTo(440, 62, 370, 34, 270, 32)..cubicTo(170, 30, 80, 50, 0, 62);
    }
    path.close();
    canvas.save();
    if (!top) {
      canvas.translate(0, size.height);
      canvas.scale(1, -1);
    }
    canvas.scale(size.width / 1440, size.height / 90);
    canvas.drawPath(path, Paint()..color = Pa.ground);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TornEdgePainter old) => old.top != top;
}

class _RollingStripesPainter extends CustomPainter {
  _RollingStripesPainter(this.animation) : super(repaint: animation);
  final Animation<double> animation;
  static final _paint = Paint()..color = Colors.white.withValues(alpha: .07);

  @override
  void paint(Canvas canvas, Size size) {
    const period = 110.0, stripe = 34.0;
    final shift = (animation.value * 220 * .906) % period;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(25 * math.pi / 180);
    final diag = math.sqrt(size.width * size.width + size.height * size.height);
    for (double x = -diag + shift; x < diag; x += period) {
      canvas.drawRect(Rect.fromLTWH(x, -diag, stripe, diag * 2), _paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RollingStripesPainter old) => old.animation != animation;
}
