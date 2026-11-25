import '../routes.dart';
import 'contracte.dart';
import 'cv_preview.dart';
import 'org_detail.dart';
import 'parcurs.dart';

/// Routes ported by the student_more track.
void registerStudentMoreScreens() {
  screens.addAll({
    '/app/parcurs': (s) => const StudentParcursScreen(),
    '/app/contracte': (s) => const StudentContractsScreen(),
    '/app/organizations/:id': (s) => StudentOrganizationScreen(id: s.pathParameters['id']!),
    '/app/cv/preview': (s) => StudentCvPreviewScreen(print: s.uri.queryParameters['print'] == '1'),
  });
}
