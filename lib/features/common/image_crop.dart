import '../../core/ui/motion.dart';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';

/// One image picker/cropper for every role. Selection is only uploaded after explicit confirmation.
Future<PickedFile?> pickProfileImage(BuildContext context, {bool banner = false}) async {
  final selected = await pickFile(images: true);
  if (selected == null || !context.mounted) return null;
  final buffer = await ui.ImmutableBuffer.fromUint8List(selected.bytes);
  final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
    final factor = math.min(1.0, 2048 / math.max(w, h));
    return ui.TargetImageSize(width: math.max(1, (w * factor).round()), height: math.max(1, (h * factor).round()));
  });
  late ui.Image image;
  try { image = (await codec.getNextFrame()).image; } finally { codec.dispose(); }
  try {
    if (!context.mounted) return null;
    final bytes = await showPaSheet<Uint8List>(context,
      title: ProviderScope.containerOf(context).read(dictProvider).isEn ? 'Crop image' : 'Decupează imaginea',
      builder: (_) => _ImageCrop(image: image, aspect: banner ? 3 : 1),
    );
    if (bytes == null) return null;
    return PickedFile('${selected.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.png', bytes);
  } finally { image.dispose(); }
}

/// Cover geometry shared by the preview and export; even an extreme pan stays inside the source.
Rect cropSourceRect(Size image, Size viewport, double zoom, Offset pan) {
  final scale = math.max(viewport.width / image.width, viewport.height / image.height) * zoom.clamp(1.0, 4.0);
  final width = math.min(image.width, viewport.width / scale);
  final height = math.min(image.height, viewport.height / scale);
  return Rect.fromLTWH(
    ((image.width - width) / 2 - pan.dx / scale).clamp(0.0, image.width - width),
    ((image.height - height) / 2 - pan.dy / scale).clamp(0.0, image.height - height), width, height,
  );
}

Future<Uint8List> cropRasterImage(ui.Image image, Rect source, {int width = 1024, int height = 1024}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawColor(Colors.white, BlendMode.src);
  canvas.drawImageRect(image, source, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..filterQuality = FilterQuality.high);
  final picture = recorder.endRecording();
  final output = await picture.toImage(width, height);
  try {
    final bytes = await output.toByteData(format: ui.ImageByteFormat.png);
    if (bytes == null) throw StateError('Image encoding failed');
    return bytes.buffer.asUint8List();
  } finally { output.dispose(); picture.dispose(); }
}

class _ImageCrop extends ConsumerStatefulWidget {
  const _ImageCrop({required this.image, required this.aspect});
  final ui.Image image;
  final double aspect;
  @override
  ConsumerState<_ImageCrop> createState() => _ImageCropState();
}
class _ImageCropState extends ConsumerState<_ImageCrop> {
  // Keep the frame alive through the sheet's closing animation after the caller resumes.
  late final ui.Image _image = widget.image.clone();
  double _zoom = 1, _startZoom = 1;
  Offset _pan = Offset.zero;
  Size _viewport = const Size(300, 300);
  bool _saving = false;
  String? _error;
  Rect get _source => cropSourceRect(Size(_image.width.toDouble(), _image.height.toDouble()), _viewport, _zoom, _pan);
  @override
  void dispose() { _image.dispose(); super.dispose(); }
  void _normalizePan() {
    final source = _source;
    final scale = _viewport.width / source.width;
    _pan = Offset(((_image.width - source.width) / 2 - source.left) * scale,
      ((_image.height - source.height) / 2 - source.top) * scale);
  }
  Future<void> _save() async {
    setState(() { _saving = true; _error = null; });
    try {
      final bytes = await cropRasterImage(_image, _source, height: (1024 / widget.aspect).round());
      if (mounted) Navigator.pop(context, bytes);
    } catch (e) { if (mounted) setState(() { _saving = false; _error = ref.read(dictProvider).isEn ? 'Could not prepare the image. Try again.' : 'Imaginea nu a putut fi pregătită. Încearcă din nou.'; }); }
  }
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(d.isEn ? 'Drag to position. Pinch or use the slider to zoom.' : 'Trage imaginea pentru poziționare. Mărește cu două degete sau cu glisorul.'),
      const SizedBox(height: 16),
      LayoutBuilder(builder: (context, box) {
        final width = math.min(box.maxWidth, 360.0);
        _viewport = Size(width, width / widget.aspect);
        return Center(child: ClipRRect(borderRadius: BorderRadius.circular(widget.aspect == 1 ? 24 : 16), child: GestureDetector(
          onScaleStart: _saving ? null : (_) => _startZoom = _zoom,
          onScaleUpdate: _saving ? null : (details) => setState(() { _zoom = (_startZoom * details.scale).clamp(1.0, 4.0); _pan += details.focalPointDelta; _normalizePan(); }),
          child: SizedBox(width: _viewport.width, height: _viewport.height, child: CustomPaint(painter: _CropPainter(_image, _source))),
        )));
      }),
      Slider(value: _zoom, min: 1, max: 4, semanticFormatterCallback: (v) => '${v.toStringAsFixed(1)}×',
        onChanged: _saving ? null : (value) => setState(() { _zoom = value; _normalizePan(); })),
      PressScale(enabled: !_saving, child: TextButton(onPressed: _saving ? null : () => setState(() { _zoom = 1; _pan = Offset.zero; }), child: Text(d.t('common.reset')))),
      ExpandableSection(open: _error != null, alignment: Alignment.topLeft, child: _error == null ? const SizedBox.shrink() : Text(_error!, style: const TextStyle(color: Colors.red))),
      const SizedBox(height: 12),
      PaButton(d.isEn ? 'Use image' : 'Folosește imaginea', block: true, busy: _saving, onTap: _saving ? null : _save),
    ]);
  }
}
class _CropPainter extends CustomPainter {
  _CropPainter(this.image, this.source);
  final ui.Image image;
  final Rect source;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(Colors.white, BlendMode.src);
    canvas.drawImageRect(image, source, Offset.zero & size, Paint()..filterQuality = FilterQuality.medium);
  }
  @override
  bool shouldRepaint(_CropPainter old) => old.image != image || old.source != source;
}
