import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'reg_contracts.dart';
import 'reg_kit.dart';
import 'reg_nav.dart';
import 'reg_work.dart';
import 'sheet/sheet_editors.dart';
import '../../core/ui/motion.dart';

// „De făcut”: everything waiting for the person signed in, grouped by the kind of work, with the action on its line
// (the site's features/registry/hub/Inbox.tsx and useInbox.ts).

typedef Rows = List<Map<String, dynamic>>;

/// What waits, read from the lists the person may already see (each list keeps its own permission rules).
class InboxData {
  InboxData({required this.items, required this.failed});
  final Map<String, Rows> items;
  /// A list could not be read: the page says so instead of „all done”.
  final bool failed;
  Rows operator [](String key) => items[key] ?? const [];
  int get count => items.values.fold(0, (n, list) => n + list.length);
}

Future<InboxData> loadInbox(RegAccess a) async {
  bool can(List<String> permissions) => permissions.any(a.has);
  var failed = false;
  Future<Rows> read(bool allowed, String path, List<String> keys, [Map<String, dynamic>? query]) async {
    if (!allowed) return const [];
    try {
      final r = asMap(await regApi.get(path.startsWith('/') ? path : regPath(a.orgId, path), query));
      return asList(keys.map((k) => r[k]).firstWhere((v) => v != null, orElse: () => null));
    } on ApiError catch (e) {
      if (e.status != 403 && e.status != 404) failed = true;
      return const [];
    } catch (_) {
      failed = true;
      return const [];
    }
  }

  final r = await Future.wait<Rows>([
    read(can(['contracts_manage', 'signature_apply', 'documents_issue']), 'contracts', ['contracts']),
    read(can(['contracts_manage']), 'contracts/suggestions', ['suggestions', 'members', 'people']),
    read(can(['documents_issue']), 'documents', ['documents']),
    read(can(['hours_approve']), 'hours', ['hours'], {'scope': 'queue'}),
    read(can(['tasks_manage', 'hours_approve']), 'tasks', ['tasks'], {'scope': 'team', 'status': 'submitted'}),
    read(can(['documents_issue']), 'attestations', ['attestations'], {'status': 'requested'}),
    read(a.setting('dues_enabled') && can(['dues_manage']), 'dues', ['members']),
    read(can(['documents_issue']), 'evaluation-contracts', ['contracts']),
    read(can(['contracts_manage']), 'change-requests', ['requests']),
    read(a.isOrg, '/api/volunteers/org', ['volunteers']),
  ]);
  final [contracts, suggestions, documents, hours, tasks, attestations, dues, evaluations, changes, joins] = r;
  final signs = can(['contracts_manage', 'signature_apply']);
  final today = todayIso();
  final in30 = DateTime.parse(today).add(const Duration(days: 30)).toIso8601String().substring(0, 10);
  String endOf(Map<String, dynamic> c) => str(c['end_date']).length >= 10 ? str(c['end_date']).substring(0, 10) : '';
  return InboxData(failed: failed, items: {
    'contractsSigned': signs ? contracts.where((x) => x['status'] == 'awaiting_org').toList() : const [],
    'amendmentsSigned': signs ? [for (final x in contracts) for (final m in asList(x['amendments'])) if (m['status'] == 'awaiting_org') {...m, 'contract': x}] : const [],
    'returnedDrafts': can(['contracts_manage']) ? contracts.where((x) => x['status'] == 'draft' && str(x['return_reason']).isNotEmpty).toList() : const [],
    'amendmentDrafts': can(['contracts_manage']) ? [for (final x in contracts) for (final m in asList(x['amendments'])) if (m['status'] == 'draft') {...m, 'contract': x}] : const [],
    'toSign': documents.where((d) => d['status'] == 'awaiting_signature' && d['signed_at'] == null).toList(),
    'failed': documents.where((d) => d['status'] == 'failed').toList(),
    'hours': hours.where((h) => truthy(h['can_decide']) && h['status'] == 'pending' && h['task_id'] == null).toList(),
    'tasks': tasks.where((t) => truthy(t['can_manage']) && t['status'] == 'submitted').toList(),
    'attestations': attestations,
    // A coordinator's evaluation, waiting to be read and turned into the certificate.
    'evaluations': evaluations.where((x) => toInt(x['pending']) > 0).toList(),
    // Each volunteer change request paired with its contract.
    'changes': [for (final req in changes) for (final x in contracts.where((k) => toInt(k['id']) == toInt(req['contract_id']))) {...req, 'contract': x}],
    'certificates': can(['documents_issue']) ? contracts.where((x) => x['certificate_requested_at'] != null && ['active', 'suspended', 'terminated'].contains(x['status'])).toList() : const [],
    'payments': dues.where((m) => m['status'] == 'announced' && m['payment_id'] != null).toList(),
    'expiring': can(['contracts_manage'])
        ? contracts.where((x) => ['active', 'suspended'].contains(x['status']) && endOf(x).isNotEmpty && endOf(x).compareTo(today) >= 0 && endOf(x).compareTo(in30) <= 0).toList() : const [],
    'departures': can(['contracts_manage'])
        ? contracts.where((x) => asMap(x['termination_proposal']).isNotEmpty && ['active', 'suspended'].contains(x['status'])).toList() : const [],
    'expired': can(['contracts_manage'])
        ? contracts.where((x) => asMap(x['termination_proposal']).isEmpty && ['active', 'suspended'].contains(x['status']) && endOf(x).isNotEmpty && endOf(x).compareTo(today) < 0).toList() : const [],
    'withoutContract': suggestions,
    'joins': joins.where((v) => v['status'] == 'pending' || v['status'] == 'interview').toList(),
  });
}

/// useInbox.ts todoPerPerson: what waits in the inbox for each person (by register person) and each member (by account).
({Map<int, List<String>> byPerson, Map<int, List<String>> byStudent}) todoPerPerson(InboxData data) {
  final byPerson = <int, List<String>>{}, byStudent = <int, List<String>>{};
  void add(Map<int, List<String>> map, Object? id, String text) {
    final n = toInt(id);
    if (id != null && n != 0) (map[n] ??= []).add(text);
  }
  Object? personOf(Map<String, dynamic> x) => x['person_id'] ?? asMap(x['contract'])['person_id'];
  for (final x in data['contractsSigned']) { add(byPerson, x['person_id'], 'a semnat contractul'); }
  for (final x in data['amendmentsSigned']) { add(byPerson, personOf(x), 'a semnat actul adițional'); }
  for (final x in data['amendmentDrafts']) { add(byPerson, personOf(x), 'are un act adițional pregătit, de verificat și trimis'); }
  for (final x in data['returnedDrafts']) { add(byPerson, x['person_id'], 'Contract trimis înapoi de voluntar: corectează și retrimite'); }
  for (final x in data['toSign']) { add(byPerson, x['person_id'], 'așteaptă semnătura organizației'); }
  for (final x in data['failed']) { add(byPerson, x['person_id'], 'documentul nu s-a putut genera'); }
  for (final x in data['hours']) { add(byPerson, x['person_id'], 'a declarat ore'); }
  for (final x in data['tasks']) { add(byStudent, x['assignee_id'], 'a predat un task'); }
  for (final x in data['attestations']) { add(byStudent, x['student_id'], 'cere o adeverință'); }
  for (final x in data['certificates']) { add(byPerson, x['person_id'], 'cere certificatul de voluntariat'); }
  for (final x in data['payments']) { add(byPerson, x['person_id'], 'spune că a plătit cotizația'); }
  for (final x in data['expiring']) { add(byPerson, x['person_id'], 'contractul expiră la'); }
  for (final x in data['departures']) { add(byPerson, x['person_id'], 'a plecat din echipă, contractul e încă în vigoare'); }
  for (final x in data['expired']) { add(byPerson, x['person_id'], 'contractul a expirat la'); }
  for (final x in data['withoutContract']) { add(byPerson, x['person_id'], 'nu are contract'); }
  for (final x in data['changes']) {
    add(byPerson, personOf(x), x['kind'] == 'extension' ? 'cere prelungirea contractului cu ${str(x['months'])} luni' : 'cere alt rol: ${str(x['role_name'])}');
  }
  return (byPerson: byPerson, byStudent: byStudent);
}

/// One line of the list: who, what happened, and what can be done about it, right there.
class InboxRow extends StatelessWidget {
  const InboxRow({super.key, required this.who, this.what = '', this.meta = '', this.onPerson, this.actions = const []});
  final String who, what, meta;
  final VoidCallback? onPerson;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final name = PaType.text(15, weight: FontWeight.w700, color: Pa.ink, height: 1.3);
    final title = Text.rich(TextSpan(children: [
      TextSpan(text: who, style: onPerson == null ? name : name.copyWith(decoration: TextDecoration.underline, decorationColor: Pa.b200)),
      if (what.isNotEmpty) TextSpan(text: ' $what', style: PaType.text(15, weight: FontWeight.w500, color: Pa.muted, height: 1.3)),
    ]));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        onPerson == null ? title : Semantics(button: true, child: PressScale(child: GestureDetector(onTap: onPerson, behavior: HitTestBehavior.opaque, child: title))),
        if (meta.isNotEmpty) Text(meta, style: PaType.sub.copyWith(height: 1.4)),
        if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Wrap(spacing: 8, runSpacing: 8, children: actions)),
      ]),
    );
  }
}

/// A card of one kind of work (`.inbox-group`): its icon, its name, how many, then the lines.
class InboxGroup extends StatelessWidget {
  const InboxGroup({super.key, required this.icon, required this.title, this.count, required this.children, this.emptyText});
  final String icon, title;
  final int? count;
  final List<Widget> children;
  final String? emptyText;
  @override
  Widget build(BuildContext context) => PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: Row(children: [
          PaIco(icon), const SizedBox(width: 12),
          Expanded(child: Text(title, style: PaType.h3)),
          if (count != null) ...[const SizedBox(width: 12), RegBadge(count!, size: 26)],
        ])),
        if (children.isEmpty && emptyText != null) Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Text(emptyText!, style: PaType.sub)),
        for (final child in children) ...[const Divider(height: 1, thickness: 1, color: Pa.line), child],
      ]));
}

class RegInbox extends StatelessWidget {
  const RegInbox({super.key, required this.access, required this.data, required this.onChanged, required this.onPerson, required this.onRequests, required this.onEvaluations});
  final RegAccess access;
  final InboxData data;
  final Future<void> Function() onChanged;
  final ValueChanged<int> onPerson;
  final VoidCallback onRequests, onEvaluations;

  String _path(String p) => regPath(access.orgId, p);

  Future<void> _post(String path, String done, [Object? body]) async {
    await regApi.post<dynamic>(_path(path), body);
    toast(done, success: true);
    await onChanged();
  }

  Future<void> _withReason(BuildContext context, String path, String title, [Map<String, dynamic> body = const {}]) async {
    final reason = await askReason(context, title, danger: true);
    if (reason != null) await _post(path, 'Salvat.', {...body, 'reason': reason});
  }

  /// The organization's signature goes on the document: asked once more, as a signature is.
  Future<void> _countersign(BuildContext context, String path, String who) async {
    if (await confirmSheet(context, title: 'Contrasemnează', message: 'Aplici semnătura organizației pe documentul semnat de $who. După asta documentul intră în vigoare.', confirm: 'Contrasemnează')) {
      await _post(path, 'Salvat.');
    }
  }

  Future<void> _endExpired(BuildContext context, Map<String, dynamic> x) async {
    final title = access.isOrg ? 'Încheie colaborarea' : 'Încheie contractul';
    final end = str(x['end_date']);
    final note = access.isOrg
        ? 'Contractul încetează la data lui de sfârșit (${fmtDay(end)}), iar voluntarul iese din echipă și trece la alumni. Dacă vrea să continue, folosește în schimb Act adițional (prelungire).'
        : 'Contractul încetează la data lui de sfârșit (${fmtDay(end)}). Scoaterea din echipă o face contul organizației.';
    if (await regForm(context, title: title, submit: title, danger: true, note: note, fields: const [
      RegField('reason', 'Motivul', type: RegType.multiline, max: 1000),
    ], onSubmit: (v) async {
      await regApi.post<dynamic>(_path('contracts/${x['id']}/terminate'), {
        'type': 'expired',
        if (v['reason'] != null) 'reason': v['reason'],
        if (end.isNotEmpty) 'ends_on': end.length >= 10 ? end.substring(0, 10) : end,
      });
      if (access.isOrg && x['student_id'] != null) {
        await regApi.delete<dynamic>('/api/volunteers/${x['student_id']}', {
          'exitCategory': 'mandate_ended',
          if (v['reason'] != null) 'exitReason': v['reason'],
        });
      }
    })) {
      await onChanged();
    }
  }

  VoidCallback? _person(Object? id) => id == null ? null : () => onPerson(toInt(id));
  String _nameOf(Map<String, dynamic> x) => str(asMap(x['volunteer_identity'])['legal_name'], str(x['student_name'], 'Voluntar'));
  String _number(Object? n) => 'Nr. ${n ?? '—'}';
  String _join(Iterable<String> parts) => parts.where((p) => p.isNotEmpty).join(' · ');

  @override
  Widget build(BuildContext context) {
    final sign = access.has('signature_apply'), manage = access.has('contracts_manage');
    final groups = <(String, String, List<Widget>)>[
      ('doc', 'De semnat', [
        for (final x in data['contractsSigned']) InboxRow(who: _nameOf(x), what: 'a semnat contractul', onPerson: _person(x['person_id']),
          meta: _join([_number(x['register_number']), signMethodLabels[x['volunteer_sign_method']] ?? '']),
          actions: [
            if (truthy(x['has_signed_copy'])) RegAction('Copia semnată', () => openPrivateFile(context, '/api/registry/contracts/${x['id']}/signed-copy', 'contract-semnat-${x['id']}'))
            else if (truthy(x['has_signing_packet'])) RegAction('Deschide', () => openPrivateFile(context, '/api/registry/contracts/${x['id']}/signing-packet', 'contract-${x['id']}')),
            if (manage) RegAction('Întoarce la voluntar', () => _withReason(context, 'contracts/${x['id']}/return', 'Întoarce la voluntar')),
            if (sign) RegAction('Contrasemnează', () async { if (await countersignContract(context, path: regPath(access.orgId, 'contracts/${x['id']}/countersign'), who: _nameOf(x), number: x['register_number'])) await onChanged(); }, kind: PaBtnKind.em),
          ]),
        for (final m in data['amendmentsSigned']) InboxRow(who: _nameOf(asMap(m['contract'])), what: 'a semnat actul adițional', onPerson: _person(asMap(m['contract'])['person_id']),
          meta: _join([amendmentTypeLabels[m['type']] ?? '', 'Contract ${_number(asMap(m['contract'])['register_number']).toLowerCase()}']),
          actions: [
            if (manage) RegAction('Întoarce la voluntar', () => _withReason(context, 'amendments/${m['id']}/return', 'Întoarce la voluntar')),
            if (sign) RegAction('Contrasemnează', () => _countersign(context, 'amendments/${m['id']}/countersign', _nameOf(asMap(m['contract']))), kind: PaBtnKind.em),
          ]),
        for (final d in data['toSign']) InboxRow(who: str(d['person_name']), what: 'așteaptă semnătura organizației',
          meta: _join(['${documentKindLabels[d['kind']] ?? ''}${d['number'] != null ? ' ${_number(d['number'])}' : ''}', fmtDay(d['issued_on'])]),
          actions: [
            RegAction('Descarcă', () => openPrivateFile(context, '/api/registry/documents/${d['id']}/file', 'document-${d['id']}')),
            RegAction('Încarcă exemplarul semnat', () async { if (await pickAndUpload(_path('documents/${d['id']}/signed-copy'))) await onChanged(); }, icon: 'plus'),
          ]),
      ]),
      ('clock', 'De aprobat', [
        for (final h in data['hours']) InboxRow(who: str(h['person_name']), what: 'a declarat ore', onPerson: _person(h['person_id']),
          meta: _join([str(h['title']), fmtMinutes(h['declared_minutes']), fmtDay(h['worked_on'])]),
          actions: [RegAction('Deschide', () => showHours(context, access, toInt(h['id']), onChanged), kind: PaBtnKind.blue)]),
        for (final t in data['tasks']) InboxRow(who: str(t['assignee_name'], '—'), what: 'a predat un task', meta: _join([str(t['title']), str(t['department_name'])]),
          actions: [RegAction('Deschide', () => showPaSheet<void>(context, title: 'Task', builder: (_) => TaskDetail(access: access, id: toInt(t['id']), mine: false, onChanged: onChanged)), kind: PaBtnKind.blue)]),
      ]),
      ('doc', 'Cereri', [
        for (final ch in data['changes']) () {
          final x = asMap(ch['contract']);
          final end = str(x['end_date']);
          final isExt = ch['kind'] == 'extension';
          final roleText = [str(ch['role_name']), str(ch['department_name'])].where((e) => e.isNotEmpty).join(', ');
          return InboxRow(
            who: str(ch['volunteer_name'], _nameOf(x)),
            what: isExt ? 'cere prelungirea contractului cu ${ch['months'] ?? ''} luni' : 'cere alt rol: $roleText',
            meta: _join([_number(x['register_number']), str(ch['reason']), fmtDay(ch['created_at'])]),
            onPerson: _person(x['person_id']),
            actions: [
              RegAction('Respinge cererea', () => _withReason(context, 'change-requests/${ch['id']}/reject', 'Respinge cererea')),
              RegAction('Pregătește actul adițional', () => amendContract(context, access, x, onChanged, requestId: toInt(ch['id']), initial: isExt
                  ? {'type': 'extension', 'months': '${ch['months'] ?? 12}', if (end.length >= 10) 'effective_on': end.substring(0, 10)}
                  : {'type': 'role_change', 'role_name': str(ch['role_name'], str(x['role_name'])), 'department_name': str(ch['department_name'], str(x['department_name']))}), kind: PaBtnKind.blue),
            ],
          );
        }(),
        for (final r in data['attestations']) InboxRow(who: str(r['student_name'], '—'), what: 'cere o adeverință',
          meta: _join([r['type'] == 'member' ? 'De membru' : 'De voluntar', str(r['purpose']), if (truthy(r['include_hours'])) 'Include orele confirmate', fmtDay(r['created_at'])]),
          actions: [
            RegAction('Previzualizează', () => openPrivateFile(context, _path('attestations/${r['id']}/preview'), 'previzualizare-adeverinta-${r['id']}')),
            RegAction('Respinge', () => _withReason(context, 'attestations/${r['id']}/reject', 'Respinge')),
            // The key is the request's own: a second tap cannot issue it twice.
            // Inbox.tsx:152,250: „Emite” asks for the number (NumberSheet, the next free one written in).
            RegAction('Emite', () async {
              if (await askDocumentNumber(context, access, kind: 'attestation', title: 'Emite adeverința', submit: 'Emite',
                  onSubmit: (n) => regApi.post<dynamic>(_path('attestations/${r['id']}/issue'), {'idempotency_key': 'attestation-${r['id']}', 'number': ?n}))) {
                await onChanged();
              }
            }, kind: PaBtnKind.em),
          ]),
        for (final x in data['evaluations']) InboxRow(who: str(x['volunteer_name']), what: 'are o evaluare de la coordonator, pentru certificat',
          actions: [RegAction('Deschide', () async => onEvaluations(), kind: PaBtnKind.blue)]),
        for (final x in data['certificates']) InboxRow(who: _nameOf(x), what: 'cere certificatul de voluntariat', meta: fmtDay(x['certificate_requested_at']), onPerson: _person(x['person_id']),
          actions: [RegAction('Emite certificat', () async {
            if (await openCertificateSheet(context, access, x)) await onChanged();
          }, kind: PaBtnKind.blue)]),
      ]),
      ('wallet', 'Cotizații de confirmat', [
        // Inbox.tsx:169: the proof lives in m.payment; without one the line says so.
        for (final m in data['payments']) InboxRow(who: str(m['full_name']), what: truthy(asMap(m['payment'])['has_proof']) ? 'spune că a plătit cotizația' : 'spune că a plătit cotizația · fără dovadă', onPerson: _person(m['person_id']), actions: [
          if (truthy(asMap(m['payment'])['has_proof'])) RegAction('Dovada plății', () => openPrivateFile(context, _path('dues/payments/${m['payment_id']}/proof'), 'dovada-${m['payment_id']}')),
          RegAction('Nu am găsit plata', () => _withReason(context, 'dues/payments/${m['payment_id']}/decision', 'Nu am găsit plata', {'confirm': false})),
          RegAction('Confirmă', () => _post('dues/payments/${m['payment_id']}/decision', 'Plata a fost confirmată.', {'confirm': true}), kind: PaBtnKind.em),
        ]),
      ]),
      ('team', 'Cereri de înscriere', [
        for (final v in data['joins']) InboxRow(who: str(v['student_name'], str(v['email'], '—')),
          what: v['status'] == 'interview' || v['interview_scheduled_at'] != null ? 'are interviu programat' : 'vrea să intre în echipă', meta: str(v['department_name']),
          actions: [RegAction('Vezi cererea', () async => onRequests(), kind: PaBtnKind.blue)]),
      ]),
      ('team', 'Plecări', [
        for (final x in data['departures']) InboxRow(who: _nameOf(x), what: 'a plecat din echipă, contractul e încă în vigoare',
          meta: _join([_number(x['register_number']), str(asMap(x['termination_proposal'])['reason'])]), onPerson: _person(x['person_id']),
          actions: [
            RegAction('Încheie contractul', () => terminateContract(context, access, x, onChanged), kind: PaBtnKind.blue),
            if (access.has('documents_issue') && x['volunteer_signed_at'] != null) RegAction('Emite certificat', () async {
              if (await openCertificateSheet(context, access, x)) await onChanged();
            }),
          ]),
        for (final x in data['expired']) InboxRow(who: _nameOf(x), what: 'contractul a expirat la ${fmtDay(x['end_date'])}',
          meta: _number(x['register_number']), onPerson: _person(x['person_id']),
          actions: [
            RegAction('Act adițional', () => amendContract(context, access, x, onChanged)),
            RegAction(access.isOrg ? 'Încheie colaborarea' : 'Încheie contractul', () => _endExpired(context, x), kind: PaBtnKind.blue),
          ]),
      ]),
      ('bell', 'De urmărit', [
        for (final x in data['expiring']) InboxRow(who: _nameOf(x), what: 'contractul expiră la ${fmtDay(x['end_date'])}', meta: _number(x['register_number']), onPerson: _person(x['person_id']),
          actions: [RegAction('Act adițional', () => amendContract(context, access, x, onChanged))]),
        for (final x in data['returnedDrafts']) InboxRow(who: _nameOf(x), what: 'Contract trimis înapoi de voluntar: corectează și retrimite',
          meta: _join([_number(x['register_number']), str(x['return_reason'])]), onPerson: _person(x['person_id']),
          actions: [if (x['person_id'] != null) RegAction('Deschide', () async => onPerson(toInt(x['person_id'])), kind: PaBtnKind.blue)]),
        for (final m in data['amendmentDrafts']) () {
          final x = asMap(m['contract']);
          return InboxRow(who: _nameOf(x), what: 'are un act adițional pregătit, de verificat și trimis',
            meta: _join([amendmentTypeLabels[m['type']] ?? '', _number(x['register_number'])]), onPerson: _person(x['person_id']),
            actions: [if (x['person_id'] != null) RegAction('Deschide', () async => onPerson(toInt(x['person_id'])), kind: PaBtnKind.blue)]);
        }(),
        for (final p in data['withoutContract']) InboxRow(who: str(p['full_name'], str(p['student_name'])), what: 'nu are contract', onPerson: _person(p['person_id']),
          meta: _join([str(p['role']), str(p['department_name'])]),
          actions: [if (p['student_id'] != null) RegAction('Pregătește contractul', () async {
            if (await draftContract(context, access, studentId: toInt(p['student_id']))) await onChanged();
          }, kind: PaBtnKind.blue)]),
        for (final d in data['failed']) InboxRow(who: str(d['person_name']), what: 'documentul nu s-a putut genera',
          meta: _join([documentKindLabels[d['kind']] ?? '', str(d['last_error'])]),
          actions: [RegAction('Reia generarea', () => _post('documents/${d['id']}/retry', 'Generarea a fost reluată.'), kind: PaBtnKind.blue)]),
      ]),
    ];
    return RegCol(gap: 14, [
      if (data.failed) PaError(message: 'Datele nu au putut fi încărcate.', onRetry: onChanged),
      if (!data.failed && data.count == 0) PaCard(pad: true, child: Row(children: [
        const PaIco('check', tone: PaIcoTone.em), const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Totul e la zi', style: PaType.h3),
          const SizedBox(height: 2),
          Text('Nimic nu așteaptă după tine acum. Ce apare nou (semnături, ore, cereri, plăți) vine aici.', style: PaType.sub),
        ])),
      ])),
      for (final (icon, title, rows) in groups)
        if (rows.isNotEmpty) InboxGroup(icon: icon, title: title, count: rows.length, children: rows),
    ]);
  }
}
