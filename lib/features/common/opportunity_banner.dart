import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/i18n.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../student/event_card.dart' show opportunityTypeLabel;

/// CategoryBanner (md, inside OpportunityFallbackBanner size="card"): the category's colour at 165deg,
/// its icon (48px) and its name (12, black, uppercase, tracked .2em), 16:9, radius 16.
class CategoryBanner extends ConsumerWidget {
  const CategoryBanner({super.key, required this.type, this.large = false});
  final String? type;
  /// `size="lg"` (an opportunity's page): the 60px icon and a 14px label.
  final bool large;
  static const _skins = {
    'anunt': (
      [Color(0xFF60A5FA), Color(0xFF2563EB), Color(0xFF1E40AF)],
      PhosphorIconsRegular.megaphone,
    ),
    'autodezvoltare': (
      [Color(0xFF34D399), Color(0xFF059669), Color(0xFF065F46)],
      PhosphorIconsRegular.lightbulb,
    ),
    'petrecere': (
      [Color(0xFF22D3EE), Color(0xFF0891B2), Color(0xFF155E75)],
      PhosphorIconsRegular.confetti,
    ),
    'recrutare': (
      [Color(0xFF2DD4BF), Color(0xFF0D9488), Color(0xFF115E59)],
      PhosphorIconsRegular.handshake,
    ),
    'sedinta': (
      [Color(0xFF818CF8), Color(0xFF4F46E5), Color(0xFF3730A3)],
      PhosphorIconsRegular.usersThree,
    ),
  };
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final skin = _skins[type] ?? _skins['anunt']!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: LayoutBuilder(
          builder: (context, c) => Container(
            decoration: BoxDecoration(
              gradient: cssLinearGradient(165, c.biggest, skin.$1, const [
                0,
                .45,
                1,
              ]),
            ),
            child: Stack(
              children: [
                Positioned(
                  right: -24,
                  top: -24,
                  child: Container(
                    width: 112,
                    height: 112,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x26FFFFFF),
                          blurRadius: 40,
                          spreadRadius: -10,
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        skin.$2,
                        size: large ? 60 : 48,
                        color: Colors.white,
                        shadows: const [
                          Shadow(
                            color: Color(0x0D000000),
                            blurRadius: 2,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        opportunityTypeLabel(d, type).toUpperCase(),
                        style: PaType.text(
                          large ? 14 : 12,
                          weight: FontWeight.w900,
                          color: const Color(0xE6FFFFFF),
                          tracking: (large ? 14 : 12) * .2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
