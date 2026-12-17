// Regressions found by running every screen on Android: each is reproduced here without a device.
import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/core/session.dart';
import 'package:cvisor/core/ui/shell.dart';
import 'package:cvisor/features/common/organization_editors.dart';
import 'package:cvisor/features/organization/org_b_profile.dart';
import 'package:cvisor/features/public/landing_motion.dart';
import 'package:cvisor/features/student/credits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fonts.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadAppFonts();
    DictNotifier.initial = await loadDict('ro');
  });

  testWidgets('credit stories: „Mai departe” stays above the tab bar on a phone with a status bar', (tester) async {
    // A Pixel-sized phone: 51 px status bar, 24 px gesture bar, the app header under the status bar.
    tester.view.physicalSize = const Size(411, 914);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(top: 51, bottom: 24);
    tester.view.viewPadding = const FakeViewPadding(top: 51, bottom: 24);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [swr.overrideWith((ref, key) async => <String, dynamic>{})],
      child: MaterialApp(
        home: ShellScope(
          hasTabbar: true,
          child: Scaffold(
            body: Column(children: [
              const SizedBox(height: 51 + 64),
              // As PaShell does it: the page no longer sees the top inset.
              Expanded(child: Builder(builder: (context) => MediaQuery.removePadding(context: context, removeTop: true, child: const CreditStoriesScreen()))),
            ]),
          ),
        ),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    final button = tester.getRect(find.text('Mai departe'));
    // The raised middle action of the tab bar starts 126 px above the bottom of this screen.
    expect(button.bottom, lessThan(914 - 126));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('scroll animations survive a page that gains a transition above them', (tester) async {
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    // The same laid-out subtree moves under a new, not yet laid out translation: what a route change does.
    for (final animation in [
      (GlobalKey key) => PaperReveal(key: key, scroll: scroll, child: const SizedBox(height: 40, child: Text('piece'))),
      (GlobalKey key) => PaperScene(key: key, scroll: scroll, screens: 2, builder: (_, p) => const Text('piece')),
    ]) {
      final key = GlobalKey();
      Widget page({required bool sliding}) {
        final content = SingleChildScrollView(child: animation(key));
        return MaterialApp(home: Scaffold(body: sliding ? SlideTransition(position: const AlwaysStoppedAnimation(Offset(.3, 0)), child: content) : content));
      }

      await tester.pumpWidget(page(sliding: false));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pumpWidget(page(sliding: true));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      expect(find.text('piece'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('two organization profile pages can be alive at once (route change)', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [swr.overrideWith((ref, key) async => <String, dynamic>{})],
      child: const MaterialApp(
        home: Scaffold(body: Row(children: [Expanded(child: OrgBProfileScreen()), Expanded(child: OrgBProfileScreen(edit: 'departments'))])),
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(OrganizationEditors, skipOffstage: false), findsNWidgets(2));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    // Let the page's own delayed work (entrance animations, request timeouts) run out.
    await tester.pump(const Duration(minutes: 2));
  });

  test('a refusal is shown at once; connection trouble and server faults are retried', () {
    for (final status in [400, 401, 403, 404, 409, 422]) {
      expect(swrRetry(0, ApiError('no', status: status)), isNull, reason: '$status');
    }
    for (final status in [408, 429, 500, 503]) {
      expect(swrRetry(0, ApiError('later', status: status)), isNotNull, reason: '$status');
    }
    expect(swrRetry(0, ApiError('offline')), isNotNull);
  });

  test('a missing record is asked for once', () async {
    var calls = 0;
    final probe = FutureProvider<int>((ref) async { calls++; throw ApiError('Not found', status: 404); }, retry: swrRetry);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.listen(probe, (_, _) {});
    await Future<void>.delayed(const Duration(seconds: 1));
    expect(calls, 1);
    expect(container.read(probe).hasError, isTrue);
  });
}
