import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import 'home.dart' show studentMissing;
import 'cv.dart' show cvMeKey;
import '../../core/ui/cover.dart' show CssRadialGradient;
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../organization/org_b_volunteer.dart' show OrgBStudentPreview;
import 'profile_editors.dart';
import '../shells.dart';
import 'student_common.dart';

final _profileKey = key('/api/users/me');
final _pointsKey = key('/api/students/points');
final _badgesKey = key('/api/students/badges');

/// Student profile page. The read-only profile preview is shared with the admin's user details,
/// matching React's shared StudentProfilePreview component; the account state stays role-specific.
/// The editors behind the preview's pens (one profile screen at a time).
final _editorsKey = GlobalKey<StudentProfileEditorsState>();

class StudentProfileScreen extends ConsumerWidget {
  const StudentProfileScreen({super.key, this.section});
  final String? section;

  Future<void> _refresh(WidgetRef ref) async {
    ref.invalidate(swr(_profileKey));
    await ref.read(swr(_profileKey).future);
    revalidate(ref, _pointsKey);
    revalidate(ref, _badgesKey);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final profileValue = ref.watch(swr(_profileKey));
    final pointsValue = ref.watch(swr(_pointsKey));
    final badgesValue = ref.watch(swr(_badgesKey));
    final current = ref.watch(currentProfileProvider);

    if (profileValue.hasError && !profileValue.hasValue) {
      return PaPage(
        children: [
          PaProfileTitle(label: d.s('profile.yourProfile'), name: current.name),
          LoadError(
            message: d.s('profile.loadFailed'),
            onRetry: () => _refresh(ref),
          ),
        ],
      );
    }
    if (!profileValue.hasValue) {
      return PaPage(
        animate: false,
        children: [
          const PaSkeleton(height: 76),
          const PaSkeleton(height: 132),
          const PaSkeleton(height: 260),
        ],
      );
    }

    final profile = asMap(profileValue.value);
    final points = toInt(asMap(pointsValue.value)['points']);
    final badges = (asMap(badgesValue.value)['badges'] as List?) ?? const [];
    final pct = current.completion.clamp(0, 100);
    final name = str(profile['name'], str(profile['full_name'], current.name));
    final preview = <String, dynamic>{
      ...profile,
      // page.tsx livePreview: no address on the own profile; the networks in SOCIAL_PLATFORMS order.
      'email': null,
      'social': {
        for (final network in ['instagram', 'facebook', 'tiktok', 'linkedin'])
          if (str(asMap(profile['social'])[network]).isNotEmpty) network: asMap(profile['social'])[network],
      },
      'points': points,
      'badges': badges,
    };

    return PaPage(
      onRefresh: () => _refresh(ref),
      children: [
        PaProfileTitle(label: d.s('profile.yourProfile'), name: name),
        _StatusStage(profile: profile, points: points, badges: badges),
        _ProfileCompletion(pct: pct, missing: studentMissing(profile)),
        // The profile as it looks to others; the pen on each section opens that section's editor.
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: OrgBStudentPreview(
            profile: preview,
            onEditSection: (s) => _editorsKey.currentState?.open(s),
            cardActions: _CvActions(reached: pct >= studentCompletionThreshold),
            emptyLabel: d.s('profile.empty'),
            editLabel: (s) => s == 'photo'
                ? d.s('profile.changePhoto')
                : d.s('profile.editSection', {'section': s == 'languages' ? d.t('profileWizard.languages.title') : d.s('profile.$s')}),
          ),
        ),
        StudentProfileEditors(key: _editorsKey, profile: profile, initialSection: section, buttons: false, onSaved: () => _refresh(ref)),
        PaCard(
          pad: true,
          onTap: () => context.push('/app/credits'),
          child: Row(
            children: [
              const PaIcon('wallet', size: 20, color: Pa.a700),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  d.s('profile.credits'),
                  style: PaType.text(15, weight: FontWeight.w600),
                ),
              ),
              const PaIcon('chevron', size: 18, color: Pa.b300),
            ],
          ),
        ),
      ],
    );
  }
}


/// The `.stage` link to /app/parcurs: the account's standing in three lines (verified study, volunteer role, level and honours).
class _StatusStage extends ConsumerWidget {
  const _StatusStage({required this.profile, required this.points, required this.badges});
  final Map<String, dynamic> profile;
  final int points;
  final List badges;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final cvMe = asMap(ref.watch(swr(cvMeKey)).value);
    final honors = [
      ...asList(cvMe['honors']).map((h) => str(h['name'])),
      ...asList(cvMe['org_awards']).map((a) => d.t('orgAwards.kinds.${a['kind']}.name')),
    ].where((n) => n.isNotEmpty);
    final verified = truthy(profile['is_verified_student']);
    final line = [str(profile['university_short_name']), str(profile['faculty_name'])].where((x) => x.isNotEmpty).join(', ');
    final role = asMap(profile['active_volunteer_role']);
    final org = str(role['orgName'], str(role['org_name']));
    final level = levelProgress(points, [for (final b in badges) b is String ? b : str(asMap(b)['code'])]).level;
    final text = PaType.text(15, weight: FontWeight.w700, color: Colors.white, height: 1.5);
    // .rowx: the icon centred on the label, however many lines it takes.
    Widget item(String icon, String label) => Row(children: [
          PaIcon(icon, size: 18, color: Colors.white),
          const SizedBox(width: 8),
          Expanded(child: CssText(label, style: text)),
        ]);
    Widget blob(double size, Color c) => Container(width: size, height: size, decoration: BoxDecoration(color: c, shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Color(0x59022C22), blurRadius: 12, offset: Offset(-8, 12))]));
    return PaPressable(
      onTap: () => context.push('/app/parcurs'),
      scale: .99,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(26),
            boxShadow: const [BoxShadow(color: Color(0xBF064E3B), blurRadius: 40, spreadRadius: -22, offset: Offset(0, 22))]),
        child: Stack(children: [
          // radial-gradient(120% 120% at 100% 0%, e500, e700 46%, #064e3b)
          Positioned.fill(child: LayoutBuilder(builder: (context, c) => DecoratedBox(decoration: BoxDecoration(gradient: CssRadialGradient(
              size: c.biggest, rx: 1.2, ry: 1.2, at: Alignment.topRight, colors: const [Pa.e500, Pa.e700, Color(0xFF064E3B)], stops: const [0, .46, 1]))))),
          Positioned(right: -40, top: -50, child: blob(160, Pa.e300)),
          Positioned(right: 0, top: -10, child: blob(90, Pa.e500)),
          Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PaMono(d.s('profile.status'), color: Pa.e200),
            const SizedBox(height: 10),
            item('checkCircle', verified ? '${d.s('common.verifiedStudent')}${line.isNotEmpty ? ' · $line' : ''}' : d.s('profile.generalAccount')),
            if (org.isNotEmpty) ...[const SizedBox(height: 6), item('team', d.s('profile.volunteerAt', {'org': org}))],
            const SizedBox(height: 6),
            item('trophy', [d.s('profile.levelN', {'n': level}), ...honors].join(' · ')),
            const SizedBox(height: 10),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Text(d.s('profile.journey'), style: PaType.text(14, weight: FontWeight.w600, color: Colors.white, height: 1.5)),
              const SizedBox(width: 4),
              const PaIcon('chevron', size: 16, color: Colors.white),
            ]),
          ])),
        ]),
      ),
    );
  }
}

/// The completion card: the bar with the threshold mark, why it matters, and a dashed `.pick` for each missing part.
class _ProfileCompletion extends ConsumerWidget {
  const _ProfileCompletion({required this.pct, required this.missing});
  final int pct;
  final List<(String, int)> missing;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final reached = pct >= studentCompletionThreshold;
    final noPhoto = missing.any((m) => m.$1 == 'avatar');
    return PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: AnimatedNumberText(d.s('profile.completed', {'pct': pct}), style: PaType.title)),
        PaMono(d.s(reached ? 'profile.thresholdReached' : 'profile.thresholdMissing', {'n': studentCompletionThreshold})),
      ]),
      const SizedBox(height: 10),
      // .barwrap: an 8px b100 bar, the blue-to-emerald fill, a 2x14 ink mark at the threshold.
      SizedBox(height: 8, child: LayoutBuilder(builder: (context, c) => Stack(clipBehavior: Clip.none, children: [
        Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(color: Pa.b100, borderRadius: BorderRadius.circular(999)))),
        AnimatedPositioned(duration: Motion.of(context, Motion.base), curve: Motion.curve, left: 0, top: 0, bottom: 0, width: c.maxWidth * pct.clamp(0, 100) / 100,
            child: DecoratedBox(decoration: BoxDecoration(gradient: Pa.fillGradient, borderRadius: BorderRadius.circular(999)))),
        Positioned(left: c.maxWidth * studentCompletionThreshold / 100, top: -3, width: 2, height: 14,
            child: DecoratedBox(decoration: BoxDecoration(color: Pa.ink, borderRadius: BorderRadius.circular(2)))),
      ]))),
      const SizedBox(height: 10),
      Text('${d.s('profile.completionBody', {'n': studentCompletionThreshold})}${noPhoto ? ' ${d.s('profile.completionPhoto')}' : ''}', style: PaType.sub),
      if (missing.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final item in missing) PaPressable(
            onTap: () => context.go('/app/profile?section=${item.$1}'),
            child: CustomPaint(
              painter: _DashedPill(color: Pa.b300),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36),
                child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Center(widthFactor: 1, heightFactor: 1, child: Text.rich(TextSpan(style: PaType.text(13, weight: FontWeight.w600, color: Pa.b800, height: 1.4), children: [
                  TextSpan(text: '${d.t('studentHomePage.checklist.${item.$1}')} '),
                  TextSpan(text: '+${item.$2}%', style: const TextStyle(color: Pa.e700)),
                ])))),
              ),
            ),
          ),
        ]),
      ],
    ]));
  }
}

/// `border: 1px dashed` on a white pill.
class _DashedPill extends CustomPainter {
  const _DashedPill({required this.color});
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    canvas.drawRRect(r, Paint()..color = Colors.white);
    final path = Path()..addRRect(r.deflate(.5));
    final dash = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1;
    for (final m in path.computeMetrics()) {
      for (double d = 0; d < m.length; d += 6) {
        canvas.drawPath(m.extractPath(d, (d + 3).clamp(0, m.length).toDouble()), dash);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedPill oldDelegate) => oldDelegate.color != color;
}


/// page.tsx:673-682 `cardActions`: preview and edit the CV, both locked below the completion threshold.
class _CvActions extends ConsumerWidget {
  const _CvActions({required this.reached});
  final bool reached;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final color = reached ? const Color(0xFF1D4ED8) : const Color(0xFF94A3B8);
    Widget link(String icon, String label, String path) => PaPressable(
          enabled: reached,
          onTap: reached ? () => context.push(path) : null,
          semanticLabel: label,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 32),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              PaIcon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Text(label, style: PaType.text(12, weight: FontWeight.w600, color: color)),
            ]),
          ),
        );
    return Semantics(
      container: true,
      label: d.s('profile.cvTitle'),
      child: Column(children: [
        Wrap(alignment: WrapAlignment.center, spacing: 16, children: [
          // CvPreviewSheet: the phone opens the CV preview screen.
          link('eye', d.s('profile.cvPreview'), '/app/cv/preview'),
          link('edit', d.s('profile.cvEdit'), '/app/cv'),
        ]),
        if (!reached)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(d.s('profile.cvLocked', {'n': studentCompletionThreshold}),
                textAlign: TextAlign.center, style: PaType.text(12, color: const Color(0xFF64748B))),
          ),
      ]),
    );
  }
}
