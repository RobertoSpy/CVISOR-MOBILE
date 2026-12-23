import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/media_upload.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'image_crop.dart' show cropSourceRect;

// shared/lib/media/bannerUpload.ts + shared/components/media/BannerCropDialog.tsx.

const _aspect = 16 / 9;
// The cards are wider than the banner: they show about this shape, cut from its middle.
const _cardAspect = 2.6;
const _maxWidth = 1280;

/// FramedBanner: what uploadBanner / reframeBanner hand back.
class FramedBanner {
  const FramedBanner({required this.bannerImage, required this.bannerOriginal, required this.bytes});
  /// What the cards and the top of the event page show.
  final String bannerImage;
  /// The whole picture, opened by tapping the banner; empty when it is the banner itself.
  final String bannerOriginal;
  /// The framed cut, for a preview before the page is saved.
  final Uint8List bytes;
}

Dict _dict() {
  final context = rootNavigatorKey.currentContext;
  return context == null ? DictNotifier.initial : ProviderScope.containerOf(context, listen: false).read(dictProvider);
}

bool _isGif(String name) => name.toLowerCase().endsWith('.gif');

/// frame(): the framing dialog; the same file back for a GIF (a cut would keep only its first frame), null when given up.
Future<PickedFile?> _frame(PickedFile file, {bool offer = false}) async {
  final context = rootNavigatorKey.currentContext;
  if (context == null || _isGif(file.name)) return file;
  ui.Image? image;
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(file.bytes);
    final codec = await ui.instantiateImageCodecWithSize(buffer, getTargetSize: (w, h) {
      final factor = math.min(1.0, 4096 / math.max(w, h));
      return ui.TargetImageSize(width: math.max(1, (w * factor).round()), height: math.max(1, (h * factor).round()));
    });
    try { image = (await codec.getNextFrame()).image; } finally { codec.dispose(); }
  } catch (_) {
    toast(_dict().t('bannerCrop.failed'), error: true);
    return null;
  }
  try {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    return await showDialog<PickedFile>(
      context: ctx,
      barrierDismissible: false,
      builder: (_) => BannerCropDialog(image: image!, name: file.name, offer: offer),
    );
  } finally {
    image.dispose();
  }
}

/// uploadBanner: asks how the banner should be framed, then uploads the cut and the whole picture
/// (POST /api/upload, category banner, in parallel). Null when the person closes the framing dialog.
/// [offer]: the dialog speaks of a reward's picture, not of an event's banner.
Future<FramedBanner?> uploadBanner(PickedFile file, void Function(int percent) onProgress, {bool offer = false}) async {
  final cut = await _frame(file, offer: offer);
  if (cut == null) return null;
  onProgress(0);
  if (identical(cut, file)) {
    return FramedBanner(bannerImage: await uploadImage(file, 'banner', onProgress: onProgress), bannerOriginal: '', bytes: file.bytes);
  }
  final sent = [0, 0];
  void Function(int) track(int index) => (percent) {
        sent[index] = percent;
        onProgress(((sent[0] + sent[1]) / 2).round());
      };
  final urls = await Future.wait([
    uploadImage(cut, 'banner', onProgress: track(0)),
    uploadImage(file, 'banner', onProgress: track(1)),
  ]);
  return FramedBanner(bannerImage: urls[0], bannerOriginal: urls[1], bytes: cut.bytes);
}

/// reframeBanner: frames again a banner already uploaded, from its whole picture, without picking the file once more.
/// Throws when the picture cannot be read; null when given up (or a GIF).
Future<FramedBanner?> reframeBanner({required String bannerImage, String bannerOriginal = '', required void Function(int percent) onProgress, bool offer = false}) async {
  final whole = bannerOriginal.isNotEmpty ? bannerOriginal : bannerImage;
  // Through the API's own origin: the CDN may not allow the bytes to be read.
  final local = RegExp(r'^https?://[^/]+(/uploads/.*)$', caseSensitive: false).firstMatch(whole);
  final path = local != null ? local[1]! : whole.startsWith('/uploads/') ? whole : mediaUrl(whole);
  final bytes = await api.publicBytes(path);
  final name = whole.split('/').last.split('?').first;
  final file = PickedFile(name.isNotEmpty ? name : 'banner.jpg', bytes);
  final cut = await _frame(file, offer: offer);
  if (cut == null || identical(cut, file)) return null;
  onProgress(0);
  return FramedBanner(bannerImage: await uploadImage(cut, 'banner', onProgress: onProgress), bannerOriginal: whole, bytes: cut.bytes);
}

/// The framed cut: at most 1280 wide, 16:9. PNG (keeps transparency); the app has no JPEG/WebP encoder.
Future<PickedFile> _cut(ui.Image image, Rect source, String name) async {
  final width = math.max(1, math.min(_maxWidth, source.width).round());
  final height = math.max(1, (width / _aspect).round());
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawImageRect(image, source, Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), Paint()..filterQuality = FilterQuality.high);
  final picture = recorder.endRecording();
  final output = await picture.toImage(width, height);
  try {
    final data = await output.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('Cropping failed');
    final base = name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return PickedFile('${base.isNotEmpty ? base : 'banner'}-banner.png', data.buffer.asUint8List());
  } finally {
    output.dispose();
    picture.dispose();
  }
}

/// BannerCropDialog: the organizer moves and zooms the picture inside the banner's shape. The whole picture is kept separately.
class BannerCropDialog extends ConsumerStatefulWidget {
  const BannerCropDialog({super.key, required this.image, required this.name, this.offer = false});
  final bool offer;
  final ui.Image image;
  final String name;
  @override
  ConsumerState<BannerCropDialog> createState() => _BannerCropDialogState();
}

class _BannerCropDialogState extends ConsumerState<BannerCropDialog> {
  // Kept alive through the dialog's closing animation after the caller disposes its copy.
  late final ui.Image _image = widget.image.clone();
  double _zoom = 1, _startZoom = 1;
  Offset _pan = Offset.zero;
  Size _frame = const Size(320, 180);
  bool _busy = false;

  Size get _imageSize => Size(_image.width.toDouble(), _image.height.toDouble());
  Rect get _source => cropSourceRect(_imageSize, _frame, _zoom, _pan);

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  /// Keeps the picture covering the frame: the pan is read back from the clamped source rect.
  void _normalize() {
    final source = _source;
    final scale = _frame.width / source.width;
    _pan = Offset(((_image.width - source.width) / 2 - source.left) * scale, ((_image.height - source.height) / 2 - source.top) * scale);
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final cut = await _cut(_image, _source, widget.name);
      if (mounted) Navigator.of(context).pop(cut);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
      toast(ref.read(dictProvider).t('bannerCrop.failed'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String c(String k) => d.t('bannerCrop.$k');
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.all(16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 672),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(c(widget.offer ? 'offerTitle' : 'title'), style: PaType.text(18, weight: FontWeight.w700, color: const Color(0xFF111827))),
            const SizedBox(height: 4),
            Text(c(widget.offer ? 'offerDescription' : 'description'), style: PaType.text(14, color: const Color(0xFF4B5563))),
            const SizedBox(height: 16),
            LayoutBuilder(builder: (context, box) {
              final width = box.maxWidth;
              // The stage is 4:3 on a phone (16:10 wider up); the frame takes its whole width.
              final stage = Size(width, width / (width >= 640 ? 1.6 : 4 / 3));
              _frame = Size(width, width / _aspect);
              return ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: GestureDetector(
                  onScaleStart: _busy ? null : (_) => _startZoom = _zoom,
                  onScaleUpdate: _busy ? null : (details) => setState(() {
                    _zoom = (_startZoom * details.scale).clamp(1.0, 4.0);
                    _pan += details.focalPointDelta;
                    _normalize();
                  }),
                  child: SizedBox.fromSize(size: stage, child: CustomPaint(painter: _StagePainter(_image, _source, _frame))),
                ),
              );
            }),
            const SizedBox(height: 8),
            Text(c('cardHint'), style: PaType.text(12, color: const Color(0xFF64748B))),
            const SizedBox(height: 12),
            Row(children: [
              Text(c('zoom'), style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF334155))),
              Expanded(child: Slider(
                value: _zoom, min: 1, max: 4, divisions: 60,
                semanticFormatterCallback: (v) => '${v.toStringAsFixed(2)}×',
                onChanged: _busy ? null : (v) => setState(() { _zoom = v; _normalize(); }),
              )),
              PaButton(c('reset'), kind: PaBtnKind.secondary, size: PaBtnSize.sm, onTap: _busy ? null : () => setState(() { _zoom = 1; _pan = Offset.zero; })),
            ]),
            const SizedBox(height: 16),
            Wrap(alignment: WrapAlignment.end, spacing: 12, runSpacing: 8, children: [
              PaButton(c('cancel'), kind: PaBtnKind.secondary, onTap: _busy ? null : () => Navigator.of(context).pop()),
              PaButton(c('save'), busy: _busy, onTap: _busy ? null : _save),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// The whole picture on a dark stage, dimmed outside the 16:9 frame, with the card's cut as dashed lines.
class _StagePainter extends CustomPainter {
  _StagePainter(this.image, this.source, this.frame);
  final ui.Image image;
  final Rect source;
  final Size frame;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF0F172A));
    final f = Rect.fromCenter(center: size.center(Offset.zero), width: frame.width, height: frame.height);
    final scale = frame.width / source.width;
    // The whole image, placed so that `source` lands exactly on the frame.
    final whole = Rect.fromLTWH(f.left - source.left * scale, f.top - source.top * scale, image.width * scale, image.height * scale);
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), whole, Paint()..filterQuality = FilterQuality.medium);
    // Outside the frame: dimmed, as react-easy-crop shades it.
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(f);
    canvas.drawPath(shade, Paint()..color = const Color(0x80000000));
    canvas.drawRect(f.deflate(.5), Paint()
      ..style = PaintingStyle.stroke
      ..color = const Color(0x80FFFFFF));
    // The card's shape (2.6:1) from the middle of the frame: a dashed line above and below.
    final cardH = frame.width / _cardAspect;
    final dash = Paint()
      ..color = const Color(0xCCFFFFFF)
      ..strokeWidth = 1;
    for (final y in [f.center.dy - cardH / 2, f.center.dy + cardH / 2]) {
      for (var x = f.left; x < f.right; x += 6) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 3, f.right), y), dash);
      }
    }
  }

  @override
  bool shouldRepaint(_StagePainter old) => old.image != image || old.source != source || old.frame != frame;
}

