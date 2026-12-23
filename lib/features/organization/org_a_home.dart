import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
import '../common/badges.dart';
import '../shells.dart';
import '../student/student_common.dart' show LevelProgress, LoadError, levelEmoji, levelPoints, levelProgress;
import 'org_a_chart.dart';
import 'org_a_common.dart';
import 'org_a_modals.dart';
import '../common/level_upgrade.dart';
import '../../core/ui/motion.dart';

// app/(organization)/organization/page.tsx with features/organization/home/OrgHomeSections.tsx,
// home/useOrgHome.ts and stats/OrgStatsSection.tsx.

final _k = (
  points: key('/api/students/points'),
  badges: key('/api/organizations/badges'),
  events: key('/api/organizations/opportunities'),
  status: key('/api/organizations/stats/progress-share-status'),
  board: key('/api/organizations/leaderboard'),
  weekly: key('/api/trends/posts', {'weeks': 4}),
  mineWeek: key('/api/trends/orgs/posts', {'weeks': 1}),
  mineMonth: key('/api/trends/orgs/posts', {'weeks': 4}),
  team: key('/api/volunteers/org'),
  profile: key('/api/organizations/users/profile'),
  explore: key('/api/organizations/opportunities/explore', {'page': 1, 'limit': 40}),
);

String _rosterKey(Object id) => key('/api/organizations/opportunities/$id/confirmation-roster', {'summary': true});
String _reportKey(String from, String to) => key('/api/organizations/report', {'from': from, 'to': to});
String _reachKey(String limit) => key('/api/organizations/reach', {'limit': limit});

/// useOrgHome isToday: its single day is today, or today falls inside a program's weeks.
bool _isToday(Map<String, dynamic> e, String today) {
  final start = oaDay(e['event_start_date']);
  final end = oaDay(e['event_end_date']).isNotEmpty ? oaDay(e['event_end_date']) : start;
  return start.isNotEmpty && start.compareTo(today) <= 0 && today.compareTo(end) <= 0;
}

/// Ended in the last week: the time to confirm who came without being scanned.
bool _endedRecently(Map<String, dynamic> e, String today) {
  final end = oaDay(e['event_end_date']).isNotEmpty ? oaDay(e['event_end_date']) : oaDay(e['event_start_date']);
  if (end.isEmpty || end.compareTo(today) >= 0) return false;
  final weekAgo = bucharestDay(DateTime.now().subtract(const Duration(days: 7)));
  return end.compareTo(weekAgo) >= 0 && !['anunt', 'recrutare', 'sedinta'].contains(str(e['type']));
}

class OrgHomeScreen extends ConsumerStatefulWidget {
  const OrgHomeScreen({super.key});
  @override
  ConsumerState<OrgHomeScreen> createState() => _OrgHomeScreenState();
}

class _OrgHomeScreenState extends ConsumerState<OrgHomeScreen> {
  bool _upgrading = false;
  Future<void> _modals = Future.value();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _seasonReward();
      _dailyVisit();
    });
  }

  /// One celebration at a time, as the web shows them over each other.
  void _queue(Future<void> Function() show) {
    _modals = _modals.then((_) async {
      if (!mounted) return;
      await show();
    });
  }

  Future<void> _seasonReward() async {
    final user = ref.read(sessionProvider).user;
    if (user == null) return;
    try {
      final res = asMap(await api.get('/api/organizations/season-reward'));
      final reward = asMap(res['reward']);
      if (!truthy(res['hasReward']) || reward.isEmpty) return;
      final seen = 'cvisor:seen_org_season_reward_${user.id}_${reward['seasonNumber']}_${reward['rank']}';
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(seen) != null) return;
      _queue(() async {
        if (!mounted) return;
        await showSeasonReward(context, reward);
        await prefs.setString(seen, 'true');
      });
    } catch (_) {}
  }

  /// POST /api/organizations/daily-visit once a day and account (dailyVisit.ts), then the badge of the day.
  Future<void> _dailyVisit() async {
    final user = ref.read(sessionProvider).user;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    final mark = 'cvisor:daily_visit:${user.id}';
    final today = bucharestDay();
    if (prefs.getString(mark) == today) return;
    try {
      final data = asMap(await api.post('/api/organizations/daily-visit', {}));
      if (!truthy(data['ok'])) return;
      await prefs.setString(mark, today);
      revalidate(ref, _k.points);
      revalidate(ref, _k.badges);
      final unlocked = asList(data['unlockedBadges']).where((b) {
        if (b['code'] == 'lvl1') {
          final shown = 'badge_shown_lvl1_${user.id}';
          if (prefs.getString(shown) != null) return false;
          prefs.setString(shown, '1');
        }
        return true;
      }).toList();
      if (unlocked.isEmpty || !mounted) return;
      final first = unlocked.first;
      final d = ref.read(dictProvider);
      final code = str(first['code']);
      final name = badgeName(code, fallback: first['name']?.toString(), locale: d.locale);
      final emoji = str(first['emoji']).isNotEmpty ? str(first['emoji']) : badgeEmoji(code);
      _queue(() => showBadgeUnlock(context, code: code, emoji: emoji, name: name, message: d.t('dashboard.congratsBadge', {'badge': name})));
    } catch (_) {}
  }

  /// Levels are a choice: the card offers the next one when the balance covers it.
  Future<void> _upgrade(LevelProgress progress) async {
    final next = progress.next;
    if (next == null || _upgrading) return;
    setState(() => _upgrading = true);
    try {
      final points = await upgradeLevel(context, ref, audience: LevelAudience.organization, nextLevel: next, cost: progress.cost);
      if (points == null) return;
      revalidate(ref, _k.points);
      revalidate(ref, _k.badges);
      final actual = asMap(await ref.read(swr(_k.badges).future).catchError((_) => null));
      final code = 'lvl$next';
      if (!((actual['badges'] as List?) ?? const []).map((e) => '$e').contains(code) || !mounted) return;
      final d = ref.read(dictProvider);
      final name = 'Level $next';
      _queue(() => showBadgeUnlock(context, code: code, emoji: levelEmoji[next - 1], name: name, message: d.t('dashboard.congratsBadge', {'badge': name})));
    } finally {
      if (mounted) setState(() => _upgrading = false);
    }
  }

  Future<void> _refresh() async {
    final today = bucharestDay();
    for (final k in [_k.points, _k.badges, _k.events, _k.status, _k.board, _k.weekly, _k.mineWeek, _k.mineMonth, _k.team, _k.profile, _k.explore,
      _reportKey('${today.substring(0, 8)}01', today)]) {
      revalidate(ref, k);
    }
    revalidateWhere(ref, (k) => k.startsWith('/api/organizations/reach') || k.contains('/confirmation-roster'));
    final pk = profileKey(Role.organization);
    if (pk != null) revalidate(ref, pk);
    await ref.read(swr(_k.events).future).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final user = ref.watch(sessionProvider).user;
    final profile = ref.watch(currentProfileProvider);
    final orgId = user?.id;
    final orgName = profile.name.isNotEmpty ? profile.name : (user?.fullName ?? '');

    final pointsV = ref.watch(swr(_k.points));
    final badgesV = ref.watch(swr(_k.badges));
    final points = toInt(asMap(pointsV.value)['points']);
    final badges = badgesV.hasValue ? ((asMap(badgesV.value)['badges'] as List?) ?? const []).map((e) => '$e').toList() : null;
    final progress = levelProgress(points, badges ?? const []);
    final verified = profile.data['is_verified'] != false;

    final today = bucharestDay();
    final eventsV = ref.watch(swr(_k.events));
    final list = asList(eventsV.value);
    final todayEvent = list.where((e) => _isToday(e, today) && e['type'] != 'anunt').firstOrNull;
    final roster = todayEvent == null ? null : asMap(ref.watch(swr(_rosterKey(todayEvent['id']))).value);
    final status = asMap(ref.watch(swr(_k.status)).value);
    final board = asMap(ref.watch(swr(_k.board)).value);
    final weeklyV = ref.watch(swr(_k.weekly));
    final mineWeek = asList(ref.watch(swr(_k.mineWeek)).value);
    final mineMonth = asList(ref.watch(swr(_k.mineMonth)).value);
    final teamV = ref.watch(swr(_k.team));
    final report = asMap(ref.watch(swr(_reportKey('${today.substring(0, 8)}01', today))).value);
    final orgProfile = asMap(ref.watch(swr(_k.profile)).value);
    final exploreV = ref.watch(swr(_k.explore));

    final buckets = asList(weeklyV.value);
    int mine(List<Map<String, dynamic>> rows) => toInt(rows.where((r) => '${r['organizationId']}' == '$orgId').firstOrNull?['count']);
    final members = asList(asMap(teamV.value)['volunteers']);
    final requests = members.where((m) => m['status'] == 'pending' || m['status'] == 'interview').toList();
    final top = asList(board['organizations']).firstOrNull;
    final myScore = double.tryParse('${asMap(board['me'])['current_score']}');
    final topScore = double.tryParse('${top?['current_score']}');
    final gapToFirst = myScore != null && topScore != null && '${top?['user_id']}' != '$orgId' ? (topScore - myScore).clamp(0, double.infinity).toDouble() : null;
    final leading = top != null && '${top['user_id']}' == '$orgId';
    final totals = asMap(report['totals']);

    // The other organizations' open events, soonest first, CVISOR's own ahead.
    String when(Map<String, dynamic> o) => oaDay(str(o['event_start_date']).isNotEmpty ? o['event_start_date'] : o['deadline']);
    final explore = (exploreV.hasValue ? asList(exploreV.value) : <Map<String, dynamic>>[])
        .where((o) => o['status'] == 'active' && o['type'] != 'sedinta' && (when(o).isEmpty || when(o).compareTo(today) >= 0)).toList()
      ..sort((a, b) {
        final admin = (truthy(b['is_admin_opportunity']) ? 1 : 0) - (truthy(a['is_admin_opportunity']) ? 1 : 0);
        if (admin != 0) return admin;
        return (when(a).isEmpty ? '9999' : when(a)).compareTo(when(b).isEmpty ? '9999' : when(b));
      });
    final around = explore.take(12).map((o) => FeedCard(
          key: 'x${o['id']}', href: '/organization/explore/${o['id']}', title: str(o['title']),
          // page.tsx: `o.orgName || o.org_name || (o.is_admin_opportunity ? "CVISOR" : "")`, then the place.
          sub: [str(o['orgName']).isNotEmpty ? str(o['orgName']) : str(o['org_name']).isNotEmpty ? str(o['org_name']) : truthy(o['is_admin_opportunity']) ? 'CVISOR' : '', str(o['location'])].where((s) => s.isNotEmpty).join(' · '),
          flag: when(o).isNotEmpty ? (when(o) == today ? d.t('orgApp.home.startsToday') : fmtDate(when(o), 'EEE d MMM', d.locale, capitalize: false)) : oaKind(d, o['type']),
          flagTone: truthy(o['is_admin_opportunity']) ? 'par' : '', type: o['type']?.toString(), banner: o['banner_image']?.toString(),
        )).toList();

    final todo = eventsV.hasValue && teamV.hasValue
        ? _Todo(
            newApps: list.fold(0, (s, e) => s + toInt(e['pending_count'])),
            newAppsIn: list.where((e) => toInt(e['pending_count']) > 0).map((e) => str(e['title'])).toList(),
            firstWithApps: list.where((e) => toInt(e['pending_count']) > 0).firstOrNull,
            requests: requests.length,
            interviews: requests.where((m) => m['status'] == 'interview').length,
            toConfirm: list.where((e) => _endedRecently(e, today)).toList(),
          )
        : null;

    return PaPage(
      gap: 22,
      onRefresh: _refresh,
      padding: EdgeInsets.fromLTRB(16, 20, 16, 120 + MediaQuery.paddingOf(context).bottom),
      children: [
        _Greeting(name: orgName, level: progress.level, verified: verified),
        if (todayEvent != null)
          _TodaySection(event: todayEvent, presence: roster != null && roster.isNotEmpty ? (toInt(roster['present']), toInt(roster['accepted'])) : null, typeLabel: oaKind(d, todayEvent['type'])),
        OaStatsSection(
          side: [
            if (profile.loaded && profile.completion < 100)
              _CompletionCard(pct: profile.completion, threshold: organizationCompletionThreshold, missing: _organizationMissing(profile.data)),
            if (todo != null) _TodoCard(todo: todo),
          ],
          afterKpis: around.isEmpty ? null : _AroundSection(cards: around),
          belowTop: weeklyV.hasValue
              ? _MovingCard(week: toInt(buckets.where((b) => toInt(b['offset']) == 0).firstOrNull?['value']), month: buckets.fold(0, (s, b) => s + toInt(b['value'])),
                  mineWeek: mine(mineWeek), mineMonth: mine(mineMonth))
              : null,
          lower: [
            _LevelCard(rank: status['rankPosition'] == null ? null : toInt(status['rankPosition']), progress: progress, maxLevel: levelPoints.length,
                credits: points < 0 ? 0 : points, gapToFirst: gapToFirst, leading: leading,
                levelUpReady: canUpgradeLevel(nextLevel: progress.next, cost: progress.cost, credits: points < 0 ? 0 : points), levelUpBusy: _upgrading, onLevelUp: () => _upgrade(progress)),
            if (totals.isNotEmpty) _ImpactCard(presences: toInt(totals['attended']), events: toInt(totals['events']), volunteers: toInt(totals['volunteersJoined']), followers: toInt(orgProfile['followerCount'])),
          ],
        ),
      ],
    );
  }
}

/// profileChecklist.organizationMissing.
List<(String, int)> _organizationMissing(Map<String, dynamic> p) {
  if (p.isEmpty) return const [];
  bool text(dynamic v, [int min = 0]) => v is String && v.trim().length > min;
  dynamic first(List<String> keys) => keys.map((k) => p[k]).firstWhere((v) => v != null && v != '', orElse: () => null);
  final out = <(String, int)>[];
  if (!text(p['name'], 1)) out.add(('name', 15));
  if (!text(p['headline'], 3)) out.add(('headline', 10));
  if (!text(p['bio'], 10)) out.add(('bio', 15));
  if (first(['avatarUrl', 'avatar_url', 'avatar']) == null) out.add(('avatar', 25));
  if (first(['bannerUrl', 'banner_url']) == null) out.add(('banner', 5));
  if (!text(p['location'], 1)) out.add(('location', 10));
  if (first(['videoUrl', 'video_url']) == null) out.add(('video', 5));
  if (!asList(first(['contactPersons', 'contact_persons'])).any((c) => text(c['email']))) out.add(('contacts', 10));
  if (!asList(p['faq']).any((f) => (f['question'] ?? f['q']) != null && '${f['question'] ?? f['q']}'.isNotEmpty && (f['answer'] ?? f['a']) != null && '${f['answer'] ?? f['a']}'.isNotEmpty)) out.add(('faq', 5));
  out.sort((a, b) => b.$2.compareTo(a.$2));
  return out;
}

/// "luni, 27 octombrie" / "Monday 27 October", the organization's name with its last words in blue, the badges.
class _Greeting extends ConsumerWidget {
  const _Greeting({required this.name, required this.level, required this.verified});
  final String name;
  final int level;
  final bool verified;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final tail = words.length > 2 ? words.sublist(words.length - 2).join(' ') : words.length == 2 ? words[1] : '';
    final head = tail.isNotEmpty ? words.sublist(0, words.length - tail.split(' ').length).join(' ') : name;
    return Semantics(
      label: name,
      child: Column(children: [
        Text(fmtDate(DateTime.now().toUtc(), d.isEn ? 'EEEE d MMMM' : 'EEEE, d MMMM', d.locale), textAlign: TextAlign.center, style: PaType.text(13, weight: FontWeight.w600, color: Pa.soft)),
        const SizedBox(height: 6),
        Text.rich(TextSpan(children: [
          TextSpan(text: head),
          if (tail.isNotEmpty) ...[const TextSpan(text: ' '), TextSpan(text: tail, style: const TextStyle(color: Pa.b600))],
        ]), textAlign: TextAlign.center, style: PaType.disp(30, height: 1.05, tracking: -.02)),
        const SizedBox(height: 8),
        Row(mainAxisSize: MainAxisSize.min, children: [
          if (verified)
            Semantics(label: d.t('$h.verified'), child: Container(width: 20, height: 20, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle),
                child: const Center(child: PaIcon('check', size: 12, color: Colors.white, strokeWidth: 3))))
          else
            PaStatus(d.t('$h.pendingVerification'), tone: PaStTone.warn),
          const SizedBox(width: 6),
          Container(
            height: 24, padding: const EdgeInsets.symmetric(horizontal: 9), alignment: Alignment.center,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100), colors: [Pa.b700, Pa.e500])),
            child: Text(d.t('$h.level', {'n': level}), style: PaType.text(12, weight: FontWeight.w700, color: Colors.white, height: 1)),
          ),
        ]),
      ]),
    );
  }
}

/// Today's event: live flag, attendance so far, the two door actions.
class _TodaySection extends ConsumerWidget {
  const _TodaySection({required this.event, required this.presence, required this.typeLabel});
  final Map<String, dynamic> event;
  final (int, int)? presence; // present, total
  final String typeLabel;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    final id = event['id'];
    final total = presence?.$2 ?? toInt(event['participant_count']);
    final present = presence?.$1 ?? 0;
    final pct = total > 0 ? present / total : 0.0;
    final time = str(event['event_time']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(d.t('$h.today'), style: PaType.disp(24, tracking: -.02))),
        PaLinkButton(d.t('$h.all'), link: true, onTap: () => context.go('/organization/opportunities')),
      ]),
      const SizedBox(height: 10),
      PaCard(
        textColor: Pa.ink,
        onTap: () => context.push('/organization/opportunities/$id'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppCover(type: str(event['type']), seed: id ?? '', banner: event['banner_image']?.toString(), height: 120,
              child: Positioned(left: 12, top: 12, child: OaFlag('${d.t('$h.live')}${time.isNotEmpty ? ' · $time' : ''}', leading: const OaLiveDot()))),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(typeLabel, style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700)),
              Text(str(event['title']), style: PaType.text(18, weight: FontWeight.w700, height: 1.2)),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(child: Text(presence != null ? d.t('$h.present') : d.t('$h.enrolled'), style: PaType.text(13, color: Pa.muted))),
                AnimatedNumberText(presence != null ? d.t('$h.presentOf', {'n': present, 'total': total}) : '$total', style: PaType.text(13, weight: FontWeight.w700)),
              ]),
              if (presence != null) ...[const SizedBox(height: 6), PaFill(pct)],
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(child: PaButton(d.t('$h.presence'), icon: 'qr', block: true, onTap: () => context.push('/organization/opportunities/$id?prezenta=1'))),
        const SizedBox(width: 10),
        PaButton(d.t('$h.participants'), kind: PaBtnKind.soft, onTap: () => context.push('/organization/opportunities/$id/participants')),
      ]),
    ]);
  }
}

class _Todo {
  const _Todo({required this.newApps, required this.newAppsIn, required this.firstWithApps, required this.requests, required this.interviews, required this.toConfirm});
  final int newApps, requests, interviews;
  final List<String> newAppsIn;
  final Map<String, dynamic>? firstWithApps;
  final List<Map<String, dynamic>> toConfirm;
}

class _TodoCard extends ConsumerWidget {
  const _TodoCard({required this.todo});
  final _Todo todo;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    final rows = <(String, String, String, bool, String, String, int?)>[ // key, href, icon, em, title, sub, count
      if (todo.newApps > 0) ('apps', todo.firstWithApps != null ? '/organization/opportunities/${todo.firstWithApps!['id']}/participants' : '/organization/opportunities',
          'team', false, d.t('$h.newApps'), todo.newAppsIn.take(2).join(' · '), todo.newApps),
      if (todo.requests > 0) ('req', '/organization/students?status=pending', 'calendar', false, d.t('$h.requests'),
          todo.interviews > 0 ? d.t('$h.requestsInterview', {'n': todo.interviews}) : d.t('$h.requestsWaiting'), todo.requests),
      for (final e in todo.toConfirm.take(2)) ('c${e['id']}', '/organization/opportunities/${e['id']}/participants?tab=accepted', 'checkCircle', true,
          d.t('$h.confirm'), d.t('$h.confirmSub', {'title': e['title']}), null),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(d.t('$h.todo'), style: PaType.disp(24, tracking: -.02)),
      const SizedBox(height: 8),
      if (rows.isEmpty)
        PaCard(pad: true, child: Row(children: [
          Expanded(child: Text(d.t('$h.nothingTodo'), style: PaType.text(14, color: Pa.muted, height: 1.4))),
          const SizedBox(width: 10),
          PaButton(d.t('$h.publishCta'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => context.push('/organization/opportunities?new=1')),
        ]))
      else
        PaList(children: [
          for (final r in rows) Material(color: Colors.transparent, child: PressScale(child: InkWell(
            onTap: () => context.push(r.$2), hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                PaIco(r.$3, tone: r.$4 ? PaIcoTone.em : PaIcoTone.blue),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.$5, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink, height: 1.3)),
                  Text(r.$6, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
                ])),
                if (r.$7 != null) ...[const SizedBox(width: 12), PaCount(r.$7!)],
              ]),
            ),
          ))),
        ]),
    ]);
  }
}

class _CompletionCard extends ConsumerWidget {
  const _CompletionCard({required this.pct, required this.threshold, required this.missing});
  final int pct, threshold;
  final List<(String, int)> missing;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    return PaCard(pad: true, child: OaStack(gap: 10, children: [
      Row(children: [
        Expanded(child: AnimatedNumberText(d.t('$h.completion', {'pct': pct}), style: PaType.title)),
        PaLinkButton(d.t('$h.completeCta'), link: true, onTap: () => context.go('/organization/profile')),
      ]),
      PaFill(pct / 100),
      Text(pct < threshold ? d.t('$h.completionLocked', {'threshold': threshold}) : d.t('$h.completionBody'), style: PaType.sub),
      if (missing.isNotEmpty) Wrap(spacing: 6, runSpacing: 6, children: [
        for (final item in missing.take(4)) PaPressable(
          onTap: () => context.go('/organization/profile'),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(8)),
            child: Text.rich(TextSpan(style: PaType.text(12, weight: FontWeight.w700, color: Pa.b700), children: [
              TextSpan(text: '${d.t('studentHomePage.checklist.${item.$1}')} '),
              TextSpan(text: ' +${item.$2}%', style: const TextStyle(color: Pa.e700)),
            ])),
          ),
        ),
      ]),
    ]));
  }
}

/// "Pe CVISOR acum": the other organizations' upcoming events in the drifting strip.
class _AroundSection extends ConsumerWidget {
  const _AroundSection({required this.cards});
  final List<FeedCard> cards;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    return Semantics(label: d.t('$h.around'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(d.t('$h.around'), style: PaType.disp(24, tracking: -.02))),
        PaLinkButton(d.t('$h.all'), link: true, onTap: () => context.go('/organization/opportunities?view=explore')),
      ]),
      const SizedBox(height: 10),
      Semantics(label: d.t('$h.aroundAria'), child: Bleed(child: PaFeedStrip(cards: cards))),
    ]));
  }
}

class _MovingCard extends ConsumerWidget {
  const _MovingCard({required this.week, required this.month, required this.mineWeek, required this.mineMonth});
  final int week, month, mineWeek, mineMonth;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    String yours(int n) => n == 0 ? d.t('$h.yoursNone') : n == 1 ? d.t('$h.yoursOne') : d.t('$h.yours', {'n': n});
    final max = [week, month, 1].reduce((a, b) => a > b ? a : b);
    return Semantics(
      label: d.t('$h.movingAria', {'week': week, 'month': month}),
      child: PaCard(
        pad: true, textColor: Pa.ink,
        onTap: () => context.go('/organization/opportunities?view=explore'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: Text(d.t('$h.moving'), style: PaType.disp(22, tracking: -.02))), chevron]),
          for (final (label, n, own, color) in [(d.t('$h.thisWeek'), week, mineWeek, Pa.b700), (d.t('$h.thisMonth'), month, mineMonth, Pa.e700)]) ...[
            const SizedBox(height: 16),
            Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Expanded(child: Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.muted))),
              AnimatedNumberText('$n', style: PaType.disp(24, color: color, tracking: -.02)),
              Text(' ', style: PaType.text(16)),
              Text(d.t('$h.posted'), style: PaType.sub),
            ]),
            const SizedBox(height: 8),
            PaFill(((n / max) * 100).round().clamp(4, 100) / 100),
            const SizedBox(height: 6),
            Text(yours(own), style: PaType.hint),
          ],
        ]),
      ),
    );
  }
}

class _LevelCard extends ConsumerWidget {
  const _LevelCard({required this.rank, required this.progress, required this.maxLevel, required this.credits, required this.gapToFirst, required this.leading,
      this.levelUpReady = false, this.levelUpBusy = false, this.onLevelUp});
  final int? rank;
  /// The next level is affordable: the organization chooses whether to spend its cost.
  final bool levelUpReady, levelUpBusy;
  final VoidCallback? onLevelUp;
  final LevelProgress progress;
  final int maxLevel, credits;
  final double? gapToFirst;
  final bool leading;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    String fmt(double n) => n == n.roundToDouble() ? oaThousands(n.round()) : n.toStringAsFixed(1).replaceAll('.', ',');
    final toNext = d.t('$h.toNext').split('{n}');
    final rankLine = leading ? d.t('$h.leading') : gapToFirst != null ? d.t('$h.behindFirst', {'n': fmt(gapToFirst!)}) : null;
    Widget stat(Widget value, String label) => Expanded(child: PaPressable(
          onTap: () => context.push('/organization/sezon'), scale: .97,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            value,
            const SizedBox(height: 2),
            Text(label, style: PaType.text(12, weight: FontWeight.w500, color: Pa.muted)),
          ]),
        ));
    final vsep = Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 12), color: Pa.line);
    return Semantics(
      label: '${d.t('$h.inSeason')}, ${d.t('$h.level', {'n': progress.level})}, $credits ${d.t('$h.credits')}',
      child: PaCard(pad: true, child: OaStack(gap: 14, children: [
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          stat(AnimatedNumberText(rank != null && rank! > 0 ? '#$rank' : '–', style: PaType.disp(26, height: 1, color: Pa.b700, tracking: -.02)), d.t('$h.inSeason')),
          vsep,
          stat(AnimatedNumberText(d.t('$h.level', {'n': progress.level}), style: PaType.disp(26, height: 1, tracking: -.02)), d.t('$h.levelOf', {'max': maxLevel})),
          vsep,
          stat(AnimatedNumberText('$credits', style: PaType.disp(26, height: 1, color: Pa.e700, tracking: -.02)), d.t('$h.credits')),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (progress.next != null) Semantics(label: d.t('$h.levelAria', {'points': credits, 'cost': progress.cost, 'level': progress.next}), child: PaFill(progress.pct / 100)),
          const SizedBox(height: 8),
          if (progress.next != null && levelUpReady)
            // `.rowx` with flex-wrap: the sentence takes the line, the button follows it (gap 10).
            Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text('${d.t('gamification.levelUp.ready', {'n': progress.next})}${rankLine != null ? ' · $rankLine' : ''}', style: PaType.sub),
              PaButton(d.t('gamification.levelUp.cta', {'n': progress.next}), kind: PaBtnKind.em, size: PaBtnSize.sm, onTap: levelUpBusy ? null : onLevelUp),
            ])
          else Text.rich(TextSpan(style: PaType.sub, children: [
            if (progress.next != null) ...[
              TextSpan(text: toNext.first),
              TextSpan(text: '${progress.remaining}', style: const TextStyle(color: Pa.b700, fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
              TextSpan(text: Dict.interpolate(toNext.length > 1 ? toNext[1] : '', {'level': progress.next})),
            ] else TextSpan(text: d.t('$h.maxLevel')),
            if (rankLine != null) TextSpan(text: ' · $rankLine'),
          ])),
        ]),
      ])),
    );
  }
}

class _ImpactCard extends ConsumerWidget {
  const _ImpactCard({required this.presences, required this.events, required this.volunteers, required this.followers});
  final int presences, events, volunteers, followers;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const h = 'orgApp.home';
    return PaCard(
      pad: true, textColor: Pa.ink,
      onTap: () => context.push('/organization/raport'),
      child: OaStack(gap: 14, children: [
        Row(children: [Expanded(child: Text(d.t('$h.impact'), style: PaType.disp(22, tracking: -.02))), chevron]),
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(d.t('$h.presences'), style: PaType.text(14, weight: FontWeight.w600, color: Pa.muted))),
          AnimatedNumberText('$presences', style: PaType.disp(24, color: Pa.e700, tracking: -.02)),
        ]),
        PaKpis(items: [
          ('$events', countedNoun(events, d.t('$h.events'))),
          ('$followers', countedNoun(followers, d.t('$h.followers'))),
          (volunteers > 0 ? '+$volunteers' : '0', d.t('$h.newVolunteers')),
        ]),
      ]),
    );
  }
}

/// OrgStatsSection: the four figures, `afterKpis`, the 14-day chart, `side`, the best events,
/// `belowTop` and `lower`, stacked on a phone. All stay when the statistics fail to load.
class OaStatsSection extends ConsumerStatefulWidget {
  const OaStatsSection({super.key, this.side = const [], this.afterKpis, this.belowTop, this.lower = const []});
  final List<Widget> side, lower;
  final Widget? afterKpis, belowTop;
  @override
  ConsumerState<OaStatsSection> createState() => _OaStatsSectionState();
}

class _OaStatsSectionState extends ConsumerState<OaStatsSection> {
  static const _limits = ['all', '10', '25', '50'];
  String _limit = 'all';
  String _kind = 'views';
  String _mode = 'bar';

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.stats';
    final reachKey = _reachKey(_limit);
    final v = ref.watch(swr(reachKey));
    final data = v.hasValue && !v.hasError ? asMap(v.value) : null;
    final error = v.hasError;
    final daily = asList(data?['daily']);
    final totals = asMap(data?['totals']);
    String fmtDay(dynamic day, String pattern) => fmtDate(oaDay(day), pattern, d.locale, capitalize: false);
    Map<String, dynamic>? best;
    for (final x in daily) { if (best == null || toInt(x['views']) > toInt(best['views'])) best = x; }
    final top = asList(data?['topOpportunities']);
    final kinds = [('views', d.t('$c.viewsTab')), ('applications', d.t('$c.applicationsTab')), ('shares', d.t('$c.sharesTab'))];
    final label = kinds.firstWhere((k) => k.$1 == _kind).$2;
    final total = daily.fold<int>(0, (s, x) => s + toInt(x[_kind]));
    final conversion = data != null && toInt(totals['views']) > 0 ? oaPct(toInt(totals['applications']), toInt(totals['views'])) : '–';

    Widget kpi(String value, String label, [Color color = Pa.b700]) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: Pa.shadow),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedNumberText(value, style: PaType.disp(28, height: 1, color: color, tracking: -.02)),
            const SizedBox(height: 4),
            Text(label, style: PaType.text(12, color: Pa.muted)),
          ]),
        );

    final chartCard = PaCard(pad: true, child: OaStack(children: [
      Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
        Text(d.t('$c.daily'), style: PaType.h3),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Text(d.t('$c.lastShort'), style: PaType.hint),
          const SizedBox(width: 8),
          Semantics(label: d.t('$c.lastAria'), child: SizedBox(width: 176, child: PaSegmented(
            mini: true, items: [for (final n in _limits) n == 'all' ? d.t('$c.all') : n],
            index: _limits.indexOf(_limit), onChanged: (i) => setState(() => _limit = _limits[i]),
          ))),
        ]),
      ]),
      Semantics(label: d.t('$c.chartShows'), child: PaSegmented(
        mini: true, items: [for (final k in kinds) k.$2],
        index: kinds.indexWhere((k) => k.$1 == _kind), onChanged: (i) => setState(() => _kind = kinds[i].$1),
      )),
      if (data == null)
        const PaSkeleton(height: 200)
      else
        OaStack(children: [
          OaActivityChart(
            series: [OaSeries(label, [for (final x in daily) toInt(x[_kind])])],
            labels: [for (final x in daily) fmtDay(x['day'], 'd MMM')],
            mode: _mode, smoothing: 3,
          ),
          Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 8, children: [
            AnimatedNumberText(d.t('$c.periodTotal', {'n': total, 'what': label.toLowerCase()}), style: PaType.hint),
            Semantics(label: d.t('$c.chartType'), child: SizedBox(width: 132, child: PaSegmented(
              mini: true, items: [d.t('$c.bars'), d.t('$c.trend')], index: _mode == 'bar' ? 0 : 1,
              onChanged: (i) => setState(() => _mode = i == 0 ? 'bar' : 'trend'),
            ))),
          ]),
          if (_kind == 'views' && best != null && toInt(best['views']) > 0)
            Text(d.t('$c.best', {'n': toInt(best['views']), 'day': fmtDay(best['day'], 'EEE d MMM')}), style: PaType.hint),
        ]),
    ]));

    final topSection = OaStack(children: [
      Text(d.t('$c.top'), style: PaType.h3),
      if (data == null)
        const PaSkeleton(height: 180)
      else if (top.isEmpty)
        Text(d.t('$c.empty'), style: PaType.sub)
      else
        PaCard(child: AnimatedReorderList<(int, Map<String, dynamic>)>(
          items: [for (var i = 0; i < top.length; i++) (i, top[i])],
          keyOf: (entry) => toInt(entry.$2['id']),
          separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
          itemBuilder: (_, entry) {
            final i = entry.$1;
            final item = entry.$2;
            return Material(color: Colors.transparent, child: PressScale(child: InkWell(
              onTap: () => context.push('/organization/opportunities/${item['id']}'),
              hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
              child: Container(
                constraints: const BoxConstraints(minHeight: 60),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  SizedBox(width: 22, child: AnimatedNumberText('${i + 1}', style: PaType.num(PaType.disp(20, color: Pa.b700, tracking: -.02)))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(item['title']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.title.copyWith(color: Pa.ink)),
                    Text(d.t('$c.topRow', {'views': toInt(item['view_count']), 'apps': toInt(item['applicant_count']), 'shares': toInt(item['share_count'])}), style: PaType.sub),
                  ])),
                  const SizedBox(width: 12),
                  PaStatus(oaPct(toInt(item['applicant_count']), toInt(item['view_count'])), tone: PaStTone.ok),
                ]),
              ),
            )));
          },
        )),
      Text(d.t('$c.topHint'), style: PaType.hint),
    ]);

    return Semantics(
      label: d.t('$c.title'),
      child: OaStack(gap: 14, children: [
        if (error) LoadError(message: d.t('$c.loadFailed'), retry: d.t('common.retry'), onRetry: () => revalidate(ref, reachKey)),
        if (data != null && !error)
          OaPane(key: ValueKey(_limit), child: Column(children: [
            IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: kpi(oaThousands(toInt(totals['views'])), d.t('$c.views'))),
              const SizedBox(width: 10),
              Expanded(child: kpi('${toInt(totals['applications'])}', d.t('$c.applications'))),
            ])),
            const SizedBox(height: 10),
            IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(child: kpi('${toInt(totals['shares'])}', d.t('$c.shares'))),
              const SizedBox(width: 10),
              Expanded(child: kpi(conversion, d.t('$c.conversion'), Pa.e700)),
            ])),
          ])),
        if (data == null && !error) const PaSkeleton(height: 84),
        ?widget.afterKpis,
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          chartCard,
          const SizedBox(height: 16),
          OaStack(gap: 14, children: widget.side),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OaStack(gap: 14, children: [topSection, ?widget.belowTop]),
          const SizedBox(height: 16),
          OaStack(gap: 14, children: widget.lower),
        ]),
      ]),
    );
  }
}

