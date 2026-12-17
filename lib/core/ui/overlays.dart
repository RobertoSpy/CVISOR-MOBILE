import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import 'pa_icon.dart';
import 'widgets.dart';

// react-hot-toast (top-center, white card, radius 8, the check / cross icon) and PaSheet.

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();
final List<OverlayEntry> _toasts = [];

/// toast.success / toast.error / toast(): a card at the top centre for 2 s (errors 4 s), like react-hot-toast.
void toast(String message, {bool error = false, bool success = false, Duration? duration}) {
  final overlay = rootNavigatorKey.currentState?.overlay;
  if (overlay == null) return;
  late OverlayEntry entry;
  final d = duration ?? Duration(milliseconds: error ? 4000 : 2000);
  entry = OverlayEntry(builder: (context) => _Toast(message: message, error: error, success: success, duration: d, index: _toasts.indexOf(entry), onDone: () {
        _toasts.remove(entry);
        entry.remove();
        for (final t in _toasts) { t.markNeedsBuild(); }
      }));
  _toasts.add(entry);
  overlay.insert(entry);
}

class _Toast extends StatefulWidget {
  const _Toast({required this.message, required this.error, required this.success, required this.duration, required this.index, required this.onDone});
  final String message;
  final bool error, success;
  final Duration duration;
  final int index;
  final VoidCallback onDone;
  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 350))..forward();
  Timer? _t;
  @override
  void initState() {
    super.initState();
    _t = Timer(widget.duration, () async {
      if (!mounted) return;
      await _c.reverse();
      widget.onDone();
    });
  }
  @override
  void dispose() { _t?.cancel(); _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top + 16 + widget.index.clamp(0, 4) * 58.0;
    final icon = widget.error
        ? Container(width: 20, height: 20, decoration: const BoxDecoration(color: Color(0xFFFF4B4B), shape: BoxShape.circle), child: const Icon(Icons.close_rounded, size: 14, color: Colors.white))
        : widget.success
            ? Container(width: 20, height: 20, decoration: const BoxDecoration(color: Color(0xFF61D345), shape: BoxShape.circle), child: const Icon(Icons.check_rounded, size: 14, color: Colors.white))
            : null;
    return Positioned(
      top: top, left: 16, right: 16,
      child: IgnorePointer(
        child: Center(
          child: FadeTransition(
            opacity: _c,
            child: ScaleTransition(
              scale: Tween(begin: 0.6, end: 1.0).animate(CurvedAnimation(parent: _c, curve: const Cubic(0.21, 1.02, 0.73, 1))),
              child: Material(
                color: Colors.transparent,
                child: Container(
                  constraints: const BoxConstraints(maxWidth: 350),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), boxShadow: const [
                    BoxShadow(color: Color(0x1A000000), blurRadius: 10, offset: Offset(0, 3)),
                    BoxShadow(color: Color(0x0D000000), blurRadius: 3, offset: Offset(0, 3)),
                  ]),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (icon != null) ...[icon, const SizedBox(width: 6)],
                    Flexible(child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                      child: Text(widget.message, textAlign: TextAlign.center, style: PaType.text(14, color: const Color(0xFF363636), height: 1.3)),
                    )),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// PaSheet: slides up on phones (radius 28 on top, grab, title 24 + close), a centred card from 768px.
Future<T?> showPaSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext sheetContext) builder, bool scrollable = true}) {
  final wide = MediaQuery.sizeOf(context).width >= 768;
  // Each sheet gets its own scroll identity. Multi-step flows can open a second
  // sheet immediately after the first; it must start at the top of its content.
  final scrollKey = UniqueKey();
  Widget body(BuildContext ctx) {
    final content = builder(ctx);
    final behavior = ScrollConfiguration.of(ctx);
    final scroll = SingleChildScrollView(
      key: scrollKey,
      primary: false,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.manual,
      padding: const EdgeInsets.only(bottom: 24),
      child: content,
    );
    return Material(
      color: Colors.white,
      borderRadius: wide ? BorderRadius.circular(28) : const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, wide ? 24 : 10, 16, MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (!wide) ...[
              Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Pa.b200, borderRadius: BorderRadius.circular(999)))),
              const SizedBox(height: 14),
            ],
            Row(children: [
              Expanded(child: Text(title, style: PaType.disp(24, height: 1.05))),
              PaIconButton('close', flat: true, label: 'Închide', onTap: () => Navigator.of(ctx).pop()),
            ]),
            const SizedBox(height: 14),
            if (scrollable)
              Flexible(
                child: ScrollConfiguration(
                  behavior: behavior.copyWith(dragDevices: {...behavior.dragDevices, PointerDeviceKind.mouse}),
                  child: scroll,
                ),
              )
            else
              Flexible(child: Padding(padding: const EdgeInsets.only(bottom: 24), child: content)),
          ]),
        ),
      ),
    );
  }
  if (wide) {
    return showGeneralDialog<T>(
      context: context, useRootNavigator: true, barrierDismissible: true, barrierLabel: 'Închide', barrierColor: const Color(0x61132A63),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, _, _) => Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 640, maxHeight: MediaQuery.sizeOf(ctx).height * 0.86), child: body(ctx))),
      transitionBuilder: (ctx, a, _, child) => FadeTransition(opacity: a, child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(CurvedAnimation(parent: a, curve: Pa.ease)), child: child)),
    );
  }
  return showModalBottomSheet<T>(
    context: context, useRootNavigator: true, isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.transparent,
    barrierColor: const Color(0x61132A63),
    constraints: BoxConstraints(maxWidth: 640, maxHeight: MediaQuery.sizeOf(context).height * 0.9),
    sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 480), curve: Cubic(0.22, 1.12, 0.36, 1), reverseDuration: Duration(milliseconds: 280)),
    builder: body,
  );
}

/// Keeps the action visible while a long form scrolls within the sheet.
class PaSheetFormBody extends StatelessWidget {
  const PaSheetFormBody({super.key, required this.child, required this.action});
  final Widget child, action;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Flexible(child: SingleChildScrollView(primary: false, child: child)),
      const SizedBox(height: 12),
      action,
    ],
  );
}

/// A confirmation in the sheet style; resolves true when the action is chosen.
/// `child`: something to look at before confirming (a drawn signature), under the message.
Future<bool> confirmSheet(BuildContext context, {required String title, String? message, required String confirm, String cancel = 'Anulează', bool danger = false, Widget? child}) async {
  final r = await showPaSheet<bool>(context, title: title, builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (message != null) ...[Text(message, style: PaType.text(14, color: Pa.muted, height: 1.45)), const SizedBox(height: 16)],
        if (child != null) ...[child, const SizedBox(height: 16)],
        Row(children: [
          PaButton(cancel, kind: PaBtnKind.soft, onTap: () => Navigator.of(ctx).pop(false)),
          const SizedBox(width: 10),
          Expanded(child: PaButton(confirm, kind: danger ? PaBtnKind.red : PaBtnKind.blue, size: PaBtnSize.lg, block: true, onTap: () => Navigator.of(ctx).pop(true))),
        ]),
      ]));
  return r == true;
}

/// A centred spinner for a page section that is loading.
class PaSpinner extends StatelessWidget {
  const PaSpinner({super.key, this.size = 28});
  final double size;
  @override
  Widget build(BuildContext context) => Center(child: Padding(
      padding: const EdgeInsets.all(24),
      child: SizedBox(width: size, height: size, child: const CircularProgressIndicator(strokeWidth: 2.5, color: Pa.b600))));
}

/// An empty state: icon in a soft square, title, text, optional action.
class PaEmpty extends StatelessWidget {
  const PaEmpty({super.key, this.icon = 'sparkle', required this.title, this.text, this.action, this.onAction});
  final String icon, title;
  final String? text, action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => PaCard(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
        child: Column(children: [
          PaIco(icon, size: 56),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: PaType.h3),
          if (text != null) ...[const SizedBox(height: 6), Text(text!, textAlign: TextAlign.center, style: PaType.text(14, color: Pa.muted, height: 1.45))],
          if (action != null) ...[const SizedBox(height: 14), PaButton(action!, onTap: onAction)],
        ]),
      );
}

/// The page placeholder (PaContentSkeleton): eyebrow, title, a hero card, two tiles, two rows.
class PaContentSkeleton extends StatelessWidget {
  const PaContentSkeleton({super.key});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          FractionallySizedBox(widthFactor: .38, child: const PaSkeleton(height: 14, radius: 7)),
          const SizedBox(height: 10),
          FractionallySizedBox(widthFactor: .72, child: const PaSkeleton(height: 34, radius: 12)),
          const SizedBox(height: 16),
          const PaSkeleton(height: 168),
          const SizedBox(height: 16),
          const Row(children: [Expanded(child: PaSkeleton(height: 96, radius: 18)), SizedBox(width: 12), Expanded(child: PaSkeleton(height: 96, radius: 18))]),
          const SizedBox(height: 16),
          const PaSkeleton(height: 84, radius: 18),
          const SizedBox(height: 16),
          const PaSkeleton(height: 84, radius: 18),
        ]),
      );
}

/// A load error with a retry.
class PaError extends StatelessWidget {
  const PaError({super.key, this.message, this.onRetry});
  final String? message;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => PaEmpty(icon: 'help', title: 'Nu am putut încărca datele', text: message, action: onRetry == null ? null : 'Încearcă din nou', onAction: onRetry);
}

/// Text with **bold** runs, for dictionary strings that carry <b> or ** markers.
class RichLine extends StatelessWidget {
  const RichLine(this.text, {super.key, this.style, this.boldStyle, this.textAlign});
  final String text;
  final TextStyle? style, boldStyle;
  final TextAlign? textAlign;
  @override
  Widget build(BuildContext context) {
    final base = style ?? DefaultTextStyle.of(context).style;
    final parts = text.split(RegExp(r'\*\*|</?b>|</?strong>'));
    return Text.rich(TextSpan(children: [
      for (var i = 0; i < parts.length; i++)
        TextSpan(text: parts[i], style: i.isOdd ? (boldStyle ?? base.copyWith(fontWeight: FontWeight.w700, fontVariations: const [FontVariation('wght', 700)])) : base),
    ]), textAlign: textAlign);
  }
}

/// Chevron used by the iconography (`chev`).
const chevron = PaIcon('chevron', size: 20, color: Pa.b300);
