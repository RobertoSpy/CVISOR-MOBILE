import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../environment.dart';
import 'offline.dart';

/// Where the app talks to. On the web build the page is served by tool/serve.mjs, which forwards /api
/// and /uploads to the backend on the same origin (cookies, as on the site). A phone build talks to
/// the backend directly with a bearer token (the backend answers native clients, which send no
/// Origin, with the tokens in the body). Override with --dart-define=API_BASE=… / SITE_BASE=….
abstract final class Env {
  static String get apiBase => AppEnvironment.current.api;

  /// The public site (static files such as /logo-bulb.png, links that open in the browser).
  static String get siteBase => AppEnvironment.current.site.isNotEmpty ? AppEnvironment.current.site : kIsWeb ? Uri.base.origin : '';
  static String get mediaBase => AppEnvironment.current.media;
}

/// shared/lib/media/mediaUrl.ts: the address to load a stored media path from.
String mediaUrl(String? url) {
  final value = url?.trim() ?? '';
  if (value.isEmpty) return '';
  final local = RegExp(
    r'^http://(?:localhost|127\.0\.0\.1|\[::1\])(?::(\d+))?(/.*)$',
    caseSensitive: false,
  ).firstMatch(value);
  if (local != null) {
    final path = local[2]!;
    // localhost:3000 is the site (its public files), anything else on localhost is the API.
    if (path.startsWith('/uploads/') || path.startsWith('/api/')) {
      return '${Env.apiBase}$path';
    }
    return '${Env.siteBase}$path';
  }
  if (RegExp(r'^[a-z][a-z0-9+.-]*:', caseSensitive: false).hasMatch(value)) {
    return value;
  }
  final path = value.startsWith('/') ? value : '/$value';
  if (path.startsWith('/uploads/') || path.startsWith('/api/')) {
    return AppEnvironment.current.uploadedMedia(path);
  }
  return '${Env.siteBase}$path';
}

/// shared/lib/media/mediaUrl.ts `avatarThumbUrl`: every avatar and logo has a 256 px copy on the CDN
/// (/uploads/avatars/thumb/{file}, made at upload), for lists and headers. Elsewhere (the API, local files) the original.
String avatarThumbUrl(String? url) {
  final full = mediaUrl(url);
  final cdn = Env.mediaBase;
  if (cdn.isEmpty || !full.startsWith('$cdn/')) return full;
  return full.replaceFirstMapped(RegExp(r'/uploads/avatars/([^/]+)$'), (m) => '/uploads/avatars/thumb/${m[1]}');
}

/// A failed call: the HTTP status, the message the API gave (extractErrorMessage) and the body.
class ApiError implements Exception {
  ApiError(this.message, {this.status, this.data});
  final String message;
  final int? status;
  final dynamic data;
  String? get code => data is Map
      ? (data['code'] ?? (data['error'] is Map ? data['error']['code'] : null))
            ?.toString()
      : null;
  @override
  String toString() => message;
}

/// Zod's own English messages say nothing without the field they are about.
final _genericIssue = RegExp(r'^(invalid|too (small|big)|expected|required|unrecognized)', caseSensitive: false);

/// The message a person reads after a failed request (errors.ts getErrorMessage): a rejected form lists what to fix,
/// one line per field, in the API's words; the technical field key is shown only beside Zod's generic messages.
String extractErrorMessage(dynamic data) {
  if (data is Map) {
    final errors = data['errors'];
    if (errors is List && errors.isNotEmpty) {
      final lines = <String>{
        for (final e in errors)
          if (e is Map && '${e['message'] ?? ''}'.isNotEmpty)
            e['field'] != null && _genericIssue.hasMatch('${e['message']}') ? '${e['field']}: ${e['message']}' : '${e['message']}',
      };
      if (lines.isNotEmpty) return lines.join('\n');
    }
    if (data['message'] is String && (data['message'] as String).isNotEmpty) {
      return data['message'];
    }
    if (data['error'] is String && (data['error'] as String).isNotEmpty) {
      return data['error'];
    }
    if (data['error'] is Map && data['error']['message'] is String) {
      return data['error']['message'];
    }
  }
  return 'Something went wrong';
}

/// auth.endpoints.ts: these handle their own 401 and never trigger the session-expired redirect.
const _authEndpoints = [
  '/api/auth/login',
  '/api/auth/google/native',
  '/api/auth/register',
  '/api/auth/verify-email',
  '/api/auth/resend-verification',
  '/api/auth/forgot-password',
  '/api/auth/reset-password',
  '/api/auth/me',
  '/api/auth/session',
  '/api/auth/refresh',
  '/api/auth/logout',
];
bool isAuthEndpoint(String path) => _authEndpoints.contains(Uri.parse(path).path);

/// Tokens of a phone build; the web build keeps its httpOnly cookies and stores nothing.
class TokenStore {
  static const _secure = FlutterSecureStorage();
  String _key(String key) => '${AppEnvironment.current.storageScope}.$key';
  String? access, refresh, deviceId;
  /// Dev tools only: the signed marker that lets a switched test account go back to its admin (the browser keeps it in a cookie).
  String? devMarker;

  Future<void> load() async {
    if (kIsWeb) return;
    try {
      access = await _secure.read(key: _key('token'));
      refresh = await _secure.read(key: _key('refresh_token'));
      if (devToolsEnabled) devMarker = await _secure.read(key: _key('dev_imp'));
    } catch (_) {}
    final prefs = await SharedPreferences.getInstance();
    deviceId = prefs.getString(_key('device_id'));
    if (deviceId == null) {
      deviceId = const Uuid().v4();
      await prefs.setString(_key('device_id'), deviceId!);
    }
  }

  Future<void> save({String? access, String? refresh}) async {
    if (kIsWeb) return;
    if (access != null) {
      this.access = access;
      await _secure.write(key: _key('token'), value: access);
    }
    if (refresh != null) {
      this.refresh = refresh;
      await _secure.write(key: _key('refresh_token'), value: refresh);
    }
  }

  /// null forgets it (back on the admin, or signed out).
  Future<void> saveDevMarker(String? marker) async {
    devMarker = marker;
    if (kIsWeb || !devToolsEnabled) return;
    try {
      if (marker == null) {
        await _secure.delete(key: _key('dev_imp'));
      } else {
        await _secure.write(key: _key('dev_imp'), value: marker);
      }
    } catch (_) {}
  }

  Future<void> clear() async {
    access = null;
    refresh = null;
    devMarker = null;
    if (kIsWeb) return;
    try {
      await _secure.delete(key: _key('token'));
      await _secure.delete(key: _key('refresh_token'));
      if (devToolsEnabled) await _secure.delete(key: _key('dev_imp'));
    } catch (_) {}
  }
}

typedef Query = Map<String, Object?>;

/// ApiClient of the web app (shared/lib/api/client.ts): get/post/put/patch/delete and uploads with
/// progress; a 401 outside the auth endpoints ends the session (after one token refresh on a phone).
class Api {
  Api({Dio? client, TokenStore? tokenStore, OfflineStore? offline, bool? keepsOffline})
      : tokens = tokenStore ?? TokenStore(),
        offline = offline ?? OfflineStore(),
        keepsOffline = keepsOffline ?? !kIsWeb,
        _dio = client ?? Dio(BaseOptions(
          baseUrl: Env.apiBase, connectTimeout: const Duration(seconds: 20),
          receiveTimeout: const Duration(seconds: 40), validateStatus: (_) => true,
          responseType: ResponseType.json,
        ));
  // Settable so a test can open the app against a fixture server.
  static Api I = Api();

  final TokenStore tokens;
  final Dio _dio;

  /// A phone shows what was opened before when there is no internet, and refuses to send until there is. The web build has neither.
  final bool keepsOffline;
  final OfflineStore offline;
  late final connection = Connection(_answers);

  Future<bool> _answers() async {
    try {
      await _dio.get('/health', options: Options(connectTimeout: const Duration(seconds: 6), receiveTimeout: const Duration(seconds: 6)));
      return true;
    } catch (_) {
      return false;
    }
  }

  static bool _isLost(DioException e) => switch (e.type) {
    DioExceptionType.connectionError || DioExceptionType.connectionTimeout || DioExceptionType.receiveTimeout || DioExceptionType.sendTimeout => true,
    DioExceptionType.unknown => e.error != null,
    _ => false,
  };

  static String _offlineKey(String path, Query? params) {
    final sorted = [for (final e in (params ?? const {}).entries) if (e.value != null) '${e.key}=${e.value}']..sort();
    return sorted.isEmpty ? path : '$path${path.contains('?') ? '&' : '?'}${sorted.join('&')}';
  }

  /// Called once when a protected call answers 401 (the shell sends the user to /login?redirect=…).
  void Function()? onUnauthorized;

  /// Called after every successful write (useGamificationSync re-reads the score and level).
  void Function(String path, String method, dynamic data)? onMutation;
  bool suppressUnauthorized = false;
  Completer<bool>? _refreshing;

  Future<void> init() => tokens.load();

  Map<String, String> _headers({bool json = true, String? path}) => {
    if (json) 'Content-Type': 'application/json',
    if (!kIsWeb && tokens.access != null)
      'Authorization': 'Bearer ${tokens.access}',
    if (!kIsWeb && tokens.deviceId != null) 'x-device-id': tokens.deviceId!,
    if (!kIsWeb && tokens.devMarker != null) 'x-dev-imp': tokens.devMarker!,
    if (!kIsWeb && tokens.refresh != null &&
        (path == '/api/auth/sessions' || path?.startsWith('/api/auth/sessions/') == true))
      'x-refresh-token': tokens.refresh!,
  };

  Map<String, Object> _params(Query? q) => {
    for (final e in (q ?? const {}).entries)
      if (e.value != null)
        e.key: e.value is bool ? e.value.toString() : e.value!,
  };

  /// The last token refresh failed only because the server could not be reached (no signal, timeout, 5xx),
  /// not because the session was refused: the phone is still signed in.
  bool refreshUnreachable = false;

  Future<bool> _refresh() async {
    if (kIsWeb || tokens.refresh == null) return false;
    if (_refreshing != null) return _refreshing!.future;
    final c = _refreshing = Completer<bool>();
    final credential = tokens.refresh;
    try {
      final r = await _dio.post(
        '/api/auth/refresh',
        data: {},
        options: Options(
          headers: {
            'Content-Type': 'application/json',
            'x-refresh-token': credential!,
            if (tokens.deviceId != null) 'x-device-id': tokens.deviceId!,
          },
        ),
      );
      final ok =
          r.statusCode == 200 && r.data is Map && r.data['token'] is String && tokens.refresh == credential;
      if (ok) await tokens.save(access: r.data['token']);
      refreshUnreachable = !ok && (r.statusCode ?? 0) >= 500;
      c.complete(ok);
    } catch (_) {
      refreshUnreachable = true;
      c.complete(false);
    } finally {
      _refreshing = null;
    }
    return c.future;
  }

  Future<T> _send<T>(
    String method,
    String path, {
    Object? body,
    Query? params,
    bool retried = false,
    void Function(int percent)? onProgress,
    Map<String, String> extraHeaders = const {},
    bool sessionAuth = true,
    ResponseType responseType = ResponseType.json,
  }) async {
    final isForm = body is FormData;
    final saved = keepsOffline && method == 'GET' && sessionAuth && responseType == ResponseType.json && OfflineStore.keeps(path)
        ? _offlineKey(path, params)
        : null;
    if (keepsOffline && connection.value != Link.online) {
      if (saved != null) {
        final before = await offline.read(saved);
        if (before != null) return before as T;
      }
      // Without a network nothing is sent, and the person hears it now, not after a 20 s wait.
      if (method != 'GET' && connection.value == Link.offline) {
        connection.refused.value++;
        throw ApiError(connection.message);
      }
    }
    Response r;
    try {
      r = await _dio.request(
        path,
        data: body,
        queryParameters: _params(params),
        options: Options(
          method: method,
          responseType: responseType,
          headers: {
            ...(sessionAuth
                ? _headers(json: !isForm, path: Uri.parse(path).path)
                : {'Content-Type': 'application/json'}),
            ...extraHeaders,
          },
        ),
        onSendProgress: onProgress == null
            ? null
            : (sent, total) {
                if (total > 0) {
                  onProgress((sent * 100 / total).round().clamp(0, 100));
                }
              },
      );
    } on DioException catch (e) {
      if (!keepsOffline || !_isLost(e)) throw ApiError('Network error', data: e.message);
      await connection.check();
      if (saved != null) {
        final before = await offline.read(saved);
        if (before != null) return before as T;
      }
      throw ApiError(connection.value == Link.online ? 'Network error' : connection.message, data: e.message);
    }
    if (keepsOffline) connection.reached();
    final status = r.statusCode ?? 0;
    if (status >= 200 && status < 300) {
      // Optional session auth returns 200/user:null when a native bearer expires. Browsers can
      // refresh via their cookie; a phone must explicitly exchange its securely stored refresh token.
      if (sessionAuth && !retried && Uri.parse(path).path == '/api/auth/session' &&
          r.data is Map && r.data['user'] == null && await _refresh()) {
        return _send<T>(method, path, body: body, params: params, retried: true,
          onProgress: onProgress, extraHeaders: extraHeaders, sessionAuth: sessionAuth, responseType: responseType);
      }
      if (method != 'GET' && sessionAuth) {
        onMutation?.call(path, method, r.data);
      }
      if (saved != null) unawaited(offline.write(saved, r.data));
      return (responseType == ResponseType.bytes ? Uint8List.fromList((r.data as List<int>?) ?? const []) : r.data) as T;
    }
    if (status == 401 && sessionAuth && !isAuthEndpoint(path)) {
      if (!retried && await _refresh()) {
        return _send<T>(
          method,
          path,
          body: isForm ? body.clone() : body,
          params: params,
          retried: true,
          extraHeaders: extraHeaders,
          sessionAuth: sessionAuth,
          onProgress: onProgress,
          responseType: responseType,
        );
      }
      if (!suppressUnauthorized) onUnauthorized?.call();
    }
    dynamic errorData = r.data;
    if (responseType == ResponseType.bytes && errorData is List<int>) {
      try { errorData = jsonDecode(utf8.decode(errorData)); } catch (_) { errorData = null; }
    }
    throw ApiError(extractErrorMessage(errorData), status: status, data: errorData);
  }

  Future<T> get<T>(String path, [Query? params]) =>
      _send<T>('GET', path, params: params);
  Future<T> post<T>(
    String path, [
    Object? body,
    void Function(int)? onProgress,
  ]) => _send<T>('POST', path, body: body ?? const {}, onProgress: onProgress);
  Future<T> put<T>(String path, [Object? body]) =>
      _send<T>('PUT', path, body: body ?? const {});
  Future<T> patch<T>(String path, [Object? body]) =>
      _send<T>('PATCH', path, body: body ?? const {});
  Future<T> delete<T>(String path, [Object? body]) =>
      _send<T>('DELETE', path, body: body);

  /// Partner links use a separate credential. An invalid scan key must not end the user's session.
  Future<T> partner<T>(
    String method,
    String path,
    String secret, {
    Object? body,
    Query? params,
  }) {
    if (!path.startsWith('/api/partner/')) {
      throw ArgumentError.value(path, 'path');
    }
    return _send<T>(
      method,
      path,
      body: body,
      params: params,
      extraHeaders: {'X-Partner-Key': secret},
      sessionAuth: false,
    );
  }

  /// Raw bytes (a PDF, an export); throws ApiError on failure.
  Future<Uint8List> bytes(String path, [Query? params]) =>
      _send<Uint8List>('GET', path, params: params, responseType: ResponseType.bytes);

  /// The bytes a POST answers with (a generated PDF).
  Future<Uint8List> postBytes(String path, [Object? body]) =>
      _send<Uint8List>('POST', path, body: body ?? const {}, responseType: ResponseType.bytes);

  /// Public portraits can use another media origin; never send account credentials with them.
  Future<Uint8List> publicBytes(String path) =>
      _send<Uint8List>('GET', path, sessionAuth: false, responseType: ResponseType.bytes);
}

/// Shorthand for the shared client.
Api get api => Api.I;

/// A JSON map from an untyped value.
Map<String, dynamic> asMap(dynamic v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Map<String, dynamic>> asList(dynamic v) =>
    v is List ? v.map(asMap).toList() : <Map<String, dynamic>>[];
String str(dynamic v, [String fallback = '']) =>
    v == null ? fallback : v.toString();
int toInt(dynamic v, [int fallback = 0]) =>
    v is num ? v.toInt() : int.tryParse('$v') ?? fallback;
double toDouble(dynamic v, [double fallback = 0]) =>
    v is num ? v.toDouble() : double.tryParse('$v') ?? fallback;
bool truthy(dynamic v) => v == true || v == 1 || v == 'true' || v == '1';
