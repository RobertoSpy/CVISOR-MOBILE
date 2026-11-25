import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/environment.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/core/session.dart';
import 'package:cvisor/main.dart' as app;
import 'package:cvisor/router.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a guest can open and copy a real published CV in Romanian and English', (tester) async {
    final env = AppEnvironment.current;
    const fixtureBase = String.fromEnvironment('REGISTRY_FIXTURE_BASE');
    final host = Uri.parse(env.api).host;
    expect(env.name, 'test');
    expect(host, isIn(['10.0.2.2', 'localhost', '127.0.0.1']));
    expect(Uri.parse(fixtureBase).host, host);
    final fixture = Dio(BaseOptions(baseUrl: fixtureBase));
    final owner = Dio(BaseOptions(baseUrl: env.api));
    final guest = Dio(BaseOptions(baseUrl: env.api, validateStatus: (_) => true));
    addTearDown(fixture.close);
    addTearDown(owner.close);
    addTearDown(guest.close);
    final account = asMap((await fixture.post('/account', data: {'name': 'Ana QR Android'})).data);
    final login = asMap((await owner.post('/api/auth/login', data: {
      'email': account['email'], 'password': account['password'], 'rememberMe': false,
    })).data);
    owner.options.headers['Authorization'] = 'Bearer ${login['token']}';
    await owner.get('/api/cv/me');
    final cv = asMap(asMap((await owner.patch('/api/cv/me/visibility', data: {'visibility': 'private'})).data)['cv']);
    final slug = str(cv['public_slug']);
    expect(slug, isNotEmpty);
    final path = '/cv/${Uri.encodeComponent(slug)}';
    expect((await guest.get('/api/cv/public/${Uri.encodeComponent(slug)}')).statusCode, 404);
    await owner.patch('/api/cv/me/visibility', data: {'visibility': 'public'});

    await app.main();
    await tester.pump();
    final container = ProviderScope.containerOf(tester.element(find.byType(MaterialApp)));
    final router = container.read(routerProvider);
    for (final locale in ['ro', 'en']) {
      final localized = locale == 'ro' ? path : '/en$path';
      final expected = '${Env.siteBase}$localized';
      router.go(localized);
      final footer = find.textContaining(expected);
      final deadline = DateTime.now().add(const Duration(seconds: 35));
      while (footer.evaluate().isEmpty && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 200));
      }
      expect(container.read(sessionProvider).signedIn, isFalse);
      expect(container.read(dictProvider).locale, locale);
      expect(find.text('Ana QR Android'), findsWidgets);
      expect(footer, findsOneWidget);
      final copy = find.text(container.read(dictProvider).t('cvActionBar.copyLink'));
      await tester.tap(copy);
      await tester.pump(const Duration(milliseconds: 500));
      expect((await Clipboard.getData(Clipboard.kTextPlain))?.text, expected);
    }
  }, timeout: const Timeout(Duration(minutes: 4)));
}