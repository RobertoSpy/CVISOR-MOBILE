import '../routes.dart';
import 'org_awards.dart';
import 'org_b_admin.dart';
import 'org_b_invitations.dart';
import 'org_b_participants.dart';
import 'org_b_profile.dart';
import 'org_b_team.dart';
import 'org_b_volunteer.dart';
import 'org_register.dart';

/// Routes ported by the organization_more track.
void registerOrganizationMoreScreens() {
  screens.addAll({
    '/organization/opportunities/:id/participants': (s) => OrgBParticipantsScreen(id: s.pathParameters['id']!, tab: s.uri.queryParameters['tab']),
    '/organization/distinctii': (s) => const OrgAwardsScreen(),
    '/organization/profile': (s) => OrgBProfileScreen(edit: s.uri.queryParameters['edit']),
    '/organization/profile/edit': (s) => OrgBProfileEditRedirect(step: s.uri.queryParameters['step']),
    '/organization/raport': (s) => const OrgBReportScreen(),
    '/organization/registru-voluntari': (s) => const OrganizationRegisterScreen(),
    '/organization/sezon': (s) => const OrgBSeasonScreen(),
    '/organization/invitations': (s) => const OrgBInvitationsScreen(),
    '/organization/students': (s) => OrgBTeamScreen(status: s.uri.queryParameters['status']),
    '/organization/students/:id': (s) => OrgBVolunteerScreen(id: s.pathParameters['id']!, onlyProfile: s.uri.queryParameters['profil'] == '1'),
  });
}
