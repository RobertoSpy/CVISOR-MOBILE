import '../../core/api/api.dart' show truthy;
import 'ak_kit.dart' show AkTagKind;

(String, AkTagKind) personalAccountStatus(Map<String, dynamic> account) {
  if (truthy(account['is_verified_student'])) return ('Student verificat', AkTagKind.ok);
  if (truthy(account['student_verification_pending'])) return ('Verificare student în așteptare', AkTagKind.am);
  return ('Utilizator', AkTagKind.brand);
}
