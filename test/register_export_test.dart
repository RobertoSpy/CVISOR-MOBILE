import 'package:cvisor/features/organization/org_register.dart';
import 'package:flutter_test/flutter_test.dart';

import 'dart:io';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('register PDF paginates the complete numbered register', () async {
    final document = registerPdf(
      {'legal_name': 'Asociația Ștefan', 'fiscal_code': '12345678'},
      [
        for (var i = 1; i <= 80; i++)
          {
            'id': i,
            'register_number': i,
            'registered_at': '2026-01-01',
            'student_name': 'Voluntar $i',
            'start_date': '2026-01-01',
            'status': 'active',
            'certificate_list': [],
          },
      ],
    );
    final bytes = await document.bytes();
    expect(bytes.take(5).toList(), [37, 80, 68, 70, 45]);
    File('verification/exports/register.pdf').writeAsBytesSync(bytes);
  });
  test('register exports only numbered contracts in register order, including closed ones', () {
    final rows = registerCsvRows([
      {'id': 1, 'status': 'draft', 'student_name': 'Ciornă fără număr'},
      {
        'id': 2,
        'register_number': 9,
        'status': 'terminated',
        'student_name': 'Închis',
        'terminated_at': '2026-10-01',
        'certificate_list': [
          {'number': 3, 'issued_at': '2026-10-02'},
        ],
      },
      {
        'id': 3,
        'register_number': 2,
        'status': 'active',
        'student_name': 'Profil',
        'volunteer_identity': {'legal_name': 'Nume legal'},
      },
    ]);
    expect(rows.length, 3);
    expect(rows[1][0], 2);
    expect(rows[1][2], 'Nume legal');
    expect(rows[2][0], 9);
    expect(rows[2][8], 'Încetat');
    expect(rows[2][9], '01.10.2026');
    expect(rows[2][10], contains('nr. 3'));
  });
}
