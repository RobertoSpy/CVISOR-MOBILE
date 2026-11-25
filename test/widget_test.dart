// Screens and components rendered in the test engine, phone sized, with the app's own dictionaries.
import 'dart:convert';
import 'dart:io';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/core/theme/tokens.dart';
import 'package:cvisor/core/ui/widgets.dart';
import 'package:cvisor/features/auth/auth_screens.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'fonts.dart';

Set<String> _keys(dynamic node, [String prefix = '']) {
  if (node is Map) return {for (final e in node.entries) ..._keys(e.value, prefix.isEmpty ? '${e.key}' : '$prefix.${e.key}')};
  return {prefix};
}

Future<void> pumpPhone(WidgetTester tester, Widget child, {Size size = const Size(390, 844)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(child: MaterialApp(home: child)));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  group('dictionaries (i18n-parity.test.mjs)', () {
    test('ro and en have the same keys, and are the web app\'s files', () {
      for (final name in ['', 'student_']) {
        final ro = jsonDecode(File('assets/i18n/${name}ro.json').readAsStringSync());
        final en = jsonDecode(File('assets/i18n/${name}en.json').readAsStringSync());
        expect(_keys(en).difference(_keys(ro)), isEmpty, reason: 'keys only in ${name}en');
        expect(_keys(ro).difference(_keys(en)), isEmpty, reason: 'keys only in ${name}ro');
      }
      final web = File('../frontend/src/shared/dictionaries/ro.json');
      if (web.existsSync()) expect(File('assets/i18n/ro.json').readAsStringSync(), web.readAsStringSync(), reason: 'copy frontend dictionaries into assets/i18n');
    });
  });

  group('components', () {
    testWidgets('PaButton is 46 tall and calls back', (tester) async {
      var taps = 0;
      await pumpPhone(tester, Scaffold(body: Center(child: PaButton('Salvează', onTap: () => taps++))));
      expect(tester.getSize(find.byType(PaButton)).height, 46);
      await tester.tap(find.text('Salvează'));
      expect(taps, 1);
    });
    testWidgets('PaSegmented switches', (tester) async {
      var index = 0;
      await pumpPhone(tester, Scaffold(body: StatefulBuilder(builder: (context, set) => PaSegmented(items: const ['Unu', 'Doi'], index: index, onChanged: (i) => set(() => index = i)))));
      await tester.tap(find.text('Doi'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(index, 1);
    });
    testWidgets('PaStatus uses the tone colours', (tester) async {
      await pumpPhone(tester, const Scaffold(body: PaStatus('Acceptat', tone: PaStTone.ok)));
      final box = tester.widget<Container>(find.descendant(of: find.byType(PaStatus), matching: find.byType(Container)).first);
      expect((box.decoration as BoxDecoration).color, Pa.e100);
    });
  });

  group('login screen', () {
    setUpAll(() async {
      DictNotifier.initial = Dict('ro', jsonDecode(File('assets/i18n/ro.json').readAsStringSync()), jsonDecode(File('assets/i18n/student_ro.json').readAsStringSync()));
    });

    for (final size in const [Size(320, 568), Size(360, 740), Size(390, 844), Size(430, 932)]) {
      testWidgets('fits a ${size.width.toInt()}x${size.height.toInt()} phone', (tester) async {
        await pumpPhone(tester, const LoginScreen(), size: size);
        final d = DictNotifier.initial;
        expect(find.text(d.t('auth.login.title')), findsOneWidget);
        expect(find.text(d.t('auth.login.emailLabel')), findsOneWidget);
        expect(find.text(d.t('auth.login.submit')), findsOneWidget);
        // Nothing reaches past the right edge of the screen.
        for (final e in find.byType(Text).evaluate()) {
          final box = e.renderObject as RenderBox?;
          if (box == null || !box.hasSize) continue;
          final right = box.localToGlobal(Offset(box.size.width, 0)).dx;
          expect(right, lessThanOrEqualTo(size.width + .5), reason: '"${(e.widget as Text).data}" overflows');
        }
        final error = tester.takeException();
        expect(error, isNull, reason: error is FlutterError ? error.toStringDeep() : '$error');
      });
    }
  });
}
