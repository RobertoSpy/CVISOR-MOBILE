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

class _OaSlice {
  const _OaSlice(this.height, this.color);
  final double height;
  final Color color;
}

/// Daily activity: 60/120fps GPU-painted bar & smoothed Bezier trend chart using a single
/// AnimationController so switching metrics, periods or Bare/Trend morphs smoothly with zero jank.
class OaActivityChart extends StatefulWidget {
  const OaActivityChart({super.key, required this.series, required this.labels, required this.mode, this.smoothing = 3});
  final List<OaSeries> series;
  final List<String> labels;
  final String mode; // 'bar' | 'trend'
  final int smoothing;
  @override
  State<OaActivityChart> createState() => _OaActivityChartState();
}

class _OaActivityChartState extends State<OaActivityChart>
    with SingleTickerProviderStateMixin {
  static const _height = 180.0;
  static const _maxTicks = 6;
  int? _picked;

  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _anim,
    curve: Curves.easeOutCubic,
  );

  List<List<_OaSlice>> _fromBars = const [];
  List<List<_OaSlice>> _toBars = const [];
  List<(Color, List<double>)> _fromLines = const [];
  List<(Color, List<double>)> _toLines = const [];
  double _fromTop = 1, _toTop = 1;
  bool _growFromZero = true;

  num _at(OaSeries s, int day) => day < s.values.length ? s.values[day] : 0;

  List<double> _average(List<num> values) => [
        for (var i = 0; i < values.length; i++)
          () {
            final from = math.max(0, i - widget.smoothing + 1);
            final w = values.sublist(from, i + 1);
            return w.fold<double>(0, (a, b) => a + b) / w.length;
          }(),
      ];

  void _syncGeometry({required bool sameCount}) {
    final count = widget.labels.length;
    final totals = [for (var day = 0; day < count; day++) widget.series.fold<num>(0, (sum, s) => sum + _at(s, day))];
    final max = math.max<num>(1, totals.fold<num>(0, (m, v) => v > m ? v : m));
    final nextLines = [for (final s in widget.series) (s.color, _average(s.values))];
    final nextTop = math.max<double>(1, nextLines.expand((l) => l.$2).fold<double>(0, (m, v) => v > m ? v : m));
    final nextBars = <List<_OaSlice>>[
      for (var day = 0; day < count; day++)
        [
          for (final s in widget.series)
            if (_at(s, day) > 0) _OaSlice(math.max(3, _at(s, day) / max * _height - 2), s.color),
        ],
    ];
    final cur = _anim.isAnimating ? _t.value : 1.0;
    if (sameCount && _toBars.isNotEmpty) {
      _fromBars = _currentBars(cur);
      _fromLines = _currentLines(cur);
      _fromTop = _fromTop + (_toTop - _fromTop) * cur;
      _growFromZero = false;
    } else {
      _fromBars = const [];
      _fromLines = const [];
      _fromTop = nextTop;
      _growFromZero = true;
    }
    _toBars = nextBars;
    _toLines = nextLines;
    _toTop = nextTop;
    _anim.forward(from: 0);
  }

  List<List<_OaSlice>> _currentBars(double p) {
    if (_growFromZero || _fromBars.length != _toBars.length) {
      return [for (final d in _toBars) [for (final s in d) _OaSlice(s.height * p, s.color)]];
    }
    return [
      for (var d = 0; d < _toBars.length; d++)
        () {
          final a = _fromBars[d], b = _toBars[d];
          final len = math.max(a.length, b.length);
          return <_OaSlice>[
            for (var i = 0; i < len; i++)
              () {
                final sa = i < a.length ? a[i] : _OaSlice(0, b[i].color);
                final sb = i < b.length ? b[i] : _OaSlice(0, a[i].color);
                return _OaSlice(sa.height + (sb.height - sa.height) * p, Color.lerp(sa.color, sb.color, p) ?? sb.color);
              }(),
          ];
        }(),
    ];
  }

  List<(Color, List<double>)> _currentLines(double p) {
    if (_growFromZero || _fromLines.length != _toLines.length ||
        (_toLines.isNotEmpty && _fromLines.isNotEmpty && _fromLines[0].$2.length != _toLines[0].$2.length)) {
      return [for (final l in _toLines) (l.$1, [for (final v in l.$2) v * p])];
    }
    return [
      for (var s = 0; s < _toLines.length; s++)
        (
          Color.lerp(_fromLines[s].$1, _toLines[s].$1, p) ?? _toLines[s].$1,
          [for (var i = 0; i < _toLines[s].$2.length; i++) _fromLines[s].$2[i] + (_toLines[s].$2[i] - _fromLines[s].$2[i]) * p],
        ),
    ];
  }

  bool _seriesChanged(OaActivityChart old) {
    if (old.labels.length != widget.labels.length || old.series.length != widget.series.length || old.smoothing != widget.smoothing) return true;
    for (var i = 0; i < widget.series.length; i++) {
      final a = old.series[i], b = widget.series[i];
      if (a.label != b.label || a.tone != b.tone || a.values.length != b.values.length) return true;
      for (var j = 0; j < a.values.length; j++) {
        if (a.values[j] != b.values[j]) return true;
      }
    }
    return false;
  }

  @override
  void initState() {
    super.initState();
    _syncGeometry(sameCount: false);
  }

  @override
  void didUpdateWidget(OaActivityChart old) {
    super.didUpdateWidget(old);
    if (old.mode != widget.mode || old.labels.length != widget.labels.length) _picked = null;
    if (_seriesChanged(old)) {
      _syncGeometry(sameCount: old.labels.length == widget.labels.length);
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.labels.length;
    final trend = widget.mode == 'trend';
    final reduced = MediaQuery.disableAnimationsOf(context);
    final totals = [for (var day = 0; day < count; day++) widget.series.fold<num>(0, (sum, s) => sum + _at(s, day))];
    final max = math.max<num>(1, totals.fold<num>(0, (m, v) => v > m ? v : m));
    final lines = [for (var i = 0; i < widget.series.length; i++) (widget.series[i], _toLines[i].$2)];
    final top = _toTop;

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
      final stacked = widget.series.take(index + 1).fold<num>(0, (sum, x) => sum + _at(x, day));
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
      final gap = count > 31 ? 2.0 : count > 14 ? 4.0 : 6.0;
      final tipLeft = picked == null ? 0.0 : xOf(picked);

      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Semantics(
          image: true,
          label: [for (var day = 0; day < count; day++) '${widget.labels[day]}: ${widget.series.map((s) => '${s.label} ${_at(s, day)}').join(', ')}'].join('; '),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (e) => pick(e.localPosition),
            onHorizontalDragStart: (e) => pick(e.localPosition),
            onHorizontalDragUpdate: (e) => pick(e.localPosition),
            child: SizedBox(height: _height, child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: reduced ? 0 : 220),
                  child: AnimatedBuilder(
                    key: ValueKey(trend),
                    animation: _t,
                    builder: (_, _) {
                      final p = reduced ? 1.0 : _t.value;
                      if (trend) {
                        final curTop = _growFromZero ? _toTop : (_fromTop + (_toTop - _fromTop) * p);
                        return CustomPaint(size: Size(w, _height), painter: _TrendPainter(_currentLines(p), math.max(1.0, curTop), count));
                      }
                      return CustomPaint(size: Size(w, _height), painter: _OaBarsPainter(_currentBars(p), gap, picked));
                    },
                  ),
                ),
              ),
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
                              TextSpan(text: '${_at(s, picked)}', style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)], color: Colors.white)),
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

class _OaBarsPainter extends CustomPainter {
  const _OaBarsPainter(this.bars, this.gap, this.picked);
  final List<List<_OaSlice>> bars;
  final double gap;
  final int? picked;
  @override
  void paint(Canvas canvas, Size size) {
    final count = bars.length;
    if (count == 0) return;
    final barW = math.max(1.5, (size.width - gap * (count - 1)) / count);
    final rTop = Radius.circular(math.min(6.0, barW * .45));
    final rBot = Radius.circular(math.min(2.0, barW * .25));
    for (var day = 0; day < count; day++) {
      final x = day * (barW + gap);
      final dim = picked != null && picked != day ? .45 : 1.0;
      final slices = bars[day];
      if (slices.isEmpty) {
        canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x, size.height - 3, barW, 3), topLeft: rTop, topRight: rTop, bottomLeft: rBot, bottomRight: rBot),
          Paint()..color = Pa.b100.withValues(alpha: dim),
        );
        continue;
      }
      var yBottom = size.height;
      for (final s in slices) {
        final h = s.height.clamp(0.0, yBottom);
        if (h <= 0.5) continue;
        canvas.drawRRect(
          RRect.fromRectAndCorners(Rect.fromLTWH(x, yBottom - h, barW, h), topLeft: rTop, topRight: rTop, bottomLeft: rBot, bottomRight: rBot),
          Paint()..color = s.color.withValues(alpha: dim),
        );
        yBottom -= h + 2;
        if (yBottom <= 0) break;
      }
    }
  }
  @override
  bool shouldRepaint(_OaBarsPainter old) => old.bars != bars || old.gap != gap || old.picked != picked;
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
      final offsets = <Offset>[
        for (var i = 0; i < points.length; i++)
          Offset((count > 1 ? i / (count - 1) : .5) * size.width, (100 - (points[i] / top) * 92) / 100 * size.height),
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
      final fill = Path.from(path)..lineTo(offsets.last.dx, size.height)..lineTo(offsets.first.dx, size.height)..close();
      canvas.drawPath(
        fill,
        Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [color.withValues(alpha: .16), color.withValues(alpha: 0)]).createShader(Offset.zero & size),
      );
      canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round);
    }
  }
  @override
  bool shouldRepaint(_TrendPainter old) => true;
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
