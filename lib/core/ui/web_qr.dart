import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// QRCodeSVG (qrcode.react) as the web draws it: the smallest version that holds the value at error
/// correction L, then the highest level that still fits that version (qrcodegen's boostEcl), and a
/// quiet zone of [margin] modules inside [size].
class WebQr extends StatelessWidget {
  const WebQr({super.key, required this.data, required this.size, this.margin = 1});
  final String data;
  final double size;
  final int margin;

  // Byte-mode capacity per version (1–15) and level, from the QR specification.
  static const _cap = <int, List<int>>{
    QrErrorCorrectLevel.L: [17, 32, 53, 78, 106, 134, 154, 192, 230, 271, 321, 367, 425, 458, 520],
    QrErrorCorrectLevel.M: [14, 26, 42, 62, 84, 106, 122, 152, 180, 213, 251, 287, 331, 362, 412],
    QrErrorCorrectLevel.Q: [11, 20, 32, 46, 60, 74, 86, 108, 130, 151, 177, 203, 241, 258, 292],
    QrErrorCorrectLevel.H: [7, 14, 24, 34, 44, 58, 64, 84, 98, 119, 137, 155, 177, 194, 220],
  };

  static (int, int)? _pick(int bytes) {
    final l = _cap[QrErrorCorrectLevel.L]!;
    final v = l.indexWhere((c) => c >= bytes);
    if (v < 0) return null;
    var level = QrErrorCorrectLevel.L;
    for (final up in [QrErrorCorrectLevel.M, QrErrorCorrectLevel.Q, QrErrorCorrectLevel.H]) {
      if (_cap[up]![v] >= bytes) level = up;
    }
    return (v + 1, level);
  }

  /// The code as qrcode.react builds it: version, error correction level and mask.
  static QrImage image(String data) {
    final pick = _pick(utf8.encode(data).length);
    return _bestMask(QrCode.fromData(data: data, errorCorrectLevel: pick?.$2 ?? QrErrorCorrectLevel.L));
  }

  @override
  Widget build(BuildContext context) {
    final qr = image(data);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return SizedBox(width: size, height: size, child: CustomPaint(painter: _QrPainter(qr, margin, dpr)));
  }
}

/// The mask qrcodegen (what qrcode.react uses) picks: the lowest penalty of the eight, the first one on a tie.
/// The Dart qr package scores the masks differently and often picks another one, which flips a third of the data modules.
QrImage _bestMask(QrCode code) {
  QrImage? best;
  var bestPenalty = 1 << 30;
  for (var mask = 0; mask < 8; mask++) {
    final image = QrImage.withMaskPattern(code, mask);
    final penalty = _penalty(image);
    if (penalty < bestPenalty) { best = image; bestPenalty = penalty; }
  }
  return best!;
}

// qrcodegen's getPenaltyScore: runs of 5+ (3, then 1 each), 2x2 blocks (3), finder-like 1:1:3:1:1 runs (40), dark balance (10 per 5%).
int _penalty(QrImage q) {
  final size = q.moduleCount;
  var result = 0;
  // Rows, then columns: the same scan over a different accessor.
  for (final byRow in [true, false]) {
    for (var a = 0; a < size; a++) {
      var runColor = false, runLength = 0;
      final history = List<int>.filled(7, 0);
      void add(int length) {
        if (history[0] == 0) length += size; // the light border before the first run
        for (var i = 6; i >= 1; i--) { history[i] = history[i - 1]; }
        history[0] = length;
      }
      int patterns() {
        final n = history[1];
        final core = n > 0 && history[2] == n && history[3] == n * 3 && history[4] == n && history[5] == n;
        return (core && history[0] >= n * 4 && history[6] >= n ? 1 : 0) + (core && history[6] >= n * 4 && history[0] >= n ? 1 : 0);
      }
      for (var b = 0; b < size; b++) {
        final dark = byRow ? q.isDark(a, b) : q.isDark(b, a);
        if (dark == runColor) {
          runLength++;
          if (runLength == 5) { result += 3; } else if (runLength > 5) { result++; }
        } else {
          add(runLength);
          if (!runColor) result += patterns() * 40;
          runColor = dark;
          runLength = 1;
        }
      }
      if (runColor) { add(runLength); runLength = 0; }
      runLength += size; // the light border after the last run
      add(runLength);
      result += patterns() * 40;
    }
  }
  var darkCount = 0;
  for (var y = 0; y < size; y++) {
    for (var x = 0; x < size; x++) {
      final c = q.isDark(y, x);
      if (c) darkCount++;
      if (x < size - 1 && y < size - 1 && c == q.isDark(y, x + 1) && c == q.isDark(y + 1, x) && c == q.isDark(y + 1, x + 1)) result += 3;
    }
  }
  final total = size * size;
  result += ((darkCount * 20 - total * 10).abs() + total - 1) ~/ total * 10 - 10;
  return result;
}

/// The modules as the web's SVG draws them (shape-rendering: crispEdges): the code and its quiet zone share
/// [size], so a module is size / (modules + 2 x margin) wide, a fraction of a pixel, and each module edge is
/// snapped to the pixel grid on its own. qr_flutter rounds the module to a whole pixel (7 instead of 7.14),
/// which makes the whole code a few pixels smaller and shifts every module.
class _QrPainter extends CustomPainter {
  _QrPainter(this.qr, this.margin, this.dpr);
  final QrImage qr;
  final int margin;
  final double dpr;

  @override
  void paint(Canvas canvas, Size size) {
    final n = qr.moduleCount;
    final m = size.width / (n + 2 * margin);
    double snap(double v) => (v * dpr).roundToDouble() / dpr;
    final paint = Paint()..color = const Color(0xFF000000)..isAntiAlias = false;
    for (var r = 0; r < n; r++) {
      final top = snap((margin + r) * m), bottom = snap((margin + r + 1) * m);
      var c = 0;
      while (c < n) {
        if (!qr.isDark(r, c)) { c++; continue; }
        final start = c;
        while (c < n && qr.isDark(r, c)) { c++; }
        canvas.drawRect(Rect.fromLTRB(snap((margin + start) * m), top, snap((margin + c) * m), bottom), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.qr != qr || old.margin != margin || old.dpr != dpr;
}
