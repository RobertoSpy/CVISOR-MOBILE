import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/exports/preview.dart';
import '../../core/external_links.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../organization/org_b_common.dart';
import '../organization/org_b_team.dart' show orgBVolunteerName;
import '../organization/org_b_volunteer_sheets.dart';
import 'reg_inbox.dart' show loadInbox, todoPerPerson;
import 'reg_kit.dart';
import '../../core/ui/motion.dart';

// The organization's team inside the register: the members with their contract and confirmed time, the requests to
// join, the invitations and the former members, one line each (the site's hub/Team.tsx).

const _page = 30;
String _groupOf(Object? status) => switch (status) {
  'active' => 'active',
  'invited' => 'invited',
  'former' => 'alumni',
  _ => 'requests',
};

class RegTeam extends ConsumerStatefulWidget {
  const RegTeam({
    super.key,
    required this.access,
    required this.onOpen,
    this.status,
  });
  final RegAccess access;
  final ValueChanged<int> onOpen;

  /// The membership status a link filters by.
  final String? status;
  @override
  ConsumerState<RegTeam> createState() => _RegTeamState();
}

class _RegTeamState extends ConsumerState<RegTeam> {
  late final _undo = UndoableDelete<int>()
    ..addListener(() {
      if (mounted) setState(() {});
    });
  late String _group = widget.status == null || widget.status == 'all'
      ? 'active'
      : _groupOf(widget.status);
  String _q = '', _dept = 'all', _engagement = 'all';
  int _shown = _page, _refresh = 0, _linked = 0;
  bool _selecting = false, _unlinked = false;
  final Set<int> _selected = {};

  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }

  void _refetch() => setState(() => _refresh++);

  Future<void> _more(Dict d) async {
    const c = 'orgApp.team';
    final pick = await showPaSheet<String>(
      context,
      title: 'Mai multe',
      builder: (ctx) => PaList(children: [
        PaRow(leading: const PaIco('user'), title: 'Voluntari fără cont', onTap: () => Navigator.of(ctx).pop('unlinked')),
        PaRow(leading: const PaIco('mail'), title: d.t('$c.invitations'), onTap: () => Navigator.of(ctx).pop('invitations')),
        PaRow(leading: const PaIco('team'), title: d.t('$c.departments'), onTap: () => Navigator.of(ctx).pop('departments')),
        PaRow(leading: const PaIco('trophy', tone: PaIcoTone.amber), title: d.t('orgAwards.link'), onTap: () => Navigator.of(ctx).pop('awards')),
      ]),
    );
    if (!mounted || pick == null) return;
    switch (pick) {
      case 'unlinked':
        setState(() => _unlinked = true);
      case 'invitations':
        context.push('/organization/invitations');
      case 'departments':
        context.push('/organization/profile?edit=departments');
      case 'awards':
        context.push('/organization/distinctii');
    }
  }

  ({Map<int, List<String>> byPerson, Map<int, List<String>> byStudent}) _todo = (byPerson: const {}, byStudent: const {});
  List<String> _todoOf(Map<String, dynamic> v, Map<String, dynamic> person) => [
        ...?_todo.byPerson[toInt(person['person_id'])], ...?_todo.byStudent[toInt(v['student_id'])],
      ];

  Future<(List<Map<String, dynamic>>, Map<int, Map<String, dynamic>>)>
  _load() async {
    final volunteers = asList(
      asMap(await regApi.get('/api/volunteers/org'))['volunteers'],
    );
    // The register's side of each member: their file, contract and confirmed time. Read apart (Team.tsx): the list
    // still shows when the register cannot be read.
    var people = <Map<String, dynamic>>[];
    try {
      people = asList(asMap(await regApi.get(regPath(widget.access.orgId, 'people')))['people']);
    } catch (_) {}
    // Team.tsx:88: what waits in the inbox for each one, the „!” on their row.
    try {
      _todo = todoPerPerson(await loadInbox(widget.access));
    } catch (_) {
      _todo = (byPerson: const {}, byStudent: const {});
    }
    return (
      volunteers,
      {
        for (final p in people)
          if (p['student_id'] != null) toInt(p['student_id']): p,
      },
    );
  }

  Future<void> _add() async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.team';
    final pick = await showPaSheet<String>(
      context,
      title: d.t('$c.addTitle'),
      builder: (ctx) => orgBSheetBody([
        OrgBOpt(
          icon: 'mail',
          title: d.t('$c.addInvite'),
          sub: d.t('$c.addInviteHint'),
          onTap: () => Navigator.of(ctx).pop('invite'),
        ),
        OrgBOpt(
          icon: 'download',
          title: d.t('$c.addBulk'),
          sub: d.t('$c.addBulkHint'),
          onTap: () => Navigator.of(ctx).pop('bulk'),
        ),
      ]),
    );
    if (!mounted) return;
    if (pick == 'invite') await openManualAdd(context, _refetch);
    if (pick == 'bulk' && mounted) await openBulkImport(context, _refetch);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.team';
    final departments = orgBDepartments(ref)
        .where((x) => truthy(x['is_active']))
        .toList();
    if (_unlinked) {
      return RegCol([
        Align(
          alignment: Alignment.centerLeft,
          child: PaLinkButton(
            'Toți voluntarii',
            onTap: () => setState(() => _unlinked = false),
          ),
        ),
        _RegistryInviteCard(access: widget.access, onDone: _refetch),
        _UnlinkedPeople(
          key: ValueKey('unlinked-list-$_linked'),
          access: widget.access,
          onOpen: widget.onOpen,
          onLinked: () {
            setState(() => _linked++);
            _refetch();
          },
        ),
      ]);
    }
    return RegCol(gap: 14, [
      RegHead('Voluntari', actions: [
        PaButton(
          'Mai multe',
          kind: PaBtnKind.soft,
          size: PaBtnSize.sm,
          trailingIcon: 'down',
          iconSize: 15,
          iconGap: 6,
          onTap: () => _more(d),
        ),
        PaButton(
          d.t('$c.add'),
          icon: 'plus',
          size: PaBtnSize.sm,
          onTap: _add,
        ),
      ]),
      RegLoad<(List<Map<String, dynamic>>, Map<int, Map<String, dynamic>>)>(
        key: ValueKey('team-$_refresh'),
        load: _load,
        builder: (context, data, _) {
          final (rawVolunteers, people) = data;
          final volunteers = _undo.visible(rawVolunteers, (v) => toInt(v['student_id']));
          final counts = {
            'active': 0,
            'requests': 0,
            'invited': 0,
            'alumni': 0,
          };
          for (final v in volunteers) {
            counts[_groupOf(v['status'])] = counts[_groupOf(v['status'])]! + 1;
          }
          final term = _q.trim().toLowerCase();
          final visible = volunteers
              .where(
                (v) =>
                    _groupOf(v['status']) == _group &&
                    (_dept == 'all' ||
                        toInt(v['department_id'], -1) == int.tryParse(_dept)) &&
                    (_group != 'active' ||
                        _engagement == 'all' ||
                        asMap(v['engagement'])['level'] == _engagement) &&
                    (term.isEmpty ||
                        orgBVolunteerName(v).toLowerCase().contains(term)),
              )
              .toList();
          final names = {
            'active': d.t('$c.active'),
            'requests': d.t('$c.requests'),
            'invited': d.t('$c.invited'),
            'alumni': d.t('$c.alumni'),
          };
          final selectLabel = _selecting
              ? d.t('$c.done')
              : d.t('$c.selectMany');
          return RegCol(gap: 14, [
            _Groups(
              names: names,
              counts: counts,
              value: _group,
              onChanged: (g) => setState(() {
                _group = g;
                _selected.clear();
                _selecting = false;
                _shown = _page;
              }),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 48,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: Pa.shadow,
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: double.infinity,
                      child: TextField(
                        onChanged: (v) => setState(() {
                          _q = v;
                          _shown = _page;
                        }),
                        style: PaType.text(
                          15,
                          weight: FontWeight.w500,
                          height: PaType.normalGeist,
                        ),
                        decoration: InputDecoration(
                          isCollapsed: true,
                          border: InputBorder.none,
                          hintText: 'Caută după nume',
                          hintStyle: PaType.text(
                            15,
                            weight: FontWeight.w500,
                            color: Pa.soft,
                            height: PaType.normalGeist,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // `.people-dept` on a phone: the two filters share one line (`flex: 1 1 0`).
                // The native select cuts its value with an ellipsis on one line; the value's Text takes it from here.
                DefaultTextStyle.merge(maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, child: Row(children: [
                  Expanded(child: CustomSelect(
                    value: _dept,
                    placeholder: d.t('$c.allDepartments'),
                    field: true,
                    onChanged: (v) => setState(() {
                      _dept = v;
                      _shown = _page;
                    }),
                    options: [
                      ('all', d.t('$c.allDepartments')),
                      for (final x in departments) ('${x['id']}', str(x['name'])),
                    ],
                  )),
                  if (_group == 'active') ...[
                    const SizedBox(width: 12),
                    Expanded(child: CustomSelect(
                      value: _engagement,
                      placeholder: d.t('$c.anyActivity'),
                      field: true,
                      onChanged: (v) => setState(() {
                        _engagement = v;
                        _shown = _page;
                      }),
                      options: [
                        ('all', d.t('$c.anyActivity')),
                        for (final e in orgBEngagement.entries)
                          (e.key, e.value.$1),
                      ],
                    )),
                  ],
                ])),
                if (_group == 'active' && counts['active']! > 0) ...[
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: PaLinkButton(
                      selectLabel,
                      onTap: () => setState(() {
                        _selecting = !_selecting;
                        _selected.clear();
                      }),
                    ),
                  ),
                ],
              ],
            ),
            DirectionalSwitcher(
              index: const ['active', 'requests', 'invited', 'alumni'].indexOf(_group),
              child: visible.isEmpty
                  ? PaCard(
                      pad: true,
                      child: Text(
                        _group == 'requests'
                            ? d.t('$c.emptyRequests')
                            : d.t('$c.empty'),
                        style: PaType.sub,
                      ),
                    )
                  : PaCard(
                      child: AnimatedReorderList<Map<String, dynamic>>(
                        items: visible.take(_shown).toList(),
                        keyOf: (v) => toInt(v['student_id']),
                        separator: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 16),
                          child: Divider(height: 1, thickness: 1, color: Pa.line),
                        ),
                        itemBuilder: (_, v) => _row(d, v, people[toInt(v['student_id'])]),
                      ),
                    ),
            ),
            if (visible.length > _shown)
              PaButton(
                d.t('orgApp.events.more'),
                kind: PaBtnKind.soft,
                block: true,
                onTap: () => setState(() => _shown += _page),
              ),
            if (_selecting && _selected.isNotEmpty)
              Row(
                children: [
                  PaButton(
                    d.t('$c.cancel'),
                    kind: PaBtnKind.soft,
                    onTap: () => setState(() {
                      _selecting = false;
                      _selected.clear();
                    }),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PaButton(
                      d.t('$c.endFor', {'n': _selected.length}),
                      kind: PaBtnKind.red,
                      block: true,
                      onTap: () =>
                          openBulkOffboard(context, _selected.toList(), () {
                            _selected.clear();
                            _selecting = false;
                            _refetch();
                          }),
                    ),
                  ),
                ],
              ),
          ]);
        },
      ),
    ]);
  }

  Widget _row(Dict d, Map<String, dynamic> v, Map<String, dynamic>? person) {
    const c = 'orgApp.team';
    final id = toInt(v['student_id']), status = v['status'];
    final request = status == 'pending' || status == 'interview';
    final pick = _selecting && status == 'active';
    String fmt(Object? value) =>
        value == null ? '' : orgBDate(value, 'd MMM y', d.locale);

    String meta() {
      String? s(Object? x) => x == null || '$x'.isEmpty ? null : '$x';
      final parts = status == 'former'
          ? [
              s(v['org_role']),
              v['end_date'] != null
                  ? d.t('$c.left', {'date': fmt(v['end_date'])})
                  : null,
              s(orgBExitLabel(d, v['exit_category']?.toString())),
              v['exit_initiated_by'] == 'student'
                  ? d.t('$c.byStudent')
                  : v['exit_initiated_by'] != null
                  ? d.t('$c.byOrg')
                  : null,
            ]
          : status == 'invited'
          ? [s(v['org_role']), s(v['department_name']), d.t('$c.waiting')]
          : status != 'active'
          ? [
              s(v['department_name']),
              s(v['interview_location']),
              s(v['headline']),
            ]
          : [
              s(v['org_role']),
              s(v['department_name']),
              v['joined_at'] != null
                  ? d.t('$c.since', {'date': fmt(v['joined_at'])})
                  : null,
            ];
      return parts.whereType<String>().join(' · ');
    }

    Widget state() {
      final level = str(asMap(v['engagement'])['level']);
      if (status == 'active' && level.isNotEmpty) {
        final tone = switch (level) {
          'very_active' || 'active' => PaStTone.ok,
          'inactive' => PaStTone.off,
          'new' => PaStTone.isNew,
          _ => PaStTone.info,
        };
        return PaStatus(orgBEngagement[level]?.$1 ?? level, tone: tone);
      }
      if (status == 'former') {
        return PaStatus(d.t('$c.alumni'), tone: PaStTone.off);
      }
      if (status == 'invited') return PaStatus(d.t('$c.invited'));
      if (v['interview_attended_at'] != null) {
        return PaStatus(d.t('$c.cameToInterview'), tone: PaStTone.ok);
      }
      if (v['interview_scheduled_at'] != null) {
        return PaStatus(
          d.t('$c.interviewAt', {
            'date': orgBDate(
              v['interview_scheduled_at'],
              'd MMM, HH:mm',
              d.locale,
            ),
          }),
        );
      }
      return PaStatus(d.t('$c.requests'), tone: PaStTone.isNew);
    }

    final contract = asMap(person?['contract']);
    final registered =
        person != null && (_group == 'active' || _group == 'alumni');
    void open() {
      if (pick) {
        setState(
          () =>
              _selected.contains(id) ? _selected.remove(id) : _selected.add(id),
        );
      } else if (person != null && !request && status != 'invited') {
        widget.onOpen(toInt(person['person_id']));
      } else {
        context.push('/organization/students/$id?profil=1');
      }
    }

    final actions = [
      if (!_selecting && request) ...[
        if (str(v['external_resume_url']).isNotEmpty)
          PaButton(
            'CV trimis',
            icon: 'doc',
            kind: PaBtnKind.soft,
            size: PaBtnSize.sm,
            onTap: () async {
              final url = str(v['external_resume_url']);
              try {
                await previewUploadedCv(context, url, orgBVolunteerName(v));
              } catch (_) {
                await openExternal(mediaUrl(url));
              }
            },
          ),
        if (str(v['cv_slug']).isNotEmpty)
          PaButton(
            'CV CVISOR',
            kind: PaBtnKind.soft,
            size: PaBtnSize.sm,
            onTap: () => context.push('/cv/${v['cv_slug']}'),
          ),
        PaButton(
          d.t('$c.accept'),
          kind: PaBtnKind.em,
          size: PaBtnSize.sm,
          onTap: () => openAcceptVolunteer(context, v, _refetch),
        ),
        PaButton(
          d.t('$c.interview'),
          kind: PaBtnKind.soft,
          size: PaBtnSize.sm,
          onTap: () => openScheduleInterview(context, v, _refetch),
        ),
        PaButton(
          d.t('$c.reject'),
          kind: PaBtnKind.red,
          size: PaBtnSize.sm,
          onTap: () => openRejectVolunteer(context, v, _refetch),
        ),
      ],
      if (!_selecting && status == 'invited')
        PaButton(
          d.t('$c.withdraw'),
          kind: PaBtnKind.soft,
          size: PaBtnSize.sm,
          onTap: () => _undo.remove(
            context,
            id,
            message: d.t('volunteerCard.invitationCancelled'),
            undoLabel: d.isEn ? 'Undo' : 'Anulează',
            onError: (_) => toast(d.t('volunteerCard.invitationCancelFailed'), error: true),
            commit: () async {
              await regApi.delete<dynamic>(
                '/api/volunteers/$id',
                <String, dynamic>{},
              );
              if (mounted) _refetch();
            },
          ),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          selected: pick ? _selected.contains(id) : null,
          child: Material(
            color: Colors.transparent,
            child: PressScale(child: InkWell(
              onTap: open,
              hoverColor: Pa.b50,
              highlightColor: Pa.b50,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (pick) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 9),
                        child: OrgBBox(on: _selected.contains(id)),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 2.8),
                      child: Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        clipBehavior: Clip.antiAlias,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Pa.b600, Color(0xFF10B981)],
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Center(
                              child: Text(
                                orgBInitials(orgBVolunteerName(v), '—'),
                                style: PaType.text(
                                  14,
                                  weight: FontWeight.w800,
                                  color: Colors.white,
                                  height: 1.5,
                                ).copyWith(letterSpacing: .28),
                              ),
                            ),
                            if (str(v['avatar_url']).isNotEmpty)
                              Image.network(
                                mediaUrl(str(v['avatar_url'])),
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => const SizedBox(),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Flexible(
                              child: Text(
                                orgBVolunteerName(v),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: PaType.title.copyWith(color: Pa.ink),
                              ),
                            ),
                            if (truthy(v['is_verified_student'])) ...[
                              const SizedBox(width: 5),
                              const PaIcon('checkCircle', size: 15, color: Pa.e600),
                            ],
                          ]),
                          const SizedBox(height: 5),
                          Text(
                            meta().isEmpty ? '—' : meta(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: PaType.hint,
                          ),
                          const SizedBox(height: 10),
                          // The contract, the confirmed time and the state wrap under the name on a phone.
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (registered) ...[
                                if (contract.isNotEmpty)
                                  PaStatus(
                                    contractStatusLabels[contract['status']] ??
                                        str(contract['status']),
                                    tone: toneOf(str(contract['status'])),
                                  )
                                else if (_group == 'active')
                                  const PaStatus(
                                    'nu are contract',
                                    tone: PaStTone.warn,
                                  ),
                                AnimatedNumberText(fmtMinutes(person['approved_minutes']), style: PaType.text(
                                    13,
                                    weight: FontWeight.w700,
                                    color: Pa.muted,
                                  )),
                                if (_todoOf(v, person).isNotEmpty)
                                  Tooltip(
                                    message: _todoOf(v, person).join(' · '),
                                    triggerMode: TooltipTriggerMode.tap,
                                    excludeFromSemantics: true,
                                    child: Semantics(
                                      label: 'Ce așteaptă pentru el: ${_todoOf(v, person).join(', ')}',
                                      child: Container(
                                        // hub.css .team-alert: 24 round, amber 100 with amber 700, 14/800.
                                        width: 24, height: 24, alignment: Alignment.center,
                                        decoration: const BoxDecoration(color: Color(0xFFFEF3C7), shape: BoxShape.circle),
                                        child: ExcludeSemantics(child: Text('!', style: PaType.text(14, weight: FontWeight.w800, color: const Color(0xFFB45309), height: 1))),
                                      ),
                                    ),
                                  ),
                              ],
                              state(),
                              // `.team-open` wraps on a phone: the chevron follows the state, not the name.
                              if (!pick) const Padding(padding: EdgeInsets.only(left: 6), child: PaIcon('chevron', size: 20, color: Pa.b300)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            )),
          ),
        ),
        if (actions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(70, 0, 16, 12),
            child: Wrap(spacing: 6, runSpacing: 6, children: actions),
          ),
      ],
    );
  }
}

/// RegistryInvite (RegistryPersons.tsx): invites active volunteers in the register who don't have a linked account yet.
class _RegistryInviteCard extends StatefulWidget {
  const _RegistryInviteCard({required this.access, required this.onDone});
  final RegAccess access;
  final VoidCallback onDone;
  @override
  State<_RegistryInviteCard> createState() => _RegistryInviteCardState();
}

class _RegistryInviteCardState extends State<_RegistryInviteCard> {
  Map<String, dynamic>? _data;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.access.has('import_manage')) _load();
  }

  Future<void> _load() async {
    try {
      final r = asMap(await regApi.get(regPath(widget.access.orgId, 'registry-invitations')));
      if (mounted) setState(() => _data = r);
    } catch (_) {}
  }

  Future<void> _send(int count) async {
    if (_busy) return;
    if (!await confirmSheet(
      context,
      title: 'Invită voluntarii activi din registru',
      message: 'Trimiți invitații în echipă către $count persoane din registru?',
      confirm: 'Trimite $count invitații',
    )) {
      return;
    }
    if (mounted) setState(() => _busy = true);
    try {
      final res = asMap(await regApi.post<dynamic>(regPath(widget.access.orgId, 'registry-invitations'), const <String, dynamic>{}));
      toast('Am trimis ${toInt(res['invitedCount'])} invitații.', success: true);
      await _load();
      widget.onDone();
    } catch (e) {
      toast(regError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return const SizedBox.shrink();
    final ready = asList(data['ready']);
    final withoutEmail = asList(data['without_email']);
    final invited = asList(data['already_invited']);
    if (ready.isEmpty && withoutEmail.isEmpty && invited.isEmpty) return const SizedBox.shrink();
    final downgraded = ready.where((p) => p['downgraded'] != null && str(p['downgraded']).isNotEmpty).toList();
    final namesPreview = ready.take(5).map((p) => str(p['full_name'])).join(', ') + (ready.length > 5 ? '…' : '');

    return PaCard(
      pad: true,
      textColor: Pa.ink,
      child: RegCol(gap: 10, [
        Row(children: [
          const PaIco('team'),
          const SizedBox(width: 12),
          Expanded(child: Text('Invită voluntarii activi din registru', style: PaType.h3)),
        ]),
        Text(
          'Cei cu contract în vigoare în registru, dar fără cont legat, primesc invitație în echipă: cu rolul, departamentul și data din contract. Când intră cu aceeași adresă, contractul lor devine al lor.',
          style: PaType.sub,
        ),
        Text.rich(TextSpan(style: PaType.text(13, color: Pa.ink, height: 1.45), children: [
          TextSpan(text: '• ${ready.length} pot fi invitați', style: PaType.text(13, weight: FontWeight.w700, color: Pa.ink, height: 1.45)),
          if (ready.isNotEmpty) TextSpan(text: ': $namesPreview'),
        ])),
        if (withoutEmail.isNotEmpty)
          AnimatedNumberText('• ${withoutEmail.length} fără e-mail (le poți lega contul de mână după ce intră)', style: PaType.sub),
        if (invited.isNotEmpty)
          AnimatedNumberText('• ${invited.length} au deja invitație sau sunt în echipă', style: PaType.sub),
        if (downgraded.isNotEmpty)
          PaNote(
            null,
            tone: PaNoteTone.amber,
            child: RegCol(gap: 4, [
              AnimatedNumberText('${downgraded.length} intră ca Voluntar General', style: PaType.title.copyWith(color: Pa.a700)),
              Text('Rolul din contract nu se poate da: îl schimbi tu în echipă după ce intră.', style: PaType.hint.copyWith(color: Pa.a700)),
              for (final p in downgraded)
                Text(
                  p['downgraded'] == 'taken'
                      ? '• ${str(p['full_name'])}: ${str(p['role_name'])} în contract, dar în echipă e deja ${str(p['role_holder'])}'
                      : '• ${str(p['full_name'])}: ${str(p['role_name'])} în contract, dar departamentul „${str(p['department_name'])}” nu există în echipă',
                  style: PaType.text(12.5, color: Pa.a700, height: 1.4),
                ),
            ]),
          ),
        if (ready.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: PaButton('Trimite ${ready.length} invitații', busy: _busy, onTap: _busy ? null : () => _send(ready.length)),
          )
        else
          Text('Nimeni de invitat acum.', style: PaType.hint),
      ]),
    );
  }
}

/// People.tsx with `unlinked`: the register's entries that no account is tied to (old volunteers recorded from paper
/// or from the Excel import). Searched on the server, filtered by contract and department here, one line each.
class _UnlinkedPeople extends StatefulWidget {
  const _UnlinkedPeople({super.key, required this.access, required this.onOpen, required this.onLinked});
  final RegAccess access;
  final ValueChanged<int> onOpen;
  final VoidCallback onLinked;
  @override
  State<_UnlinkedPeople> createState() => _UnlinkedPeopleState();
}

class _UnlinkedPeopleState extends State<_UnlinkedPeople> {
  String _q = '', _filter = 'all', _dept = '';

  Future<void> _linkPerson() async {
    Map<String, dynamic> data;
    try {
      data = asMap(await regApi.get(regPath(widget.access.orgId, 'registry-persons/unlinked')));
    } catch (e) {
      toast(regError(e), error: true);
      return;
    }
    if (!mounted) return;
    final persons = asList(data['persons']);
    final members = asList(data['members']);
    final ok = await regForm(
      context,
      title: 'Leagă o persoană din registru de contul unui membru',
      submit: 'Leagă de cont',
      done: null,
      note: 'Pentru cei scriși în registru cu alt e-mail sau fără e-mail. Contractele, orele și cotizațiile persoanei trec la membru.${members.isEmpty ? ' Niciun membru activ fără istoric în registru.' : ''}',
      fields: [
        RegField(
          'person',
          'Persoana din registru',
          type: RegType.select,
          required: true,
          options: [
            for (final p in persons)
              ('${p['id']}', [str(p['full_name']), str(p['email']), str(p['role_name'])].where((e) => e.isNotEmpty).join(' · ')),
          ],
        ),
        RegField(
          'member',
          'Membrul activ',
          type: RegType.select,
          required: true,
          options: [
            for (final m in members)
              ('${m['student_id']}', [str(m['full_name']), str(m['department_name'])].where((e) => e.isNotEmpty).join(' · ')),
          ],
        ),
      ],
      onSubmit: (v) async {
        await regApi.post<dynamic>(
          regPath(widget.access.orgId, 'registry-persons/${v['person']}/link'),
          {'student_id': int.parse(str(v['member']))},
        );
        toast('Persoana a fost legată de cont.', success: true);
      },
    );
    if (ok && mounted) widget.onLinked();
  }

  @override
  Widget build(BuildContext context) => RegCol([
    RegHead('Voluntari fără cont', actions: [
      if (widget.access.has('import_manage'))
        RegAction('Leagă de cont', _linkPerson, icon: 'link'),
    ]),
    PaTextField(
      hint: 'Caută după nume',
      onChanged: (v) => setState(() => _q = v.trim()),
    ),
    CustomSelect(
      value: _filter,
      placeholder: 'Toți',
      onChanged: (v) => setState(() => _filter = v),
      options: const [
        ('all', 'Toți'),
        ('with', 'Cu contract'),
        ('without', 'Fără contract'),
      ],
    ),
    RegLoad<List<Map<String, dynamic>>>(
      key: ValueKey('unlinked-$_q'),
      load: () async => asList(
        asMap(
          await regApi.get(regPath(widget.access.orgId, 'people'), {
            'q': _q.isEmpty ? null : _q,
            'unlinked': 'true',
          }),
        )['people'],
      ),
      builder: (context, people, _) {
        final departments = {
          for (final p in people)
            if (str(p['department_name']).isNotEmpty) str(p['department_name']),
        }.toList()..sort();
        bool inForce(Map<String, dynamic> p) =>
            p['contract'] != null &&
            asMap(p['contract'])['status'] != 'terminated';
        final shown = people
            .where(
              (p) =>
                  (_filter == 'all' || (_filter == 'with') == inForce(p)) &&
                  (_dept.isEmpty || str(p['department_name']) == _dept),
            )
            .toList();
        return RegCol([
          if (departments.length > 1)
            CustomSelect(
              value: _dept,
              placeholder: 'Toate departamentele',
              onChanged: (v) => setState(() => _dept = v),
              options: [
                ('', 'Toate departamentele'),
                for (final x in departments) (x, x),
              ],
            ),
          if (shown.isEmpty)
            PaCard(
              pad: true,
              child: Text('Nimic aici încă.', style: PaType.sub),
            )
          else ...[
            AnimatedNumberText('${shown.length} voluntari', style: PaType.hint),
            PaCard(
              child: AnimatedReorderList<Map<String, dynamic>>(
                items: shown,
                keyOf: (p) => toInt(p['person_id']),
                separator: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Divider(height: 1, thickness: 1, color: Pa.line),
                ),
                itemBuilder: (_, p) => PaRow(
                  title: str(p['full_name']),
                  titleMaxLines: 2,
                  subBlock: true,
                  sub: [
                    [
                      str(p['role']),
                      str(p['department_name']),
                    ].where((e) => e.isNotEmpty).join(' · '),
                    [
                      fmtMinutes(p['approved_minutes']),
                      p['contract'] != null
                          ? (contractStatusLabels[asMap(
                                  p['contract'],
                                )['status']] ??
                                str(asMap(p['contract'])['status']))
                          : 'nu are contract',
                    ].join(' · '),
                  ].where((e) => e.isNotEmpty).join('\n'),
                  onTap: () => widget.onOpen(toInt(p['person_id'])),
                ),
              ),
            ),
          ],
        ]);
      },
    ),
  ]);
}

/// `.seg` with a count after each label; four choices stay on one line at 320 px, a long label shrinks to fit.
class _Groups extends StatelessWidget {
  const _Groups({
    required this.names,
    required this.counts,
    required this.value,
    required this.onChanged,
  });
  final Map<String, String> names;
  final Map<String, int> counts;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: Pa.b50,
      borderRadius: BorderRadius.circular(16),
    ),
    child: SlidingTabIndicator(
      index: names.keys.toList().indexOf(value), spacing: 4, flex: [for (final _ in names.keys) 1],
      tabs: [
        for (final key in names.keys)
          Semantics(
              selected: key == value,
              child: PaPressable(
                onTap: () => onChanged(key),
                semanticLabel: '${names[key]} ${counts[key]}',
                child: Container(
                  height: 42,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                                    child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          names[key]!,
                          style: PaType.text(
                            13.5,
                            weight: FontWeight.w600,
                            color: key == value ? Pa.b800 : Pa.soft,
                            height: PaType.normalGeist,
                          ),
                        ),
                        const SizedBox(width: 6),
                        AnimatedNumberText(
                          '${counts[key]}',
                          style: PaType.text(
                            13.5,
                            weight: FontWeight.w600,
                            color: (key == value ? Pa.b800 : Pa.soft)
                                .withValues(alpha: .7),
                            height: PaType.normalGeist,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    ),
  );
}

/// Their place in the team (role, department, since when, how active) and what the organization does with it: the top
/// of a member's file (the site's hub/Membership.tsx).
class RegMemberCard extends ConsumerStatefulWidget {
  const RegMemberCard({
    super.key,
    required this.studentId,
    required this.onChanged,
  });
  final int studentId;
  final Future<void> Function() onChanged;
  @override
  ConsumerState<RegMemberCard> createState() => _RegMemberCardState();
}

class _RegMemberCardState extends ConsumerState<RegMemberCard> {
  int _refresh = 0;

  void _changed() {
    setState(() => _refresh++);
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.volunteer';
    return RegLoad<List<Map<String, dynamic>>>(
      key: ValueKey('member-${widget.studentId}-$_refresh'),
      load: () async =>
          asList(asMap(await regApi.get('/api/volunteers/org'))['volunteers']),
      builder: (context, volunteers, _) {
        final m = volunteers
            .where((v) => toInt(v['student_id']) == widget.studentId)
            .firstOrNull;
        if (m == null) return const SizedBox.shrink();
        final active = m['status'] == 'active';
        String fmt(Object? value) =>
            value == null ? '' : orgBDate(value, 'd MMM y', d.locale);
        final state = active
            ? d.t('$c.inTeam')
            : m['status'] == 'former'
            ? d.t('$c.former')
            : m['status'] == 'invited'
            ? d.t('$c.invitedState')
            : d.t('$c.pending');
        final level = str(asMap(m['engagement'])['level']);
        final since = [
          str(m['department_name']),
          if (m['joined_at'] != null)
            d.t('orgApp.team.since', {'date': fmt(m['joined_at'])}),
        ].where((v) => v.isNotEmpty).join(' · ');
        final left = [
          fmt(m['end_date']),
          if (m['exit_category'] != null)
            orgBExitLabel(d, '${m['exit_category']}'),
          str(m['exit_reason']),
        ].where((v) => v.isNotEmpty).join(' · ');
        // The room under it is the card's own: a volunteer who is not a member leaves no gap behind.
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: PaCard(
            textColor: Pa.ink,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const PaIco('team'),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  str(m['org_role'], d.t('$c.noRole')),
                                  style: PaType.title.copyWith(color: Pa.ink),
                                ),
                                if (since.isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(since, style: PaType.sub),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16.5),
                      Wrap(
                        spacing: 12,
                        runSpacing: 6,
                        children: [
                          PaStatus(
                            state,
                            tone: active ? PaStTone.ok : PaStTone.off,
                          ),
                          if (active && level.isNotEmpty)
                            PaStatus(orgBEngagement[level]?.$1 ?? level),
                        ],
                      ),
                      if (active && level.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: Text(
                            orgBEngagementSummary(asMap(m['engagement'])),
                            style: PaType.hint,
                          ),
                        ),
                      if (m['status'] == 'former' && left.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(left, style: PaType.sub),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, thickness: 1, color: Pa.line),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: OrgBWrapEnd(
                    gap: 8,
                    endLast: active,
                    children: [
                      PaButton(
                        d.t('$c.activity'),
                        kind: PaBtnKind.soft,
                        size: PaBtnSize.sm,
                        icon: 'calendar',
                        iconSize: 16,
                        onTap: () => openVolunteerActivity(context, m),
                      ),
                      if (active)
                        PaButton(
                          d.t('$c.changeRole'),
                          kind: PaBtnKind.soft,
                          size: PaBtnSize.sm,
                          icon: 'user',
                          iconSize: 16,
                          onTap: () =>
                              openEditVolunteerRole(context, m, _changed),
                        ),
                      if (active)
                        PaButton(
                          d.t('$c.end'),
                          kind: PaBtnKind.red,
                          size: PaBtnSize.sm,
                          onTap: () => openBulkOffboard(context, [
                            widget.studentId,
                          ], _changed),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
