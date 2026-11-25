import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';

/// A series of ActivityChart: its name, one value per day, tone a (b600) or b (e500).
typedef ChartSeries = ({String label, List<num> values, bool b});

const _colorA = Color(0xFF2563EB);
const _colorB = Color(0xFF10B981);
const _maxTicks = 6;

/// dashboard/ActivityChart.tsx: one bar per day (two stacked series when there are two) or, in trend
/// mode, a smoothed line over the same days. Touching the chart picks a day: a dashed line across, a
/// dot on each series and the day's numbers. The days run along the bottom (`.ak-axis`).
class ActivityChart extends StatefulWidget {
  const ActivityChart({super.key, required this.series, required this.labels, this.trend = false, this.smoothing = 3});
  final List<ChartSeries> series;
  final List<String> labels;
  final bool trend;
  final int smoothing;
  @override
  State<ActivityChart> createState() => _ActivityChartState();
}

class _ActivityChartState extends State<ActivityChart> {
  int? _picked;
  static const _h = 180.0;

  num _v(ChartSeries s, int day) => day < s.values.length ? s.values[day] : 0;

  List<double> _average(List<num> values) => [
        for (var i = 0; i < values.length; i++)
          () {
            final w = values.sublist(math.max(0, i - widget.smoothing + 1), i + 1);
            return w.fold<num>(0, (a, b) => a + b) / w.length;
          }(),
      ];

  @override
  void didUpdateWidget(ActivityChart old) {
    super.didUpdateWidget(old);
    if (_picked != null && _picked! >= widget.labels.length) _picked = null;
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.labels.length;
    final series = widget.series;
    final totals = [for (var d = 0; d < count; d++) series.fold<num>(0, (sum, s) => sum + _v(s, d))];
    final max = math.max<num>(1, totals.fold<num>(0, (a, b) => math.max(a, b)));
    final lines = [for (final s in series) _average(s.values)];
    final top = math.max<double>(1, lines.expand((l) => l).fold<double>(0, (a, b) => math.max(a, b)));
    final trend = widget.trend;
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
        if (count == 0) return null;
        final ratio = (dx / w).clamp(0.0, 1.0);
        return trend ? (ratio * (count - 1)).round() : math.min(count - 1, (ratio * count).floor());
      }

      final gap = count > 31 ? 2.0 : 6.0;
      final picked = _picked;
      final tipLeft = picked == null ? 0.0 : xOf(picked);

      final chart = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (e) => setState(() => _picked = dayAt(e.localPosition.dx)),
        onHorizontalDragStart: (e) => setState(() => _picked = dayAt(e.localPosition.dx)),
        onHorizontalDragUpdate: (e) => setState(() => _picked = dayAt(e.localPosition.dx)),
        child: SizedBox(
          height: _h,
          child: Stack(clipBehavior: Clip.none, children: [
            if (trend)
              Positioned.fill(child: CustomPaint(painter: _TrendPainter(lines: lines, top: top, colors: [for (final s in series) s.b ? _colorB : _colorA], xOf: xOf)))
            else
              Positioned.fill(child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (var day = 0; day < count; day++) ...[
                  if (day > 0) SizedBox(width: gap),
                  Expanded(child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: picked != null && picked != day ? .45 : 1,
                    child: _Bar(
                      delay: math.min(day, 30) * 12,
                      parts: [
                        for (final s in series.reversed)
                          if (_v(s, day) > 0) (height: math.max(3.0, (_v(s, day) / max) * _h - 2), color: s.b ? _colorB : _colorA),
                      ],
                      empty: totals[day] == 0,
                    ),
                  )),
                ],
              ])),
            if (picked != null) ...[
              Positioned(left: w * tipLeft / 100 - .75, top: 0, bottom: 0, child: CustomPaint(size: const Size(1.5, _h), painter: _DashPainter())),
              for (var i = 0; i < series.length; i++)
                Positioned(
                  left: w * tipLeft / 100 - 5.5, top: _h * markerY(i, picked) / 100 - 5.5,
                  child: Container(width: 11, height: 11, decoration: BoxDecoration(color: series[i].b ? _colorB : _colorA, shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2), boxShadow: const [BoxShadow(color: Color(0x59132A63), blurRadius: 6, offset: Offset(0, 2))])),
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

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
    });
  }
}

/// A day's bar (`.col i`): its stacked parts (radius 6 6 2 2, 2px apart) growing from the bottom.
class _Bar extends StatelessWidget {
  const _Bar({required this.parts, required this.empty, required this.delay});
  final List<({double height, Color color})> parts;
  final bool empty;
  final int delay;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 600 + delay),
        curve: Interval(delay / (600 + delay), 1, curve: Pa.ease),
        builder: (_, v, child) => Transform(alignment: Alignment.bottomCenter, transform: Matrix4.diagonal3Values(1, v, 1), child: child),
        child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) const SizedBox(height: 2),
            Container(height: parts[i].height, decoration: BoxDecoration(color: parts[i].color,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2)))),
          ],
          if (empty) Container(height: 3, decoration: BoxDecoration(color: Pa.b100, borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2)))),
        ]),
      );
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
      final path = Path();
      for (var i = 0; i < pts.length; i++) {
        final x = size.width * xOf(i) / 100;
        final y = size.height * (100 - (pts[i] / top) * 92) / 100;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, Paint()
        ..color = colors[l]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round);
    }
  }
  @override
  bool shouldRepaint(_TrendPainter old) => true;
}
