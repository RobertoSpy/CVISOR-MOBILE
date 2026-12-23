import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/exports/preview.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../../core/session.dart';
import '../registry/reg_kit.dart' show RegAccess;
import '../registry/reg_money.dart' show MeetingAttendance;
import 'org_b_common.dart';
import 'org_b_volunteer_sheets.dart' show OrgBStatus;
import '../../core/ui/motion.dart';

// app/(organization)/organization/opportunities/[id]/participants/page.tsx: who applied to an event
// (new, accepted, rejected), its volunteers and project manager, inviting from the team.

const _peoplePage = 50;
bool _isVolunteerRole(dynamic role) => role == 'volunteer' || role == 'project_manager';
Color _tint(int id) => orgBTints[id.abs() % orgBTints.length];
String _volName(Map<String, dynamic> v) => [v['student_name'], v['name'], v['full_name']].map((x) => str(x)).firstWhere((x) => x.isNotEmpty, orElse: () => 'Voluntar');
String _volEmail(Map<String, dynamic> v) => str(v['student_email'], str(v['email'])).toLowerCase();

class OrgBParticipantsScreen extends ConsumerStatefulWidget {
  const OrgBParticipantsScreen({super.key, required this.id, this.tab});
  final String id;
  final String? tab;
  @override
  ConsumerState<OrgBParticipantsScreen> createState() => _OrgBParticipantsScreenState();
}

class _OrgBParticipantsScreenState extends ConsumerState<OrgBParticipantsScreen> {
  List<Map<String, dynamic>> _participants = [];
  bool _readyPeople = false, _readyVolunteers = false;
  Map<String, dynamic>? _counts;
  bool _hasMore = false, _loadingPeople = false, _loadingMore = false, _loadError = false;
  int _peopleVersion = 0, _loadVersion = 0;
  Map<String, dynamic>? _opp;
  List<Map<String, dynamic>> _oppDepartments = [];
  bool _isVol = false;
  late String _tab = widget.tab == 'accepted' ? 'accepted' : 'new';
  final _query = TextEditingController();
  String _debounced = '';
  Timer? _debounce;
  String _department = 'all';
  int? _updatingId;
  Set<int> _confirmed = {};
  // A party's guests who were scanned or marked by hand: present, but nothing on their CV (`p.guest && p.attended_guest`).
  Set<int> _guestPresent = {};
  int? _markingId;
  String _rosterKey = '';
  List<Map<String, dynamic>>? _orgVolunteers;

  String get _url => '/api/organizations/opportunities/${widget.id}/participants';
  bool get _loading => !(_readyPeople && _readyVolunteers);
  bool get _closed => _opp?['status'] == 'expired' || _opp?['status'] == 'archived';

  @override
  void initState() {
    super.initState();
    _query.addListener(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 300), () {
        final q = _query.text.trim();
        if (q != _debounced) { _debounced = q; _loadPeople(true); }
      });
      setState(() {});
    });
    _loadOpp();
    _loadVolunteers();
    _loadPeople(true);
  }

  @override
  void dispose() { _debounce?.cancel(); _loadVersion++; _peopleVersion++; super.dispose(); }

  Future<void> _loadOpp() async {
    try {
      final r = asMap(await api.get('/api/organizations/opportunities/${widget.id}'));
      final opp = r['opportunity'] is Map ? asMap(r['opportunity']) : r;
      if (!mounted) return;
      setState(() => _opp = opp);
      // A recruitment's candidates are managed with the team.
      // React router.replace: the participants page gives way, the event page stays in the history.
      if (opp['type'] == 'recrutare') {
        const target = '/organization/students?status=pending';
        context.canPop() ? context.pushReplacement(target) : context.go(target);
        return;
      }
      _loadRoster();
    } catch (_) {}
    try {
      final r = asMap(await api.get('/api/departments/opportunity/${widget.id}'));
      if (mounted && r['departments'] is List) setState(() => _oppDepartments = asList(r['departments']));
    } catch (_) {}
  }

  // Volunteers are few, so all of them load at once (the server answers 100 at a time).
  Future<void> _loadVolunteers() async {
    final version = ++_loadVersion;
    try {
      final all = <Map<String, dynamic>>[];
      for (var offset = 0; offset < 1000; offset += 100) {
        final page = asMap(await api.get(_url, {'scope': 'volunteers', 'limit': 100, 'offset': offset}));
        all.addAll(asList(page['participants']));
        if (mounted) setState(() => _counts = asMap(page['counts']));
        if (!truthy(page['hasMore'])) break;
      }
      if (version != _loadVersion || !mounted) return;
      setState(() {
        _participants = [...all, ..._participants.where((p) => !_isVolunteerRole(p['role']))];
        _loadError = false;
      });
    } catch (_) {
      if (version == _loadVersion && mounted) setState(() => _loadError = true);
    } finally {
      if (version == _loadVersion && mounted) setState(() => _readyVolunteers = true);
    }
  }

  // The people of the open tab, fifty at a time; a new tab or search starts again from the first page.
  Future<void> _loadPeople(bool reset) async {
    final version = ++_peopleVersion;
    setState(() { if (reset) { _loadingPeople = true; } else { _loadingMore = true; } });
    final shown = _byTab(_participants.where((p) => !_isVolunteerRole(p['role'])).toList(), _tab).length;
    try {
      final page = asMap(await api.get(_url, {'scope': 'people', 'tab': _tab, 'q': _debounced, 'limit': _peoplePage, 'offset': reset ? 0 : shown}));
      if (version != _peopleVersion || !mounted) return;
      setState(() {
        final kept = reset ? <Map<String, dynamic>>[] : _participants.where((p) => !_isVolunteerRole(p['role'])).toList();
        final seen = kept.map((p) => toInt(p['applicationId'])).toSet();
        _participants = [..._participants.where((p) => _isVolunteerRole(p['role'])), ...kept, ...asList(page['participants']).where((p) => !seen.contains(toInt(p['applicationId'])))];
        _counts = asMap(page['counts']);
        _hasMore = truthy(page['hasMore']);
        _loadError = false;
      });
      _loadRoster();
    } catch (_) {
      if (version == _peopleVersion && mounted) setState(() => _loadError = true);
    } finally {
      if (version == _peopleVersion && mounted) setState(() { _loadingPeople = false; _loadingMore = false; _readyPeople = true; });
    }
  }

  void _fetchAll() { _loadVolunteers(); _loadPeople(true); }

  /// participants/page.tsx markGuestPresent: a party guest who was not scanned is marked present by hand (attendance
  /// only, no CV); the roster is read again after.
  Future<void> _markGuestPresent(Map<String, dynamic> p) async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.participants';
    setState(() => _markingId = toInt(p['userId']));
    try {
      await api.post<dynamic>('/api/organizations/opportunities/${widget.id}/participants/${p['userId']}/guest-present', {});
      toast(d.t('$c.toastGuestPresent'), success: true);
      await _loadRoster(force: true);
    } catch (e) {
      toast(e is ApiError ? orgBMessage(e, d.t('$c.toastFailed')) : d.t('$c.toastFailed'), error: true);
    } finally {
      if (mounted) setState(() => _markingId = null);
    }
  }

  // Who is already on the CV: scanned or confirmed (not for meetings and recruitments), 100 at a time.
  Future<void> _loadRoster({bool force = false}) async {
    final opp = _opp;
    if (opp == null || opp['type'] == 'sedinta') return;
    final ids = _participants.where((p) => !_isVolunteerRole(p['role']) && p['status'] == 'accepted').map((p) => '${p['userId']}').toList();
    final k = ids.join(',');
    if (k.isEmpty || (k == _rosterKey && !force)) return;
    _rosterKey = k;
    try {
      final parts = await Future.wait([
        for (var i = 0; i < ids.length; i += 100)
          api.get('/api/organizations/opportunities/${widget.id}/confirmation-roster', {'ids': ids.sublist(i, i + 100 > ids.length ? ids.length : i + 100).join(',')}),
      ]);
      final all = parts.expand((r) => asList(asMap(r)['participants'])).toList();
      if (mounted) {
        setState(() {
          _confirmed = all.where((p) => truthy(p['confirmed'])).map((p) => toInt(p['userId'])).toSet();
          _guestPresent = all.where((p) => truthy(p['guest']) && truthy(p['attended_guest'])).map((p) => toInt(p['userId'])).toSet();
        });
      }
    } catch (_) {}
  }

  List<Map<String, dynamic>> _byTab(List<Map<String, dynamic>> list, String which) => list.where((p) => which == 'new'
      ? p['status'] == 'pending' || p['status'] == 'interview'
      : which == 'accepted' ? p['status'] == 'accepted' : p['status'] == 'rejected').toList();

  /// The counts after one application moves to another status (moveCounts).
  Map<String, dynamic> _moveCounts(Map<String, dynamic> counts, Map<String, dynamic> p, String to) {
    final next = {...counts};
    if (p['status'] == 'pending') {
      if (p['role'] == 'volunteer') { next['pendingVolunteers'] = (toInt(next['pendingVolunteers']) - 1).clamp(0, 1 << 30); }
      else if (p['role'] != 'project_manager') { next['pendingPeople'] = (toInt(next['pendingPeople']) - 1).clamp(0, 1 << 30); }
    }
    if (_isVolunteerRole(p['role'])) return next;
    String k(dynamic s) => s == 'accepted' ? 'peopleAccepted' : s == 'rejected' ? 'peopleRejected' : 'peopleNew';
    if (k(p['status']) != k(to)) {
      next[k(p['status'])] = (toInt(next[k(p['status'])]) - 1).clamp(0, 1 << 30);
      next[k(to)] = toInt(next[k(to)]) + 1;
    }
    return next;
  }

  Future<bool> _assignRole(int userId, String currentRole, {bool quiet = false}) async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.participants';
    final newRole = currentRole == 'project_manager' ? 'volunteer' : 'project_manager';
    try {
      await api.patch('/api/organizations/opportunities/${widget.id}/volunteer-applicants/$userId/assign-role', {'role': newRole});
      if (mounted) setState(() => _participants = [for (final p in _participants) toInt(p['userId']) == userId ? {...p, 'role': newRole} : p]);
      if (!quiet) toast(newRole == 'project_manager' ? d.t('$c.toastPm') : d.t('$c.toastVolunteer'), success: true);
      return true;
    } catch (e) {
      if (!quiet) toast(e is ApiError && e.status != null ? orgBMessage(e, d.t('$c.toastRoleFailed')) : d.t('$c.toastRoleFailed'), error: true);
      return false;
    }
  }

  /// Only one project manager per event: the old one goes back to volunteer first.
  Future<bool> _makePm(Map<String, dynamic> target) async {
    final d = ref.read(dictProvider);
    final current = _participants.where((p) => p['role'] == 'project_manager' && p['userId'] != target['userId']).firstOrNull;
    if (target['role'] == 'project_manager') return true;
    if (current != null && !(await _assignRole(toInt(current['userId']), 'project_manager', quiet: true))) {
      toast(d.t('orgApp.participants.toastRoleFailed'), error: true);
      return false;
    }
    if (!(await _assignRole(toInt(target['userId']), str(target['role'], 'volunteer')))) {
      if (current != null) await _assignRole(toInt(current['userId']), 'volunteer', quiet: true);
      return false;
    }
    return true;
  }

  Future<bool> _statusChange(Map<String, dynamic> p, String action, [String? reason]) async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.participants';
    final userId = toInt(p['userId']);
    if (mounted) setState(() => _updatingId = userId);
    try {
      var url = '/api/organizations/opportunities/${widget.id}/participants/$userId/status';
      Map<String, dynamic> body = {'status': action == 'accept' ? 'accepted' : 'rejected', 'reason': reason};
      // A volunteer's pending application is decided on the volunteer route (department, team).
      if (_isVolunteerRole(p['role']) && p['status'] != 'accepted') {
        url = '/api/organizations/opportunities/${widget.id}/volunteer-applicants/$userId/$action';
        body = {'reviewNotes': reason, 'departmentId': p['departmentId']};
      }
      await api.patch(url, body);
      final mapped = action == 'accept' ? 'accepted' : 'rejected';
      if (mounted) { setState(() {
        _participants = [for (final x in _participants) toInt(x['userId']) == userId ? {...x, 'status': mapped} : x];
        if (_counts != null) _counts = _moveCounts(_counts!, p, mapped);
        if (mapped == 'rejected' && p['status'] != 'rejected' && _opp != null) {
          _opp = {..._opp!, 'participant_count': (toInt(_opp!['participant_count']) - 1).clamp(0, 1 << 30)};
        }
      }); }
      toast(action == 'accept' ? d.t('$c.toastAccepted') : p['status'] == 'accepted' ? d.t('$c.toastRemoved') : d.t('$c.toastRejected'), success: true);
      _loadRoster(force: true);
      return true;
    } catch (e) {
      toast(e is ApiError && e.status != null ? orgBMessage(e, d.t('$c.toastFailed')) : d.t('$c.toastNetwork'), error: true);
      return false;
    } finally {
      if (mounted) setState(() => _updatingId = null);
    }
  }

  int get _pendingCount => _counts == null ? 0 : toInt(_isVol ? _counts!['pendingVolunteers'] : _counts!['pendingPeople']);

  Future<bool> _acceptAll() async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.participants';
    final pending = _pendingCount;
    try {
      final r = asMap(await api.put('/api/organizations/opportunities/${widget.id}/participants/accept-all', {'role': _isVol ? 'volunteer' : 'participant'}));
      _fetchAll();
      final n = r['acceptedCount'];
      if (n is num && n < pending) {
        if (n == 0) { toast(d.t('$c.toastAcceptAllFailed'), error: true); }
        else { toast('⚠️ ${d.t('$c.toastAcceptAllPartial', {'n': n, 'total': pending})}'); }
      } else {
        toast(d.t('$c.toastAcceptAll'), success: true);
      }
      _loadRoster(force: true);
      return true;
    } catch (_) {
      toast(d.t('$c.toastAcceptAllFailed'), error: true);
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> _fetchOrgVolunteers() async {
    if (_orgVolunteers != null && _orgVolunteers!.isNotEmpty) return _orgVolunteers!;
    try {
      final r = await api.get('/api/volunteers/org', {'status': 'active'});
      _orgVolunteers = r is Map && r['volunteers'] is List ? asList(r['volunteers']) : r is List ? asList(r) : [];
    } catch (_) {
      _orgVolunteers = [];
    }
    return _orgVolunteers!;
  }

  // ── Sheets ───────────────────────────────────────────────────────────────

  Future<void> _openReject(Map<String, dynamic> p) async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.participants';
    await showPaSheet(context, title: p['status'] == 'accepted' ? d.t('$c.removeTitle') : d.t('$c.rejectTitle'),
        builder: (ctx) => _RejectSheet(p: p, onConfirm: (reason) => _statusChange(p, 'reject', reason)));
  }

  Future<void> _openAcceptAll() async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.participants';
    final n = _pendingCount;
    await showPaSheet(context, title: d.t('$c.acceptAllTitle'), builder: (ctx) => _AcceptAllSheet(
      body: d.t('$c.acceptAllBody', {'n': n, 'who': _isVol ? d.t('$c.whoVolunteers') : d.t('$c.whoParticipants')}), onConfirm: _acceptAll));
  }

  Future<void> _openPm() async {
    final d = ref.read(dictProvider);
    await showPaSheet(context, title: d.t('orgApp.participants.pmPick'), builder: (ctx) => _PmSheet(
      candidates: () => _participants.where((p) => _isVolunteerRole(p['role']) && truthy(p['isOrgMember']) && p['status'] == 'accepted').toList(),
      pm: () => _participants.where((p) => p['role'] == 'project_manager' && p['status'] == 'accepted').firstOrNull,
      makePm: _makePm, removePm: (pm) => _assignRole(toInt(pm['userId']), 'project_manager'),
    ));
  }

  Future<void> _openInvite() async {
    final d = ref.read(dictProvider);
    await showPaSheet(context, title: d.t('orgApp.participants.inviteTitle'), builder: (ctx) => _InviteSheet(
      oppId: widget.id, load: _fetchOrgVolunteers, participants: _participants, onSent: _fetchAll,
    ));
  }

  // ── Rows ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.participants';
    // A meeting has no sign-ups: its people are the active members, present by QR. Its attendance is shown instead
    // (the same as in Registru → Activitate → Ședințe).
    final meetingOrg = toInt(_opp?['user_id'] ?? ref.watch(sessionProvider).user?.id);
    if (_opp?['type'] == 'sedinta' && meetingOrg > 0) {
      return PaPage(children: [
        Row(children: [
          PaBack(href: '/organization/opportunities/${widget.id}'),
          const SizedBox(width: 12),
          Expanded(child: Text(str(_opp?['title'], d.t('$c.title')), style: PaType.stitle)),
        ]),
        MeetingAttendance(access: RegAccess({'org_id': meetingOrg, 'is_org': true}), meeting: {'opportunity_id': widget.id}),
        const SizedBox(height: 110),
      ]);
    }
    String fmtDay(dynamic v) => orgBDate(v, 'd MMM', d.locale);
    final q = orgBFold(_query.text.trim());
    bool matches(Map<String, dynamic> p) => q.isEmpty || orgBFold('${p['name'] ?? ''} ${p['email'] ?? ''} ${p['headline'] ?? ''}').contains(q);
    final people = _participants.where((p) => !_isVolunteerRole(p['role'])).toList();
    final volunteers = _participants.where((p) => _isVolunteerRole(p['role'])).toList();
    final shownPeople = _byTab(people, _tab);
    final teamVolunteers = volunteers.where((p) => truthy(p['isOrgMember'])).toList();
    final externalVolunteers = volunteers.where((p) => !truthy(p['isOrgMember'])).toList();
    bool inDept(Map<String, dynamic> p) => _department == 'all' || '${p['departmentId']}' == _department || p['departmentName'] == _department;
    final pm = volunteers.where((p) => p['role'] == 'project_manager' && p['status'] == 'accepted').firstOrNull;
    final departments = <String, String>{};
    for (final x in _oppDepartments) { departments['${x['id']}'] = str(x['name']); }
    for (final p in volunteers) {
      if (p['departmentId'] != null || str(p['departmentName']).isNotEmpty) {
        departments[p['departmentId'] != null ? '${p['departmentId']}' : str(p['departmentName'])] = str(p['departmentName']).isEmpty ? 'Departament' : str(p['departmentName']);
      }
    }
    final spots = toInt(_opp?['available_spots']);
    final spotsLeft = spots > 0 ? (spots - toInt(_opp?['participant_count'])).clamp(0, 1 << 30) : null;

    Widget? statusPill(Map<String, dynamic> p, {String? status}) {
      final st = status ?? p['status'];
      if (st == 'accepted') {
        final id = toInt(p['userId']);
        if (_confirmed.contains(id)) return PaStatus(d.t('$c.present'), tone: PaStTone.ok);
        if (_guestPresent.contains(id)) return PaStatus(d.t('$c.presentGuest'), tone: PaStTone.ok);
        if (_opp?['type'] == 'petrecere' && !_isVolunteerRole(p['role'])) {
          return PaButton(d.t('$c.markPresent'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _markingId == id ? null : () => _markGuestPresent(p));
        }
        return PaStatus(d.t('$c.notScanned'), tone: PaStTone.off);
      }
      if (p['interviewScheduledAt'] != null) return PaStatus(d.t('$c.interview', {'date': fmtDay(p['interviewScheduledAt'])}));
      return null;
    }
    Widget? withdrew(Map<String, dynamic> p) {
      final n = toInt(p['withdrawCount']);
      return n > 0 ? PaStatus(n == 1 ? d.t('$c.withdrewOnce') : d.t('$c.withdrewTimes', {'n': n}), tone: PaStTone.warn) : null;
    }

    Widget? actions(Map<String, dynamic> p, {required bool removable}) {
      if (_closed) return null;
      final busy = _updatingId == toInt(p['userId']);
      if (p['status'] == 'pending' || p['status'] == 'interview') {
        return Row(children: [
          Expanded(child: PaButton(d.t('$c.accept'), kind: PaBtnKind.em, size: PaBtnSize.sm, block: true, onTap: busy ? null : () => _statusChange(p, 'accept'))),
          const SizedBox(width: 6),
          Expanded(child: PaButton(d.t('$c.reject'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true, onTap: busy ? null : () => _openReject(p))),
        ]);
      }
      if (p['status'] == 'accepted' && removable) {
        return Row(children: [Expanded(child: PaButton(d.t('$c.remove'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true, onTap: busy ? null : () => _openReject(p)))]);
      }
      return null;
    }

    Widget who(Map<String, dynamic> p, String sub, List<Widget> pills) => PaPressable(
          onTap: () => context.push('/organization/students/${p['userId']}'), scale: .99, semanticLabel: '${d.t('$c.profile')}: ${p['name']}',
          child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            OrgBAv(name: str(p['name'], str(p['email'])), url: p['avatarUrl']?.toString(), size: 42, fontSize: 14, color: _tint(toInt(p['userId']))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(p['name'], str(p['email'])), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.title.copyWith(color: Pa.ink)),
              Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
              if (pills.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: orgBChips(gap: 6, pills)),
            ])),
          ]),
        );

    Widget row(Widget link, {Widget? resume, Widget? report, Widget? acts}) => Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (resume == null) Row(children: [Expanded(child: link), if (report != null) ...[const SizedBox(width: 12), report]])
            else ...[link, const SizedBox(height: 10), Row(children: [resume, if (report != null) ...[const SizedBox(width: 12), report]])],
            if (acts != null) Padding(padding: const EdgeInsets.only(top: 10, left: 54), child: acts),
          ]),
        );

    Widget personRow(Map<String, dynamic> p) {
      final sub = [str(p['headline'], str(p['email'])), if (p['appliedAt'] != null) d.t('$c.applied', {'date': fmtDay(p['appliedAt'])})].where((x) => x.isNotEmpty).join(' · ');
      final pills = <Widget>[?statusPill(p), ?withdrew(p), if (str(p['departmentName']).isNotEmpty) PaStatus(str(p['departmentName']))];
      return row(
        who(p, sub, pills),
        resume: str(p['externalResumeUrl']).isNotEmpty ? PaPressable(
          onTap: () async {
            final source = str(p['externalResumeUrl']);
            final path = Uri.parse(source).path;
            if (path.startsWith('/api/upload/resumes/') || path.startsWith('/uploads/resumes/')) {
              try { await previewUploadedCv(context, source, str(p['name'], 'Student')); } catch (e) { toast('$e', error: true); }
            } else { await launchUrl(Uri.parse(mediaUrl(source)), mode: LaunchMode.externalApplication); }
          },
          child: OrgBStatus(d.t('$c.resume'), icon: 'doc'),
        ) : null,
        report: PaIconButton('flag', small: true, flat: true, color: Pa.soft, label: d.t('$c.report', {'name': p['name']}),
            onTap: () => openReportSheet(context, ref, type: 'student', id: toInt(p['userId']), name: str(p['name']))),
        acts: actions(p, removable: true),
      );
    }

    Widget volunteerRow(Map<String, dynamic> p) {
      final sub = [str(p['departmentName']), str(p['headline'])].where((x) => x.isNotEmpty).join(' · ');
      final pills = <Widget>[
        if (p['status'] == 'accepted') PaStatus(p['role'] == 'project_manager' ? d.t('$c.rolePm') : d.t('$c.roleVolunteer'), tone: PaStTone.ok),
        if (p['status'] == 'rejected') PaStatus(d.t('$c.rejected'), tone: PaStTone.off),
        ?statusPill(p, status: p['status'] == 'accepted' ? 'pending' : p['status']),
        ?withdrew(p),
      ];
      final showPills = withdrew(p) != null || p['status'] != 'pending';
      return row(who(p, sub.isEmpty ? str(p['email']) : sub, showPills ? pills : const []), acts: actions(p, removable: p['role'] != 'project_manager'));
    }

    // Rule 10: rows move to their new place when a filter or a status change reorders them.
    Widget list(List<Map<String, dynamic>> items, Widget Function(Map<String, dynamic>) row) => OrgBList(children: [
          AnimatedReorderList<Map<String, dynamic>>(items: items, keyOf: (p) => '${p['userId']}-${p['id'] ?? ''}', separator: orgBSep, itemBuilder: (_, p) => row(p)),
        ]);

    final teamShown = teamVolunteers.where((p) => p['userId'] != pm?['userId'] && inDept(p) && matches(p)).toList();
    final externalShown = externalVolunteers.where((p) => inDept(p) && matches(p)).toList();
    final counts = _counts;

    Widget countChip(String id, String label, int n) => Semantics(selected: _tab == id, child: PaPressable(
          onTap: () { if (_tab != id) { setState(() => _tab = id); _loadPeople(true); } }, scale: .96, semanticLabel: label,
          child: Container(
            height: 40, padding: const EdgeInsets.symmetric(horizontal: 16),
            // The fill and the outline come from the SlidingGroup around the chips (rule 2).
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.transparent)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              // `.chip`: an inline-flex row with `gap: 6px` (the space after the label collapses); `font: 600 14px` resets the line height to Geist's normal.
              Text(label, style: PaType.text(14, weight: FontWeight.w600, color: _tab == id ? Colors.white : Pa.b800, height: PaType.normalGeist)),
              const SizedBox(width: 6),
              Opacity(opacity: .7, child: AnimatedNumberText('$n', style: PaType.text(14, weight: FontWeight.w600, color: _tab == id ? Colors.white : Pa.b800, height: PaType.normalGeist))),
            ]),
          ),
        ));

    final pane = !_isVol
        ? orgBStack(gap: 14, key: const ValueKey('participants'), [
            SlidingGroup(
              index: const ['new', 'accepted', 'rejected'].indexOf(_tab), count: 3,
              indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
              tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              builder: (_, tab) => orgBChips([
                tab(0, countChip('new', d.t('$c.new'), toInt(counts?['peopleNew']))),
                tab(1, countChip('accepted', d.t('$c.accepted'), toInt(counts?['peopleAccepted']))),
                tab(2, countChip('rejected', d.t('$c.rejected'), toInt(counts?['peopleRejected']))),
              ]),
            ),
            if (_tab == 'accepted' && _opp?['type'] != 'sedinta' && toInt(counts?['peopleAccepted']) > 0) PaNote(null, child: Row(children: [
              Expanded(child: Text(d.t('$c.manualNote'))),
              const SizedBox(width: 10),
              PaButton(d.t('$c.manualCta'), kind: PaBtnKind.white, size: PaBtnSize.sm, onTap: () => context.push('/organization/opportunities/${widget.id}/confirmare')),
            ])),
            if (_loadingPeople && !_loadingMore) const PaSkeleton(height: 220)
            else if (shownPeople.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 20), child: Text(
                _tab == 'new' ? d.t('$c.emptyNew') : _tab == 'accepted' ? d.t('$c.emptyAccepted') : d.t('$c.emptyRejected'), textAlign: TextAlign.center, style: PaType.sub.copyWith(fontSize: 14)))
            else ...[
              list(shownPeople, personRow),
              if (_hasMore) PaButton(d.t('$c.more'), kind: PaBtnKind.soft, block: true, onTap: _loadingMore ? null : () => _loadPeople(false)),
            ],
          ])
        : orgBStack(gap: 14, key: const ValueKey('volunteers'), [
            orgBStack([
              Text(d.t('$c.pm'), style: PaType.h3),
              if (pm != null) Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: Pa.e300, width: cssBorder(context, 1.5)),
                    gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.e50, Colors.white])),
                child: Row(children: [
                  OrgBAv(name: str(pm['name'], str(pm['email'])), url: pm['avatarUrl']?.toString(), size: 48, color: _tint(toInt(pm['userId']))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(pm['name']), style: PaType.text(16, weight: FontWeight.w700, color: Pa.ink)),
                    Text('${d.t('$c.pmRole')}${str(pm['departmentName']).isNotEmpty ? ' · ${pm['departmentName']}' : ''}', style: PaType.text(13, color: Pa.e800)),
                  ])),
                  if (!_closed) ...[const SizedBox(width: 12), PaButton(d.t('$c.pmChange'), kind: PaBtnKind.white, size: PaBtnSize.sm, onTap: _openPm)],
                ]),
              )
              else if (_closed) Text(d.t('$c.noPm'), style: PaType.sub)
              else PaPressable(onTap: _openPm, scale: .99, child: OrgBDashed(color: Pa.b300, radius: 20, child: Container(
                width: double.infinity, padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  const PaIco('plus'),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.t('$c.pmPick'), style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink)),
                    Text(d.t('$c.pmPickSub'), style: PaType.sub),
                  ])),
                ]),
              ))),
            ]),
            if (departments.isNotEmpty) orgBChips(gap: 6, [
              OrgBSelect(chip: true, value: _department, title: d.t('$c.allDepartments'), onChanged: (v) => setState(() => _department = v), options: [
                ('all', d.t('$c.allDepartments'), false),
                for (final e in departments.entries) (e.key, e.value, false),
              ]),
            ]),
            orgBStack([
              Row(children: [
                Expanded(child: Text(d.t('$c.fromTeam'), style: PaType.h3)),
                if (!_closed) PaButton(d.t('$c.invite'), size: PaBtnSize.sm, onTap: _openInvite),
              ]),
              if (teamShown.isNotEmpty) list(teamShown, volunteerRow) else Text(d.t('$c.noVolunteers'), style: PaType.sub),
            ]),
            if (externalShown.isNotEmpty) orgBStack([
              Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                Expanded(child: Text(d.t('$c.external'), style: PaType.h3)),
                Text(d.t('$c.externalSub'), style: PaType.hint),
              ]),
              list(externalShown, volunteerRow),
              Text(d.t('$c.externalHint'), style: PaType.hint),
            ]),
          ]);

    final children = <Widget>[
      Row(children: [
        PaBack(href: '/organization/opportunities/${widget.id}'),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(_opp?['title']).isEmpty ? d.t('$c.title') : str(_opp?['title']), style: PaType.stitle),
          if (spotsLeft != null) ...[const SizedBox(height: 2), AnimatedNumberText(d.t('$c.spots', {'free': spotsLeft, 'total': spots}), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub)],
        ])),
      ]),
      if (_closed) PaNote(_opp?['status'] == 'archived' ? d.t('$c.closedArchived') : d.t('$c.closedExpired'), tone: PaNoteTone.blue),
      PaSegmented(
        counting: true,
        items: [d.t('$c.participantsTab', {'n': toInt(counts?['peopleAll'])}), d.t('$c.volunteersTab', {'n': volunteers.length})],
        index: _isVol ? 1 : 0, onChanged: (i) => setState(() => _isVol = i == 1),
      ),
      PaSearchField(hint: d.t('$c.search'), controller: _query),
      if (_loadError) OrgBLoadError(message: d.t('$c.loadFailed'), onRetry: _fetchAll)
      else if (_loading) const PaSkeleton(height: 260)
      else DirectionalSwitcher(index: _isVol ? 1 : 0, child: pane),
      const SizedBox(height: 110),
    ];

    return Stack(children: [
      PaPage(onRefresh: () async => _fetchAll(), children: children),
      if (!_loading && !_closed && _pendingCount > 1 && (_isVol || _tab == 'new'))
        OrgBActionBar(card: false, child: PaButton(d.t('$c.acceptAll', {'n': _pendingCount}), size: PaBtnSize.lg, block: true, onTap: _openAcceptAll)),
    ]);
  }
}

class _RejectSheet extends ConsumerStatefulWidget {
  const _RejectSheet({required this.p, required this.onConfirm});
  final Map<String, dynamic> p;
  final Future<bool> Function(String? reason) onConfirm;
  @override
  ConsumerState<_RejectSheet> createState() => _RejectSheetState();
}

class _RejectSheetState extends ConsumerState<_RejectSheet> {
  final _reason = TextEditingController();
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.participants';
    final accepted = widget.p['status'] == 'accepted';
    return orgBSheetBody([
      Text(d.t('$c.rejectBody', {'name': str(widget.p['name'])}), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      ValueListenableBuilder(valueListenable: _reason, builder: (_, _, _) => orgBChips([
        for (final r in d.list('$c.rejectReasons')) PaChip(r, selected: _reason.text == r, onTap: () => _reason.text = _reason.text == r ? '' : r),
      ])),
      OrgBField(label: d.t('$c.reasonLabel'), child: OrgBInput(controller: _reason, minLines: 3, maxLength: 500, hint: d.t('$c.reasonPh'))),
      PaButton(_busy ? d.t('$c.working') : accepted ? d.t('$c.remove') : d.t('$c.reject'), kind: PaBtnKind.red, size: PaBtnSize.lg, block: true,
          onTap: _busy ? null : () async {
            setState(() => _busy = true);
            final ok = await widget.onConfirm(_reason.text.isEmpty ? null : _reason.text);
            if (!mounted || !context.mounted) return;
            setState(() => _busy = false);
            if (ok) Navigator.of(context).pop();
          }),
    ]);
  }
}

class _AcceptAllSheet extends ConsumerStatefulWidget {
  const _AcceptAllSheet({required this.body, required this.onConfirm});
  final String body;
  final Future<bool> Function() onConfirm;
  @override
  ConsumerState<_AcceptAllSheet> createState() => _AcceptAllSheetState();
}

class _AcceptAllSheetState extends ConsumerState<_AcceptAllSheet> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.participants';
    return orgBSheetBody([
      Text(widget.body, style: PaType.text(14, color: Pa.muted, height: 1.5)),
      Row(children: [
        PaButton(d.t('$c.cancel'), kind: PaBtnKind.soft, onTap: _busy ? null : () => Navigator.of(context).pop()),
        const SizedBox(width: 10),
        Expanded(child: PaButton(_busy ? d.t('$c.working') : d.t('$c.confirm'), kind: PaBtnKind.em, block: true, onTap: _busy ? null : () async {
          setState(() => _busy = true);
          final ok = await widget.onConfirm();
          if (!mounted || !context.mounted) return;
          setState(() => _busy = false);
          if (ok) Navigator.of(context).pop();
        })),
      ]),
    ]);
  }
}

class _PmSheet extends ConsumerStatefulWidget {
  const _PmSheet({required this.candidates, required this.pm, required this.makePm, required this.removePm});
  final List<Map<String, dynamic>> Function() candidates;
  final Map<String, dynamic>? Function() pm;
  final Future<bool> Function(Map<String, dynamic>) makePm;
  final Future<bool> Function(Map<String, dynamic>) removePm;
  @override
  ConsumerState<_PmSheet> createState() => _PmSheetState();
}

class _PmSheetState extends ConsumerState<_PmSheet> {
  bool _busy = false;
  Future<void> _run(Future<bool> Function() f) async {
    setState(() => _busy = true);
    final ok = await f();
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.participants';
    final list = widget.candidates();
    final pm = widget.pm();
    return orgBSheetBody([
      Text(d.t('$c.pmOnlyTeam'), style: PaType.hint),
      if (list.isEmpty) Text(d.t('$c.pmNone'), style: PaType.sub)
      else Column(children: [
        for (final p in list) Builder(builder: (_) {
          final on = p['role'] == 'project_manager';
          return Semantics(selected: on, child: Material(color: Colors.transparent, child: PressScale(child: InkWell(
            onTap: _busy ? null : () => _run(() => widget.makePm(p)), hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minHeight: 62), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                OrgBAv(name: str(p['name'], str(p['email'])), url: p['avatarUrl']?.toString(), size: 40, fontSize: 14, color: _tint(toInt(p['userId']))),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(str(p['name']), style: PaType.title.copyWith(color: Pa.ink)),
                  Text(str(p['departmentName'], str(p['email'])), style: PaType.sub),
                ])),
                if (on) const PaIcon('check', size: 22, color: Pa.e600, strokeWidth: 2.4),
              ]),
            ),
          ))));
        }),
      ]),
      if (pm != null) PaButton(d.t('$c.pmRemove'), kind: PaBtnKind.soft, block: true, onTap: _busy ? null : () => _run(() => widget.removePm(pm))),
    ]);
  }
}

class _InviteSheet extends ConsumerStatefulWidget {
  const _InviteSheet({required this.oppId, required this.load, required this.participants, required this.onSent});
  final String oppId;
  final Future<List<Map<String, dynamic>>> Function() load;
  final List<Map<String, dynamic>> participants;
  final VoidCallback onSent;
  @override
  ConsumerState<_InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends ConsumerState<_InviteSheet> {
  List<Map<String, dynamic>>? _team;
  final List<String> _picked = [];
  final _email = TextEditingController();
  String _search = '';
  bool _inviting = false;

  @override
  void initState() {
    super.initState();
    widget.load().then((v) { if (mounted) setState(() => _team = v); });
  }

  String get _typed => _email.text.trim();
  bool get _invalid => _typed.isNotEmpty && !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_typed);
  List<String> get _emails => {..._picked, if (!_invalid && _typed.isNotEmpty) _typed.toLowerCase()}.toList();

  Future<void> _send() async {
    final d = ref.read(dictProvider);
    const c = 'orgApp.participants';
    final emails = _emails;
    if (emails.isEmpty) return;
    setState(() => _inviting = true);
    var sent = 0;
    for (final email in emails) {
      try {
        await api.post('/api/organizations/opportunities/${widget.oppId}/volunteers/by-email', {'email': email});
        sent++;
      } catch (e) {
        toast(e is ApiError && e.status != null ? orgBMessage(e, d.t('$c.inviteFailed', {'email': email})) : d.t('$c.inviteFailed', {'email': email}), error: true);
      }
    }
    if (!mounted) return;
    setState(() => _inviting = false);
    if (sent > 0) { toast(d.t('$c.inviteSent'), success: true); widget.onSent(); }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.participants';
    final team = _team;
    final shown = (team ?? const <Map<String, dynamic>>[]).where((v) => _search.trim().isEmpty || orgBFold('${_volName(v)} ${_volEmail(v)} ${v['department_name'] ?? ''}').contains(orgBFold(_search.trim()))).toList();
    final count = _emails.length;
    return orgBSheetBody([
      Container(
        constraints: const BoxConstraints(minHeight: 48), padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          const PaIcon('search', size: 20, color: Pa.soft),
          const SizedBox(width: 8),
          Expanded(child: TextField(
            onChanged: (v) => setState(() => _search = v),
            style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink, height: PaType.normalGeist),
            decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: d.t('$c.inviteSearch'), hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: PaType.normalGeist)),
          )),
        ]),
      ),
      if (team == null) const PaSkeleton(height: 180)
      else if (team.isEmpty) Text(d.t('$c.teamEmpty'), style: PaType.sub)
      else ConstrainedBox(constraints: const BoxConstraints(maxHeight: 320), child: SingleChildScrollView(child: AnimatedReorderList<Map<String, dynamic>>(
        items: shown,
        keyOf: (v) => v['student_id'] ?? v['user_id'] ?? v['id'] ?? _volEmail(v),
        itemBuilder: (_, v) {
          final email = _volEmail(v);
          final vid = toInt(v['student_id'] ?? v['user_id'] ?? v['id']);
          final ids = [v['student_id'], v['user_id'], v['id']].where((x) => x != null).map((x) => toInt(x)).toSet();
          final already = widget.participants.any((p) => (str(p['email']).isNotEmpty && str(p['email']).toLowerCase() == email) || ids.contains(toInt(p['userId'])));
          final on = _picked.contains(email);
          final sub = [str(v['org_role'], str(v['role_title'])), str(v['department_name'])].where((x) => x.isNotEmpty).join(' · ');
          return Semantics(selected: on, child: Material(color: Colors.transparent, child: PressScale(child: InkWell(
            onTap: already || email.isEmpty ? null : () => setState(() => on ? _picked.remove(email) : _picked.add(email)),
            hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minHeight: 62), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                OrgBBox(on: on),
                const SizedBox(width: 12),
                OrgBAv(name: _volName(v), url: v['avatar_url']?.toString(), size: 40, fontSize: 14, color: _tint(vid)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_volName(v), style: PaType.title.copyWith(color: Pa.ink)),
                  Text(sub.isEmpty ? email : sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
                ])),
                if (already) ...[const SizedBox(width: 12), PaStatus(d.t('$c.already'), tone: PaStTone.off)],
              ]),
            ),
          ))));
        },
      ))),
      OrgBField(
        label: d.t('$c.inviteEmail'), hint: _invalid ? d.t('$c.inviteEmailInvalid') : null, hintColor: Pa.danger,
        child: OrgBInput(controller: _email, maxLength: 255, keyboard: TextInputType.emailAddress, hint: 'nume@student.uaic.ro', invalid: _invalid, onChanged: (_) => setState(() {}),
            onSubmitted: () { if (_emails.isNotEmpty && !_inviting && !_invalid) _send(); }),
      ),
      Text(d.t('$c.inviteHint'), style: PaType.hint),
      PaButton(_inviting ? d.t('$c.working') : count == 0 ? d.t('$c.invitePick') : count == 1 ? d.t('$c.inviteCtaOne') : d.t('$c.inviteCta', {'n': count}),
          size: PaBtnSize.lg, block: true, onTap: count == 0 || _inviting || _invalid ? null : _send),
    ]);
  }
}
