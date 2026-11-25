import 'package:flutter/material.dart';
import '../core/theme/type.dart';
import '../core/ui/shell.dart';
import '../core/ui/widgets.dart';

/// A screen whose port is not written yet (kept only while the app is being built).
class PendingScreen extends StatelessWidget {
  const PendingScreen(this.path, {super.key});
  final String path;
  @override
  Widget build(BuildContext context) => PaPage(children: [
        Text(path, style: PaType.stitle),
        const PaNote('Ecran în lucru.', tone: PaNoteTone.blue),
      ]);
}
