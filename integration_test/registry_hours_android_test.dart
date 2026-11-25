import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/environment.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/auth/auth_ui.dart';
import 'package:cvisor/features/registry/reg_kit.dart';
import 'package:cvisor/main.dart' as app;
import 'package:cvisor/router.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('volunteer hours are approved, explained and scored on Android', (tester) async {
    final env = AppEnvironment.current;
    const fixtureBase = String.fromEnvironment('REGISTRY_FIXTURE_BASE');
    final host = Uri.parse(env.api).host;
    expect(env.name, 'test');
    expect(host, isIn(['10.0.2.2', '127.0.0.1', 'localhost']));
    expect(Uri.parse(fixtureBase).host, host);
    final fixture = Dio(BaseOptions(baseUrl: fixtureBase, receiveTimeout: const Duration(seconds: 20)));
    addTearDown(fixture.close);
    final team = asMap((await fixture.post('/registry-team', data: {'scoring': true})).data);
    final volunteer = asMap(team['volunteer']), coordinator = asMap(team['coordinator']);
    final title = 'Atelier Android ${asMap(team['org'])['id']}';
    const reason = 'Pauză de 30 de minute';
    await app.main();
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    final router = container.read(routerProvider);
    await container.read(dictProvider.notifier).setLocale('ro');

    Future<void> waitFor(Finder finder) async {
      final deadline = DateTime.now().add(const Duration(seconds: 25));
      while (finder.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      expect(finder, findsWidgets, reason: 'At ${router.state.uri.path}');
    }

    Future<void> tap(Finder finder) async {
      await waitFor(finder);
      await tester.ensureVisible(finder.last);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(finder.last);
      await tester.pump(const Duration(milliseconds: 550));
    }

    Future<void> enter(Finder input, String value) async {
      await tester.ensureVisible(input);
      await tester.enterText(input, value);
      await tester.pump(const Duration(milliseconds: 150));
    }

    Future<void> login(Map<String, dynamic> account, String page) async {
      router.go('/login?redirect=${Uri.encodeQueryComponent(page)}');
      await waitFor(find.byType(AuthButton));
      final inputs = find.byType(TextField);
      await enter(inputs.at(0), str(account['email']));
      await enter(inputs.at(1), str(account['password']));
      FocusManager.instance.primaryFocus?.unfocus();
      await tap(find.byType(AuthButton));
    }

    Future<void> logout() async {
      router.go('/settings');
      await tap(find.text(container.read(dictProvider).s('settings.logout')));
      await waitFor(find.byType(AuthButton));
    }

    await login(volunteer, '/app/activitate');
    await tap(find.text('Cere ore'));
    final form = find.byType(RegForm);
    await waitFor(form);
    final inputs = find.descendant(of: form, matching: find.byType(TextField));
    await enter(inputs.at(0), title);
    await enter(inputs.at(1), '3');
    await enter(inputs.at(2), '0');
    FocusManager.instance.primaryFocus?.unfocus();
    await tap(find.text('Trimite spre aprobare'));
    await waitFor(find.text(title));
    await waitFor(find.textContaining('Declarat 3 h'));
    await logout();

    await login(coordinator, '/app/echipa');
    await tap(find.text('De aprobat'));
    await tap(find.text(title));
    await tap(find.text('Aprobă'));
    await waitFor(form);
    await enter(inputs.at(0), '2');
    await enter(inputs.at(1), '30');
    await enter(inputs.at(2), reason);
    FocusManager.instance.primaryFocus?.unfocus();
    await tap(find.descendant(of: form, matching: find.text('Aprobă')));
    await waitFor(find.text('Confirmat: 2 h 30 min'));
    await tap(find.bySemanticsLabel('Închide'));
    await logout();

    await login(volunteer, '/app/activitate');
    await waitFor(find.text(title));
    await waitFor(find.textContaining('Declarat 3 h · confirmat 2 h 30 min'));
    await waitFor(find.text('Motiv: $reason'));
    router.go('/app/cotizatie');
    await waitFor(find.text('Cotizație și punctaj'));
    if (find.text('Punctaj').evaluate().isNotEmpty) await tap(find.text('Punctaj'));
    await waitFor(find.text('75'));
    await waitFor(find.text('+75 · Ore de atelier'));
    expect(tester.takeException(), isNull);
  }, timeout: const Timeout(Duration(minutes: 8)));
}