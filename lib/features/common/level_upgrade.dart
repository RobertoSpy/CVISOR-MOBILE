import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/ui/overlays.dart';

// shared/hooks/useLevelUpgrade.ts: levels are a choice. When the balance covers the next level, the account confirms
// and the server burns the cost (one level at a time). Refusing keeps the credits, e.g. for a partner discount card.

enum LevelAudience { student, organization }

const _endpoint = {LevelAudience.student: '/api/students/points/add', LevelAudience.organization: '/api/organizations/points/add'};

/// The next level is affordable (`canUpgrade`).
bool canUpgradeLevel({required int? nextLevel, required int cost, required int credits}) => nextLevel != null && cost > 0 && credits >= cost;

/// Asks, then spends [cost] for [nextLevel]. Returns the new balance, or null when refused or failed (with a toast).
Future<int?> upgradeLevel(BuildContext context, WidgetRef ref, {required LevelAudience audience, required int nextLevel, required int cost}) async {
  final d = ref.read(dictProvider);
  String t(String k, [Map<String, Object?> v = const {}]) => d.t('gamification.levelUp.$k', v);
  final accepted = await confirmSheet(context,
      title: t('title', {'n': nextLevel}),
      message: t(audience == LevelAudience.student ? 'textStudent' : 'textOrg', {'n': nextLevel, 'cost': cost}),
      confirm: t('confirm'), cancel: t('cancel'));
  if (!accepted) return null;
  try {
    final result = asMap(await api.post(_endpoint[audience]!, {'points_delta': 0, 'reason': 'upgrade_lvl$nextLevel'}));
    toast(t('done', {'n': nextLevel}), success: true);
    return toInt(result['points']);
  } catch (_) {
    toast(t('error'), error: true);
    return null;
  }
}
