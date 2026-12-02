import 'package:cvisor/features/admin/ak_kit.dart';
import 'package:cvisor/features/admin/personal_account_status.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('personal accounts show student status only for an active verification or a confirmation', () {
    expect(personalAccountStatus({'role': 'student', 'is_verified': true}), ('Utilizator', AkTagKind.brand));
    expect(personalAccountStatus({'student_verification_pending': true}), ('Verificare student în așteptare', AkTagKind.am));
    expect(personalAccountStatus({'is_verified_student': true, 'student_verification_pending': true}),
        ('Student verificat', AkTagKind.ok));
  });
}
