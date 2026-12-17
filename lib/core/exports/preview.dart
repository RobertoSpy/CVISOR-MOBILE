import '../ui/motion.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:printing/printing.dart';
import '../i18n.dart';
import '../api/api.dart';
import '../ui/overlays.dart';
import 'files.dart';
import 'pdf_document.dart';

Future<void> previewPdf(BuildContext context, PdfExport document) => Navigator.of(context, rootNavigator: true).push<void>(
  MaterialPageRoute(builder: (_) => PdfExportPreview(document: document)),
);

/// Private uploaded CVs must use the app's bearer/cookie session, including token refresh.
Future<void> previewUploadedCv(BuildContext context, String source, String name) async {
  final path = Uri.parse(source).path;
  if (!path.startsWith('/api/upload/resumes/') && !path.startsWith('/uploads/resumes/')) throw StateError('Adresă CV invalidă.');
  final document = PdfExport(title: 'CV $name', filename: 'CV $name.pdf', build: () async {
    final bytes = await api.bytes(path);
    if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') throw StateError('Fișierul primit nu este un PDF valid.');
    return bytes;
  });
  if (context.mounted) await previewPdf(context, document);
}

/// Used in signing sheets and report pages: the same cached PDF as the full-screen viewer.
class EmbeddedPdf extends StatelessWidget {
  const EmbeddedPdf({super.key, required this.document, this.height = 480});
  final PdfExport document;
  final double height;
  @override
  Widget build(BuildContext context) => SizedBox(height: height, child: PdfPreview(
    build: (_) => document.bytes(), useActions: false, canChangePageFormat: false,
    canChangeOrientation: false, canDebug: false, dynamicLayout: false,
    initialPageFormat: PdfPageFormat.a4, maxPageWidth: 900,
    onError: (_, error) => Center(child: Text('PDF: $error')),
  ));
}

class PdfExportPreview extends ConsumerStatefulWidget {
  const PdfExportPreview({super.key, required this.document, this.onBack});
  final PdfExport document;
  final VoidCallback? onBack;
  @override
  ConsumerState<PdfExportPreview> createState() => _PdfExportPreviewState();
}
class _PdfExportPreviewState extends ConsumerState<PdfExportPreview> {
  late Future<Uint8List> _bytes = widget.document.bytes();
  bool _busy = false;
  @override
  void didUpdateWidget(PdfExportPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.document != widget.document) _bytes = widget.document.bytes();
  }
  Future<void> _save({bool print = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final document = widget.document;
    try {
      final bytes = await _bytes;
      if (print) { await Printing.layoutPdf(name: document.filename, onLayout: (_) async => bytes, dynamicLayout: false); }
      else { await saveExport(bytes, document.filename, 'application/pdf'); }
    } catch (e) { toast('$e', error: true); }
    finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    return Scaffold(
      appBar: AppBar(leading: widget.onBack == null ? null : BackButton(onPressed: widget.onBack), title: Text(widget.document.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
      body: FutureBuilder<Uint8List>(future: _bytes, builder: (context, result) {
        if (result.hasError) {
          return Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(d.isEn ? 'Could not prepare the document.' : 'Documentul nu a putut fi pregătit.'),
          const SizedBox(height: 12), Text('${result.error}'), PressScale(child: TextButton(onPressed: () => setState(() => _bytes = widget.document.bytes()), child: Text(d.t('common.retry')))),
        ])));
        }
        if (!result.hasData) return const Center(child: CircularProgressIndicator());
        return Column(children: [
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8), child: Wrap(spacing: 12, runSpacing: 8, alignment: WrapAlignment.center, children: [
            PressScale(child: FilledButton.icon(onPressed: _busy ? null : () => _save(), icon: const Icon(Icons.download), label: Text(d.isEn ? 'Download PDF' : 'Descarcă PDF'))),
            PressScale(child: OutlinedButton.icon(onPressed: _busy ? null : () => _save(print: true), icon: const Icon(Icons.print), label: Text(d.isEn ? 'Print' : 'Tipărește'))),
          ])),
          if (_busy) const LinearProgressIndicator(),
          Expanded(child: PdfPreview(build: (_) async => result.data!, pdfFileName: widget.document.filename,
            useActions: false, canChangePageFormat: false, canChangeOrientation: false, canDebug: false,
            initialPageFormat: PdfPageFormat.a4, dynamicLayout: false, maxPageWidth: 900,
            onError: (_, error) => Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('${d.isEn ? 'Preview unavailable' : 'Previzualizare indisponibilă'}: $error'))),
          )),
        ]);
      }),
    );
  }
}
