import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cvisor/core/dev_tools.dart';
import 'package:cvisor/core/environment.dart';
import 'package:cvisor/core/ui/overlays.dart';
import 'api_test.dart' show client, jsonResponse, MemoryTokens;

const _overview = {
  'currentUserId': 1, 'switched': false, 'admin': {'id': 1, 'name': 'Admin Test'},
  'accounts': [
    {'id': 2, 'email': 'student@cvisor.test', 'name': 'Andrei Popescu', 'role': 'student'},
    {'id': 3, 'email': 'organizatie@cvisor.test', 'name': 'Org Test', 'role': 'organization'},
    {'id': 4, 'email': 'facultate@cvisor.test', 'name': null, 'role': 'faculty_official'},
  ],
};

void main() {
  group('the DEV_TOOLS switch', () {
    test('is off unless a build asks for it', () => expect(devToolsEnabled, isFalse));

    test('a production build refuses to start with it, every other environment may have it', () {
      expect(() => AppEnvironment.resolve(name: 'production', web: false, devTools: true).validate(), throwsStateError);
      expect(() => AppEnvironment.resolve(name: 'production', web: true, devTools: true).validate(), throwsStateError);
      AppEnvironment.resolve(name: 'production', web: false).validate();
      AppEnvironment.resolve(name: 'development', web: false, devTools: true).validate();
      AppEnvironment.resolve(name: 'test', web: true, devTools: true).validate();
    });
  });

  group('DevTools against the API', () {
    test('reads the accounts, grouped as the web switcher does', () async {
      final api = client((request, _) async {
        expect(request.path, '/api/dev/accounts');
        return jsonResponse(_overview);
      });
      final overview = await DevTools(api).overview();
      expect(overview, isNotNull);
      expect(overview!.adminId, 1);
      expect(overview.groups.keys, ['student', 'organization', 'faculty_official']);
      expect(overview.groups['student']!.single.label, 'Andrei Popescu · student');
      expect(overview.groups['faculty_official']!.single.label, 'facultate@cvisor.test · facultate');
    });

    test('is hidden (null) when the switch is off on the API, the user is not an admin, or the answer is another shape', () async {
      for (final response in [jsonResponse({'message': 'nope'}, 404), jsonResponse({'message': 'nope'}, 403), jsonResponse({'accounts': 'x'}), jsonResponse([1])]) {
        expect(await DevTools(client((_, _) async => response)).overview(), isNull);
      }
    });

    test('a phone keeps the new tokens and the marker, and sends the marker back', () async {
      final seen = <String, Object?>{};
      final api = client((request, bytes) async {
        seen[request.path] = request.headers['x-dev-imp'];
        if (request.path == '/api/dev/switch') {
          return jsonResponse({'role': 'student', 'user': {'id': 2}, 'token': 'student-access', 'refreshToken': 'student-refresh', 'devMarker': '1.99.mac'});
        }
        return jsonResponse(_overview);
      });
      final role = await DevTools(api).switchTo(2);
      expect(role, 'student');
      expect(api.tokens.access, 'student-access');
      expect(api.tokens.refresh, 'student-refresh');
      expect(api.tokens.devMarker, '1.99.mac');
      expect(seen['/api/dev/switch'], isNull, reason: 'no marker yet on the first switch');

      await DevTools(api).overview();
      expect(seen['/api/dev/accounts'], '1.99.mac');
    });

    test('going back to the admin forgets the marker', () async {
      final api = client((request, _) async {
        if (request.path == '/api/dev/switch') {
          return jsonResponse({'role': 'admin', 'user': {'id': 1}, 'token': 'admin-access', 'refreshToken': 'admin-refresh', 'devMarker': null});
        }
        return jsonResponse(_overview);
      });
      api.tokens.devMarker = '1.99.mac';
      expect(await DevTools(api).switchTo(1), 'admin');
      expect(api.tokens.devMarker, isNull);
      expect(api.tokens.access, 'admin-access');
    });

    test('an answer without a marker key (a browser) leaves the stored tokens and marker alone', () async {
      final api = client((_, _) async => jsonResponse({'role': 'student', 'user': {'id': 2}}));
      api.tokens.devMarker = 'keep-marker';
      expect(await DevTools(api).switchTo(2), 'student');
      expect(api.tokens.access, 'expired', reason: 'the fixture client starts with this token and must not lose it');
      expect(api.tokens.devMarker, 'keep-marker');
    });

    test('signing out forgets the marker too', () async {
      final tokens = MemoryTokens()..access = 'a'..refresh = 'r'..devMarker = 'm';
      await tokens.clear();
      expect(tokens.devMarker, isNull);
      expect(tokens.access, isNull);
    });
  });

  group('the switcher button and sheet', () {
    Future<void> pump(WidgetTester tester, DevOverview? overview) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [devOverviewProvider.overrideWith((ref) async => overview)],
        child: MaterialApp(
          navigatorKey: rootNavigatorKey,
          home: const Scaffold(body: SizedBox.expand()),
          builder: (context, child) => DevSwitcherOverlay(child: child!),
        ),
      ));
      await tester.pump();
    }

    testWidgets('shows nothing while the API has not offered the switch', (tester) async {
      await pump(tester, null);
      expect(find.byKey(const ValueKey('dev-switcher')), findsNothing);
    });

    testWidgets('shows DEV, and the sheet lists the admin first and the accounts by role', (tester) async {
      await pump(tester, DevOverview.tryParse(_overview));
      expect(find.text('DEV'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dev-switcher')));
      await tester.pumpAndSettle();
      expect(find.text('Cont de test (doar dev)'), findsOneWidget);
      expect(find.text('Admin'), findsOneWidget);
      expect(find.text('UTILIZATORI'), findsOneWidget);
      expect(find.text('ORGANIZAȚII'), findsOneWidget);
      expect(find.text('FACULTĂȚI'), findsOneWidget);
      expect(find.byKey(const ValueKey('dev-account-2')), findsOneWidget);
    });

    testWidgets('a switched session says so, and offers the way back', (tester) async {
      final switched = Map<String, Object?>.of(_overview)
        ..['switched'] = true
        ..['currentUserId'] = 2;
      await pump(tester, DevOverview.tryParse(switched));
      expect(find.text('DEV · test'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('dev-switcher')));
      await tester.pumpAndSettle();
      expect(find.text('Admin · înapoi la Admin Test'), findsOneWidget);
    });
  });
}
