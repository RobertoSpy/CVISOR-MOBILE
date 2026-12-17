import '../../core/ui/motion.dart';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';

/// Why a drawing is not accepted as a signature (the site's `SignaturePad`).
enum SignatureProblem { empty, tooSmall, tooSimple }

const signatureMessages = <SignatureProblem, String>{
  SignatureProblem.empty: 'Desenează-ți semnătura în câmp.',
  SignatureProblem.tooSmall: 'Semnătura e prea mică. Semnează pe tot câmpul, ca pe hârtie.',
  SignatureProblem.tooSimple: 'Asta nu pare o semnătură (o linie sau un punct). Semnează ca pe hârtie.',
};

/// The result of checking the pad: the PNG (a data URL, as the API takes it), or what is wrong.
class SignatureCheck {
  const SignatureCheck.ok(this.png) : problem = null;
  const SignatureCheck.wrong(this.problem) : png = null;
  final String? png;
  final SignatureProblem? problem;
  bool get ok => png != null;
}

/// Lets the signing form check and read the pad.
class SignaturePadController {
  _SignaturePadState? _state;
  /// Checks the drawing, shows on the pad what is wrong, and gives the PNG when it is a signature.
  Future<SignatureCheck> validate() async => _state?._validate() ?? const SignatureCheck.wrong(SignatureProblem.empty);
  void clear() => _state?._clear();
}

// A signature, not a dot or a dash: the same thresholds as the site.
const _height = 180.0;
const _minInk = 120.0;
const _minWidth = 60.0;
const _minHeight = 18.0;
const _minTurns = 2;
const _inkColor = Color(0xFF0B1F4D);
const _lineWidth = 2.2;

/// A field to draw a handwritten signature with a finger or a stylus. It checks the drawing itself
/// and says on the field what is missing; the picture has a transparent background, like ink.
class SignaturePad extends StatefulWidget {
  const SignaturePad({super.key, required this.controller, required this.label, this.hint, this.onChanged});
  final SignaturePadController controller;
  final String label;
  final String? hint;
  final ValueChanged<bool>? onChanged;
  @override
  State<SignaturePad> createState() => _SignaturePadState();
}

class _SignaturePadState extends State<SignaturePad> {
  final _strokes = <List<Offset>>[];
  double _ink = 0;
  int _turns = 0;
  double? _heading;
  Rect? _bounds;
  SignatureProblem? _problem;
  double _width = 0;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void dispose() {
    if (widget.controller._state == this) widget.controller._state = null;
    super.dispose();
  }

  bool get _drawn => _strokes.isNotEmpty;

  void _grow(Offset p) => _bounds = _bounds == null ? Rect.fromLTWH(p.dx, p.dy, 0, 0) : _bounds!.expandToInclude(Rect.fromLTWH(p.dx, p.dy, 0, 0));

  void _start(Offset p) {
    final first = !_drawn;
    setState(() {
      _strokes.add([p]);
      _heading = null;
      _grow(p);
      _problem = null;
    });
    if (first) widget.onChanged?.call(true);
  }

  void _move(Offset p) {
    if (_strokes.isEmpty) return;
    final last = _strokes.last.last;
    final d = p - last;
    if (d.distance < 1) return;
    // A turn: the line changes direction by more than about 45°.
    final angle = math.atan2(d.dy, d.dx);
    if (_heading != null) {
      final delta = math.atan2(math.sin(angle - _heading!), math.cos(angle - _heading!)).abs();
      if (delta > math.pi / 4) _turns++;
    }
    setState(() {
      _heading = angle;
      _ink += d.distance;
      _grow(p);
      _strokes.last.add(p);
    });
  }

  void _clear() {
    setState(() {
      _strokes.clear();
      _ink = 0;
      _turns = 0;
      _heading = null;
      _bounds = null;
      _problem = null;
    });
    widget.onChanged?.call(false);
  }

  Future<SignatureCheck> _validate() async {
    final b = _bounds;
    SignatureProblem? found;
    if (b == null || _ink < 1) {
      found = SignatureProblem.empty;
    } else if (_ink < _minInk || b.width < _minWidth) {
      found = SignatureProblem.tooSmall;
    } else if (b.height < _minHeight || _turns < _minTurns) {
      // Flat or without turns: a line, not a signature.
      found = SignatureProblem.tooSimple;
    }
    if (mounted) setState(() => _problem = found);
    if (found != null) return SignatureCheck.wrong(found);
    return SignatureCheck.ok(await _png());
  }

  /// The drawing at twice the shown size, transparent, as a PNG data URL.
  Future<String> _png() async {
    const scale = 2.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    _paintStrokes(canvas, _strokes);
    final image = await recorder.endRecording().toImage((_width * scale).round(), (_height * scale).round());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return 'data:image/png;base64,${base64Encode(bytes!.buffer.asUint8List())}';
  }

  @override
  Widget build(BuildContext context) {
    final invalid = _problem != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.label, style: PaType.text(14, weight: FontWeight.w600)),
      const SizedBox(height: 6),
      LayoutBuilder(builder: (context, box) {
        _width = box.maxWidth;
        return Semantics(
          label: widget.label,
          image: true,
          // Every touch draws from the first point (as the site's pointer events), and claims the gesture at
          // once so drawing never scrolls the sheet.
          child: RawGestureDetector(
            gestures: {EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(EagerGestureRecognizer.new, (_) {})},
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _start(e.localPosition),
              onPointerMove: (e) => _move(e.localPosition),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: CustomPaint(
                  key: const ValueKey('signature-pad-canvas'),
                  size: Size(box.maxWidth, _height),
                  painter: _PadPainter(_strokes, invalid: invalid, version: _ink),
                ),
              ),
            ),
          ),
        );
      }),
      if (invalid) ...[
        const SizedBox(height: 4),
        Semantics(liveRegion: true, child: Text(signatureMessages[_problem]!, style: PaType.text(12, color: Pa.danger, height: 1.4))),
      ],
      const SizedBox(height: 4),
      Row(children: [
        Expanded(child: Text(widget.hint ?? '', style: PaType.hint)),
        PressScale(child: TextButton(onPressed: _drawn ? widget.controller.clear : null, child: const Text('Șterge'))),
      ]),
    ]);
  }
}

void _paintStrokes(Canvas canvas, List<List<Offset>> strokes) {
  final pen = Paint()
    ..color = _inkColor
    ..strokeWidth = _lineWidth
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke;
  for (final stroke in strokes) {
    if (stroke.length == 1) {
      canvas.drawCircle(stroke.first, _lineWidth / 2, pen..style = PaintingStyle.fill);
      pen.style = PaintingStyle.stroke;
      continue;
    }
    final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
    for (final p in stroke.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(path, pen);
  }
}

/// White field with the site's border: dashed `--b300`, or solid danger when the drawing was refused.
class _PadPainter extends CustomPainter {
  _PadPainter(this.strokes, {required this.invalid, required this.version});
  final List<List<Offset>> strokes;
  final bool invalid;
  final double version;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(14));
    canvas.drawRRect(rrect, Paint()..color = Colors.white);
    _paintStrokes(canvas, strokes);
    final border = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = invalid ? 2 : 1
      ..color = invalid ? Pa.danger : Pa.b300;
    final outline = Path()..addRRect(rrect.deflate(border.strokeWidth / 2));
    if (invalid) {
      canvas.drawPath(outline, border);
      return;
    }
    for (final metric in outline.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 6) {
        canvas.drawPath(metric.extractPath(d, math.min(d + 3, metric.length)), border);
      }
    }
  }

  @override
  bool shouldRepaint(_PadPainter old) => old.version != version || old.invalid != invalid || old.strokes.length != strokes.length;
}
