import 'package:flutter/material.dart';

import '../../core/ui/address_field.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle;
import '../../core/api/api.dart';
import '../../core/exports/files.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../organization/org_b_common.dart' show OrgBDateField;
import 'reg_kit.dart';
import 'reg_import_preview.dart';
import '../../core/ui/motion.dart';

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
          RegHead('Delegări', actions: [RegAction('Delegare nouă', () async { if (await _new(context)) await reload(); }, kind: PaBtnKind.blue)]),
          const PaNote('Rolurile au permisiuni implicite. Aici adaugi sau scoți excepții. Se pierd la schimbarea rolului sau la plecare.', tone: PaNoteTone.blue),
          if (rows.isEmpty) const RegEmpty('lock', 'Nicio excepție')
          else AnimatedReorderList<Map<String, dynamic>>(
            items: rows,
            keyOf: (d) => d['id'] ?? '${d['student_id']}-${d['permission']}',
            spacing: 12,
            itemBuilder: (_, d) => RegCard(
              title: str(d['student_name']), status: d['revoked_at'] != null ? ('Revocată', PaStTone.off) : d['effect'] == 'deny' ? ('Interzice', PaStTone.bad) : ('Permite', PaStTone.ok),
              lines: ['${permissionLabels[d['permission']] ?? d['permission']} · ${str(d['department_name'], str(d['opportunity_title'], 'Toată organizația'))}', str(d['org_role'])],
              actions: [if (d['revoked_at'] == null) RegAction('Revocă', () async {
                if (await confirmSheet(context, title: 'Revoci delegarea?', confirm: 'Revocă', danger: true)) { await regApi.delete<dynamic>(regPath(access.orgId, 'delegations/${d['id']}')); await reload(); }
              }, kind: PaBtnKind.red)],
            ),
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
const _auditActions = <String, String>{
  'score.simple': 'Implicare: ore sau puncte',
  'document_text.save': 'Text implicit salvat',
  'document_text.reset': 'Text implicit readus la standard',
  'template.text_save': 'Text de formular salvat',
  'template.text_reset': 'Formular readus la textul CVISOR',
  'signature.replace': 'Semnătura organizației încărcată',
  'signature.remove': 'Semnătura organizației eliminată',
  'amendment.create': 'Act adițional creat', 'amendment.send': 'Act adițional trimis la semnare', 'amendment.return': 'Act adițional trimis la refacere', 'amendment.countersign': 'Act adițional contrasemnat', 'amendment.cancel': 'Act adițional anulat', 'amendment.signed_copy': 'Copie semnată a actului adițional încărcată',
  'attestation.create': 'Adeverință emisă', 'attestation.reject': 'Cerere de adeverință respinsă',
  'contract.create': 'Contract creat', 'contract.update': 'Contract modificat', 'contract.delete': 'Contract șters', 'contract.send': 'Contract trimis la semnare', 'contract.return': 'Contract trimis la refacere', 'contract.countersign': 'Contract contrasemnat', 'contract.paper': 'Contract marcat pe hârtie', 'contract.received_on_paper': 'Contract primit pe hârtie', 'contract.signed_copy': 'Copie semnată a contractului încărcată', 'contract.terminate': 'Contract încetat', 'contract.close': 'Contract închis', 'contract.retry_close': 'Închiderea contractului reluată', 'contract.suggest': 'Contract propus', 'contract.expiry_notice': 'Aviz de expirare a contractului trimis',
  'delegation.grant': 'Delegare acordată', 'delegation.revoke': 'Delegare revocată',
  'document.issue': 'Document emis', 'document.pdf': 'PDF generat', 'document.replace': 'Document înlocuit', 'document.retry': 'Generarea documentului reluată', 'document.revoke': 'Document revocat',
  'dues.plan': 'Plan de cotizații salvat', 'dues.record': 'Plată de cotizație înregistrată', 'dues.confirm': 'Plată de cotizație confirmată', 'dues.reject': 'Plată de cotizație respinsă',
  'evaluation.submit': 'Evaluare trimisă', 'export.xlsx': 'Export Excel',
  'hours.approve': 'Ore aprobate', 'hours.needs_info': 'Ore trimise pentru detalii', 'hours.reject': 'Ore respinse', 'hours.correct': 'Ore corectate', 'hours.presence': 'Ore din prezență', 'hours.decide': 'Ore decise',
  'import.upload': 'Fișier Excel încărcat', 'import.commit': 'Import aplicat', 'import.revert': 'Import anulat',
  'letterhead.add_variant': 'Variantă de antet adăugată', 'letterhead.replace': 'Antet înlocuit', 'letterhead.remove': 'Antet șters', 'letterhead.pages': 'Antet: pagini schimbate',
  'meeting.update': 'Ședință modificată', 'meeting.close': 'Ședință închisă', 'meeting.excuse': 'Absență motivată',
  'role_sheet.create': 'Fișa postului creată', 'role_sheet.update': 'Fișa postului modificată', 'role_sheet.delete': 'Fișa postului ștearsă',
  'score.entry': 'Punctaj acordat', 'score.review': 'Punctaj verificat', 'score.contest': 'Punctaj contestat', 'score.membership': 'Calitate de membru schimbată',
  'settings.update': 'Setări modificate',
  'task.create': 'Task creat', 'task.accept': 'Propunere de task acceptată', 'task.reject': 'Propunere de task respinsă', 'task.start': 'Task început', 'task.submit': 'Task predat', 'task.return': 'Task trimis la refacere', 'task.validate': 'Task validat', 'task.cancel': 'Task anulat', 'task.update': 'Task modificat',
  'template.create': 'Model creat', 'template.update': 'Model modificat', 'template.publish': 'Model publicat', 'template.new_version': 'Versiune nouă de model', 'template.delete': 'Model șters',
};
const _auditResources = <String, String>{'signature': 'semnătura', 'amendment': 'actul adițional', 'attestation': 'adeverința', 'contract': 'contractul', 'delegation': 'delegarea', 'document': 'documentul', 'dues_payment': 'plata', 'dues_plan': 'planul de cotizații', 'evaluation': 'evaluarea', 'export': 'exportul', 'hours': 'orele', 'import': 'importul', 'letterhead': 'antetul', 'meeting': 'ședința', 'person': 'persoana', 'role_sheet': 'fișa postului', 'score_entry': 'punctajul', 'score_review': 'verificarea', 'score_ruleset': 'regulile de punctaj', 'settings': 'setările', 'task': 'taskul', 'template': 'modelul'};
/// kit.tsx actorLine: the organization's account shows its name alone; import, presence and the system their label.
String _actorLine(Map<String, dynamic> e) {
  final name = str(e['actor_name']), actedAs = str(e['acted_as']);
  if (actedAs == 'organization') return name.isNotEmpty ? name : 'Organizația';
  if (actedAs == 'import') return 'Import din Excel';
  if (actedAs == 'presence') return 'Prezență confirmată';
  if (actedAs == 'system' || actedAs.isEmpty) return name.isNotEmpty ? name : 'Sistem';
  final role = str(e['acted_as_label']).isNotEmpty ? str(e['acted_as_label']) : actedAs;
  return name.isNotEmpty ? '$name ($role)' : role;
}

String _auditLabel(Map<String, dynamic> e) {
  final action = str(e['action']);
  // The site's wording (copy/ro.json auditActions) wins; the server's label covers an action the table lacks.
  final label = str(e['action_label']);
  return _auditActions[action] ?? (label.isNotEmpty ? label : '${_auditResources[e['resource_type']] ?? str(e['resource_type'])} · ${action.split('.').last.replaceAll('_', ' ')}');
}

class _AuditLogState extends State<AuditLog> {
  static const _limit = 20;
  int _page = 1;

  @override
  Widget build(BuildContext context) => DirectionalSwitcher(
        index: _page,
        child: RegLoad<Map<String, dynamic>>(
          key: ValueKey('audit-$_page'),
          load: () async => asMap(await regApi.get(regPath(widget.access.orgId, 'audit'), {'limit': _limit, 'page': _page})),
          builder: (context, data, _) {
            final rows = asList(data['entries']);
            final total = data['total'] == null ? rows.length : toInt(data['total']);
            final pages = (total / _limit).ceil().clamp(1, 9999);
            return RegCol([
              const RegHead('Jurnal'),
              if (rows.isEmpty && _page == 1)
                const RegEmpty('clock', 'Jurnalul este gol')
              else
                PaList(children: [
                  // AdminPanels.tsx AuditPanel: `.row.static`, a block title (#id), the actor line · reason, the day on the right.
                  for (final e in rows)
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 60),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(children: [
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${_auditLabel(e)}${e['resource_id'] != null ? ' #${e['resource_id']}' : ''}', style: PaType.title.copyWith(color: Pa.ink)),
                            // An inline `span.sub` in the row: its lines take the parent's 24px strut (1.5 × 16), not .sub's 18.2.
                            Text([_actorLine(e), str(e['reason'])].where((x) => x.isNotEmpty).join(' · '), style: PaType.sub.copyWith(height: 24 / 13)),
                          ])),
                          const SizedBox(width: 12),
                          Text(fmtDay(e['created_at']), style: PaType.hint),
                        ]),
                      ),
                    ),
                ]),
              if (pages > 1)
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  PaButton('Anterior', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _page > 1 ? () => setState(() => _page--) : null),
                  const SizedBox(width: 12),
                  AnimatedNumberText('$_page / $pages', style: PaType.num(PaType.text(13, weight: FontWeight.w600, color: Pa.muted))),
                  const SizedBox(width: 12),
                  PaButton('Următor', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _page < pages ? () => setState(() => _page++) : null),
                ]),
            ]);
          },
        ),
      );
}

const _legalKeys = [
  'legal_name', 'fiscal_code', 'legal_form', 'association_register_no', 'registered_office',
  'legal_rep_name', 'legal_rep_title', 'volunteer_coordinator', 'volunteer_coordinator_title',
];
const _startKinds = [
  ('attestation', 'Adeverință'),
  ('certificate', 'Certificat'),
  ('activity_report', 'Raport de activitate'),
  ('org_report', 'Raport de activitate al organizației'),
];

/// Data done once, in one auto-saving form (AdminPanels.tsx SettingsPanel):
/// legal details, register switches, document numbering, and payment/contract defaults.
class OrgSettings extends StatelessWidget {
  const OrgSettings({super.key, required this.access, required this.onChanged});
  final RegAccess access;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get('/api/volunteer-contracts/org/legal')),
        builder: (context, legal, _) => _OrgSettingsForm(access: access, legal: legal, onChanged: onChanged),
      );
}

class _OrgSettingsForm extends StatefulWidget {
  const _OrgSettingsForm({required this.access, required this.legal, required this.onChanged});
  final RegAccess access;
  final Map<String, dynamic> legal;
  final Future<void> Function() onChanged;
  @override
  State<_OrgSettingsForm> createState() => _OrgSettingsFormState();
}

class _OrgSettingsFormState extends State<_OrgSettingsForm> {
  static const _switches = [
    ('dues_enabled', 'Cotizații', 'Membrii văd suma și IBAN-ul și anunță plata; voi o confirmați.'),
    ('in_app_signature', 'Accept semnătura desenată în aplicație', 'Voluntarul își desenează semnătura pe contract, în aplicație. Altfel semnează pe hârtie sau încarcă documentul semnat.'),
    ('collect_cnp', 'Cere CNP-ul voluntarilor (pe contract)', 'Bifat: formularul de contract cere CNP-ul voluntarului, păstrat criptat. Debifați dacă ajung numele, adresa și actul de identitate.'),
    ('verify_qr', 'Pune cod QR de verificare pe documente', 'Un cod mic în colțul din dreapta jos al certificatelor, adeverințelor, actelor adiționale și rapoartelor.'),
  ];

  late final String? _president = str(widget.legal['team_president']).isEmpty ? null : str(widget.legal['team_president']);
  late String _repChoice;
  final Map<String, TextEditingController> _ctrls = {};
  final Map<String, FocusNode> _nodes = {};
  final Map<String, bool> _toggles = {};
  final Map<String, Object?> _saved = {};
  String _status = 'idle'; // idle | saving | saved | error
  List<String> _missing = const [];
  Future<void> _queue = Future.value();

  bool _sameText(String? a, String? b) => (a ?? '').trim().toLowerCase() == (b ?? '').trim().toLowerCase();

  void _initCtrl(String k, String initial, {required bool isLegal}) {
    _saved[k] = initial;
    _ctrls[k] = TextEditingController(text: initial);
    final node = FocusNode();
    node.addListener(() {
      if (!node.hasFocus) {
        if (isLegal) {
          _saveLegal();
        } else {
          _saveSetting(k, _ctrls[k]!.text.trim());
        }
      }
    });
    _nodes[k] = node;
  }

  @override
  void initState() {
    super.initState();
    final l = widget.legal;
    final s = widget.access.settings;
    final starts = asMap(s['start_numbers']);
    _repChoice = _president != null && (str(l['legal_rep_name']).isEmpty || _sameText(str(l['legal_rep_name']), _president)) ? 'president' : 'other';
    _saved['rep_choice'] = _repChoice;

    for (final k in _legalKeys) {
      final val = k == 'legal_name' ? str(l[k], str(l['name'])) : str(l[k]);
      _initCtrl(k, val, isLegal: true);
    }
    _initCtrl('register_start_number', l['register_start_number'] == null ? '' : '${l['register_start_number']}', isLegal: true);

    for (final (k, _, _) in _switches) {
      final on = truthy(s[k]);
      _toggles[k] = on;
      _saved[k] = on;
    }
    for (final (k, _) in _startKinds) {
      _initCtrl('start_$k', starts[k] == null ? '' : '${starts[k]}', isLegal: false);
    }
    _initCtrl('iban', str(s['iban']), isLegal: false);
    _initCtrl('bank_name', str(s['bank_name']), isLegal: false);
    _initCtrl('contact_email', str(s['contact_email']), isLegal: false);
    _initCtrl('contract_months', str(s['contract_months'], '12'), isLegal: false);
    // What CVISOR already knows is written in where nothing was saved yet (the profile's address, the account's
    // e-mail); it is saved when the field is left, like anything typed.
    if (_ctrls['registered_office']!.text.isEmpty) _ctrls['registered_office']!.text = str(l['profile_address']);
    if (_ctrls['contact_email']!.text.isEmpty) _ctrls['contact_email']!.text = str(l['account_email']);
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) { c.dispose(); }
    for (final n in _nodes.values) { n.dispose(); }
    super.dispose();
  }

  void _enqueue(Future<void> Function() work, VoidCallback onDone) {
    setState(() => _status = 'saving');
    _queue = _queue.then((_) async {
      try {
        await work();
        onDone();
        if (mounted) setState(() => _status = 'saved');
      } catch (e) {
        if (mounted) setState(() => _status = 'error');
        toast(regError(e, 'Nu s-a salvat.'), error: true);
      }
    });
  }

  void _saveSetting(String name, Object? value) {
    if (_saved[name] == value) return;
    Map<String, dynamic>? patch;
    if (name.startsWith('start_')) {
      final raw = str(value).trim();
      final n = raw.isEmpty ? null : int.tryParse(raw);
      if (raw.isNotEmpty && (n == null || n < 1 || n > 1000000)) {
        toast('Numărul trebuie să fie între 1 și 1.000.000.', error: true);
        return;
      }
      patch = {'start_numbers': {name.substring(6): n}};
    } else if (name == 'iban') {
      final clean = str(value).replaceAll(RegExp(r'\s+'), '').toUpperCase();
      patch = {'iban': clean.isEmpty ? null : clean};
    } else if (name == 'contract_months') {
      final n = int.tryParse(str(value).trim());
      if (n == null || n < 1 || n > 60) {
        toast('Durata implicită e un număr de luni între 1 și 60.', error: true);
        return;
      }
      patch = {'contract_months': n};
    } else if (name == 'bank_name' || name == 'contact_email') {
      final t = str(value).trim();
      patch = {name: t.isEmpty ? null : t};
    } else {
      patch = {name: value == true};
    }
    _enqueue(
      () async {
        await regApi.patch<dynamic>(regPath(widget.access.orgId, 'settings'), patch);
        await widget.onChanged();
      },
      () => _saved[name] = value,
    );
  }

  void _saveLegal() {
    final allKeys = [..._legalKeys, 'register_start_number'];
    final current = {
      for (final k in allKeys) k: _ctrls[k]!.text.trim(),
      'rep_choice': _repChoice,
    };
    if (current.entries.every((e) => _saved[e.key] == e.value)) return;

    final req = <(String, String)>[
      ('legal_name', 'Denumirea legală'),
      ('fiscal_code', 'Cod de identificare fiscală (CUI)'),
      ('registered_office', 'Sediul'),
      if (_president == null || _repChoice == 'other') ('legal_rep_name', _president != null ? 'Numele reprezentantului legal' : 'Reprezentantul legal'),
    ];
    final missing = [for (final r in req) if (current[r.$1]!.isEmpty) r.$2];
    if (mounted) setState(() => _missing = missing);
    if (missing.isNotEmpty) return;

    final startRaw = current['register_start_number']!;
    final startNum = startRaw.isEmpty ? null : int.tryParse(startRaw);
    if (startRaw.isNotEmpty && (startNum == null || startNum < 1 || startNum > 1000000)) {
      toast('Următorul număr din registru e un întreg între 1 și 1.000.000.', error: true);
      return;
    }

    final body = <String, dynamic>{
      for (final k in _legalKeys) k: current[k]!.isEmpty ? null : current[k],
      if (_president != null && _repChoice == 'president') ...{
        'legal_rep_name': _president,
        'legal_rep_title': current['legal_rep_title']!.isEmpty ? 'Președinte' : current['legal_rep_title'],
      },
      'register_start_number': startNum,
      'registered_office_token': ?addressToken(current['registered_office']),
    };
    _enqueue(
      () => regApi.put<dynamic>('/api/volunteer-contracts/org/legal', body),
      () => _saved.addAll(current),
    );
  }

  Widget _field(String key, String label, {String? hint, bool required = false, TextInputType? keyboard, int? maxLength}) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text.rich(TextSpan(text: label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.4), children: [
        if (required) TextSpan(text: ' *', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFFDC2626))),
        if (!required) TextSpan(text: ' (opțional)', style: PaType.hint),
      ])),
      const SizedBox(height: 6),
      if (key == 'registered_office')
        PaAddressField(controller: _ctrls[key]!, title: label, style: paFieldStyle, decoration: paFieldDecoration(hint: hint), onPicked: (_) => _saveLegal())
      else
      TextField(
        controller: _ctrls[key],
        focusNode: _nodes[key],
        keyboardType: keyboard,
        maxLength: maxLength, buildCounter: paCounter,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => FocusScope.of(context).unfocus(),
        style: PaType.text(15, weight: FontWeight.w500, height: PaType.normalGeist),
        decoration: InputDecoration(
          filled: true,
          fillColor: const Color(0xFFFBFDFF),
          isDense: true,
          // `.pa .ctl`: min-height 48, padding 12px 14px. The desktop web's compact density would take 8 px off.
          visualDensity: VisualDensity.standard,
          constraints: const BoxConstraints(minHeight: 48),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: b(Pa.b100),
          enabledBorder: b(Pa.b100),
          focusedBorder: b(Pa.b600, 1.5),
        ),
      ),
      if (hint != null) ...[const SizedBox(height: 4), Text(hint, style: PaType.hint)],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final statusText = switch (_status) {
      'saving' => 'Se salvează…',
      'saved' => 'Salvat',
      'error' => 'Nu s-a salvat: corectează câmpul și ieși din el.',
      _ => 'Se salvează singur când schimbi o bifă sau ieși dintr-un câmp.',
    };
    return PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 14, [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Datele juridice ale organizației', style: PaType.h3),
        const SizedBox(height: 4),
        Text('Apar pe fiecare contract, fișă și certificat. Fără ele nu poți trimite contracte spre semnare.', style: PaType.sub),
        const SizedBox(height: 6),
        Text(statusText, style: PaType.hint.copyWith(color: _status == 'error' ? Pa.danger : Pa.soft)),
      ]),
      _field('legal_name', 'Denumirea legală', hint: 'Exact ca în actul de înființare', required: true, maxLength: 255),
      _field('fiscal_code', 'Cod de identificare fiscală (CUI)', required: true, maxLength: 255),
      _field('legal_form', 'Forma juridică', hint: 'De exemplu Asociație sau Fundație', maxLength: 100),
      _field('association_register_no', 'Numărul din Registrul asociațiilor și fundațiilor', maxLength: 100),
      _field('registered_office', 'Sediul', hint: 'Localitatea, strada, numărul', required: true, maxLength: 500),
      if (_president != null)
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Reprezentantul legal', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.4)),
          const SizedBox(height: 6),
          CustomSelect(
            value: _repChoice,
            placeholder: 'Reprezentantul legal',
            field: true,
            options: [('president', 'Președintele din echipă: $_president'), ('other', 'Altă persoană')],
            onChanged: (v) {
              setState(() => _repChoice = v);
              _saveLegal();
            },
          ),
          const SizedBox(height: 4),
          Text('Cine semnează în numele asociației, de obicei președintele', style: PaType.hint),
        ]),
      ExpandableSection(
        open: _president == null || _repChoice == 'other',
        child: _field(
          'legal_rep_name',
          _president != null ? 'Numele reprezentantului legal' : 'Reprezentantul legal',
          hint: _president != null ? null : 'Cine semnează în numele asociației. Când cineva are rolul de Președinte în echipă, îl poți alege direct.',
          required: true,
          maxLength: 255,
        ),
      ),
      _field('legal_rep_title', 'Funcția reprezentantului', hint: 'Apare sub semnătură, de exemplu Președinte', maxLength: 255),
      _field('volunteer_coordinator', 'Coordonatorul voluntarilor (implicit)', hint: 'Se pune pe contractele care nu au coordonator.', maxLength: 255),
      _field('volunteer_coordinator_title', 'Funcția coordonatorului', hint: 'Apare pe certificat și raport, de exemplu Director. Gol: Coordonator.', maxLength: 100),
      _field('register_start_number', 'Următorul număr din registrul pe hârtie', hint: 'Contractele din CVISOR continuă numerotarea de aici. Lasă gol dacă pornești registrul acum, de la 1.', keyboard: TextInputType.number),
      if (_missing.isNotEmpty)
        PaNote('Datele juridice se salvează când sunt completate: ${_missing.join(', ')}.', tone: PaNoteTone.amber),
      Text('Ce folosește registrul', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(border: Border.all(color: Pa.line), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          for (final (i, (key, label, hint)) in _switches.indexed)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(border: i == 0 ? null : const Border(top: BorderSide(color: Pa.line))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: PaType.title.copyWith(color: Pa.ink)),
                  const SizedBox(height: 2),
                  Text(hint, style: PaType.sub),
                ])),
                const SizedBox(width: 12),
                PaSwitch(
                  value: _toggles[key]!,
                  label: label,
                  onChanged: (v) {
                    setState(() => _toggles[key] = v);
                    _saveSetting(key, v);
                  },
                ),
              ]),
            ),
        ]),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Numerotarea documentelor', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
        const SizedBox(height: 2),
        Text('Dacă ați numerotat până acum pe hârtie sau în Word, scrie de la ce număr continuă fiecare. Gol: după ultimul emis în CVISOR.', style: PaType.hint),
      ]),
      for (final (k, label) in _startKinds) _field('start_$k', label, hint: 'Următorul număr', keyboard: TextInputType.number),
      Text('Plăți, contact și contracte', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
      _field('iban', 'IBAN', maxLength: 42),
      _field('bank_name', 'Banca', maxLength: 100),
      _field('contact_email', 'E-mail de contact', keyboard: TextInputType.emailAddress),
      _field('contract_months', 'Durata implicită a contractului (luni)', required: true, keyboard: TextInputType.number),
    ]));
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

class OrgExcel extends StatefulWidget {
  const OrgExcel({super.key, required this.access});
  final RegAccess access;
  @override
  State<OrgExcel> createState() => _OrgExcelState();
}

class _OrgExcelState extends State<OrgExcel> {
  RegAccess get access => widget.access;
  /// Only the contracts in force after this day are imported (optional).
  String _since = '';
  String _path(String p) => regPath(access.orgId, p);

  Future<void> _open(BuildContext context, {Map<String, dynamic>? uploaded, int? id, ({List<String> reports, List<String> other})? leftOut}) async =>
      Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => ImportWizard(access: access, uploaded: uploaded, importId: id, since: _since, leftOut: leftOut)));

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(_path('imports')))['imports']),
        builder: (context, rows, reload) => RegCol([
          const RegHead('Import Excel'),
          PaCard(pad: true, textColor: Pa.ink, child: Padding(padding: const EdgeInsets.only(bottom: 7), child: RegCol(gap: 15, [
            Text('1. Fișierul', style: PaType.h3),
            Text('Importul nu trimite e-mailuri, notificări sau credite.', style: PaType.sub),
            RegCol(gap: 6, [
              Text('Doar contractele în vigoare după (opțional)', style: PaType.text(14, weight: FontWeight.w600)),
              OrgBDateField(value: _since, title: 'Doar contractele în vigoare după', onChanged: (v) => setState(() => _since = v)),
              Text('Opțional. Contractele încheiate înainte de această dată și rândurile lor nu se importă; cele încă în vigoare rămân.', style: PaType.hint),
            ]),
            RegActions([
              RegAction('Alege fișierul XLSX', () async {
                final f = await pickFileXlsx();
                if (f == null) return;
                final r = asMap(await uploadTo(_path('imports'), f));
                // ExcelPanel.tsx: everything recognized, so the mapping is sent at once and the preview opens, no questions.
                final sheets = [for (final sh in asList(r['sheets'])) {
                  'name': sh['name'], 'entity': sh['suggested_entity'], 'header_row': sh['header_row'], 'columns': asMap(sh['suggested_mapping']),
                }];
                bool complete(Map<String, dynamic> m) => m['entity'] == null
                    || [for (final f in (asMap(r['required'])[m['entity']] as List? ?? const [])) '$f'].every((f) => asMap(m['columns'])[f] != null);
                final ready = sheets.any((m) => m['entity'] != null) && sheets.every(complete);
                final id = toInt(asMap(r['import'])['id']);
                if (ready) {
                  await regApi.put<dynamic>(_path('imports/$id/mapping'), {'sheets': sheets, if (_since.isNotEmpty) 'since': _since});
                  if (context.mounted) await _open(context, id: id, leftOut: importLeftOut(r, {for (final m in sheets) str(m['name']): str(m['entity'])}));
                } else if (context.mounted) {
                  await _open(context, uploaded: r);
                }
                await reload();
              }),
            ]),
          ]))),
          const RegHead('Export Excel'),
          _Export(path: _path('export.xlsx'), canPersonal: access.isOrg),
          const RegHead('Importuri'),
          if (rows.isEmpty) PaCard(pad: true, child: Text('Nimic aici încă.', style: PaType.sub)),
          for (final i in rows) RegCard(title: str(i['file_name']), status: (const {'preview': 'Previzualizare', 'committed': 'Importat', 'reverted': 'Anulat'}[i['status']] ?? '', toneOf(str(i['status']))), lines: [fmtDay(i['committed_at'] ?? i['created_at'])],
              actions: [RegAction('Deschide', () async { await _open(context, id: toInt(i['id'])); await reload(); })]),
        ]),
      );
}

/// The register as a workbook, for a period or whole.
class _Export extends StatefulWidget {
  const _Export({required this.path, this.canPersonal = false});
  final String path;
  /// The organization account may include the personal data (CNP, address).
  final bool canPersonal;
  @override
  State<_Export> createState() => _ExportState();
}

class _ExportState extends State<_Export> {
  String _from = '', _to = '';
  bool _personal = false;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, textColor: Pa.ink, child: Padding(padding: const EdgeInsets.only(top: 3), child: RegCol(gap: 16, [
        for (final (label, value, set) in [('De la', _from, (String v) => _from = v), ('Până la', _to, (String v) => _to = v)])
          RegCol(gap: 6, [Text(label, style: PaType.text(14, weight: FontWeight.w600)), OrgBDateField(value: value, title: label, onChanged: (v) => setState(() => set(v)))]),
        if (widget.canPersonal) RegCol(gap: 4, [
          RegCheck('Include datele personale (CNP, domiciliu)', value: _personal, minHeight: 44, onChanged: (v) => setState(() => _personal = v)),
          Text('Doar pentru registrul oficial sau un control. Fișierul conține date sensibile: nu-l trimite pe e-mail sau WhatsApp și șterge-l după folosire.', style: PaType.sub),
        ]),
        Align(alignment: Alignment.centerLeft, child: RegAction('Descarcă', () async {
          final data = await regApi.bytes(widget.path, {'from': _from.isEmpty ? null : _from, 'to': _to.isEmpty ? null : _to, if (_personal) 'personal': 1});
          await saveExport(data, 'registru-voluntari.xlsx', _xlsxMime);
        }, kind: PaBtnKind.blue)),
      ])));
}

/// The import in steps: sheets and columns, preview with its conflicts, confirmation.
class ImportWizard extends StatefulWidget {
  const ImportWizard({super.key, required this.access, this.uploaded, this.importId, this.since = '', this.leftOut});
  final RegAccess access;
  /// The sheets left out when the mapping was sent at once (shown over the preview).
  final ({List<String> reports, List<String> other})? leftOut;
  /// ExcelPanel.tsx: only the contracts in force after this day (sent with the mapping).
  final String since;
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
  late ({List<String> reports, List<String> other})? _leftOut = widget.leftOut;
  // ExcelPanel.tsx: the advanced settings start open only when nothing was recognized.
  late bool _advanced = !_sheets.any((s) => str(s['suggested_entity']).isNotEmpty);
  List<Map<String, dynamic>> _mappings = [];
  String? _error;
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
    final r = asMap(await regApi.put<dynamic>('$_path/mapping', {'sheets': sheets, if (_saveAs.text.trim().isNotEmpty) 'save_as': _saveAs.text.trim(), if (widget.since.isNotEmpty) 'since': widget.since}));
    _leftOut = importLeftOut(widget.uploaded ?? const {}, _entity);
    if (r.containsKey('rows')) { setState(() => _preview = r); } else { await _read(); }
  }

  /// ExcelPanel.tsx missingOf: the needed columns a mapped sheet still lacks.
  List<String> _missing(String name, [String? entity]) {
    final e = entity ?? _entity[name]!;
    if (e.isEmpty) return const [];
    final required = asMap(widget.uploaded?['required'])[e];
    return [for (final f in (required is List ? required : const [])) if (_columns[name]![f] == null) '$f'];
  }

  String _fieldName(String entity, String field) => importFieldLabels(entity, _availableFields)[field] ?? importFields[entity]?[field] ?? field;

  /// MappingStep: the plain questions, only for the recognized sheets that still lack a needed column.
  Widget _question(Map<String, dynamic> s) {
    final name = str(s['name']), entity = _entity[name]!, columns = asList(s['columns']), missing = _missing(name);
    return RegCard(title: name, lines: [if (entity.isNotEmpty) importEntityLabels[entity] ?? entity], child: entity.isNotEmpty
        ? RegCol(gap: 10, [
            for (final field in missing) RegCol(gap: 6, [
              Text('În ce coloană e „${_fieldName(entity, field)}”?', style: PaType.text(14, weight: FontWeight.w600)),
              CustomSelect(value: '', placeholder: 'Alege coloana', options: [for (final c in columns) ('${c['index']}', str(c['label'], 'Coloana ${c['index']}'))],
                  onChanged: (v) => setState(() => _columns[name]![field] = int.parse(v))),
            ]),
            Align(alignment: Alignment.centerLeft, child: PaButton('Nu importa foaia asta', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() => _entity[name] = ''))),
          ])
        : Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Foaia nu se importă.', style: PaType.sub),
            PaButton('Importă totuși foaia', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() {
              _entity[name] = str(s['suggested_entity']);
              _columns[name] = {for (final e in asMap(s['suggested_mapping']).entries) e.key: toInt(e.value)};
            })),
          ]));
  }

  Widget _sheet(Map<String, dynamic> s) {
    final name = str(s['name']), columns = asList(s['columns']), mapped = _columns[name]!;
    return RegCard(title: name, lines: ['${s['rows']} rânduri'], child: RegCol(gap: 10, [
      CustomSelect(value: _entity[name], placeholder: 'Ignoră foaia', options: [('', 'Ignoră foaia'), ...optionsOf(importEntityLabels)], onChanged: (v) => setState(() {
        _entity[name] = v;
        _columns[name] = v == str(s['suggested_entity']) ? {for (final e in asMap(s['suggested_mapping']).entries) e.key: toInt(e.value)} : {};
      })),
      ExpandableSection(open: _entity[name]!.isNotEmpty, child: _entity[name]!.isEmpty ? const SizedBox.shrink() : RegCol(gap: 10, [
        PaTextField(label: 'Rândul cu antete', controller: _header[name], keyboard: TextInputType.number),
        Text('Coloană pentru identificarea rândului la reimport', style: PaType.sub),
        CustomSelect(value: '${_keys[name] ?? 0}', placeholder: 'Cheie automată', options: [('0', 'Automată'), for (final c in columns) ('${c['index']}', str(c['label'], 'Coloana ${c['index']}'))],
          onChanged: (value) => setState(() => _keys[name] = value == '0' ? null : int.parse(value))),
        for (final f in importFieldLabels(_entity[name]!, _availableFields).entries) Row(children: [
          Expanded(child: Text(f.value, style: PaType.text(14, weight: FontWeight.w600))),
          Expanded(child: CustomSelect(size: 'sm', value: '${mapped[f.key] ?? -1}', placeholder: 'Necartat', options: [('-1', 'Necartat'), for (final c in columns) ('${c['index']}', str(c['label'], 'Coloana ${c['index']}'))],
              onChanged: (v) => setState(() { if (v == '-1') { mapped.remove(f.key); } else { mapped[f.key] = int.parse(v); } }))),
        ]),
        // The columns with no field in CVISOR are kept as the person's extra register data (import_extra).
        if (_entity[name] == 'person_contract') ...() {
          final used = {...mapped.values, _keys[name] ?? 0};
          final kept = [for (final c in columns) if (!used.contains(toInt(c['index']))) str(c['label'], 'Coloana ${c['index']}')];
          return [if (kept.isNotEmpty) Text('Coloanele fără rubrică în CVISOR se păstrează ca „Date suplimentare din registru” la fiecare persoană (le vede doar organizația): ${kept.take(30).join(', ')}.', style: PaType.hint)];
        }(),
      ])),
    ]));
  }

  @override
  Widget build(BuildContext context) {
    final p = _preview;
    return Scaffold(body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: RegCol([
      Row(children: [PaIconButton('back', label: 'Înapoi', onTap: () => Navigator.of(context).pop()), const SizedBox(width: 12), Expanded(child: Text('Import Excel', style: PaType.stitle))]),
      if (_error != null) PaError(message: _error, onRetry: _read)
      else DirectionalSwitcher(
        index: p != null ? 1 : 0,
        child: p != null
            ? ImportPreviewStep(access: widget.access, id: _id, leftOut: _leftOut, onBack: () => setState(() => _preview = null),
                canGoBack: _sheets.isNotEmpty && asMap(p['import'])['status'] != 'committed' && asMap(p['import'])['status'] != 'reverted')
            : widget.importId != null
                ? const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    PaSkeleton(height: 88, radius: 18),
                    SizedBox(height: 10),
                    PaSkeleton(height: 140, radius: 18),
                  ])
                : RegCol(() {
                    final asked = [for (final s in _sheets) if (_missing(str(s['name'])).isNotEmpty
                        || (str(s['suggested_entity']).isNotEmpty && _entity[str(s['name'])]!.isEmpty && _missing(str(s['name']), str(s['suggested_entity'])).isNotEmpty)) s];
                    final nothing = !_entity.values.any((e) => e.isNotEmpty);
                    final blocked = nothing || _sheets.any((s) => _missing(str(s['name'])).isNotEmpty);
                    return <Widget>[
                      Text('Câteva întrebări despre fișier', style: PaType.h3),
                      if (nothing) Semantics(liveRegion: true, child: Text('N-am găsit în fișier nicio foaie de registru. Un registru are pe primul rând titluri precum „Nr. contract”, „Nume și prenume”, „Data începerii”. Verifică fișierul sau alege singur în Setări avansate.', style: PaType.sub))
                      else if (asked.isNotEmpty) Text('Am citit fișierul, dar la unele foi nu știm sigur ce e în coloane. Răspunde mai jos, apoi vezi ce se importă.', style: PaType.sub),
                      for (final s in asked) _question(s),
                      ?importLeftOutNote(importLeftOut(widget.uploaded ?? const {}, _entity)),
                      PaCard(pad: true, textColor: Pa.ink, child: RegCol([
                        Semantics(button: true, expanded: _advanced, child: PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => setState(() => _advanced = !_advanced), child: Row(children: [
                          MorphIcon(child: PaIcon(_advanced ? 'down' : 'chevron', key: ValueKey(_advanced), size: 14, color: Pa.b600)), const SizedBox(width: 8),
                          Expanded(child: Text('Setări avansate (pentru cine vrea să aleagă singur foile și coloanele)', style: PaType.text(14, weight: FontWeight.w600, color: Pa.b600))),
                        ])))),
                        ExpandableSection(open: _advanced, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          if (_mappings.isNotEmpty) CustomSelect(value: null, placeholder: 'Folosește maparea salvată', options: [for (final m in _mappings) (str(m['name']), str(m['name']))], onChanged: _use),
                          for (final s in _sheets) _sheet(s),
                          PaTextField(label: 'Salvează maparea ca', controller: _saveAs, maxLength: 100),
                        ])),
                      ])),
                      RegAction('Continuă', blocked ? null : _map, kind: PaBtnKind.blue, size: PaBtnSize.lg, block: true),
                    ];
                  }()),
      ),
    ])))])));
  }
}

/// ExcelPanel.tsx leftOutOf: the sheets not mapped, the reports (made by CVISOR itself) apart from the others.
({List<String> reports, List<String> other}) importLeftOut(Map<String, dynamic> upload, Map<String, String> entityOf) {
  final out = (reports: <String>[], other: <String>[]);
  for (final s in asList(upload['sheets'])) {
    final name = str(s['name']);
    if (str(entityOf[name]).isNotEmpty) continue;
    (truthy(s['report']) ? out.reports : out.other).add(name);
  }
  return out;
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
