import 'dart:io';
import 'package:flutter/services.dart';

/// The test engine draws text with a box font unless the app's faces are loaded: widths would be wrong.
Future<void> loadAppFonts() async {
  for (final (family, file) in const [('Geist', 'Geist-Variable.ttf'), ('Bricolage Grotesque', 'BricolageGrotesque-Variable.ttf'), ('Geist Mono', 'GeistMono-Variable.ttf'), ('Carlito', 'sheet/Carlito-Regular.ttf')]) {
    final bytes = File('assets/fonts/$file').readAsBytesSync();
    await (FontLoader(family)..addFont(Future.value(ByteData.view(Uint8List.fromList(bytes).buffer)))).load();
  }
}
