import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:cvisor/core/files.dart';
import 'package:cvisor/features/common/image_crop.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('crop covers the viewport and clamps an extreme pan to the image bounds', () {
    const image = ui.Size(800, 400), viewport = ui.Size(300, 300);
    expect(cropSourceRect(image, viewport, 1, ui.Offset.zero), const ui.Rect.fromLTWH(200, 0, 400, 400));
    expect(cropSourceRect(image, viewport, 2, ui.Offset.zero), const ui.Rect.fromLTWH(300, 100, 200, 200));
    expect(cropSourceRect(image, viewport, 2, const ui.Offset(100000, 100000)), const ui.Rect.fromLTWH(0, 0, 200, 200));
    final banner = cropSourceRect(const ui.Size(400, 800), const ui.Size(300, 100), 1, ui.Offset.zero);
    expect(banner.width / banner.height, closeTo(3, .0001));
    expect(banner.left, 0);
    expect(banner.top, greaterThan(0));
  });

  test('multipart images and CVs have the MIME types required by backend Multer', () {
    for (final (name, type) in [('photo.JPG', 'image/jpeg'), ('crop.png', 'image/png'), ('cover.webp', 'image/webp'), ('resume.pdf', 'application/pdf')]) {
      final part = multipartFile(PickedFile(name, Uint8List.fromList([1, 2, 3])));
      expect(part.contentType.toString(), type);
      expect(part.filename, name);
      expect(part.length, 3);
    }
  });

  testWidgets('export encodes only the selected pixels into the requested PNG dimensions', (tester) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(const ui.Rect.fromLTWH(0, 0, 32, 32), ui.Paint()..color = const ui.Color(0xFFFF0000));
      canvas.drawRect(const ui.Rect.fromLTWH(32, 0, 32, 32), ui.Paint()..color = const ui.Color(0xFF0000FF));
      final picture = recorder.endRecording();
      final image = await picture.toImage(64, 32);
      try {
        final bytes = await cropRasterImage(image, const ui.Rect.fromLTWH(32, 0, 32, 32), width: 16, height: 16);
        expect(bytes.take(8).toList(), [137, 80, 78, 71, 13, 10, 26, 10]);
        final codec = await ui.instantiateImageCodec(bytes);
        final result = (await codec.getNextFrame()).image;
        try {
          expect([result.width, result.height], [16, 16]);
          final rgba = await result.toByteData(format: ui.ImageByteFormat.rawRgba);
          final center = (8 * 16 + 8) * 4;
          expect(rgba!.buffer.asUint8List().sublist(center, center + 4), [0, 0, 255, 255]);
        } finally { result.dispose(); codec.dispose(); }
      } finally { image.dispose(); picture.dispose(); }
    });
  });
}
