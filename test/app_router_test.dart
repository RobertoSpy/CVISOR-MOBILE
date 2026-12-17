import 'package:cvisor/core/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('asking again for the page on screen does not stack a copy of it', (tester) async {
    GoRoute route(String path, String text) => GoRoute(path: path, builder: (_, _) => Scaffold(body: RepeatNudge(path: path, child: Text(text))));
    final router = AppRouter(initialLocation: '/', redirect: (_, _) => null, routes: [route('/', 'home'), route('/bell', 'bell')]);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    router.push('/bell');
    await tester.pumpAndSettle();
    router.push('/bell');
    router.push('/bell/');
    await tester.pumpAndSettle();
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
    expect(router.canPop(), isFalse);
    // A different page is still stacked.
    router.push('/bell');
    await tester.pumpAndSettle();
    router.push('/?tab=x');
    await tester.pumpAndSettle();
    expect(router.canPop(), isTrue);
  });
}
