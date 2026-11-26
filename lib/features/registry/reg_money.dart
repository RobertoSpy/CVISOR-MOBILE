import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';

// Dues, the internal score and the meetings.

const unitLabels = {'hour': 'oră', 'participation': 'participare', 'project': 'proiect', 'workshop': 'workshop', 'month': 'lună', 'item': 'bucată'};
const autoSourceLabels = {'hours_event': 'Ore la eveniment', 'hours_task': 'Ore din task', 'hours_request': 'Ore din cerere', 'meeting_department': 'Ședință de departament', 'meeting_assembly': 'Adunare Generală', 'meeting_absence': 'Absență nemotivată'};
const roundingLabels = {'half_up': 'La cel mai apropiat', 'down': 'În jos', 'none': 'Fără'};
const eligibilityLabels = {'eligible': 'Eligibil', 'to_verify': 'De verificat', 'not_eligible': 'Neeligibil'};
const paymentStatusLabels = {'announced': 'Se verifică', 'confirmed': 'Confirmată', 'rejected': 'Respinsă'};
const approverLabels = {'source': 'La confirmarea activității', 'score_manager': 'Responsabilul de punctaj', 'organization': 'Contul organizației'};
const cumulationLabels = {'repeatable': 'Fiecare activitate eligibilă', 'once_per_day': 'O singură dată pe zi'};
const scoreKindLabels = {'award': 'Puncte', 'penalty': 'Penalizare'};

String fmtPoints(Object? v) {
  final n = toDouble(v);
  return n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(2).replaceAll('.', ',');
}

// ── Dues ────────────────────────────────────────────────────────────────────

class MyDues extends StatelessWidget {
  const MyDues({super.key, required this.access});
  final RegAccess access;
  String _path(String p) => regPath(access.orgId, 'dues/$p');

  Widget _copy(String label, Object? value) => str(value).isEmpty ? const SizedBox.shrink() : Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: PaType.hint), SelectableText(str(value), style: PaType.text(15, weight: FontWeight.w600))])),
        PaIconButton('copy', flat: true, small: true, label: 'Copiază $label', onTap: () async { await Clipboard.setData(ClipboardData(text: str(value))); toast('Copiat.', success: true); }),
      ]);

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path('me'))),
        builder: (context, d, reload) {
          if (asMap(d['plan']).isEmpty) return const PaEmpty(icon: 'ticket', title: 'Nu este configurată o cotizație.');
          final status = str(d['status']);
          return RegCol([
            RegCard(
              title: '${asMap(d['plan'])['name']} · ${fmtBani(d['amount_bani'])}', status: (duesStatusLabels[status] ?? status, toneOf(status)),
              lines: ['${fmtDay(d['period_start'])} – ${fmtDay(d['period_end'])}'],
              actions: [
                if (str(d['payment_link']).startsWith('http')) RegAction('Plătește', () => openExternal(str(d['payment_link'])), kind: PaBtnKind.blue, icon: 'link'),
                if (status != 'up_to_date' && status != 'announced') RegAction('Am plătit', () async {
                  if (await regForm(context, title: 'Am plătit', submit: 'Trimite', fields: [
                    RegField('method', 'Metoda', type: RegType.select, required: true, initial: 'bank', options: [
                      ('bank', duesMethodLabels['bank']!), if (str(d['payment_link']).isNotEmpty) ('link', duesMethodLabels['link']!), if (truthy(d['cash_allowed'])) ('cash', duesMethodLabels['cash']!),
                    ]),
                  ], onSubmit: (v) async => regApi.post<dynamic>(_path('me/announce'), {'period_start': d['period_start'], 'method': v['method']}))) {
                    toast('Plata a fost anunțată și se verifică.', success: true);
                    await reload();
                  }
                }, kind: PaBtnKind.em),
              ],
              child: RegCol(gap: 8, [_copy('IBAN', d['iban']), _copy('Beneficiar', d['beneficiary']), _copy('Detaliile plății', d['payment_details'])]),
            ),
            Text('Plățile mele', style: PaType.h3),
            if (asList(d['payments']).isEmpty) Text('Nicio plată încă.', style: PaType.sub),
            for (final p in asList(d['payments'])) RegCard(
              title: '${fmtBani(p['amount_bani'])} · ${duesMethodLabels[p['method']] ?? ''}', status: (paymentStatusLabels[p['status']] ?? '', toneOf(str(p['status']))), reason: str(p['reason']),
              lines: ['${fmtDay(p['period_start'])} – ${fmtDay(p['period_end'])}${p['paid_on'] != null ? ' · plătit ${fmtDay(p['paid_on'])}' : ''}'],
              actions: [
                if (p['status'] == 'announced') RegAction('Încarcă dovada', () async { if (await pickAndUpload(_path('me/payments/${p['id']}/proof'))) await reload(); }, icon: 'plus'),
                if (truthy(p['has_proof'])) RegAction('Dovada plății', () => openPrivateFile(context, _path('payments/${p['id']}/proof'), 'dovada-${p['id']}'), icon: 'eye'),
              ],
            ),
          ]);
        },
      );
}

class OrgDues extends StatelessWidget {
  const OrgDues({super.key, required this.access});
  final RegAccess access;
  String _path(String p) => regPath(access.orgId, p);

  Future<bool> _plan(BuildContext context, Map<String, dynamic> p) => regForm(context, title: 'Planul cotizației', fields: [
        RegField('name', 'Denumire', required: true, initial: p['name']),
        RegField('amount_bani', 'Suma (lei)', type: RegType.money, required: true, initial: p['amount_bani']),
        RegField('period', 'Perioada', type: RegType.select, required: true, options: optionsOf(duesPeriodLabels), initial: p['period'] ?? 'semester'),
        RegField('due_day', 'Ziua scadenței (1–28)', type: RegType.number, required: true, initial: p['due_day'] ?? 15),
        RegField('starts_on', 'Din data', type: RegType.date, required: true, initial: p['starts_on'] ?? todayIso()),
        RegField('payment_link', 'Link de plată', initial: p['payment_link']),
        RegField('cash_allowed', 'Se poate plăti și cash', type: RegType.toggle, initial: p['cash_allowed']),
        RegField('full_members_only', 'Doar membrii cu drepturi depline', type: RegType.toggle, initial: p['full_members_only']),
      ], onSubmit: (v) async => regApi.put<dynamic>(_path('dues/plan'), v));

  Future<bool> _record(BuildContext context, Map<String, dynamic> m, Map<String, dynamic> plan) => regForm(context, title: 'Înregistrează plata', note: str(m['full_name']), fields: [
        RegField('period_start', 'Începutul perioadei acoperite', type: RegType.date, required: true, initial: m['period_start'] ?? plan['starts_on']),
        RegField('amount_bani', 'Suma (lei)', type: RegType.money, required: true, initial: plan['amount_bani']),
        RegField('method', 'Metoda', type: RegType.select, required: true, options: optionsOf(duesMethodLabels), initial: 'cash'),
        RegField('paid_on', 'Data plății', type: RegType.date, required: true, initial: todayIso()),
        const RegField('receipt_no', 'Număr chitanță'),
      ], onSubmit: (v) async => regApi.post<dynamic>(_path('dues/payments'), {...v, 'person_id': m['person_id']}..removeWhere((_, x) => x == null)));

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path('dues'))),
        builder: (context, d, reload) {
          final plan = asMap(d['plan']), manage = access.has('dues_manage');
          return RegCol([
            RegCard(title: plan.isEmpty ? 'Nu este configurată o cotizație.' : '${plan['name']} · ${fmtBani(plan['amount_bani'])} · ${duesPeriodLabels[plan['period']] ?? ''}',
                lines: [if (plan.isNotEmpty) 'Strâns pe perioadă: ${fmtBani(d['collected_bani'])}'],
                actions: [if (manage) RegAction('Planul cotizației', () async { if (await _plan(context, plan)) await reload(); }, icon: 'edit')]),
            for (final m in asList(d['members'])) RegCard(
              title: str(m['full_name']), status: (duesStatusLabels[m['status']] ?? '', toneOf(str(m['status']))),
              lines: [if (m['covered_until'] != null) 'Acoperit până la ${fmtDay(m['covered_until'])}'],
              actions: [
                if (manage && m['payment_id'] != null && m['status'] == 'announced') ...[
                  RegAction('Confirmă', () async { await regApi.post<dynamic>(_path('dues/payments/${m['payment_id']}/decision'), {'confirm': true}); toast('Plata a fost confirmată.', success: true); await reload(); }, kind: PaBtnKind.em),
                  RegAction('Nu am găsit plata', () async { final r = await askReason(context, 'Nu am găsit plata'); if (r != null) { await regApi.post<dynamic>(_path('dues/payments/${m['payment_id']}/decision'), {'confirm': false, 'reason': r}); await reload(); } }, kind: PaBtnKind.red),
                  if (m['has_proof'] == null || truthy(m['has_proof'])) RegAction('Dovada plății', () => openPrivateFile(context, _path('dues/payments/${m['payment_id']}/proof'), 'dovada-${m['payment_id']}'), icon: 'eye'),
                ],
                if (manage && plan.isNotEmpty) RegAction('Înregistrează plata', () async { if (await _record(context, m, plan)) await reload(); }),
              ],
            ),
          ]);
        },
      );
}

// ── Score ───────────────────────────────────────────────────────────────────

class SemesterPicker extends StatelessWidget {
  const SemesterPicker({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final now = semesterOf(DateTime.now());
    final items = [now];
    for (var i = 0; i < 4; i++) { items.add(previousSemester(items.last)); }
    return RegChips(items: [for (final s in items) (s, semesterLabel(s))], value: value, onChanged: onChanged);
  }
}

class EntryCard extends StatelessWidget {
  const EntryCard({super.key, required this.entry, this.actions = const []});
  final Map<String, dynamic> entry;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) {
    final e = entry, contest = str(e['contest_status']);
    return RegCard(
      title: '${toDouble(e['points']) > 0 ? '+' : ''}${fmtPoints(e['points'])} · ${str(e['rule_name'], str(e['reason'], 'Corecție'))}',
      status: contest.isEmpty ? null : (const {'open': 'Contestație deschisă', 'accepted': 'Contestație acceptată', 'rejected': 'Contestație respinsă'}[contest] ?? contest, contest == 'open' ? PaStTone.warn : toneOf(contest == 'accepted' ? 'approved' : contest)),
      lines: ['${fmtDay(e['occurred_on'])} · ${fmtPoints(e['quantity'])} × ${fmtPoints(e['unit_points'])}', if (e['rule_name'] != null) str(e['reason']),
        if (str(e['contest_reason']).isNotEmpty) 'Contestație: ${e['contest_reason']}', if (str(e['contest_answer']).isNotEmpty) 'Răspuns: ${e['contest_answer']}'],
      actions: actions,
    );
  }
}

class MyScore extends StatefulWidget {
  const MyScore({super.key, required this.access});
  final RegAccess access;
  @override
  State<MyScore> createState() => _MyScoreState();
}

class _MyScoreState extends State<MyScore> {
  String _semester = semesterOf(DateTime.now());
  @override
  Widget build(BuildContext context) => RegCol([
        SemesterPicker(value: _semester, onChanged: (v) => setState(() => _semester = v)),
        RegLoad<Map<String, dynamic>>(
          key: ValueKey('score-${widget.access.orgId}-$_semester'),
          load: () async => asMap(await regApi.get(regPath(widget.access.orgId, 'score/me'), {'semester': _semester})),
          builder: (context, d, reload) => RegCol([
            PaKpis(items: [(fmtPoints(d['total']), 'total'), (fmtPoints(d['penalties']), 'penalizări')]),
            if (asMap(d['eligibility']).isNotEmpty) Eligibility(asMap(d['eligibility'])),
            if (asList(d['entries']).isEmpty) Text('Nicio intrare în acest semestru.', style: PaType.sub),
            for (final e in asList(d['entries'])) EntryCard(entry: e, actions: [
              if (e['contest_status'] == null && (e['kind'] == 'penalty' || toDouble(e['points']) < 0)) RegAction('Contestă', () async {
                final r = await askReason(context, 'Contestă');
                if (r != null) { await regApi.post<dynamic>(regPath(widget.access.orgId, 'score/entries/${e['id']}/contest'), {'reason': r}); toast('Contestația a fost trimisă.', success: true); await reload(); }
              }),
            ]),
          ]),
        ),
      ]);
}

class Eligibility extends StatelessWidget {
  const Eligibility(this.data, {super.key});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) => PaNote(null, tone: data['status'] == 'eligible' ? PaNoteTone.em : data['status'] == 'to_verify' ? PaNoteTone.blue : PaNoteTone.amber, child: RegCol(gap: 4, [
        Text(eligibilityLabels[data['status']] ?? '', style: PaType.text(14, weight: FontWeight.w700)),
        for (final c in asList(data['automatic'])) Text('${truthy(c['ok']) ? '✓' : '✗'} ${c['label']}'),
      ]));
}

class OrgScore extends StatefulWidget {
  const OrgScore({super.key, required this.access});
  final RegAccess access;
  @override
  State<OrgScore> createState() => _OrgScoreState();
}

class _OrgScoreState extends State<OrgScore> {
  String _semester = semesterOf(DateTime.now());
  int _view = 0;
  @override
  Widget build(BuildContext context) => RegCol([
        PaSegmented(items: const ['Sinteză', 'Bareme', 'De aprobat', 'Contestații'], index: _view, onChanged: (i) => setState(() => _view = i)),
        if (_view == 3) OpenContests(access: widget.access) else if (_view == 2) ScoreReviews(access: widget.access) else if (_view == 1) OrgRulesets(access: widget.access) else ...[
          SemesterPicker(value: _semester, onChanged: (v) => setState(() => _semester = v)),
          RegLoad<Map<String, dynamic>>(
            key: ValueKey('summary-$_semester'),
            load: () async => asMap(await regApi.get(regPath(widget.access.orgId, 'score/summary'), {'semester': _semester})),
            builder: (context, d, reload) => RegCol([
              if (asList(d['people']).isEmpty) const PaEmpty(icon: 'chart', title: 'Nicio persoană'),
              for (final p in asList(d['people'])) RegCard(
                title: '${p['full_name']} · ${fmtPoints(p['total'])}', status: (eligibilityLabels[asMap(p['eligibility'])['status']] ?? '—', asMap(p['eligibility'])['status'] == 'eligible' ? PaStTone.ok : PaStTone.off),
                lines: [
                  [for (final c in asMap(p['by_category']).entries) '${c.key}: ${fmtPoints(c.value)}', if (toDouble(p['penalties']) != 0) 'penalizări: ${fmtPoints(p['penalties'])}'].join(' · '),
                  if (asMap(p['decision']).isNotEmpty) 'Decizie ${fmtDay(asMap(p['decision'])['decided_on'])}: ${truthy(asMap(p['decision'])['full_member']) ? 'membru cu drepturi depline' : 'fără drepturi depline'}',
                ],
                onTap: () async {
                  await showPaSheet<void>(context, title: str(p['full_name']), builder: (_) => PersonScore(access: widget.access, person: p, semester: _semester));
                  await reload();
                },
              ),
            ]),
          ),
        ],
      ]);
}

/// Every open contest of the organization in one place, answered without opening each member.
class OpenContests extends StatelessWidget {
  const OpenContests({super.key, required this.access});
  final RegAccess access;
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'score/contests')))['entries']),
        builder: (context, rows, reload) => RegCol([
          if (rows.isEmpty) const PaEmpty(icon: 'check', title: 'Nicio contestație deschisă'),
          for (final e in rows) RegCol(gap: 4, [
            Text(str(e['person_name']), style: PaType.title),
            EntryCard(entry: e, actions: [
              RegAction('Răspunde contestației', () async {
                if (await regForm(context, title: 'Răspunde contestației', submit: 'Trimite', note: str(e['contest_reason']), fields: const [RegField('accept', 'Accept contestația', type: RegType.toggle), RegField('answer', 'Răspuns', type: RegType.multiline, required: true)],
                    onSubmit: (v) async => regApi.post<dynamic>(regPath(access.orgId, 'score/entries/${e['id']}/contest-answer'), v))) { await reload(); }
              }, kind: PaBtnKind.blue),
            ]),
          ]),
        ]),
      );
}

class ScoreReviews extends StatelessWidget {
  const ScoreReviews({super.key, required this.access});
  final RegAccess access;
  @override
  Widget build(BuildContext context) {
    final path = regPath(access.orgId, 'score/reviews');
    return RegLoad<List<Map<String, dynamic>>>(
      load: () async => asList(asMap(await regApi.get(path))['reviews']),
      builder: (context, rows, reload) => RegCol([
        if (rows.isEmpty) const PaEmpty(icon: 'chart', title: 'Niciun punctaj de aprobat'),
        for (final row in rows) RegCard(
          title: '${row['person_name']} · ${fmtPoints(row['points'])}',
          lines: [str(row['rule_name']), fmtDay(row['occurred_on']), str(row['reason'])],
          actions: [for (final approve in [true, false]) RegAction(approve ? 'Aprobă' : 'Respinge', () async {
            final reason = await askReason(context, approve ? 'Aprobă punctajul' : 'Respinge punctajul');
            if (reason == null) return;
            await regApi.post<dynamic>('$path/${row['id']}/decision', {'approve': approve, 'reason': reason});
            await reload();
          })],
        ),
      ]),
    );
  }
}

class PersonScore extends StatelessWidget {
  const PersonScore({super.key, required this.access, required this.person, required this.semester});
  final RegAccess access;
  final Map<String, dynamic> person;
  final String semester;
  String _path(String p) => regPath(access.orgId, 'score/$p');

  Future<bool> _add(BuildContext context) async {
    final sets = asList(asMap(await regApi.get(_path('rulesets')))['rulesets']).where((r) => r['status'] == 'published');
    final rules = [for (final s in sets) ...asList(s['rules'])];
    if (!context.mounted) return false;
    if (rules.isEmpty) { toast('Publică întâi un barem.', error: true); return false; }
    Map<String, dynamic> rule(Map<String, dynamic> v) => rules.where((r) => '${r['id']}' == v['rule_id']).firstOrNull ?? const {};
    return regForm(context, title: 'Adaugă puncte', fields: [
      RegField('rule_id', 'Regula', type: RegType.select, required: true, options: [for (final r in rules) ('${r['id']}', '${r['name']}${r['kind'] == 'penalty' ? ' (penalizare)' : ''}')]),
      const RegField('quantity', 'Cantitate', type: RegType.decimal, required: true, initial: 1),
      RegField('points', 'Puncte pe unitate (interval)', type: RegType.decimal, required: true, visible: (v) => v['rule_id'] != null && rule(v)['points'] == null),
      RegField('occurred_on', 'Data', type: RegType.date, required: true, initial: todayIso()),
      const RegField('reason', 'Motivul', type: RegType.multiline, required: true),
    ], onSubmit: (v) async => regApi.post<dynamic>(_path('entries'), {...v, 'rule_id': toInt(v['rule_id']), 'person_id': person['person_id']}..removeWhere((_, x) => x == null)));
  }

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(_path('entries'), {'person_id': person['person_id'], 'semester': semester}))['entries']),
        builder: (context, rows, reload) => RegCol([
          Eligibility(asMap(person['eligibility'])),
          if (access.has('scoring_manage')) RegActions([
            RegAction('Adaugă puncte', () async { if (await _add(context)) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
            RegAction('Decizie statut', () async {
              if (await regForm(context, title: 'Decizie statut', note: 'Statutul îl stabilește organizația, după vot.', fields: [
                RegField('full_member', 'Membru cu drepturi depline', type: RegType.toggle, initial: asMap(person['decision'])['full_member']),
                RegField('decided_on', 'Data hotărârii', type: RegType.date, required: true, initial: todayIso()), const RegField('notes', 'Note', type: RegType.multiline),
              ], onSubmit: (v) async => regApi.post<dynamic>(_path('decisions'), {...v, 'person_id': person['person_id'], 'semester': semester}))) { toast('Decizia a fost salvată.', success: true); }
            }),
          ]),
          if (rows.isEmpty) Text('Nicio intrare.', style: PaType.sub),
          for (final e in rows) EntryCard(entry: e, actions: [
            if (e['contest_status'] == 'open' && access.has('scoring_manage')) RegAction('Răspunde contestației', () async {
              if (await regForm(context, title: 'Răspunde contestației', submit: 'Trimite', note: str(e['contest_reason']), fields: const [RegField('accept', 'Accept contestația', type: RegType.toggle), RegField('answer', 'Răspuns', type: RegType.multiline, required: true)],
                  onSubmit: (v) async => regApi.post<dynamic>(_path('entries/${e['id']}/contest-answer'), v))) { await reload(); }
            }),
          ]),
        ]),
      );
}

class OrgRulesets extends StatelessWidget {
  const OrgRulesets({super.key, required this.access});
  final RegAccess access;
  String _path(String p) => regPath(access.orgId, 'score/$p');
  Future<bool> _edit(BuildContext context, {Map<String, dynamic>? ruleset, bool saved = false}) async =>
      await Navigator.of(context, rootNavigator: true).push<bool>(MaterialPageRoute(builder: (_) => RulesetEditor(access: access, ruleset: ruleset, saved: saved))) == true;

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(_path('rulesets')))['rulesets']),
        builder: (context, rows, reload) {
          final manage = access.has('scoring_manage');
          return RegCol([
            if (manage) RegActions([
              RegAction('Barem nou', () async { if (await _edit(context)) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
              RegAction('Pornește de la exemplu', () async {
                final r = asMap(await regApi.get(_path('presets')));
                final list = asList(r['presets']);
                final preset = list.isNotEmpty ? list.first : asMap(r['preset']).isNotEmpty ? asMap(r['preset']) : r;
                if (context.mounted && await _edit(context, ruleset: asMap(preset['ruleset']).isNotEmpty ? asMap(preset['ruleset']) : preset)) await reload();
              }),
            ]),
            if (rows.isEmpty) const PaEmpty(icon: 'chart', title: 'Niciun barem'),
            for (final s in rows) RegCard(
              title: 'Versiunea ${s['version']}', status: (templateStatusLabels[s['status']] ?? '', toneOf(str(s['status']))),
              lines: ['${fmtDay(s['starts_on'])} – ${s['ends_on'] == null ? 'nedeterminat' : fmtDay(s['ends_on'])} · rotunjire: ${roundingLabels[s['rounding']] ?? ''}'],
              actions: [if (manage && s['status'] == 'draft') ...[
                RegAction('Editează', () async { if (await _edit(context, ruleset: s, saved: true)) await reload(); }, icon: 'edit'),
                RegAction('Publică baremul', () async {
                  if (await confirmSheet(context, title: 'Publici baremul?', message: 'O versiune publicată nu se mai modifică.', confirm: 'Publică')) { await regApi.post<dynamic>(_path('rulesets/${s['id']}/publish')); await reload(); }
                }, kind: PaBtnKind.em),
              ]],
              child: RegCol(gap: 4, [for (final r in asList(s['rules'])) Text('${r['code']} · ${r['name']}: ${rulePoints(r)} / ${unitLabels[r['unit']] ?? ''}${r['auto_source'] != null ? ' · ${autoSourceLabels[r['auto_source']] ?? ''}' : ''}', style: PaType.sub)]),
            ),
          ]);
        },
      );
}

String rulePoints(Map<String, dynamic> r) => r['points'] != null ? fmtPoints(r['points']) : '${fmtPoints(r['min_points'])}–${fmtPoints(r['max_points'])}';

class RulesetEditor extends StatefulWidget {
  const RulesetEditor({super.key, required this.access, this.ruleset, this.saved = false});
  final RegAccess access;
  final Map<String, dynamic>? ruleset;

  /// Whether [ruleset] is a saved draft (not the example it starts from).
  final bool saved;
  @override
  State<RulesetEditor> createState() => _RulesetEditorState();
}

class _RulesetEditorState extends State<RulesetEditor> {
  late final List<Map<String, dynamic>> _rules = asList(widget.ruleset?['rules']);
  static const _ruleKeys = ['code', 'name', 'category', 'kind', 'unit', 'points', 'min_points', 'max_points', 'auto_source', 'approver', 'cumulation', 'is_major', 'is_severe', 'notes'];

  Future<void> _rule([int? index]) async {
    final r = index == null ? const <String, dynamic>{} : _rules[index];
    await regForm(context, title: index == null ? 'Adaugă regulă' : 'Regula', fields: [
      RegField('code', 'Cod', required: true, initial: r['code']), RegField('name', 'Denumire', required: true, initial: r['name']), RegField('category', 'Categorie', required: true, initial: r['category'] ?? 'PA'),
      RegField('kind', 'Fel', type: RegType.select, required: true, options: optionsOf(scoreKindLabels), initial: r['kind'] ?? 'award'),
      RegField('unit', 'Unitate', type: RegType.select, required: true, options: optionsOf(unitLabels), initial: r['unit'] ?? 'participation'),
      RegField('points', 'Puncte (fix)', type: RegType.decimal, initial: r['points'], hint: 'Lasă gol pentru un interval.'),
      RegField('min_points', 'Minim', type: RegType.decimal, initial: r['min_points'], visible: (v) => v['points'] == null), RegField('max_points', 'Maxim', type: RegType.decimal, initial: r['max_points'], visible: (v) => v['points'] == null),
      RegField('approver', 'Aprobator', type: RegType.select, required: true, options: optionsOf(approverLabels), initial: r['approver'] ?? 'source'),
      RegField('cumulation', 'Cumul', type: RegType.select, required: true, options: optionsOf(cumulationLabels), initial: r['cumulation'] ?? 'repeatable'),
      RegField('auto_source', 'Se acordă automat pentru', type: RegType.select, options: optionsOf(autoSourceLabels), initial: r['auto_source']),
      RegField('is_major', 'Activitate de amploare', type: RegType.toggle, initial: r['is_major']), RegField('is_severe', 'Penalizare gravă', type: RegType.toggle, initial: r['is_severe']),
      RegField('notes', 'Note', initial: r['notes']),
    ], onSubmit: (v) async {
      if (v['points'] == null && (v['min_points'] == null || v['max_points'] == null || v['max_points'] < v['min_points'])) throw 'Scrie punctele sau un interval valid.';
      if (_rules.indexed.any((e) => e.$1 != index && e.$2['code'] == v['code'])) throw 'Codul există deja.';
      setState(() { if (index == null) { _rules.add(v); } else { _rules[index] = v; } });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.ruleset ?? const <String, dynamic>{}, e = asMap(s['eligibility']);
    return Scaffold(body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [RegCol([
      Row(children: [PaIconButton('back', label: 'Înapoi', onTap: () => Navigator.of(context).pop(false)), const SizedBox(width: 12), Expanded(child: Text('Barem', style: PaType.stitle))]),
      PaSectionHead('Reguli', action: 'Adaugă regulă', onAction: _rule),
      if (_rules.isNotEmpty) PaList(children: [for (final (i, r) in _rules.indexed) PaRow(title: '${r['code']} · ${r['name']}', sub: '${rulePoints(r)} / ${unitLabels[r['unit']] ?? ''}', onTap: () => _rule(i),
          trailing: PaIconButton('trash', small: true, flat: true, label: 'Șterge regula ${r['code']}', onTap: () => setState(() => _rules.removeAt(i))))]),
      RegForm(submit: 'Salvează', onDone: () => Navigator.of(context).pop(true), fields: [
        RegField('starts_on', 'Valabil din', type: RegType.date, required: true, initial: s['starts_on'] ?? todayIso()), RegField('ends_on', 'Valabil până la', type: RegType.date, initial: s['ends_on']),
        RegField('rounding', 'Rotunjire', type: RegType.select, required: true, options: optionsOf(roundingLabels), initial: s['rounding'] ?? 'half_up'),
        RegField('min_points', 'Punctaj minim pe semestru', type: RegType.decimal, initial: e['min_points']), RegField('min_major_activities', 'Activități de amploare', type: RegType.number, initial: e['min_major_activities']),
        RegField('dues_required', 'Cotizație la zi', type: RegType.toggle, initial: e['dues_required']), RegField('no_severe_penalties', 'Fără penalizări grave', type: RegType.toggle, initial: e['no_severe_penalties']),
      ], onSubmit: (v) async {
        if (_rules.isEmpty) throw 'Adaugă cel puțin o regulă.';
        final body = {
          'starts_on': v['starts_on'], 'ends_on': v['ends_on'], 'rounding': v['rounding'],
          'eligibility': {'min_points': ?v['min_points'], 'min_major_activities': ?v['min_major_activities'], 'dues_required': v['dues_required'], 'no_severe_penalties': v['no_severe_penalties']},
          'rules': [for (final r in _rules) {for (final k in _ruleKeys) if (r[k] != null) k: r[k]}],
        };
        final path = regPath(widget.access.orgId, 'score/rulesets');
        if (widget.saved) { await regApi.put<dynamic>('$path/${s['id']}', body); } else { await regApi.post<dynamic>(path, body); }
      }),
    ])])));
  }
}

// ── Meetings ────────────────────────────────────────────────────────────────

class Meetings extends StatelessWidget {
  const Meetings({super.key, required this.access, this.manage = false});
  final RegAccess access;
  final bool manage;
  String _path(Map<String, dynamic> m, [String p = '']) => regPath(access.orgId, 'meetings/${m['opportunity_id']}$p');
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'meetings')))['meetings']),
        builder: (context, rows, reload) => RegCol([
          if (rows.isEmpty) const PaEmpty(icon: 'calendar', title: 'Nicio ședință'),
          for (final m in rows) RegCard(
            title: str(m['title']), status: m['closed_at'] != null ? ('Pontaj închis', PaStTone.ok) : null,
            lines: ['${fmtDay(m['day'])}${truthy(m['is_assembly']) ? ' · Adunare Generală' : ''}${m['minutes'] != null ? ' · ${fmtMinutes(m['minutes'])}' : ''}', if (manage && m['present'] != null) '${m['present']} prezenți',
              if (!manage && m['attended'] != null) truthy(m['attended']) ? 'Prezent' : 'Absent',
              if (!manage && asMap(m['excuse']).isNotEmpty) 'Motivare: ${asMap(m['excuse'])['accepted'] == null ? 'în așteptare' : truthy(asMap(m['excuse'])['accepted']) ? 'acceptată' : 'respinsă'}'],
            actions: [
              if (manage) ...[
                RegAction('Prezență', () async { await showPaSheet<void>(context, title: 'Prezență', builder: (_) => MeetingAttendance(access: access, meeting: m)); await reload(); }),
                if (m['closed_at'] == null) ...[
                  RegAction('Detalii', () async {
                    if (await regForm(context, title: str(m['title']), fields: [RegField('is_assembly', 'Adunare Generală', type: RegType.toggle, initial: m['is_assembly']), RegField('minutes', 'Durata', type: RegType.minutes, initial: m['minutes'])],
                        onSubmit: (v) async => regApi.put<dynamic>(_path(m), {...v, 'minutes': toInt(v['minutes']) == 0 ? null : v['minutes']}))) { await reload(); }
                  }, icon: 'edit'),
                  RegAction('Închide pontajul', () async {
                    if (await confirmSheet(context, title: 'Închizi pontajul?', message: 'După închidere se calculează orele și, dacă regula e activă, penalizările.', confirm: 'Închide')) { await regApi.post<dynamic>(_path(m, '/close')); await reload(); }
                  }),
                ],
              ] else if (m['closed_at'] == null && m['attended'] != true && asMap(m['excuse']).isEmpty) RegAction('Motivează absența', () async {
                final r = await askReason(context, 'Motivează absența');
                if (r != null) { await regApi.post<dynamic>(_path(m, '/excuses'), {'reason': r}); toast('Motivarea a fost trimisă.', success: true); await reload(); }
              }),
            ],
          ),
        ]),
      );
}

class MeetingAttendance extends StatelessWidget {
  const MeetingAttendance({super.key, required this.access, required this.meeting});
  final RegAccess access;
  final Map<String, dynamic> meeting;
  String get _path => regPath(access.orgId, 'meetings/${meeting['opportunity_id']}');
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async {
          final r = asMap(await regApi.get(_path));
          return asList(r['attendance'] ?? r['attendees'] ?? r['people']);
        },
        builder: (context, rows, reload) => RegCol([
          for (final p in rows) RegCard(
            title: str(p['full_name']), status: truthy(p['present']) ? ('Prezent', PaStTone.ok) : truthy(p['excuse_accepted']) ? ('Motivat', PaStTone.info) : ('Absent', PaStTone.off),
            lines: [if (str(p['excuse_reason']).isNotEmpty) 'Motivare: ${p['excuse_reason']}'],
            actions: [if (str(p['excuse_reason']).isNotEmpty && p['excuse_accepted'] == null) for (final (label, ok) in [('Acceptă motivarea', true), ('Respinge motivarea', false)])
              RegAction(label, () async { await regApi.post<dynamic>('$_path/excuses/${p['person_id']}', {'accepted': ok}); await reload(); }, kind: ok ? PaBtnKind.em : PaBtnKind.red)],
          ),
        ]),
      );
}
