import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'event_card.dart';
import 'event_detail.dart' show GlassTag;
import 'presence.dart';
import 'student_common.dart';

// The smaller student screens: app/(student)/app/checkin, sedinte and discovery.

final _appsKey = key('/api/applications', {'me': 1});
final _meetingsKey = key('/api/volunteers/meetings');

String _day(dynamic v) => v == null ? '' : '$v'.length >= 10 ? '$v'.substring(0, 10) : '$v';
String _clock(dynamic v) {
  final t = DateTime.tryParse('$v');
  return t == null ? '' : fmtDate(t.toUtc(), 'HH:mm', 'ro');
}

/// `.row.static` with a `.title` line (15/700) and a `.sub` line.
class _StaticRow extends StatelessWidget {
  const _StaticRow({required this.leading, required this.title, this.sub, this.trailing});
  final Widget leading;
  final String title;
  final String? sub;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          leading,
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PaType.title.copyWith(color: Pa.ink)),
            if (sub != null && sub!.isNotEmpty) Text(sub!, style: PaType.sub),
          ])),
          if (trailing != null) ...[const SizedBox(width: 12), trailing!],
        ]),
      );
}

/// `.st.ok` with the check icon in front of the text.
class _OkStatus extends StatelessWidget {
  const _OkStatus(this.label);
  final String? label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: Pa.e100, borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const PaIcon('check', size: 14, color: Pa.e700),
          if (label != null && label!.isNotEmpty) Text(label!, style: PaType.text(12, weight: FontWeight.w700, color: Pa.e700)),
        ]),
      );
}

// ── /app/checkin ────────────────────────────────────────────────────────────

/// The student's personal attendance QR (Student-Scan); below it, where it is used today.
class StudentCheckinScreen extends ConsumerWidget {
  const StudentCheckinScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String p(String k, [Map<String, Object?> v = const {}]) => d.s('presence.$k', v);
    final today = bucharestDay();
    final appsV = ref.watch(swr(_appsKey));
    final apps = appsV.hasValue || appsV.hasError ? asList(appsV.value) : null;
    final meetings = asList(asMap(ref.watch(swr(_meetingsKey)).value)['meetings']);

    bool runsToday(Map<String, dynamic> a) {
      final start = _day(a['eventStartDate']);
      final end = _day(a['eventEndDate']).isNotEmpty ? _day(a['eventEndDate']) : start;
      return start.isNotEmpty && start.compareTo(today) <= 0 && today.compareTo(end) <= 0;
    }

    final uses = <({String key, String title, String? time, String? where, bool done, String how, String? tag, String? scannedAt})>[
      for (final a in apps ?? const <Map<String, dynamic>>[])
        // checkin/page.tsx:31-38: a party is listed too, tagged staff (volunteer, project manager) or guest.
        if (a['status'] == 'accepted' && runsToday(a))
          (
            key: 'a${a['id']}', title: str(a['opportunityTitle']), time: a['eventTime']?.toString(), where: a['location']?.toString(),
            done: truthy(a['isValidated']), how: a['checkinMode'] == 'student_scans' ? p('youScan') : p('orgScans'),
            tag: a['opportunityType'] == 'petrecere' ? (a['role'] == 'volunteer' || a['role'] == 'project_manager' ? p('partyStaff') : p('partyGuest')) : null,
            scannedAt: a['validatedAt'] != null && bucharestDay(DateTime.parse('${a['validatedAt']}')) == today ? _clock(a['validatedAt']) : null,
          ),
      for (final a in apps ?? const <Map<String, dynamic>>[])
        if (a['interviewScheduledAt'] != null && _day(a['interviewScheduledAt']) == today && a['interviewAttendedAt'] == null)
          (
            key: 'i${a['id']}', title: str(a['opportunityTitle']), time: _clock(a['interviewScheduledAt']), where: a['interviewLocation']?.toString(),
            done: false, how: p('orgScans'), tag: p('interview'), scannedAt: null,
          ),
      for (final m in meetings)
        if (m['meeting_day'] == today)
          (
            key: 'm${m['id']}', title: str(m['title']), time: m['event_time']?.toString(),
            where: str(m['location']).isNotEmpty ? str(m['location']) : m['org_name']?.toString(),
            done: truthy(m['attended']), how: m['checkin_mode'] == 'organizer_scans' ? p('orgScans') : p('youScan'), tag: null, scannedAt: null,
          ),
    ];

    return PaPage(narrow: true, onRefresh: () async { revalidate(ref, _appsKey); revalidate(ref, _meetingsKey); }, children: [
      Row(children: [
        PaBack(href: '/app/applications', label: d.s('common.back')),
        const SizedBox(width: 12),
        Expanded(child: Text(p('myQr'), style: PaType.stitle)),
      ]),
      PaCard(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 22),
        child: Column(children: [
          const CheckinQr(size: 250),
          const SizedBox(height: 14),
          ConstrainedBox(constraints: const BoxConstraints(maxWidth: 360),
              child: CssText(p('showHint'), textAlign: TextAlign.center, style: PaType.sub.copyWith(fontSize: 14))),
        ]),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaMono(p('usedToday')),
        const SizedBox(height: 8),
        if (apps == null) const PaSkeleton(height: 120)
        else if (uses.isEmpty) PaCard(pad: true, child: CssText(p('nothingToday'), style: PaType.sub.copyWith(fontSize: 14)))
        else PaList(children: [
          for (final u in uses) _StaticRow(
            leading: PaIco(u.done ? 'checkCircle' : u.tag != null ? 'team' : 'calendar', tone: u.done ? PaIcoTone.em : PaIcoTone.blue),
            title: u.title,
            sub: [u.time, u.where, u.how].where((x) => x != null && x.isNotEmpty).join(' · '),
            trailing: u.tag != null ? PaStatus(u.tag!, tone: PaStTone.isNew)
                : u.done ? _OkStatus(u.scannedAt != null ? p('scannedAt', {'time': u.scannedAt}) : null) : null,
          ),
        ]),
      ]),
      PaNote(p('otherWay'), tone: PaNoteTone.blue),
      CssText(p('screenHint'), textAlign: TextAlign.center, style: PaType.hint),
    ]);
  }
}

// ── /app/sedinte ────────────────────────────────────────────────────────────

/// The internal meetings of the student's organizations (Student-Sedinte): coming up, then past ones.
class StudentMeetingsScreen extends ConsumerWidget {
  const StudentMeetingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String m(String k) => d.s('sedinte.$k');
    final v = ref.watch(swr(_meetingsKey));
    final today = bucharestDay();
    final all = asList(asMap(v.value)['meetings']);
    final upcoming = all.where((x) => x['meeting_day'] == null || str(x['meeting_day']).compareTo(today) >= 0).toList()
      ..sort((a, b) => str(a['meeting_day']).compareTo(str(b['meeting_day'])));
    final past = all.where((x) => x['meeting_day'] != null && str(x['meeting_day']).compareTo(today) < 0).toList()
      ..sort((a, b) => str(b['meeting_day']).compareTo(str(a['meeting_day'])));

    Widget dayBox(Map<String, dynamic> x) => Container(
          width: 48, height: 48,
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(13)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(x['meeting_day'] != null ? fmtDate(x['meeting_day'], 'dd', d.locale) : '–', style: PaType.text(16, weight: FontWeight.w700, color: Pa.b700, height: 1)),
            Text(x['meeting_day'] != null ? fmtDate(x['meeting_day'], 'MMM', d.locale) : '', style: PaType.text(10, weight: FontWeight.w600, color: Pa.b700, height: 1)),
          ]),
        );

    Widget upcomingCard(int index, Map<String, dynamic> x) {
      final isToday = x['meeting_day'] == today;
      final orgScans = x['checkin_mode'] == 'organizer_scans';
      final sub = [x['org_name'], !isToday ? x['event_time'] : null, x['location']].where((e) => e != null && '$e'.isNotEmpty).join(' · ');
      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
            border: isToday ? Border.all(color: Pa.b300, width: cssBorder(context, 1.5)) : null),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (index == 0) PaCover(tone: CoverTone.em, height: 120, seed: toInt(x['id']),
              child: Positioned(left: 12, top: 12, child: GlassTag(m('upcoming')))),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PaPressable(
                onTap: () => context.push('/app/opportunities/${x['id']}'), scale: .99,
                child: Row(children: [
                  dayBox(x),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    if (isToday) Padding(padding: const EdgeInsets.only(bottom: 4),
                        child: PaStatus('${m('today')}${str(x['event_time']).isNotEmpty ? ' · ${x['event_time']}' : ''}', tone: PaStTone.isNew)),
                    Text(str(x['title']), style: PaType.title.copyWith(color: Pa.ink)),
                    if (sub.isNotEmpty) Text(sub, style: PaType.sub),
                  ])),
                ]),
              ),
              const SizedBox(height: 10),
              if (truthy(x['attended'])) PaStatus(m('present'), tone: PaStTone.ok)
              else if (orgScans) PaButton(m('showMine'), icon: 'qr', size: PaBtnSize.sm, onTap: () => context.push('/app/checkin'))
              else Row(children: [
                const PaIcon('camera', size: 16, color: Pa.soft),
                const SizedBox(width: 6),
                Flexible(child: Text(m('scanTheirs'), style: PaType.hint)),
              ]),
            ]),
          ),
        ]),
      );
    }

    final children = <Widget>[
      Row(children: [
        PaBack(href: '/app/parcurs', label: m('back')),
        const SizedBox(width: 12),
        Expanded(child: Text(m('title'), style: PaType.stitle)),
      ]),
      PaCard(pad: true, child: Row(children: [
        const PaIco('team', tone: PaIcoTone.em),
        const SizedBox(width: 12),
        Expanded(child: Text(m('note'), style: PaType.sub)),
      ])),
    ];
    if (v.hasError && !v.hasValue) {
      children.add(LoadError(message: m('loadFailed'), onRetry: () => revalidate(ref, _meetingsKey)));
    } else if (!v.hasValue) {
      children.add(const PaSkeleton(height: 260));
    } else if (all.isEmpty) {
      children.add(PaCard(pad: true, child: Text(m('empty'), style: PaType.sub.copyWith(fontSize: 14))));
    } else {
      if (upcoming.isNotEmpty) {
        children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaMono(m('upcoming')),
          for (final (i, x) in upcoming.indexed) ...[const SizedBox(height: 8), upcomingCard(i, x)],
        ]));
      }
      if (past.isNotEmpty) {
        children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaMono(m('past')),
          const SizedBox(height: 8),
          PaList(children: [
            for (final x in past) _StaticRow(
              leading: dayBox(x), title: str(x['title']), sub: str(x['org_name']),
              trailing: PaTag(truthy(x['attended']) ? m('present') : m('absent'), kind: truthy(x['attended']) ? PaTagKind.ok : PaTagKind.plain),
            ),
          ]),
        ]));
      }
    }
    return PaPage(narrow: true, onRefresh: () async => revalidate(ref, _meetingsKey), children: children);
  }
}

// ── /app/discovery ──────────────────────────────────────────────────────────

/// Everything published, newest first, in one long list (Discovery).
class StudentDiscoveryScreen extends ConsumerStatefulWidget {
  const StudentDiscoveryScreen({super.key});
  @override
  ConsumerState<StudentDiscoveryScreen> createState() => _StudentDiscoveryScreenState();
}

class _StudentDiscoveryScreenState extends ConsumerState<StudentDiscoveryScreen> {
  static const _pageSize = 30;
  final _items = <Map<String, dynamic>>[];
  int _total = 0, _page = 1, _req = 0;
  bool _loading = true, _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = ++_req;
    final page = _page;
    setState(() { _loading = true; _error = false; });
    try {
      final raw = await api.get('/api/students/opportunities', {'limit': _pageSize, 'page': page});
      if (r != _req || !mounted) return;
      final rows = raw is List ? asList(raw) : asList(asMap(raw)['items']);
      setState(() {
        if (page == 1) _items.clear();
        _items.addAll(rows.where((x) => !_items.any((p) => p['id'] == x['id'])));
        _total = raw is List ? rows.length : toInt(asMap(raw)['total']);
      });
    } catch (_) {
      if (r == _req && mounted) setState(() => _error = true);
    } finally {
      if (r == _req && mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String e(String k) => d.s('events.$k');
    final children = <Widget>[
      Row(children: [
        PaBack(href: '/app/opportunities', label: d.s('common.back')),
        const SizedBox(width: 12),
        Expanded(child: Text(e('tabEvents'), style: PaType.stitle)),
      ]),
    ];
    if (_error) {
      children.add(LoadError(message: e('loadFailed'), onRetry: _load));
    } else if (_loading && _page == 1) {
      children.add(Column(children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(height: 12), const PaSkeleton(height: 230)]]));
    } else if (_items.isEmpty) {
      children.add(PaCard(pad: true, child: Text(e('empty'), textAlign: TextAlign.center, style: PaType.title)));
    } else {
      // "See more" grows the list on screen (micro-ui rule 4).
      children.add(AnimatedReorderList<Map<String, dynamic>>(items: List.of(_items), keyOf: (o) => '${o['id']}', spacing: 12,
          itemBuilder: (context, opp) => PaRise(index: _items.indexOf(opp).clamp(0, 1000) % 4, child: StudentEventCard(opp: opp))));
      if (_items.length < _total) {
        children.add(PaButton(e('more'), kind: PaBtnKind.soft, onTap: _loading ? null : () { _page++; _load(); }));
      }
    }
    return PaPage(onRefresh: () async { _page = 1; await _load(); }, children: children);
  }
}

// ── /app/validate/:oppId/:code ──────────────────────────────────────────────

/// Opened by the camera from the organizer's QR (Student-Validare): one tap confirms attendance.
class StudentValidateScreen extends ConsumerStatefulWidget {
  const StudentValidateScreen({super.key, required this.oppId, required this.code});
  final String oppId, code;
  @override
  ConsumerState<StudentValidateScreen> createState() => _StudentValidateScreenState();
}

class _StudentValidateScreenState extends ConsumerState<StudentValidateScreen> {
  Map<String, dynamic>? _opp;
  String? _role;
  bool _loading = true, _busy = false;
  Map<String, dynamic>? _done;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      api.get('/api/students/opportunities/${widget.oppId}').then((d) { final m = asMap(d); return m['opportunity'] is Map ? asMap(m['opportunity']) : m; }).catchError((_) => <String, dynamic>{}),
      api.get('/api/applications', {'me': 1}).catchError((_) => <dynamic>[]),
    ]);
    if (!mounted) return;
    var o = results[0] as Map<String, dynamic>;
    final mine = asList(results[1]);
    final app = mine.where((x) => '${x['opportunityId']}' == widget.oppId).firstOrNull;
    if (app != null) {
      _role = app['role']?.toString();
      if (o.isNotEmpty && o['applicationStatus'] == null && app['status'] != null) o = {...o, 'applied': true, 'applicationStatus': app['status']};
    }
    setState(() { _opp = o.isEmpty ? null : o; _loading = false; });
  }

  Future<void> _confirm() async {
    final d = ref.read(dictProvider);
    setState(() { _busy = true; _error = ''; });
    try {
      final r = asMap(await api.post('/api/cv/validate/${widget.oppId}', {'code': widget.code}));
      if (mounted) setState(() => _done = r);
    } catch (e) {
      final err = e is ApiError ? e : null;
      final byCode = err?.code == null ? null : d.sNode('validate.errors.${err!.code}');
      setState(() => _error = err == null || err.status == null || err.status == 0
          ? d.s('validate.offline')
          : (byCode is String ? byCode : (err.message.isNotEmpty ? err.message : d.s('validate.genericError'))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String v(String k, [Map<String, Object?> x = const {}]) => d.s('validate.$k', x);
    final opp = _opp;
    final org = [opp?['orgName'], opp?['org_name'], opp?['organization_name']].map((e) => e?.toString() ?? '').firstWhere((e) => e.isNotEmpty, orElse: () => '');
    final isMeeting = opp?['type'] == 'sedinta';
    final status = opp?['applicationStatus']?.toString();
    final applied = truthy(opp?['applied']) || status != null;
    final day = opp?['event_start_date'] ?? opp?['deadline'];
    final roleWord = _role == null ? null : d.sNode('apps.roles.$_role')?.toString();
    final done = _done;
    final credits = toInt(done?['points_earned']);

    final Widget body;
    if (_loading) {
      body = const PaSkeleton(height: 320);
    } else if (done != null) {
      final attendance = asMap(done['attendance']);
      // validate/page.tsx:86-94: a guest gets its own message and no CV button.
      final guest = truthy(done['guest']);
      final text = guest
          ? (truthy(done['already_checked_in']) ? v('doneGuestAgain') : v('doneGuest'))
          : truthy(done['meeting'])
          ? (truthy(done['already_checked_in']) ? v('doneMeetingAgain') : v('doneMeeting'))
          : attendance.isNotEmpty ? v('doneProgram', {'attended': attendance['attended'], 'held': attendance['held']})
          : v('doneCv', {'title': str(opp?['title'])});
      body = Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(26),
            boxShadow: const [BoxShadow(color: Color(0xBF064E3B), blurRadius: 40, spreadRadius: -22, offset: Offset(0, 22))]),
        child: Stack(children: [
          Positioned.fill(child: LayoutBuilder(builder: (context, c) => DecoratedBox(decoration: BoxDecoration(gradient: CssRadialGradient(
              size: c.biggest, rx: 1.2, ry: 1.2, at: Alignment.topRight, colors: const [Pa.e500, Pa.e700, Color(0xFF064E3B)], stops: const [0, .46, 1]))))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 28, 20, 28),
            child: Column(children: [
              Container(width: 72, height: 72, decoration: BoxDecoration(borderRadius: BorderRadius.circular(24),
                  gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.e700, Pa.e500])),
                  child: const Center(child: PaIcon('check', size: 36, color: Colors.white, strokeWidth: 2.6))),
              const SizedBox(height: 14),
              Text(v('doneTitle'), textAlign: TextAlign.center, style: PaType.disp(30, color: Colors.white, tracking: -.02)),
              const SizedBox(height: 14),
              Text(text, textAlign: TextAlign.center, style: PaType.text(15, color: Pa.e50, height: 1.4)),
              if (credits > 0) ...[const SizedBox(height: 14), AnimatedNumberText(v('credits', {'n': credits}), textAlign: TextAlign.center, style: PaType.disp(26, color: Colors.white, tracking: -.02))],
              const SizedBox(height: 14),
              if (!truthy(done['meeting']) && !guest) ...[PaButton(v('seeCv'), size: PaBtnSize.lg, block: true, onTap: () => context.go('/app/cv')), const SizedBox(height: 8)],
              PaButton(v('myApps'), kind: PaBtnKind.soft, block: true, onTap: () => context.go(truthy(done['meeting']) ? '/app/sedinte' : '/app/applications')),
            ]),
          ),
        ]),
      );
    } else {
      final dayText = day == null ? null : '${fmtDate(day, 'EEEE, d MMMM', d.locale)}${str(opp?['event_time']).isNotEmpty ? ' · ${opp!['event_time']}' : ''}';
      Widget? note;
      if (isMeeting) {
        note = PaNote(v('meeting'), tone: PaNoteTone.blue);
      } else if (status == 'accepted') {
        // Preflight makes the svg a block: on the web the icon sits on its own line above the text.
        note = PaNote(null, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PaIcon('checkCircle', size: 16, color: Pa.e800),
          Text(roleWord != null ? v('accepted', {'role': d.s('apps.as', {'role': roleWord})}) : v('acceptedNoRole')),
        ]));
      } else if (status == 'pending') {
        note = PaNote(v('pending'), tone: PaNoteTone.blue);
      } else if (!applied) {
        note = PaNote(v('notApplied'), tone: PaNoteTone.blue);
      }
      final Widget action = isMeeting || (applied && status != 'pending')
          ? PaButton(_busy ? v('confirming') : v('confirm'), icon: 'check', size: PaBtnSize.lg, block: true, onTap: _busy ? null : _confirm)
          : applied
              ? PaButton(v('seeStatus'), kind: PaBtnKind.soft, size: PaBtnSize.lg, block: true, onTap: () => context.go('/app/applications'))
              : PaButton(v('seeEvent'), size: PaBtnSize.lg, block: true, onTap: () => context.push('/app/opportunities/${widget.oppId}'));
      final items = <Widget>[
        Row(children: [const PaIcon('qr', size: 16, color: Pa.soft), const SizedBox(width: 6), Expanded(child: PaMono(v('opened')))]),
        PaCard(child: PaCover(tone: CoverTone.forType(opp?['type']?.toString()), height: 150, seed: widget.oppId, wave: true)),
        if (dayText != null) Align(alignment: Alignment.centerLeft, child: PaStatus(dayText)),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PaMono(v('confirmAt')),
          const SizedBox(height: 4),
          Text(str(opp?['title']), style: PaType.disp(30, height: 1.05, tracking: -.02)),
          const SizedBox(height: 6),
          Text([org, str(opp?['location'])].where((e) => e.isNotEmpty).join(' · '), style: PaType.sub),
        ]),
        ?note,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ExpandableSection(open: _error.isNotEmpty, child: _error.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(bottom: 14), child: PaNote(null, tone: PaNoteTone.red, child: Text.rich(TextSpan(children: [
            TextSpan(text: '${v('failedTitle')}. ', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: _error),
          ]))))),
          action,
        ]),
      ];
      body = PaCard(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 14), items[i]],
        ]),
      );
    }

    return Center(child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520),
      child: PaPage(children: [
        const Row(children: [PaBack(href: '/app/checkin')]),
        DirectionalSwitcher(index: _loading ? 0 : done != null ? 2 : 1, child: body),
      ]),
    ));
  }
}

// ── /app/invite ─────────────────────────────────────────────────────────────

final _referralKey = key('/api/students/referral');

/// Invite a friend (Student-Invita), with the referral rules as they work.
class StudentInviteScreen extends ConsumerWidget {
  const StudentInviteScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String i(String k, [Map<String, Object?> v = const {}]) => d.s('invite.$k', v);
    final verified = isVerifiedStudent(ref);
    // Also for an unverified student: whether invitations are on is not tied to verification.
    final v = ref.watch(swr(_referralKey));
    final closed = asMap(v.value)['open'] == false;
    final data = asMap(v.value);
    final stats = asMap(data['stats']);
    final reward = stats['rewardPerReferral'] ?? 10;
    final bonus = stats['refereeBonus'] ?? 15;
    final max = toInt(stats['maxInvites'], 5);
    final days = stats['windowDays'] ?? 30;
    final link = str(data['referralLink']);
    final text = '${i('shareText', {'bonus': bonus})} $link';
    final pausedUntil = stats['availableAgainAt'] == null ? null : fmtDate(stats['availableAgainAt'], 'd MMMM', d.locale, capitalize: false);
    final used = toInt(stats['usedInWindow']);

    Future<void> copy() async {
      try {
        await Clipboard.setData(ClipboardData(text: link));
        toast(i('copied'), success: true);
      } catch (_) {
        toast(i('copyFailed'), error: true);
      }
    }

    Future<void> share() async {
      try {
        await SharePlus.instance.share(ShareParams(title: 'CVISOR', text: text));
      } catch (_) {}
    }

    final children = <Widget>[
      Row(children: [
        PaBack(href: '/app', label: i('back')),
        const SizedBox(width: 12),
        Expanded(child: Text(i('title'), style: PaType.stitle)),
      ]),
      if (!closed) PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaCover(tone: CoverTone.amber, height: 170, wave: true, seed: 'invite', child: Positioned(left: 18, bottom: 32,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240),
                child: Text(i('headline', {'reward': reward, 'bonus': bonus}), style: PaType.disp(34, height: .95))))),
        const SizedBox(height: 8),
        Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 16), child: Text(i('condition', {'max': max, 'days': days}), style: PaType.sub.copyWith(fontSize: 14, height: 1.5))),
      ])),
    ];

    if (closed) {
      // Invitations are off: the dates are the admin's secret, the student is only told to keep an eye out.
      // `.card.pad` with 40/24 padding and a 14px gap; the heading (28/1.1) and the text (15/1.55) wrap balanced.
      children.add(PaCard(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const ExcludeSemantics(child: Text('🤫', textAlign: TextAlign.center, style: TextStyle(fontSize: 48, height: 1))),
        const SizedBox(height: 14),
        Center(child: PaTag(i('closedTag'), kind: PaTagKind.credit)),
        const SizedBox(height: 14),
        _Balanced(i('closedTitle'), style: PaType.disp(28, height: 1.1)),
        const SizedBox(height: 14),
        _Balanced(i('closedText'), style: PaType.sub.copyWith(fontSize: 15, height: 1.55)),
      ]))));
    } else if (!verified) {
      children.add(PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(i('verifiedOnly'), style: PaType.sub.copyWith(fontSize: 14)),
        const SizedBox(height: 10),
        PaButton(i('verify'), onTap: () => openVerifyStudentSheet(context, ref)),
      ])));
    } else if (v.hasError && !v.hasValue) {
      children.add(LoadError(message: i('loadFailed'), onRetry: () => revalidate(ref, _referralKey)));
    } else if (!v.hasValue) {
      children.add(const PaSkeleton(height: 220));
    } else {
      final steps = {
        'email': i('stepEmail'), 'student': i('stepStudent'), 'activity': i('stepActivity'), 'ready': i('stepReady'),
        'rewarded': i('stepRewarded'), 'overLimit': i('stepOverLimit'), 'closed': i('stepClosed'),
      };
      final friends = asList(data['invitedFriends']);
      Widget ghost(String icon, String label, VoidCallback onTap) => Expanded(child: PaButton(label, icon: icon, kind: PaBtnKind.ghost, padX: 6, onTap: onTap));
      children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaMono(i('yourCode')),
        const SizedBox(height: 8),
        Opacity(
          opacity: pausedUntil != null ? .55 : 1,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.only(left: 18, right: 8),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: Pa.shadow),
            child: Row(children: [
              Expanded(child: Text(str(data['referralCode']), style: PaType.num(PaType.disp(26, color: Pa.b700, tracking: .06)))),
              const SizedBox(width: 8),
              PaButton(i('copyLink'), icon: 'copy', size: PaBtnSize.sm, onTap: pausedUntil != null ? null : copy),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        if (pausedUntil != null) PaNote(i('paused', {'date': pausedUntil, 'max': max, 'days': days}), tone: PaNoteTone.amber)
        else Row(children: [
          ghost('chat', i('whatsapp'), () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'), mode: LaunchMode.externalApplication)),
          const SizedBox(width: 8),
          ghost('instagram', i('instagram'), share),
          const SizedBox(width: 8),
          ghost('link', i('link'), copy),
        ]),
      ]));
      children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: AnimatedNumberText(i('friends', {'n': stats['totalInvited'] ?? 0}).toUpperCase(), style: PaType.monoLabel(color: Pa.soft, weight: FontWeight.w500, height: 1.5))),
          const SizedBox(width: 10),
          PaStatus(i('friendsCount', {'used': used, 'max': max, 'days': days})),
        ]),
        const SizedBox(height: 8),
        _AmberBar(used / (max < 1 ? 1 : max)),
        const SizedBox(height: 8),
        if (friends.isEmpty) PaCard(pad: true, child: Text(i('noFriends'), style: PaType.sub))
        else PaList(children: [
          for (final f in friends) _StaticRow(
            leading: PaAvatar(name: str(f['name']), size: 40),
            title: str(f['name']),
            sub: steps[str(f['step'])] ?? '',
            trailing: switch (str(f['step'])) {
              'rewarded' => PaTag(i('received', {'n': f['pointsAwarded']}), kind: PaTagKind.credit),
              'overLimit' => PaTag(i('overLimit'), kind: PaTagKind.plain),
              'closed' => null,
              _ => PaTag(i('waiting'), kind: PaTagKind.plain),
            },
          ),
        ]),
      ]));
      children.add(Text(i('verifiedOnly'), textAlign: TextAlign.center, style: PaType.hint));
    }
    return PaPage(narrow: true, onRefresh: verified ? () async => revalidate(ref, _referralKey) : null, children: children);
  }
}

/// `.bar.am`: the amber track (8 tall) with the amber share growing in.
/// CSS `text-wrap: balance` for centred text: the narrowest width that keeps the same number of lines.
class _Balanced extends StatelessWidget {
  const _Balanced(this.text, {required this.style});
  final String text;
  final TextStyle style;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final painter = TextPainter(
          text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout(maxWidth: box.maxWidth);
        final lines = painter.computeLineMetrics().length;
        var low = 0.0, high = box.maxWidth;
        while (high - low > 1) {
          final mid = (low + high) / 2;
          painter.layout(maxWidth: mid);
          if (painter.computeLineMetrics().length > lines) {
            low = mid;
          } else {
            high = mid;
          }
        }
        painter.dispose();
        return Center(child: SizedBox(width: high.ceilToDouble(), child: Text(text, textAlign: TextAlign.center, style: style)));
      });
}

class _AmberBar extends StatelessWidget {
  const _AmberBar(this.value);
  final double value;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 8, color: const Color(0xFFFEF0C7),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1)),
            duration: Motion.of(context, const Duration(milliseconds: 1100)), curve: Pa.ease,
            builder: (_, x, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: x,
                child: Container(decoration: BoxDecoration(color: const Color(0xFFF59E0B), borderRadius: BorderRadius.circular(999)))),
          ),
        ),
      );
}
