import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';

// Tasks and the hours ledger: "Activitatea mea", the approval queue, the team's tasks, the people.

const _hourFields = 'Timpul se notează în ore și minute.';

Future<List<(String, String)>> _departments(int orgId) async {
  // useDepartments.ts: the organization's own departments. A plain member may not read the people list.
  final data = asMap(await regApi.get('/api/departments/public/$orgId'));
  return [for (final d in asList(data['departments'])) ('${d['id']}', str(d['name']))];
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
            if (scope == 'mine') RegHead('Ore', actions: [RegAction('Declară ore', () async { if (await editHours(context, access)) await reload(); }, kind: PaBtnKind.blue)]),
            if (scope != 'queue') PaKpis(items: [(fmtMinutes(totals['approved_minutes']), 'Ore confirmate'), (fmtMinutes(totals['pending_minutes']), 'În așteptare')]),
            if (scope == 'queue' && access.everywhere('hours_approve'))
              RegAction('Preia prezențele', () async { await regApi.post<dynamic>(regPath(access.orgId, 'hours/sync-presence'), {}); await reload(); }, icon: 'clock'),
            if (rows.isEmpty) PaEmpty(icon: 'clock', title: scope == 'queue' ? 'Nicio cerere de aprobat' : 'Nicio activitate încă',
                text: scope == 'mine' ? 'Trimite o cerere de ore pentru munca făcută. Contează după ce o confirmă organizația.' : null),
            if (rows.isNotEmpty) AnimatedReorderList<Map<String, dynamic>>(
              items: rows,
              keyOf: (h) => toInt(h['id']),
              spacing: 12,
              itemBuilder: (_, h) => HoursCard(hours: h, access: access, onChanged: reload, showPerson: scope != 'mine'),
            ),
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
    final time = [
      if (declared != null && toInt(declared) > 0) 'Declarat ${fmtMinutes(declared)}',
      if (status == 'approved' && approved != null) 'Aprobat ${fmtMinutes(approved)}',
    ].join(' · ');
    final from = clockOf(h['starts_at']), to = clockOf(h['ends_at']);
    final interval = from.isEmpty || to.isEmpty ? '' : ', $from–$to';
    return RegCard(
      // HoursPanels.tsx: the approver sees the person with the status, then the activity's title.
      title: str(h['title']), heading: showPerson && str(h['person_name']).isNotEmpty ? str(h['person_name']) : null,
      status: (hoursStatusLabels[status] ?? status, toneOf(status)),
      reason: str(h['decision_reason']),
      lines: [
        // HoursPanels.tsx HoursMeta: "Departamentul {name}", "Proiect: {name}".
        ['${fmtDay(h['worked_on'])}$interval', if (str(h['department_name']).isNotEmpty) 'Departamentul ${h['department_name']}',
          if (str(h['project']).isNotEmpty) 'Proiect: ${h['project']}', hoursSourceLabels[h['source']] ?? ''].where((e) => e.isNotEmpty).join(' · '),
        if (time.isNotEmpty) time,
        if (str(h['description']).isNotEmpty) str(h['description']),
        if (str(h['result']).isNotEmpty) 'Rezultat: ${h['result']}',
        if (h['counted_in_id'] != null) 'Timpul este numărat în altă înregistrare.',
      ],
      onTap: () => showHours(context, access, toInt(h['id']), onChanged),
      actions: [
        if (!showPerson && (status == 'pending' || status == 'needs_info')) ...[
          RegAction(status == 'needs_info' ? 'Completează și retrimite' : 'Editează', () async { if (await editHours(context, access, h)) await onChanged(); }),
          RegAction('Fișier dovadă', () async { if (await pickAndUpload(regPath(access.orgId, 'hours/${h['id']}/file'))) await onChanged(); }),
        ],
        if (showPerson && truthy(h['can_decide']) && (status == 'pending' || status == 'needs_info')) PaButton('Decide', size: PaBtnSize.sm, onTap: () => showHours(context, access, toInt(h['id']), onChanged)),
      ],
    );
  }
}

/// A new request, or the same one sent again (after "cere completări").
Future<bool> editHours(BuildContext context, RegAccess access, [Map<String, dynamic>? h]) async {
  final departments = await _optional(() => _departments(access.orgId));
  if (!context.mounted) return false;
  final clientKey = newClientKey();
  final own = access.raw['department_id'];
  return regForm(context, title: h == null ? 'Cere ore' : 'Completează cererea', submit: 'Trimite spre aprobare', note: _hourFields, done: null, fields: [
    RegField('title', 'Activitatea', required: true, max: 200, initial: h?['title']),
    RegField('worked_on', 'Data', type: RegType.date, required: true, initial: h?['worked_on'] ?? todayIso()),
    RegField('declared_minutes', 'Durata', type: RegType.minutes, required: true, initial: h?['declared_minutes']),
    RegField('from', 'De la (opțional)', type: RegType.time, initial: clockOf(h?['starts_at'])),
    RegField('to', 'Până la (opțional)', type: RegType.time, initial: clockOf(h?['ends_at'])),
    RegField('department_id', 'Departament', type: RegType.select, options: departments.isEmpty && own != null ? [('$own', str(access.raw['department_name']))] : departments, initial: null, hint: 'Implicit, departamentul din ziua activității.'),
    RegField('project', 'Proiect', max: 150, initial: h?['project']),
    RegField('description', 'Descrierea', type: RegType.multiline, max: 4000, initial: h?['description']),
    RegField('result', 'Rezultatul', type: RegType.multiline, max: 2000, initial: h?['result']),
    RegField('evidence_link', 'Link de dovadă', max: 500, initial: h?['evidence_link']),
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
    final done = await regForm(context, title: approve ? 'Aprobă orele' : decision == 'needs_info' ? 'Cere completări' : 'Respinge', done: null, submit: approve ? 'Aprobă' : 'Trimite', danger: decision == 'reject',
        note: approve ? 'Dacă schimbi durata, scrie motivul. Voluntarul îl vede.' : null, fields: [
      if (approve) RegField('approved_minutes', 'Durata confirmată', type: RegType.minutes, required: true, initial: h['declared_minutes'], visible: (v) => v['counted_in_id'] == null),
      if (approve && same.isNotEmpty) RegField('counted_in_id', 'Timpul este deja numărat în', type: RegType.select,
          options: [for (final s in same) if (s['status'] == 'approved') ('${s['id']}', '${s['title']} (${fmtMinutes(s['approved_minutes'])})')],
          hint: 'Alege dacă e aceeași tură: rezultatul rămâne, timpul nu se adună încă o dată.'),
      RegField('reason', 'Motivul', type: RegType.multiline, required: !approve, max: 1000),
    ], onSubmit: (v) async {
      final counted = v['counted_in_id'] == null ? null : toInt(v['counted_in_id']);
      final minutes = counted == null ? v['approved_minutes'] : null;
      if (approve && counted == null && toInt(minutes) != toInt(h['declared_minutes']) && v['reason'] == null) throw 'Scrie motivul pentru durata schimbată.';
      // HoursPanels.tsx: time already counted elsewhere is approved at 0, with „Numărat deja aici” when no reason is written.
      await regApi.post<dynamic>('$_path/decision', {'decision': decision, 'approved_minutes': ?(approve && counted != null ? 0 : minutes),
        'reason': ?(v['reason'] ?? (approve && counted != null ? 'Numărat deja aici' : null)), 'counted_in_id': ?counted});
    });
    if (done) { toast('Decizia a fost salvată.', success: true); await reload(); await onChanged(); }
  }

  Future<void> _correct(BuildContext context, Map<String, dynamic> h, Future<void> Function() reload) async {
    final done = await regForm(context, title: 'Corectează orele', submit: 'Salvează corecția', fields: [
      RegField('approved_minutes', 'Durata corectă', type: RegType.minutes, required: true, initial: h['approved_minutes']),
      const RegField('reason', 'Motivul', type: RegType.multiline, required: true, max: 1000),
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

class TaskList extends StatefulWidget {
  const TaskList({super.key, required this.access, required this.scope, this.status, this.segment});
  final RegAccess access;
  /// TasksPanel.tsx: "Ale mele / Ale echipei", between the heading and the status filter.
  final Widget? segment;

  /// mine | team
  final String scope;
  final String? status;
  @override
  State<TaskList> createState() => _TaskListState();
}

class _TaskListState extends State<TaskList> {
  late String _status = widget.status ?? '';
  RegAccess get access => widget.access;
  String get scope => widget.scope;
  String? get status => _status.isEmpty ? null : _status;

  @override
  // kit.tsx Section: `stack lg`, 14px between the head, the switch, the filter and the list.
  Widget build(BuildContext context) => RegCol(gap: 14, [
        RegHead('Taskuri', actions: [RegAction(scope == 'team' ? 'Task nou' : 'Propune un task', () async { if (await newTask(context, access, team: scope == 'team') && mounted) setState(() => _revision++); }, kind: PaBtnKind.blue)]),
        ?widget.segment,
        RegFilter('Stare', value: _status, options: [('', 'Toate'), ...optionsOf(taskStatusLabels)], onChanged: (v) => setState(() => _status = v)),
        DirectionalSwitcher(index: scope == 'mine' ? 0 : 1, child: _list(context)),
      ]);

  int _revision = 0;

  Widget _list(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        key: ValueKey('tasks-${access.orgId}-$scope-$_revision'),
        reloadKey: status,
        load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'tasks'), {'scope': scope, 'status': status}))['tasks']),
        builder: (context, tasks, reload) => RegCol([
          if (tasks.isEmpty) RegEmpty('check', 'Niciun task încă', text: scope == 'team'
              ? 'Creezi un task cu termen și îl atribui unui voluntar; când îl validezi, orele intră în jurnal.'
              : 'Când coordonatorul îți dă un task, apare aici. Poți și propune tu unul: îl lucrezi, îl predai, iar orele validate intră în jurnalul tău.'),
          if (tasks.isNotEmpty) AnimatedReorderList<Map<String, dynamic>>(
            items: tasks,
            keyOf: (t) => toInt(t['id']),
            spacing: 12,
            itemBuilder: (_, t) => RegCard(
              title: str(t['title']), status: (taskStatusLabels[t['status']] ?? str(t['status']), toneOf(str(t['status']))),
              reason: ['in_progress', 'rejected'].contains(t['status']) ? str(t['decision_reason']) : null,
              lines: [
                [str(t['assignee_name']), str(t['department_name']), if (t['due_on'] != null) 'Termen limită: ${fmtDay(t['due_on'])}'].where((e) => e.isNotEmpty).join(' · '),
              ],
              onTap: () => showPaSheet<void>(context, title: 'Task', builder: (_) => TaskDetail(access: access, id: toInt(t['id']), mine: scope == 'mine', onChanged: reload)),
            ),
          ),
        ]),
      );
}

/// TasksPanel.tsx: a manager's task may belong to an event (`tasks/events`); then it may also go to someone accepted on
/// that event's team who is not a member. One "Atribuit lui" per event (as the site's `when`), so changing the event
/// starts the choice over. A coordinator who does not manage the whole organization files it under their department.
Future<bool> newTask(BuildContext context, RegAccess access, {required bool team}) async {
  final people = team ? await _optional(() async => asList(asMap(await regApi.get(regPath(access.orgId, 'people')))['people'])) : const <Map<String, dynamic>>[];
  final departments = team ? await _optional(() => _departments(access.orgId)) : const <(String, String)>[];
  final events = team ? await _optional(() async => asList(asMap(await regApi.get(regPath(access.orgId, 'tasks/events')))['events'])) : const <Map<String, dynamic>>[];
  if (!context.mounted) return false;
  final wholeOrg = access.everywhere('tasks_manage');
  final members = [for (final p in people) if (p['student_id'] != null) ('${p['student_id']}', str(p['full_name']))];
  final known = {for (final m in members) m.$1};
  List<(String, String)> assignees(String eventId) => [
        ...members, // the select's own "—" is "Neatribuit încă"
        for (final s in asList(events.where((e) => '${e['id']}' == eventId).firstOrNull?['staff']))
          if (!known.contains('${s['student_id']}')) ('${s['student_id']}', '${str(s['name'])} · din echipa evenimentului'),
      ];
  return regForm(context, title: team ? 'Task nou' : 'Propune un task', submit: team ? 'Atribuie' : 'Trimite propunerea', fields: [
    const RegField('title', 'Titlul', required: true, max: 200),
    const RegField('description', 'Descrierea', type: RegType.multiline, max: 4000),
    if (team) RegField('opportunity_id', 'Evenimentul', type: RegType.select,
        options: [for (final e in events) ('${e['id']}', '${str(e['title'])} · ${fmtDay(e['day'])}')]),
    if (team) for (final id in ['', for (final e in events) '${e['id']}'])
      RegField('assignee_id@$id', 'Cui', type: RegType.select, options: assignees(id), visible: (v) => str(v['opportunity_id']) == id),
    if (team && wholeOrg) RegField('department_id', 'Departament', type: RegType.select, options: departments, initial: access.raw['department_id']),
    const RegField('due_on', 'Termen', type: RegType.date, hint: 'Ziua până la care trebuie gata. Cu o zi înainte, cine are taskul primește o notificare.'),
    const RegField('estimated_minutes', 'Durata estimată', type: RegType.minutes),
  ], onSubmit: (v) async {
    final event = str(v['opportunity_id']);
    final assignee = v['assignee_id@$event'];
    v.removeWhere((k, _) => k.startsWith('assignee_id@'));
    v['assignee_id'] = assignee == null ? null : toInt(assignee);
    v['opportunity_id'] = event.isEmpty ? null : toInt(event);
    if (team && !wholeOrg) {
      final mine = asList(asMap(asMap(access.raw['permissions'])['tasks_manage'])['departments']);
      v['department_id'] = mine.isNotEmpty ? toInt(mine.first) : null;
    } else if (!team) {
      v['department_id'] = access.raw['department_id'] == null ? null : toInt(access.raw['department_id']);
    } else if (v['department_id'] != null) {
      v['department_id'] = toInt(v['department_id']);
    }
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
        const RegField('result', 'Rezultatul', type: RegType.multiline, required: true, max: 2000),
        const RegField('result_link', 'Link către rezultat', max: 500),
        RegField('worked_on', 'Data lucrului', type: RegType.date, required: true, initial: todayIso()),
        const RegField('declared_minutes', 'Timpul lucrat', type: RegType.minutes, required: true),
        const RegField('from', 'De la (opțional)', type: RegType.time), const RegField('to', 'Până la (opțional)', type: RegType.time),
      ], onSubmit: (v) async {
        if ((v['from'] == null) != (v['to'] == null)) throw 'Completează ambele ore sau niciuna.';
        await _act({'action': 'submit', 'result': v['result'], 'result_link': ?v['result_link'], 'worked_on': v['worked_on'], 'declared_minutes': v['declared_minutes'],
          'starts_at': ?instantOf(str(v['worked_on']), str(v['from'])), 'ends_at': ?instantOf(str(v['worked_on']), str(v['to']))});
      });

  /// TasksPanel.tsx edit: title, description, the deadline and the estimate; the person only while it is still assigned.
  Future<bool> _edit(Map<String, dynamic> t) async {
    final reassign = t['status'] == 'assigned';
    final people = reassign ? await _optional(() async => asList(asMap(await regApi.get(regPath(widget.access.orgId, 'people')))['people'])) : const <Map<String, dynamic>>[];
    if (!mounted) return false;
    final members = [for (final p in people) if (p['student_id'] != null) ('${p['student_id']}', str(p['full_name']))];
    if (t['assignee_id'] != null && !members.any((m) => m.$1 == '${t['assignee_id']}')) members.insert(0, ('${t['assignee_id']}', str(t['assignee_name'])));
    return regForm(context, title: 'Modifică', done: null, fields: [
      RegField('title', 'Titlul', required: true, max: 200, initial: t['title']),
      RegField('description', 'Descrierea', type: RegType.multiline, max: 4000, initial: t['description']),
      if (reassign) RegField('assignee_id', 'Cui', type: RegType.select, options: members, initial: t['assignee_id'] == null ? null : '${t['assignee_id']}'),
      RegField('due_on', 'Termen', type: RegType.date, initial: t['due_on'], hint: 'Ziua până la care trebuie gata. Cu o zi înainte, cine are taskul primește o notificare.'),
      RegField('estimated_minutes', 'Durata estimată', type: RegType.minutes, initial: t['estimated_minutes']),
    ], onSubmit: (v) async {
      await regApi.patch<dynamic>(_path, {'title': v['title'], 'description': v['description'], 'due_on': v['due_on'],
        'estimated_minutes': toInt(v['estimated_minutes'], 0) == 0 ? null : v['estimated_minutes'],
        if (reassign) 'assignee_id': v['assignee_id'] == null ? null : toInt(v['assignee_id'])});
      toast('Salvat.', success: true);
    });
  }

  Future<bool> _validate(Map<String, dynamic> t) async {
    // The volunteer's other approved rows: the same shift must not be counted twice.
    final hours = await _optional(() async => asList(asMap(await regApi.get(regPath(widget.access.orgId, 'hours'), {'scope': 'all', 'status': 'approved'}))['hours']));
    final person = str(t['assignee_name']);
    if (!mounted) return false;
    final declared = t['declared_minutes'] ?? t['estimated_minutes'];
    return regForm(context, title: 'Validează și confirmă timpul', submit: 'Validează', note: 'Dacă schimbi durata declarată, scrie motivul.', fields: [
      RegField('approved_minutes', 'Timpul confirmat', type: RegType.minutes, required: true, initial: declared, visible: (v) => v['counted_in_id'] == null),
      RegField('counted_in_id', 'Timpul este deja numărat în', type: RegType.select, options: [for (final h in hours) if (str(h['person_name']) == person && h['counted_in_id'] == null) ('${h['id']}', '${h['title']} · ${fmtDay(h['worked_on'])}')]),
      const RegField('reason', 'Motivul', type: RegType.multiline, max: 1000),
    ], onSubmit: (v) async {
      // TasksPanel.tsx: another duration than the declared one needs a reason (the volunteer sees it; the API requires it).
      if (t['declared_minutes'] != null && v['approved_minutes'] != null && toInt(v['approved_minutes']) != toInt(t['declared_minutes']) && str(v['reason']).trim().isEmpty) {
        throw 'Scrie motivul: durata confirmată diferă de cea declarată.';
      }
      await _act({'action': 'validate', 'approved_minutes': ?v['approved_minutes'], 'reason': ?v['reason'], if (v['counted_in_id'] != null) 'counted_in_id': toInt(v['counted_in_id'])});
    });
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
                RegAction('Respinge', () => reasoned('reject', 'Respinge'), kind: PaBtnKind.red),
              ],
              // TasksPanel.tsx: a manager cancels an assigned or started task, with an optional reason.
              if (manage && ['assigned', 'in_progress'].contains(status)) RegAction('Anulează taskul', () => run(() => regForm(context, title: 'Anulează taskul', submit: 'Anulează taskul', danger: true,
                  fields: const [RegField('reason', 'Motivul', type: RegType.multiline, max: 1000)], onSubmit: (v) => _act({'action': 'cancel', 'reason': ?v['reason']}))), kind: PaBtnKind.red),
              if (manage && ['proposed', 'assigned', 'in_progress', 'submitted'].contains(status)) RegAction('Modifică', () => run(() => _edit(t)), icon: 'edit'),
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
            PaTextField(hint: 'Scrie un comentariu', controller: _comment, maxLines: 2, maxLength: 2000),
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
  const PeopleList({super.key, required this.access, this.onOpen});
  final RegAccess access;
  /// Opens a person's file; without it their hours open in a sheet.
  final ValueChanged<int>? onOpen;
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
            else PaCard(child: AnimatedReorderList<Map<String, dynamic>>(
              items: shown,
              keyOf: (p) => toInt(p['person_id']),
              separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
              itemBuilder: (_, p) => PaRow(title: str(p['full_name']),
                sub: [str(p['role']), str(p['department_name']), '${fmtMinutes(p['approved_minutes'])} confirmate', if (p['contract'] != null) 'contract ${asMap(p['contract'])['register_number'] ?? 'ciornă'}'].where((e) => e.isNotEmpty).join(' · '),
                titleMaxLines: 2, onTap: () => widget.onOpen != null ? widget.onOpen!(toInt(p['person_id']))
                    : showPaSheet<void>(context, title: str(p['full_name']), builder: (_) => LedgerView(access: widget.access, personId: toInt(p['person_id'])))),
            )),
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
