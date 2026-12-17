import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart';
import '../common/cv_document.dart';
import '../common/cv_export.dart';
import '../../core/exports/preview.dart' show PdfExportPreview;
import 'package:flutter/services.dart';
import 'resource.dart';
import 'site_page.dart';

class PublicCvScreen extends ConsumerWidget {
  const PublicCvScreen({super.key, required this.slug});
  final String slug;
  @override
  Widget build(BuildContext context, WidgetRef ref) => PublicResource(
    path: '/api/cv/public/${Uri.encodeComponent(slug)}',
    builder: (data) => _PublicCvPage(data: data, slug: slug),
    onMissing: () => PublicPage(
      children: [PublicTitle(ref.watch(dictProvider).t('cvPublic.notFound'))],
    ),
  );
}

/// PublicCvView: no site header; the sticky CvActionBar (CVISOR / name, PDF, copy link) over the document,
/// which runs edge to edge on a phone on the slate page.
class _PublicCvPage extends ConsumerWidget {
  const _PublicCvPage({required this.data, required this.slug});
  final Map<String, dynamic> data;
  final String slug;
  static const _download = '<path d="M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"/><polyline points="7 10 12 15 17 10"/><line x1="12" y1="15" x2="12" y2="3"/>';
  static const _link = '<path d="M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"/><path d="M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"/>';
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final cv = asMap(data['cv']).isNotEmpty ? asMap(data['cv']) : data;
    final url = publicCvUrl(cv, d.locale, publicRouteSlug: slug);
    final name = str(cv['full_name'], str(asMap(data['profile'])['name'], d.t('cvDocument.candidateFallback')));
    Widget button({required String label, required String icon, required bool primary, required VoidCallback onTap, double? width}) => PaPressable(
          onTap: onTap,
          child: Container(
            width: width,
            constraints: const BoxConstraints(minHeight: 44),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              color: primary ? const Color(0xFF2563EB) : Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: primary ? null : Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: primary
                  ? const [BoxShadow(color: Color(0x8C2563EB), blurRadius: 16, spreadRadius: -6, offset: Offset(0, 6))]
                  : const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              paperIcon(icon, size: 13, color: primary ? Colors.white : const Color(0xFF0F172A)),
              if (label.isNotEmpty) ...[
                const SizedBox(width: 6),
                Flexible(child: Text(label, textAlign: TextAlign.center,
                    style: PaType.text(14, weight: FontWeight.w600, color: primary ? Colors.white : const Color(0xFF0F172A), height: 20 / 14))),
              ],
            ]),
          ),
        );
    final bar = Container(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 10, 14, 10),
      decoration: const BoxDecoration(
        color: Color(0xF2FFFFFF),
        border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
        boxShadow: [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
      ),
      child: Row(children: [
        // Opened inside the app (profile preview, admin sheet) there is a way back; it takes the brand's
        // place so the name and both actions still fit a 320px phone.
        if (context.canPop()) ...[
          PaPressable(
            onTap: () => context.pop(),
            semanticLabel: d.locale == 'en' ? 'Back' : 'Înapoi',
            child: Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE2E8F0))),
              child: paperIcon('<path d="M15 18l-6-6 6-6"/>', size: 20, color: const Color(0xFF0F172A)),
            ),
          ),
          const SizedBox(width: 8),
        ] else ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xFF0F172A), borderRadius: BorderRadius.circular(4)),
            child: Text('CVISOR', style: PaType.text(12, weight: FontWeight.w900, color: Colors.white, height: 16 / 12, tracking: .6)),
          ),
          const SizedBox(width: 8),
          Text('/', style: PaType.text(16, color: const Color(0xFFCBD5E1), height: 1.5)),
          const SizedBox(width: 8),
        ],
        Expanded(child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF1E293B), height: 16 / 12))),
        button(label: '', icon: _download, primary: false, onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (context) => PdfExportPreview(document: cvPdf(data, d, publicRouteSlug: slug), onBack: () => Navigator.of(context).pop())))),
        if (url != null) ...[
          const SizedBox(width: 8),
          button(label: d.t('cvActionBar.copyLink'), icon: _link, primary: true, width: 113.5, onTap: () async {
            await Clipboard.setData(ClipboardData(text: url));
            if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(d.t('cvActionBar.copied'))));
          }),
        ],
      ]),
    );
    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FA), // slate-100 at 60% over the #f8fafc body
      body: Column(children: [
        bar,
        Expanded(child: SingleChildScrollView(child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 896),
          child: Padding(padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom), child: CvDocument(data: data, publicRouteSlug: slug)),
        )))),
      ]),
    );
  }
}

class CredentialScreen extends ConsumerWidget {
  const CredentialScreen({
    super.key,
    required this.uuid,
    this.volunteer = false,
  });
  final String uuid;
  final bool volunteer;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String v(String name, [Map<String, Object?> args = const {}]) =>
        d.t('verifyPage.$name', args);
    String day(dynamic date) => fmtDate(date, 'd MMMM y', d.locale);
    Widget render(Map<String, dynamic> data) {
      final valid = volunteer ? data.isNotEmpty : truthy(data['valid']);
      final type = str(data['type']);
      final fullCv = valid && type == 'cv' ? publicCvUrl(data, d.locale, publicRouteSlug: str(data['slug']).trim().isEmpty ? null : str(data['slug'])) : null;
      final title = volunteer
          ? (valid ? 'Certificat de voluntariat valid' : 'Certificat negăsit')
          : v(
              type == 'honor' && valid
                  ? 'honorValid'
                  : type == 'entry'
                  ? (valid ? 'activityValid' : 'activityInvalid')
                  : valid
                  ? 'cvValid'
                  : 'cvInvalid',
            );
      final rows = <(String, String)>[];
      if (valid) {
        if (volunteer) {
          rows.addAll([
            ('Voluntar', str(data['volunteer_name'])),
            (
              'Organizație-gazdă',
              str(data['org_legal_name'], str(data['org_name'], '—')),
            ),
            ('CUI', str(data['fiscal_code'], '—')),
            (
              'Certificat',
              'nr. ${data['number']} din ${day(data['issued_at'])}',
            ),
            (
              'Contract de voluntariat',
              data['register_number'] == null
                  ? '—'
                  : 'nr. ${data['register_number']}',
            ),
            (
              'Perioada',
              '${day(data['period_start'])} – ${day(data['period_end'])}',
            ),
            ('Ore de voluntariat', str(data['hours'])),
          ]);
        } else {
          rows.add((v('holder'), str(data['full_name'])));
          if (type == 'honor') {
            rows.addAll([
              (v('honor'), str(data['honor'])),
              (v('awardedBy'), str(data['awarded_by'])),
              (v('awardDate'), day(data['date'])),
            ]);
          } else if (type == 'entry') {
            final confirmation = asMap(data['confirmation']);
            var text = confirmation.isEmpty
                ? '—'
                : v(
                    confirmation['method'] == 'organization'
                        ? 'confirmedByOrg'
                        : confirmation['method'] == 'organizer_scan'
                        ? 'confirmedByScan'
                        : 'confirmedByCode',
                    {'org': str(confirmation['confirmed_by'], '—')},
                  );
            if (str(confirmation['recognized_by']).isNotEmpty) {
              text +=
                  ' (${v('recognizedBy', {'faculty': confirmation['recognized_by']})})';
            }
            final sessions = asMap(confirmation['sessions']);
            if (toInt(sessions['held']) > 0) {
              text +=
                  ' · ${v('sessions', {'attended': sessions['attended'], 'held': sessions['held']})}';
            }
            rows.addAll([
              (v('activity'), str(data['event'])),
              (v('organizer'), str(data['organizer'], '—')),
              (v('confirmation'), text),
              (v('activityDate'), day(data['date'])),
              (v('duration'), str(data['duration_hours'], '—')),
            ]);
          } else {
            rows.addAll([
              (v('totalPoints'), str(data['total_points'])),
              (v('totalEvents'), str(data['total_events'])),
            ]);
          }
          rows.add((v('issuedAt'), day(data['generated_at'])));
        }
      }
      final lead = volunteer
          ? (valid
              ? 'Certificatul a fost emis prin CVISOR de organizația de mai jos, în temeiul Legii nr. 78/2014.'
              : 'Nu există un certificat de voluntariat cu acest cod. Verifică linkul sau cere-l organizației care l-a emis.')
          : v(type == 'honor' && valid ? 'honorValidText' : type == 'entry' ? (valid ? 'activityValidText' : 'activityInvalidText') : valid ? 'cvValidText' : 'cvInvalidText');
      if (volunteer) return _VolunteerCertificate(valid: valid, title: title, lead: lead, rows: rows);
      const ink = Color(0xFF0B1630), muted = Color(0xFF475673);
      final mono = PaType.monoLabel(size: 11.5, color: muted, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .92);
      // .hero.verify: the paper card in a viewfinder (emerald corners when the proof checks out), then the tagline.
      return PublicPage(ribbon: true, top: 150, tail: 40, ribbonHeight: 1067, maxWidth: 720, children: [
        Stack(clipBehavior: Clip.none, children: [
          Container(
            padding: const EdgeInsets.all(28),
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [
              BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
              BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
            ]),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle)),
                const SizedBox(width: 8),
                Text(v('eyebrow').toUpperCase(), style: PaType.monoLabel(size: 12, color: Pa.b700, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96)),
              ]),
              const SizedBox(height: 26),
              Center(child: Container(
                width: 84, height: 84,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: valid ? null : const Color(0xFFF1F4F9),
                  gradient: valid ? const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Color(0xFF34D399), Color(0xFF059669)]) : null,
                  boxShadow: const [BoxShadow(color: Color(0x1A0C2060), offset: Offset(-8, 10))],
                ),
                child: Center(child: paperIcon(valid ? '<path d="M5 12.5l4.5 4.5L19 7.5"/>' : '<path d="M6 6l12 12M18 6L6 18"/>',
                    size: 40, stroke: 2.6, color: valid ? Colors.white : const Color(0xFF5B6A8A))),
              )),
              const SizedBox(height: 22),
              Text(title, textAlign: TextAlign.center, style: PaType.disp(42, height: .92, color: ink)),
              const SizedBox(height: 16),
              Text(lead, textAlign: TextAlign.center, style: PaType.text(17, color: muted, height: 1.6)),
              if (valid) ...[
                const SizedBox(height: 34),
                Text(v(type == 'honor' ? 'honorDetails' : type == 'entry' ? 'activityDetails' : 'cvDetails'), style: PaType.disp(22, height: 1.5, color: ink)),
                const SizedBox(height: 14),
                for (final row in rows) Container(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3E9F4)))),
                  child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 20, runSpacing: 6, children: [
                    Text(row.$1.toUpperCase(), style: mono),
                    SelectableText(row.$2, textAlign: TextAlign.right, style: PaType.text(16, weight: FontWeight.w600, color: ink, height: 1.5)),
                  ]),
                ),
              ],
              const SizedBox(height: 30),
              Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 12, children: [
                if (fullCv != null)
                  PaperBtn(v('viewFullCv'), trailing: '<path d="M5 12h14M13 6l6 6-6 6"/>', grad: true,
                      onTap: () => context.push(Uri.parse(fullCv).path)),
                PaperBtn(v('backHome'), onTap: () => context.go('/')),
              ]),
              const SizedBox(height: 26),
              SelectableText('${v('code')}: $uuid'.toUpperCase(), textAlign: TextAlign.center,
                  style: PaType.monoLabel(size: 11, color: const Color(0xFF6B7A99), weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .88)),
            ]),
          ),
          for (final (l, t, r, b) in [(-12.0, -12.0, null, null), (null, -12.0, -12.0, null), (-12.0, null, null, -12.0), (null, null, -12.0, -12.0)])
            Positioned(left: l, top: t, right: r, bottom: b, child: CustomPaint(size: const Size(30, 30),
                painter: _Corner(color: valid ? const Color(0xFF10B981) : Pa.b600, left: l != null, top: t != null))),
        ]),
        const SizedBox(height: 34),
        Text(v('tagline'), textAlign: TextAlign.center, style: PaType.disp(20, height: 1.5, weight: FontWeight.w700, color: ink)
            .copyWith(fontVariations: const [FontVariation('wght', 700), FontVariation('wdth', 85), FontVariation('opsz', 20)])),
      ]);
    }

    return PublicResource(
      path: volunteer
          ? '/api/public/volunteer-certificates/${Uri.encodeComponent(uuid)}'
          : '/api/cv/verify/${Uri.encodeComponent(uuid)}',
      builder: render,
      onMissing: () => render({}),
      anyErrorIsMissing: volunteer,
    );
  }
}


/// A viewfinder corner: two 3px strokes with an 8px rounded joint.
class _Corner extends CustomPainter {
  const _Corner({required this.color, required this.left, required this.top});
  final Color color;
  final bool left, top;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(left ? 0 : size.width, top ? 0 : size.height);
    canvas.scale(left ? 1 : -1, top ? 1 : -1);
    final path = Path()
      ..moveTo(1.5, size.height)
      ..lineTo(1.5, 8)
      ..arcToPoint(const Offset(8, 1.5), radius: const Radius.circular(6.5))
      ..lineTo(size.width, 1.5);
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _Corner old) => old.color != color;
}

/// /certificat-voluntariat: no site shell; the emerald (or slate) card with the verdict, then the facts.
class _VolunteerCertificate extends StatelessWidget {
  const _VolunteerCertificate({required this.valid, required this.title, required this.lead, required this.rows});
  final bool valid;
  final String title, lead;
  final List<(String, String)> rows;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: Center(child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 448), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter,
                    colors: valid ? const [Color(0xFF10B981), Color(0xFF0D9488)] : const [Color(0xFF334155), Color(0xFF0F172A)]),
                boxShadow: const [
                  BoxShadow(color: Color(0x1A000000), blurRadius: 25, spreadRadius: -5, offset: Offset(0, 20)),
                  BoxShadow(color: Color(0x1A000000), blurRadius: 10, spreadRadius: -6, offset: Offset(0, 8)),
                ],
              ),
              child: Column(children: [
                SizedBox(height: 60, child: Center(child: Text(valid ? '✅' : '❌', style: const TextStyle(fontSize: 60, height: 1)))),
                const SizedBox(height: 16),
                Text(title, textAlign: TextAlign.center, style: PaType.text(30, weight: FontWeight.w900, color: Colors.white, height: 1.25, tracking: -.75)),
                const SizedBox(height: 8),
                Text(lead, textAlign: TextAlign.center, style: PaType.text(14, color: Colors.white.withValues(alpha: .8), height: 20 / 14)),
              ]),
            ),
            if (valid) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0)), boxShadow: const [
                  BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
                  BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
                ]),
                child: Column(children: [
                  for (final (i, (label, value)) in rows.indexed) ...[
                    if (i > 0) const SizedBox(height: 12),
                    Row(children: [
                      Text(label.toUpperCase(), style: PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF64748B), height: 16 / 12, tracking: .3)),
                      const SizedBox(width: 16),
                      Expanded(child: Text(value, textAlign: TextAlign.right, style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF0F172A), height: 20 / 14))),
                    ]),
                  ],
                ]),
              ),
            ],
          ])),
        )),
      );
}
