import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart' show PaSkeleton;

/// A series of ActivityChart: its name, one value per day, tone a (b600) or b (e500).
typedef ChartSeries = ({String label, List<num> values, bool b});

const _colorA = Color(0xFF2563EB);
const _colorB = Color(0xFF10B981);
const _maxTicks = 6;

class _BarSlice {
  const _BarSlice(this.height, this.color);
  final double height;
  final Color color;
}

/// dashboard/ActivityChart.tsx: 60/120fps GPU-painted bar & smoothed trend chart.
/// Uses a single AnimationController + CustomPainter instead of N per-day widgets so switching
/// 7/30/90 days, Conturi noi/Logări/Oportunități, or Bare/Trend morphs smoothly with zero jank.
class ActivityChart extends StatefulWidget {
  const ActivityChart({
    super.key,
    required this.series,
    required this.labels,
    this.trend = false,
    this.smoothing = 3,
    this.loading = false,
  });
  final List<ChartSeries> series;
  final List<String> labels;
  final bool trend;
  final int smoothing;
  final bool loading;
  @override
  State<ActivityChart> createState() => _ActivityChartState();
}

class _ActivityChartState extends State<ActivityChart>
    with SingleTickerProviderStateMixin {
  int? _picked;
  static const _h = 180.0;

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _anim,
    curve: Curves.easeOutCubic,
  );

  // Previous & target normalized bar geometry for smooth morphing across metric switches
  List<List<_BarSlice>> _fromBars = const [];
  List<List<_BarSlice>> _toBars = const [];
  List<List<double>> _fromLines = const [];
  List<List<double>> _toLines = const [];
  List<Color> _toColors = const [];
  double _fromTop = 1, _toTop = 1;
  bool _growFromZero = true;

  num _v(ChartSeries s, int day) => day < s.values.length ? s.values[day] : 0;

  List<double> _average(List<num> values) => [
        for (var i = 0; i < values.length; i++)
          () {
            final w = values.sublist(math.max(0, i - widget.smoothing + 1), i + 1);
            return w.fold<num>(0, (a, b) => a + b) / w.length;
          }(),
      ];

  ({List<List<_BarSlice>> bars, List<List<double>> lines, List<Color> colors, double top}) _computeGeometry() {
    final count = widget.labels.length;
    final series = widget.series;
    final totals = [for (var d = 0; d < count; d++) series.fold<num>(0, (sum, s) => sum + _v(s, d))];
    final max = math.max<num>(1, totals.fold<num>(0, (a, b) => math.max(a, b)));
    final lines = [for (final s in series) _average(s.values)];
    final top = math.max<double>(1, lines.expand((l) => l).fold<double>(0, (a, b) => math.max(a, b)));
    final colors = [for (final s in series) s.b ? _colorB : _colorA];

    final bars = <List<_BarSlice>>[
      for (var day = 0; day < count; day++)
        [
          for (final s in series)
            if (_v(s, day) > 0)
              _BarSlice(math.max(3.0, (_v(s, day) / max) * _h - 2), s.b ? _colorB : _colorA),
        ],
    ];
    return (bars: bars, lines: lines, colors: colors, top: top);
  }

  List<List<_BarSlice>> _currentBars(double progress) {
    if (_growFromZero || _fromBars.length != _toBars.length) {
      return [
        for (var d = 0; d < _toBars.length; d++)
          [for (final s in _toBars[d]) _BarSlice(s.height * progress, s.color)],
      ];
    }
    return [
      for (var d = 0; d < _toBars.length; d++)
        _lerpDay(_fromBars[d], _toBars[d], progress),
    ];
  }

  static List<_BarSlice> _lerpDay(List<_BarSlice> a, List<_BarSlice> b, double t) {
    final len = math.max(a.length, b.length);
    if (len == 0) return const [];
    final out = <_BarSlice>[];
    for (var i = 0; i < len; i++) {
      final sa = i < a.length ? a[i] : _BarSlice(0, b[i].color);
      final sb = i < b.length ? b[i] : _BarSlice(0, a[i].color);
      final h = sa.height + (sb.height - sa.height) * t;
      final c = Color.lerp(sa.color, sb.color, t) ?? sb.color;
      if (h > 0.5) out.add(_BarSlice(h, c));
    }
    return out;
  }

  List<List<double>> _currentLines(double progress) {
    if (_growFromZero || _fromLines.length != _toLines.length ||
        (_toLines.isNotEmpty && _fromLines.isNotEmpty && _fromLines[0].length != _toLines[0].length)) {
      return [
        for (final line in _toLines)
          [for (final v in line) v * progress],
      ];
    }
    return [
      for (var s = 0; s < _toLines.length; s++)
        [
          for (var i = 0; i < _toLines[s].length; i++)
            _fromLines[s][i] + (_toLines[s][i] - _fromLines[s][i]) * progress,
        ],
    ];
  }

  bool _seriesChanged(ActivityChart old) {
    if (old.labels.length != widget.labels.length) return true;
    if (old.series.length != widget.series.length) return true;
    if (old.smoothing != widget.smoothing) return true;
    for (var i = 0; i < widget.series.length; i++) {
      final a = old.series[i], b = widget.series[i];
      if (a.label != b.label || a.b != b.b || a.values.length != b.values.length) return true;
      for (var j = 0; j < a.values.length; j++) {
        if (a.values[j] != b.values[j]) return true;
      }
    }
    return false;
  }

  void _syncGeometry({required bool animate, required bool sameCount}) {
    final next = _computeGeometry();
    final cur = _anim.isAnimating ? _t.value : 1.0;
    if (sameCount && _toBars.isNotEmpty && !widget.loading) {
      _fromBars = _currentBars(cur);
      _fromLines = _currentLines(cur);
      _fromTop = _fromTop + (_toTop - _fromTop) * cur;
      _growFromZero = false;
    } else {
      _fromBars = const [];
      _fromLines = const [];
      _fromTop = next.top;
      _growFromZero = true;
    }
    _toBars = next.bars;
    _toLines = next.lines;
    _toColors = next.colors;
    _toTop = next.top;
    if (animate) {
      _anim.forward(from: 0);
    } else {
      _anim.value = 1;
    }
  }

  @override
  void initState() {
    super.initState();
    _syncGeometry(animate: true, sameCount: false);
  }

  @override
  void didUpdateWidget(ActivityChart old) {
    super.didUpdateWidget(old);
    if (_picked != null && (_picked! >= widget.labels.length || old.labels.length != widget.labels.length)) {
      _picked = null;
    }
    if (widget.loading) return;
    if (old.loading && !widget.loading) {
      _syncGeometry(animate: true, sameCount: false);
      return;
    }
    if (_seriesChanged(old)) {
      final sameCount = old.labels.length == widget.labels.length;
      _syncGeometry(animate: true, sameCount: sameCount);
    } else if (old.trend != widget.trend) {
      _picked = null;
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Skeleton only on the first load; on a period switch the current chart stays (dimmed) and then morphs,
    // instead of flashing chart → grey skeleton → bars growing again.
    if (widget.loading && _toBars.isEmpty && _toLines.isEmpty) {
      return const _ChartSkeleton(height: _h);
    }
    final count = widget.labels.length;
    final series = widget.series;
    final totals = [for (var d = 0; d < count; d++) series.fold<num>(0, (sum, s) => sum + _v(s, d))];
    final max = math.max<num>(1, totals.fold<num>(0, (a, b) => math.max(a, b)));
    final lines = _toLines;
    final top = _toTop;
    final trend = widget.trend;
    final reduced = MediaQuery.disableAnimationsOf(context);
    double xOf(int i) => trend ? (count > 1 ? i * 100 / (count - 1) : 50) : (i + .5) * 100 / math.max(1, count);
    double markerY(int index, int day) {
      if (trend) return 100 - (lines[index][day] / top) * 92;
      final stacked = series.take(index + 1).fold<num>(0, (sum, x) => sum + _v(x, day));
      return 100 - (stacked / max) * 100;
    }

    final tickEvery = math.max(1, (count / _maxTicks).ceil());
    final all = [for (var i = 0; i < count; i++) if (i % tickEvery == 0 || i == count - 1) i];
    final ticks = [
      for (var k = 0; k < all.length; k++)
        if (all[k] == count - 1 || k == all.length - 1 || count - 1 - all[k] >= tickEvery * .6) all[k],
    ];

    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      int? dayAt(double dx) {
        if (count == 0 || w <= 0) return null;
        final ratio = (dx / w).clamp(0.0, 1.0);
        return trend ? (ratio * (count - 1)).round() : math.min(count - 1, (ratio * count).floor());
      }

      final gap = count > 31 ? 2.0 : count > 14 ? 4.0 : 6.0;
      final picked = _picked != null && _picked! < count ? _picked : null;
      final tipLeft = picked == null ? 0.0 : xOf(picked);

      final chart = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (e) => setState(() => _picked = dayAt(e.localPosition.dx)),
        onHorizontalDragStart: (e) => setState(() => _picked = dayAt(e.localPosition.dx)),
        onHorizontalDragUpdate: (e) => setState(() => _picked = dayAt(e.localPosition.dx)),
        child: SizedBox(
          height: _h,
          child: Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: AnimatedSwitcher(
                duration: Duration(milliseconds: reduced ? 0 : 220),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                child: AnimatedBuilder(
                  key: ValueKey(trend),
                  animation: _t,
                  builder: (_, _) {
                    final progress = reduced ? 1.0 : _t.value;
                    if (trend) {
                      final curTop = _growFromZero ? _toTop : (_fromTop + (_toTop - _fromTop) * progress);
                      return CustomPaint(
                        size: Size(w, _h),
                        painter: _TrendPainter(
                          lines: _currentLines(progress),
                          top: math.max(1.0, curTop),
                          colors: _toColors,
                          xOf: xOf,
                        ),
                      );
                    }
                    return CustomPaint(
                      size: Size(w, _h),
                      painter: _BarsPainter(
                        bars: _currentBars(progress),
                        gap: gap,
                        picked: picked,
                        growProgress: _growFromZero ? progress : 1.0,
                      ),
                    );
                  },
                ),
              ),
            ),
            if (picked != null) ...[
              Positioned(left: w * tipLeft / 100 - .75, top: 0, bottom: 0, child: CustomPaint(size: const Size(1.5, _h), painter: _DashPainter())),
              for (var i = 0; i < series.length; i++)
                Positioned(
                  left: w * tipLeft / 100 - 5.5,
                  top: _h * markerY(i, picked) / 100 - 5.5,
                  child: Container(
                    width: 11, height: 11,
                    decoration: BoxDecoration(
                      color: series[i].b ? _colorB : _colorA,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [BoxShadow(color: Color(0x59132A63), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              Positioned(
                left: w * tipLeft / 100, top: -6,
                child: FractionalTranslation(
                  translation: Offset(tipLeft > 70 ? -1 : tipLeft < 30 ? 0 : -.5, 0),
                  child: _Tip(
                    label: widget.labels[picked],
                    rows: [
                      for (var i = 0; i < series.length; i++)
                        (series[i].label, _v(series[i], picked), series[i].b ? _colorB : _colorA, trend ? lines[i][picked] : null),
                    ],
                  ),
                ),
              ),
            ],
          ]),
        ),
      );

      final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(label: [for (var d = 0; d < count; d++) '${widget.labels[d]}: ${series.map((s) => '${s.label} ${_v(s, d)}').join(', ')}'].join('; '), child: chart),
        const SizedBox(height: 6),
        SizedBox(
          height: 16,
          child: Stack(clipBehavior: Clip.none, children: [
            for (final i in ticks)
              Positioned(
                left: w * xOf(i) / 100, top: 0,
                child: FractionalTranslation(
                  translation: Offset(i == 0 && trend ? 0 : i == count - 1 && trend ? -1 : -.5, 0),
                  child: Text(widget.labels[i], maxLines: 1, softWrap: false, style: PaType.text(11, weight: FontWeight.w600, color: Pa.soft, height: 16 / 11)),
                ),
              ),
          ]),
        ),
      ]);
      return RepaintBoundary(
        child: IgnorePointer(
          ignoring: widget.loading,
          child: AnimatedOpacity(
            opacity: widget.loading ? .45 : 1,
            duration: Duration(milliseconds: reduced ? 0 : 160),
            child: body,
          ),
        ),
      );
    });
  }
}

class _ChartSkeleton extends StatelessWidget {
  const _ChartSkeleton({required this.height});
  final double height;
  static const _ratios = [.32, .58, .44, .82, .62, .92, .48, .72, .38, .66];
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: height,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < _ratios.length; i++) ...[
                  if (i > 0) const SizedBox(width: 6),
                  Expanded(child: PaSkeleton(height: height * _ratios[i], radius: 8)),
                ],
              ],
            ),
          ),
          const SizedBox(height: 6),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              PaSkeleton(width: 44, height: 12, radius: 6),
              PaSkeleton(width: 44, height: 12, radius: 6),
              PaSkeleton(width: 44, height: 12, radius: 6),
              PaSkeleton(width: 44, height: 12, radius: 6),
            ],
          ),
        ],
      );
}

class _BarsPainter extends CustomPainter {
  const _BarsPainter({
    required this.bars,
    required this.gap,
    required this.picked,
    required this.growProgress,
  });
  final List<List<_BarSlice>> bars;
  final double gap;
  final int? picked;
  final double growProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final count = bars.length;
    if (count == 0) return;
    final totalGap = gap * (count - 1);
    final barW = math.max(1.5, (size.width - totalGap) / count);
    final rTop = Radius.circular(math.min(6.0, barW * .45));
    final rBot = Radius.circular(math.min(2.0, barW * .25));
    final emptyPaint = Paint()..color = Pa.b100;

    for (var day = 0; day < count; day++) {
      final x = day * (barW + gap);
      final dim = picked != null && picked != day ? .45 : 1.0;
      final slices = bars[day];
      if (slices.isEmpty) {
        final rect = Rect.fromLTWH(x, size.height - 3, barW, 3);
        canvas.drawRRect(
          RRect.fromRectAndCorners(rect, topLeft: rTop, topRight: rTop, bottomLeft: rBot, bottomRight: rBot),
          emptyPaint..color = Pa.b100.withValues(alpha: dim),
        );
        continue;
      }
      var yBottom = size.height;
      for (var i = 0; i < slices.length; i++) {
        final slice = slices[i];
        final h = slice.height.clamp(0.0, yBottom);
        if (h <= 0.5) continue;
        final rect = Rect.fromLTWH(x, yBottom - h, barW, h);
        canvas.drawRRect(
          RRect.fromRectAndCorners(rect, topLeft: rTop, topRight: rTop, bottomLeft: rBot, bottomRight: rBot),
          Paint()..color = slice.color.withValues(alpha: dim),
        );
        yBottom -= h + 2;
        if (yBottom <= 0) break;
      }
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) =>
      old.bars != bars || old.gap != gap || old.picked != picked || old.growProgress != growProgress;
}

/// `.ak-tip`: the picked day's numbers on #0f1d40 (radius 12, padding 8x10, 12/1.3, at least 132 wide).
class _Tip extends StatelessWidget {
  const _Tip({required this.label, required this.rows});
  final String label;
  final List<(String, num, Color, double?)> rows;
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          constraints: const BoxConstraints(minWidth: 132),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFF0F1D40), borderRadius: BorderRadius.circular(12),
              boxShadow: const [BoxShadow(color: Color(0x990B1630), blurRadius: 28, spreadRadius: -12, offset: Offset(0, 12))]),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: PaType.text(12, weight: FontWeight.w700, color: Colors.white, height: 1.3)),
            for (final r in rows) ...[
              const SizedBox(height: 3),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: r.$3, shape: BoxShape.circle)),
                const SizedBox(width: 6),
                Text.rich(TextSpan(style: PaType.text(12, color: const Color(0xD9FFFFFF), height: 1.3), children: [
                  TextSpan(text: '${r.$1}: '),
                  TextSpan(text: '${r.$2}', style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xD9FFFFFF), height: 1.3)),
                  if (r.$4 != null) TextSpan(text: ' · medie ${r.$4!.toStringAsFixed(1)}', style: PaType.text(10, color: const Color(0x99FFFFFF), height: 1.3)),
                ])),
              ]),
            ],
          ]),
        ),
      );
}

class _DashPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Pa.b300..strokeWidth = 1.5;
    for (double y = 0; y < size.height; y += 6) {
      canvas.drawLine(Offset(.75, y), Offset(.75, math.min(size.height, y + 3)), p);
    }
  }
  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.lines, required this.top, required this.colors, required this.xOf});
  final List<List<double>> lines;
  final double top;
  final List<Color> colors;
  final double Function(int) xOf;
  @override
  void paint(Canvas canvas, Size size) {
    for (var l = 0; l < lines.length; l++) {
      final pts = lines[l];
      if (pts.isEmpty) continue;
      final offsets = <Offset>[
        for (var i = 0; i < pts.length; i++)
          Offset(size.width * xOf(i) / 100, size.height * (100 - (pts[i] / top) * 92) / 100),
      ];
      final path = Path()..moveTo(offsets.first.dx, offsets.first.dy);
      if (offsets.length == 2) {
        path.lineTo(offsets[1].dx, offsets[1].dy);
      } else {
        for (var i = 0; i < offsets.length - 1; i++) {
          final p0 = offsets[math.max(0, i - 1)];
          final p1 = offsets[i];
          final p2 = offsets[i + 1];
          final p3 = offsets[math.min(offsets.length - 1, i + 2)];
          final c1 = Offset(p1.dx + (p2.dx - p0.dx) / 6, (p1.dy + (p2.dy - p0.dy) / 6).clamp(0, size.height));
          final c2 = Offset(p2.dx - (p3.dx - p1.dx) / 6, (p2.dy - (p3.dy - p1.dy) / 6).clamp(0, size.height));
          path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
        }
      }
      // Subtle area fill under curve
      final fillPath = Path.from(path)
        ..lineTo(offsets.last.dx, size.height)
        ..lineTo(offsets.first.dx, size.height)
        ..close();
      canvas.drawPath(
        fillPath,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [colors[l].withValues(alpha: .16), colors[l].withValues(alpha: .0)],
          ).createShader(Offset.zero & size),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = colors[l]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
  }
  @override
  bool shouldRepaint(_TrendPainter old) => true;
}
