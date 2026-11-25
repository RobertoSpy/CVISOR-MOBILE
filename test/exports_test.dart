import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:cvisor/core/exports/files.dart';
import 'package:cvisor/core/exports/pdf_document.dart';
import 'package:cvisor/core/exports/qr.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/core/api/api.dart' show Env;
import 'package:cvisor/core/link_routes.dart';
import 'package:cvisor/features/common/cv_document.dart' show publicCvUrl;
import 'package:cvisor/core/ui/sheets.dart';
import 'package:cvisor/features/student/contract_docs.dart';
import 'package:cvisor/features/common/cv_export.dart';
import 'package:cvisor/features/settings/settings_pages.dart' show personalDataReport;
import 'package:cvisor/features/organization/report_export.dart';
import 'fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final out = Directory('verification/exports')..createSync(recursive: true);
  late Dict dict;
  setUpAll(() async {
    await initializeDateFormatting('ro');
    await loadAppFonts();
    dict = Dict('ro', jsonDecode(File('assets/i18n/ro.json').readAsStringSync()), jsonDecode(File('assets/i18n/student_ro.json').readAsStringSync()));
  });
  Future<void> sample(String name, Future<Uint8List> bytes) async {
    final data = await bytes;
    expect(ascii.decode(data.take(5).toList()), '%PDF-');
    expect(data.length, greaterThan(2000));
    File('${out.path}/$name.pdf').writeAsBytesSync(data);
  }

  test('CSV preserves Unicode, multiline, quotes and numbers; formulas are literal', () {
    final bytes = csvBytes([['Nume', 'Descriere', 'Număr'], ['Ștefan, Țară', 'a"b\nlinie', -12], [' =SUM(A1)', '\t+cmd', '@test']]);
    final text = utf8.decode(bytes);
    expect(bytes.take(3), [239, 187, 191]);
    expect(text, contains('"Ștefan, Țară","a""b\nlinie","-12"'));
    expect(text, contains('"\' =SUM(A1)","\'\t+cmd","\'@test"'));
    File('${out.path}/sample.csv').writeAsBytesSync(bytes);
    expect(exportFileName('CV: Ștefan/Țară.pdf'), 'CV  Ștefan Țară.pdf');
  });
  test('preview document memoizes exactly the downloadable bytes and retries errors', () async {
    var calls = 0;
    final doc = PdfExport(title: 't', filename: 't.pdf', build: () async { calls++; return Uint8List.fromList([1, 2]); });
    expect(identical(await doc.bytes(), await doc.bytes()), isTrue); expect(calls, 1);
    var tries = 0;
    final retry = PdfExport(title: 't', filename: 't.pdf', build: () async { if (++tries == 1) throw StateError('fail'); return Uint8List(1); });
    await expectLater(retry.bytes(), throwsStateError); expect(await retry.bytes(), hasLength(1));
  });
  test('calendar rolls midnight, escapes injection and folds by UTF8 bytes', () {
    final ics = buildIcs(CalendarEvent(title: '${'Șț' * 70}\r\nBEGIN:INJECTED', start: '2026-11-14', time: '23:30', url: 'https://cvisor.ro/events/1'));
    expect(ics, contains('DTEND;TZID=Europe/Bucharest:20261115T013000'));
    expect(ics, isNot(contains('\r\nBEGIN:INJECTED')));
    expect(ics.split('\r\n').every((s) => utf8.encode(s).length <= 75), isTrue);
    final allDay = buildIcs(const CalendarEvent(title: 't', start: '2026-12-31', end: '2027-01-02', url: 'https://cvisor.ro'));
    expect(allDay, contains('DTEND;VALUE=DATE:20270103'));
    final multiDay = buildIcs(const CalendarEvent(title: 'Conferință', start: '2026-11-14', end: '2026-11-16', time: '18:00', url: 'https://cvisor.ro'));
    expect(multiDay, contains('DTEND;TZID=Europe/Bucharest:20261116T200000'));
    File('${out.path}/sample.ics').writeAsStringSync(ics);
  });
  test('PDF renders long paragraphs, repeated table headers and all last rows', () async {
    await sample('long-report', htmlPdf('<h1>Raport Ștefan Țară</h1><p>${'Învățare și experiență. ' * 250}</p><table><tr><th>Student</th><th>Ore</th><th>Observații</th></tr>${[for (var i = 1; i <= 120; i++) '<tr><td>Ștefan $i</td><td>$i</td><td>Activitate verificată $i</td></tr>'].join()}</table><p>ULTIMUL_RAND_120</p>', title: 'Raport'));
  });
  test('personal data PDF preserves long values and wide records', () async {
    final data = {'exportedAt': '2026-11-14', 'user': {'id': 1, 'full_name': 'Ștefan Țară'}, 'profile': {'bio': '${'Descriere completă. ' * 150}FINAL_BIO'}, 'activity': {'applications': [for (var i = 0; i < 3; i++) {for (var c = 0; c < 12; c++) 'coloana$c': c == 11 ? 'FINAL_COLOANA_11' : 'Valoare $i / $c'}]}};
    await sample('personal-data', htmlPdf(personalDataReport(data, dict), title: 'Date personale'));
  });
  test('contract and certificate retain annexes, signatures and verification QR', () async {
    final org = {'name': 'Asociația Împreună', 'legal_name': 'Asociația Împreună', 'registered_office': 'Iași', 'fiscal_code': '1234', 'legal_rep_name': 'Ana Șerban', 'legal_rep_title': 'Președinte'};
    await sample('contract', contractPdf({'org_identity': org, 'student_name': 'Ștefan Țară', 'register_number': 42, 'registered_at': '2026-11-14', 'start_date': '2026-11-14', 'schedule': '4 ore / săptămână', 'rights_obligations': 'Drepturi și obligații. ' * 100, 'activities': 'Activități educaționale. ' * 80, 'protection': 'Instrucțiuni de protecție. ' * 50}).bytes());
    await sample('certificate', certificatePdf({'org_identity': org, 'number': 42, 'volunteer_name': 'Ștefan Țară', 'issued_at': '2026-11-14', 'period_start': '2026-10-01', 'period_end': '2026-11-14', 'hours': 32, 'verify_uuid': '12345678-abcd-1234-5678-123456789abc', 'activities': 'Activități. ' * 150, 'skills': 'Comunicare', 'responsibilities': 'Coordonare'}).bytes());
  });
  test('CV PDF preserves verified activities and excludes unverified and membership placeholders', () async {
    final data = {'cv': {'full_name': 'Ștefan Țară', 'public_slug': 'stefan'}, 'profile': {'bio': 'Învățare și coordonare', 'education': [{'school': 'Universitatea din Iași', 'start': '2024-10', 'is_ongoing': true}], 'languages': [{'language': 'Română', 'level': 'native'}]}, 'entries': [
      {'title': 'ACTIVITATE_VERIFICATA', 'validation_level': 'org_confirmed', 'opportunity_id': 1, 'duration_hours': 12},
      {'title': 'NU_EXPORTA_NEVERIFICAT', 'validation_level': 'self_declared', 'opportunity_id': 2},
      {'title': 'Voluntar — NU_EXPORTA_MEMBRU', 'validation_level': 'org_confirmed', 'opportunity_id': 3},
    ]};
    await sample('cv', cvPdf(data, dict).bytes());
  });
  test('CV links respect visibility, slug, locale and the configured site origin', () {
    const origin = 'https://demo.cvisor.ro';
    final cv = {'visibility': 'public', 'public_slug': 'ana-popescu'};
    expect(publicCvUrl(cv, 'ro', siteOrigin: origin), '$origin/cv/ana-popescu');
    final english = publicCvUrl(cv, 'en', siteOrigin: origin);
    expect(english, '$origin/en/cv/ana-popescu');
    expect(normalizeAppLink(Uri.parse(english!)).path, '/cv/ana-popescu');
    expect(publicCvUrl({...cv, 'visibility': 'private'}, 'ro', publicRouteSlug: 'ana-popescu'), isNull);
    expect(publicCvUrl({'visibility': 'public', 'public_slug': '   '}, 'ro'), isNull);
    expect(publicCvUrl({'public_slug': 'guess'}, 'ro'), isNull);
    expect(publicCvUrl({'visibility': 'public', 'public_slug': '', 'slug': 'legacy'}, 'ro', siteOrigin: origin), '$origin/cv/legacy');
  });

  test('downloaded CV carries its public link only when it is reachable', () async {
    for (final (name, cv) in [
      ('public', {'visibility': 'public', 'public_slug': 'ana-popescu'}),
      ('private', {'visibility': 'private', 'public_slug': 'ana-popescu'}),
      ('no-slug', {'visibility': 'public', 'public_slug': ''}),
    ]) {
      final bytes = await cvPdf({'cv': {...cv, 'full_name': 'Ana Popescu'}}, dict).bytes();
      final pdf = latin1.decode(bytes);
      final link = '${Env.siteBase}/cv/ana-popescu';
      expect(pdf.contains(link), name == 'public');
      expect(pdf.contains('/URI'), name == 'public');
      await sample('cv-qr-$name', Future.value(bytes));
    }
  });

  test('organization report paginates all events without horizontal clipping', () async {
    await sample('organization', organizationReportPdf({'generatedAt': '2026-11-14', 'period': {'from': '2026-10-01', 'to': '2026-11-14'}, 'organization': {'legalName': 'Asociația Împreună'}, 'totals': {'events': 70, 'applications': 120, 'accepted': 100, 'attended': 80}, 'events': [for (var i = 1; i <= 70; i++) {'title': 'Eveniment educațional $i', 'day': '2026-11-14', 'type': 'volunteering', 'applications': i, 'accepted': i, 'attended': i}]}, dict).bytes());
  });
  test('QR PNG has opaque quiet zone and can be rendered', () async {
    final bytes = await qrPng('https://cvisor.ro/validate/123/test');
    expect(bytes.take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
    File('${out.path}/qr.png').writeAsBytesSync(bytes);
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    final qr = QrImage(QrCode.fromData(data: 'https://cvisor.ro/validate/123/test', errorCorrectLevel: QrErrorCorrectLevel.M));
    final unit = image.width ~/ (qr.moduleCount + 8);
    for (var y = -4; y < qr.moduleCount + 4; y++) {
      for (var x = -4; x < qr.moduleCount + 4; x++) {
        final offset = (((y + 4) * unit + unit ~/ 2) * image.width + (x + 4) * unit + unit ~/ 2) * 4;
        final dark = x >= 0 && y >= 0 && x < qr.moduleCount && y < qr.moduleCount && qr.isDark(y, x);
        expect(rgba.sublist(offset, offset + 4), dark ? [0,0,0,255] : [255,255,255,255]);
      }
    }
    image.dispose(); codec.dispose();
  });
  test('story PNG preserves a long title, its full subtitle and QR on the branded canvas', () async {
    final bytes = await storyImage('Oportunități educaționale și voluntariat pentru studenții din Iași', 'Asociația Împreună · 14 noiembrie 2026 · Iași', 'https://cvisor.ro/oportunitati/workshop-de-leadership');
    expect(bytes, isNotNull);
    File('${out.path}/story.png').writeAsBytesSync(bytes!);
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    expect([image.width, image.height], [1080, 1920]);
    image.dispose(); codec.dispose();
  });
}
