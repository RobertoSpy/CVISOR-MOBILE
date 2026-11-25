import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';

// features/admin/dashboard/ActivityChart.tsx with the .ak-chart / .ak-axis / .ak-tip rules of app-kit.css.

class OaSeries {
  const OaSeries(this.label, this.values, {this.tone = 'a'});
  final String label;
  final List<num> values;
  final String tone;
  Color get color => tone == 'b' ? Pa.e500 : Pa.b600;
}

/// Daily activity: one bar per day, or a smoothed line in trend mode. Touching the chart picks a day
/// (a dashed line across, a dot on each series and the day's numbers in a dark tip).
class OaActivityChart extends StatefulWidget {
  const OaActivityChart({super.key, required this.series, required this.labels, required this.mode, this.smoothing = 3});
  final List<OaSeries> series;
  final List<String> labels;
  final String mode; // 'bar' | 'trend'
  final int smoothing;
  @override
  State<OaActivityChart> createState() => _OaActivityChartState();
}

class _OaActivityChartState extends State<OaActivityChart> {
  static const _height = 180.0;
  static const _maxTicks = 6;
  int? _picked;

  @override
  void didUpdateWidget(OaActivityChart old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode || old.labels.length != widget.labels.length) _picked = null;
  }

  List<double> _average(List<num> values) => [
        for (var i = 0; i < values.length; i++)
          () {
            final from = math.max(0, i - widget.smoothing + 1);
            final w = values.sublist(from, i + 1);
            return w.fold<double>(0, (a, b) => a + b) / w.length;
          }(),
      ];

  @override
  Widget build(BuildContext context) {
    final count = widget.labels.length;
    final trend = widget.mode == 'trend';
    num at(OaSeries s, int day) => day < s.values.length ? s.values[day] : 0;
    final totals = [for (var day = 0; day < count; day++) widget.series.fold<num>(0, (sum, s) => sum + at(s, day))];
    final max = math.max<num>(1, totals.fold<num>(0, (m, v) => v > m ? v : m));
    final lines = [for (final s in widget.series) (s, _average(s.values))];
    final top = math.max<double>(1, lines.expand((l) => l.$2).fold<double>(0, (m, v) => v > m ? v : m));

    double xOf(int i) => trend ? (count > 1 ? i * 100 / (count - 1) : 50) : (i + .5) * 100 / math.max(1, count);
    final tickEvery = math.max(1, (count / _maxTicks).ceil());
    final base = [for (var i = 0; i < count; i++) if (i % tickEvery == 0 || i == count - 1) i];
    final ticks = <int>[];
    for (var k = 0; k < base.length; k++) {
      final i = base[k];
      if (i == count - 1 || k == base.length - 1 || count - 1 - i >= tickEvery * .6) ticks.add(i);
    }
    double markerY(int index, int day) {
      if (trend) return 100 - (lines[index].$2[day] / top) * 92;
      final stacked = widget.series.take(index + 1).fold<num>(0, (sum, x) => sum + at(x, day));
      return 100 - (stacked / max) * 100;
    }

    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      int? dayAt(double dx) {
        if (count == 0 || w <= 0) return null;
        final ratio = (dx / w).clamp(0.0, 1.0);
        return trend ? (ratio * (count - 1)).round() : math.min(count - 1, (ratio * count).floor());
      }
      void pick(Offset p) => setState(() => _picked = dayAt(p.dx));
      final picked = _picked != null && _picked! < count ? _picked : null;
      final gap = count > 31 ? 2.0 : 6.0;

      Widget chart;
      if (trend) {
        chart = CustomPaint(size: Size(w, _height), painter: _TrendPainter([for (final l in lines) (l.$1.color, l.$2)], top, count));
      } else {
        chart = Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (var day = 0; day < count; day++) ...[
            if (day > 0) SizedBox(width: gap),
            Expanded(child: AnimatedOpacity(
              opacity: picked != null && picked != day ? .45 : 1, duration: const Duration(milliseconds: 150),
              child: SizedBox(height: _height, child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final s in widget.series.reversed)
                  if (at(s, day) > 0) ...[
                    _Bar(height: math.max(3, at(s, day) / max * _height), color: s.color, delay: math.min(day, 30) * 12),
                    if (s != widget.series.first) const SizedBox(height: 2),
                  ],
                if (totals[day] == 0) Container(height: 3, decoration: BoxDecoration(color: Pa.b100, borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2)))),
              ])),
            )),
          ],
        ]);
      }

      final tipLeft = picked == null ? 0.0 : xOf(picked);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          image: true,
          label: [for (var day = 0; day < count; day++) '${widget.labels[day]}: ${widget.series.map((s) => '${s.label} ${at(s, day)}').join(', ')}'].join('; '),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (e) => pick(e.localPosition),
            onHorizontalDragStart: (e) => pick(e.localPosition),
            onHorizontalDragUpdate: (e) => pick(e.localPosition),
            child: SizedBox(height: _height, child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(child: chart),
              if (picked != null) ...[
                Positioned(left: w * tipLeft / 100 - .75, top: 0, bottom: 0, child: CustomPaint(size: const Size(1.5, _height), painter: _DashedLine())),
                for (var index = 0; index < lines.length; index++)
                  Positioned(
                    left: w * tipLeft / 100 - 5.5, top: _height * markerY(index, picked) / 100 - 5.5,
                    child: Container(width: 11, height: 11, decoration: BoxDecoration(color: lines[index].$1.color, shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2), boxShadow: const [BoxShadow(color: Color(0x59132A63), blurRadius: 6, offset: Offset(0, 2))])),
                  ),
                Positioned(
                  left: w * tipLeft / 100, top: -6,
                  child: FractionalTranslation(
                    translation: Offset(tipLeft > 70 ? -1 : tipLeft < 30 ? 0 : -.5, 0),
                    child: Container(
                      constraints: const BoxConstraints(minWidth: 132),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xFF0F1D40), borderRadius: BorderRadius.circular(12),
                          boxShadow: const [BoxShadow(color: Color(0x990B1630), blurRadius: 28, spreadRadius: -12, offset: Offset(0, 12))]),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(widget.labels[picked], style: PaType.text(12, weight: FontWeight.w700, color: Colors.white, height: 1.3)),
                        for (final (s, points) in lines) ...[
                          const SizedBox(height: 3),
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Container(width: 8, height: 8, decoration: BoxDecoration(color: s.color, shape: BoxShape.circle)),
                            const SizedBox(width: 6),
                            Text.rich(TextSpan(style: PaType.text(12, color: const Color(0xD9FFFFFF), height: 1.3), children: [
                              TextSpan(text: '${s.label}: '),
                              TextSpan(text: '${at(s, picked)}', style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)], color: Colors.white)),
                              if (trend) TextSpan(text: ' · medie ${points[picked].toStringAsFixed(1)}', style: PaType.text(10, color: const Color(0x99FFFFFF))),
                            ])),
                          ]),
                        ],
                      ]),
                    ),
                  ),
                ),
              ],
            ])),
          ),
        ),
        const SizedBox(height: 6),
        ExcludeSemantics(child: SizedBox(height: 16, child: Stack(clipBehavior: Clip.none, children: [
          for (final i in ticks) Positioned(
            left: w * xOf(i) / 100, top: 0,
            child: FractionalTranslation(
              translation: Offset(i == 0 && trend ? 0 : i == count - 1 && trend ? -1 : -.5, 0),
              child: Text(widget.labels[i], maxLines: 1, softWrap: false, style: PaType.text(11, weight: FontWeight.w600, color: Pa.soft, height: 1.3)),
            ),
          ),
        ]))),
      ]);
    });
  }
}

/// `.ak-chart .col i`: a bar that grows up from the bottom (ak-grow .6s), radius 6 6 2 2.
class _Bar extends StatelessWidget {
  const _Bar({required this.height, required this.color, required this.delay});
  final double height;
  final Color color;
  final int delay;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: Duration(milliseconds: 600 + delay),
        curve: Interval(delay / (600 + delay), 1, curve: Pa.ease),
        builder: (_, v, c) => Transform(alignment: Alignment.bottomCenter, transform: Matrix4.diagonal3Values(1, v, 1), child: c),
        child: Container(height: height, decoration: BoxDecoration(color: color, borderRadius: const BorderRadius.vertical(top: Radius.circular(6), bottom: Radius.circular(2)))),
      );
}

class _TrendPainter extends CustomPainter {
  _TrendPainter(this.lines, this.top, this.count);
  final List<(Color, List<double>)> lines;
  final double top;
  final int count;
  @override
  void paint(Canvas canvas, Size size) {
    for (final (color, points) in lines) {
      if (points.isEmpty) continue;
      final path = Path();
      for (var i = 0; i < points.length; i++) {
        final x = (count > 1 ? i / (count - 1) : .5) * size.width;
        final y = (100 - (points[i] / top) * 92) / 100 * size.height;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    }
  }
  @override
  bool shouldRepaint(_TrendPainter old) => old.lines != lines || old.top != top || old.count != count;
}

/// `.ak-cross`: 1.5px dashed b300 line.
class _DashedLine extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = Pa.b300..strokeWidth = 1.5;
    for (var y = 0.0; y < size.height; y += 7) {
      canvas.drawLine(Offset(.75, y), Offset(.75, math.min(size.height, y + 4)), p);
    }
  }
  @override
  bool shouldRepaint(_DashedLine old) => false;
}
