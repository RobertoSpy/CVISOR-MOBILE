import 'package:flutter/material.dart';

import '../theme/tokens.dart';
import '../theme/type.dart';
import 'pa_icon.dart';
import 'shell.dart' show ShellScope;
import 'motion.dart';

const _slate400 = Color(0xFF94A3B8);
const _slate700 = Color(0xFF334155);
const _slate800 = Color(0xFF1E293B);
const _slate200 = Color(0xFFE2E8F0);

/// CustomSelect (shared/components/ui/CustomSelect.tsx): a pill trigger and, under it, the white list
/// panel (rounded 16, slate-200 border, padding 6, at most 288 tall; it opens upwards when there is
/// no room below).
class CustomSelect extends StatefulWidget {
  const CustomSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.placeholder,
    this.size = 'md',
    this.field = false,
    this.enabled = true,
  });
  final String? value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final String placeholder;

  /// sm: 36 tall, px-3; md: 44, px-4; lg: 48, px-5.
  final String size;
  final bool field;
  final bool enabled;
  @override
  State<CustomSelect> createState() => _CustomSelectState();
}

class _CustomSelectState extends State<CustomSelect> {
  final _key = GlobalKey();
  bool _open = false;

  Future<void> _show() async {
    final box = _key.currentContext!.findRenderObject() as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    // The list may not run under what covers the screen's edges: the floating tab bar, the phone's
    // gesture bar or the keyboard below, the status bar above.
    final mq = MediaQuery.of(context);
    final bars = (ShellScope.tabbarOf(context) ? 96.0 : 0.0) + mq.padding.bottom;
    // The keyboard covers the tab bar when it is up, so only the larger of the two counts.
    final bottom = mq.viewInsets.bottom > bars ? mq.viewInsets.bottom : bars;
    setState(() => _open = true);
    final picked = await Navigator.of(context, rootNavigator: true)
        .push<String>(
          _DropdownRoute(
            anchor: rect,
            options: widget.options,
            value: widget.value,
            reserveTop: mq.padding.top,
            reserveBottom: bottom,
          ),
        );
    if (mounted) setState(() => _open = false);
    if (picked != null) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.options
        .where((o) => o.$1 == widget.value)
        .map((o) => o.$2)
        .firstOrNull;
    final (h, px, fs) = widget.field
        ? (48.0, 15.0, 15.0)
        : switch (widget.size) {
            'sm' => (36.0, 12.0, 14.0),
            'lg' => (48.0, 20.0, 16.0),
            _ => (44.0, 16.0, 14.0),
          };
    return Opacity(
      opacity: widget.enabled ? 1 : .6,
      child: PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
        onTap: widget.enabled ? _show : null,
        child: Container(
          key: _key,
          constraints: BoxConstraints(minHeight: h),
          padding: EdgeInsets.symmetric(horizontal: px - 1),
          decoration: BoxDecoration(
            color: widget.field ? const Color(0xFFFBFDFF) : Colors.white,
            borderRadius: BorderRadius.circular(widget.field ? 14 : 999),
            border: Border.all(
              color: widget.field
                  ? (_open ? Pa.b600 : Pa.b100)
                  : (_open ? const Color(0xFF3B82F6) : _slate200),
            ),
            boxShadow: [
              if (widget.field && _open)
                const BoxShadow(color: Pa.b100, spreadRadius: 3),
              if (!widget.field && _open)
                const BoxShadow(color: Color(0x263B82F6), spreadRadius: 4),
              if (!widget.field)
                const BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
            ],
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label ?? widget.placeholder,
                  style: PaType.text(
                    fs,
                    weight: widget.field || label == null
                        ? FontWeight.w500
                        : FontWeight.w600,
                    color: widget.field
                        ? Pa.ink
                        : label == null
                        ? _slate400
                        : _slate800,
                    height: 1.375,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              AnimatedRotation(
                turns: _open ? .5 : 0,
                duration: const Duration(milliseconds: 200),
                child: widget.field
                    ? CustomPaint(
                        size: const Size(10, 5),
                        painter: _FieldCaret(_open ? Pa.b600 : Pa.soft),
                      )
                    : PaIcon('down', size: fs, color: _open ? Pa.b600 : _slate400, strokeWidth: 2),
              ),
            ],
          ),
        ),
      )),
    );
  }
}

class _FieldCaret extends CustomPainter {
  const _FieldCaret(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final triangle = Path()
      ..moveTo(0, 0)
      ..lineTo(size.width, 0)
      ..lineTo(size.width / 2, size.height)
      ..close();
    canvas.drawPath(triangle, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_FieldCaret oldDelegate) => oldDelegate.color != color;
}

class _DropdownRoute extends PopupRoute<String> {
  _DropdownRoute({
    required this.anchor,
    required this.options,
    required this.value,
    this.reserveTop = 0,
    this.reserveBottom = 0,
  });
  final Rect anchor;
  final List<(String, String)> options;
  final String? value;
  final double reserveTop, reserveBottom;

  /// One option row: 10 + 19.25 (14 px at 1.375) + 10.
  static const _rowHeight = 39.25;
  ScrollController? _scroll;

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Închide';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> a,
    Animation<double> b,
  ) {
    final size = MediaQuery.sizeOf(context);
    const gap = 8.0, edge = 12.0;
    final below = size.height - reserveBottom - anchor.bottom - gap - edge;
    final above = anchor.top - reserveTop - gap - edge;
    // The whole list (padding 6 above and below), never taller than 288.
    final listH = (options.length * _rowHeight + 12).clamp(0.0, 288.0);
    // Below while it fits there; above when it does not and there is more room above.
    final up = below < listH && above > below;
    final maxH = (up ? above : below).clamp(listH < 120 ? listH : 120.0, 288.0);
    final overflows = options.length * _rowHeight + 12 > maxH;
    // The selected option starts in view.
    final selected = options.indexWhere((o) => o.$1 == value);
    _scroll ??= ScrollController(
      initialScrollOffset: overflows && selected > 0
          ? (selected * _rowHeight - (maxH - _rowHeight) / 2).clamp(0.0, double.infinity)
          : 0,
    );
    return FadeTransition(
      opacity: a,
      child: Stack(
        children: [
          Positioned(
            left: anchor.left,
            width: anchor.width,
            top: up ? null : anchor.bottom + gap,
            bottom: up ? size.height - anchor.top + gap : null,
            child: ScaleTransition(
              scale: Tween(begin: .95, end: 1.0).animate(a),
              alignment: up ? Alignment.bottomCenter : Alignment.topCenter,
              child: Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  constraints: BoxConstraints(maxHeight: maxH, minWidth: 192),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: _slate200),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A0F172A),
                        blurRadius: 25,
                        spreadRadius: -5,
                        offset: Offset(0, 20),
                      ),
                      BoxShadow(
                        color: Color(0x1A0F172A),
                        blurRadius: 10,
                        spreadRadius: -6,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  // A visible thumb when there are more options than room, so the list reads as scrollable.
                  child: RawScrollbar(
                    controller: _scroll,
                    thumbVisibility: overflows,
                    thickness: 4,
                    radius: const Radius.circular(2),
                    thumbColor: _slate400,
                    mainAxisMargin: 8,
                    crossAxisMargin: 3,
                    child: ListView(
                      controller: _scroll,
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(6),
                      children: [
                        for (final o in options)
                          _Option(
                            label: o.$2,
                            selected: o.$1 == value,
                            onTap: () => Navigator.of(context).pop(o.$1),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatefulWidget {
  const _Option({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  State<_Option> createState() => _OptionState();
}

class _OptionState extends State<_Option> {
  bool _active = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _active = true),
    onExit: (_) => setState(() => _active = false),
    child: PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
      onTapDown: (_) => setState(() => _active = true),
      onTapCancel: () => setState(() => _active = false),
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _active ? Pa.b50 : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                widget.label,
                style: PaType.text(
                  14,
                  weight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                  color: widget.selected || _active ? Pa.b700 : _slate700,
                  height: 1.375,
                ),
              ),
            ),
            if (widget.selected) ...[
              const SizedBox(width: 8),
              const PaIcon('fiCheck', size: 14, color: Pa.b600, strokeWidth: 2),
            ],
          ],
        ),
      ),
    )),
  );
}
