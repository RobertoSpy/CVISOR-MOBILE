import 'dart:convert';

import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/registry/reg_admin.dart';
import 'package:cvisor/features/registry/reg_contracts.dart';
import 'package:cvisor/features/registry/reg_kit.dart';
import 'package:cvisor/features/registry/reg_money.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_test.dart' show client, jsonResponse;
import 'fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadAppFonts();
    DictNotifier.initial = await loadDict('ro');
  });
  final previousApi = regApi;
  tearDown(() => regApi = previousApi);
  final issuer = RegAccess({'org_id': 7, 'is_org': true});
  final coordinator = RegAccess({'org_id': 7, 'permissions': {'hours_approve': {'departments': [1]}}});
  Widget app(Widget content) => ProviderScope(child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: content))));
  Future<void> tap(WidgetTester tester, String text) async {
    // On a phone the actions of a sheet sit behind its floating options button.
    if (find.text(text).evaluate().isEmpty) {
      await tester.tap(find.textContaining(RegExp('Opțiuni|de completat:')).last);
      for (var i = 0; i < 3; i++) { await tester.pump(const Duration(milliseconds: 300)); }
    }
    final target = find.text(text).last;
    await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(target);
    // The action button spins while the modal sheet is awaiting user input.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
  }

  for (final approve in [true, false]) {
    testWidgets('the score reviewer sends a reason and refreshes after decision $approve', (tester) async {
      Map<String, dynamic>? decision;
      int reads = 0;
      regApi = client((req, bytes) async {
        if (req.path == '/api/registry/7/score/reviews' && req.method == 'GET') {
          reads++;
          return jsonResponse({'reviews': decision == null ? [{
            'id': 5, 'person_name': 'Voluntar X', 'rule_name': 'Atelier', 'points': 75,
            'reason': 'Două ore și jumătate', 'occurred_on': '2026-11-10',
          }] : []});
        }
        expect(req.path, '/api/registry/7/score/reviews/5/decision');
        expect(req.method, 'POST');
        decision = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
        return jsonResponse({'status': approve ? 'approved' : 'rejected'});
      });
      await tester.pumpWidget(app(ScoreReviews(access: issuer)));
      await tester.pumpAndSettle();
      await tap(tester, approve ? 'Aprobă' : 'Respinge');
      await tap(tester, 'Trimite');
      expect(decision, isNull);
      await tester.enterText(find.byType(TextField), 'Am verificat pontajul');
      await tap(tester, 'Trimite');
      expect(decision, {'approve': approve, 'reason': 'Am verificat pontajul'});
      expect(reads, greaterThanOrEqualTo(2));
      expect(find.text('Nimic aici încă.'), findsOneWidget);
    });
  }

  const contract = {'id': 22, 'volunteer_name': 'Ana Test', 'register_number': 1, 'start_date': '2025-11-01', 'end_date': '2025-11-30'};
  const proposal = {'id': 13, 'author_name': 'Coordonator X', 'period_start': '2025-11-01', 'period_end': '2025-11-30',
    'results': 'Rezultate aprobate', 'skills': 'Comunicare', 'evaluation': 'Evaluare propusă'};

  testWidgets('coordinator submits an evaluation for the contract without issuing documents', (tester) async {
    Map<String, dynamic>? sent;
    regApi = client((r, bytes) async {
      if (r.path.endsWith('/evaluation-contracts')) return jsonResponse({'contracts': [{...contract, 'can_propose': true}]});
      expect(r.path, '/api/registry/7/contracts/22/evaluations');
      if (r.method == 'GET') return jsonResponse({'evaluations': sent == null ? [] : [proposal]});
      expect(r.method, 'POST');
      sent = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return jsonResponse(proposal, 201);
    });
    await tester.pumpWidget(app(ContractEvaluations(access: coordinator)));
    await tester.pumpAndSettle();
    await tap(tester, 'Ana Test');
    await tap(tester, 'Propune evaluarea');
    final inputs = find.byType(TextField);
    for (final pair in [(0, 'Rezultate aprobate'), (1, 'Comunicare'), (2, 'Evaluare propusă')]) {
      await tester.ensureVisible(inputs.at(pair.$1));
      await tester.enterText(inputs.at(pair.$1), pair.$2);
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    await tap(tester, 'Trimite propunerea');
    expect(sent, containsPair('period_start', '2025-11-01'));
    expect(sent, containsPair('period_end', '2025-11-30'));
    expect(sent, containsPair('results', proposal['results']));
    expect(sent, containsPair('skills', proposal['skills']));
    expect(sent, containsPair('evaluation', proposal['evaluation']));
    expect(sent?['idempotency_key'], isNotEmpty);
    expect(find.text('Coordonator X'), findsOneWidget);
    expect(find.text('Revizuiește și emite'), findsNothing);
  });

  testWidgets('issuer opens the proposed period and sends the reviewed results once', (tester) async {
    final issues = <Map<String, dynamic>>[];
    regApi = client((r, bytes) async {
      if (r.path.endsWith('/evaluation-contracts')) return jsonResponse({'contracts': [{...contract, 'can_propose': false, 'pending': issues.isEmpty ? 1 : 0}]});
      if (r.path.endsWith('/evaluations')) return jsonResponse({'evaluations': [{...proposal, if (issues.isNotEmpty) 'certificate_id': 12}]});
      if (r.path.endsWith('/certificate-preview')) {
        expect(r.queryParameters, {'from': proposal['period_start'], 'to': proposal['period_end']});
        return jsonResponse({'period_start': proposal['period_start'], 'period_end': proposal['period_end'], 'total_minutes': 150,
          'suggested': {'coordinator_name': 'Coordonator X'}, 'rows': [
            {'group': 'Stand', 'activities': 'Informare', 'results': 'Stand amenajat', 'hours_ids': [19], 'minutes': 150},
          ]});
      }
      // What the certificate's sheet is written from, beside the hours.
      if (r.path == '/api/registry/7/contracts') return jsonResponse({'contracts': [contract]});
      if (r.path.endsWith('/org/legal')) return jsonResponse({'legal_name': 'Asociația Test'});
      if (r.path.endsWith('/letterhead')) return jsonResponse({'letterhead': null});
      if (r.path.endsWith('/next-numbers')) return jsonResponse({'certificate': 5});
      expect(r.path, '/api/registry/7/contracts/22/certificates');
      expect(r.method, 'POST');
      issues.add(jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>);
      return jsonResponse({'certificate_id': 12}, 201);
    });
    await tester.pumpWidget(app(ContractEvaluations(access: issuer)));
    await tester.pumpAndSettle();
    await tap(tester, 'Ana Test');
    expect(find.text('Propune evaluarea'), findsNothing);
    await tap(tester, 'Revizuiește și emite');
    await tester.pumpAndSettle();
    // The certificate first, then its report.
    await tap(tester, 'Continuă →');
    await tester.pumpAndSettle();
    final results = find.widgetWithText(TextField, 'Rezultate aprobate');
    await tester.ensureVisible(results);
    await tester.enterText(results, 'Rezultate revizuite');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump(const Duration(milliseconds: 400));
    await tap(tester, 'Emite certificat');
    // The save button spins while the number sheet is open: no settling here.
    for (var i = 0; i < 6; i++) { await tester.pump(const Duration(milliseconds: 300)); }
    // The number last (NumberSheet), the next free one written in.
    expect(issues, isEmpty);
    await tap(tester, 'Emite certificat');
    await tester.pumpAndSettle();
    expect(issues, hasLength(1));
    expect(issues.single, containsPair('number', 5));
    expect(issues.single, containsPair('evaluation_id', 13));
    expect(issues.single, containsPair('evaluation_results', 'Rezultate revizuite'));
    expect(issues.single, containsPair('skills', 'Comunicare'));
    expect(issues.single, containsPair('evaluation', 'Evaluare propusă'));
    expect(issues.single['rows'].single['minutes'], 150);
    expect(find.text('Revizuiește și emite'), findsNothing);
  });

  testWidgets('Excel sends the selected stable source column through the mapping screen', (tester) async {
    Map<String, dynamic>? sent;
    regApi = client((r, bytes) async {
      if (r.path.endsWith('/import-mappings')) return jsonResponse({'mappings': []});
      // The preview step (ImportPreview.tsx) reads the import's summary itself.
      if (r.method == 'GET' && r.path == '/api/registry/7/imports/4') {
        return jsonResponse({'import': {'status': 'preview', 'file_name': 'echipe.xlsx'}, 'counts': {'new': 1}, 'summary': {'by_entity': [], 'decisions': [], 'issues': [], 'notes': []}, 'reconciliation': [], 'rows': []});
      }
      expect(r.path, '/api/registry/7/imports/4/mapping');
      expect(r.method, 'PUT');
      sent = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      return jsonResponse({'import': {'status': 'preview'}, 'rows': [], 'counts': {'new': 1}});
    });
    await tester.pumpWidget(ProviderScope(child: MaterialApp(home: ImportWizard(access: issuer, uploaded: {
      'import': {'id': 4}, 'fields': {'department': ['name']}, 'sheets': [{
        'name': 'Echipe', 'rows': 3, 'suggested_entity': 'department', 'header_row': 1, 'suggested_mapping': {'name': 1},
        'columns': [{'index': 1, 'label': 'Echipă'}, {'index': 2, 'label': 'ID extern'}],
      }],
    }))));
    await tester.pumpAndSettle();
    // Everything recognized: the full mapping waits under the advanced settings (ExcelPanel.tsx MappingStep).
    expect(find.text('Automată'), findsNothing);
    await tap(tester, 'Setări avansate (pentru cine vrea să aleagă singur foile și coloanele)');
    await tap(tester, 'Automată');
    await tap(tester, 'ID extern');
    await tap(tester, 'Continuă');
    expect(sent?['sheets'], [{'name': 'Echipe', 'entity': 'department', 'header_row': 1, 'columns': {'name': 1}, 'key_column': 2}]);
    await tester.pumpAndSettle();
    expect(find.text('Se importă 1 rânduri'), findsOneWidget);
    expect(find.text('Confirmă importul'), findsOneWidget);
  });
}
