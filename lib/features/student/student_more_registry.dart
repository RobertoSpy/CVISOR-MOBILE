import '../routes.dart';
import 'contracte.dart';
import 'cv_preview.dart';
import 'map_screen.dart';
import 'org_detail.dart';
import 'parcurs.dart';

/// Routes ported by the student_more track.
void registerStudentMoreScreens() {
  screens.addAll({
    '/app/parcurs': (s) => const StudentParcursScreen(),
    '/app/contracte': (s) => const StudentContractsScreen(),
    '/app/organizations/:id': (s) => StudentOrganizationScreen(id: s.pathParameters['id']!),
    '/app/cv/preview': (s) => StudentCvPreviewScreen(print: s.uri.queryParameters['print'] == '1'),
    '/app/harta': (s) => StudentMapScreen(
          initialLayer: s.uri.queryParameters['layer'] ?? 'all',
          initialCity: s.uri.queryParameters['city'] ?? '',
          from: s.uri.queryParameters['from'] ?? '',
        ),
  });
}
