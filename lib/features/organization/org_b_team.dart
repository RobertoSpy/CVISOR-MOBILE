import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'org_b_common.dart';
import 'org_b_volunteer_sheets.dart';
import 'registry_availability.dart';

// app/(organization)/organization/students/page.tsx: the team ("Echipa"), the volunteers by status,
// their actions, adding and ending in bulk.

const _page = 20;

/// tabOf: the tile a membership status belongs to.
String _tabOf(String? status) => switch (status) {
      'active' => 'active',
      'invited' => 'invited',
      'former' => 'alumni',
      _ => 'requests',
    };

/// The volunteer's name (nameOf).
String orgBVolunteerName(Map<String, dynamic> v) {
  final n = str(v['student_name']);
  if (n.isNotEmpty) return n;
  final full = [str(v['first_name']), str(v['last_name'])].where((x) => x.isNotEmpty).join(' ');
  if (full.isNotEmpty) return full;
  for (final k in ['student_email', 'email']) {
    if (str(v[k]).isNotEmpty) return str(v[k]);
  }
  return 'Voluntar';
}

class OrgBTeamScreen extends ConsumerStatefulWidget {
  const OrgBTeamScreen({super.key, this.status});
  final String? status;
  @override
  ConsumerState<OrgBTeamScreen> createState() => _OrgBTeamScreenState();
}

class _OrgBTeamScreenState extends ConsumerState<OrgBTeamScreen> {
  late final _undo = UndoableDelete<int>()..addListener(() { if (mounted) setState(() {}); });
  late String _tab = _initialTab();
  String _dept = 'all', _engagement = 'all';
  int _shown = _page;
  bool _selecting = false;
  final Set<int> _selected = {};
  List<Map<String, dynamic>> _volunteers = [];
  bool _loading = true, _error = false;

  String _initialTab() {
    const filters = ['all', 'pending', 'invited', 'active', 'former'];
    final s = widget.status;
    return s != null && filters.contains(s) ? _tabOf(s) : 'active';
  }

  @override
  void initState() { super.initState(); _load(); }

  @override
  void dispose() { _undo.dispose(); super.dispose(); }

  Future<void> _load() async {
    final d = ref.read(dictProvider);
    setState(() { _loading = true; _error = false; });
    try {
      final r = asMap(await api.get('/api/volunteers/org'));
      if (mounted) setState(() => _volunteers = asList(r['volunteers']));
    } catch (_) {
      if (mounted) setState(() => _error = true);
      toast(d.t('useVolunteers.loadFailed'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _refetch() {
    revalidate(ref, orgBVolunteersKey);
    _load();
  }

  void _setTab(String t) => setState(() { _tab = t; _selected.clear(); _selecting = false; _shown = _page; });

  void _cancelInvitation(int id) {
    final d = ref.read(dictProvider);
    _undo.remove(
      context,
      id,
      message: d.t('volunteerCard.invitationCancelled'),
      undoLabel: d.isEn ? 'Undo' : 'Anulează',
      onError: (_) => toast(d.t('volunteerCard.invitationCancelFailed'), error: true),
      commit: () async {
        await api.delete('/api/volunteers/$id', {});
        if (mounted) _refetch();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.team';
    final departments = orgBDepartments(ref).where((x) => truthy(x['is_active'])).toList();
    final activeList = _undo.visible(_volunteers, (v) => toInt(v['student_id']));
    final counts = {'active': 0, 'requests': 0, 'invited': 0, 'alumni': 0};
    for (final v in activeList) { counts[_tabOf(v['status']?.toString())] = counts[_tabOf(v['status']?.toString())]! + 1; }
    final visible = activeList.where((v) => _tabOf(v['status']?.toString()) == _tab
        && (_dept == 'all' || toInt(v['department_id'], -1) == int.tryParse(_dept))
        && (_tab != 'active' || _engagement == 'all' || asMap(v['engagement'])['level'] == _engagement)).toList();
    String fmt(dynamic v) => v == null ? '' : orgBDate(v, 'd MMM y', d.locale);
    String fmtTime(dynamic v) => v == null ? '' : orgBDate(v, 'd MMM, HH:mm', d.locale);

    Widget status(Map<String, dynamic> v) {
      final s = v['status'];
      final eng = v['engagement'] is Map ? asMap(v['engagement']) : null;
      if (s == 'active' && eng != null) {
        final level = str(eng['level']);
        final tone = switch (level) { 'very_active' || 'active' => PaStTone.ok, 'inactive' => PaStTone.off, 'new' => PaStTone.isNew, _ => PaStTone.info };
        return Tooltip(message: orgBEngagement[level]?.$3 ?? '', child: PaStatus(orgBEngagement[level]?.$1 ?? level, tone: tone));
      }
      if (s == 'former') return PaStatus(d.t('$c.alumni'), tone: PaStTone.off);
      if (s == 'invited') return PaStatus(d.t('$c.invited'));
      if (v['interview_attended_at'] != null) return PaStatus(d.t('$c.cameToInterview'), tone: PaStTone.ok);
      if (v['interview_scheduled_at'] != null) return PaStatus(d.t('$c.interviewAt', {'date': fmtTime(v['interview_scheduled_at'])}));
      return PaStatus(d.t('$c.requests'), tone: PaStTone.isNew);
    }

    String meta(Map<String, dynamic> v) {
      String? s(dynamic x) => x == null || '$x'.isEmpty ? null : '$x';
      final st = v['status'];
      if (st == 'former') {
        return [s(v['org_role']), v['end_date'] != null ? d.t('$c.left', {'date': fmt(v['end_date'])}) : null, s(orgBExitLabel(d, v['exit_category']?.toString())),
          v['exit_initiated_by'] == 'student' ? d.t('$c.byStudent') : v['exit_initiated_by'] != null ? d.t('$c.byOrg') : null].whereType<String>().join(' · ');
      }
      if (st == 'invited') return [s(v['org_role']), s(v['department_name']), d.t('$c.waiting')].whereType<String>().join(' · ');
      if (st != 'active') return [s(v['department_name']), s(v['interview_location']), s(v['headline'])].whereType<String>().join(' · ');
      return [s(v['org_role']), s(v['department_name']), v['joined_at'] != null ? d.t('$c.since', {'date': fmt(v['joined_at'])}) : null].whereType<String>().join(' · ');
    }

    Widget card(Map<String, dynamic> v) {
      final id = toInt(v['student_id']);
      final sel = _selected.contains(id);
      final st = v['status'];
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PaPressable(
              onTap: () => context.push('/organization/students/$id'), scale: .99,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  OrgBAv(name: orgBVolunteerName(v), url: v['avatar_url']?.toString(), color: orgBTints[id % orgBTints.length]),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(orgBVolunteerName(v), style: PaType.title.copyWith(color: Pa.ink)),
                    Text(meta(v), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
                  ])),
                  if (!_selecting) ...[const SizedBox(width: 12), status(v)],
                  if (_selecting && st == 'active') const SizedBox(width: 44),
                ]),
              ),
            ),
            if (str(v['exit_reason']).isNotEmpty && st == 'former')
              Padding(padding: const EdgeInsets.fromLTRB(14, 0, 14, 12), child: Text('“${v['exit_reason']}”', style: PaType.sub.copyWith(fontStyle: FontStyle.italic))),
            if (!_selecting) Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Row(children: [
                if (st == 'pending' || st == 'interview') ...[
                  Expanded(child: PaButton(d.t('$c.accept'), kind: PaBtnKind.em, size: PaBtnSize.sm, block: true, onTap: () => openAcceptVolunteer(context, v, _refetch))),
                  const SizedBox(width: 8),
                  PaButton(d.t('$c.interview'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => openScheduleInterview(context, v, _refetch)),
                  const SizedBox(width: 8),
                  PaButton(d.t('$c.reject'), kind: PaBtnKind.red, size: PaBtnSize.sm, onTap: () => openRejectVolunteer(context, v, _refetch)),
                ],
                if (st == 'invited') PaButton(d.t('$c.withdraw'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _cancelInvitation(id)),
                if (st == 'active') ...[
                  PaButton(d.t('$c.activity'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => openVolunteerActivity(context, v)),
                  const SizedBox(width: 8),
                  PaButton(d.t('$c.role'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => openEditVolunteerRole(context, v, _refetch)),
                  const Spacer(),
                  PaButton(d.t('$c.end'), kind: PaBtnKind.red, size: PaBtnSize.sm, onTap: () => openBulkOffboard(context, [id], _refetch)),
                ],
                if (st == 'former') PaButton(d.t('$c.activity'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => openVolunteerActivity(context, v)),
              ]),
            ),
          ]),
          if (_selecting && st == 'active') Positioned(
            right: 10, top: 14,
            child: Semantics(
              selected: sel, label: orgBVolunteerName(v),
              child: PaPressable(
                onTap: () => setState(() => sel ? _selected.remove(id) : _selected.add(id)),
                child: SizedBox(width: 44, height: 44, child: Center(child: OrgBBox(on: sel))),
              ),
            ),
          ),
        ]),
      );
    }

    final tiles = [('active', d.t('$c.active'), Pa.e700), ('requests', d.t('$c.requests'), Pa.b700), ('invited', d.t('$c.invited'), Pa.b800), ('alumni', d.t('$c.alumni'), Pa.muted)];
    final children = <Widget>[
      Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.t('$c.title'), style: PaType.h1),
          const SizedBox(height: 4),
          AnimatedNumberText(d.t('$c.countActive', {'n': counts['active']}), style: PaType.sub),
        ])),
        const SizedBox(width: 10),
        PaButton(d.t('$c.add'), icon: 'plus', size: PaBtnSize.sm, onTap: () => _openAdd(context)),
      ]),
      IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: Semantics(selected: _tab == tiles[i].$1, child: PaTile(
            value: '${counts[tiles[i].$1]}', label: tiles[i].$2, valueColor: tiles[i].$3, selected: _tab == tiles[i].$1, onTap: () => _setTab(tiles[i].$1),
          ))),
        ],
      ])),
      OrgBWrapEnd(endLast: _tab == 'active' && counts['active']! > 0, children: [
        OrgBSelect(chip: true, value: _dept, title: d.t('$c.allDepartments'), onChanged: (v) => setState(() { _dept = v; _shown = _page; }), options: [
          ('all', d.t('$c.allDepartments'), false),
          for (final x in departments) ('${x['id']}', str(x['name']), false),
        ]),
        if (_tab == 'active') OrgBSelect(chip: true, value: _engagement, title: d.t('$c.anyActivity'), onChanged: (v) => setState(() { _engagement = v; _shown = _page; }), options: [
          ('all', d.t('$c.anyActivity'), false),
          for (final e in orgBEngagement.entries) (e.key, e.value.$1, false),
        ]),
        PaChip(d.t('$c.departments'), onTap: () => context.push('/organization/profile?edit=departments')),
        PaChip(d.t('$c.invitations'), onTap: () => context.push('/organization/invitations')),
        PaChip(d.t('orgAwards.link'), onTap: () => context.push('/organization/distinctii')),
        if (_tab == 'active' && counts['active']! > 0)
          PaLinkButton(_selecting ? d.t('$c.done') : d.t('$c.selectMany'), onTap: () => setState(() { _selecting = !_selecting; _selected.clear(); })),
      ]),
      DirectionalSwitcher(
        index: tiles.indexWhere((t) => t.$1 == _tab),
        child: _error
            ? OrgBLoadError(message: d.t('$c.loadFailed'), onRetry: _refetch)
            : _loading
                ? orgBStack(gap: 12, [for (var i = 0; i < 4; i++) const PaSkeleton(height: 110)])
                : visible.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Text(_tab == 'requests' ? d.t('$c.emptyRequests') : d.t('$c.empty'), textAlign: TextAlign.center, style: PaType.sub.copyWith(fontSize: 14)),
                      )
                    : orgBStack(gap: 12, [
                        AnimatedReorderList<Map<String, dynamic>>(items: visible.take(_shown).toList(), keyOf: (v) => '${v['student_id']}', spacing: 16, itemBuilder: (context, v) => card(v)),
                        if (visible.length > _shown) Padding(padding: const EdgeInsets.only(top: 4), child: PaButton(d.t('orgApp.events.more'), kind: PaBtnKind.soft, block: true, onTap: () => setState(() => _shown += _page))),
                      ]),
      ),
      PaCard(
        onTap: () => context.push('/organization/registru-voluntari'),
        child: OrgBRow(
          leading: const PaIco('register'), title: d.t('$c.register'), titleWeight: FontWeight.w700,
          tail: ref.watch(organizationRegistryAvailable) ? const PaIcon('chevron', size: 20, color: Pa.b300) : PaStatus(d.t('$c.soon')),
        ),
      ),
    ];

    return Stack(children: [
      PaPage(onRefresh: () async => _refetch(), children: children),
      if (_selecting && _selected.isNotEmpty) OrgBActionBar(child: Row(children: [
        PaButton(d.t('$c.cancel'), kind: PaBtnKind.soft, onTap: () => setState(() { _selecting = false; _selected.clear(); })),
        const SizedBox(width: 8),
        Expanded(child: PaButton(d.t('$c.endFor', {'n': _selected.length}), kind: PaBtnKind.red, block: true,
            onTap: () => openBulkOffboard(context, _selected.toList(), () { setState(() { _selected.clear(); _selecting = false; }); _refetch(); }))),
      ])),
    ]);
  }

  Future<void> _openAdd(BuildContext context) async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.team';
    final pick = await showPaSheet<String>(context, title: d.t('$c.addTitle'), builder: (ctx) => orgBSheetBody([
          OrgBOpt(icon: 'mail', title: d.t('$c.addInvite'), sub: d.t('$c.addInviteHint'), onTap: () => Navigator.of(ctx).pop('invite')),
          OrgBOpt(icon: 'download', title: d.t('$c.addBulk'), sub: d.t('$c.addBulkHint'), onTap: () => Navigator.of(ctx).pop('bulk')),
        ]));
    if (!context.mounted) return;
    if (pick == 'invite') await openManualAdd(context, _refetch);
    if (pick == 'bulk' && context.mounted) await openBulkImport(context, _refetch);
  }
}
