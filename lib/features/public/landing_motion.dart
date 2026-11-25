import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart';

double phase(double value, double start, double end) =>
    ((value - start) / (end - start)).clamp(0, 1).toDouble();
bool reducedMotion(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
    MediaQuery.accessibleNavigationOf(context) ||
    MediaQuery.textScalerOf(context).scale(1) > 1.3;

class LandingFacultyMotion extends StatelessWidget {
  const LandingFacultyMotion({super.key, required this.scroll});
  final ScrollController scroll;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 300,
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < 4; i++)
          PaperReveal(
            scroll: scroll,
            depth: i + 1,
            child: SvgPicture.asset(
              'assets/images/landing-faculty-$i.svg',
              fit: BoxFit.contain,
            ),
          ),
      ],
    ),
  );
}

class LandingPartnerMotion extends StatefulWidget {
  const LandingPartnerMotion({
    super.key,
    required this.scroll,
    required this.names,
  });
  final ScrollController scroll;
  final List<String> names;
  @override
  State<LandingPartnerMotion> createState() => _PartnerMotionState();
}

class _PartnerMotionState extends State<LandingPartnerMotion>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 16),
  );
  bool _resumed = true;
  void _update() {
    if (!mounted) return;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    final top = box.localToGlobal(Offset.zero).dy;
    final visible =
        top < MediaQuery.sizeOf(context).height && top + box.size.height > 0;
    final run =
        _resumed &&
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

  @override
  Widget build(BuildContext context) {
    if (reducedMotion(context) || widget.names.isEmpty) {
      return const SizedBox.shrink();
    }
    const lanes = [
      (
        Offset(-.14, 1.18),
        Offset(.28, .70),
        Offset(.31, .66),
        Offset(.49, .47),
      ),
      (
        Offset(1.16, -.22),
        Offset(.72, .24),
        Offset(.69, .27),
        Offset(.51, .45),
      ),
      (
        Offset(1.18, 1.16),
        Offset(.72, .71),
        Offset(.69, .67),
        Offset(.51, .47),
      ),
      (
        Offset(-.16, -.20),
        Offset(.29, .25),
        Offset(.32, .28),
        Offset(.49, .45),
      ),
    ];
    return ExcludeSemantics(
      child: SizedBox(
        height: 300,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(colors: [Colors.white, Pa.b50, Pa.b100]),
            ),
            child: LayoutBuilder(
              builder: (context, box) => AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => Stack(
                  children: [
                    Positioned.fill(
                      child: CustomPaint(painter: _PartnerRails()),
                    ),
                    Align(
                      alignment: const Alignment(0, -.1),
                      child: Image.asset(
                        'assets/images/logo-bulb.png',
                        width: 54,
                        height: 90,
                      ),
                    ),
                    for (var i = 0; i < math.min(8, widget.names.length); i++)
                      Builder(
                        builder: (context) {
                          final p = (_controller.value + i / 8) % 1;
                          final lane = lanes[i % lanes.length];
                          final point = p < .28
                              ? Offset.lerp(
                                  lane.$1,
                                  lane.$2,
                                  Curves.easeOutCubic.transform(p / .28),
                                )!
                              : p < .7
                              ? Offset.lerp(lane.$2, lane.$3, (p - .28) / .42)!
                              : Offset.lerp(
                                  lane.$3,
                                  lane.$4,
                                  Curves.easeInCubic.transform((p - .7) / .3),
                                )!;
                          final opacity =
                              phase(p, 0, .12) * (1 - phase(p, .83, 1));
                          return Positioned(
                            left: point.dx * box.maxWidth - 60,
                            top: point.dy * box.maxHeight - 16,
                            child: Opacity(
                              opacity: opacity,
                              child: Transform.scale(
                                scale: 1 - phase(p, .7, 1) * .8,
                                child: Container(
                                  width: 120,
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: Pa.shadow,
                                  ),
                                  child: Text(
                                    widget.names[i],
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: PaType.text(12),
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
          ),
        ),
      ),
    );
  }
}

class _PartnerRails extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final origin = Offset(size.width * .5, size.height * .46);
    final paint = Paint()
      ..color = Pa.b300.withValues(alpha: .5)
      ..strokeWidth = 1;
    for (var i = 0; i < 14; i++) {
      final a = i * math.pi / 7;
      canvas.drawLine(
        origin,
        origin + Offset(math.cos(a) * size.width, math.sin(a) * size.height),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_PartnerRails old) => false;
}

class LandingPaperWaves extends StatelessWidget {
  const LandingPaperWaves({super.key, required this.scroll});
  final ScrollController scroll;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 100,
    child: Stack(
      fit: StackFit.expand,
      children: [
        for (var i = 0; i < 3; i++)
          PaperReveal(
            scroll: scroll,
            depth: i + 1,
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
    final y = 25.0 + layer * 24;
    final path = Path()
      ..moveTo(0, y)
      ..cubicTo(
        size.width * .25,
        y - 30,
        size.width * .65,
        y + 32,
        size.width,
        y - 10,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(path, Paint()..color = [Pa.b100, Pa.b300, Pa.b700][layer]);
  }

  @override
  bool shouldRepaint(_WaveLayer old) => old.layer != layer;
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
    final height = math.max(500.0, MediaQuery.sizeOf(context).height - 120);
    return SizedBox(
      height: height * screens,
      child: LayoutBuilder(
        builder: (anchor, constraints) => AnimatedBuilder(
          animation: scroll,
          builder: (context, _) {
            final box = anchor.findRenderObject();
            final top = box is RenderBox && box.hasSize
                ? box.localToGlobal(Offset.zero).dy
                : 120.0;
            final travel = height * (screens - 1);
            final offset = (120 - top).clamp(0.0, travel).toDouble();
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: offset,
                  left: 0,
                  right: 0,
                  height: height,
                  child: ClipRect(child: builder(context, offset / travel)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class PaperReveal extends StatelessWidget {
  const PaperReveal({
    super.key,
    required this.scroll,
    required this.child,
    this.horizontal = false,
    this.depth = 1,
  });
  final ScrollController scroll;
  final Widget child;
  final bool horizontal;
  final double depth;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (anchor, _) => AnimatedBuilder(
      animation: scroll,
      child: child,
      builder: (context, child) {
        if (reducedMotion(context)) return child!;
        final box = anchor.findRenderObject();
        final height = MediaQuery.sizeOf(context).height;
        final top = box is RenderBox && box.hasSize
            ? box.localToGlobal(Offset.zero).dy
            : 0.0;
        final progress = phase(height - top, 0, height * .6);
        return TweenAnimationBuilder<double>(
          tween: Tween(end: progress),
          duration: const Duration(milliseconds: 160),
          builder: (context, p, _) => Opacity(
            opacity: p,
            child: Transform.translate(
              offset: Offset(
                horizontal ? -64 * depth * (1 - p) : 0,
                horizontal ? 0 : 36 * depth * (1 - p),
              ),
              child: child,
            ),
          ),
        );
      },
    ),
  );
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
        PaButton(d.t('landing.hero.eventsChip'), onTap: onEvents),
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
                          PaButton(
                            d.t('landing.hero.eventsChip'),
                            onTap: onEvents,
                          ),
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

class LandingHowMotion extends StatelessWidget {
  const LandingHowMotion({super.key, required this.scroll, required this.d});
  final ScrollController scroll;
  final Dict d;
  @override
  Widget build(BuildContext context) {
    final steps = asList(d.node('landing.how.steps'));
    Widget step(int i, {required bool active, required bool done}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AnimatedContainer(
        duration: Duration(milliseconds: reducedMotion(context) ? 0 : 240),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: active ? Pa.b50 : Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: active ? Pa.b600 : Pa.b100),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(done ? '✓' : '${i + 1}', style: PaType.title),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(str(steps[i]['title']), style: PaType.title),
                  if (active || reducedMotion(context))
                    Text(str(steps[i]['text'])),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (reducedMotion(context)) {
      return Column(
        children: [
          for (var i = 0; i < steps.length; i++)
            step(i, active: true, done: true),
        ],
      );
    }
    return PaperScene(
      scroll: scroll,
      screens: 4,
      builder: (context, p) {
        final active = math.min(steps.length - 1, (p * steps.length).floor());
        final joined = phase(p, .15, .4),
            landed = phase(p, .48, .78),
            shared = phase(p, .75, 1);
        return LayoutBuilder(
          builder: (context, box) => Column(
            children: [
              LinearProgressIndicator(value: p, minHeight: 4),
              const SizedBox(height: 12),
              for (var i = 0; i < steps.length; i++)
                step(i, active: i == active, done: i < active),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: math.min(360, box.maxWidth),
                    height: 380,
                    child: MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          Transform.rotate(
                            angle: (1 - landed) * -.06,
                            child: Transform.scale(
                              scale: .82 + .18 * landed,
                              child: Container(
                                width: math.min(360, box.maxWidth),
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  border: Border.all(color: Pa.b100),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: Pa.shadow,
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.t('landing.cv.name'),
                                      style: PaType.title,
                                    ),
                                    Text(d.t('landing.cv.headline')),
                                    const Divider(),
                                    for (final entry in asList(
                                      d.node('landing.cv.entries'),
                                    ).take(2))
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 8,
                                        ),
                                        child: Text('✓ ${entry['role']}'),
                                      ),
                                    Opacity(
                                      opacity: landed,
                                      child: Text(
                                        '✓ ${str(asList(d.node('landing.events.mock')).firstOrNull?['title'])}',
                                        style: PaType.title,
                                      ),
                                    ),
                                    Opacity(
                                      opacity: shared,
                                      child: Wrap(
                                        spacing: 8,
                                        children: [
                                          PaTag(d.t('landing.cv.floatPublic')),
                                          PaTag(d.t('landing.cv.floatPdf')),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (landed < 1)
                            Transform.translate(
                              offset: Offset(
                                (1 - landed) * 30,
                                -(1 - landed) * 20,
                              ),
                              child: Opacity(
                                opacity: 1 - landed,
                                child: PaCard(
                                  pad: true,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        str(
                                          asList(d.node('landing.events.mock'))
                                              .firstOrNull?['title'],
                                        ),
                                        style: PaType.title,
                                      ),
                                      const SizedBox(height: 16),
                                      PaTag(
                                        d.t(
                                          joined > .8
                                              ? 'landing.how.confirmed'
                                              : 'landing.how.join',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// EventFan's automatic front card pauses after a manual choice and while off screen/backgrounded.
class LandingEventFan extends StatefulWidget {
  const LandingEventFan({super.key, required this.cards});
  final List<Widget> cards;
  @override
  State<LandingEventFan> createState() => _FanState();
}

class _FanState extends State<LandingEventFan> with WidgetsBindingObserver {
  Timer? _timer;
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
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.cards.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SizedBox(
          height: 340,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (var n = widget.cards.length - 1; n >= 0; n--)
                Builder(
                  builder: (context) {
                    final i = (_front + n) % widget.cards.length;
                    final offset = n > widget.cards.length / 2
                        ? n - widget.cards.length
                        : n;
                    return AnimatedContainer(
                      key: ValueKey(i),
                      duration: Duration(
                        milliseconds: reducedMotion(context) ? 0 : 450,
                      ),
                      curve: Curves.easeOutCubic,
                      transformAlignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..translateByDouble(
                          offset * 22.0,
                          offset.abs() * 8.0,
                          0,
                          1,
                        )
                        ..rotateZ(offset * .055)
                        ..scaleByDouble(
                          n == 0 ? 1 : .88,
                          n == 0 ? 1 : .88,
                          1,
                          1,
                        ),
                      child: ExcludeSemantics(
                        excluding: n != 0,
                        child: ExcludeFocus(
                          excluding: n != 0,
                          child: IgnorePointer(
                            ignoring: n != 0,
                            child: SizedBox(width: 310, child: widget.cards[i]),
                          ),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (var i = 0; i < widget.cards.length; i++)
              IconButton(
                tooltip: '${i + 1} / ${widget.cards.length}',
                onPressed: () => setState(() {
                  _paused = true;
                  _front = i;
                }),
                icon: Icon(
                  i == _front ? Icons.circle : Icons.circle_outlined,
                  size: 12,
                ),
              ),
          ],
        ),
      ],
    );
  }
}
