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
import '../../core/ui/feed_strip.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../shells.dart';
import '../common/reward_benefit.dart';
import 'student_common.dart' hide shownPercent;
import '../common/badges.dart' show badgeName, badgeEmoji;
import '../common/level_upgrade.dart';
import '../organization/org_a_modals.dart' show showBadgeUnlock, showSeasonReward;
import '../../core/ui/motion.dart';

// app/(student)/app/page.tsx with features/student/home/StudentHomeSections.tsx and useStudentHome.

final _k = (
  points: key('/api/students/points'),
  badges: key('/api/students/badges'),
  presence: key('/api/students/stats/presence', {'days': 35}),
  apps: key('/api/applications', {'me': 1}),
  invitations: key('/api/applications/invitations'),
  memberships: key('/api/volunteers/me'),
  meetings: key('/api/volunteers/meetings'),
  today: key('/api/students/opportunities/today'),
  rewards: key('/api/rewards'),
  weekly: key('/api/trends/posts', {'weeks': 4}),
  referral: key('/api/students/referral'),
);

class StudentHomeScreen extends ConsumerStatefulWidget {
  const StudentHomeScreen({super.key});
  @override
  ConsumerState<StudentHomeScreen> createState() => _StudentHomeScreenState();
}

class _StudentHomeScreenState extends ConsumerState<StudentHomeScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { _dailyVisit(); _seasonReward(); });
  }

  /// GET /api/students/season-reward: the past season's podium place, shown once per season and rank
  /// (the web's SeasonRewardModal and its `cvisor:seen_season_reward_<user>_<season>_<rank>` mark).
  Future<void> _seasonReward() async {
    final user = ref.read(sessionProvider).user;
    if (user == null) return;
    try {
      final res = asMap(await api.get('/api/students/season-reward'));
      final reward = asMap(res['reward']);
      if (!truthy(res['hasReward']) || reward.isEmpty) return;
      final seen = 'cvisor:seen_season_reward_${user.id}_${reward['seasonNumber']}_${reward['rank']}';
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(seen) != null || !mounted) return;
      await showSeasonReward(context, reward);
      await prefs.setString(seen, 'true');
    } catch (_) {}
  }

  /// POST /api/users/daily-visit once a day (dailyVisit.ts), then the credits re-read.
  Future<void> _dailyVisit() async {
    final user = ref.read(sessionProvider).user;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    final mark = 'cvisor:daily_visit:${user.id}';
    final today = bucharestDay();
    if (prefs.getString(mark) == today) return;
    try {
      final r = asMap(await api.post('/api/users/daily-visit'));
      if (truthy(r['ok'])) {
        await prefs.setString(mark, today);
        // Levels are chosen on the level card, not awarded here.
        for (final k in [_k.points, _k.badges, _k.presence]) { revalidate(ref, k); }
        // What this visit unlocked (a new account gets it here), announced once per badge as on the web.
        final seenKey = 'cvisor:seen_badge_notifs:${user.id}';
        final seen = prefs.getStringList(seenKey) ?? const <String>[];
        final fresh = asList(r['unlockedBadges']).map(asMap).where((b) => !seen.contains(str(b['code']))).toList();
        if (fresh.isEmpty || !mounted) return;
        final d = ref.read(dictProvider);
        final code = str(fresh.first['code']);
        final name = badgeName(code, fallback: fresh.first['name']?.toString(), locale: d.locale);
        await prefs.setStringList(seenKey, [...seen, ...fresh.map((b) => str(b['code']))]);
        if (!mounted) return;
        final emoji = str(fresh.first['emoji']).isNotEmpty ? str(fresh.first['emoji']) : badgeEmoji(code);
        await showBadgeUnlock(context, code: code, emoji: emoji, name: name, message: d.t('dashboard.congratsBadge', {'badge': name}));
      }
    } catch (_) {}
  }

  bool _upgrading = false;

  /// Levels are a choice: the card offers the next one when the balance covers it.
  Future<void> _upgrade(LevelProgress progress) async {
    final next = progress.next;
    if (next == null || _upgrading) return;
    if (mounted) setState(() => _upgrading = true);
    try {
      final points = await upgradeLevel(context, ref, audience: LevelAudience.student, nextLevel: next, cost: progress.cost);
      if (points == null) return;
      revalidate(ref, _k.points);
      revalidate(ref, _k.badges);
      final actual = asMap(await ref.read(swr(_k.badges).future).catchError((_) => null));
      final code = 'lvl$next';
      if (!mounted || !((actual['badges'] as List?) ?? const []).map((e) => '$e').contains(code)) return;
      final d = ref.read(dictProvider);
      final name = badgeName(code, locale: d.locale);
      await showBadgeUnlock(context, code: code, emoji: levelEmoji[next - 1], name: name, message: d.t('dashboard.congratsBadge', {'badge': name}));
    } finally {
      if (mounted) setState(() => _upgrading = false);
    }
  }

  Future<void> _refresh() async {
    for (final k in [_k.points, _k.badges, _k.presence, _k.apps, _k.invitations, _k.memberships, _k.meetings, _k.today, _k.rewards, _k.weekly, _k.referral, verificationKey]) {
      revalidate(ref, k);
    }
    final pk = profileKey(Role.student);
    if (pk != null) revalidate(ref, pk);
    await ref.read(swr(_k.points).future).catchError((_) => null);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final user = ref.watch(sessionProvider).user;
    final profile = ref.watch(currentProfileProvider);
    final completionLoaded = profile.loaded;
    final unlocked = completionLoaded && profile.completion >= studentCompletionThreshold;
    final locked = completionLoaded && profile.completion < studentCompletionThreshold;

    final points = toInt(asMap(ref.watch(swr(_k.points)).value)['points']);
    final badges = (asMap(ref.watch(swr(_k.badges)).value)['badges'] as List?)?.map((e) => '$e').toList() ?? const <String>[];
    final presenceV = ref.watch(swr(_k.presence));
    final presence = asMap(presenceV.value);
    final appsV = unlocked ? ref.watch(swr(_k.apps)) : null;
    final invitations = asList(ref.watch(swr(_k.invitations)).value);
    final membershipsV = ref.watch(swr(_k.memberships));
    final meetings = asList(asMap(ref.watch(swr(_k.meetings)).value)['meetings']);
    final todayV = ref.watch(swr(_k.today));
    final rewardsV = ref.watch(swr(_k.rewards));
    final weeklyV = ref.watch(swr(_k.weekly));
    final referral = asMap(asMap(ref.watch(swr(_k.referral)).value)['stats']);
    final verification = isVerifiedStudent(ref) ? null : asMap(ref.watch(swr(verificationKey)).value);
    final verificationAll = asMap(ref.watch(swr(verificationKey)).value);

    final day = bucharestDay();
    final monthStart = '${day.substring(0, 8)}01';
    final monthMeetings = meetings.where((m) {
      final md = str(m['meeting_day']);
      return md.length >= 7 && md.compareTo(monthStart) >= 0 && md.substring(0, 7) == day.substring(0, 7);
    }).toList();
    final upcoming = meetings.where((m) => m['meeting_day'] == null || str(m['meeting_day']).compareTo(day) >= 0).toList()
      ..sort((a, b) => str(a['meeting_day']).compareTo(str(b['meeting_day'])));
    final allMemberships = asList(asMap(membershipsV.value)['memberships']);
    final active = membershipsV.hasValue ? allMemberships.where((m) => m['status'] == 'active').toList() : null;
    final pendingTeams = allMemberships.where((m) => m['status'] == 'pending' || m['status'] == 'interview').toList();
    // An organization's invitation to its team is answered from the applications page; home shows it first.
    final teamInvites = allMemberships.where((m) => m['status'] == 'invited').toList();
    final apps = locked ? <Map<String, dynamic>>[] : appsV?.hasValue == true ? asList(appsV!.value).where((a) => a['status'] != 'withdrawn' && a['status'] != 'rejected').toList() : null;
    final buckets = asList(weeklyV.value);
    final progress = levelProgress(points, badges);
    final rewards = rewardsV.hasValue ? asList(asMap(rewardsV.value)['rewards']) : null;
    final userName = profile.name.isNotEmpty ? profile.name : (user?.fullName ?? '');
    final streak = toInt(presence['currentStreak']);
    final lateEvening = DateTime.now().hour >= 20;
    final verified = isVerifiedStudent(ref);

    return PaPage(
      gap: 22,
      onRefresh: _refresh,
      padding: EdgeInsets.fromLTRB(16, 20, 16, 120 + MediaQuery.paddingOf(context).bottom),
      children: [
        if (lateEvening && streak > 0 && presence['todayVisited'] != true)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(gradient: const LinearGradient(colors: [Pa.a50, Colors.white]), borderRadius: BorderRadius.circular(18), border: Border.all(color: Pa.a200)),
            child: Row(children: [
              const PaIcon('fire', size: 22, color: Pa.a700),
              const SizedBox(width: 12),
              Expanded(child: Text.rich(TextSpan(style: PaType.text(14, color: Pa.a700, height: 1.4), children: [
                TextSpan(text: d.s('home.streakWarning', {'n': streak}), style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' ${d.s('home.streakWarningCta')}'),
              ]))),
            ]),
          ),
        _Greeting(name: userName, membership: active?.firstOrNull, nextMeeting: upcoming.firstOrNull),
        _LevelCard(streak: streak, progress: progress, credits: points < 0 ? 0 : points, wallet: rewards,
            levelUpReady: canUpgradeLevel(nextLevel: progress.next, cost: progress.cost, credits: points < 0 ? 0 : points), levelUpBusy: _upgrading, onLevelUp: () => _upgrade(progress)),
        if (profile.loaded && profile.completion < 100)
          _CompletionCard(pct: profile.completion, missing: studentMissing(profile.data)),
        if (verified && verificationAll.isNotEmpty && verificationAll['verified'] != true)
          PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [const PaIco('shield'), const SizedBox(width: 12), Expanded(child: Text(d.s('home.confirmTitle'), style: PaType.h3))]),
            const SizedBox(height: 8),
            Text(d.s('home.confirmBody'), style: PaType.text(14, color: Pa.muted, height: 1.4)),
            const SizedBox(height: 8),
            PaButton(d.s('home.confirmCta'), kind: PaBtnKind.soft, onTap: () => openVerifyStudentSheet(context, ref)),
          ])),
        _ForYou(today: todayV.hasValue ? asList(todayV.value) : (todayV.hasError ? const [] : null), rewards: rewards, seed: dailySeed(day, user?.id), userLevel: progress.level),
        _Activity(
          apps: apps, invitations: invitations, teamInvites: teamInvites, memberships: active, pendingTeams: pendingTeams,
          monthAttended: monthMeetings.where((m) => m['attended'] == true).length, monthTotal: monthMeetings.length,
          nextMeeting: upcoming.firstOrNull, appsLocked: locked,
          appsFailed: !locked && appsV?.hasError == true && appsV?.hasValue != true, onRetryApps: () => revalidate(ref, _k.apps),
          membershipsFailed: membershipsV.hasError && !membershipsV.hasValue, onRetryMemberships: () => revalidate(ref, _k.memberships),
        ),
        if (weeklyV.hasValue) _MovingCard(week: toInt(buckets.where((b) => toInt(b['offset']) == 0).firstOrNull?['value']), month: buckets.fold(0, (s, b) => s + toInt(b['value']))),
        _PresenceCard(data: asMap(presence['map']), serverToday: presence['serverToday']?.toString()),
        if (referral['availableAgainAt'] == null)
          _InviteCard(reward: toInt(referral['rewardPerReferral'], 10), bonus: toInt(referral['refereeBonus'], 15)),
        if (!verified && presenceV.hasValue && verification != null)
          (verification['pending'] is Map)
              ? PaCard(pad: true, child: Row(children: [
                  Expanded(child: Text(d.s('home.codeSent', {'email': asMap(verification['pending'])['maskedEmail']}), style: PaType.text(14, color: Pa.muted, height: 1.4))),
                  const SizedBox(width: 12),
                  PaButton(d.s('home.enterCode'), size: PaBtnSize.sm, onTap: () => openVerifyStudentSheet(context, ref, pendingEmail: str(asMap(verification['pending'])['maskedEmail']))),
                ]))
              : PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [const PaIco('shield', tone: PaIcoTone.em), const SizedBox(width: 12), Expanded(child: Text(d.s('home.unlockTitle'), style: PaType.h3))]),
                  const SizedBox(height: 14),
                  const StudentBenefits(),
                  const SizedBox(height: 6),
                  PaButton(d.s('home.verify'), onTap: () => openVerifyStudentSheet(context, ref)),
                ])),
      ],
    );
  }
}

/// profileChecklist.studentMissing.
List<(String, int)> studentMissing(Map<String, dynamic> p) {
  if (p.isEmpty) return const [];
  bool text(dynamic v) => v is String && v.trim().isNotEmpty;
  final out = <(String, int)>[];
  if (!text(p['name'])) out.add(('name', 10));
  if (!text(p['headline'])) out.add(('headline', 5));
  if (!text(p['bio'])) out.add(('bio', 10));
  if (![p['avatarUrl'], p['avatarDataUrl'], p['avatar']].any((v) => v != null && v != '')) out.add(('avatar', 25));
  if (!text(p['location'])) out.add(('location', 5));
  if (!asList(p['languages']).any((l) => text(l['language']))) out.add(('languages', 15));
  if (!asList(p['education']).any((e) => text(e['school']))) out.add(('education', 15));
  if (!asList(p['experience']).any((e) => text(e['role']))) out.add(('experience', 15));
  out.sort((a, b) => b.$2.compareTo(a.$2));
  return out;
}

class _Greeting extends ConsumerWidget {
  const _Greeting({required this.name, this.membership, this.nextMeeting});
  final String name;
  final Map<String, dynamic>? membership, nextMeeting;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final first = name.trim().split(RegExp(r'\s+')).first;
    final m = membership;
    final nm = nextMeeting;
    final when = nm?['meeting_day'] != null
        ? '${fmtDate(nm!['meeting_day'], 'EEEE', d.locale).toLowerCase()}${nm['event_time'] != null ? ', ${nm['event_time']}' : ''}'
        : null;
    return Column(children: [
      Text(fmtDate(DateTime.now().toUtc(), 'EEEE, d MMMM', d.locale), style: PaType.text(13, weight: FontWeight.w600, color: Pa.soft)),
      const SizedBox(height: 6),
      Text.rich(TextSpan(children: [
        TextSpan(text: '${d.s('home.hello')} '),
        TextSpan(text: first, style: const TextStyle(color: Pa.b600)),
      ]), textAlign: TextAlign.center, style: PaType.disp(38, height: 1, tracking: -.02)),
      if (m != null) ...[
        const SizedBox(height: 10),
        PaPressable(
          onTap: () => context.push('/app/parcurs'),
          child: Container(
            constraints: const BoxConstraints(minHeight: 32),
            padding: const EdgeInsets.fromLTRB(8, 0, 12, 0),
            decoration: BoxDecoration(color: Pa.e50, borderRadius: BorderRadius.circular(10), border: Border.all(color: Pa.e100)),
            child: Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
              const PaIcon('checkCircle', size: 16, color: Pa.e600),
              const SizedBox(width: 6),
              Flexible(child: Text(d.s('home.volunteerAt', {'role': str(m['org_role']).isEmpty ? d.s('home.volunteer') : m['org_role'], 'org': m['org_name']}),
                  style: PaType.text(13, weight: FontWeight.w600, color: Pa.e800))),
            ]),
          ),
        ),
        if (when != null) ...[
          const SizedBox(height: 6),
          PaPressable(
            onTap: () => context.push('/app/sedinte'),
            child: SizedBox(height: 28, child: Row(mainAxisSize: MainAxisSize.min, children: [
              const PaIcon('calendar', size: 15, color: Pa.b700),
              const SizedBox(width: 6),
              Flexible(child: Text(d.s('home.meetingAt', {'when': when, 'where': str(nm!['location']).isNotEmpty ? nm['location'] : str(nm['org_name'])}),
                  style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700))),
            ])),
          ),
        ],
      ],
    ]);
  }
}

class _LevelCard extends ConsumerWidget {
  const _LevelCard({required this.streak, required this.progress, required this.credits, required this.wallet, this.levelUpReady = false, this.levelUpBusy = false, this.onLevelUp});
  final int streak, credits;
  /// The next level is affordable: the account chooses whether to spend its cost.
  final bool levelUpReady, levelUpBusy;
  final VoidCallback? onLevelUp;
  final LevelProgress progress;
  final List<Map<String, dynamic>>? wallet;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final cards = (wallet ?? const []).where((r) => r['card'] != null).toList();
    final first = cards.firstOrNull;
    final toNext = d.s('home.toNext').split('{n}');
    Widget stat(Widget value, String label) => Expanded(child: PaPressable(
          onTap: () => context.push('/app/credits'), scale: .97,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            DefaultTextStyle.merge(style: const TextStyle(color: Pa.ink), child: value),
            const SizedBox(height: 2),
            Text(label, style: PaType.text(12, weight: FontWeight.w500, color: Pa.muted)),
          ]),
        ));
    final vsep = Container(width: 1, height: 44, margin: const EdgeInsets.symmetric(horizontal: 12), color: Pa.line);
    return PaCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            IntrinsicHeight(child: Row(children: [
              stat(Row(children: [const PaIcon('fire', size: 17, color: Pa.a500), const SizedBox(width: 4), AnimatedNumberText('$streak', style: PaType.disp(26, height: 1, tracking: -.02))]), d.s('home.daysInRow')),
              vsep,
              stat(AnimatedNumberText(d.s('common.level', {'n': progress.level}), style: PaType.disp(26, height: 1, color: Pa.b700, tracking: -.02)), d.s('common.levelOf', {'max': levelPoints.length})),
              vsep,
              stat(AnimatedNumberText('$credits', style: PaType.disp(26, height: 1, color: Pa.e700, tracking: -.02)), d.s('common.credits')),
            ])),
            const SizedBox(height: 14),
            if (progress.next != null) PaFill(progress.pct / 100),
            const SizedBox(height: 8),
            progress.next != null && levelUpReady
                // `.rowx` with flex-wrap: the sentence takes the line, the button follows it (gap 10).
                ? Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(d.t('gamification.levelUp.ready', {'n': progress.next}), style: PaType.sub),
                    PaButton(d.t('gamification.levelUp.cta', {'n': progress.next}), kind: PaBtnKind.em, size: PaBtnSize.sm, onTap: levelUpBusy ? null : onLevelUp),
                  ])
                : progress.next != null
                ? Text.rich(TextSpan(style: PaType.sub, children: [
                    TextSpan(text: toNext.first),
                    WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic,
                        child: AnimatedNumberText('${progress.remaining}', style: PaType.sub.copyWith(color: Pa.b700, fontWeight: FontWeight.w700))),
                    TextSpan(text: Dict.interpolate(toNext.length > 1 ? toNext[1] : '', {'level': progress.next})),
                  ]))
                : Text(d.s('home.maxLevel'), style: PaType.sub),
            const SizedBox(height: 14),
          ]),
        ),
        Material(
          color: Colors.transparent,
          child: PressScale(child: InkWell(
            onTap: () => context.push('/app/credits#wallet'),
            hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
            child: Container(
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pa.line))),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                SizedBox(width: 52, height: 38, child: Stack(children: [
                  Positioned(top: 0, left: 6, child: Container(width: 46, height: 30, decoration: BoxDecoration(color: Pa.b100, borderRadius: BorderRadius.circular(7)))),
                  Positioned(top: 8, left: 0, child: Container(width: 46, height: 30, decoration: BoxDecoration(
                      gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b900, Pa.b600, Pa.e500], stops: [0, .7, 1]),
                      borderRadius: BorderRadius.circular(7), boxShadow: const [BoxShadow(color: Color(0x80132A63), blurRadius: 10, spreadRadius: -4, offset: Offset(0, 4))]))),
                ])),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(d.s('home.wallet'), style: PaType.title.copyWith(color: Pa.ink)),
                  Text(cards.isEmpty ? d.s('home.walletEmpty')
                      : '${cards.length == 1 ? d.s('home.walletOne') : d.s('home.walletCards', {'n': cards.length})} · ${asMap(first!['partner'])['name']} ${cardBenefit(first)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
                ])),
                const SizedBox(width: 12),
                chevron,
              ]),
            ),
          )),
        ),
      ]),
    );
  }
}

class _CompletionCard extends ConsumerWidget {
  const _CompletionCard({required this.pct, required this.missing});
  final int pct;
  final List<(String, int)> missing;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    return PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: AnimatedNumberText(d.s('home.completion', {'pct': pct}), style: PaType.title)),
        PaLinkButton(d.s('home.completeCta'), link: true, onTap: () => context.go('/app/profile')),
      ]),
      const SizedBox(height: 10),
      PaFill(pct / 100),
      const SizedBox(height: 10),
      Text(pct < studentCompletionThreshold ? d.s('home.completionLocked', {'threshold': studentCompletionThreshold, 'pct': pct}) : d.s('home.completionBody'), style: PaType.sub),
      if (missing.isNotEmpty) ...[
        const SizedBox(height: 10),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final item in missing.take(4)) PaPressable(
            onTap: () => context.go('/app/profile'),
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
      ],
    ]));
  }
}

class _ForYou extends ConsumerStatefulWidget {
  const _ForYou({required this.today, required this.rewards, required this.seed, required this.userLevel});
  final List<Map<String, dynamic>>? today, rewards;
  final String seed;
  final int userLevel;
  @override
  ConsumerState<_ForYou> createState() => _ForYouState();
}

class _ForYouState extends ConsumerState<_ForYou> {
  String _filter = 'all';
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final now = bucharestDay();
    bool sameDay(dynamic v) => v != null && bucharestDay(DateTime.tryParse('$v') ?? DateTime(1970)) == now;
    final events = (widget.today ?? const []).map((item) {
      final closing = truthy(item['is_expiring_today']) || sameDay(item['deadline']);
      final starts = sameDay(item['event_start_date']);
      return (closing ? 'soon' : 'today', FeedCard(
        key: 'e${item['id']}', href: '/app/opportunities/${item['id']}', type: item['type']?.toString(), banner: item['banner_image']?.toString(),
        flag: closing ? d.s('home.flagClosing') : starts ? '${d.s('home.flagToday')}${item['event_time'] != null ? ' · ${item['event_time']}' : ''}' : d.s('home.flagNew'),
        flagTone: closing ? 'exp' : '',
        title: str(item['title']),
        sub: [item['organization_name'], item['location']].where((e) => e != null && '$e'.isNotEmpty).join(' · '),
      ));
    }).toList();
    final partners = dailyPicks(widget.rewards ?? const [], widget.seed, 4).map((r) => ('partner', FeedCard(
          key: 'r${r['id']}', href: '/app/partners/${asMap(r['partner'])['id']}', type: 'recrutare', banner: r['image_url']?.toString(),
          flag: r['my_percent'] != null ? regularPriceOf(r) != null ? d.s('home.flagPartnerPrice', {'p': shownBenefit(r)}) : d.s('home.flagPartner', {'n': shownPercent(r)}) : d.s('home.flagPartnerLocked', {'n': r['min_level'] ?? widget.userLevel + 1}),
          flagTone: 'par', title: str(r['title']), sub: d.s('home.partnerSub', {'cost': r['xp_cost'], 'partner': asMap(r['partner'])['name']}),
        ))).toList();
    final all = [...events.where((e) => e.$1 == 'soon'), ...events.where((e) => e.$1 == 'today'), ...partners];
    final cards = (_filter == 'all' ? all : all.where((c) => c.$1 == _filter)).map((e) => e.$2).toList();
    final filters = [('all', d.s('home.filterAll')), ('today', d.s('home.filterToday')), ('soon', d.s('home.filterSoon')), ('partner', d.s('home.filterPartners'))];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(d.s('home.forYou'), style: PaType.disp(24, tracking: -.02)),
      const SizedBox(height: 10),
      Bleed(child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: SlidingGroup(
          index: filters.indexWhere((f) => f.$1 == _filter),
          count: filters.length,
          tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: Pa.b100)),
          indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(10)),
          builder: (context, tab) => Row(mainAxisSize: MainAxisSize.min, children: [
            for (final (i, (id, label)) in filters.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              tab(i, Semantics(selected: _filter == id, child: PaPressable(
                onTap: () => setState(() => _filter = id),
                scale: .96, semanticLabel: label,
                child: Container(
                  height: 36, padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedDefaultTextStyle(
                      duration: Motion.of(context, Motion.fast),
                      style: PaType.text(13, weight: FontWeight.w600, color: _filter == id ? Colors.white : Pa.b800, height: 1),
                      child: Text(label),
                    ),
                  ]),
                ),
              ))),
            ],
          ]),
        ),
      )),
      const SizedBox(height: 10),
      if (widget.today == null && widget.rewards == null)
        const PaSkeleton(height: 190)
      else
        Bleed(child: DirectionalSwitcher(
          index: filters.indexWhere((f) => f.$1 == _filter),
          child: cards.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: PaCard(pad: true, textColor: Pa.ink, onTap: () => context.go('/app/opportunities'), child: Row(children: [Expanded(child: Text(d.s('home.forYouEmpty'), style: PaType.text(14, color: Pa.muted))), chevron])),
                )
              : PaFeedStrip(key: ValueKey(_filter), cards: cards),
        )),
    ]);
  }
}

/// `.chip.sq`: the square filter chip of the home (36 tall, radius 10, 13px).
class PaChipSq extends StatelessWidget {
  const PaChipSq(this.label, {super.key, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap, scale: .96, semanticLabel: label,
        child: Container(
          height: 36, padding: const EdgeInsets.symmetric(horizontal: 14), alignment: Alignment.center,
          decoration: BoxDecoration(color: selected ? null : Colors.white, gradient: selected ? Pa.chipGradient : null, borderRadius: BorderRadius.circular(10),
              border: Border.all(color: selected ? Colors.transparent : Pa.b100)),
          child: Text(label, style: PaType.text(13, weight: FontWeight.w600, color: selected ? Colors.white : Pa.b800, height: 1)),
        ),
      );
}

class _Activity extends ConsumerStatefulWidget {
  const _Activity({required this.apps, required this.invitations, this.teamInvites = const [], required this.memberships, required this.pendingTeams, required this.monthAttended,
      required this.monthTotal, required this.nextMeeting, required this.appsLocked, required this.appsFailed, required this.onRetryApps,
      required this.membershipsFailed, required this.onRetryMemberships});
  final List<Map<String, dynamic>>? apps, memberships;
  final List<Map<String, dynamic>> invitations, teamInvites, pendingTeams;
  final int monthAttended, monthTotal;
  final Map<String, dynamic>? nextMeeting;
  final bool appsLocked, appsFailed, membershipsFailed;
  final VoidCallback onRetryApps, onRetryMemberships;
  @override
  ConsumerState<_Activity> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<_Activity> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final l = d.locale;
    final rows = <(String, String, String, PaStTone, String, String, bool)>[]; // title, sub, href, tone, status, icon, em
    for (final m in widget.teamInvites.take(1)) {
      rows.add((str(m['org_name']), [d.s('home.teamInvite'), str(m['org_role']), str(m['department_name'])].where((e) => e.isNotEmpty).join(' · '),
          '/app/applications?tab=invitations', PaStTone.isNew, d.s('home.statusInvited'), 'team', false));
    }
    for (final inv in widget.invitations.take(1)) {
      rows.add((str(inv['opportunityTitle']), '${inv['orgName']}${inv['eventStartDate'] != null ? ' · ${fmtDate(inv['eventStartDate'], 'd MMM', l)}' : ''}',
          '/app/applications?tab=invitations', PaStTone.isNew, d.s('home.statusInvited'), 'mail', false));
    }
    for (final a in (widget.apps ?? const []).take(3)) {
      final status = str(a['status']);
      final (tone, k) = switch (status) { 'accepted' => (PaStTone.ok, 'statusAccepted'), 'interview' => (PaStTone.info, 'statusInterview'), _ => (PaStTone.info, 'statusPending') };
      final when = status == 'interview' && a['interviewScheduledAt'] != null
          ? '${d.t('studentApplications.interview')}${fmtDate(a['interviewScheduledAt'], 'EEE HH:mm', l)}'
          : a['eventStartDate'] != null ? fmtDate(a['eventStartDate'], 'd MMM', l) : d.s('home.appSubApplied', {'date': fmtDate(a['created_at'], 'd MMM', l)});
      final role = a['role'] == 'volunteer' ? d.s('home.volunteer') : null;
      rows.add((str(a['opportunityTitle']), [role, when].whereType<String>().join(' · '), '/app/applications', tone, d.s('home.$k'),
          a['opportunityType'] == 'recrutare' ? 'team' : 'calendar', status == 'accepted'));
    }
    final shown = rows.take(3).toList();
    final main = widget.memberships?.firstOrNull;
    final others = (widget.memberships?.length ?? 0) - 1 + widget.pendingTeams.length;

    Widget body;
    if (_tab == 0) {
      if (widget.apps == null && widget.appsFailed) {
        body = LoadError(message: d.s('home.appsLoadFailed'), onRetry: widget.onRetryApps);
      } else if (widget.apps == null && widget.invitations.isEmpty && widget.teamInvites.isEmpty) {
        body = const PaSkeleton(height: 150);
      } else if (widget.appsLocked && shown.isEmpty) {
        body = PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.s('shell.lockedHint', {'n': studentCompletionThreshold}), style: PaType.text(14, color: Pa.muted)),
          const SizedBox(height: 10),
          PaButton(d.s('shell.completeProfile'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => context.go('/app/profile')),
        ]));
      } else if (shown.isEmpty) {
        body = PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.s('home.appsEmpty'), style: PaType.text(14, color: Pa.muted)),
          const SizedBox(height: 10),
          PaButton(d.s('home.findEvents'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => context.go('/app/opportunities')),
        ]));
      } else {
        body = PaList(children: [
          for (final r in shown) PaRow(
            leading: PaIco(r.$6, tone: r.$7 ? PaIcoTone.em : PaIcoTone.blue),
            title: r.$1, sub: r.$2, chevron: false,
            trailing: PaStatus(r.$5, tone: r.$4),
            onTap: () => context.go(r.$3),
          ),
        ]);
      }
    } else {
      if (widget.memberships == null) {
        body = widget.membershipsFailed ? LoadError(message: d.s('home.volLoadFailed'), onRetry: widget.onRetryMemberships) : const PaSkeleton(height: 150);
      } else if (main == null) {
        body = PaCard(pad: true, child: Text(d.s('home.volEmpty'), style: PaType.text(14, color: Pa.muted)));
      } else {
        final nm = widget.nextMeeting;
        body = PaCard(
          padding: const EdgeInsets.all(14),
          textColor: Pa.ink,
          onTap: () => context.push('/app/parcurs'),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              PaAvatar(name: str(main['org_name']), size: 44, color: Pa.e700),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(str(main['org_name']), style: PaType.title),
                Text('${str(main['org_role']).isEmpty ? d.s('home.volunteer') : main['org_role']}${main['joined_at'] != null ? ' · ${d.s('home.volSince', {'date': fmtDate(main['joined_at'], 'd MMM', l)})}' : ''}', style: PaType.sub),
              ])),
              PaStatus(d.s('home.active'), tone: PaStTone.ok),
            ]),
            const SizedBox(height: 12),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (widget.monthTotal > 0) Padding(padding: const EdgeInsets.only(bottom: 6), child: Row(children: [
                    for (var i = 0; i < widget.monthTotal.clamp(0, 8); i++) Container(width: 18, height: 6, margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(color: i < widget.monthAttended ? Pa.e500 : Pa.b200, borderRadius: BorderRadius.circular(3))),
                  ])),
                  AnimatedNumberText(d.s('home.meetingsMonth', {'n': widget.monthAttended, 'total': widget.monthTotal}), style: PaType.text(13, weight: FontWeight.w700)),
                  Text(d.s('home.thisMonth'), style: PaType.hint),
                ]),
              )),
              const SizedBox(width: 8),
              Expanded(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
                child: nm?['meeting_day'] != null
                    ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${fmtDate(nm!['meeting_day'], 'EEEE', l)}${nm['event_time'] != null ? ', ${nm['event_time']}' : ''}', style: PaType.text(13, weight: FontWeight.w700, color: Pa.b700)),
                        Text('${d.s('home.nextMeeting')}${str(nm['location']).isNotEmpty ? ', ${nm['location']}' : ''}', style: PaType.hint),
                      ])
                    : Text(d.s('home.noMeeting'), style: PaType.hint),
              )),
            ]),
            if (others > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pa.line))),
                child: Row(children: [
                  Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle)),
                  const SizedBox(width: 8),
                  AnimatedNumberText(others == 1 ? d.s('home.moreOrg') : d.s('home.moreOrgs', {'n': others}), style: PaType.sub),
                ]),
              ),
            ],
          ]),
        );
      }
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(d.s('home.activity'), style: PaType.disp(24, tracking: -.02)),
      const SizedBox(height: 10),
      PaSegmented(counting: true, items: [d.s('home.appsTab', {'n': (widget.apps?.length ?? 0) + widget.invitations.length + widget.teamInvites.length}), d.s('home.volTab')], index: _tab, onChanged: (i) => setState(() => _tab = i)),
      const SizedBox(height: 10),
      DirectionalSwitcher(index: _tab, child: body),
    ]);
  }
}

/// `.pane`: content that slides in from the right when a switch changes it.
class PaPane extends StatelessWidget {
  const PaPane({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1), duration: Motion.of(context, const Duration(milliseconds: 380)), curve: Pa.ease,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(18 * (1 - v), 0), child: c)),
        child: child,
      );
}

class _MovingCard extends ConsumerWidget {
  const _MovingCard({required this.week, required this.month});
  final int week, month;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final max = [week, month, 1].reduce((a, b) => a > b ? a : b);
    return PaCard(
      pad: true,
      textColor: Pa.ink,
      onTap: () => context.go('/app/opportunities'),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(d.s('home.moving'), style: PaType.disp(22, tracking: -.02))), chevron]),
        for (final (label, n, color) in [(d.s('home.thisWeek'), week, Pa.b700), (d.s('home.lastMonth'), month, Pa.e700)]) ...[
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
            Expanded(child: Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.muted))),
            AnimatedNumberText('$n', style: PaType.disp(24, color: color, tracking: -.02)),
            // the space between <b> and the span is set in the card's 16px text
            Text(' ', style: PaType.text(16)),
            Text(d.s('home.posted'), style: PaType.sub),
          ]),
          const SizedBox(height: 8),
          PaFill(((n / max) * 100).round().clamp(4, 100) / 100),
        ],
      ]),
    );
  }
}

class _InviteCard extends ConsumerWidget {
  const _InviteCard({required this.reward, required this.bonus});
  final int reward, bonus;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
          gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(130), colors: [Colors.white, Colors.white, Pa.e50], stops: [0, .4, 1])),
      child: Row(children: [
        Container(width: 46, height: 46, decoration: BoxDecoration(color: Pa.e100, borderRadius: BorderRadius.circular(14)), child: const Center(child: PaIcon('gift', size: 20, color: Pa.e700))),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.s('home.invite'), style: PaType.title.copyWith(color: Pa.foreground)),
          Text(d.s('home.inviteSub', {'reward': reward, 'bonus': bonus}), style: PaType.sub),
        ])),
        const SizedBox(width: 12),
        PaButton(d.s('home.inviteCta'), onTap: () => context.push('/app/invite')),
      ]),
    );
  }
}

class _PresenceCard extends ConsumerWidget {
  const _PresenceCard({required this.data, required this.serverToday});
  final Map<String, dynamic> data;
  final String? serverToday;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final anchor = serverToday ?? bucharestDay();
    final base = DateTime.utc(int.parse(anchor.substring(0, 4)), int.parse(anchor.substring(5, 7)), int.parse(anchor.substring(8, 10)), 12);
    final cells = List.generate(35, (i) {
      final day = base.subtract(Duration(days: 34 - i));
      final k = '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
      final v = toInt(data[k]);
      return (k, v == 0 ? 0 : v < 2 ? 1 : v < 4 ? 2 : v < 7 ? 3 : 4);
    });
    final activeDays = cells.where((c) => c.$2 > 0).length;
    const colors = [Pa.b50, Pa.e100, Pa.e300, Pa.e500, Pa.e700];
    return PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: Text(d.s('home.presenceTitle'), style: PaType.disp(20, tracking: -.02))), PaStatus(d.s('home.presenceDays', {'n': activeDays}), tone: PaStTone.ok)]),
      const SizedBox(height: 14),
      GridView.count(
        crossAxisCount: 7, mainAxisSpacing: 6, crossAxisSpacing: 6, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final c in cells) PaPressable(
            onTap: () => _openDay(context, ref, c.$1, anchor), scale: .94,
            semanticLabel: d.s('home.presenceOpenDay', {'date': fmtDate(c.$1, 'EEEE, d MMMM', d.locale)}),
            child: Container(
              decoration: BoxDecoration(color: colors[c.$2], borderRadius: BorderRadius.circular(7),
                  border: c.$1 == anchor ? Border.all(color: Pa.b600, width: 2) : null),
            ),
          ),
        ],
      ),
    ]));
  }

  void _openDay(BuildContext context, WidgetRef ref, String day, String today) {
    final d = ref.read(dictProvider);
    final dateText = fmtDate(day, 'EEEE, d MMMM', d.locale);
    showPaSheet(context, title: day == today ? d.s('home.dayToday') : dateText, builder: (ctx) => _DaySheet(day: day, today: today, dateText: dateText));
  }
}

class _DaySheet extends ConsumerWidget {
  const _DaySheet({required this.day, required this.today, required this.dateText});
  final String day, today, dateText;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final l = d.locale;
    final k = key('/api/students/stats/presence/day', {'date': day});
    final v = ref.watch(swr(k));
    String? time(dynamic at) => at == null ? null : fmtDate(at, 'HH:mm', l);
    const icons = {'confirmed': 'checkCircle', 'meeting': 'team', 'interview': 'chat', 'applied': 'doc', 'badge': 'trophy'};
    const labels = {'confirmed': 'dayKindConfirmed', 'meeting': 'dayKindMeeting', 'interview': 'dayKindInterview', 'applied': 'dayKindApplied', 'badge': 'dayKindBadge'};
    const statusKey = {'pending': (PaStTone.info, 'statusPending'), 'accepted': (PaStTone.ok, 'statusAccepted'), 'interview': (PaStTone.warn, 'statusInterview'),
      'rejected': (PaStTone.off, 'statusRejected'), 'cancelled': (PaStTone.off, 'statusCancelled'), 'withdrawn': (PaStTone.off, 'statusWithdrawn')};
    final children = <Widget>[if (day == today) Transform.translate(offset: const Offset(0, -6), child: Text(dateText, style: PaType.sub))];
    if (v.hasError && !v.hasValue) {
      children.add(LoadError(message: d.s('home.dayLoadFailed'), onRetry: () => ref.invalidate(swr(k))));
    } else if (!v.hasValue) {
      children.addAll([for (var i = 0; i < 3; i++) const Padding(padding: EdgeInsets.only(bottom: 8), child: PaSkeleton(height: 56, radius: 16))]);
    } else {
      final s = asMap(v.value);
      final items = asList(s['items']);
      final pts = asList(s['pointEvents']);
      children.add(Wrap(spacing: 6, runSpacing: 6, children: [
        PaStatus(truthy(s['visited']) ? d.s('home.dayVisited') : d.s('home.dayNotVisited'), tone: truthy(s['visited']) ? PaStTone.ok : PaStTone.off),
        if (toInt(s['earned']) > 0) PaStatus(d.s('home.dayPoints', {'n': s['earned']}), tone: PaStTone.ok),
        if (toInt(s['spent']) > 0) PaStatus(d.s('home.daySpent', {'n': s['spent']}), tone: PaStTone.warn),
      ]));
      if (items.isEmpty && pts.isEmpty) {
        children.add(Padding(padding: const EdgeInsets.symmetric(vertical: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.s('home.dayEmpty'), style: PaType.title), const SizedBox(height: 4), Text(d.s('home.dayEmptyHint'), style: PaType.sub),
        ])));
      }
      Widget head(String t) => Padding(padding: const EdgeInsets.only(top: 6), child: Text(t.toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: Pa.muted, tracking: .72)));
      if (items.isNotEmpty) {
        children.add(head(d.s('home.dayActivities')));
        for (final item in items) {
          final kind = str(item['kind']);
          final st = kind == 'applied' && item['detail'] != null ? statusKey[item['detail']] : null;
          final role = kind == 'confirmed' && item['detail'] != null ? d.s('apps.roles.${item['detail']}') : null;
          final sub = [d.s('home.${labels[kind] ?? 'dayKindApplied'}'), item['org'], role, time(item['at'])].where((e) => e != null && '$e'.isNotEmpty).join(' · ');
          children.add(Bleed(child: PaRow(
            leading: PaIco(icons[kind] ?? 'doc', tone: kind == 'confirmed' || kind == 'badge' ? PaIcoTone.em : PaIcoTone.blue),
            title: str(item['title'], d.s('home.${labels[kind] ?? 'dayKindApplied'}')), sub: sub, titleMaxLines: 3, chevron: false,
            trailing: st == null ? null : PaStatus(d.s('apps.${st.$2}'), tone: st.$1),
          )));
        }
      }
      if (pts.isNotEmpty) {
        children.add(head(d.s('home.dayCredits')));
        for (final e in pts) {
          final amount = toInt(e['amount']);
          final title = asMap(e['title']);
          children.add(Bleed(child: PaRow(
            leading: PaIco(e['category'] == 'level' ? 'bolt' : amount > 0 ? 'plus' : 'wallet', tone: amount > 0 ? PaIcoTone.em : PaIcoTone.blue),
            title: str(d.isEn ? title['en'] : title['ro']), titleMaxLines: 3, chevron: false,
            sub: [e['context'], time(e['at'])].where((x) => x != null && '$x'.isNotEmpty).join(' · '),
            trailing: AnimatedNumberText(amount > 0 ? '+$amount' : '−${-amount}', style: PaType.disp(18, height: 1, color: amount > 0 ? Pa.e700 : Pa.a700, tracking: 0)),
          )));
        }
        children.add(Align(alignment: Alignment.centerLeft, child: PaLinkButton(d.s('home.dayCreditsHistory'), link: true, onTap: () { Navigator.of(context).pop(); context.push('/app/credits'); })));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]],
    ]);
  }
}
