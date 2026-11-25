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
import 'home.dart' show PaChipSq, PaPane;
import 'rewards.dart';
import 'student_common.dart';

// app/(student)/app/credits/page.tsx: balance, wallet, discounts, history, the season.

final _pointsKey = key('/api/students/points');
final _badgesKey = key('/api/students/badges');
final _presenceKey = key('/api/students/stats/presence', {'days': 35});
final _boardKey = key('/api/students/leaderboard');
String _historyKey(int page, String dir) => key('/api/students/points/history', {'page': page, 'direction': dir});

/// gamification.ts STREAK_BONUSES.
const _streakBonuses = [7, 30, 60, 90, 120];
const _pageSize = 8;

/// toLocaleString in ro-RO (groups from 10 000, with a dot) or en-GB (from 1 000, with a comma).
String fmtNumber(num v, String locale) {
  final n = v.round();
  final digits = n.abs().toString();
  final en = locale == 'en';
  if (digits.length < (en ? 4 : 5)) return n.toString();
  final b = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) b.write(en ? ',' : '.');
    b.write(digits[i]);
  }
  return '${n < 0 ? '-' : ''}$b';
}

class StudentCreditsScreen extends ConsumerStatefulWidget {
  const StudentCreditsScreen({super.key});
  @override
  ConsumerState<StudentCreditsScreen> createState() => _StudentCreditsScreenState();
}

class _StudentCreditsScreenState extends ConsumerState<StudentCreditsScreen> {
  String _tab = 'credits';
  String _historyDir = 'all';
  int _historyPage = 1;
  String _query = '';
  String _filter = 'all';
  String _sort = 'recommended';
  int _visible = _pageSize;
  String _boardTab = 'students';
  bool _earnOpen = false;
  final _search = TextEditingController();

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _refresh() async {
    for (final k in [rewardsKey, _boardKey, _pointsKey, _badgesKey, _presenceKey, _historyKey(_historyPage, _historyDir)]) {
      revalidate(ref, k);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final lang = d.isEn ? 'en' : 'ro';
    String c(String k, [Map<String, Object?> v = const {}]) => d.s('credits.$k', v);
    String s(String k, [Map<String, Object?> v = const {}]) => d.s('credits.season.$k', v);
    String n(num v) => fmtNumber(v, d.locale);
    final user = ref.watch(sessionProvider).user;
    final isVerified = isVerifiedStudent(ref);

    final points = toInt(asMap(ref.watch(swr(_pointsKey)).value)['points']);
    final badges = (asMap(ref.watch(swr(_badgesKey)).value)['badges'] as List?)?.map((e) => '$e').toList() ?? const <String>[];
    final streak = toInt(asMap(ref.watch(swr(_presenceKey)).value)['currentStreak']);
    final progress = levelProgress(points, badges);

    final rewardsV = ref.watch(swr(rewardsKey));
    final boardV = ref.watch(swr(_boardKey));
    final historyK = _historyKey(_historyPage, _historyDir);
    final historyV = ref.watch(swr(historyK));
    final rewardsData = asMap(rewardsV.value);
    final history = historyV.hasValue ? asMap(historyV.value) : null;
    final board = asMap(boardV.value);

    final list = asList(rewardsData['rewards']);
    final verified = truthy(rewardsData['verified']);
    final shown = filterRewards(list, query: _query, filter: _filter, sort: _sort, verified: verified);
    final level = rewardsData['level'] != null ? toInt(rewardsData['level']) : progress.level;
    final balance = history?['balance'] != null ? toInt(history!['balance']) : (points < 0 ? 0 : points);
    final nextBonus = _streakBonuses.where((x) => x > streak).firstOrNull;

    final season = board['season'] is Map ? asMap(board['season']) : null;
    final me = board['me'] is Map ? asMap(board['me']) : null;
    final daysLeft = season != null && !truthy(season['closed'])
        ? (((DateTime.tryParse(str(season['end_date']))?.millisecondsSinceEpoch ?? 0) - DateTime.now().millisecondsSinceEpoch) / 86400000).ceil().clamp(0, 1 << 30)
        : null;
    final myRank = me != null && me['role'] != 'organization' ? me['rank_position'] : null;
    final rows = asList(_boardTab == 'students' ? board['students'] : board['organizations']);

    void openDetail(Map<String, dynamic> r) => openRewardSheet(context, ref, reward: r, level: level, verified: verified);
    void act(Map<String, dynamic> r) => r['card'] != null ? openRewardPass(context, ref, r) : openDetail(r);

    Widget creditsTab() {
      final balanceCard = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
            gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(135), colors: [Colors.white, Pa.a50, Color(0xFFFFF4DC)], stops: [0, .45, 1])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PaMono(c('balance')),
              Text(n(balance), style: PaType.num(PaType.disp(60, height: 1, color: Pa.a700, tracking: -.02))),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(height: 24, padding: const EdgeInsets.symmetric(horizontal: 9), alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(colors: [Pa.b700, Pa.e500])),
                  child: Text(c('levelN', {'n': level}), style: PaType.text(12, weight: FontWeight.w700, color: Colors.white, height: 1))),
              if (myRank != null) ...[const SizedBox(height: 6), PaStatus(c('rankN', {'n': myRank}))],
            ]),
          ]),
          const SizedBox(height: 14),
          if (progress.next != null) ...[
            _Bar(progress.pct / 100, amber: true),
            const SizedBox(height: 14),
            Text(c('toNext', {'n': progress.remaining, 'level': progress.level + 1}), style: PaType.sub),
          ] else Text(c('maxLevel'), style: PaType.sub),
          if (history != null) ...[
            const SizedBox(height: 14),
            Row(children: [
              Expanded(child: _Kpi(value: '+${n(toInt(history['earned']))}', label: c('earned'), color: Pa.e700, bg: Pa.e50)),
              const SizedBox(width: 8),
              Expanded(child: _Kpi(value: '−${n(toInt(history['spent']))}', label: c('spent'), color: Pa.muted, bg: Pa.b50)),
            ]),
          ],
        ]),
      );

      final walletCount = list.where((r) => r['card'] != null).length;
      final wallet = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(c('wallet'), style: PaType.h3)), if (walletCount > 0) PaCount(walletCount)]),
        const SizedBox(height: 8),
        rewardsV.hasValue ? WalletCards(rewards: list, onOpen: (r) => openRewardPass(context, ref, r)) : const PaSkeleton(height: 150),
      ]);

      final streakCard = PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            const PaIco('fire', tone: PaIcoTone.amber, size: 52),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c('streak', {'n': streak}), style: PaType.title.copyWith(color: Pa.ink)),
              Text(nextBonus != null ? c('streakNext', {'n': nextBonus - streak, 'bonus': nextBonus}) : c('streakStart'), style: PaType.sub),
            ])),
          ]),
        ),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
        PaPressable(
          onTap: () => context.push('/app/credits/cum'), scale: .99,
          child: SizedBox(height: 46, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            const PaIcon('sparkle', size: 18, color: Pa.b800),
            const SizedBox(width: 8),
            Text(c('how'), style: PaType.text(14, weight: FontWeight.w600, color: Pa.b800, height: 1)),
            const SizedBox(width: 8),
            const PaIcon('chevron', size: 18, color: Pa.b800),
          ])),
        ),
      ]));

      final discounts = <Widget>[PaMono(c('discountsIn'))];
      if (list.length >= 4) {
        discounts.addAll([
          PaSearchField(hint: c('search'), controller: _search, onChanged: (v) => setState(() { _query = v; _visible = _pageSize; })),
          Bleed(child: SingleChildScrollView(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              for (final (id, label) in [('all', c('hAll')), ('mine', c('wallet'))]) ...[
                if (id != 'all') const SizedBox(width: 8),
                PaChipSq(label, selected: _filter == id, onTap: () => setState(() { _filter = id; _visible = _pageSize; })),
              ],
            ]),
          )),
          PaSegmented(mini: true, index: ['recommended', 'discount', 'price'].indexOf(_sort), onChanged: (i) => setState(() => _sort = ['recommended', 'discount', 'price'][i]),
              items: [d.t('rewardsPage.sortRecommended'), d.t('rewardsPage.sortDiscount'), d.t('rewardsPage.sortPrice')]),
        ]);
      }
      if (rewardsV.hasError && !rewardsV.hasValue) {
        discounts.add(LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, rewardsKey)));
      } else if (!rewardsV.hasValue) {
        discounts.add(const PaSkeleton(height: 220));
      } else if (list.isEmpty) {
        discounts.add(PaCard(pad: true, child: Text(c('noRewards'), style: PaType.sub.copyWith(fontSize: 14))));
      } else if (shown.isEmpty) {
        discounts.add(PaCard(pad: true, child: Row(children: [
          Expanded(child: Text(c('noResults'), style: PaType.sub)),
          const SizedBox(width: 10),
          PaButton(c('clear'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() { _query = ''; _search.clear(); _filter = 'all'; })),
        ])));
      } else {
        discounts.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, r) in shown.take(_visible).indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            PaRise(index: i % 4, child: RewardRow(reward: r, verified: verified, onDetails: () => openDetail(r), onAction: () => act(r))),
          ],
          if (shown.length > _visible) ...[const SizedBox(height: 8), PaButton(c('more'), kind: PaBtnKind.soft, onTap: () => setState(() => _visible += _pageSize))],
        ]));
      }
      if (rewardsV.hasValue && !verified) discounts.add(PaButton(c('verifyFirst'), onTap: () => openVerifyStudentSheet(context, ref)));

      final rules = asList(history?['rules']);
      Map<String, dynamic> loc(dynamic v) => asMap(v);
      String l10n(dynamic v) => str(loc(v)[lang]);
      final earnMore = PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaPressable(
          onTap: () => setState(() => _earnOpen = !_earnOpen), scale: 1,
          child: Row(children: [
            Expanded(child: Text(c('earnMore'), style: PaType.title.copyWith(color: Pa.ink))),
            AnimatedRotation(turns: _earnOpen ? .5 : 0, duration: const Duration(milliseconds: 250), child: const PaIcon('down', size: 20, color: Pa.b300)),
          ]),
        ),
        if (_earnOpen) ...[
          const SizedBox(height: 12),
          for (final rule in rules.where((r) => !truthy(r['completed']))) Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(l10n(rule['title']), style: PaType.title.copyWith(color: Pa.ink))),
                  if (rule['amounts'] is List && (rule['amounts'] as List).isNotEmpty)
                    PaStatus('+${(rule['amounts'] as List).map((x) => n(toInt(x))).join(' / ')}', tone: PaStTone.ok),
                ]),
                const SizedBox(height: 6),
                Text(l10n(rule['description']), style: PaType.sub),
                for (final link in asList(rule['related_links'])) PaLinkButton(l10n(link['label']), link: true, onTap: () => context.push(str(link['href']))),
                if (rule['action'] == 'referral' && user?.isVerifiedStudent != true) ...[const SizedBox(height: 6), Text(c('referralLocked'), style: PaType.hint)],
                if (rule['action'] == 'referral')
                  PaLinkButton(rule['action_label'] != null ? l10n(rule['action_label']) : c('open'), color: user?.isVerifiedStudent == true ? Pa.b700 : Pa.soft, link: user?.isVerifiedStudent == true,
                      onTap: user?.isVerifiedStudent == true ? () => context.push('/app/invite') : null)
                else if (rule['action'] == 'leaderboard')
                  PaLinkButton(rule['action_label'] != null ? l10n(rule['action_label']) : c('open'), onTap: () => setState(() => _tab = 'season'))
                else if (str(rule['href']).isNotEmpty)
                  PaLinkButton(rule['action_label'] != null ? l10n(rule['action_label']) : c('open'), link: true, onTap: () => context.push(str(rule['href']))),
              ]),
            ),
          ),
          if (rules.any((r) => truthy(r['completed'])))
            Text('${c('done')}: ${rules.where((r) => truthy(r['completed'])).map((r) => l10n(r['title'])).join(', ')}', style: PaType.hint),
        ],
      ]));

      final total = toInt(history?['total']);
      final ps = toInt(history?['page_size'], 1);
      final pages = (total / (ps < 1 ? 1 : ps)).ceil();
      final reconciled = truthy(history?['reconciled']);
      final historyItems = <Widget>[
        Text(c('history'), style: PaType.h3),
        PaSegmented(mini: true, index: ['all', 'earned', 'spent'].indexOf(_historyDir), items: [c('hAll'), c('hEarned'), c('hSpent')],
            onChanged: (i) => setState(() { _historyDir = ['all', 'earned', 'spent'][i]; _historyPage = 1; })),
        if (history != null && !reconciled) PaNote(c('notReconciled'), tone: PaNoteTone.amber),
      ];
      if (historyV.hasError && !historyV.hasValue) {
        historyItems.add(LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, historyK)));
      } else if (history == null) {
        historyItems.add(const PaSkeleton(height: 200));
      } else if (asList(history['entries']).isEmpty) {
        historyItems.add(PaCard(pad: true, child: Text(c('hEmpty'), style: PaType.sub)));
      } else {
        historyItems.add(PaList(children: [
          for (final e in asList(history['entries'])) Builder(builder: (_) {
            final amount = toInt(e['amount']);
            return Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PaIco(amount > 0 ? 'plus' : e['category'] == 'level' ? 'trophy' : 'gift', tone: amount > 0 ? PaIcoTone.em : PaIcoTone.blue),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(l10n(e['title']), style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
                  if (str(e['context']).isNotEmpty) Text(str(e['context']), style: PaType.sub),
                  Text('${fmtDate(e['created_at'], 'd MMM, HH:mm', d.locale)}${reconciled ? ' · ${c('hBalance', {'n': n(toInt(e['balance_after']))})}' : ''}', style: PaType.hint),
                ])),
                const SizedBox(width: 12),
                Text('${amount > 0 ? '+' : '−'}${n(amount.abs())}', style: PaType.num(PaType.text(15, weight: FontWeight.w700, color: amount > 0 ? Pa.e700 : Pa.muted))),
              ]),
            );
          }),
        ]));
      }
      if (history != null && total > ps) {
        historyItems.add(Row(children: [
          PaButton('', icon: 'back', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _historyPage <= 1 ? null : () => setState(() => _historyPage--)),
          Expanded(child: Text('$_historyPage / $pages', textAlign: TextAlign.center, style: PaType.num(PaType.hint))),
          PaButton('', icon: 'chevron', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _historyPage >= pages ? null : () => setState(() => _historyPage++)),
        ]));
      }
      if (history != null) {
        historyItems.add(Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c('levels'), style: PaType.title.copyWith(color: Pa.ink)),
            const SizedBox(height: 8),
            Text(c('levelsText'), style: PaType.sub),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final x in asList(history['level_costs'])) PaStatus(c('levelCost', {'n': x['level'], 'c': n(toInt(x['cost']))})),
            ]),
          ]),
        ));
      }

      Widget stack(List<Widget> items, [double gap = 8]) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < items.length; i++) ...[if (i > 0) SizedBox(height: gap), items[i]],
          ]);
      return stack([balanceCard, wallet, streakCard, stack(discounts), earnMore, stack(historyItems)], 14);
    }

    Widget seasonTab() {
      if (boardV.hasError && !boardV.hasValue) return LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, _boardKey));
      if (!boardV.hasValue) return const PaSkeleton(height: 320);
      if (season == null) {
        return PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(s('none'), style: PaType.title.copyWith(color: Pa.ink)),
          Text(s('noneHint'), style: PaType.sub),
        ]));
      }
      final head = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
            gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.tintBlue, Colors.white], stops: [0, .7])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(season['name']), style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
          const SizedBox(height: 10),
          Text(truthy(season['closed']) ? s('closed') : daysLeft == 0 ? s('endsToday') : s('ends', {'n': daysLeft ?? 0}), style: PaType.sub),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s('yourPlace'), style: PaType.hint),
              Text(myRank != null ? '#$myRank' : '–', style: PaType.num(PaType.disp(44, height: 1, color: Pa.b700, tracking: -.02))),
            ])),
            if (me != null) PaStatus(s('points', {'n': n(toInt(me['current_score']))}), tone: PaStTone.ok),
          ]),
          if (myRank == null) ...[const SizedBox(height: 10), Text(isVerified ? s('notRanked') : s('verifyToJoin'), style: PaType.hint)],
          if (!isVerified) ...[const SizedBox(height: 10), PaButton(c('verifyFirst'), size: PaBtnSize.sm, onTap: () => openVerifyStudentSheet(context, ref))],
        ]),
      );
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        head,
        const SizedBox(height: 14),
        PaSegmented(index: _boardTab == 'students' ? 0 : 1, items: [s('students'), s('orgs')], onChanged: (i) => setState(() => _boardTab = i == 0 ? 'students' : 'orgs')),
        const SizedBox(height: 14),
        if (rows.isEmpty) PaCard(pad: true, child: Text(s('empty'), style: PaType.sub))
        else PaPane(key: ValueKey(_boardTab), child: PaList(children: [
          for (final row in rows) Builder(builder: (_) {
            final mine = '${row['user_id']}' == '${user?.id}';
            final rank = toInt(row['rank_position']);
            return Container(
              color: mine ? Pa.b50 : null,
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(children: [
                SizedBox(width: 28, child: Text('$rank', style: PaType.num(PaType.text(15, weight: FontWeight.w700, color: rank <= 3 ? Pa.a700 : Pa.soft)))),
                const SizedBox(width: 12),
                PaAvatar(name: str(row['display_name'], '?'), size: 38),
                const SizedBox(width: 12),
                Expanded(child: Text('${str(row['display_name'])}${mine ? ' · ${s('you')}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.title.copyWith(color: Pa.ink))),
                const SizedBox(width: 12),
                Text(n(toInt(row['current_score'])), style: PaType.num(PaType.text(15, weight: FontWeight.w700, color: Pa.ink))),
              ]),
            );
          }),
        ])),
        const SizedBox(height: 14),
        Text(s('prize'), textAlign: TextAlign.center, style: PaType.hint),
      ]);
    }

    return PaPage(onRefresh: _refresh, children: [
      Row(children: [
        const PaBack(href: '/app/profile'),
        const SizedBox(width: 12),
        Expanded(child: Text(c('title'), style: PaType.stitle)),
      ]),
      PaSegmented(index: _tab == 'credits' ? 0 : 1, items: [c('tabCredits'), c('tabSeason')], onChanged: (i) => setState(() => _tab = i == 0 ? 'credits' : 'season')),
      PaPane(key: ValueKey(_tab), child: _tab == 'credits' ? creditsTab() : seasonTab()),
    ]);
  }
}

/// `.kpi` with the number and label from the left.
class _Kpi extends StatelessWidget {
  const _Kpi({required this.value, required this.label, required this.color, required this.bg});
  final String value, label;
  final Color color, bg;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value, style: PaType.num(PaType.disp(22, height: 1, color: color, tracking: 0))),
          const SizedBox(height: 3),
          Text(label, style: PaType.text(11.5, color: Pa.muted)),
        ]),
      );
}

/// `.bar` (8 tall, b100 track, blue-to-emerald) and `.bar.am` (amber).
class _Bar extends StatelessWidget {
  const _Bar(this.value, {this.amber = false});
  final double value;
  final bool amber;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 8, color: amber ? const Color(0xFFFEF0C7) : Pa.b100,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: value.clamp(0, 1)),
            duration: const Duration(milliseconds: 1100), curve: Pa.ease,
            builder: (_, x, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: x,
                child: Container(decoration: BoxDecoration(borderRadius: BorderRadius.circular(999),
                    color: amber ? Pa.a500 : null, gradient: amber ? null : Pa.fillGradient))),
          ),
        ),
      );
}

// ── /app/credits/cum ────────────────────────────────────────────────────────

final _referralKey = key('/api/students/referral');

/// "How you collect credits" as stories (Student-Stories): five slides, tap the sides to move.
class CreditStoriesScreen extends ConsumerStatefulWidget {
  const CreditStoriesScreen({super.key});
  @override
  ConsumerState<CreditStoriesScreen> createState() => _CreditStoriesScreenState();
}

class _CreditStoriesScreenState extends ConsumerState<CreditStoriesScreen> with SingleTickerProviderStateMixin {
  static const _circles = [560.0, 400.0, 290.0, 200.0, 140.0, 90.0];
  static const _tones = [CoverToneRef.blue, CoverToneRef.em, CoverToneRef.amber, CoverToneRef.deep, CoverToneRef.sky];
  int _index = 0;
  bool _paused = false;
  late final AnimationController _bar = AnimationController(vsync: this, duration: const Duration(seconds: 5), animationBehavior: AnimationBehavior.preserve)
    ..addStatusListener((s) { if (s == AnimationStatus.completed) _advance(); });

  int get _last => ref.read(dictProvider).sNode('stories.slides') is List ? (ref.read(dictProvider).sNode('stories.slides') as List).length - 1 : 0;

  @override
  void initState() {
    super.initState();
    _bar.forward();
  }

  @override
  void dispose() { _bar.dispose(); super.dispose(); }

  void _advance() {
    if (_index < _last) _go(_index + 1);
  }

  void _go(int i) {
    setState(() => _index = i);
    _bar.reset();
    if (i < _last) {
      if (!_paused) _bar.forward();
    } else {
      _bar.value = 1;
    }
  }

  void _pause(bool p) {
    setState(() => _paused = p);
    if (p) {
      _bar.stop();
    } else if (_index < _last) {
      _bar.forward();
    }
  }

  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/app/credits');
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String st(String k) => d.s('stories.$k');
    final slides = (d.sNode('stories.slides') as List?)?.map(asMap).toList() ?? const <Map<String, dynamic>>[];
    if (slides.isEmpty) return const SizedBox();
    final stats = asMap(asMap(ref.watch(swr(_referralKey)).value)['stats']);
    final values = {'reward': stats['rewardPerReferral'] ?? 10, 'bonus': stats['refereeBonus'] ?? 15, 'max': stats['maxInvites'] ?? 5, 'days': stats['windowDays'] ?? 30};
    final last = slides.length - 1;
    final slide = slides[_index.clamp(0, last)];
    final tone = _tones[_index % 5].tone;
    void next() => _go(_index < last ? _index + 1 : 0);
    final mq = MediaQuery.of(context);
    final wide = mq.size.width >= 768;

    final story = LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      return Container(
        constraints: BoxConstraints(minHeight: wide ? 640 : mq.size.height),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(wide ? 28 : 0),
          gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(160), colors: [tone.from, tone.to]),
        ),
        child: Listener(
          onPointerDown: (_) => _pause(true),
          onPointerUp: (_) => _pause(false),
          onPointerCancel: (_) => _pause(false),
          child: Stack(children: [
            for (final (i, size) in _circles.indexed) AnimatedPositioned(
              duration: const Duration(milliseconds: 600), curve: Pa.ease,
              left: w * .65 - size / 2, top: 120 + (_index % 2) * 50 + (560 - size) / 2, width: size, height: size,
              child: AnimatedContainer(duration: const Duration(milliseconds: 600), decoration: BoxDecoration(shape: BoxShape.circle,
                  color: [tone.c1, tone.c2, tone.c3, tone.c4][i % 4],
                  // .storyring: box-shadow -10px 14px 0 rgba(16,40,120,.10)
                  boxShadow: const [BoxShadow(color: Color(0x1A102878), offset: Offset(-10, 14))])),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: (wide ? 640 : mq.size.height) - 44),
                child: IntrinsicHeight(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    for (var i = 0; i < slides.length; i++) ...[
                      if (i > 0) const SizedBox(width: 5),
                      Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(2), child: Container(
                        height: 4, color: i < _index ? Pa.b700 : const Color(0x2E132A63),
                        child: i == _index ? AnimatedBuilder(animation: _bar, builder: (_, _) => FractionallySizedBox(alignment: Alignment.centerLeft,
                            widthFactor: MediaQuery.of(context).disableAnimations ? 1 : _bar.value, child: const ColoredBox(color: Pa.b700))) : null,
                      ))),
                    ],
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    // p.mono inside .story takes `.story p` (17px, line 1.5) with the mono face and b800
                    Expanded(child: Text.rich(TextSpan(style: PaType.monoLabel(size: 17, color: Pa.b800, weight: FontWeight.w500), children: [
                      TextSpan(text: '${st('title').toUpperCase()} · '),
                      TextSpan(text: '${_index + 1}/${slides.length}', style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
                    ]))),
                    PaIconButton('close', label: st('close'), onTap: _close),
                  ]),
                  const Spacer(),
                  PaPane(key: ValueKey(_index), child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(Dict.interpolate(str(slide['big']), values), style: PaType.disp(84, height: 1, tracking: -.04)),
                      const SizedBox(height: 14),
                      Text(str(slide['title']), style: PaType.disp(34, height: 1)),
                      const SizedBox(height: 14),
                      Text(Dict.interpolate(str(slide['text']), values), style: PaType.text(17, height: 1.5, color: Pa.ink)),
                    ]),
                  )),
                  const SizedBox(height: 24),
                  Row(children: [
                    PaButton('', icon: 'back', kind: PaBtnKind.ghost, onTap: _index == 0 ? null : () => _go(_index - 1)),
                    const SizedBox(width: 10),
                    Expanded(child: PaButton(_index < last ? st('next') : (d.isEn ? 'Start again' : 'De la început'), size: PaBtnSize.lg, block: true, onTap: next)),
                  ]),
                ])),
              ),
            ),
            // .tap: the left and right 40% between the bars and the buttons
            Positioned(left: 0, top: 60, bottom: 110, width: w * .4, child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: () => _go((_index - 1).clamp(0, last)))),
            Positioned(right: 0, top: 60, bottom: 110, width: w * .4, child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: next)),
          ]),
        ),
      );
    });

    return PaPage(padding: wide ? null : EdgeInsets.zero, gap: 0, children: [story]);
  }
}

/// The five tones the stories cycle through (StudentCover TONES).
enum CoverToneRef {
  blue(CoverTone.blue), em(CoverTone.em), amber(CoverTone.amber), deep(CoverTone.deep), sky(CoverTone.sky);
  const CoverToneRef(this.tone);
  final CoverTone tone;
}
