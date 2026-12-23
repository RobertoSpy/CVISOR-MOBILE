import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';

// TextSheetEditor.tsx: edits an organization's own wording of a document form, paragraph by paragraph.
// Placeholders `{key}` / `{key|b}` are shown as «Label» / **«Label»** while editing and stored back as `{key}`.

final _valuePattern = RegExp(r'\{([a-z_]+)(\|b)?\}');
final _runPattern = RegExp(r'\{([a-z_]+)(\|b)?\}|\*\*(.+?)\*\*');

String toEditableFormText(String text, List<Map<String, dynamic>> fields) {
  final labels = {for (final f in fields) str(f['key']): str(f['label'])};
  return text.replaceAllMapped(_valuePattern, (m) {
    final name = labels[m[1]];
    if (name == null || name.isEmpty) return m[0]!;
    return m[2] != null ? '**«$name»**' : '«$name»';
  });
}

String fromEditableFormText(String text, List<Map<String, dynamic>> fields) {
  final keys = {for (final f in fields) str(f['label']): str(f['key'])};
  return text
      .replaceAllMapped(RegExp(r'\*\*«([^»]+)»\*\*'), (m) => keys.containsKey(m[1]) ? '{${keys[m[1]]}|b}' : m[0]!)
      .replaceAllMapped(RegExp(r'«([^»]+)»'), (m) => keys.containsKey(m[1]) ? '{${keys[m[1]]}}' : m[0]!);
}

List<InlineSpan> _buildRuns(String text, Map<String, String> labels, TextStyle base) {
  final spans = <InlineSpan>[];
  var from = 0;
  for (final m in _runPattern.allMatches(text)) {
    if (m.start > from) spans.add(TextSpan(text: text.substring(from, m.start), style: base));
    if (m[1] != null) {
      final label = labels[m[1]] ?? m[1]!;
      final bold = m[2] != null;
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.baseline,
        baseline: TextBaseline.alphabetic,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
          margin: const EdgeInsets.symmetric(horizontal: 1),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(5)),
          child: Text(
            label,
            style: PaType.text((base.fontSize ?? 14) - 1, weight: bold ? FontWeight.w700 : FontWeight.w600, color: Pa.b800, height: base.height),
          ),
        ),
      ));
    } else {
      spans.addAll(_buildRuns(m[3] ?? '', labels, PaType.text(base.fontSize ?? 14, weight: FontWeight.w700, color: base.color, height: base.height)));
    }
    from = m.end;
  }
  if (from < text.length) spans.add(TextSpan(text: text.substring(from), style: base));
  return spans;
}

/// Mobile-safe port of TextSheetEditor.tsx: paragraphs and signature blocks with per-block edit, add and remove tools.
class TextSheetEditor extends StatefulWidget {
  const TextSheetEditor({
    super.key,
    required this.blocks,
    required this.fields,
    required this.editable,
    required this.onChange,
    this.part,
  });
  final List<Map<String, dynamic>> blocks;
  final List<Map<String, dynamic>> fields;
  final bool editable;
  final int? part;
  final ValueChanged<List<Map<String, dynamic>>> onChange;

  @override
  State<TextSheetEditor> createState() => _TextSheetEditorState();
}

class _TextSheetEditorState extends State<TextSheetEditor> {
  List<Map<String, dynamic>> get blocks => widget.blocks;
  List<Map<String, dynamic>> get fields => widget.fields;
  bool get editable => widget.editable;
  int? get part => widget.part;
  void onChange(List<Map<String, dynamic>> next) => widget.onChange(next);

  Future<void> _editBlock(BuildContext context, int absIndex, Map<String, dynamic> block) async {
    final saved = await showPaSheet<Map<String, dynamic>>(
      context,
      title: block['type'] == 'signatures' ? 'Semnături' : 'Modifică paragraful',
      builder: (ctx) => _BlockEditorSheet(block: block, fields: fields, onSave: (b) => Navigator.of(ctx).pop(b)),
    );
    if (saved == null) return;
    final next = List<Map<String, dynamic>>.from(blocks);
    next[absIndex] = saved;
    onChange(next);
  }

  Future<void> _addAfter(BuildContext context, int absIndex) async {
    final blank = <String, dynamic>{'type': 'p', 'text': ''};
    final saved = await showPaSheet<Map<String, dynamic>>(
      context,
      title: 'Paragraf nou',
      builder: (ctx) => _BlockEditorSheet(block: blank, fields: fields, onSave: (b) => Navigator.of(ctx).pop(b)),
    );
    if (saved == null) return;
    final next = List<Map<String, dynamic>>.from(blocks);
    next.insert(absIndex, saved);
    onChange(next);
  }

  // Rule 13: the text is a draft until "Salvează", so the paragraph goes at once and undo puts it back where it was.
  void _removeAt(int absIndex) {
    final block = blocks[absIndex];
    onChange(List<Map<String, dynamic>>.from(blocks)..removeAt(absIndex));
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: const Text('Paragraf șters.'),
      duration: Motion.undoWindow,
      behavior: SnackBarBehavior.floating,
      action: SnackBarAction(label: 'Anulează', onPressed: () {
        if (mounted) onChange(List<Map<String, dynamic>>.from(blocks)..insert(absIndex.clamp(0, blocks.length), block));
      }),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final breaks = <int>[for (var i = 0; i < blocks.length; i++) if (blocks[i]['type'] == 'part') i];
    final start = part != null && part! > 0 ? (part! - 1 < breaks.length ? breaks[part! - 1] + 1 : blocks.length) : 0;
    final end = part != null && part! < breaks.length ? breaks[part!] : blocks.length;
    final shown = blocks.sublist(start.clamp(0, blocks.length), end.clamp(0, blocks.length));
    final labels = {for (final f in fields) str(f['key']): str(f['label'])};
    final baseStyle = PaType.text(14, color: const Color(0xFF0F172A), height: 1.55);

    return PaCard(
      pad: true,
      textColor: Pa.ink,
      // Rules 4 and 13: the card shrinks over a removed paragraph and grows when one is added or brought back.
      child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, child: RegCol(gap: 10, [
        for (var i = 0; i < shown.length; i++) () {
          final block = shown[i];
          final absIndex = start + i;
          if (block['type'] == 'space') return const SizedBox(height: 8);
          final Widget body;
          if (block['type'] == 'signatures') {
            final cols = (block['columns'] as List? ?? const [])
                .map((c) => (c as List? ?? const []).map((l) => str(l)).toList())
                .toList();
            body = LayoutBuilder(builder: (context, box) {
              final narrow = box.maxWidth < 360 || cols.length > 2;
              Widget colWidget(List<String> lines) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in lines)
                        line.isEmpty
                            ? const SizedBox(height: 16)
                            : Text.rich(TextSpan(children: _buildRuns(line, labels, baseStyle.copyWith(fontSize: 13)))),
                    ],
                  );
              if (narrow) {
                return RegCol(gap: 12, [for (final c in cols) colWidget(c)]);
              }
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var c = 0; c < cols.length; c++) ...[
                  if (c > 0) const SizedBox(width: 12),
                  Expanded(child: colWidget(cols[c])),
                ],
              ]);
            });
          } else {
            final align = block['align'] == 'center' ? TextAlign.center : TextAlign.start;
            final leftPad = toDouble(block['hang'] ?? block['left']).clamp(0.0, 28.0);
            body = Padding(
              padding: EdgeInsets.only(left: leftPad),
              child: Text.rich(
                TextSpan(children: _buildRuns(str(block['text']), labels, baseStyle)),
                textAlign: align,
              ),
            );
          }

          return Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: editable ? const Color(0xFFFBFDFF) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              border: editable ? Border.all(color: Pa.line) : null,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              body,
              if (editable) ...[
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  PaButton('Modifică', icon: 'edit', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _editBlock(context, absIndex, block)),
                  PaButton('Adaugă după', icon: 'plus', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _addAfter(context, absIndex + 1)),
                  PaButton('Șterge', icon: 'trash', kind: PaBtnKind.red, size: PaBtnSize.sm, onTap: () => _removeAt(absIndex)),
                ]),
              ],
            ]),
          );
        }(),
        if (editable)
          Align(
            alignment: Alignment.centerLeft,
            child: PaButton(
              'Adaugă un paragraf la final',
              icon: 'plus',
              kind: PaBtnKind.soft,
              size: PaBtnSize.sm,
              onTap: () => _addAfter(context, end),
            ),
          ),
      ])),
    );
  }
}

class _BlockEditorSheet extends StatefulWidget {
  const _BlockEditorSheet({required this.block, required this.fields, required this.onSave});
  final Map<String, dynamic> block;
  final List<Map<String, dynamic>> fields;
  final ValueChanged<Map<String, dynamic>> onSave;
  @override
  State<_BlockEditorSheet> createState() => _BlockEditorSheetState();
}

class _BlockEditorSheetState extends State<_BlockEditorSheet> {
  late final bool _signatures = widget.block['type'] == 'signatures';
  late final TextEditingController _ctrl;
  late String _align = widget.block['align'] == 'center' ? 'center' : 'left';

  @override
  void initState() {
    super.initState();
    final initial = _signatures
        ? (widget.block['columns'] as List? ?? const [])
            .map((col) => (col as List? ?? const []).map((l) => toEditableFormText(str(l), widget.fields)).join('\n'))
            .join('\n---\n')
        : toEditableFormText(str(widget.block['text']), widget.fields);
    _ctrl = TextEditingController(text: initial);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _insert(String before, [String after = '']) {
    final value = _ctrl.value;
    final text = value.text;
    final start = value.selection.start < 0 ? text.length : value.selection.start;
    final end = value.selection.end < 0 ? text.length : value.selection.end;
    final next = text.substring(0, start) + before + text.substring(start, end) + after + text.substring(end);
    _ctrl.value = TextEditingValue(
      text: next,
      selection: TextSelection(baseOffset: start + before.length, extentOffset: end + before.length),
    );
  }

  void _save() {
    if (_signatures) {
      final cols = _ctrl.text
          .split(RegExp(r'\n-{3,}\n'))
          .take(3)
          .map((col) => col.split('\n').map((l) => fromEditableFormText(l.trim(), widget.fields)).toList())
          .toList();
      widget.onSave({...widget.block, 'columns': cols});
      return;
    }
    final next = Map<String, dynamic>.from(widget.block)
      ..['type'] = 'p'
      ..['text'] = fromEditableFormText(_ctrl.text.trim(), widget.fields);
    if (_align == 'center') {
      next['align'] = 'center';
    } else {
      next.remove('align');
    }
    widget.onSave(next);
  }

  @override
  Widget build(BuildContext context) => RegCol(gap: 12, [
        PaTextField(
          label: 'Textul paragrafului',
          controller: _ctrl,
          maxLines: 6,
          maxLength: 4000,
        ),
        if (widget.fields.isNotEmpty)
          CustomSelect(
            value: '',
            placeholder: 'Inserează un câmp',
            field: true,
            options: [for (final f in widget.fields) (str(f['key']), str(f['label']))],
            onChanged: (k) {
              final f = widget.fields.where((x) => str(x['key']) == k).firstOrNull;
              if (f != null) _insert('«${str(f['label'])}»');
            },
          ),
        if (!_signatures)
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            PaButton('Aldin', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _insert('**', '**')),
            SizedBox(
              width: 170,
              child: CustomSelect(
                value: _align,
                placeholder: 'Aliniere',
                size: 'sm',
                field: true,
                options: const [('left', 'Stânga-dreapta'), ('center', 'Centrat')],
                onChanged: (v) => setState(() => _align = v),
              ),
            ),
          ]),
        Text(
          _signatures
              ? 'Câte un rând pe linie; coloanele se despart cu un rând „---”. Un rând gol lasă loc pentru semnătură.'
              : 'Câmpurile din «» se completează singure pe fiecare document. Textul între ** ** apare îngroșat.',
          style: PaType.hint,
        ),
        PaButton('Gata', block: true, onTap: _save),
      ]);
}
