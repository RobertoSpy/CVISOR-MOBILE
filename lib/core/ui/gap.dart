import 'package:flutter/widgets.dart';

/// A column with a fixed gap between its children.
class Gap extends StatelessWidget {
  const Gap({super.key, required this.children, this.gap = 16, this.cross = CrossAxisAlignment.stretch});
  final List<Widget> children;
  final double gap;
  final CrossAxisAlignment cross;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: cross, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
      ]);
}

