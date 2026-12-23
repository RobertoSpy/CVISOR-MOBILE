import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/ui/web_qr.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../common/reward_benefit.dart';
import 'student_common.dart' hide shownPercent;
import '../../core/ui/motion.dart';

// features/student/credits/RewardParts.tsx, RewardPassSheet.tsx, features/rewards/rewardFilters.ts
// and app/(student)/app/partners/[id]/page.tsx.

final rewardsKey = key('/api/rewards');

const _cardTones = [
  LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b900, Pa.b600, Pa.e500], stops: [0, .7, 1]),
  LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.e800, Pa.e500]),
  LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b700, Pa.b400]),
];

bool _isReady(Map<String, dynamic> r) => r['card'] != null && !truthy(r['limit_reached']) && r['my_percent'] != null;
bool _isBuyable(Map<String, dynamic> r, bool verified) =>
    verified && truthy(r['on_sale']) && r['card'] == null && r['my_percent'] != null && toInt(r['xp_missing']) == 0;

/// rewardFilters.filterRewards.
List<Map<String, dynamic>> filterRewards(List<Map<String, dynamic>> rewards, {required String query, required String filter, required String sort, required bool verified}) {
  final words = query.trim().toLowerCase().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  bool matches(Map<String, dynamic> r) {
    if (words.isEmpty) return true;
    final p = asMap(r['partner']);
    final hay = '${r['title']} ${p['name']} ${r['description'] ?? ''} ${p['address'] ?? ''}'.toLowerCase();
    return words.every(hay.contains);
  }
  final list = rewards.where((r) => matches(r) && (filter == 'all'
      || (filter == 'ready' && _isReady(r))
      || (filter == 'buyable' && _isBuyable(r, verified))
      || (filter == 'mine' && r['card'] != null))).toList();
  if (sort == 'discount') return list..sort((a, b) => shownPercent(b).compareTo(shownPercent(a)));
  if (sort == 'price') return list..sort((a, b) => toInt(a['xp_cost']).compareTo(toInt(b['xp_cost'])));
  return list;
}

/// rewardAction: what the button of a reward says and does (open the held card, buy one, or why neither).
({String label, String kind}) rewardAction(Dict d, Map<String, dynamic> r, bool verified) {
  String c(String k, [Map<String, Object?> v = const {}]) => d.s('credits.$k', v);
  final minLevel = r['min_level'] ?? 2;
  if (!verified) return (label: c('verifyFirst'), kind: 'none');
  if (r['my_percent'] == null) return (label: c('locked', {'n': minLevel}), kind: 'none');
  if (r['card'] != null && truthy(r['limit_reached'])) return (label: c('usedToday'), kind: 'none');
  if (r['card'] != null) return (label: c('openTheCard'), kind: 'open');
  if (!truthy(r['on_sale'])) return (label: c('locked', {'n': minLevel}), kind: 'none');
  if (toInt(r['xp_missing']) > 0) return (label: c('missing', {'n': r['xp_missing']}), kind: 'none');
  return (label: toInt(r['xp_cost']) > 0 ? c('buyWith', {'n': r['xp_cost']}) : c('buyFree'), kind: 'buy');
}

/// useBuyReward: buys a reward card; true once it is in the wallet.
Future<bool> buyReward(WidgetRef ref, Map<String, dynamic> r) async {
  final d = ref.read(dictProvider);
  try {
    await api.post('/api/rewards/${r['id']}/buy');
    toast(d.t('rewardsPage.bought'), success: true);
    revalidate(ref, rewardsKey);
    return true;
  } catch (e) {
    toast(e is ApiError && e.message.isNotEmpty ? e.message : d.t('rewardsPage.buyFailed'), error: true);
    return false;
  }
}

/// PartnerMark: the partner's logo, or its initials on the brand gradient.
class PartnerMark extends StatelessWidget {
  const PartnerMark({super.key, required this.reward, this.size = 44});
  final Map<String, dynamic> reward;
  final double size;
  @override
  Widget build(BuildContext context) {
    final p = asMap(reward['partner']);
    final logo = str(p['logo_url']);
    // `.av`: the display face at its normal width (no font-stretch), 800.
    final fs = (size / 3).roundToDouble();
    final label = Text(PaAvatar.initials(str(p['name'])), style: PaType.av(fs));
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: size, height: size, alignment: Alignment.center,
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b700, Pa.e500])),
        child: logo.isEmpty ? label : Stack(fit: StackFit.expand, children: [
          Center(child: label),
          avatarImage(logo),
        ]),
      ),
    );
  }
}

/// walletBackground: the offer's picture under a dark veil that keeps the text readable, over the brand gradient.
DecorationImage? _walletPicture(Map<String, dynamic> r) => str(r['image_url']).isEmpty ? null : DecorationImage(
      image: NetworkImage(mediaUrl(str(r['image_url']))), fit: BoxFit.cover, onError: (_, _) {},
      colorFilter: const ColorFilter.mode(Color(0xB3102878), BlendMode.srcATop));

/// RewardCover: the offer's picture on top of its card, as an event's banner; nothing when it has none.
class RewardCover extends StatelessWidget {
  const RewardCover({super.key, required this.reward, required this.onOpen});
  final Map<String, dynamic> reward;
  final VoidCallback onOpen;
  @override
  Widget build(BuildContext context) => str(reward['image_url']).isEmpty ? const SizedBox.shrink()
      // The title under it does the same, so it is not announced twice.
      : ExcludeSemantics(child: PaPressable(onTap: onOpen, scale: .99, child: AspectRatio(aspectRatio: 2.6,
          child: LayoutBuilder(builder: (_, c) => PaCover(tone: CoverTone.amber, height: c.maxHeight, seed: reward['id'] ?? 0, banner: str(reward['image_url']))))));
}

/// "35 lei" struck through: the normal price of a fixed-price reward.
Widget _normalPrice(Map<String, dynamic> r, TextStyle style) => Text(lei(regularPriceOf(r)!), style: style.copyWith(decoration: TextDecoration.lineThrough, decorationColor: style.color));

/// WalletCards: stacked wallet cards; each exposed header opens its own pass.
class WalletCards extends ConsumerWidget {
  const WalletCards({super.key, required this.rewards, required this.onOpen});
  final List<Map<String, dynamic>> rewards;
  final ValueChanged<Map<String, dynamic>> onOpen;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final cards = rewards.where((r) => r['card'] != null).toList();
    if (cards.isEmpty) return PaCard(pad: true, child: Text(d.s('credits.walletEmpty'), style: PaType.sub.copyWith(fontSize: 14)));
    // A card bought or used up grows or shrinks the stack in place.
    return AnimatedContainer(
      duration: Motion.of(context, Motion.base),
      curve: Motion.curve,
      height: 176 + (cards.length - 1) * 48,
      child: Stack(children: [
        for (final (i, r) in cards.indexed) Positioned(
          left: 0, right: 0, top: i * 48.0, height: 176,
          child: Semantics(label: d.s('credits.openCard', {'title': r['title']}), child: PaPressable(
            onTap: () => onOpen(r), scale: .99,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(gradient: _cardTones[i % _cardTones.length], image: _walletPicture(r), borderRadius: BorderRadius.circular(20), boxShadow: const [
                BoxShadow(color: Color(0x73132A63), blurRadius: 18, spreadRadius: -10, offset: Offset(0, -6)),
                BoxShadow(color: Color(0x99132A63), blurRadius: 30, spreadRadius: -18, offset: Offset(0, 16)),
              ]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  Expanded(child: Text(str(asMap(r['partner'])['name']), style: PaType.text(13, weight: FontWeight.w700, color: Colors.white.withValues(alpha: .92)))),
                  AnimatedNumberText(cardBenefit(r), style: PaType.disp(26, height: 1.2, color: Colors.white, tracking: -.02)),
                ]),
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(str(r['title']), style: PaType.text(15, weight: FontWeight.w700, color: Colors.white, height: 1.25)),
                  const SizedBox(height: 2),
                  Text(asMap(r['card'])['expires_at'] != null
                      ? d.s('credits.validUntil', {'date': fmtDate(asMap(r['card'])['expires_at'], 'd MMM', d.locale)})
                      : d.s('credits.showAtCounter'), style: PaType.text(12, color: Colors.white.withValues(alpha: .85))),
                ]),
              ]),
            ),
          )),
        ),
      ]),
    );
  }
}

/// RewardRow: one discount in a list (partner, title, discount) and its single action.
class RewardRow extends ConsumerWidget {
  const RewardRow({super.key, required this.reward, required this.verified, required this.onDetails, required this.onAction});
  final Map<String, dynamic> reward;
  final bool verified;
  final VoidCallback onDetails, onAction;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String c(String k, [Map<String, Object?> v = const {}]) => d.s('credits.$k', v);
    final r = reward;
    final action = rewardAction(d, r, verified);
    final tiers = asList(r['levels']).where((t) => toInt(t['percent']) > 0).map((t) => '${c('tierLine', {'n': t['level']})}: ${benefitLabel(t['percent'], t['price']).replaceFirst('−', '')}').join(' · ');
    return PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RewardCover(reward: r, onOpen: onDetails),
      Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PaPressable(
        onTap: onDetails, scale: .98, semanticLabel: c('details', {'title': r['title']}),
        child: Row(children: [
          PartnerMark(reward: r),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(r['title']), style: PaType.title.copyWith(color: Pa.ink)),
            Text(str(asMap(r['partner'])['name']), style: PaType.sub),
          ])),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            AnimatedNumberText(shownBenefit(r), style: PaType.disp(24, height: 1.2, tracking: -.02, color: r['my_percent'] != null ? Pa.e700 : Pa.soft)),
            if (regularPriceOf(r) != null) _normalPrice(r, PaType.hint),
          ]),
        ]),
      ),
      if (tiers.isNotEmpty) ...[const SizedBox(height: 10), Text(tiers, style: PaType.hint)],
      const SizedBox(height: 10),
      Row(children: [
        PaLinkButton(c('detailsCta'), onTap: onDetails),
        const SizedBox(width: 8),
        Flexible(child: r['card'] != null
            ? PaTag('${c('inWallet')} · ${c('showAtCounter')}', kind: PaTagKind.plain)
            : PaTag(toInt(r['xp_cost']) > 0 ? c('costN', {'n': r['xp_cost']}) : c('free'), kind: PaTagKind.credit)),
        const Spacer(),
        const SizedBox(width: 8),
        if (action.kind != 'none') PaButton(action.kind == 'open' ? c('openTheCard') : c('buy'), kind: PaBtnKind.ghost, size: PaBtnSize.sm, onTap: onAction)
        else Flexible(child: Text(action.label, textAlign: TextAlign.right, style: PaType.hint)),
      ]),
      ])),
    ]));
  }
}

/// RewardSheet: what each level gets, where, how to use it, and buy or open.
Future<void> openRewardSheet(BuildContext context, WidgetRef ref, {required Map<String, dynamic> reward, required int level, required bool verified}) {
  return showPaSheet(context, title: str(reward['title']), builder: (ctx) => _RewardSheet(reward: reward, level: level, verified: verified));
}

class _RewardSheet extends ConsumerStatefulWidget {
  const _RewardSheet({required this.reward, required this.level, required this.verified});
  final Map<String, dynamic> reward;
  final int level;
  final bool verified;
  @override
  ConsumerState<_RewardSheet> createState() => _RewardSheetState();
}

class _RewardSheetState extends ConsumerState<_RewardSheet> {
  bool _buying = false;

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String c(String k, [Map<String, Object?> v = const {}]) => d.s('credits.$k', v);
    final r = widget.reward;
    final p = asMap(r['partner']);
    final action = rewardAction(d, r, widget.verified);
    final level = widget.level;
    final hint = [
      r['uses_per_card'] == null ? c('unlimitedUses') : toInt(r['uses_per_card']) > 1 ? c('usesPerCard', {'n': r['uses_per_card']}) : c('oneUse'),
      r['daily_limit_per_student'] != null && toInt(r['daily_limit_per_student']) > 0 ? c('perDay', {'n': r['daily_limit_per_student']}) : null,
      toInt(r['card_valid_days']) > 0 ? c('validDays', {'d': daysLabel(toInt(r['card_valid_days']), d.locale)}) : null,
      r['ends_at'] != null ? c('validUntil', {'date': fmtDate(r['ends_at'], 'd MMM', d.locale)}) : null,
    ].whereType<String>().join(' · ');

    final items = <Widget>[
      if (str(r['image_url']).isNotEmpty) RewardPicture(src: str(r['image_url']), original: str(r['image_original']), title: str(r['title'])),
      Row(children: [
        PartnerMark(reward: r, size: 48),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(p['name']), style: PaType.title.copyWith(color: Pa.ink)),
          if (str(p['address']).isNotEmpty) Text(str(p['address']), style: PaType.sub),
        ])),
      ]),
      if (str(p['description']).isNotEmpty) Text(str(p['description']), style: PaType.sub.copyWith(fontSize: 14, height: 1.5)),
      if ([p['opening_hours'], p['phone'], p['website']].any((v) => str(v).isNotEmpty)) Builder(builder: (_) {
        Widget line(String icon, Widget text) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [PaIcon(icon, size: 16, color: Pa.muted), const SizedBox(width: 6), Flexible(child: text)]);
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (str(p['opening_hours']).isNotEmpty) line('clock', Text.rich(TextSpan(style: PaType.sub, children: [
          TextSpan(text: c('partnerHours'), style: const TextStyle(fontWeight: FontWeight.w700)), TextSpan(text: ' ${p['opening_hours']}')]))),
        if (str(p['phone']).isNotEmpty) ...[const SizedBox(height: 6), PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => openExternal('tel:${str(p['phone']).replaceAll(RegExp(r'[^\d+]'), '')}'),
            child: line('phone', Text(str(p['phone']), style: PaType.sub))))],
        // "https://www.cafenea.ro/meniu" -> "cafenea.ro/meniu", for the link's text.
        if (str(p['website']).isNotEmpty) ...[const SizedBox(height: 6), PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => openExternal(str(p['website'])),
            child: line('globe', Text(str(p['website']).replaceFirst(RegExp(r'^https?://(www\.)?'), '').replaceFirst(RegExp(r'/$'), ''), style: PaType.sub.copyWith(color: Pa.b700)))))],
      ]);
      }),
      if (str(r['description']).isNotEmpty) Text(str(r['description']), style: PaType.sub.copyWith(fontSize: 14, height: 1.5)),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaMono(c(regularPriceOf(r) != null ? 'tiersTitlePrice' : 'tiersTitle')),
        const SizedBox(height: 8),
        Row(children: [
          for (final lvl in [1, 2, 3, 4, 5]) ...[
            if (lvl > 1) const SizedBox(width: 8),
            Expanded(child: Builder(builder: (_) {
              // Discounts stack: a level without its own tier keeps the one below it.
              final on = lvl == level, got = lvl < level;
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(color: on ? Pa.b600 : got ? Pa.b100 : Pa.b50, borderRadius: BorderRadius.circular(14)),
                child: Column(children: [
                  Text(c('tierLine', {'n': lvl}), style: PaType.text(11, weight: FontWeight.w600, color: on ? const Color(0xFFDBEAFE) : Pa.soft)),
                  const SizedBox(height: 2),
                  AnimatedNumberText(benefitAt(r, lvl), style: PaType.disp(regularPriceOf(r) != null ? 16 : 18, height: 1, tracking: 0, color: on ? Colors.white : Pa.b800)),
                ]),
              );
            })),
          ],
        ]),
        if (r['my_percent'] != null) ...[
          const SizedBox(height: 8),
          Text.rich(TextSpan(style: PaType.sub, children: [
            TextSpan(text: '${c('youAreAt', {'n': level})} '),
            TextSpan(text: benefitLabel(r['my_percent'], r['my_price']), style: const TextStyle(fontWeight: FontWeight.w700, color: Pa.e700)),
            if (regularPriceOf(r) != null) TextSpan(text: ' ${c('insteadOf', {'p': lei(regularPriceOf(r)!)})}'),
          ])),
        ],
      ]),
      Text(hint, style: PaType.hint),
      PaNote(null, tone: PaNoteTone.blue, child: Text.rich(TextSpan(children: [
        TextSpan(text: '${c('howUse')}. ', style: const TextStyle(fontWeight: FontWeight.w700)),
        TextSpan(text: c('howUseText')),
      ]))),
      Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
        clipBehavior: Clip.antiAlias,
        child: PaRow(leading: const PaIco('pin'), title: c('partner'), onTap: () { Navigator.of(context).pop(); context.push('/app/partners/${p['id']}'); }),
      ),
      if (action.kind == 'open') PaButton(c('openTheCard'), icon: 'qr', size: PaBtnSize.lg, block: true, onTap: () {
        Navigator.of(context).pop();
        openRewardPass(context, ref, r);
      })
      else if (action.kind == 'buy') PaButton(action.label, size: PaBtnSize.lg, block: true, busy: _buying, onTap: _buying ? null : () async {
        setState(() => _buying = true);
        final ok = await buyReward(ref, r);
        if (!mounted) return;
        setState(() => _buying = false);
        if (ok && context.mounted) Navigator.of(context).pop();
      })
      else Container(
        width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
        child: Text(action.label, style: PaType.text(13, color: Pa.muted, height: 1.45)),
      ),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 14), items[i]],
    ]);
  }
}

/// RewardPassSheet: the card shown at the counter, a live clock and a QR that changes by itself.
Future<void> openRewardPass(BuildContext context, WidgetRef ref, Map<String, dynamic> reward) async {
  final d = ref.read(dictProvider);
  await showPaSheet(context, title: d.s('pass.title'), builder: (ctx) => _RewardPass(reward: reward));
  revalidate(ref, rewardsKey);
}

class _RewardPass extends ConsumerStatefulWidget {
  const _RewardPass({required this.reward});
  final Map<String, dynamic> reward;
  @override
  ConsumerState<_RewardPass> createState() => _RewardPassState();
}

class _RewardPassState extends ConsumerState<_RewardPass> with WidgetsBindingObserver {
  Map<String, dynamic>? _pass;
  String _error = '';
  DateTime _now = DateTime.now();
  Timer? _refreshTimer, _clock;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) => _refresh());
    _clock = Timer.periodic(const Duration(seconds: 1), (_) { if (mounted) setState(() => _now = DateTime.now()); });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final d = ref.read(dictProvider);
    try {
      final p = asMap(await api.get('/api/rewards/${widget.reward['id']}/pass'));
      if (mounted) setState(() { _pass = p; _error = ''; });
    } catch (e) {
      if (mounted) setState(() { _pass = null; _error = e is ApiError && e.message.isNotEmpty ? e.message : d.s('pass.loading'); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String p(String k, [Map<String, Object?> v = const {}]) => d.s('pass.$k', v);
    final r = widget.reward;
    final partner = asMap(r['partner']);
    final card = asMap(r['card']);
    final pass = _pass;
    final exp = DateTime.tryParse(str(pass?['expires_at']));
    final secondsLeft = exp == null ? 0 : (exp.difference(_now).inMilliseconds / 1000).round().clamp(0, 1 << 30);
    final expired = pass != null && secondsLeft == 0;
    final clockText = fmtDate(_now.toUtc(), 'HH:mm:ss', 'ro');
    // Null: unlimited uses.
    final left = pass != null ? pass['uses_left'] : card['uses_left'];
    final usesLeft = left == null ? null : toInt(left);
    final regular = regularPriceOf(pass ?? const {}) ?? regularPriceOf(r);

    final items = <Widget>[
      Container(
        height: 200, padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(gradient: _cardTones[0], borderRadius: BorderRadius.circular(22),
            boxShadow: const [BoxShadow(color: Color(0x99132A63), blurRadius: 40, spreadRadius: -20, offset: Offset(0, 20))]),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Row(children: [
            Container(width: 40, height: 40, alignment: Alignment.center, decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(14)),
                child: Text(PaAvatar.initials(str(partner['name'])), style: PaType.av(14))),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(pass?['partner_name'], str(partner['name'])), style: PaType.text(14, weight: FontWeight.w700, color: Colors.white)),
              Text(str(pass?['reward_title'], str(r['title'])), style: PaType.text(13, color: Colors.white.withValues(alpha: .85))),
            ])),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              AnimatedNumberText(pass != null ? benefitLabel(pass['percent'], pass['price']) : cardBenefit(r), style: PaType.disp(34, height: 1.2, color: Colors.white, tracking: -.02)),
              if (regular != null) Text(lei(regular), style: PaType.text(14, color: Colors.white.withValues(alpha: .85)).copyWith(decoration: TextDecoration.lineThrough, decorationColor: Colors.white)),
            ]),
          ]),
          Text('${str(pass?['student_name'])}${pass != null ? ' · ${p('verified')} · ${p('level', {'n': pass['level']})}' : ''}',
              style: PaType.text(14, weight: FontWeight.w600, color: Colors.white)),
        ]),
      ),
      Column(children: [
        Semantics(label: p('qrAria'), child: Container(
          width: 240, height: 240, padding: const EdgeInsets.all(12), alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), boxShadow: Pa.shadow),
          child: pass != null && !expired
              ? WebQr(data: str(pass['token']), size: 216)
              : Text(_error.isNotEmpty ? _error : p('loading'), textAlign: TextAlign.center, style: PaType.hint),
        )),
        const SizedBox(height: 10),
        Text('$clockText${pass != null && !expired ? ' · ${p('changesIn', {'n': secondsLeft})}' : ''}', style: PaType.num(PaType.text(13, weight: FontWeight.w600, color: Pa.e700))),
        const SizedBox(height: 10),
        Text('${p('showAtCounter')} · ${usesLeft == null ? p('unlimited') : usesLeft == 1 ? p('oneLeft') : p('usesLeft', {'n': usesLeft})}${card['expires_at'] != null ? ' · ${p('validUntil', {'date': fmtDate(card['expires_at'], 'd MMM', d.locale)})}' : ''}',
            textAlign: TextAlign.center, style: PaType.sub),
        if (str(partner['address']).isNotEmpty) ...[
          const SizedBox(height: 10),
          Row(mainAxisSize: MainAxisSize.min, children: [const PaIcon('pin', size: 14, color: Pa.soft), const SizedBox(width: 4), Flexible(child: Text(str(partner['address']), style: PaType.hint))]),
        ],
        ExpandableSection(open: _error.isNotEmpty || expired, child: Center(child: Padding(padding: const EdgeInsets.only(top: 10),
            child: PaButton(p('refresh'), icon: 'clock', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _refresh)))),
      ]),
      Text(p('hint'), textAlign: TextAlign.center, style: PaType.hint),
      PaButton(p('done'), size: PaBtnSize.lg, block: true, onTap: () => Navigator.of(context).pop()),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 14), items[i]],
    ]);
  }
}

// ── /app/partners/:id ───────────────────────────────────────────────────────

/// A discount partner as students see it (Student-Partener): where it is and what each level gets.
class StudentPartnerScreen extends ConsumerWidget {
  const StudentPartnerScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String p(String k, [Map<String, Object?> v = const {}]) => d.s('partner.$k', v);
    String c(String k, [Map<String, Object?> v = const {}]) => d.s('credits.$k', v);
    final v = ref.watch(swr(rewardsKey));
    final data = asMap(v.value);
    final rewards = asList(data['rewards']).where((r) => '${asMap(r['partner'])['id']}' == id).toList();
    final partner = rewards.isEmpty ? null : asMap(rewards.first['partner']);
    final verified = truthy(data['verified']);
    final level = toInt(data['level'], 1);
    final back = PaBack(href: '/app/credits', label: p('back'));

    if (v.hasError && !v.hasValue) return PaPage(children: [Row(children: [back]), LoadError(message: c('loadFailed'), onRetry: () => revalidate(ref, rewardsKey))]);
    if (!v.hasValue) return PaPage(animate: false, children: [Row(children: [back]), const PaSkeleton(height: 300)]);
    if (partner == null) return PaPage(children: [Row(children: [back]), PaCard(pad: true, child: Text(p('notFound'), style: PaType.title))]);

    final address = str(partner['address']);
    // `.bleed{margin:-16px -16px 0}`: the cover starts right under the header, so this page has no top padding.
    return PaPage(padding: EdgeInsets.fromLTRB(16, 0, 16, (ShellScope.tabbarOf(context) ? 120 : 40) + MediaQuery.paddingOf(context).bottom), onRefresh: () async => revalidate(ref, rewardsKey), children: [
      Bleed(child: Stack(clipBehavior: Clip.none, children: [
        PaCover(tone: CoverTone.amber, height: 180, wave: true, seed: partner['id'] ?? 0, child: Positioned(top: 16, left: 16, child: back)),
      ])),
      Transform.translate(
        offset: const Offset(0, -56),
        child: Column(children: [
          PartnerMark(reward: rewards.first, size: 88),
          const SizedBox(height: 8),
          Text(str(partner['name']), textAlign: TextAlign.center, style: PaType.disp(30, tracking: -.02)),
          const SizedBox(height: 8),
          PaTag(p('label'), kind: PaTagKind.credit),
          if (address.isNotEmpty) ...[
            const SizedBox(height: 8),
            PaPressable(
              onTap: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(address)}'), mode: LaunchMode.externalApplication),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 40, height: 40, decoration: BoxDecoration(color: Pa.a50, borderRadius: BorderRadius.circular(13)),
                    child: const Center(child: PaIcon('pin', size: 18, color: Pa.a700))),
                const SizedBox(width: 6),
                Flexible(child: Text('$address · ${p('openMaps')}', style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700))),
              ]),
            ),
          ],
        ]),
      ),
      Transform.translate(
        offset: const Offset(0, -56),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaMono(p('theirDiscounts')),
          for (final (i, r) in rewards.indexed) ...[
            // `.stack{gap:8px}` between the title and the grid, `.cardgrid{gap:12px}` between the cards
            SizedBox(height: i == 0 ? 8 : 12),
            Builder(builder: (context) {
              final action = rewardAction(d, r, verified);
              final tiers = asList(r['levels']).where((t) => toInt(t['percent']) > 0).toList();
              return PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                RewardCover(reward: r, onOpen: () => openRewardSheet(context, ref, reward: r, level: level, verified: verified)),
                Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Expanded(child: Text(str(r['title']), style: PaType.title.copyWith(color: Pa.ink))),
                  const SizedBox(width: 10), // .between gap
                  // span.disp inherits the card's line-height 1.5: a 39px line, which sets the row's height
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    AnimatedNumberText(shownBenefit(r), style: PaType.disp(26, height: 1.5, color: Pa.e700, tracking: -.02)),
                    if (regularPriceOf(r) != null) _normalPrice(r, PaType.hint),
                  ]),
                ]),
                if (tiers.isNotEmpty) ...[const SizedBox(height: 8), CssText(tiers.map((t) => t['price'] != null ? p('fromLevelPrice', {'n': t['level'], 'p': benefitLabel(t['percent'], t['price'])}) : p('fromLevel', {'n': t['level'], 'p': t['percent']})).join(' · '), style: PaType.sub)],
                const SizedBox(height: 8),
                CssText([
                  r['uses_per_card'] == null ? c('unlimitedUses') : toInt(r['uses_per_card']) > 1 ? c('usesPerCard', {'n': r['uses_per_card']}) : c('oneUse'),
                  toInt(r['xp_cost']) > 0 ? c('costN', {'n': r['xp_cost']}) : c('free'),
                ].join(' · '), style: PaType.hint),
                const SizedBox(height: 8),
                Row(children: [
                  PaButton(c('detailsCta'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => openRewardSheet(context, ref, reward: r, level: level, verified: verified)),
                  const Spacer(),
                  if (action.kind == 'none') Flexible(child: Text(action.label, textAlign: TextAlign.right, style: PaType.hint))
                  else PaButton(action.kind == 'open' ? c('openTheCard') : c('buy'), size: PaBtnSize.sm,
                      onTap: () => action.kind == 'open' ? openRewardPass(context, ref, r) : openRewardSheet(context, ref, reward: r, level: level, verified: verified)),
                ]),
                ])),
              ]));
            }),
          ],
          const SizedBox(height: 16),
          PaNote(null, tone: PaNoteTone.blue, child: Text.rich(TextSpan(children: [
            TextSpan(text: '${p('howUse')}. ', style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: p('howUseText')),
          ]))),
        ]),
      ),
    ]);
  }
}
