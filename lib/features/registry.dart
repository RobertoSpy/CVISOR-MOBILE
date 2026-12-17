import 'common/notifications.dart';
import 'student/student_more_registry.dart';
import 'organization/organization_registry.dart';
import 'faculty/faculty_registry.dart';
import 'admin/admin_registry.dart';
import 'settings/settings_registry.dart';
import 'public/public_registry.dart';
import 'organization/organization_more_registry.dart';
import 'public/public_more_registry.dart';
import 'registry/reg_screens.dart';
import 'routes.dart';
import 'partner/partner_registry.dart';
import 'student/applications.dart';
import 'student/credits.dart';
import 'student/cv.dart';
import 'student/event_detail.dart';
import 'student/events.dart';
import 'student/home.dart';
import 'student/profile.dart';
import 'student/rewards.dart';
import 'student/student_misc.dart';

/// Hooks every ported screen to its route.
void registerScreens() {
  screens.addAll({
    '/app': (s) => const StudentHomeScreen(),
    '/app/cv': (s) => const StudentCvScreen(),
    '/app/profile': (s) => StudentProfileScreen(section: s.uri.queryParameters['section']),
    '/app/applications': (s) =>
        StudentApplicationsScreen(tab: s.uri.queryParameters['tab'], applicationId: s.uri.queryParameters['applicationId']),
    '/app/opportunities/:id': (s) => StudentEventScreen(
      id: s.pathParameters['id']!,
      source: s.uri.queryParameters['source'],
    ),
    '/app/opportunities': (s) =>
        StudentEventsScreen(view: s.uri.queryParameters['view'] ?? ''),
    '/app/notifications': (s) =>
        const NotificationsScreen(backHref: '/app', student: true),
    '/organization/notifications': (s) =>
        const NotificationsScreen(backHref: '/organization'),
    '/faculty/notifications': (s) =>
        const NotificationsScreen(backHref: '/faculty'),
    '/app/checkin': (s) => const StudentCheckinScreen(),
    '/app/sedinte': (s) => const StudentMeetingsScreen(),
    '/app/discovery': (s) => const StudentDiscoveryScreen(),
    '/app/invite': (s) => const StudentInviteScreen(),
    '/app/credits': (s) => StudentCreditsScreen(tab: s.uri.queryParameters['tab'], fragment: s.uri.fragment),
    '/app/credits/castiga': (s) => const EarnCreditsScreen(),
    '/app/credits/cum': (s) => const CreditStoriesScreen(),
    '/app/partners/:id': (s) =>
        StudentPartnerScreen(id: s.pathParameters['id']!),
    '/app/validate/:oppId/:code': (s) => StudentValidateScreen(
      oppId: s.pathParameters['oppId']!,
      code: s.pathParameters['code']!,
    ),
  });
  registerStudentMoreScreens();
  registerOrganizationScreens();
  registerFacultyScreens();
  registerAdminScreens();
  registerSettingsScreens();
  registerPublicScreens();
  registerOrganizationMoreScreens();
  registerPublicMoreScreens();
  registerRegistryScreens();
  registerPartnerScreens();
}
