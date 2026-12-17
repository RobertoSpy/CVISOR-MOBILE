import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

// Asking for the page already on screen must not stack a copy of it (two taps on the bell used to need two
// „back”s). The page stays, and plays a short entrance so the tap still gets an answer.

/// The location asked for again, and a counter so the same one can be announced repeatedly.
final repeatedPage = ValueNotifier<(String, int)>(('', 0));

String _normal(Uri uri) {
  final path = uri.path.length > 1 && uri.path.endsWith('/') ? uri.path.substring(0, uri.path.length - 1) : uri.path;
  return uri.hasQuery ? '$path?${uri.query}' : path;
}

class AppRouter extends GoRouter {
  AppRouter({
    required List<RouteBase> routes,
    required GoRouterRedirect redirect,
    super.navigatorKey,
    super.initialLocation,
    super.refreshListenable,
    super.errorBuilder,
  }) : super.routingConfig(routingConfig: ValueNotifier(RoutingConfig(routes: routes, redirect: redirect)));

  /// The location of the page on top, pushed ones included.
  String get _here {
    final config = routerDelegate.currentConfiguration;
    if (config.isEmpty) return '';
    final last = config.last;
    return _normal(last is ImperativeRouteMatch ? last.matches.uri : config.uri);
  }

  bool _repeats(String location) {
    final target = _normal(Uri.parse(location));
    if (target != _here) return false;
    repeatedPage.value = (target, repeatedPage.value.$2 + 1);
    return true;
  }

  @override
  Future<T?> push<T extends Object?>(String location, {Object? extra}) {
    if (extra == null && _repeats(location)) return Future<T?>.value();
    return super.push<T>(location, extra: extra);
  }

  @override
  void go(String location, {Object? extra}) {
    _repeats(location);
    super.go(location, extra: extra);
  }
}

/// Replays a short slide-and-fade when [path] is asked for while it is already showing.
class RepeatNudge extends StatefulWidget {
  const RepeatNudge({super.key, required this.path, required this.child});
  final String path;
  final Widget child;
  @override
  State<RepeatNudge> createState() => _RepeatNudgeState();
}

class _RepeatNudgeState extends State<RepeatNudge> with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 320), value: 1);

  @override
  void initState() {
    super.initState();
    repeatedPage.addListener(_play);
  }

  void _play() {
    if (!mounted || repeatedPage.value.$1.split('?').first != widget.path) return;
    if (ModalRoute.of(context)?.isCurrent == false || MediaQuery.disableAnimationsOf(context)) return;
    _in.forward(from: 0);
  }

  @override
  void dispose() {
    repeatedPage.removeListener(_play);
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _in,
        child: widget.child,
        builder: (context, child) {
          final v = Curves.easeOutCubic.transform(_in.value);
          return Opacity(opacity: .45 + .55 * v, child: Transform.translate(offset: Offset(32 * (1 - v), 0), child: child));
        },
      );
}
