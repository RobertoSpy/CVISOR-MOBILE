import '../../core/ui/motion.dart';
import 'package:dio/dio.dart' show FormData;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../common/badges.dart' show badgeEmoji, badgeName;
import '../common/image_lightbox.dart';
import '../organization/org_a_modals.dart' show showBadgeUnlock;
import '../shells.dart';
import 'event_card.dart';
import 'student_common.dart';

// app/(student)/app/opportunities/[id]/page.tsx

const competencies = {1: 'Tech & Digital Skills', 2: 'Leadership', 3: 'Teamwork', 4: 'Communication', 5: 'Professionalism', 6: 'Career Development', 7: 'Critical Thinking', 8: 'Equity & Inclusion'};

/// eventDisplay.contentRows: a content field as rows (list, text with lines, {text}).
List<dynamic> contentRows(dynamic field) {
  if (field == null) return const [];
  if (field is List) return field.where((i) => i is String ? i.trim().isNotEmpty : (i is Map && i.values.any((v) => v != null && '$v'.isNotEmpty))).toList();
  if (field is String) return field.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  if (field is Map && field['text'] is String) return (field['text'] as String).split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  return const [];
}

String resolvedAudience(Map<String, dynamic> o) {
  if (o['type'] == 'anunt') return 'all';
  if (o['audience'] == 'students' || o['audience'] == 'all') return o['audience'];
  return o['type'] == 'recrutare' ? 'students' : 'all';
}

bool countsInCv(Map<String, dynamic> o) => o['type'] != null && o['type'] != 'petrecere' && o['type'] != 'sedinta';
bool isTicketed(Map<String, dynamic> o) => o['type'] == 'petrecere' && str(o['cta_url']).isNotEmpty;

int? endOfDay(dynamic v) => endOfRomanianDay(v)?.millisecondsSinceEpoch;

/// The public address of the site, for shared links.
String get publicSite => Env.siteBase;

class StudentEventScreen extends ConsumerStatefulWidget {
  const StudentEventScreen({super.key, required this.id, this.source});
  final String id;
  final String? source;
  @override
  ConsumerState<StudentEventScreen> createState() => _StudentEventScreenState();
}

class _StudentEventScreenState extends ConsumerState<StudentEventScreen> {
  Map<String, dynamic>? _opp;
  bool _loading = true, _notFound = false, _failed = false;
  bool _applied = false, _busy = false, _expanded = false;
  String? _status, _appliedRole;
  List<int> _appliedDepts = [];
  List<Map<String, dynamic>> _depts = [];
  int? _count;
  String _role = 'participant';
  int? _openFaq;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _failed = false; _notFound = false; });
    try {
      final data = asMap(await api.get('/api/students/opportunities/${widget.id}', widget.source != null ? {'source': widget.source} : null));
      final o = data['opportunity'] is Map ? asMap(data['opportunity']) : data;
      final roles = o['type'] == 'recrutare' ? ['volunteer'] : (o['recruiting_roles'] is List && (o['recruiting_roles'] as List).isNotEmpty) ? (o['recruiting_roles'] as List).map((e) => '$e').toList() : ['participant'];
      if (mounted) { setState(() {
        _opp = o;
        _count = o['participant_count'] == null ? null : toInt(o['participant_count']);
        _applied = truthy(data['applied']);
        _status = data['applicationStatus']?.toString();
        _role = roles.first;
      }); }
      if (o['type'] == 'recrutare' || (o['recruiting_roles'] is List && (o['recruiting_roles'] as List).contains('volunteer'))) {
        final orgId = str(o['organization_id'] ?? o['user_id']);
        try {
          final depts = asList(asMap(await api.get('/api/departments/opportunity/${widget.id}'))['departments']);
          if (depts.isNotEmpty) {
            if (mounted) setState(() => _depts = depts);
          } else if (orgId.isNotEmpty) {
            final pub = asList(asMap(await api.get('/api/departments/public/$orgId'))['departments']);
            if (mounted) setState(() => _depts = pub);
          }
        } catch (_) {
          if (orgId.isNotEmpty) {
            try { final pub = asList(asMap(await api.get('/api/departments/public/$orgId'))['departments']); if (mounted) setState(() => _depts = pub); } catch (_) {}
          }
        }
      }
      try {
        final apps = asList(await api.get('/api/applications', {'me': 1}));
        final mine = apps.where((a) => '${a['opportunityId']}' == '${o['id']}').toList();
        if (mounted && mine.isNotEmpty) {
          setState(() {
            _applied = true;
            _status = mine.first['status']?.toString();
            _appliedRole = mine.first['role']?.toString();
            _appliedDepts = mine.map((a) => toInt(a['departmentId'])).where((d) => d > 0).toList();
          });
        }
      } catch (_) {}
    } catch (e) {
      if (!mounted) return;
      setState(() { if (e is ApiError && e.status == 404) { _notFound = true; } else { _failed = true; } _opp = null; });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _apply(String role, int? deptId, String? resume) async {
    final d = ref.read(dictProvider);
    setState(() => _busy = true);
    try {
      final data = asMap(await api.post('/api/applications', {'opportunityId': widget.id, 'role': role, 'departmentId': deptId, 'externalResumeUrl': resume}));
      if (mounted) { setState(() {
        _applied = true; _status = 'pending'; _appliedRole = role;
        if (deptId != null) _appliedDepts = [..._appliedDepts, deptId];
        if (data['participantCount'] != null) _count = toInt(data['participantCount']);
      }); }
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      toast(d.s('event.appliedToast'), success: true);
      // page.tsx:177-182: the first badge opens the congratulations card, the rest are toasts.
      final badges = asList(data['unlockedBadges']).map(asMap).toList();
      for (final b in badges.skip(1)) {
        final code = str(b['code']);
        toast('${badgeName(code, fallback: b['name']?.toString(), locale: d.locale)} ${badgeEmoji(code)}', success: true, duration: const Duration(seconds: 5));
      }
      if (badges.isNotEmpty && mounted) {
        final code = str(badges.first['code']);
        final name = badgeName(code, fallback: badges.first['name']?.toString(), locale: d.locale);
        showBadgeUnlock(context, code: code, emoji: badgeEmoji(code), name: name, message: d.t('dashboard.congratsBadge', {'badge': name}));
      }
      revalidate(ref, key('/api/applications', {'me': 1}));
    } catch (e) {
      final err = e is ApiError ? e : ApiError('$e');
      if (asMap(asMap(err.data)['data'])['code'] == 'STUDENT_VERIFICATION_REQUIRED') {
        if (mounted) Navigator.of(context, rootNavigator: true).pop();
        if (mounted) openVerifyStudentSheet(context, ref);
      } else {
        if (err.status == 409 && mounted) Navigator.of(context, rootNavigator: true).pop();
        toast(err.message.isNotEmpty ? err.message : d.s('event.failed'), error: true);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _withdraw(int? deptId) async {
    final d = ref.read(dictProvider);
    setState(() => _busy = true);
    try {
      await api.delete(deptId != null ? '/api/applications/${widget.id}?departmentId=$deptId' : '/api/applications/${widget.id}');
      if (mounted) { setState(() {
        if (deptId != null && _appliedDepts.length > 1) {
          _appliedDepts = _appliedDepts.where((x) => x != deptId).toList();
        } else {
          _applied = false; _status = null; _appliedRole = null; _appliedDepts = [];
        }
        _count = _count == null ? null : (_count! - 1).clamp(0, 1 << 30);
        _opp = {...?_opp, 'withdrawCount': toInt(_opp?['withdrawCount']) + 1};
      }); }
      toast(d.s('event.withdrawnToast'), success: true);
      revalidate(ref, key('/api/applications', {'me': 1}));
    } catch (e) {
      toast(e is ApiError ? e.message : d.s('event.failed'), error: true);
    } finally {
      if (mounted) { setState(() => _busy = false); Navigator.of(context, rootNavigator: true).pop(); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const ev = 'event';
    final back = PaBack(href: '/app/opportunities', label: d.s('$ev.back'));
    if (_loading) {
      return PaPage(children: [Row(children: [back]), const PaSkeleton(height: 200), const PaSkeleton(height: 160), const PaSkeleton(height: 220)]);
    }
    final opp = _opp;
    if (opp == null) {
      return PaPage(children: [
        Row(children: [back]),
        _failed ? LoadError(message: d.s('$ev.loadFailed'), onRetry: _load) : PaCard(pad: true, child: Text(_notFound ? d.s('$ev.notFound') : d.s('$ev.loadFailed'), textAlign: TextAlign.center, style: PaType.title)),
      ]);
    }
    final l = d.locale;
    final profile = ref.watch(currentProfileProvider);
    final verified = isVerifiedStudent(ref);
    final type = opp['type']?.toString();
    final isOfficial = truthy(opp['is_admin_opportunity']);
    // CVISOR's events carry the official page's own name (the server gives it); "CVISOR" only while none is chosen.
    final org = str(opp['org_name'] ?? opp['orgName'] ?? opp['organization_name'], isOfficial ? 'CVISOR' : '');
    final orgRef = opp['organizer_slug'] ?? opp['organization_id'] ?? opp['user_id'];
    final kind = truthy(opp['is_program']) ? d.s('$ev.program') : opportunityTypeLabel(d, type);
    final isMeeting = type == 'sedinta', isAnn = type == 'anunt', isRec = type == 'recrutare', isParty = type == 'petrecere';
    final countHidden = opp['participant_count'] == null && _count == null;
    final taken = _count ?? toInt(opp['participant_count']);
    final spots = toInt(opp['available_spots']);
    final spotsLeft = spots > 0 && !countHidden ? spots - taken : null;
    final isFull = countHidden ? truthy(opp['is_full']) : spotsLeft != null && spotsLeft <= 0;
    final deadlineEnd = endOfDay(opp['deadline']);
    final isExpired = opp['status'] == 'expired' || opp['status'] == 'archived' || (opp['status'] != 'active' && deadlineEnd != null && deadlineEnd < DateTime.now().millisecondsSinceEpoch);
    // Sign-ups close at the deadline while the event is still ahead (a program, or a one-day event with its own day).
    final regClosed = (truthy(opp['is_program']) || opp['event_start_date'] != null) && deadlineEnd != null && deadlineEnd < DateTime.now().millisecondsSinceEpoch;
    final programPeriod = truthy(opp['is_program']) && opp['event_start_date'] != null && opp['event_end_date'] != null
        ? '${fmtDate(opp['event_start_date'], 'd MMM y', l, capitalize: false)} – ${fmtDate(opp['event_end_date'], 'd MMM y', l, capitalize: false)}' : null;
    final ticketed = isTicketed(opp);
    final needsVerification = resolvedAudience(opp) == 'students' && !verified;
    final profileLocked = profile.completion < studentCompletionThreshold;
    final roles = isRec ? ['volunteer'] : (opp['recruiting_roles'] is List && (opp['recruiting_roles'] as List).isNotEmpty) ? (opp['recruiting_roles'] as List).map((e) => '$e').toList() : ['participant'];
    // Full: the participant places are taken, but volunteers (who take none) can still apply.
    final volunteersStillOpen = isFull && !isRec && roles.contains('volunteer');
    String roleWord(String? r) => d.s('$ev.applyAs.${r ?? 'participant'}');
    final comps = isRec ? <String>[] : ((opp['competency_group_ids'] as List?) ?? const []).map((c) => competencies[toInt(c)]).whereType<String>().toList();
    final learned = isRec ? <String>[] : ((opp['skills'] as List?) ?? const []).map((s) => '$s').toList();
    final tags = (opp['tags'] is List ? (opp['tags'] as List).map((e) => '$e') : str(opp['tags']).split(',')).map((x) => x.trim()).where((x) => x.isNotEmpty).toList();
    final agenda = contentRows(opp['agenda']);
    final faq = contentRows(opp['faq']);
    final place = truthy(opp['event_is_online']) ? d.s('$ev.online') : opp['location']?.toString();
    final day = opp['event_start_date'] ?? (!isRec && !isAnn ? opp['deadline'] : null);
    final whenText = programPeriod ?? (day != null ? fmtDate(day, 'EEE, d MMM', l) : null);
    final publicUrl = '$publicSite/oportunitati/${opp['slug'] ?? opp['id']}';
    final banner = str(opp['banner_image']).isNotEmpty ? opp['banner_image'].toString() : null;

    Widget note(String bold, String rest, PaNoteTone tone) => PaNote(null, tone: tone, child: Text.rich(TextSpan(children: [TextSpan(text: '$bold. ', style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: rest)])));

    Widget action;
    if (isMeeting) {
      // One button keeps the bar small; what a meeting is and the QR open in a sheet.
      action = truthy(opp['meetingPresent'])
          ? PaNote(null, child: Text(d.s('$ev.meetingPresent'), style: const TextStyle(fontWeight: FontWeight.w700)))
          : PaButton(d.s('$ev.meetingOpen'), icon: 'qr', size: PaBtnSize.lg, block: true, onTap: () => showPaSheet<void>(context, title: d.s('$ev.meeting'), builder: (ctx) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(d.s('$ev.meetingBody'), style: PaType.sub.copyWith(fontSize: 14, height: 1.5)),
                const SizedBox(height: 14),
                isExpired ? PaNote(d.s('$ev.expired'), tone: PaNoteTone.blue)
                    : PaButton(d.s('$ev.showQr'), icon: 'qr', size: PaBtnSize.lg, block: true, onTap: () { Navigator.of(ctx).pop(); context.push('/app/checkin'); }),
              ])));
    } else if (isAnn) {
      action = str(opp['cta_url']).isNotEmpty
          ? PaButton(d.s('$ev.openAnnouncement'), trailingIcon: 'link', size: PaBtnSize.lg, block: true, onTap: () => launchUrl(Uri.parse(opp['cta_url']), mode: LaunchMode.externalApplication))
          : PaNote(d.s('$ev.announcement'), tone: PaNoteTone.blue);
    } else if (ticketed && !isExpired) {
      action = PaButton(d.s('$ev.buyTicket'), icon: 'ticket', size: PaBtnSize.lg, block: true, onTap: () => launchUrl(Uri.parse(opp['cta_url']), mode: LaunchMode.externalApplication));
    } else if (isExpired) {
      action = PaNote(d.s('$ev.expired'), tone: PaNoteTone.blue);
    } else if (_applied) {
      action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        switch (_status) {
          'accepted' => note(d.s('$ev.accepted'), d.s('$ev.acceptedBody'), PaNoteTone.em),
          'interview' => note(d.s('$ev.interview'), d.s('$ev.interviewBody'), PaNoteTone.blue),
          'rejected' => PaNote(d.s('$ev.rejected'), tone: PaNoteTone.blue),
          'withdrawn' => PaNote(d.s('$ev.withdrawn'), tone: PaNoteTone.blue),
          _ => PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.s('$ev.applied', {'role': roleWord(_appliedRole ?? _role)}), style: PaType.title),
              const SizedBox(height: 4),
              Text(d.s('$ev.nextStep'), style: PaType.sub),
            ])),
        },
        const SizedBox(height: 10),
        Row(children: [
          if (_status == 'accepted' && opp['checkin_mode'] == 'organizer_scans') ...[Expanded(child: PaButton(d.s('$ev.showQr'), icon: 'qr', block: true, onTap: () => context.push('/app/checkin'))), const SizedBox(width: 10)],
          if (_status != 'rejected' && _status != 'withdrawn') PaButton(d.s('$ev.withdraw'), kind: PaBtnKind.soft, onTap: _busy ? null : () => _openWithdraw(opp)),
        ]),
      ]);
    } else if (regClosed) {
      action = PaNote(truthy(opp['is_program']) || opp['event_start_date'] == null ? d.s('$ev.registrationClosed') : d.s('$ev.registrationClosedEvent', {
        'date': fmtDate(opp['deadline'], 'd MMMM', l, capitalize: false), 'day': fmtDate(opp['event_start_date'], 'EEEE, d MMMM', l, capitalize: false),
      }), tone: PaNoteTone.blue);
    } else if (isFull && !volunteersStillOpen) {
      action = PaNote(d.s('$ev.full'), tone: PaNoteTone.blue);
    } else if (needsVerification) {
      action = PaButton(d.s('$ev.verifyToApply'), icon: 'lock', size: PaBtnSize.lg, block: true, onTap: () => openVerifyStudentSheet(context, ref));
    } else if (profileLocked) {
      action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(d.s('$ev.profileLocked', {'n': studentCompletionThreshold, 'pct': profile.completion}), textAlign: TextAlign.center, style: PaType.sub),
        const SizedBox(height: 10),
        PaButton(d.s('shell.completeProfile'), size: PaBtnSize.lg, block: true, onTap: () => context.go('/app/profile')),
      ]);
    } else {
      final choice = volunteersStillOpen ? const ['volunteer'] : roles.where((r) => r != 'project_manager').toList();
      final role = choice.contains(_role) ? _role : choice.first;
      action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (volunteersStillOpen) ...[PaNote(d.s('$ev.fullVolunteersOpen'), tone: PaNoteTone.blue), const SizedBox(height: 10)],
        if (choice.length > 1) ...[
          PaSegmented(items: [for (final r in choice) r == 'volunteer' ? d.s('$ev.asVolunteer') : d.s('$ev.asParticipant')], index: choice.indexOf(role), onChanged: (i) => setState(() => _role = choice[i])),
          const SizedBox(height: 10),
        ],
        PaButton(isParty && role == 'participant' ? d.s('$ev.join') : d.s('$ev.apply', {'role': roleWord(role)}), size: PaBtnSize.lg, block: true, onTap: _busy ? null : () => _openApply(opp, org, role)),
      ]);
    }

    final info = <(String, String, String?, Widget?)>[
      if (whenText != null) (truthy(opp['is_program']) ? d.s('$ev.program') : d.s('$ev.when'), whenText,
          [opp['event_time'], opp['duration_hours'] != null ? d.s('$ev.hours', {'n': opp['duration_hours']}) : null].where((x) => x != null && '$x'.isNotEmpty).join(' · '), null),
      if (place != null && place.isNotEmpty) (d.s('$ev.where'), place, null, !truthy(opp['event_is_online']) && opp['location'] != null
          ? PaPressable(onTap: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(placeWithCity(opp['location'], opp['city']))}'), mode: LaunchMode.externalApplication),
              child: Text(d.s('$ev.openMaps'), style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700))) : null),
      if (!isAnn && !isMeeting && !ticketed) (d.s('$ev.seats'), isFull ? d.s('$ev.full') : spots > 0 && !countHidden ? d.s('$ev.seatsFree', {'n': (spotsLeft ?? 0).clamp(0, 1 << 30), 'total': spots}) : d.s('$ev.unlimited'),
          resolvedAudience(opp) == 'students' ? d.s('$ev.studentsOnly') : d.s('$ev.openToAll'), null),
      if (opp['deadline'] != null && !isMeeting) (d.s('$ev.registrations'), d.s('$ev.until', {'date': fmtDate(opp['deadline'], 'd MMM', l)}),
          toDouble(opp['price']) > 0 ? '${d.s('$ev.price')}: ${opp['price']} RON' : isParty ? d.s('$ev.free') : d.s('$ev.answerBefore'), null),
    ];

    final bottom = MediaQuery.paddingOf(context).bottom;
    // On a phone the tab bar floats over the page's end: the pinned action sits above it.
    final tab = ShellScope.tabbarOf(context);
    return Stack(children: [
      PaPage(
        padding: EdgeInsets.fromLTRB(16, 0, 16, (tab ? 254 : 220) + bottom),
        onRefresh: _load,
        children: [
          Bleed(child: PaCover(
            tone: CoverTone.forType(type), seed: opp['id'] ?? 0, banner: banner, height: 240, wave: true,
            child: Positioned.fill(child: Stack(children: [
              BannerZoom(src: str(opp['banner_original']).isNotEmpty ? str(opp['banner_original']) : banner, title: str(opp['title']), bottom: toInt(opp['viewCount']) >= 50 ? 68 : 28),
              Positioned(top: 16, left: 16, right: 16, child: Row(children: [
                back, const Spacer(),
                PaIconButton('flag', label: d.s('$ev.report'), onTap: () => openReportSheet(context, ref, type: 'opportunity', id: widget.id, name: str(opp['title']))),
                const SizedBox(width: 8),
                PaIconButton('share', label: d.s('$ev.share'), onTap: () => openShareSheet(context, ref,
                  title: d.s('share.eventTitle'), hint: d.s('share.eventHint'), url: publicUrl, heading: str(opp['title']),
                  line: [whenText, opp['event_time'], place].where((x) => x != null && '$x'.isNotEmpty).join(' · '),
                  preview: AppCover(type: type, seed: opp['id'] ?? 0, banner: banner, height: 84, child: Positioned(left: 12, top: 12, child: GlassTag(kind))),
                  calendar: day != null ? CalendarEvent(title: str(opp['title']), start: str(opp['event_start_date'] ?? day), end: opp['event_end_date']?.toString(), time: opp['event_time']?.toString(), location: place, url: publicUrl) : null,
                  onShared: () => api.post('/api/students/opportunities/${widget.id}/intent', {'intentType': 'share'}).catchError((_) => null),
                )),
              ])),
              Positioned(left: 16, bottom: 28, child: GlassTag(kind)),
              if (toInt(opp['viewCount']) >= 50) Positioned(right: 12, bottom: 28, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [const PaIcon('eye', size: 14, color: Pa.b800), const SizedBox(width: 5), AnimatedNumberText(d.s('$ev.popular', {'n': opp['viewCount']}), style: PaType.text(12, weight: FontWeight.w700, color: Pa.b800))]),
              )),
            ])),
          )),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(str(opp['title']), style: PaType.disp(38, height: .95, tracking: -.02)),
            if (org.isNotEmpty) ...[
              const SizedBox(height: 12),
              PaPressable(
                onTap: orgRef == null ? null : () => context.push('/app/organizations/$orgRef'), scale: .99,
                child: Row(children: [
                  PaAvatar(name: org, url: opp['org_avatar_url']?.toString(), size: 40),
                  const SizedBox(width: 10),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(org, style: PaType.title),
                    if (isOfficial || opp['org_recognized_by'] != null) Text(isOfficial ? d.s('$ev.official') : d.s('$ev.recognizedBy', {'fac': opp['org_recognized_by']}), style: PaType.sub),
                  ])),
                  if (truthy(opp['org_is_verified'])) Container(width: 22, height: 22, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle), child: const Center(child: PaIcon('check', size: 13, color: Colors.white, strokeWidth: 3))),
                ]),
              ),
            ],
          ]),
          if (info.isNotEmpty) _InfoGrid(items: info, counting: d.s('$ev.seats')),
          if (!isAnn && !isMeeting) _Stage(children: [
            Text(d.s('$ev.whatYouGet'), style: PaType.h3.copyWith(color: Colors.white)),
            Text(countsInCv(opp) ? d.s('$ev.cvLine') : d.s('$ev.cvParty'), style: PaType.text(14, color: Pa.e50, height: 1.4)),
            if (countsInCv(opp)) Text(d.s('$ev.creditsLine', {'p': 5, 'v': 10}), style: PaType.text(14, weight: FontWeight.w700, color: Colors.white)),
            if (countsInCv(opp) && (comps.isNotEmpty || learned.isNotEmpty)) Wrap(spacing: 8, runSpacing: 8, children: [for (final x in [...comps, ...learned]) PaTag(x, kind: PaTagKind.white)]),
          ]),
          if (comps.isNotEmpty || tags.isNotEmpty || learned.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.s('$ev.skills'), style: PaType.h3),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final x in comps) PaTag(x, kind: PaTagKind.ok),
              for (final s in learned) PaTag(s),
              for (final t in tags) PaTag('#${t.replaceFirst(RegExp('^#'), '')}'),
            ]),
          ]),
          if (str(opp['description']).isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(d.s('$ev.about'), style: PaType.h3),
            const SizedBox(height: 8),
            PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topLeft, child: Text(str(opp['description']), maxLines: _expanded ? null : 3, overflow: _expanded ? null : TextOverflow.ellipsis, style: PaType.text(15, color: Pa.muted, height: 1.6))),
              if (str(opp['description']).length > 220) ...[const SizedBox(height: 8), PaLinkButton(_expanded ? d.s('$ev.readLess') : d.s('$ev.readMore'), onTap: () => setState(() => _expanded = !_expanded))],
            ])),
          ]),
          if (agenda.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(d.s('$ev.agenda'), style: PaType.h3),
            const SizedBox(height: 8),
            PaList(children: [for (final item in agenda) Container(
              constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (item is Map && str(item['time']).isNotEmpty) SizedBox(width: 54, child: Text(str(item['time']), style: PaType.text(14, weight: FontWeight.w700, color: Pa.b700))),
                Expanded(child: Text(item is String ? item : str(item['title'] ?? item['text']), style: PaType.text(15))),
              ]),
            )]),
          ]),
          if (str(opp['promo_video']).isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(d.s('$ev.video'), style: PaType.h3),
            const SizedBox(height: 8),
            PaVideoBox(url: str(opp['promo_video']), label: d.s('$ev.videoPlay'), poster: AppCover(type: type, seed: 'v${opp['id']}', banner: banner, height: 190)),
          ]),
          if (faq.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(d.s('$ev.faq'), style: PaType.h3),
            for (final (i, item) in faq.indexed) Padding(padding: const EdgeInsets.only(top: 8), child: FaqItem(
              q: item is String ? item : str(item['question'] ?? item['text']), a: item is String ? '' : str(item['answer']),
              open: _openFaq == i, onTap: () => setState(() => _openFaq = _openFaq == i ? null : i),
            )),
          ]),
          if (str(opp['cta_url']).isNotEmpty && !isAnn && !ticketed) PaPressable(
            onTap: () => launchUrl(Uri.parse(opp['cta_url']), mode: LaunchMode.externalApplication),
            child: Container(
              height: 46, padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              child: Row(children: [const PaIco('link'), const SizedBox(width: 8), Expanded(child: Text(d.s('$ev.external'), style: PaType.title)), chevron]),
            ),
          ),
        ],
      ),
      // .actbar: the action pinned to the bottom edge
      Positioned(left: 0, right: 0, bottom: 0, child: PaRise(child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .45 + (tab ? 88 : 0)),
        padding: EdgeInsets.fromLTRB(16, 14, 16, (tab ? 110 : 22) + bottom),
        decoration: const BoxDecoration(color: Color(0xF7FFFFFF), border: Border(top: BorderSide(color: Pa.line)),
            boxShadow: [BoxShadow(color: Color(0x59172B63), blurRadius: 30, spreadRadius: -20, offset: Offset(0, -12))]),
        // Another state of the action (applied, withdrawn, full) grows or shrinks the bar (micro-ui rule 4).
        child: SingleChildScrollView(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640),
            child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.bottomCenter, clipBehavior: Clip.none, child: action)))),
      ))),
    ]);
  }

  void _openApply(Map<String, dynamic> opp, String orgName, String role) {
    final d = ref.read(dictProvider);
    final isRec = opp['type'] == 'recrutare';
    showPaSheet(context, title: isRec ? d.s('applySheet.titleRecruit') : d.s('applySheet.title'), builder: (ctx) => _ApplySheet(
      title: str(opp['title']), orgName: orgName, isRecruitment: isRec, roles: [role], departments: _depts, appliedDepartments: _appliedDepts,
      busy: () => _busy, onConfirm: _apply,
    ));
  }

  void _openWithdraw(Map<String, dynamic> opp) {
    final d = ref.read(dictProvider);
    final applied = _depts.where((x) => _appliedDepts.contains(toInt(x['id']))).toList();
    int? dept = applied.length == 1 ? toInt(applied.first['id']) : null;
    showPaSheet(context, title: d.s('withdrawSheet.title'), builder: (ctx) => StatefulBuilder(builder: (ctx, set) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(d.s('withdrawSheet.body', {'title': opp['title']}), style: PaType.text(14, color: Pa.muted, height: 1.4)),
          if (applied.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(d.s('withdrawSheet.department'), style: PaType.text(14, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            SlidingGroup(
              index: applied.indexWhere((x) => toInt(x['id']) == dept),
              count: applied.length,
              tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
              builder: (context, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (i, x) in applied.indexed)
                  tab(i, Semantics(selected: dept == toInt(x['id']), child: PaPressable(
                    onTap: () => set(() => dept = toInt(x['id'])),
                    scale: .96, semanticLabel: str(x['name']),
                    child: Container(
                      height: 40, padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        AnimatedDefaultTextStyle(
                          duration: Motion.of(context, Motion.fast),
                          style: PaType.text(14, weight: FontWeight.w600, color: dept == toInt(x['id']) ? Colors.white : Pa.b800, height: 1),
                          child: Text(str(x['name'])),
                        ),
                      ]),
                    ),
                  ))),
              ]),
            ),
          ],
          const SizedBox(height: 14),
          PaNote(d.s('withdrawSheet.again'), tone: PaNoteTone.amber),
          const SizedBox(height: 14),
          Row(children: [
            PaButton(d.s('withdrawSheet.cancel'), kind: PaBtnKind.soft, onTap: _busy ? null : () => Navigator.of(ctx).pop()),
            const SizedBox(width: 10),
            Expanded(child: PaButton(_busy ? d.s('withdrawSheet.sending') : d.s('withdrawSheet.confirm'), kind: PaBtnKind.red, size: PaBtnSize.lg, block: true,
                onTap: _busy || (applied.isNotEmpty && dept == null) ? null : () => _withdraw(dept))),
          ]),
        ])));
  }
}

class GlassTag extends StatelessWidget {
  const GlassTag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xEBFFFFFF), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: PaType.text(12, weight: FontWeight.w600, color: Pa.ink)),
      );
}

/// `.infogrid`: the key facts two by two, hairlines between them.
class _InfoGrid extends StatelessWidget {
  const _InfoGrid({required this.items, required this.counting});
  final List<(String, String, String?, Widget?)> items;
  /// The label of the cell whose value is a quantity (seats left); dates and places do not count.
  final String counting;
  @override
  Widget build(BuildContext context) {
    Widget cell((String, String, String?, Widget?) c) => Container(
          color: Colors.white, padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.$1.toUpperCase(), style: PaType.monoLabel(size: 11)),
            const SizedBox(height: 3),
            if (c.$1 == counting) AnimatedNumberText(c.$2, style: PaType.text(15, weight: FontWeight.w700, height: 1.3))
            else Text(c.$2, style: PaType.text(15, weight: FontWeight.w700, height: 1.3)),
            if (c.$3 != null && c.$3!.isNotEmpty) ...[const SizedBox(height: 3), Text(c.$3!, style: PaType.text(12.5, color: Pa.muted))],
            if (c.$4 != null) ...[const SizedBox(height: 3), c.$4!],
          ]),
        );
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: cell(items[i])),
        const SizedBox(width: 1),
        Expanded(child: i + 1 < items.length ? cell(items[i + 1]) : Container(color: Colors.white)),
      ])));
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Pa.line, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
      child: Column(children: [for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 1), rows[i]]]),
    );
  }
}

/// `.stage`: the emerald card with a light circle in its corner.
class _Stage extends StatelessWidget {
  const _Stage({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          boxShadow: const [BoxShadow(color: Color(0xBF064E3B), blurRadius: 40, spreadRadius: -22, offset: Offset(0, 22))],
        ),
        child: Stack(children: [
          // radial-gradient(120% 120% at 100% 0%, e500, e700 46%, #064e3b): an ellipse sized by the card
          Positioned.fill(child: LayoutBuilder(builder: (context, c) => DecoratedBox(decoration: BoxDecoration(gradient: CssRadialGradient(
              size: c.biggest, rx: 1.2, ry: 1.2, at: Alignment.topRight, colors: const [Pa.e500, Pa.e700, Color(0xFF064E3B)], stops: const [0, .46, 1]))))),
          Positioned(right: -30, top: -50, child: Container(width: 150, height: 150, decoration: const BoxDecoration(color: Pa.e300, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0x59022C22), blurRadius: 12, offset: Offset(-8, 12))]))),
          Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 8), children[i]],
          ])),
        ]),
      );
}

/// `.faqi`: a question that opens its answer.
class FaqItem extends StatelessWidget {
  const FaqItem({super.key, required this.q, required this.a, required this.open, required this.onTap});
  final String q, a;
  final bool open;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: Pa.shadow),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaPressable(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 54), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Expanded(child: Text(q, style: PaType.text(15, weight: FontWeight.w600))),
                const SizedBox(width: 10),
                MorphChevron(open: open, child: const PaIcon('down', size: 20, color: Pa.b300)),
              ]),
            ),
          ),
          ExpandableSection(open: open && a.isNotEmpty, child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Text(a, style: PaType.text(14, color: Pa.muted, height: 1.5)))),
        ]),
      );
}

class _ApplySheet extends ConsumerStatefulWidget {
  const _ApplySheet({required this.title, required this.orgName, required this.isRecruitment, required this.roles, required this.departments, required this.appliedDepartments, required this.busy, required this.onConfirm});
  final String title, orgName;
  final bool isRecruitment;
  final List<String> roles;
  final List<Map<String, dynamic>> departments;
  final List<int> appliedDepartments;
  final bool Function() busy;
  final Future<void> Function(String role, int? dept, String? resume) onConfirm;
  @override
  ConsumerState<_ApplySheet> createState() => _ApplySheetState();
}

class _ApplySheetState extends ConsumerState<_ApplySheet> {
  late String _role = widget.isRecruitment ? 'volunteer' : widget.roles.first;
  late final _available = widget.departments.where((x) => !widget.appliedDepartments.contains(toInt(x['id']))).toList();
  late int? _dept = _available.length == 1 ? toInt(_available.first['id']) : null;
  String? _resume;
  bool _uploading = false, _sending = false;
  String _resumeError = '';

  Future<void> _upload() async {
    final d = ref.read(dictProvider);
    final f = await pickFile(extensions: ['pdf']);
    if (f == null) return;
    if (!f.name.toLowerCase().endsWith('.pdf')) { setState(() => _resumeError = d.s('applySheet.cvOnlyPdf')); return; }
    if (f.size > 5 * 1024 * 1024) { setState(() => _resumeError = d.s('applySheet.cvTooBig')); return; }
    if (mounted) setState(() { _resumeError = ''; _uploading = true; });
    try {
      final form = FormData.fromMap({'file': multipartFile(f)});
      final r = asMap(await api.post('/api/upload/resume', form));
      if (mounted) setState(() => _resume = str(r['url']));
    } catch (e) {
      setState(() => _resumeError = e is ApiError ? e.message : d.s('applySheet.cvFailed'));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const a = 'applySheet';
    final needsDept = widget.isRecruitment && widget.departments.isNotEmpty;
    final options = [('participant', d.s('$a.participant'), d.s('$a.participantSub')), ('volunteer', d.s('$a.volunteer'), d.s('$a.volunteerSub'))];
    final children = <Widget>[
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(d.s('$a.at', {'org': widget.orgName}), style: PaType.sub),
        const SizedBox(height: 2),
        Text(widget.title, style: PaType.text(17, weight: FontWeight.w700, height: 1.3)),
      ]),
      if (!widget.isRecruitment && widget.roles.length > 1) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(d.s('$a.chooseRole'), style: PaType.text(14, weight: FontWeight.w600)),
        for (final (r, label, sub) in options.where((o) => widget.roles.contains(o.$1))) Padding(padding: const EdgeInsets.only(top: 8), child: PaOption(
          selected: _role == r, onTap: () => setState(() => _role = r),
          leading: PaIco(r == 'volunteer' ? 'team' : 'user', tone: r == 'volunteer' ? PaIcoTone.em : PaIcoTone.blue),
          title: label, sub: sub,
        )),
      ]),
      if (needsDept) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text('${d.s('$a.department')} *', style: PaType.text(14, weight: FontWeight.w600))), if (_dept != null) PaStatus(d.s('$a.selected'), tone: PaStTone.ok)]),
        if (_available.isNotEmpty)
          for (final x in _available) Padding(padding: const EdgeInsets.only(top: 8), child: PaOption(selected: _dept == toInt(x['id']), onTap: () => setState(() => _dept = toInt(x['id'])), title: str(x['name'])))
        else Padding(padding: const EdgeInsets.only(top: 8), child: PaNote(d.s('$a.allApplied'), tone: PaNoteTone.red)),
      ]),
      if (widget.isRecruitment) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(d.s('$a.cv'), style: PaType.text(14, weight: FontWeight.w600)),
        const SizedBox(height: 8),
        PaPressable(
          onTap: _uploading ? null : _upload, scale: .99,
          child: DashedBox(child: Row(children: [
            Container(width: 72, height: 52, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)), child: const Center(child: PaIcon('doc', color: Pa.b600))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_resume != null ? d.s('$a.cvDone') : _uploading ? d.s('$a.cvUploading') : d.s('$a.cvPick'), style: PaType.title),
              ExpandableSection(open: _resumeError.isNotEmpty, alignment: Alignment.topLeft, child: Text(_resumeError, style: PaType.sub.copyWith(color: Pa.danger))),
            ])),
          ])),
        ),
      ]),
      PaNote(d.s('$a.warning'), tone: PaNoteTone.amber),
      Row(children: [
        PaButton(d.s('$a.cancel'), kind: PaBtnKind.soft, onTap: _sending ? null : () => Navigator.of(context).pop()),
        const SizedBox(width: 10),
        Expanded(child: PaButton(_sending ? d.s('$a.sending') : d.s('$a.confirm'), size: PaBtnSize.lg, block: true,
            onTap: _sending || _uploading || (needsDept && (_dept == null || _available.isEmpty)) ? null : () async {
              setState(() => _sending = true);
              await widget.onConfirm(_role, _dept, _resume);
              if (mounted) setState(() => _sending = false);
            })),
      ]),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]]]);
  }
}

/// `.opt`: a choice row (16 padding, radius 18, b100 border; chosen b600 on b50, with the check dot).
class PaOption extends StatelessWidget {
  const PaOption({super.key, required this.selected, required this.onTap, required this.title, this.sub, this.leading});
  final bool selected;
  final VoidCallback onTap;
  final String title;
  final String? sub;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Semantics(selected: selected, child: PaPressable(
        onTap: onTap, scale: .99,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: selected ? Pa.b50 : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: selected ? Pa.b600 : Pa.b100, width: cssBorder(context, 1.5))),
          child: Row(children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: PaType.title),
              if (sub != null) Text(sub!, style: PaType.sub),
            ])),
            MorphIcon(child: selected
                ? Container(key: const ValueKey(true), width: 20, height: 20, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle), child: const Center(child: PaIcon('check', size: 12, color: Colors.white, strokeWidth: 3)))
                : const SizedBox.shrink(key: ValueKey(false))),
          ]),
        ),
      ));
}

/// `.upbox`: dashed b200 frame on #fbfdff, radius 16.
class DashedBox extends StatelessWidget {
  const DashedBox({super.key, required this.child, this.radius = 16, this.color = Pa.b200, this.padding = const EdgeInsets.all(10), this.fill = const Color(0xFFFBFDFF)});
  final Widget child;
  final double radius;
  final Color color, fill;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _DashPainter(radius, color, fill),
        child: Padding(padding: padding, child: child),
      );
}

class _DashPainter extends CustomPainter {
  _DashPainter(this.radius, this.color, this.fill);
  final double radius;
  final Color color, fill;
  @override
  void paint(Canvas canvas, Size size) {
    final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius));
    canvas.drawRRect(rr, Paint()..color = fill);
    final path = Path()..addRRect(rr.deflate(.75));
    final p = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < m.length) {
        canvas.drawPath(m.extractPath(dist, dist + 5), p);
        dist += 9;
      }
    }
  }
  @override
  bool shouldRepaint(_DashPainter old) => old.color != color;
}
