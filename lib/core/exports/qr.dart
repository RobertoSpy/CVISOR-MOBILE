import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/painting.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Opaque white background and the required four-module quiet zone on every side.
Future<Uint8List> qrPng(String value, {int size = 800}) async {
  final qr = QrCode.fromData(data: value, errorCorrectLevel: QrErrorCorrectLevel.M);
  final modules = QrImage(qr).moduleCount;
  final module = (size / (modules + 8)).floor().clamp(1, 100);
  final side = module * (modules + 8);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawColor(const Color(0xFFFFFFFF), BlendMode.src);
  canvas.translate(module * 4.0, module * 4.0);
  QrPainter.withQr(qr: qr, gapless: true,
    eyeStyle: const QrEyeStyle(color: Color(0xFF000000), eyeShape: QrEyeShape.square),
    dataModuleStyle: const QrDataModuleStyle(color: Color(0xFF000000), dataModuleShape: QrDataModuleShape.square),
  ).paint(canvas, Size(module * modules.toDouble(), module * modules.toDouble()));
  final picture = recorder.endRecording();
  final image = await picture.toImage(side, side);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('PNG indisponibil');
    return data.buffer.asUint8List();
  } finally { image.dispose(); picture.dispose(); }
}
