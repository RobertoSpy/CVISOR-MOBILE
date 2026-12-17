import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'partner_shell.dart';
import '../../core/ui/motion.dart';
/// PartnerHeader (frontend/src/features/rewards/partner/PartnerParts.tsx):
/// The partner's logo (or gradient initial) and name, at the top of each page.
class PartnerHeader extends ConsumerWidget {
  const PartnerHeader({super.key, this.title});
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = asMap(ref.watch(swr(partnerSummaryKey)).value);
    final partner = asMap(data['partner']);
    final name = str(partner['name']);
    final logoUrl = str(partner['logo_url']);
    final letter = name.isNotEmpty ? name.characters.first.toUpperCase() : 'C';

    Widget fallback() => Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Pa.b600, Pa.e500]),
          ),
          alignment: Alignment.center,
          child: Text(letter, style: PaType.text(18, weight: FontWeight.w700, color: Colors.white, height: 28 / 18)),
        );

    return Row(children: [
      if (logoUrl.isNotEmpty)
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(mediaUrl(logoUrl), width: 48, height: 48, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback()),
        )
      else
        fallback(),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title ?? 'Partener CVISOR', style: PaType.text(12, weight: FontWeight.w600, color: Pa.e700, height: 1.35)),
          Text(name.isEmpty ? '…' : name, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.h2),
        ]),
      ),
    ]);
  }
}

/// PausedNotice: while the partner has paused its card sales, a reminder on the home page with the way back.
class PausedNotice extends ConsumerWidget {
  const PausedNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = asMap(ref.watch(swr(partnerSummaryKey)).value);
    final pausedAt = asMap(data['partner'])['sales_paused_at'];
    if (pausedAt == null || '$pausedAt'.isEmpty) return const SizedBox.shrink();
    return PaCard(
      pad: true,
      color: const Color(0xFFFFFBEB),
      onTap: () => context.push('/partener/cont/oferta'),
      child: Text.rich(TextSpan(
        style: PaType.text(14, color: const Color(0xFF78350F), height: 1.45),
        children: [
          TextSpan(text: 'Vânzarea cardurilor e oprită. ', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF78350F), height: 1.45)),
          const TextSpan(text: 'Studenții nu pot cumpăra carduri noi; cele cumpărate se scanează în continuare. Pornește-o din „Oferta ta”.'),
        ],
      )),
    );
  }
}

/// PartnerCounters: today's uses and every student served so far.
class PartnerCounters extends ConsumerWidget {
  const PartnerCounters({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(swr(partnerSummaryKey));
    final data = v.hasValue ? asMap(v.value) : null;
    final today = data?['today'];
    final total = data?['total'];

    Widget tile(String label, Object? value) => Expanded(
          child: PaCard(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: PaType.text(12, color: const Color(0xFF64748B), height: 16 / 12)),
              AnimatedNumberText(value == null ? '–' : '$value', style: paDisplayWide(30, height: 1.2, color: Pa.foreground)),
            ]),
          ),
        );

    return Row(children: [
      tile('Azi', today),
      const SizedBox(width: 12),
      tile('Total studenți', total),
    ]);
  }
}

/// RecentUses: the ten newest uses of a discount; the whole month is in the report.
class RecentUses extends ConsumerWidget {
  const RecentUses({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = asMap(ref.watch(swr(partnerSummaryKey)).value);
    final recent = asList(data['recent']);
    return PaCard(
      pad: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Ultimele reduceri', style: PaType.h3),
        if (recent.isEmpty) ...[
          const SizedBox(height: 8),
          Text('Încă nicio reducere. Prima scanare apare aici.', style: PaType.sub),
        ] else ...[
          const SizedBox(height: 12),
          for (var i = 0; i < recent.length; i++) ...[
            if (i > 0) const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(recent[i]['student_name']), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF0F172A), height: 1.4)),
                    Text(str(recent[i]['reward_title']), maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: PaType.text(12, color: const Color(0xFF64748B), height: 1.35)),
                  ]),
                ),
                const SizedBox(width: 12),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Text('-${toInt(recent[i]['percent'])}%', style: PaType.text(14, weight: FontWeight.w700, color: Pa.e700, height: 1.4)),
                  Text(fmtDate(recent[i]['redeemed_at'], 'd MMM, HH:mm', 'ro', capitalize: false),
                      style: PaType.text(12, color: const Color(0xFF64748B), height: 1.35)),
                ]),
              ]),
            ),
          ],
          const SizedBox(height: 8),
          Text('Ultimele 10. Toate reducerile lunii sunt în Raport.', style: PaType.hint),
        ],
      ]),
    );
  }
}

/// `/partener` (frontend/src/app/partener/page.tsx): today at a glance and the newest discounts.
class PartnerHomeScreen extends ConsumerWidget {
  const PartnerHomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = asMap(ref.watch(swr(partnerSummaryKey)).value);
    final pausedAt = asMap(data['partner'])['sales_paused_at'];
    final paused = pausedAt != null && '$pausedAt'.isNotEmpty;

    return PaPage(
      narrow: true,
      onRefresh: () async => revalidate(ref, partnerSummaryKey),
      children: [
        const PartnerHeader(title: 'Scanner recompense CVISOR'),
        if (paused) const PausedNotice(),
        const PartnerCounters(),
        const RecentUses(),
      ],
    );
  }
}

/// `font-[family-name:var(--font-display)]` outside a heading: no font-stretch, so the display face at its normal width.
TextStyle paDisplayWide(double size, {required double height, required Color color, int weight = 800}) =>
    PaType.disp(size, height: height, color: color, tracking: 0).copyWith(
      fontWeight: weight == 700 ? FontWeight.w700 : FontWeight.w800,
      fontVariations: [FontVariation('wght', weight.toDouble()), const FontVariation('wdth', 100), FontVariation('opsz', size.clamp(12, 96).toDouble())],
    );

/// `.ui-card.p-5`: white, 1px slate-200, radius 20, a hairline plus a soft lift.
class PartnerUiCard extends StatelessWidget {
  const PartnerUiCard({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          boxShadow: const [
            BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
            BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
          ],
        ),
        child: child,
      );
}
