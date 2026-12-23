import 'package:cvisor/core/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The test binding answers 400 to every picture, like a server that lost the file.
  testWidgets('initials stand in while the picture loads and when it fails', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Center(child: PaAvatar(name: 'Andrei Popescu', url: 'https://cdn.example.test/a.webp', size: 60))));
    expect(find.text('AP'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('AP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
