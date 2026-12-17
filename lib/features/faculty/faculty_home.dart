import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../shells.dart';
import 'faculty_ui.dart';
import '../../core/ui/motion.dart';
// app/(faculty)/faculty/page.tsx: the faculty's home (Fac-Acasa).

final affiliationsKey = key('/api/faculty/affiliations');

/// "Facultatea de Informatică" → ["Facultatea de ", "Informatică"], so the subject gets the accent.
(String, String) _splitName(String name) {
  final m = RegExp(r'^(facultatea\s+de\s+|faculty\s+of\s+)(.+)$', caseSensitive: false).firstMatch(name.trim());
  return m == null ? ('', name) : (m[1]!, m[2]!);
}

class FacultyHomeScreen extends ConsumerStatefulWidget {
  const FacultyHomeScreen({super.key});
  @override
  ConsumerState<FacultyHomeScreen> createState() => _FacultyHomeScreenState();
}

class _FacultyHomeScreenState extends ConsumerState<FacultyHomeScreen> {
  Map<String, dynamic>? _stats;
  List<Map<String, dynamic>> _pendingPosts = [];
  List<Map<String, dynamic>> _leaderboard = [];
  bool _profileMissing = false, _loadError = false, _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = false; });
    try {
      final r = await Future.wait([
        api.get('/api/faculty/stats'),
        api.get('/api/faculty/opportunities'),
        api.get('/api/faculty/leaderboard'),
      ]);
      if (!mounted) return;
      setState(() {
        _stats = asMap(asMap(r[0])['stats']);
        _pendingPosts = asList(r[1]).where((p) => toInt(p['pending_count']) > 0).toList();
        _leaderboard = asList(asMap(r[2])['leaderboard']).take(5).toList();
        _profileMissing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiError && (e.status == 404 || e.status == 422)) {
          _profileMissing = true;
        } else {
          _loadError = true;
        }
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refresh() async {
    revalidate(ref, interRankingKey);
    revalidate(ref, affiliationsKey);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String h(String k, [Map<String, Object?> v = const {}]) => d.t('facultyApp.home.$k', v);

    if (_loading) {
      return PaPage(animate: false, children: const [
        PaSkeleton(height: 90),
        Row(children: [Expanded(child: PaSkeleton(height: 84)), SizedBox(width: 10), Expanded(child: PaSkeleton(height: 84))]),
        PaSkeleton(height: 150),
        PaSkeleton(height: 220),
      ]);
    }
    if (_loadError) {
      return PaPage(animate: false, children: [FacLoadError(message: d.t('common.loadFailed'), onRetry: _load)]);
    }
    if (_profileMissing) {
      return PaPage(onRefresh: _load, children: [
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: PaCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
            child: FacStack(gap: 12, center: true, children: [
              const FacIco('school', size: 56, radius: 18),
              Text(d.t('facultyDashboard.profileTitle'), textAlign: TextAlign.center, style: PaType.h2),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380),
                  child: Text(d.t('facultyDashboard.profileText'), textAlign: TextAlign.center, style: PaType.sub.copyWith(fontSize: 14))),
              PaButton(d.t('facultyApp.profile.identity'), onTap: () => context.go('/faculty/profile')),
            ]),
          ),
        ),
      ]);
    }

    final profile = ref.watch(currentProfileProvider).data;
    final ranking = watchInterRanking(ref);
    final name = str(profile['name']).isNotEmpty ? str(profile['name']) : str(profile['faculty_name']);
    final (lead, subject) = _splitName(name);
    final today = fmtDate(DateTime.now().toUtc(), d.isEn ? 'EEEE d MMMM' : 'EEEE, d MMMM', d.locale);
    final university = str(ranking.mine?['university_short_name']);
    final affs = asList(asMap(ref.watch(swr(affiliationsKey)).value)['affiliations']);
    final pendingOrgs = affs.where((a) => a['status'] == 'pending').toList();
    final stats = _stats;
    final lv = {'level1': 0, 'level2': 0, 'level3': 0, 'level4': 0, 'level5': 0, ...asMap(stats?['levels']).map((k, v) => MapEntry(k, toInt(v)))};
    final total = toInt(stats?['totalStudents']);
    final kpis = stats == null ? <(int, String, Color)>[] : [
      (total, h('verified'), Pa.e700),
      (toInt(stats['activeLast30d']), h('active'), Pa.b700),
      (lv['level3']! + lv['level4']! + lv['level5']!, h('dedicated'), Pa.b700),
      (lv['level4']! + lv['level5']!, h('elite'), Pa.a700),
    ];
    final levels = stats == null ? <int>[] : [lv['level1']!, lv['level2']!, lv['level3']!, lv['level4']!, lv['level5']!];

    final children = <Widget>[
      Column(children: [
        Text('$today${university.isNotEmpty ? ' · $university' : ''}', textAlign: TextAlign.center, style: PaType.text(13, weight: FontWeight.w600, color: Pa.soft)),
        const SizedBox(height: 6),
        Text.rich(TextSpan(children: [TextSpan(text: lead), TextSpan(text: subject, style: const TextStyle(color: Pa.b600))]),
            textAlign: TextAlign.center, style: PaType.disp(30, height: 1.05, tracking: -.02)),
        const SizedBox(height: 6),
        _OkTag(h('official')),
      ]),
      if (stats != null) _Grid2(children: [
        for (final (value, label, color) in kpis) PaCard(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedNumberText(fmtNum(d, value), style: PaType.disp(28, height: 1, color: color, tracking: -.02)),
            const SizedBox(height: 4),
            Text(label, style: PaType.text(12, color: Pa.muted)),
          ]),
        ),
      ]),
      if (ranking.data != null) _RankingStage(ranking: ranking),
      if (pendingOrgs.isNotEmpty || _pendingPosts.isNotEmpty) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaMono(h('todo')),
        const SizedBox(height: 8),
        FacList(children: [
          if (pendingOrgs.isNotEmpty) FacRow(
            leading: const PaIco('team', tone: PaIcoTone.em),
            title: pendingOrgs.length == 1 ? h('todoAffiliationOne') : h('todoAffiliationMany', {'n': pendingOrgs.length}),
            sub: pendingOrgs.map((o) => str(o['name'])).join(', '), subEllipsis: true,
            trailing: PaCount(pendingOrgs.length),
            onTap: () => context.push('/faculty/organizations'),
          ),
          for (final post in _pendingPosts) FacRow(
            leading: const PaIco('mail'),
            title: h('todoApplications', {'n': toInt(post['pending_count'])}),
            sub: str(post['title']), subEllipsis: true,
            trailing: PaCount(toInt(post['pending_count'])),
            onTap: () => context.push('/faculty/posts/${post['id']}'),
          ),
        ]),
      ]),
      if (stats != null) PaCard(
        pad: true,
        child: FacStack(gap: 10, children: [
          Text(h('levels'), style: PaType.text(14, weight: FontWeight.w600)),
          for (final (i, value) in levels.indexed) Builder(builder: (context) {
            final pct = total > 0 ? (value / total * 100).round() : 0;
            // the 13px label's 19.5px line sets the row; Flutter would round it to 20
            return SizedBox(height: 19.5, child: Row(children: [
              SizedBox(width: 56, child: Text(d.t('facultyDashboard.level', {'n': i + 1}), style: PaType.text(13))),
              const SizedBox(width: 10),
              Expanded(child: _Bar(pct / 100)),
              const SizedBox(width: 10),
              SizedBox(width: 74, child: AnimatedNumberText('${fmtNum(d, value)} · $pct%', textAlign: TextAlign.right,
                  style: PaType.num(PaType.monoLabel(color: Pa.ink, weight: FontWeight.w500)).copyWith(letterSpacing: 11 * .08))),
            ]));
          }),
        ]),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: PaMono(h('top'))),
          const SizedBox(width: 10),
          ConstrainedBox(constraints: const BoxConstraints(minHeight: 44), child: Align(widthFactor: 1, heightFactor: 1,
              child: PaLinkButton(h('topAll'), size: 14, onTap: () => context.go('/faculty/leaderboard')))),
        ]),
        const SizedBox(height: 8),
        if (_leaderboard.isEmpty)
          PaCard(pad: true, child: Text(h('topEmpty'), style: PaType.sub))
        else
          FacList(children: [
            for (final (i, s) in _leaderboard.indexed) FacRow(
              leading: FacAv(text: facInitials(str(s['full_name'])), color: facTints[i % facTints.length]),
              title: '${i + 1} · ${str(s['full_name'])}', titleEllipsis: true,
              sub: h('seasonPoints', {'n': fmtNum(d, s['season_points'])}),
            ),
          ]),
      ]),
      _Grid2(children: [
        _ShortcutCard(icon: 'star', tone: PaIcoTone.amber, title: h('badge'), hint: h('badgeSub'), onTap: () => context.push('/faculty/badges')),
        _ShortcutCard(icon: 'plus', tone: PaIcoTone.blue, title: h('publish'), hint: h('publishSub'), onTap: () => context.push('/faculty/posts?new=1')),
      ]),
    ];
    return PaPage(onRefresh: _refresh, children: children);
  }
}

/// `.tag.ok` with the shield icon at 13.
class _OkTag extends StatelessWidget {
  const _OkTag(this.label);
  final String label;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(95), colors: [Pa.e100, Color(0xFFCCFBEF)]),
            borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const PaIcon('shield', size: 13, color: Pa.e700),
          const SizedBox(width: 5),
          Flexible(child: Text(label, style: PaType.text(12, weight: FontWeight.w600, color: Pa.e700))),
        ]),
      );
}

/// `.grid2`: two equal columns, 10 apart; rows as tall as their tallest card.
class _Grid2 extends StatelessWidget {
  const _Grid2({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i += 2) {
      if (rows.isNotEmpty) rows.add(const SizedBox(height: 10));
      rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: children[i]),
        const SizedBox(width: 10),
        Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
      ])));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows);
  }
}

/// `.bar`: 8 tall b100 track with the blue-to-emerald fill growing in.
class _Bar extends StatelessWidget {
  const _Bar(this.value);
  final double value;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 8, color: Pa.b100,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1)),
            duration: Motion.of(context, const Duration(milliseconds: 1350)), curve: const Interval(.185, 1, curve: Pa.ease),
            builder: (_, v, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v,
                child: DecoratedBox(decoration: BoxDecoration(gradient: Pa.fillGradient, borderRadius: BorderRadius.circular(999)))),
          ),
        ),
      );
}

/// The two shortcut cards (badge, publish): padding 14, icon, title, hint.
class _ShortcutCard extends StatelessWidget {
  const _ShortcutCard({required this.icon, required this.tone, required this.title, required this.hint, required this.onTap});
  final String icon, title, hint;
  final PaIcoTone tone;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaCard(
        padding: const EdgeInsets.all(14), textColor: Pa.ink, onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PaIco(icon, tone: tone),
          const SizedBox(height: 8),
          Text(title, style: PaType.title),
          const SizedBox(height: 8),
          Text(hint, style: PaType.hint),
        ]),
      );
}

/// The emerald `.stage` with this faculty's place between the faculties of its city.
class _RankingStage extends ConsumerWidget {
  const _RankingStage({required this.ranking});
  final InterRanking ranking;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String h(String k, [Map<String, Object?> v = const {}]) => d.t('facultyApp.home.$k', v);
    final data = ranking.data!;
    final mine = ranking.mine;
    final season = asMap(data['season']);
    const circleShadow = [BoxShadow(color: Color(0x59022C22), blurRadius: 12, offset: Offset(-8, 12))];
    return PaPressable(
      onTap: () => context.go('/faculty/leaderboard?tab=faculties'), scale: .99,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(26),
            boxShadow: const [BoxShadow(color: Color(0xBF064E3B), blurRadius: 40, spreadRadius: -22, offset: Offset(0, 22))]),
        child: Stack(children: [
          Positioned.fill(child: LayoutBuilder(builder: (context, c) => DecoratedBox(decoration: BoxDecoration(gradient: CssRadialGradient(
              size: c.biggest, rx: 1.2, ry: 1.2, at: Alignment.topRight, colors: const [Pa.e500, Pa.e700, Color(0xFF064E3B)], stops: const [0, .46, 1]))))),
          Positioned(right: -50, top: -60, child: Container(width: 190, height: 190, decoration: const BoxDecoration(color: Pa.e400, shape: BoxShape.circle, boxShadow: circleShadow))),
          Positioned(right: -8, top: -16, child: Container(width: 110, height: 110, decoration: const BoxDecoration(color: Pa.e500, shape: BoxShape.circle, boxShadow: circleShadow))),
          Padding(
            padding: const EdgeInsets.all(18),
            child: FacStack(children: [
              // CssText: 11×1.5 and 15×1.5 are half-pixel line boxes, which Flutter rounds up.
              CssText((str(mine?['city']).isNotEmpty ? h('betweenCity', {'city': mine!['city']}) : h('between')).toUpperCase(),
                  style: PaType.monoLabel(color: Pa.e200, weight: FontWeight.w500)),
              if (mine != null && (ranking.place ?? 0) > 0) ...[
                AnimatedNumberText(h('place', {'n': ranking.place, 'pct': mine['engagement_rate']}), style: PaType.disp(34, height: .95, color: Colors.white, tracking: -.02)),
                AnimatedNumberText('${h('placeSub', {'engaged': mine['engaged_students'], 'total': mine['verified_students'], 'hours': fmtNum(d, toInt(mine['total_hours']))})}'
                    '${str(season['name']).isNotEmpty ? ' · ${season['name']}' : ''}', style: PaType.text(14, color: Pa.e50)),
              ] else
                CssText(h('notRanked', {'count': data['min_students']}), style: PaType.text(15, color: Pa.e50)),
            ]),
          ),
        ]),
      ),
    );
  }
}
