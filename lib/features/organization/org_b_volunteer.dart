import '../common/image_lightbox.dart';
import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import 'registry_availability.dart';
import '../../core/api/api.dart';
import '../../core/format.dart' show bucharestDay;
import '../../core/external_links.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'org_b_common.dart';
import 'org_b_icons.dart';
import 'org_b_volunteer_sheets.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import '../../core/gamification.dart';
import '../common/badges.dart';

// app/(organization)/organization/students/[id]/page.tsx: one volunteer as the organization sees
// them (their place in the team and its actions), then shared/components/profile/StudentProfilePreview.

final _profileProvider = FutureProvider.autoDispose.family<Map<String, dynamic>?, String>((ref, id) async {
  try {
    final r = await api.get('/api/users/$id');
    return r is Map ? asMap(r) : null;
  } on ApiError catch (error) {
    if (error.status == 404) return null;
    rethrow;
  }
});

class OrgBVolunteerScreen extends ConsumerStatefulWidget {
  const OrgBVolunteerScreen({super.key, required this.id, this.onlyProfile = false});
  final String id;
  /// Asked for the profile itself (from the file in the register).
  final bool onlyProfile;
  @override
  ConsumerState<OrgBVolunteerScreen> createState() => _OrgBVolunteerScreenState();
}

class _OrgBVolunteerScreenState extends ConsumerState<OrgBVolunteerScreen> {
  void _mutate() => revalidate(ref, orgBVolunteersKey);

  Future<void> _end(Map<String, dynamic> member, String name) async {
    final d = ref.read(dictProvider);
    await showPaSheet(context, title: d.t('orgApp.volunteer.end'), builder: (_) => _EndSheet(member: member, name: name, onDone: _mutate));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.volunteer';
    final pv = ref.watch(_profileProvider(widget.id));
    if (pv.isLoading && !pv.hasValue) {
      return PaPage(animate: false, children: const [PaSkeleton(height: 200), PaSkeleton(height: 300)]);
    }
    if (pv.hasError) {
      return PaPage(children: [OrgBLoadError(message: d.t('orgApp.team.loadFailed'), onRetry: () => ref.invalidate(_profileProvider(widget.id)))]);
    }
    final profile = pv.value;
    if (profile == null) {
      return PaPage(children: [
        Align(alignment: Alignment.centerLeft, child: PaButton(d.t('$c.back'), kind: PaBtnKind.soft, size: PaBtnSize.sm, icon: 'back', onTap: () => context.go('/organization/students'))),
        PaCard(pad: true, child: Text(d.t('$c.notFound'), style: PaType.title.copyWith(color: Pa.ink))),
      ]);
    }
    final team = asList(asMap(ref.watch(swr(orgBVolunteersKey)).value)['volunteers']);
    final member = team.where((v) => '${v['student_id']}' == widget.id).firstOrNull;
    final active = member?['status'] == 'active';
    final registryAvailable = ref.watch(organizationRegistryAvailable);
    if (registryAvailable && !widget.onlyProfile && (active || member?['status'] == 'former')) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (context.mounted) context.replace('/organization/registru-voluntari?student=${widget.id}'); });
      return PaPage(animate: false, children: const [PaSkeleton(height: 200), PaSkeleton(height: 300)]);
    }
    final name = str(profile['name']);
    final publicCv = profile['cv_visibility'] == 'public' && str(profile['cv_slug']).isNotEmpty ? '/cv/${profile['cv_slug']}' : null;
    final stateLabel = member == null ? null : active ? d.t('$c.inTeam') : member['status'] == 'former' ? d.t('$c.former') : member['status'] == 'invited' ? d.t('$c.invitedState') : d.t('$c.pending');
    String fmt(dynamic v) => v == null ? '' : orgBDate(v, 'd MMM y', d.locale);
    final engagement = member != null && member['engagement'] is Map ? asMap(member['engagement']) : null;
    const sp = 'studentProfilePreview';

    return PaPage(onRefresh: () async { ref.invalidate(_profileProvider(widget.id)); _mutate(); }, children: [
      Row(children: [
        PaBack(href: '/organization/students', label: d.t('$c.back')),
        const SizedBox(width: 12),
        Expanded(child: Text(name, style: PaType.stitle)),
      ]),
      PaCard(child: publicCv != null
          ? OrgBRow(leading: const PaIco('doc'), title: d.t('$sp.viewCv'), sub: d.t('$sp.cvPublicHint'), subEllipsis: false, subInline: true,
              tail: const PaIcon('link', size: 20, color: Pa.b300), onTap: () => context.push(publicCv))
          : OrgBRow(leading: const PaIco('lock'), title: d.t('$sp.cvTitle'), sub: d.t('$sp.cvPrivateHint'), subEllipsis: false, subInline: true)),
      // The CV the student attached when applying here (only one sent to this organization).
      if (str(member?['external_resume_url']).isNotEmpty) PaCard(child: OrgBRow(leading: const PaIco('doc'), title: d.t('$sp.sentCv'), sub: d.t('$sp.sentCvHint'), subEllipsis: false, subInline: true,
          tail: const PaIcon('link', size: 20, color: Pa.b300), onTap: () => openExternal(mediaUrl(str(member!['external_resume_url']))))),
      if (member != null) PaCard(pad: true, child: orgBStack(gap: 14, [
        Row(children: [
          PaStatus(stateLabel ?? '', tone: active ? PaStTone.ok : PaStTone.off),
          const Spacer(),
          if (active && engagement != null) Tooltip(message: orgBEngagement[str(engagement['level'])]?.$3 ?? '', child: PaStatus(orgBEngagement[str(engagement['level'])]?.$1 ?? '')),
        ]),
        Row(children: [
          const PaIco('user'),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(member['org_role']).isEmpty ? d.t('$c.noRole') : str(member['org_role']), style: PaType.title.copyWith(color: Pa.ink)),
            Text([str(member['department_name']), if (member['joined_at'] != null) d.t('$c.since', {'date': fmt(member['joined_at'])})].where((x) => x.isNotEmpty).join(' · '),
                style: PaType.sub.copyWith(height: 24 / 13, leadingDistribution: TextLeadingDistribution.even)),
          ])),
          if (active) ...[const SizedBox(width: 12), PaButton(d.t('$c.changeRole'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => openEditVolunteerRole(context, member, _mutate))],
        ]),
        if (active && engagement != null) Text(orgBEngagementSummary(engagement), style: PaType.hint),
        if (member['status'] == 'former' && member['exit_category'] != null)
          Text([fmt(member['end_date']), orgBExitLabel(d, member['exit_category']?.toString()), str(member['exit_reason'])].where((x) => x.isNotEmpty).join(' · '), style: PaType.sub),
      ])),
      if (member != null) PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OrgBRow(leading: const PaIco('calendar'), title: d.t('$c.activity'), sub: d.t('$c.activityHint'), subEllipsis: false, subInline: true, onTap: () => openVolunteerActivity(context, member)),
        orgBSep,
        OrgBRow(leading: const PaIco('mail'), title: d.t('$c.invite'), sub: d.t('$c.inviteHint'), subEllipsis: false, subInline: true, onTap: () => context.go('/organization/opportunities')),
        orgBSep,
        OrgBRow(leading: const PaIco('doc'), title: d.t('$c.contract'), onTap: () => context.push('/organization/registru-voluntari'),
            tail: registryAvailable ? null : PaStatus(d.t('$c.soon'))),
        if (active) ...[
          orgBSep,
          OrgBRow(
            leading: const OrgBIco('logout', bg: Pa.dangerBg, fg: Pa.danger), title: d.t('$c.end'), titleColor: Pa.danger, chevron: false,
            onTap: () => _end(member, name),
          ),
        ],
      ])),
      OrgBStudentPreview(profile: profile, hideGamification: true),
      const SizedBox(height: 148),
    ]);
  }
}

class _EndSheet extends ConsumerStatefulWidget {
  const _EndSheet({required this.member, required this.name, required this.onDone});
  final Map<String, dynamic> member;
  final String name;
  final VoidCallback onDone;
  @override
  ConsumerState<_EndSheet> createState() => _EndSheetState();
}

class _EndSheetState extends ConsumerState<_EndSheet> {
  String _reason = 'mandate_ended', _by = 'org';
  String _lastDay = bucharestDay();
  final _details = TextEditingController();
  bool _ending = false;

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    setState(() => _ending = true);
    try {
      await api.delete('/api/volunteers/${widget.member['student_id']}', {
        'exitCategory': _reason, if (_details.text.isNotEmpty) 'exitReason': _details.text, 'initiatedBy': _by, 'endDate': _lastDay,
      });
      toast(d.t('orgApp.volunteer.ended'), success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(orgBMessage(e, d.t('orgApp.volunteer.endFailed')), error: true);
    } finally {
      if (mounted) setState(() => _ending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.volunteer';
    final today = bucharestDay();
    final joined = str(widget.member['joined_at']);
    return orgBSheetBody([
      Text(d.t('$c.endBody', {'name': widget.name}), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      OrgBField(label: d.t('$c.reason'), child: SlidingGroup(
        index: orgBExitCategories.indexWhere((e) => e.$1 == _reason),
        count: orgBExitCategories.length,
        indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
        tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
        builder: (_, tab) => orgBChips([
          for (var i = 0; i < orgBExitCategories.length; i++)
            tab(i, Semantics(
              selected: _reason == orgBExitCategories[i].$1,
              child: PaPressable(
                onTap: () => setState(() => _reason = orgBExitCategories[i].$1),
                scale: 0.96,
                semanticLabel: d.t('volunteerExit.${orgBExitCategories[i].$2}'),
                child: Container(
                  height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                  child: Text(d.t('volunteerExit.${orgBExitCategories[i].$2}'), style: PaType.text(14, weight: FontWeight.w600, color: _reason == orgBExitCategories[i].$1 ? Colors.white : Pa.b800, height: 1)),
                ),
              ),
            )),
        ]),
      )),
      OrgBField(label: d.t('$c.who'), child: PaSegmented(
        items: [d.t('$c.byOrg'), d.t('$c.byStudent')], index: _by == 'org' ? 0 : 1, onChanged: (i) => setState(() => _by = i == 0 ? 'org' : 'student'),
      )),
      OrgBField(label: d.t('$c.lastDay'), child: OrgBDateField(value: _lastDay, title: d.t('$c.lastDay'), max: today, min: joined.length >= 10 ? joined.substring(0, 10) : null,
          onChanged: (v) => setState(() => _lastDay = v))),
      OrgBField(label: d.t('$c.details'), child: OrgBInput(controller: _details, minLines: 3, maxLength: 500, hint: d.t('$c.detailsPh'))),
      PaButton(_ending ? d.t('$c.working') : d.t('$c.end'), kind: PaBtnKind.red, size: PaBtnSize.lg, block: true, onTap: _ending ? null : _go),
    ]);
  }
}

/// The first letters of the first two names.
String _initialsOf(String name) => name.trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty).take(2).map((part) => part.substring(0, 1).toUpperCase()).join();

// ── StudentProfilePreview ──────────────────────────────────────────────────

const _s50 = Color(0xFFF8FAFC), _s100 = Color(0xFFF1F5F9), _s200 = Color(0xFFE2E8F0), _s300 = Color(0xFFCBD5E1), _s400 = Color(0xFF94A3B8),
    _s500 = Color(0xFF64748B), _s600 = Color(0xFF475569), _s700 = Color(0xFF334155), _s800 = Color(0xFF1E293B), _s900 = Color(0xFF0F172A);
const _blue50 = Color(0xFFEFF6FF), _blue500 = Color(0xFF3B82F6), _blue600 = Color(0xFF2563EB);
const _em50 = Color(0xFFECFDF5), _em100 = Color(0xFFD1FAE5), _em200 = Color(0xFFA7F3D0), _em500 = Color(0xFF10B981), _em600 = Color(0xFF059669),
    _em700 = Color(0xFF047857), _em800 = Color(0xFF065F46);
const _amber50 = Color(0xFFFFFBEB), _amber500 = Color(0xFFF59E0B), _amber600 = Color(0xFFD97706);
const _pink50 = Color(0xFFFDF2F8), _pink600 = Color(0xFFDB2777);

/// `.ui-card` in the nx app: white, a slate-200 border, radius 20, the soft shadow.
class _UiCard extends StatelessWidget {
  const _UiCard({required this.child, this.padding = const EdgeInsets.all(24), this.color = Colors.white});
  final Widget child;
  final EdgeInsets padding;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity, padding: padding, clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(20), border: Border.all(color: _s200),
            boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8))]),
        child: DefaultTextStyle.merge(style: const TextStyle(color: orgBSlate900), child: child),
      );
}

/// `.ui-section-title` with its tinted 28px icon square.
Widget _sectionTitle(String icon, String title, Color bg, Color fg) => Row(children: [
      Container(width: 28, height: 28, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 1, offset: Offset(0, 1))]),
          child: Center(child: OrgBFi(icon, size: 14, color: fg))),
      const SizedBox(width: 10),
      Expanded(child: Text(title, style: PaType.disp(18, weight: FontWeight.w700, tracking: -.015, color: _s900, height: 28 / 18))),
    ]);

/// A `.ui-button-ghost`: transparent, the text in the card's colour.
Widget _ghost(String label, VoidCallback onTap) => Align(
      alignment: Alignment.centerLeft,
      child: PaPressable(onTap: onTap, semanticLabel: label, child: Container(
        constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        child: Text(label, style: PaType.text(14, weight: FontWeight.w600, color: _s900, height: 20 / 14)),
      )),
    );

/// A rounded pill of the main card (location, studies, the volunteer role).
Widget _pill(Widget icon, String text, {Color bg = const Color(0xCCF1F5F9), Color border = const Color(0x80E2E8F0), Color fg = _s600, FontWeight w = FontWeight.w500}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: border)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        icon, const SizedBox(width: 6),
        Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, weight: w, color: fg, height: 16 / 12))),
      ]),
    );

/// A dot on the left line of a timeline entry (pl-6, border-l-2, 12px dot with a white ring).
class _Timeline extends StatelessWidget {
  const _Timeline({required this.dot, required this.child, this.bottom = 0});
  final Color dot;
  final Widget child;
  final double bottom;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        Container(
          width: double.infinity, padding: EdgeInsets.only(left: 24, bottom: bottom),
          decoration: const BoxDecoration(border: Border(left: BorderSide(color: _s200, width: 2))),
          child: child,
        ),
        Positioned(left: -7, top: 6, child: Container(width: 12, height: 12,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4, strokeAlign: BorderSide.strokeAlignOutside)))),
      ]);
}

class OrgBStudentPreview extends ConsumerStatefulWidget {
  const OrgBStudentPreview({super.key, required this.profile, this.hideGamification = false, this.onEditSection, this.editLabel, this.emptyLabel, this.cardActions});
  final Map<String, dynamic> profile;
  /// The badges tab is not shown (the organization's view).
  final bool hideGamification;
  /// The student's own, editable profile: every section shows even when empty, with a pen that opens its editor.
  final ValueChanged<String>? onEditSection;
  final String Function(String section)? editLabel;
  final String? emptyLabel;
  /// StudentProfilePreview.tsx `cardActions`: at the end of the identity card (the student's CV links).
  final Widget? cardActions;
  @override
  ConsumerState<OrgBStudentPreview> createState() => _OrgBStudentPreviewState();
}

class _OrgBStudentPreviewState extends ConsumerState<OrgBStudentPreview> {
  String _tab = 'overview';
  bool _bioOpen = false;
  final Set<String> _open = {};
  String? _badge;

  /// The section pen: 36 round, white, slate-200 border, shadow-sm, a 16px pencil.
  Widget _pen(String section) {
    final label = widget.editLabel?.call(section) ?? section;
    // The button already says its name: a tooltip read too would say it twice.
    return Tooltip(message: label, excludeFromSemantics: true, child: PaPressable(
      onTap: () => widget.onEditSection!(section), semanticLabel: label, scale: .94,
      child: Container(
        width: 36, height: 36,
        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: _s200),
            boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
        child: const Center(child: PaIcon('edit', size: 16, color: _s600)),
      ),
    ));
  }

  /// A card of the preview, with its section's pen in the corner when the profile is editable.
  Widget _penned(String section, Widget card, {double inset = 16}) => widget.onEditSection == null
      ? card
      : Stack(children: [card, Positioned(right: inset, top: inset, child: _pen(section))]);

  String _monthYear(dynamic v, String locale) {
    if (v == null || '$v'.isEmpty) return '';
    return orgBDate(v, 'MMM y', locale);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final p = widget.profile;
    const sp = 'studentProfilePreview';
    final avatar = str(p['avatarUrl'], str(p['avatar_url']));
    final banner = str(p['bannerUrl'], str(p['banner_url']));
    final video = str(p['videoUrl'], str(p['video_url']));
    final exp = asList(p['experience']).take(2).where((e) => '${e['role'] ?? ''}${e['company'] ?? ''}${e['details'] ?? ''}'.trim().isNotEmpty).toList();
    final edu = asList(p['education']).where((e) => '${e['degree'] ?? ''}${e['faculty'] ?? ''}${e['school'] ?? ''}${e['details'] ?? ''}'.trim().isNotEmpty).toList();
    final opps = asList(p['opportunities'] ?? p['entries']).where((o) => str(o['title'], str(o['event_title'], str(o['opp_title']))).trim().isNotEmpty).toList();
    final journey = asList(p['volunteer_journey']).where((m) => str(m['org_name']).isNotEmpty).toList();
    final volunteerEvents = opps.where((o) => o['role'] == 'volunteer' || o['role'] == 'project_manager').toList();
    final hasAffiliation = str(p['university_name']).isNotEmpty || str(p['university_domain']).isNotEmpty || str(p['faculty_name']).isNotEmpty;
    final languages = asList(p['languages']).where((l) => str(l['language']).trim().isNotEmpty).toList();
    final ongoing = edu.where((e) => truthy(e['is_ongoing'])).firstOrNull;
    final currentStudy = ongoing == null ? '' : [str(ongoing['faculty']), str(ongoing['school'])].where((x) => x.trim().isNotEmpty).join(' • ');
    final social = asMap(p['social']);
    final socials = social.entries.where((e) => e.value != null && '${e.value}'.isNotEmpty).toList();
    final active = p['active_volunteer_role'] is Map ? asMap(p['active_volunteer_role']) : null;
    final skills = (p['verified_skills'] as List?) ?? const [];

    final editing = widget.onEditSection != null;
    final emptyNote = Text(widget.emptyLabel ?? '—', style: PaType.text(14, color: _s400, height: 20 / 14));
    // BADGES order for the levels, then the achievements as owned.
    final codes = [for (final b in (p['badges'] as List? ?? const [])) b is Map ? str(b['code']) : '$b'].where((c) => c.isNotEmpty).toSet().toList();
    final badges = [
      for (var i = 1; i <= levelPoints.length; i++) if (codes.contains('lvl$i')) 'lvl$i',
      ...codes.where((c) => !c.startsWith('lvl')),
    ];

    final tabs = <(String, String, String)>[
      ('overview', 'fiUser', d.t('$sp.tabOverviewShort')),
      if (editing || exp.isNotEmpty || edu.isNotEmpty || hasAffiliation) ('experience', 'briefcase', d.t('$sp.tabEducationShort')),
      if (!editing && opps.isNotEmpty) ('opportunities', 'fiCheckCircle', d.t('$sp.tabEventsShort')),
      if (!widget.hideGamification && badges.isNotEmpty) ('badges', 'star', d.t('$sp.tabBadgesShort')),
    ];
    final current = tabs.any((t) => t.$1 == _tab) ? _tab : 'overview';
    final activeIndex = tabs.indexWhere((t) => t.$1 == current);

    Widget mainCard = _UiCard(child: Column(children: [
      Stack(clipBehavior: Clip.none, children: [zoomablePhoto(context, src: avatar, alt: str(p['name']), child: Container(
        width: 128, height: 128, clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 4, strokeAlign: BorderSide.strokeAlignOutside),
            boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 15, spreadRadius: -3, offset: Offset(0, 10)), BoxShadow(color: Color(0x1A000000), blurRadius: 6, spreadRadius: -4, offset: Offset(0, 4))]),
        child: avatar.isNotEmpty
            ? avatarImage(avatar, fallback: Container(color: const Color(0xFFEFF6FF), alignment: Alignment.center, child: _initialsOf(str(p['name'])).isEmpty
                ? const PaIcon('user', size: 40, color: Color(0xFF1D4ED8))
                : Text(_initialsOf(str(p['name'])), style: PaType.text(30, weight: FontWeight.w700, color: const Color(0xFF1D4ED8))))) : Container(color: const Color(0xFFEFF6FF), alignment: Alignment.center, child: _initialsOf(str(p['name'])).isEmpty
                ? const PaIcon('user', size: 40, color: Color(0xFF1D4ED8))
                : Text(_initialsOf(str(p['name'])), style: PaType.text(30, weight: FontWeight.w700, color: const Color(0xFF1D4ED8)))),
      )),
      if (editing) Positioned(right: 0, bottom: 0, child: _pen('photo')),
      ]),
      const SizedBox(height: 14),
      Text.rich(TextSpan(children: [
        TextSpan(text: str(p['name'])),
        if (truthy(p['is_verified_student'])) const WidgetSpan(alignment: PlaceholderAlignment.middle,
            child: Padding(padding: EdgeInsets.only(left: 6), child: OrgBFi('fiCheckCircle', size: 20, color: _em600))),
      ]), textAlign: TextAlign.center, style: PaType.disp(24, weight: FontWeight.w700, color: _s900, height: 32 / 24)),
      const SizedBox(height: 4),
      if (truthy(p['is_verified_student'])) Padding(padding: const EdgeInsets.only(bottom: 8),
          child: Text(d.t('$sp.verifiedStudent'), style: PaType.text(12, weight: FontWeight.w700, color: _em700, height: 16 / 12))),
      if (str(p['headline']).isNotEmpty) ...[
        Text(str(p['headline']), textAlign: TextAlign.center, style: PaType.text(12, weight: FontWeight.w600, color: _blue600, height: 1.375)),
        const SizedBox(height: 10),
      ],
      if (active != null) ...[
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: _em50, borderRadius: BorderRadius.circular(999), border: Border.all(color: _em200.withValues(alpha: .8))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const OrgBFi('award', size: 12, color: _em600), const SizedBox(width: 6),
            Flexible(child: Text.rich(TextSpan(style: PaType.text(12, weight: FontWeight.w700, color: _em800, height: 16 / 12), children: [
              TextSpan(text: str(active['orgName'])),
              const TextSpan(text: ' · ', style: TextStyle(color: Color(0xFF34D399))),
              TextSpan(text: str(active['role'])),
              if (str(active['departmentName']).isNotEmpty) TextSpan(text: ' (${active['departmentName']})', style: const TextStyle(color: _em600, fontWeight: FontWeight.w500)),
            ]), maxLines: 1, overflow: TextOverflow.ellipsis)),
          ]),
        ),
        const SizedBox(height: 10),
      ],
      if (str(p['location']).isNotEmpty) ...[
        PaPressable(
          onTap: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(str(p['location']))}'), mode: LaunchMode.externalApplication),
          child: _pill(const OrgBFi('fiMapPin', size: 12, color: _blue500), str(p['location'])),
        ),
        const SizedBox(height: 8),
      ],
      if (currentStudy.isNotEmpty) ...[
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 240), child: _pill(const OrgBFi('fiBookOpen', size: 12, color: _blue500), currentStudy)),
        const SizedBox(height: 8),
      ],
      if (!editing && p['cv_visibility'] == 'public' && str(p['cv_slug']).isNotEmpty) ...[
        const SizedBox(height: 8),
        PaPressable(
          onTap: () => context.push('/cv/${p['cv_slug']}'), semanticLabel: d.t('$sp.viewCv'),
          child: Container(
            constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(color: _blue600, borderRadius: BorderRadius.circular(999), boxShadow: const [BoxShadow(color: Color(0x8C2563EB), blurRadius: 16, spreadRadius: -6, offset: Offset(0, 6))]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const OrgBFi('fiFileText', size: 14, color: Colors.white), const SizedBox(width: 8),
              Text(d.t('$sp.viewCv'), style: PaType.text(14, weight: FontWeight.w600, color: Colors.white, height: 20 / 14)),
            ]),
          ),
        ),
      ],
      if (widget.cardActions != null) ...[const SizedBox(height: 4), widget.cardActions!],
    ]));
    mainCard = _penned('about', mainCard, inset: 12);

    Widget smallHead(String t) => Padding(padding: const EdgeInsets.only(bottom: 12),
        child: Text(t.toUpperCase(), style: PaType.text(12, weight: FontWeight.w900, color: _s400, tracking: 1.2, height: 16 / 12)));
    Widget linkRow(Widget icon, String text, VoidCallback onTap) => PaPressable(onTap: onTap, scale: .99, child: Container(
          width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: _s50, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [icon, const SizedBox(width: 10), Expanded(child: Text(text, style: PaType.text(12, weight: FontWeight.w500, color: _s600, height: 16 / 12)))]),
        ));
    const names = {'linkedin': 'LinkedIn', 'github': 'GitHub', 'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok'};
    final mobile = str(p['mobile_phone']), landline = str(p['landline_phone']), email = str(p['email']);

    final left = <Widget>[
      mainCard,
      if (editing || socials.isNotEmpty) _penned('links', inset: 12, _UiCard(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        smallHead(d.t('profileWizard.basics.social')),
        if (socials.isEmpty) emptyNote,
        for (var i = 0; i < socials.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          linkRow(_Favicon(url: '${socials[i].value}'),
              socials[i].key.toLowerCase() == 'website' ? d.t('$sp.website') : names[socials[i].key.toLowerCase()] ?? socials[i].key,
              () => launchUrl(Uri.parse('${socials[i].value}'), mode: LaunchMode.externalApplication)),
        ],
      ]))),
      if (editing || email.isNotEmpty || mobile.isNotEmpty || landline.isNotEmpty) _penned('contact', inset: 12, _UiCard(padding: const EdgeInsets.all(20), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        smallHead(d.t('profileWizard.basics.contact')),
        if (email.isEmpty && mobile.isEmpty && landline.isEmpty) emptyNote else ...[
          if (email.isNotEmpty) linkRow(const OrgBFi('fiMail', size: 12, color: _blue600), email, () => launchUrl(Uri.parse('mailto:$email'))),
          if (mobile.isNotEmpty && _phoneHref(p['mobile_phone_prefix'], mobile) != null)
            linkRow(const OrgBFi('fiPhone', size: 12, color: _em600), '${d.t('profileWizard.basics.mobilePhone')}: ${_phoneLabel(p['mobile_phone_prefix'], mobile)}', () => launchUrl(Uri.parse(_phoneHref(p['mobile_phone_prefix'], mobile)!))),
          if (landline.isNotEmpty && _phoneHref(p['landline_phone_prefix'], landline) != null)
            linkRow(const OrgBFi('fiPhone', size: 12, color: _blue600), '${d.t('profileWizard.basics.landlinePhone')}: ${_phoneLabel(p['landline_phone_prefix'], landline)}', () => launchUrl(Uri.parse(_phoneHref(p['landline_phone_prefix'], landline)!))),
        ].expand((w) => [w, const SizedBox(height: 8)]),
      ]))),
    ];

    Widget detailsText(String key, String text, int limit, int lines, {double size = 12, Color color = _s600}) {
      final long = text.length > limit;
      final open = _open.contains(key);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topLeft, child: Text(text, maxLines: long && !open ? lines : null, overflow: long && !open ? TextOverflow.ellipsis : null, style: PaType.text(size, color: color, height: 1.625))),
        if (long) _ghost(open ? d.t('common.showLess') : d.t('common.readMore'), () => setState(() => open ? _open.remove(key) : _open.add(key))),
      ]);
    }

    final overview = <Widget>[
      if (editing || str(p['bio']).isNotEmpty) _penned('about', _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle('fiUser', d.t('$sp.aboutMe'), _blue50, _blue600),
        const SizedBox(height: 16),
        if (str(p['bio']).isEmpty) emptyNote else AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topLeft,
            child: Text(str(p['bio']), maxLines: !_bioOpen && str(p['bio']).length > 300 ? 4 : null, overflow: !_bioOpen && str(p['bio']).length > 300 ? TextOverflow.ellipsis : null,
                style: PaType.text(14, color: _s700, height: 1.625))),
        if (str(p['bio']).length > 300) ...[const SizedBox(height: 12), _ghost(_bioOpen ? d.t('common.showLess') : d.t('common.readMore'), () => setState(() => _bioOpen = !_bioOpen))],
      ]))),
      if (editing || languages.isNotEmpty) _penned('languages', _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle('fiGlobe', d.t('profileWizard.languages.title'), _blue50, _blue600),
        const SizedBox(height: 16),
        if (languages.isEmpty) emptyNote else Wrap(spacing: 8, runSpacing: 8, children: [
          for (final l in languages) Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(color: _blue50.withValues(alpha: .7), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFDBEAFE))),
            child: Text.rich(TextSpan(style: PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF1E3A8A)), children: [
              TextSpan(text: str(l['language'])),
              if (str(l['level']).isNotEmpty) TextSpan(text: ' · ${l['level'] == 'native' ? d.t('profileWizard.languages.levels.native') : l['level']}', style: const TextStyle(color: _blue600)),
            ])),
          ),
        ]),
      ]))),
      if (!editing && (journey.isNotEmpty || volunteerEvents.isNotEmpty)) _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle('users', d.t('$sp.volunteerJourney'), _em50, _em600),
        const SizedBox(height: 20),
        ...[
          for (final m in journey) Builder(builder: (_) {
            final former = m['status'] == 'former';
            final hist = asList(m['role_history']);
            final roles = hist.isNotEmpty ? hist : [{'org_role': m['org_role'], 'department_name': m['department_name'], 'started_on': m['joined_at'] ?? '', 'ended_on': null}];
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Expanded(child: Text(str(m['org_name']), style: PaType.text(16, weight: FontWeight.w700, color: _s900, height: 24 / 16))),
                const SizedBox(width: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                  decoration: BoxDecoration(color: former ? _s100 : _em50, borderRadius: BorderRadius.circular(999)),
                  child: Text(former ? d.t('$sp.journeyFormer') : d.t('$sp.journeyActive'), style: PaType.text(12, weight: FontWeight.w700, color: former ? _s600 : _em800, height: 16 / 12)),
                ),
              ]),
              const SizedBox(height: 8),
              for (var j = 0; j < roles.length; j++) ...[
                if (j > 0) const SizedBox(height: 12),
                _Timeline(dot: roles[j]['ended_on'] == null && !former ? _em500 : _s300, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text([str(roles[j]['org_role']).isEmpty ? d.t('$sp.journeyVolunteer') : str(roles[j]['org_role']), str(roles[j]['department_name'])].where((x) => x.isNotEmpty).join(' · '),
                      style: PaType.text(14, weight: FontWeight.w600, color: _s800, height: 20 / 14)),
                  Text([_monthYear(roles[j]['started_on'], d.locale), roles[j]['ended_on'] != null ? _monthYear(roles[j]['ended_on'], d.locale) : former ? _monthYear(m['left_at'], d.locale) : d.t('$sp.present')]
                      .where((x) => x.isNotEmpty).join(' — ').toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: _s400, tracking: .6, height: 16 / 12)),
                ])),
              ],
            ]);
          }),
          if (volunteerEvents.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(d.t('$sp.journeyEvents', {'n': volunteerEvents.length}).toUpperCase(),
                style: PaType.text(12, weight: FontWeight.w900, color: _s400, tracking: 1.2, height: 16 / 12))),
            for (var i = 0; i < volunteerEvents.length && i < 6; i++) Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 6),
              child: Text.rich(TextSpan(style: PaType.text(14, color: _s700, height: 20 / 14), children: [
                TextSpan(text: volunteerEvents[i]['role'] == 'project_manager' ? d.t('$sp.journeyPm') : d.t('$sp.journeyVolunteer'), style: PaType.text(14, weight: FontWeight.w600, color: _s900, height: 20 / 14)),
                TextSpan(text: ' · ${str(volunteerEvents[i]['title'], str(volunteerEvents[i]['event_title'], str(volunteerEvents[i]['opp_title'])))}'),
                if (str(volunteerEvents[i]['org']).isNotEmpty || str(volunteerEvents[i]['date']).isNotEmpty)
                  TextSpan(text: ' · ${[str(volunteerEvents[i]['org']), if (str(volunteerEvents[i]['date']).isNotEmpty) _monthYear(volunteerEvents[i]['date'], d.locale)].where((x) => x.isNotEmpty).join(' · ')}', style: const TextStyle(color: _s500)),
              ])),
            ),
            if (volunteerEvents.length > 6) Padding(padding: const EdgeInsets.only(top: 8), child: _ghost(d.t('$sp.journeyAllEvents'), () => setState(() => _tab = 'opportunities'))),
          ]),
        ].expand((w) => [w, const SizedBox(height: 20)]).toList()..removeLast(),
      ])),
      if (skills.isNotEmpty) _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: _sectionTitle('fiCheckCircle', d.t('$sp.verifiedSkills'), _em50, _em600)),
          Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), decoration: BoxDecoration(color: _em100, borderRadius: BorderRadius.circular(999)),
              child: AnimatedNumberText('${skills.length}', style: PaType.text(12, weight: FontWeight.w700, color: _em800, height: 16 / 12))),
        ]),
        const SizedBox(height: 16),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final s in skills)
            if ((s is Map ? str(s['name']) : '$s').isNotEmpty) Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: _em50.withValues(alpha: .8), borderRadius: BorderRadius.circular(12), border: Border.all(color: _em200.withValues(alpha: .8))),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const OrgBFi('fiCheckCircle', size: 12, color: _em500), const SizedBox(width: 8),
                Text(s is Map ? str(s['name']) : '$s', style: PaType.text(12, weight: FontWeight.w600, color: _em800, height: 16 / 12)),
              ]),
            ),
        ]),
      ])),
      if (video.isNotEmpty) _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle('video', d.t('$sp.videoIntroduction'), _pink50, _pink600),
        const SizedBox(height: 16),
        ClipRRect(borderRadius: BorderRadius.circular(16), child: PaVideoBox(url: video, label: d.t('$sp.videoIntroduction'),
            poster: const AspectRatio(aspectRatio: 16 / 9, child: ColoredBox(color: Color(0xFF020617))))),
      ])),
    ];

    Widget entry(Map<String, dynamic> e, String key, Color dot, String title, String sub, Color subColor) {
      final period = '${str(e['start'])}${str(e['end']).isNotEmpty ? ' — ${e['end']}' : truthy(e['is_ongoing']) ? ' — ${d.t('$sp.present')}' : ''}';
      return _Timeline(dot: dot, bottom: 8, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (title.isNotEmpty) Text(title, style: PaType.text(16, weight: FontWeight.w700, color: _s900, height: 1.375)),
        if (sub.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(sub, style: PaType.text(12, weight: FontWeight.w600, color: subColor, height: 1.375))),
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(period.toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: _s400, tracking: .6, height: 16 / 12))),
        if (str(e['details']).isNotEmpty) detailsText(key, str(e['details']), 250, 3),
      ]));
    }

    final degrees = d.node('profileWizard.edu.degreeOptions');
    final experience = <Widget>[
      if (editing || exp.isNotEmpty) _penned('experience', _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle('briefcase', d.t('$sp.workExperience'), _blue50, _blue600),
        const SizedBox(height: 20),
        if (exp.isEmpty) emptyNote,
        for (var i = 0; i < exp.length; i++) ...[
          if (i > 0) const SizedBox(height: 20),
          entry(exp[i], 'exp_${exp[i]['id'] ?? i}', _blue500, str(exp[i]['role']), str(exp[i]['company']), _blue600),
        ],
      ]))),
      if (editing || edu.isNotEmpty || hasAffiliation) _penned('studies', _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle('fiBookOpen', d.t('$sp.educationStudies'), _amber50, _amber600),
        const SizedBox(height: 20),
        if (edu.isEmpty && !hasAffiliation) emptyNote,
        if (edu.isEmpty && hasAffiliation)
          _Timeline(dot: _amber500, bottom: 8, child: Text([str(p['faculty_name']), str(p['university_name'], str(p['university_domain']))].where((x) => x.isNotEmpty).join(' · '),
              style: PaType.text(12, weight: FontWeight.w600, color: _amber600, height: 1.375))),
        for (var i = 0; i < edu.length; i++) ...[
          if (i > 0) const SizedBox(height: 20),
          entry(edu[i], 'edu_${edu[i]['id'] ?? i}', _amber500,
              (degrees is Map ? degrees[str(edu[i]['degree'])]?.toString() : null) ?? str(edu[i]['degree']),
              [str(edu[i]['faculty']), str(edu[i]['school'])].where((x) => x.isNotEmpty).join(' · '), _amber600),
        ],
      ]))),
    ];

    Widget oppCard(Map<String, dynamic> o, int i) {
      final title = str(o['title'], str(o['event_title'], str(o['opp_title'])));
      final role = str(o['role']);
      final org = str(o['org'], str(o['organizer_name'], str(o['organization_name'])));
      final date = str(o['date']).isNotEmpty ? str(o['date']) : str(o['event_date']).split('T').first;
      final tags = ((o['tags'] as List?) ?? const []).map((e) => '$e').toList();
      final oskills = ((o['skills'] as List?) ?? const []).map((e) => '$e').where((e) => e.isNotEmpty).toList();
      final testimonial = str(o['testimonial'], str(o['learnings']));
      final key = 'opp_${o['id'] ?? i}';
      final open = _open.contains(key);
      return _UiCard(padding: const EdgeInsets.all(14), color: const Color(0x66ECFDF5), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: _em100, borderRadius: BorderRadius.circular(6)),
            child: Text(d.t('$sp.verified').toUpperCase(), style: PaType.text(12, weight: FontWeight.w900, color: _em800, tracking: .6, height: 16 / 12))),
        const SizedBox(height: 6),
        Text(title, style: PaType.text(14, weight: FontWeight.w700, color: _s900, height: 1.375)),
        const SizedBox(height: 4),
        if (role.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(role, style: PaType.text(12, weight: FontWeight.w600, color: _em700, height: 16 / 12))),
        if (org.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text('$org ${date.isNotEmpty ? '• $date' : ''}', style: PaType.text(12, weight: FontWeight.w500, color: _s500, height: 16 / 12))),
        if (tags.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Wrap(spacing: 6, runSpacing: 6, children: [
          for (final t in tags) Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: _em100, borderRadius: BorderRadius.circular(6)),
              child: Text('#$t'.toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: _em700, tracking: .6, height: 16 / 12))),
        ])),
        if (oskills.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.t('$sp.skillsEarned').toUpperCase(), style: PaType.text(11, weight: FontWeight.w900, color: _s400, tracking: .55)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final s in oskills) Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: _em200)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const OrgBFi('fiCheckCircle', size: 11, color: _em500), const SizedBox(width: 4),
                Flexible(child: Text(s, style: PaType.text(12, weight: FontWeight.w700, color: _em800, height: 16 / 12))),
              ]),
            ),
          ]),
        ])),
        if (testimonial.isNotEmpty) ...[
          Container(
            width: double.infinity, padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: _s100)),
            child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topLeft, child: Text('“$testimonial”', maxLines: !open && testimonial.length > 150 ? 3 : null, overflow: !open && testimonial.length > 150 ? TextOverflow.ellipsis : null,
                style: PaType.text(12, color: _s600, height: 16 / 12).copyWith(fontStyle: FontStyle.italic))),
          ),
          if (testimonial.length > 150) _ghost(open ? d.t('common.showLess') : d.t('common.readMore'), () => setState(() => open ? _open.remove(key) : _open.add(key))),
        ],
        if (str(o['certificateUrl']).isNotEmpty) Container(
          margin: const EdgeInsets.only(top: 12), padding: const EdgeInsets.only(top: 12), width: double.infinity,
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: _em100))),
          child: PaPressable(
            onTap: () => launchUrl(Uri.parse(str(o['certificateUrl'])), mode: LaunchMode.externalApplication),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const OrgBFi('external', size: 14, color: _em600), const SizedBox(width: 6),
              Text(d.t('$sp.viewCertificate'), style: PaType.text(12, weight: FontWeight.w700, color: _em600)),
            ]),
          ),
        ),
      ]));
    }

    final opportunities = <Widget>[
      _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _sectionTitle('fiCheckCircle', d.t('$sp.opportunitiesCertificates'), _em50, _em600),
        const SizedBox(height: 20),
        for (var r = 0; r < (opps.length / 2).ceil(); r++) ...[
          if (r > 0) const SizedBox(height: 12),
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: oppCard(opps[r * 2], r * 2)),
            const SizedBox(width: 12),
            Expanded(child: r * 2 + 1 < opps.length ? oppCard(opps[r * 2 + 1], r * 2 + 1) : const SizedBox()),
          ])),
        ],
      ])),
    ];

    final tabBar = _UiCard(padding: const EdgeInsets.all(6), child: SlidingTabIndicator(
      index: activeIndex, spacing: 4, flex: [for (final _ in tabs) 1],
      indicator: BoxDecoration(color: const Color(0x1A2563EB), borderRadius: BorderRadius.circular(12),
          boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 1, offset: Offset(0, 1))]),
      tabs: [
        for (var i = 0; i < tabs.length; i++) Semantics(selected: tabs[i].$1 == current, child: PaPressable(
          onTap: () => setState(() => _tab = tabs[i].$1), semanticLabel: tabs[i].$3,
          child: SizedBox(height: 54, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            tabs[i].$2 == 'star' ? Icon(PhosphorIconsRegular.star, size: 18, color: tabs[i].$1 == current ? Pa.b700 : _s600)
                : OrgBFi(tabs[i].$2, size: 18, color: tabs[i].$1 == current ? Pa.b700 : _s600),
            const SizedBox(height: 2),
            Text(tabs[i].$3, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(11, weight: FontWeight.w600, color: tabs[i].$1 == current ? Pa.b700 : _s600, height: 1.25)),
          ])),
        )),
      ],
    ));

    // Small and quiet: the medallion, the name and its tier; the description on a tap.
    Widget badgeCard(String code) {
      final open = _badge == code;
      final level = RegExp(r'^lvl(\d+)$').firstMatch(code);
      final leader = RegExp(r'^leader_(student|org)_lvl(\d+)$', caseSensitive: false).firstMatch(code);
      final tier = level != null ? '${d.locale == 'en' ? 'Level' : 'Nivel'} ${badges.indexOf(code) + 1}' : leader != null ? 'LVL ${leader[2]}' : null;
      return PaPressable(
        onTap: () => setState(() => _badge = open ? null : code), semanticLabel: badgeName(code, locale: d.locale),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: open ? const Color(0x66FFFBEB) : Colors.white, borderRadius: BorderRadius.circular(16),
              border: Border.all(color: open ? const Color(0xFFFCD34D) : _s100)),
          child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, child: Column(children: [
            BadgeMedallion(code: code, size: 36),
            const SizedBox(height: 6),
            Text(badgeName(code, locale: d.locale), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis,
                style: PaType.text(12.5, weight: FontWeight.w600, color: _s800, height: 1.25)),
            if (tier != null) Padding(padding: const EdgeInsets.only(top: 6),
                child: Text(tier.toUpperCase(), style: PaType.text(10.5, weight: FontWeight.w700, color: const Color(0xFFB45309), tracking: .26))),
            if (open) Padding(padding: const EdgeInsets.only(top: 10),
                child: Text(badgeDescription(code, locale: d.locale), textAlign: TextAlign.center, style: PaType.text(11.5, color: _s600, height: 1.375))),
          ])),
        ),
      );
    }

    final badgesPane = <Widget>[
      _UiCard(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('star', d.t('$sp.badgesTab'), _amber50, _amber600),
        const SizedBox(height: 10),
        Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xE6FEF3C7), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xB3FDE68A))),
            child: AnimatedNumberText('${badges.length} ${d.t('$sp.badgesUnlockedCount')}', style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF78350F), height: 16 / 12))),
        const SizedBox(height: 20),
        LayoutBuilder(builder: (context, box) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final code in badges) SizedBox(width: (box.maxWidth - 16) / 3, child: badgeCard(code)),
        ])),
      ])),
    ];

    final pane = switch (current) { 'experience' => experience, 'opportunities' => opportunities, 'badges' => badgesPane, _ => overview };
    final body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ...left.expand((w) => [w, const SizedBox(height: 16)]).toList()..removeLast(),
      const SizedBox(height: 24),
      tabBar,
      const SizedBox(height: 20),
      GestureDetector(
        onHorizontalDragEnd: (e) {
          final v = e.primaryVelocity ?? 0;
          if (v.abs() < 300) return;
          final next = activeIndex + (v < 0 ? 1 : -1);
          if (next >= 0 && next < tabs.length) setState(() => _tab = tabs[next].$1);
        },
        child: DirectionalSwitcher(index: activeIndex, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: pane.isEmpty ? const [] : (pane.expand((w) => [w, const SizedBox(height: 24)]).toList()..removeLast()))),
      ),
    ]);

    if (banner.isEmpty) return body;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        height: 176, clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: _s100, borderRadius: BorderRadius.circular(32), border: Border.all(color: _s200.withValues(alpha: .6))),
        child: Stack(fit: StackFit.expand, children: [
          Image.network(mediaUrl(banner), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Color(0x4D020617), Color(0x00020617)]))),
        ]),
      ),
      Transform.translate(offset: const Offset(0, -40), child: body),
    ]);
  }
}

String? _phoneHref(dynamic prefix, String number) {
  if (number.trim().isEmpty) return null;
  final digits = number.replaceAll(RegExp(r'\D'), '');
  if (digits.isEmpty) return null;
  if (number.trim().startsWith('+')) return 'tel:+$digits';
  final national = digits.startsWith('0') ? digits.substring(1) : digits;
  return 'tel:${str(prefix).replaceAll(RegExp(r'[^+\d]'), '')}$national';
}

String _phoneLabel(dynamic prefix, String number) {
  if (number.trim().isEmpty) return '';
  if (number.trim().startsWith('+')) return number.trim();
  final digits = number.replaceAll(RegExp(r'\D'), '');
  final national = digits.startsWith('0') ? digits.substring(1) : digits;
  return [str(prefix), national].where((x) => x.isNotEmpty).join(' ');
}

/// SocialPlatformIcon: the site's favicon, or the share mark.
class _Favicon extends StatelessWidget {
  const _Favicon({required this.url});
  final String url;
  @override
  Widget build(BuildContext context) {
    final host = Uri.tryParse(url)?.host.replaceFirst(RegExp(r'^www\.', caseSensitive: false), '') ?? '';
    const fallback = OrgBFi('fiShare', size: 16, color: _blue600);
    if (host.isEmpty) return fallback;
    return ClipRRect(borderRadius: BorderRadius.circular(2), child: Image.network('https://$host/favicon.ico', width: 16, height: 16, fit: BoxFit.contain,
        // Another site's icon carries no CORS header: on the web draw it with an <img>, as the site does, not a blocked fetch.
        webHtmlElementStrategy: WebHtmlElementStrategy.prefer, errorBuilder: (_, _, _) => fallback));
  }
}
