import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/exports/preview.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'student_common.dart' show LoadError;
import '../common/cv_document.dart';
import '../common/cv_export.dart';
import 'cv.dart' show cvPreviewKey;

/// CvDraftPreview: back to the CV, "Download PDF", the hint, then the same document as the public page
/// (embedded). Download opens the A4 export; `?print=1` opens it by itself once the document is there.
class StudentCvPreviewScreen extends ConsumerStatefulWidget {
  const StudentCvPreviewScreen({super.key, this.print = false});
  final bool print;
  @override
  ConsumerState<StudentCvPreviewScreen> createState() => _StudentCvPreviewState();
}

class _StudentCvPreviewState extends ConsumerState<StudentCvPreviewScreen> {
  bool _printed = false;

  void _export(Map<String, dynamic> data) {
    final d = ref.read(dictProvider);
    final degrees = asList(asMap(ref.read(swr(key('/api/university/education-degrees'))).value)['degrees']);
    final languages = asList(asMap(ref.read(swr(key('/api/university/languages'))).value)['languages']);
    final document = cvPdf(data, d, degrees: degrees, languages: languages);
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (context) => PdfExportPreview(document: document, onBack: () => Navigator.of(context).pop())));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final result = ref.watch(swr(cvPreviewKey));
    final data = asMap(result.value);
    if (widget.print && result.hasValue && !_printed) {
      _printed = true;
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _export(data); });
    }
    return PaPage(children: [
      Row(children: [
        PaBack(href: '/app/cv', label: d.s('cv.backToCv')),
        const Spacer(),
        PaButton(d.s('cv.download'), icon: 'download', onTap: result.hasValue ? () => _export(data) : null),
      ]),
      Text(d.s('cv.printHint'), textAlign: TextAlign.center, style: PaType.hint),
      if (result.hasError && !result.hasValue)
        LoadError(message: d.s('cv.loadFailed'), onRetry: () => revalidate(ref, cvPreviewKey))
      else if (!result.hasValue)
        const PaSkeleton(height: 420)
      else
        CvDocument(data: data, embedded: true),
    ]);
  }
}
