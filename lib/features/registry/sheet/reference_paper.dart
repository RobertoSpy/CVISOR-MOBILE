import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

class PaperPage {
  PaperPage(Map<String, dynamic> page)
      : image = page['image'], description = page['text'], width = page['width'], height = page['height'],
        letterhead = _rect(page['letterhead']), valueBaselineOffsetPt = (page['valueBaselineOffsetPt'] as num?)?.toDouble() ?? 0,
        fields = [for (final field in page['fields']) PaperField(field)],
        table = page['table'] == null ? null : ReportGrid(page['table']);

  final String image, description;
  final double width, height, valueBaselineOffsetPt;
  final Rect letterhead;
  final List<PaperField> fields;
  final ReportGrid? table;
}

class ReportGrid {
  ReportGrid(Map<String, dynamic> spec)
      : columns = [for (final n in spec['columns']) (n as num).toDouble()],
        header = ReportRowStyle(spec['header']), body = ReportRowStyle(spec['body']), total = ReportRowStyle(spec['total']),
        totalSplit = spec['totalSpans'][0];
  final List<double> columns;
  final ReportRowStyle header, body, total;
  final int totalSplit;
  double get width => columns.fold(0.0, (a,b) => a+b);
}

class ReportRowStyle {
  ReportRowStyle(Map<String, dynamic> spec)
      : height = spec['height'], fontSize = spec['size'], fill = Color(int.parse('ff${(spec['fill'] as String).substring(1)}', radix:16));
  final double height, fontSize;
  final Color fill;
}

Rect _rect(Map<String, dynamic> box) => Rect.fromLTWH((box['x'] as num).toDouble(),
    (box['y'] as num).toDouble(), (box['width'] as num).toDouble(), (box['height'] as num).toDouble());

class PaperField {
  PaperField(Map<String, dynamic> field)
      : key = field['key'], rect = _rect(field), size = (field['size'] as num).toDouble(),
        bold = field['bold'] == true, block = field['mask'] == 'block', masked = field['mask'] != null,
        align = switch (field['align']) {'center' => TextAlign.center, 'right' => TextAlign.right, _ => TextAlign.left};
  final String key;
  final Rect rect;
  final double size;
  final bool bold, block, masked;
  final TextAlign align;
}

class ReferencePaper extends StatelessWidget {
  const ReferencePaper({super.key, required this.pages, required this.width, required this.values, this.letterhead, this.after, this.editor});
  final List<PaperPage> pages;
  final Map<String, String> values;
  final double width;
  final Uint8List? letterhead;
  final Widget? after;
  final Widget? Function(PaperField, double)? editor;

  @override
  Widget build(BuildContext context) => Column(children: [
    for (final page in pages) _page(context, page),
  ]);

  Widget _page(BuildContext context, PaperPage page) {
    final scale = width / page.width;
    final height = page.height * scale;
    final flow = page.fields.where((f) => f.key == 'report_flow').firstOrNull;
    final left = page.table == null ? flow?.rect.left : (page.width - page.table!.width)/2;
    Widget at(Rect rect, Widget child) => Positioned.fromRect(
        rect: Rect.fromLTWH(rect.left * scale, rect.top * scale, rect.width * scale, rect.height * scale), child: child);
    final art = letterhead;
    return ColoredBox(color: Colors.white, child: SizedBox(width: width, child: Stack(children: [
      SizedBox(width: width, height: height),
      if (art != null) at(page.letterhead, Image.memory(art, excludeFromSemantics: true, fit: BoxFit.fill)),
      Positioned(top: 0, left: 0, width: width, height: height, child: Image.asset('assets/sheets/${MediaQuery.devicePixelRatioOf(context)>1 ? page.image.replaceFirst(".png","@2x.png") : page.image}',
          fit: BoxFit.fill, filterQuality: FilterQuality.medium, semanticLabel: page.description)),
      for (final field in page.fields)
        if ((field.masked ? editor?.call(field, scale) : null) case final Widget control)
          at(field.rect, control)
        else if (field.masked && (values[field.key] ?? '').trim().isNotEmpty) ...[
          at(field.block
              ? Rect.fromLTWH(field.rect.left - .5, field.rect.top, field.rect.width + 1, field.rect.height + .05 * field.size)
              : Rect.fromLTWH(field.rect.left - .5, field.rect.top + .85 * field.size, field.rect.width + 1, .42 * field.size),
              const ColoredBox(color: Colors.white)),
          at(field.rect.shift(Offset(0, page.valueBaselineOffsetPt)), _value(field, values[field.key]!, scale)),
        ],
      if (after != null && flow != null) Padding(padding: EdgeInsets.fromLTRB(left! * scale,
          flow.rect.top * scale, (page.width - left - (page.table?.width ?? flow.rect.width)) * scale, (page.height - flow.rect.bottom) * scale),
          child: DefaultTextStyle(style: TextStyle(fontFamily:'Carlito', fontSize:flow.size*scale, height:1.22, color:Colors.black), child: after!)),
    ])));
  }

  Widget _value(PaperField field, String value, double scale) {
    final text = field.block ? value : value.replaceAll(RegExp(r'\s*\n\s*'), ' ');
    final style = TextStyle(inherit: false, fontFamily: 'Carlito', fontSize: field.size * scale, height: 1.22,
        letterSpacing: 0, fontFeatures: const [FontFeature.disable('kern')], color: Colors.black, fontWeight: field.bold ? FontWeight.bold : FontWeight.normal);
    final alignment = switch (field.align) {
      TextAlign.center => Alignment.topCenter, TextAlign.right => Alignment.topRight, _ => Alignment.topLeft,
    };
    final child = Text(text, style: style, textAlign: field.align, softWrap: field.block);
    return FittedBox(fit: BoxFit.scaleDown, alignment: alignment,
        child: field.block ? SizedBox(width: math.max(1, field.rect.width * scale), child: child) : child);
  }
}
