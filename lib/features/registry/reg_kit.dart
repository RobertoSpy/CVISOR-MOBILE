import 'dart:typed_data';

import 'package:dio/dio.dart' show DioMediaType, FormData, MultipartFile;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../core/api/api.dart';
import '../../core/exports/files.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';
import '../../core/files.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../student/form_kit.dart' show UiDatePicker;

// The volunteer registry: what its screens share (labels, formats, loading, form sheets, files).

/// The client of every registry call; a test replaces it.
Api regApi = Api.I;

String regPath(Object orgId, String path) => '/api/registry/$orgId/$path';
String newClientKey() => const Uuid().v4();
String regError(Object e, [String fallback = 'Operațiunea nu a reușit.']) =>
    e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : fallback;

// ── Formats ─────────────────────────────────────────────────────────────────
String fmtMinutes(Object? value) {
  final m = toInt(value);
  final h = m ~/ 60, rest = m % 60;
  if (h == 0) return '$rest min';
  return rest == 0 ? '$h h' : '$h h $rest min';
}

String fmtBani(Object? value) {
  final v = toInt(value);
  return '${v ~/ 100},${(v % 100).toString().padLeft(2, '0')} lei';
}

String fmtDay(Object? value) {
  final s = str(value);
  if (s.length < 10) return '—';
  return s.substring(0, 10).split('-').reversed.join('.');
}

String todayIso() {
  final d = DateTime.now();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// A day and an hour typed as 14:30, as the instant the API takes; null when either is missing or wrong.
String? instantOf(String day, String hour) {
  final m = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)$').firstMatch(hour.trim());
  final d = DateTime.tryParse(day);
  if (m == null || d == null) return null;
  return DateTime(d.year, d.month, d.day, int.parse(m[1]!), int.parse(m[2]!)).toUtc().toIso8601String();
}

String clockOf(Object? instant) {
  final d = DateTime.tryParse(str(instant))?.toLocal();
  return d == null ? '' : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

/// The semester key of a day: '2026-1' is October 2026 to February 2027, '2026-2' is March to September 2027.
String semesterOf(DateTime d) => d.month >= 10 ? '${d.year}-1' : d.month <= 2 ? '${d.year - 1}-1' : '${d.year - 1}-2';
String previousSemester(String s) {
  final p = s.split('-');
  final y = int.parse(p[0]);
  return p[1] == '2' ? '$y-1' : '${y - 1}-2';
}

String semesterLabel(String s) {
  final p = s.split('-');
  final y = int.tryParse(p[0]) ?? 0;
  return 'Semestrul ${p.length > 1 && p[1] == '2' ? 'II' : 'I'}, $y–${y + 1}';
}

// ── Labels of the enums ─────────────────────────────────────────────────────
const taskStatusLabels = {'proposed': 'Propus', 'assigned': 'Atribuit', 'in_progress': 'În lucru', 'submitted': 'Predat', 'validated': 'Validat', 'rejected': 'Respins', 'cancelled': 'Anulat'};
const hoursStatusLabels = {'pending': 'În așteptare', 'needs_info': 'Cere completări', 'approved': 'Aprobat', 'rejected': 'Respins', 'superseded': 'Înlocuit'};
const hoursSourceLabels = {'event': 'Eveniment', 'meeting': 'Ședință', 'task': 'Task', 'request': 'Cerere de ore', 'import': 'Import', 'correction': 'Corecție'};
const contractStatusLabels = {'draft': 'Ciornă', 'awaiting_volunteer': 'Așteaptă semnătura voluntarului', 'awaiting_org': 'Așteaptă verificarea organizației', 'active': 'În vigoare', 'suspended': 'Suspendat', 'terminated': 'Încetat'};
const documentKindLabels = {'contract': 'Contract de voluntariat', 'volunteer_sheet': 'Fișă de voluntariat', 'protection_sheet': 'Fișă de protecție', 'certificate': 'Certificat de voluntariat', 'activity_report': 'Raport de activitate', 'attestation': 'Adeverință', 'amendment': 'Act adițional'};
const documentStatusLabels = {'pending': 'Se generează', 'ready': 'Emis', 'failed': 'Eșuat', 'superseded': 'Înlocuit', 'revoked': 'Revocat'};
const templateStatusLabels = {'draft': 'Ciornă', 'published': 'Publicat', 'retired': 'Retras'};
const amendmentTypeLabels = {'extension': 'Prelungire', 'suspension': 'Suspendare', 'role_change': 'Schimbare de rol', 'coordinator_change': 'Schimbare de coordonator', 'other': 'Altă modificare'};
const amendmentStatusLabels = {'draft': 'Ciornă', 'awaiting_volunteer': 'Așteaptă semnătura voluntarului', 'awaiting_org': 'Așteaptă organizația', 'active': 'În vigoare', 'cancelled': 'Anulat'};
const requestStatusLabels = {'requested': 'Cerută', 'issued': 'Emisă', 'rejected': 'Respinsă'};
const attestationTypeLabels = {'member': 'Membru', 'volunteer': 'Voluntar'};
const permissionLabels = {
  'registry_view': 'Vede registrul', 'contracts_manage': 'Contracte', 'documents_issue': 'Emite documente', 'templates_manage': 'Modele și antet',
  'signature_apply': 'Semnătura organizației', 'tasks_manage': 'Taskuri', 'hours_approve': 'Aprobă ore', 'dues_manage': 'Cotizații',
  'scoring_manage': 'Punctaj', 'import_manage': 'Import Excel',
};
const signMethodLabels = {'in_app': 'În aplicație', 'external_upload': 'Semnat în afara aplicației (ROeID sau scanat)', 'paper': 'Predau hârtia semnată'};
const duesStatusLabels = {'up_to_date': 'La zi', 'due_soon': 'Scadentă curând', 'announced': 'Plată anunțată', 'overdue': 'Restantă'};
const duesPeriodLabels = {'monthly': 'Lunară', 'semester': 'Semestrială', 'annual': 'Anuală'};
const duesMethodLabels = {'bank': 'Transfer bancar', 'cash': 'Cash', 'link': 'Link de plată'};
const endTypeLabels = {'expired': 'Expirarea perioadei', 'agreement': 'Acordul părților', 'denunciation': 'Denunțare unilaterală (preaviz 15 zile)', 'org_ceased': 'Încetarea activității organizației', 'impossibility': 'Imposibilitate de executare'};
const whyExcludedLabels = {'pending': 'în așteptare', 'needs_info': 'cere completări', 'rejected': 'respins', 'counted_elsewhere': 'numărat în altă înregistrare', 'outside_period': 'în afara perioadei', 'other_contract': 'ore alocate altui contract'};
const importEntityLabels = {'department': 'Departamente', 'person_contract': 'Persoane și contracte', 'amendment': 'Acte adiționale', 'dues_payment': 'Cotizații', 'meeting_attendance': 'Pontaj ședințe', 'activity_hours': 'Jurnal de activități', 'score_rule': 'Barem', 'score_entry': 'Puncte', 'penalty': 'Penalizări'};
const importOutcomeLabels = {'new': 'Nou', 'identical': 'Identic', 'modified': 'Modificat', 'needs_match': 'Necesită asociere', 'error': 'Eroare', 'skipped': 'Omis'};

PaStTone toneOf(String status) => switch (status) {
  'approved' || 'validated' || 'active' || 'ready' || 'issued' || 'published' || 'up_to_date' || 'confirmed' || 'committed' => PaStTone.ok,
  'pending' || 'submitted' || 'awaiting_volunteer' || 'awaiting_org' || 'requested' || 'needs_info' || 'due_soon' || 'announced' || 'suspended' || 'proposed' => PaStTone.warn,
  'rejected' || 'failed' || 'revoked' || 'overdue' => PaStTone.bad,
  'assigned' || 'in_progress' || 'draft' || 'preview' => PaStTone.info,
  _ => PaStTone.off,
};

List<(String, String)> optionsOf(Map<String, String> labels) => [for (final e in labels.entries) (e.key, e.value)];

// ── Access ──────────────────────────────────────────────────────────────────

/// What the account may do in one organization (GET context, or a row of me/organizations).
class RegAccess {
  RegAccess(this.raw);
  final Map<String, dynamic> raw;
  int get orgId => toInt(raw['org_id']);
  bool get isOrg => truthy(raw['is_org']);
  Map<String, dynamic> get settings => asMap(raw['settings']);
  bool setting(String name) => truthy(settings[name]);
  Map<String, dynamic> _grant(String p) => asMap(asMap(raw['permissions'])[p]);

  /// Holds the permission somewhere (the server checks the exact place).
  bool has(String p) => isOrg || _grant(p).isNotEmpty;
  bool everywhere(String p) => isOrg || truthy(_grant(p)['everywhere']);
  bool get managesAnything => isOrg || asMap(raw['permissions']).isNotEmpty;
}

// ── Loading ─────────────────────────────────────────────────────────────────

/// Loads with [load] and draws [builder]; keeps the last data while it is read again.
class RegLoad<T> extends StatefulWidget {
  const RegLoad({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;
  @override
  State<RegLoad<T>> createState() => _RegLoadState<T>();
}

class _RegLoadState<T> extends State<RegLoad<T>> {
  T? _data;
  Object? _error;
  bool _has = false;
  int _run = 0;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final run = ++_run;
    try {
      final data = await widget.load();
      if (mounted && run == _run) setState(() { _data = data; _has = true; _error = null; });
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return PaError(message: regError(_error!, 'Nu am putut încărca datele.'), onRetry: () { setState(() { _error = null; _has = false; _data = null; }); _load(); });
    if (!_has) return const Column(children: [PaSkeleton(height: 84), SizedBox(height: 12), PaSkeleton(height: 84)]);
    return widget.builder(context, _data as T, _load);
  }
}

/// A column with the page's 12 px rhythm.
class RegCol extends StatelessWidget {
  const RegCol(this.children, {super.key, this.gap = 12});
  final List<Widget> children;
  final double gap;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        for (final (i, c) in children.indexed) ...[if (i > 0) SizedBox(height: gap), c],
      ]);
}

/// A button that stays busy until its work ends and shows its error: a double tap does nothing.
class RegAction extends StatefulWidget {
  const RegAction(this.label, this.run, {super.key, this.kind = PaBtnKind.soft, this.size = PaBtnSize.sm, this.icon, this.block = false});
  final String label;
  final Future<void> Function()? run;
  final PaBtnKind kind;
  final PaBtnSize size;
  final String? icon;
  final bool block;
  @override
  State<RegAction> createState() => _RegActionState();
}

class _RegActionState extends State<RegAction> {
  bool _busy = false;
  Future<void> _go() async {
    if (_busy) return;
    setState(() => _busy = true);
    try { await widget.run!(); } catch (e) { toast(regError(e), error: true); } finally { if (mounted) setState(() => _busy = false); }
  }

  @override
  Widget build(BuildContext context) => PaButton(widget.label, kind: widget.kind, size: widget.size, icon: widget.icon, block: widget.block, busy: _busy, onTap: widget.run == null ? null : _go);
}

class RegActions extends StatelessWidget {
  const RegActions(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => children.isEmpty ? const SizedBox.shrink() : Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: children);
}

/// A card: title, status, lines, actions.
class RegCard extends StatelessWidget {
  const RegCard({super.key, required this.title, this.status, this.lines = const [], this.actions = const [], this.child, this.onTap, this.reason});
  final String title;
  final (String, PaStTone)? status;
  final List<String> lines;
  final List<Widget> actions;
  final Widget? child;
  final VoidCallback? onTap;
  final String? reason;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, onTap: onTap, textColor: Pa.ink, child: RegCol(gap: 8, [
        Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(title, style: PaType.title.copyWith(color: Pa.ink)),
          if (status != null) PaStatus(status!.$1, tone: status!.$2),
        ]),
        for (final l in lines) if (l.trim().isNotEmpty) Text(l, style: PaType.sub),
        if (reason != null && reason!.isNotEmpty) PaNote('Motiv: $reason', tone: PaNoteTone.amber),
        ?child,
        if (actions.isNotEmpty) RegActions(actions),
      ]));
}

/// Scrollable chips choosing one value.
class RegChips extends StatelessWidget {
  const RegChips({super.key, required this.items, required this.value, required this.onChanged});
  final List<(String, String)> items;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: [
        for (final (i, e) in items.indexed) ...[if (i > 0) const SizedBox(width: 8), PaChip(e.$2, selected: e.$1 == value, onTap: () => onChanged(e.$1))],
      ]));
}

// ── Forms ───────────────────────────────────────────────────────────────────
enum RegType { text, multiline, number, decimal, date, time, select, toggle, minutes, money }

class RegField {
  const RegField(this.key, this.label, {this.type = RegType.text, this.required = false, this.options = const [], this.initial, this.hint, this.visible});
  final String key, label;
  final RegType type;
  final bool required;
  final List<(String, String)> options;
  final Object? initial;
  final String? hint;

  /// Whether the field applies, from the other values.
  final bool Function(Map<String, dynamic> values)? visible;
}

/// A form in a sheet. [onSubmit] gets the typed values (empty ones are null); when it throws, its error
/// stays in the sheet and nothing typed is lost. True when it was saved.
Future<bool> regForm(BuildContext context, {required String title, required List<RegField> fields, required Future<void> Function(Map<String, dynamic> values) onSubmit,
    String submit = 'Salvează', String? note, Widget? header, bool danger = false}) async =>
    await showPaSheet<bool>(context, title: title, builder: (ctx) => RegForm(fields: fields, onSubmit: onSubmit, submit: submit, note: note, header: header, danger: danger,
        onDone: () => Navigator.of(ctx).pop(true))) == true;

class RegForm extends StatefulWidget {
  const RegForm({super.key, required this.fields, required this.onSubmit, required this.submit, required this.onDone, this.note, this.header, this.danger = false});
  final List<RegField> fields;
  final Future<void> Function(Map<String, dynamic> values) onSubmit;
  final String submit;
  final VoidCallback onDone;
  final String? note;
  final Widget? header;
  final bool danger;
  @override
  State<RegForm> createState() => _RegFormState();
}

class _RegFormState extends State<RegForm> {
  final _text = <String, TextEditingController>{};
  final _values = <String, dynamic>{};
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      switch (f.type) {
        case RegType.date || RegType.select: _values[f.key] = str(f.initial);
        case RegType.toggle: _values[f.key] = truthy(f.initial);
        case RegType.minutes:
          final m = f.initial == null ? null : toInt(f.initial);
          _controller('${f.key}.h', m == null ? '' : '${m ~/ 60}');
          _controller('${f.key}.m', m == null ? '' : '${m % 60}');
        case RegType.money: _controller(f.key, f.initial == null ? '' : (toInt(f.initial) / 100).toStringAsFixed(2));
        default: _controller(f.key, str(f.initial));
      }
    }
  }

  void _controller(String key, String text) => _text[key] = TextEditingController(text: text)..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() { for (final c in _text.values) { c.dispose(); } super.dispose(); }

  /// The typed value, or null; throws a message when it is wrong.
  dynamic _value(RegField f) {
    switch (f.type) {
      case RegType.toggle: return _values[f.key];
      case RegType.date || RegType.select: return str(_values[f.key]).isEmpty ? null : _values[f.key];
      case RegType.minutes:
        final h = _text['${f.key}.h']!.text.trim(), m = _text['${f.key}.m']!.text.trim();
        if (h.isEmpty && m.isEmpty) return null;
        final hours = int.tryParse(h.isEmpty ? '0' : h), minutes = int.tryParse(m.isEmpty ? '0' : m);
        if (hours == null || minutes == null || hours < 0 || minutes < 0 || minutes > 59) throw '${f.label}: scrie orele și minutele (0–59).';
        return hours * 60 + minutes;
      default:
        final t = _text[f.key]!.text.trim();
        if (t.isEmpty) return null;
        if (f.type == RegType.number) return int.tryParse(t) ?? (throw '${f.label}: scrie un număr întreg.');
        final n = double.tryParse(t.replaceAll(',', '.'));
        if (f.type == RegType.decimal) return n ?? (throw '${f.label}: scrie un număr.');
        if (f.type == RegType.money) return n == null ? throw '${f.label}: scrie o sumă.' : (n * 100).round();
        if (f.type == RegType.time && !RegExp(r'^([01]?\d|2[0-3]):[0-5]\d$').hasMatch(t)) throw '${f.label}: scrie ora ca 14:30.';
        return t;
    }
  }

  Map<String, dynamic> get _loose => {for (final f in widget.fields) f.key: _tryValue(f)};
  dynamic _tryValue(RegField f) { try { return _value(f); } catch (_) { return null; } }

  Future<void> _submit() async {
    if (_busy) return;
    final out = <String, dynamic>{};
    try {
      final loose = _loose;
      for (final f in widget.fields) {
        if (f.visible != null && !f.visible!(loose)) { out[f.key] = null; continue; }
        final v = _value(f);
        if (f.required && v == null) throw 'Completează: ${f.label}';
        out[f.key] = v;
      }
    } catch (message) {
      setState(() => _error = '$message');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.onSubmit(out);
      if (mounted) widget.onDone();
    } catch (e) {
      if (mounted) setState(() => _error = e is String ? e : regError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(RegField f) {
    Widget labelled(Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${f.label}${f.required ? ' *' : ''}', style: PaType.text(14, weight: FontWeight.w600)), const SizedBox(height: 6), child,
          if (f.hint != null) ...[const SizedBox(height: 4), Text(f.hint!, style: PaType.hint)],
        ]);
    switch (f.type) {
      case RegType.toggle:
        return Row(children: [Expanded(child: Text(f.label, style: PaType.text(14, weight: FontWeight.w600))), const SizedBox(width: 12),
          PaSwitch(value: _values[f.key] == true, label: f.label, onChanged: (v) => setState(() => _values[f.key] = v))]);
      case RegType.select:
        return labelled(CustomSelect(value: str(_values[f.key]), placeholder: 'Alege', options: [if (!f.required) ('', '—'), ...f.options], onChanged: (v) => setState(() => _values[f.key] = v)));
      case RegType.date:
        return labelled(UiDatePicker(value: str(_values[f.key]), required: f.required, onChanged: (v) => setState(() => _values[f.key] = v)));
      case RegType.minutes:
        return labelled(Row(children: [
          Expanded(child: PaTextField(hint: 'ore', controller: _text['${f.key}.h'], keyboard: TextInputType.number)), const SizedBox(width: 8),
          Expanded(child: PaTextField(hint: 'minute', controller: _text['${f.key}.m'], keyboard: TextInputType.number)),
        ]));
      default:
        return labelled(PaTextField(controller: _text[f.key], maxLines: f.type == RegType.multiline ? 4 : 1,
            hint: f.type == RegType.time ? '14:30' : null,
            keyboard: switch (f.type) { RegType.number => TextInputType.number, RegType.decimal || RegType.money => const TextInputType.numberWithOptions(decimal: true), RegType.multiline => TextInputType.multiline, _ => null }));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loose = _loose;
    return RegCol(gap: 14, [
      ?widget.header,
      if (widget.note != null) PaNote(widget.note, tone: PaNoteTone.blue),
      for (final f in widget.fields) if (f.visible == null || f.visible!(loose)) _field(f),
      if (_error != null) PaNote(_error, tone: PaNoteTone.red),
      PaButton(widget.submit, kind: widget.danger ? PaBtnKind.red : PaBtnKind.blue, size: PaBtnSize.lg, block: true, busy: _busy, onTap: _submit),
    ]);
  }
}

/// Asks for a written reason; null when the person gave up.
Future<String?> askReason(BuildContext context, String title, {String label = 'Motivul', String submit = 'Trimite', bool danger = false}) async {
  String? reason;
  final ok = await regForm(context, title: title, submit: submit, danger: danger, fields: [RegField('reason', label, type: RegType.multiline, required: true)],
      onSubmit: (v) async => reason = v['reason']);
  return ok ? reason : null;
}

// ── Files ───────────────────────────────────────────────────────────────────
Future<PickedFile?> pickFilePdf() => pickFile(extensions: const ['pdf']);
Future<PickedFile?> pickFileXlsx() => pickFile(extensions: const ['xlsx']);
Future<PickedFile?> pickDocument() => pickFile(extensions: const ['pdf', 'png', 'jpg', 'jpeg']);
Future<PickedFile?> pickImageFile() => pickFile(extensions: const ['png', 'jpg', 'jpeg']);

MultipartFile regFile(PickedFile f) => MultipartFile.fromBytes(f.bytes, filename: f.name, contentType: DioMediaType.parse(switch (f.name.split('.').last.toLowerCase()) {
      'pdf' => 'application/pdf', 'png' => 'image/png', 'jpg' || 'jpeg' => 'image/jpeg',
      'xlsx' => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', _ => 'application/octet-stream',
    }));

Future<dynamic> uploadTo(String path, PickedFile file, [Map<String, dynamic> fields = const {}]) =>
    regApi.post<dynamic>(path, FormData.fromMap({...fields, 'file': regFile(file)}));

/// Picks and uploads; false when the person gave up.
Future<bool> pickAndUpload(String path, {String done = 'Fișierul a fost încărcat.'}) async {
  final f = await pickDocument();
  if (f == null) return false;
  await uploadTo(path, f);
  toast(done, success: true);
  return true;
}

/// What a private file really is, from its first bytes.
(String, String) sniff(Uint8List b) {
  if (b.length > 4 && String.fromCharCodes(b.take(5)) == '%PDF-') return ('application/pdf', 'pdf');
  if (b.length > 3 && b[0] == 0x89 && b[1] == 0x50) return ('image/png', 'png');
  if (b.length > 2 && b[0] == 0xff && b[1] == 0xd8) return ('image/jpeg', 'jpg');
  return ('application/octet-stream', 'bin');
}

/// Opens a private file: a PDF in the viewer (with share and print), an image in a sheet.
Future<void> openPrivateFile(BuildContext context, String path, String name, {Future<Uint8List> Function()? bytes}) async {
  final data = await (bytes ?? () => regApi.bytes(path))();
  if (!context.mounted) return;
  await openBytes(context, data, name);
}

Future<void> openBytes(BuildContext context, Uint8List data, String name) async {
  final (mime, ext) = sniff(data);
  if (ext == 'pdf') return previewPdf(context, PdfExport(title: name, filename: '$name.pdf', build: () async => data));
  if (ext == 'bin') return saveExport(data, name, mime);
  await showPaSheet<void>(context, title: name, builder: (ctx) => RegCol([Image.memory(data, fit: BoxFit.contain), RegAction('Distribuie', () => saveExport(data, '$name.$ext', mime), icon: 'share')]));
}

/// Share or save to the device.
Future<void> sharePrivateFile(String path, String name) async {
  final data = await regApi.bytes(path);
  final (mime, ext) = sniff(data);
  await saveExport(data, '$name.$ext', mime);
}
