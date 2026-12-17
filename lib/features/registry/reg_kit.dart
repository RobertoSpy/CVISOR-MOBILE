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
import '../../core/ui/pa_icon.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../student/form_kit.dart' show UiDatePicker;
import '../../core/ui/motion.dart';

// The volunteer registry: what its screens share (labels, formats, loading, form sheets, files).

/// The client of every registry call; a test replaces it.
Api regApi = Api.I;

String regPath(Object orgId, String path) => '/api/registry/$orgId/$path';
String newClientKey() => const Uuid().v4();
String regError(Object e, [String fallback = 'Operațiunea nu a reușit.']) =>
    e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : fallback;

// ── Formats ─────────────────────────────────────────────────────────────────
/// format.ts duration: the hours, to two decimals at most, with a decimal comma ("2,5 h", "0,33 h", "6 h").
String fmtMinutes(Object? value) {
  final m = toInt(value) < 0 ? 0 : toInt(value);
  final hours = (m / 60 * 100).round() / 100;
  final text = hours == hours.roundToDouble() ? '${hours.round()}' : '$hours'.replaceAll('.', ',');
  return '$text h';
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

/// As the site's picker writes it: „2026–2027, 1”.
String semesterLabel(String s) {
  final p = s.split('-');
  final y = int.tryParse(p[0]) ?? 0;
  return '$y–${y + 1}, ${p.length > 1 ? p[1] : '1'}';
}

// ── Labels of the enums ─────────────────────────────────────────────────────
const taskStatusLabels = {'proposed': 'Propus', 'assigned': 'Atribuit', 'in_progress': 'În lucru', 'submitted': 'Predat', 'validated': 'Validat', 'rejected': 'Respins', 'cancelled': 'Anulat'};
const hoursStatusLabels = {'pending': 'În așteptare', 'needs_info': 'Cere completări', 'approved': 'Aprobat', 'rejected': 'Respins', 'superseded': 'Înlocuit'};
const hoursSourceLabels = {'event': 'Eveniment', 'meeting': 'Ședință', 'task': 'Task', 'request': 'Declarate de voluntar', 'import': 'Import', 'correction': 'Corecție'};
const contractStatusLabels = {'draft': 'Ciornă', 'awaiting_volunteer': 'Așteaptă voluntarul', 'awaiting_org': 'Așteaptă verificarea organizației', 'active': 'În vigoare', 'suspended': 'Suspendat', 'terminated': 'Încetat'};
const documentKindLabels = {'contract': 'Contract', 'volunteer_sheet': 'Fișă de voluntariat', 'protection_sheet': 'Fișă de protecție', 'certificate': 'Certificat', 'activity_report': 'Raport de activitate', 'attestation': 'Adeverință', 'amendment': 'Act adițional', 'org_report': 'Raport de activitate al organizației'};
const documentStatusLabels = {'pending': 'Se generează', 'awaiting_signature': 'Așteaptă semnătura', 'ready': 'Emis', 'failed': 'Generare eșuată', 'superseded': 'Înlocuit', 'revoked': 'Revocat'};
const templateStatusLabels = {'draft': 'Ciornă', 'published': 'Publicat', 'retired': 'Retras'};
const amendmentTypeLabels = {'extension': 'Prelungire', 'suspension': 'Suspendare', 'role_change': 'Schimbare de rol', 'coordinator_change': 'Schimbare de coordonator', 'other': 'Altă modificare'};
const amendmentStatusLabels = {'draft': 'Ciornă', 'awaiting_volunteer': 'Așteaptă voluntarul', 'awaiting_org': 'Așteaptă organizația', 'active': 'În vigoare', 'cancelled': 'Anulat'};
const requestStatusLabels = {'requested': 'Cerută', 'issued': 'Emisă', 'rejected': 'Respinsă'};
const attestationTypeLabels = {'member': 'De membru', 'volunteer': 'De voluntar'};
const permissionLabels = {
  'registry_view': 'Vede registrul', 'contracts_manage': 'Contracte', 'documents_issue': 'Emite documente', 'templates_manage': 'Modele și antet',
  'signature_apply': 'Semnătura organizației', 'tasks_manage': 'Taskuri', 'hours_approve': 'Aprobă ore', 'dues_manage': 'Cotizații',
  'scoring_manage': 'Punctaj', 'import_manage': 'Import și export',
};
const signMethodLabels = {'in_app': 'În aplicație', 'external_upload': 'Semnat în afara aplicației (ROeID sau scanat)', 'paper': 'Pe hârtie'};
const duesStatusLabels = {'up_to_date': 'La zi', 'due_soon': 'Scadentă curând', 'announced': 'Plată anunțată', 'overdue': 'Restantă'};
const duesPeriodLabels = {'monthly': 'Lunar', 'semester': 'Semestrial', 'annual': 'Anual', 'none': 'Fără perioadă (contribuție liberă)'};
const duesMethodLabels = {'bank': 'Transfer bancar', 'cash': 'Numerar', 'link': 'Link de plată'};
const endTypeLabels = {'expired': 'Expirarea perioadei', 'agreement': 'Acordul părților', 'denunciation': 'Denunțare unilaterală (preaviz 15 zile)', 'org_ceased': 'Încetarea activității organizației', 'impossibility': 'Imposibilitate de executare'};
const whyExcludedLabels = {'pending': 'în așteptare', 'needs_info': 'cere completări', 'rejected': 'respins', 'counted_elsewhere': 'numărat în altă înregistrare', 'outside_period': 'în afara perioadei', 'other_contract': 'înregistrat pentru alt contract'};
const importEntityLabels = {'department': 'Departamente', 'person_contract': 'Persoane și contracte', 'amendment': 'Acte adiționale', 'dues_payment': 'Plăți cotizații', 'meeting_attendance': 'Pontaj ședințe', 'activity_hours': 'Jurnal activități', 'score_rule': 'Barem', 'score_entry': 'Puncte', 'penalty': 'Penalizări'};
const importOutcomeLabels = {'new': 'Nou', 'identical': 'Identic', 'modified': 'Modificat', 'needs_match': 'Necesită asociere', 'error': 'Eroare', 'skipped': 'Sărit'};

PaStTone toneOf(String status) => switch (status) {
  'approved' || 'validated' || 'active' || 'ready' || 'issued' || 'published' || 'up_to_date' || 'confirmed' || 'committed' => PaStTone.ok,
  'pending' || 'submitted' || 'awaiting_volunteer' || 'awaiting_org' || 'awaiting_signature' || 'requested' || 'needs_info' || 'due_soon' || 'announced' || 'suspended' || 'proposed' => PaStTone.warn,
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
  bool unrestricted(String p) => everywhere(p) && (_grant(p)['deniedDepartments'] as List?)?.isNotEmpty != true
      && (_grant(p)['deniedOpportunities'] as List?)?.isNotEmpty != true;
  bool get managesAnything => isOrg || asMap(raw['permissions']).isNotEmpty;
}

// ── Loading ─────────────────────────────────────────────────────────────────

/// Loads with [load] and draws [builder]; keeps the last data while it is read again.
class RegLoad<T> extends StatefulWidget {
  const RegLoad({super.key, required this.load, required this.builder, this.waiting, this.reloadKey});
  /// A change of it (a filter) reads again over the data on screen, so the rows move instead of being replaced.
  final Object? reloadKey;
  /// Frames the skeleton and the error, for a page that has nothing else to show until the data is read.
  final Widget Function(Widget child)? waiting;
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
  @override
  void didUpdateWidget(RegLoad<T> old) {
    super.didUpdateWidget(old);
    if (old.reloadKey != widget.reloadKey) _load();
  }

  Future<void> _load() async {
    final run = ++_run;
    try {
      final data = await widget.load();
      if (mounted && run == _run) setState(() { _data = data; _has = true; _error = null; });
    } catch (e) {
      if (mounted && run == _run) setState(() => _error = e);
    }
  }

  // Rule 4: what arrives grows out of the skeleton instead of jumping in.
  @override
  Widget build(BuildContext context) => AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, clipBehavior: Clip.none, child: _content(context));

  Widget _content(BuildContext context) {
    final frame = widget.waiting ?? (Widget child) => child;
    if (_error != null) return frame(PaError(message: regError(_error!, 'Nu am putut încărca datele.'), onRetry: () { setState(() { _error = null; _has = false; _data = null; }); _load(); }));
    if (!_has) return frame(const Column(children: [PaSkeleton(height: 84), SizedBox(height: 12), PaSkeleton(height: 84)]));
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
  const RegAction(this.label, this.run, {super.key, this.kind = PaBtnKind.soft, this.size = PaBtnSize.sm, this.icon, this.trailingIcon, this.block = false, this.iconSize = 18, this.iconGap = 8});
  final double iconSize, iconGap;
  final String? trailingIcon;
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
  Widget build(BuildContext context) => PaButton(widget.label, kind: widget.kind, size: widget.size, icon: widget.icon, trailingIcon: widget.trailingIcon, iconSize: widget.iconSize, iconGap: widget.iconGap, block: widget.block, busy: _busy, onTap: widget.run == null ? null : _go);
}

class RegActions extends StatelessWidget {
  const RegActions(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => children.isEmpty ? const SizedBox.shrink() : Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: children);
}

/// A card: title, status, lines, actions.
/// RegistryHub.tsx `.pane.reg-lines`: inside the register's pane a list of cards reads as lines (hub.css).
class RegLines extends InheritedWidget {
  const RegLines({super.key, required super.child});
  static bool on(BuildContext context) => context.dependOnInheritedWidgetOfExactType<RegLines>() != null;
  @override
  bool updateShouldNotify(RegLines oldWidget) => false;
}

/// `.cardgrid` of cards: 12px apart; in [RegLines], one white block (radius 22, the card shadow) with a hairline between items.
class RegCards extends StatelessWidget {
  const RegCards(this.children, {super.key});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    // Rules 10 and 13: keyed cards move to their new place, and one that leaves collapses.
    if (!RegLines.on(context)) return _moving(children, spacing: 12);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
      child: _InLines(child: _moving(children, separator: const Divider(height: 1, thickness: 1, color: Pa.line))),
    );
  }
}

/// A column of keyed widgets that moves them when their order changes; a child without a key keeps its position,
/// and a key met twice is told apart, so two rows never share one state.
Widget _moving(List<Widget> children, {double spacing = 0, Widget? separator}) {
  final seen = <Object>{};
  final items = <(Object, Widget)>[
    for (final (i, c) in children.indexed) (seen.add(c.key ?? i) ? c.key ?? i : (c.key, i), c),
  ];
  return AnimatedReorderList<(Object, Widget)>(items: items, keyOf: (e) => e.$1, spacing: spacing, separator: separator, itemBuilder: (_, e) => e.$2);
}

/// The cards of a [RegCards] block in [RegLines]: drawn as lines, not as cards of their own.
class _InLines extends InheritedWidget {
  const _InLines({required super.child});
  static bool on(BuildContext context) => context.dependOnInheritedWidgetOfExactType<_InLines>() != null;
  @override
  bool updateShouldNotify(_InLines oldWidget) => false;
}

/// `.card.pad.stack`: a card with its rows 8px apart; in a [RegCards] block of the register, a line (hub.css
/// `.reg-lines .cardgrid > .card`: no card of its own, 12px 16px, at least 60 tall, rows 6px apart).
class RegBox extends StatelessWidget {
  const RegBox({super.key, required this.children, this.onTap});
  final List<Widget> children;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final lines = _InLines.on(context);
    final body = RegCol(gap: lines ? 6 : 8, children);
    if (!lines) return PaCard(pad: true, onTap: onTap, textColor: Pa.ink, child: body);
    final line = ConstrainedBox(constraints: const BoxConstraints(minHeight: 60),
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: Align(alignment: Alignment.centerLeft, child: body)));
    return onTap == null ? line : PaPressable(onTap: onTap, scale: 0.99, child: line);
  }
}

class RegCard extends StatelessWidget {
  const RegCard({super.key, required this.title, this.heading, this.status, this.lines = const [], this.actions = const [], this.child, this.onTap, this.reason});
  final String title;
  /// When set, the `.between` row carries this (the person) with the status, and [title] comes under it.
  final String? heading;
  final (String, PaStTone)? status;
  final List<String> lines;
  final List<Widget> actions;
  final Widget? child;
  final VoidCallback? onTap;
  final String? reason;
  @override
  Widget build(BuildContext context) => RegBox(onTap: onTap, children: _parts());

  List<Widget> _parts() => [
        // `.between`: the title grows, the status keeps its width on the right, 10px apart, centred.
        Row(children: [
          Expanded(child: Text(heading ?? title, style: PaType.title.copyWith(color: Pa.ink))),
          if (status != null) ...[const SizedBox(width: 10), PaStatus(status!.$1, tone: status!.$2)],
        ]),
        if (heading != null) Text(title, style: PaType.title.copyWith(color: Pa.ink)),
        for (final l in lines) if (l.trim().isNotEmpty) Text(l, style: PaType.sub),
        if (reason != null && reason!.isNotEmpty) PaNote('Motiv: $reason', tone: PaNoteTone.amber),
        ?child,
        if (actions.isNotEmpty) RegActions(actions),
      ];
}

/// A section's title with its main action beside it; on a narrow phone the action goes under the title.
class RegHead extends StatelessWidget {
  const RegHead(this.title, {super.key, this.actions = const []});
  final String title;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => SizedBox(width: double.infinity, child: Wrap(
        alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 8,
        children: [Text(title, style: PaType.h3), if (actions.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: actions)],
      ));
}

/// `.reg-filter`: the filter's name beside its choices.
class RegFilter extends StatelessWidget {
  const RegFilter(this.label, {super.key, required this.value, required this.options, required this.onChanged, this.field = false, this.controlWidth});
  final double? controlWidth;
  final bool field;
  final String label, value;
  final List<(String, String)> options;
  final ValueChanged<String> onChanged;
  @override
  // hub.css .reg-filter: the label beside a 200px field control (.ctl: 48 tall, radius 14); stacked only when they don't fit.
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = controlWidth ?? 200;
        final style = PaType.text(14, weight: FontWeight.w600, color: Pa.muted, height: 1.5);
        final tp = TextPainter(text: TextSpan(text: label, style: style), textDirection: TextDirection.ltr)..layout();
        final select = CustomSelect(value: value, placeholder: 'Toate', field: true, options: options, onChanged: onChanged);
        if (box.maxWidth < tp.width + 10 + w) {
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Text(label, style: style), const SizedBox(height: 6), select]);
        }
        return Row(children: [Text(label, style: style), const SizedBox(width: 10), SizedBox(width: w, child: select)]);
      });
}

/// ShowMore (kit.tsx): the first [step] items, then „Vezi mai multe (încă n din total)” adds [step] more.
class RegShowMore<T> extends StatefulWidget {
  const RegShowMore({super.key, required this.items, required this.builder, this.step = 20, this.resetKey});
  /// A change of it (a filter) goes back to the first [step] items.
  final Object? resetKey;
  final List<T> items;
  final int step;
  final Widget Function(List<T> shown) builder;
  @override
  State<RegShowMore<T>> createState() => _RegShowMoreState<T>();
}

class _RegShowMoreState<T> extends State<RegShowMore<T>> {
  late int _count = widget.step;
  @override
  void didUpdateWidget(RegShowMore<T> old) {
    super.didUpdateWidget(old);
    if (old.resetKey != widget.resetKey) _count = widget.step;
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, clipBehavior: Clip.none, child: _list());

  Widget _list() {
    final items = widget.items;
    final left = items.length - _count;
    final shown = left > 0 ? items.sublist(0, _count) : items;
    if (left <= 0) return widget.builder(shown);
    return RegCol([
      widget.builder(shown),
      Align(alignment: Alignment.centerLeft, child: PaButton('Vezi mai multe (încă ${left < widget.step ? left : widget.step} din ${items.length})',
          kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() => _count += widget.step))),
    ]);
  }
}

/// A checkbox with its sentence beside it, as the site's forms have them.
class RegCheck extends StatelessWidget {
  const RegCheck(this.label, {super.key, required this.value, required this.onChanged, this.minHeight = 24});
  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;
  final double minHeight;
  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          checked: value,
          child: PressScale(child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => onChanged(!value),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Row(children: [
                // hub.css: the app's own box, 22 with a 7 radius, b200 outline, filled b600 with a white tick.
                AnimatedContainer(
                  duration: Motion.of(context, Motion.fast), curve: Motion.curve,
                  width: 22, height: 22,
                  decoration: BoxDecoration(color: value ? Pa.b600 : Colors.white, borderRadius: BorderRadius.circular(7), border: Border.all(color: value ? Pa.b600 : const Color(0xFFBFDBFE), width: 1.5)),
                  child: Center(child: MorphIcon(child: value ? const PaIcon('check', key: ValueKey('on'), size: 16, color: Colors.white) : const SizedBox(key: ValueKey('off')))),
                ),
                const SizedBox(width: 12),
                Expanded(child: Text(label, style: PaType.text(16, color: Pa.ink, height: 1.5))),
              ]),
            ),
          )),
        ),
      );
}

/// A list with nothing in it, in the site's one sentence.
class RegNone extends StatelessWidget {
  const RegNone([this.text = 'Nimic aici încă.', Key? key]) : super(key: key);
  final String text;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, child: Text(text, style: PaType.sub));
}

/// `.reg-empty`: the icon, then what goes here and how to start.
class RegEmpty extends StatelessWidget {
  const RegEmpty(this.icon, this.title, {super.key, this.text});
  final String icon, title;
  final String? text;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, textColor: Pa.ink, child: Row(children: [
        PaIco(icon), const SizedBox(width: 16),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: PaType.h3),
          if (text != null) ...[const SizedBox(height: 2), Text(text!, style: PaType.sub)],
        ])),
      ]));
}

/// Chips choosing one value; they wrap like the site's `.chips`, so none is cut at the screen's edge.
class RegChips extends StatelessWidget {
  const RegChips({super.key, required this.items, required this.value, required this.onChanged});
  final List<(String, String)> items;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => SlidingGroup(
        index: items.indexWhere((e) => e.$1 == value),
        count: items.length,
        indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
        tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
        builder: (_, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (var i = 0; i < items.length; i++)
            tab(i, Semantics(
              selected: items[i].$1 == value,
              child: PaPressable(
                onTap: () => onChanged(items[i].$1),
                scale: 0.96,
                semanticLabel: items[i].$2,
                child: Container(
                  height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                  child: Text(items[i].$2, style: PaType.text(14, weight: FontWeight.w600, color: items[i].$1 == value ? Colors.white : Pa.b800, height: 1)),
                ),
              ),
            )),
        ]),
      );
}

// ── Forms ───────────────────────────────────────────────────────────────────
enum RegType { text, multiline, number, decimal, date, time, select, toggle, minutes, money }

class RegField {
  const RegField(this.key, this.label, {this.type = RegType.text, this.required = false, this.options = const [], this.initial, this.hint, this.visible, this.max});
  final String key, label;
  /// The longest text the server takes.
  final int? max;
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
    String submit = 'Salvează', String? note, Widget? header, bool danger = false, String? done = 'Gata.'}) async {
  final ok = await showPaSheet<bool>(context, title: title, scrollable: false, builder: (ctx) => RegForm(fields: fields, onSubmit: onSubmit, submit: submit, note: note, header: header, danger: danger, pinAction: true,
      onDone: () => Navigator.of(ctx).pop(true))) == true;
  // FormSheet (kit.tsx): after a save that worked, „Gata.” and the sheet closes; [done] null when the caller says something of its own.
  if (ok && done != null) toast(done, success: true);
  return ok;
}

/// Thrown by a form's `onSubmit` when the person stepped back (a confirmation declined): the form stays as
/// it is, with no error and without `onDone`.
class RegDeclined implements Exception {
  const RegDeclined();
}

class RegForm extends StatefulWidget {
  const RegForm({super.key, required this.fields, required this.onSubmit, required this.submit, required this.onDone, this.note, this.header, this.danger = false, this.pinAction = false});
  final List<RegField> fields;
  final Future<void> Function(Map<String, dynamic> values) onSubmit;
  final String submit;
  final VoidCallback onDone;
  final String? note;
  final Widget? header;
  final bool danger;
  final bool pinAction;
  @override
  State<RegForm> createState() => _RegFormState();
}

class _RegFormState extends State<RegForm> {
  final _text = <String, TextEditingController>{};
  final _values = <String, dynamic>{};
  final _fieldKeys = <String, GlobalKey>{};
  String? _invalidField;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    for (final f in widget.fields) {
      _fieldKeys[f.key] = GlobalKey();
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
    final loose = _loose;
    for (final f in widget.fields) {
      if (f.visible != null && !f.visible!(loose)) { out[f.key] = null; continue; }
      try {
        final v = _value(f);
        if (f.required && v == null) throw 'Completează: ${f.label}';
        if (f.max != null && v is String && v.length > f.max!) throw '${f.label}: cel mult ${f.max} caractere (acum ${v.length}).';
        out[f.key] = v;
      } catch (message) {
        setState(() { _invalidField = f.key; _error = '$message'; });
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final fieldContext = _fieldKeys[f.key]?.currentContext;
          if (fieldContext != null && fieldContext.mounted) {
            Scrollable.ensureVisible(fieldContext, alignment: .12, duration: const Duration(milliseconds: 250));
          }
        });
        return;
      }
    }
    FocusScope.of(context).unfocus();
    setState(() { _busy = true; _error = null; _invalidField = null; });
    try {
      await widget.onSubmit(out);
      if (mounted) widget.onDone();
    } on RegDeclined {
      // Nothing to say: the person chose not to go on.
    } catch (e) {
      if (mounted) setState(() => _error = e is String ? e : regError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// The keyboard button of a field: "next" while another typed field follows, "done" (which sends the
  /// form, as the site's <form> does on Enter) on the last one.
  bool _isLast(RegField f) {
    final loose = _loose;
    final typed = widget.fields.where((x) => x.type != RegType.toggle && x.type != RegType.select && x.type != RegType.date && (x.visible == null || x.visible!(loose)));
    return typed.isNotEmpty && typed.last.key == f.key;
  }

  TextInputAction _action(bool last) => last ? TextInputAction.done : TextInputAction.next;

  Widget _field(RegField f) {
    Widget labelled(Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(TextSpan(text: f.label, style: PaType.text(14, weight: FontWeight.w600), children: [
            // A field that must be filled says so with a red asterisk.
            if (f.required) TextSpan(text: ' *', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFFDC2626))),
            if (!f.required && !f.label.contains('opțional')) TextSpan(text: ' (opțional)', style: PaType.hint),
          ])), const SizedBox(height: 6), child,
          if (f.hint != null) ...[const SizedBox(height: 4), Text(f.hint!, style: PaType.hint)],
        ]);
    switch (f.type) {
      case RegType.toggle:
        return Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(f.label, style: PaType.text(14, weight: FontWeight.w600)),
              if (f.hint != null) Text(f.hint!, style: PaType.hint),
            ])), const SizedBox(width: 12),
          PaSwitch(value: _values[f.key] == true, label: f.label, onChanged: (v) => setState(() => _values[f.key] = v))]);
      case RegType.select:
        return labelled(CustomSelect(value: str(_values[f.key]), placeholder: 'Alege', options: [if (!f.required) ('', '—'), ...f.options], onChanged: (v) => setState(() => _values[f.key] = v)));
      case RegType.date:
        return labelled(UiDatePicker(value: str(_values[f.key]), required: f.required, onChanged: (v) => setState(() => _values[f.key] = v)));
      case RegType.minutes:
        return labelled(Row(children: [
          Expanded(child: PaTextField(hint: 'ore', controller: _text['${f.key}.h'], keyboard: TextInputType.number, textInputAction: TextInputAction.next)), const SizedBox(width: 8),
          Expanded(child: PaTextField(hint: 'minute', controller: _text['${f.key}.m'], keyboard: TextInputType.number,
              textInputAction: _action(_isLast(f)), onSubmitted: _isLast(f) ? (_) => _submit() : null)),
        ]));
      default:
        // kit.tsx Field: a text input takes at most 300 characters, a textarea 5000, unless the field says otherwise.
        final limit = switch (f.type) { RegType.text => f.max ?? 300, RegType.multiline => f.max ?? 5000, _ => null };
        return labelled(PaTextField(controller: _text[f.key], maxLines: f.type == RegType.multiline ? 4 : 1, maxLength: limit,
            hint: f.type == RegType.time ? '14:30' : null,
            textInputAction: f.type == RegType.multiline ? null : _action(_isLast(f)),
            onSubmitted: f.type != RegType.multiline && _isLast(f) ? (_) => _submit() : null,
            keyboard: switch (f.type) { RegType.number => TextInputType.number, RegType.decimal || RegType.money => const TextInputType.numberWithOptions(decimal: true), RegType.multiline => TextInputType.multiline, _ => null }));
    }
  }

  @override
  Widget build(BuildContext context) {
    final loose = _loose;
    final action = PaButton(widget.submit, kind: widget.danger ? PaBtnKind.red : PaBtnKind.blue, size: PaBtnSize.lg, block: true, busy: _busy, onTap: _submit);
    final body = RegCol(gap: 14, [
      ?widget.header,
      if (widget.note != null) PaNote(widget.note, tone: PaNoteTone.blue),
      for (final f in widget.fields)
        if (f.visible == null)
          Column(key: _fieldKeys[f.key], crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _field(f),
            if (_invalidField == f.key && _error != null)
              Padding(padding: const EdgeInsets.only(top: 6), child: PaNote(_error, tone: PaNoteTone.red)),
          ])
        else
          ExpandableSection(
            open: f.visible!(loose),
            child: f.visible!(loose)
                ? Column(key: _fieldKeys[f.key], crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    _field(f),
                    if (_invalidField == f.key && _error != null)
                      Padding(padding: const EdgeInsets.only(top: 6), child: PaNote(_error, tone: PaNoteTone.red)),
                  ])
                : const SizedBox.shrink(),
          ),
      if (!widget.pinAction && _invalidField == null && _error != null) PaNote(_error, tone: PaNoteTone.red),
      if (!widget.pinAction) action,
    ]);
    final grown = AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, clipBehavior: Clip.none, child: body);
    if (!widget.pinAction) return grown;
    return PaSheetFormBody(child: grown, action: RegCol([
      if (_invalidField == null && _error != null) PaNote(_error, tone: PaNoteTone.red),
      action,
    ]));
  }
}

/// Asks for a written reason; null when the person gave up.
Future<String?> askReason(BuildContext context, String title, {String label = 'Motivul', String submit = 'Trimite', bool danger = false}) async {
  String? reason;
  final ok = await regForm(context, title: title, submit: submit, danger: danger, done: null, fields: [RegField('reason', label, type: RegType.multiline, required: true)],
      onSubmit: (v) async => reason = v['reason']);
  return ok ? reason : null;
}

/// NumberSheet (kit.tsx): offers the next free number for [kind], explaining where it continues from,
/// and lets the organization confirm or enter its own register number.
Future<bool> askDocumentNumber(
  BuildContext context,
  RegAccess access, {
  required String kind,
  required String title,
  required String submit,
  required Future<void> Function(int? number) onSubmit,
  String? done = 'Gata.',
}) async {
  Map<String, dynamic> info;
  try {
    info = asMap(await regApi.get(regPath(access.orgId, 'next-numbers')));
  } catch (e) {
    toast(regError(e, 'Nu am putut citi următorul număr.'), error: true);
    return false;
  }
  if (!context.mounted) return false;
  final next = info[kind];
  final from = asMap(asMap(info['from'])[kind]);
  final source = str(from['source']);
  final why = switch (source) {
    'last' => 'Continuăm de unde ați rămas: ultimul număr folosit e ${from['last']}, deci urmează ${from['next']}.',
    'imported' => 'Continuăm după registrul importat din Excel: ultimul număr de acolo e ${from['last']}, deci urmează ${from['next']}.',
    'start' => 'Pornim de la ${from['next']}, numărul de la care ați spus în Date să continuăm.',
    'first' => 'E primul document de acest fel, deci pornim de la ${from['next']}. Dacă ați numerotat până acum pe hârtie sau în Word, scrieți în Date → Numerotarea documentelor de la ce număr continuăm.',
    _ => '',
  };
  const hint = 'Puteți scrie și alt număr (de exemplu din registrul de intrări-ieșiri pe hârtie); un număr deja folosit e refuzat.';
  return regForm(
    context,
    title: title,
    submit: submit,
    done: done,
    fields: [
      RegField(
        'number',
        'Numărul documentului',
        type: RegType.number,
        required: true,
        initial: next == null ? '' : '$next',
        hint: [if (why.isNotEmpty) why, hint].join(' '),
      ),
    ],
    onSubmit: (v) async {
      final n = v['number'] is int ? v['number'] as int : int.tryParse(str(v['number']));
      if (n == null || n < 1 || n > 1000000) throw 'Numărul trebuie să fie un întreg între 1 și 1.000.000.';
      await onSubmit(n);
    },
  );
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
