import 'dart:convert';
import 'dart:io';

import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/api/offline.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/core/ui/connection_strip.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Server implements HttpClientAdapter {
  bool up = true;
  final asked = <String>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    asked.add('${options.method} ${options.uri.path}');
    if (!up) throw DioException.connectionError(requestOptions: options, reason: 'no route');
    return ResponseBody.fromString(jsonEncode({'path': options.uri.toString()}), 200, headers: {'content-type': ['application/json']});
  }
  @override
  void close({bool force = false}) {}
}

/// Fails while [fail] says so, then answers.
class _Once implements HttpClientAdapter {
  _Once(this.fail);
  final bool Function() fail;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async {
    if (fail()) throw DioException.connectionError(requestOptions: options, reason: 'cut');
    return ResponseBody.fromString('{}', 200, headers: {'content-type': ['application/json']});
  }
  @override
  void close({bool force = false}) {}
}

void main() {
  late Directory folder;
  late _Server server;
  late Api client;

  Future<void> open({int maxBytes = 2 * 1024 * 1024}) async {
    client = Api(
      client: Dio(BaseOptions(baseUrl: 'https://api.test', validateStatus: (_) => true))..httpClientAdapter = server,
      offline: OfflineStore(folder: () async => folder, maxBytes: maxBytes), keepsOffline: true,
    );
    await client.offline.own(7);
  }

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('cvisor_offline');
    server = _Server();
    await open();
  });
  tearDown(() async {
    client.connection.dispose();
    await folder.delete(recursive: true);
  });

  test('a page opened before opens again without internet, one never opened does not', () async {
    final seen = await client.get<dynamic>('/api/students/opportunities', {'page': 1, 'type': 'anunt'});
    server.up = false;
    expect(await client.get<dynamic>('/api/students/opportunities', {'type': 'anunt', 'page': 1}), seen);
    expect(client.connection.value, Link.unreachable);
    await expectLater(client.get<dynamic>('/api/students/opportunities', {'page': 2}), throwsA(isA<ApiError>().having((e) => e.message, 'message', contains('conecta'))));
  });

  test('without a network nothing is sent, and the person is told at once', () async {
    client.connection.network(false);
    server.asked.clear();
    await expectLater(client.post<dynamic>('/api/applications', {'id': 1}), throwsA(isA<ApiError>().having((e) => e.message, 'message', contains('internet'))));
    expect(server.asked, isEmpty);
    expect(client.connection.refused.value, 1);
  });

  test('the connection comes back by itself', () async {
    server.up = false;
    client.connection.network(false);
    expect(client.connection.value, Link.offline);
    server.up = true;
    client.connection.network(true);
    await client.connection.check();
    expect(client.connection.value, Link.online);
    expect(await client.post<dynamic>('/api/applications', {'id': 1}), isNotNull);
  });

  test('it sees by itself that the phone lost its network, and that it is back', () async {
    var network = true;
    final link = Connection(() async => true, hasNetwork: () async => network);
    addTearDown(link.dispose);
    await link.look();
    expect(link.value, Link.online);
    network = false;
    await link.look();
    expect(link.value, Link.offline);
    network = true;
    await link.look();
    await link.check();
    expect(link.value, Link.online);
  });

  test('one failed answer while the server is fine raises nothing', () async {
    var first = true;
    final flaky = Api(
      client: Dio(BaseOptions(baseUrl: 'https://api.test', validateStatus: (_) => true))..httpClientAdapter = _Once(() {
        final fail = first;
        first = false;
        return fail;
      }),
      offline: OfflineStore(folder: () async => folder), keepsOffline: true,
    );
    addTearDown(flaky.connection.dispose);
    await expectLater(flaky.get<dynamic>('/api/users/me'), throwsA(isA<ApiError>()));
    expect(flaky.connection.value, Link.online);
  });

  test('other people, contracts, codes and sessions are never kept', () async {
    for (final path in [
      '/api/admin/users', '/api/volunteers/org', '/api/organizations/opportunities/4/participants', '/api/organizations/opportunities/4/confirmation-roster',
      '/api/registry/me/identity', '/api/volunteer-contracts/org', '/api/cv/checkin-pass', '/api/cv/generate-code/4', '/api/auth/session', '/api/users/privacy/export',
      '/api/partner/report', '/api/faculty/opportunities/4/participants',
    ]) {
      expect(OfflineStore.keeps(path), isFalse, reason: path);
    }
    for (final path in ['/api/users/me', '/api/students/opportunities/12', '/api/applications?page=1', '/api/cv/me', '/api/notifications', '/api/map/pins']) {
      expect(OfflineStore.keeps(path), isTrue, reason: path);
    }
  });

  test('signing out, or another account, erases what was kept', () async {
    await client.get<dynamic>('/api/users/me');
    expect(await client.offline.read('/api/users/me'), isNotNull);
    await client.offline.own(8);
    expect(await client.offline.read('/api/users/me'), isNull);
    await client.get<dynamic>('/api/users/me');
    await client.offline.own(null);
    expect(await Directory('${folder.path}/offline').exists(), isFalse);
  });

  test('the same account finds its pages after the app was closed', () async {
    await client.get<dynamic>('/api/users/me');
    await client.offline.read('/api/users/me');
    client.connection.dispose();
    await open();
    expect(await client.offline.read('/api/users/me'), isNotNull);
  });

  test('the folder never grows past its limit: the oldest pages leave', () async {
    final store = OfflineStore(folder: () async => folder, maxBytes: 32 * 1024);
    await store.own(7);
    final noise = List.generate(400, (i) => '${i * 7919 % 1000003}');
    for (var i = 0; i < 60; i++) {
      await store.write('/api/students/opportunities/$i', {'i': i, 'noise': noise.map((n) => '$n$i').join()});
    }
    var total = 0;
    await for (final f in Directory('${folder.path}/offline').list()) { total += await (f as File).length(); }
    expect(total, lessThan(32 * 1024 + 8));
    expect(await store.read('/api/students/opportunities/59'), isNotNull);
    expect(await store.read('/api/students/opportunities/0'), isNull);
  });

  for (final reduced in [false, true]) {
    testWidgets('the strip shows without internet, shakes at a refused action and says when it is back${reduced ? ' (phone with animations off)' : ''}', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = FakeAccessibilityFeatures(disableAnimations: reduced);
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      DictNotifier.initial = Dict('ro', const {}, const {});
      Api.I = client;
      addTearDown(() => Api.I = Api());
      await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: ConnectionStrip(child: Scaffold(body: Text('ecran'))))));
      expect(find.byKey(const Key('connection-strip')), findsNothing);

      client.connection.network(false);
      await tester.pumpAndSettle();
      expect(find.text('Nu ai internet. Vezi ce ai deschis ultima dată.'), findsOneWidget);
      expect(find.text('ecran'), findsOneWidget);
      expect(tester.takeException(), isNull);

      client.connection.refused.value++;
      await tester.pumpAndSettle();

      client.connection.reached();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Ai din nou internet'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('connection-strip')), findsNothing);
    });
  }
}
