import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../admin/ak_kit.dart' show AkIcon, showTimeDial;
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/motion.dart';

// Pieces the organization screens of part B share: the tinted avatars, the app-kit Select and
// DateField (a control that opens a sheet), the .field/.ctl inputs, LoadError, the pinned .actionbar.

const orgBSlate200 = Color(0xFFE2E8F0);
const orgBSlate400 = Color(0xFF94A3B8);
const orgBSlate500 = Color(0xFF64748B);
const orgBSlate600 = Color(0xFF475569);
const orgBSlate700 = Color(0xFF334155);
const orgBSlate900 = Color(0xFF0F172A);

/// TINTS of the team and participants pages.
const orgBTints = [Pa.b600, Pa.b800, Pa.e700, Pa.b500, Pa.b900];

/// The cached reads several screens share.
final orgBVolunteersKey = key('/api/volunteers/org');
final orgBDepartmentsKey = key('/api/departments/org');
final orgBProfileKey = key('/api/organizations/users/profile');
final orgBPointsKey = key('/api/students/points');
final orgBBadgesKey = key('/api/organizations/badges');

/// fold(): lower case and without diacritics, so "asociatia" finds "Asociația".
String orgBFold(String s) {
  const from = 'ăâîșşțţáàäéèëíìóòöúùüĂÂÎȘŞȚŢÁÀÄÉÈËÍÌÓÒÖÚÙÜ';
  const to = 'aaissttaaaeeeiiooouuuAAISSTTAAAEEEIIOOOUUU';
  final b = StringBuffer();
  for (final ch in s.characters) {
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString().toLowerCase();
}

/// The initials of a name, two words at most ("?" when there is none).
String orgBInitials(String name, [String empty = '?']) {
  final s = name
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .take(2)
      .map((w) => w.characters.first.toUpperCase())
      .join();
  return s.isEmpty ? empty : s;
}

/// Intl.DateTimeFormat(ro-RO / en-GB, pattern) of a date the API sent.
String orgBDate(Object? value, String pattern, String locale) =>
    value == null || '$value'.isEmpty
    ? ''
    : fmtDate(value, pattern, locale, capitalize: false);

/// `.av`: initials on a tint, the photo over them when it loads.
class OrgBAv extends StatelessWidget {
  const OrgBAv({
    super.key,
    required this.name,
    this.url,
    this.size = 46,
    this.color = Pa.b600,
    this.fontSize = 15,
    this.radius = 14,
    this.empty = '?',
  });
  final String name;
  final String? url;
  final double size, fontSize, radius;
  final Color color;
  final String empty;
  @override
  Widget build(BuildContext context) {
    final letters = Text(
      orgBInitials(name, empty),
      // `.av`: the display face at its normal width (no font-stretch), as every avatar's initials on the site.
      style: PaType.av(fontSize),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: Container(
        width: size,
        height: size,
        color: color,
        alignment: Alignment.center,
        child: url != null && url!.trim().isNotEmpty
            ? Stack(
                fit: StackFit.expand,
                children: [
                  Center(child: letters),
                  Image.network(
                    mediaUrl(url),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const SizedBox(),
                  ),
                ],
              )
            : letters,
      ),
    );
  }
}

/// `.ico`, with an optional size and corner (the register's 56 / 18, the check's 28 / 9).
class OrgBIco extends StatelessWidget {
  const OrgBIco(
    this.icon, {
    super.key,
    this.em = false,
    this.size = 40,
    this.radius = 13,
    this.iconSize = 20,
    this.bg,
    this.fg,
  });
  final String icon;
  final bool em;
  final double size, radius, iconSize;
  final Color? bg, fg;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: bg ?? (em ? Pa.e50 : Pa.b50),
      borderRadius: BorderRadius.circular(radius),
    ),
    child: Center(
      child: PaIcon(
        icon,
        size: iconSize,
        color: fg ?? (em ? Pa.e600 : Pa.b700),
      ),
    ),
  );
}

/// `.row` (a link or a button): leading, a title over a `.sub`, then the tail (the chevron by default).
class OrgBRow extends StatelessWidget {
  const OrgBRow({
    super.key,
    this.leading,
    required this.title,
    this.sub,
    this.tail,
    this.onTap,
    this.titleWeight = FontWeight.w600,
    this.titleColor,
    this.minHeight = 60,
    this.chevron = true,
    this.subEllipsis = true,
    this.subInline = false,
  });

  /// `<span class="sub">` left inline after a block title: its lines take the row's 24px line box.
  final bool subInline;
  final Widget? leading;
  final String title;
  final String? sub;
  final Widget? tail;
  final VoidCallback? onTap;
  final FontWeight titleWeight;
  final Color? titleColor;
  final double minHeight;
  final bool chevron, subEllipsis;
  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: BoxConstraints(minHeight: minHeight),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: 12)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // CssText: 15×1.3 and 13×1.4 are fractional line boxes, which Flutter rounds row by row.
                CssText(
                  title,
                  style: PaType.text(
                    15,
                    weight: titleWeight,
                    height: 1.3,
                    color: titleColor ?? Pa.ink,
                  ),
                ),
                if (sub != null && sub!.isNotEmpty)
                  CssText(
                    sub!,
                    maxLines: subEllipsis ? 1 : null,
                    ellipsis: subEllipsis,
                    style: subInline
                        ? PaType.sub.copyWith(
                            height: 24 / 13,
                            leadingDistribution: TextLeadingDistribution.even,
                          )
                        : PaType.sub,
                  ),
              ],
            ),
          ),
          if (tail != null) ...[
            const SizedBox(width: 12),
            tail!,
          ] else if (chevron && onTap != null) ...[
            const SizedBox(width: 12),
            const PaIcon('chevron', size: 20, color: Pa.b300),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: PressScale(child: InkWell(
        onTap: onTap,
        hoverColor: Pa.b50,
        highlightColor: Pa.b50,
        splashColor: Colors.transparent,
        child: row,
      )),
    );
  }
}

/// `.sep` between the rows of a `.card.clip`.
const orgBSep = Padding(
  padding: EdgeInsets.symmetric(horizontal: 16),
  child: Divider(height: 1, thickness: 1, color: Pa.line),
);

/// `.card.clip`: the rows with `.sep` between them; [flat] is the sheets' list (no shadow, b100 border).
class OrgBList extends StatelessWidget {
  const OrgBList({
    super.key,
    required this.children,
    this.flat = false,
    this.maxHeight,
  });
  final List<Widget> children;
  final bool flat;
  final double? maxHeight;
  @override
  Widget build(BuildContext context) {
    final col = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) orgBSep,
          children[i],
        ],
      ],
    );
    return Container(
      clipBehavior: Clip.antiAlias,
      constraints: maxHeight == null
          ? null
          : BoxConstraints(maxHeight: maxHeight!),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: flat ? null : Pa.shadow,
        border: flat ? Border.all(color: Pa.b100) : null,
      ),
      child: maxHeight == null ? col : SingleChildScrollView(child: col),
    );
  }
}

/// The children of a sheet, 14 apart (the sheet is a column with gap 14).
Widget orgBSheetBody(List<Widget> children, {double gap = 14}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 0; i < children.length; i++) ...[
      if (i > 0) SizedBox(height: gap),
      children[i],
    ],
  ],
);

/// A column of children [gap] apart (`.stack`, `.stack.lg`).
Widget orgBStack(
  List<Widget> children, {
  double gap = 8,
  CrossAxisAlignment cross = CrossAxisAlignment.stretch,
  Key? key,
}) => Column(
  key: key,
  crossAxisAlignment: cross,
  mainAxisSize: MainAxisSize.min,
  children: [
    for (var i = 0; i < children.length; i++) ...[
      if (i > 0) SizedBox(height: gap),
      children[i],
    ],
  ],
);

/// `.field`: a 14/600 label over the control (gap 6), with an optional `.hint` under it.
class OrgBField extends StatelessWidget {
  const OrgBField({
    super.key,
    required this.label,
    required this.child,
    this.hint,
    this.hintColor,
    this.hintRight = false,
    this.labelTrailing,
  });
  final String label;
  final Widget child;
  final String? hint;
  final Color? hintColor;
  final bool hintRight;
  final Widget? labelTrailing;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      if (labelTrailing == null)
        Text(
          label,
          style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink),
        )
      else
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink),
              ),
            ),
            labelTrailing!,
          ],
        ),
      const SizedBox(height: 6),
      child,
      if (hint != null) ...[
        const SizedBox(height: 6),
        Text(
          hint!,
          textAlign: hintRight ? TextAlign.right : TextAlign.start,
          style: PaType.hint.copyWith(color: hintColor),
        ),
      ],
    ],
  );
}

/// `.ctl` as a text input (or a textarea when [minLines] > 1): 48 tall, radius 14, b100 border, #fbfdff.
class OrgBInput extends StatelessWidget {
  const OrgBInput({
    super.key,
    this.controller,
    this.hint,
    this.minLines = 1,
    this.maxLength,
    this.keyboard,
    this.onChanged,
    this.invalid = false,
    this.mono = false,
    this.enabled = true,
    this.label,
    this.onSubmitted,
  });
  /// Set on a form's last field: "done" sends the form; without it a one-line field shows "next".
  final VoidCallback? onSubmitted;
  final TextEditingController? controller;
  final String? hint, label;
  final int minLines;
  final int? maxLength;
  final TextInputType? keyboard;
  final ValueChanged<String>? onChanged;
  final bool invalid, mono, enabled;
  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: c, width: w),
    );
    final area = minLines > 1;
    final style = mono
        ? const TextStyle(
            fontFamily: 'monospace',
            fontSize: 13,
            height: 1.5,
            color: Pa.ink,
          )
        : PaType.text(
            15,
            weight: FontWeight.w500,
            color: Pa.ink,
            height: area ? 1.5 : PaType.normalGeist,
          );
    return TextField(
      controller: controller,
      onChanged: onChanged,
      enabled: enabled,
      textInputAction: area ? null : onSubmitted == null ? TextInputAction.next : TextInputAction.done,
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      minLines: minLines,
      maxLines: area ? 12 : 1,
      maxLength: maxLength,
      buildCounter: (
        _, {
        required currentLength,
        required isFocused,
        maxLength,
      }) => null,
      keyboardType: keyboard ?? (area ? TextInputType.multiline : null),
      style: style,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: style.copyWith(color: Pa.soft),
        labelText: null,
        filled: true,
        fillColor: const Color(0xFFFBFDFF),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        // `.ctl` is 48 tall everywhere; the desktop web's compact density would take 8 px off.
        visualDensity: VisualDensity.standard,
        constraints: area ? null : const BoxConstraints(minHeight: 48),
        border: b(invalid ? Pa.danger : Pa.b100),
        enabledBorder: b(invalid ? Pa.danger : Pa.b100),
        disabledBorder: b(Pa.b100),
        focusedBorder: b(invalid ? Pa.danger : Pa.b600, 1.5),
      ),
    );
  }
}

/// The app-kit Select / DateField trigger: `.ctl` (or `.chip`) with the value and the chevron.
/// TimeField.tsx in a `.field`: shows HH:mm (or "Alege ora") and opens the round clock.
class OrgBTimeField extends ConsumerWidget {
  const OrgBTimeField({super.key, required this.value, required this.onChanged, required this.title, this.step = 5, this.required = false});
  final String value;
  final ValueChanged<String> onChanged;
  final String title;
  final int step;
  final bool required;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final ok = RegExp(r'^\d{1,2}:\d{2}').hasMatch(value);
    return OrgBPicker(
      label: ok ? value.substring(0, 5).padLeft(5, '0') : (d.isEn ? 'Pick a time' : 'Alege ora'),
      placeholder: !ok,
      icon: 'clock',
      onTap: () async {
        final picked = await showTimeDial(context, value: value, title: title, step: step, required: required);
        if (picked != null) onChanged(picked);
      },
    );
  }
}

class OrgBPicker extends StatelessWidget {
  const OrgBPicker({
    super.key,
    required this.label,
    required this.onTap,
    this.placeholder = false,
    this.chip = false,
    this.icon = 'down',
    this.enabled = true,
  });
  final String label;
  final VoidCallback onTap;
  final bool placeholder, chip, enabled;
  final String icon;
  @override
  Widget build(BuildContext context) {
    final child = chip
        ? Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Pa.b100),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PaType.text(
                      14,
                      weight: FontWeight.w600,
                      color: placeholder ? Pa.soft : Pa.b800,
                      height: 1,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                icon == 'calendar'
                    ? const AkIcon('Calendar2Line', size: 18, color: Pa.soft)
                    : PaIcon(
                        icon,
                        size: 18,
                        color: Pa.soft,
                        strokeWidth: 2,
                      ), // RiCalendar2Line
              ],
            ),
          )
        : Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFBFDFF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Pa.b100),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: PaType.text(
                      15,
                      weight: FontWeight.w500,
                      color: placeholder ? Pa.soft : Pa.ink,
                      height: 1.3,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                PaIcon(icon, size: 18, color: Pa.soft, strokeWidth: 2),
              ],
            ),
          );
    return Opacity(
      opacity: enabled ? 1 : .55,
      child: PaPressable(
        onTap: enabled ? onTap : null,
        scale: chip ? .96 : .99,
        semanticLabel: label,
        child: child,
      ),
    );
  }
}

/// One choice of a Select: value, label, disabled.
typedef OrgBOption = (String, String, bool);

/// Select (app-kit): the field shows the chosen label and opens a sheet with the choices.
class OrgBSelect extends StatelessWidget {
  const OrgBSelect({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.title,
    this.chip = false,
    this.enabled = true,
  });
  final String value;
  final List<OrgBOption> options;
  final ValueChanged<String> onChanged;
  final String title;
  final bool chip, enabled;
  @override
  Widget build(BuildContext context) {
    final current = options.where((o) => o.$1 == value).firstOrNull;
    final empty = current == null || current.$1.isEmpty;
    return OrgBPicker(
      label: current?.$2 ?? (options.isNotEmpty ? options.first.$2 : ''),
      placeholder: empty,
      chip: chip,
      enabled: enabled,
      onTap: () async {
        final picked = await showPaSheet<String>(
          context,
          title: title,
          builder: (ctx) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final o in options)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Opacity(
                    opacity: o.$3 ? .45 : 1,
                    child: PaPressable(
                      onTap: o.$3 ? null : () => Navigator.of(ctx).pop(o.$1),
                      scale: .99,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: o.$1 == value ? Pa.b50 : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                o.$2,
                                style: PaType.text(
                                  15,
                                  weight: FontWeight.w600,
                                  color: Pa.ink,
                                  height: 1.3,
                                ),
                              ),
                            ),
                            if (o.$1 == value) ...[
                              const SizedBox(width: 12),
                              const PaIcon(
                                'check',
                                size: 20,
                                color: Pa.b600,
                                strokeWidth: 2,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        if (picked != null && picked != value) onChanged(picked);
      },
    );
  }
}

String _iso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// The device's today as YYYY-MM-DD (the DateField's todayIso).
String orgBTodayIso() => _iso(DateTime.now());

/// DateField (app-kit): the date in words, a calendar in a sheet; [value] and [onChanged] use YYYY-MM-DD.
class OrgBDateField extends ConsumerWidget {
  const OrgBDateField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.title,
    this.min,
    this.max,
    this.required = false,
  });
  final String value;
  final ValueChanged<String> onChanged;
  final String title;
  final String? min, max;
  final bool required;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final p = DateTime.tryParse(
      value.length >= 10 ? value.substring(0, 10) : value,
    );
    final label = p == null
        ? ''
        : DateFormat('d MMMM y', d.isEn ? 'en_GB' : 'ro').format(p);
    return OrgBPicker(
      label: label.isEmpty ? (d.isEn ? 'Pick a date' : 'Alege data') : label,
      placeholder: label.isEmpty,
      icon: 'calendar',
      onTap: () async {
        final picked = await showPaSheet<String>(
          context,
          title: title,
          builder: (ctx) => OrgBCalendar(
            value: value,
            min: min,
            max: max,
            clearable: !required,
            en: d.isEn,
          ),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

/// The DateField's calendar: month header, weekday letters, the days; pops the chosen YYYY-MM-DD.
class OrgBCalendar extends StatefulWidget {
  const OrgBCalendar({
    super.key,
    required this.value,
    this.min,
    this.max,
    this.clearable = false,
    required this.en,
  });
  final String value;
  final String? min, max;
  final bool clearable, en;
  @override
  State<OrgBCalendar> createState() => _CalendarState();
}

class _CalendarState extends State<OrgBCalendar> {
  late DateTime _view;
  @override
  void initState() {
    super.initState();
    final today = orgBTodayIso();
    final minIso = widget.min != null && widget.min!.length >= 10
        ? widget.min!.substring(0, 10)
        : null;
    final maxIso = widget.max != null && widget.max!.length >= 10
        ? widget.max!.substring(0, 10)
        : null;
    final start =
        DateTime.tryParse(
          widget.value.length >= 10 ? widget.value.substring(0, 10) : '',
        ) ??
        DateTime.parse(
          minIso != null && minIso.compareTo(today) > 0
              ? minIso
              : maxIso != null && maxIso.compareTo(today) < 0
              ? maxIso
              : today,
        );
    _view = DateTime(start.year, start.month);
  }

  bool _outside(String c) {
    final minIso = widget.min != null && widget.min!.length >= 10
        ? widget.min!.substring(0, 10)
        : null;
    final maxIso = widget.max != null && widget.max!.length >= 10
        ? widget.max!.substring(0, 10)
        : null;
    return (minIso != null && c.compareTo(minIso) < 0) ||
        (maxIso != null && c.compareTo(maxIso) > 0);
  }

  @override
  Widget build(BuildContext context) {
    final loc = widget.en ? 'en_GB' : 'ro';
    final today = orgBTodayIso();
    final lead = (DateTime(_view.year, _view.month, 1).weekday + 6) % 7;
    final count = DateTime(_view.year, _view.month + 1, 0).day;
    final cells = [...List.filled(lead, 0), for (var i = 1; i <= count; i++) i];
    final month = DateFormat('LLLL y', loc).format(_view);
    final weekdays = [
      for (var i = 0; i < 7; i++)
        DateFormat('EEEEE', loc).format(DateTime(2024, 1, 1 + i)),
    ];
    final chosen = widget.value.length >= 10
        ? widget.value.substring(0, 10)
        : '';
    Widget nav(String icon, String label, int delta) => PaPressable(
      onTap: () =>
          setState(() => _view = DateTime(_view.year, _view.month + delta)),
      semanticLabel: label,
      child: SizedBox(
        width: 44,
        height: 44,
        child: Center(child: PaIcon(icon, size: 22, color: Pa.ink)),
      ),
    );
    final rows = <Widget>[];
    for (var r = 0; r < (cells.length / 7).ceil(); r++) {
      rows.add(
        Padding(
          padding: EdgeInsets.only(top: r == 0 ? 0 : 4),
          child: Row(
            children: [
              for (var c = 0; c < 7; c++) ...[
                if (c > 0) const SizedBox(width: 4),
                Expanded(
                  child: Builder(
                    builder: (_) {
                      final i = r * 7 + c;
                      if (i >= cells.length || cells[i] == 0)
                        return const SizedBox(height: 44);
                      final iso = _iso(
                        DateTime(_view.year, _view.month, cells[i]),
                      );
                      final on = iso == chosen,
                          isToday = iso == today,
                          off = _outside(iso);
                      return AspectRatio(
                        aspectRatio: 1,
                        child: Opacity(
                          opacity: off ? .35 : 1,
                          child: PaPressable(
                            onTap: off
                                ? null
                                : () => Navigator.of(context).pop(iso),
                            scale: .92,
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 44),
                              decoration: BoxDecoration(
                                gradient: on ? Pa.brandGradient : null,
                                borderRadius: BorderRadius.circular(14),
                                border: isToday && !on
                                    ? Border.all(color: Pa.b200, width: 2)
                                    : null,
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                '${cells[i]}',
                                style: PaType.text(
                                  15,
                                  weight: FontWeight.w600,
                                  color: on
                                      ? Colors.white
                                      : off
                                      ? Pa.soft
                                      : Pa.ink,
                                  height: 1,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            nav('back', widget.en ? 'Previous month' : 'Luna anterioară', -1),
            Expanded(
              child: Text(
                month.isEmpty
                    ? month
                    : month[0].toUpperCase() + month.substring(1),
                textAlign: TextAlign.center,
                style: PaType.text(17, weight: FontWeight.w700, color: Pa.ink),
              ),
            ),
            nav('chevron', widget.en ? 'Next month' : 'Luna următoare', 1),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (var i = 0; i < 7; i++) ...[
              if (i > 0) const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text(
                    weekdays[i].toUpperCase(),
                    textAlign: TextAlign.center,
                    style: PaType.text(
                      12,
                      weight: FontWeight.w600,
                      color: Pa.soft,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        DirectionalSwitcher(
          index: _view.year * 12 + _view.month,
          child: Column(mainAxisSize: MainAxisSize.min, children: rows),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            if (widget.clearable && widget.value.isNotEmpty) ...[
              Expanded(
                child: PaButton(
                  widget.en ? 'Clear' : 'Șterge',
                  kind: PaBtnKind.ghost,
                  size: PaBtnSize.lg,
                  block: true,
                  onTap: () => Navigator.of(context).pop(''),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: PaButton(
                widget.en ? 'Today' : 'Azi',
                kind: PaBtnKind.soft,
                size: PaBtnSize.lg,
                block: true,
                onTap: _outside(today)
                    ? null
                    : () => Navigator.of(context).pop(today),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// LoadError: the rose alert with the message and a secondary "Reîncearcă".
class OrgBLoadError extends ConsumerWidget {
  const OrgBLoadError({
    super.key,
    required this.message,
    required this.onRetry,
    this.retryLabel,
  });
  final String message;
  final VoidCallback onRetry;
  final String? retryLabel;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 12,
        children: [
          Text(
            message,
            style: PaType.text(
              14,
              color: const Color(0xFF9F1239),
              height: 20 / 14,
            ),
          ),
          PaPressable(
            onTap: onRetry,
            semanticLabel: retryLabel ?? d.t('common.retry'),
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: orgBSlate200),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    blurRadius: 2,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    retryLabel ?? d.t('common.retry'),
                    style: PaType.text(
                      14,
                      weight: FontWeight.w600,
                      color: orgBSlate900,
                      height: 20 / 14,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// `.actionbar`: the card pinned above the tab bar (on a sub-page, 16px above the edge).
class OrgBActionBar extends StatelessWidget {
  const OrgBActionBar({super.key, required this.child, this.card = true});
  final Widget child;
  final bool card;
  @override
  Widget build(BuildContext context) {
    final bottom =
        MediaQuery.paddingOf(context).bottom +
        (ShellScope.tabbarOf(context) ? 96 : 16);
    return Positioned(
      left: 0,
      right: 0,
      bottom: bottom,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: PaRise(
              child: card
                  ? PaCard(padding: const EdgeInsets.all(10), child: child)
                  : child,
            ),
          ),
        ),
      ),
    );
  }
}

/// `.chips`: wrapping children 8 apart (or [gap]).
Widget orgBChips(List<Widget> children, {double gap = 8}) => Wrap(
  spacing: gap,
  runSpacing: gap,
  crossAxisAlignment: WrapCrossAlignment.center,
  children: children,
);

/// `.pick` (the dashed small pill), [on] draws it chosen (solid b600 on b50).
class OrgBPick extends StatelessWidget {
  const OrgBPick(this.label, {super.key, required this.onTap, this.on = false});
  final String label;
  final VoidCallback onTap;
  final bool on;
  @override
  Widget build(BuildContext context) => PaPressable(
    onTap: onTap,
    semanticLabel: label,
    child: CustomPaint(
      painter: on ? null : _DashedPill(Pa.b300),
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: on ? Pa.b50 : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: on ? Border.all(color: Pa.b600) : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                label,
                style: PaType.text(
                  13,
                  weight: FontWeight.w600,
                  color: Pa.b800,
                  height: 1.2,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A 1px dashed border on a rounded box (CSS `border: … dashed`).
class OrgBDashed extends StatelessWidget {
  const OrgBDashed({
    super.key,
    required this.child,
    this.color = Pa.b200,
    this.radius = 16,
    this.width = 1.5,
  });
  final Widget child;
  final Color color;
  final double radius, width;
  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: _DashedPill(color, radius: radius, width: width),
    child: child,
  );
}

class _DashedPill extends CustomPainter {
  _DashedPill(this.color, {this.radius = 999, this.width = 1});
  final Color color;
  final double radius, width;
  @override
  void paint(Canvas canvas, Size size) {
    final r = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius.clamp(0, size.shortestSide / 2)),
    );
    final path = Path()..addRRect(r.deflate(width / 2));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 3 * width), paint);
        d += 6 * width;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedPill old) => old.color != color;
}

/// `.box` of a pick row (26, radius 9, b300 border; emerald with the check when on).
class OrgBBox extends StatelessWidget {
  const OrgBBox({super.key, required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 200),
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      color: on ? Pa.e500 : Colors.white,
      borderRadius: BorderRadius.circular(9),
      border: Border.all(color: on ? Pa.e500 : Pa.b300, width: 2),
    ),
    child: const Center(
      child: PaIcon('check', size: 15, color: Colors.white, strokeWidth: 2.6),
    ),
  );
}

/// `.opt`: a choice card (padding 16, radius 18, b100 border).
class OrgBOpt extends StatelessWidget {
  const OrgBOpt({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.onTap,
  });
  final String icon, title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
    onTap: onTap,
    scale: .99,
    semanticLabel: title,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Pa.b100, width: cssBorder(context, 1.5)),
      ),
      child: Row(
        children: [
          PaIco(icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: PaType.title.copyWith(color: Pa.ink)),
                Text(sub, style: PaType.sub),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// A `.sub` 14/1.5 paragraph with the name in bold ink (the volunteer sheets' first line).
Widget orgBLead(String before, String bold, String after) => Text.rich(
  TextSpan(
    style: PaType.text(14, color: Pa.muted, height: 1.5),
    children: [
      if (before.isNotEmpty) TextSpan(text: before),
      TextSpan(
        text: bold,
        style: PaType.text(
          14,
          weight: FontWeight.w700,
          color: Pa.ink,
          height: 1.5,
        ),
      ),
      TextSpan(text: after),
    ],
  ),
);

/// The buttons at the end of a sheet: the soft one, then the main one that grows.
Widget orgBSheetActions({
  required String cancel,
  required VoidCallback? onCancel,
  required Widget main,
}) => Padding(
  padding: const EdgeInsets.only(top: 4),
  child: Row(
    children: [
      PaButton(cancel, kind: PaBtnKind.soft, onTap: onCancel),
      const SizedBox(width: 10),
      Expanded(child: main),
    ],
  ),
);

/// The API's message of a failed call (getApiErrorMessage), or [fallback].
String orgBError(Object e, String fallback) {
  if (e is ApiError &&
      e.data is Map &&
      (e.data as Map)['message'] is String &&
      ((e.data as Map)['message'] as String).isNotEmpty)
    return (e.data as Map)['message'];
  return fallback;
}

/// The message of a caught error ((err as {message}).message || fallback).
String orgBMessage(Object e, String fallback) =>
    e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong'
    ? e.message
    : fallback;

/// The departments of the organization (DepartmentsApi.getOrgDepartments).
List<Map<String, dynamic>> orgBDepartments(WidgetRef ref) =>
    asList(asMap(ref.watch(swr(orgBDepartmentsKey)).value)['departments']);

/// The current dictionary's locale tag for intl.
String orgBLoc(Dict d) => d.isEn ? 'en_GB' : 'ro';

/// A `.chips` row whose last child follows a `<span class="grow">`: the items wrap [gap] apart and the
/// last one sits at the right end of its line. Items of a line are centred on each other.
class OrgBWrapEnd extends MultiChildRenderObjectWidget {
  const OrgBWrapEnd({
    super.key,
    required super.children,
    this.gap = 6,
    this.endLast = true,
  });
  final double gap;
  final bool endLast;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderWrapEnd(gap, endLast);
  @override
  void updateRenderObject(BuildContext context, RenderObject renderObject) =>
      (renderObject as _RenderWrapEnd)
        ..gap = gap
        ..endLast = endLast;
}

class _WrapEndData extends ContainerBoxParentData<RenderBox> {}

class _RenderWrapEnd extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _WrapEndData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _WrapEndData> {
  _RenderWrapEnd(this._gap, this._endLast);
  double _gap;
  bool _endLast;
  set gap(double v) {
    if (v != _gap) {
      _gap = v;
      markNeedsLayout();
    }
  }

  set endLast(bool v) {
    if (v != _endLast) {
      _endLast = v;
      markNeedsLayout();
    }
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _WrapEndData) child.parentData = _WrapEndData();
  }

  @override
  void performLayout() {
    final maxW = constraints.maxWidth;
    final kids = <RenderBox>[];
    var c = firstChild;
    while (c != null) {
      kids.add(c);
      c = childAfter(c);
    }
    for (final k in kids) {
      k.layout(BoxConstraints(maxWidth: maxW), parentUsesSize: true);
    }
    final lines = <List<RenderBox>>[[]];
    var x = 0.0;
    for (final k in kids) {
      final w = k.size.width;
      if (lines.last.isNotEmpty && x + _gap + w > maxW) {
        lines.add([]);
        x = 0;
      }
      x = lines.last.isEmpty ? w : x + _gap + w;
      lines.last.add(k);
    }
    var y = 0.0;
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      if (line.isEmpty) continue;
      final h = line.fold<double>(
        0,
        (m, k) => k.size.height > m ? k.size.height : m,
      );
      var lx = 0.0;
      for (final k in line) {
        final last = _endLast && identical(k, kids.last);
        final px = last && kids.length > 1 ? maxW - k.size.width : lx;
        (k.parentData as _WrapEndData).offset = Offset(
          px,
          y + (h - k.size.height) / 2,
        );
        lx += k.size.width + _gap;
      }
      y += h + (li < lines.length - 1 ? _gap : 0);
    }
    size = constraints.constrain(Size(maxW, y));
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);
}
