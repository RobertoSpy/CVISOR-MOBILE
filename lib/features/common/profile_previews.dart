import '../../core/ui/motion.dart';
import '../../core/gamification.dart';
import '../../core/ui/gap.dart';
import '../../core/format.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/ui/pa_icon.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'badges.dart' show badgeEmoji, badgeName;
import '../student/event_card.dart' show opportunityTypeLabel;
import '../../core/external_links.dart';
import 'opportunity_banner.dart';

// The profile previews the admin opens (shared/components/profile StudentProfilePreview and
// OrganizationProfilePreview), on the phone layout: the identity card, then the sections.

const _s50 = Color(0xFFF8FAFC),
    _s100 = Color(0xFFF1F5F9),
    _s200 = Color(0xFFE2E8F0),
    _s400 = Color(0xFF94A3B8),
    _s500 = Color(0xFF64748B),
    _s600 = Color(0xFF475569),
    _s900 = Color(0xFF0F172A);
const _blue600 = Color(0xFF2563EB);

/// `.ui-card`: white, radius 24, a light slate line and shadow.
class _UiCard extends StatelessWidget {
  const _UiCard({required this.child, this.padding = const EdgeInsets.all(24)});
  final Widget child;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: _s200),
      boxShadow: const [
        BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
        BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
      ],
    ),
    child: DefaultTextStyle.merge(
      style: const TextStyle(color: _s900),
      child: child,
    ),
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, this.icon, this.bg, this.fg, {this.paper = false});
  final bool paper;
  final String text;
  final IconData icon;
  final Color bg, fg;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 28,
        height: 28,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 14, color: fg),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          text,
          style: paper
              ? PaType.disp(18, height: 28 / 18, weight: FontWeight.w600, color: _s900)
              : PaType.text(
                  18,
                  weight: FontWeight.w700,
                  color: _s900,
                  height: 1.3,
                ),
        ),
      ),
    ],
  );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.icon, {this.iconColor = _blue600, this.onTap, this.bg = _s50, this.border, this.fg = _s600,
      this.weight = FontWeight.w600, this.ellipsis = false});
  final String text;
  final IconData icon;
  final Color iconColor, bg, fg;
  final Color? border;
  final FontWeight weight;
  final bool ellipsis;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: border ?? _s200.withValues(alpha: .6)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: ellipsis ? 1 : null,
              overflow: ellipsis ? TextOverflow.ellipsis : null,
              style: PaType.text(12, weight: weight, color: fg, height: 16 / 12),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _avatar(String url, String fallback, {double size = 128, Widget? fallbackWidget}) => Container(
  width: size,
  height: size,
  clipBehavior: Clip.antiAlias,
  // shadow-lg, then ring-4 ring-white: the ring sits outside the 128px circle, over the shadow.
  decoration: const BoxDecoration(
    shape: BoxShape.circle,
    color: Colors.white,
    boxShadow: [
      BoxShadow(color: Color(0x1A000000), blurRadius: 15, spreadRadius: -3, offset: Offset(0, 10)),
      BoxShadow(color: Color(0x1A000000), blurRadius: 6, spreadRadius: -4, offset: Offset(0, 4)),
      BoxShadow(color: Colors.white, spreadRadius: 4),
    ],
  ),
  child: url.isNotEmpty
      ? Image.network(
          mediaUrl(url),
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const SizedBox(),
        )
      : ColoredBox(
          color: _s100,
          child: Center(
            child: fallbackWidget ?? Text(
              fallback,
              style: PaType.text(24, weight: FontWeight.w600, color: _s500),
            ),
          ),
        ),
);

void _maps(String q) => openExternal(
  'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(q)}',
);

List<(String, String)> _socialLinks(dynamic social) {
  if (social is List) {
    return [
      for (final s in asList(social))
        if (str(s['url']).isNotEmpty)
          (str(s['url']), str(s['name'], 'Website')),
    ];
  }
  if (social is Map) {
    return [
      for (final e in social.entries)
        if ('${e.value ?? ''}'.isNotEmpty)
          ('${e.value}', '${e.key}'.isEmpty ? 'Website' : '${e.key}'),
    ];
  }
  return const [];
}

/// renderSocial: one pill per link, coloured by the network.
class _Social extends StatelessWidget {
  const _Social(this.links);
  final List<(String, String)> links;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 10,
    runSpacing: 10,
    alignment: WrapAlignment.center,
    children: [
      for (final l in links)
        () {
          final u = l.$1.toLowerCase();
          final (label, icon, fg, bg, border) = u.contains('linkedin')
              ? (
                  'LinkedIn',
                  PhosphorIconsFill.linkedinLogo,
                  const Color(0xFF1D4ED8),
                  const Color(0xCCEFF6FF),
                  const Color(0xFFDBEAFE),
                )
              : u.contains('github')
              ? (
                  'GitHub',
                  PhosphorIconsFill.githubLogo,
                  const Color(0xFF1E293B),
                  const Color(0xCCF1F5F9),
                  _s200,
                )
              : u.contains('instagram')
              ? (
                  'Instagram',
                  PhosphorIconsFill.instagramLogo,
                  const Color(0xFFDB2777),
                  const Color(0xCCFDF2F8),
                  const Color(0xFFFCE7F3),
                )
              : u.contains('facebook')
              ? (
                  'Facebook',
                  PhosphorIconsFill.facebookLogo,
                  const Color(0xFF1D4ED8),
                  const Color(0xCCEFF6FF),
                  const Color(0xFFDBEAFE),
                )
              : (
                  l.$2,
                  PhosphorIconsRegular.globe,
                  const Color(0xFF047857),
                  const Color(0xCCECFDF5),
                  const Color(0xFFD1FAE5),
                );
          return PaPressable(
            onTap: () => openExternal(l.$1),
            semanticLabel: label,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: fg),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: PaType.text(12, weight: FontWeight.w600, color: fg),
                  ),
                ],
              ),
            ),
          );
        }(),
    ],
  );
}

// ── StudentProfilePreview ─────────────────────────────────────────────────────

/// A student's profile as others see it (the admin's "Profilul complet" sheet): identity card with the
/// level, then about, experience and education, and the badges.
class StudentProfilePreview extends ConsumerWidget {
  const StudentProfilePreview({super.key, required this.profile, this.onEditSection, this.editLabel, this.topPadding = 0, this.cardActions});
  final Map<String, dynamic> profile;
  /// StudentProfilePreview.tsx:532 `cardActions`: shown at the bottom of the identity card (the student's CV links).
  final Widget? cardActions;
  /// The student's own, editable profile: a pen on each section opens that section's editor.
  final ValueChanged<String>? onEditSection;
  final String Function(String section)? editLabel;
  /// `pt-6` of the preview inside the app shell.
  final double topPadding;

  /// The section pen: 36 round, white, slate-200 border, shadow-sm, a 16px pencil.
  Widget _pen(String section) => PaPressable(
        onTap: () => onEditSection!(section), semanticLabel: editLabel?.call(section) ?? section, scale: .94,
        child: Container(
          width: 36, height: 36,
          decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: _s200),
              boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
          child: const Center(child: PaIcon('edit', size: 16, color: _s600)),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String sp(String k, [Map<String, Object?> v = const {}]) =>
        d.t('studentProfilePreview.$k', v);
    final avatar = str(profile['avatarUrl'] ?? profile['avatar_url']);
    final points = toInt(profile['points']);
    final education = asList(profile['education']);
    final experience = asList(profile['experience']);
    final badges = [
      for (final b in (profile['badges'] as List? ?? const []))
        b is Map ? str(b['code']) : '$b',
    ].where((c) => c.isNotEmpty).toSet().toList();
    final progress = levelProgress(points, badges);
    final level = progress.level;
    final next = progress.next;
    final pct = progress.pct;
    final social = _socialLinks(profile['social']);
    final cvPublic =
        profile['cv_visibility'] == 'public' &&
        str(profile['cv_slug']).isNotEmpty;

    Widget entry(Map<String, dynamic> e, String titleKey, String subKey) {
      final start = str(e['startDate'] ?? e['start_date'] ?? e['start']);
      final end = str(e['endDate'] ?? e['end_date'] ?? e['end']);
      final range = [
        if (start.isNotEmpty) start.length >= 7 ? start.substring(0, 7) : start,
        if (start.isNotEmpty)
          (end.isEmpty
              ? sp('present')
              : (end.length >= 7 ? end.substring(0, 7) : end)),
      ].join(' – ');
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            str(e[titleKey] ?? e['title'] ?? e['degree']),
            style: PaType.text(14, weight: FontWeight.w700, color: _s900),
          ),
          if (str(e[subKey]).isNotEmpty)
            Text(str(e[subKey]), style: PaType.text(13, color: _s600)),
          if (range.isNotEmpty)
            Text(range, style: PaType.text(12, color: _s400)),
          if (str(e['description'] ?? e['details']).isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                str(e['description'] ?? e['details']),
                style: PaType.text(13, color: _s600, height: 1.5),
              ),
            ),
        ],
      );
    }

    final pens = onEditSection != null;
    // No photo: the person's initials, as on the site.
    final initials = str(profile['name']).trim().split(RegExp(r'\s+')).where((part) => part.isNotEmpty).take(2).map((part) => part.substring(0, 1).toUpperCase()).join();
    final emptyAvatar = Text(initials.isEmpty ? '?' : initials, style: PaType.text(30, weight: FontWeight.w700, color: const Color(0xFF1D4ED8)));
    return Padding(padding: EdgeInsets.only(top: topPadding), child: Gap(
      children: [
        Stack(children: [
        _UiCard(
          child: Column(
            children: [
              Stack(clipBehavior: Clip.none, children: [
                _avatar(avatar, 'Avatar', fallbackWidget: emptyAvatar),
                if (pens) Positioned(right: 0, bottom: 0, child: _pen('photo')),
              ]),
              const SizedBox(height: 14),
              Text(
                str(profile['name']),
                textAlign: TextAlign.center,
                // `.ui-page-title` in the app's display face.
                style: PaType.disp(24, weight: FontWeight.w700, color: _s900, height: 32 / 24),
              ),
              if (str(profile['headline']).isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  str(profile['headline']),
                  textAlign: TextAlign.center,
                  style: PaType.text(
                    13,
                    weight: FontWeight.w600,
                    color: _blue600,
                    height: 1.375,
                  ),
                ),
              ],
              if (str(profile['location']).isNotEmpty) ...[
                const SizedBox(height: 10),
                _Pill(
                  str(profile['location']),
                  PhosphorIconsRegular.mapPin,
                  onTap: () => _maps(str(profile['location'])),
                ),
              ],
              if (cvPublic) ...[
                const SizedBox(height: 10),
                PaButton(
                  sp('viewCv'),
                  icon: 'doc',
                  size: PaBtnSize.sm,
                  onTap: () =>
                      openExternal('${Env.siteBase}/cv/${profile['cv_slug']}'),
                ),
              ],
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF2563EB),
                      Color(0xFF2563EB),
                      Color(0xFF059669),
                    ],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                sp('level').toUpperCase(),
                                style: PaType.text(
                                  12,
                                  weight: FontWeight.w900,
                                  color: const Color(0xFFBFDBFE),
                                  tracking: 1.2,
                                  height: 1.25,
                                ),
                              ),
                              Text(
                                'Level $level',
                                style: PaType.text(
                                  18,
                                  weight: FontWeight.w900,
                                  color: Colors.white,
                                  height: 1.25,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x26FFFFFF),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '$points ${d.t('common.credits')}',
                            style: PaType.text(
                              12,
                              weight: FontWeight.w900,
                              color: const Color(0xFFA7F3D0),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (next != null) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              sp('nextLevel', {'level': level + 1}),
                              style: PaType.text(
                                12,
                                weight: FontWeight.w600,
                                color: const Color(0xFFDBEAFE),
                              ),
                            ),
                          ),
                          Text(
                            '$pct%',
                            style: PaType.text(
                              12,
                              weight: FontWeight.w600,
                              color: const Color(0xFFDBEAFE),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: Container(
                          height: 6,
                          color: const Color(0x40000000),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: pct / 100,
                            child: const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF5EEAD4),
                                    Color(0xFF34D399),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ] else
                      Text(
                        sp('maxLevelReached'),
                        style: PaType.text(
                          12,
                          weight: FontWeight.w700,
                          color: const Color(0xFFA7F3D0),
                        ),
                      ),
                  ],
                ),
              ),
              if (cardActions != null) ...[
                const SizedBox(height: 12),
                cardActions!,
              ],
              if (social.isNotEmpty) ...[
                const SizedBox(height: 12),
                _Social(social),
              ],
            ],
          ),
        ),
        if (pens) Positioned(right: 12, top: 12, child: _pen('about')),
        ]),
        if (str(profile['bio']).isNotEmpty)
          _UiCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  sp('aboutMe'),
                  PhosphorIconsRegular.user,
                  const Color(0xFFEFF6FF),
                  _blue600,
                ),
                const SizedBox(height: 14),
                Text(
                  str(profile['bio']),
                  style: PaType.text(14, color: _s600, height: 1.625),
                ),
              ],
            ),
          ),
        if (str(profile['videoUrl'] ?? profile['video_url']).isNotEmpty)
          _UiCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  sp('videoIntroduction'),
                  PhosphorIconsRegular.videoCamera,
                  const Color(0xFFEFF6FF),
                  const Color(0xFF2563EB),
                ),
                const SizedBox(height: 14),
                PaButton(
                  sp('videoIntroduction'),
                  kind: PaBtnKind.soft,
                  icon: 'play',
                  onTap: () => openExternal(
                    _videoLink(
                      str(profile['videoUrl'] ?? profile['video_url']),
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (experience.isNotEmpty)
          _UiCard(
            child: Gap(
              gap: 14,
              children: [
                _SectionTitle(
                  sp('workExperience'),
                  PhosphorIconsRegular.briefcase,
                  const Color(0xFFEFF6FF),
                  _blue600,
                ),
                for (final e in experience) entry(e, 'role', 'company'),
              ],
            ),
          ),
        if (education.isNotEmpty)
          _UiCard(
            child: Gap(
              gap: 14,
              children: [
                _SectionTitle(
                  sp('educationStudies'),
                  PhosphorIconsRegular.graduationCap,
                  const Color(0xFFEFF6FF),
                  const Color(0xFF2563EB),
                ),
                for (final e in education) entry(e, 'degree', 'school'),
              ],
            ),
          ),
        if (badges.isNotEmpty)
          _UiCard(
            child: Gap(
              gap: 14,
              children: [
                _SectionTitle(
                  sp('badgesTab'),
                  PhosphorIconsRegular.star,
                  const Color(0xFFFFFBEB),
                  const Color(0xFFD97706),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final b in badges)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: _s50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _s200),
                        ),
                        child: Text(
                          '${badgeEmoji(b)} ${badgeName(b, locale: d.locale)}',
                          style: PaType.text(
                            12,
                            weight: FontWeight.w600,
                            color: _s600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
      ],
    ));
  }
}

/// A playable address for a stored video (bunny:// goes to Bunny's player).
String _videoLink(String v) {
  if (v.startsWith('bunny:')) {
    final parts = v.replaceFirst(RegExp(r'bunny:\/(\/)?'), '').split('/');
    if (parts.length >= 2) {
      return 'https://iframe.mediadelivery.net/embed/${parts[0]}/${parts[1]}';
    }
  }
  return mediaUrl(v);
}

// ── OrganizationProfilePreview ────────────────────────────────────────────────

/// An organization's profile in the admin view (no follow, no level pill): the cover, the identity card,
/// then the sections as tabs (about, departments, opportunities, team and contact).
class OrganizationProfilePreview extends ConsumerStatefulWidget {
  const OrganizationProfilePreview({
    super.key,
    required this.profile,
    required this.opportunities,
    required this.backHref,
    required this.backLabel,
    required this.onOpenOpportunity,
    this.onRefresh,
    this.paperFrame,
  });
  /// The public page: wraps the column (back pill, identity, tabs, content) in the site's paper shell.
  final Widget Function(List<Widget> children)? paperFrame;
  final Map<String, dynamic> profile;
  final List<Map<String, dynamic>> opportunities;
  final String backHref, backLabel;
  final void Function(Object id) onOpenOpportunity;
  final Future<void> Function()? onRefresh;
  @override
  ConsumerState<OrganizationProfilePreview> createState() =>
      _OrganizationProfilePreviewState();
}

class _OrganizationProfilePreviewState
    extends ConsumerState<OrganizationProfilePreview> {
  String _tab = 'overview';
  List<Map<String, dynamic>> _departments = [];
  final Set<int> _openDepts = {};
  final Set<int> _openFaq = {};
  bool _bioOpen = false;

  Map<String, dynamic> get p => widget.profile;

  @override
  void initState() {
    super.initState();
    final orgId = p['id'] ?? p['user_id'];
    if (orgId != null) {
      api
          .get('/api/departments/public/$orgId')
          .then((r) {
            if (mounted) {
              setState(() => _departments = asList(asMap(r)['departments']));
            }
          })
          .catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String op(String k) => d.t('orgProfilePreview.$k');
    final banner = str(p['bannerUrl'] ?? p['banner_url'] ?? p['banner_image']);
    final avatar = str(p['avatarUrl'] ?? p['avatar_url']);
    final name = str(p['name']);
    final contacts = asList(p['contactPersons'] ?? p['contact_persons']);
    final people = asList(p['keyPeople'] ?? p['key_people']);
    final faq = (p['faq'] as List?) ?? const [];
    final video = str(p['videoUrl'] ?? p['video_url']);
    final orgTypes = {
      'student_association': d.t('orgProfileEditor.studentAssociation'),
      'ngo': d.t('orgProfileEditor.ngo'),
      'company': d.t('orgProfileEditor.company'),
      'public_institution': d.t('orgProfileEditor.publicInstitution'),
    };
    final tabs = [
      ('overview', d.t('common.aboutMedia'), PhosphorIconsRegular.info, 0),
      if (_departments.isNotEmpty)
        (
          'departments',
          d.t('common.departments'),
          PhosphorIconsRegular.stack,
          _departments.length,
        ),
      if (widget.opportunities.isNotEmpty)
        (
          'opportunities',
          d.t('common.opportunities'),
          PhosphorIconsRegular.lightning,
          widget.opportunities.length,
        ),
      if (contacts.isNotEmpty || people.isNotEmpty)
        ('team', op('teamContact'), PhosphorIconsRegular.phone, 0),
    ];
    final tab = tabs.any((t) => t.$1 == _tab) ? _tab : 'overview';
    final social = _socialLinks(p['social']);
    final bio = str(p['bio']);
    // On the public site (.pt) headings take the paper face: condensed, and h2 margins reset.
    final paper = widget.paperFrame != null;

    final identity = _UiCard(
      child: Column(
        children: [
          _avatar(
            avatar,
            name.isNotEmpty
                ? name
                      .substring(0, name.length < 2 ? name.length : 2)
                      .toUpperCase()
                : 'ORG',
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  name,
                  textAlign: TextAlign.center,
                  // .ui-page-title in the app theme: the display face at its normal width
                  style: paper
                      ? PaType.disp(24, height: 32 / 24, weight: FontWeight.w700, color: _s900)
                      : PaType.disp(24, height: 32 / 24, weight: FontWeight.w700, color: _s900)
                          .copyWith(fontVariations: const [FontVariation('wght', 700), FontVariation('wdth', 100), FontVariation('opsz', 24)]),
                ),
              ),
              if (p['is_verified'] == true) ...[
                const SizedBox(width: 6),
                const Icon(
                  PhosphorIconsFill.checkCircle,
                  size: 18,
                  color: Color(0xFF3B82F6),
                ),
              ],
            ],
          ),
          if (p['is_verified'] == false) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0xFFFDE68A)),
              ),
              child: Text(
                '● ${op('awaitingVerification').toUpperCase()}',
                style: PaType.text(
                  12,
                  weight: FontWeight.w900,
                  color: const Color(0xFF92400E),
                  tracking: .6,
                ),
              ),
            ),
          ],
          if (str(p['headline']).isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              str(p['headline']),
              maxLines: 2,
              textAlign: TextAlign.center,
              style: PaType.text(12, weight: FontWeight.w600, color: _blue600, height: 16 / 12, tracking: -.3),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              if (str(p['location']).isNotEmpty)
                _Pill(
                  str(p['location']),
                  PhosphorIconsRegular.mapPin,
                  onTap: () => _maps(str(p['location'])),
                ),
              if (str(p['address']).isNotEmpty)
                _Pill(
                  str(p['address']),
                  PhosphorIconsRegular.target,
                  iconColor: const Color(0xFF60A5FA),
                  onTap: () => _maps(str(p['address'])),
                ),
              if (str(p['org_type']).isNotEmpty)
                _Pill(
                  orgTypes[p['org_type']] ??
                      str(p['org_type']).replaceAll('_', ' '),
                  PhosphorIconsRegular.compass,
                  iconColor: const Color(0xFF3B82F6),
                ),
              if (str(p['founded_year']).isNotEmpty)
                _Pill(
                  str(p['founded_year']),
                  PhosphorIconsRegular.calendar,
                  iconColor: _s400,
                ),
              if (str(p['university_name'], str(p['university_domain'])).isNotEmpty)
                _Pill(
                  [str(p['faculty_name']), str(p['university_name'], str(p['university_domain']))].where((x) => x.isNotEmpty).join(' • '),
                  PhosphorIconsRegular.bookOpen,
                  iconColor: const Color(0xFF3B82F6),
                  bg: const Color(0xFFEFF6FF), border: const Color(0x99BFDBFE), fg: const Color(0xFF1D4ED8),
                ),
              if (p['affiliation_status'] == 'approved' && str(p['faculty_name']).isNotEmpty)
                ConstrainedBox(constraints: const BoxConstraints(maxWidth: 278), child: _Pill(
                  d.t('affiliation.recognizedBy').replaceAll('{faculty}', str(p['faculty_name'])),
                  PhosphorIconsFill.checkCircle,
                  iconColor: const Color(0xFF10B981),
                  bg: const Color(0xFFECFDF5), border: const Color(0x99A7F3D0), fg: const Color(0xFF047857), weight: FontWeight.w700, ellipsis: true,
                )),
              if (toInt(p['volunteers']) >= 10)
                _Pill(
                  '${p['volunteers']} ${d.t('common.volunteers')}',
                  PhosphorIconsRegular.users,
                ),
              if (toInt(p['followerCount'] ?? p['follower_count']) > 0 || p['isFollowing'] == true)
                _Pill(
                  '${toInt(p['followerCount'] ?? p['follower_count'])} ${d.t('orgProfilePreview.followers')}',
                  PhosphorIconsRegular.heart,
                  iconColor: const Color(0xFF059669),
                  bg: const Color(0xB3ECFDF5), border: const Color(0x99A7F3D0), fg: const Color(0xFF065F46), weight: FontWeight.w700,
                ),
            ],
          ),
          // the chips' mb-4
          const SizedBox(height: 16),
          if (social.isNotEmpty) ...[const SizedBox(height: 12), _Social(social)],
        ],
      ),
    );

    final tabBar = _UiCard(
      padding: const EdgeInsets.all(6),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SlidingTabIndicator(
          index: tabs.indexWhere((t) => t.$1 == tab),
          spacing: 4,
          indicator: const _TabPill(),
          tabs: [
            for (final t in tabs)
              PaPressable(
                onTap: () => setState(() => _tab = t.$1),
                semanticLabel: t.$2,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Icon(t.$3, size: 14, color: tab == t.$1 ? _s900 : _s600),
                      const SizedBox(width: 6),
                      Text(
                        t.$2,
                        style: PaType.text(
                          14,
                          weight: FontWeight.w600,
                          color: tab == t.$1 ? _s900 : _s600,
                          height: 20 / 14,
                        ),
                      ),
                      if (t.$4 > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _s200,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: AnimatedNumberText(
                            '${t.$4}',
                            style: PaType.text(
                              12,
                              weight: FontWeight.w600,
                              color: const Color(0xFF334155),
                              height: 16 / 12,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    final content = <Widget>[];
    if (tab == 'overview') {
      if (bio.isNotEmpty) {
        content.add(
          _UiCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  op('aboutUs'),
                  PhosphorIconsRegular.info,
                  const Color(0xFFEFF6FF),
                  _blue600,
                  paper: paper,
                ),
                SizedBox(height: paper ? 0 : 16),
                Text(
                  bio,
                  maxLines: !_bioOpen && bio.length > 300 ? 4 : null,
                  overflow: !_bioOpen && bio.length > 300
                      ? TextOverflow.ellipsis
                      : null,
                  style: PaType.text(14, color: _s600, height: 1.625),
                ),
                if (bio.length > 300) ...[
                  const SizedBox(height: 12),
                  PaLinkButton(
                    _bioOpen ? d.t('common.showLess') : d.t('common.readMore'),
                    onTap: () => setState(() => _bioOpen = !_bioOpen),
                  ),
                ],
              ],
            ),
          ),
        );
      }
      if (video.isNotEmpty) {
        content.add(
          _UiCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  op('videoPresentation'),
                  PhosphorIconsRegular.videoCamera,
                  const Color(0xFFEFF6FF),
                  const Color(0xFF2563EB),
                ),
                const SizedBox(height: 16),
                PaButton(
                  op('videoPresentation'),
                  kind: PaBtnKind.soft,
                  icon: 'play',
                  onTap: () => openExternal(_videoLink(video)),
                ),
              ],
            ),
          ),
        );
      }
      if (faq.isNotEmpty) {
        content.add(
          _UiCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SectionTitle(
                  op('faq'),
                  PhosphorIconsRegular.question,
                  const Color(0xFFFFFBEB),
                  const Color(0xFFD97706),
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < faq.length; i++)
                  () {
                    final item = faq[i];
                    final q = item is Map ? str(item['question']) : '$item';
                    final a = item is Map
                        ? str(item['answer'] ?? item['text'])
                        : '';
                    final open = _openFaq.contains(i);
                    return Container(
                      margin: EdgeInsets.only(top: i > 0 ? 12 : 0),
                      decoration: BoxDecoration(
                        color: open
                            ? const Color(0x33FFFBEB)
                            : const Color(0xCCF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: open
                              ? const Color(0xFFFDE68A)
                              : _s200.withValues(alpha: .6),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          PaPressable(
                            onTap: () => setState(
                              () => open ? _openFaq.remove(i) : _openFaq.add(i),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 20,
                                    height: 20,
                                    decoration: BoxDecoration(
                                      color: open
                                          ? const Color(0xFFF59E0B)
                                          : const Color(0xFFFEF3C7),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Center(
                                      child: Text(
                                        '?',
                                        style: PaType.text(
                                          12,
                                          weight: FontWeight.w900,
                                          color: open
                                              ? Colors.white
                                              : const Color(0xFFD97706),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      q,
                                      style: PaType.text(
                                        14,
                                        weight: FontWeight.w700,
                                        color: _s900,
                                      ),
                                    ),
                                  ),
                                  AnimatedRotation(
                                    turns: open ? .5 : 0,
                                    duration: const Duration(milliseconds: 200),
                                    child: const Icon(
                                      PhosphorIconsRegular.caretDown,
                                      size: 14,
                                      color: _s500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          ExpandableSection(open: open && a.isNotEmpty, child: Padding(
                              padding: const EdgeInsets.fromLTRB(44, 4, 16, 16),
                              child: Text(
                                a,
                                style: PaType.text(
                                  13,
                                  color: _s600,
                                  height: 1.625,
                                ),
                              ),
                            )),
                        ],
                      ),
                    );
                  }(),
              ],
            ),
          ),
        );
      }
    } else if (tab == 'departments') {
      content.add(
        _UiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle(
                op('departmentsRoles'),
                PhosphorIconsRegular.stack,
                const Color(0xFFECFDF5),
                const Color(0xFF059669),
              ),
              const SizedBox(height: 4),
              Text(op('departmentsHint'), style: PaType.text(12, color: _s500)),
              const SizedBox(height: 16),
              for (final dept in _departments)
                () {
                  final id = toInt(dept['id']);
                  final open = _openDepts.contains(id);
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: open ? const Color(0x99F8FAFC) : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: open ? const Color(0xFF6EE7B7) : _s200,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PaPressable(
                          onTap: () => setState(
                            () => open
                                ? _openDepts.remove(id)
                                : _openDepts.add(id),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: open
                                        ? const Color(0xFF059669)
                                        : const Color(0xFFECFDF5),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Center(
                                    child: Text(
                                      str(dept['name']).isNotEmpty
                                          ? str(dept['name'])[0].toUpperCase()
                                          : '',
                                      style: PaType.text(
                                        14,
                                        weight: FontWeight.w900,
                                        color: open
                                            ? Colors.white
                                            : const Color(0xFF047857),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        str(dept['name']),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: PaType.text(
                                          14,
                                          weight: FontWeight.w700,
                                          color: _s900,
                                        ),
                                      ),
                                      if (str(dept['description']).isNotEmpty &&
                                          !open)
                                        Text(
                                          str(dept['description']),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: PaType.text(12, color: _s500),
                                        ),
                                    ],
                                  ),
                                ),
                                AnimatedRotation(
                                  turns: open ? .5 : 0,
                                  duration: const Duration(milliseconds: 200),
                                  child: Icon(
                                    PhosphorIconsRegular.caretDown,
                                    size: 14,
                                    color: open
                                        ? const Color(0xFF059669)
                                        : _s400,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        ExpandableSection(open: open, child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                            child: Gap(
                              gap: 10,
                              children: [
                                if (str(dept['description']).isNotEmpty)
                                  Text(
                                    str(dept['description']),
                                    style: PaType.text(
                                      13,
                                      color: _s600,
                                      height: 1.5,
                                    ),
                                  ),
                                if (str(dept['roles']).isNotEmpty) ...[
                                  Text(
                                    op('rolesResponsibilities'),
                                    style: PaType.text(
                                      12,
                                      weight: FontWeight.w800,
                                      color: const Color(0xFF047857),
                                    ),
                                  ),
                                  Text(
                                    str(dept['roles']),
                                    style: PaType.text(
                                      13,
                                      color: _s600,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                                if (str(dept['expectations_benefits'])
                                    .isNotEmpty) ...[
                                  Text(
                                    op('expectationsBenefits'),
                                    style: PaType.text(
                                      12,
                                      weight: FontWeight.w800,
                                      color: _blue600,
                                    ),
                                  ),
                                  Text(
                                    str(dept['expectations_benefits']),
                                    style: PaType.text(
                                      13,
                                      color: _s600,
                                      height: 1.5,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          )),
                      ],
                    ),
                  );
                }(),
            ],
          ),
        ),
      );
    } else if (tab == 'opportunities') {
      content.add(
        _UiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle(
                op('postedOpportunities'),
                PhosphorIconsRegular.lightning,
                const Color(0xFFECFDF5),
                const Color(0xFF059669),
              ),
              const SizedBox(height: 16),
              for (final o in widget.opportunities)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: PaPressable(
                    onTap: () => widget.onOpenOpportunity(o['id']),
                    scale: .99,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: _s200),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 96,
                            height: 64,
                            child: str(o['banner_image']).isNotEmpty
                                ? Image.network(
                                    mediaUrl(str(o['banner_image'])),
                                    fit: BoxFit.cover,
                                  )
                                : FittedBox(
                                    fit: BoxFit.cover,
                                    child: SizedBox(
                                      width: 160,
                                      height: 90,
                                      child: CategoryBanner(
                                        type: str(o['type']),
                                      ),
                                    ),
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  str(o['title']),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: PaType.text(
                                    14,
                                    weight: FontWeight.w700,
                                    color: _s900,
                                  ),
                                ),
                                Text(
                                  [
                                    opportunityTypeLabel(d, str(o['type'])),
                                    if (str(o['deadline']).isNotEmpty)
                                      '${op('deadline')}: ${fmtDate(o['deadline'], 'd MMM y', d.locale, capitalize: false)}',
                                  ].join(' · '),
                                  style: PaType.text(12, color: _s500),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    } else if (tab == 'team') {
      content.add(
        _UiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SectionTitle(
                op('teamContact'),
                PhosphorIconsRegular.users,
                const Color(0xFFEFF6FF),
                _blue600,
              ),
              const SizedBox(height: 16),
              for (final k in people)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      PaAvatar(
                        name: str(k['name']),
                        url: str(k['avatarUrl'] ?? k['avatar_url']),
                        size: 40,
                        radius: 999,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              str(k['name']),
                              style: PaType.text(
                                14,
                                weight: FontWeight.w700,
                                color: _s900,
                              ),
                            ),
                            Text(
                              [
                                str(k['role']),
                                str(k['departmentName']),
                              ].where((x) => x.isNotEmpty).join(' · '),
                              style: PaType.text(12, color: _s500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              if (contacts.isNotEmpty) ...[
                Text(
                  op('directContact'),
                  style: PaType.text(14, weight: FontWeight.w800, color: _s900),
                ),
                const SizedBox(height: 10),
                for (final c in contacts)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _s50,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _s200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          str(c['name']),
                          style: PaType.text(
                            14,
                            weight: FontWeight.w700,
                            color: _s900,
                          ),
                        ),
                        if (str(c['role']).isNotEmpty)
                          Text(
                            str(c['role']),
                            style: PaType.text(12, color: _s500),
                          ),
                        if (str(c['email']).isNotEmpty)
                          PaPressable(
                            onTap: () => openExternal('mailto:${c['email']}'),
                            child: Row(
                              children: [
                                const Icon(
                                  PhosphorIconsFill.envelope,
                                  size: 12,
                                  color: _blue600,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  str(c['email']),
                                  style: PaType.text(13, color: _blue600),
                                ),
                              ],
                            ),
                          ),
                        if (str(c['phone']).isNotEmpty)
                          PaPressable(
                            onTap: () => openExternal('tel:${c['phone']}'),
                            child: Row(
                              children: [
                                const Icon(
                                  PhosphorIconsFill.phone,
                                  size: 12,
                                  color: _blue600,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  str(c['phone']),
                                  style: PaType.text(13, color: _blue600),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      );
    }

    if (widget.paperFrame != null) {
      return widget.paperFrame!([
        Align(alignment: Alignment.centerLeft, child: PaPressable(
          onTap: () => context.canPop() ? context.pop() : context.go(widget.backHref),
          scale: .97,
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: _s200),
                boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 24, height: 24, decoration: const BoxDecoration(color: Color(0xFFEFF6FF), shape: BoxShape.circle),
                  child: const Center(child: PaIcon('arrowLeft', size: 14, color: _blue600, strokeWidth: 2))),
              const SizedBox(width: 8),
              Text(widget.backLabel, style: PaType.text(14, weight: FontWeight.w600, color: _s900, height: 20 / 14)),
            ]),
          ),
        )),
        const SizedBox(height: 16),
        identity,
        const SizedBox(height: 24),
        tabBar,
        const SizedBox(height: 20),
        DirectionalSwitcher(index: tabs.indexWhere((t) => t.$1 == tab), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, w) in content.indexed) ...[if (i > 0) const SizedBox(height: 20), w]])),
      ]);
    }
    return PaPage(
      onRefresh: widget.onRefresh,
      children: [
        Row(
          children: [
            PaBack(href: widget.backHref, label: widget.backLabel),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                widget.backLabel,
                style: PaType.text(14, weight: FontWeight.w600, color: _s600),
              ),
            ),
          ],
        ),
        if (banner.isNotEmpty)
          Stack(
            clipBehavior: Clip.none,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(32),
                child: SizedBox(
                  height: 176,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        mediaUrl(banner),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) =>
                            const ColoredBox(color: _s100),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [Color(0x4D020617), Color(0x00020617)],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        Transform.translate(
          offset: Offset(0, banner.isNotEmpty ? -48 : 0),
          child: identity,
        ),
        if (banner.isNotEmpty) const SizedBox(height: 0),
        tabBar,
        DirectionalSwitcher(index: tabs.indexWhere((t) => t.$1 == tab), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final (i, w) in content.indexed) ...[if (i > 0) const SizedBox(height: 16), w]])),
      ],
    );
  }
}

/// The selected profile tab: a soft blue pill with the gradient hairline under it.
class _TabPill extends Decoration {
  const _TabPill();
  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) => _TabPillPainter();
}

class _TabPillPainter extends BoxPainter {
  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final rect = offset & configuration.size!;
    canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(16)), Paint()..color = const Color(0x142563EB));
    if (rect.width <= 32) return;
    final line = Rect.fromLTRB(rect.left + 16, rect.bottom, rect.right - 16, rect.bottom + 1);
    canvas.drawRect(line, Paint()..shader = const LinearGradient(colors: [Color(0xFF3B82F6), Color(0xFF10B981)]).createShader(line));
  }
}
