import '../routes.dart';
import '../../core/link_routes.dart';
import 'package:go_router/go_router.dart';
import 'legal.dart';
import 'contact.dart';
import 'documents.dart';
import 'organization.dart';
import 'marketing.dart';
import 'directories.dart';
import 'events.dart';
import 'partner.dart';

PublicEventsScreen publicEventsRoute(GoRouterState s, {bool volunteering = false}) {
  final query = s.uri.queryParameters;
  final city = (s.pathParameters['oras'] ?? query['oras'] ?? '').trim();
  final search = (query['q'] ?? '').trim();
  return PublicEventsScreen(
    city: city.isEmpty ? null : city,
    category: publicEventCategories.containsKey(query['categorie']) ? query['categorie']! : '',
    when: const ['today', 'weekend', 'week'].contains(query['cand']) ? query['cand']! : '',
    search: search.substring(0, search.length.clamp(0, 100)),
    page: (int.tryParse(query['pagina'] ?? '') ?? 1).clamp(1, 20),
    volunteering: volunteering,
  );
}

/// Routes ported by the public track.
void registerPublicScreens() {
  screens.addAll({
    '/partener': (s) =>
        PartnerScannerScreen(secret: partnerKeyFromUri(s.uri)),
    '/evenimente': publicEventsRoute,
    '/evenimente/:oras': publicEventsRoute,
    '/voluntariat/:oras': (s) => publicEventsRoute(s, volunteering: true),
    '/oportunitati/:id': (s) =>
        PublicOpportunityScreen(id: s.pathParameters['id']!),
    '/universitati': (s) => const UniversityDirectoryScreen(),
    '/universitati/:domain': (s) =>
        UniversityFeedScreen(domain: s.pathParameters['domain']!),
    '/parteneri': (s) => const PublicPartnersScreen(),
    '/faculty-public/:ref': (s) =>
        PublicFacultyScreen(reference: s.pathParameters['ref']!),
    '/about': (s) => const PublicAboutScreen(),
    '/studies': (s) => const PublicStudiesScreen(),
    '/cv/:slug': (s) => PublicCvScreen(slug: s.pathParameters['slug']!),
    '/verify/:uuid': (s) => CredentialScreen(uuid: s.pathParameters['uuid']!),
    '/certificat-voluntariat/:uuid': (s) =>
        CredentialScreen(uuid: s.pathParameters['uuid']!, volunteer: true),
    '/organizatii/:id': (s) =>
        PublicOrganizationScreen(id: s.pathParameters['id']!),
    '/termeni': (s) => const PublicLegalScreen(kind: 'termeni'),
    '/gdpr': (s) => const PublicLegalScreen(kind: 'gdpr'),
    '/cookies': (s) => const PublicLegalScreen(kind: 'cookies'),
    '/contact': (s) => PublicContactScreen(
      topic: s.uri.queryParameters['subiect'] == 'verificare-student'
          ? 'verificare-student'
          : null,
    ),
  });
}
