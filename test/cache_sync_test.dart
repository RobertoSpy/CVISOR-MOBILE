import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/gamification.dart';
import 'package:cvisor/core/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('awards invalidate the observed balance once and an unawarded visit leaves it cached', () async {
    final points = key('/api/students/points');
    var reads = 0;
    final container = ProviderContainer(overrides: [swr(points).overrideWith((ref) async => {'points': ++reads})]);
    bindContainer(container);
    final subscription = container.listen(swr(points), (_, _) {});
    addTearDown(() { bindContainer(null); subscription.close(); container.dispose(); });
    expect(asMap(await container.read(swr(points).future))['points'], 1);
    for (var i = 0; i < 3; i++) { api.onMutation!('/api/rewards/4/buy', 'POST', {}); }
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(asMap(await container.read(swr(points).future))['points'], 2);
    api.onMutation!('/api/students/stats/pageview', 'POST', {'points_awarded': false, 'unlockedBadges': [], 'newLevel': null});
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(asMap(await container.read(swr(points).future))['points'], 2);
  });

  test('award synchronization follows React filters for actions and paginated histories', () {
    expect(affectsGamification('/api/users/me', 'PUT'), true);
    expect(affectsGamification('/api/rewards/1/buy', 'GET'), false);
    expect(affectsGamification('/api/contact', 'POST'), false);
    expect(affectsGamification('/api/students/stats/pageview', 'POST', {'points_awarded': 0, 'newLevel': 2}), true);
    expect(isGamificationCacheKey('/api/students/stats/presence?page=3'), true);
    expect(isGamificationCacheKey('/api/cv/me/preview'), true);
    expect(isGamificationCacheKey('/api/organizations/users/me'), true);
    expect(isGamificationCacheKey('/api/contact'), false);
  });
}
