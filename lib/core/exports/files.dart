import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect;
import 'package:share_plus/share_plus.dart';

String exportFileName(String name) {
  final safe = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').trim();
  return safe.isEmpty ? 'cvisor-export' : safe;
}

Future<void> saveExport(Uint8List bytes, String name, String mime) async {
  if (bytes.isEmpty) throw StateError('Fișierul generat este gol.');
  final filename = exportFileName(name);
  await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: filename, mimeType: mime)], fileNameOverrides: [filename], sharePositionOrigin: const Rect.fromLTWH(0, 0, 1, 1)));
}

/// RFC 4180 quoting, UTF-8 BOM for Excel, and literal text for spreadsheet formula prefixes.
String csvCell(Object? value, {String delimiter = ','}) {
  var text = value?.toString() ?? '';
  if (value is String && RegExp(r'^\s*[=+@-]|^[\t\r\n]').hasMatch(text)) text = "'$text";
  return '"${text.replaceAll('"', '""')}"';
}

Uint8List csvBytes(Iterable<Iterable<Object?>> rows, {String delimiter = ','}) => Uint8List.fromList(
  utf8.encode('\uFEFF${rows.map((r) => r.map((v) => csvCell(v, delimiter: delimiter)).join(delimiter)).join('\r\n')}\r\n'),
);

Future<void> saveCsv(Iterable<Iterable<Object?>> rows, String name, {String delimiter = ','}) =>
    saveExport(csvBytes(rows, delimiter: delimiter), name, 'text/csv');

Future<void> saveJson(Object? data, String name) => saveExport(
  Uint8List.fromList(utf8.encode(const JsonEncoder.withIndent('  ').convert(data))), name, 'application/json',
);
