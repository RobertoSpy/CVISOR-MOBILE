import 'package:cvisor/features/public/landing_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cvisor/core/i18n.dart';

import 'dart:convert';
import 'dart:io';

import 'fonts.dart';

void main() {
  setUpAll(loadAppFonts);
  testWidgets('CV story fits a small phone through every scroll stage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final d = Dict(
      'ro',
      jsonDecode(File('assets/i18n/ro.json').readAsStringSync()),
      {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: Column(
              children: [
                const SizedBox(height: 120),
                LandingHowMotion(scroll: scroll, d: d),
                const SizedBox(height: 600),
              ],
            ),
          ),
        ),
      ),
    );
    for (final offset in [0.0, 350.0, 800.0, 1200.0, 1500.0]) {
      scroll.jumpTo(offset);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        tester.takeException(),
        isNull,
        reason: 'story at scroll offset $offset',
      );
    }
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('reduced-motion hero preserves copy at 320px with larger text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final d = Dict(
      'ro',
      jsonDecode(File('assets/i18n/ro.json').readAsStringSync()),
      {},
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 568),
            disableAnimations: true,
            textScaler: TextScaler.linear(1.5),
          ),
          child: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: LandingHeroMotion(scroll: scroll, d: d, onEvents: () {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final copy = find.text(d.t('landing.who.text'));
    expect(
      tester.getRect(copy).top,
      greaterThanOrEqualTo(tester.getRect(find.byType(LandingHeroMotion)).top),
    );
    await tester.ensureVisible(copy);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets(
    'pinned scene progresses on scroll and reverses when scrolling back',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      double progress = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 120),
                  PaperScene(
                    scroll: scroll,
                    screens: 3,
                    builder: (context, p) {
                      progress = p;
                      return const Text('Scene');
                    },
                  ),
                  const SizedBox(height: 700),
                ],
              ),
            ),
          ),
        ),
      );
      expect(progress, 0);
      scroll.jumpTo(400);
      await tester.pump();
      await tester.pump();
      final after = progress;
      expect(after, greaterThan(0));
      expect(after, lessThan(1));
      scroll.jumpTo(0);
      await tester.pump();
      await tester.pump();
      expect(progress, lessThan(after));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'reduced motion renders the finished scene without extra scrolling',
    (tester) async {
      final scroll = ScrollController();
      addTearDown(scroll.dispose);
      double? progress;
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              disableAnimations: true,
              size: Size(390, 844),
            ),
            child: Center(
              child: PaperScene(
                scroll: scroll,
                screens: 4,
                builder: (context, p) {
                  progress = p;
                  return const SizedBox(height: 40, child: Text('Complete'));
                },
              ),
            ),
          ),
        ),
      );
      expect(progress, 1);
      expect(tester.getSize(find.text('Complete')).height, lessThan(100));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
