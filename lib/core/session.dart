import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api/api.dart';
import 'gamification.dart';
import 'google_identity.dart';

enum Role { student, organization, admin, faculty, partner }

Role? roleOf(String? v) => switch (v) {
      'student' => Role.student,
      'organization' => Role.organization,
      'admin' => Role.admin,
      'faculty_official' => Role.faculty,
      'partner' => Role.partner,
      _ => null,
    };

/// shared/lib/navigation.ts roleHome.
String roleHome(Role? r) => switch (r) {
      Role.student => '/app',
      Role.organization => '/organization',
      Role.admin => '/admin',
      Role.faculty => '/faculty',
      Role.partner => '/partener',
      null => '/',
    };

/// AuthUser of /api/auth/session.
class AuthUser {
  AuthUser(this.raw);
  final Map<String, dynamic> raw;
  int get id => toInt(raw['id']);
  String get email => str(raw['email']);
  String get fullName => str(raw['full_name']);
  String get firstName => str(raw['first_name']);
  Role? get role => roleOf(raw['role']);
  String get roleWire => str(raw['role']);
  bool get isVerified => truthy(raw['is_verified']);
  String? get avatar => [raw['avatar_url'], raw['avatarUrl'], raw['avatar']].map((e) => e?.toString()).firstWhere((e) => e != null && e.isNotEmpty, orElse: () => null);
  bool get orgIsVerified => truthy(raw['orgIsVerified']);
  bool get isVerifiedStudent => truthy(raw['isVerifiedStudent']);
  int? get completion => raw['completionPercentage'] == null ? null : toInt(raw['completionPercentage']);
}

class SessionState {
  const SessionState({this.user, this.loading = true});
  final AuthUser? user;
  final bool loading;
  bool get signedIn => user != null;
}

final sessionProvider = NotifierProvider<SessionNotifier, SessionState>(SessionNotifier.new);

/// AuthContext.tsx: the signed-in user, re-read after login and cleared after logout.
class SessionNotifier extends Notifier<SessionState> {
  int _version = 0;
  @override
  SessionState build() {
    ref.onDispose(() => _retry?.cancel());
    Future.microtask(refresh);
    return const SessionState();
  }

  static const _cachedUserKey = 'cvisor_session_user';
  Timer? _retry;
  int _attempt = 0;

  /// A phone that still holds its tokens is signed in, even when the server cannot be reached at start
  /// (no signal, timeout, 5xx): it must not fall back to the landing page as if logged out.
  bool get _holdsSession => !kIsWeb && (api.tokens.refresh != null || api.tokens.access != null);

  Future<void> refresh() async {
    final v = ++_version;
    _retry?.cancel();
    try {
      final data = asMap(await api.get('/api/auth/session'));
      final u = data['user'];
      if (v != _version) return;
      if (u is! Map && _holdsSession && api.refreshUnreachable) {
        await _unreachable(v);
        return;
      }
      final user = u is Map ? AuthUser(Map<String, dynamic>.from(u)) : null;
      _attempt = 0;
      await _remember(user);
      _set(user);
    } catch (e) {
      if (v != _version) return;
      // Refused (401/403): the session is over. Anything else with tokens kept: the server is out of reach.
      final refused = e is ApiError && (e.status == 401 || e.status == 403);
      if (!refused && _holdsSession) {
        await _unreachable(v);
        return;
      }
      await _remember(null);
      _set(null);
    }
  }

  void _set(AuthUser? user) {
    final changed = state.user?.id != user?.id || state.user?.roleWire != user?.roleWire;
    state = SessionState(user: user, loading: false);
    if (changed) resetCache();
  }

  /// Out of reach: keep the splash for a few quick retries, then open the app as the last signed-in user
  /// and keep retrying in the background.
  Future<void> _unreachable(int v) async {
    _attempt++;
    if (state.user == null) {
      final cached = await _cached();
      if (v != _version) return;
      if (cached != null) {
        // Not waited for: the store works in order, so the screens' reads come after it.
        unawaited(api.offline.own(cached.id));
        state = SessionState(user: cached, loading: false);
      } else if (_attempt >= 4) {
        state = const SessionState(user: null, loading: false);
      }
    }
    final wait = Duration(seconds: _attempt < 4 ? 2 : 15);
    _retry = Timer(wait, () { if (v == _version) refresh(); });
  }

  Future<void> _remember(AuthUser? user) async {
    if (kIsWeb) return;
    unawaited(api.offline.own(user?.id));
    try {
      final prefs = await SharedPreferences.getInstance();
      if (user == null) {
        await prefs.remove(_cachedUserKey);
      } else {
        await prefs.setString(_cachedUserKey, jsonEncode(user.raw));
      }
    } catch (_) {}
  }

  Future<AuthUser?> _cached() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_cachedUserKey);
      if (raw == null) return null;
      final m = jsonDecode(raw);
      return m is Map ? AuthUser(Map<String, dynamic>.from(m)) : null;
    } catch (_) {
      return null;
    }
  }

  /// POST /api/auth/login; a phone keeps the tokens the body carries. Returns the user's role.
  Future<Role?> login(String email, String password, bool rememberMe) async {
    final res = asMap(await api.post('/api/auth/login', {'email': email, 'password': password, 'rememberMe': rememberMe}));
    await api.tokens.save(access: res['token'] as String?, refresh: res['refreshToken'] as String?);
    final user = asMap(res['user'] ?? asMap(res['data'])['user']);
    await refresh();
    return roleOf(user['role']) ?? state.user?.role;
  }

  /// After a sign-in that answers with tokens (verify email, Google): store them and reload.
  Future<void> adopt(Map<String, dynamic> res) async {
    await api.tokens.save(access: res['token'] as String?, refresh: res['refreshToken'] as String?);
    await refresh();
  }

  Future<void> logout() async {
    api.suppressUnauthorized = true;
    try {
      await api.post('/api/auth/logout', kIsWeb ? {} : {'refreshToken': api.tokens.refresh});
    } catch (_) {
    } finally {
      await api.tokens.clear();
      clear();
      await forgetGoogleAccount();
      api.suppressUnauthorized = false;
    }
  }

  void clear() {
    _version++;
    _retry?.cancel();
    _attempt = 0;
    _remember(null);
    state = const SessionState(user: null, loading: false);
    resetCache();
  }
}

// ── SWR-like cache ───────────────────────────────────────────────────────────
// Pages read with `ref.watch(swr('/api/...'))` and refresh with `revalidate(ref, '/api/...')`; the
// value stays while it is re-read, as SWR keeps stale data on screen.

class _Gen extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

final _generation = NotifierProvider<_Gen, int>(_Gen.new);

/// A GET of the API, cached by its key (path plus query string).
final swr = FutureProvider.family<dynamic, String>((ref, key) async {
  _known.add(key);
  ref.watch(_generation);
  return api.get(key);
}, retry: swrRetry);

/// A refusal the server means (not found, not allowed, invalid) does not change by asking again, so the page shows
/// it at once. A lost connection, a timeout, a rate limit or a server fault is retried as Riverpod does by default.
Duration? swrRetry(int retryCount, Object error) {
  final status = error is ApiError ? error.status : null;
  if (status != null && status >= 400 && status < 500 && status != 408 && status != 429) return null;
  return ProviderContainer.defaultRetry(retryCount, error);
}

void revalidate(WidgetRef ref, String key) => ref.invalidate(swr(key));
void revalidateWhere(WidgetRef ref, bool Function(String key) test) {
  for (final k in _known.where(test).toList()) {
    ref.invalidate(swr(k));
  }
}

final _known = <String>{};
DateTime _revalidatedAt = DateTime.fromMillisecondsSinceEpoch(0);

/// SWR's revalidate on mount and on focus: every cached answer is marked stale. Screens on show are re-read now,
/// the others when they are opened again, and both keep the old value on screen meanwhile. Calls within
/// 2 s count once (SWR dedupingInterval).
void revalidateAll() {
  final c = _container;
  final now = DateTime.now();
  if (c == null || now.difference(_revalidatedAt) < const Duration(seconds: 2)) return;
  _revalidatedAt = now;
  for (final k in _known.toList()) {
    // ignore: deprecated_member_use
    if (c.exists(swr(k))) c.invalidate(swr(k));
  }
}
ProviderContainer? _container;
Timer? _awardRefresh;
void bindContainer(ProviderContainer? c) {
  _awardRefresh?.cancel();
  _container = c;
  api.onMutation = c == null ? null : (path, method, data) {
    if (!affectsGamification(path, method, data)) return;
    _awardRefresh?.cancel();
    _awardRefresh = Timer(const Duration(milliseconds: 30), () {
      if (!identical(_container, c)) return;
      for (final k in _known.where(isGamificationCacheKey).toList()) { c.invalidate(swr(k)); }
    });
  };
}

/// Drop every cached response (sign-out), as clearAuth's mutate(() => true) does.
void resetCache() {
  _awardRefresh?.cancel();
  final c = _container;
  if (c == null) return;
  c.read(_generation.notifier).bump();
}

/// Records a key so revalidateWhere can find it.
String key(String path, [Map<String, Object?> q = const {}]) {
  final params = q.entries.where((e) => e.value != null).map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent('${e.value}')}').join('&');
  final k = params.isEmpty ? path : '$path?$params';
  _known.add(k);
  return k;
}

/// useCurrentProfile: the profile summary of the signed-in role, with its completion percentage.
String? profileKey(Role? r) => switch (r) {
      Role.student => key('/api/users/me'),
      Role.organization => key('/api/organizations/users/me'),
      Role.faculty => key('/api/faculty/profile'),
      Role.admin => key('/api/admin/profile'),
      // A reward partner reads /api/partner/me in its shell; it has no profile to complete.
      Role.partner => null,
      null => null,
    };

Map<String, dynamic> profileSummary(Role? r, dynamic data) {
  final m = asMap(data);
  if (r == Role.faculty || r == Role.admin) return asMap(m['profile']);
  return m;
}

const studentCompletionThreshold = 65;
const organizationCompletionThreshold = 60;
