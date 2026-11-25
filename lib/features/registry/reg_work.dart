import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';

// Tasks and the hours ledger: "Activitatea mea", the approval queue, the team's tasks, the people.

const _hourFields = 'Timpul se notează în ore și minute.';

Future<List<(String, String)>> _departments(int orgId, RegAccess access) async {
  // The organization's departments, from its people (a member sees the same list as the filters of the page).
  final people = asList(asMap(await regApi.get(regPath(orgId, 'people')))['people']);
  final seen = <String, String>{};
  for (final p in people) { if (p['department_id'] != null) seen['${p['department_id']}'] = str(p['department_name']); }
  if (access.raw['department_id'] != null) seen['${access.raw['department_id']}'] = str(access.raw['department_name']);
  return [for (final e in seen.entries) (e.key, e.value)];
}

/// A list the member may not read (the people) is simply not offered.
Future<List<T>> _optional<T>(Future<List<T>> Function() load) async {
  try { return await load(); } on ApiError catch (e) { if (e.status == 403) return const []; rethrow; }
}

// ── Hours ───────────────────────────────────────────────────────────────────

class HoursList extends StatelessWidget {
  const HoursList({super.key, required this.access, required this.scope, this.personId, this.status});
  final RegAccess access;

  /// mine | queue | all
  final String scope;
  final int? personId;
  final String? status;
  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        key: ValueKey('hours-${access.orgId}-$scope-$personId-$status'),
        load: () async => asMap(await regApi.get(regPath(access.orgId, 'hours'), {'scope': scope, 'person_id': personId, 'status': status})),
        builder: (context, data, reload) {
          final rows = asList(data['hours']);
          final totals = asMap(data['totals']);
          return RegCol([
            if (scope != 'queue') PaKpis(items: [(fmtMinutes(totals['approved_minutes']), 'confirmate'), (fmtMinutes(totals['pending_minutes']), 'în așteptare')]),
            if (scope == 'queue' && access.everywhere('hours_approve'))
              RegAction('Preia prezențele', () async { await regApi.post<dynamic>(regPath(access.orgId, 'hours/sync-presence'), {}); await reload(); }, icon: 'clock'),
            if (scope == 'mine') RegAction('Cere ore', () async { if (await editHours(context, access)) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
            if (rows.isEmpty) PaEmpty(icon: 'clock', title: scope == 'queue' ? 'Nicio cerere de aprobat' : 'Nicio activitate încă',
                text: scope == 'mine' ? 'Trimite o cerere de ore pentru munca făcută. Contează după ce o confirmă organizația.' : null),
            for (final h in rows) HoursCard(hours: h, access: access, onChanged: reload, showPerson: scope != 'mine'),
          ]);
        },
      );
}

class HoursCard extends StatelessWidget {
  const HoursCard({super.key, required this.hours, required this.access, required this.onChanged, this.showPerson = false});
  final Map<String, dynamic> hours;
  final RegAccess access;
  final bool showPerson;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final h = hours, status = str(h['status']);
    final declared = h['declared_minutes'], approved = h['approved_minutes'];
    final time = status == 'approved'
        ? (declared != null && toInt(declared) != toInt(approved) ? 'Declarat ${fmtMinutes(declared)} · confirmat ${fmtMinutes(approved)}' : 'Confirmat ${fmtMinutes(approved)}')
        : 'Declarat ${fmtMinutes(declared)}';
    return RegCard(
      title: str(h['title']), status: (hoursStatusLabels[status] ?? status, toneOf(status)),
      reason: str(h['decision_reason']),
      lines: [
        if (showPerson) str(h['person_name']),
        '$time · ${fmtDay(h['worked_on'])}',
        [hoursSourceLabels[h['source']] ?? '', str(h['department_name']), str(h['project'])].where((e) => e.isNotEmpty).join(' · '),
        if (h['counted_in_id'] != null) 'Timpul este numărat în altă înregistrare.',
      ],
      onTap: () => showHours(context, access, toInt(h['id']), onChanged),
      actions: [
        if (truthy(h['can_decide']) && (status == 'pending' || status == 'needs_info')) PaButton('Decide', size: PaBtnSize.sm, onTap: () => showHours(context, access, toInt(h['id']), onChanged)),
      ],
    );
  }
}

/// A new request, or the same one sent again (after "cere completări").
Future<bool> editHours(BuildContext context, RegAccess access, [Map<String, dynamic>? h]) async {
  final departments = await _optional(() => _departments(access.orgId, access));
  if (!context.mounted) return false;
  final clientKey = newClientKey();
  final own = access.raw['department_id'];
  return regForm(context, title: h == null ? 'Cere ore' : 'Completează cererea', submit: 'Trimite spre aprobare', note: _hourFields, fields: [
    RegField('title', 'Activitatea', required: true, initial: h?['title']),
    RegField('worked_on', 'Data', type: RegType.date, required: true, initial: h?['worked_on'] ?? todayIso()),
    RegField('declared_minutes', 'Durata', type: RegType.minutes, required: true, initial: h?['declared_minutes']),
    RegField('from', 'De la (opțional)', type: RegType.time, initial: clockOf(h?['starts_at'])),
    RegField('to', 'Până la (opțional)', type: RegType.time, initial: clockOf(h?['ends_at'])),
    RegField('department_id', 'Departament', type: RegType.select, options: departments.isEmpty && own != null ? [('$own', str(access.raw['department_name']))] : departments, initial: null, hint: 'Implicit, departamentul din ziua activității.'),
    RegField('project', 'Proiect', initial: h?['project']),
    RegField('description', 'Descrierea', type: RegType.multiline, initial: h?['description']),
    RegField('result', 'Rezultatul', type: RegType.multiline, initial: h?['result']),
    RegField('evidence_link', 'Link de dovadă', initial: h?['evidence_link']),
  ], onSubmit: (v) async {
    if ((v['from'] == null) != (v['to'] == null)) throw 'Completează ambele ore sau niciuna.';
    if (toInt(v['declared_minutes']) <= 0) throw 'Durata trebuie să fie mai mare decât zero.';
    final body = {
      'worked_on': v['worked_on'], 'declared_minutes': v['declared_minutes'], 'title': v['title'],
      'starts_at': instantOf(str(v['worked_on']), str(v['from'])), 'ends_at': instantOf(str(v['worked_on']), str(v['to'])),
      'description': v['description'], 'result': v['result'], 'project': v['project'], 'evidence_link': v['evidence_link'],
      'department_id': v['department_id'] == null ? null : toInt(v['department_id']),
    }..removeWhere((_, x) => x == null);
    if (h == null) {
      await regApi.post<dynamic>(regPath(access.orgId, 'hours'), {'client_key': clientKey, ...body});
    } else {
      await regApi.patch<dynamic>(regPath(access.orgId, 'hours/${h['id']}'), body);
    }
    toast('Cererea a fost trimisă spre aprobare.', success: true);
  });
}

Future<void> showHours(BuildContext context, RegAccess access, int id, Future<void> Function() onChanged) =>
    showPaSheet<void>(context, title: 'Activitate', builder: (_) => HoursDetail(access: access, id: id, onChanged: onChanged));

class HoursDetail extends StatelessWidget {
  const HoursDetail({super.key, required this.access, required this.id, required this.onChanged});
  final RegAccess access;
  final int id;
  final Future<void> Function() onChanged;
  String get _path => regPath(access.orgId, 'hours/$id');

  Future<void> _decide(BuildContext context, Map<String, dynamic> h, List<Map<String, dynamic>> same, String decision, Future<void> Function() reload) async {
    final approve = decision == 'approve';
    final done = await regForm(context, title: approve ? 'Aprobă orele' : decision == 'needs_info' ? 'Cere completări' : 'Respinge', submit: approve ? 'Aprobă' : 'Trimite', danger: decision == 'reject',
        note: approve ? 'Dacă schimbi durata, scrie motivul. Voluntarul îl vede.' : null, fields: [
      if (approve) RegField('approved_minutes', 'Durata confirmată', type: RegType.minutes, required: true, initial: h['declared_minutes'], visible: (v) => v['counted_in_id'] == null),
      if (approve && same.isNotEmpty) RegField('counted_in_id', 'Timpul este deja numărat în', type: RegType.select,
          options: [for (final s in same) if (s['status'] == 'approved') ('${s['id']}', '${s['title']} (${fmtMinutes(s['approved_minutes'])})')],
          hint: 'Alege dacă e aceeași tură: rezultatul rămâne, timpul nu se adună încă o dată.'),
      RegField('reason', 'Motivul', type: RegType.multiline, required: !approve),
    ], onSubmit: (v) async {
      final counted = v['counted_in_id'] == null ? null : toInt(v['counted_in_id']);
      final minutes = counted == null ? v['approved_minutes'] : null;
      if (approve && counted == null && toInt(minutes) != toInt(h['declared_minutes']) && v['reason'] == null) throw 'Scrie motivul pentru durata schimbată.';
      await regApi.post<dynamic>('$_path/decision', {'decision': decision, 'approved_minutes': ?minutes, 'reason': ?v['reason'], 'counted_in_id': ?counted});
    });
    if (done) { toast('Decizia a fost salvată.', success: true); await reload(); await onChanged(); }
  }

  Future<void> _correct(BuildContext context, Map<String, dynamic> h, Future<void> Function() reload) async {
    final done = await regForm(context, title: 'Corectează orele', submit: 'Salvează corecția', fields: [
      RegField('approved_minutes', 'Durata corectă', type: RegType.minutes, required: true, initial: h['approved_minutes']),
      const RegField('reason', 'Motivul', type: RegType.multiline, required: true),
    ], onSubmit: (v) async => regApi.post<dynamic>('$_path/correction', v));
    // The corrected row is a new one: this sheet would show the replaced one.
    if (done) { await onChanged(); if (context.mounted) Navigator.of(context).pop(); }
  }

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path)),
        builder: (context, data, reload) {
          final h = asMap(data['hours']), same = asList(data['same_interval']), status = str(h['status']);
          final open = status == 'pending' || status == 'needs_info';
          Future<void> refresh() async { await reload(); await onChanged(); }
          Widget line(String label, Object? value) => str(value).isEmpty ? const SizedBox.shrink() : Text('$label: $value', style: PaType.text(14, height: 1.45));
          return RegCol(gap: 10, [
            Row(children: [Expanded(child: Text(str(h['title']), style: PaType.h3)), PaStatus(hoursStatusLabels[status] ?? status, tone: toneOf(status))]),
            line('Voluntar', h['person_name']), line('Organizație', h['org_name']), line('Data', fmtDay(h['worked_on'])),
            if (h['starts_at'] != null) line('Interval', '${clockOf(h['starts_at'])} – ${clockOf(h['ends_at'])}'),
            line('Departament', h['department_name']), line('Proiect', h['project']), line('Descriere', h['description']), line('Rezultat', h['result']),
            line('Declarat', h['declared_minutes'] == null ? '' : fmtMinutes(h['declared_minutes'])),
            if (status == 'approved') line('Confirmat', fmtMinutes(h['approved_minutes'])),
            if (str(h['decision_reason']).isNotEmpty) PaNote('Motiv: ${h['decision_reason']}', tone: PaNoteTone.amber),
            if (same.isNotEmpty) PaNote(null, tone: PaNoteTone.amber, child: RegCol(gap: 4, [
              const Text('Alte înregistrări în același interval:'),
              for (final s in same) Text('• ${s['title']} · ${fmtMinutes(s['approved_minutes'] ?? s['declared_minutes'])} · ${hoursStatusLabels[s['status']] ?? ''}'),
            ])),
            for (final x in asList(h['decisions'])) Text(
                '${fmtDay(x['created_at'])} · ${str(x['actor_name'], 'Sistem')}: ${hoursStatusLabels[x['decision']] ?? ''}${x['approved_minutes'] != null ? ' ${fmtMinutes(x['approved_minutes'])}' : ''}${str(x['reason']).isNotEmpty ? ' · ${x['reason']}' : ''}',
                style: PaType.hint),
            RegActions([
              if (str(h['evidence_link']).startsWith('http')) RegAction('Deschide linkul', () => openExternal(str(h['evidence_link'])), icon: 'link'),
              if (truthy(h['has_evidence_file'])) RegAction('Vezi dovada', () => openPrivateFile(context, '$_path/file', 'dovada-$id'), icon: 'eye'),
              if (open && !truthy(h['can_decide'])) RegAction('Încarcă dovada', () async { if (await pickAndUpload('$_path/file')) await refresh(); }, icon: 'plus'),
              if (open && !truthy(h['can_decide'])) RegAction('Editează', () async { if (await editHours(context, access, h)) await refresh(); }, icon: 'edit'),
              if (open && truthy(h['can_decide'])) ...[
                RegAction('Aprobă', () => _decide(context, h, same, 'approve', reload), kind: PaBtnKind.em),
                RegAction('Cere completări', () => _decide(context, h, same, 'needs_info', reload)),
                RegAction('Respinge', () => _decide(context, h, same, 'reject', reload), kind: PaBtnKind.red),
              ],
              if (truthy(h['can_correct'])) RegAction('Corectează', () => _correct(context, h, reload), icon: 'edit'),
            ]),
          ]);
        },
      );
}

// ── Tasks ───────────────────────────────────────────────────────────────────

class TaskList extends StatelessWidget {
  const TaskList({super.key, required this.access, required this.scope, this.status});
  final RegAccess access;

  /// mine | team
  final String scope;
  final String? status;
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        key: ValueKey('tasks-${access.orgId}-$scope-$status'),
        load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'tasks'), {'scope': scope, 'status': status}))['tasks']),
        builder: (context, tasks, reload) => RegCol([
          RegAction(scope == 'team' ? 'Task nou' : 'Propune un task', () async { if (await newTask(context, access, team: scope == 'team')) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
          if (tasks.isEmpty) const PaEmpty(icon: 'check', title: 'Niciun task'),
          for (final t in tasks) RegCard(
            title: str(t['title']), status: (taskStatusLabels[t['status']] ?? str(t['status']), toneOf(str(t['status']))),
            reason: ['in_progress', 'rejected'].contains(t['status']) ? str(t['decision_reason']) : null,
            lines: [
              if (scope == 'team' && str(t['assignee_name']).isNotEmpty) str(t['assignee_name']),
              [str(t['department_name']), if (t['due_on'] != null) 'termen ${fmtDay(t['due_on'])}', if (t['estimated_minutes'] != null) 'estimat ${fmtMinutes(t['estimated_minutes'])}'].where((e) => e.isNotEmpty).join(' · '),
            ],
            onTap: () => showPaSheet<void>(context, title: 'Task', builder: (_) => TaskDetail(access: access, id: toInt(t['id']), mine: scope == 'mine', onChanged: reload)),
          ),
        ]),
      );
}

Future<bool> newTask(BuildContext context, RegAccess access, {required bool team}) async {
  final people = team ? await _optional(() async => asList(asMap(await regApi.get(regPath(access.orgId, 'people')))['people'])) : const <Map<String, dynamic>>[];
  final departments = team ? await _optional(() => _departments(access.orgId, access)) : const <(String, String)>[];
  if (!context.mounted) return false;
  return regForm(context, title: team ? 'Task nou' : 'Propune un task', submit: team ? 'Atribuie' : 'Trimite propunerea', fields: [
    const RegField('title', 'Titlul', required: true),
    const RegField('description', 'Descrierea', type: RegType.multiline),
    if (team) RegField('assignee_id', 'Cui', type: RegType.select, options: [for (final p in people) if (p['student_id'] != null) ('${p['student_id']}', str(p['full_name']))]),
    if (team) RegField('department_id', 'Departament', type: RegType.select, options: departments, initial: access.raw['department_id']),
    const RegField('due_on', 'Termen', type: RegType.date),
    const RegField('estimated_minutes', 'Durata estimată', type: RegType.minutes),
  ], onSubmit: (v) async {
    for (final k in ['assignee_id', 'department_id']) { if (v[k] != null) v[k] = toInt(v[k]); }
    if (toInt(v['estimated_minutes'], 1) == 0) v['estimated_minutes'] = null;
    await regApi.post<dynamic>(regPath(access.orgId, 'tasks'), v..removeWhere((_, x) => x == null));
  });
}

class TaskDetail extends StatefulWidget {
  const TaskDetail({super.key, required this.access, required this.id, required this.mine, required this.onChanged});
  final RegAccess access;
  final int id;
  final bool mine;
  final Future<void> Function() onChanged;
  @override
  State<TaskDetail> createState() => _TaskDetailState();
}

class _TaskDetailState extends State<TaskDetail> {
  final _comment = TextEditingController();
  String get _path => regPath(widget.access.orgId, 'tasks/${widget.id}');
  @override
  void dispose() { _comment.dispose(); super.dispose(); }

  Future<void> _act(Map<String, dynamic> body) async { await regApi.post<dynamic>('$_path/actions', body); toast('Salvat.', success: true); }

  Future<bool> _submit() => regForm(context, title: 'Predă taskul', submit: 'Predă', fields: [
        const RegField('result', 'Rezultatul', type: RegType.multiline, required: true),
        const RegField('result_link', 'Link către rezultat'),
        RegField('worked_on', 'Data lucrului', type: RegType.date, required: true, initial: todayIso()),
        const RegField('declared_minutes', 'Timpul lucrat', type: RegType.minutes, required: true),
        const RegField('from', 'De la (opțional)', type: RegType.time), const RegField('to', 'Până la (opțional)', type: RegType.time),
      ], onSubmit: (v) async {
        if ((v['from'] == null) != (v['to'] == null)) throw 'Completează ambele ore sau niciuna.';
        await _act({'action': 'submit', 'result': v['result'], 'result_link': ?v['result_link'], 'worked_on': v['worked_on'], 'declared_minutes': v['declared_minutes'],
          'starts_at': ?instantOf(str(v['worked_on']), str(v['from'])), 'ends_at': ?instantOf(str(v['worked_on']), str(v['to']))});
      });

  Future<bool> _validate(Map<String, dynamic> t) async {
    // The volunteer's other approved rows: the same shift must not be counted twice.
    final hours = await _optional(() async => asList(asMap(await regApi.get(regPath(widget.access.orgId, 'hours'), {'scope': 'all', 'status': 'approved'}))['hours']));
    final person = str(t['assignee_name']);
    if (!mounted) return false;
    final declared = t['declared_minutes'] ?? t['estimated_minutes'];
    return regForm(context, title: 'Validează și confirmă timpul', submit: 'Validează', note: 'Dacă schimbi durata declarată, scrie motivul.', fields: [
      RegField('approved_minutes', 'Timpul confirmat', type: RegType.minutes, required: true, initial: declared, visible: (v) => v['counted_in_id'] == null),
      RegField('counted_in_id', 'Timpul este deja numărat în', type: RegType.select, options: [for (final h in hours) if (str(h['person_name']) == person && h['counted_in_id'] == null) ('${h['id']}', '${h['title']} · ${fmtDay(h['worked_on'])}')]),
      const RegField('reason', 'Motivul', type: RegType.multiline),
    ], onSubmit: (v) async => _act({'action': 'validate', 'approved_minutes': ?v['approved_minutes'], 'reason': ?v['reason'], if (v['counted_in_id'] != null) 'counted_in_id': toInt(v['counted_in_id'])}));
  }

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path)),
        builder: (context, data, reload) {
          final t = asMap(data['task']), status = str(t['status']), manage = truthy(t['can_manage']);
          Future<void> refresh() async { await reload(); await widget.onChanged(); }
          Future<void> run(Future<bool> Function() work) async { if (await work()) await refresh(); }
          Future<void> direct(String action) async { await _act({'action': action}); await refresh(); }
          Future<void> reasoned(String action, String title) async {
            final reason = await askReason(context, title);
            if (reason != null) { await _act({'action': action, 'reason': reason}); await refresh(); }
          }
          return RegCol(gap: 10, [
            Row(children: [Expanded(child: Text(str(t['title']), style: PaType.h3)), PaStatus(taskStatusLabels[status] ?? status, tone: toneOf(status))]),
            if (str(t['description']).isNotEmpty) Text(str(t['description']), style: PaType.text(14, height: 1.45)),
            Text([str(t['assignee_name']), str(t['department_name']), if (t['due_on'] != null) 'termen ${fmtDay(t['due_on'])}'].where((e) => e.isNotEmpty).join(' · '), style: PaType.sub),
            if (str(t['result']).isNotEmpty) PaNote('Rezultat: ${t['result']}', tone: PaNoteTone.em),
            if (str(t['decision_reason']).isNotEmpty) PaNote('Motiv: ${t['decision_reason']}', tone: PaNoteTone.amber),
            RegActions([
              if (str(t['result_link']).startsWith('http')) RegAction('Deschide rezultatul', () => openExternal(str(t['result_link'])), icon: 'link'),
              if (truthy(t['has_result_file'])) RegAction('Vezi fișierul', () => openPrivateFile(context, '$_path/file', 'rezultat-${widget.id}'), icon: 'eye'),
              if (manage && status == 'proposed') ...[
                RegAction('Acceptă', () => direct('accept'), kind: PaBtnKind.em), RegAction('Respinge', () => reasoned('reject', 'Respinge propunerea'), kind: PaBtnKind.red),
              ],
              if (widget.mine && status == 'assigned') RegAction('Începe', () => direct('start'), kind: PaBtnKind.blue),
              if (widget.mine && (status == 'assigned' || status == 'in_progress')) ...[
                RegAction('Predă', () => run(_submit), kind: PaBtnKind.blue),
              ],
              if (widget.mine && ['assigned', 'in_progress', 'submitted'].contains(status)) RegAction('Încarcă fișierul', () async { if (await pickAndUpload('$_path/file')) await refresh(); }, icon: 'plus'),
              if (manage && status == 'submitted') ...[
                RegAction('Validează', () => run(() => _validate(t)), kind: PaBtnKind.em), RegAction('De refăcut', () => reasoned('return', 'Trimite la refăcut')),
              ],
              if (['proposed', 'assigned', 'in_progress'].contains(status) && (manage || widget.mine && status == 'proposed')) RegAction('Anulează', () => direct('cancel'), kind: PaBtnKind.red),
            ]),
            if (widget.mine && status == 'validated') Row(children: [
              Expanded(child: Text('Arată rezultatul în CV (cel mult 3)', style: PaType.text(14))),
              PaSwitch(value: truthy(t['on_cv']), label: 'Arată în CV', onChanged: (v) async {
                try { await regApi.patch<dynamic>('$_path/cv', {'on_cv': v}); await refresh(); } catch (e) { toast(regError(e), error: true); }
              }),
            ]),
            const Divider(height: 1, color: Pa.line),
            Text('Comentarii', style: PaType.title),
            for (final c in asList(data['comments'])) Text('${str(c['author_name'], 'Cont șters')} · ${fmtDay(c['created_at'])}\n${c['body']}', style: PaType.text(14, height: 1.4)),
            PaTextField(hint: 'Scrie un comentariu', controller: _comment, maxLines: 2),
            RegAction('Trimite', () async {
              if (_comment.text.trim().isEmpty) return;
              await regApi.post<dynamic>('$_path/comments', {'body': _comment.text.trim()});
              _comment.clear();
              await reload();
            }),
          ]);
        },
      );
}

// ── People and one person's ledger ──────────────────────────────────────────

class PeopleList extends StatefulWidget {
  const PeopleList({super.key, required this.access});
  final RegAccess access;
  @override
  State<PeopleList> createState() => _PeopleListState();
}

class _PeopleListState extends State<PeopleList> {
  String _q = '';
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(regPath(widget.access.orgId, 'people')))['people']),
        builder: (context, people, _) {
          final shown = people.where((p) => '${p['full_name']} ${p['department_name']} ${p['role']}'.toLowerCase().contains(_q.toLowerCase())).toList();
          return RegCol([
            PaSearchField(hint: 'Caută un voluntar', onChanged: (v) => setState(() => _q = v)),
            if (shown.isEmpty) const PaEmpty(icon: 'team', title: 'Niciun voluntar')
            else PaList(children: [for (final p in shown) PaRow(title: str(p['full_name']),
                sub: [str(p['role']), str(p['department_name']), '${fmtMinutes(p['approved_minutes'])} confirmate', if (p['contract'] != null) 'contract ${asMap(p['contract'])['register_number'] ?? 'ciornă'}'].where((e) => e.isNotEmpty).join(' · '),
                onTap: () => showPaSheet<void>(context, title: str(p['full_name']), builder: (_) => LedgerView(access: widget.access, personId: toInt(p['person_id']))))]),
          ]);
        },
      );
}

/// Every minute of a person, with what is left out and why.
class LedgerView extends StatelessWidget {
  const LedgerView({super.key, required this.access, required this.personId});
  final RegAccess access;
  final int personId;
  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(regPath(access.orgId, 'ledger'), {'person_id': personId})),
        builder: (context, data, _) => RegCol([
          PaKpis(items: [(fmtMinutes(data['total_minutes']), 'total confirmat'), ('${asList(data['lines']).length}', 'activități'), ('${asList(data['excluded']).length}', 'excluse')]),
          LedgerLines(lines: asList(data['lines']), excluded: asList(data['excluded'])),
        ]),
      );
}

class LedgerLines extends StatelessWidget {
  const LedgerLines({super.key, required this.lines, required this.excluded});
  final List<Map<String, dynamic>> lines, excluded;
  @override
  Widget build(BuildContext context) => RegCol([
        for (final l in lines) Text('${fmtDay(l['worked_on'])} · ${l['title']} · ${fmtMinutes(l['approved_minutes'])}${str(l['result']).isNotEmpty ? '\n${l['result']}' : ''}', style: PaType.text(14, height: 1.4)),
        if (excluded.isNotEmpty) PaNote(null, tone: PaNoteTone.amber, child: RegCol(gap: 4, [
          const Text('Nu intră în total:'),
          for (final l in excluded) Text('• ${fmtDay(l['worked_on'])} · ${l['title']} (${whyExcludedLabels[l['why']] ?? l['why']})'),
        ])),
      ]);
}
