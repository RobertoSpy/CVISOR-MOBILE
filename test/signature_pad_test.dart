import 'package:cvisor/features/registry/signature_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The drawn signature checks itself as the site's SignaturePad does: empty, too small, a line, then a PNG.
void main() {
  Future<SignaturePadController> pump(WidgetTester tester) async {
    final controller = SignaturePadController();
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Padding(
      padding: const EdgeInsets.all(16),
      child: SignaturePad(controller: controller, label: 'Semnătura ta'),
    ))));
    return controller;
  }

  Future<void> draw(WidgetTester tester, List<Offset> points) async {
    final pad = tester.getTopLeft(find.byKey(const ValueKey('signature-pad-canvas')));
    final gesture = await tester.startGesture(pad + points.first);
    for (final p in points.skip(1)) {
      await gesture.moveTo(pad + p);
      await tester.pump();
    }
    await gesture.up();
    await tester.pump();
  }

  Future<SignatureCheck> check(WidgetTester tester, SignaturePadController c) async {
    final result = (await tester.runAsync(c.validate))!;
    await tester.pump();
    return result;
  }

  testWidgets('an empty pad is refused, and says so on the pad', (tester) async {
    final c = await pump(tester);
    final r = await check(tester, c);
    expect(r.ok, isFalse);
    expect(r.problem, SignatureProblem.empty);
    expect(find.text(signatureMessages[SignatureProblem.empty]!), findsOneWidget);
  });

  testWidgets('a dot is too small, a straight line is not a signature', (tester) async {
    final c = await pump(tester);
    await draw(tester, const [Offset(40, 90), Offset(46, 92), Offset(52, 94)]);
    expect((await check(tester, c)).problem, SignatureProblem.tooSmall);
    c.clear();
    await tester.pump();
    await draw(tester, [for (var x = 20.0; x <= 320; x += 20) Offset(x, 90)]);
    expect((await check(tester, c)).problem, SignatureProblem.tooSimple);
    expect(find.text(signatureMessages[SignatureProblem.tooSimple]!), findsOneWidget);
  });

  testWidgets('a real signature gives a PNG data URL, and drawing again clears the message', (tester) async {
    final c = await pump(tester);
    await check(tester, c);
    expect(find.text(signatureMessages[SignatureProblem.empty]!), findsOneWidget);
    await draw(tester, const [Offset(20, 120), Offset(60, 60), Offset(110, 110), Offset(170, 40), Offset(240, 100), Offset(300, 50)]);
    expect(find.text(signatureMessages[SignatureProblem.empty]!), findsNothing);
    final r = await check(tester, c);
    expect(r.ok, isTrue);
    expect(r.png, startsWith('data:image/png;base64,'));
  });
}
