import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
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
import '../registry/reg_screens.dart' show RegistryLinks;
import '../registry/reg_kit.dart' show contractStatusLabels;
import 'more_kit.dart';
import 'student_common.dart';
import '../../core/ui/motion.dart';
// app/(student)/app/parcurs/page.tsx: the student's volunteer path (Student-Parcurs).

final _teamKey = key('/api/volunteers/me');
final _meetingsKey = key('/api/volunteers/meetings');
final _appsKey = key('/api/applications', {'me': 1});
final _contractsKey = key('/api/registry/me/contracts');

String _s(dynamic v) => v == null ? '' : '$v';

class StudentParcursScreen extends ConsumerStatefulWidget {
  const StudentParcursScreen({super.key});
  @override
  ConsumerState<StudentParcursScreen> createState() => _StudentParcursScreenState();
}

class _StudentParcursScreenState extends ConsumerState<StudentParcursScreen> {
  String _tab = 'orgs';
  final _expanded = <int>{};

  void _toggle(int id) => setState(() => _expanded.contains(id) ? _expanded.remove(id) : _expanded.add(id));

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final l = d.locale;
    String c(String k, [Map<String, Object?> v = const {}]) => d.s('parcurs.$k', v);
    String m(String k) => d.s('sedinte.$k');
    String fmt(dynamic v, String p) => fmtDate(v, p, l);
    final verified = isVerifiedStudent(ref);
    final status = asMap(ref.watch(swr(verificationKey)).value);
    final team = ref.watch(swr(_teamKey));
    final meetingsV = ref.watch(swr(_meetingsKey));
    final appsV = ref.watch(swr(_appsKey));
    // The membership and the contract are two things: the card says both, so "member" and "no contract yet" never look contradictory.
    final contracts = asList(asMap(ref.watch(swr(_contractsKey)).value)['contracts']);
    Map<String, dynamic>? contractOf(int orgId) => contracts.where((k) => toInt(k['org_id']) == orgId && k['status'] != 'draft' && k['status'] != 'terminated').firstOrNull;

    final today = bucharestDay();
    final month = today.substring(0, 7);
    final all = asList(asMap(team.value)['memberships']);
    final memberships = all.where((x) => x['status'] != 'former' && x['status'] != 'invited').toList();
    final invitedTo = all.where((x) => x['status'] == 'invited').toList();
    final pastOrgs = all.where((x) => x['status'] == 'former').toList()..sort((a, b) => _s(b['end_date']).compareTo(_s(a['end_date'])));
    final memberOrgs = memberships.where((x) => x['status'] == 'active').map((x) => _s(x['org_name'])).toSet();
    final allMeetings = meetingsV.hasError ? <Map<String, dynamic>>[] : asList(asMap(meetingsV.value)['meetings']);
    final apps = appsV.hasError || appsV.value is! List ? <Map<String, dynamic>>[] : asList(appsV.value);
    final volunteerApps = apps.where((a) => a['status'] == 'accepted' && (a['role'] == 'volunteer' || a['role'] == 'project_manager')
        && a['opportunityType'] != 'recrutare' && a['opportunityType'] != 'sedinta').toList();
    final eventRoles = volunteerApps.where((a) => !memberOrgs.contains(_s(a['orgName']))).toList();
    final upcoming = (allMeetings.where((x) => x['meeting_day'] == null || _s(x['meeting_day']).compareTo(today) >= 0).toList()
      ..sort((a, b) => _s(a['meeting_day']).compareTo(_s(b['meeting_day'])))).take(3).toList();
    final exitLabels = {
      'graduated': d.t('myVolunteerOrgs.reasonGraduated'), 'time_constraints': d.t('myVolunteerOrgs.reasonNoTime'), 'moved': d.t('myVolunteerOrgs.reasonMoved'),
      'mandate_ended': c('exitReasonMandate'), 'inactivity': c('exitReasonInactivity'), 'other': d.t('myVolunteerOrgs.other'),
    };
    // An active member's pill is their engagement, the same the organization sees; before that, where the request is.
    const engagementTone = {'very_active': PaStTone.ok, 'active': PaStTone.ok, 'low': PaStTone.warn, 'inactive': PaStTone.off, 'new': PaStTone.isNew};
    (PaStTone, String) statusOf(Map<String, dynamic> x) {
      final e = asMap(x['engagement']);
      if (x['status'] == 'active') return e.isNotEmpty ? (engagementTone[e['level']] ?? PaStTone.ok, c('engagement.${e['level']}')) : (PaStTone.ok, c('statusActive'));
      return x['status'] == 'interview' ? (PaStTone.isNew, c('statusInterview')) : (PaStTone.info, c('statusPending'));
    }
    // "12 h în semestrul acesta · încă 3 h până la Activ", in hours or in points, as the organization measures.
    String engagementLine(Map<String, dynamic> e) {
      String amount(Object? n) => c(e['measure'] == 'points' ? 'engPoints' : 'engHours', {'n': n ?? 0});
      final total = c('engTotal', {'total': amount(e['total'])});
      final next = asMap(e['next']);
      return next.isNotEmpty ? '$total · ${c('engNext', {'missing': amount(next['missing']), 'level': c('engagement.${next['level']}')})}' : total;
    }

    Widget mono(String t) => PaMono(t);
    Widget timeline(List<Map<String, dynamic>> history, {required bool past, dynamic endDate}) => Container(
          padding: const EdgeInsets.only(left: 8),
          decoration: const BoxDecoration(border: Border(left: BorderSide(color: Pa.b200, width: 2))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, r) in history.indexed) Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 0, i == history.length - 1 ? 0 : 12),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned(left: -23, top: 4, child: Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2), color: !past && r['ended_on'] == null ? Pa.e500 : Pa.b300))),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CssText('${_s(r['org_role']).isNotEmpty ? r['org_role'] : c('volunteer')}${_s(r['department_name']).isNotEmpty ? ' · ${r['department_name']}' : ''}',
                      style: PaType.text(13, weight: !past && r['ended_on'] == null ? FontWeight.w700 : FontWeight.w500, color: Pa.ink)),
                  const SizedBox(height: 4),
                  CssText('${fmt(r['started_on'], 'MMM y')} – ${r['ended_on'] != null ? fmt(r['ended_on'], 'MMM y') : past ? fmt(endDate ?? r['started_on'], 'MMM y') : c('present')}', style: PaType.hint),
                ]),
              ]),
            ),
          ]),
        );

    Widget orgHead(Map<String, dynamic> x, {required Color avColor, required String sub, required Widget status}) {
      final id = toInt(x['org_id']);
      final open = _expanded.contains(id);
      return Semantics(
        button: true, expanded: open,
        child: PaPressable(
          onTap: () => _toggle(id),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(children: [
              MoreAv(name: _s(x['org_name']), size: 46, fontSize: 16, color: avColor),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                CssText(_s(x['org_name']), style: PaType.title.copyWith(color: Pa.ink)),
                // inline `span.sub` in a 16/24 block: 24px lines
                if (sub.isNotEmpty) CssText(sub, style: PaType.sub.copyWith(height: 24 / 13, leadingDistribution: TextLeadingDistribution.even)),
              ])),
              const SizedBox(width: 12),
              status,
              const SizedBox(width: 12),
              MorphChevron(open: open, child: const PaIcon('down', size: 18, color: Pa.b300)),
            ]),
          ),
        ),
      );
    }

    Widget orgBody(List<Widget> children) => PaRise(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 12), children[i]],
          ]),
        ));

    Widget kpi(String value, String label, {VoidCallback? onTap}) {
      final box = Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedNumberText(value, style: PaType.disp(22, height: 1, color: Pa.b700, tracking: 0)),
          const SizedBox(height: 3),
          Text(label, style: PaType.text(11.5, color: Pa.muted)),
        ]),
      );
      return onTap == null ? box : PaPressable(onTap: onTap, scale: .98, child: box);
    }

    Widget activeCard(Map<String, dynamic> x) {
      final (tone, label) = statusOf(x);
      final id = toInt(x['org_id']);
      final orgName = _s(x['org_name']);
      final orgMeetings = allMeetings.where((mt) => mt['org_name'] == orgName && _s(mt['meeting_day']).length >= 7 && _s(mt['meeting_day']).substring(0, 7) == month).toList();
      final events = volunteerApps.where((a) => a['orgName'] == orgName).length;
      final interview = apps.where((a) => a['orgName'] == orgName && a['opportunityType'] == 'recrutare' && a['interviewScheduledAt'] != null && a['interviewAttendedAt'] == null).firstOrNull;
      final nextMeetings = (allMeetings.where((mt) => mt['org_name'] == orgName).toList()..sort((a, b) => _s(b['meeting_day']).compareTo(_s(a['meeting_day'])))).take(3).toList();
      final history = asList(x['role_history']);
      final sub = [
        _s(x['org_role']).isNotEmpty ? _s(x['org_role']) : c('volunteer'), _s(x['department_name']),
        interview?['interviewScheduledAt'] != null ? c('interviewAt', {'when': fmt(interview!['interviewScheduledAt'], 'EEE, d MMM, HH:mm')}) : '',
      ].where((e) => e.isNotEmpty).join(' · ');
      final active = x['status'] == 'active';
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          orgHead(x, avColor: Pa.e700, sub: sub, status: PaStatus(label, tone: tone)),
          ExpandableSection(open: _expanded.contains(id), child: orgBody([
            if (active) () {
              final k = contractOf(id);
              final toSign = k?['status'] == 'awaiting_volunteer';
              final tone = toSign ? PaStTone.warn : k?['status'] == 'active' ? PaStTone.ok : PaStTone.off;
              return PaPressable(
                onTap: () => context.push(toSign ? '/app/contracte?semneaza=${k!['id']}' : '/app/contracte'), scale: .99,
                child: Row(children: [
                  const PaIcon('doc', size: 16, color: Pa.ink),
                  const SizedBox(width: 8),
                  Expanded(child: Text(c('contract'), style: PaType.text(13, color: Pa.ink))),
                  const SizedBox(width: 8),
                  PaStatus(k == null ? c('contractNone') : toSign ? c('contractToSign') : contractStatusLabels[k['status']] ?? '', tone: tone),
                ]),
              );
            }(),
            if (active && asMap(x['engagement']).isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              mono(c('engagementTitle')),
              const SizedBox(height: 4),
              AnimatedNumberText('${c('engagement.${asMap(x['engagement'])['level']}')} · ${engagementLine(asMap(x['engagement']))}', style: PaType.sub),
              const SizedBox(height: 4),
              Text(c('engagementHint'), style: PaType.hint),
            ]),
            if (active) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: kpi('${orgMeetings.where((mt) => truthy(mt['attended'])).length}/${orgMeetings.length}', c('meetingsMonth'), onTap: () => context.push('/app/sedinte'))),
              const SizedBox(width: 8),
              Expanded(child: kpi('$events', c('eventsAsVolunteer'))),
            ]),
            if (active && nextMeetings.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              mono(c('meetings')),
              for (final mt in nextMeetings) ...[
                const SizedBox(height: 6),
                PaPressable(
                  onTap: () => context.push('/app/opportunities/${mt['id']}'), scale: .99,
                  child: Row(children: [
                    SizedBox(width: 52, child: Text(mt['meeting_day'] != null ? fmt(mt['meeting_day'], 'dd MMM') : '–', style: PaType.num(PaType.text(13, weight: FontWeight.w700, color: Pa.b700)))),
                    const SizedBox(width: 10),
                    Expanded(child: Text('${_s(mt['title'])}${_s(mt['location']).isNotEmpty ? ' · ${mt['location']}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: PaType.text(13, color: Pa.ink))),
                    const SizedBox(width: 10),
                    () {
                      final past = mt['meeting_day'] != null && _s(mt['meeting_day']).compareTo(today) < 0;
                      return truthy(mt['attended']) ? PaStatus(m('present'), tone: PaStTone.ok)
                          : past ? PaStatus(m('absent'), tone: PaStTone.off) : PaStatus(m('upcoming'));
                    }(),
                  ]),
                ),
              ],
              const SizedBox(height: 6),
              Text(c('meetingsHint'), style: PaType.hint),
            ]),
            if (history.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              mono(c('history')), const SizedBox(height: 6), timeline(history, past: false),
            ]),
            Row(children: [
              Expanded(child: PaButton(c('orgProfile'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true, onTap: () => context.push('/app/organizations/${x['org_id']}'))),
              if (active) ...[const SizedBox(width: 8), PaButton(c('leave'), kind: PaBtnKind.red, size: PaBtnSize.sm, onTap: () => _leave(x))],
            ]),
          ])),
        ]),
      );
    }

    Widget pastCard(Map<String, dynamic> x) {
      final id = toInt(x['org_id']);
      final history = asList(x['role_history']);
      final last = history.firstOrNull;
      final sub = [
        _s(last?['org_role']).isNotEmpty ? _s(last?['org_role']) : _s(x['org_role']).isNotEmpty ? _s(x['org_role']) : c('volunteer'),
        _s(last?['department_name']).isNotEmpty ? _s(last?['department_name']) : _s(x['department_name']),
        x['end_date'] != null ? c('leftOn', {'date': fmt(x['end_date'], 'MMM y')}) : '',
      ].where((e) => e.isNotEmpty).join(' · ');
      final reason = [x['exit_category'] != null ? exitLabels[_s(x['exit_category'])] ?? exitLabels['other']! : '', _s(x['exit_reason'])].where((e) => e.isNotEmpty).join(' · ');
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          orgHead(x, avColor: Pa.b600, sub: sub, status: PaStatus(c('statusFormer'), tone: PaStTone.off)),
          ExpandableSection(open: _expanded.contains(id), child: orgBody([
            if (history.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              mono(c('history')), const SizedBox(height: 6), timeline(history, past: true, endDate: x['end_date']),
            ]),
            if (x['exit_category'] != null || _s(x['exit_reason']).isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              mono(c('reason')), const SizedBox(height: 4), Text(reason, style: PaType.sub.copyWith(fontSize: 14)),
            ]),
            PaButton(c('orgProfile'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true, onTap: () => context.push('/app/organizations/${x['org_id']}')),
          ])),
        ]),
      );
    }

    Widget emptyCard(String text) => PaCard(pad: true, child: Text(text, style: PaType.sub.copyWith(fontSize: 14)));

    Widget pane;
    if (team.hasError && !team.hasValue) {
      pane = LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, _teamKey));
    } else if (!team.hasValue) {
      pane = const PaSkeleton(height: 260);
    } else if (_tab == 'orgs') {
      final items = <Widget>[
        for (final x in invitedTo) PaCard(onTap: () => context.push('/app/applications?tab=invitations'), child: Container(
          constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            const PaIco('mail'),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CssText(_s(x['org_name']), style: PaType.title.copyWith(color: Pa.ink)),
              CssText(() { final t = [_s(x['org_role']), _s(x['department_name'])].where((e) => e.isNotEmpty).join(' · '); return t.isEmpty ? c('inviteAnswer') : t; }(), style: PaType.sub),
              CssText(c('inviteAnswer'), style: PaType.hint),
            ])),
            const SizedBox(width: 12),
            PaStatus(c('statusInvited'), tone: PaStTone.isNew),
          ]),
        )),
        if (memberships.isEmpty && pastOrgs.isEmpty && invitedTo.isEmpty) emptyCard(c('emptyOrgs')),
        for (final x in memberships) activeCard(x),
        if (pastOrgs.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          CssText(c('pastOrgs'), style: PaType.h3),
          for (final x in pastOrgs) ...[const SizedBox(height: 8), pastCard(x)],
        ]),
        if (upcoming.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: Text(c('meetings'), style: PaType.h3)), const SizedBox(width: 10), PaLinkButton(c('allMeetings'), link: true, onTap: () => context.push('/app/sedinte'))]),
          const SizedBox(height: 8),
          MoreList(children: [
            for (final mt in upcoming) MoreRow(
              onTap: () => context.push('/app/opportunities/${mt['id']}'),
              leading: Container(width: 40, height: 40, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(13)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text(mt['meeting_day'] != null ? fmt(mt['meeting_day'], 'dd') : '–', style: PaType.text(15, weight: FontWeight.w700, color: Pa.b700, height: 1)),
                    Text(mt['meeting_day'] != null ? fmt(mt['meeting_day'], 'MMM') : '', style: PaType.text(10, color: Pa.b700, height: 1)),
                  ])),
              title: _s(mt['title']),
              sub: [_s(mt['org_name']), _s(mt['event_time']), _s(mt['location'])].where((e) => e.isNotEmpty).join(' · '),
              trailing: mt['meeting_day'] == today ? PaStatus(m('today'), tone: PaStTone.isNew) : const PaIcon('chevron', size: 20, color: Pa.b300),
            ),
          ]),
          const SizedBox(height: 8),
          CssText(c('meetingsHint'), style: PaType.hint),
        ]),
        CssText(c('orgsNote'), style: PaType.hint),
      ];
      pane = KeyedSubtree(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 14), items[i]],
      ]));
    } else {
      pane = KeyedSubtree(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (eventRoles.isEmpty) emptyCard(c('emptyEvents'))
        else MoreList(children: [
          for (final (i, a) in eventRoles.indexed) PaRise(index: i, child: MoreRow(
            onTap: () => context.push('/app/opportunities/${a['opportunityId']}'),
            leading: const PaIco('star', tone: PaIcoTone.em),
            title: '${a['role'] == 'project_manager' ? c('pm') : c('volunteer')} · ${_s(a['opportunityTitle'])}',
            sub: [_s(a['orgName']), a['eventStartDate'] != null ? fmt(a['eventStartDate'], 'd MMM y') : ''].where((e) => e.isNotEmpty).join(' · '),
            trailing: truthy(a['isValidated'])
                ? Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: Pa.e100, borderRadius: BorderRadius.circular(8)),
                    child: const PaIcon('check', size: 14, color: Pa.e700))
                : const PaIcon('chevron', size: 20, color: Pa.b300),
          )),
        ]),
        const SizedBox(height: 8),
        CssText(c('eventsNote'), style: PaType.hint),
      ]));
    }

    // At the bottom on phones: the volunteer's own file (papers, activity, dues).
    final papers = RegistryLinks(title: c('papers'));

    final verifiedAt = status['verifiedAt'];
    final verif = MoreRadialBox(
      rx: 1.2, ry: .8, at: const Offset(.5, 0), colors: const [Pa.b50, Colors.white], stops: const [0, .55],
      shadow: Pa.shadow, padding: const EdgeInsets.all(16),
      child: SizedBox(width: double.infinity, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: verified ? [
          MoreGradText(c('verified'), block: true, style: PaType.disp(28, tracking: -.02, height: 1.5)),
          if (_s(status['universityName']).isNotEmpty) ...[const SizedBox(height: 8), CssText(_s(status['universityName']), style: PaType.title.copyWith(color: Pa.ink))],
          if (_s(status['maskedEmail']).isNotEmpty || verifiedAt != null) ...[
            const SizedBox(height: 8),
            CssText([_s(status['maskedEmail']), verifiedAt != null ? c('since', {'date': fmt(verifiedAt, 'd MMM y')}) : ''].where((e) => e.isNotEmpty).join(' · '), style: PaType.sub),
          ],
        ] : [
          PaStatus(c('general'), tone: PaStTone.off),
          const SizedBox(height: 8),
          PaButton(c('verify'), size: PaBtnSize.sm, onTap: () => openVerifyStudentSheet(context, ref, pendingEmail: asMap(status['pending'])['maskedEmail']?.toString())),
        ])),
    );

    return PaPage(
      onRefresh: () async { revalidate(ref, _teamKey); revalidate(ref, _meetingsKey); revalidate(ref, _appsKey); revalidate(ref, _contractsKey); revalidate(ref, verificationKey); },
      children: [
        Row(children: [
          PaBack(href: '/app/profile', label: c('back')),
          const SizedBox(width: 12),
          Expanded(child: Text(c('title'), style: PaType.stitle)),
        ]),
        verif,
        PaSegmented(
          counting: true,
          items: [c('tabOrgs', {'n': memberships.length + pastOrgs.length}), c('tabEvents', {'n': eventRoles.length})],
          index: _tab == 'orgs' ? 0 : 1,
          onChanged: (i) => setState(() => _tab = i == 0 ? 'orgs' : 'events'),
        ),
        DirectionalSwitcher(index: _tab == 'orgs' ? 0 : 1, child: pane),
        papers,
      ],
    );
  }

  Future<void> _leave(Map<String, dynamic> x) async {
    final left = await showPaSheet<bool>(context, title: ref.read(dictProvider).s('parcurs.leaveTitle'), builder: (ctx) => _LeaveSheet(membership: x));
    if (left == true && mounted) revalidate(ref, _teamKey);
  }
}

class _LeaveSheet extends ConsumerStatefulWidget {
  const _LeaveSheet({required this.membership});
  final Map<String, dynamic> membership;
  @override
  ConsumerState<_LeaveSheet> createState() => _LeaveSheetState();
}

class _LeaveSheetState extends ConsumerState<_LeaveSheet> {
  String _category = 'graduated';
  final _note = TextEditingController();
  bool _busy = false;

  Future<void> _submit() async {
    final d = ref.read(dictProvider);
    setState(() => _busy = true);
    try {
      await api.patch('/api/volunteers/leave/${widget.membership['org_id']}', {
        'exitCategory': _category,
        if (_note.text.trim().isNotEmpty) 'exitReason': _note.text.trim(),
      });
      toast(d.s('parcurs.leftToast'), success: true);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : d.s('parcurs.leaveFailed'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String c(String k) => d.s('parcurs.$k');
    final reasons = [
      ('graduated', d.t('myVolunteerOrgs.reasonGraduated')), ('time_constraints', d.t('myVolunteerOrgs.reasonNoTime')),
      ('moved', d.t('myVolunteerOrgs.reasonMoved')), ('other', d.t('myVolunteerOrgs.other')),
    ];
    return PopScope(
      canPop: !_busy,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Transform.translate(offset: const Offset(0, -6), child: Text(str(widget.membership['org_name']), style: PaType.sub)),
        const SizedBox(height: 8),
        Text(c('leaveNotice'), style: PaType.sub.copyWith(fontSize: 14)),
        const SizedBox(height: 14),
        PaMono(c('reason')),
        const SizedBox(height: 8),
        SlidingGroup(
          index: reasons.indexWhere((r) => r.$1 == _category),
          count: reasons.length,
          tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
          indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
          builder: (context, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, (id, label)) in reasons.indexed)
              tab(i, Semantics(selected: _category == id, child: PaPressable(
                onTap: () => setState(() => _category = id),
                scale: .96, semanticLabel: label,
                child: Container(
                  height: 40, padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedDefaultTextStyle(
                      duration: Motion.of(context, Motion.fast),
                      style: PaType.text(14, weight: FontWeight.w600, color: _category == id ? Colors.white : Pa.b800, height: 1),
                      child: Text(label),
                    ),
                  ]),
                ),
              ))),
          ]),
        ),
        const SizedBox(height: 14),
        _MaxLen(controller: _note, max: 500, child: PaTextField(label: c('note'), hint: c('notePh'), controller: _note, maxLines: 4)),
        const SizedBox(height: 14),
        PaButton(_busy ? c('leaving') : c('leaveCta'), kind: PaBtnKind.red, size: PaBtnSize.lg, block: true, onTap: _busy ? null : _submit),
      ]),
    );
  }
}

/// `maxLength` on a field drawn by PaTextField: trims what goes past it.
class _MaxLen extends StatefulWidget {
  const _MaxLen({required this.controller, required this.max, required this.child});
  final TextEditingController controller;
  final int max;
  final Widget child;
  @override
  State<_MaxLen> createState() => _MaxLenState();
}

class _MaxLenState extends State<_MaxLen> {
  void _clip() {
    final t = widget.controller.text;
    if (t.length > widget.max) widget.controller.value = TextEditingValue(text: t.substring(0, widget.max), selection: TextSelection.collapsed(offset: widget.max));
  }
  @override
  void initState() { super.initState(); widget.controller.addListener(_clip); }
  @override
  void dispose() { widget.controller.removeListener(_clip); super.dispose(); }
  @override
  Widget build(BuildContext context) => widget.child;
}
