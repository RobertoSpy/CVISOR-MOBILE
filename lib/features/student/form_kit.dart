import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart' show ShellScope;
import '../../core/ui/widgets.dart';
import 'more_kit.dart';
import '../../core/ui/motion.dart';
import '../../core/format.dart';

// The shared form controls of the web app as they look inside the student shell (`.pa.nx-theme`):
// FormField, Input / Textarea (`.ui-control`), Button secondary / ghost (`.ui-button-*`), the searchable
// CustomSelect, CustomDatePicker and the Tailwind checkbox the profile editors use.

const slate50 = Color(0xFFF8FAFC), slate100 = Color(0xFFF1F5F9), slate200 = Color(0xFFE2E8F0), slate300 = Color(0xFFCBD5E1),
    slate400 = Color(0xFF94A3B8), slate500 = Color(0xFF64748B), slate600 = Color(0xFF475569), slate700 = Color(0xFF334155),
    slate800 = Color(0xFF1E293B), slate900 = Color(0xFF0F172A), gray700 = Color(0xFF374151);

/// FormField: the label (14/600 gray-700, the pen icon, a red dot when required), the control, the error.
class UiField extends StatelessWidget {
  const UiField({super.key, required this.label, required this.child, this.required = false, this.error, this.icon = true});
  final String label;
  final Widget child;
  final bool required;
  final String? error;
  final bool icon;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 6),
          child: Row(children: [
            if (icon) ...[const MoreIcon('fiEdit3', size: 14, color: slate400), const SizedBox(width: 6)],
            Flexible(child: Text(label, style: PaType.text(14, weight: FontWeight.w600, color: gray700, height: 20 / 14))),
            if (required) ...[const SizedBox(width: 6), Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFF87171), shape: BoxShape.circle))],
          ]),
        ),
        child,
        ExpandableSection(open: error != null, alignment: Alignment.topLeft, child: error == null ? const SizedBox.shrink()
            : Padding(padding: const EdgeInsets.only(left: 4, top: 6), child: Text(error!, style: PaType.text(12, weight: FontWeight.w500, color: const Color(0xFFEF4444), height: 16 / 12)))),
      ]);
}

/// The LABEL of the contract dialogs: 12/700 uppercase, tracking-wider, slate-700, 6 below.
class UiCapsLabel extends StatelessWidget {
  const UiCapsLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: slate700, tracking: .6, height: 16 / 12)),
      );
}

/// `.ui-control` (Input / Textarea) in the app: white .85, b100 border, radius 14, 44 tall, 14px text;
/// focus: blue-600 border with a 4px blue ring.
class UiInput extends StatefulWidget {
  const UiInput({super.key, this.controller, this.hint, this.maxLength, this.enabled = true, this.keyboard, this.lines = 1, this.onChanged,
      this.invalid = false, this.autofill, this.capitalization = TextCapitalization.none, this.padding, this.upper = false, this.autocorrect = true});
  final TextEditingController? controller;
  final String? hint;
  final int? maxLength;
  final bool enabled, invalid, upper, autocorrect;
  final TextInputType? keyboard;
  /// Rows of a textarea (2 by default in a browser); 1 is an input.
  final int lines;
  final ValueChanged<String>? onChanged;
  final Iterable<String>? autofill;
  final TextCapitalization capitalization;
  final EdgeInsets? padding;
  @override
  State<UiInput> createState() => _UiInputState();
}

class _UiInputState extends State<UiInput> {
  final _focus = FocusNode();
  @override
  void initState() { super.initState(); _focus.addListener(() => setState(() {})); }
  @override
  void dispose() { _focus.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final on = _focus.hasFocus;
    final border = widget.invalid ? const Color(0xFFEF4444) : on ? Pa.b600 : Pa.b100;
    final style = PaType.text(14, color: slate900, height: 20 / 14);
    return Opacity(
      opacity: widget.enabled ? 1 : .6,
      child: AnimatedContainer(
        duration: Motion.of(context, const Duration(milliseconds: 200)),
        constraints: const BoxConstraints(minHeight: 44),
        decoration: BoxDecoration(
          color: on ? Colors.white : const Color(0xD9FFFFFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: border),
          boxShadow: on ? const [BoxShadow(color: Color(0x242563EB), spreadRadius: 4)] : const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))],
        ),
        padding: widget.padding ?? const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        alignment: Alignment.centerLeft,
        child: TextField(
          controller: widget.controller, focusNode: _focus, enabled: widget.enabled, keyboardType: widget.keyboard,
          minLines: widget.lines, maxLines: widget.lines, onChanged: widget.onChanged, autofillHints: widget.autofill,
          textCapitalization: widget.upper ? TextCapitalization.characters : widget.capitalization, autocorrect: widget.autocorrect,
          inputFormatters: [if (widget.maxLength != null) LengthLimitingTextInputFormatter(widget.maxLength)],
          style: style,
          decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: widget.hint, hintStyle: style.copyWith(color: slate500)),
        ),
      ),
    );
  }
}

/// `.ui-button` secondary (white, slate-200 border, shadow-sm) / ghost (no surface); `sm` is 36 tall.
class UiButton extends StatelessWidget {
  const UiButton(this.label, {super.key, this.onTap, this.ghost = false, this.small = false, this.block = false, this.color = slate900, this.icon, this.danger = false, this.primary = false, this.busy = false});
  final String label;
  final VoidCallback? onTap;
  final bool ghost, small, block, danger, primary, busy;
  final Color color;
  final Widget? icon;
  @override
  Widget build(BuildContext context) {
    final fg = danger || primary ? Colors.white : color;
    final enabled = onTap != null && !busy;
    return Opacity(
      opacity: enabled ? 1 : .5,
      child: PaPressable(
        onTap: enabled ? onTap : null, semanticLabel: label,
        child: Container(
          constraints: BoxConstraints(minHeight: small ? 36 : 44),
          width: block ? double.infinity : null,
          padding: EdgeInsets.symmetric(horizontal: small ? 12 : 20, vertical: small ? 8 : 10),
          decoration: BoxDecoration(
            color: danger ? const Color(0xFFE11D48) : primary ? null : ghost ? Colors.transparent : Colors.white,
            gradient: primary ? Pa.brandGradient : null,
            borderRadius: BorderRadius.circular(999),
            border: ghost || danger || primary ? null : Border.all(color: slate200),
            boxShadow: ghost || danger ? null : primary
                ? const [BoxShadow(color: Color(0x8C2563EB), blurRadius: 16, spreadRadius: -6, offset: Offset(0, 6))]
                : const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
          ),
          child: Row(mainAxisSize: block ? MainAxisSize.max : MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
            if (busy) ...[SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: fg)), const SizedBox(width: 8)]
            else if (icon != null) ...[icon!, const SizedBox(width: 8)],
            Flexible(child: Text(label, textAlign: TextAlign.center, style: PaType.text(small ? 12 : 14, weight: FontWeight.w600, color: fg, height: small ? 16 / 12 : 20 / 14))),
          ]),
        ),
      ),
    );
  }
}

/// The Tailwind checkbox (16px, slate-300 border, blue-600 when checked) with its label (14/500 slate-700).
class UiCheck extends StatelessWidget {
  const UiCheck({super.key, required this.value, required this.onChanged, required this.label, this.boxSize = 16, this.labelColor = slate700, this.weight = FontWeight.w500});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  final double boxSize;
  final Color labelColor;
  final FontWeight weight;
  @override
  Widget build(BuildContext context) => Semantics(
        checked: value, label: label,
        child: PaPressable(
          onTap: () => onChanged(!value),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                width: boxSize, height: boxSize,
                decoration: BoxDecoration(color: value ? Pa.b600 : Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: value ? Pa.b600 : slate300)),
                child: MorphIcon(child: value
                    ? Center(key: const ValueKey(true), child: PaIcon('fiCheck', size: boxSize - 4, color: Colors.white, strokeWidth: 3))
                    : const SizedBox.shrink(key: ValueKey(false))),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(label, style: PaType.text(14, weight: weight, color: labelColor, height: 20 / 14))),
            ]),
          ),
        ),
      );
}

/// The pill trigger of CustomSelect / CustomDatePicker (white, slate-200 border; open: blue-500 + ring).
class _Pill extends StatelessWidget {
  const _Pill({required this.child, required this.open});
  final Widget child;
  final bool open;
  static const minHeight = 44.0, padX = 16.0;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.of(context, const Duration(milliseconds: 200)),
        constraints: const BoxConstraints(minHeight: minHeight),
        padding: const EdgeInsets.symmetric(horizontal: padX - 1, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(999),
          border: Border.all(color: open ? const Color(0xFF3B82F6) : slate200),
          boxShadow: [
            if (open) const BoxShadow(color: Color(0x263B82F6), spreadRadius: 4),
            const BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1)),
          ],
        ),
        alignment: Alignment.centerLeft,
        child: child,
      );
}

String foldSearch(String s) {
  var v = s.toLowerCase();
  const from = 'ăâîșşțţáàäéèëíïóöúüçñ';
  const to = 'aaissttaaaeeeiioouucn';
  for (var i = 0; i < from.length; i++) { v = v.replaceAll(from[i], to[i]); }
  return v;
}

/// CustomSelect with `searchable`: the pill, and under it the panel with a search field and the list.
class SearchSelect extends ConsumerStatefulWidget {
  const SearchSelect({super.key, required this.value, required this.options, required this.onChanged, required this.placeholder,
      this.searchPlaceholder, this.emptyMessage, this.enabled = true, this.search = true});
  final String? value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  final String placeholder;
  final String? searchPlaceholder, emptyMessage;
  final bool enabled, search;
  @override
  ConsumerState<SearchSelect> createState() => _SearchSelectState();
}

class _SearchSelectState extends ConsumerState<SearchSelect> {
  final _key = GlobalKey();
  bool _open = false;

  Future<void> _show() async {
    final box = _key.currentContext!.findRenderObject() as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    setState(() => _open = true);
    final picked = await Navigator.of(context, rootNavigator: true).push<String>(_PanelRoute(
      anchor: rect, edges: _PanelRoute.edgesOf(context), builder: (ctx) => _SearchPanel(options: widget.options, value: widget.value, search: widget.search,
          searchPlaceholder: widget.searchPlaceholder, emptyMessage: widget.emptyMessage ?? ''),
    ));
    if (mounted) setState(() => _open = false);
    if (picked != null) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.options.where((o) => o.$1 == widget.value).map((o) => o.$2).firstOrNull;
    return Opacity(
      opacity: widget.enabled ? 1 : .6,
      child: PressScale(enabled: widget.enabled, child: GestureDetector(behavior: HitTestBehavior.opaque, 
        onTap: widget.enabled ? _show : null,
        child: KeyedSubtree(key: _key, child: _Pill(open: _open, child: Row(children: [
          Expanded(child: Text(label ?? widget.placeholder, style: PaType.text(14,
              weight: label == null ? FontWeight.w500 : FontWeight.w600, color: label == null ? slate400 : slate800, height: 1.375))),
          const SizedBox(width: 8),
          MorphChevron(open: _open, child: PaIcon('down', size: 14, color: _open ? Pa.b600 : slate400, strokeWidth: 2)),
        ]))),
      )),
    );
  }
}

class _SearchPanel extends StatefulWidget {
  const _SearchPanel({required this.options, required this.value, required this.search, this.searchPlaceholder, required this.emptyMessage});
  final List<(String, String)> options;
  final String? value;
  final bool search;
  final String? searchPlaceholder;
  final String emptyMessage;
  @override
  State<_SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<_SearchPanel> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final items = widget.options.where((o) => !widget.search || foldSearch(o.$2).contains(foldSearch(_q.trim()))).toList();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.search) Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Container(
          height: 40, padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: slate50, borderRadius: BorderRadius.circular(12), border: Border.all(color: slate200)),
          child: Row(children: [
            const MoreIcon('fiSearch', size: 14, color: slate400),
            const SizedBox(width: 8),
            Expanded(child: TextField(
              autofocus: true, onChanged: (v) => setState(() => _q = v),
              style: PaType.text(14, color: slate900, height: 1.3),
              decoration: InputDecoration(isCollapsed: true, border: InputBorder.none, hintText: widget.searchPlaceholder, hintStyle: PaType.text(14, color: slate400, height: 1.3)),
            )),
          ]),
        ),
      ),
      if (items.isEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Text(widget.emptyMessage, style: PaType.text(14, color: slate500)))
      else Flexible(child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
        for (final o in items) _Option(label: o.$2, selected: o.$1 == widget.value, onTap: () => Navigator.of(context).pop(o.$1)),
      ])),
    ]);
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
  Widget build(BuildContext context) => PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
        onTapDown: (_) => setState(() => _active = true),
        onTapCancel: () => setState(() => _active = false),
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(color: _active ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(12)),
          child: Row(children: [
            Expanded(child: Text(widget.label, style: PaType.text(14, weight: widget.selected ? FontWeight.w700 : FontWeight.w500,
                color: widget.selected || _active ? Pa.b700 : slate700, height: 1.375))),
            if (widget.selected) ...[const SizedBox(width: 8), const PaIcon('fiCheck', size: 14, color: Pa.b600, strokeWidth: 2)],
          ]),
        ),
      ));
}

/// A popover under (or over) an anchor: the white rounded panel of the dropdowns and the calendar.
class _PanelRoute extends PopupRoute<String> {
  _PanelRoute({required this.anchor, required this.builder, this.edges = EdgeInsets.zero, this.width, this.radius = 16, this.padding = 6, this.maxHeight = 288});
  final Rect anchor;
  final WidgetBuilder builder;
  /// What covers the screen's edges where the panel opens from: the status bar above; the floating tab bar
  /// and the phone's gesture bar below. Read from the anchor's context, since the route sits above the shell.
  final EdgeInsets edges;
  final double? width;
  final double radius, padding, maxHeight;

  static EdgeInsets edgesOf(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return EdgeInsets.only(top: pad.top, bottom: (ShellScope.tabbarOf(context) ? 96.0 : 0.0) + pad.bottom);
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
  Widget buildPage(BuildContext context, Animation<double> a, Animation<double> b) {
    final size = MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    const gap = 8.0;
    // The keyboard covers the tab bar when it is up, so only the larger of the two counts.
    final below = size.height - (keyboard > edges.bottom ? keyboard : edges.bottom) - anchor.bottom - gap - 12;
    final above = anchor.top - edges.top - gap - 12;
    // Below while the panel fits there; above when it does not and there is more room above.
    final up = below < (maxHeight < 300 ? maxHeight : 300) && above > below;
    final maxH = (up ? above : below).clamp(120.0, maxHeight);
    final w = width ?? anchor.width;
    final left = (anchor.left).clamp(16.0, size.width - 16 - w).toDouble();
    return FadeTransition(
      opacity: a,
      child: Stack(children: [
        Positioned(
          left: left, width: w,
          top: up ? null : anchor.bottom + gap,
          bottom: up ? size.height - anchor.top + gap : null,
          child: ScaleTransition(
            scale: Tween(begin: .95, end: 1.0).animate(a),
            alignment: up ? Alignment.bottomCenter : Alignment.topCenter,
            child: Material(
              color: Colors.white, borderRadius: BorderRadius.circular(radius),
              child: Container(
                constraints: BoxConstraints(maxHeight: maxH),
                padding: EdgeInsets.all(padding),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radius), border: Border.all(color: slate200), boxShadow: const [
                  BoxShadow(color: Color(0x1A0F172A), blurRadius: 25, spreadRadius: -5, offset: Offset(0, 20)),
                  BoxShadow(color: Color(0x1A0F172A), blurRadius: 10, spreadRadius: -6, offset: Offset(0, 8)),
                ]),
                child: builder(context),
              ),
            ),
          ),
        ),
      ]),
    );
  }
}

/// CustomDatePicker: the pill with the calendar icon and "05 ian. 2024"; the month grid in a popover.
class UiDatePicker extends ConsumerStatefulWidget {
  const UiDatePicker({super.key, required this.value, required this.onChanged, this.minDate, this.maxDate, this.placeholder, this.required = false});
  final String value;
  final ValueChanged<String> onChanged;
  final String? minDate, maxDate, placeholder;
  final bool required;
  @override
  ConsumerState<UiDatePicker> createState() => _UiDatePickerState();
}

String _pad(int n) => n.toString().padLeft(2, '0');
String _iso(int y, int m, int d) => '$y-${_pad(m + 1)}-${_pad(d)}';
(int, int, int)? _parse(String? iso) {
  final m = iso == null ? null : RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(iso);
  return m == null ? null : (int.parse(m[1]!), int.parse(m[2]!) - 1, int.parse(m[3]!));
}
/// Today in Romania, whatever the phone's own zone says.
String _todayIso() => bucharestDay();

class _UiDatePickerState extends ConsumerState<UiDatePicker> {
  final _key = GlobalKey();
  bool _open = false;

  Future<void> _show() async {
    final box = _key.currentContext!.findRenderObject() as RenderBox;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final today = _todayIso();
    final start = widget.value.isNotEmpty ? widget.value : (widget.minDate != null && today.compareTo(widget.minDate!) < 0 ? widget.minDate! : today);
    setState(() => _open = true);
    final picked = await Navigator.of(context, rootNavigator: true).push<String>(_PanelRoute(
      anchor: rect, edges: _PanelRoute.edgesOf(context), width: 304, radius: 24, padding: 16, maxHeight: 460,
      builder: (ctx) => _Calendar(value: widget.value, focused: start, minDate: widget.minDate, maxDate: widget.maxDate, required: widget.required),
    ));
    if (mounted) setState(() => _open = false);
    if (picked != null) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final months = d.list('datePicker.months');
    final sel = _parse(widget.value);
    final display = sel == null || months.length < 12 ? '' : '${_pad(sel.$3)} ${months[sel.$2].substring(0, 3).toLowerCase()}. ${sel.$1}';
    return PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
      onTap: _show,
      child: KeyedSubtree(key: _key, child: _Pill(open: _open, child: Row(children: [
        MoreIcon('fiCalendar', size: 14, color: _open || widget.value.isNotEmpty ? Pa.b600 : slate400),
        const SizedBox(width: 10),
        Expanded(child: Text(display.isNotEmpty ? display : (widget.placeholder ?? d.t('datePicker.pick')), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: PaType.text(14, weight: display.isNotEmpty ? FontWeight.w600 : FontWeight.w500, color: display.isNotEmpty ? slate800 : slate400, height: 20 / 14))),
        if (widget.value.isNotEmpty && !widget.required) Semantics(
          button: true, label: d.t('datePicker.clear'),
          child: PressScale(child: GestureDetector(onTap: () => widget.onChanged(''), behavior: HitTestBehavior.opaque,
              child: const SizedBox(width: 24, height: 24, child: Center(child: MoreIcon('fiX', size: 14, color: slate400))))),
        ),
      ]))),
    ));
  }
}

class _Calendar extends ConsumerStatefulWidget {
  const _Calendar({required this.value, required this.focused, this.minDate, this.maxDate, required this.required});
  final String value, focused;
  final String? minDate, maxDate;
  final bool required;
  @override
  ConsumerState<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends ConsumerState<_Calendar> {
  late String _focused = widget.focused;
  bool _disabled(String iso) => (widget.minDate != null && widget.minDate!.isNotEmpty && iso.compareTo(widget.minDate!) < 0)
      || (widget.maxDate != null && widget.maxDate!.isNotEmpty && iso.compareTo(widget.maxDate!) > 0);

  void _shift(int delta) {
    final f = _parse(_focused)!;
    final target = DateTime(f.$1, f.$2 + 1 + delta, 1);
    final last = DateTime(target.year, target.month + 1, 0).day;
    setState(() => _focused = _iso(target.year, target.month - 1, f.$3 < last ? f.$3 : last));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final months = d.list('datePicker.months');
    final days = d.list('datePicker.days');
    final f = _parse(_focused)!;
    final first = DateTime(f.$1, f.$2 + 1, 1);
    final lead = (first.weekday + 6) % 7;
    final count = DateTime(f.$1, f.$2 + 2, 0).day;
    final cells = <String?>[...List.filled(lead, null), for (var i = 1; i <= count; i++) _iso(f.$1, f.$2, i)];
    final today = _todayIso();
    int y(String? s) => _parse(s)?.$1 ?? 0;
    final minYear = [1950, if (y(widget.value) > 0) y(widget.value), if (y(widget.minDate) > 0) y(widget.minDate), if (y(widget.maxDate) > 0) y(widget.maxDate)].reduce((a, b) => a < b ? a : b);
    final maxYear = [DateTime.now().year + 10, y(widget.value), y(widget.minDate), y(widget.maxDate)].reduce((a, b) => a > b ? a : b);
    Widget round(String icon, String label, VoidCallback onTap) => Semantics(button: true, label: label, child: PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap,
        child: SizedBox(width: 36, height: 36, child: Center(child: MoreIcon(icon, size: 16, color: slate600))))));
    return SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        round('fiChevronLeft', d.t('datePicker.prev'), () => _shift(-1)),
        Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(months.length > f.$2 ? months[f.$2] : '', style: PaType.text(14, weight: FontWeight.w700, color: slate900)),
          const SizedBox(width: 8),
          SizedBox(width: 92, child: SearchSelect(
            value: '${f.$1}', search: false, placeholder: d.t('datePicker.year'),
            options: [for (var yy = maxYear; yy >= minYear; yy--) ('$yy', '$yy')],
            onChanged: (v) {
              final year = int.parse(v);
              final last = DateTime(year, f.$2 + 2, 0).day;
              setState(() => _focused = _iso(year, f.$2, f.$3 < last ? f.$3 : last));
            },
          )),
        ])),
        round('fiChevronRight', d.t('datePicker.next'), () => _shift(1)),
      ]),
      const SizedBox(height: 12),
      Row(children: [for (final day in days) Expanded(child: Padding(padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(day.toUpperCase(), textAlign: TextAlign.center, style: PaType.text(12, weight: FontWeight.w700, color: slate400, tracking: .3, height: 16 / 12))))]),
      const SizedBox(height: 4),
      DirectionalSwitcher(
        index: f.$1 * 12 + f.$2,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (var r = 0; r < (cells.length / 7).ceil(); r++) Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              for (var c = 0; c < 7; c++) ...[
                if (c > 0) const SizedBox(width: 4),
                Expanded(child: () {
                  final i = r * 7 + c;
                  final iso = i < cells.length ? cells[i] : null;
                  if (iso == null) return const SizedBox(height: 36);
                  final disabled = _disabled(iso);
                  final selected = iso == widget.value;
                  final isToday = iso == today;
                  return PressScale(enabled: !disabled, child: GestureDetector(behavior: HitTestBehavior.opaque, 
                    onTap: disabled ? null : () => Navigator.of(context).pop(iso),
                    child: Container(
                      height: 36, alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: selected ? Pa.b600 : Colors.transparent, shape: BoxShape.circle,
                        border: isToday && !selected ? Border.all(color: const Color(0xFF34D399)) : null,
                        boxShadow: selected ? const [BoxShadow(color: Color(0x4D2563EB), blurRadius: 6, offset: Offset(0, 4))] : null,
                      ),
                      child: Text('${int.parse(iso.substring(8))}', style: PaType.text(14, weight: FontWeight.w600,
                          color: selected ? Colors.white : disabled ? slate300 : isToday ? Pa.e600 : slate700, height: 1)),
                    ),
                  ));
                }()),
              ],
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.only(top: 12),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: slate100))),
        child: Row(children: [
          Opacity(opacity: _disabled(today) ? .4 : 1, child: PressScale(enabled: !_disabled(today), child: GestureDetector(behavior: HitTestBehavior.opaque, 
            onTap: _disabled(today) ? null : () => Navigator.of(context).pop(today),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(d.t('datePicker.today'), style: PaType.text(14, weight: FontWeight.w700, color: Pa.b600))),
          ))),
          const Spacer(),
          if (widget.value.isNotEmpty && !widget.required) PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
            onTap: () => Navigator.of(context).pop(''),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), child: Text(d.t('datePicker.clear'), style: PaType.text(14, weight: FontWeight.w600, color: slate500))),
          )),
        ]),
      ),
    ]));
  }
}

/// `.ui-modal` with a `.ui-card` inside (radius 28 in the app): a centred card over the dimmed page.
Future<T?> showUiModal<T>(BuildContext context, {required WidgetBuilder builder, bool dismissible = true, EdgeInsets padding = const EdgeInsets.all(24)}) {
  return showGeneralDialog<T>(
    context: context, useRootNavigator: true, barrierDismissible: dismissible, barrierLabel: 'Închide', barrierColor: const Color(0xA60F172A),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, _, _) => SafeArea(child: Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: Center(child: Material(
        color: Colors.white, borderRadius: BorderRadius.circular(28), clipBehavior: Clip.antiAlias, elevation: 0,
        shadowColor: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Color(0x80132A63), blurRadius: 60, spreadRadius: -30, offset: Offset(0, 30))]),
          child: SingleChildScrollView(padding: padding, child: builder(ctx)),
        ),
      )),
    )),
    transitionBuilder: (ctx, a, _, child) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: child)),
  );
}
