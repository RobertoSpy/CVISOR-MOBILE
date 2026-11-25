/// gamification.ts BADGES: the five levels and the credits each one costs.
const levelPoints = [0, 50, 150, 400, 1000];
const levelEmoji = ['🌱', '🌿', '🌳', '🏆', '👑'];

class LevelProgress {
  const LevelProgress(
    this.level,
    this.next,
    this.cost,
    this.pct,
    this.remaining,
  );
  final int level;
  final int? next;
  final int cost, pct, remaining;
}

/// getLevelProgress: the highest lvlN badge owned, the next level's cost and the share of it reached.
LevelProgress levelProgress(num points, List<String> badges) {
  final owned = badges
      .map((c) => RegExp(r'^lvl(\d+)$').firstMatch(c))
      .whereType<RegExpMatch>()
      .map((m) => int.parse(m[1]!));
  final level = [
    1,
    ...owned,
  ].reduce((a, b) => a > b ? a : b).clamp(1, levelPoints.length);
  final hasNext = level < levelPoints.length;
  final safe = points < 0 ? 0 : points;
  final cost = hasNext ? levelPoints[level] : 0;
  final pct = hasNext ? ((safe / cost) * 100).round().clamp(0, 100) : 100;
  return LevelProgress(
    level,
    hasNext ? level + 1 : null,
    cost,
    pct,
    hasNext ? (cost - safe).clamp(0, cost).toInt() : 0,
  );
}
/// shared/lib/gamification-sync.ts: only actions that can change awards invalidate the score cache.
bool affectsGamification(String endpoint, String method, [dynamic data]) {
  if (['GET', 'HEAD', 'OPTIONS'].contains(method.toUpperCase())) return false;
  final path = endpoint.split('?').first;
  if (RegExp(r'^/api/(?:users/(?:daily-visit|pageview)|students/stats/pageview|organizations/(?:daily-visit|stats/pageview))$').hasMatch(path)) {
    if (data is! Map || !data.containsKey('points_awarded')) return true;
    final points = data['points_awarded'];
    return points == true || (num.tryParse('$points') ?? 0) > 0 ||
        (data['unlockedBadges'] is List && (data['unlockedBadges'] as List).isNotEmpty) || data['newLevel'] != null;
  }
  return path == '/api/users/me' ||
      RegExp(r'^/api/users/follows(?:/|$)').hasMatch(path) ||
      path == '/api/students/konami-unlock' ||
      RegExp(r'^/api/organizations/(?:opportunities|points/add|users/(?:me|profile))(?:/|$)').hasMatch(path) ||
      RegExp(r'^/api/(?:applications|volunteers)(?:/|$)').hasMatch(path) ||
      RegExp(r'^/api/cv/(?:validate|checkin|confirm)(?:/|$)').hasMatch(path) ||
      RegExp(r'^/api/rewards/[^/]+/buy$').hasMatch(path);
}

bool isGamificationCacheKey(String value) => value == '/api/users/me' || value == '/api/rewards' ||
    RegExp(r'^/api/students/(?:points|badges|stats/presence|season-reward|leaderboard)(?:\?|/|$)').hasMatch(value) ||
    RegExp(r'^/api/organizations/(?:badges|stats/presence|season-reward|users/(?:me|profile))(?:\?|/|$)').hasMatch(value) ||
    RegExp(r'^/api/(?:trends|analytics)/orgs/posts(?:\?|$)').hasMatch(value) ||
    RegExp(r'^/api/cv/me(?:\?|/|$)').hasMatch(value) || RegExp(r'^/api/leaderboard(?:\?|/|$)').hasMatch(value);
