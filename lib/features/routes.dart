import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';
import '../core/app_router.dart';
import '../core/theme/tokens.dart';
import '../core/ui/motion.dart';
import 'pending.dart';

// Every page of frontend/src/app, one route each. Tab screens slide by direction (a later tab from the
// right); the screens reached from them slide in from the right.

typedef ScreenBuilder = Widget Function(GoRouterState s);

const _tabs = {
  '/app', '/app/opportunities', '/app/applications', '/app/cv', '/app/profile',
  '/organization', '/organization/opportunities', '/organization/students', '/organization/registru-voluntari', '/organization/profile',
  '/faculty', '/faculty/posts', '/faculty/leaderboard', '/faculty/profile',
  '/admin', '/admin/users', '/admin/create', '/admin/reports', '/admin/platform',
  '/partener', '/partener/statistici', '/partener/scaneaza', '/partener/raport', '/partener/cont',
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
        final child = ColoredBox(color: Pa.ground, child: RepeatNudge(path: path, child: b != null ? b(s) : PendingScreen(s.uri.toString())));
        // Rule 9: a later tab slides in from the right, an earlier one from the left; pushed screens slide in from
        // the right and go back to the left (CupertinoPage).
        if (_tabs.contains(path)) return directionalPage(key: s.pageKey, child: child, forward: _tabForward(path));
        return CupertinoPage(key: s.pageKey, child: child);
      },
    );

final _tabOrder = _tabs.toList();
String? _lastTab;
bool _lastForward = true;

/// Whether [path] comes after the previous tab of the same bar. Rebuilding the same tab keeps the last direction.
bool _tabForward(String path) {
  final last = _lastTab;
  if (last != null && last != path && _bar(last) == _bar(path)) _lastForward = _tabOrder.indexOf(path) > _tabOrder.indexOf(last);
  _lastTab = path;
  return _lastForward;
}

String _bar(String path) => path.split('/').where((p) => p.isNotEmpty).firstOrNull ?? '';

const appPaths = [
  // student
  '/app', '/app/activitate', '/app/applications', '/app/checkin', '/app/contracte', '/app/cotizatie', '/app/credits', '/app/credits/castiga', '/app/credits/cum', '/app/cv', '/app/cv/preview',
  '/app/discovery', '/app/echipa', '/app/harta', '/app/invite', '/app/notifications', '/app/opportunities', '/app/opportunities/:id', '/app/organizations',
  '/app/organizations/:id', '/app/parcurs', '/app/partners/:id', '/app/profile', '/app/rewards', '/app/sedinte', '/app/validate/:oppId/:code',
  // organization
  '/organization', '/organization/applications', '/organization/distinctii', '/organization/explore', '/organization/explore/:id', '/organization/notifications',
  '/organization/opportunities', '/organization/opportunities/:id', '/organization/opportunities/:id/confirmare',
  '/organization/opportunities/:id/participants', '/organization/profile', '/organization/profile/edit', '/organization/raport',
  '/organization/invitations', '/organization/registru-voluntari', '/organization/sezon', '/organization/students', '/organization/students/:id',
  // faculty
  '/faculty', '/faculty/badges', '/faculty/leaderboard', '/faculty/notifications', '/faculty/organizations', '/faculty/posts',
  '/faculty/posts/:id', '/faculty/posts/:id/confirmare', '/faculty/profile',
  // admin
  '/admin', '/admin/create', '/admin/leadership', '/admin/leadership/:id', '/admin/opportunities', '/admin/opportunities/:id', '/admin/platform', '/admin/profile', '/admin/publish',
  '/admin/reports', '/admin/rewards', '/admin/universities', '/admin/users', '/admin/users/:id', '/admin/users/:id/profile',
  // partner
  '/partener', '/partener/cont', '/partener/cont/oferta', '/partener/raport', '/partener/scaneaza', '/partener/statistici',
  // settings (every role)
  '/settings', '/settings/change-password', '/settings/cookies', '/settings/export', '/settings/sessions', '/settings/terms',
];

const publicPaths = [
  '/about', '/certificat-voluntariat/:uuid', '/contact', '/cookies', '/cv/:slug', '/evenimente', '/evenimente/:oras', '/faculty-public/:ref',
  '/gdpr', '/oportunitati/:id', '/organizatii/:id', '/parteneri', '/studies', '/termeni', '/universitati', '/universitati/:domain',
  '/document/:uuid', '/verify/:uuid', '/voluntariat', '/voluntariat/:oras',
];

List<RouteBase> appRoutes() => [for (final p in appPaths) _route(p)];
List<RouteBase> publicRoutes() => [for (final p in publicPaths) _route(p)];
