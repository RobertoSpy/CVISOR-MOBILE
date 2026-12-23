import 'dart:convert';
import 'dart:typed_data';

import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/admin/admin_publish.dart';
import 'package:cvisor/features/admin/admin_publish_for.dart';
import 'package:cvisor/features/admin/ak_kit.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

class _Fixture implements HttpClientAdapter {
  final calls = <RequestOptions>[];
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    calls.add(o);
    final Object json = switch (o.path) {
      '/api/admin/users' => {
          'users': [
            {'id': 8, 'full_name': 'Asociația Test', 'email': 'org@example.test', 'org_verified': true},
            {'id': 9, 'full_name': 'ONG Neverificat', 'email': 'ong@example.test', 'org_verified': false},
          ],
          'pagination': {'total': 2, 'totalPages': 1},
        },
      '/api/admin/users/8/profile' => {'id': 8, 'full_name': 'Cont', 'role': 'organization', 'profileData': {'name': 'Asociația Test', 'is_verified': true}},
      '/api/admin/users/9/profile' => {'id': 9, 'full_name': 'ONG Neverificat', 'role': 'organization', 'profileData': {'is_verified': false}},
      '/api/admin/users/7/profile' => {'id': 7, 'full_name': 'Student', 'role': 'student', 'profileData': null},
      '/api/admin/opportunities' => {
          'items': [
            for (var i = 1; i <= 5; i++) {'id': i, 'title': 'Eveniment $i', 'type': 'petrecere', 'status': 'active', 'deadline': '2027-03-0$i'},
          ],
          'total': 5,
        },
      _ => <String, Object>{},
    };
    return ResponseBody.fromString(jsonEncode(json), 200, headers: {'content-type': ['application/json']});
  }
}

void main() {
  late _Fixture server;
  late Api before;
  setUpAll(() async {
    DictNotifier.initial = await loadDict('ro');
    await initializeDateFormatting('ro');
  });
  setUp(() {
    before = Api.I;
    server = _Fixture();
    Api.I = Api(client: Dio(BaseOptions(baseUrl: 'http://fixture.test', validateStatus: (_) => true))..httpClientAdapter = server);
  });
  tearDown(() => Api.I = before);

  Future<void> open(WidgetTester tester, String location) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final router = GoRouter(initialLocation: location, routes: [
      GoRoute(path: '/admin/publish', builder: (_, s) => Scaffold(body: AdminPublishScreen(key: ValueKey('${s.uri}'), orgId: s.uri.queryParameters['org'], editId: s.uri.queryParameters['id']))),
      GoRoute(path: '/admin/users/:id', builder: (_, s) => Scaffold(body: Text('fișa ${s.pathParameters['id']}'))),
    ]);
    await tester.pumpWidget(ProviderScope(child: MaterialApp.router(routerConfig: router)));
    await tester.pumpAndSettle();
  }

  AkButton button(WidgetTester tester, String label) => tester.widget<AkButton>(find.widgetWithText(AkButton, label));

  testWidgets('the admin picks an organization and sees what it already has', (tester) async {
    await open(tester, '/admin/publish');
    expect(server.calls.firstWhere((c) => c.path == '/api/admin/users').queryParameters['role'], 'organization');
    await tester.tap(find.text('Asociația Test'));
    await tester.pumpAndSettle();
    expect(find.text('Publică pentru Asociația Test'), findsOneWidget);
    expect(find.text('Eveniment 1'), findsOneWidget);
    expect(server.calls.firstWhere((c) => c.path == '/api/admin/opportunities').queryParameters['orgId'], '8');
    expect(button(tester, 'Continuă').enabled, isTrue);
    await tester.tap(find.text('Vezi toate'));
    await tester.pumpAndSettle();
    expect(find.text('Eveniment 5').hitTestable(), findsOneWidget);
  });

  testWidgets('an unverified organization opens its account and cannot be posted for', (tester) async {
    await open(tester, '/admin/publish');
    await tester.tap(find.text('ONG Neverificat'));
    await tester.pumpAndSettle();
    expect(find.text('fișa 9'), findsOneWidget);
    await open(tester, '/admin/publish?org=9');
    expect(find.textContaining('nu este verificată'), findsOneWidget);
    expect(button(tester, 'Continuă').enabled, isFalse);
  });

  testWidgets('an account that is not an organization is refused', (tester) async {
    await open(tester, '/admin/publish?org=7');
    expect(find.text('Contul ales nu este al unei organizații.'), findsOneWidget);
  });

  test('same-day events: active ones, by their own day or the last sign-up day', () {
    final events = <Map<String, dynamic>>[
      {'id': 1, 'type': 'petrecere', 'status': 'active', 'event_start_date': '2027-03-05', 'deadline': '2027-03-01'},
      {'id': 2, 'type': 'autodezvoltare', 'status': 'active', 'deadline': '2027-03-05T00:00:00.000Z'},
      {'id': 3, 'type': 'petrecere', 'status': 'archived', 'event_start_date': '2027-03-05'},
      {'id': 4, 'type': 'anunt', 'status': 'active', 'deadline': '2027-03-05'},
      {'id': 5, 'type': 'autodezvoltare', 'is_program': true, 'status': 'active', 'deadline': '2027-03-05'},
    ];
    expect([for (final e in sameDayEvents(events, '2027-03-05')) e['id']], [1, 2]);
    expect(sameDayEvents(events, ''), isEmpty);
  });
}
