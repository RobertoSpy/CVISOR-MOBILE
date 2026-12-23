import '../common/image_lightbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../shells.dart' show currentProfileProvider;
import '../common/organization_editors.dart';
import '../student/student_common.dart' show levelProgress;
import 'org_b_common.dart';
import 'org_a_common.dart' show oaIsOver, oaWhenLabel;
import '../../core/external_links.dart';
import '../../core/format.dart';
import '../../core/ui/sheets.dart' show openShareSheet, PaVideoBox;
import '../../core/gamification.dart' show levelPoints;
import '../common/badges.dart' show badgeName, achievementBadges;
import '../student/event_card.dart' show opportunityTypeLabel;
import '../student/event_detail.dart' show GlassTag;
import '../../core/ui/motion.dart';
// features/organization/profile/OrgProfileHub.tsx (part): completion, the public profile's head and
// "Despre", the administration rows, the legal details sheet and the partners.

final _legalKey = key('/api/volunteer-contracts/org/legal');
final _statusKey = key('/api/organizations/stats/progress-share-status');
final _partnersKey = key('/api/organizations/partnerships');

/// profileChecklist.organizationMissing: the keys still missing, most valuable first.
List<String> _missing(Map<String, dynamic> p) {
  bool text(dynamic v, [int min = 0]) => v is String && v.trim().length > min;
  bool any(List<String> ks) => ks.any((k) => p[k] != null && '${p[k]}'.isNotEmpty);
  final m = <(String, int)>[
    if (!text(p['name'], 1)) ('name', 15), if (!text(p['headline'], 3)) ('headline', 10), if (!text(p['bio'], 10)) ('bio', 15),
    if (!any(['avatarUrl', 'avatar_url', 'avatar'])) ('avatar', 25), if (!any(['bannerUrl', 'banner_url'])) ('banner', 5),
    if (!text(p['location'], 1)) ('location', 10), if (!any(['videoUrl', 'video_url'])) ('video', 5),
    if (!asList(p['contactPersons'] ?? p['contact_persons']).any((c) => text(c['email']))) ('contacts', 10),
    if (!asList(p['faq']).any((f) => (f['question'] ?? f['q']) != null && (f['answer'] ?? f['a']) != null)) ('faq', 5),
  ]..sort((a, b) => b.$2.compareTo(a.$2));
  return m.map((e) => e.$1).toList();
}

class OrgBProfileScreen extends ConsumerStatefulWidget {
  const OrgBProfileScreen({super.key, this.edit});
  final String? edit;
  @override
  ConsumerState<OrgBProfileScreen> createState() => _OrgBProfileScreenState();
}

class _OrgBProfileScreenState extends ConsumerState<OrgBProfileScreen> {
  // One key per page: during a route change two profile pages are alive at once.
  final _editors = GlobalKey<OrganizationEditorsState>();

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.profile', pp = 'orgApp.publicProfile';
    final current = ref.watch(currentProfileProvider);
    final pv = ref.watch(swr(orgBProfileKey));
    final points = toInt(asMap(ref.watch(swr(orgBPointsKey)).value)['points']);
    final badges = ((asMap(ref.watch(swr(orgBBadgesKey)).value)['badges'] as List?) ?? const []).map((e) => '$e').toList();
    final legal = asMap(ref.watch(swr(_legalKey)).value);
    final status = asMap(ref.watch(swr(_statusKey)).value);
    final progress = levelProgress(points, badges);
    final pct = current.completion;
    final missing = _missing(current.data);

    final header = <Widget>[
      PaProfileTitle(label: d.t('orgApp.shell.organization'), name: current.name),
      if (current.loaded) PaCard(pad: true, child: orgBStack(gap: 10, [
        Row(children: [
          Expanded(child: AnimatedNumberText(d.t('$c.completion', {'pct': pct}), style: PaType.title.copyWith(color: Pa.ink))),
          PaStatus(pct >= organizationCompletionThreshold ? d.t('$c.thresholdOk') : d.t('$c.thresholdMissing', {'threshold': organizationCompletionThreshold}),
              tone: pct >= organizationCompletionThreshold ? PaStTone.ok : PaStTone.warn),
        ]),
        PaFill(pct / 100),
        if (missing.isNotEmpty) Text(d.t('$c.missing', {'items': missing.map((k) => d.t('studentHomePage.checklist.$k')).join(', ')}), style: PaType.sub),
      ])),
    ];

    Widget body;
    if (pv.hasError && !pv.hasValue) {
      body = PaCard(pad: true, child: orgBStack(cross: CrossAxisAlignment.start, [
        Text(d.t('$pp.loadFailed'), style: PaType.title.copyWith(color: Pa.ink)),
        PaButton(d.t('$pp.retry'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => revalidate(ref, orgBProfileKey)),
      ]));
    } else if (!pv.hasValue) {
      body = orgBStack(gap: 16, const [PaSkeleton(height: 220), PaSkeleton(height: 160)]);
    } else {
      body = _Public(profile: asMap(pv.value), level: progress.level, points: points, badges: badges, onEdit: (section) => _editors.currentState?.open(section));
    }

    final rank = status['rankPosition'];
    final credits = points < 0 ? 0 : points;
    final footer = orgBStack([
      Text(d.t('$c.adminTitle'), style: PaType.h3),
      PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // The legal details and the official activity report live in the register (Voluntari): one form, one place.
        OrgBRow(leading: const PaIco('shield'), title: d.t('$c.legal'), sub: d.t('$c.legalSub'), onTap: () => context.push('/organization/registru-voluntari?tab=settings'),
            tail: PaStatus(truthy(legal['complete']) ? d.t('$c.legalComplete') : d.t('$c.legalMissing'), tone: truthy(legal['complete']) ? PaStTone.ok : PaStTone.warn)),
        orgBSep,
        OrgBRow(leading: const PaIco('doc'), title: d.t('$c.report'), sub: d.t('$c.reportSub'), onTap: () => context.push('/organization/registru-voluntari?tab=documents&new=org-report')),
        orgBSep,
        OrgBRow(leading: const PaIco('chart'), title: d.t('orgReport.title'), sub: d.t('orgReport.subtitle'), onTap: () => context.push('/organization/raport')),
        orgBSep,
        OrgBRow(leading: const PaIco('register'), title: d.t('$c.register'), sub: d.t('$c.registerSub'), onTap: () => context.push('/organization/registru-voluntari')),
        orgBSep,
        OrgBRow(leading: const PaIco('trophy'), title: d.t('$c.season'), onTap: () => context.push('/organization/sezon'),
            sub: rank != null && toInt(rank) > 0 ? d.t('$c.seasonSub', {'rank': rank, 'level': progress.level, 'credits': credits}) : d.t('$c.seasonSubNoRank', {'level': progress.level, 'credits': credits})),
        orgBSep,
        OrgBRow(leading: const PaIco('bell'), title: d.t('$c.notifications'), sub: d.t('$c.notificationsSub'), onTap: () => context.push('/organization/notifications')),
      ])),
    ]);

    return PaPage(onRefresh: () async { revalidate(ref, orgBProfileKey); revalidate(ref, _legalKey); revalidate(ref, _partnersKey); }, children: [
      ...header,
      body,
      if (pv.hasValue) OrganizationEditors(key: _editors, buttons: false, profile: asMap(pv.value), initialSection: widget.edit, onSaved: () async {
        ref.invalidate(swr(orgBProfileKey));
        final summaryKey = profileKey(Role.organization)!;
        ref.invalidate(swr(summaryKey));
        await Future.wait([ref.read(swr(orgBProfileKey).future), ref.read(swr(summaryKey).future)]);
      }),
      footer,
      const _Partners(),
    ]);
  }
}

class _Public extends ConsumerStatefulWidget {
  const _Public({required this.profile, required this.level, required this.points, required this.badges, required this.onEdit});
  final Map<String, dynamic> profile;
  final int level;
  final int points;
  final List<String> badges;
  final void Function(String section) onEdit;
  @override
  ConsumerState<_Public> createState() => _PublicState();
}

const _pubTabs = ['about', 'events', 'team', 'badges'];
const _pubTints = [Pa.b700, Pa.b600, Pa.b500, Pa.e600, Pa.b800];
final _activeKey = key('/api/organizations/opportunities');
final _archivedKey = key('/api/organizations/opportunities', {'status': 'archived'});

/// OrgPublicProfile: the profile as others see it, a pen on each section opening that section's editor.
class _PublicState extends ConsumerState<_Public> {
  bool _bioOpen = false;
  int? _faqOpen = 0;
  String _tab = 'about';
  String? _year;
  final Set<String> _deptOpen = {};

  List<Map<String, dynamic>> _rows(Object? v) => asList(v is List ? v : asMap(v)['opportunities'] ?? asMap(v)['data']);

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final l = d.locale;
    const c = 'orgApp.publicProfile', ed = 'orgApp.editor';
    String t(String k, [Map<String, Object?> v = const {}]) => d.t('$c.$k', v);
    final p = widget.profile;
    final name = str(p['name']);
    final avatar = str(p['avatar_url'], str(p['avatarUrl']));
    final banner = str(p['banner_url'], str(p['bannerUrl']));
    final video = str(p['video_url'], str(p['videoUrl']));
    final recognized = p['affiliation_status'] == 'approved' && str(p['faculty_name']).isNotEmpty;
    final types = d.node('$ed.types');
    final String? type = p['org_type'] != null && types is Map ? types[p['org_type']]?.toString() : null;
    final tags = [?type, if (p['founded_year'] != null) t('since', {'year': p['founded_year']}), if (str(p['location']).isNotEmpty) str(p['location'])];
    final faq = asList(p['faq']).map((f) => (str(f['question'], str(f['q'], str(f['text']))), str(f['answer'], str(f['a'])))).where((f) => f.$1.isNotEmpty).toList();
    final showVolunteers = toInt(p['volunteers']) >= 10;
    final url = '${Env.siteBase}/organizatii/${str(p['slug'], str(p['user_id'], str(p['id'])))}';
    final bio = str(p['bio']), history = str(p['history']), offer = str(p['volunteer_offer']);
    final seen = <String>{};
    final events = [..._rows(ref.watch(swr(_activeKey)).value), ..._rows(ref.watch(swr(_archivedKey)).value)].where((e) => seen.add('${e['id']}')).toList();
    final depts = orgBDepartments(ref).where((x) => x['is_active'] != false).toList();
    final leaders = asList(p['keyPeople'] ?? p['key_people']);
    final contacts = asList(p['contactPersons'] ?? p['contact_persons']).where((x) => str(x['email']).trim().isNotEmpty || str(x['phone']).trim().isNotEmpty).toList();
    final upcoming = events.where((e) => !oaIsOver(e)).toList();
    final past = events.where(oaIsOver).toList();
    String yearOf(Map<String, dynamic> e) { final s = str(e['event_start_date'] ?? e['deadline'] ?? e['created_at']); return s.length >= 4 ? s.substring(0, 4) : ''; }
    final years = past.map(yearOf).where((y) => y.isNotEmpty).toSet().toList()..sort((a, b) => b.compareTo(a));
    final shownYear = _year != null && years.contains(_year) ? _year : years.firstOrNull;
    final historyList = past.where((e) => yearOf(e) == shownYear).toList()
      ..sort((a, b) => str(b['event_start_date'] ?? b['deadline']).compareTo(str(a['event_start_date'] ?? a['deadline'])));
    final recruitment = upcoming.where((e) => e['type'] == 'recrutare' && e['status'] == 'active').firstOrNull;
    final progress = levelProgress(widget.points, widget.badges);
    TextStyle muted([double h = 1.5]) => PaType.text(14, color: Pa.muted, height: h);
    Widget lbl(String s) => Text(s, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink));
    // .iconbtn.sm: the pen on a section
    Widget pen(String section, {bool small = true}) => PaIconButton('edit', label: t('editSection', {'section': d.t('$ed.sections.$section.0')}),
        small: small, onTap: () => widget.onEdit(section));
    Widget between(String title, String section) => Row(children: [Expanded(child: Text(title, style: PaType.h3)), pen(section)]);
    Widget betweenHint(String title, String hint) => Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(title, style: PaType.h3)), const SizedBox(width: 10), Text(hint, style: PaType.hint.copyWith(fontSize: 13)),
        ]);
    Widget stackLg(List<Widget> items) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 14), items[i]],
        ]);
    Widget grid2(List<Widget> children) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 10),
            IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: children[i]), const SizedBox(width: 10), Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
            ])),
          ],
        ]);
    String shortDay(Map<String, dynamic> e) {
      final v = str(e['event_start_date'] ?? e['deadline']);
      return v.length < 10 ? '' : fmtDate(v.substring(0, 10), 'dd MMM', l, capitalize: false).replaceFirst('.', '');
    }

    Widget pane;
    if (_tab == 'about') {
      pane = stackLg([
        between(d.t('$ed.sections.about.0'), 'about'),
        if (bio.isNotEmpty || history.isNotEmpty || offer.isNotEmpty) PaCard(pad: true, child: orgBStack(cross: CrossAxisAlignment.start, [
          if (bio.isNotEmpty) ...[
            lbl(t('aboutUs')),
            AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topLeft, child: Text(bio, maxLines: _bioOpen ? null : 3, overflow: _bioOpen ? null : TextOverflow.ellipsis, style: muted(1.55))),
            if (bio.length > 200) PaLinkButton(_bioOpen ? t('readLess') : t('readAll'), onTap: () => setState(() => _bioOpen = !_bioOpen)),
          ],
          if (history.isNotEmpty) ...[Padding(padding: const EdgeInsets.only(top: 6), child: lbl(t('story'))), Text(history, style: muted())],
          if (offer.isNotEmpty) ...[Padding(padding: const EdgeInsets.only(top: 6), child: lbl(t('offer'))), Text(offer, style: muted())],
        ]))
        else PaNote(t('emptyAbout'), tone: PaNoteTone.blue),
        between(d.t('$ed.sections.affiliation.0'), 'affiliation'),
        if (recognized) PaCard(child: OrgBRow(leading: const PaIco('shield', tone: PaIcoTone.em), title: t('recognizedTitle'),
            sub: [str(p['university_short_name'], str(p['university_name'])), str(p['faculty_name'])].where((x) => x.isNotEmpty).join(' · ')))
        else PaNote(str(p['faculty_name']).isNotEmpty
            ? [str(p['university_short_name']), str(p['faculty_name']), if (p['affiliation_status'] == 'pending') d.t('$ed.sumPending')].where((x) => x.isNotEmpty).join(' · ')
            : d.t('$ed.sumNoFaculty'), tone: PaNoteTone.blue),
        // Always there, with its pen: without a video the section is how one gets added.
        Row(children: [Expanded(child: Text(t('videoTitle'), style: PaType.h3)), PaIconButton('edit', label: t('videoTitle'), small: true, onTap: () => widget.onEdit('media'))]),
        if (video.isNotEmpty) PaVideoBox(url: video, label: t('playVideo'), poster: AppCover(type: 'autodezvoltare', seed: '$name-video', banner: banner, height: 190))
        else PaNote(t('videoEmpty'), tone: PaNoteTone.blue),
        orgBStack([
          between(t('faq'), 'faq'),
          if (faq.isEmpty) PaNote(d.t('$ed.sumNoFaq'), tone: PaNoteTone.blue),
          for (var i = 0; i < faq.length; i++) PaCard(radius: 16, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PaPressable(onTap: () => setState(() => _faqOpen = _faqOpen == i ? null : i), child: Container(
              constraints: const BoxConstraints(minHeight: 54), padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(children: [
                Expanded(child: Text(faq[i].$1, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink))),
                const SizedBox(width: 10),
                MorphChevron(open: _faqOpen == i, child: const PaIcon('down', size: 20, color: Pa.b300)),
              ]),
            )),
            ExpandableSection(open: _faqOpen == i && faq[i].$2.isNotEmpty, child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Text(faq[i].$2, style: muted()))),
          ])),
        ]),
      ]);
    } else if (_tab == 'events') {
      pane = stackLg([
        if (events.isEmpty) PaNote(t('noEvents'), tone: PaNoteTone.blue),
        if (upcoming.isNotEmpty) ...[
          betweenHint(t('now'), upcoming.length == 1 ? t('openOne') : t('openCount', {'n': upcoming.length})),
          Bleed(child: SingleChildScrollView(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, e) in upcoming.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                SizedBox(width: 250, child: PaCard(textColor: Pa.ink, onTap: () => context.push('/organization/opportunities/${e['id']}'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AppCover(type: str(e['type']), seed: e['id'] ?? i, banner: str(e['banner_image']), height: 150, child: Positioned.fill(child: Stack(children: [
                    Positioned(left: 12, top: 12, child: GlassTag(opportunityTypeLabel(d, str(e['type'])))),
                    if (oaWhenLabel(e, d).isNotEmpty) Positioned(left: 12, bottom: 12, child: GlassTag(oaWhenLabel(e, d))),
                  ]))),
                  Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(e['title']), style: PaType.text(16, weight: FontWeight.w700, color: Pa.ink, height: 1.25)),
                    if (str(e['location']).isNotEmpty || str(e['city']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4),
                        child: Text(placeWithCity(e['location'], e['city']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub)),
                  ])),
                ]))),
              ],
            ])),
          )),
        ],
        if (past.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          betweenHint(t('history'), past.length == 1 ? t('historyOne') : t('historyCount', {'n': past.length})),
          if (years.length > 1) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(scrollDirection: Axis.horizontal, child: SlidingGroup(
              index: years.indexOf(shownYear ?? ''),
              count: years.length,
              indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
              tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              builder: (_, tab) => Row(children: [
                for (final (i, y) in years.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  tab(i, Semantics(
                    selected: y == shownYear,
                    child: PaPressable(
                      onTap: () => setState(() => _year = y),
                      scale: 0.96,
                      semanticLabel: y,
                      child: Container(
                        height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                        child: Text(y, style: PaType.text(14, weight: FontWeight.w600, color: y == shownYear ? Colors.white : Pa.b800, height: 1)),
                      ),
                    ),
                  )),
                ],
              ]),
            )),
          ],
          const SizedBox(height: 10),
          grid2([
            for (final (i, e) in historyList.indexed) () {
              final archived = e['status'] == 'archived';
              return PaCard(textColor: Pa.ink, onTap: archived ? null : () => context.push('/organization/opportunities/${e['id']}'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                AppCover(type: str(e['type']), seed: e['id'] ?? i, banner: str(e['banner_image']), height: 86,
                    child: Positioned(left: 8, top: 8, child: PaStatus(archived ? t('statusArchived') : t('statusDone'), tone: archived ? PaStTone.info : PaStTone.ok))),
                Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text([shortDay(e), opportunityTypeLabel(d, str(e['type']))].where((x) => x.isNotEmpty).join(' · '), style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700)),
                  const SizedBox(height: 3),
                  Text(str(e['title']), style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink, height: 1.25)),
                ])),
              ]));
            }(),
          ]),
          const SizedBox(height: 10),
          Text(t('historyNote'), textAlign: TextAlign.center, style: PaType.hint),
        ]),
      ]);
    } else if (_tab == 'team') {
      pane = stackLg([
        Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Text(t('leadership'), style: PaType.h3), const SizedBox(width: 10),
          Expanded(child: Text(t('leadershipHint'), style: PaType.hint)), pen('team'),
        ]),
        if (leaders.isNotEmpty) PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, x) in leaders.indexed) ...[
            if (i > 0) orgBSep,
            OrgBRow(leading: OrgBAv(name: str(x['name']), url: str(x['avatarUrl'], str(x['avatar_url'])), size: 44, fontSize: 15, color: _pubTints[i % _pubTints.length]),
                title: str(x['name']), titleWeight: FontWeight.w700, subEllipsis: false, sub: [str(x['role']), str(x['departmentName'])].where((e) => e.isNotEmpty).join(' · ')),
          ],
        ])) else PaNote(t('noLeaders'), tone: PaNoteTone.blue),
        Padding(padding: const EdgeInsets.only(top: 4), child: between(t('departments'), 'departments')),
        if (depts.isEmpty) PaNote(d.t('$ed.sumNoDepartments'), tone: PaNoteTone.blue)
        else PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, dep) in depts.indexed) ...[
            if (i > 0) orgBSep,
            () {
              final id = str(dep['id']);
              final open = _deptOpen.contains(id);
              final rolesText = str(dep['roles']);
              final roles = rolesText.isEmpty ? <String>[] : rolesText.split(RegExp(r'\r?\n').hasMatch(rolesText) ? RegExp(r'\r?\n') : RegExp(',')).map((r) => r.trim()).where((r) => r.isNotEmpty).toList();
              return Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                PaPressable(onTap: () => setState(() => open ? _deptOpen.remove(id) : _deptOpen.add(id)),
                  child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 56), child: Row(children: [
                    Expanded(child: Text(str(dep['name']), style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink))),
                    const SizedBox(width: 10),
                    MorphChevron(open: open, child: const PaIcon('down', size: 20, color: Pa.b300)),
                  ]))),
                ExpandableSection(open: open, child: Padding(padding: const EdgeInsets.only(bottom: 14), child: orgBStack(gap: 6, cross: CrossAxisAlignment.start, [
                  if (str(dep['description']).isNotEmpty) Text(str(dep['description']), style: PaType.sub.copyWith(height: 1.5)),
                  if (roles.isNotEmpty) ...[lbl(t('roles')), Text(roles.join(', '), style: PaType.sub.copyWith(height: 1.5))],
                  if (str(dep['expectations_benefits']).isNotEmpty) ...[lbl(t('expectations')), Text(str(dep['expectations_benefits']), style: PaType.sub.copyWith(height: 1.5))],
                ]))),
              ]));
            }(),
          ],
        ])),
        if (recruitment != null) PaButton(t('openRecruitment'), block: true, onTap: () => context.push('/organization/opportunities/${recruitment['id']}'))
        else PaNote(t('noRecruitment'), tone: PaNoteTone.blue),
        if (contacts.isNotEmpty || str(p['address']).isNotEmpty || str(p['location']).isNotEmpty) ...[
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(t('contact'), style: PaType.h3)),
          PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, x) in contacts.indexed) ...[
              if (i > 0) orgBSep,
              if (str(x['email']).isNotEmpty) OrgBRow(onTap: () => openExternal('mailto:${x['email']}'), chevron: false,
                  leading: OrgBAv(name: str(x['name'], str(x['email'])), size: 44, fontSize: 15, color: Pa.b800),
                  title: str(x['name'], str(x['email'])), sub: '${t('contactPerson')} · ${x['email']}'),
              if (str(x['phone']).isNotEmpty) ...[
                if (str(x['email']).isNotEmpty) orgBSep,
                OrgBRow(onTap: () => openExternal('tel:${str(x['phone']).replaceAll(RegExp(r'\s+'), '')}'), chevron: false,
                    leading: const PaIco('phone'), title: str(x['phone']), sub: str(x['name'])),
              ],
            ],
            if (str(p['address']).isNotEmpty || str(p['location']).isNotEmpty) ...[
              if (contacts.isNotEmpty) orgBSep,
              OrgBRow(chevron: false, leading: const PaIco('pin'),
                  onTap: () => openExternal('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent([str(p['address']), str(p['location'])].where((e) => e.isNotEmpty).join(', '))}'),
                  title: str(p['address'], str(p['location'])), sub: str(p['address']).isNotEmpty && str(p['location']).isNotEmpty ? str(p['location']) : null),
            ],
          ])),
        ],
      ]);
    } else {
      Widget medal(String icon, Color bg, Color fg, String title, String sub, {bool locked = false}) => Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: locked ? Pa.b50 : Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: locked ? null : Pa.shadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 44, height: 44, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)), child: Center(child: PaIcon(icon, color: fg))),
              const SizedBox(height: 6),
              Text(title, style: PaType.text(14, weight: FontWeight.w700, color: locked ? Pa.soft : Pa.ink)),
              const SizedBox(height: 6),
              Text(sub, style: PaType.text(12, color: locked ? Pa.soft : Pa.muted)),
            ]),
          );
      final points = widget.points;
      const steps = [Pa.b700, Pa.b600, Color(0xFF1F8FC9), Pa.e500, Pa.e600];
      pane = stackLg([
        PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 60, height: 60, decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b700, Pa.e500])),
                child: Center(child: AnimatedNumberText('${progress.level}', style: PaType.disp(30, height: 1, color: Colors.white, tracking: -.02)))),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedNumberText(t('levelOf', {'n': progress.level, 'max': levelPoints.length}), style: PaType.disp(24, height: 1, tracking: -.02)),
              const SizedBox(height: 4),
              Text(progress.next != null ? t('toNext', {'points': points < 0 ? 0 : points, 'cost': progress.cost, 'next': progress.level + 1}) : t('maxLevel'), style: PaType.sub),
            ])),
          ]),
          const SizedBox(height: 12),
          ExcludeSemantics(child: Row(children: [
            for (var i = 0; i < levelPoints.length; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(4), child: Container(height: 8, color: i < progress.level ? steps[i] : Pa.b100,
                  alignment: Alignment.centerLeft,
                  child: i == progress.level ? FractionallySizedBox(widthFactor: (progress.pct / 100).clamp(0, 1).toDouble(), child: const ColoredBox(color: Pa.e300, child: SizedBox.expand())) : null))),
            ],
          ])),
        ])),
        grid2([
          for (final code in widget.badges.where((x) => RegExp(r'^leader_org_lvl\d+$', caseSensitive: false).hasMatch(x)))
            medal('trophy', Pa.b50, Pa.b700, badgeName(code, locale: l), t('badgeLeader')),
          if (recognized) medal('shield', Pa.e100, Pa.e700, d.t('orgApp.profile.recognized', {'faculty': p['faculty_name']}), str(p['university_short_name'], t('recognizedTitle'))),
          for (final (family, sub, icon, em) in [('follow', t('badgeFollow'), 'followers', true), ('post_opp', t('badgePosts'), 'star', false)]) ...() {
            final levels = [for (var i = 0; i < 3; i++) ('${family}_$i', achievementBadges['${family}_$i']?.$1)];
            final owned = levels.where((lv) => widget.badges.contains(lv.$1)).toList();
            return [
              if (owned.isNotEmpty) medal(icon, em ? Pa.e100 : Pa.b50, em ? Pa.e700 : Pa.b700, badgeName(owned.last.$1, fallback: owned.last.$2, locale: l), sub),
              if (owned.length < levels.length) medal('lock', Colors.white, Pa.b300, badgeName(levels[owned.length].$1, fallback: levels[owned.length].$2, locale: l), t('notYet'), locked: true),
            ];
          }(),
          if (progress.next != null) medal('lock', Colors.white, Pa.b300, t('level', {'n': progress.level + 1}), t('remaining', {'n': progress.remaining}), locked: true),
        ]),
      ]);
    }

    return orgBStack(gap: 16, [
      Bleed(child: Stack(clipBehavior: Clip.none, children: [
        AppCover(type: 'autodezvoltare', seed: name, banner: banner, height: 170),
        Positioned(right: 16, top: 16, child: Row(children: [
          pen('media', small: false),
          const SizedBox(width: 8),
          PaIconButton('share', label: t('share'), onTap: () => openShareSheet(context, ref, title: d.s('share.profileTitle'), hint: d.s('share.profileHint'),
              url: url, heading: name, line: [t('level', {'n': widget.level}), if (showVolunteers) '${p['volunteers']} ${t('volunteers')}'].join(' · '), saveQr: true)),
        ])),
        Positioned(left: 16, bottom: -40, child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(28), border: Border.all(color: Pa.ground, width: 4)),
          child: zoomablePhoto(context, src: avatar, alt: name, child: OrgBAv(name: name, url: avatar, size: 80, fontSize: 30, radius: 24, empty: 'C')),
        )),
      ])),
      Padding(padding: const EdgeInsets.only(top: 28), child: orgBStack(gap: 10, [
        // One block on the web: the name, the headline 6px below it, the badges 8px below that; the pen at the right.
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: PaType.disp(28, height: 1)),
            if (str(p['headline']).isNotEmpty) ...[const SizedBox(height: 6), Text(str(p['headline']), style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700, height: 1.4))],
            const SizedBox(height: 8),
            Row(children: [
              if (p['is_verified'] == false) PaStatus(t('pending'), tone: PaStTone.warn)
              else Container(width: 22, height: 22, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle),
                  child: const Center(child: PaIcon('check', size: 14, color: Colors.white, strokeWidth: 2.6))),
              const SizedBox(width: 6),
              Container(height: 24, padding: const EdgeInsets.symmetric(horizontal: 9), alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100), colors: [Pa.b700, Pa.e500])),
                  child: AnimatedNumberText(t('level', {'n': widget.level}), style: PaType.text(12, weight: FontWeight.w700, color: Colors.white))),
            ]),
          ])),
          const SizedBox(width: 10),
          pen('identity'),
        ]),
        if (tags.isNotEmpty || recognized) orgBChips(gap: 6, [
          for (final x in tags) PaTag(x),
          if (recognized) PaTag(d.t('orgApp.profile.recognized', {'faculty': p['faculty_name']}), kind: PaTagKind.ok),
        ]),
        Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 0, runSpacing: 2, children: [
          AnimatedNumberText('${toInt(p['followerCount'])}', style: muted().copyWith(color: Pa.ink, fontWeight: FontWeight.w700)),
          Text(' ${countedNoun(toInt(p['followerCount']), t('followers'))}', style: muted()),
          if (showVolunteers) ...[
            Text(' · ', style: muted()),
            AnimatedNumberText('${p['volunteers']}', style: muted().copyWith(color: Pa.ink, fontWeight: FontWeight.w700)),
            Text(' ${countedNoun(toInt(p['volunteers']), t('volunteers'))}', style: muted()),
          ],
          Text(' · ', style: muted()),
          AnimatedNumberText('${events.length}', style: muted().copyWith(color: Pa.ink, fontWeight: FontWeight.w700)),
          Text(' ${countedNoun(events.length, t('events'))}', style: muted()),
        ]),
      ])),
      // .seg on #e6eefc: the four sections
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0xFFE6EEFC), borderRadius: BorderRadius.circular(16)),
        child: SlidingTabIndicator(index: _pubTabs.indexOf(_tab), spacing: 4, flex: [for (final id in _pubTabs) t('tabs.$id').length + 4], tabs: [
          for (var i = 0; i < _pubTabs.length; i++)
            // Wider for a longer word, so "Evenimente" stays whole on a narrow phone.
            Semantics(selected: _tab == _pubTabs[i], child: PaPressable(
              onTap: () => setState(() => _tab = _pubTabs[i]), semanticLabel: t('tabs.${_pubTabs[i]}'),
              child: AnimatedContainer(
                duration: Motion.of(context, const Duration(milliseconds: 200)), height: 42, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 2),
                                child: FittedBox(fit: BoxFit.scaleDown, child: Text(t('tabs.${_pubTabs[i]}'), maxLines: 1, softWrap: false,
                    style: PaType.text(13.5, weight: FontWeight.w600, color: _tab == _pubTabs[i] ? Pa.b800 : Pa.soft, height: PaType.normalGeist))),
              ),
            )),
        ]),
      ),
      DirectionalSwitcher(index: _pubTabs.indexOf(_tab), child: pane),
    ]);
  }
}

/// OfficialPartners with the organization's endpoint and copy (list and removal).
class _Partners extends ConsumerWidget {
  const _Partners();
  @override
  Widget build(BuildContext context, WidgetRef ref) => UndoScope(builder: (context, undo) => _partners(context, ref, undo));

  Widget _partners(BuildContext context, WidgetRef ref, UndoableDelete<Object> undo) {
    final d = ref.watch(dictProvider);
    String o(String k) => d.node('orgApp.partners.$k') != null ? d.t('orgApp.partners.$k') : d.t('facultyApp.organizations.$k');
    final v = ref.watch(swr(_partnersKey));
    final list = undo.visible(asList(asMap(v.value)['partnerships']), (p) => p['org_id'] as Object);
    const tints = [Pa.b800, Pa.b600, Pa.e700, Pa.b500];
    return orgBStack([
      Text(o('partners').toUpperCase(), style: PaType.monoLabel(weight: FontWeight.w500)),
      if (v.hasError && !v.hasValue) OrgBLoadError(message: d.t('common.loadFailed'), onRetry: () => revalidate(ref, _partnersKey))
      else if (!v.hasValue) const PaSkeleton(height: 80)
      else if (list.isEmpty) PaCard(pad: true, child: Text(o('partnersEmpty'), style: PaType.sub))
      else PaCard(child: AnimatedReorderList<Map<String, dynamic>>(
        items: list,
        keyOf: (p) => p['org_id'] as Object,
        separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
        itemBuilder: (_, item) {
          final id = item['org_id'] as Object;
          return OrgBRow(
            leading: OrgBAv(name: str(item['org_name']), size: 42, fontSize: 14, color: tints[toInt(id) % tints.length]),
            title: str(item['org_name']), titleWeight: FontWeight.w700, sub: str(item['label']).isEmpty ? o('partnerLabel') : str(item['label']),
            tail: PaIconButton('close', small: true, flat: true, label: o('remove'), onTap: () async {
              final ok = await confirmSheet(context, title: o('removeTitle'), message: o('removeBody').replaceAll('{name}', str(item['org_name'])), confirm: o('remove'), cancel: d.t('common.cancel'), danger: true);
              if (!ok) return;
              if (!context.mounted) return;
              undo.remove(context, id, message: d.isEn ? 'Partner removed' : 'Partener eliminat', undoLabel: d.isEn ? 'Undo' : 'Anulează',
                  onError: (e) => toast(orgBMessage(e, d.t('common.loadFailed')), error: true),
                  commit: () async {
                    await api.delete('/api/organizations/partnerships/$id');
                    if (context.mounted) revalidate(ref, _partnersKey);
                  });
            }),
            onTap: () => context.push('/organizatii/${str(item['org_slug'], '$id')}'),
          );
        },
      )),
    ]);
  }
}

/// /organization/profile/edit: the web page only redirects to the profile (with the step as `?edit=`).
class OrgBProfileEditRedirect extends StatefulWidget {
  const OrgBProfileEditRedirect({super.key, this.step});
  final String? step;
  @override
  State<OrgBProfileEditRedirect> createState() => _OrgBProfileEditRedirectState();
}

class _OrgBProfileEditRedirectState extends State<OrgBProfileEditRedirect> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.go('/organization/profile${widget.step != null ? '?edit=${Uri.encodeComponent(widget.step!)}' : ''}');
    });
  }
  @override
  Widget build(BuildContext context) => const SizedBox();
}
