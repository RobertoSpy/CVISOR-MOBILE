import 'package:cvisor/features/registry.dart';
import 'package:cvisor/features/routes.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every declared content route has a screen or an intentional React redirect', () {
    registerScreens();
    // These pages redirect in React too; they intentionally have no screen builder.
    const redirects = {'/voluntariat', '/app/rewards', '/app/organizations'};
    final missing = [...appPaths, ...publicPaths].where((p) => !screens.containsKey(p) && !redirects.contains(p));
    expect(missing, isEmpty, reason: 'A declared route must never fall through to PendingScreen.');
  });
}
