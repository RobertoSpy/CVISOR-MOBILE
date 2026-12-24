import '../../../core/ui/motion.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import '../../../core/theme/tokens.dart';
import '../../../core/theme/type.dart';
import '../../../core/ui/overlays.dart';
import '../../../core/ui/widgets.dart';
import 'paper_preview.dart';
import 'reference_paper.dart';

// „Formular peste foaie”: the official document as a white sheet, filled where its values print. The HTML made from the
// organization's DOCX (the site's sheet/templates, copied by tool/sync-sheets.mjs) is the document; each
// <span class="fld" data-slot> in it becomes, in place, a field to fill (an editable slot), a value changed elsewhere
// (a derived slot) or, read only, the value on its dotted line (the site's DocumentSheet.tsx and sheet.css). On a phone
// the editor flows to the screen's width while keeping the paragraph's alignment.

const _pageBreak = '<!--hn-page-->';
const _partBreak = '<!--hn-part-->';

class SheetTemplate {
  const SheetTemplate({required this.html, required this.padding, required this.size, required this.color, required this.line,
    this.widthMm = 210, this.heightMm = 297, this.letterhead, this.paper = const []});
  factory SheetTemplate.fromJson(Map<String, dynamic> json, {List<PaperPage> paper = const []}) {
    final page = json['page'] as Map<String, dynamic>;
    double number(Object? v, double fallback) => double.tryParse('$v'.replaceAll(RegExp(r'[^0-9.]'), '')) ?? fallback;
    final padding = '${page['padding']}'.split(RegExp(r'\s+')).map((p) => number(p, 20)).toList();
    final box = json['letterhead'] as Map<String, dynamic>?;
    return SheetTemplate(
      html: '${json['html']}', paper: paper, size: number(page['size'], 11), line: number(page['line'], 1.17),
      widthMm: number(page['width'], 210), heightMm: number(page['height'], 297),
      color: Color(0xFF000000 | int.parse('${page['color']}'.replaceFirst('#', ''), radix: 16)),
      // CSS order: top, right, bottom, left (millimetres).
      padding: (padding[0], padding.length > 1 ? padding[1] : padding[0], padding.length > 2 ? padding[2] : padding[0], padding.length > 3 ? padding[3] : padding.length > 1 ? padding[1] : padding[0]),
      letterhead: box == null ? null : (number(box['x'], 0) * ('${box['x']}'.startsWith('-') ? -1 : 1), number(box['y'], 0) * ('${box['y']}'.startsWith('-') ? -1 : 1), number(box['width'], 100), number(box['height'], 100)),
    );
  }
  final String html;
  final List<PaperPage> paper;
  final (double, double, double, double) padding;
  /// Font size in points and line height of the page.
  final double size, line, widthMm, heightMm;
  final Color color;
  /// Where the original's letterhead paper lies, in % of the page.
  final (double, double, double, double)? letterhead;

  SheetTemplate _with(String part, int index) => SheetTemplate(html: part, padding: padding, size: size, color: color, line: line,
      widthMm: widthMm, heightMm: heightMm, letterhead: letterhead,
      paper: html.contains(_partBreak) && paper.length == 2 ? [paper[index == 0 ? 0 : 1]] : paper);

  /// The documents a form holds, each as a template of its own (the annexes of the volunteer sheet).
  List<SheetTemplate> get parts => [for (final (i, p) in html.split(_partBreak).indexed) _with(p, i)];

  /// The slots the template fills, in the order they appear.
  List<String> get slots => {for (final m in RegExp(r'data-slot="([a-z_]+)"').allMatches(html)) m[1]!}.toList();
}

Map<String, SheetTemplate>? _templates;

Future<Map<String, dynamic>> _loadSheetJson(String name) async {
  final bytes = await rootBundle.load('assets/sheets/$name.json');
  return jsonDecode(utf8.decode(bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes))) as Map<String, dynamic>;
}

/// The sheets of the app's documents: contract, fisa, certificat, raport, amendment, attestation.
Future<Map<String, SheetTemplate>> loadSheets() async {
  if (_templates != null) return _templates!;
  final json = await _loadSheetJson('templates');
  final paper = await _loadSheetJson('paper');
  return _templates = {for (final e in json.entries) e.key: SheetTemplate.fromJson(e.value as Map<String, dynamic>,
      paper: [for (final page in (paper[e.value['paperId']] as List? ?? const [])) PaperPage(page)])};
}

class SlotDef {
  const SlotDef(this.label, {this.edit, this.source, this.options = const [], this.required = false, this.locked = false, this.maxLength, this.placeholder, this.error});
  final String label;
  /// text, number, date, rich or select. Without it the slot is derived: it shows its value.
  final String? edit;
  /// Where a derived value comes from.
  final String? source;
  final List<(String, String)> options;
  final bool required, locked;
  final int? maxLength;
  final String? placeholder;
  /// What is wrong with the value: the field is marked and says it.
  final String? error;
  SlotDef withError(String message) => SlotDef(label, edit: edit, source: source, options: options, required: required, locked: locked, maxLength: maxLength, placeholder: placeholder, error: message);
}

String sheetDate(String value) => value.replaceFirstMapped(RegExp(r'^(\d{4})-(\d{2})-(\d{2})$'), (m) => '${m[3]}.${m[2]}.${m[1]}');

/// 01.12.2026 -> 2026-12-01 when it is a real day, else ''.
String sheetIsoDate(String text) {
  final m = RegExp(r'^(\d{2})\.(\d{2})\.(\d{4})$').firstMatch(text);
  if (m == null) return '';
  final iso = '${m[3]}-${m[2]}-${m[1]}';
  final d = DateTime.tryParse(iso);
  return d != null && d.toIso8601String().startsWith(iso) ? iso : '';
}

const _accent = Color(0xFF2563EB), _error = Color(0xFFDC2626), _paperInk = Color(0xFF0F172A), _paperMuted = Color(0xFF64748B), _strong = Color(0xFFA3A3A3);
const _px = 4 / 3; // CSS pixels in a point
const _mm = 96 / 25.4;

class DocumentSheet extends StatelessWidget {
  const DocumentSheet({super.key, required this.template, required this.slots, required this.values, required this.label, this.onChanged, this.variant, this.after, this.letterhead, this.checked = false, this.problemKey, this.previewTemplate, this.previewPaper});
  final SheetTemplate template;
  final SheetTemplate? previewTemplate;
  final WidgetBuilder? previewPaper;
  final Map<String, SlotDef> slots;
  final Map<String, String> values;
  final String label;
  /// Without it the sheet is read only.
  final void Function(String key, String value)? onChanged;
  /// Shows only the parts marked `data-when` with this value (the clause of the amendment's type).
  final String? variant;
  /// What the document continues with after its template (the report's table).
  final Widget? after;
  /// The organization's letterhead paper (an image).
  final Uint8List? letterhead;
  /// Save was pressed with something left: every field to fix is red.
  final bool checked;
  /// Given to the first field to fix, so the page can go to it.
  final GlobalKey? problemKey;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final editing = onChanged != null;
        final width = math.min(box.maxWidth, template.widthMm * _mm);
        final content = editing
            ? _paper(context, width, phone: box.maxWidth < 576)
            : _fitPaper(context, box.maxWidth);
        if (!editing && after == null) return content;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(alignment: Alignment.centerRight, child: PressScale(child: TextButton.icon(
            onPressed: () {
              final preview = DocumentSheet(template: previewTemplate ?? template, slots: slots, values: Map.of(values),
                  label: label, letterhead: letterhead, variant: variant, after: after);
              showPaperPreview(context, title: 'Previzualizare', paper: previewPaper == null ? LayoutBuilder(
                builder: (context, viewport) => preview._fitPaper(context, viewport.maxWidth)) : previewPaper!(context));
            },
            icon: const Icon(Icons.zoom_in, size: 18), label: const Text('Previzualizare'),
          ))),
          content,
        ]);
      });

  // Always the template's own text (real letters in black ink), never the scanned page image of the original form.
  Widget _fitPaper(BuildContext context, double available) {
    // The width of the original page where its measures are known, so preview and print agree.
    final natural = template.paper.isEmpty ? template.widthMm * _mm : template.paper.first.width * _px;
    return Center(child: SizedBox(width: math.min(available, natural), child: FittedBox(
      fit: BoxFit.fitWidth, alignment: Alignment.topCenter,
      child: MediaQuery.withNoTextScaling(child: SizedBox(width: natural, child: _paper(context, natural, phone: false))),
    )));
  }

  Widget _paper(BuildContext context, double width, {required bool phone}) {
        final (top, right, bottom, left) = template.padding;
        final scale = width / (template.widthMm * _mm);
        final pageHeight = template.heightMm * _mm * scale;
        final paper = letterhead != null && template.letterhead != null;
        final padding = phone ? const EdgeInsets.all(12) : EdgeInsets.fromLTRB(left * _mm * scale, top * _mm * scale, right * _mm * scale, bottom * _mm * scale);
        final render = _Render(this, context, phone: phone, base: (phone ? math.max(template.size, 10.0) : template.size) * _px);
        final pages = template.html.split(_pageBreak).where((p) => p.trim().isNotEmpty).toList();
        final content = Semantics(
          label: label, container: true, explicitChildNodes: true,
          child: Center(child: SizedBox(width: width, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, page) in pages.indexed) Padding(
              padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
              child: Container(
                constraints: phone ? null : BoxConstraints(minHeight: pageHeight),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFE5E5E5)),
                    boxShadow: const [BoxShadow(color: Color(0x12000000), blurRadius: 12, offset: Offset(0, 2))]),
                child: Stack(children: [
                  // The letterhead paper behind the text, where the original has it: its header above, its footer below.
                  if (paper) Positioned(left: 0, right: 0, top: 0, height: top * _mm * scale, child: _Letterhead(letterhead!, template.letterhead!, width, pageHeight, footer: false)),
                  if (paper) Positioned(left: 0, right: 0, bottom: 0, height: pageHeight * .12, child: _Letterhead(letterhead!, template.letterhead!, width, pageHeight, footer: true)),
                  Padding(
                    padding: paper ? padding.copyWith(top: math.max(padding.top, top * _mm * scale), bottom: math.max(padding.bottom, pageHeight * .12)) : padding,
                    child: DefaultTextStyle(
                      style: TextStyle(fontFamily: 'Carlito', fontSize: render.base, height: template.line, color: Colors.black),
                      // Long documents are cut into pages; a phone has no A4 sheet, so its pages are two widths tall.
                      child: _Paged(room: phone ? width * 2 : pageHeight - (top + bottom) * _mm * scale, children: [
                        ...render.blocks(html.parseFragment(page).nodes),
                        if (i == pages.length - 1 && after != null) after!,
                      ]),
                    ),
                  ),
                ]),
              ),
            ),
          ]))),
        );
        if (!phone || onChanged == null) return content;
        return Builder(builder: (sheetContext) => GestureDetector(
          excludeFromSemantics: true, behavior: HitTestBehavior.translucent,
          onTapUp: (tap) => _InlineCalendar.hitInMargin(sheetContext, tap.globalPosition), child: content));
  }
}

class _Letterhead extends StatelessWidget {
  const _Letterhead(this.bytes, this.box, this.width, this.pageHeight, {required this.footer});
  final Uint8List bytes;
  final (double, double, double, double) box;
  final double width, pageHeight;
  final bool footer;
  @override
  Widget build(BuildContext context) {
    final (x, y, w, h) = box;
    return ExcludeSemantics(child: IgnorePointer(child: LayoutBuilder(builder: (context, band) => ClipRect(child: Stack(children: [
      Positioned(left: width * x / 100, top: pageHeight * y / 100 - (footer ? pageHeight - band.maxHeight : 0), width: width * w / 100, height: pageHeight * h / 100,
          child: Image.memory(bytes, fit: BoxFit.fill, gaplessPlayback: true, errorBuilder: (_, _, _) => const SizedBox.shrink())),
    ])))));
  }
}

/// The inline style of a node, as far as the forms use CSS.
class _Css {
  _Css(dom.Element element)
      : values = {
          for (final d in (element.attributes['style'] ?? '').split(';'))
            if (d.contains(':')) d.substring(0, d.indexOf(':')).trim(): d.substring(d.indexOf(':') + 1).trim(),
        };
  final Map<String, String> values;
  /// A length in CSS pixels (pt, mm or px).
  double? length(String key) {
    final v = values[key];
    if (v == null) return null;
    final n = double.tryParse(v.replaceAll(RegExp(r'[a-z%]+$'), ''));
    if (n == null) return null;
    return v.endsWith('pt') ? n * _px : v.endsWith('mm') ? n * _mm : n;
  }

  double? get percentWidth => values['width']?.endsWith('%') == true ? double.tryParse(values['width']!.replaceAll('%', '')) : null;
  bool? get bold => values['font-weight'] == null ? null : (int.tryParse(values['font-weight']!) ?? (values['font-weight'] == 'bold' ? 700 : 400)) >= 600;
  Color? get color {
    final m = RegExp(r'^#([0-9a-fA-F]{6})$').firstMatch(values['color'] ?? '');
    return m == null ? null : Color(0xFF000000 | int.parse(m[1]!, radix: 16));
  }
}

class _Render {
  _Render(this.sheet, this.context, {required this.phone, required this.base});
  final DocumentSheet sheet;
  final BuildContext context;
  final bool phone;
  final double base;
  /// How many fields of each slot were drawn: the key of a field is its slot and its occurrence.
  final _seen = <String, int>{};
  bool _problemGiven = false;

  bool get editing => sheet.onChanged != null;

  bool _hidden(dom.Element e) {
    final when = e.attributes['data-when'];
    if (when != null && !when.split(' ').contains(sheet.variant ?? '')) return true;
    return !editing && e.classes.contains('edit-only');
  }

  List<Widget> blocks(List<dom.Node> nodes) => [
        for (final node in nodes)
          if (node is dom.Element && !_hidden(node))
            // Under each other on a phone, the columns are only their paragraphs: kept as one block, the whole form
            // would not fit under its title and would leave the first page empty.
            if (phone && node.classes.contains('hn-cols')) ...blocks(node.nodes) else block(node),
      ];

  Widget block(dom.Element e) {
    final css = _Css(e);
    if (e.localName == 'p') return paragraph(e);
    if (e.localName == 'table') {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final row in e.querySelectorAll('tr')) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final cell in row.children) Expanded(flex: math.max(1, (_Css(cell).percentWidth ?? 50).round()),
              child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4 * _px), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocks(cell.nodes)))),
        ]),
      ]);
    }
    if (e.classes.contains('hn-tbs')) {
      // Text boxes of the DOCX (signature blocks): several at one height side by side, under each other on a phone.
      final boxes = [for (final b in e.children) if (!_hidden(b)) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocks(b.nodes))];
      return Padding(padding: const EdgeInsets.symmetric(vertical: 6 * _px), child: phone || boxes.length == 1
          ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: boxes)
          : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final b in boxes) Expanded(child: b)]));
    }
    final children = e.children.where((c) => !_hidden(c)).toList();
    if (!phone && e.classes.contains('hn-cols') && css.values['column-count'] == '2') {
      return _PaperColumns(gap: css.length('column-gap') ?? 0,
          split: children.indexWhere((c) => _Css(c).values['break-before'] == 'column'),
          children: children.map(block).toList());
    }
    if (css.values['display'] == 'flex') {
      return Padding(padding: EdgeInsets.only(top: css.length('margin-top') ?? 0), child: Row(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final c in children) Expanded(flex: math.max(1, (_Css(c).percentWidth ?? 50).round()), child: block(c)),
      ]));
    }
    final inner = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: blocks(e.nodes));
    if (e.classes.contains('hn-att-choices')) {
      return Container(margin: const EdgeInsets.only(top: 18 * _px), padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(color: const Color(0xFFF1F5F9), border: Border.all(color: const Color(0xFFD4D4D4)), borderRadius: BorderRadius.circular(8)), child: inner);
    }
    return inner;
  }

  Widget paragraph(dom.Element e) {
    final css = _Css(e);
    final size = css.length('font-size') ?? base;
    final style = TextStyle(
      fontFamily: 'Carlito', fontSize: size, color: Colors.black,
      height: double.tryParse(css.values['line-height'] ?? '') ?? sheet.template.line,
      fontWeight: css.bold == true ? FontWeight.w700 : FontWeight.w400,
      letterSpacing: css.length('letter-spacing'),
    );
    final align = switch (css.values['text-align']) { 'center' => TextAlign.center, 'right' => TextAlign.right, 'justify' || null => TextAlign.justify, _ => TextAlign.left };
    var left = math.max(0.0, css.length('padding-left') ?? 0);
    var indent = math.max(0.0, css.length('text-indent') ?? 0);
    if (phone) { left = math.min(left, 24); indent = math.min(indent, 24); }

    // A block field (a text of several lines) takes the whole width: the paragraph is cut around it.
    final parts = <Widget>[];
    var spans = <InlineSpan>[];
    void flush() {
      if (spans.isEmpty) return;
      final text = spans;
      spans = [];
      if (text.every((s) => s is TextSpan && (s.toPlainText().trim().isEmpty))) return;
      parts.add(Text.rich(TextSpan(style: style, children: [if (indent > 0 && parts.isEmpty) WidgetSpan(child: SizedBox(width: indent)), ...text]), textAlign: align));
    }

    void inline(List<dom.Node> nodes, TextStyle current) {
      for (final node in nodes) {
        if (node is dom.Text) {
          final text = node.text.replaceAll('​', '').replaceAll(RegExp(r'[\n\t ]+'), ' ');
          if (text.isNotEmpty) spans.add(TextSpan(text: text, style: current));
          continue;
        }
        if (node is! dom.Element || _hidden(node)) continue;
        if (node.localName == 'br') { spans.add(const TextSpan(text: '\n')); continue; }
        final own = _Css(node);
        var next = current.copyWith(
          fontWeight: node.localName == 'b' || own.bold == true ? FontWeight.w700 : own.bold == false ? FontWeight.w400 : null,
          fontSize: own.length('font-size'),
        );
        if (node.classes.contains('fld')) {
          final key = node.attributes['data-slot'] ?? '';
          final lines = int.tryParse(node.attributes['data-lines'] ?? '') ?? 1;
          if (node.attributes['data-bold'] == '1') next = next.copyWith(fontWeight: FontWeight.w700);
          final def = sheet.slots[key];
          final block = lines > 1 || node.classes.contains('fld-block');
          if (block) {
            flush();
            parts.add(_blockField(key, def, next, lines));
          } else {
            spans.add(_inlineField(key, def, next, double.tryParse(node.attributes['data-width'] ?? '') ?? 10));
          }
        } else if (node.classes.contains('hn-tab')) {
          spans.add(const WidgetSpan(child: SizedBox(width: 36 * _px)));
        } else if (node.classes.contains('hn-num')) {
          spans.add(WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic,
              child: ConstrainedBox(constraints: BoxConstraints(minWidth: math.min(own.length('min-width') ?? 0, phone ? 28 : 200)), child: Text(node.text.replaceAll('​', ''), style: next))));
        } else {
          inline(node.nodes, next);
        }
      }
    }

    inline(e.nodes, style);
    flush();
    // An empty paragraph of the DOCX is a blank line (a shorter one on a phone).
    if (parts.isEmpty) parts.add(SizedBox(height: size * sheet.template.line * (phone ? .5 : 1)));
    return Padding(
      padding: EdgeInsets.only(left: left, top: css.length('margin-top') ?? 0, bottom: css.length('margin-bottom') ?? 0),
      child: parts.length == 1 ? parts.first : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: parts),
    );
  }

  /// The key of this occurrence of a slot, and whether it is the first field to fix.
  Key _keyFor(String slot, SlotDef def, String value) {
    final n = _seen.update(slot, (v) => v + 1, ifAbsent: () => 0);
    final wrong = def.error != null || (def.required && value.trim().isEmpty);
    if (wrong && !_problemGiven && sheet.problemKey != null) {
      _problemGiven = true;
      return sheet.problemKey!;
    }
    return ValueKey('slot-$slot-$n');
  }

  String _shown(SlotDef? def, String value) => def?.edit == 'date' || RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) ? sheetDate(value) : value;

  InlineSpan _inlineField(String key, SlotDef? def, TextStyle style, double width) {
    final value = sheet.values[key] ?? '';
    final shown = _shown(def, value);
    // Read only: the value on its dotted line, or the dotted line to be filled by hand.
    if (!editing) {
      return shown.isEmpty ? TextSpan(text: '.' * math.max(6, (width * 1.4).round()), style: style)
          : TextSpan(text: shown, style: style.copyWith(decoration: TextDecoration.underline, decorationStyle: TextDecorationStyle.dotted));
    }
    // A value that comes from elsewhere reads as the document's own text; missing, its name in grey.
    if (def?.edit == null) {
      return shown.isEmpty ? TextSpan(text: def?.label ?? key, style: style.copyWith(color: _paperMuted, fontStyle: FontStyle.italic)) : TextSpan(text: shown, style: style);
    }
    return WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 1),
      child: _SheetField(key: _keyFor(key, def!, value), slot: key, def: def, value: value, style: style, checked: sheet.checked, onChanged: (v) => sheet.onChanged!(key, v)),
    ));
  }

  Widget _blockField(String key, SlotDef? def, TextStyle style, int lines) {
    final value = sheet.values[key] ?? '';
    final line = (style.fontSize ?? base) * (style.height ?? sheet.template.line);
    if (!editing) {
      return value.isEmpty
          ? Column(children: [for (var i = 0; i < lines; i++) Container(height: line, decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Colors.black38))))])
          : Text(_shown(def, value), style: style);
    }
    if (def?.edit == null) {
      return Text(value.isEmpty ? def?.label ?? key : value, style: value.isEmpty ? style.copyWith(color: _paperMuted, fontStyle: FontStyle.italic) : style);
    }
    return Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: _SheetField(
        key: _keyFor(key, def!, value), slot: key, def: def, value: value, style: style, checked: sheet.checked, lines: math.max(lines, 2), onChanged: (v) => sheet.onChanged!(key, v)));
  }
}

/// Word's two-column sections keep a paragraph in one column. An explicit
/// column break wins; otherwise the browser balances the two column heights.
class _PaperColumns extends MultiChildRenderObjectWidget {
  const _PaperColumns({required this.gap, required this.split, required super.children});
  final double gap;
  final int split;

  @override
  RenderObject createRenderObject(BuildContext context) => _ColumnLayout(gap, split);

  @override
  void updateRenderObject(BuildContext context, _ColumnLayout renderObject) {
    if (renderObject.gap == gap && renderObject.split == split) return;
    renderObject.gap = gap;
    renderObject.split = split;
    renderObject.markNeedsLayout();
  }
}

class _ColumnParentData extends ContainerBoxParentData<RenderBox> {}

class _ColumnLayout extends RenderBox with ContainerRenderObjectMixin<RenderBox, ContainerBoxParentData<RenderBox>>,
    RenderBoxContainerDefaultsMixin<RenderBox, ContainerBoxParentData<RenderBox>> {
  _ColumnLayout(this.gap, this.split);
  double gap;
  int split;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _ColumnParentData) child.parentData = _ColumnParentData();
  }

  @override
  void performLayout() {
    final width = (constraints.maxWidth - gap) / 2;
    final column = BoxConstraints.tightFor(width: width);
    final heights = <double>[0];
    final children = getChildrenAsList();
    for (final child in children) {
      child.layout(column, parentUsesSize: true);
      heights.add(heights.last + child.size.height);
    }
    var boundary = split;
    if (boundary < 0) {
      boundary = 0;
      for (var i = 1; i < heights.length; i++) {
        if ((2 * heights[i] - heights.last).abs() < (2 * heights[boundary] - heights.last).abs()) boundary = i;
      }
    }
    for (var i = 0; i < children.length; i++) {
      final data = children[i].parentData! as ContainerBoxParentData<RenderBox>;
      data.offset = i < boundary ? Offset(0, heights[i]) : Offset(width + gap, heights[i] - heights[boundary]);
    }
    size = constraints.constrain(Size(constraints.maxWidth, math.max(heights[boundary], heights.last - heights[boundary])));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) => defaultHitTestChildren(result, position: position);
}

/// One field of the sheet: a box in the run of the text, in the document's font.
class _SheetField extends StatefulWidget {
  const _SheetField({super.key, required this.slot, required this.def, required this.value, required this.style, required this.onChanged, required this.checked, this.lines = 1});
  final String slot, value;
  final SlotDef def;
  final TextStyle style;
  final ValueChanged<String> onChanged;
  final bool checked;
  final int lines;
  @override
  State<_SheetField> createState() => _SheetFieldState();
}

class _SheetFieldState extends State<_SheetField> {
  late final _text = TextEditingController(text: _asShown(widget.value));
  final _focus = FocusNode();
  bool _hover = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(_focusChanged);
  }

  void _focusChanged() => setState(() {});

  bool get _date => widget.def.edit == 'date';
  String _asShown(String value) => widget.def.edit == 'date' ? sheetDate(value) : value;

  @override
  void didUpdateWidget(_SheetField old) {
    super.didUpdateWidget(old);
    // A half-typed date keeps its text; anything else follows the value (another field may have set it).
    final current = _date ? sheetIsoDate(_text.text) : _text.text;
    if (current != widget.value && !(_date && _focus.hasFocus && widget.value == old.value)) {
      _text.value = TextEditingValue(text: _asShown(widget.value), selection: TextSelection.collapsed(offset: _asShown(widget.value).length));
    }
  }

  @override
  void dispose() { _text.dispose(); _focus.dispose(); super.dispose(); }

  void _typed(String raw) {
    if (!_date) { widget.onChanged(raw); return; }
    final iso = sheetIsoDate(raw);
    if (iso.isNotEmpty || raw.isEmpty) widget.onChanged(iso);
    setState(() {});
  }

  Future<void> _pickDate() async {
    final current = DateTime.tryParse(widget.value) ?? DateTime.now();
    final picked = await showDatePicker(context: context, initialDate: current, firstDate: DateTime(1990), lastDate: DateTime(2100), helpText: widget.def.label);
    if (picked != null) widget.onChanged(picked.toIso8601String().substring(0, 10));
  }

  Future<void> _pickOption() async {
    final picked = await showPaSheet<String>(context, title: widget.def.label, builder: (ctx) => PaList(children: [
          for (final (value, label) in widget.def.options) PaRow(title: label, titleMaxLines: 2, chevron: false,
              trailing: value == widget.value ? const Icon(Icons.check, size: 18, color: _accent) : null, onTap: () => Navigator.of(ctx).pop(value)),
        ]));
    if (picked != null) widget.onChanged(picked);
  }

  @override
  Widget build(BuildContext context) {
    final control = _buildControl(context);
    if (!widget.def.required) return control;
    return Stack(children: [
      Padding(padding: const EdgeInsetsDirectional.only(start: 8), child: control),
      PositionedDirectional(start: 0, top: 0, child: ExcludeSemantics(child: Text('*',
          style: widget.style.copyWith(color: _paperMuted, fontWeight: FontWeight.bold)))),
    ]);
  }

  Widget _buildControl(BuildContext context) {
    final def = widget.def;
    final empty = widget.value.trim().isEmpty;
    final over = def.maxLength != null && widget.value.length > def.maxLength!;
    final invalid = def.error != null || over || (widget.checked && def.required && empty) || (_date && _text.text.length == 10 && sheetIsoDate(_text.text).isEmpty);
    final rich = def.edit == 'rich';
    final ink = def.locked ? _paperMuted : _paperInk;
    final style = widget.style.copyWith(color: ink, letterSpacing: widget.style.letterSpacing ?? 0, height: rich ? 1.6 : 1.35, decoration: TextDecoration.none);
    final size = style.fontSize ?? 14;
    final focused = _focus.hasFocus;
    final border = def.locked ? const Color(0xFFD4D4D4) : invalid ? _error : focused || _hover ? _accent : _strong;
    Widget framed(Widget child) => MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: Semantics(label: def.label, isRequired: def.required, child: Container(
          decoration: BoxDecoration(
            color: def.locked ? const Color(0xFFF1F5F9) : invalid ? const Color(0xFFFEF2F2) : Colors.white,
            borderRadius: BorderRadius.circular(4),
            boxShadow: focused ? const [BoxShadow(color: Color(0x382563EB), spreadRadius: 3)] : null,
          ),
          child: CustomPaint(
            foregroundPainter: _SheetBorder(border),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), child: child),
          ),
        )));
    final hint = style.copyWith(color: _paperMuted, fontStyle: FontStyle.italic);

    if (def.edit == 'select') {
      final label = def.options.where((o) => o.$1 == widget.value).map((o) => o.$2).firstOrNull;
      final selectStyle = TextStyle(fontSize: size * .85, height: 1.35, color: ink);
      final placeholder = def.placeholder ?? 'alege…';
      final labels = [placeholder, for (final option in def.options) option.$2];
      final measure = TextPainter(textDirection: Directionality.of(context), textScaler: MediaQuery.textScalerOf(context));
      var widest = 0.0;
      for (final text in labels) {
        measure.text = TextSpan(text: text, style: selectStyle);
        measure.layout();
        widest = math.max(widest, measure.width);
      }
      measure.dispose();
      return PressScale(child: InkWell(focusNode: _focus, onTap: def.locked ? null : _pickOption, child: framed(
          Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(child: SizedBox(width: widest.ceilToDouble() + 13,
                child: Text(label ?? placeholder, maxLines: 1, overflow: TextOverflow.ellipsis, style: selectStyle))),
            Icon(Icons.arrow_drop_down, size: size + 4, color: ink),
          ]))));
    }

    final field = TextField(
      enabled: !def.locked, controller: _text, focusNode: _focus, style: style, onChanged: _typed,
      minLines: rich ? widget.lines : 1, maxLines: rich ? null : 1,
      keyboardType: rich ? TextInputType.multiline : def.edit == 'number' || _date ? TextInputType.number : TextInputType.text,
      textAlign: def.edit == 'number' ? TextAlign.right : TextAlign.left,
      inputFormatters: [
        if (_date) _DateMask(),
        if (def.edit == 'number') FilteringTextInputFormatter.digitsOnly,
        if (!rich && !_date && def.maxLength != null) LengthLimitingTextInputFormatter(def.maxLength),
      ],
      decoration: InputDecoration(isCollapsed: true, maintainHintSize: !rich, border: InputBorder.none, hintText: _date ? 'zz.ll.aaaa' : def.placeholder ?? (def.edit == 'number' ? null : def.label), hintStyle: hint, hintMaxLines: widget.lines > 1 ? widget.lines : 1),
    );
    if (rich) {
      final editor = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        framed(field),
        if (over) Text('${def.label}: cel mult ${def.maxLength} caractere (acum ${widget.value.length}).', style: PaType.text(12, color: Pa.danger)),
      ]);
      if (widget.lines > 1 || over) return editor;
      final value = _text.text.isEmpty ? def.placeholder ?? def.label : _text.text;
      final measured = TextPainter(text: TextSpan(text: value, style: _text.text.isEmpty ? hint : style),
          textDirection: Directionality.of(context))..layout();
      final minWidth = TextPainter(text: TextSpan(text: '00000000', style: style),
          textDirection: Directionality.of(context))..layout();
      final width = math.max(minWidth.width, measured.width).ceilToDouble() + 14;
      measured.dispose();
      minWidth.dispose();
      return SizedBox(width: width, child: editor);
    }
    // A box grows with what is written in it, never past the sheet's width.
    final longest = math.max(_text.text.length, def.placeholder?.length ?? 0);
    final chars = def.edit == 'number' ? 7 : _date ? 11.5 : longest > 10 ? math.min(longest + 2, 70) : 13;
    final digit = TextPainter(text: TextSpan(text: '0', style: style), textDirection: TextDirection.ltr)..layout();
    final screen = MediaQuery.sizeOf(context).width;
    final boxWidth = math.min(chars * digit.width, math.max(120.0, screen - 80));
    digit.dispose();
    return Row(mainAxisSize: MainAxisSize.min, children: [
      SizedBox(width: boxWidth, child: framed(field)),
      if (_date) const SizedBox(width: 2),
      if (_date) _InlineCalendar(label: def.label, height: size * 1.35 + 4, open: def.locked ? null : _pickDate),
    ]);
  }
}

class _InlineCalendar extends StatelessWidget {
  const _InlineCalendar({required this.label, required this.height, required this.open});
  final String label;
  final double height;
  final VoidCallback? open;

  // The sheet handles a tap in the space above/below a calendar when no child
  // claimed the gesture. Adjacent inputs, links and scrolling keep precedence.
  static void hitInMargin(BuildContext sheet, Offset point) {
    _InlineCalendar? closest;
    double distance = double.infinity;
    void visit(Element e) {
      final button = e.widget;
      if (button is _InlineCalendar && button.open != null) {
        final box = e.findRenderObject();
        if (box is! RenderBox || !box.hasSize) return;
        final center = box.localToGlobal(box.size.center(Offset.zero));
        if (Rect.fromCenter(center: center, width: 44, height: 44).contains(point)) {
          final d = (point-center).distanceSquared;
          if (d < distance) { distance = d; closest = button; }
        }
      } else {
        e.visitChildren(visit);
      }
    }
    sheet.visitChildElements(visit);
    closest?.open?.call();
  }

  @override
  Widget build(BuildContext context) => Semantics(button: true, enabled: open != null, label: '$label: alege din calendar',
      child: PressScale(child: GestureDetector(onTap: open, behavior: HitTestBehavior.opaque,
        child: Container(width: 44, height: height, alignment: Alignment.center,
            decoration: BoxDecoration(color: Colors.white, border: Border.all(color: _strong), borderRadius: BorderRadius.circular(4)),
            child: Icon(Icons.calendar_today, size: 12, color: open == null ? _paperMuted : _paperInk)))));
}

class _SheetBorder extends CustomPainter {
  const _SheetBorder(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = (Offset.zero & size).deflate(.5);
    final outline = RRect.fromRectAndRadius(bounds, const Radius.circular(3.5));
    final paint = Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 1;
    canvas.save();
    canvas.clipRRect(outline);
    final inset = Rect.fromLTWH(0, .5, size.width, 2);
    canvas.drawRect(inset, Paint()..shader = const LinearGradient(begin: Alignment.topCenter,
        end: Alignment.bottomCenter, colors: [Color(0x0D000000), Colors.transparent]).createShader(inset));
    canvas.restore();
    canvas.drawRRect(outline, paint);
  }

  @override
  bool shouldRepaint(_SheetBorder old) => old.color != color;
}

/// Digits typed as the document writes dates: 01122026 becomes 01.12.2026.
class _DateMask extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 8) digits = digits.substring(0, 8);
    final text = [digits.substring(0, math.min(2, digits.length)), if (digits.length > 2) digits.substring(2, math.min(4, digits.length)), if (digits.length > 4) digits.substring(4)].join('.');
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
  }
}

/// Turns the sheet to the page that holds [context] (the first field left to fix).
void revealSheetPage(BuildContext context) {
  RenderObject? child = context.findRenderObject();
  while (child != null && child.parent is! _RenderPaged) {
    child = child.parent;
  }
  final page = (child?.parentData as _PagedParentData?)?.page;
  if (page != null) context.findAncestorStateOfType<_PagedState>()?.turn(page);
}

/// A long sheet, one page on screen at a time, moved through like a table's pages.
class _Paged extends StatefulWidget {
  const _Paged({required this.room, required this.children});
  /// The height of a page's text.
  final double room;
  final List<Widget> children;
  @override
  State<_Paged> createState() => _PagedState();
}

class _PagedState extends State<_Paged> {
  int _page = 0, _count = 1;

  void turn(int page) {
    if (page != _page) setState(() => _page = page);
  }

  void _counted(int count) {
    if (count == _count) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && count != _count) setState(() { _count = count; _page = math.min(_page, count - 1); });
    });
  }

  Widget _turner(String label, int to) => TextButton(
        onPressed: to < 0 || to >= _count ? null : () { FocusManager.instance.primaryFocus?.unfocus(); turn(to); },
        child: Text(label),
      );

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _PagedColumn(room: widget.room, page: _page, onCount: _counted, children: widget.children),
        if (_count > 1) Padding(padding: const EdgeInsets.only(top: 8), child: Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 4, children: [
          _turner('← Anterioară', _page - 1),
          Text('Pagina ${_page + 1} din $_count', style: const TextStyle(fontFamily: 'Carlito', fontSize: 14, color: Color(0xFF475569))),
          _turner('Următoarea →', _page + 1),
        ])),
      ]);
}

/// Lays every block out and shows those of one page: a block that would cross the end of a page starts the next one.
class _PagedColumn extends MultiChildRenderObjectWidget {
  const _PagedColumn({required this.room, required this.page, required this.onCount, super.children});
  final double room;
  final int page;
  final ValueChanged<int> onCount;
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderPaged(room, page, onCount);
  @override
  void updateRenderObject(BuildContext context, _RenderPaged renderObject) => renderObject.set(room, page);
}

class _PagedParentData extends ContainerBoxParentData<RenderBox> {
  int page = 0;
}

class _RenderPaged extends RenderBox with ContainerRenderObjectMixin<RenderBox, _PagedParentData> {
  _RenderPaged(this._room, this._page, this._onCount);
  double _room;
  int _page, _last = 0;
  final ValueChanged<int> _onCount;

  void set(double room, int page) {
    if (room == _room && page == _page) return;
    _room = room;
    _page = page;
    markNeedsLayout();
    markNeedsSemanticsUpdate();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _PagedParentData) child.parentData = _PagedParentData();
  }

  /// The page of every block and where it sits on it; returns the height of each page's content.
  List<double> _place(Size Function(RenderBox child, BoxConstraints c) measure, {void Function(RenderBox child, int page, double y)? put}) {
    final inner = BoxConstraints.tightFor(width: constraints.maxWidth);
    final pages = <double>[0];
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final height = measure(child, inner).height;
      if (_room > 0 && height > 0 && pages.last > 0 && pages.last + height > _room) pages.add(0);
      put?.call(child, pages.length - 1, pages.last);
      pages.last += height;
    }
    return pages;
  }

  double _height(List<double> pages) => pages.length == 1 ? pages.first : math.max(_room, pages[math.min(_page, pages.length - 1)]);

  @override
  void performLayout() {
    final pages = _place((child, c) {
      child.layout(c, parentUsesSize: true);
      return child.size;
    }, put: (child, page, y) {
      (child.parentData! as _PagedParentData)
        ..page = page
        ..offset = Offset(0, y);
    });
    _last = pages.length - 1;
    size = constraints.constrain(Size(constraints.maxWidth, _height(pages)));
    _onCount(pages.length);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.constrain(Size(constraints.maxWidth, _height(_place((child, c) => child.getDryLayout(c)))));

  Iterable<RenderBox> get _onPage sync* {
    final page = math.min(_page, _last);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if ((child.parentData! as _PagedParentData).page == page) yield child;
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in _onPage) {
      context.paintChild(child, offset + (child.parentData! as _PagedParentData).offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    for (final child in _onPage.toList().reversed) {
      final hit = result.addWithPaintOffset(offset: (child.parentData! as _PagedParentData).offset, position: position,
          hitTest: (result, local) => child.hitTest(result, position: local));
      if (hit) return true;
    }
    return false;
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final offset = (child.parentData! as _PagedParentData).offset;
    transform.translateByDouble(offset.dx, offset.dy, 0, 1);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) => _onPage.forEach(visitor);
}
