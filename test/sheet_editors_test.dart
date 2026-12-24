// The documents written on their sheets, phone sized, against a recorded server: nothing overflows, every slot of the
// forms is known, and what is saved is what the server takes.
import 'dart:convert';

import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/registry/reg_kit.dart';
import 'package:cvisor/features/registry/sheet/document_sheet.dart';
import 'package:cvisor/features/registry/sheet/sheet_editors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'api_test.dart' show client, jsonResponse;
import 'fonts.dart';

const _clauses = 'Clauzele contractului sunt respectate de ambele părți.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await loadAppFonts();
    DictNotifier.initial = await loadDict('ro');
  });
  final previous = regApi;
  tearDown(() => regApi = previous);
  final org = RegAccess({'org_id': 7, 'is_org': true, 'settings': {'contract_months': 12, 'collect_cnp': true, 'iban': 'RO00TEST0000000000000000', 'bank_name': 'Banca Test'}});
  const contract = {'id': 22, 'student_id': 1, 'student_name': 'Ștefania-Ioana Țurcanu-Brânzei', 'status': 'active', 'register_number': 104,
    'registered_at': '2026-01-05', 'start_date': '2026-01-01', 'end_date': '2026-12-31'};
  final writes = <(String, String, Map<String, dynamic>)>[];

  void server({bool legal = true}) {
    writes.clear();
    regApi = client((r, bytes) async {
      final path = r.path.replaceFirst('/api/registry/7/', '');
      if (r.method != 'GET') {
        writes.add((r.method, path, bytes.isEmpty ? {} : jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>));
        return jsonResponse({'id': 31}, 201);
      }
      if (path.endsWith('org/legal')) return jsonResponse(legal ? {'legal_name': 'Asociația Studenților de Test', 'registered_office': 'Iași, Str. Exemplu 1', 'fiscal_code': '12345678', 'legal_rep_name': 'Andrei Exemplu', 'legal_rep_title': 'Președinte'} : {});
      if (path.endsWith('org/defaults')) return jsonResponse({'rights_obligations': _clauses, 'protection': _clauses});
      if (path == 'people') return jsonResponse({'people': [{'person_id': 5, 'student_id': 1, 'full_name': contract['student_name']}]});
      if (path == 'contracts/suggestions') return jsonResponse({'suggestions': [{'student_id': 1, 'draft': {'department_name': 'Relații Publice', 'role_name': 'Voluntar'}}]});
      if (path == 'contracts/volunteer/1') return jsonResponse({'address': '', 'phone': '', 'email': '', 'has_cnp': false, 'collect_cnp': true});
      if (path == 'letterhead') return jsonResponse({'letterhead': null});
      if (path == 'next-numbers') return jsonResponse({'certificate': 12, 'attestation': 8, 'activity_report': 3, 'from': {'certificate': {'next': 12, 'last': 11, 'source': 'last'}}});
      if (path == 'contracts') return jsonResponse({'contracts': [contract]});
      if (path.endsWith('/evaluations')) return jsonResponse({'evaluations': []});
      if (path.endsWith('/certificate-preview')) {
        return jsonResponse({'period_start': '2026-01-01', 'period_end': '2026-10-01', 'total_minutes': 750, 'suggested': {'coordinator_name': 'Dan Coordonator'}, 'missing': [], 'lines': [], 'excluded': [],
          'rows': [{'group': 'Educație', 'activities': 'Ateliere', 'results': 'Un atelier', 'hours_ids': [1], 'minutes': 750}]});
      }
      if (path == 'attestations/draft') return jsonResponse({'values': {'org_name': 'Asociația Test', 'attestation_body': 'Prin prezenta se adeverește.', 'volunteer_name': 'Ana Test'}});
      return jsonResponse({'message': 'Unexpected ${r.path}'}, 500);
    });
  }

  Future<void> show(WidgetTester tester, Widget page, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // Over a page of its own, as in the app: an editor closes when it saves.
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(key: UniqueKey(), child: MaterialApp(navigatorKey: navigator, home: const Scaffold())));
    navigator.currentState!.push(MaterialPageRoute<bool>(builder: (_) => page));
    for (var i = 0; i < 6; i++) { await tester.pump(const Duration(milliseconds: 300)); }
  }

  void fits(WidgetTester tester) {
    final error = tester.takeException();
    expect(error, isNull, reason: error is FlutterError ? error.toStringDeep() : '$error');
  }

  Future<void> press(WidgetTester tester, String label) async {
    // On a phone the actions of a sheet sit behind its floating options button.
    if (find.text(label).evaluate().isEmpty) {
      await tester.tap(find.textContaining(RegExp('Opțiuni|de completat:')).last);
      for (var i = 0; i < 4; i++) { await tester.pump(const Duration(milliseconds: 300)); }
    }
    await tester.tap(find.text(label).last);
    for (var i = 0; i < 4; i++) { await tester.pump(const Duration(milliseconds: 300)); }
  }

  /// No slot of a form is left without a definition: an unknown one would show its raw name.
  void noRawSlots(WidgetTester tester) {
    final raw = RegExp(r'\b(org|volunteer|contract|legal|document|certificate|coordinator|secretary|att|attestation|amendment|dues)_[a-z_]+\b');
    for (final text in tester.widgetList<RichText>(find.byType(RichText))) {
      expect(raw.hasMatch(text.text.toPlainText()), isFalse, reason: text.text.toPlainText());
    }
  }

  for (final size in const [Size(320, 640), Size(390, 844), Size(900, 1200)]) {
    testWidgets('a new contract is written step by step at ${size.width.toInt()} px and saved with the volunteer details', (tester) async {
      server();
      await show(tester, ContractSheetEditor(access: org, studentId: 1), size);
      fits(tester);
      noRawSlots(tester);
      Finder field(String hint) => find.ancestor(of: find.text(hint), matching: find.byType(TextField)).first;
      Future<void> type(String hint, String value) async {
        await tester.ensureVisible(field(hint));
        await tester.enterText(field(hint), value);
        await tester.pump();
      }
      await type('localitatea, strada, nr., bl., ap., județul', 'Iași, Str. Exemplu 1');
      await type('13 cifre', '1960101223344');
      // A wrong CNP is refused on Continue, in words.
      await press(tester, 'Continuă →');
      expect(find.textContaining('CNP-ul nu este valid'), findsWidgets);
      await type('13 cifre', '');
      fits(tester);
      // The contract's own text is complete from the suggestion and the defaults; the annexes ask for theirs.
      for (var step = 0; step < 3; step++) {
        // The annex starts under its title: moved whole to the next page, it left a phone with an empty sheet.
        if (step == 1 && size.width < 600) expect(find.textContaining('Nume și prenume', findRichText: true).hitTestable(), findsWidgets);
        if (find.text('Activități (fișa de voluntariat)').evaluate().isNotEmpty) await type('Activități (fișa de voluntariat)', 'Organizarea atelierelor pentru studenți');
        if (find.text('Program').evaluate().isNotEmpty) await type('Program', '4 ore pe săptămână');
        await press(tester, 'Continuă →');
        fits(tester);
        noRawSlots(tester);
      }
      expect(writes, isEmpty, reason: 'a new contract is created at the last step');
      await press(tester, 'Salvează');
      expect(writes, hasLength(1));
      final (method, path, body) = writes.single;
      expect([method, path], ['POST', 'contracts']);
      expect(body, containsPair('student_id', 1));
      expect(body, containsPair('department_name', 'Relații Publice'));
      expect(body, containsPair('activities', 'Organizarea atelierelor pentru studenți'));
      expect(body, containsPair('rights_obligations', _clauses));
      expect(body['volunteer'], {'address': 'Iași, Str. Exemplu 1'});
      expect(body['end_date'], contractEnd(body['start_date'] as String, 12));
    });

    testWidgets('certificate, attestation and amendment fit ${size.width.toInt()} px', (tester) async {
      server();
      await show(tester, CertificateSheetEditor(access: org, contract: contract), size);
      fits(tester);
      noRawSlots(tester);
      await press(tester, 'Continuă →');
      fits(tester);
      await press(tester, 'Emite certificat');
      // The number is asked last (NumberSheet), the next free one written in.
      expect(writes, isEmpty);
      expect(find.text('Numărul documentului *', findRichText: true), findsOneWidget);
      await press(tester, 'Emite certificat');
      expect(writes.single.$2, 'contracts/22/certificates');
      expect(writes.single.$3['number'], 12);
      expect(writes.single.$3['coordinator_name'], 'Dan Coordonator');
      expect((writes.single.$3['rows'] as List).single, containsPair('minutes', 750));

      server();
      await show(tester, AttestationSheetEditor(access: org, studentId: 1), size);
      fits(tester);
      noRawSlots(tester);
      await tester.enterText(find.ancestor(of: find.text('ex. dosar de bursă'), matching: find.byType(TextField)).first, 'dosar de bursă');
      await tester.pump(const Duration(milliseconds: 500));
      await press(tester, 'Emite');
      expect(writes, isEmpty);
      await press(tester, 'Emite');
      expect([for (final w in writes) w.$2], ['attestations', 'attestations/31/issue']);
      expect(writes.last.$3['number'], 8);

      server();
      await show(tester, AmendmentSheetEditor(access: org, contract: contract), size);
      fits(tester);
      noRawSlots(tester);
      // The kind of change is chosen on the sheet; only its clause shows.
      await tester.ensureVisible(find.text('alege ce se modifică'));
      await press(tester, 'alege ce se modifică');
      await press(tester, 'Altă modificare');
      final text = find.ancestor(of: find.text('Conținutul modificării'), matching: find.byType(TextField)).first;
      await tester.ensureVisible(text);
      await tester.enterText(text, 'Program nou');
      await tester.pump();
      fits(tester);
      await press(tester, 'Salvează');
      expect(writes.single.$2, 'contracts/22/amendments');
      expect(writes.single.$3['new_values'], {'description': 'Program nou'});
    });
  }

  testWidgets('phone preview uses the paper width, zooms and preserves unsaved input', (tester) async {
    server();
    await show(tester, ContractSheetEditor(access: org, studentId: 1), const Size(390, 844));
    final address = find.ancestor(of: find.text('localitatea, strada, nr., bl., ap., județul'), matching: find.byType(TextField)).first;
    await tester.ensureVisible(address);
    await tester.enterText(address, 'Adresă de test');
    await tester.pump();
    final preview = find.text('Previzualizare');
    await tester.ensureVisible(preview);
    await press(tester, 'Previzualizare');
    fits(tester);
    final viewer = find.byType(InteractiveViewer);
    expect(viewer, findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Adresă de test', findRichText: true), findsWidgets);
    final paper = find.descendant(of: viewer, matching: find.byType(FittedBox)).first;
    final fitted = tester.widget<FittedBox>(paper);
    expect(tester.getSize(paper).width, closeTo(390, .01));
    final contractPaper = (await loadSheets())['contract']!.paper;
    expect(contractPaper.length, 2);
    expect(tester.getSize(find.byWidget(fitted.child!)).width, closeTo(contractPaper.first.width * 96 / 72, .01));
    final center = tester.getCenter(viewer);
    final first = await tester.startGesture(center - const Offset(30, 0), pointer: 1);
    final second = await tester.startGesture(center + const Offset(30, 0), pointer: 2);
    await first.moveBy(const Offset(-35, 0));
    await second.moveBy(const Offset(35, 0));
    await tester.pump();
    await first.moveBy(const Offset(-30, 0));
    await second.moveBy(const Offset(30, 0));
    await tester.pump();
    expect(tester.getTopRight(paper).dx - tester.getTopLeft(paper).dx, greaterThan(390));
    await first.up();
    await second.up();
    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(address).controller!.text, 'Adresă de test');
    expect(writes, isEmpty);
  });

  test('the sheet reads dates as the documents write them', () {
    expect(sheetDate('2026-12-01'), '01.12.2026');
    expect(sheetIsoDate('01.12.2026'), '2026-12-01');
    expect(sheetIsoDate('31.02.2026'), '');
    expect(contractMonths('2026-01-01', '2026-12-31'), '12');
    expect(contractEnd('2026-01-31', 1), '2026-03-02');
    expect(extendedEnd('2026-12-31', 6), '2027-06-30');
    expect(validCnp('1960101223344'), isFalse);
  });
}
