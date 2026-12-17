import '../../core/ui/motion.dart';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';
import 'sheet/paper_preview.dart';

// An issued PDF read in the page: its pages one under the other, as wide as the column (the site's hub/PdfView.tsx).

/// The pages of a PDF as images; a test replaces it (the raster is the platform's).
Future<List<Uint8List>> Function(Uint8List pdf) pdfPages = (pdf) async => [await for (final page in Printing.raster(pdf, dpi: 110)) await page.toPng()];

class RegPdfView extends StatefulWidget {
  const RegPdfView({super.key, required this.path, required this.name, this.draft});
  final Map<String, dynamic>? draft;
  /// The private file's address and the name it is shared under.
  final String path, name;
  @override
  State<RegPdfView> createState() => _RegPdfViewState();
}

class _RegPdfViewState extends State<RegPdfView> {
  late Future<(Uint8List, List<Uint8List>)> _file = _read();

  Future<(Uint8List, List<Uint8List>)> _read() async {
    final bytes = widget.draft == null ? await regApi.bytes(widget.path) : await regApi.postBytes(widget.path, widget.draft);
    final (mime, _) = sniff(bytes);
    // A signed copy may be a scan.
    if (mime.startsWith('image/')) return (bytes, [bytes]);
    if (mime != 'application/pdf') throw const FormatException('not a document');
    return (bytes, await pdfPages(bytes));
  }

  @override
  void didUpdateWidget(RegPdfView old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.draft != widget.draft) _file = _read();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<(Uint8List, List<Uint8List>)>(
        future: _file,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 10, [
              Text('PDF-ul nu a putut fi afișat.', style: PaType.sub),
              Align(alignment: Alignment.centerLeft, child: PaButton('Reîncearcă', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() { _file = _read(); }))),
            ]));
          }
          final data = snapshot.data;
          if (data == null) return const PaSkeleton(height: 420);
          final (bytes, pages) = data;
          final paper = [
            for (final (i, page) in pages.indexed) Semantics(label: 'Pagina ${i + 1} din ${pages.length}', image: true,
                child: Image.memory(page, width: double.infinity, fit: BoxFit.fitWidth, gaplessPlayback: true)),
          ];
          if (widget.draft != null) return RegCol(gap: 8, paper);
          return Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
            child: RegCol(gap: 8, [
              Row(children: [
                Expanded(child: Text(pages.length == 1 ? '1 pagină' : '${pages.length} pagini', style: PaType.text(13, weight: FontWeight.w600, color: Pa.soft))),
                RegAction('Ecran complet', () => showPaperPreview(context, title: widget.name, paper: RegCol(gap: 8, paper),
                    actions: [PressScale(child: IconButton(tooltip: 'Deschide fișierul', icon: const Icon(Icons.open_in_new),
                        onPressed: () => openBytes(context, bytes, widget.name)))]), icon: 'eye'),
              ]),
              for (final page in paper) Container(
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 2))]),
                clipBehavior: Clip.antiAlias,
                child: page,
              ),
            ]),
          );
        },
      );
}
