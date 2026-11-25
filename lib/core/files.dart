import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:dio/dio.dart';

/// A file the person picked: its name and bytes.
class PickedFile {
  const PickedFile(this.name, this.bytes);
  final String name;
  final Uint8List bytes;
  int get size => bytes.length;
}

/// Multer checks Content-Type as well as the extension; Dio otherwise sends octet-stream.
MultipartFile multipartFile(PickedFile file) => MultipartFile.fromBytes(file.bytes, filename: file.name,
  contentType: DioMediaType.parse(switch (file.name.split('.').last.toLowerCase()) {
    'jpg' || 'jpeg' => 'image/jpeg', 'png' => 'image/png', 'webp' => 'image/webp',
    'gif' => 'image/gif', 'avif' => 'image/avif', 'pdf' => 'application/pdf', _ => 'application/octet-stream',
  }));

/// Opens the system picker; null when cancelled. [extensions] limits the choice (e.g. ['pdf']).
Future<PickedFile?> pickFile({List<String>? extensions, bool images = false}) async {
  final files = await FilePicker.pickFiles(
    type: images ? FileType.image : extensions != null ? FileType.custom : FileType.any,
    allowedExtensions: images ? null : extensions,
  );
  if (files.isEmpty) return null;
  final f = files.first;
  return PickedFile(f.name, await f.xFile.readAsBytes());
}
