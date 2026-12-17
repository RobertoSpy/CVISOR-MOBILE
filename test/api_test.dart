import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:cvisor/core/api/api.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryTokens extends TokenStore {
  @override
  Future<void> save({String? access, String? refresh}) async {
    if (access != null) this.access = access;
    if (refresh != null) this.refresh = refresh;
  }
}

class FixtureAdapter implements HttpClientAdapter {
  FixtureAdapter(this.handle);
  final Future<ResponseBody> Function(RequestOptions, List<int>) handle;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final bytes = <int>[];
    if (requestStream != null) { await for (final chunk in requestStream) { bytes.addAll(chunk); } }
    return handle(options, bytes);
  }
  @override
  void close({bool force = false}) {}
}
ResponseBody jsonResponse(Object? data, [int status = 200]) => ResponseBody.fromString(jsonEncode(data), status,
  headers: {Headers.contentTypeHeader: ['application/json']});

Api client(Future<ResponseBody> Function(RequestOptions, List<int>) respond) {
  final dio = Dio(BaseOptions(baseUrl: 'https://fixture.invalid', validateStatus: (_) => true));
  dio.httpClientAdapter = FixtureAdapter(respond);
  return Api(client: dio, tokenStore: MemoryTokens()..access = 'expired'..refresh = 'valid-refresh');
}

void main() {
  test('public export portraits never receive bearer or refresh credentials', () async {
    final api = client((request, _) async {
      expect(request.path, 'https://media.example.test/avatar.png');
      expect(request.headers['Authorization'], isNull);
      expect(request.headers['x-refresh-token'], isNull);
      return ResponseBody.fromBytes([1, 2, 3], 200);
    });
    expect(await api.publicBytes('https://media.example.test/avatar.png'), [1, 2, 3]);
  });
  test('protected session management is not confused with the public session probe', () {
    expect(isAuthEndpoint('/api/auth/session?check=1'), true);
    expect(isAuthEndpoint('/api/auth/google/native'), true);
    expect(isAuthEndpoint('/api/auth/sessions'), false);
    expect(isAuthEndpoint('/api/auth/sessions/logout-other-devices'), false);
  });
  test('native session restores the user after optional auth returns 200 with no user', () async {
    var refreshes = 0, reads = 0;
    final api = client((request, _) async {
      if (request.path == '/api/auth/refresh') {
        refreshes++;
        expect(request.headers['x-refresh-token'], 'valid-refresh');
        return jsonResponse({'token': 'renewed'});
      }
      reads++;
      return jsonResponse({'user': request.headers['Authorization'] == 'Bearer renewed' ? {'id': 7, 'role': 'student'} : null});
    });
    expect(asMap(asMap(await api.get('/api/auth/session'))['user'])['id'], 7);
    expect([refreshes, reads], [1, 2]);
  });

  test('an expired upload is retried with fresh multipart streams, MIME and progress', () async {
    final bodies = <List<int>>[];
    var refreshes = 0, notifications = 0, unauthorized = 0;
    final api = client((request, bytes) async {
      if (request.path == '/api/auth/refresh') { refreshes++; return jsonResponse({'token': 'renewed'}); }
      bodies.add(bytes);
      return request.headers['Authorization'] == 'Bearer renewed'
          ? jsonResponse({'url': '/uploads/test.png'}) : jsonResponse({'message': 'Expired'}, 401);
    });
    api.onUnauthorized = () => unauthorized++;
    api.onMutation = (_, _, _) => notifications++;
    final form = FormData.fromMap({'category': 'avatar', 'file': MultipartFile.fromBytes([1, 2, 3], filename: 'test.png', contentType: DioMediaType.parse('image/png'))});
    final response = asMap(await api.post('/api/upload', form));
    expect(response['url'], '/uploads/test.png');
    expect([bodies.length, refreshes, notifications, unauthorized], [2, 1, 1, 0]);
    for (final body in bodies) { expect(utf8.decode(body, allowMalformed: true), contains('image/png')); expect(body, containsAllInOrder([1, 2, 3])); }
  });

  test('PDF downloads refresh native auth and keep the actual file bytes', () async {
    final pdf = utf8.encode('%PDF-1.4\nfixture');
    final api = client((request, _) async {
      if (request.path == '/api/auth/refresh') return jsonResponse({'token': 'renewed'});
      return request.headers['Authorization'] == 'Bearer renewed'
          ? ResponseBody.fromBytes(pdf, 200, headers: {Headers.contentTypeHeader: ['application/pdf']})
          : jsonResponse({'message': 'Expired'}, 401);
    });
    expect(await api.bytes('/api/contracts/1/pdf'), pdf);
  });

  test('a failed refresh ends protected auth once, but partner keys cannot end the session', () async {
    var failures = 0, refreshes = 0;
    final api = client((request, _) async {
      if (request.path == '/api/auth/refresh') refreshes++;
      return jsonResponse({'message': 'Invalid credential'}, 401);
    });
    api.onUnauthorized = () => failures++;
    await expectLater(api.get('/api/users/me'), throwsA(isA<ApiError>()));
    expect([failures, refreshes], [1, 1]);
    await expectLater(api.partner('GET', '/api/partner/me', 'bad-key'), throwsA(isA<ApiError>()));
    expect([failures, refreshes], [1, 1]);
  });

  test('concurrent expired requests share a single token exchange', () async {
    var refreshes = 0;
    final api = client((request, _) async {
      if (request.path == '/api/auth/refresh') { refreshes++; await Future<void>.delayed(const Duration(milliseconds: 20)); return jsonResponse({'token': 'renewed'}); }
      return request.headers['Authorization'] == 'Bearer renewed' ? jsonResponse({'ok': true}) : jsonResponse({}, 401);
    });
    final responses = await Future.wait([api.get('/api/users/me'), api.get('/api/students/points')]);
    expect(responses.every((v) => asMap(v)['ok'] == true), true);
    expect(refreshes, 1);
  });

  test('native session management identifies the current refresh session without sending it to other endpoints', () async {
    final headers = <String, dynamic>{};
    final api = client((request, _) async { headers[request.path] = request.headers['x-refresh-token']; return jsonResponse({}); });
    await api.get('/api/auth/sessions');
    await api.post('/api/auth/sessions/logout-other-devices');
    await api.get('/api/users/me');
    await api.partner('GET', '/api/partner/me', 'scan');
    expect(headers['/api/auth/sessions'], 'valid-refresh');
    expect(headers['/api/auth/sessions/logout-other-devices'], 'valid-refresh');
    expect(headers['/api/users/me'], isNull);
    expect(headers['/api/partner/me'], isNull);
  });

  test('a token exchange that finishes after logout cannot restore the cleared credentials', () async {
    late Api api;
    api = client((request, _) async {
      if (request.path == '/api/auth/refresh') {
        api.tokens.access = null;
        api.tokens.refresh = null;
        return jsonResponse({'token': 'stale-response'});
      }
      return jsonResponse({}, 401);
    });
    await expectLater(api.get('/api/users/me'), throwsA(isA<ApiError>()));
    expect(api.tokens.access, isNull);
    expect(api.tokens.refresh, isNull);
  });
}
