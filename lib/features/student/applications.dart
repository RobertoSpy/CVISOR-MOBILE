import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/feed_strip.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'event_card.dart';
import 'event_detail.dart' show DashedBox, endOfDay;
import 'home.dart' show PaPane;
import 'presence.dart';
import 'student_common.dart';

// app/(student)/app/applications/page.tsx: the Applications tab (my applications, invitations).

final _appsKey = key('/api/applications', {'me': 1});
final _invKey = key('/api/applications/invitations');
final _teamKey = key('/api/volunteers/me');

bool _isExpired(Map<String, dynamic> a) {
  if (a['status'] != 'pending' || a['opportunityType'] == 'recrutare' || a['deadline'] == null) return false;
  final end = endOfDay(a['deadline']);
  return end != null && end < DateTime.now().millisecondsSinceEpoch;
}

String _groupOf(Map<String, dynamic> a) {
  if (a['status'] == 'interview' || (a['status'] == 'pending' && a['interviewScheduledAt'] != null)) return 'interview';
  if (a['status'] == 'accepted') return 'accepted';
  if (a['status'] == 'pending' && !_isExpired(a)) return 'pending';
  return 'closed';
}

class StudentApplicationsScreen extends ConsumerStatefulWidget {
  const StudentApplicationsScreen({super.key, this.tab, this.applicationId});
  final String? tab;
  final String? applicationId;
  @override
  ConsumerState<StudentApplicationsScreen> createState() => _StudentApplicationsScreenState();
}

class _StudentApplicationsScreenState extends ConsumerState<StudentApplicationsScreen> {
  late String _view = widget.tab == 'invitations' ? 'invitations' : 'mine';
  String? _group;
  String? _answering;
  bool _notified = false;
  String? _openedApplicationId;

  @override
  void didUpdateWidget(StudentApplicationsScreen old) {
    super.didUpdateWidget(old);
    if (widget.tab != old.tab && widget.tab == 'invitations') setState(() => _view = 'invitations');
    if (widget.applicationId != old.applicationId) _openDeepLinkedApplication();
  }

  void _openDeepLinkedApplication() {
    final id = widget.applicationId;
    if (id == null || id.isEmpty || id == _openedApplicationId) return;
    final apps = asList(ref.read(swr(_appsKey)).value);
    Map<String, dynamic>? application;
    for (final item in apps) { if (str(item['id']) == id) { application = item; break; } }
    if (application == null || !mounted) return;
    _openedApplicationId = id;
    setState(() { _view = 'mine'; _group = 'closed'; });
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _openSent(ref.read(dictProvider), application!); });
  }

  Future<void> _answerEvent(Map<String, dynamic> inv, bool accept) async {
    final d = ref.read(dictProvider);
    setState(() => _answering = 'e${inv['opportunityId']}');
    try {
      await api.post('/api/applications/invitations/${inv['opportunityId']}/${accept ? 'accept' : 'decline'}');
      toast(accept ? d.s('apps.accepted') : d.s('apps.declined'), success: true);
      revalidate(ref, _invKey);
      if (accept) revalidate(ref, _appsKey);
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : d.s('apps.answerFailed'), error: true);
    } finally {
      if (mounted) setState(() => _answering = null);
    }
  }

  Future<void> _answerTeam(Map<String, dynamic> m, bool accept) async {
    final d = ref.read(dictProvider);
    setState(() => _answering = 't${m['org_id']}');
    try {
      await api.post('/api/volunteers/invitations/${m['org_id']}/${accept ? 'accept' : 'decline'}');
      toast(accept ? d.t('myVolunteerOrgs.acceptSuccess', {'org': m['org_name']}) : d.t('myVolunteerOrgs.declineSuccess'), success: true);
      revalidate(ref, _teamKey);
    } catch (_) {
      toast(d.s('apps.answerFailed'), error: true);
    } finally {
      if (mounted) setState(() => _answering = null);
    }
  }

  (PaStTone, String, String) _status(Dict d, Map<String, dynamic> x) {
    // tone, label, the flag dot's colour key
    if (x['status'] == 'accepted') return (PaStTone.ok, truthy(x['isValidated']) ? d.s('apps.statusInCv') : d.s('apps.statusAccepted'), 'ok');
    if (_groupOf(x) == 'interview') return (PaStTone.isNew, d.s('apps.statusInterview'), 'new');
    if (x['status'] == 'rejected') return (PaStTone.bad, d.s('apps.statusRejected'), 'bad');
    if (x['status'] == 'cancelled') return (PaStTone.off, d.s('apps.statusCancelled'), 'off');
    if (x['status'] == 'withdrawn') return (PaStTone.off, d.s('apps.statusWithdrawn'), 'off');
    if (_isExpired(x)) return (PaStTone.off, d.s('apps.statusExpired'), 'off');
    return (PaStTone.info, d.s('apps.statusPending'), '');
  }

  String? _next(Dict d, Map<String, dynamic> x) {
    final g = _groupOf(x);
    if (g == 'interview') {
      if (x['interviewAttendedAt'] != null) return d.s('apps.nextInterviewDone');
      final when = x['interviewScheduledAt'] != null
          ? '${fmtDate(x['interviewScheduledAt'], 'EEE, d MMM, HH:mm', d.locale)}${str(x['interviewLocation']).isNotEmpty ? ', ${x['interviewLocation']}' : ''}' : '';
      return d.s('apps.nextInterview', {'when': when});
    }
    if (g == 'accepted') {
      return x['opportunityType'] == 'sedinta' ? d.s('apps.nextMeeting') : x['opportunityType'] == 'petrecere' ? d.s('apps.nextParty') : truthy(x['isValidated']) ? d.s('apps.nextInCv') : d.s('apps.nextAccepted');
    }
    if (g == 'pending') return d.s('apps.nextPending');
    return null;
  }

  /// The QR the card offers: the student's own when the organizer scans, the camera when the student scans.
  String? _qrFor(Map<String, dynamic> x) {
    final g = _groupOf(x);
    if (g == 'interview' && x['interviewAttendedAt'] == null && x['interviewScheduledAt'] != null) return 'show';
    if (g != 'accepted' || truthy(x['isValidated']) || x['opportunityType'] == 'petrecere') return null;
    return x['checkinMode'] == 'student_scans' ? 'scan' : 'show';
  }

  String _role(Dict d, dynamic role) => d.s('apps.roles.${role ?? 'participant'}');

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final appsV = ref.watch(swr(_appsKey));
    final invites = asList(ref.watch(swr(_invKey)).value);
    final team = asList(asMap(ref.watch(swr(_teamKey)).value)['memberships']).where((m) => m['status'] == 'invited').toList();
    final all = appsV.hasValue ? asList(appsV.value) : <Map<String, dynamic>>[];
    if (appsV.hasValue && widget.applicationId != null && _openedApplicationId != widget.applicationId) { WidgetsBinding.instance.addPostFrameCallback((_) => _openDeepLinkedApplication()); }
    if (appsV.hasValue && !_notified) {
      _notified = true;
      api.post('/api/applications/notify-expired').catchError((_) => null);
    }
    final counts = {'pending': 0, 'accepted': 0, 'interview': 0, 'closed': 0};
    for (final x in all) { counts[_groupOf(x)] = counts[_groupOf(x)]! + 1; }
    const order = ['interview', 'accepted', 'pending', 'closed'];
    final shown = all.where((x) => _group == null || _groupOf(x) == _group).toList()
      ..sort((x, y) {
        final o = order.indexOf(_groupOf(x)).compareTo(order.indexOf(_groupOf(y)));
        return o != 0 ? o : (DateTime.tryParse(str(y['created_at'])) ?? DateTime(0)).compareTo(DateTime.tryParse(str(x['created_at'])) ?? DateTime(0));
      });
    final inviteCount = invites.length + team.length;

    Widget body;
    if (_view == 'mine') {
      final tiles = [('accepted', d.s('apps.fAccepted'), Pa.e700), ('interview', d.s('apps.fInterview'), Pa.b700), ('pending', d.s('apps.fPending'), Pa.a700), ('closed', d.s('apps.fClosed'), Pa.soft)];
      final children = <Widget>[
        // `.tiles` is a grid: every tile takes the row's height, its content stays at the top.
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, (id, label, color)) in tiles.indexed) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: PaTile(value: '${counts[id]}', label: label, valueColor: color, selected: _group == id, onTap: () => setState(() => _group = _group == id ? null : id))),
          ],
        ])),
        if (_group != null) Row(children: [
          Expanded(child: Text(d.s('apps.filterNote.$_group'), style: PaType.sub)),
          PaLinkButton(d.s('apps.showAll'), onTap: () => setState(() => _group = null)),
        ]),
        if (appsV.hasError && !appsV.hasValue)
          LoadError(message: d.s('apps.loadFailed'), onRetry: () => revalidate(ref, _appsKey))
        else if (!appsV.hasValue)
          Column(children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(height: 12), const PaSkeleton(height: 150)]])
        else if (shown.isEmpty)
          PaCard(pad: true, child: Column(children: [
            Text(_group != null ? d.s('apps.empty.$_group') : d.s('apps.emptyHint'), textAlign: TextAlign.center, style: PaType.title),
            const SizedBox(height: 10),
            PaButton(d.s('apps.explore'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => context.go('/app/opportunities')),
          ]))
        else
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, x) in shown.indexed) ...[if (i > 0) const SizedBox(height: 12), PaRise(index: i % 4, child: _appCard(d, x))],
          ]),
      ];
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]]]);
    } else {
      final cards = <Widget>[
        for (final inv in invites) _inviteCard(d, inv),
        for (final m in team) _teamCard(d, m),
      ];
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (inviteCount == 0) ...[PaCard(pad: true, child: Text(d.s('apps.noInvitations'), textAlign: TextAlign.center, style: PaType.title)), const SizedBox(height: 14)],
        for (final (i, c) in cards.indexed) ...[if (i > 0) const SizedBox(height: 12), c],
        if (cards.isNotEmpty) const SizedBox(height: 14),
        Text(d.s('apps.invitationsNote'), textAlign: TextAlign.center, style: PaType.hint),
      ]);
    }

    return PaPage(
      onRefresh: () async { for (final k in [_appsKey, _invKey, _teamKey]) { revalidate(ref, k); } },
      children: [
        Text(d.s('apps.title'), style: PaType.h1),
        PaSegmentedRich(index: _view == 'mine' ? 0 : 1, onChanged: (i) => setState(() => _view = i == 0 ? 'mine' : 'invitations'), items: [
          Text('${d.s('apps.mine')} · ${all.length}'),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text('${d.s('apps.invitations')} · $inviteCount'),
            if (inviteCount > 0) ...[const SizedBox(width: 6), Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle))],
          ]),
        ]),
        PaPane(key: ValueKey(_view), child: body),
      ],
    );
  }

  Widget _appCard(Dict d, Map<String, dynamic> x) {
    final (_, label, dot) = _status(d, x);
    final when = x['eventStartDate'] != null ? '${fmtDate(x['eventStartDate'], 'EEE, d MMM', d.locale)}${x['eventTime'] != null ? ', ${x['eventTime']}' : ''}' : null;
    final qr = _qrFor(x);
    final line = _next(d, x);
    final dotColor = dot == 'ok' ? Pa.e500 : dot == 'bad' ? Pa.danger : Pa.b600;
    return PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PaPressable(
        onTap: () => context.push('/app/opportunities/${x['opportunityId']}'), scale: .99,
        child: DefaultTextStyle.merge(style: const TextStyle(color: Pa.ink), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaCover(tone: CoverTone.forType(x['opportunityType']?.toString()), banner: x['bannerUrl']?.toString(), height: 112, seed: x['opportunityId'] ?? 0,
            child: Positioned.fill(child: Stack(children: [
              Positioned(left: 12, top: 12, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 7, height: 7, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
                  const SizedBox(width: 5),
                  Text(label, style: PaType.text(12, weight: FontWeight.w700, color: Pa.b800)),
                ]),
              )),
              if (when != null) Positioned(right: 12, bottom: 12, child: CoverFlag(when)),
            ])),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${opportunityTypeLabel(d, x['opportunityType']?.toString())}${x['role'] != null ? ' · ${d.s('apps.as', {'role': _role(d, x['role'])})}' : ''}', style: PaType.hint),
              const SizedBox(height: 6),
              Text(str(x['opportunityTitle']), style: PaType.text(17, weight: FontWeight.w700, height: 1.25)),
              const SizedBox(height: 6),
              // An empty <p> has no height on the web; an empty Text would still take a line.
              if (str(x['orgName']).isNotEmpty) Text(str(x['orgName']), style: PaType.sub),
            ]),
          ),
        ])),
      ),
      Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pa.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (['rejected', 'cancelled'].contains(x['status']) && str(x['reviewNotes']).isNotEmpty) ...[
            PaNote(null, tone: PaNoteTone.blue, child: Text(': ', style: PaType.text(13.5, height: 1.4))),
            const SizedBox(height: 10),
          ],
          if (line != null) ...[
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: dot == 'ok' ? Pa.e500 : Pa.b600, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Expanded(child: Text(line, style: PaType.text(13, color: Pa.muted))),
            ]),
            const SizedBox(height: 10),
          ],
          // .rowx with a .grow button: the grow one takes the rest of the line
          Row(children: [
            if (qr != null) Expanded(child: PaButton(qr == 'scan' ? d.s('apps.qrScan') : d.s('apps.qrShow'), icon: qr == 'scan' ? 'camera' : 'qr', size: PaBtnSize.sm, block: true,
                kind: qr == 'scan' ? PaBtnKind.em : PaBtnKind.blue, onTap: () => _openQr(d, str(x['opportunityTitle']), qr))),
            if (qr != null) const SizedBox(width: 8),
            qr == null
                ? Expanded(child: PaButton(d.s('apps.viewSent'), icon: 'eye', kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true, onTap: () => _openSent(d, x)))
                : PaButton(d.s('apps.viewSent'), icon: 'eye', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _openSent(d, x)),
            if (str(x['ctaUrl']).isNotEmpty) ...[const SizedBox(width: 8), PaButton(d.s('apps.external'), icon: 'link', kind: PaBtnKind.soft, size: PaBtnSize.sm,
                onTap: () => launchUrl(Uri.parse(x['ctaUrl']), mode: LaunchMode.externalApplication))],
          ]),
        ]),
      ),
    ]));
  }

  Widget _inviteCard(Dict d, Map<String, dynamic> inv) {
    final exp = DateTime.tryParse(str(inv['expiresAt']));
    final days = exp == null ? null : (exp.difference(DateTime.now()).inMilliseconds / 86400000).ceil().clamp(0, 1 << 30);
    final busy = _answering == 'e${inv['opportunityId']}';
    return PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      AppCover(type: inv['opportunityType']?.toString(), seed: inv['opportunityId'] ?? 0, banner: inv['bannerUrl']?.toString(), height: 112,
        child: Positioned.fill(child: Stack(children: [
          Positioned(left: 12, top: 12, child: CoverFlag(d.s('apps.invitedAs', {'role': _role(d, inv['role'])}))),
          if (days != null) Positioned(right: 12, top: 12, child: CoverFlag(days <= 0 ? d.s('apps.expiresToday') : d.s('apps.expiresIn', {'n': days}), tone: days <= 1 ? 'exp' : '')),
        ])),
      ),
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // .av 52 with a 3px white border, margin-top -38
            SizedBox(width: 52, height: 14, child: OverflowBox(alignment: Alignment.bottomLeft, minHeight: 52, maxHeight: 52, child: Container(
              width: 52, height: 52, padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: PaAvatar(name: str(inv['orgName']), url: inv['orgAvatarUrl']?.toString(), size: 46, radius: 11),
            ))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PaPressable(onTap: () => context.push('/app/opportunities/${inv['opportunityId']}'), scale: 1,
                  child: Text(str(inv['opportunityTitle']), style: PaType.title.copyWith(color: Pa.ink))),
              Text('${inv['orgName']}${inv['eventStartDate'] != null ? ' · ${fmtDate(inv['eventStartDate'], 'd MMM', d.locale)}' : ''}', style: PaType.sub),
            ])),
          ]),
          const SizedBox(height: 10),
          Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
              child: Text(d.t('studentApplications.invitationText'), style: PaType.text(14, color: Pa.muted, height: 1.4))),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: PaButton(d.s('apps.accept'), block: true, onTap: busy ? null : () => _answerEvent(inv, true))),
            const SizedBox(width: 10),
            PaButton(d.s('apps.decline'), kind: PaBtnKind.soft, onTap: busy ? null : () => _answerEvent(inv, false)),
          ]),
        ]),
      ),
    ]));
  }

  Widget _teamCard(Dict d, Map<String, dynamic> m) {
    final busy = _answering == 't${m['org_id']}';
    return PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        PaAvatar(name: str(m['org_name']), size: 44, color: Pa.e700),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(m['org_name']), style: PaType.title),
          Text('${d.s('apps.invitedTeam')}${str(m['department_name']).isNotEmpty ? ' · ${m['department_name']}' : ''}', style: PaType.sub),
        ])),
      ]),
      const SizedBox(height: 10),
      Text(d.s('apps.invitedTeamText', {'role': str(m['org_role']).isNotEmpty ? ' (${m['org_role']})' : ''}), style: PaType.text(14, color: Pa.muted, height: 1.4)),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: PaButton(d.s('apps.accept'), block: true, onTap: busy ? null : () => _answerTeam(m, true))),
        const SizedBox(width: 10),
        PaButton(d.s('apps.decline'), kind: PaBtnKind.soft, onTap: busy ? null : () => _answerTeam(m, false)),
      ]),
    ]));
  }

  void _openSent(Dict d, Map<String, dynamic> x) {
    final (_, label, _) = _status(d, x);
    final role = _role(d, x['role']);
    final rows = <(String, String)>[
      (d.s('apps.sentRole'), role.isEmpty ? role : role[0].toUpperCase() + role.substring(1)),
      if (str(x['departmentName']).isNotEmpty) (d.s('apps.sentDepartment'), str(x['departmentName'])),
      (d.s('apps.sentAt'), fmtDate(x['created_at'], 'd MMMM y, HH:mm', d.locale, capitalize: false)),
      (d.s('apps.sentStatus'), label),
    ];
    showPaSheet(context, title: d.s('apps.sentTitle'), builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(str(x['opportunityTitle']), style: PaType.title.copyWith(fontSize: 17)),
          if (str(x['orgName']).isNotEmpty) Text(str(x['orgName']), style: PaType.sub),
          const SizedBox(height: 14),
          if (['rejected', 'cancelled'].contains(x['status'])) PaNote(null, tone: PaNoteTone.blue, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(x['status'] == 'cancelled' ? (d.locale == 'ro' ? 'Organizația ți-a anulat înscrierea' : 'The organization cancelled your registration') : (d.locale == 'ro' ? 'Aplicația a fost respinsă' : 'Your application was declined'), style: PaType.text(14, weight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('${d.locale == 'ro' ? 'Motiv' : 'Reason'}: ${str(x['reviewNotes']).isNotEmpty ? x['reviewNotes'] : (d.locale == 'ro' ? 'Organizația nu a adăugat un motiv.' : 'The organization did not provide a reason.')}', style: PaType.text(13.5, height: 1.4)),
          ])),
          if (['rejected', 'cancelled'].contains(x['status'])) const SizedBox(height: 14),
          PaList(children: [for (final (k, v) in rows) Container(
            constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(children: [
              Expanded(child: Text(k, style: PaType.sub)),
              const SizedBox(width: 12),
              Text(v, textAlign: TextAlign.right, style: PaType.title),
            ]),
          )]),
          const SizedBox(height: 14),
          Text(d.s('apps.sentCv'), style: PaType.text(14, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (str(x['externalResumeUrl']).isNotEmpty)
            PaPressable(
              onTap: () => launchUrl(Uri.parse(mediaUrl(x['externalResumeUrl'])), mode: LaunchMode.externalApplication), scale: .99,
              child: DashedBox(child: Row(children: [
                Container(width: 72, height: 52, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)), child: const Center(child: PaIcon('doc', color: Pa.b600))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(d.s('apps.sentCvOpen'), style: PaType.title), Text('PDF', style: PaType.sub)])),
                chevron,
              ])),
            )
          else Text(d.s('apps.sentNoCv'), style: PaType.sub),
          const SizedBox(height: 14),
          PaNote(null, tone: PaNoteTone.blue, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.s('apps.sentProfile')),
            const SizedBox(height: 8),
            PaButton(d.s('apps.sentProfileOpen'), icon: 'eye', kind: PaBtnKind.white, size: PaBtnSize.sm, onTap: () { Navigator.of(ctx).pop(); context.go('/app/profile'); }),
          ])),
        ]));
  }

  void _openQr(Dict d, String title, String mode) {
    showPaSheet(context, title: d.s('presence.title'), builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Transform.translate(offset: const Offset(0, -6), child: Text(title, style: PaType.sub)),
          const SizedBox(height: 8),
          if (mode == 'scan') ...[
            Text(d.s('presence.scanHint'), style: PaType.text(14, color: Pa.muted, height: 1.4)),
            const SizedBox(height: 14),
            const OrganizerQrScanner(),
          ] else ...[
            const Center(child: CheckinQr(size: 232)),
            const SizedBox(height: 14),
            Text(d.s('presence.showHint'), textAlign: TextAlign.center, style: PaType.text(14, color: Pa.muted, height: 1.4)),
          ],
        ]));
  }
}

/// `.seg` with rich labels (a count and a dot).
class PaSegmentedRich extends StatelessWidget {
  const PaSegmentedRich({super.key, required this.items, required this.index, required this.onChanged});
  final List<Widget> items;
  final int index;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 4),
            Expanded(child: Semantics(selected: i == index, child: PaPressable(
              onTap: () => onChanged(i), scale: 1,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200), height: 42, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: i == index ? Colors.white : Colors.transparent, borderRadius: BorderRadius.circular(12),
                    boxShadow: i == index ? const [BoxShadow(color: Color(0x1A172B63), blurRadius: 6, offset: Offset(0, 2))] : null),
                child: DefaultTextStyle(style: PaType.text(13.5, weight: FontWeight.w600, color: i == index ? Pa.b800 : Pa.soft, height: PaType.normalGeist), child: items[i]),
              ),
            ))),
          ],
        ]),
      );
}
