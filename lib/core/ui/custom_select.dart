import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import 'pa_icon.dart';

const _slate400 = Color(0xFF94A3B8);
const _slate700 = Color(0xFF334155);
const _slate800 = Color(0xFF1E293B);
const _slate200 = Color(0xFFE2E8F0);

/// CustomSelect (shared/components/ui/CustomSelect.tsx): a pill trigger and, under it, the white list
/// panel (rounded 16, slate-200 border, padding 6, at most 288 tall; it opens upwards when there is
/// no room below).
class CustomSelect extends StatefulWidget {
  const CustomSelect({super.key, required this.value, required this.options, required this.onChanged, required this.placeholder, this.size = 'md', this.enabled = true});
  final String? value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final String placeholder;
  /// sm: 36 tall, px-3; md: 44, px-4; lg: 48, px-5.
  final String size;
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
    setState(() => _open = true);
    final picked = await Navigator.of(context, rootNavigator: true).push<String>(_DropdownRoute(anchor: rect, options: widget.options, value: widget.value));
    if (mounted) setState(() => _open = false);
    if (picked != null) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.options.where((o) => o.$1 == widget.value).map((o) => o.$2).firstOrNull;
    final (h, px, fs) = switch (widget.size) { 'sm' => (36.0, 12.0, 14.0), 'lg' => (48.0, 20.0, 16.0), _ => (44.0, 16.0, 14.0) };
    return Opacity(
      opacity: widget.enabled ? 1 : .6,
      child: GestureDetector(
        onTap: widget.enabled ? _show : null,
        child: Container(
          key: _key,
          constraints: BoxConstraints(minHeight: h),
          padding: EdgeInsets.symmetric(horizontal: px - 1),
          decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(999),
            border: Border.all(color: _open ? const Color(0xFF3B82F6) : _slate200),
            boxShadow: [
              if (_open) const BoxShadow(color: Color(0x263B82F6), spreadRadius: 4),
              const BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1)),
            ],
          ),
          child: Row(children: [
            Expanded(child: Text(label ?? widget.placeholder, style: PaType.text(fs,
                weight: label == null ? FontWeight.w500 : FontWeight.w600, color: label == null ? _slate400 : _slate800, height: 1.375))),
            const SizedBox(width: 8),
            AnimatedRotation(turns: _open ? .5 : 0, duration: const Duration(milliseconds: 200),
                child: PaIcon('down', size: fs, color: _open ? Pa.b600 : _slate400, strokeWidth: 2)),
          ]),
        ),
      ),
    );
  }
}

class _DropdownRoute extends PopupRoute<String> {
  _DropdownRoute({required this.anchor, required this.options, required this.value});
  final Rect anchor;
  final List<(String, String)> options;
  final String? value;
  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => 'Închide';
  @override
  Duration get transitionDuration => const Duration(milliseconds: 150);

  @override
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> b) {
    final size = MediaQuery.sizeOf(context);
    const gap = 8.0;
    final below = size.height - anchor.bottom - gap - 12;
    final above = anchor.top - gap - 12;
    final up = below < 200 && above > below;
    final maxH = (up ? above : below).clamp(120.0, 288.0);
    return FadeTransition(
      opacity: a,
      child: Stack(children: [
        Positioned(
          left: anchor.left, width: anchor.width,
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
                  borderRadius: BorderRadius.circular(16), border: Border.all(color: _slate200),
                  boxShadow: const [
                    BoxShadow(color: Color(0x1A0F172A), blurRadius: 25, spreadRadius: -5, offset: Offset(0, 20)),
                    BoxShadow(color: Color(0x1A0F172A), blurRadius: 10, spreadRadius: -6, offset: Offset(0, 8)),
                  ],
                ),
                child: ListView(
                  shrinkWrap: true, padding: const EdgeInsets.all(6),
                  children: [for (final o in options) _Option(label: o.$2, selected: o.$1 == value, onTap: () => Navigator.of(context).pop(o.$1))],
                ),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

class _Option extends StatefulWidget {
  const _Option({required this.label, required this.selected, required this.onTap});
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
        child: GestureDetector(
          onTapDown: (_) => setState(() => _active = true),
          onTapCancel: () => setState(() => _active = false),
          onTap: widget.onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(color: _active ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Expanded(child: Text(widget.label, style: PaType.text(14, weight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                  color: widget.selected || _active ? Pa.b700 : _slate700, height: 1.375))),
              if (widget.selected) ...[const SizedBox(width: 8), const PaIcon('fiCheck', size: 14, color: Pa.b600, strokeWidth: 2)],
            ]),
          ),
        ),
      );
}
