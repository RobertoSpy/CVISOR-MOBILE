import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import '../core/theme/tokens.dart';
import 'pending.dart';

// Every page of frontend/src/app, one route each. Tab screens switch without a transition; the
// screens reached from them slide in.

typedef ScreenBuilder = Widget Function(GoRouterState s);

const _tabs = {
  '/app', '/app/opportunities', '/app/applications', '/app/cv', '/app/profile',
  '/organization', '/organization/opportunities', '/organization/students', '/organization/profile',
  '/faculty', '/faculty/posts', '/faculty/leaderboard', '/faculty/profile',
  '/admin', '/admin/users', '/admin/create', '/admin/reports', '/admin/platform',
};

/// Screens registered by the feature files (see register* in each).
final Map<String, ScreenBuilder> screens = {};

/// Pages of the web app that only send the visitor on (Next's redirect()).
const _redirects = {
  '/voluntariat': '/evenimente',
  '/app/rewards': '/app/credits',
  '/app/organizations': '/app/opportunities?view=orgs',
};

GoRoute _route(String path) => GoRoute(
      path: path,
      redirect: _redirects.containsKey(path) ? (_, _) => _redirects[path] : null,
      pageBuilder: (context, s) {
        final b = screens[path];
        final child = ColoredBox(color: Pa.ground, child: b != null ? b(s) : PendingScreen(s.uri.toString()));
        return _tabs.contains(path) ? NoTransitionPage(key: s.pageKey, child: child) : CupertinoPage(key: s.pageKey, child: child);
      },
    );

const appPaths = [
  // student
  '/app', '/app/activitate', '/app/applications', '/app/checkin', '/app/contracte', '/app/cotizatie', '/app/credits', '/app/credits/cum', '/app/cv', '/app/cv/preview',
  '/app/discovery', '/app/echipa', '/app/invite', '/app/notifications', '/app/opportunities', '/app/opportunities/:id', '/app/organizations',
  '/app/organizations/:id', '/app/parcurs', '/app/partners/:id', '/app/profile', '/app/rewards', '/app/sedinte', '/app/validate/:oppId/:code',
  // organization
  '/organization', '/organization/applications', '/organization/explore', '/organization/explore/:id', '/organization/notifications',
  '/organization/opportunities', '/organization/opportunities/:id', '/organization/opportunities/:id/confirmare',
  '/organization/opportunities/:id/participants', '/organization/profile', '/organization/profile/edit', '/organization/raport',
  '/organization/registru-voluntari', '/organization/sezon', '/organization/students', '/organization/students/:id',
  // faculty
  '/faculty', '/faculty/badges', '/faculty/leaderboard', '/faculty/notifications', '/faculty/organizations', '/faculty/posts',
  '/faculty/posts/:id', '/faculty/posts/:id/confirmare', '/faculty/profile',
  // admin
  '/admin', '/admin/create', '/admin/leadership', '/admin/opportunities', '/admin/opportunities/:id', '/admin/platform', '/admin/profile', '/admin/publish',
  '/admin/reports', '/admin/rewards', '/admin/universities', '/admin/users', '/admin/users/:id', '/admin/users/:id/profile',
  // settings (every role)
  '/settings', '/settings/change-password', '/settings/cookies', '/settings/export', '/settings/sessions', '/settings/terms',
];

const publicPaths = [
  '/about', '/certificat-voluntariat/:uuid', '/contact', '/cookies', '/cv/:slug', '/evenimente', '/evenimente/:oras', '/faculty-public/:ref',
  '/gdpr', '/oportunitati/:id', '/organizatii/:id', '/parteneri', '/studies', '/termeni', '/universitati', '/universitati/:domain',
  '/document/:uuid', '/verify/:uuid', '/voluntariat', '/voluntariat/:oras', '/partener',
];

List<RouteBase> appRoutes() => [for (final p in appPaths) _route(p)];
List<RouteBase> publicRoutes() => [for (final p in publicPaths) _route(p)];
