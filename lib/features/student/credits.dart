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
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'home.dart' show PaPane;
import 'map_logic.dart';
import 'rewards.dart';
import 'student_common.dart';
import '../../core/ui/motion.dart';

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
  /// `?tab=season` opens the leaderboard (the "earn more" page links its leaderboard step there).
  const StudentCreditsScreen({super.key, this.tab, this.fragment});
  final String? tab;
  /// `#wallet` (the home's wallet link, credits/page.tsx:121): scrolls to the wallet once it is painted.
  final String? fragment;
  @override
  ConsumerState<StudentCreditsScreen> createState() => _StudentCreditsScreenState();
}

class _StudentCreditsScreenState extends ConsumerState<StudentCreditsScreen> {
  // Wallet, discounts, history and the season: one section at a time.
  late String _tab = widget.tab == 'season' ? 'season' : 'wallet';
  String _historyDir = 'all';
  int _historyPage = 1;
  String _query = '';
  String _filter = 'all';
  String _sort = 'recommended';
  int _visible = _pageSize;
  String _boardTab = 'students';
  final _search = TextEditingController();
  final _walletKey = GlobalKey();
  late bool _scrollToWallet = widget.fragment == 'wallet';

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

    (Widget, Widget) creditsSections() {
      final balanceCard = Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
            gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(135), colors: [Colors.white, Pa.a50, Color(0xFFFFF4DC)], stops: [0, .45, 1])),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PaMono(c('balance')),
              AnimatedNumberText(n(balance), style: PaType.disp(60, height: 1, color: Pa.a700, tracking: -.02)),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              Container(height: 24, padding: const EdgeInsets.symmetric(horizontal: 9), alignment: Alignment.center,
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), gradient: const LinearGradient(colors: [Pa.b700, Pa.e500])),
                  child: AnimatedNumberText(c('levelN', {'n': level}), style: PaType.text(12, weight: FontWeight.w700, color: Colors.white, height: 1))),
              if (myRank != null) ...[const SizedBox(height: 6), PaStatus(c('rankN', {'n': myRank}), counting: true)],
            ]),
          ]),
          const SizedBox(height: 14),
          if (progress.next != null) ...[
            _Bar(progress.pct / 100, amber: true),
            const SizedBox(height: 14),
            AnimatedNumberText(c('toNext', {'n': progress.remaining, 'level': progress.level + 1}), style: PaType.sub),
          ] else Text(c('maxLevel'), style: PaType.sub),
          ExpandableSection(open: history != null, child: history == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 14), child:
            Row(children: [
              for (final (i, (label, value, color)) in [(c('earned'), '+${n(toInt(history['earned']))}', Pa.e700), (c('spent'), '−${n(toInt(history['spent']))}', Pa.ink)].indexed) ...[
                if (i > 0) const SizedBox(width: 10),
                Expanded(child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .8), borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    AnimatedNumberText(value, style: PaType.disp(24, height: 1.1, color: color)),
                    Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.hint),
                  ]),
                )),
              ],
            ]),
          )),
        ]),
      );

      // The two things people come for: how to earn more and how it works (`.grid2`, gap 10).
      final openRules = asList(history?['rules']).where((r) => !truthy(r['completed'])).length;
      final shortcuts = Row(children: [
        // Narrow side padding: on a 390px phone the site's labels run into the CSS padding instead of being cut.
        Expanded(child: PaButton(c('earnShort'), icon: 'plus', block: true, padX: 2, onTap: () => context.push('/app/credits/castiga'),
            trailing: openRules > 0 ? PaCount(openRules) : null)),
        const SizedBox(width: 10),
        Expanded(child: PaButton(c('howShort'), icon: 'sparkle', kind: PaBtnKind.soft, block: true, padX: 2, onTap: () => context.push('/app/credits/cum'))),
      ]);

      final walletCount = list.where((r) => r['card'] != null).length;
      if (_scrollToWallet && walletCount > 0) {
        _scrollToWallet = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _walletKey.currentContext;
          if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
        });
      }
      final wallet = Column(key: _walletKey, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [Expanded(child: Text(c('wallet'), style: PaType.h3)), PaCount(walletCount)]),
        const SizedBox(height: 8),
        WalletCards(rewards: list, onOpen: (r) => openRewardPass(context, ref, r)),
        if (walletCount == 0 && list.isNotEmpty) ...[
          const SizedBox(height: 8),
          PaButton(d.isEn ? 'See the discounts' : 'Vezi reducerile', icon: 'gift', kind: PaBtnKind.soft, block: true, onTap: () => setState(() => _tab = 'rewards')),
        ],
      ]);

      final streakCard = PaCard(child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          const PaIco('fire', tone: PaIcoTone.amber),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedNumberText(c('streak', {'n': streak}), style: PaType.title.copyWith(color: Pa.ink)),
            AnimatedNumberText(nextBonus != null ? c('streakNext', {'n': nextBonus - streak, 'bonus': nextBonus}) : c('streakStart'), style: PaType.sub),
          ])),
        ]),
      ));

      final discounts = <Widget>[
        Row(children: [
          Expanded(child: PaMono(c('discountsIn'))),
          PaButton(d.s('map.title'), icon: 'map', kind: PaBtnKind.soft, size: PaBtnSize.sm,
              onTap: () => context.push(buildMapRoute(layer: 'partners', from: 'credits'))),
        ]),
      ];
      if (list.length >= 4) {
        discounts.addAll([
          PaSearchField(hint: c('search'), controller: _search, onChanged: (v) => setState(() { _query = v; _visible = _pageSize; })),
          Bleed(child: SingleChildScrollView(
            scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 16),
            child: () {
              final opts = [('all', c('hAll')), ('mine', c('wallet'))];
              return SlidingGroup(
                index: opts.indexWhere((o) => o.$1 == _filter),
                count: opts.length,
                tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: Pa.b100)),
                indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(10)),
                builder: (context, tab) => Row(mainAxisSize: MainAxisSize.min, children: [
                  for (final (i, (id, label)) in opts.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    tab(i, Semantics(selected: _filter == id, child: PaPressable(
                      onTap: () => setState(() { _filter = id; _visible = _pageSize; }),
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
              );
            }(),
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
        final page = shown.take(_visible).toList();
        discounts.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // A new sort or filter moves the rows from where they were (micro-ui rule 10).
          AnimatedReorderList<Map<String, dynamic>>(items: page, keyOf: (r) => '${r['id']}', spacing: 8,
              itemBuilder: (context, r) => PaRise(index: page.indexOf(r).clamp(0, 1000) % 4, child: RewardRow(reward: r, verified: verified, onDetails: () => openDetail(r), onAction: () => act(r)))),
          if (shown.length > _visible) ...[const SizedBox(height: 8), PaButton(c('more'), kind: PaBtnKind.soft, onTap: () => setState(() => _visible += _pageSize))],
        ]));
      }
      if (rewardsV.hasValue && !verified) discounts.add(PaButton(c('verifyFirst'), onTap: () => openVerifyStudentSheet(context, ref)));

      final total = toInt(history?['total']);
      final ps = toInt(history?['page_size'], 1);
      final pages = (total / (ps < 1 ? 1 : ps)).ceil();
      final reconciled = truthy(history?['reconciled']);
      String l10n(dynamic v) => str(asMap(v)[lang]);
      final historyBody = <Widget>[
        PaSegmented(mini: true, index: ['all', 'earned', 'spent'].indexOf(_historyDir), items: [c('hAll'), c('hEarned'), c('hSpent')],
            onChanged: (i) => setState(() { _historyDir = ['all', 'earned', 'spent'][i]; _historyPage = 1; })),
        if (history != null && !reconciled) PaNote(c('notReconciled'), tone: PaNoteTone.amber),
      ];
      final head = historyBody.length;
      if (historyV.hasError && !historyV.hasValue) {
        historyBody.add(LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, historyK)));
      } else if (history == null) {
        historyBody.add(const PaSkeleton(height: 200));
      } else if (asList(history['entries']).isEmpty) {
        historyBody.add(PaCard(pad: true, child: Text(c('hEmpty'), style: PaType.sub)));
      } else {
        historyBody.add(PaList(children: [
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
                AnimatedNumberText('${amount > 0 ? '+' : '−'}${n(amount.abs())}', style: PaType.text(15, weight: FontWeight.w700, color: amount > 0 ? Pa.e700 : Pa.muted)),
              ]),
            );
          }),
        ]));
      }
      if (history != null && total > ps) {
        historyBody.add(Row(children: [
          PaButton('', icon: 'back', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _historyPage <= 1 ? null : () => setState(() => _historyPage--)),
          Expanded(child: AnimatedNumberText('$_historyPage / $pages', textAlign: TextAlign.center, style: PaType.num(PaType.hint))),
          PaButton('', icon: 'chevron', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _historyPage >= pages ? null : () => setState(() => _historyPage++)),
        ]));
      }
      Widget stack(List<Widget> items, [double gap = 8]) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < items.length; i++) ...[if (i > 0) SizedBox(height: gap), items[i]],
          ]);
      // Another filter or page slides in from the side it lies on (rule 9).
      final entries = DirectionalSwitcher(index: ['all', 'earned', 'spent'].indexOf(_historyDir) * 100000 + _historyPage, child: stack(historyBody.sublist(head)));
      final levels = history == null ? null : Container(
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
      );

      return (stack([balanceCard, shortcuts], 10), switch (_tab) {
        'rewards' => stack(discounts),
        'history' => stack([...historyBody.take(head), entries]),
        _ => stack([wallet, streakCard, ?levels], 14),
      });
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
          AnimatedNumberText(truthy(season['closed']) ? s('closed') : daysLeft == 0 ? s('endsToday') : s('ends', {'n': daysLeft ?? 0}), style: PaType.sub),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s('yourPlace'), style: PaType.hint),
              AnimatedNumberText(myRank != null ? '#$myRank' : '–', style: PaType.disp(44, height: 1, color: Pa.b700, tracking: -.02)),
            ])),
            if (me != null) PaStatus(s('points', {'n': n(toInt(me['current_score']))}), tone: PaStTone.ok, counting: true),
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
        DirectionalSwitcher(
          index: _boardTab == 'students' ? 0 : 1,
          child: rows.isEmpty
              ? PaCard(pad: true, child: Text(s('empty'), style: PaType.sub))
              : PaList(children: [
                  AnimatedReorderList<Map<String, dynamic>>(items: rows, keyOf: (row) => '${row['user_id']}', separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)), itemBuilder: (context, row) => Builder(builder: (_) {
                    final mine = '${row['user_id']}' == '${user?.id}';
                    final rank = toInt(row['rank_position']);
                    return Container(
                      color: mine ? Pa.b50 : null,
                      constraints: const BoxConstraints(minHeight: 60),
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Row(children: [
                        SizedBox(width: 28, child: AnimatedNumberText('$rank', style: PaType.text(15, weight: FontWeight.w700, color: rank <= 3 ? Pa.a700 : Pa.soft))),
                        const SizedBox(width: 12),
                        PaAvatar(name: str(row['display_name'], '?'), size: 38),
                        const SizedBox(width: 12),
                        Expanded(child: Text('${str(row['display_name'])}${mine ? ' · ${s('you')}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.title.copyWith(color: Pa.ink))),
                        const SizedBox(width: 12),
                        AnimatedNumberText(n(toInt(row['current_score'])), style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink)),
                      ]),
                    );
                  })),
                ]),
        ),
        const SizedBox(height: 14),
        Text(s('prize'), textAlign: TextAlign.center, style: PaType.hint),
      ]);
    }

    const tabs = ['wallet', 'rewards', 'history', 'season'];
    final index = tabs.indexOf(_tab);
    final sections = _tab == 'season' ? null : creditsSections();
    return PaPage(onRefresh: _refresh, children: [
      Row(children: [
        const PaBack(href: '/app/profile'),
        const SizedBox(width: 12),
        Expanded(child: Text(c('title'), style: PaType.stitle)),
      ]),
      if (sections != null) sections.$1,
      PaSegmented(mini: true, index: index, items: [c('wallet'), d.isEn ? 'Discounts' : 'Reduceri', d.isEn ? 'History' : 'Istoric', c('tabSeason')],
          onChanged: (i) => setState(() => _tab = tabs[i])),
      DirectionalSwitcher(index: index, child: KeyedSubtree(key: ValueKey(_tab), child: sections?.$2 ?? seasonTab())),
    ]);
  }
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
            duration: Motion.of(context, const Duration(milliseconds: 1100)), curve: Pa.ease,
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
    // On a phone the story fills what is left between the header and the floating tab bar, so its buttons stay reachable.
    // It has the whole screen on a phone, so only the status bar and the gesture area are kept free.
    final safe = wide ? EdgeInsets.zero : mq.padding;

    Widget story(double height) => LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      return Container(
        constraints: BoxConstraints(minHeight: height),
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
              duration: Motion.of(context, const Duration(milliseconds: 600)), curve: Pa.ease,
              left: w * .65 - size / 2, top: 120 + (_index % 2) * 50 + (560 - size) / 2, width: size, height: size,
              child: AnimatedContainer(duration: Motion.of(context, const Duration(milliseconds: 600)), decoration: BoxDecoration(shape: BoxShape.circle,
                  color: [tone.c1, tone.c2, tone.c3, tone.c4][i % 4],
                  // .storyring: box-shadow -10px 14px 0 rgba(16,40,120,.10)
                  boxShadow: const [BoxShadow(color: Color(0x1A102878), offset: Offset(-10, 14))])),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 16 + safe.top, 20, 28 + safe.bottom),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: height - 44 - safe.vertical),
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
                      WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic,
                          child: AnimatedNumberText('${_index + 1}/${slides.length}', style: PaType.monoLabel(size: 17, color: Pa.b800, weight: FontWeight.w500))),
                    ]))),
                    PaIconButton('close', label: st('close'), onTap: _close),
                  ]),
                  const Spacer(),
                  DirectionalSwitcher(index: _index, child: Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AnimatedNumberText(Dict.interpolate(str(slide['big']), values), style: PaType.disp(84, height: 1, tracking: -.04)),
                      const SizedBox(height: 14),
                      Text(str(slide['title']), style: PaType.disp(34, height: 1)),
                      const SizedBox(height: 14),
                      Text(Dict.interpolate(str(slide['text']), values), style: PaType.text(17, height: 1.5, color: Pa.ink)),
                    ]),
                  )),
                  const SizedBox(height: 24),
                  Row(children: [
                    SizedBox(width: 60, child: PaButton('', icon: 'back', kind: PaBtnKind.ghost, padX: 16, onTap: _index == 0 ? null : () => _go(_index - 1))),
                    const SizedBox(width: 10),
                    Expanded(child: PaButton(_index < last ? st('next') : (d.isEn ? 'Start again' : 'De la început'), size: PaBtnSize.lg, block: true, onTap: next)),
                  ]),
                ])),
              ),
            ),
            // .tap: the left and right 40% between the bars and the buttons
            Positioned(left: 0, top: 60 + safe.top, bottom: 110 + safe.bottom, width: w * .4, child: PressScale(child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: () => _go((_index - 1).clamp(0, last))))),
            Positioned(right: 0, top: 60 + safe.top, bottom: 110 + safe.bottom, width: w * .4, child: PressScale(child: GestureDetector(behavior: HitTestBehavior.translucent, onTap: next))),
          ]),
        ),
      );
    });

    return Material(
      color: wide ? Pa.ground : tone.from,
      child: LayoutBuilder(builder: (_, area) {
        if (wide) return Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: story(640))));
        return SingleChildScrollView(child: story(area.maxHeight < 560 ? 560 : area.maxHeight));
      }),
    );
  }
}

/// The five tones the stories cycle through (StudentCover TONES).
enum CoverToneRef {
  blue(CoverTone.blue), em(CoverTone.em), amber(CoverTone.amber), deep(CoverTone.deep), sky(CoverTone.sky);
  const CoverToneRef(this.tone);
  final CoverTone tone;
}

/// app/(student)/app/credits/castiga/page.tsx: "earn more credits", the ways still open and what each brings.
class EarnCreditsScreen extends ConsumerWidget {
  const EarnCreditsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final lang = d.isEn ? 'en' : 'ro';
    String c(String k, [Map<String, Object?> v = const {}]) => d.s('credits.$k', v);
    String n(num v) => fmtNumber(v, d.locale);
    String l10n(dynamic v) => str(asMap(v)[lang]);
    final user = ref.watch(sessionProvider).user;
    final verified = user?.isVerifiedStudent == true;
    // The wallet's first history page: coming from there it is already loaded.
    final k = _historyKey(1, 'all');
    final historyV = ref.watch(swr(k));
    final rules = asList(asMap(historyV.value)['rules']);
    final open = rules.where((r) => !truthy(r['completed'])).toList();
    final done = rules.where((r) => truthy(r['completed'])).toList();
    String label(Map<String, dynamic> rule) => rule['action_label'] != null ? l10n(rule['action_label']) : c('open');

    Widget card(Map<String, dynamic> rule) {
      final amounts = asList(rule['amounts']);
      final action = rule['action'];
      return PaCard(pad: true, textColor: Pa.ink, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(l10n(rule['title']), style: PaType.title.copyWith(color: Pa.ink))),
          if (amounts.isNotEmpty) PaStatus('+${amounts.map((x) => n(toInt(x))).join(' / ')}', tone: PaStTone.ok),
        ]),
        const SizedBox(height: 6),
        Text(l10n(rule['description']), style: PaType.sub),
        for (final link in asList(rule['related_links'])) ...[const SizedBox(height: 6), Align(alignment: Alignment.centerLeft, child: PaLinkButton(l10n(link['label']), link: true, onTap: () => context.push(str(link['href']))))],
        if (action == 'referral' && !verified) ...[const SizedBox(height: 6), Text(c('referralLocked'), style: PaType.hint)],
        if (action == 'referral' || action == 'leaderboard' || str(rule['href']).isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(alignment: Alignment.centerLeft, child: action == 'referral'
              ? PaLinkButton(label(rule), link: verified, color: verified ? Pa.b700 : Pa.soft, onTap: verified ? () => context.push('/app/invite') : null)
              : PaLinkButton(label(rule), link: true, onTap: () => context.push(action == 'leaderboard' ? '/app/credits?tab=season' : str(rule['href'])))),
        ],
      ]));
    }

    final body = <Widget>[];
    if (historyV.hasError && !historyV.hasValue) {
      body.add(LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, k)));
    } else if (!historyV.hasValue) {
      body.add(const PaSkeleton(height: 240));
    } else {
      if (open.isEmpty) body.add(PaCard(pad: true, child: Text(c('earnAllDone'), style: PaType.sub)));
      for (final rule in open) {
        body.add(card(asMap(rule)));
      }
      if (done.isNotEmpty) body.add(Text('${c('done')}: ${done.map((r) => l10n(r['title'])).join(', ')}', style: PaType.hint));
    }
    return PaPage(narrow: true, onRefresh: () async => revalidate(ref, k), children: [
      Row(children: [
        const PaBack(href: '/app/credits'),
        const SizedBox(width: 12),
        Expanded(child: Text(c('earnMore'), style: PaType.stitle)),
      ]),
      PaPane(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < body.length; i++) ...[if (i > 0) const SizedBox(height: 8), body[i]],
      ])),
    ]);
  }
}
