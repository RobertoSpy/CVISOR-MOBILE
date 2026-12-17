import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../api/api.dart';
import '../exports/files.dart';
import '../exports/qr.dart';
import '../i18n.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import 'overlays.dart';
import 'pa_icon.dart';
import 'widgets.dart';

// ShareSheet, PaReportSheet and PaVideo of the web app.

class CalendarEvent {
  const CalendarEvent({required this.title, required this.start, this.end, this.time, this.location, required this.url});
  final String title, start, url;
  final String? end, time, location;
}

String _pad(int n) => n.toString().padLeft(2, '0');

/// buildIcs: an .ics for one event, timed when it has an hour, all day otherwise.
String buildIcs(CalendarEvent e) {
  final first = DateTime.parse(e.start.substring(0, 10));
  final last = DateTime.parse((e.end ?? e.start).substring(0, 10));
  String date(DateTime d) => '${d.year}${_pad(d.month)}${_pad(d.day)}';
  final day = date(first);
  final times = RegExp(r'(\d{1,2})[:.](\d{2})').allMatches(e.time ?? '').map((m) => [int.parse(m[1]!), int.parse(m[2]!)]).where((t) => t[0] < 24 && t[1] < 60).toList();
  String esc(String s) => s.replaceAll(r'\', r'\\').replaceAllMapped(RegExp('[,;]'), (m) => '\\${m[0]}').replaceAll('\r\n', '\n').replaceAll('\r', '\n').replaceAll('\n', r'\n');
  List<String> when;
  if (times.isNotEmpty) {
    final start = DateTime.utc(first.year, first.month, first.day, times[0][0], times[0][1]);
    var end = times.length > 1 ? DateTime.utc(last.year, last.month, last.day, times[1][0], times[1][1]) : DateTime.utc(last.year, last.month, last.day, start.hour, start.minute).add(const Duration(hours: 2));
    if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
    String at(DateTime d) => '${date(d)}T${_pad(d.hour)}${_pad(d.minute)}00';
    when = ['DTSTART;TZID=Europe/Bucharest:${at(start)}', 'DTEND;TZID=Europe/Bucharest:${at(end)}'];
  } else {
    final next = DateTime.utc(last.year, last.month, last.day + 1);
    when = ['DTSTART;VALUE=DATE:$day', 'DTEND;VALUE=DATE:${date(next)}'];
  }
  final now = DateTime.now().toUtc();
  final stamp = '${now.year}${_pad(now.month)}${_pad(now.day)}T${_pad(now.hour)}${_pad(now.minute)}${_pad(now.second)}Z';
  var h = 7;
  for (final c in e.url.codeUnits) { h = (h * 31 + c) & 0xffffffff; if (h >= 0x80000000) h -= 0x100000000; }
  return '${['BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//CVISOR//RO', 'CALSCALE:GREGORIAN', 'BEGIN:VEVENT',
    'UID:$day-${h.abs()}@cvisor.ro', 'DTSTAMP:$stamp', ...when, 'SUMMARY:${esc(e.title)}',
    if (e.location != null && e.location!.isNotEmpty) 'LOCATION:${esc(e.location!)}', 'URL:${esc(e.url)}', 'DESCRIPTION:${esc(e.url)}',
    'END:VEVENT', 'END:VCALENDAR'].map(_foldIcs).join('\r\n')}\r\n';
}

// RFC 5545: folds are counted in UTF-8 octets, never through a multibyte character.
String _foldIcs(String value) {
  final out = StringBuffer();
  var count = 0;
  for (final rune in value.runes) {
    final ch = String.fromCharCode(rune), width = utf8.encode(String.fromCharCode(rune)).length;
    if (count + width > 75) { out.write('\r\n '); count = 1; }
    out.write(ch); count += width;
  }
  return out.toString();
}

Future<void> _saveFile(Uint8List bytes, String name, String mime) async {
  await saveExport(bytes, name, mime);
}

/// The 1080 × 1920 story image: title, line and the QR on the brand gradient.
Future<Uint8List?> storyImage(String title, String line, String link) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec, const Rect.fromLTWH(0, 0, 1080, 1920));
  c.drawRect(const Rect.fromLTWH(0, 0, 1080, 1920), Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(1080, 1920), const [Color(0xFF1D4ED8), Color(0xFF2563EB), Color(0xFF10B981)], [0, .6, 1]));
  final dot = Paint()..color = const Color(0x1FFFFFFF);
  for (final (x, y, r) in [(860.0, 260.0, 340.0), (960.0, 420.0, 200.0), (180.0, 1680.0, 260.0)]) { c.drawCircle(Offset(x, y), r, dot); }
  void text(String s, double size, FontWeight w, Color color, Offset at, {double width = 880, TextAlign align = TextAlign.left}) {
    final tp = TextPainter(text: TextSpan(text: s, style: TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Geist', height: 1.17)), textDirection: TextDirection.ltr, textAlign: align)..layout(maxWidth: width);
    tp.paint(c, align == TextAlign.center ? Offset(at.dx - tp.width / 2, at.dy) : at);
  }
  text('CVISOR', 64, FontWeight.w800, Colors.white, const Offset(96, 140));
  var titleSize = 96.0;
  late TextPainter tp;
  do {
    tp = TextPainter(text: TextSpan(text: title, style: TextStyle(fontSize: titleSize, fontWeight: FontWeight.w800, color: Colors.white, fontFamily: 'Geist', height: 1.17)), textDirection: TextDirection.ltr)..layout(maxWidth: 880);
    titleSize -= 2;
  } while (tp.height > 520 && titleSize >= 20);
  tp.paint(c, const Offset(96, 480));
  final y = 480 + tp.height;
  if (line.isNotEmpty) {
    var size = 48.0;
    while (size > 12) {
      final label = TextPainter(text: TextSpan(text: line, style: TextStyle(fontSize: size, height: 1.17)), textDirection: TextDirection.ltr)..layout(maxWidth: 880);
      if (label.height <= 120) break;
      size -= 2;
    }
    text(line, size, FontWeight.w600, const Color(0xE0FFFFFF), Offset(96, y + 20));
  }
  const box = 560.0, bx = (1080 - box) / 2, by = 1180.0;
  c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(bx, by, box, box), const Radius.circular(48)), Paint()..color = Colors.white);
  final code = QrCode.fromData(data: link, errorCorrectLevel: QrErrorCorrectLevel.M);
  final modules = QrImage(code).moduleCount;
  final module = (box / (modules + 8)).floor();
  final qrSize = module * modules.toDouble(), inset = (box - module * modules) / 2;
  final qr = QrPainter.withQr(qr: code, gapless: true, eyeStyle: const QrEyeStyle(color: Colors.black, eyeShape: QrEyeShape.square), dataModuleStyle: const QrDataModuleStyle(color: Colors.black, dataModuleShape: QrDataModuleShape.square));
  c.save();
  c.translate(bx + inset, by + inset);
  qr.paint(c, Size(qrSize, qrSize));
  c.restore();
  text(link.replaceFirst(RegExp(r'^https?://'), ''), 40, FontWeight.w600, Colors.white, Offset(540, by + box + 50), width: 1000, align: TextAlign.center);
  final img = await rec.endRecording().toImage(1080, 1920);
  final data = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return data?.buffer.asUint8List();
}

/// ShareSheet: a preview card with the QR, the link to copy, then WhatsApp, Story, Calendar, the phone's share menu.
Future<void> openShareSheet(BuildContext context, WidgetRef ref, {required String title, required String hint, required String url, required String heading,
    String? line, Widget? preview, CalendarEvent? calendar, bool saveQr = false, VoidCallback? onShared}) {
  return showPaSheet(context, title: title, builder: (ctx) => _Share(hint: hint, url: url, heading: heading, line: line, preview: preview, calendar: calendar, saveQr: saveQr, onShared: onShared));
}

class _Share extends ConsumerStatefulWidget {
  const _Share({required this.hint, required this.url, required this.heading, this.line, this.preview, this.calendar, this.saveQr = false, this.onShared});
  final String hint, url, heading;
  final String? line;
  final Widget? preview;
  final CalendarEvent? calendar;
  final bool saveQr;
  final VoidCallback? onShared;
  @override
  ConsumerState<_Share> createState() => _ShareState();
}

class _ShareState extends ConsumerState<_Share> {
  bool _copied = false;
  String get _slug {
    var s = widget.heading.toLowerCase();
    const from = 'ăâîșşțţáàéèíóúü';
    const to = 'aaissttaaeeiouu';
    for (var i = 0; i < from.length; i++) { s = s.replaceAll(from[i], to[i]); }
    s = s.replaceAll(RegExp('[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
    return s.isEmpty ? 'cvisor' : (s.length > 40 ? s.substring(0, 40) : s);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final actions = <(String, String, Color, FutureOr<void> Function())>[
      ('chat', d.s('common.whatsapp'), const Color(0xFFDCFCE7), () { widget.onShared?.call(); launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent('${widget.heading} ${widget.url}')}'), mode: LaunchMode.externalApplication); }),
      ('image', d.s('common.story'), Pa.tintBlue, () async {
        final bytes = await storyImage(widget.heading, widget.line ?? '', widget.url);
        if (bytes == null) return;
        widget.onShared?.call();
        await _saveFile(bytes, '$_slug-story.png', 'image/png');
        toast(d.s('share.storyReady'), success: true);
      }),
      if (widget.calendar != null) ('calendar', d.s('common.calendar'), Pa.e50, () async {
        await _saveFile(Uint8List.fromList(utf8.encode(buildIcs(widget.calendar!))), '$_slug.ics', 'text/calendar');
        toast(d.s('share.calendarReady'), success: true);
      }),
      if (widget.saveQr) ('download', d.s('share.saveQr'), Pa.b50, () async {
        final img = await qrPng(widget.url, size: 512);
        await _saveFile(img, '$_slug-qr.png', 'image/png');
      }),
      ('share', d.s('common.other'), Pa.b50, () async {
        await SharePlus.instance.share(ShareParams(title: widget.heading, uri: Uri.parse(widget.url)));
        widget.onShared?.call();
      }),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ?widget.preview,
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.heading, style: PaType.text(17, weight: FontWeight.w700, height: 1.2, color: Pa.foreground)),
                if (widget.line != null && widget.line!.isNotEmpty) ...[const SizedBox(height: 4), Text(widget.line!, style: PaType.sub)],
                const SizedBox(height: 8),
                Text(widget.hint, style: PaType.hint),
              ])),
              const SizedBox(width: 14),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: Pa.shadow),
                child: Semantics(label: d.s('share.qrAria'), child: QrImageView(data: widget.url, size: 96, padding: const EdgeInsets.all(4))),
              ),
            ]),
          ),
        ]),
      ),
      const SizedBox(height: 14),
      Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
        decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(child: Text(widget.url.replaceFirst(RegExp(r'^https?://'), ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w600, color: Pa.b800))),
          PaButton(_copied ? d.s('common.copied') : d.s('common.copy'), icon: _copied ? 'check' : 'copy', size: PaBtnSize.sm, onTap: () async {
            await Clipboard.setData(ClipboardData(text: widget.url));
            if (mounted) setState(() => _copied = true);
            toast(d.s('share.linkCopied'), success: true);
            widget.onShared?.call();
            Future.delayed(const Duration(milliseconds: 1800), () { if (mounted) setState(() => _copied = false); });
          }),
        ]),
      ),
      const SizedBox(height: 14),
      Row(children: [
        for (final (icon, label, bg, run) in actions) Expanded(child: PaPressable(
          onTap: () async { try { await run(); } catch (e) { toast('$e', error: true); } }, semanticLabel: label,
          child: Container(
            constraints: const BoxConstraints(minHeight: 76), padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 48, height: 48, decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)), child: Center(child: PaIcon(icon))),
              const SizedBox(height: 6),
              Text(label, style: PaType.text(12, weight: FontWeight.w600)),
            ]),
          ),
        )),
      ]),
    ]);
  }
}

/// PaReportSheet: report a student, an organization or an event (POST /api/users/report).
Future<void> openReportSheet(BuildContext context, WidgetRef ref, {required String type, required Object id, String? name}) {
  final d = ref.read(dictProvider);
  return showPaSheet(context, title: d.t('orgApp.report.title'), builder: (ctx) => _Report(type: type, id: id, name: name));
}

class _Report extends ConsumerStatefulWidget {
  const _Report({required this.type, required this.id, this.name});
  final String type;
  final Object id;
  final String? name;
  @override
  ConsumerState<_Report> createState() => _ReportState();
}

class _ReportState extends ConsumerState<_Report> {
  String _reason = '';
  final _text = TextEditingController();
  bool _loading = false, _sent = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final d = ref.read(dictProvider);
    if (_reason.isEmpty) return;
    setState(() => _loading = true);
    try {
      await api.post('/api/users/report', {'targetType': widget.type, 'targetId': widget.id, 'reason': _reason, 'description': _text.text});
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      toast(e is ApiError ? e.message : d.t('reportModal.sendFailed'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    if (_sent) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(d.t('student.report.success'), style: PaType.disp(24, height: 1.05)),
        const SizedBox(height: 14),
        Text(d.t('student.report.successDetail'), style: PaType.text(14, color: Pa.muted)),
        const SizedBox(height: 14),
        PaButton(d.t('student.report.close'), kind: PaBtnKind.soft, size: PaBtnSize.lg, onTap: () => Navigator.of(context).pop()),
      ]);
    }
    final reasons = [('inappropriate_content', 'inappropriate'), ('false_information', 'false'), ('spam', 'spam'), ('discrimination', 'discrimination'), ('other', 'other')];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(widget.name != null ? '${d.t('orgApp.report.body')} ${widget.name}.' : d.t('orgApp.report.body'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      const SizedBox(height: 14),
      Wrap(spacing: 8, runSpacing: 8, children: [for (final (id, k) in reasons) PaChip(d.t('student.report.reasons.$k'), selected: _reason == id, onTap: () => setState(() => _reason = id))]),
      const SizedBox(height: 14),
      PaTextField(label: d.t('orgApp.report.what'), hint: d.t('orgApp.report.whatPh'), controller: _text, maxLines: 4),
      const SizedBox(height: 14),
      PaButton(_loading ? d.t('orgApp.report.sending') : d.t('orgApp.report.send'), size: PaBtnSize.lg, block: true, onTap: _reason.isEmpty || _loading ? null : _submit),
    ]);
  }
}

/// PaVideo: the poster with a round play button; the video opens in the player of the phone.
class PaVideoBox extends StatelessWidget {
  const PaVideoBox({super.key, required this.url, required this.label, required this.poster});
  final String url, label;
  final Widget poster;

  static String source(String raw) {
    final u = raw.trim();
    if (u.startsWith('bunny:')) {
      final p = u.replaceFirst(RegExp(r'^bunny:/*'), '').split('/');
      if (p.length >= 2) return 'https://iframe.mediadelivery.net/embed/${p[0]}/${p[1]}?autoplay=true&responsive=true';
    }
    final yt = RegExp(r'(?:youtu\.be/|youtube\.com/(?:embed/|v/|watch\?v=|watch\?.+&v=))([\w-]{11})').firstMatch(u);
    if (yt != null) return 'https://www.youtube.com/watch?v=${yt[1]}';
    final vimeo = RegExp(r'vimeo\.com/(\d+)').firstMatch(u);
    if (vimeo != null) return 'https://vimeo.com/${vimeo[1]}';
    return mediaUrl(u);
  }

  @override
  Widget build(BuildContext context) => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: const Color(0xFF0B1633), borderRadius: BorderRadius.circular(20), boxShadow: Pa.shadow),
        child: Stack(alignment: Alignment.center, children: [
          poster,
          PaPressable(
            onTap: () => launchUrl(Uri.parse(source(url)), mode: LaunchMode.externalApplication), semanticLabel: label, scale: .94,
            child: Container(width: 64, height: 64, decoration: const BoxDecoration(color: Color(0xF0FFFFFF), shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Color(0x99132A63), blurRadius: 30, spreadRadius: -12, offset: Offset(0, 14))]),
                child: const Padding(padding: EdgeInsets.only(left: 3), child: Icon(Icons.play_arrow_rounded, size: 34, color: Pa.b700))),
          ),
        ]),
      );
}
