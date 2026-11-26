import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/exports/files.dart';
import '../../core/exports/preview.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../organization/org_register.dart' show registerCsvRows, registerPdf;
import '../student/contract_docs.dart' show ContractDocument;
import 'reg_kit.dart';
import 'reg_work.dart' show LedgerLines;

// Contracts, amendments and certificates: the organization's side and the volunteer's.

const _amendmentValueLabels = {'end_date': 'Noua dată de încetare', 'until': 'Suspendat până la', 'resume': 'Reia activitatea', 'role_name': 'Rol', 'department_name': 'Departament', 'coordinator_name': 'Coordonator', 'description': 'Conținut', 'status': 'Stare'};
const _sheetFields = {'activities': 'Activități', 'schedule': 'Program', 'requirements': 'Cerințe', 'protection': 'Protecție'};
String amendmentValues(Object? values) => [for (final e in asMap(values).entries) if (e.key == 'sheet') ...[
  for (final f in _sheetFields.entries) if (str(asMap(e.value)[f.key]).isNotEmpty) '${f.value}: ${asMap(e.value)[f.key]}',
] else if (str(e.value).isNotEmpty) '${_amendmentValueLabels[e.key] ?? e.key}: ${e.value is bool ? (e.value ? 'da' : 'nu') : str(e.value).contains(RegExp(r'^\d{4}-\d{2}-\d{2}')) ? fmtDay(e.value) : e.value}'].join(' · ');

Future<void> _openSigningPacket(BuildContext context, Map<String, dynamic> contract) =>
    openPrivateFile(context, "/api/registry/contracts/${contract['id']}/signing-packet", "contract-anexe-${contract['register_number'] ?? contract['id']}");

String _contractNumber(Map<String, dynamic> c) => c['register_number'] == null ? 'Neînregistrat' : 'Nr. ${c['register_number']}';
/// In force and ending within 30 days: the register warns.
bool expiresSoon(Map<String, dynamic> c) {
  final end = DateTime.tryParse(str(c['end_date']));
  if (end == null || !['active', 'suspended'].contains(c['status'])) return false;
  final today = DateTime.parse(todayIso());
  return !end.isBefore(today) && end.difference(today).inDays <= 30;
}

String _period(Map<String, dynamic> c) => '${fmtDay(c['start_date'])} – ${c['terminated_at'] != null ? fmtDay(c['terminated_at']) : c['end_date'] != null ? fmtDay(c['end_date']) : 'nedeterminat'}';

List<RegField> _terms(Map<String, dynamic>? c, Map<String, dynamic> defaults) => [
      RegField('activities', 'Activități (fișa de voluntariat)', type: RegType.multiline, required: true, initial: c?['activities']),
      RegField('schedule', 'Program', required: true, initial: c?['schedule']),
      RegField('start_date', 'Data începerii', type: RegType.date, required: true, initial: c?['start_date'] ?? todayIso()),
      RegField('end_date', 'Data încetării', type: RegType.date, initial: c?['end_date'] ?? defaults['end_date']),
      RegField('requirements', 'Cerințe profesionale și de sănătate', type: RegType.multiline, initial: c?['requirements']),
      RegField('coordinator_name', 'Coordonator', initial: c?['coordinator_name'] ?? defaults['coordinator_name']),
    ];

Map<String, dynamic> _clean(Map<String, dynamic> v) => {...v}..removeWhere((_, x) => x == null);

// ── Organization ────────────────────────────────────────────────────────────

class RoleSheets extends StatelessWidget {
  const RoleSheets({super.key, required this.access});
  final RegAccess access;
  String get path => regPath(access.orgId, 'role-sheets');

  Future<bool> _edit(BuildContext context, [Map<String, dynamic>? sheet]) async {
    final response = asMap(await regApi.get('/api/departments/public/${access.orgId}'));
    if (!context.mounted) return false;
    return regForm(context, title: 'Fișă de voluntariat', fields: [
      RegField('role_name', 'Rol', initial: sheet?['role_name']),
      RegField('department_id', 'Departament', type: RegType.select,
        initial: sheet?['department_id']?.toString(), options: [for (final d in asList(response['departments'])) ('${d['id']}', str(d['name']))]),
      for (final field in _sheetFields.entries) RegField(field.key, field.value, type: RegType.multiline,
        required: field.key != 'requirements', initial: sheet?[field.key]),
    ], onSubmit: (v) async {
      final role = str(v['role_name']).trim(), department = int.tryParse(str(v['department_id']));
      if (role.isEmpty && department == null) throw 'Alege departamentul sau completează rolul.';
      final body = {...v, 'role_name': role.isEmpty ? null : role, 'department_id': department};
      if (sheet == null) {
        await regApi.post<dynamic>(path, body);
      } else {
        await regApi.put<dynamic>('$path/${sheet['id']}', body);
      }
    });
  }

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
    load: () async => asList(asMap(await regApi.get(path))['sheets']),
    builder: (context, rows, reload) => RegCol([
      RegAction('Fișă nouă', () async { if (await _edit(context)) { await reload(); } }, icon: 'plus'),
      if (rows.isEmpty) const PaEmpty(icon: 'doc', title: 'Nicio fișă de rol'),
      for (final sheet in rows) RegCard(title: [sheet['role_name'], sheet['department_name']].whereType<String>().join(' · '),
        lines: [for (final f in _sheetFields.entries) if (str(sheet[f.key]).isNotEmpty) '${f.value}: ${sheet[f.key]}'],
        actions: [
          RegAction('Editează', () async { if (await _edit(context, sheet)) { await reload(); } }),
          RegAction('Șterge', () async {
            if (await confirmSheet(context, title: 'Ștergi fișa din bibliotecă?', confirm: 'Șterge', danger: true)) {
              await regApi.delete<dynamic>('$path/${sheet['id']}'); await reload();
            }
          }),
        ]),
    ]),
  );
}

class OrgContracts extends StatefulWidget {
  const OrgContracts({super.key, required this.access});
  final RegAccess access;
  @override
  State<OrgContracts> createState() => _OrgContractsState();
}

class _OrgContractsState extends State<OrgContracts> {
  String _filter = '';
  String _path(String p) => regPath(widget.access.orgId, p);

  Future<List<Map<String, dynamic>>> _suggestions() async {
    final r = asMap(await regApi.get(_path('contracts/suggestions')));
    return asList(r['suggestions'] ?? r['members'] ?? r['people']);
  }

  Future<bool> _draft({Map<String, dynamic>? contract}) async {
    final people = contract == null ? await _suggestions() : const <Map<String, dynamic>>[];
    if (!mounted) return false;
    if (contract == null && people.isEmpty) { toast('Toți membrii au deja un contract.'); return false; }
    Map<String, dynamic>? member;
    if (contract == null) {
      final picked = await regForm(context, title: 'Contract nou', submit: 'Continuă', fields: [RegField('student_id', 'Voluntarul', type: RegType.select, required: true, options: [for (final p in people) ('${p['student_id']}', str(p['full_name'] ?? p['student_name']))])],
          onSubmit: (v) async => member = people.firstWhere((p) => '${p['student_id']}' == v['student_id']));
      if (!picked || !mounted) return false;
    }
    // The draft is filled in from the member's role, department and the organization's defaults.
    final from = contract ?? asMap(member!['draft']);
    return regForm(context, title: contract == null ? 'Contract nou' : 'Editează ciorna', note: member == null ? null : str(member!['full_name']), fields: [
      ..._terms(from, const {}),
      RegField('role_name', 'Rol', initial: from['role_name']), RegField('department_name', 'Departament', initial: from['department_name']),
      RegField('rights_obligations', 'Drepturi și obligații', type: RegType.multiline, required: true, initial: from['rights_obligations']),
      RegField('protection', 'Fișa de protecție', type: RegType.multiline, required: true, initial: from['protection']),
    ], onSubmit: (v) async {
      if (contract == null) {
        await regApi.post<dynamic>(_path('contracts'), _clean({...v, 'student_id': toInt(member!['student_id'])}));
      } else {
        await regApi.patch<dynamic>(_path('contracts/${contract['id']}'), _clean(v));
      }
    });
  }

  Future<bool> _bulk() async {
    final people = await _suggestions();
    if (!mounted) return false;
    if (people.isEmpty) { toast('Toți membrii au deja un contract.'); return false; }
    final chosen = <int>{for (final p in people) toInt(p['student_id'])};
    return regForm(context, title: 'Contracte în masă', submit: 'Creează', header: StatefulBuilder(builder: (ctx, set) => RegCol(gap: 4, [
      for (final p in people) CheckboxListTile(dense: true, contentPadding: EdgeInsets.zero, value: chosen.contains(toInt(p['student_id'])), title: Text(str(p['full_name'] ?? p['student_name'])),
          onChanged: (v) => set(() => v == true ? chosen.add(toInt(p['student_id'])) : chosen.remove(toInt(p['student_id'])))),
    ])), fields: [..._terms(null, const {}), const RegField('send', 'Trimite imediat la semnat', type: RegType.toggle)], onSubmit: (v) async {
      if (chosen.isEmpty) throw 'Alege cel puțin un voluntar.';
      final r = asMap(await regApi.post<dynamic>(_path('contracts/bulk'), _clean({...v, 'student_ids': chosen.toList()})));
      final skipped = asList(r['skipped']).length;
      toast('${(r['created'] as List?)?.length ?? 0} create, ${toInt(r['sent'])} trimise${skipped > 0 ? ', $skipped sărite' : ''}.', success: true);
    });
  }

  Future<bool> _paper() async {
    final people = asList(asMap(await regApi.get(_path('people')))['people']).where((p) => p['student_id'] != null).toList();
    if (!mounted) return false;
    return regForm(context, title: 'Contract pe hârtie', fields: [
      RegField('student_id', 'Voluntarul', type: RegType.select, required: true, options: [for (final p in people) ('${p['student_id']}', str(p['full_name']))]),
      const RegField('register_number', 'Numărul din registru', type: RegType.number, required: true),
      const RegField('registered_on', 'Data înregistrării', type: RegType.date),
      const RegField('volunteer_legal_name', 'Nume din actul de identitate'),
      ..._terms(null, const {}).where((f) => f.key != 'requirements'),
      const RegField('role_name', 'Rol'), const RegField('department_name', 'Departament'), const RegField('paper_note', 'Observații'),
    ], onSubmit: (v) async => regApi.post<dynamic>(_path('contracts/paper'), _clean({...v, 'student_id': toInt(v['student_id'])})));
  }

  Future<void> _register(List<Map<String, dynamic>> rows, {required bool csv}) async {
    if (csv) return saveCsv(registerCsvRows(rows), 'registru-voluntari.csv');
    final legal = widget.access.isOrg ? asMap(await regApi.get('/api/volunteer-contracts/org/legal')) : <String, dynamic>{'legal_name': widget.access.raw['org_name']};
    if (mounted) await previewPdf(context, registerPdf(legal, rows));
  }

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(_path('contracts')))['contracts']),
        builder: (context, rows, reload) {
          final manage = widget.access.has('contracts_manage');
          final shown = rows.where((c) => _filter.isEmpty || c['status'] == _filter).toList();
          Future<void> then(Future<bool> Function() work) async { if (await work()) await reload(); }
          return RegCol([
            RegActions([
              if (manage) RegAction('Contract nou', () => then(_draft), kind: PaBtnKind.blue, icon: 'plus'),
              if (manage) RegAction('Contracte în masă', () => then(_bulk)),
              if (manage) RegAction('Contract pe hârtie', () => then(_paper)),
              RegAction('Registru PDF', () => _register(rows, csv: false)), RegAction('Export CSV', () => _register(rows, csv: true)),
            ]),
            RegChips(items: [('', 'Toate'), ...optionsOf(contractStatusLabels)], value: _filter, onChanged: (v) => setState(() => _filter = v)),
            if (shown.isEmpty) const PaEmpty(icon: 'register', title: 'Niciun contract'),
            for (final c in shown) OrgContractCard(access: widget.access, contract: c, onChanged: reload, onEdit: () => then(() => _draft(contract: c))),
          ]);
        },
      );
}

class OrgContractCard extends StatelessWidget {
  const OrgContractCard({super.key, required this.access, required this.contract, required this.onChanged, required this.onEdit});
  final RegAccess access;
  final Map<String, dynamic> contract;
  final Future<void> Function() onChanged, onEdit;
  String get _path => regPath(access.orgId, 'contracts/${contract['id']}');

  Future<void> _post(String action, String done, [Object? body]) async {
    await regApi.post<dynamic>('$_path/$action', body);
    toast(done, success: true);
    await onChanged();
  }

  Future<void> _terminate(BuildContext context) async {
    if (await regForm(context, title: 'Încetarea contractului', submit: 'Încetează', danger: true, fields: [
      RegField('type', 'Tipul încetării', type: RegType.select, required: true, options: optionsOf(endTypeLabels)),
      const RegField('reason', 'Motivul', type: RegType.multiline), const RegField('ends_on', 'Încetează la', type: RegType.date),
    ], onSubmit: (v) async {
      if (v['type'] == 'denunciation' && v['reason'] == null) throw 'Denunțarea unilaterală trebuie motivată în scris.';
      await regApi.post<dynamic>('$_path/terminate', _clean(v));
    })) { await onChanged(); }
  }

  Future<void> _amend(BuildContext context) async {
    bool is_(Map<String, dynamic> v, String t) => v['type'] == t;
    if (await regForm(context, title: 'Act adițional', fields: [
      RegField('type', 'Tip', type: RegType.select, required: true, options: optionsOf(amendmentTypeLabels)),
      RegField('effective_on', 'Produce efecte din', type: RegType.date, required: true, initial: todayIso()),
      RegField('months', 'Prelungire cu', type: RegType.select, required: true, initial: '12', options: const [('6', '6 luni'), ('12', '12 luni'), ('24', '24 de luni'), ('date', 'Altă dată')], visible: (v) => is_(v, 'extension')),
      RegField('end_date', 'Noua dată de încetare', type: RegType.date, required: true, visible: (v) => is_(v, 'extension') && v['months'] == 'date'),
      RegField('resume', 'Reia activitatea', type: RegType.toggle, visible: (v) => is_(v, 'suspension')),
      RegField('until', 'Suspendat până la', type: RegType.date, visible: (v) => is_(v, 'suspension')),
      RegField('role_name', 'Noul rol', initial: contract['role_name'], visible: (v) => is_(v, 'role_change')),
      RegField('department_name', 'Noul departament', initial: contract['department_name'], visible: (v) => is_(v, 'role_change')),
      RegField('coordinator_name', 'Noul coordonator', required: true, visible: (v) => is_(v, 'coordinator_change')),
      RegField('description', 'Conținutul modificării', type: RegType.multiline, required: true, visible: (v) => is_(v, 'other')),
    ], onSubmit: (v) async {
      final months = v.remove('months');
      final values = _clean(v);
      if (v['type'] == 'extension' && months != null && months != 'date') { values.remove('end_date'); values['months'] = int.parse(str(months)); }
      if (v['type'] != 'extension') values.remove('end_date');
      await regApi.post<dynamic>('$_path/amendments', {'type': values.remove('type'), 'effective_on': values.remove('effective_on'), 'new_values': values});
    })) {
      await onChanged();
    }
  }

  Future<void> _documents(BuildContext context) async {
    final key = newClientKey();
    final kinds = {for (final k in ['contract', 'volunteer_sheet', 'protection_sheet']) k: documentKindLabels[k]!};
    if (await regForm(context, title: 'Generează PDF', submit: 'Generează', fields: [
      RegField('kind', 'Documentul', type: RegType.select, required: true, options: optionsOf(kinds), initial: 'contract'),
    ], onSubmit: (v) async => regApi.post<dynamic>(regPath(access.orgId, 'documents'), {'idempotency_key': '$key-${v['kind']}', 'kind': v['kind'], 'contract_id': contract['id']}))) {
      toast('Documentul se generează. Îl găsești la Documente.', success: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = contract, status = str(c['status']), manage = access.has('contracts_manage');
    final name = str(asMap(c['volunteer_identity'])['legal_name'], str(c['student_name'], str(c['person_name'], 'Voluntar')));
    return RegCard(
      title: name, status: (contractStatusLabels[status] ?? status, toneOf(status)),
      reason: status == 'awaiting_volunteer' ? str(c['return_reason']) : null,
      lines: [
        '${_contractNumber(c)} · ${_period(c)}', [str(c['role_name']), str(c['department_name'])].where((e) => e.isNotEmpty).join(' · '),
        if (c['source'] == 'paper') 'Înregistrat de pe hârtie${truthy(c['has_signed_copy']) ? ' · copie semnată disponibilă' : ''}',
        if (c['volunteer_sign_method'] != null) 'Semnat: ${signMethodLabels[c['volunteer_sign_method']] ?? ''}',
        if (expiresSoon(c)) '⚠ Expiră la ${fmtDay(c['end_date'])}. Se prelungește prin act adițional.',
        if (c['certificate_requested_at'] != null) 'Certificat cerut la ${fmtDay(c['certificate_requested_at'])}',
        if (str(c['close_error']).isNotEmpty) 'Închiderea nu a reușit: ${c['close_error']}',
      ],
      actions: [
        if (manage && status == 'draft') ...[
          RegAction('Trimite la semnat', () async {
            if (await confirmSheet(context, title: 'Trimiți contractul?', message: 'Primește următorul număr din registru și nu se mai poate modifica.', confirm: 'Trimite')) await _post('send', 'Contractul a fost trimis.');
          }, kind: PaBtnKind.blue),
          RegAction('Editează', onEdit, icon: 'edit'),
          RegAction('Șterge', () async {
            if (!await confirmSheet(context, title: 'Ștergi ciorna?', confirm: 'Șterge', danger: true)) return;
            await regApi.delete<dynamic>(_path); await onChanged();
          }, kind: PaBtnKind.red),
        ],
        if (manage && status == 'awaiting_volunteer') RegAction('Primit pe hârtie', () => _post('received-on-paper', 'Contractul a fost marcat ca primit.')),
        if (status == 'awaiting_org') ...[
          if (access.has('signature_apply')) RegAction('Contrasemnează', () async {
            if (await confirmSheet(context, title: 'Contrasemnezi contractul?', message: 'Contractul intră în vigoare.', confirm: 'Contrasemnează')) await _post('countersign', 'Contractul este în vigoare.');
          }, kind: PaBtnKind.em),
          if (manage) RegAction('Întoarce la voluntar', () async { final r = await askReason(context, 'Întoarce la voluntar'); if (r != null) await _post('return', 'Contractul a fost întors.', {'reason': r}); }),
        ],
        if (truthy(c['has_signing_packet'])) RegAction('Contractul și anexele trimise', () => _openSigningPacket(context, c), icon: 'eye'),
        if (manage && status != 'draft') RegAction('Încarcă copia semnată', () async { if (await pickAndUpload('$_path/signed-copy')) await onChanged(); }, icon: 'plus'),
        if (truthy(c['has_signed_copy'])) RegAction('Copia semnată', () => openPrivateFile(context, '/api/registry/contracts/${c['id']}/signed-copy', 'contract-semnat-${c['id']}'), icon: 'eye'),
        if (access.has('documents_issue')) RegAction('Generează PDF', () => _documents(context), icon: 'doc'),
        if (access.has('documents_issue') && (status == 'active' || status == 'terminated' || status == 'suspended')) RegAction('Emite certificat', () async {
          if (await showPaSheet<bool>(context, title: 'Emite certificat', builder: (_) => CertificateForm(access: access, contract: c)) == true) await onChanged();
        }, icon: 'trophy'),
        if (manage && (status == 'active' || status == 'suspended')) ...[RegAction('Act adițional', () => _amend(context)), RegAction('Încetează', () => _terminate(context), kind: PaBtnKind.red)],
        if (manage && str(c['close_error']).isNotEmpty) RegAction('Reia închiderea', () => _post('retry-close', 'Închiderea a fost reluată.')),
      ],
      child: asList(c['amendments']).isEmpty ? null : RegCol(gap: 8, [for (final a in asList(c['amendments'])) OrgAmendment(access: access, amendment: a, onChanged: onChanged)]),
    );
  }
}

class OrgAmendment extends StatelessWidget {
  const OrgAmendment({super.key, required this.access, required this.amendment, required this.onChanged});
  final RegAccess access;
  final Map<String, dynamic> amendment;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final a = amendment, status = str(a['status']), manage = access.has('contracts_manage');
    Future<void> post(String action, [Object? body]) async {
      await regApi.post<dynamic>(regPath(access.orgId, 'amendments/${a['id']}/$action'), body);
      toast('Salvat.', success: true);
      await onChanged();
    }
    return Container(
      padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
      child: RegCol(gap: 6, [
        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('Act adițional${a['number'] != null ? ' nr. ${a['number']}' : ''} · ${amendmentTypeLabels[a['type']] ?? ''}', style: PaType.text(14, weight: FontWeight.w600)),
          PaStatus(amendmentStatusLabels[status] ?? status, tone: toneOf(status)),
        ]),
        Text('Din ${fmtDay(a['effective_on'])}${amendmentValues(a['new_values']).isEmpty ? '' : ' · ${amendmentValues(a['new_values'])}'}', style: PaType.sub),
        if (amendmentValues(a['old_values']).isNotEmpty) Text('Înainte: ${amendmentValues(a['old_values'])}', style: PaType.hint),
        if (str(a['return_reason']).isNotEmpty) Text('Întors: ${a['return_reason']}', style: PaType.hint),
        RegActions([
          if (manage && status == 'draft') RegAction('Trimite la semnat', () => post('send'), kind: PaBtnKind.blue),
          if (status == 'awaiting_org' && access.has('signature_apply')) RegAction('Contrasemnează', () => post('countersign'), kind: PaBtnKind.em),
          if (manage && status == 'awaiting_org') RegAction('Întoarce', () async { final r = await askReason(context, 'Întoarce la voluntar'); if (r != null) await post('return', {'reason': r}); }),
          if (manage && (status == 'awaiting_volunteer' || status == 'awaiting_org' || status == 'active')) RegAction('Încarcă copia semnată', () async { if (await pickAndUpload(regPath(access.orgId, 'amendments/${a['id']}/signed-copy'))) await onChanged(); }, icon: 'plus'),
          if (truthy(a['has_signed_copy'])) RegAction('Copia semnată', () => openPrivateFile(context, '/api/registry/amendments/${a['id']}/signed-copy', 'act-semnat-${a['id']}'), icon: 'eye'),
          if (manage && status != 'active' && status != 'cancelled') RegAction('Anulează', () => post('cancel'), kind: PaBtnKind.red),
          if (access.has('documents_issue') && status != 'cancelled') RegAction('Generează PDF', () async {
            // One document per amendment and state: a second tap returns the same one.
            await regApi.post<dynamic>(regPath(access.orgId, 'documents'), {'idempotency_key': 'amendment-${a['id']}-$status', 'kind': 'amendment', 'contract_id': a['contract_id'], 'amendment_id': a['id']});
            toast('Documentul se generează. Îl găsești la Documente.', success: true);
          }),
        ]),
      ]),
    );
  }
}

/// Coordinators submit their evaluation; issuers review its exact period before issuing the pair.
class ContractEvaluations extends StatelessWidget {
  const ContractEvaluations({super.key, required this.access});
  final RegAccess access;
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
    load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'evaluation-contracts')))['contracts']),
    builder: (context, contracts, reload) => RegCol([
      if (contracts.isEmpty) const PaEmpty(icon: 'doc', title: 'Niciun contract eligibil'),
      for (final c in contracts) RegCard(title: str(c['volunteer_name']), lines: [_contractNumber(c), _period(c)],
        onTap: () => showPaSheet<void>(context, title: 'Evaluări · ${c['volunteer_name']}', builder: (_) => _proposals(c))),
    ]),
  );

  Widget _proposals(Map<String, dynamic> contract) {
    final path = regPath(access.orgId, 'contracts/${contract['id']}/evaluations');
    return RegLoad<List<Map<String, dynamic>>>(
      load: () async => asList(asMap(await regApi.get(path))['evaluations']),
      builder: (context, proposals, reload) => RegCol([
        if (truthy(contract['can_propose'])) RegAction('Propune o evaluare', () async {
          final key = newClientKey();
          if (await regForm(context, title: 'Evaluarea voluntarului', submit: 'Trimite propunerea', fields: [
            RegField('period_start', 'De la', type: RegType.date, required: true, initial: contract['start_date']),
            RegField('period_end', 'Până la', type: RegType.date, required: true, initial: [todayIso(), if (contract['end_date'] != null) str(contract['end_date'])].reduce((a, b) => a.compareTo(b) <= 0 ? a : b)),
            const RegField('results', 'Rezultate', type: RegType.multiline, required: true),
            const RegField('skills', 'Competențe dobândite', type: RegType.multiline, required: true),
            const RegField('evaluation', 'Evaluare', type: RegType.multiline, required: true),
          ], onSubmit: (v) async => regApi.post<dynamic>(path, {...v, 'idempotency_key': key}))) { await reload(); }
        }),
        if (proposals.isEmpty) const PaEmpty(icon: 'doc', title: 'Nicio propunere'),
        for (final p in proposals) RegCard(title: str(p['author_name']),
          lines: ['${fmtDay(p['period_start'])} – ${fmtDay(p['period_end'])}', str(p['results']), str(p['skills']), str(p['evaluation'])],
          actions: [if (access.has('documents_issue') && p['certificate_id'] == null) RegAction('Revizuiește pentru emitere', () async {
            if (await showPaSheet<bool>(context, title: 'Emite certificat', builder: (_) => CertificateForm(access: access, contract: contract, proposal: p)) == true) await reload();
          })],
        ),
      ]),
    );
  }
}

/// The certificate with its activity report: the minutes come from the ledger, the words are reviewed here.
class CertificateForm extends StatefulWidget {
  const CertificateForm({super.key, required this.access, required this.contract, this.proposal});
  final Map<String, dynamic>? proposal;
  final RegAccess access;
  final Map<String, dynamic> contract;
  @override
  State<CertificateForm> createState() => _CertificateFormState();
}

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

class _CertificateFormState extends State<CertificateForm> {
  final _key = newClientKey();
  final _proposalResults = TextEditingController();
  final _skills = TextEditingController(), _evaluation = TextEditingController(), _coordinator = TextEditingController(), _secretary = TextEditingController();
  Map<String, dynamic>? _preview;
  List<CertificateRow> _rows = [];
  String? _error;
  bool _busy = false;
  String get _path => regPath(widget.access.orgId, 'contracts/${widget.contract['id']}');

  @override
  void initState() { super.initState(); _load(widget.proposal?['period_start'], widget.proposal?['period_end']); }
  @override
  void dispose() {
    for (final c in [_proposalResults, _skills, _evaluation, _coordinator, _secretary, for (final r in _rows) ...[r.activities, r.results]]) { c.dispose(); }
    super.dispose();
  }

  Future<void> _load([String? from, String? to]) async {
    try {
      final p = asMap(await regApi.get('$_path/certificate-preview', {'from': from, 'to': to}));
      if (!mounted) return;
      final s = asMap(p['suggested']);
      setState(() {
        if (_preview == null) {
          final source = widget.proposal ?? s;
          _skills.text = str(source['skills']); _evaluation.text = str(source['evaluation']);
          _proposalResults.text = str(source['results']); _coordinator.text = str(s['coordinator_name']);
        }
        _preview = p; _rows = [for (final row in asList(p['rows'])) CertificateRow.fromPreview(row)]; _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = regError(e));
    }
  }

  Future<void> _period() async {
    await regForm(context, title: 'Perioada', submit: 'Recalculează', fields: [
      RegField('from', 'De la', type: RegType.date, required: true, initial: _preview!['period_start']), RegField('to', 'Până la', type: RegType.date, required: true, initial: _preview!['period_end']),
    ], onSubmit: (v) async {
      if (str(v['to']).compareTo(str(v['from'])) < 0) throw 'Perioada nu este validă.';
      await _load(v['from'], v['to']);
      if (_error != null) throw _error!;
    });
  }

  Future<void> _issue() async {
    setState(() { _busy = true; _error = null; });
    try {
      // The same key on a retry: the server answers with the certificate already issued.
      await regApi.post<dynamic>('$_path/certificates', {
        'idempotency_key': _key, 'period_start': _preview!['period_start'], 'period_end': _preview!['period_end'],
        if (widget.proposal != null) ...{'evaluation_id': widget.proposal!['id'], 'evaluation_results': _proposalResults.text.trim()},
        'rows': [for (final r in _rows) {'group': r.group, 'activities': r.activities.text.trim(), 'results': r.results.text.trim(), 'minutes': r.minutes, 'hours_ids': r.hoursIds}],
        'skills': _skills.text.trim(), 'evaluation': _evaluation.text.trim(), 'coordinator_name': _coordinator.text.trim(),
        if (_secretary.text.trim().isNotEmpty) 'secretary_name': _secretary.text.trim(),
      });
      toast('Certificatul și raportul au fost emise.', success: true);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => _error = regError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    if (p == null) return _error != null ? PaError(message: _error, onRetry: () { setState(() => _error = null); _load(); }) : const PaSpinner();
    final missing = [for (final m in (p['missing'] as List? ?? const [])) '$m'];
    return RegCol([
      PaKpis(items: [(fmtMinutes(p['total_minutes']), 'total confirmat'), ('${asList(p['lines']).length}', 'activități'), ('${asList(p['excluded']).length}', 'excluse')]),
      Row(children: [Expanded(child: Text('${fmtDay(p['period_start'])} – ${fmtDay(p['period_end'])}', style: PaType.title)), if (widget.proposal == null) RegAction('Schimbă', _period)]),
      const PaNote('Totalul vine din jurnalul de ore. Ca să-l schimbi, corectează sursa.', tone: PaNoteTone.blue),
      if (missing.isNotEmpty) PaNote('Lipsesc: ${missing.join(', ')}', tone: PaNoteTone.amber),
      for (final r in _rows) ...[
        Text('${r.group} · ${fmtMinutes(r.minutes)}', style: PaType.title),
        PaTextField(label: 'Activități și responsabilități', controller: r.activities, maxLines: 3), PaTextField(label: 'Rezultate', controller: r.results, maxLines: 3),
      ],
      LedgerLines(lines: const [], excluded: asList(p['excluded'])),
      if (widget.proposal != null) PaTextField(label: 'Rezultate propuse de coordonator', controller: _proposalResults, maxLines: 4),
      PaTextField(label: 'Competențe dobândite', controller: _skills, maxLines: 4), PaTextField(label: 'Evaluare', controller: _evaluation, maxLines: 4),
      PaTextField(label: 'Coordonator', controller: _coordinator), PaTextField(label: 'Secretar General', controller: _secretary),
      if (_error != null) PaNote(_error, tone: PaNoteTone.red),
      PaButton('Emite certificat', size: PaBtnSize.lg, block: true, busy: _busy, onTap: _busy ? null : _issue),
    ]);
  }
}

// ── Volunteer ───────────────────────────────────────────────────────────────

class MyContracts extends StatelessWidget {
  const MyContracts({super.key, this.settingsOf = const {}});

  /// The registry settings of each organization (which ways of signing it takes, whether it asks for the CNP).
  final Map<int, Map<String, dynamic>> settingsOf;
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get('/api/registry/me/contracts'))['contracts']),
        builder: (context, rows, reload) => RegCol([
          if (rows.isEmpty) const PaEmpty(icon: 'doc', title: 'Niciun contract de voluntariat încă.', text: 'Când o organizație îți trimite contractul, îl găsești aici și îl semnezi din aplicație.'),
          for (final c in rows) _card(context, c, reload),
        ]),
      );

  Widget _card(BuildContext context, Map<String, dynamic> c, Future<void> Function() reload) {
    final status = str(c['status']), path = '/api/registry/me/contracts/${c['id']}', settings = settingsOf[toInt(c['org_id'])] ?? const <String, dynamic>{};
    return RegCard(
      title: str(c['org_name']), status: (contractStatusLabels[status] ?? status, toneOf(status)),
      reason: status == 'awaiting_volunteer' ? str(c['return_reason']) : null,
      lines: ['Contract ${_contractNumber(c).toLowerCase()} · ${_period(c)}', [str(c['role_name']), str(c['department_name'])].where((e) => e.isNotEmpty).join(' · ')],
      actions: [
        if (truthy(c['has_signing_packet'])) RegAction('Vezi contractul și anexele', () => _openSigningPacket(context, c), icon: 'eye')
        else RegAction('Vezi contractul', () async => showPaSheet<void>(context, title: 'Contract', builder: (_) => ContractDocument(contract: c)), icon: 'eye'),
        if (status == 'awaiting_volunteer') RegAction('Citește și semnează', () async {
          if (await showPaSheet<bool>(context, title: 'Semnează contractul', builder: (_) => SignSheet(contract: c, settings: settings)) == true) await reload();
        }, kind: PaBtnKind.blue),
        if (truthy(c['has_signed_copy'])) RegAction('Copia semnată', () => openPrivateFile(context, '/api/registry/contracts/${c['id']}/signed-copy', 'contract-semnat-${c['id']}')),
        if (status == 'active' || status == 'terminated' || status == 'suspended')
          c['certificate_requested_at'] != null ? PaStatus('Certificat cerut la ${fmtDay(c['certificate_requested_at'])}', tone: PaStTone.warn)
              : RegAction('Cere certificatul', () async { await regApi.post<dynamic>('$path/certificate-request'); toast('Am trimis cererea.', success: true); await reload(); }),
        if (status == 'active') RegAction('Renunț la contract', () async {
          final r = await askReason(context, 'Renunț la contract', label: 'Motivul (contractul încetează după un preaviz de 15 zile)', submit: 'Încetează', danger: true);
          if (r != null) { await regApi.post<dynamic>('$path/terminate', {'reason': r}); await reload(); }
        }, kind: PaBtnKind.red),
      ],
      child: asList(c['amendments']).isEmpty ? null : RegCol(gap: 8, [
        for (final a in asList(c['amendments'])) if (a['status'] != 'draft') Container(
          padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
          child: RegCol(gap: 6, [
            Text('Act adițional${a['number'] != null ? ' nr. ${a['number']}' : ''} · ${amendmentTypeLabels[a['type']] ?? ''}', style: PaType.text(14, weight: FontWeight.w600)),
            Text('${amendmentStatusLabels[a['status']] ?? ''} · din ${fmtDay(a['effective_on'])} · ${amendmentValues(a['new_values'])}', style: PaType.sub),
            if (str(a['return_reason']).isNotEmpty) Text('Întors: ${a['return_reason']}', style: PaType.hint),
            if (a['document_id'] != null) RegActions([RegAction('Deschide PDF', () => openPrivateFile(context, '/api/registry/documents/${a['document_id']}/file', 'act-aditional-${a['id']}'), icon: 'doc')]),
            if (a['status'] == 'awaiting_volunteer') RegActions([RegAction('Semnează actul', () async { if (await signAmendment(context, a, settings)) await reload(); }, kind: PaBtnKind.blue)]),
          ]),
        ),
      ]),
    );
  }
}

Map<String, String> signMethods(Map<String, dynamic> settings) => {for (final e in signMethodLabels.entries) if (e.key != 'in_app' || settings['in_app_signature'] != false) e.key: e.value};

Future<bool> signAmendment(BuildContext context, Map<String, dynamic> a, Map<String, dynamic> settings) =>
    regForm(context, title: 'Semnează actul', submit: 'Semnează', note: amendmentValues(a['new_values']), fields: [
      RegField('method', 'Cum semnezi', type: RegType.select, required: true, options: optionsOf(signMethods(settings)), initial: signMethods(settings).keys.first),
    ], onSubmit: (v) async {
      if (v['method'] == 'external_upload' && !truthy(a['has_signed_copy'])) {
        final f = await pickDocument();
        if (f == null) throw 'Alege documentul semnat.';
        await uploadTo('/api/registry/me/amendments/${a['id']}/signed-copy', f);
      }
      await regApi.post<dynamic>('/api/registry/me/amendments/${a['id']}/sign', {'method': v['method']});
      toast('Semnătura a fost trimisă.', success: true);
    });

/// The three ways of signing: in the app, a document signed outside it and uploaded, paper handed over.
class SignSheet extends StatefulWidget {
  const SignSheet({super.key, required this.contract, required this.settings});
  final Map<String, dynamic> contract, settings;
  @override
  State<SignSheet> createState() => _SignSheetState();
}

class _SignSheetState extends State<SignSheet> {
  late String _method = signMethods(widget.settings).keys.first;
  bool _accepted = false, _uploaded = false, _packetOpened = false;
  String get _path => '/api/registry/me/contracts/${widget.contract['id']}';
  // The identity filled in for an earlier contract (never the CNP) fills this one.
  Map<String, dynamic> _known = const {};
  late final Future<void> _loaded = _loadKnown();

  Future<void> _loadKnown() async {
    if (asMap(widget.contract['volunteer_identity'])['birth_date'] != null) return;
    try { _known = asMap(asMap(await regApi.get('/api/registry/me/identity'))['identity']); } catch (_) { _known = const {}; }
  }

  Object? _initial(String key, [Object? fallback]) => asMap(widget.contract['volunteer_identity'])[key] ?? _known[key] ?? fallback;

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _loaded,
        builder: (context, snap) => snap.connectionState == ConnectionState.done ? _form(context) : const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
      );

  Widget _form(BuildContext context) {
    final methods = signMethods(widget.settings);
    return RegCol([
      if (truthy(widget.contract['has_signing_packet']))
        RegAction('Citește contractul și anexele', () async {
          await _openSigningPacket(context, widget.contract);
          if (mounted) setState(() => _packetOpened = true);
        }, icon: 'eye')
      else ContractDocument(contract: widget.contract),
      Text('Cum semnezi', style: PaType.title),
      RadioGroup<String>(groupValue: _method, onChanged: (v) => setState(() => _method = v ?? _method), child: Column(children: [
        for (final e in methods.entries) RadioListTile<String>(contentPadding: EdgeInsets.zero, value: e.key, title: Text(e.value)),
      ])),
      if (_method == 'external_upload') ...[
        const PaNote('Descarcă PDF-ul, semnează-l în afara aplicației și încarcă-l.', tone: PaNoteTone.blue),
        RegActions([
          RegAction('Încarcă documentul semnat', () async { if (await pickAndUpload('$_path/signed-copy') && mounted) setState(() => _uploaded = true); }, icon: 'plus'),
          if (_uploaded || truthy(widget.contract['has_signed_copy'])) const PaStatus('Încărcat', tone: PaStTone.ok),
        ]),
      ],
      if (_method == 'paper') const PaNote('Printează, semnează și predă documentul. Organizația confirmă primirea.', tone: PaNoteTone.blue),
      CheckboxListTile(contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: _accepted, onChanged: (v) => setState(() => _accepted = v == true),
          title: Text('Am citit contractul și anexele și sunt de acord.', style: PaType.text(14, height: 1.4))),
      if (_known.isNotEmpty) const PaNote('Am completat datele din contractul tău anterior. Verifică-le înainte să trimiți.', tone: PaNoteTone.blue),
      RegForm(
        submit: 'Semnează', onDone: () => Navigator.of(context).pop(true),
        fields: [
          RegField('legal_name', 'Nume din actul de identitate', required: true, initial: _initial('legal_name', widget.contract['student_name'])),
          RegField('birth_date', 'Data nașterii', type: RegType.date, required: true, initial: _initial('birth_date')),
          RegField('address', 'Domiciliu', required: true, initial: _initial('address')),
          RegField('id_document', 'Act de identitate', type: RegType.select, required: true, options: const [('CI', 'Carte de identitate'), ('pasaport', 'Pașaport')], initial: _initial('id_document', 'CI')),
          RegField('id_series', 'Seria', initial: _initial('id_series'), visible: (v) => v['id_document'] == 'CI'),
          RegField('id_number', 'Numărul', required: true, initial: _initial('id_number')),
          if (truthy(widget.settings['collect_cnp'])) const RegField('cnp', 'CNP', hint: 'Se păstrează criptat și apare doar în documentele acestui contract.'),
          RegField('phone', 'Telefon', initial: _initial('phone')),
        ],
        onSubmit: (v) async {
          if (!_accepted) throw 'Bifează că ai citit contractul.';
          if (truthy(widget.contract['has_signing_packet']) && !_packetOpened) throw 'Deschide și citește contractul și anexele.';
          if (_method == 'external_upload' && !_uploaded && !truthy(widget.contract['has_signed_copy'])) throw 'Încarcă întâi documentul semnat.';
          await regApi.post<dynamic>('$_path/sign', {..._clean(v), 'method': _method, 'accepted': true});
          toast('Semnătura a fost trimisă.', success: true);
        },
      ),
    ]);
  }
}
