import '../routes.dart';
import 'faculty_badges.dart';
import 'faculty_confirm.dart';
import 'faculty_home.dart';
import 'faculty_leaderboard.dart';
import 'faculty_organizations.dart';
import 'faculty_post.dart';
import 'faculty_posts.dart';
import 'faculty_profile.dart';

/// Routes ported by the faculty track.
void registerFacultyScreens() {
  screens.addAll({
    '/faculty': (s) => const FacultyHomeScreen(),
    '/faculty/badges': (s) => const FacultyBadgesScreen(),
    '/faculty/leaderboard': (s) => FacultyLeaderboardScreen(tab: s.uri.queryParameters['tab']),
    '/faculty/organizations': (s) => const FacultyOrganizationsScreen(),
    '/faculty/posts': (s) => FacultyPostsScreen(openNew: s.uri.queryParameters['new'] == '1', edit: s.uri.queryParameters['edit']),
    '/faculty/posts/:id': (s) => FacultyPostScreen(id: s.pathParameters['id']!),
    '/faculty/posts/:id/confirmare': (s) => FacultyConfirmScreen(id: s.pathParameters['id']!),
    '/faculty/profile': (s) => const FacultyProfileScreen(),
  });
}
