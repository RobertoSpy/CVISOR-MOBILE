import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../core/api/api.dart';
import '../../../core/theme/tokens.dart';
import '../../../core/theme/type.dart';
import '../../../core/ui/custom_select.dart';
import '../../../core/ui/overlays.dart';
import '../../../core/ui/widgets.dart';
import '../../student/form_kit.dart' show UiDatePicker;
import '../reg_kit.dart';
import '../reg_pdf.dart';
import '../reg_work.dart' show LedgerLines;
import 'document_sheet.dart';
import 'reference_paper.dart';
import 'sheet_frame.dart';

// The documents written on their sheets: the contract with its annexes, the certificate with its report, the
// attestation and the amendment (the site's features/registry/sheet/*Editor.tsx). Each opens over the page it was asked
// from and closes with true when something was saved.

Future<T?> _open<T>(BuildContext context, Widget page) =>
    Navigator.of(context, rootNavigator: true).push<T>(MaterialPageRoute<T>(fullscreenDialog: true, builder: (_) => page));

/// A new draft (for [studentId], or for whom is picked first) or the editing of [contract]. True when saved.
Future<bool> openContractSheet(BuildContext context, RegAccess access, {Map<String, dynamic>? contract, int? studentId}) async =>
    await _open<bool>(context, ContractSheetEditor(access: access, contract: contract, studentId: studentId)) == true;

/// The certificate and its activity report; with [replaces], a corrected one in place of that document. True when issued.
Future<bool> openCertificateSheet(BuildContext context, RegAccess access, Map<String, dynamic> contract, {Map<String, dynamic>? proposal, int? replaces}) async =>
    await _open<bool>(context, CertificateSheetEditor(access: access, contract: contract, proposal: proposal, replaces: replaces)) == true;

/// A volunteer without a contract: only the activity report, under its own number, from the hours of the file
/// (CertificateSheetEditor.tsx `person`). True when issued.
Future<bool> openActivityReportSheet(BuildContext context, RegAccess access, {required int personId, required String name, int? studentId}) async =>
    await _open<bool>(context, CertificateSheetEditor(access: access, contract: const {}, person: {'id': personId, 'name': name, 'student_id': studentId})) == true;

/// An attestation the organization writes for a member; it is issued at once. True when issued.
Future<bool> openAttestationSheet(BuildContext context, RegAccess access, int studentId) async =>
    await _open<bool>(context, AttestationSheetEditor(access: access, studentId: studentId)) == true;

/// An amendment of a contract in force. True when saved.
Future<bool> openAmendmentSheet(BuildContext context, RegAccess access, Map<String, dynamic> contract, {Map<String, String>? initial, int? requestId}) async =>
    await _open<bool>(context, AmendmentSheetEditor(access: access, contract: contract, initial: initial, requestId: requestId)) == true;

/// What an editor may not read (a delegate and the legal details) is simply left empty.
Future<Map<String, dynamic>> _optional(bool allowed, String path) async {
  if (!allowed) return const {};
  try {
    return asMap(await regApi.get(path));
  } on ApiError catch (e) {
    if (e.status == 403 || e.status == 404) return const {};
    rethrow;
  }
}

/// The organization's letterhead image, shown on the sheet as the PDF prints it; a PDF letterhead only prints.
Future<Uint8List?> _letterhead(RegAccess access) async {
  if (!access.has('templates_manage')) return null;
  try {
    final l = asMap(asMap(await regApi.get(regPath(access.orgId, 'letterhead')))['letterhead']);
    if (!str(l['mime_type']).startsWith('image/')) return null;
    return await regApi.bytes(regPath(access.orgId, 'letterhead/file'));
  } catch (_) {
    // The sheet is written without it; the issued PDF still carries it.
    return null;
  }
}

/// The page while the data it is written from is read (or could not be).
class _Loading<T> extends StatelessWidget {
  const _Loading({super.key, required this.title, required this.load, required this.builder});
  final String title;
  final Future<T> Function() load;
  final Widget Function(T data) builder;
  @override
  Widget build(BuildContext context) => RegLoad<(T, int)>(
        load: () async => (await load(), 0),
        builder: (context, data, _) => builder(data.$1),
        waiting: (child) => Scaffold(backgroundColor: Pa.ground, body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
          PaCard(padding: const EdgeInsets.all(14), textColor: Pa.ink, child: Row(children: [
            PaIconButton('back', label: 'Renunță', small: true, flat: true, onTap: () => Navigator.of(context).pop(false)),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: PaType.title)),
          ])),
          const SizedBox(height: 16),
          child,
        ]))),
      );
}

// ── The contract ────────────────────────────────────────────────────────────

const _draftKeys = ['start_date', 'end_date', 'department_name', 'role_name', 'coordinator_name', 'activities', 'schedule', 'requirements', 'rights_obligations', 'protection'];

/// The blocks of the volunteer sheet and the contract field each writes, with the most its block holds (forms.py).
const contractBlocks = {
  'contract_activities': ('activities', 1500), 'contract_schedule': ('schedule', 160), 'contract_requirements': ('requirements', 550),
  'contract_rights': ('rights_obligations', 1650), 'contract_protection': ('protection', 400),
};
const _who = {'volunteer_address': 'address', 'volunteer_phone': 'phone', 'volunteer_email': 'email', 'volunteer_cnp': 'cnp'};
final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$'), _phone = RegExp(r'^\+?[0-9][0-9 ().-]{5,19}$');

/// The Romanian CNP: 13 digits, the last one the check digit.
bool validCnp(String value) {
  if (!RegExp(r'^[1-9]\d{12}$').hasMatch(value)) return false;
  const weights = '279146358279';
  var sum = 0;
  for (var i = 0; i < weights.length; i++) { sum += int.parse(weights[i]) * int.parse(value[i]); }
  return (sum % 11 == 10 ? 1 : sum % 11) == int.parse(value[12]);
}

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

/// Whole months from the start to the end (the end being the day before the same date months later, or that date).
String contractMonths(String start, String end) {
  final a = DateTime.tryParse('${start}T12:00:00Z'), b = DateTime.tryParse('${end}T12:00:00Z');
  if (a == null || b == null) return '';
  final months = ((b.difference(a).inDays + 1) / 30.44).round();
  return months > 0 ? '$months' : '';
}

/// The last day of a contract of [months] months from [start].
String contractEnd(String start, int months) {
  final d = DateTime.tryParse('${start}T12:00:00Z');
  if (d == null) return '';
  return _iso(DateTime.utc(d.year, d.month + months, d.day, 12).subtract(const Duration(days: 1)));
}

class ContractSheetEditor extends StatefulWidget {
  const ContractSheetEditor({super.key, required this.access, this.contract, this.studentId});
  final RegAccess access;
  final Map<String, dynamic>? contract;
  final int? studentId;
  @override
  State<ContractSheetEditor> createState() => _ContractSheetEditorState();
}

class _ContractSheetEditorState extends State<ContractSheetEditor> {
  late int? _student = widget.studentId ?? (widget.contract == null ? null : toInt(widget.contract!['student_id']));
  RegAccess get a => widget.access;
  String get _title => widget.contract == null ? 'Contract nou' : 'Editează';

  Future<Map<String, dynamic>> _load() async {
    final people = asList(asMap(await regApi.get(regPath(a.orgId, 'people')))['people']);
    final suggestions = await _optional(a.has('contracts_manage'), regPath(a.orgId, 'contracts/suggestions'));
    final student = _student;
    return {
      'people': people,
      'suggestions': asList(suggestions['suggestions']),
      'legal': await _optional(a.isOrg, '/api/volunteer-contracts/org/legal'),
      'defaults': await _optional(a.isOrg && widget.contract == null, '/api/volunteer-contracts/org/defaults'),
      'known': await _optional(student != null && student > 0, regPath(a.orgId, 'contracts/volunteer/$student')),
      'sheets': await loadSheets(),
      'letterhead': await _letterhead(a),
      // The number the register would give it; confirmed, or changed, when the contract is sent.
      'next': await _optional(true, regPath(a.orgId, 'next-numbers')),
    };
  }

  @override
  Widget build(BuildContext context) => _Loading<Map<String, dynamic>>(
        key: ValueKey('contract-$_student'),
        title: _title, load: _load,
        builder: (data) {
          if (widget.contract == null && _student == null) return _PickVolunteer(people: data['people'] as List<Map<String, dynamic>>, onPick: (id) => setState(() => _student = id));
          return _ContractForm(access: a, contract: widget.contract, studentId: _student ?? 0, data: data);
        },
      );
}

/// A contract started without a person asks first for whom: everything on the sheet follows from that answer.
class _PickVolunteer extends StatelessWidget {
  const _PickVolunteer({required this.people, required this.onPick});
  final List<Map<String, dynamic>> people;
  final ValueChanged<int> onPick;
  @override
  Widget build(BuildContext context) {
    final free = people.where((p) => p['student_id'] != null && (p['contract'] == null || asMap(p['contract'])['status'] == 'terminated')).toList();
    return Scaffold(backgroundColor: Pa.ground, body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
      PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 14, [
        Text('Contract nou', style: PaType.h3),
        Text('Rolul, departamentul și coordonatorul se iau din echipă; datele lui se completează singure pe contract.', style: PaType.sub),
        if (free.isEmpty) const PaNote('Toți voluntarii activi au deja un contract.')
        else ...[
          Text('Pentru cine este contractul?', style: PaType.text(14, weight: FontWeight.w600)),
          CustomSelect(value: null, placeholder: 'Alege', options: [for (final p in free) ('${p['student_id']}', str(p['full_name']))], onChanged: (v) => onPick(int.parse(v))),
        ],
        Align(alignment: Alignment.centerLeft, child: PaButton('Renunță', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => Navigator.of(context).pop(false))),
      ])),
    ])));
  }
}

class _ContractForm extends StatefulWidget {
  const _ContractForm({required this.access, required this.contract, required this.studentId, required this.data});
  final RegAccess access;
  final Map<String, dynamic>? contract;
  final int studentId;
  final Map<String, dynamic> data;
  @override
  State<_ContractForm> createState() => _ContractFormState();
}

class _ContractFormState extends State<_ContractForm> {
  late final Map<String, String> _draft = _start();
  late final Map<String, String> _details = {
    'address': str(_known['address']), 'phone': str(_known['phone']), 'email': str(_known['email']), 'cnp': '',
  };
  bool _dirty = false;
  int _step = 0, _reached = 0;

  RegAccess get a => widget.access;
  Map<String, dynamic> get _known => asMap(widget.data['known']);

  Map<String, String> _start() {
    final contract = widget.contract ?? const <String, dynamic>{};
    final suggested = asMap((widget.data['suggestions'] as List<Map<String, dynamic>>).where((s) => toInt(s['student_id']) == widget.studentId).firstOrNull?['draft']);
    final draft = {for (final k in _draftKeys) k: str(contract[k])};
    for (final k in _draftKeys) {
      final v = str(suggested[k]);
      if (v.trim().isNotEmpty) draft[k] = v;
    }
    for (final k in ['start_date', 'end_date']) {
      if (draft[k]!.length > 10) draft[k] = draft[k]!.substring(0, 10);
    }
    if (draft['start_date']!.isEmpty) draft['start_date'] = todayIso();
    if (draft['end_date']!.isEmpty) draft['end_date'] = contractEnd(draft['start_date']!, toInt(a.settings['contract_months'], 12));
    // The organization's default texts fill a new draft that has none.
    final defaults = asMap(widget.data['defaults']);
    for (final k in ['rights_obligations', 'protection']) {
      if (draft[k]!.isEmpty) draft[k] = str(defaults[k]);
    }
    return draft;
  }

  // What the organization's settings do not have yet (IBAN, bank, e-mail) is written on the sheet and kept in the settings.
  static const _org = {'org_iban': 'iban', 'org_bank': 'bank_name', 'org_email': 'contact_email'};
  late final _orgMissing = {for (final e in _org.entries) if (a.isOrg && str(a.settings[e.value]).trim().isEmpty) e.key};
  final _orgWritten = <String, String>{};

  void _set(String key, String value) => setState(() {
        _dirty = true;
        if (_orgMissing.contains(key)) {
          _orgWritten[key] = key == 'org_iban' ? value.toUpperCase().replaceAll(RegExp(r'\s+'), '') : value;
        } else if (_who.containsKey(key)) {
          _details[_who[key]!] = key == 'volunteer_cnp' ? value.replaceAll(RegExp(r'\D'), '') : value;
        } else if (key == 'contract_months') {
          final n = int.tryParse(value) ?? 0;
          if (n > 0 && n <= 120 && _draft['start_date']!.isNotEmpty) _draft['end_date'] = contractEnd(_draft['start_date']!, n);
          _months = value;
        } else if (key == 'contract_start_date') {
          if (value.isEmpty) return;
          // A new start keeps the duration written at Art. 3: the end moves with it.
          final months = int.tryParse(contractMonths(_draft['start_date']!, _draft['end_date']!)) ?? toInt(a.settings['contract_months'], 12);
          _draft['start_date'] = value;
          _draft['end_date'] = contractEnd(value, months);
        } else if (contractBlocks.containsKey(key)) {
          _draft[contractBlocks[key]!.$1] = value;
        } else {
          _draft[key] = value;
        }
      });

  /// What is typed in the duration box while it does not give a period (empty, or out of range).
  String? _months;

  Future<bool> _save({bool close = true}) async {
    final body = <String, dynamic>{for (final k in _draftKeys) if (_draft[k]!.trim().isNotEmpty) k: _draft[k]!.trim()};
    final collect = _collectCnp;
    final details = {for (final e in _details.entries) if (e.value.trim().isNotEmpty && (e.key != 'cnp' || collect)) e.key: e.value.trim()};
    if (details.isNotEmpty) body['volunteer'] = details;
    try {
      final settings = {for (final e in _orgWritten.entries) if (e.value.trim().isNotEmpty) _org[e.key]!: e.value.trim()};
      if (settings.isNotEmpty) {
        await regApi.patch<dynamic>(regPath(a.orgId, 'settings'), settings);
        a.settings.addAll(settings);
      }
      final contract = widget.contract;
      if (contract != null) {
        await regApi.patch<dynamic>(regPath(a.orgId, 'contracts/${contract['id']}'), body);
      } else {
        await regApi.post<dynamic>(regPath(a.orgId, 'contracts'), {'student_id': widget.studentId, ...body});
      }
    } catch (e) {
      toast(regError(e), error: true);
      return false;
    }
    _saved = true;
    if (mounted) setState(() => _dirty = false);
    if (close) {
      toast('Salvat.', success: true);
      if (mounted) Navigator.of(context).pop(true);
    }
    return true;
  }

  /// A step already saved is reported to the page that asked, even when the person leaves from a later one.
  bool _saved = false;
  bool get _collectCnp => truthy(_known['collect_cnp'] ?? a.settings['collect_cnp']);

  @override
  Widget build(BuildContext context) {
    final sheets = widget.data['sheets'] as Map<String, SheetTemplate>;
    final legal = asMap(widget.data['legal']);
    final person = (widget.data['people'] as List<Map<String, dynamic>>).where((p) => toInt(p['student_id']) == widget.studentId).firstOrNull;
    final contract = widget.contract ?? const <String, dynamic>{};
    final collect = _collectCnp;
    const legalSource = 'Datele legale ale organizației', settingsSource = 'Setările registrului', register = 'registru; se confirmă la trimitere, unde îl poți schimba';
    final months = _months ?? contractMonths(_draft['start_date']!, _draft['end_date']!);
    final values = <String, String>{
      'department_name': _draft['department_name']!, 'contract_months': months,
      'org_name': str(legal['legal_name']), 'org_office': str(legal['registered_office']), 'org_fiscal_code': str(legal['fiscal_code']),
      'legal_rep_name': str(legal['legal_rep_name']), 'legal_rep_title': str(legal['legal_rep_title']), 'org_signing_label': str(legal['name'], str(legal['legal_name'])),
      'org_iban': _orgWritten['org_iban'] ?? str(a.settings['iban']), 'org_bank': _orgWritten['org_bank'] ?? str(a.settings['bank_name']),
      'volunteer_name': str(asMap(contract['volunteer_identity'])['legal_name'], str(person?['full_name'], str(contract['student_name']))),
      'volunteer_address': _details['address']!, 'volunteer_phone': _details['phone']!, 'volunteer_email': _details['email']!, 'volunteer_cnp': _details['cnp']!,
      'contract_number': str(contract['register_number'], str(asMap(widget.data['next'])['contract'])),
      'contract_date': str(contract['registered_at']).length >= 10 ? str(contract['registered_at']).substring(0, 10) : todayIso(),
      'org_email': _orgWritten['org_email'] ?? str(a.settings['contact_email']), 'contract_start_date': _draft['start_date']!,
      for (final e in contractBlocks.entries) e.key: _draft[e.value.$1]!,
    };
    final slots = <String, SlotDef>{
      'department_name': const SlotDef('Departamentul', edit: 'text', required: true, maxLength: 150),
      'contract_months': const SlotDef('Durata contractului (luni)', edit: 'number', required: true, maxLength: 3),
      'org_name': const SlotDef('Denumirea organizației', source: legalSource), 'org_office': const SlotDef('Sediul', source: legalSource),
      'org_fiscal_code': const SlotDef('Codul fiscal', source: legalSource), 'legal_rep_name': const SlotDef('Reprezentantul legal', source: legalSource),
      'legal_rep_title': const SlotDef('Funcția reprezentantului', source: legalSource), 'org_signing_label': const SlotDef('Denumirea scurtă', source: legalSource),
      'org_iban': _orgMissing.contains('org_iban') ? const SlotDef('IBAN', edit: 'text', maxLength: 34) : const SlotDef('IBAN', source: settingsSource),
      'org_bank': _orgMissing.contains('org_bank') ? const SlotDef('Banca', edit: 'text', maxLength: 100) : const SlotDef('Banca', source: settingsSource),
      'volunteer_name': const SlotDef('Numele voluntarului', source: 'Voluntar'),
      'volunteer_address': const SlotDef('Domiciliul', edit: 'text', maxLength: 300, placeholder: 'localitatea, strada, nr., bl., ap., județul'),
      'volunteer_cnp': collect ? SlotDef('CNP', edit: 'number', maxLength: 13, placeholder: truthy(_known['has_cnp']) ? 'CNP salvat (scrie altul doar ca să-l schimbi)' : '13 cifre')
          : const SlotDef('CNP (nu se cere)', source: 'Organizația nu cere CNP-ul'),
      'volunteer_email': const SlotDef('E-mailul', edit: 'text', maxLength: 255), 'volunteer_phone': const SlotDef('Telefonul', edit: 'text', maxLength: 20),
      'contract_number': const SlotDef('Nr.', source: register), 'contract_date': const SlotDef('data', source: register),
      'org_email': _orgMissing.contains('org_email') ? const SlotDef('E-mailul organizației', edit: 'text', maxLength: 255) : const SlotDef('E-mailul organizației', source: settingsSource), 'contract_start_date': const SlotDef('Data începerii', edit: 'date', required: true),
      'dues_active_text': const SlotDef('suma și perioada cotizației', source: 'Cotizații'),
      'contract_activities': const SlotDef('Activități (fișa de voluntariat)', edit: 'rich', required: true, maxLength: 1500),
      'contract_schedule': const SlotDef('Program', edit: 'rich', required: true, maxLength: 160),
      'contract_requirements': const SlotDef('Cerințe profesionale și de sănătate', edit: 'rich', maxLength: 550),
      'contract_rights': const SlotDef('Drepturi și obligații', edit: 'rich', required: true, maxLength: 1650),
      'contract_protection': const SlotDef('Fișa de protecție', edit: 'rich', required: true, maxLength: 400),
    };
    // What is wrong with what is written, field by field: shown on the field, listed when Save is pressed.
    final wrong = <String, String>{};
    final n = int.tryParse(months) ?? 0;
    if (months.isNotEmpty && !(n >= 1 && n <= 120)) wrong['contract_months'] = 'Durata e între 1 și 120 de luni';
    final address = _details['address']!.trim(), phone = _details['phone']!.trim(), email = _details['email']!.trim();
    if (address.isNotEmpty && address.length < 5) wrong['volunteer_address'] = 'Domiciliul are cel puțin 5 caractere';
    if (phone.isNotEmpty && !_phone.hasMatch(phone)) wrong['volunteer_phone'] = 'Telefonul nu este valid (cifre, eventual +, spații)';
    if (email.isNotEmpty && !_email.hasMatch(email)) wrong['volunteer_email'] = 'E-mailul nu este valid';
    final iban = _orgWritten['org_iban'] ?? '', orgEmail = (_orgWritten['org_email'] ?? '').trim();
    if (iban.isNotEmpty && !RegExp(r'^[A-Z]{2}\d{2}[A-Z0-9]{11,30}$').hasMatch(iban)) wrong['org_iban'] = 'IBAN-ul nu e corect: țara, 2 cifre, apoi codul băncii și contul, fără spații.';
    if (orgEmail.isNotEmpty && !_email.hasMatch(orgEmail)) wrong['org_email'] = 'E-mailul nu este valid';
    if (collect && _details['cnp']!.isNotEmpty && !validCnp(_details['cnp']!)) wrong['volunteer_cnp'] = 'CNP-ul nu este valid: 13 cifre, cu cifra de control corectă';
    for (final e in contractBlocks.entries) {
      if (values[e.key]!.length > e.value.$2) wrong[e.key] = '${slots[e.key]!.label}: cel mult ${e.value.$2} caractere';
    }
    for (final e in wrong.entries) { slots[e.key] = slots[e.key]!.withError(e.value); }
    // The documents, one per step: the contract, then each annex. A value written on one is the same on every other.
    const labels = ['Contractul', 'Anexa 1 · Fișa de voluntariat', 'Anexa 2 · Fișa de protecție', 'Anexa 3 · GDPR'];
    final templates = [sheets['contract']!, ...sheets['fisa']!.parts];
    final documents = [
      for (final (i, template) in templates.indexed) () {
        final keys = template.slots;
        final empty = [for (final k in keys) if (slots[k]?.edit != null && slots[k]!.required && (values[k] ?? '').trim().isEmpty) slots[k]!.label];
        final problems = <String>{...empty.map((f) => '$f e obligatoriu'), for (final k in keys) if (wrong.containsKey(k)) wrong[k]!}.toList();
        return (template: template, label: i < labels.length ? labels[i] : 'Fișă de voluntariat', missing: empty.length, problems: problems);
      }(),
    ];
    final step = _step.clamp(0, documents.length - 1);
    final last = step == documents.length - 1;
    // At the last step every document is checked again: what was changed after it was passed is listed with its name.
    final shown = last ? [for (final (i, d) in documents.indexed) ...(i == step ? d.problems : d.problems.map((p) => '${d.label}: $p'))] : documents[step].problems;
    final missing = last ? documents.fold(0, (sum, d) => sum + d.missing) : documents[step].missing;
    final current = documents[step];

    return SheetFrame(
      // Also true when the person leaves after a step was saved.
      leaveResult: () => _saved,
      title: widget.contract == null ? 'Contract nou' : 'Editează',
      subject: values['volunteer_name']!.isEmpty ? null : values['volunteer_name'],
      missing: missing, problems: shown, dirty: _dirty,
      onSave: () => _save(),
      steps: SheetSteps(
        labels: [for (final d in documents) d.label], current: step,
        done: [for (final (i, d) in documents.indexed) i < _reached && d.problems.isEmpty],
        go: (to) => setState(() => _step = to),
        // A draft already in the register keeps what was written at every step; a new one is created at the last.
        next: () async {
          if (widget.contract != null && _dirty && !await _save(close: false)) return;
          if (!mounted) return;
          setState(() { _step = (step + 1).clamp(0, documents.length - 1); if (_step > _reached) _reached = _step; });
        },
      ),
      sheet: (checked, problemKey) => DocumentSheet(key: ValueKey('contract-step-$step'), template: current.template, slots: slots, values: values, onChanged: _set,
          previewTemplate: step == 0 ? current.template : sheets['fisa'],
          label: '${current.label}, de completat', letterhead: widget.data['letterhead'] as Uint8List?, checked: checked, problemKey: problemKey),
    );
  }
}

// ── The certificate and its activity report ─────────────────────────────────

class CertificateRow {
  CertificateRow.fromPreview(Map<String, dynamic> row)
      : group = str(row['group']),
        hoursIds = [for (final id in row['hours_ids'] as List) toInt(id)],
        minutes = toInt(row['minutes']),
        activities = TextEditingController(text: str(row['activities'])),
        results = TextEditingController(text: str(row['results']));
  final String group;
  final List<int> hoursIds;
  final int minutes;
  final TextEditingController activities, results;
}

class CertificateSheetEditor extends StatelessWidget {
  const CertificateSheetEditor({super.key, required this.access, required this.contract, this.proposal, this.replaces, this.person});
  final RegAccess access;
  final Map<String, dynamic> contract;
  final Map<String, dynamic>? proposal;
  /// The certificate this one corrects (replaces_document_id).
  final int? replaces;
  /// A volunteer without a contract (id, name, student_id): the report alone.
  final Map<String, dynamic>? person;

  @override
  Widget build(BuildContext context) => _Loading<Map<String, dynamic>>(
        title: replaces != null ? 'Rectifică certificatul și raportul' : person != null ? 'Emite raportul de activitate' : 'Emite certificat',
        load: () async => {
          'evaluations': person != null ? <Map<String, dynamic>>[] : asList((await _optional(true, regPath(access.orgId, 'contracts/${contract['id']}/evaluations')))['evaluations']),
          // The contract as the register has it: its number, dates and the volunteer's legal name.
          'contract': person != null ? const <String, dynamic>{} : asList((await _optional(true, regPath(access.orgId, 'contracts')))['contracts']).where((c) => toInt(c['id']) == toInt(contract['id'])).firstOrNull ?? contract,
          'person': person, 'replaces': replaces,
          'legal': await _optional(access.isOrg, '/api/volunteer-contracts/org/legal'),
          'sheets': await loadSheets(),
          'letterhead': await _letterhead(access),
          'next': await _optional(true, regPath(access.orgId, 'next-numbers')),
        },
        builder: (data) => _CertificateForm(access: access, data: data, initial: proposal),
      );
}

class _CertificateForm extends StatefulWidget {
  const _CertificateForm({required this.access, required this.data, this.initial});
  final RegAccess access;
  final Map<String, dynamic> data;
  final Map<String, dynamic>? initial;
  @override
  State<_CertificateForm> createState() => _CertificateFormState();
}

class _CertificateFormState extends State<_CertificateForm> {
  final _key = newClientKey();
  late Map<String, dynamic>? _proposal = widget.initial;
  late String _from = _day(widget.initial?['period_start']), _to = _day(widget.initial?['period_end']);
  Map<String, dynamic>? _preview;
  String? _error;
  int _read = 0;
  final _texts = <String, String>{};
  final _controllers = <String, TextEditingController>{};
  List<CertificateRow> _rows = [];
  bool _dirty = false;
  late int _step = _person == null ? 0 : 1;

  RegAccess get a => widget.access;
  Map<String, dynamic> get _contract => asMap(widget.data['contract']);
  Map<String, dynamic>? get _person => widget.data['person'] == null ? null : asMap(widget.data['person']);
  int? get _replaces => widget.data['replaces'] as int?;
  String get _path => regPath(a.orgId, _person != null ? 'persons/${_person!['id']}' : 'contracts/${_contract['id']}');
  static String _day(Object? v) => str(v).length >= 10 ? str(v).substring(0, 10) : '';

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() {
    for (final c in _controllers.values) { c.dispose(); }
    for (final r in _rows) { r.activities.dispose(); r.results.dispose(); }
    super.dispose();
  }

  Future<void> _load() async {
    final read = ++_read;
    try {
      final p = asMap(await regApi.get('$_path/${_person != null ? 'report-preview' : 'certificate-preview'}', {'from': _from.isEmpty ? null : _from, 'to': _to.isEmpty ? null : _to}));
      if (!mounted || read != _read) return;
      // What was written on a group's row stays when the hours are read again.
      final written = {for (final r in _rows) r.group: (r.activities.text, r.results.text)};
      final old = _rows;
      final rows = [for (final row in asList(p['rows'])) CertificateRow.fromPreview(row)];
      for (final r in rows) {
        final mine = written[r.group];
        if (mine != null && _dirty) { r.activities.text = mine.$1; r.results.text = mine.$2; }
      }
      setState(() { _preview = p; _rows = rows; _error = null; });
      WidgetsBinding.instance.addPostFrameCallback((_) { for (final r in old) { r.activities.dispose(); r.results.dispose(); } });
    } catch (e) {
      if (mounted && read == _read) setState(() => _error = regError(e));
    }
  }

  void _choose(Map<String, dynamic>? item) {
    setState(() { _proposal = item; _from = _day(item?['period_start']); _to = _day(item?['period_end']); _texts.clear(); });
    for (final c in _controllers.entries) { c.value.text = _text(c.key); }
    _load();
  }

  /// What a text says: written here, else the proposal's, else what the server suggests.
  String _text(String name) {
    if (_texts.containsKey(name)) return _texts[name]!;
    final proposal = _proposal;
    // The coordinator is the person who proposed; a proposal written from the organization's account names no one.
    if (proposal != null && name != 'coordinator_name') return str(proposal[name]);
    if (proposal != null && proposal['author_id'] != null && toInt(proposal['author_id']) != a.orgId) return str(proposal['author_name']);
    return str(asMap(_preview?['suggested'])[name]);
  }

  TextEditingController _controller(String name) => _controllers.putIfAbsent(name, () => TextEditingController(text: _text(name)));
  void _setText(String name, String value) => setState(() { _dirty = true; _texts[name] = value; });

  Map<String, dynamic> _reportDraft(Map<String, dynamic> p) => {
        'period_start': p['period_start'], 'period_end': p['period_end'],
        'rows': [for (final r in _rows) {'group': r.group, 'activities': r.activities.text.trim(), 'results': r.results.text.trim(), 'minutes': r.minutes, 'hours_ids': r.hoursIds}],
        'skills': _text('skills').trim(), 'evaluation': _text('evaluation').trim(), 'coordinator_name': _text('coordinator_name').trim(),
        if ((_texts['secretary_name'] ?? '').trim().isNotEmpty) 'secretary_name': _texts['secretary_name']!.trim(),
        if (_proposal != null) 'evaluation_results': _text('results').trim(),
      };

  String get _issueLabel => _person != null ? 'Emite raportul de activitate' : 'Emite certificat';

  /// CertificateSheetEditor.tsx: the number is asked last (NumberSheet), the next free one written in.
  Future<void> _issue() async {
    final p = _preview;
    if (p == null) return;
    final person = _person;
    final issued = await askDocumentNumber(context, a, kind: person != null ? 'activity_report' : 'certificate', title: _issueLabel, submit: _issueLabel, done: null,
        onSubmit: (n) => regApi.post<dynamic>(person != null ? '$_path/activity-reports' : '$_path/certificates', {
              ..._reportDraft(p), 'number': ?n, 'idempotency_key': _key,
              if (person == null) 'replaces_document_id': ?_replaces,
              if (person == null && _proposal != null) 'evaluation_id': _proposal!['id'],
            }));
    if (!issued) return;
    toast(person != null ? 'Gata.' : 'Certificatul și raportul au fost emise.', success: true);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final sheets = widget.data['sheets'] as Map<String, SheetTemplate>;
    final legal = asMap(widget.data['legal']), contract = _contract, p = _preview;
    const register = 'Registru, la emitere', fromContract = 'Contractul', legalSource = 'Datele legale ale organizației', settingsSource = 'Setările registrului';
    const slots = <String, SlotDef>{
      'coordinator_name': SlotDef('Coordonator', edit: 'text', required: true, maxLength: 150),
      'secretary_name': SlotDef('Secretar General', edit: 'text', maxLength: 150),
      'coordinator_title': SlotDef('Calitatea coordonatorului', source: 'Documentul'),
      'document_number': SlotDef('Nr.', source: register), 'document_date': SlotDef('data', source: register),
      'certificate_number': SlotDef('Nr. certificatului', source: register), 'certificate_date': SlotDef('data certificatului', source: register),
      'contract_number': SlotDef('Nr. contractului', source: fromContract), 'contract_date': SlotDef('data contractului', source: fromContract),
      'volunteer_name': SlotDef('Numele voluntarului', source: fromContract), 'volunteer_cnp': SlotDef('CNP', source: 'Voluntar'),
      'org_name': SlotDef('Denumirea organizației', source: legalSource), 'org_office': SlotDef('Sediul', source: legalSource),
      'org_fiscal_code': SlotDef('Codul fiscal', source: legalSource), 'org_iban': SlotDef('IBAN', source: settingsSource), 'org_bank': SlotDef('Banca', source: settingsSource),
      'legal_rep_name': SlotDef('Reprezentantul legal', source: legalSource), 'legal_rep_title': SlotDef('Funcția reprezentantului', source: legalSource),
      'period': SlotDef('Perioada', source: 'Mai jos'), 'hours_number': SlotDef('Total confirmat', source: 'Jurnalul de ore'),
    };
    final minutes = toInt(p?['total_minutes']);
    final hours = (minutes / 60 * 100).round() / 100;
    final values = <String, String>{
      'document_number': str(asMap(widget.data['next'])[_person != null ? 'activity_report' : 'certificate']), 'document_date': todayIso(),
      'coordinator_name': _text('coordinator_name'), 'secretary_name': _texts['secretary_name'] ?? '', 'coordinator_title': 'Coordonator',
      'contract_number': str(contract['register_number']), 'contract_date': _day(contract['registered_at']),
      'volunteer_name': str(asMap(contract['volunteer_identity'])['legal_name'], str(contract['student_name'], str(contract['volunteer_name'], str(_person?['name'])))),
      'org_name': str(legal['legal_name']), 'org_office': str(legal['registered_office']), 'org_fiscal_code': str(legal['fiscal_code']),
      'org_iban': str(a.settings['iban']), 'org_bank': str(a.settings['bank_name']), 'legal_rep_name': str(legal['legal_rep_name']), 'legal_rep_title': str(legal['legal_rep_title']),
      'period': p == null ? '' : '${fmtDay(p['period_start'])} – ${fmtDay(p['period_end'])}',
      'hours_number': p == null ? '' : (hours == hours.roundToDouble() ? '${hours.toInt()}' : '$hours'.replaceAll('.', ',')),
    };
    final missingList = [for (final m in (p?['missing'] as List? ?? const [])) '$m'];
    final missingFirst = (p == null ? 1 : missingList.length + (minutes == 0 ? 1 : 0)) + (values['coordinator_name']!.trim().isEmpty ? 1 : 0);
    final missingReport = _rows.where((r) => r.activities.text.trim().isEmpty).length;
    final onReport = _step == 1;
    final proposals = (widget.data['evaluations'] as List<Map<String, dynamic>>).where((e) => e['certificate_id'] == null).toList();

    Widget reportFields() => RegCol(gap: 16, [
          for (final r in _rows) RegCol(gap: 8, [
            Text('${r.group} · ${fmtMinutes(r.minutes)}', style: PaType.title),
            PaTextField(label: 'Activități și responsabilități', controller: r.activities, maxLines: 3, maxLength: 2000, onChanged: (_) => setState(() => _dirty = true)),
            PaTextField(label: 'Rezultate', controller: r.results, maxLines: 3, maxLength: 2000, onChanged: (_) => setState(() => _dirty = true)),
          ]),
          if (_proposal != null) PaTextField(label: 'Sinteza rezultatelor', controller: _controller('results'), maxLines: 4, maxLength: 5000, onChanged: (v) => _setText('results', v)),
          PaTextField(label: 'Competențe dobândite', controller: _controller('skills'), maxLines: 4, maxLength: 5000, onChanged: (v) => _setText('skills', v)),
          PaTextField(label: 'Evaluare', controller: _controller('evaluation'), maxLines: 4, maxLength: 5000, onChanged: (v) => _setText('evaluation', v)),
        ]);

    Widget below() {
      if (onReport && _person == null) return reportFields();
      final period = RegCol(gap: 16, [
        if (proposals.isNotEmpty || _proposal != null) RegCol(gap: 6, [
          Text('Propunerea coordonatorului', style: PaType.text(14, weight: FontWeight.w600)),
          CustomSelect(value: '${_proposal?['id'] ?? ''}', placeholder: 'Fără propunere',
              options: [('', 'Fără propunere'), for (final e in proposals) ('${e['id']}', '${e['author_name']} · ${fmtDay(e['period_start'])} – ${fmtDay(e['period_end'])}')],
              onChanged: (v) => _choose(proposals.where((e) => '${e['id']}' == v).firstOrNull)),
        ]),
        // A proposal fixes its period.
        for (final (label, current, set) in [('De la', _from.isEmpty ? _day(p?['period_start']) : _from, (String v) => _from = v), ('Până la', _to.isEmpty ? _day(p?['period_end']) : _to, (String v) => _to = v)])
          RegCol(gap: 6, [
            Text(label, style: PaType.text(14, weight: FontWeight.w600)),
            if (_proposal != null) Text(fmtDay(current), style: PaType.sub)
            else UiDatePicker(value: current, onChanged: (v) { setState(() => set(v)); _load(); }),
          ]),
        if (_error != null) PaError(message: _error, onRetry: _load)
        else if (p == null) const PaSkeleton(height: 84)
        else RegCol(gap: 12, [
          Align(alignment: Alignment.centerLeft, child: RegAction('Recalculează', _load)),
          Text('Total confirmat: ${fmtMinutes(minutes)}', style: PaType.title),
          LedgerLines(lines: asList(p['lines']), excluded: asList(p['excluded'])),
          if (missingList.isNotEmpty) PaNote('Lipsesc: ${missingList.join(', ')}', tone: PaNoteTone.amber),
        ]),
      ]);
      // Without a contract the period and the report's texts are on one page.
      return _person == null ? period : RegCol(gap: 16, [period, reportFields()]);
    }

    final noContractMissing = missingReport + (p == null ? 1 : missingList.length + (minutes == 0 ? 1 : 0));
    return SheetFrame(
      title: _replaces != null ? 'Rectifică certificatul și raportul' : _issueLabel, subject: values['volunteer_name']!.isEmpty ? null : values['volunteer_name'],
      missing: _person != null ? noContractMissing : onReport ? missingFirst + missingReport : missingFirst, dirty: _dirty, busy: p == null,
      saveLabel: _issueLabel, onSave: _issue,
      belowHint: 'Totalul vine din jurnalul de ore. Ca să-l schimbi, corectează sursa.',
      steps: _person != null ? null : SheetSteps(labels: const ['Certificatul', 'Anexa 1 · Raportul de activitate'], current: _step, done: [_step > 0 && missingFirst == 0, false],
          go: (to) => setState(() => _step = to), next: () async => setState(() => _step = 1)),
      sheet: (checked, problemKey) => onReport
          ? DocumentSheet(key: const ValueKey('report'), template: sheets['raport']!, slots: slots, label: 'Raport de activitate, de completat',
              previewPaper: p == null ? null : (_) => RegPdfView(path: '$_path/activity-report-preview', name: 'Raport de activitate', draft: _reportDraft(p)),
              values: {...values, 'certificate_number': values['document_number']!, 'certificate_date': values['document_date']!}, letterhead: widget.data['letterhead'] as Uint8List?, after: ActivityReport(grid: sheets['raport']!.paper.first.table!, rows: _rows, total: minutes, skills: _text('skills'), evaluation: _text('evaluation'), values: values))
          : DocumentSheet(key: const ValueKey('certificate'), template: sheets['certificat']!, slots: slots, values: values, onChanged: _setText,
              label: 'Certificatul de voluntariat, de completat', letterhead: widget.data['letterhead'] as Uint8List?, checked: checked, problemKey: problemKey),
      below: below(),
    );
  }
}

/// What the report continues with after its form: the table of the work, the skills, the evaluation and who signs.
class ActivityReport extends StatelessWidget {
  const ActivityReport({super.key, required this.grid, required this.rows, required this.total, required this.skills, required this.evaluation, required this.values});
  final ReportGrid grid;
  final List<CertificateRow> rows;
  final int total;
  final String skills, evaluation;
  final Map<String, String> values;
  @override
  Widget build(BuildContext context) {
    const line = BorderSide(color: Colors.black, width: 2/3);
    const border = TableBorder(top: line, bottom: line, left: line, right: line, horizontalInside: line, verticalInside: line);
    Widget cell(String text, ReportRowStyle style, {bool bold = false, bool center = false, double? size}) => Container(
        constraints: BoxConstraints(minHeight:style.height*4/3), alignment: center ? Alignment.center : Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Text(text, textAlign: center ? TextAlign.center : TextAlign.left,
            style: TextStyle(fontSize: (size ?? style.fontSize)*4/3, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)));
    Widget head(String text) => Padding(padding: const EdgeInsets.only(top: 12), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)));
    Widget sign(String lead, List<String> bold) => Expanded(child: Column(children: [
          Text(lead, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
          for (final b in bold) Text(b, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
        ]));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Table(border: border, defaultVerticalAlignment:TableCellVerticalAlignment.middle,
          columnWidths: {for (final (i,w) in grid.columns.indexed) i: FlexColumnWidth(w)}, children: [
        TableRow(decoration: BoxDecoration(color:grid.header.fill), children: [for (final t in ['Departament sau proiect', 'Activități și responsabilități', 'Rezultate', 'Nr. ore']) cell(t, grid.header, bold: true, center: true)]),
        for (final r in rows) TableRow(decoration:BoxDecoration(color:grid.body.fill), children: [cell(r.group, grid.body, bold: true, center: true), cell(r.activities.text,grid.body), cell(r.results.text,grid.body), cell(fmtMinutes(r.minutes),grid.body,center:true,size:grid.header.fontSize)]),
      ]),
      Table(border:const TableBorder(left:line,right:line,bottom:line,verticalInside:line),
        columnWidths:{0:FlexColumnWidth(grid.columns.take(grid.totalSplit).reduce((a,b)=>a+b)),1:FlexColumnWidth(grid.columns.skip(grid.totalSplit).reduce((a,b)=>a+b))},
        children:[TableRow(decoration: BoxDecoration(color:grid.total.fill), children:[
          cell('TOTAL ORE DE VOLUNTARIAT', grid.total, bold:true, center:true), cell(fmtMinutes(total),grid.total,bold:true,center:true)])]),
      head('III. COMPETENȚE ȘI APTITUDINI DOBÂNDITE'), Text(skills),
      head('IV. EVALUAREA ACTIVITĂȚII DE VOLUNTARIAT'), Text(evaluation),
      const SizedBox(height: 16),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        sign('Coordonator al activității de voluntariat,', [values['coordinator_title']!, values['coordinator_name']!]),
        const SizedBox(width: 8),
        sign(values['org_name']!, [values['legal_rep_title']!, values['legal_rep_name']!]),
        const SizedBox(width: 8),
        sign('Confirm cele înscrise,', ['Voluntar', values['volunteer_name']!]),
      ]),
    ]);
  }
}

// ── The attestation ─────────────────────────────────────────────────────────

class AttestationSheetEditor extends StatefulWidget {
  const AttestationSheetEditor({super.key, required this.access, required this.studentId});
  final RegAccess access;
  final int studentId;
  @override
  State<AttestationSheetEditor> createState() => _AttestationSheetEditorState();
}

class _AttestationSheetEditorState extends State<AttestationSheetEditor> {
  Map<String, dynamic> _next = const {};
  final _draft = {'att_type': 'volunteer', 'att_purpose': '', 'att_hours': 'false'};
  Map<String, dynamic> _text = const {};
  Map<String, SheetTemplate>? _sheets;
  Uint8List? _paper;
  String? _error;
  Timer? _wait;
  bool _dirty = false, _read = false;
  int _asked = 0;
  /// Created by an issue that was then refused: the next press issues the same one.
  int? _made;

  RegAccess get a => widget.access;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { _wait?.cancel(); super.dispose(); }

  /// The text is the server's, the one its PDF prints; it follows the choices.
  Future<void> _load() async {
    final asked = ++_asked;
    try {
      _sheets ??= await loadSheets();
      _paper ??= await _letterhead(a);
      if (_next.isEmpty) _next = await _optional(true, regPath(a.orgId, 'next-numbers'));
      final r = asMap(await regApi.get(regPath(a.orgId, 'attestations/draft'), {
        'student_id': widget.studentId, 'type': _draft['att_type'], 'purpose': _draft['att_purpose']!.trim(), 'include_hours': _draft['att_hours'],
      }));
      if (mounted && asked == _asked) setState(() { _text = asMap(r['values']); _error = null; _read = true; });
    } catch (e) {
      if (mounted && asked == _asked) setState(() => _error = regError(e));
    }
  }

  void _set(String key, String value) {
    setState(() { _dirty = true; _draft[key] = value; });
    // Read again a moment after typing stops, not at every key.
    _wait?.cancel();
    _wait = Timer(const Duration(milliseconds: 350), _load);
  }

  /// AttestationSheetEditor.tsx: its number is asked first (NumberSheet); a number refused keeps the request made, so a
  /// second try does not make another.
  Future<void> _issue() async {
    final issued = await askDocumentNumber(context, a, kind: 'attestation', title: 'Emite adeverința', submit: 'Emite', done: null, onSubmit: (n) async {
      _made ??= toInt(asMap(await regApi.post<dynamic>(regPath(a.orgId, 'attestations'), {
        'student_id': widget.studentId, 'type': _draft['att_type'], 'purpose': _draft['att_purpose']!.trim(), 'include_hours': _draft['att_hours'] == 'true',
      }))['id']);
      await regApi.post<dynamic>(regPath(a.orgId, 'attestations/$_made/issue'), {'idempotency_key': 'attestation-$_made', 'number': ?n});
    });
    if (!issued) return;
    toast('Adeverința a fost emisă.', success: true);
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final template = _sheets?['attestation'];
    const legal = 'Datele legale ale organizației';
    const slots = <String, SlotDef>{
      'att_type': SlotDef('Tipul', edit: 'select', required: true, options: [('member', 'de membru'), ('volunteer', 'de voluntar')]),
      'att_hours': SlotDef('Include orele confirmate', edit: 'select', options: [('true', 'apar'), ('false', 'nu apar')]),
      'att_purpose': SlotDef('Scopul', edit: 'text', required: true, maxLength: 300, placeholder: 'ex. dosar de bursă'),
      'org_name': SlotDef('Denumirea organizației', source: legal), 'org_office': SlotDef('Sediul', source: legal),
      'org_fiscal_code': SlotDef('Codul fiscal', source: legal), 'legal_rep_title': SlotDef('Funcția reprezentantului', source: legal),
      'legal_rep_name': SlotDef('Reprezentantul legal', source: legal),
      'document_number': SlotDef('Nr.', source: 'registru; se confirmă la emitere'), 'document_date': SlotDef('data', source: 'registru; se confirmă la emitere'),
      'attestation_body': SlotDef('Textul adeverinței', source: 'se scrie singur din datele voluntarului și alegerile de mai sus'),
    };
    final values = <String, String>{for (final e in _text.entries) e.key: str(e.value), ..._draft, 'document_number': str(_next['attestation']), 'document_date': todayIso()};
    final missing = _draft['att_purpose']!.trim().length < 2 ? 1 : 0;
    return SheetFrame(
      title: 'Adeverință nouă', subject: str(_text['volunteer_name']).isEmpty ? null : str(_text['volunteer_name']),
      missing: missing, problems: missing > 0 ? const ['Scopul e obligatoriu'] : const [], dirty: _dirty, busy: !_read, saveLabel: 'Emite', onSave: _issue,
      sheet: (checked, problemKey) => _error != null ? PaError(message: _error, onRetry: _load) : template == null ? const PaSkeleton(height: 320)
          : DocumentSheet(template: template, slots: slots, values: values, onChanged: _set, label: 'Adeverință, de completat', letterhead: _paper, checked: checked, problemKey: problemKey),
    );
  }
}

// ── The amendment ───────────────────────────────────────────────────────────

/// The day before the same date, [months] months after [from]: the end of an extension.
String extendedEnd(String from, int months) {
  final d = DateTime.tryParse('${from}T12:00:00Z');
  if (d == null) return '';
  final next = d.add(const Duration(days: 1));
  return _iso(DateTime.utc(next.year, next.month + months, next.day, 12).subtract(const Duration(days: 1)));
}

class AmendmentSheetEditor extends StatelessWidget {
  const AmendmentSheetEditor({super.key, required this.access, required this.contract, this.initial, this.requestId});
  final RegAccess access;
  final Map<String, dynamic> contract;
  final Map<String, String>? initial;
  final int? requestId;
  @override
  Widget build(BuildContext context) => _Loading<Map<String, dynamic>>(
        title: 'Act adițional',
        load: () async => {'legal': await _optional(access.isOrg, '/api/volunteer-contracts/org/legal'), 'sheets': await loadSheets(), 'letterhead': await _letterhead(access)},
        builder: (data) => _AmendmentForm(access: access, contract: contract, data: data, initial: initial, requestId: requestId),
      );
}

class _AmendmentForm extends StatefulWidget {
  const _AmendmentForm({required this.access, required this.contract, required this.data, this.initial, this.requestId});
  final RegAccess access;
  final Map<String, dynamic> contract, data;
  final Map<String, String>? initial;
  final int? requestId;
  @override
  State<_AmendmentForm> createState() => _AmendmentFormState();
}

class _AmendmentFormState extends State<_AmendmentForm> {
  late final _v = <String, String>{'type': '', 'effective_on': todayIso(), 'months': '12', ...?widget.initial};
  bool _dirty = false, _resume = false;

  @override
  Widget build(BuildContext context) {
    final contract = widget.contract, legal = asMap(widget.data['legal']);
    final type = _v['type']!;
    final byDate = type == 'extension' && _v['months'] == 'date';
    String day(Object? v) => str(v).length >= 10 ? str(v).substring(0, 10) : '';
    final endFrom = day(contract['end_date']);
    final computed = type == 'extension' && !byDate && endFrom.isNotEmpty ? extendedEnd(endFrom, int.tryParse(_v['months']!) ?? 12) : '';
    const legalSource = 'Datele legale ale organizației', fromContract = 'Contractul';
    final slots = <String, SlotDef>{
      'type': SlotDef('Tip', edit: 'select', required: true, placeholder: 'alege ce se modifică', options: optionsOf(amendmentTypeLabels)),
      'effective_on': const SlotDef('Produce efecte din', edit: 'date', required: true),
      'months': SlotDef('Prelungire cu', edit: 'select', required: type == 'extension', options: const [('6', '6 luni'), ('12', '12 luni'), ('24', '24 luni'), ('date', 'Altă dată')]),
      'end_date': byDate ? const SlotDef('Noua dată de încetare', edit: 'date', required: true) : const SlotDef('Noua dată de încetare', source: fromContract),
      'suspended_until': const SlotDef('Suspendat până la', edit: 'date'),
      'role_name': SlotDef('Noul rol', edit: 'text', required: type == 'role_change', maxLength: 150),
      'department_name': const SlotDef('Departament', edit: 'text', maxLength: 150),
      'coordinator_name': SlotDef('Noul coordonator', edit: 'text', required: type == 'coordinator_change', maxLength: 150),
      'text': SlotDef('Conținutul modificării', edit: 'rich', required: type == 'other', maxLength: 4000),
      'amendment_number': const SlotDef('Nr.', source: 'Registru'), 'amendment_date': const SlotDef('data', source: 'Registru'),
      'contract_number': const SlotDef('Nr. contractului', source: fromContract), 'contract_date': const SlotDef('data contractului', source: fromContract),
      'volunteer_name': const SlotDef('Numele voluntarului', source: fromContract), 'volunteer_address': const SlotDef('Domiciliul', source: 'Voluntar'),
      'org_name': const SlotDef('Denumirea organizației', source: legalSource), 'org_office': const SlotDef('Sediul', source: legalSource),
      'org_fiscal_code': const SlotDef('Codul fiscal', source: legalSource), 'legal_rep_name': const SlotDef('Reprezentantul legal', source: legalSource),
      'legal_rep_title': const SlotDef('Funcția reprezentantului', source: legalSource),
    };
    final values = <String, String>{
      ..._v, 'end_date': byDate ? _v['end_date'] ?? '' : computed, 'amendment_date': todayIso(),
      'contract_number': str(contract['register_number']), 'contract_date': day(contract['registered_at']),
      'volunteer_name': str(asMap(contract['volunteer_identity'])['legal_name'], str(contract['student_name'])),
      'volunteer_address': str(asMap(contract['volunteer_identity'])['address']),
      'org_name': str(legal['legal_name']), 'org_office': str(legal['registered_office']), 'org_fiscal_code': str(legal['fiscal_code']),
      'legal_rep_name': str(legal['legal_rep_name']), 'legal_rep_title': str(legal['legal_rep_title']),
    };
    final missing = slots.entries.where((e) => e.value.edit != null && e.value.required && (values[e.key] ?? '').trim().isEmpty).toList();

    Future<void> save() async {
      Map<String, dynamic> pick(List<String> names) => {for (final n in names) if ((_v[n] ?? '').trim().isNotEmpty) n: _v[n]!.trim()};
      final newValues = type == 'suspension' && _resume ? <String, dynamic>{'resume': true} : switch (type) {
        'extension' => byDate ? pick(['end_date']) : {'months': int.parse(_v['months']!)},
        'suspension' => pick(['suspended_until', 'text']),
        'role_change' => pick(['role_name', 'department_name']),
        'coordinator_change' => pick(['coordinator_name']),
        _ => pick(['text']),
      };
      // The server names the end of a suspension „until”.
      if (newValues.containsKey('suspended_until')) newValues['until'] = newValues.remove('suspended_until');
      if (newValues.containsKey('text')) newValues['description'] = newValues.remove('text');
      try {
        await regApi.post<dynamic>(regPath(widget.access.orgId, 'contracts/${contract['id']}/amendments'), {'type': type, 'effective_on': _v['effective_on'], 'new_values': newValues, if (widget.requestId != null) 'request_id': widget.requestId});
        toast('Salvat.', success: true);
        if (context.mounted) Navigator.of(context).pop(true);
      } catch (e) {
        toast(regError(e), error: true);
      }
    }

    return SheetFrame(
      title: 'Act adițional · Contract nr. ${contract['register_number'] ?? '—'} · ${values['volunteer_name']}',
      missing: missing.length, problems: [for (final m in missing) '${m.value.label} e obligatoriu'], dirty: _dirty, onSave: save,
      below: type != 'suspension' || contract['status'] != 'suspended' ? null : Row(children: [
        Expanded(child: Text('Reia activitatea (contractul este suspendat)', style: PaType.text(14, weight: FontWeight.w600))),
        const SizedBox(width: 12),
        PaSwitch(value: _resume, label: 'Reia activitatea', onChanged: (v) => setState(() { _resume = v; _dirty = true; })),
      ]),
      lead: type.isNotEmpty ? null : Container(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)),
          child: Text('Primul pas: alege la Art. 1 ce se modifică. Apoi completezi doar clauza care apare; restul vine din contract și din datele organizației.', style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700, height: 1.4))),
      sheet: (checked, problemKey) => DocumentSheet(template: (widget.data['sheets'] as Map<String, SheetTemplate>)['amendment']!, slots: slots, values: values, variant: type,
          onChanged: (key, value) => setState(() { _dirty = true; _v[key] = value; }), label: 'Actul adițional, de completat',
          letterhead: widget.data['letterhead'] as Uint8List?, checked: checked, problemKey: problemKey),
    );
  }
}
