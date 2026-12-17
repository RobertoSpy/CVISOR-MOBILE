import 'dart:convert';

import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/features/registry/reg_admin.dart';
import 'package:cvisor/features/registry/reg_kit.dart';
import 'package:cvisor/features/registry/reg_contracts.dart';
import 'package:cvisor/features/registry/reg_screens.dart';
import 'package:cvisor/features/registry/reg_work.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_test.dart' show client, jsonResponse;
import 'fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);
  final original = regApi;
  tearDown(() => regApi = original);

  Widget screen(Widget child) => ProviderScope(child: MaterialApp(home: Scaffold(body: child)));

  testWidgets('a compact form keeps its heading visible and scrolls to the first invalid field', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(screen(Builder(builder: (context) => TextButton(
      onPressed: () => regForm(context, title: 'Formular registru',
        fields: [const RegField('name', 'Numele', required: true),
          for (var n = 0; n < 10; n++) RegField('field$n', 'Câmpul $n')],
        onSubmit: (_) async => fail('The required name was not entered')),
      child: const Text('Deschide'),
    ))));
    await tester.tap(find.text('Deschide'));
    await tester.pumpAndSettle();
    final heading = find.text('Formular registru');
    final top = tester.getTopLeft(heading);
    final sheetScroll = find.byType(SingleChildScrollView).first;
    await tester.drag(sheetScroll, const Offset(0, -1000));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(heading), top);
    await tester.tap(find.text('Salvează').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Completează: Numele').hitTestable(), findsOneWidget);
    expect(tester.getTopLeft(heading), top);
    expect(tester.takeException(), isNull);
  });

  test('Excel accepts the full server field catalog, even an unfamiliar field', () {
    final catalog = {'activity_hours': ['title', 'organization_reference']};
    expect(importFieldLabels('activity_hours', catalog).keys, ['title', 'organization_reference']);
    expect(columnsFor('activity_hours', {'organization_reference': 4, 'obsolete': 2}, catalog),
        {'organization_reference': 4});
  });

  test('a certificate keeps simultaneous activities as text and counts the parent once', () {
    final row = CertificateRow.fromPreview({
      'group': 'Eveniment', 'activities': 'Stand; Fotografiere', 'results': 'Informare; Fotografii',
      'minutes': 150, 'hours_ids': [19],
    });
    addTearDown(row.activities.dispose);
    addTearDown(row.results.dispose);
    expect(row.activities.text, 'Stand; Fotografiere');
    expect(row.results.text, 'Informare; Fotografii');
    expect(row.hoursIds, [19]);
    expect(row.minutes, 150);
  });

  testWidgets('former members can read their issued documents', (tester) async {
    regApi = client((request, _) async => switch (request.path) {
      '/api/registry/me/organizations' => jsonResponse({'organizations': []}),
      '/api/registry/me/documents' => jsonResponse({'documents': [
        {'id': 8, 'kind': 'certificate', 'number': 11, 'status': 'ready', 'total_minutes': 150,
          'issued_on': '2026-11-25', 'org_name': 'Asociație test'},
      ]}),
      '/api/registry/me/contracts' => jsonResponse({'contracts': []}),
      '/api/registry/me/attestations' => jsonResponse({'attestations': []}),
      '/api/registry/me/change-requests' => jsonResponse({'requests': []}),
      '/api/registry/me/identity' => jsonResponse({'identity': null}),
      _ => jsonResponse({'message': 'Unexpected route ${request.path}'}, 500),
    });
    await tester.pumpWidget(screen(const StudentContractsRoute(section: 'documents')));
    await tester.pumpAndSettle();
    expect(find.text('Certificat Nr. 11'), findsOneWidget);
    expect(find.textContaining('2,5 h'), findsOneWidget);
  });

  testWidgets('refresh after permission revocation hides earlier content', (tester) async {
    var revoked = false;
    late Future<void> Function() refresh;
    await tester.pumpWidget(screen(RegLoad<String>(
      load: () async {
        if (revoked) throw ApiError('Mandat revocat', status: 403);
        return 'Registru privat';
      },
      builder: (_, data, reload) { refresh = reload; return Text(data); },
    )));
    await tester.pumpAndSettle();
    expect(find.text('Registru privat'), findsOneWidget);
    revoked = true;
    await refresh();
    await tester.pumpAndSettle();
    expect(find.text('Registru privat'), findsNothing);
    expect(find.text('Mandat revocat'), findsOneWidget);
  });

  testWidgets('coordinator approves an adjusted duration with a reason and sees the saved total', (tester) async {
    Map<String, dynamic>? posted;
    regApi = client((request, bytes) async {
      if (request.path == '/api/registry/7/hours/19/decision' && request.method == 'POST') {
        posted = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        return jsonResponse({'ok': true});
      }
      expect(request.path, '/api/registry/7/hours/19');
      return jsonResponse({'hours': {
        'id': 19, 'title': 'Stand', 'status': posted == null ? 'pending' : 'approved',
        'can_decide': true, 'declared_minutes': 180, 'approved_minutes': posted?['approved_minutes'],
        'worked_on': '2026-11-25',
      }, 'same_interval': []});
    });
    var changes = 0;
    await tester.pumpWidget(screen(SingleChildScrollView(child: HoursDetail(access: RegAccess({'org_id': 7}), id: 19, onChanged: () async { changes++; }))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aprobă'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    final inputs = find.byType(TextField);
    await tester.enterText(inputs.at(0), '2');
    await tester.enterText(inputs.at(1), '30');
    final submit = find.text('Aprobă').last;
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(posted, isNull);
    expect(find.text('Scrie motivul pentru durata schimbată.'), findsOneWidget);
    await tester.enterText(inputs.at(2), 'Pauză de 30 de minute');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(posted, {'decision': 'approve', 'approved_minutes': 150, 'reason': 'Pauză de 30 de minute'});
    expect(changes, 1);
    expect(find.text('Confirmat: 2,5 h'), findsOneWidget);
  });
}
