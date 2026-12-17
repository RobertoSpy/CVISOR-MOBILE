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
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../common/badges.dart' show badgeName;
import 'event_card.dart' show opportunityTypeLabel;
import 'event_detail.dart' show FaqItem, GlassTag, endOfDay;
import 'more_kit.dart';
import 'student_common.dart';
import '../../core/ui/motion.dart';
// app/(student)/app/organizations/[id]/page.tsx: an organization as a student sees it
// (Student-Organizatie): follow, what it does, its events, its team and its badges.

const _tabs = ['about', 'events', 'team', 'badges'];
const _tints = [Pa.b700, Pa.b600, Pa.b500, Pa.e600, Pa.b800];

String _orgKey(String id) => key('/api/organizations/users/$id');
String _s(dynamic v) => v == null ? '' : '$v';

String _socialIcon(String url) {
  final u = url.toLowerCase();
  if (u.startsWith('mailto:')) return 'mail';
  if (u.contains('instagram')) return 'instagram';
  if (u.contains('facebook')) return 'facebook';
  if (u.contains('linkedin')) return 'linkedin';
  return 'globe';
}

/// opportunity.ts getIsOver: archived or expired, or past the end of its last day.
bool _isOver(Map<String, dynamic> e) {
  if (e['status'] == 'archived' || e['status'] == 'expired') return true;
  final end = endOfDay(truthy(e['is_program']) ? e['event_end_date'] : e['deadline']);
  return end != null && end < DateTime.now().millisecondsSinceEpoch;
}

String _day10(dynamic v) { final s = _s(v); return s.length >= 10 ? s.substring(0, 10) : s; }

/// eventDisplay.whenLabel: "Azi", "Lun, 27 oct", "Din 3 nov" for a program, "Până pe 30.10" for a recruitment.
String whenLabel(Map<String, dynamic> e, Dict d) {
  final l = d.locale;
  final start = _day10(e['event_start_date']);
  final today = bucharestDay();
  if (e['type'] == 'recrutare' || e['type'] == 'anunt' || start.isEmpty) {
    final until = _day10(e['deadline']);
    if (until.isEmpty) return '';
    return d.t('orgApp.events.until', {'date': fmtDate(until, 'dd.MM', l, capitalize: false)});
  }
  if (truthy(e['is_program']) && start.compareTo(today) > 0) {
    return d.t('orgApp.events.from', {'date': fmtDate(start, 'd MMM', l, capitalize: false).replaceFirst('.', '')});
  }
  final end = _day10(e['event_end_date']).isNotEmpty ? _day10(e['event_end_date']) : start;
  if (start.compareTo(today) <= 0 && today.compareTo(end) <= 0) return d.t('orgApp.events.today');
  return fmtDate(start, 'EEE, d MMM', l).replaceAll('.', '');
}

class StudentOrganizationScreen extends ConsumerStatefulWidget {
  const StudentOrganizationScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<StudentOrganizationScreen> createState() => _StudentOrganizationScreenState();
}

class _StudentOrganizationScreenState extends ConsumerState<StudentOrganizationScreen> {
  String _tab = 'about';
  bool _bioOpen = false;
  int? _faqOpen = 0;
  String? _year;
  bool? _following;
  bool _followBusy = false;
  final _deptOpen = <String>{};

  Future<void> _toggleFollow(String orgId, bool isFollowing) async {
    final d = ref.read(dictProvider);
    setState(() { _followBusy = true; _following = !isFollowing; });
    final next = !isFollowing;
    try {
      if (next) {
        await api.post('/api/users/follows', {'orgId': orgId});
      } else {
        await api.delete('/api/users/follows/$orgId');
      }
    } catch (_) {
      if (mounted) setState(() => _following = !next);
      toast(d.s('events.followFailed'), error: true);
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final l = d.locale;
    String c(String k, [Map<String, Object?> v = const {}]) => d.t('orgApp.publicProfile.$k', v);
    final v = ref.watch(swr(_orgKey(widget.id)));
    final back = PaBack(href: '/app/opportunities?view=orgs', label: d.s('common.back'));
    if (v.hasError && !v.hasValue) {
      return PaPage(children: [Row(children: [back]), LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, _orgKey(widget.id)))]);
    }
    if (!v.hasValue) return const PaPage(animate: false, children: [PaSkeleton(height: 220), PaSkeleton(height: 160)]);

    final res = asMap(v.value);
    final profile = res['profile'] is Map ? {...res, ...asMap(res['profile'])} : res;
    final events = asList(profile['opportunities']).where((e) => e['type'] != 'sedinta').toList();
    final orgId = _s(profile['user_id'] ?? profile['id'] ?? widget.id);
    final name = _s(profile['name']);
    final avatar = _s(profile['avatar_url']).isNotEmpty ? _s(profile['avatar_url']) : _s(profile['avatarUrl']);
    final banner = _s(profile['banner_url']).isNotEmpty ? _s(profile['banner_url']) : _s(profile['bannerUrl']);
    final video = _s(profile['video_url']).isNotEmpty ? _s(profile['video_url']) : _s(profile['videoUrl']);
    final badges = ((profile['badges'] as List?) ?? const []).map((b) => b is Map ? _s(b['code']) : _s(b)).toList();
    final progress = levelProgress(toDouble(profile['points']), badges);
    final seasonWins = badges.where((code) => RegExp(r'^leader_org_lvl\d+$', caseSensitive: false).hasMatch(code)).toList();
    final recognized = profile['affiliation_status'] == 'approved' && _s(profile['faculty_name']).isNotEmpty;
    final typeLabel = profile['org_type'] == null ? null : d.node('orgApp.editor.types.${profile['org_type']}')?.toString();
    final tags = [
      ?typeLabel,
      if (profile['founded_year'] != null && toInt(profile['founded_year']) != 0) c('since', {'year': profile['founded_year']}),
      if (_s(profile['location']).isNotEmpty) _s(profile['location']),
    ];
    final rawSocial = profile['social'];
    final socials = <(String, String)>[
      if (rawSocial is List) for (final s in asList(rawSocial)) (_s(s['name']), _s(s['url']))
      else if (rawSocial is Map) for (final e in asMap(rawSocial).entries) if (e.value is String) (e.key, e.value as String),
    ].where((s) => s.$2.trim().isNotEmpty).toList();
    final contacts = asList(profile['contactPersons'] ?? profile['contact_persons']).where((p) => _s(p['email']).trim().isNotEmpty || _s(p['phone']).trim().isNotEmpty).toList();
    final leaders = asList(profile['keyPeople']);
    final faq = ((profile['faq'] as List?) ?? const []).map((f) => f is String
        ? (q: f, a: '')
        : (q: [asMap(f)['question'], asMap(f)['q'], asMap(f)['text']].map(_s).firstWhere((x) => x.isNotEmpty, orElse: () => ''),
            a: [asMap(f)['answer'], asMap(f)['a']].map(_s).firstWhere((x) => x.isNotEmpty, orElse: () => ''))).where((f) => f.q.isNotEmpty).toList();
    final depts = asList(profile['departments']).where((x) => x['is_active'] != false).toList();
    final isFollowing = _following ?? truthy(profile['isFollowing']);
    final followers = (toInt(profile['followerCount']) + (_following == null ? 0 : (_following! ? 1 : 0) - (truthy(profile['isFollowing']) ? 1 : 0))).clamp(0, 1 << 31);
    final publicUrl = '$publicSiteUrl/organizatii/${_s(profile['slug']).isNotEmpty ? profile['slug'] : orgId}';
    final upcoming = events.where((e) => !_isOver(e)).toList();
    final past = events.where(_isOver).toList();
    String yearOf(Map<String, dynamic> e) { final s = _s(e['event_start_date'] ?? e['deadline'] ?? e['created_at']); return s.length >= 4 ? s.substring(0, 4) : ''; }
    final years = past.map(yearOf).where((y) => y.isNotEmpty).toSet().toList()..sort((a, b) => b.compareTo(a));
    final shownYear = _year != null && years.contains(_year) ? _year : years.firstOrNull;
    final history = past.where((e) => yearOf(e) == shownYear).toList()
      ..sort((a, b) => _s(b['event_start_date'] ?? b['deadline']).compareTo(_s(a['event_start_date'] ?? a['deadline'])));
    final recruitment = upcoming.where((e) => e['type'] == 'recrutare' && e['status'] == 'active').firstOrNull;
    String shortDay(Map<String, dynamic> e) {
      final value = _day10(e['event_start_date'] ?? e['deadline']);
      return value.isEmpty ? '' : fmtDate(value, 'dd MMM', l, capitalize: false).replaceFirst('.', '');
    }
    // The head count stays with the organization and the admin: students do not see it.
    final infoLine = c('level', {'n': progress.level});

    // ── cover with the back and share buttons and the avatar hanging below it
    final cover = Bleed(child: Stack(clipBehavior: Clip.none, children: [
      AppCover(type: 'autodezvoltare', seed: name, banner: banner, height: 170),
      Positioned(left: 16, right: 16, top: 16, child: Row(children: [
        back, const Spacer(),
        PaIconButton('share', label: c('share'), onTap: () => openShareSheet(context, ref, title: d.s('share.profileTitle'), hint: d.s('share.profileHint'),
            url: publicUrl, heading: name, line: infoLine, saveQr: true)),
      ])),
      Positioned(left: 16, bottom: -40, child: MoreAv(name: name, url: avatar, size: 88, fontSize: 30, radius: 28, border: Border.all(color: Pa.ground, width: 4))),
    ]));

    final identity = Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: PaType.disp(28, height: 1)),
            if (_s(profile['headline']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6),
                child: Text(_s(profile['headline']), style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700, height: 1.4))),
            Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
              Semantics(label: c('verified'), child: Container(width: 22, height: 22, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle),
                  child: const Center(child: PaIcon('check', size: 14, color: Colors.white, strokeWidth: 2.6)))),
              const SizedBox(width: 6),
              Container(height: 24, padding: const EdgeInsets.symmetric(horizontal: 9), alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100), colors: [Pa.b700, Pa.e500])),
                  child: AnimatedNumberText(c('level', {'n': progress.level}), style: PaType.text(12, weight: FontWeight.w700, color: Colors.white, height: 1))),
            ])),
          ])),
          const SizedBox(width: 10),
          AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.centerRight, clipBehavior: Clip.none, child: isFollowing
              ? PaButton(d.s('events.following'), icon: 'check', kind: PaBtnKind.soft, size: PaBtnSize.sm, busy: false, onTap: _followBusy ? null : () => _toggleFollow(orgId, isFollowing))
              : PaButton(c('follow'), size: PaBtnSize.sm, onTap: _followBusy ? null : () => _toggleFollow(orgId, isFollowing))),
        ]),
        if (tags.isNotEmpty || recognized) ...[
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in tags) PaTag(t),
            if (recognized) PaTag(d.t('orgApp.profile.recognized', {'faculty': profile['faculty_name']}), kind: PaTagKind.ok),
          ]),
        ],
        const SizedBox(height: 10),
        Text.rich(TextSpan(style: PaType.text(14, color: Pa.muted), children: [
          WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: AnimatedNumberText('$followers', style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink))),
          TextSpan(text: ' ${c('followers')}'),
          const TextSpan(text: ' · '),
          WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: AnimatedNumberText('${events.length}', style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink))),
          TextSpan(text: ' ${c('events')}'),
        ])),
        if (socials.isNotEmpty) ...[
          const SizedBox(height: 12),
          Semantics(label: c('socials'), child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (label, url) in socials) PaPressable(
              onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication), semanticLabel: label, scale: .94,
              child: Container(width: 44, height: 44, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: Pa.shadow),
                  child: Center(child: PaIcon(_socialIcon(url), color: Pa.b700))),
            ),
          ])),
        ],
      ]),
    );

    final seg = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: const Color(0xFFE6EEFC), borderRadius: BorderRadius.circular(16)),
      child: Semantics(label: c('sections'), child: SlidingTabIndicator(index: _tabs.indexOf(_tab), spacing: 4, flex: [for (final _ in _tabs) 1], tabs: [
        for (var i = 0; i < _tabs.length; i++)
          Semantics(selected: _tab == _tabs[i], child: PaPressable(
            onTap: () => setState(() => _tab = _tabs[i]), semanticLabel: c('tabs.${_tabs[i]}'),
            child: Container(
              height: 42, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 2),
              child: AnimatedDefaultTextStyle(
                duration: Motion.of(context, Motion.fast),
                style: PaType.text(13.5, weight: FontWeight.w600, color: _tab == _tabs[i] ? Pa.b800 : Pa.soft, height: PaType.normalGeist),
                child: Text(c('tabs.${_tabs[i]}'), maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
            ),
          )),
      ])),
    );

    Widget stackLg(List<Widget> items) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 14), items[i]],
        ]);
    Widget betweenHead(String title, String hint, {double hintSize = 12}) => Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(title, style: PaType.h3)), const SizedBox(width: 10), AnimatedNumberText(hint, style: PaType.hint.copyWith(fontSize: hintSize)),
        ]);
    final lbl = PaType.text(14, weight: FontWeight.w600, color: Pa.ink);
    final para = PaType.text(14, color: Pa.muted, height: 1.5);

    Widget pane;
    if (_tab == 'about') {
      final bio = _s(profile['bio']);
      pane = stackLg([
        if (bio.isNotEmpty || _s(profile['history']).isNotEmpty || _s(profile['volunteer_offer']).isNotEmpty) PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (bio.isNotEmpty) ...[
            Text(c('aboutUs'), style: lbl),
            const SizedBox(height: 8),
            AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topLeft, child: Text(bio, maxLines: _bioOpen ? null : 3, overflow: _bioOpen ? null : TextOverflow.ellipsis, style: PaType.text(14, color: Pa.muted, height: 1.55))),
            if (bio.length > 200) ...[const SizedBox(height: 8), Semantics(expanded: _bioOpen, child: PaLinkButton(_bioOpen ? c('readLess') : c('readAll'), onTap: () => setState(() => _bioOpen = !_bioOpen)))],
          ],
          if (_s(profile['history']).isNotEmpty) ...[
            if (bio.isNotEmpty) const SizedBox(height: 8),
            Padding(padding: EdgeInsets.only(top: bio.isNotEmpty ? 6 : 0), child: Text(c('story'), style: lbl)),
            const SizedBox(height: 8), Text(_s(profile['history']), style: para),
          ],
          if (_s(profile['volunteer_offer']).isNotEmpty) ...[
            if (bio.isNotEmpty || _s(profile['history']).isNotEmpty) const SizedBox(height: 8),
            Padding(padding: EdgeInsets.only(top: bio.isNotEmpty || _s(profile['history']).isNotEmpty ? 6 : 0), child: Text(c('offer'), style: lbl)),
            const SizedBox(height: 8), Text(_s(profile['volunteer_offer']), style: para),
          ],
        ])),
        if (recognized) PaCard(child: MoreRow(subBlock: true, leading: const PaIco('shield', tone: PaIcoTone.em), title: c('recognizedTitle'), titleWeight: FontWeight.w600,
            sub: [_s(profile['university_short_name']).isNotEmpty ? _s(profile['university_short_name']) : _s(profile['university_name']), _s(profile['faculty_name'])].where((e) => e.isNotEmpty).join(' · '))),
        if (video.isNotEmpty) PaVideoBox(url: video, label: c('playVideo'), poster: AppCover(type: 'autodezvoltare', seed: '$name-video', banner: banner, height: 190)),
        if (faq.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(c('faq'), style: PaType.h3),
          for (final (i, f) in faq.indexed) ...[const SizedBox(height: 8), FaqItem(q: f.q, a: f.a, open: _faqOpen == i, onTap: () => setState(() => _faqOpen = _faqOpen == i ? null : i))],
        ]),
        Center(child: PaPressable(
          onTap: () => openReportSheet(context, ref, type: 'organization', id: orgId, name: name), semanticLabel: d.t('orgApp.report.title'),
          child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 36), child: Row(mainAxisSize: MainAxisSize.min, children: [
            const PaIcon('flag', size: 15, color: Pa.soft), const SizedBox(width: 4),
            Text(d.t('orgApp.report.title'), style: PaType.text(13, weight: FontWeight.w600, color: Pa.soft, height: PaType.normalGeist)),
          ])),
        )),
      ]);
    } else if (_tab == 'events') {
      pane = stackLg([
        if (events.isEmpty) PaNote(c('noEvents'), tone: PaNoteTone.blue),
        if (upcoming.isNotEmpty) ...[
          betweenHead(c('now'), upcoming.length == 1 ? c('openOne') : c('openCount', {'n': upcoming.length}), hintSize: 13),
          Bleed(child: SingleChildScrollView(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, e) in upcoming.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                () {
              final when = whenLabel(e, d);
              return SizedBox(width: 250, child: PaCard(textColor: Pa.ink, onTap: () => context.push('/app/opportunities/${e['id']}'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppCover(type: _s(e['type']), seed: e['id'] ?? i, banner: _s(e['banner_image']), height: 150, child: Positioned.fill(child: Stack(children: [
                  Positioned(left: 12, top: 12, child: GlassTag(opportunityTypeLabel(d, _s(e['type'])))),
                  if (when.isNotEmpty) Positioned(left: 12, bottom: 12, child: GlassTag(when)),
                ]))),
                Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_s(e['title']), style: PaType.text(16, weight: FontWeight.w700, color: Pa.ink, height: 1.25)),
                  if (_s(e['location']).isNotEmpty || _s(e['city']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
                      child: Text([_s(e['location']), _s(e['city'])].where((x) => x.isNotEmpty).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub)),
                ])),
              ])));
                }(),
              ],
            ])),
          )),
        ],
        if (past.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          betweenHead(c('history'), past.length == 1 ? c('historyOne') : c('historyCount', {'n': past.length}), hintSize: 13),
          if (years.length > 1) ...[
            const SizedBox(height: 10),
            Semantics(label: c('year'), child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: SlidingGroup(
              index: years.indexOf(shownYear ?? ''),
              count: years.length,
              tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
              builder: (context, tab) => Row(mainAxisSize: MainAxisSize.min, children: [
                for (final (i, y) in years.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  tab(i, Semantics(selected: y == shownYear, child: PaPressable(
                    onTap: () => setState(() => _year = y),
                    scale: .96, semanticLabel: y,
                    child: Container(
                      height: 36, padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        AnimatedDefaultTextStyle(
                          duration: Motion.of(context, Motion.fast),
                          style: PaType.text(14, weight: FontWeight.w600, color: y == shownYear ? Colors.white : Pa.b800, height: 1),
                          child: Text(y),
                        ),
                      ]),
                    ),
                  ))),
                ],
              ]),
            ))),
          ],
          const SizedBox(height: 10),
          DirectionalSwitcher(index: years.indexOf(shownYear ?? '').clamp(0, years.length), child: _Grid2(children: [
            for (final (i, e) in history.indexed) PaRise(index: i, child: () {
              final archived = e['status'] == 'archived';
              final inner = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppCover(type: _s(e['type']), seed: e['id'] ?? i, banner: _s(e['banner_image']), height: 86,
                    child: Positioned(left: 8, top: 8, child: PaStatus(archived ? c('statusArchived') : c('statusDone'), tone: archived ? PaStTone.info : PaStTone.ok))),
                Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text([shortDay(e), opportunityTypeLabel(d, _s(e['type']))].where((x) => x.isNotEmpty).join(' · '), style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700)),
                  const SizedBox(height: 3),
                  Text(_s(e['title']), style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink, height: 1.25)),
                ])),
              ]);
              return PaCard(textColor: Pa.ink, onTap: archived ? null : () => context.push('/app/opportunities/${e['id']}'), child: inner);
            }()),
          ])),
          const SizedBox(height: 10),
          Text(c('historyNote'), textAlign: TextAlign.center, style: PaType.hint),
        ]),
      ]);
    } else if (_tab == 'team') {
      final partners = asList(profile['partners']);
      pane = stackLg([
        betweenHead(c('leadership'), c('leadershipHint')),
        if (leaders.isNotEmpty) MoreList(children: [
          for (final (i, p) in leaders.indexed) MoreRow(subBlock: true, 
            leading: MoreAv(name: _s(p['name']), url: _s(p['avatarUrl']).isNotEmpty ? _s(p['avatarUrl']) : _s(p['avatar_url']), size: 44, fontSize: 15, color: _tints[i % _tints.length]),
            title: _s(p['name']), sub: [_s(p['role']), _s(p['departmentName'])].where((e) => e.isNotEmpty).join(' · '),
          ),
        ]) else PaNote(c('noLeaders'), tone: PaNoteTone.blue),
        if (depts.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(c('departments'), style: PaType.h3)),
          MoreList(children: [
            for (final dep in depts) () {
              final id = _s(dep['id']);
              final open = _deptOpen.contains(id);
              final roles = () {
                final t = _s(dep['roles']);
                if (t.isEmpty) return <String>[];
                final sep = RegExp(r'\r?\n').hasMatch(t) ? RegExp(r'\r?\n') : RegExp(',');
                return t.split(sep).map((r) => r.trim()).where((r) => r.isNotEmpty).toList();
              }();
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  PaPressable(
                    onTap: () => setState(() => open ? _deptOpen.remove(id) : _deptOpen.add(id)),
                    child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 56), child: Row(children: [
                      Expanded(child: Text(_s(dep['name']), style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink))),
                      const SizedBox(width: 10),
                      MorphChevron(open: open, child: const PaIcon('down', size: 20, color: Pa.b300)),
                    ])),
                  ),
                  ExpandableSection(open: open, child: Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final (j, w) in <Widget>[
                      if (_s(dep['description']).isNotEmpty) Text(_s(dep['description']), style: PaType.sub.copyWith(height: 1.5)),
                      if (roles.isNotEmpty) ...[Text(c('roles'), style: lbl), Text(roles.join(', '), style: PaType.sub.copyWith(height: 1.5))],
                      if (_s(dep['expectations_benefits']).isNotEmpty) ...[Text(c('expectations'), style: lbl), Text(_s(dep['expectations_benefits']), style: PaType.sub.copyWith(height: 1.5))],
                    ].indexed) ...[if (j > 0) const SizedBox(height: 6), w],
                  ]))),
                ]),
              );
            }(),
          ]),
        ],
        if (partners.isNotEmpty) ...[
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(c('partners'), style: PaType.h3)),
          MoreList(children: [
            for (final (i, p) in partners.indexed) MoreRow(subBlock: true, 
              onTap: () => context.push('/app/organizations/${_s(p['org_slug']).isNotEmpty ? p['org_slug'] : p['org_id']}'),
              leading: MoreAv(name: _s(p['org_name']), url: _s(p['org_logo']), size: 44, fontSize: 15, color: _tints[i % _tints.length]),
              title: _s(p['org_name']), sub: _s(p['label']), trailing: const SizedBox.shrink(),
            ),
          ]),
        ],
        if (recruitment != null) PaButton(c('openRecruitment'), block: true, onTap: () => context.push('/app/opportunities/${recruitment['id']}'))
        else PaNote(c('noRecruitment'), tone: PaNoteTone.blue),
        if (contacts.isNotEmpty || _s(profile['address']).isNotEmpty || _s(profile['location']).isNotEmpty) ...[
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(c('contact'), style: PaType.h3)),
          MoreList(children: [
            for (final p in contacts) ...[
              if (_s(p['email']).isNotEmpty) MoreRow(
                onTap: () => launchUrl(Uri.parse('mailto:${p['email']}')), trailing: const SizedBox.shrink(), titleWeight: FontWeight.w600, subMaxLines: 1,
                leading: MoreAv(name: _s(p['name']).isNotEmpty ? _s(p['name']) : _s(p['email']), size: 44, fontSize: 15, color: Pa.b800),
                title: _s(p['name']).isNotEmpty ? _s(p['name']) : _s(p['email']), sub: '${c('contactPerson')} · ${p['email']}',
              ),
              if (_s(p['phone']).isNotEmpty) MoreRow(
                onTap: () => launchUrl(Uri.parse('tel:${_s(p['phone']).replaceAll(RegExp(r'\s+'), '')}')), trailing: const SizedBox.shrink(), titleWeight: FontWeight.w600,
                leading: const PaIco('phone'), title: _s(p['phone']), sub: _s(p['name']),
              ),
            ],
            if (_s(profile['address']).isNotEmpty || _s(profile['location']).isNotEmpty) MoreRow(
              onTap: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent([_s(profile['address']), _s(profile['location'])].where((e) => e.isNotEmpty).join(', '))}'),
                  mode: LaunchMode.externalApplication),
              trailing: const SizedBox.shrink(), titleWeight: FontWeight.w600, leading: const PaIco('pin'),
              title: _s(profile['address']).isNotEmpty ? _s(profile['address']) : _s(profile['location']),
              sub: _s(profile['address']).isNotEmpty && _s(profile['location']).isNotEmpty ? _s(profile['location']) : null,
            ),
          ]),
        ],
      ]);
    } else {
      Widget medal(String icon, Color bg, Color fg, String title, String sub, {bool locked = false}) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: locked ? Pa.b50 : Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: locked ? null : Pa.shadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 44, height: 44, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)), child: Center(child: PaIcon(icon, color: fg))),
              const SizedBox(height: 6),
              AnimatedNumberText(title, style: PaType.text(14, weight: FontWeight.w700, color: locked ? Pa.soft : Pa.ink)),
              const SizedBox(height: 6),
              AnimatedNumberText(sub, style: PaType.text(12, color: locked ? Pa.soft : Pa.muted)),
            ]),
          );
      final points = toInt(profile['points']);
      pane = stackLg([
        PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 60, height: 60, decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b700, Pa.e500])),
                child: Center(child: AnimatedNumberText('${progress.level}', style: PaType.disp(30, height: 1, color: Colors.white, tracking: -.02)))),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedNumberText(c('levelOf', {'n': progress.level, 'max': levelPoints.length}), style: PaType.disp(24, height: 1, tracking: -.02)),
              const SizedBox(height: 4),
              AnimatedNumberText(progress.next != null ? c('toNext', {'points': points < 0 ? 0 : points, 'cost': progress.cost, 'next': progress.level + 1}) : c('maxLevel'), style: PaType.sub),
            ])),
          ]),
          const SizedBox(height: 12),
          ExcludeSemantics(child: Row(children: [
            for (var i = 0; i < levelPoints.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: Container(height: 8, decoration: BoxDecoration(borderRadius: BorderRadius.circular(4),
                  color: i < progress.level ? null : Pa.b100, gradient: i < progress.level ? Pa.fillGradient : null))),
            ],
          ])),
        ])),
        _Grid2(children: [
          if (recognized) medal('shield', Pa.e100, Pa.e700, d.t('orgApp.profile.recognized', {'faculty': profile['faculty_name']}),
              _s(profile['university_short_name']).isNotEmpty ? _s(profile['university_short_name']) : c('recognizedTitle')),
          for (final code in seasonWins) medal('trophy', Pa.b50, Pa.b700, badgeName(code, locale: l), c('badgeLeader')),
          medal('star', Pa.b50, Pa.b700, '${events.length} ${c('events')}', c('badgePosts')),
          if (toInt(profile['confirmedAttendances']) > 0) medal('qr', Pa.e100, Pa.e700, c('attendances', {'n': profile['confirmedAttendances']}), c('attendancesSub')),
          if (seasonWins.isEmpty) medal('lock', Colors.white, Pa.b300, c('seasonFirst'), c('notYet'), locked: true),
          if (progress.next != null) medal('lock', Colors.white, Pa.b300, c('level', {'n': progress.level + 1}), c('remaining', {'n': progress.remaining}), locked: true),
        ]),
      ]);
    }

    final bottom = (ShellScope.tabbarOf(context) ? 120.0 : 40.0) + MediaQuery.paddingOf(context).bottom;
    return PaPage(
      sticky: 2, stickyTop: 8,
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom),
      onRefresh: () async => revalidate(ref, _orgKey(widget.id)),
      children: [cover, identity, seg, DirectionalSwitcher(index: _tabs.indexOf(_tab), child: pane)],
    );
  }
}

String get publicSiteUrl => Env.siteBase;

/// `.grid2`: two equal columns, 10 apart, rows as tall as their tallest card.
class _Grid2 extends StatelessWidget {
  const _Grid2({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: children[i]),
            const SizedBox(width: 10),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
          ])),
        ],
      ]);
}
