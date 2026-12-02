import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/exports/files.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';

// Delegations, the audit log, the settings, the spreadsheet import and export, the pilot switch.

const _xlsxMime = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

class OrgDelegations extends StatelessWidget {
  const OrgDelegations({super.key, required this.access});
  final RegAccess access;
  Future<bool> _new(BuildContext context) async {
    final r = await Future.wait<dynamic>([regApi.get(regPath(access.orgId, 'people')), regApi.get('/api/departments/public/${access.orgId}'), regApi.get('/api/organizations/opportunities')].map((f) => f.catchError((Object e) => null)));
    final people = asList(asMap(r[0])['people']).where((p) => p['student_id'] != null).toList();
    final departments = asList(r[1] is List ? r[1] : asMap(r[1])['departments']);
    final events = asList(r[2] is List ? r[2] : asMap(r[2])['opportunities'] ?? asMap(r[2])['items']);
    if (!context.mounted) return false;
    return regForm(context, title: 'Delegare nouă', note: 'Rolurile au permisiuni implicite. Aici adaugi sau scoți excepții. Se pierd la schimbarea rolului sau la plecare.', fields: [
      RegField('student_id', 'Membru', type: RegType.select, required: true, options: [for (final p in people) ('${p['student_id']}', str(p['full_name']))]),
      RegField('permission', 'Permisiune', type: RegType.select, required: true, options: optionsOf(permissionLabels)),
      const RegField('effect', 'Efect', type: RegType.select, required: true, options: [('allow', 'Permite'), ('deny', 'Interzice')], initial: 'allow'),
      RegField('scope', 'Unde', type: RegType.select, required: true, options: [('org', 'Toată organizația'), if (departments.isNotEmpty) ('department', 'Departament'), if (events.isNotEmpty) ('event', 'Eveniment')], initial: 'org'),
      RegField('department_id', 'Departament', type: RegType.select, required: true, options: [for (final x in departments) ('${x['id']}', str(x['name']))], visible: (v) => v['scope'] == 'department'),
      RegField('opportunity_id', 'Eveniment', type: RegType.select, required: true, options: [for (final x in events) ('${x['id']}', str(x['title']))], visible: (v) => v['scope'] == 'event'),
    ], onSubmit: (v) async => regApi.post<dynamic>(regPath(access.orgId, 'delegations'), {
          'student_id': toInt(v['student_id']), 'permission': v['permission'], 'effect': v['effect'],
          if (v['department_id'] != null) 'department_id': toInt(v['department_id']), if (v['opportunity_id'] != null) 'opportunity_id': toInt(v['opportunity_id']),
        }));
  }

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'delegations')))['delegations']),
        builder: (context, rows, reload) => RegCol([
          RegAction('Delegare nouă', () async { if (await _new(context)) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
          if (rows.isEmpty) const PaEmpty(icon: 'shield', title: 'Nicio delegare'),
          for (final d in rows) RegCard(
            title: str(d['student_name']), status: d['revoked_at'] != null ? ('Revocată', PaStTone.off) : d['effect'] == 'deny' ? ('Interzice', PaStTone.bad) : ('Permite', PaStTone.ok),
            lines: ['${permissionLabels[d['permission']] ?? d['permission']} · ${str(d['department_name'], str(d['opportunity_title'], 'Toată organizația'))}', str(d['org_role'])],
            actions: [if (d['revoked_at'] == null) RegAction('Revocă', () async {
              if (await confirmSheet(context, title: 'Revoci delegarea?', confirm: 'Revocă', danger: true)) { await regApi.delete<dynamic>(regPath(access.orgId, 'delegations/${d['id']}')); await reload(); }
            }, kind: PaBtnKind.red)],
          ),
        ]),
      );
}

class AuditLog extends StatefulWidget {
  const AuditLog({super.key, required this.access});
  final RegAccess access;
  @override
  State<AuditLog> createState() => _AuditLogState();
}

// Same labels as frontend/src/features/registry/copy/ro.json (audit).
const _auditActions = <String, String>{'amendment.create': 'Act adițional creat', 'amendment.send': 'Act adițional trimis la semnare', 'amendment.return': 'Act adițional trimis la refacere', 'amendment.countersign': 'Act adițional contrasemnat', 'amendment.cancel': 'Act adițional anulat', 'amendment.signed_copy': 'Copie semnată a actului adițional încărcată', 'attestation.create': 'Adeverință emisă', 'attestation.reject': 'Cerere de adeverință respinsă', 'contract.create': 'Contract creat', 'contract.update': 'Contract modificat', 'contract.delete': 'Contract șters', 'contract.send': 'Contract trimis la semnare', 'contract.return': 'Contract trimis la refacere', 'contract.countersign': 'Contract contrasemnat', 'contract.paper': 'Contract marcat pe hârtie', 'contract.received_on_paper': 'Contract primit pe hârtie', 'contract.signed_copy': 'Copie semnată a contractului încărcată', 'contract.terminate': 'Contract încetat', 'contract.close': 'Contract închis', 'contract.retry_close': 'Închiderea contractului reluată', 'contract.suggest': 'Contract propus', 'contract.expiry_notice': 'Aviz de expirare a contractului trimis', 'delegation.grant': 'Delegare acordată', 'delegation.revoke': 'Delegare revocată', 'document.issue': 'Document emis', 'document.pdf': 'PDF generat', 'document.replace': 'Document înlocuit', 'document.retry': 'Generarea documentului reluată', 'document.revoke': 'Document revocat', 'dues.plan': 'Plan de cotizații salvat', 'dues.record': 'Plată de cotizație înregistrată', 'dues.confirm': 'Plată de cotizație confirmată', 'dues.reject': 'Plată de cotizație respinsă', 'evaluation.submit': 'Evaluare trimisă', 'export.xlsx': 'Export Excel', 'hours.approve': 'Ore aprobate', 'hours.needs_info': 'Ore trimise pentru detalii', 'hours.reject': 'Ore respinse', 'hours.correct': 'Ore corectate', 'hours.presence': 'Ore din prezență', 'hours.decide': 'Ore decise', 'import.upload': 'Fișier Excel încărcat', 'import.commit': 'Import aplicat', 'import.revert': 'Import anulat', 'letterhead.add_variant': 'Variantă de antet adăugată', 'letterhead.replace': 'Antet înlocuit', 'letterhead.remove': 'Antet șters', 'meeting.update': 'Ședință modificată', 'meeting.close': 'Ședință închisă', 'meeting.excuse': 'Absență motivată', 'role_sheet.create': 'Fișa postului creată', 'role_sheet.update': 'Fișa postului modificată', 'role_sheet.delete': 'Fișa postului ștearsă', 'score.entry': 'Punctaj acordat', 'score.review': 'Punctaj verificat', 'score.contest': 'Punctaj contestat', 'score.membership': 'Calitate de membru schimbată', 'settings.update': 'Setări modificate', 'task.create': 'Task creat', 'task.accept': 'Propunere de task acceptată', 'task.reject': 'Propunere de task respinsă', 'task.start': 'Task început', 'task.submit': 'Task predat', 'task.return': 'Task trimis la refacere', 'task.validate': 'Task validat', 'task.cancel': 'Task anulat', 'template.create': 'Model creat', 'template.update': 'Model modificat', 'template.publish': 'Model publicat', 'template.new_version': 'Versiune nouă de model', 'template.delete': 'Model șters'};
const _auditResources = <String, String>{'amendment': 'actul adițional', 'attestation': 'adeverința', 'contract': 'contractul', 'delegation': 'delegarea', 'document': 'documentul', 'dues_payment': 'plata', 'dues_plan': 'planul de cotizații', 'evaluation': 'evaluarea', 'export': 'exportul', 'hours': 'orele', 'import': 'importul', 'letterhead': 'antetul', 'meeting': 'ședința', 'person': 'persoana', 'role_sheet': 'fișa postului', 'score_entry': 'punctajul', 'score_review': 'verificarea', 'score_ruleset': 'regulile de punctaj', 'settings': 'setările', 'task': 'taskul', 'template': 'modelul'};
String _auditLabel(Map<String, dynamic> e) {
  final action = str(e['action']);
  // The server sends the Romanian label of every action; the local table covers an older server.
  final label = str(e['action_label']);
  if (label.isNotEmpty) return label;
  return _auditActions[action] ?? '${_auditResources[e['resource_type']] ?? str(e['resource_type'])} · ${action.split('.').last.replaceAll('_', ' ')}';
}

class _AuditLogState extends State<AuditLog> {
  final _rows = <Map<String, dynamic>>[];
  bool _more = true;
  static const _limit = 50;
  Future<List<Map<String, dynamic>>> _page([Object? before]) async => asList(asMap(await regApi.get(regPath(widget.access.orgId, 'audit'), {'before': before, 'limit': _limit}))['entries']);
  @override
  Widget build(BuildContext context) => RegLoad<bool>(
        load: () async { final p = await _page(); _rows..clear()..addAll(p); _more = p.length == _limit; return true; },
        builder: (context, _, reload) => RegCol([
          if (_rows.isEmpty) const PaEmpty(icon: 'clock', title: 'Jurnalul este gol'),
          if (_rows.isNotEmpty) PaList(children: [for (final e in _rows) PaRow(title: '${_auditLabel(e)}${e['resource_id'] != null ? ' #${e['resource_id']}' : ''}', titleMaxLines: 2,
              sub: '${fmtDay(e['created_at'])} ${clockOf(e['created_at'])} · ${str(e['actor_name'], 'Sistem')} (${str(e['acted_as_label']).isNotEmpty ? e['acted_as_label'] : e['acted_as'] == 'organization' ? 'organizația' : e['acted_as'] == 'system' ? 'sistem' : e['acted_as']})${str(e['reason']).isNotEmpty ? ' · ${e['reason']}' : ''}')]),
          if (_more && _rows.isNotEmpty) RegAction('Mai multe', () async { final p = await _page(_rows.last['id']); if (mounted) setState(() { _rows.addAll(p); _more = p.length == _limit; }); }),
        ]),
      );
}

class OrgSettings extends StatelessWidget {
  const OrgSettings({super.key, required this.access, required this.onChanged});
  final RegAccess access;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final s = access.settings;
    return PaCard(pad: true, child: RegForm(key: ValueKey('settings-${access.orgId}'), submit: 'Salvează', onDone: () { toast('Salvat.', success: true); onChanged(); }, fields: [
      RegField('scoring_enabled', 'Punctaj intern', type: RegType.toggle, initial: s['scoring_enabled']), RegField('dues_enabled', 'Cotizații', type: RegType.toggle, initial: s['dues_enabled']),
      RegField('collect_cnp', 'Cere CNP-ul (doar cu temei legal)', type: RegType.toggle, initial: s['collect_cnp']), RegField('in_app_signature', 'Accept semnătura prin bifă în aplicație', type: RegType.toggle, initial: s['in_app_signature']),
      RegField('iban', 'IBAN', initial: s['iban']), RegField('bank_name', 'Banca', initial: s['bank_name']), RegField('contact_email', 'E-mail de contact', initial: s['contact_email']),
      RegField('contract_months', 'Durata implicită a contractului (luni)', type: RegType.number, required: true, initial: s['contract_months'] ?? 12),
    ], onSubmit: (v) async => regApi.patch<dynamic>(regPath(access.orgId, 'settings'), {...v, 'iban': v['iban']?.toString().replaceAll(' ', '')})));
  }
}

/// The admin's switch of the pilot for one organization.
class PilotToggle extends StatelessWidget {
  const PilotToggle({super.key, required this.orgId});
  final int orgId;
  Future<void> _set(bool on) async {
    await regApi.put<dynamic>(regPath(orgId, 'pilot'), {'enabled': on});
    toast(on ? 'Registrul este pornit pentru organizație.' : 'Registrul este oprit pentru organizație.', success: true);
  }

  @override
  Widget build(BuildContext context) => RegCard(title: 'Registrul voluntarilor (pilot)', actions: [
        RegAction('Pornește pilotul', () => _set(true), kind: PaBtnKind.em),
        RegAction('Oprește pilotul', () async { if (await confirmSheet(context, title: 'Oprești pilotul?', message: 'Documentele emise rămân accesibile și verificabile.', confirm: 'Oprește', danger: true)) await _set(false); }, kind: PaBtnKind.red),
      ]);
}

// ── Excel ───────────────────────────────────────────────────────────────────

/// The columns each kind of record can take (the server's list, registry-import/entities.js).
const importFields = <String, Map<String, String>>{
  'department': {'name': 'Departament'},
  'person_contract': {
    'number': 'Nr. contract', 'contract_date': 'Data contractului', 'full_name': 'Nume și prenume', 'cnp': 'CNP', 'address': 'Domiciliu', 'phone': 'Telefon', 'email': 'E-mail', 'department': 'Departament',
    'coordinator': 'Coordonator', 'role': 'Rol', 'start_date': 'Data început', 'end_date': 'Data final', 'suspended': 'Suspendat', 'status': 'Status', 'total_hours': 'Total ore', 'total_dues': 'Total cotizații', 'activities': 'Activități', 'notes': 'Observații',
  },
  'amendment': {'contract': 'Nr. contract', 'date': 'Data actului', 'type': 'Tip modificare', 'old_value': 'Valoare veche', 'new_value': 'Valoare nouă', 'new_end_date': 'Noua dată finală', 'notes': 'Observații'},
  'dues_payment': {'contract': 'Nr. contract', 'paid_on': 'Data plății', 'amount': 'Suma', 'period': 'Perioada', 'method': 'Metoda', 'receipt': 'Nr. chitanță', 'notes': 'Observații'},
  'meeting_attendance': {'contract': 'Nr. contract', 'date': 'Data ședinței', 'type': 'Tip ședință', 'present': 'Prezent', 'excused': 'Absență motivată', 'points': 'Punctaj', 'notes': 'Observații'},
  'activity_hours': {'contract': 'Nr. contract', 'date': 'Data', 'title': 'Activitatea', 'hours': 'Ore lucrate', 'description': 'Descriere', 'skills': 'Aptitudini', 'notes': 'Observații'},
  'score_rule': {'code': 'Cod', 'name': 'Activitate / rol', 'points': 'Punctaj unitar', 'unit': 'Unitate', 'variable': 'Variabil', 'interval': 'Interval', 'notes': 'Observații'},
  'score_entry': {'contract': 'Nr. contract', 'date': 'Data', 'activity': 'Activitatea', 'unit_points': 'Punctaj unitar', 'quantity': 'Cantitate', 'points': 'Punctaj total', 'notes': 'Observații'},
  'penalty': {'contract': 'Nr. contract', 'date': 'Data', 'reason': 'Motiv', 'points': 'Punctaj', 'notes': 'Observații'},
};

class OrgExcel extends StatelessWidget {
  const OrgExcel({super.key, required this.access});
  final RegAccess access;
  String _path(String p) => regPath(access.orgId, p);

  Future<void> _open(BuildContext context, {Map<String, dynamic>? uploaded, int? id}) async =>
      Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => ImportWizard(access: access, uploaded: uploaded, importId: id)));

  Future<void> _export(BuildContext context) async => regForm(context, title: 'Export Excel', submit: 'Exportă', fields: const [
        RegField('from', 'De la', type: RegType.date), RegField('to', 'Până la', type: RegType.date),
      ], onSubmit: (v) async {
        final data = await regApi.bytes(_path('export.xlsx'), {'from': v['from'], 'to': v['to']});
        await saveExport(data, 'registru-voluntari.xlsx', _xlsxMime);
      });

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(_path('imports')))['imports']),
        builder: (context, rows, reload) => RegCol([
          const PaNote('Importul nu trimite e-mailuri, notificări sau credite.', tone: PaNoteTone.blue),
          RegActions([
            RegAction('Import Excel', () async {
              final f = await pickFileXlsx();
              if (f == null) return;
              final r = asMap(await uploadTo(_path('imports'), f));
              if (context.mounted) await _open(context, uploaded: r);
              await reload();
            }, kind: PaBtnKind.blue, icon: 'plus'),
            RegAction('Export Excel', () => _export(context), icon: 'download'),
          ]),
          if (rows.isNotEmpty) Text('Importuri', style: PaType.h3),
          for (final i in rows) RegCard(title: str(i['file_name']), status: (const {'preview': 'Previzualizare', 'committed': 'Importat', 'reverted': 'Anulat'}[i['status']] ?? '', toneOf(str(i['status']))), lines: [fmtDay(i['created_at'])],
              onTap: () async { await _open(context, id: toInt(i['id'])); await reload(); }),
        ]),
      );
}

/// The import in steps: sheets and columns, preview with its conflicts, confirmation.
class ImportWizard extends StatefulWidget {
  const ImportWizard({super.key, required this.access, this.uploaded, this.importId});
  final RegAccess access;
  final Map<String, dynamic>? uploaded;
  final int? importId;
  @override
  State<ImportWizard> createState() => _ImportWizardState();
}

class _ImportWizardState extends State<ImportWizard> {
  late final int _id = widget.importId ?? toInt(asMap(widget.uploaded?['import'])['id']);
  late final List<Map<String, dynamic>> _sheets = asList(widget.uploaded?['sheets']);
  late final Map<String, String> _entity = {for (final s in _sheets) str(s['name']): str(s['suggested_entity'])};
  final Map<String, int?> _keys = {};
  late final Map<String, Map<String, int>> _columns = {for (final s in _sheets) str(s['name']): {for (final e in asMap(s['suggested_mapping']).entries) e.key: toInt(e.value)}};
  late final Map<String, TextEditingController> _header = {for (final s in _sheets) str(s['name']): TextEditingController(text: '${toInt(s['header_row'], 1)}')};
  final _saveAs = TextEditingController();
  Map<String, dynamic>? _preview;
  List<Map<String, dynamic>> _mappings = [];
  String? _error;
  String _outcome = '';
  int _visibleRows = 50;
  Map<String, dynamic> get _availableFields => asMap(_preview?['fields'] ?? widget.uploaded?['fields']);
  String get _path => regPath(widget.access.orgId, 'imports/$_id');

  @override
  void initState() {
    super.initState();
    if (widget.importId != null) { _read(); } else { _loadMappings(); }
  }

  @override
  void dispose() { for (final c in [_saveAs, ..._header.values]) { c.dispose(); } super.dispose(); }

  Future<void> _loadMappings() async {
    try {
      final r = asList(asMap(await regApi.get(regPath(widget.access.orgId, 'import-mappings')))['mappings']);
      if (mounted) setState(() => _mappings = r);
    } catch (_) {
      // Only a shortcut: the columns can still be chosen by hand.
    }
  }

  void _use(String name) {
    final saved = asMap(_mappings.firstWhere((m) => m['name'] == name)['mapping']);
    setState(() {
      for (final s in asList(saved['sheets'])) {
        final n = str(s['name']);
        if (!_entity.containsKey(n)) continue;
        _entity[n] = str(s['entity']);
        _columns[n] = {for (final e in asMap(s['columns']).entries) e.key: toInt(e.value)};
        _keys[n] = s['key_column'] == null ? null : toInt(s['key_column']);
        _header[n]!.text = '${toInt(s['header_row'], 1)}';
      }
    });
  }

  Future<void> _read() async {
    try {
      final r = asMap(await regApi.get(_path));
      if (mounted) setState(() { _preview = r; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = regError(e));
    }
  }

  Future<void> _map() async {
    final sheets = [for (final s in _sheets) {
      'name': s['name'], 'entity': _entity[s['name']]!.isEmpty ? null : _entity[s['name']], 'header_row': int.tryParse(_header[s['name']]!.text.trim()) ?? toInt(s['header_row'], 1), 'key_column': _entity[s['name']]!.isEmpty ? null : _keys[s['name']], 'columns': columnsFor(_entity[s['name']]!, _columns[s['name']]!, _availableFields),
    }];
    if (sheets.every((s) => s['entity'] == null)) throw ApiError('Alege ce conține cel puțin o foaie.');
    final r = asMap(await regApi.put<dynamic>('$_path/mapping', {'sheets': sheets, if (_saveAs.text.trim().isNotEmpty) 'save_as': _saveAs.text.trim()}));
    if (r.containsKey('rows')) { setState(() => _preview = r); } else { await _read(); }
  }

  Future<void> _match(Map<String, dynamic> row) async {
    final targets = asMap(_preview?['match_targets']);
    final people = asList(targets['persons']), contracts = asList(targets['contracts']);
    if (await regForm(context, title: 'Asociază', note: '${row['sheet']}, rândul ${row['row']}: ${str(row['message'])}', fields: [
      const RegField('how', 'Cum', type: RegType.select, required: true, options: [('person', 'Cu o persoană'), ('contract', 'Cu un contract'), ('skip', 'Sari peste')], initial: 'person'),
      RegField('person_id', 'Persoana', type: RegType.select, required: true, options: [for (final p in people) ('${p['id']}', str(p['name']))], visible: (v) => v['how'] == 'person'),
      RegField('contract_id', 'Contractul', type: RegType.select, required: true, options: [for (final c in contracts) ('${c['id']}', 'Nr. ${c['number'] ?? '—'}')], visible: (v) => v['how'] == 'contract'),
    ], onSubmit: (v) async => regApi.post<dynamic>('$_path/rows/${row['id']}/match', switch (v['how']) {
          'person' => {'person_id': toInt(v['person_id'])}, 'contract' => {'contract_id': toInt(v['contract_id'])}, _ => {'skip': true},
        }))) { await _read(); }
  }

  Widget _sheet(Map<String, dynamic> s) {
    final name = str(s['name']), columns = asList(s['columns']), mapped = _columns[name]!;
    return RegCard(title: name, lines: ['${s['rows']} rânduri'], child: RegCol(gap: 10, [
      CustomSelect(value: _entity[name], placeholder: 'Ignoră foaia', options: [('', 'Ignoră foaia'), ...optionsOf(importEntityLabels)], onChanged: (v) => setState(() => _entity[name] = v)),
      if (_entity[name]!.isNotEmpty) ...[
        PaTextField(label: 'Rândul cu antete', controller: _header[name], keyboard: TextInputType.number),
        Text('Coloană pentru identificarea rândului la reimport', style: PaType.sub),
        CustomSelect(value: '${_keys[name] ?? 0}', placeholder: 'Cheie automată', options: [('0', 'Automată'), for (final c in columns) ('${c['index']}', str(c['label'], 'Coloana ${c['index']}'))],
          onChanged: (value) => setState(() => _keys[name] = value == '0' ? null : int.parse(value))),
        for (final f in importFieldLabels(_entity[name]!, _availableFields).entries) Row(children: [
          Expanded(child: Text(f.value, style: PaType.text(14, weight: FontWeight.w600))),
          Expanded(child: CustomSelect(size: 'sm', value: '${mapped[f.key] ?? -1}', placeholder: 'Necartat', options: [('-1', 'Necartat'), for (final c in columns) ('${c['index']}', str(c['label'], 'Coloana ${c['index']}'))],
              onChanged: (v) => setState(() { if (v == '-1') { mapped.remove(f.key); } else { mapped[f.key] = int.parse(v); } }))),
        ]),
      ],
    ]));
  }

  List<Widget> _result(Map<String, dynamic> p) {
    final counts = asMap(p['counts']), imp = asMap(p['import']), status = str(imp['status'], 'preview');
    final rows = asList(p['rows']).where((r) => _outcome.isEmpty || r['outcome'] == _outcome).toList();
    return [
      RegChips(items: [('', 'Toate'), for (final e in importOutcomeLabels.entries) if (toInt(counts[e.key]) > 0) (e.key, '${e.value} (${counts[e.key]})')], value: _outcome, onChanged: (v) => setState(() { _outcome = v; _visibleRows = 50; })),
      if (asList(p['reconciliation']).isNotEmpty) ...[
        Text('Reconciliere', style: PaType.h3),
        PaList(children: [for (final r in asList(p['reconciliation'])) PaRow(title: str(r['label']), sub: 'În fișier: ${str(r['sheet_value'], '—')} · Calculat: ${str(r['computed_value'], '—')}', trailing: PaStatus(truthy(r['ok']) ? 'OK' : 'Diferență', tone: truthy(r['ok']) ? PaStTone.ok : PaStTone.warn))]),
      ],
      for (final r in rows.take(_visibleRows)) RegCard(
        title: str(r['label'], importEntityLabels[r['entity']] ?? ''), status: (importOutcomeLabels[r['outcome']] ?? '', r['outcome'] == 'error' ? PaStTone.bad : r['outcome'] == 'needs_match' ? PaStTone.warn : PaStTone.info),
        lines: ['${r['sheet']}, rândul ${r['row']}', str(r['message'])],
        actions: [if (status == 'preview' && r['outcome'] == 'needs_match') RegAction('Asociază', () => _match(r))],
      ),
      if (rows.length > _visibleRows) RegAction('Mai multe rânduri ($_visibleRows din ${rows.length})', () async => setState(() => _visibleRows += 50)),
      if (status == 'preview') RegAction('Confirmă importul', () async {
        if (!await confirmSheet(context, title: 'Confirmi importul?', message: 'Se scriu în registru rândurile noi și modificate.', confirm: 'Importă')) return;
        await regApi.post<dynamic>('$_path/commit');
        toast('Importul s-a încheiat.', success: true);
        await _read();
      }, kind: PaBtnKind.blue, size: PaBtnSize.lg, block: true),
      if (status == 'committed') RegAction('Anulează lotul', () async {
        if (!await confirmSheet(context, title: 'Anulezi lotul?', message: 'Documentele deja emise și jurnalul deciziilor se păstrează.', confirm: 'Anulează lotul', danger: true)) return;
        await regApi.post<dynamic>('$_path/revert');
        await _read();
      }, kind: PaBtnKind.red, block: true),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    return Scaffold(body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: RegCol([
      Row(children: [PaIconButton('back', label: 'Înapoi', onTap: () => Navigator.of(context).pop()), const SizedBox(width: 12), Expanded(child: Text('Import Excel', style: PaType.stitle))]),
      if (_error != null) PaError(message: _error, onRetry: _read)
      else if (p != null) ...[
        Text('3. Previzualizare', style: PaType.h3),
        ..._result(p),
        if (_sheets.isNotEmpty && asMap(p['import'])['status'] != 'committed' && asMap(p['import'])['status'] != 'reverted') RegAction('Înapoi la coloane', () async => setState(() => _preview = null)),
      ] else if (widget.importId != null) const PaSpinner()
      else ...[
        Text('2. Foile și coloanele', style: PaType.h3),
        if (_mappings.isNotEmpty) CustomSelect(value: null, placeholder: 'Folosește maparea salvată', options: [for (final m in _mappings) (str(m['name']), str(m['name']))], onChanged: _use),
        for (final s in _sheets) _sheet(s),
        PaTextField(label: 'Salvează maparea ca', controller: _saveAs),
        RegAction('Previzualizează', _map, kind: PaBtnKind.blue, size: PaBtnSize.lg, block: true),
      ],
    ])))])));
  }
}

/// Display the fields supported by the server, including newly introduced keys.
Map<String, String> importFieldLabels(String entity, Map<String, dynamic> catalog) {
  final labels = importFields[entity] ?? const <String, String>{};
  final fields = catalog[entity];
  if (fields is! List) return labels;
  return {for (final key in fields.whereType<String>()) key: labels[key] ?? key};
}

Map<String, int> columnsFor(String entity, Map<String, int> columns, Map<String, dynamic> catalog) {
  final allowed = importFieldLabels(entity, catalog);
  return {for (final entry in columns.entries) if (allowed.containsKey(entry.key)) entry.key: entry.value};
}
