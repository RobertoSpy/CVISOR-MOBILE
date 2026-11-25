import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/features/auth/auth_screens.dart';
import 'package:cvisor/main.dart' as app;
import 'package:cvisor/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('native storage, public API and protected login navigation', (
    tester,
  ) async {
    // Exercise the actual iOS Keychain and preferences plugins, without account credentials.
    final store = TokenStore();
    await store.load();
    expect(store.deviceId, isNotEmpty);
    await store.save(access: 'ios-ci-storage-probe');
    final restored = TokenStore();
    await restored.load();
    expect(restored.access, 'ios-ci-storage-probe');
    await restored.clear();
    final cleared = TokenStore();
    await cleared.load();
    expect(cleared.access, isNull);

    // A real, read-only request: no login, registration or production data mutation.
    final providers = asMap(await api.get('/api/auth/providers'));
    expect(providers['google'], isTrue);

    await app.main();
    await tester.pump();
    final context = tester.element(find.byType(MaterialApp));
    final container = ProviderScope.containerOf(context, listen: false);
    final router = container.read(routerProvider);
    router.go('/app/opportunities');
    for (var attempt = 0; attempt < 120; attempt++) {
      await tester.pump(const Duration(milliseconds: 500));
      if (find.text('AUTENTIFICARE').evaluate().isNotEmpty) break;
    }
    expect(router.state.uri.path, '/login');
    expect(router.state.uri.queryParameters['redirect'], '/app/opportunities');
    expect(find.text('Adresă Email'), findsOneWidget);
    expect(find.text('Parolă'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final forgot = find.text('Ați uitat parola?');
    await tester.ensureVisible(forgot);
    await tester.tap(forgot);
    await tester.pumpAndSettle(const Duration(milliseconds: 200));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
