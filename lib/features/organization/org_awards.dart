import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'org_b_common.dart';
import '../../core/ui/motion.dart';
// /organization/distinctii — OrgAwardsPage.tsx: the organization recognizes a volunteer
// ("Voluntarul lunii", ...) using its own credits.

const _optionsPath = '/api/org-awards/org/options';
const _givenPath = '/api/org-awards/org';
const _defaultKind = 'volunteer_of_month';
const _bestNewcomerKind = 'best_newcomer';
const _shownLimit = 8;

class _Recipient {
  const _Recipient({required this.studentId, required this.name, required this.sub});
  final int studentId;
  final String name;
  final String sub;
}

class OrgAwardsScreen extends ConsumerStatefulWidget {
  const OrgAwardsScreen({super.key});
  @override
  ConsumerState<OrgAwardsScreen> createState() => _OrgAwardsState();
}

class _OrgAwardsState extends ConsumerState<OrgAwardsScreen> {
  String _kind = _defaultKind;
  String _periodKey = '';
  String _eventId = '';
  String _studentId = '';
  String _search = '';
  bool _busy = false;

  final _searchCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String _labelLang(Object? raw, String lang) {
    final m = asMap(raw);
    return str(m[lang], str(m['ro']));
  }

  String _kindName(Dict d, String kind) => d.t('orgAwards.kinds.$kind.name');

  String _day(Object? value, Dict d) => fmtDate(value, 'dd MMM y', d.locale, capitalize: false);

  List<_Recipient> _buildRecipients(
    Map<String, dynamic> data,
    Map<String, dynamic>? current,
    Map<String, dynamic>? event,
  ) {
    final members = asList(data['members']);
    String memberSub(Map<String, dynamic> m) =>
        [str(m['org_role']), str(m['department_name'])].where((x) => x.isNotEmpty).join(' · ');

    if (current != null && truthy(current['per_event'])) {
      final byId = <int, _Recipient>{};
      for (final s in asList(event?['staff'])) {
        final sid = toInt(s['student_id']);
        byId[sid] = _Recipient(studentId: sid, name: str(s['name']), sub: str(s['role']));
      }
      for (final m in members) {
        final sid = toInt(m['student_id']);
        byId.putIfAbsent(sid, () => _Recipient(studentId: sid, name: str(m['name']), sub: memberSub(m)));
      }
      return byId.values.toList();
    }

    return [
      for (final m in members)
        if (_kind != _bestNewcomerKind || truthy(m['newcomer']))
          _Recipient(studentId: toInt(m['student_id']), name: str(m['name']), sub: memberSub(m)),
    ];
  }

  List<_Recipient> _filterRecipients(List<_Recipient> recipients) {
    final q = orgBFold(_search.trim());
    final found = recipients.where((r) => q.isEmpty || orgBFold(r.name).contains(q) || orgBFold(r.sub).contains(q)).toList();
    final chosen = recipients.where((r) => '${r.studentId}' == _studentId).firstOrNull;
    final first = found.take(_shownLimit).toList();
    if (chosen != null && !first.any((r) => r.studentId == chosen.studentId)) {
      return [chosen, ...first.take(_shownLimit - 1)];
    }
    return first;
  }

  Future<void> _submit({
    required Dict d,
    required Map<String, dynamic> current,
    required List<_Recipient> recipients,
    required String chosenPeriod,
    required int recipientPoints,
    required int cost,
  }) async {
    if (_busy) return;
    final student = recipients.where((r) => '${r.studentId}' == _studentId).firstOrNull?.name ?? '';
    final accepted = await confirmSheet(
      context,
      title: d.t('orgAwards.confirmTitle', {'name': _kindName(d, _kind)}),
      message: d.t('orgAwards.confirmText', {'student': student, 'points': recipientPoints, 'cost': cost}),
      confirm: d.t('orgAwards.give'),
      cancel: d.t('common.cancel'),
    );
    if (!accepted || !mounted) return;

    setState(() => _busy = true);
    try {
      final trimmedNote = _noteCtrl.text.trim();
      final body = <String, Object?>{
        'kind': _kind,
        'student_id': int.parse(_studentId),
        if (truthy(current['per_event']))
          'opportunity_id': int.parse(_eventId)
        else
          'period_key': chosenPeriod,
        if (trimmedNote.isNotEmpty) 'note': trimmedNote,
      };
      await api.post(_givenPath, body);
      if (!mounted) return;
      toast(d.t('orgAwards.done'), success: true);
      setState(() {
        _studentId = '';
        _periodKey = '';
      });
      _noteCtrl.clear();
      revalidate(ref, key(_optionsPath));
      revalidate(ref, key(_givenPath));
    } catch (e) {
      final message = e is ApiError ? e.message : '';
      final text = message.isNotEmpty && message != 'Network error' && message != 'Something went wrong'
          ? message
          : d.t('orgAwards.failed');
      toast(text, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final lang = d.isEn ? 'en' : 'ro';
    final optionsKey = key(_optionsPath);
    final givenKey = key(_givenPath);
    final optionsV = ref.watch(swr(optionsKey));
    final givenV = ref.watch(swr(givenKey));

    final data = optionsV.hasValue ? asMap(optionsV.value) : null;
    final recipientPoints = data != null ? toInt(data['recipient_points'], 5) : 5;
    final newcomerMonths = data != null ? toInt(data['newcomer_months']) : 0;
    final balance = data != null ? toInt(data['balance']) : 0;
    final kinds = data != null ? asList(data['kinds']) : const <Map<String, dynamic>>[];
    final events = data != null ? asList(data['events']) : const <Map<String, dynamic>>[];

    final current = kinds.where((k) => str(k['kind']) == _kind).firstOrNull;
    final event = events.where((e) => '${e['id']}' == _eventId).firstOrNull;
    final recipients = data == null ? const <_Recipient>[] : _buildRecipients(data, current, event);
    final shown = _filterRecipients(recipients);

    final periods = current != null ? asList(current['periods']) : const <Map<String, dynamic>>[];
    final freePeriod = periods.where((p) => !truthy(p['taken'])).map((p) => str(p['key'])).firstOrNull ?? '';
    final perEvent = current != null && truthy(current['per_event']);
    final chosenPeriod = perEvent ? '' : (_periodKey.isNotEmpty ? _periodKey : freePeriod);
    final cost = current != null ? toInt(current['cost']) : 0;
    final enough = balance >= cost;
    final ready = current != null &&
        _studentId.isNotEmpty &&
        enough &&
        (perEvent ? (event != null && !truthy(event['taken'])) : chosenPeriod.isNotEmpty);

    Widget formCard() => PaCard(
          pad: true,
          child: orgBStack(gap: 8, [
            Row(children: [
              Expanded(child: Text(d.t('orgAwards.balance'), style: PaType.sub)),
              const SizedBox(width: 10),
              AnimatedNumberText('$balance', style: PaType.text(16, weight: FontWeight.w700, color: Pa.a700)),
            ]),
            Semantics(
              label: d.t('orgAwards.kind'),
              child: SlidingGroup(
                index: kinds.indexWhere((k) => str(k['kind']) == _kind),
                count: kinds.length,
                indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
                tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
                builder: (_, tab) => orgBStack(gap: 8, [
                  for (var i = 0; i < kinds.length; i++)
                    tab(
                      i,
                      _KindChip(
                        label: _kindName(d, str(kinds[i]['kind'])),
                        costLabel: d.t('orgAwards.cost', {'n': toInt(kinds[i]['cost'])}),
                        selected: _kind == str(kinds[i]['kind']),
                        onTap: () {
                          setState(() {
                            _kind = str(kinds[i]['kind']);
                            _periodKey = '';
                            _eventId = '';
                            _studentId = '';
                            _search = '';
                          });
                          _searchCtrl.clear();
                        },
                      ),
                    ),
                ]),
              ),
            ),
            if (current != null)
              Text(d.t('orgAwards.kinds.$_kind.hint', {'months': newcomerMonths}), style: PaType.hint),
            if (perEvent)
              if (events.isEmpty)
                Text(d.t('orgAwards.noEvents'), style: PaType.sub)
              else
                OrgBField(
                  label: d.t('orgAwards.event'),
                  child: OrgBSelect(
                    value: _eventId,
                    title: d.t('orgAwards.event'),
                    options: [
                      ('', d.t('orgAwards.choose'), false),
                      for (final ev in events)
                        (
                          '${ev['id']}',
                          truthy(ev['taken'])
                              ? d.t('orgAwards.eventTaken', {'title': str(ev['title'])})
                              : '${str(ev['title'])} · ${_day(ev['day'], d)}',
                          truthy(ev['taken']),
                        ),
                    ],
                    onChanged: (v) => setState(() {
                      _eventId = v;
                      _studentId = '';
                    }),
                  ),
                )
            else if (current != null)
              OrgBField(
                label: d.t('orgAwards.period'),
                child: OrgBSelect(
                  value: chosenPeriod,
                  title: d.t('orgAwards.period'),
                  options: [
                    for (final p in periods)
                      (
                        str(p['key']),
                        truthy(p['taken'])
                            ? d.t('orgAwards.periodTaken', {'label': _labelLang(p['label'], lang)})
                            : _labelLang(p['label'], lang),
                        truthy(p['taken']),
                      ),
                  ],
                  onChanged: (v) => setState(() => _periodKey = v),
                ),
              ),
            if (recipients.isEmpty)
              Text(d.t('orgAwards.noMembers'), style: PaType.sub)
            else ...[
              OrgBField(
                label: d.t('orgAwards.recipient'),
                child: OrgBInput(
                  controller: _searchCtrl,
                  hint: d.t('orgAwards.searchVolunteer'),
                  onChanged: (v) => setState(() => _search = v),
                ),
              ),
              Semantics(
                label: d.t('orgAwards.recipient'),
                child: orgBStack(gap: 8, [
                  if (shown.isNotEmpty)
                    AnimatedReorderList<_Recipient>(
                      items: shown,
                      keyOf: (r) => r.studentId,
                      spacing: 8,
                      itemBuilder: (_, r) => _RecipientOption(
                        name: r.name,
                        sub: r.sub,
                        selected: _studentId == '${r.studentId}',
                        onTap: () => setState(() => _studentId = '${r.studentId}'),
                      ),
                    )
                  else
                    Text(d.t('orgAwards.noMatch'), style: PaType.sub),
                  if (recipients.length > _shownLimit)
                    AnimatedNumberText(d.t('orgAwards.searchMore', {'n': recipients.length}), style: PaType.hint),
                ]),
              ),
            ],
            OrgBField(
              label: d.t('orgAwards.note'),
              child: OrgBInput(controller: _noteCtrl, minLines: 3, maxLength: 300),
            ),
            if (!enough)
              Text(d.t('orgAwards.notEnough', {'have': balance, 'cost': cost}), style: PaType.hint),
            PaButton(
              '${d.t('orgAwards.give')} · ${d.t('orgAwards.cost', {'n': cost})}',
              kind: PaBtnKind.em,
              block: true,
              busy: _busy,
              onTap: ready && !_busy
                  ? () => _submit(
                        d: d,
                        current: current,
                        recipients: recipients,
                        chosenPeriod: chosenPeriod,
                        recipientPoints: recipientPoints,
                        cost: cost,
                      )
                  : null,
            ),
          ]),
        );

    Widget historySection() {
      final awards = givenV.hasValue ? asList(asMap(givenV.value)['awards']) : null;
      return Semantics(
        label: d.t('orgAwards.history'),
        child: orgBStack(gap: 8, [
          Text(d.t('orgAwards.history'), style: PaType.disp(15, height: 1.3, weight: FontWeight.w700, color: Pa.ink)),
          if (givenV.hasError && !givenV.hasValue)
            OrgBLoadError(message: d.t('orgAwards.loadFailed'), onRetry: () => revalidate(ref, givenKey))
          else if (awards == null)
            const PaSkeleton(height: 120)
          else if (awards.isEmpty)
            Text(d.t('orgAwards.empty'), style: PaType.sub)
          else
            AnimatedReorderList<Map<String, dynamic>>(
              items: awards,
              keyOf: (a) => a['id'] ?? '${a['student_id']}-${a['kind']}-${a['created_at']}',
              spacing: 8,
              itemBuilder: (_, a) => PaCard(
                pad: true,
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const PaIco('trophy', tone: PaIcoTone.amber),
                  const SizedBox(width: 12),
                  Expanded(
                    child: orgBStack(gap: 2, [
                      Text(str(a['student_name']), style: PaType.title.copyWith(color: Pa.ink)),
                      Text(
                        '${_kindName(d, str(a['kind']))} · ${str(a['opportunity_title']).isNotEmpty ? str(a['opportunity_title']) : _labelLang(a['period_label'], lang)}',
                        style: PaType.sub,
                      ),
                      if (str(a['note']).isNotEmpty) Text('„${str(a['note'])}”', style: PaType.hint),
                      Text('${_day(a['created_at'], d)} · −${toInt(a['cost'])}', style: PaType.hint),
                    ]),
                  ),
                ]),
              ),
            ),
        ]),
      );
    }

    final wide = MediaQuery.sizeOf(context).width >= 1024;
    return PaPage(
      onRefresh: () async {
        revalidate(ref, optionsKey);
        revalidate(ref, givenKey);
      },
      children: [
        Row(children: [
          PaBack(href: '/organization/registru-voluntari?tab=people', label: d.t('orgAwards.back')),
          const SizedBox(width: 12),
          Expanded(child: Text(d.t('orgAwards.title'), style: PaType.stitle)),
        ]),
        Text(d.t('orgAwards.lead', {'points': recipientPoints}), style: PaType.sub),
        if (optionsV.hasError && !optionsV.hasValue)
          OrgBLoadError(message: d.t('orgAwards.loadFailed'), onRetry: () => revalidate(ref, optionsKey))
        else if (data == null)
          const PaSkeleton(height: 260)
        else if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: formCard()),
            const SizedBox(width: 24),
            SizedBox(width: 360, child: historySection()),
          ])
        else ...[
          formCard(),
          historySection(),
        ],
      ],
    );
  }
}

/// Full-width `.chip.between` radio option for an award kind, matching paper-app.css `.chip[aria-checked="true"]`.
class _KindChip extends StatelessWidget {
  const _KindChip({required this.label, required this.costLabel, required this.selected, required this.onTap});
  final String label, costLabel;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        inMutuallyExclusiveGroup: true,
        selected: selected,
        child: PaPressable(
          onTap: onTap,
          scale: 0.96,
          semanticLabel: '$label, $costLabel',
          child: Container(
            constraints: const BoxConstraints(minHeight: 40),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              PaIcon('trophy', size: 16, color: selected ? Colors.white : Pa.b800),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  style: PaType.text(14, weight: FontWeight.w600, color: selected ? Colors.white : Pa.b800, height: 1.2),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                costLabel,
                style: PaType.hint.copyWith(color: selected ? const Color(0xE6FFFFFF) : Pa.soft),
              ),
            ]),
          ),
        ),
      );
}

/// Compact `.opt` radio option for choosing a volunteer recipient (`padding: 10px 14px`).
class _RecipientOption extends StatelessWidget {
  const _RecipientOption({required this.name, required this.sub, required this.selected, required this.onTap});
  final String name, sub;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        inMutuallyExclusiveGroup: true,
        selected: selected,
        child: PaPressable(
          onTap: onTap,
          scale: 0.99,
          semanticLabel: sub.isEmpty ? name : '$name, $sub',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? Pa.b50 : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: selected ? Pa.b600 : Pa.b100, width: cssBorder(context, 1.5)),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // `.opt`: a 16px bold name on a 24px line, the hint on a 22px one.
                  Text(name, style: PaType.text(16, weight: FontWeight.w700, color: Pa.ink, height: 1.5)),
                  if (sub.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 2.6), child: Text(sub, style: PaType.hint)),
                ]),
              ),
              if (selected) ...[
                const SizedBox(width: 12),
                const PaIcon('check', size: 18, color: Pa.ink),
              ],
            ]),
          ),
        ),
      );
}
