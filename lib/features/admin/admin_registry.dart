import 'package:flutter/foundation.dart';
import '../public/events.dart';
import '../routes.dart';
import 'admin_home.dart';
import 'admin_leadership.dart';
import 'admin_misc.dart';
import 'admin_opportunities.dart';
import 'admin_profile.dart';
import 'admin_publish.dart';
import 'admin_reports.dart';
import 'admin_rewards.dart';
import 'admin_season_review.dart';
import 'admin_universities.dart';
import 'admin_users.dart';

/// Routes ported by the admin track.
void registerAdminScreens() {
  screens.addAll({
    '/admin': (s) => const AdminHomeScreen(),
    '/admin/create': (s) => const AdminCreateScreen(),
    '/admin/platform': (s) => const AdminPlatformScreen(),
    '/admin/users': (s) => AdminUsersScreen(key: ValueKey(s.uri.queryParameters['filter']), filter: s.uri.queryParameters['filter']),
    '/admin/users/:id': (s) => AdminUserScreen(id: s.pathParameters['id']!),
    '/admin/users/:id/profile': (s) => AdminOrganizationProfileScreen(id: s.pathParameters['id']!),
    '/admin/reports': (s) => const AdminReportsScreen(),
    '/admin/universities': (s) => const AdminUniversitiesScreen(),
    '/admin/leadership': (s) => const AdminLeadershipScreen(),
    '/admin/leadership/:id': (s) => AdminSeasonReviewScreen(id: s.pathParameters['id']!),
    '/admin/opportunities': (s) => AdminOpportunitiesScreen(publisher: s.uri.queryParameters['publisher']),
    '/admin/opportunities/:id': (s) => PublicOpportunityScreen(id: s.pathParameters['id']!, backHref: '/admin/opportunities', inAdminShell: true),
    '/admin/rewards': (s) => const AdminRewardsScreen(),
    '/admin/profile': (s) => const AdminProfileScreen(),
    '/admin/publish': (s) => AdminPublishScreen(key: ValueKey('${s.uri.queryParameters['id']}|${s.uri.queryParameters['org']}|${s.uri.queryParameters['type']}'),
        editId: s.uri.queryParameters['id'], orgId: s.uri.queryParameters['org'], type: s.uri.queryParameters['type']),
  });
}
