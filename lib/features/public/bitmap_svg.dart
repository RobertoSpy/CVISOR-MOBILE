import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The site's TunnelCanvas: the art is drawn once into a bitmap the size of its box in whole pixels (times the device
/// ratio, at most 2), fitted like `preserveAspectRatio="xMidYMid slice"`, and the box then sits on whole pixels, so the
/// bitmap reaches the screen 1:1 without being resampled. Drawing the vector straight into a fractional box instead
/// spreads every thin contour over two pixels where the site's bitmap puts it on one.
/// Give it a box of whole logical pixels, placed on whole pixels.
class BitmapSvg extends StatefulWidget {
  const BitmapSvg({super.key, required this.asset});
  final String asset;
  @override
  State<BitmapSvg> createState() => _BitmapSvgState();
}

class _BitmapSvgState extends State<BitmapSvg> {
  ui.Image? _image;
  String? _key;

  Future<void> _render(Size size, double dpr) async {
    final ratio = math.min(dpr, 2.0);
    final w = (size.width * ratio).round(), h = (size.height * ratio).round();
    final key = '${widget.asset}|$w|$h';
    if (key == _key || w <= 0 || h <= 0) return;
    _key = key;
    try {
      final info = await vg.loadPicture(SvgAssetLoader(widget.asset), null);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final fit = math.max(w / info.size.width, h / info.size.height);
      canvas.translate((w - info.size.width * fit) / 2, (h - info.size.height * fit) / 2);
      canvas.scale(fit);
      canvas.drawPicture(info.picture);
      final picture = recorder.endRecording();
      final image = await picture.toImage(w, h);
      picture.dispose();
      info.picture.dispose();
      if (!mounted || _key != key) {
        image.dispose();
        return;
      }
      setState(() {
        _image?.dispose();
        _image = image;
      });
    } catch (_) {
      // The plain vector below stays: this step only refines how its edges land on the pixels.
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final size = box.biggest;
        if (size.isFinite) _render(size, dpr);
        final image = _image;
        if (image == null) return SvgPicture.asset(widget.asset, fit: BoxFit.cover);
        return CustomPaint(painter: _BitmapPainter(image, math.min(dpr, 2.0) == dpr), size: size);
      });
}

class _BitmapPainter extends CustomPainter {
  _BitmapPainter(this.image, this.oneToOne);
  final ui.Image image;
  /// The bitmap's pixels are device pixels: no filtering at all, as the browser shows the canvas.
  final bool oneToOne;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        Paint()..filterQuality = oneToOne ? FilterQuality.none : FilterQuality.low,
      );
  @override
  bool shouldRepaint(_BitmapPainter old) => old.image != image;
}
