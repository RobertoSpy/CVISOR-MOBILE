import 'core/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'core/api/api.dart';
import 'core/session.dart';
import 'core/i18n.dart';
import 'core/link_routes.dart';
import 'core/theme/tokens.dart';
import 'core/ui/overlays.dart';
import 'features/auth/auth_screens.dart';
import 'features/public/landing.dart';
import 'features/pending.dart';
import 'features/routes.dart';
import 'features/shells.dart';

/// Paths of the signed-in areas; everything else is public.
bool isAppPath(String p) => ['/app', '/organization', '/faculty', '/admin', '/partener', '/settings'].any((r) => p == r || p.startsWith('$r/'));
const _authPaths = {'/login', '/register', '/register/cont', '/forgot-password'};

class _SessionListenable extends ChangeNotifier {
  void ping() => notifyListeners();
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = _SessionListenable();
  ref.listen(sessionProvider, (a, b) {
    if (a?.loading != b.loading || a?.user?.id != b.user?.id || a?.user?.roleWire != b.user?.roleWire) listenable.ping();
  });
  late final GoRouter router;

  api.onUnauthorized = () {
    final here = router.state.uri.toString();
    ref.read(sessionProvider.notifier).clear();
    api.tokens.clear();
    if (!_authPaths.contains(router.state.uri.path)) router.go('/login?redirect=${Uri.encodeQueryComponent(here)}');
  };

  router = AppRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: listenable,
    redirect: (context, state) {
      final canonical = normalizeAppLink(state.uri);
      if (canonical.path != state.uri.path) {
        final locale = state.uri.pathSegments.firstOrNull;
        if (locale == 'ro' || locale == 'en') { Future.microtask(() => ref.read(dictProvider.notifier).setLocale(locale!)); }
        return canonical.toString();
      }
      final s = ref.read(sessionProvider);
      final path = state.uri.path;
      if (s.loading) return path == '/splash' ? null : '/splash?to=${Uri.encodeQueryComponent(state.uri.toString())}';
      if (path == '/splash') {
        final to = state.uri.queryParameters['to'];
        return to == null || to == '/splash' ? '/' : to;
      }
      final user = s.user;
      if (isAppPath(path)) {
        if (user == null) return '/login?redirect=${Uri.encodeQueryComponent(state.uri.toString())}';
        final home = roleHome(user.role);
        for (final r in Role.values) {
          final h = roleHome(r);
          if ((path == h || path.startsWith('$h/')) && r != user.role) return home;
        }
      }
      // middleware.ts:135-137 + redirectByRole: a signed-in user on /login, /register* or /forgot-password
      // goes to a safe ?redirect, else to the role's home (except /forgot-password?from=settings).
      final forgotFromSettings = path == '/forgot-password' && state.uri.queryParameters['from'] == 'settings';
      if (user != null && !forgotFromSettings && (path == '/login' || path == '/forgot-password' || path == '/register' || path.startsWith('/register/'))) {
        return safeRedirect(state.uri.queryParameters['redirect'], user.role) ?? roleHome(user.role);
      }
      // middleware.ts: the home page sends a signed-in user straight to their dashboard (also on app start).
      if (user != null && path == '/') return roleHome(user.role);
      return null;
    },
    routes: [
      GoRoute(path: '/', builder: (_, _) => const LandingScreen()),
      GoRoute(path: '/splash', builder: (_, _) => const _Splash()),
      GoRoute(path: '/login', pageBuilder: (c, s) => _slide(s, LoginScreen(redirect: s.uri.queryParameters['redirect'], error: s.uri.queryParameters['error']))),
      GoRoute(path: '/register', pageBuilder: (c, s) => _slide(s, RegisterChoiceScreen(ref: s.uri.queryParameters['ref'], redirect: s.uri.queryParameters['redirect']))),
      GoRoute(path: '/register/cont', pageBuilder: (c, s) => _slide(s, RegisterAccountScreen(ref: s.uri.queryParameters['ref'], redirect: s.uri.queryParameters['redirect'], email: s.uri.queryParameters['email']))),
      GoRoute(path: '/register/verify', pageBuilder: (c, s) => _slide(s, VerifyEmailScreen(email: s.uri.queryParameters['email'], flow: s.uri.queryParameters['flow'], redirect: s.uri.queryParameters['redirect']))),
      GoRoute(path: '/forgot-password', pageBuilder: (c, s) => _slide(s, ForgotPasswordScreen(from: s.uri.queryParameters['from'], email: s.uri.queryParameters['email']))),
      GoRoute(path: '/change-password', redirect: (_, _) => '/settings/change-password'),
      ...publicRoutes(),
      ShellRoute(
        builder: (context, state, child) => RoleShell(path: state.uri.path, child: child),
        routes: appRoutes(),
      ),
    ],
    errorBuilder: (context, state) => Scaffold(backgroundColor: Pa.ground, body: SafeArea(child: PendingScreen(state.uri.toString()))),
  );
  // A move to another screen re-reads what was cached for it (SWR revalidate on mount).
  var at = '';
  router.routerDelegate.addListener(() {
    final matches = router.routerDelegate.currentConfiguration;
    if (matches.isEmpty) return;
    final now = matches.last.matchedLocation;
    if (now == at) return;
    if (at.isNotEmpty && at != '/splash') Future.microtask(revalidateAll);
    at = now;
  });
  return router;
});

Page<void> _slide(GoRouterState s, Widget child) => CupertinoPage(key: s.pageKey, child: child);

/// While the session is checked: the bulb on the ground.
class _Splash extends StatelessWidget {
  const _Splash();
  @override
  Widget build(BuildContext context) => const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: SizedBox(width: 96, height: 152, child: Image(image: AssetImage('assets/images/logo-bulb.png'), fit: BoxFit.contain))),
      );
}
