import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/exports/files.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../shells.dart';
import '../../core/ui/motion.dart';
import 'package:flutter/services.dart' show TextInputFormatter;

// features/faculty/facultyUi.tsx and the small pieces every faculty screen shares.

/// Avatar tints of the Fac-* artboards, in order (TINTS).
const facTints = [Pa.b800, Pa.b600, Pa.e700, Pa.b500];

/// facultyUi initials: the first letter of the first two words that start with a letter or digit, "?" otherwise.
String facInitials(String name) {
  final s = name.split(RegExp(r'\s+')).where((w) => RegExp(r'^[\p{L}\d]', unicode: true).hasMatch(w)).take(2).map((w) => w.characters.first.toUpperCase()).join();
  return s.isEmpty ? '?' : s;
}

/// The label of an announcement's kind (scholarship, deadline...), or "" when it has none.
String announcementCategoryLabel(Dict d, Object? category) {
  final key = switch ('${category ?? ''}') {
    'burse' => 'categoryScholarship',
    'termen_administrativ' => 'categoryDeadline',
    'anunt_oficial' => 'categoryAnnouncement',
    'cerc_stiintific' => 'categoryCircle',
    'cercetare' => 'categoryResearch',
    _ => null,
  };
  return key == null ? '' : d.t('facultyPublic.$key');
}

/// toLocaleString of the locale (ro: 1.234, en-GB: 1,234).
String fmtNum(Dict d, Object? n) => NumberFormat.decimalPattern(d.isEn ? 'en_GB' : 'ro').format(n is num ? n : num.tryParse('$n') ?? 0);

/// Intl {day: numeric, month: short}: "5 nov.".
String dayShort(Dict d, Object? value) => fmtDate(value, 'd MMM', d.locale, capitalize: false);

/// getIsOver: archived or expired, or the last day (the program's end, else the deadline) is behind us in Romania.
bool isOver(Map<String, dynamic> opp) {
  if (opp['status'] == 'archived' || opp['status'] == 'expired') return true;
  final last = truthy(opp['is_program']) ? opp['event_end_date'] : opp['deadline'];
  if (last == null || '$last'.isEmpty) return false;
  final s = '$last';
  final day = s.length >= 10 && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(s)
      ? (s.contains('T') ? bucharestDay(DateTime.parse(s)) : s.substring(0, 10))
      : null;
  return day != null && day.compareTo(bucharestDay()) < 0;
}

// ── Shared widgets ──────────────────────────────────────────────────────────

/// `.av` with an inline width/height/background/font-size; the photo covers the initials when there is one.
class FacAv extends StatelessWidget {
  const FacAv({super.key, required this.text, this.size = 42, this.color = Pa.b600, this.fontSize = 14, this.url, this.radius = 14, this.border});
  final String text;
  final double size, fontSize, radius;
  final Color color;
  final String? url;
  final BoxBorder? border;
  @override
  Widget build(BuildContext context) => Container(
        width: size, height: size,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(radius), border: border),
        child: Stack(fit: StackFit.expand, children: [
          Center(child: Text(text, maxLines: 1, style: PaType.av(fontSize) /* `.av`: 800, no font-stretch, the inherited 1.5 line */)),
          if (url != null && url!.isNotEmpty) Image.network(mediaUrl(url), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()),
        ]),
      );
}

/// `.ico` with its own size and corner (inline styles), icon size as given.
class FacIco extends StatelessWidget {
  const FacIco(this.icon, {super.key, this.tone = PaIcoTone.blue, this.size = 40, this.radius = 13, this.iconSize = 20});
  final String icon;
  final PaIcoTone tone;
  final double size, radius, iconSize;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PaIcoTone.blue => (Pa.b50, Pa.b700),
      PaIcoTone.em => (Pa.e50, Pa.e600),
      PaIcoTone.amber => (Pa.a50, Pa.a700),
      PaIcoTone.white => (const Color(0x29FFFFFF), Colors.white),
    };
    return Container(width: size, height: size, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(radius)),
        child: Center(child: PaIcon(icon, size: iconSize, color: fg)));
  }
}

/// FacultyPageHead: the back button, the title (30, line-height .95) and an optional line and action.
class FacPageHead extends ConsumerWidget {
  const FacPageHead({super.key, required this.back, required this.title, this.sub, this.action});
  final String back, title;
  final String? sub;
  final Widget? action;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    return Row(children: [
      // facultyUi.tsx:35: a plain Link to [back], not a step back in history.
      PaIconButton('back', label: d.t('common.back'), onTap: () => context.go(back)),
      const SizedBox(width: 12),
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: PaType.disp(30, height: .95, tracking: -.02)),
        if (sub != null && sub!.isNotEmpty) Text(sub!, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: PaType.sub),
      ])),
      if (action != null) ...[const SizedBox(width: 12), action!],
    ]);
  }
}

/// LoadError (ui-alert ui-alert-error): rose card with the message and a secondary "retry" button.
class FacLoadError extends ConsumerWidget {
  const FacLoadError({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFECDD3))),
      child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 12, children: [
        Text(message, style: PaType.text(14, color: const Color(0xFF9F1239), height: 20 / 14)),
        FacSecondaryButton(d.t('common.retry'), onTap: onRetry),
      ]),
    );
  }
}

/// `.ui-button.ui-button-secondary`: white pill, slate-200 border, 44 tall, 14/600.
class FacSecondaryButton extends StatelessWidget {
  const FacSecondaryButton(this.label, {super.key, this.onTap, this.icon});
  final String label;
  final VoidCallback? onTap;
  final String? icon;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .5 : 1,
        child: PaPressable(
          onTap: onTap, semanticLabel: label,
          child: Container(
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[PaIcon(icon!, size: 16, color: Pa.foreground), const SizedBox(width: 8)],
              Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.foreground, height: 20 / 14)),
            ]),
          ),
        ),
      );
}

/// `.iconbtn` with the icon size of the page (`.sm` 38 radius 12, `.flat` b50 without shadow).
class FacIconBtn extends StatelessWidget {
  const FacIconBtn(this.icon, {super.key, this.onTap, this.small = true, this.flat = true, this.iconSize = 18, this.label, this.background, this.color = Pa.ink});
  final String icon;
  final VoidCallback? onTap;
  final bool small, flat;
  final double iconSize;
  final String? label;
  final Color? background;
  final Color color;
  @override
  Widget build(BuildContext context) {
    final s = small ? 38.0 : 44.0;
    return Opacity(
      opacity: onTap == null ? .55 : 1,
      child: PaPressable(
        onTap: onTap, semanticLabel: label,
        child: Container(
          height: s, constraints: BoxConstraints(minWidth: s),
          decoration: BoxDecoration(color: background ?? (flat ? Pa.b50 : Colors.white), borderRadius: BorderRadius.circular(small ? 12 : 14),
              boxShadow: flat || background != null ? null : Pa.shadow),
          child: RevealLabel(label: label, size: s, onTap: onTap, color: color, icon: MorphIcon(child: PaIcon(icon, key: ValueKey(icon), size: iconSize, color: color))),
        ),
      ),
    );
  }
}

/// `.row` / `.row.static`: leading, a title over a sub line, trailing; a tap target when [onTap] is set.
class FacRow extends StatelessWidget {
  const FacRow({super.key, this.leading, this.title, this.sub, this.trailing, this.onTap, this.titleEllipsis = false, this.subEllipsis = false,
      this.top = false, this.extra, this.minHeight = 60, this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 10), this.background, this.titleStyle});
  final Widget? leading, trailing;
  final String? title;
  final String? sub;
  final VoidCallback? onTap;
  final bool titleEllipsis, subEllipsis, top;
  final List<Widget>? extra;
  final double minHeight;
  final EdgeInsets padding;
  final Color? background;
  final TextStyle? titleStyle;
  @override
  Widget build(BuildContext context) {
    final row = Container(
      color: background,
      constraints: BoxConstraints(minHeight: minHeight),
      padding: padding,
      child: Row(crossAxisAlignment: top ? CrossAxisAlignment.start : CrossAxisAlignment.center, children: [
        if (leading != null) ...[leading!, const SizedBox(width: 12)],
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          // CssText: the title and .sub (13×1.4) line boxes are fractional, which Flutter rounds row by row.
          if (title != null) CssText(title!, maxLines: titleEllipsis ? 1 : null, ellipsis: titleEllipsis,
              style: titleStyle ?? PaType.title.copyWith(color: Pa.ink)),
          if (sub != null && sub!.isNotEmpty)
            CssText(sub!, maxLines: subEllipsis ? 1 : null, ellipsis: subEllipsis, style: PaType.sub),
          ...?extra,
        ])),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ]),
    );
    if (onTap == null) return row;
    return Material(color: Colors.transparent, child: PressScale(child: InkWell(onTap: onTap, hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent, child: row)));
  }
}

/// A `.card.clip` with `.sep` lines between its children (not PaList: it lets a child be any widget).
class FacList extends StatelessWidget {
  const FacList({super.key, required this.children, this.flat = false});
  final List<Widget> children;
  /// `boxShadow: none, border: 1px solid var(--b100)`.
  final bool flat;
  @override
  Widget build(BuildContext context) {
    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
        children[i],
      ],
    ]);
    if (!flat) return PaCard(child: column);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
      child: DefaultTextStyle.merge(style: const TextStyle(color: Pa.foreground), child: column),
    );
  }
}

/// `.stack` (gap 8) / `.stack.lg` (gap 14).
class FacStack extends StatelessWidget {
  const FacStack({super.key, required this.children, this.gap = 8, this.center = false});
  final List<Widget> children;
  final double gap;
  final bool center;
  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]]],
      );
}

/// `.field`: the 14/600 label, the control and the hint, 6 apart.
class FacField extends StatelessWidget {
  const FacField({super.key, required this.label, required this.child, this.hint, this.labelWidget, this.plainLabel = false});
  /// `<div class="field"><label>`: the label is not the styled first span, so it keeps the page's 16px regular text.
  final bool plainLabel;
  final String label;
  final Widget child;
  final String? hint;
  final Widget? labelWidget;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        labelWidget ?? Text(label, style: plainLabel ? PaType.text(16, color: Pa.ink) : PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
        const SizedBox(height: 6),
        child,
        if (hint != null && hint!.isNotEmpty) ...[const SizedBox(height: 6), Text(hint!, style: PaType.hint)],
      ]);
}

/// `.ctl`: the 48 tall input (radius 14, b100 border, #fbfdff); [error] draws the danger border.
class FacInput extends StatelessWidget {
  const FacInput({super.key, required this.controller, this.hint, this.maxLength, this.keyboard, this.lines = 1, this.minLines, this.error = false, this.enabled = true, this.onChanged, this.onSubmitted, this.ownCounter = false, this.formatters});
  /// The form writes its own "used/limit" (in the field's hint): no second one under the field.
  final bool ownCounter;
  final List<TextInputFormatter>? formatters;
  /// Set on a form's last field: the keyboard shows "done" and sends the form; the others show "next".
  final VoidCallback? onSubmitted;
  final TextEditingController controller;
  final String? hint;
  final int? maxLength;
  final TextInputType? keyboard;
  final int lines;
  final int? minLines;
  final bool error, enabled;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
    final multi = lines > 1 || (minLines ?? 1) > 1;
    final h = multi ? 1.5 : PaType.normalGeist;
    return TextField(
      controller: controller, maxLength: maxLength, buildCounter: ownCounter ? paNoCounter : paCounter, keyboardType: multi ? TextInputType.multiline : keyboard, inputFormatters: formatters,
      textAlignVertical: multi ? null : TextAlignVertical.center,
      minLines: multi ? (minLines ?? lines) : null, maxLines: multi ? null : 1, enabled: enabled, onChanged: onChanged,
      textInputAction: multi ? null : onSubmitted == null ? TextInputAction.next : TextInputAction.done,
      onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
      style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink, height: h),
      decoration: InputDecoration(
        hintText: hint, hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: h),
        filled: true, fillColor: const Color(0xFFFBFDFF), isDense: true,
        constraints: multi ? null : const BoxConstraints(minHeight: 48), // .ctl min-height
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: b(error ? Pa.danger : Pa.b100), enabledBorder: b(error ? Pa.danger : Pa.b100), disabledBorder: b(Pa.b100),
        focusedBorder: b(error ? Pa.danger : Pa.b600, 1.5),
      ),
    );
  }
}

// ── Sheets ──────────────────────────────────────────────────────────────────

/// PaSheet's head: the grab (phones), the title (24) and the close button.
class FacSheetHead extends StatelessWidget {
  const FacSheetHead({super.key, required this.title, this.onClose});
  final String title;
  final VoidCallback? onClose;
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 768;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!wide) ...[Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Pa.b200, borderRadius: BorderRadius.circular(999)))), const SizedBox(height: 14)],
      Row(children: [
        Expanded(child: Text(title, style: PaType.disp(24, height: 1.05))),
        PaIconButton('close', flat: true, label: 'Închide', onTap: onClose ?? () => Navigator.of(context).maybePop()),
      ]),
      const SizedBox(height: 14),
    ]);
  }
}

/// showPaSheet for content that draws its own head (a title that changes, a close that waits).
Future<T?> showFacSheet<T>(BuildContext context, {required Widget Function(BuildContext sheetContext) builder}) {
  final wide = MediaQuery.sizeOf(context).width >= 768;
  Widget body(BuildContext ctx) => Material(
        color: Colors.white,
        borderRadius: wide ? BorderRadius.circular(28) : const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, wide ? 24 : 10, 16, 24 + MediaQuery.viewInsetsOf(ctx).bottom),
            child: SingleChildScrollView(child: builder(ctx)),
          ),
        ),
      );
  if (wide) {
    return showGeneralDialog<T>(
      context: context, useRootNavigator: true, barrierDismissible: true, barrierLabel: 'Închide', barrierColor: const Color(0x61132A63),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (ctx, _, _) => Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: 640, maxHeight: MediaQuery.sizeOf(ctx).height * 0.86), child: body(ctx))),
      transitionBuilder: (ctx, a, _, child) => FadeTransition(opacity: a, child: child),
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

/// A PaSheet with a line of text and "cancel" + a red action that runs [run] while the sheet waits
/// (it cannot be closed meanwhile); [run] returns true to close it.
Future<void> facConfirmSheet(BuildContext context, {required String title, required String body, required String cancel, required String confirm, required Future<bool> Function() run}) {
  return showFacSheet(context, builder: (ctx) => _ConfirmBody(title: title, body: body, cancel: cancel, confirm: confirm, run: run));
}

class _ConfirmBody extends StatefulWidget {
  const _ConfirmBody({required this.title, required this.body, required this.cancel, required this.confirm, required this.run});
  final String title, body, cancel, confirm;
  final Future<bool> Function() run;
  @override
  State<_ConfirmBody> createState() => _ConfirmBodyState();
}

class _ConfirmBodyState extends State<_ConfirmBody> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FacSheetHead(title: widget.title, onClose: _busy ? () {} : null),
          Text(widget.body, style: PaType.text(14, color: Pa.muted, height: 1.5)),
          const SizedBox(height: 14),
          Row(children: [
            PaButton(widget.cancel, kind: PaBtnKind.soft, onTap: _busy ? null : () => Navigator.of(context).pop()),
            const SizedBox(width: 10),
            Expanded(child: PaButton(widget.confirm, kind: PaBtnKind.red, block: true, onTap: _busy ? null : () async {
              setState(() => _busy = true);
              final close = await widget.run();
              if (!context.mounted) return;
              setState(() => _busy = false);
              if (close) Navigator.of(context).pop();
            })),
          ]),
        ]),
      );
}

/// Saves bytes through the phone's share menu (a PNG for print).
Future<void> facSaveFile(Uint8List bytes, String name, String mime) async {
  await saveExport(bytes, name, mime);
}

// ── The ranking between faculties (useInterFacultyRanking) ─────────────────

final interRankingKey = key('/api/faculty/inter-ranking');

class InterRanking {
  InterRanking({required this.value, required this.rows, required this.mine, required this.place, required this.myFacultyId});
  final AsyncValue<dynamic> value;
  final List<Map<String, dynamic>> rows;
  final Map<String, dynamic>? mine;
  final int? place;
  final String? myFacultyId;
  Map<String, dynamic>? get data => value.hasValue && value.value is Map ? asMap(value.value) : null;
}

/// The ranking between faculties, narrowed to this faculty's city, and this faculty's place in it.
InterRanking watchInterRanking(WidgetRef ref) {
  final profile = ref.watch(currentProfileProvider).data;
  final v = ref.watch(swr(interRankingKey));
  final all = asList(asMap(v.value)['faculties']);
  final fid = profile['faculty_id'] == null || '${profile['faculty_id']}'.isEmpty ? null : '${profile['faculty_id']}';
  final mine = fid == null ? null : all.where((f) => '${f['faculty_id']}' == fid).firstOrNull;
  final city = str(mine?['city']);
  final rows = city.isNotEmpty ? all.where((f) => f['city'] == mine!['city']).toList() : all;
  final place = mine == null ? null : rows.indexWhere((f) => '${f['faculty_id']}' == '${mine['faculty_id']}') + 1;
  return InterRanking(value: v, rows: rows, mine: mine, place: place, myFacultyId: fid);
}
