import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';
import '../../core/ui/overlays.dart';

// features/volunteer-contracts/documents.ts: the volunteer contract with its two annexes and the
// volunteer certificate with its activity report (Law 78/2014). One description of each document
// supplies the native PDF used by printing, downloading and the signing sheet's read-only preview.

const _b = '\u0001', _i = '\u0002';
String _bold(String s) => '$_b$s$_b';
String _it(String s) => '$_i$s$_i';

/// "dd.mm.yyyy" from the start of a date, "—" when there is none.
String docDay(dynamic value) {
  final v = value?.toString() ?? '';
  if (v.isEmpty) return '—';
  final p = (v.length >= 10 ? v.substring(0, 10) : v).split('-');
  return p.length == 3 ? '${p[2]}.${p[1]}.${p[0]}' : v;
}

String _dateTime(dynamic value) => value == null ? '' : fmtDate(DateTime.tryParse('$value')?.toUtc(), 'dd.MM.y, HH:mm', 'ro', capitalize: false);

const statusLabels = {
  'draft': 'Ciornă',
  'awaiting_volunteer': 'Așteaptă semnătura voluntarului',
  'active': 'În vigoare',
  'terminated': 'Încetat',
  'awaiting_org': 'Așteaptă verificarea organizației',
  'suspended': 'Suspendat',
};

const endLabels = {
  'expired': 'Expirarea perioadei',
  'agreement': 'Acordul părților',
  'denunciation': 'Denunțare unilaterală (preaviz 15 zile)',
  'org_ceased': 'Încetarea activității organizației',
  'impossibility': 'Imposibilitate de executare',
};

enum _K { h1, sub, h2, p, muted, pageBreak, signatures, qr }

class _Blk {
  const _Blk(this.kind, [this.text = '', this.cells = const [], this.center = false, this.big = false]);
  final _K kind;
  final String text;
  /// signatures: two cells, each a list of (style, text): 'b' bold, 'n' normal, 'm' muted, 'line' signature line.
  final List<List<(String, String)>> cells;
  final bool center, big;
}

String _s(dynamic v) => v == null ? '' : '$v';

String _orgParty(Map<String, dynamic>? org) => org != null && org.isNotEmpty
    ? '${_bold(_s(org['legal_name']).isNotEmpty ? _s(org['legal_name']) : _s(org['name']))}, cu sediul în ${_s(org['registered_office'])}, cod de identificare fiscală ${_s(org['fiscal_code'])}, '
        'reprezentată legal de ${_s(org['legal_rep_name'])}${_s(org['legal_rep_title']).isNotEmpty ? ', în calitate de ${_s(org['legal_rep_title'])}' : ''}'
    : _it('(datele organizației-gazdă)');

String _volunteerParty(Map<String, dynamic> c) {
  final v = asMap(c['volunteer_identity']);
  if (v.isEmpty) return '${_bold(_s(c['student_name']))}, ${'_' * 10} ${_it('(datele de identificare se completează la semnare)')}';
  final doc = v['id_document'] == 'CI'
      ? 'cartea de identitate seria ${_s(v['id_series']).isNotEmpty ? _s(v['id_series']) : '—'} nr. ${_s(v['id_number'])}'
      : 'pașaportul nr. ${_s(v['id_number'])}';
  return '${_bold(_s(v['legal_name']))}, născut(ă) la data de ${docDay(v['birth_date'])}, cu domiciliul în ${_s(v['address'])}, identificat(ă) cu $doc';
}

List<(String, String)> _signature(String label, String name, dynamic signedAt) => [
      ('b', label),
      ('n', name),
      signedAt != null ? ('m', 'Semnat electronic în contul CVISOR la ${_dateTime(signedAt)}') : ('line', 'Semnătura'),
    ];

List<_Blk> _contract(Map<String, dynamic> c) {
  final org = c['org_identity'] is Map ? asMap(c['org_identity']) : null;
  final vi = asMap(c['volunteer_identity']);
  final number = c['register_number'] != null ? 'nr. ${c['register_number']} din ${docDay(c['registered_at'])}' : '(ciornă, neînregistrat)';
  final period = c['end_date'] != null ? 'de la ${docDay(c['start_date'])} până la ${docDay(c['end_date'])}' : 'începând cu ${docDay(c['start_date'])}, pe perioadă nedeterminată';
  final role = [_s(c['role_name']), _s(c['department_name']).isNotEmpty ? 'departamentul ${c['department_name']}' : ''].where((e) => e.isNotEmpty).join(', ');
  final coordinator = _s(c['coordinator_name']).isNotEmpty ? _s(c['coordinator_name']) : _s(org?['volunteer_coordinator']);
  final volunteerName = _s(vi['legal_name']).isNotEmpty ? _s(vi['legal_name']) : _s(c['student_name']);
  final orgSigner = _s(org?['legal_rep_name']).isNotEmpty
      ? '${org!['legal_rep_name']}${_s(org['legal_rep_title']).isNotEmpty ? ', ${org['legal_rep_title']}' : ''}' : _s(org?['name']);
  return [
    const _Blk(_K.h1, 'Contract de voluntariat'),
    _Blk(_K.sub, '$number\nînregistrat în registrul de evidență a voluntarilor'),
    const _Blk(_K.h2, 'I. Părțile contractului'),
    _Blk(_K.p, '1. ${_orgParty(org)}, denumită în continuare ${_it('organizație-gazdă')},'),
    _Blk(_K.p, '2. ${_volunteerParty(c)}, denumit(ă) în continuare ${_it('voluntar')},'),
    const _Blk(_K.p, 'au încheiat prezentul contract de voluntariat, în temeiul Legii nr. 78/2014 privind reglementarea activității de voluntariat în România.'),
    const _Blk(_K.h2, 'II. Obiectul contractului'),
    _Blk(_K.p, 'Voluntarul desfășoară, fără a primi remunerație, activitățile de interes public descrise în fișa de voluntariat (Anexa 1)${role.isNotEmpty ? ', în calitate de $role' : ''}.'),
    const _Blk(_K.h2, 'III. Durata și timpul activității'),
    _Blk(_K.p, 'Contractul se încheie $period. Timpul alocat activității: ${_s(c['schedule'])}.'),
    const _Blk(_K.h2, 'IV. Drepturile și obligațiile părților'),
    _Blk(_K.p, _s(c['rights_obligations'])),
    const _Blk(_K.h2, 'V. Cerințe profesionale și condiții de sănătate'),
    _Blk(_K.p, _s(c['requirements']).isNotEmpty ? _s(c['requirements']) : 'Activitatea nu presupune cerințe profesionale sau condiții de sănătate speciale.'),
    const _Blk(_K.h2, 'VI. Coordonarea activității'),
    _Blk(_K.p, 'Activitatea voluntarului este coordonată de ${coordinator.isNotEmpty ? coordinator : 'coordonatorul de voluntari al organizației'}. '
        'Înainte de începerea activității, voluntarul primește instructajul inițial despre organizație, drepturile și responsabilitățile sale și regulamentul intern.'),
    const _Blk(_K.h2, 'VII. Încetarea contractului'),
    const _Blk(_K.p, 'Contractul încetează: la expirarea perioadei pentru care a fost încheiat; prin acordul părților; în cazul încetării activității organizației-gazdă; '
        'prin denunțare unilaterală, notificată în scris și motivat, cu un preaviz de 15 zile; în cazul imposibilității obiective de executare.'),
    if (c['terminated_at'] != null) _Blk(_K.p, '${_bold('Contractul a încetat la ${docDay(c['terminated_at'])}')} (${endLabels[_s(c['termination_type'])] ?? ''})'
        '${_s(c['termination_reason']).isNotEmpty ? ': ${c['termination_reason']}' : ''}.'),
    const _Blk(_K.h2, 'VIII. Dispoziții finale'),
    const _Blk(_K.p, 'Contractul se încheie în formă scrisă, în limba română. Fișa de voluntariat (Anexa 1) și fișa de protecție a voluntarului (Anexa 2) fac parte integrantă din contract. '
        'Contractul a fost încheiat și semnat prin platforma CVISOR, unde fiecare parte are acces permanent la el.'),
    _Blk(_K.signatures, '', [_signature('Organizația-gazdă', orgSigner, c['org_signed_at']), _signature('Voluntar', volunteerName, c['volunteer_signed_at'])]),
    const _Blk(_K.pageBreak),
    const _Blk(_K.h1, 'Anexa 1 · Fișa de voluntariat'),
    _Blk(_K.sub, 'la contractul de voluntariat $number'),
    _Blk(_K.p, '${_bold('Voluntar:')} $volunteerName'),
    if (role.isNotEmpty) _Blk(_K.p, '${_bold('Rol:')} $role'),
    _Blk(_K.p, '${_bold('Coordonator:')} ${coordinator.isNotEmpty ? coordinator : '—'}'),
    _Blk(_K.p, '${_bold('Timpul activității:')} ${_s(c['schedule'])}'),
    const _Blk(_K.h2, 'Activitățile convenite'),
    _Blk(_K.p, _s(c['activities'])),
    const _Blk(_K.pageBreak),
    const _Blk(_K.h1, 'Anexa 2 · Fișa de protecție a voluntarului'),
    _Blk(_K.sub, 'la contractul de voluntariat $number'),
    _Blk(_K.p, _s(c['protection'])),
    const _Blk(_K.muted, 'Voluntarul declară că a luat la cunoștință instrucțiunile de mai sus, conform normelor de securitate și sănătate în muncă.'),
  ];
}

String get siteUrl => Env.siteBase;

List<_Blk> _certificate(Map<String, dynamic> v) {
  final org = v['org_identity'] is Map ? asMap(v['org_identity']) : null;
  final verifyUrl = '$siteUrl/certificat-voluntariat/${v['verify_uuid']}';
  final contract = v['register_number'] != null ? 'nr. ${v['register_number']}${v['contract_date'] != null ? ' din ${docDay(v['contract_date'])}' : ''}' : '';
  final rep = _s(v['legal_rep_name']).isNotEmpty ? _s(v['legal_rep_name']) : _s(org?['legal_rep_name']);
  return [
    const _Blk(_K.h1, 'Certificat de voluntariat'),
    _Blk(_K.sub, 'nr. ${v['number']} din ${docDay(v['issued_at'])}'),
    _Blk(_K.p, '${_orgParty(org)}, în calitate de organizație-gazdă, certifică faptul că'),
    _Blk(_K.p, _bold(_s(v['volunteer_name'])), const [], true, true),
    _Blk(_K.p, 'a desfășurat activitate de voluntariat în cadrul organizației, în baza contractului de voluntariat $contract, '
        'în perioada ${_bold('${docDay(v['period_start'])} – ${docDay(v['period_end'])}')}, totalizând ${_bold('${_s(v['hours'])} ore de voluntariat')}.'),
    const _Blk(_K.p, 'Certificatul se eliberează la cererea voluntarului, în temeiul art. 10 din Legea nr. 78/2014, și este însoțit de raportul de activitate.'),
    _Blk(_K.signatures, '', [
      [('b', 'Coordonator voluntari'), ('n', _s(v['coordinator_name']).isNotEmpty ? _s(v['coordinator_name']) : '—')],
      [('b', 'Reprezentant legal'), ('n', rep.isNotEmpty ? rep : '—')],
    ]),
    _Blk(_K.qr, verifyUrl),
    const _Blk(_K.pageBreak),
    const _Blk(_K.h1, 'Raport de activitate'),
    _Blk(_K.sub, 'anexă la certificatul de voluntariat nr. ${v['number']} din ${docDay(v['issued_at'])} · ${_s(v['volunteer_name'])}'),
    const _Blk(_K.h2, 'Activitățile desfășurate'),
    _Blk(_K.p, _s(v['activities'])),
    const _Blk(_K.h2, 'Responsabilitățile asumate'),
    _Blk(_K.p, _s(v['responsibilities']).isNotEmpty ? _s(v['responsibilities']) : '—'),
    const _Blk(_K.h2, 'Competențele dobândite'),
    _Blk(_K.p, _s(v['skills']).isNotEmpty ? _s(v['skills']) : '—'),
  ];
}

// ── HTML (the printed document) ─────────────────────────────────────────────

String _esc(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#39;');
String _inline(String s) {
  var out = _esc(s).replaceAll('\n', '<br>');
  var b = false, i = false;
  out = out.replaceAllMapped(RegExp('[$_b$_i]'), (m) {
    if (m[0] == _b) { b = !b; return b ? '<b>' : '</b>'; }
    i = !i;
    return i ? '<i>' : '</i>';
  });
  return out;
}

String _qrSvg(String value) {
  final qr = QrImage(QrCode.fromData(data: value, errorCorrectLevel: QrErrorCorrectLevel.M));
  final n = qr.moduleCount;
  final cells = StringBuffer();
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (qr.isDark(y, x)) cells.write('M$x ${y}h1v1h-1z');
    }
  }
  return '<svg xmlns="http://www.w3.org/2000/svg" width="92" height="92" viewBox="-4 -4 ${n + 8} ${n + 8}" shape-rendering="crispEdges"><rect x="-4" y="-4" width="${n + 8}" height="${n + 8}" fill="#fff"/><path fill="#000" d="$cells"/></svg>';
}

const _page = "font-family: 'Times New Roman', Georgia, serif; color: #0f172a; font-size: 12.5pt; line-height: 1.5; padding: 18mm 16mm;";
const _h1 = 'font-size: 17pt; text-align: center; margin: 0 0 2mm; letter-spacing: .04em; text-transform: uppercase;';
const _sub = 'text-align: center; margin: 0 0 8mm; font-size: 11pt;';
const _h2 = 'font-size: 12.5pt; margin: 6mm 0 2mm; text-transform: uppercase;';
const _break = 'page-break-before: always; break-before: page;';
const _muted = 'color: #475569; font-size: 10pt;';

String _html(List<_Blk> blocks) {
  final out = StringBuffer('<div style="$_page">');
  for (final b in blocks) {
    switch (b.kind) {
      case _K.h1: out.write('<h1 style="$_h1">${_inline(b.text)}</h1>');
      case _K.sub: out.write('<p style="$_sub">${_inline(b.text)}</p>');
      case _K.h2: out.write('<h2 style="$_h2">${_inline(b.text)}</h2>');
      case _K.p: out.write(b.big ? '<p style="text-align: center; font-size: 15pt; margin: 4mm 0;">${_inline(b.text)}</p>' : '<p>${_inline(b.text)}</p>');
      case _K.muted: out.write('<p style="$_muted">${_inline(b.text)}</p>');
      case _K.pageBreak: out.write('<div style="$_break"></div>');
      case _K.signatures:
        out.write('<table style="width: 100%; margin-top: 6mm;"><tr>');
        for (final cell in b.cells) {
          out.write('<td style="width: 50%; vertical-align: top; padding-top: 4mm;">');
          for (final (k, t) in cell) {
            out.write(switch (k) {
              'b' => '<div style="font-weight: bold;">${_esc(t)}</div>',
              'm' => '<div style="$_muted">${_esc(t)}</div>',
              'line' => '<div style="margin-top: 12mm; border-top: 1px solid #94a3b8; width: 60mm; $_muted">${_esc(t)}</div>',
              _ => '<div>${_esc(t)}</div>',
            });
          }
          out.write('</td>');
        }
        out.write('</tr></table>');
      case _K.qr:
        out.write('<table style="width: 100%; margin-top: 10mm;"><tr><td style="vertical-align: middle;">${_qrSvg(b.text)}</td>'
            '<td style="vertical-align: middle; $_muted">Verifică autenticitatea certificatului scanând codul sau la<br>${_esc(b.text)}<br>Emis prin platforma CVISOR.</td></tr></table>');
    }
  }
  out.write('</div>');
  return out.toString();
}

PdfExport contractPdf(Map<String, dynamic> c) {
  final vi = asMap(c['volunteer_identity']);
  final title = 'Contract de voluntariat ${c['register_number'] ?? 'ciornă'} - ${_s(vi['legal_name']).isNotEmpty ? vi['legal_name'] : c['student_name']}';
  final source = _html(_contract(c));
  return PdfExport(title: title, filename: '$title.pdf', build: () => htmlPdf(source, title: title, serif: true));
}

PdfExport certificatePdf(Map<String, dynamic> v) {
  final title = 'Certificat de voluntariat ${v['number']} - ${v['volunteer_name']}';
  final source = _html(_certificate(v));
  return PdfExport(title: title, filename: '$title.pdf', build: () => htmlPdf(source, title: title, serif: true));
}

Future<void> _open(PdfExport doc) async {
  final context = rootNavigatorKey.currentContext;
  if (context != null) await previewPdf(context, doc);
}
Future<void> printContract(Map<String, dynamic> c) => _open(contractPdf(c));
Future<void> printCertificate(Map<String, dynamic> v) => _open(certificatePdf(v));

class ContractDocument extends StatefulWidget {
  const ContractDocument({super.key, required this.contract});
  final Map<String, dynamic> contract;
  @override
  State<ContractDocument> createState() => _ContractDocumentState();
}
class _ContractDocumentState extends State<ContractDocument> {
  late PdfExport _document = contractPdf(widget.contract);
  @override
  void didUpdateWidget(ContractDocument oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.contract != widget.contract) _document = contractPdf(widget.contract);
  }
  @override
  Widget build(BuildContext context) => EmbeddedPdf(document: _document);
}
