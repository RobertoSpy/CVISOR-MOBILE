// Opening the app on a phone: a signed-in account lands on its own dashboard, never on the landing page
// (middleware.ts sends a signed-in visitor of "/" to roleHome) — also when the server is out of reach at start.
import 'dart:convert';
import 'dart:typed_data';
import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/registry.dart';
import 'package:cvisor/router.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'fonts.dart';

class _Tokens extends TokenStore {
  @override
  Future<void> save({String? access, String? refresh}) async {
    if (access != null) this.access = access;
    if (refresh != null) this.refresh = refresh;
  }

  @override
  Future<void> clear() async {
    access = null;
    refresh = null;
  }
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handle);
  final Future<ResponseBody> Function(RequestOptions) handle;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? s, Future<void>? c) => handle(o);
  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object? data, [int status = 200]) =>
    ResponseBody.fromString(jsonEncode(data), status, headers: {Headers.contentTypeHeader: ['application/json']});

/// A phone that kept its tokens; `session` answers /api/auth/session (null: the server is unreachable).
Api _phone(Map<String, dynamic>? Function() session) {
  final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid', validateStatus: (_) => true));
  dio.httpClientAdapter = _Adapter((o) async {
    if (o.path == '/api/auth/session') {
      final s = session();
      if (s == null) throw DioException.connectionError(requestOptions: o, reason: 'offline');
      return _json(s);
    }
    if (o.path == '/api/auth/refresh') throw DioException.connectionError(requestOptions: o, reason: 'offline');
    return _json({});
  });
  return Api(client: dio, tokenStore: _Tokens()..access = 'a'..refresh = 'r');
}

/// Runs the real router, session and screens the way main.dart does (animations off), and reports where the app opens.
Future<String> _openApp(WidgetTester tester, {Duration wait = const Duration(seconds: 1), bool allowLanding = false, Future<void> Function()? inspect}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer();
  final router = container.read(routerProvider);
  final seen = <String>[];
  router.routerDelegate.addListener(() => seen.add(router.routerDelegate.currentConfiguration.uri.path));
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(routerConfig: router, builder: (_, child) => TickerMode(enabled: false, child: child!)),
  ));
  for (var t = Duration.zero; t < wait; t += const Duration(milliseconds: 100)) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  if (!allowLanding) expect(seen.where((p) => p == '/'), isEmpty, reason: 'the landing page was shown on the way: $seen');
  final at = router.routerDelegate.currentConfiguration.uri.path;
  await inspect?.call();
  // Close the app: the screens' own timers end with it.
  await tester.pumpWidget(const SizedBox());
  container.dispose();
  await tester.pump(const Duration(minutes: 2));
  return at;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadAppFonts();
    await initializeDateFormatting('ro');
    await initializeDateFormatting('en');
    registerScreens();
    DictNotifier.initial = await loadDict('ro');
  });
  setUp(() => SharedPreferences.setMockInitialValues({}));

  const homes = {'student': '/app', 'organization': '/organization', 'faculty_official': '/faculty', 'admin': '/admin', 'partner': '/partener'};
  for (final MapEntry(key: role, value: home) in homes.entries) {
    testWidgets('signed in as $role: the app opens on $home', (tester) async {
      Api.I = _phone(() => {'user': {'id': 1, 'role': role, 'email': 'x@cvisor.test'}});
      expect(await _openApp(tester), home);
    });
    testWidgets('signed in as $role, no signal at start: still $home (last account kept on the phone)', (tester) async {
      SharedPreferences.setMockInitialValues({
        'cvisor_session_user': jsonEncode({'id': 1, 'role': role, 'email': 'x@cvisor.test'}),
      });
      Api.I = _phone(() => null);
      expect(await _openApp(tester), home);
    });
  }

  for (final MapEntry(key: role, value: tab) in {'student': 'Evenimente', 'admin': 'Utilizatori', 'partner': 'Statistici'}.entries) {
    testWidgets('$role: the bottom bar stays under the keyboard', (tester) async {
      Api.I = _phone(() => {'user': {'id': 1, 'role': role, 'email': 'x@cvisor.test'}});
      await _openApp(tester, inspect: () async {
        expect(find.text(tab), findsWidgets);
        final before = tester.widgetList(find.text(tab)).length;
        tester.view.viewInsets = const FakeViewPadding(bottom: 320);
        await tester.pump();
        expect(tester.widgetList(find.text(tab)).length, before - 1, reason: 'the bar rode up with the keyboard');
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pump();
        expect(tester.widgetList(find.text(tab)).length, before);
      });
    });
  }

  testWidgets('signed out: the landing page', (tester) async {
    Api.I = _phone(() => {'user': null})..tokens.access = null..tokens.refresh = null;
    final at = await _openApp(tester, allowLanding: true);
    expect(at, '/');
  });
}
