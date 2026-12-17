import 'package:cvisor/core/ui/motion.dart';
import 'package:cvisor/core/ui/widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The micro-interaction rules (.kiro/steering/micro-ui.md): each one is checked halfway through its animation.

Widget app(Widget child, {bool reduced = false}) => MaterialApp(
      home: MediaQuery(data: MediaQueryData(disableAnimations: reduced, size: const Size(390, 800)),
          child: Scaffold(body: Align(alignment: Alignment.topLeft, child: child))),
    );

double scaleOf(WidgetTester t) => t.widget<ScaleTransition>(find.byType(ScaleTransition).last).scale.value;

void main() {
  testWidgets('a pressed button sinks and springs back', (t) async {
    await t.pumpWidget(app(PaPressable(onTap: () {}, child: const SizedBox(width: 120, height: 44, child: Text('Go')))));
    final finder = find.descendant(of: find.byType(AnimatedScale), matching: find.byType(ScaleTransition));
    double scale() => t.widget<ScaleTransition>(finder).scale.value;
    expect(scale(), 1);
    final g = await t.startGesture(t.getCenter(find.text('Go')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 60));
    expect(scale(), inExclusiveRange(Motion.pressScale, 1));
    await t.pump(const Duration(milliseconds: 100));
    expect(scale(), closeTo(Motion.pressScale, 0.001));
    await g.up();
    await t.pumpAndSettle();
    expect(scale(), 1);
  });

  testWidgets('the tab indicator moves and resizes together', (t) async {
    var index = 0;
    late StateSetter set;
    await t.pumpWidget(app(StatefulBuilder(builder: (_, s) {
      set = s;
      return SlidingTabIndicator(index: index, tabs: const [SizedBox(width: 60, height: 40), SizedBox(width: 160, height: 40)]);
    })));
    await t.pumpAndSettle();
    Rect rect() => t.getRect(find.byType(DecoratedBox).first);
    final from = rect();
    set(() => index = 1);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    final mid = rect();
    expect(mid.left, inExclusiveRange(from.left, 60));
    expect(mid.width, inExclusiveRange(60, 160));
    await t.pumpAndSettle();
    expect(rect().left, 60);
    expect(rect().width, 160);
  });

  testWidgets('a counter shows intermediate values and keeps the text around them', (t) async {
    await t.pumpWidget(app(const AnimatedNumberText('1.000 credite')));
    await t.pump(const Duration(milliseconds: 60));
    final shown = t.widget<Text>(find.byType(Text)).data!;
    expect(shown, isNot('1.000 credite'));
    expect(shown, endsWith(' credite'));
    await t.pumpAndSettle();
    expect(find.text('1.000 credite'), findsOneWidget);
  });

  testWidgets('times and codes are not counted', (t) async {
    await t.pumpWidget(app(const Column(children: [AnimatedNumberText('14:30'), AnimatedNumberText('AB12')])));
    expect(find.text('14:30'), findsOneWidget);
    expect(find.text('AB12'), findsOneWidget);
  });

  testWidgets('going forward slides in from the right, going back from the left', (t) async {
    var index = 0;
    late StateSetter set;
    await t.pumpWidget(app(StatefulBuilder(builder: (_, s) {
      set = s;
      return DirectionalSwitcher(index: index, child: SizedBox(width: 300, height: 40, child: Text('page $index')));
    })));
    await t.pumpAndSettle();
    set(() => index = 1);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(t.getTopLeft(find.text('page 1')).dx, greaterThan(0));
    await t.pumpAndSettle();
    set(() => index = 0);
    await t.pump();
    await t.pump(const Duration(milliseconds: 40));
    expect(t.getTopLeft(find.text('page 0')).dx, lessThan(0));
    await t.pumpAndSettle();
  });

  Widget list(List<String> items, {bool reduced = false}) => app(SizedBox(width: 300, child: AnimatedReorderList<String>(
      items: items, keyOf: (s) => s, itemBuilder: (_, s) => SizedBox(height: 50, child: Text(s)))), reduced: reduced);

  testWidgets('sorted rows move from the old place to the new one', (t) async {
    await t.pumpWidget(list(['a', 'b', 'c']));
    await t.pumpWidget(list(['c', 'b', 'a']));
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(t.getTopLeft(find.text('a')).dy, inExclusiveRange(0, 100));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('a')).dy, 100);
  });

  testWidgets('a deleted row leaves, and undo brings it back to the same place', (t) async {
    var committed = false;
    await t.pumpWidget(app(SizedBox(width: 300, child: UndoScope(builder: (context, undo) => Column(mainAxisSize: MainAxisSize.min, children: [
      AnimatedReorderList<String>(items: undo.visible(['a', 'b', 'c'], (s) => s), keyOf: (s) => s, itemBuilder: (_, s) => SizedBox(height: 50, child: Text(s))),
      TextButton(onPressed: () => undo.remove(context, 'b', message: 'deleted', commit: () async => committed = true), child: const Text('delete')),
    ])))));
    await t.tap(find.text('delete'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 80));
    expect(t.getTopLeft(find.text('c')).dy, inExclusiveRange(50, 100));
    await t.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 2));
    expect(find.text('b'), findsNothing);
    await t.tap(find.text('Anulează'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.text('b')).dy, 50);
    expect(committed, isFalse);
  });

  testWidgets('reduced motion changes at once', (t) async {
    await t.pumpWidget(app(const AnimatedNumberText('42'), reduced: true));
    expect(find.text('42'), findsOneWidget);
    await t.pumpWidget(list(['a', 'b'], reduced: true));
    await t.pumpWidget(list(['b', 'a'], reduced: true));
    await t.pump();
    expect(t.getTopLeft(find.text('a')).dy, 50);
  });
}
