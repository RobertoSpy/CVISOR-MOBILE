import '../../core/ui/motion.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/session.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'ak_kit.dart' show AkIcon;

/// useAdminSignals: open reports (the bell's dot) and organizations waiting for approval.
final adminSignalsKey = key('/api/admin/signals');

const _platformPaths = ['/settings', '/admin/platform', '/admin/opportunities', '/admin/leadership', '/admin/rewards', '/admin/universities', '/admin/profile'];

bool _isCurrent(String path, String href) {
  if (href == '/admin') return path == '/admin';
  if (href == '/admin/platform') return _platformPaths.any(path.startsWith);
  if (href == '/admin/create') return path.startsWith('/admin/create') || path.startsWith('/admin/publish');
  return path.startsWith(href);
}

/// AdminShell (app-kit): on a phone the header (bulb, CVISOR, the reports bell) and the floating tab
/// bar with the raised "Creează" in the middle; from 768px (laptops, a scaled 16-inch screen included)
/// the same five destinations sit in the top bar and the bottom bar goes away.
class AdminShell extends ConsumerWidget {
  const AdminShell({super.key, required this.path, required this.child});
  final String path;
  final Widget child;

  static const tabs = [
    ('/admin', 'Acasă', 'Home5Line'),
    ('/admin/users', 'Utilizatori', 'TeamLine'),
    ('/admin/create', 'Creează', 'AddLine'),
    ('/admin/reports', 'Rapoarte', 'Flag2Line'),
    ('/admin/platform', 'Platformă', 'Apps2Line'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signals = asMap(ref.watch(swr(adminSignalsKey)).value);
    final open = toInt(signals['openReports']);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final width = MediaQuery.sizeOf(context).width;
    if (width >= 768) {
      return ShellScope(
        hasTabbar: false,
        child: Scaffold(
          backgroundColor: Pa.ground,
          body: Column(children: [
            _AdminWideBar(path: path, open: open, width: width),
            Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: child)),
          ]),
        ),
      );
    }
    Widget tab((String, String, String) t) {
      final active = _isCurrent(path, t.$1);
      final color = active ? Pa.b700 : Pa.soft;
      if (t.$1 == '/admin/create') {
        return Expanded(child: PaPressable(
          onTap: () => context.go(t.$1), semanticLabel: t.$2,
          child: raisedTab(Column(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 58, height: 58, decoration: BoxDecoration(gradient: Pa.actionGradient, borderRadius: BorderRadius.circular(20),
                boxShadow: const [BoxShadow(color: Color(0xBF2563EB), blurRadius: 26, spreadRadius: -10, offset: Offset(0, 14))]),
                child: const Center(child: AkIcon('AddLine', size: 28, color: Colors.white))),
            const SizedBox(height: 3),
            Text(t.$2, style: PaType.text(11, weight: FontWeight.w600, color: color)),
          ])),
        ));
      }
      return Expanded(child: PaPressable(
        onTap: () => context.go(t.$1), semanticLabel: t.$2, scale: .94,
        child: SizedBox(height: 58, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AkIcon(t.$3, size: 22, color: color), // .ak-tab svg: the Remix icons of AdminShell
          const SizedBox(height: 3),
          Text(t.$2, maxLines: 1, style: PaType.text(11, weight: FontWeight.w600, color: color)),
        ])),
      ));
    }

    return ShellScope(
      hasTabbar: true,
      child: Scaffold(
        backgroundColor: Pa.ground,
        body: Stack(children: [
          Column(children: [
            PaPhoneBar(
              onHome: () => context.go('/admin'),
              actions: [_AkBell(open: open)],
            ),
            Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: child)),
          ]),
          // With the keyboard up the bar stays where it was, under it, instead of riding on top of the keys.
          if (MediaQuery.viewInsetsOf(context).bottom == 0) Positioned(
            left: 12, right: 12, bottom: 14 + bottom,
            child: Center(child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Container(
                height: 70, padding: const EdgeInsets.symmetric(horizontal: 4),
                decoration: BoxDecoration(color: const Color(0xF2FFFFFF), borderRadius: BorderRadius.circular(26), border: Border.all(color: Pa.b100),
                    boxShadow: const [BoxShadow(color: Color(0x73172B63), blurRadius: 40, spreadRadius: -18, offset: Offset(0, 16))]),
                child: Row(children: [for (final t in tabs) tab(t)]),
              ),
            )),
          ),
        ]),
      ),
    );
  }
}


/// `.ak-top` from 768px: a full-width glass bar, the brand at the left, the five destinations as pills in
/// the middle ("Creează" in the gradient), the reports bell at the right. Under 1024px the links drop
/// their icons (not the Creează pill) and tighten, so all five fit on a laptop.
class _AdminWideBar extends StatelessWidget {
  const _AdminWideBar({required this.path, required this.open, required this.width});
  final String path;
  final int open;
  final double width;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final roomy = width >= 1024;
    Widget link((String, String, String) t) {
      final active = _isCurrent(path, t.$1);
      final cta = t.$1 == '/admin/create';
      final fg = cta ? Colors.white : active ? Pa.b800 : Pa.soft;
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: roomy ? 2 : 1),
        child: Semantics(selected: active, child: PaPressable(
          onTap: () => context.go(t.$1), semanticLabel: t.$2, scale: .97,
          child: Container(
            height: 44,
            padding: EdgeInsets.symmetric(horizontal: roomy ? 16 : 11),
            decoration: BoxDecoration(
              color: cta ? null : Colors.transparent,
              gradient: cta ? Pa.actionGradient : null,
              borderRadius: BorderRadius.circular(999),
              boxShadow: cta ? const [BoxShadow(color: Color(0xCC2563EB), blurRadius: 20, spreadRadius: -12, offset: Offset(0, 10))] : null,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (roomy || cta) ...[AkIcon(t.$3, size: 18, color: fg), const SizedBox(width: 8)],
              Text(t.$2, style: PaType.text(roomy ? 15 : 14, weight: FontWeight.w600, color: fg, height: 1)),
            ]),
          ),
        )),
      );
    }
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: EdgeInsets.only(top: top, left: roomy ? 36 : 14, right: roomy ? 36 : 14),
          height: 72 + top,
          decoration: const BoxDecoration(color: Color(0xEBFFFFFF), border: Border(bottom: BorderSide(color: Pa.line))),
          child: Row(children: [
            const CvisorBulb(),
            const SizedBox(width: 4),
            CvisorWord(onTap: () => context.go('/admin')),
            Expanded(child: Center(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: SlidingTabIndicator(index: AdminShell.tabs.indexWhere((t) => _isCurrent(path, t.$1) && t.$1 != '/admin/create'), indicator: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)), tabs: [
              for (final t in AdminShell.tabs) link(t),
            ])))),
            _AkBell(open: open),
          ]),
        ),
      ),
    );
  }
}


/// The admin header's bell (.ak-ib): RiNotification3Line, and the open-reports dot. Two `.ak-dot` rules meet in
/// app-kit.css: the second one (11px, margin -5.5px, white ring and shadow) wins over top:10px right:11px.
class _AkBell extends StatelessWidget {
  const _AkBell({required this.open});
  final int open;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: () => context.go('/admin/reports'), semanticLabel: open > 0 ? 'Rapoarte deschise: $open' : 'Rapoarte', scale: .94,
        child: SizedBox(width: 44, height: 44, child: Stack(clipBehavior: Clip.none, children: [
          const Center(child: AkIcon('Notification3Line', size: 22, color: Pa.ink)),
          if (open > 0) Positioned(top: 10 - 5.5, right: 11, child: Container(width: 11, height: 11,
              decoration: BoxDecoration(color: Pa.b600, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [BoxShadow(color: Color(0x59132A63), blurRadius: 6, offset: Offset(0, 2))]))),
        ])),
      );
}
