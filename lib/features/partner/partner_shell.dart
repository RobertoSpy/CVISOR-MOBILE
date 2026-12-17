import '../../core/ui/motion.dart';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';

/// Shared request for every partner screen (usePartnerSummary): partner details, today/total counts, recent uses.
final partnerSummaryKey = key('/api/partner/me');

const partnerHome = '/partener';
const partnerScan = '/partener/scaneaza';

bool _isPartnerActive(String path, String href) {
  final clean = path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
  if (href == partnerHome) return clean == partnerHome;
  return clean == href || clean.startsWith('$href/');
}

Future<void> logOutPartner(BuildContext context, WidgetRef ref) async {
  try {
    await ref.read(sessionProvider.notifier).logout();
  } catch (_) {}
  if (context.mounted) context.go('/login');
}

/// PartnerShell (frontend/src/features/rewards/partner/PartnerShell.tsx):
/// On a phone: the same top header (bulb + CVISOR) and floating tab bar with the raised scanner button in the middle.
/// From 768px: a glass top bar with the five destinations and the sign-out button. No footer.
class PartnerShell extends ConsumerStatefulWidget {
  const PartnerShell({super.key, required this.path, required this.child});
  final String path;
  final Widget child;

  static const leftTabs = [
    (partnerHome, 'Acasă', 'home'),
    ('/partener/statistici', 'Statistici', 'chart'),
  ];
  static const scanTab = (partnerScan, 'Scanează', 'qr');
  static const rightTabs = [
    ('/partener/raport', 'Raport', 'doc'),
    ('/partener/cont', 'Cont', 'user'),
  ];

  @override
  ConsumerState<PartnerShell> createState() => _PartnerShellState();
}

class _PartnerShellState extends ConsumerState<PartnerShell> {
  bool _leaving = false;
  bool _redirected401 = false;

  void _leave() {
    if (_leaving) return;
    setState(() => _leaving = true);
    logOutPartner(context, ref);
  }

  @override
  Widget build(BuildContext context) {
    final summary = ref.watch(swr(partnerSummaryKey));
    final width = MediaQuery.sizeOf(context).width;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final wide = width >= 768;

    String? accountError;
    if (summary.hasError && !summary.hasValue) {
      final err = summary.error;
      if (err is ApiError && err.status == 401) {
        if (!_redirected401) {
          _redirected401 = true;
          final target = widget.path.isEmpty ? partnerHome : widget.path;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) context.go('/login?redirect=${Uri.encodeQueryComponent(target)}');
          });
        }
      } else {
        accountError = err is ApiError
            ? (err.status == null || err.status == 0
                ? 'Fără conexiune. Verifică internetul și reîncarcă pagina.'
                : (err.message.isNotEmpty ? err.message : 'Contul nu poate scana acum.'))
            : 'Contul nu poate scana acum.';
      }
    } else if (_redirected401 && summary.hasValue) {
      _redirected401 = false;
    }

    final Widget body = accountError != null
        ? ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, wide ? 40 : 120 + bottom),
            children: [
              PaRise(
                child: Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: PaCard(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                        child: Column(children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
                            child: const Center(child: PaIcon('lock', color: Pa.b700)),
                          ),
                          const SizedBox(height: 12),
                          Text('Scanner recompense CVISOR', textAlign: TextAlign.center, style: PaType.h2),
                          const SizedBox(height: 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 380),
                            child: Text(accountError, textAlign: TextAlign.center, style: PaType.sub.copyWith(fontSize: 14)),
                          ),
                          const SizedBox(height: 12),
                          PaButton('Deconectează-te', kind: PaBtnKind.soft, busy: _leaving, onTap: _leaving ? null : _leave),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          )
        : widget.child;

    if (wide) {
      return ShellScope(
        hasTabbar: false,
        child: Scaffold(
          backgroundColor: Pa.ground,
          body: Column(children: [
            _PartnerWideBar(path: widget.path, width: width, leaving: _leaving, onLeave: _leave),
            Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: body)),
          ]),
        ),
      );
    }

    Widget tab((String, String, String) t) {
      final active = _isPartnerActive(widget.path, t.$1);
      final color = active ? Pa.b700 : Pa.soft;
      return Expanded(
        child: Semantics(
          selected: active,
          child: PaPressable(
            onTap: () => context.go(t.$1),
            semanticLabel: t.$2,
            scale: .94,
            child: ExcludeSemantics(
              child: SizedBox(
                height: 58,
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  PaIcon(t.$3, size: 22, color: color),
                  const SizedBox(height: 3),
                  Text(t.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(11, weight: FontWeight.w600, color: color)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    final scanActive = _isPartnerActive(widget.path, partnerScan);
    final scanCenter = Expanded(
      child: Semantics(
        selected: scanActive,
        child: PaPressable(
          onTap: () => context.go(partnerScan),
          semanticLabel: PartnerShell.scanTab.$2,
          child: ExcludeSemantics(
            child: raisedTab(Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  gradient: Pa.actionGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [BoxShadow(color: Color(0xBF2563EB), blurRadius: 26, spreadRadius: -10, offset: Offset(0, 14))],
                ),
                child: const Center(child: PaIcon('qr', size: 26, color: Colors.white)),
              ),
              const SizedBox(height: 3),
              Text(
                PartnerShell.scanTab.$2,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: PaType.text(11, weight: FontWeight.w600, color: scanActive ? Pa.b700 : Pa.soft),
              ),
            ])),
          ),
        ),
      ),
    );

    return ShellScope(
      hasTabbar: true,
      child: Scaffold(
        backgroundColor: Pa.ground,
        body: Stack(children: [
          Column(children: [
            PaPhoneBar(onHome: () => context.go(partnerHome), actions: const []),
            Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: body)),
          ]),
          // With the keyboard up the bar stays where it was, under it, instead of riding on top of the keys.
          if (MediaQuery.viewInsetsOf(context).bottom == 0) Positioned(
            left: 12,
            right: 12,
            bottom: 14 + bottom,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Container(
                  height: 70,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xF0FFFFFF),
                    borderRadius: BorderRadius.circular(26),
                    border: Border.all(color: Pa.b100),
                    boxShadow: const [BoxShadow(color: Color(0x73172B63), blurRadius: 40, spreadRadius: -18, offset: Offset(0, 16))],
                  ),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                    tab(PartnerShell.leftTabs[0]),
                    tab(PartnerShell.leftTabs[1]),
                    scanCenter,
                    tab(PartnerShell.rightTabs[0]),
                    tab(PartnerShell.rightTabs[1]),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// `.topbar` from 768px: glass pill bar with brand, the five partner links and the sign-out button.
class _PartnerWideBar extends StatelessWidget {
  const _PartnerWideBar({required this.path, required this.width, required this.leaving, required this.onLeave});
  final String path;
  final double width;
  final bool leaving;
  final VoidCallback onLeave;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final wideDesk = width >= 1024;
    const allTabs = [
      ...PartnerShell.leftTabs,
      PartnerShell.scanTab,
      ...PartnerShell.rightTabs,
    ];
    return Padding(
      padding: EdgeInsets.fromLTRB(wideDesk ? 36 : 28, top + (wideDesk ? 14 : 12), wideDesk ? 36 : 28, 0),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wideDesk ? 1240 : 960),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Container(
                height: wideDesk ? 64 : 60,
                padding: EdgeInsets.only(left: wideDesk ? 18 : 14, right: wideDesk ? 10 : 8),
                decoration: BoxDecoration(
                  color: const Color(0xD1FFFFFF),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Pa.b100),
                  boxShadow: const [BoxShadow(color: Color(0x59172B63), blurRadius: 34, spreadRadius: -18, offset: Offset(0, 12))],
                ),
                child: Row(children: [
                  const CvisorBulb(size: 40),
                  PaPressable(
                    onTap: () => context.go(partnerHome),
                    semanticLabel: 'CVISOR, acasă',
                    child: Text('CVISOR', style: PaType.disp(20, tracking: -.02, height: 1)),
                  ),
                  const Spacer(),
                  Flexible(
                    flex: 6,
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SlidingTabIndicator(index: allTabs.indexWhere((t) => _isPartnerActive(path, t.$1)), indicator: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)), tabs: [
                        for (final t in allTabs) () {
                          final active = _isPartnerActive(path, t.$1);
                          return Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Semantics(
                              selected: active,
                              child: PaPressable(
                                onTap: () => context.go(t.$1),
                                semanticLabel: t.$2,
                                child: Container(
                                  height: 44,
                                  padding: EdgeInsets.symmetric(horizontal: wideDesk ? 14 : 10),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    if (wideDesk) ...[PaIcon(t.$3, size: 18, color: active ? Pa.b700 : Pa.muted), const SizedBox(width: 8)],
                                    Text(t.$2, style: PaType.text(14, weight: FontWeight.w600, color: active ? Pa.b700 : Pa.muted)),
                                  ]),
                                ),
                              ),
                            ),
                          );
                        }(),
                      ]),
                    ),
                  ),
                  const Spacer(),
                  PaButton('Deconectează-te', icon: 'logout', kind: PaBtnKind.soft, size: PaBtnSize.sm, busy: leaving, onTap: leaving ? null : onLeave),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
