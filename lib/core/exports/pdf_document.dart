import 'package:flutter/services.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// A fixed document: the preview and download share these exact bytes, never two render passes.
class PdfExport {
  // ignore: prefer_initializing_formals
  PdfExport({required this.title, required this.filename, required Future<Uint8List> Function() build}) : _build = build;
  final String title, filename;
  final Future<Uint8List> Function() _build;
  Future<Uint8List>? _bytes;
  Future<Uint8List> bytes() => _bytes ??= _build().catchError((Object e) { _bytes = null; throw e; });
}

final _fontData = <String, Future<ByteData>>{};
Future<pw.ThemeData> _theme(bool serif) async {
  final family = serif ? 'NotoSerif' : 'NotoSans';
  final fonts = <ByteData>[];
  for (final style in ['Regular', 'Bold', 'Italic', 'BoldItalic']) {
    fonts.add(await _fontData.putIfAbsent('$family-$style', () => rootBundle.load('assets/fonts/export/$family-$style.ttf')));
  }
  return pw.ThemeData.withFont(base: pw.Font.ttf(fonts[0]), bold: pw.Font.ttf(fonts[1]), italic: pw.Font.ttf(fonts[2]), boldItalic: pw.Font.ttf(fonts[3]));
}

/// Our existing document templates contain semantic HTML. This renderer uses native PDF text,
/// repeatable table headers and real page breaks; it never opens an HTML file disguised as PDF.
Future<Uint8List> htmlPdf(String source, {required String title, bool serif = false, String? qrLink, Map<String, Uint8List> images = const {}}) async {
  final document = html.parse(source);
  final renderer = _HtmlPdf(images);
  final blocks = renderer.blocks(document.body?.nodes ?? const []);
  if (qrLink != null) {
    blocks.add(pw.UrlLink(destination: qrLink, child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.Padding(padding: const pw.EdgeInsets.all(10), child: pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: qrLink, width: 72, height: 72, drawText: false)),
      pw.Text(qrLink, style: const pw.TextStyle(fontSize: 10, color: PdfColors.blue800)),
    ])));
  }
  final pdf = pw.Document(title: title, author: 'CVISOR', creator: 'CVISOR', theme: await _theme(serif));
  pdf.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4, margin: const pw.EdgeInsets.fromLTRB(38, 36, 38, 40), maxPages: 2000,
    footer: (context) => pw.Padding(padding: const pw.EdgeInsets.only(top: 12), child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
      pw.Text('CVISOR', style: const pw.TextStyle(fontSize: 8, color: PdfColors.blueGrey600)),
      pw.Text('${context.pageNumber} / ${context.pagesCount}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.blueGrey600)),
    ])),
    build: (_) => blocks.isEmpty ? [pw.Text(title)] : blocks,
  ));
  return pdf.save();
}

class _Run {
  _Run(this.text, this.bold, this.italic);
  final String text;
  final bool bold, italic;
}

class _HtmlPdf {
  _HtmlPdf(this.images);
  final Map<String, Uint8List> images;
  static const _ink = PdfColor.fromInt(0xFF132A63);
  static const _line = PdfColor.fromInt(0xFFDDE8FF);
  List<_Run> runs(dom.Node node, {bool bold = false, bool italic = false}) {
    if (node is dom.Text) return [_Run(node.data.replaceAll(RegExp(r'[\t\r ]+'), ' '), bold, italic)];
    if (node is! dom.Element) return [];
    if (node.localName == 'br') return [_Run('\n', bold, italic)];
    if (['style', 'script', 'svg', 'img'].contains(node.localName)) return [];
    final style = node.attributes['style'] ?? '';
    final b = bold || ['b', 'strong', 'th', 'dt'].contains(node.localName) || RegExp(r'font-weight:\s*(bold|[6-9]00)').hasMatch(style);
    final i = italic || ['i', 'em'].contains(node.localName) || style.contains('font-style: italic');
    return [for (final child in node.nodes) ...runs(child, bold: b, italic: i)];
  }

  pw.TextStyle style(double size, bool bold, bool italic, {PdfColor? color}) => pw.TextStyle(
    fontSize: size, fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    fontStyle: italic ? pw.FontStyle.italic : pw.FontStyle.normal, color: color ?? PdfColors.black, lineSpacing: 2,
  );

  List<pw.Widget> paragraphs(dom.Node node, {double size = 10, bool bold = false, pw.TextAlign align = pw.TextAlign.left}) {
    final parts = runs(node, bold: bold);
    final output = <pw.Widget>[];
    var chunk = <pw.InlineSpan>[];
    var length = 0;
    void flush() {
      if (length == 0) return;
      output.add(pw.Container(width: double.infinity, padding: const pw.EdgeInsets.only(bottom: 7), child: pw.RichText(
        textAlign: align, text: pw.TextSpan(style: style(size, false, false), children: chunk),
      )));
      chunk = []; length = 0;
    }
    for (final part in parts) {
      var text = part.text;
      while (text.isNotEmpty) {
        final available = 800 - length;
        var end = text.length < available ? text.length : available;
        if (end < text.length) { final space = text.lastIndexOf(' ', end); if (space > end ~/ 2) end = space + 1; }
        final piece = text.substring(0, end);
        chunk.add(pw.TextSpan(text: piece, style: style(size, part.bold, part.italic)));
        length += piece.length; text = text.substring(end);
        if (text.isNotEmpty || length >= 800) flush();
      }
    }
    flush();
    return output;
  }

  List<pw.Widget> blocks(Iterable<dom.Node> nodes) {
    final out = <pw.Widget>[];
    for (final node in nodes) {
      if (node is dom.Text) { if (node.data.trim().isNotEmpty) out.addAll(paragraphs(node)); continue; }
      if (node is! dom.Element) continue;
      final tag = node.localName;
      final css = node.attributes['style'] ?? '';
      final center = css.contains('text-align: center') || css.contains('text-align:center');
      if (css.contains('page-break-before: always') || css.contains('break-before: page')) out.add(pw.NewPage());
      if (['style', 'script', 'head'].contains(tag)) continue;
      if (tag == 'img') {
        final bytes = images[node.attributes['src']];
        if (bytes != null) {
          try { out.add(pw.Padding(padding: const pw.EdgeInsets.only(bottom: 10), child: pw.Image(pw.MemoryImage(bytes), width: 64, height: 64, fit: pw.BoxFit.cover))); }
          catch (_) { /* A missing/corrupt optional portrait does not prevent a text CV export. */ }
        }
        continue;
      }
      if (css.contains('border-top:')) {
        out.add(pw.SizedBox(height: 30));
        out.add(pw.Divider(color: PdfColors.blueGrey300));
      }
      if (tag == 'table') { out.addAll(table(node)); continue; }
      if (tag == 'svg') {
        out.add(pw.Padding(padding: const pw.EdgeInsets.symmetric(vertical: 10), child: pw.SvgImage(svg: node.outerHtml, width: 92, height: 92)));
        continue;
      }
      if (tag == 'h1' || tag == 'h2' || tag == 'h3') {
        out.add(pw.SizedBox(height: tag == 'h1' ? 4 : 12));
        out.addAll(paragraphs(node, size: tag == 'h1' ? 18 : tag == 'h2' ? 12 : 11, bold: true, align: center ? pw.TextAlign.center : pw.TextAlign.left));
        continue;
      }
      if (['p', 'li', 'dt', 'dd'].contains(tag)) {
        out.addAll(paragraphs(node, bold: tag == 'dt', size: css.contains('10pt') ? 9 : 10,
          align: center ? pw.TextAlign.center : pw.TextAlign.left));
        continue;
      }
      if (tag == 'hr') { out.add(pw.Divider(color: _line)); continue; }
      if (tag == 'br') { out.add(pw.SizedBox(height: 6)); continue; }
      // Containers with block children preserve paragraphs; inline-only containers stay together.
      if (node.children.any((e) => ['p', 'div', 'dl', 'dt', 'dd', 'table', 'h1', 'h2', 'h3', 'ul', 'ol', 'svg'].contains(e.localName))) {
        out.addAll(blocks(node.nodes));
      } else if (node.text.trim().isNotEmpty) {
        out.addAll(paragraphs(node, align: center ? pw.TextAlign.center : pw.TextAlign.left));
      }
    }
    return out;
  }

  List<pw.Widget> table(dom.Element element) {
    dom.Element? tableParent(dom.Element row) {
      var parent = row.parent;
      while (parent != null && parent.localName != 'table') { parent = parent.parent; }
      return parent;
    }
    final rows = element.querySelectorAll('tr').where((r) => tableParent(r) == element).toList();
    if (rows.isEmpty) return [];
    final first = rows.first.children.where((c) => ['th', 'td'].contains(c.localName)).toList();
    final hasHeader = first.any((c) => c.localName == 'th');
    final columns = rows.map((r) => r.children.where((c) => ['th', 'td'].contains(c.localName)).length).fold<int>(0, (a, b) => a > b ? a : b);
    // Personal-data exports can have dozens of fields. A vertical record preserves every value
    // without microscopic columns or a row taller than a page.
    if (hasHeader && (columns > 7 || rows.any((r) => r.children.any((c) => c.text.length > 240)))) {
      final out = <pw.Widget>[];
      for (final (index, row) in rows.skip(1).indexed) {
        out.add(pw.Padding(padding: const pw.EdgeInsets.only(top: 9, bottom: 5), child: pw.Text('#${index + 1}', style: style(10, true, false, color: _ink))));
        for (final (i, cell) in row.children.indexed) {
          if (i < first.length) out.addAll(paragraphs(first[i], size: 9, bold: true));
          out.addAll(paragraphs(cell, size: 9));
        }
      }
      return out;
    }
    return [pw.Table(border: pw.TableBorder.all(color: _line, width: .5), defaultVerticalAlignment: pw.TableCellVerticalAlignment.top,
      children: [for (final row in rows) pw.TableRow(repeat: row.children.any((c) => c.localName == 'th'),
        decoration: row.children.any((c) => c.localName == 'th') ? const pw.BoxDecoration(color: PdfColors.blue50) : null,
        children: [for (final cell in row.children.where((c) => ['th', 'td'].contains(c.localName))) pw.Padding(
          padding: const pw.EdgeInsets.all(5), child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: cell.querySelector('svg, div, p') != null ? blocks(cell.nodes) : paragraphs(cell, size: columns > 5 ? 8 : 9, bold: cell.localName == 'th')),
        )],
      )],
    ), pw.SizedBox(height: 10)];
  }
}
