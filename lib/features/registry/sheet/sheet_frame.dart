import 'document_sheet.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/tokens.dart';
import '../../../core/theme/type.dart';
import '../../../core/ui/motion.dart';
import '../../../core/ui/overlays.dart';
import '../../../core/ui/widgets.dart';

// The frame of every document filled on its sheet (the site's sheet/SheetFrame.tsx): the bar with what is left to fill
// and the one save button, the steps of a form of several documents, the sheet, and under it the panel for what has no
// line on the paper.

/// A form of several documents, filled one after the other (the contract, then each of its annexes).
class SheetSteps {
  const SheetSteps({required this.labels, required this.current, required this.done, required this.go, required this.next});
  final List<String> labels;
  final int current;
  /// Each document already passed its checks.
  final List<bool> done;
  final ValueChanged<int> go;
  /// To the next document, once this one has nothing left to fix (it may save what was written so far).
  final Future<void> Function() next;
}

class SheetFrame extends StatefulWidget {
  const SheetFrame({super.key, required this.title, this.subject, required this.missing, this.problems = const [], required this.dirty, this.busy = false, this.saveLabel,
    required this.onSave, required this.sheet, this.below, this.belowHint, this.steps, this.lead, this.leaveResult});
  /// What leaving answers: true when something was already saved.
  final bool Function()? leaveResult;
  final String title;
  /// For whom the document is, shown with the title.
  final String? subject;
  final int missing;
  /// What keeps the document from being saved, said in words (shown once Save was pressed).
  final List<String> problems;
  final bool dirty, busy;
  final String? saveLabel;
  final Future<void> Function() onSave;
  /// The sheet, told whether Save was already refused and given the key of the first field to fix.
  final Widget Function(bool checked, GlobalKey problemKey) sheet;
  final Widget? below, lead;
  final String? belowHint;
  final SheetSteps? steps;
  @override
  State<SheetFrame> createState() => _SheetFrameState();
}

class _SheetFrameState extends State<SheetFrame> {
  final _problemKey = GlobalKey();
  final _scroll = ScrollController();
  bool _checked = false, _working = false;
  // On a phone the actions and the steps open from one floating button.
  bool _menu = false;

  bool get _blocked => widget.missing > 0 || widget.problems.isNotEmpty;
  bool get _last => widget.steps == null || widget.steps!.current >= widget.steps!.labels.length - 1;

  @override
  void dispose() { _scroll.dispose(); super.dispose(); }

  void _top() => WidgetsBinding.instance.addPostFrameCallback((_) { if (_scroll.hasClients) _scroll.jumpTo(0); });

  void _go(int step) { setState(() { _checked = false; _menu = false; }); widget.steps!.go(step); _top(); }

  /// Save always answers: it saves, or it marks every field to fix and goes to the first.
  Future<void> _submit() async {
    if (_working || widget.busy) return;
    if (_menu) setState(() => _menu = false);
    FocusManager.instance.primaryFocus?.unfocus();
    if (!_blocked) {
      setState(() => _working = true);
      try {
        if (!_last) {
          await widget.steps!.next();
          if (mounted) setState(() => _checked = false);
          _top();
        } else {
          await widget.onSave();
        }
      } finally {
        if (mounted) setState(() => _working = false);
      }
      return;
    }
    setState(() => _checked = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _problemKey.currentContext;
      if (target != null && target.mounted) {
        revealSheetPage(target);
        // Its page is on screen after the next frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (target.mounted) Scrollable.ensureVisible(target, alignment: .3, duration: const Duration(milliseconds: 300));
        });
      }
    });
  }

  /// The way back: it leaves, asking first when something written is not saved.
  Future<void> _leave() async {
    if (widget.dirty && !await confirmSheet(context, title: 'Ai modificări nesalvate. Renunți la ele?', confirm: 'Renunț', danger: true)) return;
    if (mounted) Navigator.of(context).pop(widget.leaveResult?.call() ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final steps = widget.steps;
    final busy = widget.busy || _working;
    // The mobile app floats its options on every screen it runs on.
    final phone = MediaQuery.sizeOf(context).width < 1100; // narrower: a floating button
    final actions = [
      if (steps != null && steps.current > 0) PaButton('← Pasul anterior', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: busy ? null : () => _go(steps.current - 1)),
      PaButton(_last ? widget.saveLabel ?? 'Salvează' : 'Continuă →', size: PaBtnSize.sm, busy: busy, onTap: busy ? null : _submit),
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) { if (!didPop) _leave(); },
      child: Scaffold(backgroundColor: Pa.ground, body: SafeArea(child: Stack(children: [Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: phone ? 860 : 1240),
        // On a wide screen the panel is a column on the right of the document (laid right to left: the panel comes first).
        child: Flex(direction: phone ? Axis.vertical : Axis.horizontal, textDirection: TextDirection.rtl, crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: phone ? null : 300, child: Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 8), child: PaCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), textColor: Pa.ink, radius: 18,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PaIconButton('back', label: 'Renunță', small: true, flat: true, onTap: _leave),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text.rich(TextSpan(style: PaType.text(16, weight: FontWeight.w700, color: Pa.ink, height: 1.25), children: [
                  TextSpan(text: widget.title),
                  if (widget.subject != null) TextSpan(text: ' · ${widget.subject}', style: const TextStyle(fontWeight: FontWeight.w500, color: Color(0xFF475569))),
                ])),
                if (widget.missing > 0 || widget.dirty) Padding(padding: const EdgeInsets.only(top: 4), child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (widget.missing > 0) Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2), decoration: BoxDecoration(color: Pa.b100, borderRadius: BorderRadius.circular(999)),
                      child: Text('Mai e de completat: ${widget.missing}', style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700))),
                  if (widget.dirty) Text('nesalvat', style: PaType.text(12, color: Pa.soft).copyWith(fontStyle: FontStyle.italic)),
                ])),
              ])),
            ]),
            if (!phone) ...[
              const SizedBox(height: 10),
              Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: actions),
            if (steps != null) ...[
                const SizedBox(height: 10),
                const Divider(height: 1, thickness: 1, color: Color(0xFFEEF2F7)),
                const SizedBox(height: 8),
                Row(children: [
                  for (final (i, label) in steps.labels.indexed) ...[
                    if (i > 0) Container(width: 14, height: 2, margin: const EdgeInsets.symmetric(horizontal: 4), color: steps.done[i - 1] ? const Color(0xFF86EFAC) : const Color(0xFFE2E8F0)),
                    // Only the current step says its name on a phone.
                    _step(i, label, steps),
                  ],
                ]),
              ],
            ],
            if (_checked && _blocked && widget.problems.isNotEmpty) Container(
              margin: const EdgeInsets.only(top: 10), constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .22),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10), decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(14)),
              child: SingleChildScrollView(child: Semantics(liveRegion: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text('Nu s-a salvat. Corectează:', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFFDC2626))),
                for (final p in widget.problems) Text('• $p', style: PaType.text(14, color: const Color(0xFFDC2626), height: 1.4)),
              ]))),
            ),
          ]),
        ))),
        Expanded(child: SingleChildScrollView(
          controller: _scroll, padding: EdgeInsets.fromLTRB(12, 4, 12, phone ? 96 : 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.lead != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: widget.lead),
            widget.sheet(_checked, _problemKey),
            if (widget.below != null) Padding(padding: const EdgeInsets.only(top: 16), child: PaCard(pad: true, textColor: Pa.ink, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Tot de completat', style: PaType.h3),
              if (widget.belowHint != null) Text(widget.belowHint!, style: PaType.hint),
              const SizedBox(height: 12),
              widget.below!,
            ]))),
          ]),
        )),
      ]))),
        if (phone && _menu) Positioned.fill(child: GestureDetector(onTap: () => setState(() => _menu = false), child: const ColoredBox(color: Color(0x470B1630)))),
        if (phone) Positioned(right: 16, bottom: 16, left: 16, child: Align(alignment: Alignment.bottomRight, child: _options(steps, actions, busy))),
      ]))),
    );
  }

  /// The floating button of a phone: it opens into the steps and the actions, and closes on a choice.
  Widget _options(SheetSteps? steps, List<Widget> actions, bool busy) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.end, children: [
        ExpandableSection(open: _menu, alignment: Alignment.bottomRight, child: Container(
          width: 280, margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(12),
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .55),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [BoxShadow(color: Color(0x47102878), blurRadius: 40, offset: Offset(0, 16))]),
          child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (steps != null) ...[
              for (final (i, label) in steps.labels.indexed) PaPressable(
                onTap: () => _go(i), semanticLabel: label,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44), padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(color: i == steps.current ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(14)),
                  child: Row(children: [
                    Container(width: 24, height: 24, alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle, color: i == steps.current ? Pa.b600 : steps.done[i] ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9)),
                        child: steps.done[i] && i != steps.current ? const Icon(Icons.check, size: 14, color: Color(0xFF15803D))
                            : Text('${i + 1}', style: PaType.text(12, weight: FontWeight.w600, color: i == steps.current ? Colors.white : const Color(0xFF475569)))),
                    const SizedBox(width: 10),
                    Expanded(child: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.text(13.5, weight: FontWeight.w600, color: i == steps.current ? Pa.b700 : Pa.ink))),
                  ]),
                ),
              ),
              const SizedBox(height: 10),
            ],
            for (final (i, action) in actions.reversed.indexed) ...[if (i > 0) const SizedBox(height: 8), action],
          ])),
        )),
        PaButton(_menu ? 'Închide' : widget.missing > 0 ? 'Mai e de completat: ${widget.missing}' : widget.dirty ? 'Nesalvat · Opțiuni' : 'Opțiuni',
            trailingIcon: _menu ? 'down' : 'chevron', busy: busy, onTap: () {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _menu = !_menu);
        }),
      ]);

  Widget _step(int i, String label, SheetSteps steps) {
    final current = i == steps.current, done = steps.done[i] && !current;
    final circle = Container(width: 24, height: 24, alignment: Alignment.center,
        decoration: BoxDecoration(shape: BoxShape.circle, color: current ? Pa.b600 : done ? const Color(0xFFDCFCE7) : const Color(0xFFF1F5F9)),
        child: done ? const Icon(Icons.check, size: 14, color: Color(0xFF15803D))
            : Text('${i + 1}', style: PaType.text(12, weight: FontWeight.w600, color: current ? Colors.white : const Color(0xFF475569))));
    final button = Semantics(selected: current, child: PaPressable(
      onTap: () => _go(i), semanticLabel: label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 36), padding: EdgeInsets.symmetric(horizontal: current ? 10 : 2, vertical: 6),
        decoration: BoxDecoration(color: current ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          circle,
          if (current) ...[const SizedBox(width: 8), Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(13.5, weight: FontWeight.w600, color: Pa.b700)))],
        ]),
      ),
    ));
    return current ? Flexible(child: button) : button;
  }
}
