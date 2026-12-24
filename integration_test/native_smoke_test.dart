import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/api/offline.dart';
import 'package:cvisor/core/environment.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/auth/auth_screens.dart';
import 'package:cvisor/main.dart' as app;
import 'package:cvisor/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native storage, test API and protected login navigation', (
    tester,
  ) async {
    // On a device a test waits forever by default, and these lines are all a stuck run leaves behind.
    void reached(String step) => debugPrint('smoke: $step');
    final environment = AppEnvironment.current;
    expect(environment.name, 'test');
    expect(Uri.parse(environment.api).host, anyOf('127.0.0.1', '10.0.2.2'));

    reached('secure storage');
    // Exercise the device's secure storage and preferences plugins.
    final store = TokenStore();
    await store.load();
    expect(store.deviceId, isNotEmpty);
    await store.save(access: 'native-ci-storage-probe');
    final restored = TokenStore();
    await restored.load();
    expect(restored.access, 'native-ci-storage-probe');
    await restored.clear();
    final cleared = TokenStore();
    await cleared.load();
    expect(cleared.access, isNull);

    reached('test API');
    // Check HTTP connectivity to the fixture from inside the emulator or simulator.
    final providers = asMap(await api.get('/api/auth/providers'));
    expect(providers['google'], isTrue);

    reached('app start');
    await app.main();
    await tester.pump();
    final context = tester.element(find.byType(MaterialApp));
    final container = ProviderScope.containerOf(context, listen: false);
    final router = container.read(routerProvider);
    router.go('/app/opportunities');
    reached('login page');
    for (var attempt = 0; attempt < 120; attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (find.text('AUTENTIFICARE').evaluate().isNotEmpty) break;
    }
    expect(router.state.uri.path, '/login');
    expect(router.state.uri.queryParameters['redirect'], '/app/opportunities');
    expect(find.text('Adresă Email'), findsOneWidget);
    expect(find.text('Parolă'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The app's own text: a reworded link must not break the native check.
    final forgot = find.text(container.read(dictProvider).t('auth.login.forgotPassword'));
    reached('forgot password link');
    await tester.ensureVisible(forgot);
    await tester.tap(forgot);
    reached('forgot password page');
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    expect(tester.takeException(), isNull);

    // The phone's own disk keeps an opened page, the strip shows without a network, and nothing is sent until it is back.
    reached('offline');
    await api.offline.own(1);
    await api.offline.write('/api/users/me', {'name': 'Ana'});
    expect(await api.offline.read('/api/users/me'), {'name': 'Ana'});
    api.connection.network(false);
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('connection-strip')), findsOneWidget);
    await expectLater(api.post<dynamic>('/api/applications', {}), throwsA(isA<ApiError>()));
    reached('back online');
    await api.connection.check();
    expect(api.connection.value, Link.online);
    await tester.pump(const Duration(seconds: 3));
    expect(find.byKey(const Key('connection-strip')), findsNothing);
    await api.offline.own(null);
    expect(await api.offline.read('/api/users/me'), isNull);
  }, timeout: const Timeout(Duration(minutes: 4)));
}
