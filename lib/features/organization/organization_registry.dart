import '../routes.dart';
import 'org_a_common.dart';
import 'org_a_confirm.dart';
import 'org_a_event.dart';
import 'org_a_events.dart';
import 'org_a_explore.dart';
import 'org_a_home.dart';

/// Routes ported by the organization track.
void registerOrganizationScreens() {
  screens.addAll({
    '/organization': (s) => const OrgHomeScreen(),
    '/organization/applications': (s) => const OaRedirect(to: '/organization/opportunities'),
    '/organization/explore': (s) => const OaRedirect(to: '/organization/opportunities?view=explore'),
    '/organization/explore/:id': (s) => OrgExploreEventScreen(id: s.pathParameters['id']!),
    '/organization/opportunities': (s) => OrgEventsScreen(
          view: s.uri.queryParameters['view'], wantsNew: s.uri.queryParameters['new'] == '1', wantsMeeting: s.uri.queryParameters['new'] == 'sedinta', editId: s.uri.queryParameters['edit']),
    '/organization/opportunities/:id': (s) => OrgEventScreen(id: s.pathParameters['id']!, presence: s.uri.queryParameters['prezenta'] == '1'),
    '/organization/opportunities/:id/confirmare': (s) => OrgConfirmScreen(id: s.pathParameters['id']!),
  });
}
