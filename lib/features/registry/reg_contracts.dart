import 'dart:convert';

import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/exports/files.dart';
import '../../core/exports/preview.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../organization/org_register.dart' show registerCsvRows, registerPdf;
import '../student/contract_docs.dart' show ContractDocument;
import 'reg_kit.dart';
import 'reg_nav.dart';
import 'signature_pad.dart';
import 'sheet/sheet_editors.dart';
import '../../core/ui/motion.dart';

export 'sheet/sheet_editors.dart' show CertificateRow;

// Contracts, amendments and certificates: the organization's side and the volunteer's.
// The documents themselves are written on their sheets (sheet/sheet_editors.dart).

const _amendmentValueLabels = {'end_date': 'Noua dată de încetare', 'until': 'Suspendat până la', 'resume': 'Reia activitatea', 'role_name': 'Rol', 'department_name': 'Departament', 'coordinator_name': 'Coordonator', 'description': 'Conținut', 'status': 'Stare'};
const _sheetFields = {'activities': 'Activități', 'schedule': 'Program', 'requirements': 'Cerințe', 'protection': 'Protecție'};
String amendmentValues(Object? values) => [for (final e in asMap(values).entries) if (e.key == 'sheet') ...[
  for (final f in _sheetFields.entries) if (str(asMap(e.value)[f.key]).isNotEmpty) '${f.value}: ${asMap(e.value)[f.key]}',
] else if (str(e.value).isNotEmpty) '${_amendmentValueLabels[e.key] ?? e.key}: ${e.value is bool ? (e.value ? 'da' : 'nu') : str(e.value).contains(RegExp(r'^\d{4}-\d{2}-\d{2}')) ? fmtDay(e.value) : e.value}'].join(' · ');

Future<void> _openSigningPacket(BuildContext context, Map<String, dynamic> contract) =>
    openPrivateFile(context, "/api/registry/contracts/${contract['id']}/signing-packet", "contract-anexe-${contract['register_number'] ?? contract['id']}");

String _contractNumber(Map<String, dynamic> c) => c['register_number'] == null ? 'Neînregistrat' : 'Nr. ${c['register_number']}';
/// A paper contract with neither a signed scan nor a signing packet: only the register's filled copy can be read.
bool hasArchiveCopyOnly(Map<String, dynamic> c) => c['source'] == 'paper' && !truthy(c['has_signed_copy']) && !truthy(c['has_signing_packet']);
/// In force and ending within 30 days: the register warns.
bool expiresSoon(Map<String, dynamic> c) {
  final end = DateTime.tryParse(str(c['end_date']));
  if (end == null || !['active', 'suspended'].contains(c['status'])) return false;
  final today = DateTime.parse(todayIso());
  return !end.isBefore(today) && end.difference(today).inDays <= 30;
}

String contractName(Map<String, dynamic> c) => str(asMap(c['volunteer_identity'])['legal_name'], str(c['student_name'], str(c['person_name'], 'Voluntar')));

String _period(Map<String, dynamic> c) => '${fmtDay(c['start_date'])} – ${c['terminated_at'] != null ? fmtDay(c['terminated_at']) : c['end_date'] != null ? fmtDay(c['end_date']) : 'nedeterminat'}';

/// The longest each clause may be: what its block on the standard form holds.
const contractLimits = {'activities': 1500, 'schedule': 160, 'requirements': 550, 'rights_obligations': 1650, 'protection': 400};

Map<String, dynamic> _clean(Map<String, dynamic> v) => {...v}..removeWhere((_, x) => x == null);

// ── Organization ────────────────────────────────────────────────────────────

/// Members without a contract, each with a ready draft.
Future<List<Map<String, dynamic>>> contractSuggestions(RegAccess access) async {
  final r = asMap(await regApi.get(regPath(access.orgId, 'contracts/suggestions')));
  return asList(r['suggestions'] ?? r['members'] ?? r['people']);
}

/// A new draft (for a member picked there, or [studentId]) or the editing of [contract], written on the contract
/// itself. True when saved.
Future<bool> draftContract(BuildContext context, RegAccess access, {Map<String, dynamic>? contract, int? studentId}) =>
    openContractSheet(context, access, contract: contract, studentId: studentId);

class RoleSheets extends StatefulWidget {
  const RoleSheets({super.key, required this.access});
  final RegAccess access;
  @override
  State<RoleSheets> createState() => _RoleSheetsState();
}

class _RoleSheetsState extends State<RoleSheets> {
  bool _open = false;
  RegAccess get access => widget.access;
  String get path => regPath(access.orgId, 'role-sheets');

  Future<bool> _edit(BuildContext context, [Map<String, dynamic>? sheet]) async {
    final response = asMap(await regApi.get('/api/departments/public/${access.orgId}'));
    if (!context.mounted) return false;
    return regForm(context, title: 'Fișe pe departament și rol', fields: [
      RegField('role_name', 'Rol', max: 150, initial: sheet?['role_name']),
      RegField('department_id', 'Departament', type: RegType.select,
        initial: sheet?['department_id']?.toString(), options: [for (final d in asList(response['departments'])) ('${d['id']}', str(d['name']))]),
      for (final field in _sheetFields.entries) RegField(field.key, field.value, type: RegType.multiline,
        required: field.key != 'requirements', initial: sheet?[field.key], max: contractLimits[field.key]),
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
  Widget build(BuildContext context) => PaCard(pad: true, textColor: Pa.ink, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    Semantics(button: true, expanded: _open, child: PressScale(child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _open = !_open),
      child: Row(children: [
        MorphIcon(child: PaIcon(_open ? 'down' : 'chevron', key: ValueKey(_open), size: 14, color: Pa.ink)), const SizedBox(width: 8),
        Expanded(child: Text('Fișe pe departament și rol', style: PaType.title.copyWith(color: Pa.ink))),
      ]),
    ))),
    ExpandableSection(open: _open, child: Padding(padding: const EdgeInsets.only(top: 12), child: UndoScope(builder: (context, undo) => RegLoad<List<Map<String, dynamic>>>(
      load: () async => asList(asMap(await regApi.get(path))['sheets']),
      builder: (context, rows, reload) => RegCol([
        Align(alignment: Alignment.centerLeft, child: RegAction('Adaugă fișă', () async { if (await _edit(context)) { await reload(); } })),
        AnimatedReorderList<Map<String, dynamic>>(
          items: undo.visible(rows, (r) => r['id'] as Object),
          keyOf: (sheet) => sheet['id'] as Object,
          spacing: 12,
          itemBuilder: (_, sheet) => RegCol(gap: 8, [
            Text([sheet['department_name'], sheet['role_name']].whereType<String>().join(' · '), style: PaType.text(15, color: Pa.ink)),
            RegActions([
              RegAction('Editează', () async { if (await _edit(context, sheet)) { await reload(); } }),
              RegAction('Șterge', () async {
                if (await confirmSheet(context, title: 'Ștergi fișa din bibliotecă?', message: 'Fișa va fi eliminată din biblioteca organizației. Contractele și actele trimise își păstrează conținutul.', confirm: 'Șterge', danger: true)) {
                  if (!context.mounted) return;
                  undo.remove(context, sheet['id'] as Object, message: 'Fișa a fost ștearsă.',
                      onError: (e) => toast(regError(e), error: true),
                      commit: () async { await regApi.delete<dynamic>('$path/${sheet['id']}'); if (context.mounted) await reload(); });
                }
              }, kind: PaBtnKind.red),
            ]),
          ]),
        ),
      ]),
    )))),
  ]));
}

class OrgContracts extends StatefulWidget {
  const OrgContracts({super.key, required this.access, this.onOpen});
  final RegAccess access;
  /// Opens a contract in its volunteer's file.
  final void Function(int personId, int contractId)? onOpen;
  @override
  State<OrgContracts> createState() => _OrgContractsState();
}

class _OrgContractsState extends State<OrgContracts> {
  String _filter = '';
  String _path(String p) => regPath(widget.access.orgId, p);

  /// ContractsPanel.tsx: the people with an account and no contract in force (or only an ended one), none ticked.
  Future<bool> _bulk() async {
    final people = asList(asMap(await regApi.get(_path('people')))['people']);
    if (!mounted) return false;
    final free = [for (final p in people) if (p['student_id'] != null && (p['contract'] == null || asMap(p['contract'])['status'] == 'terminated')) p];
    final chosen = <int>{};
    return regForm(context, title: 'Contracte în masă', submit: 'Salvează', header: StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Membri fără contract', style: PaType.text(14, weight: FontWeight.w600)), const SizedBox(height: 6),
      Container(
        constraints: const BoxConstraints(maxHeight: 260),
        decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
        child: SingleChildScrollView(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), child: RegCol(gap: 0, [
          for (final p in free) RegCheck(str(p['full_name']), minHeight: 44, value: chosen.contains(toInt(p['student_id'])),
              onChanged: (v) => set(() => v ? chosen.add(toInt(p['student_id'])) : chosen.remove(toInt(p['student_id'])))),
        ])),
      ),
    ])), fields: [
      RegField('activities', 'Activități (fișa de voluntariat)', type: RegType.multiline, required: true, max: contractLimits['activities']),
      RegField('schedule', 'Program', required: true, max: contractLimits['schedule']),
      RegField('start_date', 'Data începerii', type: RegType.date, required: true, initial: todayIso()),
      const RegField('end_date', 'Data încetării', type: RegType.date),
      const RegField('coordinator_name', 'Coordonator', max: 150),
      RegField('requirements', 'Cerințe profesionale și de sănătate', type: RegType.multiline, max: contractLimits['requirements']),
      const RegField('send', 'Trimite imediat la semnat', type: RegType.toggle),
    ], onSubmit: (v) async {
      await regApi.post<dynamic>(_path('contracts/bulk'), {..._clean({...v}..remove('send')), 'student_ids': chosen.toList(), 'send': v['send'] == true});
    });
  }

  Future<bool> _paper() async {
    final people = asList(asMap(await regApi.get(_path('people')))['people']).where((p) => p['student_id'] != null).toList();
    if (!mounted) return false;
    // ContractsPanel.tsx paperFields.
    return regForm(context, title: 'Contract pe hârtie', fields: [
      RegField('student_id', 'Voluntarul', type: RegType.select, required: true, options: [for (final p in people) ('${p['student_id']}', str(p['full_name']))]),
      const RegField('register_number', 'Numărul din registru', type: RegType.number, required: true),
      const RegField('registered_on', 'Data înregistrării', type: RegType.date),
      const RegField('volunteer_legal_name', 'Nume din actul de identitate', max: 150),
      const RegField('activities', 'Activități (fișa de voluntariat)', type: RegType.multiline, required: true, max: 5000),
      const RegField('schedule', 'Program', max: 500),
      const RegField('start_date', 'Data începerii', type: RegType.date, required: true),
      const RegField('end_date', 'Data încetării', type: RegType.date),
      const RegField('role_name', 'Rol', max: 150), const RegField('department_name', 'Departament', max: 150), const RegField('coordinator_name', 'Coordonator', max: 150),
      const RegField('terminated_at', 'Încetează la', type: RegType.date),
      RegField('termination_type', 'Tipul încetării', type: RegType.select, options: optionsOf(endTypeLabels), visible: (v) => v['terminated_at'] != null),
      RegField('termination_reason', 'Motivul încetării', type: RegType.multiline, max: 1000, visible: (v) => v['terminated_at'] != null),
      const RegField('paper_note', 'Observații', type: RegType.multiline, max: 500),
    ], onSubmit: (v) async {
      if (toInt(v['register_number']) < 1) throw 'Numărul din registru: cel puțin 1.';
      await regApi.post<dynamic>(_path('contracts/paper'), _clean({...v, 'student_id': toInt(v['student_id'])}));
    });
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
          // A register numbered again every year has two contracts 12: the year tells them apart (12/2023, 12/2024).
          final seen = <Object>{}, repeated = <Object>{};
          for (final c in rows) { final n = c['register_number']; if (n != null && !seen.add('$n')) repeated.add('$n'); }
          String numberOf(Map<String, dynamic> c) => repeated.contains('${c['register_number']}')
              ? '${c['register_number']}/${c['register_year'] ?? str(c['registered_at'] ?? c['start_date']).padRight(4).substring(0, 4)}' : '${c['register_number']}';
          Future<void> then(Future<bool> Function() work) async { if (await work()) await reload(); }
          Future<void> more() async {
            final picked = await showPaSheet<String>(context, title: 'Mai multe', builder: (ctx) => PaList(children: [
                  for (final (key, icon, label) in [
                    if (manage) ('bulk', 'team', 'Contracte în masă'), if (manage) ('paper', 'doc', 'Contract pe hârtie'),
                    ('csv', 'download', 'Export CSV'), ('pdf', 'register', 'Registru PDF'),
                  ]) PaRow(leading: PaIco(icon), title: label, onTap: () => Navigator.of(ctx).pop(key)),
                ]));
            if (picked == null || !context.mounted) return;
            switch (picked) {
              case 'bulk': await then(_bulk);
              case 'paper': await then(_paper);
              default: await _register(rows, csv: picked == 'csv');
            }
          }

          void open(Map<String, dynamic> c) {
            if (widget.onOpen != null && c['person_id'] != null) {
              widget.onOpen!(toInt(c['person_id']), toInt(c['id']));
            } else {
              showPaSheet<void>(context, title: 'Contract ${_contractNumber(c).toLowerCase()}',
                  builder: (_) => OrgContractCard(access: widget.access, contract: c, onChanged: reload, onEdit: () => then(() => draftContract(context, widget.access, contract: c))));
            }
          }

          return RegCol(gap: 14, [
            SizedBox(width: double.infinity, child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10, runSpacing: 10, children: [
              Text('Registrul de evidență', style: PaType.h3),
              Wrap(spacing: 8, runSpacing: 8, children: [
                RegAction('Mai multe', more, trailingIcon: 'down', iconSize: 15, iconGap: 6),
                if (manage) RegAction('Contract nou', () => then(() => draftContract(context, widget.access)), kind: PaBtnKind.blue, icon: 'plus', iconSize: 16),
              ]),
            ])),
            // Said before the first contract is sent, not when sending is refused.
            // One child, so a note that has nothing to say takes no gap of the column.
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (widget.access.isOrg) const _LegalMissing(),
              RegFilter('Stare', field: true, value: _filter, options: [('', 'Toate'), ...optionsOf(contractStatusLabels)], onChanged: (v) => setState(() => _filter = v)),
            ]),
            if (shown.isEmpty) PaCard(pad: true, child: Text('Nimic aici încă.', style: PaType.sub))
            else RegShowMore<Map<String, dynamic>>(resetKey: _filter, items: shown, builder: (page) => PaCard(child: AnimatedReorderList<Map<String, dynamic>>(
              items: page,
              keyOf: (c) => toInt(c['id']),
              separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
              itemBuilder: (_, c) => RegRow(
                number: c['register_number'] == null ? '—' : numberOf(c),
                numberSub: c['register_number'] == null ? 'Ciornă' : fmtDay(c['registered_at']),
                title: contractName(c),
                sub: [[str(c['role_name']), str(c['department_name'])].where((e) => e.isNotEmpty).join(' · '), if (c['source'] == 'paper') 'Contract pe hârtie'].where((e) => e.isNotEmpty).join(' · '),
                period: '${fmtDay(c['start_date'])} – ${c['terminated_at'] == null && c['end_date'] == null ? '…' : fmtDay(c['terminated_at'] ?? c['end_date'])}',
                states: [
                  PaStatus(contractStatusLabels[c['status']] ?? str(c['status']), tone: toneOf(str(c['status']))),
                  if (expiresSoon(c)) PaStatus('Expiră la ${fmtDay(c['end_date'])}', tone: PaStTone.warn),
                ],
                onTap: () => open(c),
              ),
            ))),
          ]);
        },
      );
}

Future<void> terminateContract(BuildContext context, RegAccess access, Map<String, dynamic> contract, Future<void> Function() onChanged) async {
  final path = regPath(access.orgId, 'contracts/${contract['id']}');
  final proposal = asMap(contract['termination_proposal']);
  if (await regForm(context, title: proposal.isEmpty ? 'Încetarea contractului' : 'Încetare propusă', submit: 'Încetează', danger: true, fields: [
    RegField('type', 'Tipul încetării', type: RegType.select, required: true, options: optionsOf(endTypeLabels), initial: proposal['type']),
    RegField('reason', 'Motivul', type: RegType.multiline, max: 1000, initial: proposal['reason']),
    RegField('ends_on', 'Încetează la', type: RegType.date, initial: proposal['ends_on'], visible: (v) => v['type'] != 'denunciation'),
  ], onSubmit: (v) async {
    if (v['type'] == 'denunciation' && v['reason'] == null) throw 'Denunțarea unilaterală trebuie motivată în scris.';
    await regApi.post<dynamic>('$path/terminate', _clean(v));
  })) { await onChanged(); }
}

/// An amendment written on the amendment itself.
Future<void> amendContract(BuildContext context, RegAccess access, Map<String, dynamic> contract, Future<void> Function() onChanged, {Map<String, String>? initial, int? requestId}) async {
  if (await openAmendmentSheet(context, access, contract, initial: initial, requestId: requestId)) await onChanged();
}

class _LegalMissing extends StatefulWidget {
  const _LegalMissing();
  @override
  State<_LegalMissing> createState() => _LegalMissingState();
}

class _LegalMissingState extends State<_LegalMissing> {
  // The note is advice: when the details cannot be read, the register works without it.
  late final Future<bool> _missing = regApi.get('/api/volunteer-contracts/org/legal').then((r) => !truthy(asMap(r)['complete'])).catchError((Object _) => false);
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(future: _missing, builder: (context, s) =>
      s.data == true ? const Padding(padding: EdgeInsets.only(bottom: 14), child: PaNote('Completează datele legale ale organizației înainte să trimiți contracte.', tone: PaNoteTone.amber)) : const SizedBox.shrink());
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

  Future<void> _documents(BuildContext context) async {
    final key = newClientKey();
    final kinds = {for (final k in ['contract', 'volunteer_sheet', 'protection_sheet']) k: documentKindLabels[k]!};
    if (await regForm(context, title: 'Generează PDF', done: null, submit: 'Generează', fields: [
      RegField('kind', 'Documentul', type: RegType.select, required: true, options: optionsOf(kinds), initial: 'contract'),
    ], onSubmit: (v) async => regApi.post<dynamic>(regPath(access.orgId, 'documents'), {'idempotency_key': '$key-${v['kind']}', 'kind': v['kind'], 'contract_id': contract['id']}))) {
      toast('Documentul se generează. Îl găsești la Documente.', success: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = contract, status = str(c['status']), manage = access.has('contracts_manage');
    return RegCard(
      title: contractName(c), status: (contractStatusLabels[status] ?? status, toneOf(status)),
      reason: status == 'awaiting_volunteer' || status == 'draft' ? str(c['return_reason']) : null,
      lines: [
        '${_contractNumber(c)} · ${_period(c)}', [str(c['role_name']), str(c['department_name'])].where((e) => e.isNotEmpty).join(' · '),
        if (c['source'] == 'paper') 'Înregistrat de pe hârtie${truthy(c['has_signed_copy']) ? ' · copie semnată disponibilă' : ''}',
        if (c['volunteer_sign_method'] != null) 'Semnat: ${signMethodLabels[c['volunteer_sign_method']] ?? ''}',
        if (manage && hasArchiveCopyOnly(c)) 'Copie completată din registru cu antetul actual al organizației. Originalul semnat pe hârtie se poate încărca separat.',
        if (expiresSoon(c)) 'Expiră la ${fmtDay(c['end_date'])}. Se prelungește prin act adițional.',
        if (c['certificate_requested_at'] != null) 'Certificat cerut la ${fmtDay(c['certificate_requested_at'])}',
        if (str(c['close_error']).isNotEmpty) 'Închiderea nu a reușit: ${c['close_error']}',
        if (asMap(c['termination_proposal']).isNotEmpty) 'Încetare propusă · ${endTypeLabels[asMap(c['termination_proposal'])['type']] ?? ''}',
      ],
      actions: [
        if (manage && status == 'draft') ...[
          RegAction('Trimite la semnat', () async {
            // Dossier.tsx: a draft sent back by the volunteer goes out again under its number; a new one asks for the
            // register number first (NumberSheet, the next free one written in).
            if (c['register_number'] != null) {
              await _post('send', 'Contractul a fost trimis.');
            } else {
              await askDocumentNumber(context, access, kind: 'contract', title: 'Trimite la semnat', submit: 'Trimite la semnat', done: null,
                  onSubmit: (n) => _post('send', 'Contractul a fost trimis.', {'register_number': ?n}));
            }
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
            if (await countersignContract(context, path: '$_path/countersign', who: str(asMap(c['volunteer_identity'])['legal_name'], str(c['student_name'])), number: c['register_number'])) await onChanged();
          }, kind: PaBtnKind.em),
          if (manage) RegAction('Întoarce la voluntar', () async { final r = await askReason(context, 'Întoarce la voluntar'); if (r != null) await _post('return', 'Contractul a fost întors.', {'reason': r}); }),
        ],
        if (truthy(c['has_signing_packet'])) RegAction('Contractul și anexele trimise', () => _openSigningPacket(context, c), icon: 'eye'),
        // Dossier.tsx:250: not while the volunteer still has it, and not once a signed copy is on file.
        if (manage && !truthy(c['has_signed_copy']) && status != 'awaiting_volunteer') RegAction('Încarcă copia semnată', () async { if (await pickAndUpload('$_path/signed-copy')) await onChanged(); }, icon: 'plus'),
        if (truthy(c['has_signed_copy'])) RegAction('Copia semnată', () => openPrivateFile(context, '/api/registry/contracts/${c['id']}/signed-copy', 'contract-semnat-${c['id']}'), icon: 'eye'),
        // Dossier.tsx: a contract recorded from paper (old volunteers, the Excel import) opens as the filled standard form.
        if (manage && hasArchiveCopyOnly(c)) RegAction('Copia completată', () => openPrivateFile(context, regPath(access.orgId, 'contracts/${c['id']}/archive-packet'), 'contract-completat-${c['register_number'] ?? c['id']}'), icon: 'eye'),
        if (access.has('documents_issue')) RegAction('Generează PDF', () => _documents(context), icon: 'doc'),
        if (access.has('documents_issue') && (status == 'active' || status == 'terminated' || status == 'suspended')) RegAction('Emite certificat', () async {
          if (await openCertificateSheet(context, access, c)) await onChanged();
        }, icon: 'trophy'),
        if (manage && (status == 'active' || status == 'suspended')) ...[RegAction('Act adițional', () => amendContract(context, access, c, onChanged)), RegAction('Încetează', () => terminateContract(context, access, c, onChanged), kind: PaBtnKind.red)],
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
          // ContractsPanel.tsx:185: also an amendment the volunteer signed on paper (still awaiting the volunteer).
          if ((status == 'awaiting_org' || (status == 'awaiting_volunteer' && a['volunteer_sign_method'] == 'paper')) && access.has('signature_apply'))
            RegAction('Contrasemnează', () => post('countersign'), kind: PaBtnKind.em),
          if (manage && status == 'awaiting_org') RegAction('Întoarce', () async { final r = await askReason(context, 'Întoarce la voluntar'); if (r != null) await post('return', {'reason': r}); }),
          if (manage && (status == 'awaiting_org' || (status == 'active' && !truthy(a['has_signed_copy'])))) RegAction('Încarcă copia semnată', () async { if (await pickAndUpload(regPath(access.orgId, 'amendments/${a['id']}/signed-copy'))) await onChanged(); }, icon: 'plus'),
          if (truthy(a['has_signed_copy'])) RegAction('Copia semnată', () => openPrivateFile(context, '/api/registry/amendments/${a['id']}/signed-copy', 'act-semnat-${a['id']}'), icon: 'eye'),
          if (manage && status != 'active' && status != 'cancelled') RegAction('Anulează', () => post('cancel'), kind: PaBtnKind.red),
          // ContractsPanel.tsx:189: only an amendment with its number (not a draft); one document per amendment and number.
          if (manage && status != 'cancelled' && a['number'] != null) RegAction('Generează PDF', () async {
            await regApi.post<dynamic>(regPath(access.orgId, 'documents'), {'idempotency_key': 'amendment-${a['id']}-${a['number']}', 'kind': 'amendment', 'contract_id': a['contract_id'], 'amendment_id': a['id']});
            toast('Documentul se generează. Îl găsești la Documente.', success: true);
          }),
        ]),
      ]),
    );
  }
}

/// What a coordinator writes about a volunteer for the certificate, and the organization reads before issuing it. A
/// coordinator sees the contracts they may evaluate; the organization only the proposals waiting (the site's
/// EvaluationsPanel.tsx).
class ContractEvaluations extends StatefulWidget {
  const ContractEvaluations({super.key, required this.access});
  final RegAccess access;
  @override
  State<ContractEvaluations> createState() => _ContractEvaluationsState();
}

class _ContractEvaluationsState extends State<ContractEvaluations> {
  int? _selected;
  RegAccess get access => widget.access;

  @override
  Widget build(BuildContext context) => RegCol([
        const RegHead('Evaluări'),
        RegLoad<List<Map<String, dynamic>>>(
          load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'evaluation-contracts')))['contracts']),
          builder: (context, contracts, reload) {
            if (contracts.isEmpty) return const RegEmpty('star', 'Niciun contract de evaluat', text: 'Evaluarea se face pe un contract în vigoare sau încheiat. Când un voluntar are contract, apare aici.');
            // The organization's account does not propose to itself: it reviews what the coordinators sent.
            final reviewer = access.isOrg || !contracts.any((c) => truthy(c['can_propose']));
            final shown = reviewer ? contracts.where((c) => toInt(c['pending']) > 0).toList() : contracts;
            if (shown.isEmpty) {
              return const RegEmpty('star', 'Nicio evaluare de citit', text: 'Aici apar evaluările trimise de coordonatori: ce a realizat voluntarul, ce a învățat și cum a lucrat. Le citești și emiți certificatul cu ele. Fără coordonatori, completezi aceste texte direct când emiți certificatul din dosarul voluntarului.');
            }
            final chosen = shown.where((c) => toInt(c['id']) == _selected).firstOrNull ?? shown.first;
            return RegCol(gap: 16, [
              Text(reviewer ? 'Coordonatorii au scris despre voluntarii lor. Citești, apeși „Revizuiește și emite” și textul lor intră în certificat (îl poți corecta).'
                  : 'Scrii ce a realizat voluntarul, ce a învățat și cum a lucrat. Organizația citește și emite certificatul cu textul tău.', style: PaType.hint),
              PaList(children: [
                for (final c in shown) Semantics(selected: c == chosen, child: Container(
                  decoration: BoxDecoration(color: c == chosen ? Pa.b50 : null, border: Border(left: BorderSide(width: 3, color: c == chosen ? Pa.b600 : Colors.transparent))),
                  child: PaRow(title: str(c['volunteer_name']), titleMaxLines: 2, sub: '${_contractNumber(c)} · ${_period(c)}',
                      trailing: toInt(c['pending']) > 0 ? PaStatus('${toInt(c['pending'])} de citit', tone: PaStTone.warn) : null,
                      onTap: () => setState(() => _selected = toInt(c['id']))),
                )),
              ]),
              _proposals(chosen, reload),
            ]);
          },
        ),
      ]);

  Widget _proposals(Map<String, dynamic> contract, Future<void> Function() reloadList) {
    final path = regPath(access.orgId, 'contracts/${contract['id']}/evaluations');
    return RegLoad<List<Map<String, dynamic>>>(
      key: ValueKey('evaluations-${contract['id']}'),
      load: () async => asList(asMap(await regApi.get(path))['evaluations']),
      builder: (context, proposals, reload) => RegCol([
        RegHead(str(contract['volunteer_name']), actions: [
          if (truthy(contract['can_propose']) && !access.isOrg) RegAction('Propune evaluarea', () async {
            final key = newClientKey();
            if (await regForm(context, title: 'Propune evaluarea', submit: 'Trimite propunerea', fields: [
              RegField('period_start', 'De la', type: RegType.date, required: true, initial: contract['start_date']),
              RegField('period_end', 'Până la', type: RegType.date, required: true, initial: [todayIso(), if (contract['end_date'] != null) str(contract['end_date'])].reduce((a, b) => a.compareTo(b) <= 0 ? a : b)),
              const RegField('results', 'Sinteza rezultatelor', type: RegType.multiline, required: true),
              const RegField('skills', 'Competențe dobândite', type: RegType.multiline, required: true),
              const RegField('evaluation', 'Evaluare', type: RegType.multiline, required: true),
            ], onSubmit: (v) async => regApi.post<dynamic>(path, {...v, 'idempotency_key': key}))) { await reload(); }
          }, kind: PaBtnKind.blue, icon: 'plus'),
        ]),
        Text('${_contractNumber(contract)} · ${_period(contract)}', style: PaType.sub),
        if (proposals.isEmpty) const RegEmpty('star', 'Nicio evaluare pentru acest contract', text: 'Coordonatorul propune rezultatele, competențele și evaluarea; ele intră apoi în certificat.'),
        for (final p in proposals) RegCard(title: str(p['author_name']),
          status: p['certificate_id'] != null ? ('Inclusă în certificat', PaStTone.ok) : ('Trimisă spre revizuire', PaStTone.warn),
          lines: ['Perioada: ${fmtDay(p['period_start'])} – ${fmtDay(p['period_end'])}'],
          actions: [if (access.has('documents_issue') && p['certificate_id'] == null) RegAction('Revizuiește și emite', () async {
            if (await openCertificateSheet(context, access, contract, proposal: p)) { await reload(); await reloadList(); }
          }, kind: PaBtnKind.blue)],
          child: RegCol(gap: 6, [
            for (final (label, key) in const [('Sinteza rezultatelor', 'results'), ('Competențe dobândite', 'skills'), ('Evaluare', 'evaluation')])
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.muted)),
                Text(str(p[key]), style: PaType.text(14, color: Pa.ink, height: 1.45)),
              ]),
          ]),
        ),
      ]),
    );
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
        for (final a in asList(c['amendments'])) if (a['status'] != 'draft') MyAmendment(amendment: a, settings: settings, onChanged: reload),
      ]),
    );
  }
}

/// One amendment as the volunteer sees it, with the signature it waits for.
class MyAmendment extends StatelessWidget {
  const MyAmendment({super.key, required this.amendment, required this.settings, required this.onChanged});
  final Map<String, dynamic> amendment, settings;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final a = amendment;
    return Container(
      padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
      child: RegCol(gap: 6, [
        Text('Act adițional${a['number'] != null ? ' nr. ${a['number']}' : ''} · ${amendmentTypeLabels[a['type']] ?? ''}', style: PaType.text(14, weight: FontWeight.w600)),
        Text('${amendmentStatusLabels[a['status']] ?? ''} · din ${fmtDay(a['effective_on'])} · ${amendmentValues(a['new_values'])}', style: PaType.sub),
        if (str(a['return_reason']).isNotEmpty) Text('Întors: ${a['return_reason']}', style: PaType.hint),
        if (a['document_id'] != null) RegActions([RegAction('Deschide PDF', () => openPrivateFile(context, '/api/registry/documents/${a['document_id']}/file', 'act-aditional-${a['id']}'), icon: 'doc')]),
        if (a['status'] == 'awaiting_volunteer') RegActions([RegAction('Semnează actul', () async { if (await signAmendment(context, a, settings)) await onChanged(); }, kind: PaBtnKind.blue)]),
      ]),
    );
  }
}

Map<String, String> signMethods(Map<String, dynamic> settings) => {for (final e in signMethodLabels.entries) if (e.key != 'in_app' || settings['in_app_signature'] != false) e.key: e.value};

Future<bool> signAmendment(BuildContext context, Map<String, dynamic> a, Map<String, dynamic> settings) =>
    regForm(context, title: 'Semnează actul', done: null, submit: 'Semnează', note: amendmentValues(a['new_values']), fields: [
      RegField('method', 'Cum semnezi', type: RegType.select, required: true, options: optionsOf(signMethods(settings)), initial: signMethods(settings).keys.first),
    ], onSubmit: (v) async {
      final how = signMethodLabels[v['method']] ?? str(v['method']);
      if (!await confirmSheet(context, title: 'Semnezi actul adițional?',
          message: 'Semnezi documentul pentru ${str(a['org_name'], 'organizație')} ($how). După trimitere nu mai poți modifica semnătura.', confirm: 'Da, semnez')) {
        throw const RegDeclined();
      }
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
  bool _uploaded = false, _packetOpened = false;
  // ContractsPanel.tsx: the contract, the protection sheet and the GDPR consent are each agreed to apart.
  bool _acceptContract = false, _acceptProtection = false, _acceptGdpr = false;
  // Signing in the app is done with a signature drawn on the screen (checked by the pad).
  final _pad = SignaturePadController();
  String? _packetSha;
  bool _paperOnly = false;
  // „Ceva nu e corect”: the contract goes back to the organization with a comment instead of being signed.
  bool _sendingBack = false;
  // The volunteer chose to correct what the organization wrote.
  bool _correcting = false;
  String get _path => '/api/registry/me/contracts/${widget.contract['id']}';
  // The identity filled in for an earlier contract and what the organization wrote (the CNP only masked).
  Map<String, dynamic>? _known;
  String _cnpKept = '';
  bool _needsIdDocument = false;
  Map<String, dynamic>? _entered;
  late final Future<void> _loaded = _loadKnown();

  Future<void> _loadKnown() async {
    try {
      final r = asMap(await regApi.get('/api/registry/me/identity', {'contract_id': widget.contract['id']}));
      _known = r['identity'] == null ? null : asMap(r['identity']);
      _cnpKept = str(r['cnp_masked']);
      _needsIdDocument = truthy(asMap(r['needs'])['id_document']);
    } catch (_) {
      _known = null;
    }
  }

  bool get _collectCnp => truthy(widget.settings['collect_cnp']);

  /// ContractsPanel.tsx SignForm `identity`: the identity document only when the organization's contract prints it.
  List<RegField> _identityFields(Map<String, dynamic> initial) => [
        RegField('legal_name', 'Nume din actul de identitate', required: true, max: 150, initial: initial['legal_name']),
        RegField('birth_date', 'Data nașterii', type: RegType.date, required: true, initial: initial['birth_date'],
            hint: 'Nu apare pe contract. O cerem doar ca să știm dacă ai sub 16 ani (atunci contractul se semnează pe hârtie, cu acordul părinților).'),
        RegField('address', 'Domiciliu', required: true, initial: initial['address']),
        if (_needsIdDocument) ...[
          RegField('id_document', 'Act de identitate', type: RegType.select, required: true, options: const [('CI', 'CI'), ('pasaport', 'Pașaport')], initial: initial['id_document']),
          RegField('id_series', 'Seria', required: true, max: 10, initial: initial['id_series'], visible: (v) => v['id_document'] == 'CI'),
          RegField('id_number', 'Numărul', required: true, max: 20, initial: initial['id_number'], hint: 'Contractul organizației trece actul de identitate, de aceea îl cerem.'),
        ],
        RegField('phone', 'Telefon', max: 20, initial: initial['phone']),
        if (_collectCnp)
          _cnpKept.isNotEmpty
              ? RegField('cnp', 'CNP (doar dacă trebuie corectat)', max: 13, initial: initial['cnp'],
                  hint: 'Organizația a trecut deja CNP-ul tău ($_cnpKept). Lasă gol ca să rămână; scrie-l doar dacă e greșit.')
              : RegField('cnp', 'CNP', required: true, max: 13, initial: initial['cnp']),
      ];

  Map<String, dynamic> get _prefilled {
    final identity = asMap(widget.contract['volunteer_identity']);
    return {
      if (_needsIdDocument) 'id_document': 'CI',
      for (final e in {...?_known, ...identity}.entries) if (e.value is String && (e.value as String).isNotEmpty) e.key: e.value,
      'legal_name': identity['legal_name'] ?? _known?['legal_name'] ?? widget.contract['student_name'],
    };
  }

  /// A Romanian CNP: 13 digits, the first not 0, the last the control digit (as the server checks it).
  static bool validCnp(String value) {
    if (!RegExp(r'^[1-9]\d{12}$').hasMatch(value)) return false;
    const weights = '279146358279';
    var sum = 0;
    for (var i = 0; i < 12; i++) { sum += int.parse(weights[i]) * int.parse(value[i]); }
    return (sum % 11 == 10 ? 1 : sum % 11) == int.parse(value[12]);
  }

  Future<void> _prepare(Map<String, dynamic> v) async {
    final fields = _identityFields(const {});
    final data = <String, dynamic>{
      for (final f in fields) if ((f.visible == null || f.visible!(v)) && str(v[f.key]).isNotEmpty) f.key: v[f.key],
    };
    final birth = DateTime.tryParse(str(data['birth_date']));
    if (birth != null && birth.isAfter(DateTime.parse(todayIso()))) throw 'Data nașterii nu poate fi în viitor.';
    if (data['cnp'] is String && !validCnp(data['cnp'] as String)) throw 'CNP-ul nu este valid: verifică cele 13 cifre (ultima e cifra de control).';
    final p = asMap(await regApi.post<dynamic>('$_path/prepare-identity', data));
    if (!mounted) return;
    final sha = str(p['packet_sha256']);
    if (sha.isEmpty) throw 'Contractul complet nu a putut fi generat.';
    setState(() {
      _entered = v;
      _packetSha = sha;
      _paperOnly = truthy(p['paper_only']);
      _method = _paperOnly ? 'paper' : signMethods(widget.settings).keys.first;
      _uploaded = false;
      _acceptContract = _acceptProtection = _acceptGdpr = false;
      _packetOpened = false;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
        future: _loaded,
        builder: (context, snap) => snap.connectionState == ConnectionState.done
          ? DirectionalSwitcher(
              index: _sendingBack ? 2 : _packetSha == null ? 0 : 1,
              child: _sendingBack ? _sendBackForm(context) : _packetSha == null ? _identityStep() : _signatureForm(context),
            )
          : const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Column(children: [
              PaSkeleton(height: 54, radius: 14),
              SizedBox(height: 10),
              PaSkeleton(height: 54, radius: 14),
              SizedBox(height: 10),
              PaSkeleton(height: 54, radius: 14),
            ])),
      );

  void _showStart() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Scrollable.ensureVisible(context);
    });
  }

  /// ContractsPanel.tsx: „Trimite contractul înapoi” with what must be corrected; it is not signed.
  Widget _sendBackForm(BuildContext context) => RegCol([
        Text('Trimite contractul înapoi', style: PaType.title),
        RegForm(
          key: const ValueKey('contract-send-back'),
          submit: 'Trimite înapoi',
          note: 'Contractul nu se semnează: ajunge înapoi la organizație, cu mesajul tău, ca să-l corecteze și să ți-l trimită din nou. Numărul din registru rămâne același.',
          onDone: () { toast('Gata.', success: true); Navigator.of(context).pop(true); },
          fields: const [RegField('reason', 'Ce trebuie corectat?', type: RegType.multiline, required: true, max: 1000)],
          onSubmit: (v) async => regApi.post<dynamic>('$_path/send-back', {'reason': v['reason']}),
        ),
        Align(alignment: Alignment.centerLeft, child: PaButton('Anulează', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() => _sendingBack = false))),
      ]);

  Widget _somethingWrong() => PaButton('Ceva nu e corect', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() => _sendingBack = true));

  Widget _identityStep() {
    final prefilled = _prefilled;
    final fields = _identityFields(prefilled);
    // Everything the contract needs is already written by the organization: the volunteer only reads and confirms it.
    final ready = fields.where((f) => f.required && (f.visible == null || f.visible!(prefilled))).every((f) => str(prefilled[f.key]).isNotEmpty);
    if (ready && !_correcting && _entered == null) {
      final shown = fields.where((f) => f.key != 'cnp' && (f.visible == null || f.visible!(prefilled)) && str(prefilled[f.key]).isNotEmpty);
      Widget line(String label, String value) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(label, style: PaType.sub)), const SizedBox(width: 12),
            Flexible(child: Text(value, textAlign: TextAlign.right, style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink))),
          ]);
      return RegCol([
        Text('Date pentru contract', style: PaType.title),
        Text('Pasul 1 din 2. Organizația a trecut deja datele tale pe contract. Verifică-le: dacă sunt corecte, mergi mai departe la documente (PDF) și la semnătură.', style: PaType.hint),
        PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 8, [
          for (final f in shown) line(f.label, f.type == RegType.date ? fmtDay(prefilled[f.key]) : str(prefilled[f.key])),
          if (_cnpKept.isNotEmpty) line('CNP', _cnpKept),
        ])),
        RegActions([_somethingWrong(), PaButton('Le corectez eu', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() => _correcting = true))]),
        RegAction('Sunt corecte, continuă', () => _prepare(prefilled), kind: PaBtnKind.blue, size: PaBtnSize.lg, block: true),
      ]);
    }
    return RegCol([
      Text('Pasul 1 din 2: datele tale, exact ca în buletin (apar pe contract). La pasul 2 vezi contractul complet cu anexele (PDF), îl citești, apoi desenezi semnătura.', style: PaType.hint),
      Align(alignment: Alignment.centerLeft, child: _somethingWrong()),
      RegForm(
        key: const ValueKey('contract-identity'),
        submit: 'Continuă: vezi documentele',
        note: _known != null ? 'Am completat datele din contractul tău anterior. Verifică-le înainte să trimiți.' : null,
        onDone: _showStart,
        fields: _identityFields(_entered ?? prefilled),
        onSubmit: _prepare,
      ),
    ]);
  }

  Widget _signatureForm(BuildContext context) {
    final methods = _paperOnly ? {'paper': 'Pe hârtie'} : signMethods(widget.settings);
    return RegCol([
      RegActions([
        RegAction('Citește contractul și anexele', () async {
          await openPrivateFile(context, '/api/registry/contracts/${widget.contract['id']}/signing-packet?packet_sha256=$_packetSha',
            'contract-anexe-${widget.contract['register_number'] ?? widget.contract['id']}');
          if (mounted) setState(() => _packetOpened = true);
        }, icon: 'eye'),
        RegAction('Editează datele', () async {
          setState(() => _packetSha = null);
          _showStart();
        }),
      ]),
      Text('Cum semnezi', style: PaType.title),
      RadioGroup<String>(groupValue: _method, onChanged: (v) => setState(() => _method = v ?? _method), child: Column(children: [
        for (final e in methods.entries) PressScale(child: RadioListTile<String>(contentPadding: EdgeInsets.zero, value: e.key, title: Text(e.value))),
      ])),
      ExpandableSection(open: _method == 'external_upload', child: RegCol([
        const PaNote('Descarcă PDF-ul, semnează-l în afara aplicației și încarcă-l.', tone: PaNoteTone.blue),
        RegActions([
          RegAction('Încarcă documentul semnat', () async { if (await pickAndUpload('$_path/signed-copy?packet_sha256=$_packetSha') && mounted) setState(() => _uploaded = true); }, icon: 'plus'),
          if (_uploaded) const PaStatus('Încărcat', tone: PaStTone.ok),
        ]),
      ])),
      ExpandableSection(open: _method == 'paper', child: const PaNote('Printează, semnează și predă documentul. Organizația confirmă primirea.', tone: PaNoteTone.blue)),
      ExpandableSection(open: _method == 'in_app', child: RegCol([
        SignaturePad(controller: _pad, label: 'Semnătura ta',
            hint: 'Semnează cu degetul, cu stylusul sau cu mouse-ul. Semnătura apare pe contract, sub numele tău.'),
        Text('Semnătura desenată apare pe contract și pe fiecare anexă bifată.', style: PaType.hint),
      ])),
      if (_paperOnly) const PaNote('Ai sub 16 ani după data nașterii de pe contract, așa că îl semnezi doar pe hârtie, împreună cu un părinte. Dacă data e greșită, apasă „Editează datele” și corecteaz-o, sau trimite contractul înapoi.', tone: PaNoteTone.amber),
      RegCheck('Am citit contractul și Anexa 1 (fișa de voluntariat) și le semnez.', value: _acceptContract, onChanged: (v) => setState(() => _acceptContract = v)),
      RegCheck('Am citit fișa de protecție (Anexa 2) și semnez declarația din ea.', value: _acceptProtection, onChanged: (v) => setState(() => _acceptProtection = v)),
      RegCheck('Sunt de acord cu prelucrarea datelor mele (Anexa 3, GDPR) și semnez consimțământul.', value: _acceptGdpr, onChanged: (v) => setState(() => _acceptGdpr = v)),
      RegForm(
        submit: 'Semnează', onDone: () => Navigator.of(context).pop(true),
        fields: const [],
        onSubmit: (_) async {
          if (!_acceptContract || !_acceptProtection || !_acceptGdpr) throw 'Bifează cele trei acorduri: contractul, fișa de protecție și prelucrarea datelor.';
          if (!_packetOpened) throw 'Deschide și citește contractul și anexele.';
          if (_method == 'external_upload' && !_uploaded) throw 'Încarcă întâi documentul semnat.';
          String? drawn;
          if (_method == 'in_app') {
            final checked = await _pad.validate();
            if (!checked.ok) throw signatureMessages[checked.problem]!;
            drawn = checked.png;
          }
          if (!context.mounted) return;
          // Sending a signature is asked once more, with the signature drawn, as signing is.
          final how = signMethods(widget.settings)[_method] ?? _method;
          if (!await confirmSheet(context, title: 'Trimiți semnătura?',
              message: 'Semnezi documentul pentru ${str(widget.contract['org_name'])} ($how). După trimitere nu mai poți modifica semnătura.',
              confirm: 'Da, semnez', child: drawn == null ? null : signaturePreview(drawn, 'Semnătura ta'))) {
            throw const RegDeclined();
          }
          await regApi.post<dynamic>('$_path/sign', {'method': _method, 'accepted': true, 'packet_sha256': _packetSha, 'signature_png': ?drawn,
            'consents': {'contract': _acceptContract, 'protection': _acceptProtection, 'gdpr': _acceptGdpr}});
          toast('Semnătura a fost trimisă.', success: true);
        },
      ),
    ]);
  }
}

/// A drawn signature, as the confirmation shows it before it is sent.
Widget signaturePreview(String dataUrl, String label) => Semantics(
      label: label,
      image: true,
      child: Container(
        height: 90,
        decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Pa.b100), borderRadius: BorderRadius.circular(10)),
        child: Image.memory(base64Decode(dataUrl.substring(dataUrl.indexOf(',') + 1)), fit: BoxFit.contain, excludeFromSemantics: true),
      ),
    );

/// The organization countersigns a contract: its representative draws the signature (checked by the pad),
/// confirms it once more, and it goes on the final contract in the organization's signature field.
Future<bool> countersignContract(BuildContext context, {required String path, required String who, required Object? number}) async =>
    await showPaSheet<bool>(context, title: 'Contrasemnează', builder: (ctx) => _CountersignBody(path: path, who: who, number: number)) == true;

class _CountersignBody extends StatefulWidget {
  const _CountersignBody({required this.path, required this.who, required this.number});
  final String path, who;
  final Object? number;
  @override
  State<_CountersignBody> createState() => _CountersignBodyState();
}

class _CountersignBodyState extends State<_CountersignBody> {
  final _pad = SignaturePadController();
  bool _drawn = false, _busy = false;

  Future<void> _sign() async {
    // The pad says on itself what is missing; nothing is sent until it is a signature.
    final checked = await _pad.validate();
    if (!checked.ok || !mounted) return;
    final ok = await confirmSheet(context, title: 'Contrasemnezi contractul?',
        message: 'Contractul nr. ${widget.number ?? '—'} al lui ${widget.who} intră în vigoare cu această semnătură. După contrasemnare nu mai poate fi schimbată.',
        confirm: 'Contrasemnează', child: signaturePreview(checked.png!, 'Semnătura reprezentantului organizației'));
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await regApi.post<dynamic>(widget.path, {'signature_png': checked.png});
      toast('Contractul a fost contrasemnat și este în vigoare.', success: true);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      toast(regError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Contractul nr. ${widget.number ?? '—'} al lui ${widget.who} e semnat de voluntar. Semnătura organizației îl pune în vigoare.', style: PaType.sub),
        const SizedBox(height: 14),
        SignaturePad(controller: _pad, label: 'Semnătura reprezentantului organizației',
            hint: 'Semnează cu degetul, cu stylusul sau cu mouse-ul. Semnătura apare pe contract, în locul semnăturii organizației.',
            onChanged: (v) => setState(() => _drawn = v)),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: PaButton('Contrasemnează', kind: PaBtnKind.blue, block: true, onTap: _busy || !_drawn ? null : _sign)),
          const SizedBox(width: 10),
          PaButton('Anulează', kind: PaBtnKind.soft, onTap: _busy ? null : () => Navigator.of(context).pop(false)),
        ]),
      ]);
}
