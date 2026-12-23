import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';
import '../../core/ui/motion.dart';
import '../../core/format.dart';
import '../../core/numbers.dart';
// Dues, the internal score and the meetings.

const unitLabels = {'hour': 'oră', 'participation': 'participare', 'project': 'proiect', 'workshop': 'workshop', 'month': 'lună', 'item': 'bucată'};
const autoSourceLabels = {'hours_event': 'Ore la eveniment', 'hours_task': 'Ore din task', 'hours_request': 'Ore din cerere', 'meeting_department': 'Ședință de departament', 'meeting_assembly': 'Adunare Generală', 'meeting_absence': 'Absență nemotivată'};
const roundingLabels = {'half_up': 'La cel mai apropiat', 'down': 'În jos', 'none': 'Fără'};
const eligibilityLabels = {'eligible': 'Eligibil', 'to_verify': 'De verificat', 'not_eligible': 'Neeligibil', 'new_member': 'Nou în echipă'};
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
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(label, style: PaType.hint), SelectableText(str(value), style: PaType.title.copyWith(color: Pa.ink))])),
        const SizedBox(width: 12),
        Semantics(label: 'Copiază: $label', child: PaButton('Copiază', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () async { await Clipboard.setData(ClipboardData(text: str(value))); toast('Copiat.', success: true); })),
      ]);

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path('me'))),
        builder: (context, d, reload) {
          if (asMap(d['plan']).isEmpty) return const RegCol(gap: 14, [RegHead('Cotizații'), PaNote('Nu este configurată o cotizație.', tone: PaNoteTone.blue)]);
          final status = str(d['status']);
          return RegCol(gap: 14, [
            const RegHead('Cotizații'),
            RegCard(
              title: '${asMap(d['plan'])['name']} · ${fmtBani(d['amount_bani'])}', status: (duesStatusLabels[status] ?? status, toneOf(status)),
              lines: ['${fmtDay(d['period_start'])} – ${fmtDay(d['period_end'])}'],
              actions: [
                if (str(d['payment_link']).startsWith('http')) RegAction('Plătește', () => openExternal(str(d['payment_link'])), kind: PaBtnKind.blue, icon: 'link'),
                if (status != 'up_to_date' && status != 'announced') RegAction('Am plătit', () async {
                  if (await regForm(context, title: 'Am plătit', done: null, submit: 'Trimite', fields: [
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
            if (asList(d['payments']).isNotEmpty) Text('Plățile mele', style: PaType.h3),
            if (asList(d['payments']).isNotEmpty) RegShowMore<Map<String, dynamic>>(items: asList(d['payments']), builder: (payments) => RegCol([for (final p in payments) RegCard(
              title: '${fmtBani(p['amount_bani'])} · ${duesMethodLabels[p['method']] ?? ''}', status: (paymentStatusLabels[p['status']] ?? '', toneOf(str(p['status']))), reason: str(p['reason']),
              lines: ['${fmtDay(p['period_start'])} – ${fmtDay(p['period_end'])}${p['paid_on'] != null ? ' · plătit ${fmtDay(p['paid_on'])}' : ''}'],
              actions: [
                if (p['status'] == 'announced') RegAction('Încarcă dovada', () async { if (await pickAndUpload(_path('me/payments/${p['id']}/proof'))) await reload(); }, icon: 'plus'),
                if (truthy(p['has_proof'])) RegAction('Dovada plății', () => openPrivateFile(context, _path('payments/${p['id']}/proof'), 'dovada-${p['id']}'), icon: 'eye'),
              ],
            )])),
          ]);
        },
      );
}

class OrgDues extends StatelessWidget {
  const OrgDues({super.key, required this.access});
  final RegAccess access;
  String _path(String p) => regPath(access.orgId, p);

  /// DuesPanels.tsx DuesPanel: the plan's form (a free contribution may have no amount; its own account or the one in Date).
  Future<bool> _plan(BuildContext context, Map<String, dynamic> p) {
    final dataIban = str(access.settings['iban']);
    bool free(Map<String, dynamic> v) => v['period'] == 'none';
    bool own(Map<String, dynamic> v) => v['iban_source'] == 'other';
    final amount = p.isEmpty || toInt(p['amount_bani']) == 0 ? null : p['amount_bani'];
    return regForm(context, title: 'Planul cotizației', fields: [
      RegField('name', 'Denumire', required: true, max: 100, initial: p['name']),
      RegField('period', 'Perioada', type: RegType.select, required: true, options: optionsOf(duesPeriodLabels), initial: p['period'] ?? 'semester',
          hint: 'Cât acoperă o plată: o lună, un semestru (oct–feb, mar–sep) sau un an universitar. „Fără perioadă”: fiecare dă când vrea și cât vrea; nimeni nu e restant.'),
      RegField('amount_bani', 'Suma (lei)', type: RegType.money, required: true, initial: amount, visible: (v) => !free(v)),
      RegField('suggested', 'Sumă sugerată (lei, opțional)', type: RegType.money, initial: amount, hint: 'Lasă gol dacă fiecare trimite cât vrea.', visible: free),
      RegField('due_day', 'Ziua scadenței', type: RegType.number, required: true, initial: p['due_day'] ?? 15, visible: (v) => !free(v),
          hint: 'Ziua din prima lună a perioadei până la care se plătește (de exemplu 15: semestrul din octombrie se plătește până pe 15 octombrie). Cu o săptămână înainte, voluntarii primesc o notificare; după ea, cine n-a plătit apare restant.'),
      RegField('iban_source', 'Contul în care se plătește', type: RegType.select, required: true,
          initial: p.isNotEmpty ? (str(p['iban']).isNotEmpty ? 'other' : 'data') : (dataIban.isNotEmpty ? 'data' : 'other'),
          options: [('data', dataIban.isNotEmpty ? 'IBAN-ul din Date ($dataIban)' : 'IBAN-ul din Date (încă necompletat)'), ('other', 'Alt IBAN')]),
      RegField('iban', 'IBAN', required: true, max: 42, initial: p['iban'], visible: own),
      RegField('bank_name', 'Banca', max: 100, initial: p['bank_name'], visible: own),
      RegField('beneficiary', 'Beneficiar (opțional)', max: 150, initial: p['beneficiary'], hint: 'Gol: numele organizației.', visible: own),
      RegField('payment_link', 'Link de plată', max: 500, initial: p['payment_link'], hint: 'Poate fi Revolut, PayPal, Stripe sau orice link de plată care începe cu https://.'),
      RegField('starts_on', 'Din data', type: RegType.date, required: true, initial: p['starts_on'] ?? todayIso()),
      RegField('cash_allowed', 'Se poate plăti și cash', type: RegType.toggle, initial: p['cash_allowed']),
      RegField('full_members_only', 'Doar membrii cu drepturi depline', type: RegType.toggle, initial: p['full_members_only']),
    ], onSubmit: (v) async {
      final isFree = free(v), other = own(v);
      int? bani(Object? x) {
        if (x == null) return null;
        if (toInt(x) <= 0) throw 'Suma (lei)';
        return toInt(x);
      }
      final dueDay = v['due_day'] == null ? 15 : toInt(v['due_day']);
      if (!isFree && (dueDay < 1 || dueDay > 28)) throw 'Ziua scadenței: între 1 și 28.';
      final link = str(v['payment_link']).trim();
      if (link.isNotEmpty && Uri.tryParse(link)?.hasScheme != true) throw 'Link de plată: scrie o adresă întreagă, care începe cu https://.';
      await regApi.put<dynamic>(_path('dues/plan'), {
        'name': v['name'], 'amount_bani': isFree ? bani(v['suggested']) : bani(v['amount_bani']), 'period': v['period'], 'due_day': isFree ? 15 : dueDay,
        'payment_link': link.isEmpty ? null : link, 'cash_allowed': v['cash_allowed'] == true, 'full_members_only': v['full_members_only'] == true, 'starts_on': v['starts_on'],
        'iban': other ? str(v['iban']) : null, 'bank_name': other && str(v['bank_name']).isNotEmpty ? v['bank_name'] : null,
        'beneficiary': other && str(v['beneficiary']).isNotEmpty ? v['beneficiary'] : null,
      });
    });
  }

  Future<bool> _record(BuildContext context, Map<String, dynamic> m, Map<String, dynamic> plan) {
    final free = plan['period'] == 'none';
    return regForm(context, title: 'Înregistrează plata: ${str(m['full_name'])}', fields: [
      // DuesPanels.tsx:114: a free contribution covers no period (it is the day it was paid).
      if (!free) const RegField('period_start', 'Din data', type: RegType.date, required: true),
      RegField('amount_bani', 'Suma (lei)', type: RegType.money, required: true, initial: toInt(plan['amount_bani']) == 0 ? null : plan['amount_bani']),
      RegField('method', 'Metoda', type: RegType.select, required: true, options: optionsOf(duesMethodLabels), initial: 'cash'),
      RegField('paid_on', 'Data plății', type: RegType.date, required: true, initial: todayIso()),
      const RegField('receipt_no', 'Număr chitanță', max: 50),
    ], onSubmit: (v) async {
      if (toInt(v['amount_bani']) <= 0) throw 'Suma (lei)';
      await regApi.post<dynamic>(_path('dues/payments'), {
        'person_id': m['person_id'], 'period_start': free ? v['paid_on'] : v['period_start'], 'amount_bani': v['amount_bani'], 'method': v['method'], 'paid_on': v['paid_on'],
        'receipt_no': ?v['receipt_no'],
      });
    });
  }

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path('dues'))),
        builder: (context, d, reload) {
          final plan = asMap(d['plan']), manage = access.has('dues_manage');
          return RegCol([
            RegHead('Cotizații', actions: [if (manage) RegAction('Planul cotizației', () async { if (await _plan(context, plan)) await reload(); }, kind: PaBtnKind.blue)]),
            if (plan.isEmpty) const RegEmpty('wallet', 'Cotizația nu e configurată', text: 'Stabilești suma, perioada și scadența; membrii văd apoi cât au de plătit și anunță plata aici.')
            // DuesPanels.tsx kpis: collected, then the amount (or „Oricât”) with the period.
            else RegCard(title: str(plan['name']), child: PaKpis(items: [
              (fmtBani(d['collected_bani']), 'Strâns pe perioadă'),
              (toInt(plan['amount_bani']) > 0 ? fmtBani(plan['amount_bani']) : 'Oricât', duesPeriodLabels[plan['period']] ?? ''),
            ])),
            if (asList(d['members']).isNotEmpty) RegShowMore<Map<String, dynamic>>(items: asList(d['members']), builder: (members) => RegCol([
              for (final m in members) _member(context, m, plan, manage, reload),
            ])),
          ]);
        },
      );

  Widget _member(BuildContext context, Map<String, dynamic> m, Map<String, dynamic> plan, bool manage, Future<void> Function() reload) {
    final payment = asMap(m['payment']);
    final announced = m['status'] == 'announced';
    return RegCard(
      title: str(m['full_name']), status: (duesStatusLabels[m['status']] ?? '', toneOf(str(m['status']))),
      lines: [
        if (m['covered_until'] != null) 'Acoperit până la ${fmtDay(m['covered_until'])}',
        // What the member said they sent: decided at a glance.
        if (payment.isNotEmpty && announced)
          [fmtBani(payment['amount_bani']), duesMethodLabels[payment['method']] ?? '', if (payment['paid_on'] != null) fmtDay(payment['paid_on'])].where((e) => e.isNotEmpty).join(' · '),
      ],
      actions: [
        if (manage && m['payment_id'] != null && announced) ...[
          RegAction('Confirmă', () async { await regApi.post<dynamic>(_path('dues/payments/${m['payment_id']}/decision'), {'confirm': true}); toast('Gata.', success: true); await reload(); }, kind: PaBtnKind.em),
          RegAction('Nu am găsit plata', () async { final r = await askReason(context, 'Nu am găsit plata', max: 500); if (r != null) { await regApi.post<dynamic>(_path('dues/payments/${m['payment_id']}/decision'), {'confirm': false, 'reason': r}); toast('Gata.', success: true); await reload(); } }, kind: PaBtnKind.red),
          if (truthy(payment['has_proof'])) RegAction('Dovada plății', () => openPrivateFile(context, _path('dues/payments/${m['payment_id']}/proof'), 'dovada-${m['payment_id']}'), icon: 'eye'),
        ] else if (manage && plan.isNotEmpty && m['status'] != 'up_to_date')
          RegAction('Înregistrează plata', () async { if (await _record(context, m, plan)) await reload(); }),
      ],
      child: payment.isNotEmpty && announced && !truthy(payment['has_proof'])
          ? const PaNote('Nu a trimis dovada plății. Verifică în cont sau cere-i dovada înainte să confirmi.', tone: PaNoteTone.amber) : null,
    );
  }
}

// ── Score ───────────────────────────────────────────────────────────────────

class SemesterPicker extends StatelessWidget {
  const SemesterPicker({super.key, required this.value, required this.onChanged, this.label = true});
  /// false: a section's action (ScorePanels.tsx `picker`, `.ctl` with only an aria-label), the control alone.
  final bool label;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) {
    final items = [semesterOf(bucharest(DateTime.now()))];
    for (var i = 0; i < 5; i++) { items.add(previousSemester(items.last)); }
    if (!label) return CustomSelect(value: value, placeholder: 'Semestrul', field: true, options: [for (final s in items) (s, semesterLabel(s))], onChanged: onChanged);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Semestrul', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
      const SizedBox(height: 6),
      CustomSelect(value: value, placeholder: 'Semestrul', size: 'lg', options: [for (final s in items) (s, semesterLabel(s))], onChanged: onChanged),
    ]);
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
  String _semester = semesterOf(bucharest(DateTime.now()));
  static const _levels = {'very_active': 'Foarte activ', 'active': 'Activ', 'low': 'Minim implicat', 'inactive': 'Inactiv', 'new': 'Abia a intrat'};
  bool _history = false;

  // ScorePanels.tsx MyScorePanel: "Implicarea mea", the level against the organization's thresholds this semester.
  @override
  Widget build(BuildContext context) {
    final semesters = [semesterOf(bucharest(DateTime.now()))];
    for (var i = 0; i < 5; i++) { semesters.add(previousSemester(semesters.last)); }
    return RegCol(gap: 14, [
      RegHead('Implicarea mea', actions: [
        SizedBox(width: 150, child: CustomSelect(value: _semester, placeholder: 'Semestrul', size: 'sm',
            options: [for (final s in semesters) (s, semesterLabel(s))], onChanged: (v) => setState(() => _semester = v))),
      ]),
      RegLoad<Map<String, dynamic>>(
        key: ValueKey('score-${widget.access.orgId}-$_semester'),
        load: () async => asMap(await regApi.get(regPath(widget.access.orgId, 'score/me'), {'semester': _semester})),
        builder: (context, p, reload) {
          final points = p['measure'] == 'points';
          String amount(dynamic n) { final v = toDouble(n); final t = v == v.roundToDouble() ? '${v.round()}' : '$v'; return points ? '$t puncte' : '$t h'; }
          final total = toDouble(points ? p['points'] : p['hours']);
          final next = asMap(p['next']), minimum = asMap(p['minimum']);
          final pct = next.isNotEmpty ? (100 * total / (toDouble(next['at']) < 1 ? 1 : toDouble(next['at']))).round().clamp(0, 100) : 100;
          final level = str(p['level']);
          final tone = level == 'very_active' || level == 'active' ? PaStTone.ok : level == 'low' ? PaStTone.info : PaStTone.off;
          final minimumApart = toDouble(minimum['missing']) > 0 && (next.isEmpty || toDouble(next['at']) != toDouble(minimum['at']));
          final history = asList(p['entries']);
          final sub = PaType.text(14, color: Pa.muted, height: 1.5);
          return RegCol(gap: 16, [
            PaCard(pad: true, child: RegCol(gap: 12, [
              Row(children: [
                PaStatus(_levels[level] ?? level, tone: tone),
                const Spacer(),
                if (next.isNotEmpty) Text(_levels[next['level']] ?? str(next['level']), style: sub),
              ]),
              PaFill(pct / 100, thin: true, track: Pa.b100),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: AnimatedNumberText(next.isNotEmpty ? 'Încă ${amount(next['missing'])} până la ${_levels[next['level']] ?? next['level']}.' : 'Ești la cel mai înalt nivel.',
                    style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink, height: 1.5))),
                const SizedBox(width: 10),
                // `.mono`: 11px Geist Mono, uppercase, .08em, soft.
                AnimatedNumberText((next.isNotEmpty ? '${amount(total)} din ${amount(next['at'])}' : amount(total)).toUpperCase(),
                    style: PaType.monoLabel(size: 11, color: Pa.soft, weight: FontWeight.w500, height: 1.5).copyWith(letterSpacing: .88)),
              ]),
              if (minimumApart) AnimatedNumberText('Mai ai ${amount(minimum['missing'])} până la minim (${amount(minimum['at'])}).', style: sub),
              if (widget.access.setting('scoring_enabled') && !points) AnimatedNumberText('Ai și ${fmtPoints(p['points'])} puncte.', style: sub),
              if (points) AnimatedNumberText('Ai și ${fmtPoints(p['hours'])} h lucrate.', style: sub),
            ])),
            if (asMap(p['eligibility']).isNotEmpty) PaCard(pad: true, child: Eligibility(asMap(p['eligibility']))),
            if (history.isNotEmpty) PaCard(pad: true, child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              PaPressable(onTap: () => setState(() => _history = !_history), child: SizedBox(height: 56, child: Row(children: [
                Expanded(child: AnimatedNumberText('Punctele primite (${history.length})', style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink))),
                MorphChevron(open: _history, child: const PaIcon('down', size: 20, color: Pa.ink)),
              ]))),
              if (_history) ...[
                const SizedBox(height: 12),
                RegCol([for (final e in history) EntryCard(entry: e, actions: [
                  if (e['contest_status'] == null && (e['kind'] == 'penalty' || toDouble(e['points']) < 0)) RegAction('Contestă', () async {
                    final r = await askReason(context, 'Contestă');
                    if (r != null) { await regApi.post<dynamic>(regPath(widget.access.orgId, 'score/entries/${e['id']}/contest'), {'reason': r}); toast('Contestația a fost trimisă.', success: true); await reload(); }
                  }),
                ])]),
              ],
            ]))),
            Text('Cum te vede organizația, după pragurile ei, în semestrul acesta. Nu apare public.', style: PaType.hint),
          ]);
        },
      ),
    ]);
  }
}

class Eligibility extends StatelessWidget {
  const Eligibility(this.data, {super.key});
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) => PaNote(null, tone: data['status'] == 'eligible' ? PaNoteTone.em : data['status'] == 'to_verify' ? PaNoteTone.blue : PaNoteTone.amber, child: RegCol(gap: 4, [
        Text(eligibilityLabels[data['status']] ?? '', style: PaType.text(14, weight: FontWeight.w700)),
        for (final c in asList(data['automatic'])) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 2), child: PaIcon(truthy(c['ok']) ? 'check' : 'close', size: 14, color: truthy(c['ok']) ? Pa.e700 : Pa.danger)),
          const SizedBox(width: 6),
          Expanded(child: Text('${c['label']}${c['value'] != null && c['needed'] != null ? ': ${fmtPoints(c['value'])} / ${fmtPoints(c['needed'])}' : ''}')),
        ]),
      ]));
}

class OrgScore extends StatefulWidget {
  const OrgScore({super.key, required this.access});
  final RegAccess access;
  @override
  State<OrgScore> createState() => _OrgScoreState();
}

class _OrgScoreState extends State<OrgScore> {
  String _semester = semesterOf(bucharest(DateTime.now()));
  /// A decision on a contest or a score changes the summary: it is read again.
  int _revision = 0;
  /// The organization account sees its volunteers first, and how it measures them on a tab of its own.
  String _view = 'people';
  void _changed() { if (mounted) setState(() => _revision++); }

  @override
  Widget build(BuildContext context) {
    final a = widget.access;
    final manage = a.unrestricted('scoring_manage');
    // Measured in hours there is no points scale, but the semester's hours and the full-member criteria are still there.
    final scoring = a.setting('scoring_enabled');
    final people = RegCol(gap: 14, [
      Row(children: [
        Expanded(child: Text('Voluntarii activi', style: PaType.h3)),
        const SizedBox(width: 12),
        SizedBox(width: 150, child: SemesterPicker(label: false, value: _semester, onChanged: (v) => setState(() => _semester = v))),
      ]),
      Text('Toți voluntarii activi, cu orele sau punctele din semestrul ales.', style: PaType.hint),
      RegLoad<Map<String, dynamic>>(
        key: const ValueKey('summary'),
        reloadKey: '$_semester-$_revision',
        load: () async => asMap(await regApi.get(regPath(a.orgId, 'score/summary'), {'semester': _semester})),
        builder: (context, d, reload) {
          String amount(Object? n) { final v = toDouble(n); final t = v == v.roundToDouble() ? '${v.round()}' : '$v'; return d['measure'] == 'points' ? '$t puncte' : '$t h'; }
          return RegCol([
            if (asList(d['people']).isEmpty) const RegNone(),
            // `.cardgrid.lg` of `article.card.pad.stack`: lines in the register's pane.
            if (asList(d['people']).isNotEmpty) RegCards([for (final p in asList(d['people'])) RegBox(key: ValueKey(p['person_id']), children: [
              Row(children: [
                Expanded(child: Text(str(p['full_name']), style: PaType.title.copyWith(color: Pa.ink))),
                const SizedBox(width: 10),
                PaStatus(amount(p['total'])),
              ]),
              if (scoring) Text([for (final c in asMap(p['by_category']).entries) '${c.key}: ${fmtPoints(c.value)}', if (toDouble(p['penalties']) != 0) 'Penalizări: ${fmtPoints(p['penalties'])}'].join(' · '), style: PaType.sub),
              _Eligibility(person: p),
              Align(alignment: Alignment.centerLeft, child: PaButton('Deschide', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () async {
                await showPaSheet<void>(context, title: str(p['full_name']), builder: (_) => PersonScore(access: a, person: p, semester: _semester));
                await reload();
              })),
            ])]),
          ]);
        },
      ),
      if (manage && scoring) ...[
        OpenContests(access: a, onChanged: _changed),
        ScoreReviews(access: a, onChanged: _changed),
        _Advanced(child: OrgRulesets(access: a, onChanged: _changed)),
      ],
    ]);
    // RegistryHub.tsx: the pane is `stack lg` with `gap: 20` between a panel's top-level parts.
    return RegCol(gap: 20, [
      if (a.isOrg) PaSegmented(items: const ['Voluntarii', 'Cum măsurați'], index: _view == 'people' ? 0 : 1, onChanged: (i) => setState(() => _view = i == 0 ? 'people' : 'rules')),
      // Rule 9: the second view comes in from the right, going back from the left.
      DirectionalSwitcher(index: a.isOrg && _view == 'rules' ? 1 : 0, child: a.isOrg && _view == 'rules' ? SimpleScoring(access: a, onSaved: _changed) : people),
    ]);
  }
}

/// Eligibility.tsx: the full-member check of a volunteer, with what it is made of.
class _Eligibility extends StatelessWidget {
  const _Eligibility({required this.person});
  final Map<String, dynamic> person;
  @override
  Widget build(BuildContext context) {
    final e = asMap(person['eligibility']);
    final status = str(e['status']);
    return RegCol(gap: 4, [
      Wrap(spacing: 6, runSpacing: 6, children: [
        PaStatus(eligibilityLabels[status] ?? status, tone: toneOf(status == 'new_member' ? 'new' : status == 'eligible' ? 'ok' : status == 'not_eligible' ? 'bad' : 'warn')),
        if (truthy(asMap(person['decision'])['full_member'])) const PaStatus('Membru cu drepturi depline', tone: PaStTone.ok),
      ]),
      if (status == 'new_member') Text('A intrat după ultimul semestru încheiat: minimul se verifică la sfârșitul semestrului acesta.', style: PaType.sub),
      for (final x in asList(e['automatic'])) Text('${truthy(x['ok']) ? '✓' : '✗'} ${x['label']}: ${str(x['value'], '—')} / ${str(x['needed'], '—')}', style: PaType.sub),
    ]);
  }
}

/// `<details>` "Avansat: barem detaliat": the detailed rule sets, for special rules only.
class _Advanced extends StatefulWidget {
  const _Advanced({required this.child});
  final Widget child;
  @override
  State<_Advanced> createState() => _AdvancedState();
}

class _AdvancedState extends State<_Advanced> {
  bool _open = false;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, child: RegCol(gap: 8, [
        Semantics(expanded: _open, child: PaPressable(
          onTap: () => setState(() => _open = !_open),
          semanticLabel: 'Avansat: barem detaliat',
          child: Row(children: [
            Expanded(child: Text('Avansat: barem detaliat', style: PaType.title.copyWith(color: Pa.ink))),
            MorphChevron(open: _open, child: const PaIcon('down', size: 18, color: Pa.ink)),
          ]),
        )),
        ExpandableSection(open: _open, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Pentru reguli speciale (proiecte, roluri, penalizări cu interval). Nu e nevoie de el dacă folosiți formularul de mai sus.', style: PaType.hint),
          widget.child,
        ])),
      ]));
}

/// ScorePanels.tsx SimpleScoring: the one form an organization needs, hours or points. In hours it writes from how
/// many hours each level starts; in points, also how many points one hour or one meeting gives.
class SimpleScoring extends StatefulWidget {
  const SimpleScoring({super.key, required this.access, this.onSaved});
  final RegAccess access;
  final VoidCallback? onSaved;
  @override
  State<SimpleScoring> createState() => _SimpleScoringState();
}

class _SimpleScoringState extends State<SimpleScoring> {
  static const _keys = ['hours_event', 'hours_work', 'meeting_assembly', 'meeting_absence'];
  static const _keyLabels = {'hours_event': 'O oră la un eveniment', 'hours_work': 'O oră de muncă (task sau ore declarate)', 'meeting_assembly': 'O Adunare Generală', 'meeting_absence': 'O absență nemotivată (se scade)'};
  static const _keyHints = {
    'hours_work': 'Task = o sarcină dată de un lider, validată când e gata. Ore declarate = voluntarul scrie singur ce a lucrat (de ex. a stat la un stand), iar un lider le aprobă. Contează la fel.',
    'meeting_assembly': 'O ședință marcată „Adunare Generală” la Activitate → Ședințe.',
  };
  static const _levelLabels = ['Minim implicat de la', 'Activ de la', 'Foarte activ de la'];
  String get _path => regPath(widget.access.orgId, 'score/simple');
  Map<String, dynamic>? _data;
  Object? _error;
  String _measure = 'hours';
  final Map<String, List<TextEditingController>> _levels = {'hours': [], 'points': []};
  final Map<String, TextEditingController> _points = {};
  String? _from;
  bool _busy = false;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() { for (final c in [..._levels.values.expand((x) => x), ..._points.values]) { c.dispose(); } super.dispose(); }

  Future<void> _load() async {
    try {
      final d = asMap(await regApi.get(_path));
      if (!mounted) return;
      setState(() {
        _data = d; _error = null;
        _measure = str(d['measure'], 'hours');
        for (final m in ['hours', 'points']) {
          final values = asMap(d['levels'])[m] is List ? (asMap(d['levels'])[m] as List) : const [];
          _levels[m] = [for (var i = 0; i < 3; i++) TextEditingController(text: i < values.length ? '${values[i]}' : '')];
        }
        for (final k in _keys) { _points[k] = TextEditingController(text: '${asMap(d['points'])[k] ?? 0}'); }
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      final body = _measure == 'hours'
          ? {'measure': _measure, 'levels': [for (final c in _levels['hours']!) num.tryParse(c.text.replaceAll(',', '.')) ?? 0]}
          : {'measure': _measure, 'levels': [for (final c in _levels['points']!) num.tryParse(c.text.replaceAll(',', '.')) ?? 0],
              'points': {for (final k in _keys) k: parseNumber(_points[k]!.text) ?? 0}};
      final r = asMap(await regApi.put<dynamic>(_path, body));
      toast('Salvat.', success: true);
      if (mounted) setState(() => _from = asMap(r['published'])['starts_on']?.toString());
      await _load();
      widget.onSaved?.call();
    } catch (e) {
      toast(regError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (_error != null && d == null) return PaError(message: regError(_error!), onRetry: _load);
    if (d == null) return const PaSkeleton(height: 240);
    String word(String m) => m == 'hours' ? 'După ore' : 'După puncte';
    final unit = _measure == 'hours' ? 'ore' : 'puncte';
    Widget number(TextEditingController c, {String? hint}) => PaTextField(controller: c, keyboard: const TextInputType.numberWithOptions(decimal: true), hint: hint);
    return PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 14, [
      RegCol(gap: 4, [
        Text('Cum măsurați implicarea voluntarilor', style: PaType.h3),
        Text('Alegeți una. Calculele se fac singure din ce se confirmă în registru (evenimente, ședințe, taskuri, ore).', style: PaType.sub),
      ]),
      PaSegmented(items: const ['După ore', 'După puncte'], index: _measure == 'hours' ? 0 : 1, onChanged: (i) => setState(() => _measure = i == 0 ? 'hours' : 'points')),
      // The choice applies only once saved: say what is in force, and when the choice differs from it.
      _measure == d['measure']
          ? PaNote('Acum măsurați ${word(str(d['measure'])).toLowerCase()}.')
          : PaNote('Ați ales ${word(_measure).toLowerCase()}, dar nu e salvat. Apăsați „Salvează” ca să se aplice.', tone: PaNoteTone.amber),
      Text(_measure == 'hours' ? 'Se adună orele confirmate în semestru. Voi spuneți doar de la câte ore e cineva Activ, Foarte activ etc.'
          : 'Voi spuneți câte puncte dă fiecare lucru; punctele se adună singure în semestru.', style: PaType.hint),
      ExpandableSection(open: _measure == 'points', child: RegCol(gap: 8, [
        Text('Câte puncte dă', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
        for (final k in _keys) RegCol(gap: 4, [
          Text(_keyLabels[k]!, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
          number(_points[k]!),
          if (_keyHints[k] != null) Text(_keyHints[k]!, style: PaType.hint),
        ]),
        Text('Puneți 0 la ce nu punctați. Liderii pot da și puncte de mână, cu motiv, din fișa fiecărui voluntar.', style: PaType.hint),
      ])),
      RegCol(gap: 8, [
        Text('Nivelurile', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
        for (var i = 0; i < 3; i++) RegCol(gap: 4, [
          Text(_levelLabels[i], style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
          Row(children: [Expanded(child: number(_levels[_measure]![i])), const SizedBox(width: 8), Text(unit, style: PaType.hint)]),
        ]),
        Text('Sub primul prag, voluntarul e Inactiv. Cine a intrat de mai puțin de 30 de zile apare „Abia a intrat”. Se numără pe semestru (1 oct – sfârșitul lui feb, 1 mar – 30 sep).', style: PaType.hint),
        Text('Membru cu drepturi depline: se cere măcar „Minim implicat” în ultimul semestru încheiat, apoi decizia voastră.', style: PaType.hint),
      ]),
      if (_from != null) PaNote('Punctele noi se aplică de la ${fmtDay(_from)}.'),
      Align(alignment: Alignment.centerLeft, child: PaButton('Salvează', onTap: _busy ? null : _save)),
    ]));
  }
}

/// Every open contest of the organization in one place, answered without opening each member. Nothing when there is none.
class OpenContests extends StatelessWidget {
  const OpenContests({super.key, required this.access, this.onChanged});
  final RegAccess access;
  final VoidCallback? onChanged;
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'score/contests')))['entries']),
        builder: (context, rows, reload) => rows.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 20), child: RegCol(gap: 14, [
          const RegHead('Contestații deschise'),
          for (final e in rows) RegCol(gap: 4, [
            Text(str(e['person_name']), style: PaType.title),
            EntryCard(entry: e, actions: [
              RegAction('Răspunde contestației', () async {
                if (await regForm(context, title: 'Răspunde contestației', submit: 'Trimite', note: str(e['contest_reason']), fields: const [RegField('accept', 'Accept contestația', type: RegType.toggle), RegField('answer', 'Răspuns', type: RegType.multiline, required: true)],
                    onSubmit: (v) async => regApi.post<dynamic>(regPath(access.orgId, 'score/entries/${e['id']}/contest-answer'), v))) { await reload(); onChanged?.call(); }
              }, kind: PaBtnKind.blue),
            ]),
          ]),
        ])),
      );
}

class ScoreReviews extends StatelessWidget {
  const ScoreReviews({super.key, required this.access, this.onChanged});
  final RegAccess access;
  final VoidCallback? onChanged;
  @override
  Widget build(BuildContext context) {
    final path = regPath(access.orgId, 'score/reviews');
    return RegCol(gap: 14, [
      const RegHead('Punctaje de aprobat'),
      RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(path))['reviews']),
        builder: (context, rows, reload) => RegCol([
          if (rows.isEmpty) const RegNone(),
          for (final row in rows) RegCard(
            title: '${row['person_name']} · ${fmtPoints(row['points'])}',
            lines: [str(row['rule_name']), fmtDay(row['occurred_on']), str(row['reason'])],
            actions: [for (final approve in [true, false]) RegAction(approve ? 'Aprobă' : 'Respinge', () async {
              final reason = await askReason(context, approve ? 'Aprobă punctajul' : 'Respinge punctajul');
              if (reason == null) return;
              await regApi.post<dynamic>('$path/${row['id']}/decision', {'approve': approve, 'reason': reason});
              await reload();
              onChanged?.call();
            }, kind: approve ? PaBtnKind.em : PaBtnKind.red)],
          ),
        ]),
      ),
    ]);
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
    final rules = [for (final s in sets) ...asList(s['rules']).where((r) => access.isOrg || r['approver'] != 'organization')];
    if (!context.mounted) return false;
    if (rules.isEmpty) { toast('Publică întâi un barem.', error: true); return false; }
    Map<String, dynamic> rule(Map<String, dynamic> v) => rules.where((r) => '${r['id']}' == v['rule_id']).firstOrNull ?? const {};
    return regForm(context, title: 'Adaugă puncte', fields: [
      RegField('rule_id', 'Regula', type: RegType.select, required: true, options: [for (final r in rules) ('${r['id']}', '${r['name']}${r['kind'] == 'penalty' ? ' (penalizare)' : ''}')]),
      const RegField('quantity', 'Cantitate', type: RegType.decimal, required: true, initial: 1),
      RegField('points', 'Puncte pe unitate (interval)', type: RegType.decimal, required: true, visible: (v) => v['rule_id'] != null && rule(v)['points'] == null),
      RegField('occurred_on', 'Data', type: RegType.date, required: true, initial: todayIso()),
      const RegField('reason', 'Motivul', type: RegType.multiline, required: true, max: 1000),
    ], onSubmit: (v) async => regApi.post<dynamic>(_path('entries'), {...v, 'rule_id': toInt(v['rule_id']), 'person_id': person['person_id']}..removeWhere((_, x) => x == null)));
  }

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(_path('entries'), {'person_id': person['person_id'], 'semester': semester}))['entries']),
        builder: (context, rows, reload) => RegCol([
          Eligibility(asMap(person['eligibility'])),
          if (access.has('scoring_manage')) RegActions([
            RegAction('Adaugă puncte', () async { if (await _add(context)) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
            if (access.unrestricted('scoring_manage')) RegAction('Decizie statut', () async {
              if (await regForm(context, title: 'Decizie statut', done: null, note: 'Statutul îl stabilește organizația, după vot.', fields: [
                RegField('full_member', 'Membru cu drepturi depline', type: RegType.toggle, initial: asMap(person['decision'])['full_member']),
                RegField('decided_on', 'Data hotărârii', type: RegType.date, required: true, initial: todayIso()), const RegField('notes', 'Note', type: RegType.multiline),
              ], onSubmit: (v) async => regApi.post<dynamic>(_path('decisions'), {...v, 'person_id': person['person_id'], 'semester': semester}))) { toast('Decizia a fost salvată.', success: true); }
            }),
          ]),
          if (rows.isEmpty) Text('Nicio intrare.', style: PaType.sub),
          for (final e in rows) EntryCard(entry: e, actions: [
            if (e['contest_status'] == 'open' && access.unrestricted('scoring_manage')) RegAction('Răspunde contestației', () async {
              if (await regForm(context, title: 'Răspunde contestației', submit: 'Trimite', note: str(e['contest_reason']), fields: const [RegField('accept', 'Accept contestația', type: RegType.toggle), RegField('answer', 'Răspuns', type: RegType.multiline, required: true)],
                  onSubmit: (v) async => regApi.post<dynamic>(_path('entries/${e['id']}/contest-answer'), v))) { await reload(); }
            }),
          ]),
        ]),
      );
}

class OrgRulesets extends StatelessWidget {
  const OrgRulesets({super.key, required this.access, this.onChanged});
  final RegAccess access;
  final VoidCallback? onChanged;
  String _path(String p) => regPath(access.orgId, 'score/$p');
  Future<bool> _edit(BuildContext context, {Map<String, dynamic>? ruleset, bool saved = false}) async =>
      await Navigator.of(context, rootNavigator: true).push<bool>(MaterialPageRoute(builder: (_) => RulesetEditor(access: access, ruleset: ruleset, saved: saved))) == true;

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(_path('rulesets')))['rulesets']),
        builder: (context, rows, reload) {
          final manage = access.has('scoring_manage');
          return RegCol(gap: 14, [
            RegHead('Bareme', actions: [if (manage) ...[
              RegAction('Pornește de la exemplu', () async {
                final r = asMap(await regApi.get(_path('presets')));
                final list = asList(r['presets']);
                final preset = list.isNotEmpty ? list.first : asMap(r['preset']).isNotEmpty ? asMap(r['preset']) : r;
                if (context.mounted && await _edit(context, ruleset: asMap(preset['ruleset']).isNotEmpty ? asMap(preset['ruleset']) : preset)) await reload();
              }),
              RegAction('Barem nou', () async { if (await _edit(context)) await reload(); }, kind: PaBtnKind.blue),
            ]]),
            if (rows.isEmpty) const RegNone(),
            for (final s in rows) RegCard(
              title: 'Versiunea ${s['version']}', status: (templateStatusLabels[s['status']] ?? '', toneOf(str(s['status']))),
              lines: ['${fmtDay(s['starts_on'])} – ${s['ends_on'] == null ? 'nedeterminat' : fmtDay(s['ends_on'])} · rotunjire: ${roundingLabels[s['rounding']] ?? ''}'],
              actions: [if (manage && s['status'] == 'draft') ...[
                RegAction('Editează', () async { if (await _edit(context, ruleset: s, saved: true)) await reload(); }, icon: 'edit'),
                RegAction('Publică baremul', () async {
                  if (await confirmSheet(context, title: 'Publici baremul?', message: 'O versiune publicată nu se mai modifică.', confirm: 'Publică')) { await regApi.post<dynamic>(_path('rulesets/${s['id']}/publish')); await reload(); onChanged?.call(); }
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
  late final _undo = UndoableDelete<String>()..addListener(() { if (mounted) setState(() {}); });
  late final List<Map<String, dynamic>> _rules = asList(widget.ruleset?['rules']);
  static const _ruleKeys = ['code', 'name', 'category', 'kind', 'unit', 'points', 'min_points', 'max_points', 'auto_source', 'approver', 'cumulation', 'is_major', 'is_severe', 'notes'];

  @override
  void dispose() { _undo.dispose(); super.dispose(); }

  Future<void> _rule([int? index]) async {
    final r = index == null ? const <String, dynamic>{} : _rules[index];
    await regForm(context, title: index == null ? 'Adaugă regulă' : 'Regula', fields: [
      RegField('code', 'Cod', required: true, max: 30, initial: r['code']), RegField('name', 'Denumire', required: true, max: 200, initial: r['name']), RegField('category', 'Categorie', required: true, max: 10, initial: r['category'] ?? 'PA'),
      RegField('kind', 'Fel', type: RegType.select, required: true, options: optionsOf(scoreKindLabels), initial: r['kind'] ?? 'award'),
      RegField('unit', 'Unitate', type: RegType.select, required: true, options: optionsOf(unitLabels), initial: r['unit'] ?? 'participation'),
      RegField('points', 'Puncte (fix)', type: RegType.decimal, initial: r['points'], hint: 'Lasă gol pentru un interval.'),
      RegField('min_points', 'Minim', type: RegType.decimal, initial: r['min_points'], visible: (v) => v['points'] == null), RegField('max_points', 'Maxim', type: RegType.decimal, initial: r['max_points'], visible: (v) => v['points'] == null),
      RegField('approver', 'Aprobator', type: RegType.select, required: true, options: optionsOf(approverLabels), initial: r['approver'] ?? 'source'),
      RegField('cumulation', 'Cumul', type: RegType.select, required: true, options: optionsOf(cumulationLabels), initial: r['cumulation'] ?? 'repeatable'),
      RegField('auto_source', 'Se acordă automat pentru', type: RegType.select, options: optionsOf(autoSourceLabels), initial: r['auto_source']),
      RegField('is_major', 'Activitate de amploare', type: RegType.toggle, initial: r['is_major']), RegField('is_severe', 'Penalizare gravă', type: RegType.toggle, initial: r['is_severe']),
      RegField('notes', 'Note', max: 1000, initial: r['notes']),
    ], onSubmit: (v) async {
      if (v['points'] == null && (v['min_points'] == null || v['max_points'] == null || v['max_points'] < v['min_points'])) throw 'Scrie punctele sau un interval valid.';
      if (_rules.indexed.any((e) => e.$1 != index && e.$2['code'] == v['code'])) throw 'Codul există deja.';
      if (mounted) setState(() { if (index == null) { _rules.add(v); } else { _rules[index] = v; } });
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.ruleset ?? const <String, dynamic>{}, e = asMap(s['eligibility']);
    final visibleRules = _undo.visible(_rules, (r) => str(r['code']));
    return Scaffold(body: SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [RegCol([
      Row(children: [PaIconButton('back', label: 'Înapoi', onTap: () => Navigator.of(context).pop(false)), const SizedBox(width: 12), Expanded(child: Text('Barem', style: PaType.stitle))]),
      PaSectionHead('Reguli', action: 'Adaugă regulă', onAction: _rule),
      if (visibleRules.isNotEmpty) PaCard(child: AnimatedReorderList<Map<String, dynamic>>(
        items: visibleRules,
        keyOf: (r) => str(r['code']),
        separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
        itemBuilder: (_, r) {
          final code = str(r['code']);
          return PaRow(
            title: '$code · ${r['name']}',
            sub: '${rulePoints(r)} / ${unitLabels[r['unit']] ?? ''}',
            onTap: () {
              final idx = _rules.indexWhere((x) => str(x['code']) == code);
              if (idx >= 0) _rule(idx);
            },
            trailing: PaIconButton('trash', small: true, flat: true, label: 'Șterge regula $code', onTap: () => _undo.remove(
              context,
              code,
              message: 'Regula $code a fost ștearsă.',
              commit: () async { if (mounted) setState(() => _rules.removeWhere((x) => str(x['code']) == code)); },
            )),
          );
        },
      )),
      RegForm(submit: 'Salvează', onDone: () => Navigator.of(context).pop(true), fields: [
        RegField('starts_on', 'Valabil din', type: RegType.date, required: true, initial: s['starts_on'] ?? todayIso()), RegField('ends_on', 'Valabil până la', type: RegType.date, initial: s['ends_on']),
        RegField('rounding', 'Rotunjire', type: RegType.select, required: true, options: optionsOf(roundingLabels), initial: s['rounding'] ?? 'half_up'),
        RegField('min_points', 'Punctaj minim pe semestru', type: RegType.decimal, initial: e['min_points']), RegField('min_major_activities', 'Activități de amploare', type: RegType.number, initial: e['min_major_activities']),
        RegField('dues_required', 'Cotizație la zi', type: RegType.toggle, initial: e['dues_required']), RegField('no_severe_penalties', 'Fără penalizări grave', type: RegType.toggle, initial: e['no_severe_penalties']),
      ], onSubmit: (v) async {
        final active = _undo.visible(_rules, (r) => str(r['code']));
        if (active.isEmpty) throw 'Adaugă cel puțin o regulă.';
        final body = {
          'starts_on': v['starts_on'], 'ends_on': v['ends_on'], 'rounding': v['rounding'],
          'eligibility': {'min_points': ?v['min_points'], 'min_major_activities': ?v['min_major_activities'], 'dues_required': v['dues_required'], 'no_severe_penalties': v['no_severe_penalties']},
          'rules': [for (final r in active) {for (final k in _ruleKeys) if (r[k] != null) k: r[k]}],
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
        builder: (context, rows, reload) => RegCol(gap: 14, [
          if (manage) RegHead('Ședințe', actions: [if (access.isOrg) PaButton('Ședință nouă', icon: 'plus', iconSize: 16, size: PaBtnSize.sm, onTap: () => context.push('/organization/opportunities?new=sedinta'))]),
          if (rows.isEmpty) RegEmpty('calendar', 'Nicio ședință încă', text: manage
              ? 'O ședință se creează ca eveniment de tip „Ședință”: o văd doar membrii activi, prezența se ia cu codul QR, iar după ce o închizi aici orele intră în jurnal.'
              : 'Ședințele organizației apar aici. Prezența se ia cu codul QR; dacă lipsești, poți trimite o motivare.'),
          // ScorePanels.tsx MeetingsPanel: how meetings work, then one card with a line for each.
          if (rows.isNotEmpty && manage) Text('Ședințele se creează din „Publică” → Ședință. Aici iei prezența, motivezi absențele și închizi pontajul.', style: PaType.hint),
          // ShowMore: 20 at a time.
          if (rows.isNotEmpty) RegShowMore<Map<String, dynamic>>(items: rows, builder: (page) => PaCard(textColor: Pa.ink, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, m) in page.indexed) ...[
              if (i > 0) const Divider(height: 1, thickness: 1, color: Pa.line),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: LayoutBuilder(builder: (context, box) {
                final title = str(m['title']);
                final sub = '${fmtDay(m['day'])}${truthy(m['is_assembly']) ? ' · Adunare Generală' : ''}${m['minutes'] != null ? ' · ${fmtMinutes(m['minutes'])}' : ''}';
                final state = m['closed_at'] != null ? 'Pontaj închis' : truthy(m['attended']) ? 'Prezent' : null;
                // `.reg-line` wraps (hub.css under 640 px): the state stays at the right of the line while the icon, the
                // title's full width and the state fit side by side (12 px gaps), and drops under them when they do not.
                double width(String text, TextStyle style) => (TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr,
                    textScaler: MediaQuery.textScalerOf(context), maxLines: 1)..layout()).width;
                final inline = state != null && 40 + 12 + [width(title, PaType.title), width(sub, PaType.sub)].reduce((a, b) => a > b ? a : b) + 12
                    + width(state, PaType.text(12, weight: FontWeight.w700)) + 18 <= box.maxWidth;
                return RegCol(gap: 12, [
                Row(children: [
                  const PaIco('calendar'), const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: PaType.title.copyWith(color: Pa.ink)),
                    SizedBox(height: 24, child: Align(alignment: Alignment.centerLeft, child: Text(sub, style: PaType.sub))),
                  ])),
                  if (inline) ...[const SizedBox(width: 12), PaStatus(state, tone: PaStTone.ok)],
                ]),
                if (state != null && !inline) Align(alignment: Alignment.centerLeft, child: PaStatus(state, tone: PaStTone.ok)),
                RegActions([
                  if (manage) ...[
                    RegAction('Prezență', () async { await showPaSheet<void>(context, title: str(m['title']), builder: (_) => MeetingAttendance(access: access, meeting: m)); await reload(); }),
                    if (m['closed_at'] == null) ...[
                      RegAction('Editează', () async {
                        if (await regForm(context, title: str(m['title']), fields: [RegField('is_assembly', 'Adunare Generală', type: RegType.toggle, initial: m['is_assembly']), RegField('minutes', 'Durata', type: RegType.minutes, initial: m['minutes'])],
                            onSubmit: (v) async => regApi.put<dynamic>(_path(m), {...v, 'minutes': toInt(v['minutes']) == 0 ? null : v['minutes']}))) { await reload(); }
                      }),
                      RegAction('Închide pontajul', () async {
                        if (await confirmSheet(context, title: 'Închizi pontajul?', message: 'După închidere se calculează orele și, dacă regula e activă, penalizările.', confirm: 'Închide')) { await regApi.post<dynamic>(_path(m, '/close')); await reload(); }
                      }, kind: PaBtnKind.blue),
                    ],
                  ] else if (!truthy(m['attended']) && asMap(m['excuse']).isEmpty) RegAction('Motivează absența', () async {
                    final r = await askReason(context, 'Motivează absența', max: 500);
                    if (r != null) { await regApi.post<dynamic>(_path(m, '/excuses'), {'reason': r}); toast('Motivarea a fost trimisă.', success: true); await reload(); }
                  }),
                ]),
              ]);
              })),
            ],
          ]))),
        ]),
      );
}

/// ScorePanels.tsx MeetingPresence: who came, the length, closing the attendance (hours into the journal) and the
/// excuses to decide. The same in Registru → Activitate → Ședințe and on a meeting's participants page.
class MeetingAttendance extends StatelessWidget {
  const MeetingAttendance({super.key, required this.access, required this.meeting});
  final RegAccess access;
  final Map<String, dynamic> meeting;
  String get _path => regPath(access.orgId, 'meetings/${meeting['opportunity_id']}');
  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path)),
        builder: (context, data, reload) {
          final m = asMap(data['meeting']);
          final rows = asList(data['attendance'] ?? data['attendees'] ?? data['people']);
          final present = rows.where((a) => truthy(a['present'])).length;
          final closed = m['closed_at'] != null;
          // .kpis: a three-column grid; the two tiles take its first two columns.
          Widget kpi(String value, String label) => Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
                decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
                child: Column(children: [
                  AnimatedNumberText(value, style: PaType.disp(22, height: 1, color: Pa.b700, tracking: 0), textAlign: TextAlign.center),
                  const SizedBox(height: 3),
                  Text(label, textAlign: TextAlign.center, style: PaType.text(11.5, color: Pa.muted)),
                ]),
              );
          Future<void> close() async {
            if (!await confirmSheet(context, title: 'Închide pontajul', message: 'După închidere se calculează orele și, dacă regula e activă, penalizările.', confirm: 'Închide pontajul')) return;
            await regApi.post<dynamic>('$_path/close', {});
            await reload();
          }
          Future<void> edit() => regForm(context, title: str(m['title']), fields: [
                RegField('is_assembly', 'Adunare Generală', type: RegType.toggle, initial: truthy(m['is_assembly'])),
                RegField('hours', 'Durata (ore)', type: RegType.decimal, initial: m['minutes'] == null ? null : toInt(m['minutes']) / 60),
              ], onSubmit: (v) async {
                final h = num.tryParse('${v['hours'] ?? ''}');
                await regApi.put<dynamic>(_path, {'is_assembly': v['is_assembly'] == true, 'minutes': h == null ? null : (h * 60).round()});
                await reload();
              });
          return RegCol(gap: 14, [
            LayoutBuilder(builder: (context, box) {
              final w = (box.maxWidth - 16) / 3;
              return Row(children: [
                SizedBox(width: w, child: kpi('$present / ${rows.length}', 'Prezent')),
                const SizedBox(width: 8),
                SizedBox(width: w, child: kpi(m['minutes'] != null && toInt(m['minutes']) > 0 ? fmtMinutes(m['minutes']) : '—', 'Durata (ore)')),
              ]);
            }),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
              closed ? const PaStatus('Pontaj închis', tone: PaStTone.ok)
                  : Text('După ședință, închide pontajul: cei prezenți primesc orele în jurnal (și punctele, dacă folosiți punctajul).', style: PaType.hint),
              if (!closed) Row(mainAxisSize: MainAxisSize.min, children: [
                PaButton('Modifică', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: edit),
                const SizedBox(width: 8),
                PaButton('Închide pontajul', size: PaBtnSize.sm, onTap: close),
              ]),
            ]),
            if (rows.isEmpty) const RegNone()
            else PaList(children: [
              for (final a in rows) Container(
                constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(str(a['full_name']), style: PaType.title.copyWith(color: Pa.ink)),
                      if (str(a['excuse_reason']).isNotEmpty) Text('${a['excuse_reason']}${truthy(a['excuse_accepted']) ? ' · Motivat' : ''}', style: PaType.sub),
                    ])),
                    const SizedBox(width: 12),
                    PaStatus(truthy(a['present']) ? 'Prezent' : 'Absent', tone: truthy(a['present']) ? PaStTone.ok : PaStTone.off),
                  ]),
                  if (str(a['excuse_reason']).isNotEmpty && a['excuse_accepted'] == null) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      for (final (label, ok) in [('Acceptă motivarea', true), ('Respinge motivarea', false)])
                        PaButton(label, kind: ok ? PaBtnKind.em : PaBtnKind.red, size: PaBtnSize.sm, onTap: () async {
                          await regApi.post<dynamic>('$_path/excuses/${a['person_id']}', {'accepted': ok});
                          await reload();
                        }),
                    ]),
                  ],
                ]),
              ),
            ]),
          ]);
        },
      );
}
