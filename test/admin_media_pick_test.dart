import 'package:cvisor/features/admin/admin_publish.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 405.0]) {
    testWidgets('the three buttons under a chosen cover fit half the form at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Material(child: Padding(padding: const EdgeInsets.all(32), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: AdminMediaPick(label: 'Copertă', hint: '16:9, opțional', icon: 'ImageAddLine', preview: const ColoredBox(color: Colors.blue), progress: null, onPick: () {}, onReframe: () {}, onRemove: () {})),
        const SizedBox(width: 10),
        const Expanded(child: SizedBox()),
      ])))));
      await tester.pump();
      expect(tester.takeException(), isNull);
      for (final label in ['Schimbă', 'Încadrează', 'Scoate']) {
        expect(tester.getRect(find.text(label)).right, lessThanOrEqualTo(width / 2), reason: label);
      }
    });
  }
}
