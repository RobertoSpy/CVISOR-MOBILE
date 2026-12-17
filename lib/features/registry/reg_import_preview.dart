import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';
import '../../core/ui/motion.dart';
// panels/ImportPreview.tsx: the preview of an import, for a register kept since the organization began. What holds the
// import comes first (each decision once, with the rows that follow it; problems of a kind together), then a summary by
// kind of row, and the rows themselves only on request, a page at a time, by kind or by person.

const _page = 50;
const _kept = ['new', 'identical', 'modified'];
const _entity = {
  'department': 'Departamente', 'person_contract': 'Persoane și contracte', 'amendment': 'Acte adiționale', 'dues_payment': 'Plăți cotizații',
  'meeting_attendance': 'Pontaj ședințe', 'activity_hours': 'Jurnal activități', 'score_rule': 'Barem', 'score_entry': 'Puncte', 'penalty': 'Penalizări',
};
const _outcome = {'new': 'Nou', 'identical': 'Identic', 'modified': 'Modificat', 'needs_match': 'Necesită asociere', 'error': 'Eroare', 'skipped': 'Sărit'};
const _importStatus = {'preview': 'Previzualizare', 'committed': 'Importat', 'reverted': 'Anulat'};
const _field = {
  'number': 'Număr contract', 'contract_date': 'Data contractului', 'full_name': 'Nume și prenume', 'first_name': 'Prenume (coloană separată)', 'cnp': 'CNP',
  'address': 'Domiciliu', 'phone': 'Telefon', 'email': 'E-mail', 'department': 'Departament', 'coordinator': 'Coordonator', 'role': 'Rol',
  'start_date': 'Data începerii', 'end_date': 'Data încheierii', 'suspended': 'Suspendat', 'status': 'Stare', 'total_hours': 'Total ore',
  'total_dues': 'Total cotizații', 'activities': 'Activități', 'notes': 'Observații', 'name': 'Denumire', 'contract': 'Contract', 'date': 'Data',
  'type': 'Tip', 'old_value': 'Valoarea veche', 'new_value': 'Valoarea nouă', 'new_end_date': 'Noua dată de încheiere', 'paid_on': 'Data plății',
  'amount': 'Sumă', 'period': 'Perioadă', 'period_start': 'Perioada de la', 'period_end': 'Perioada până la', 'method': 'Metodă', 'receipt': 'Chitanță',
  'present': 'Prezent', 'excused': 'Absență motivată', 'points': 'Puncte', 'title': 'Titlu', 'hours': 'Ore', 'description': 'Descriere',
  'skills': 'Aptitudini', 'code': 'Cod', 'unit': 'Unitate', 'variable': 'Variabil', 'interval': 'Interval', 'activity': 'Activitate',
  'unit_points': 'Puncte pe unitate', 'quantity': 'Cantitate', 'reason': 'Motiv',
};

String _num(Object? n) {
  if (n is! num) return n == null ? '—' : '$n';
  final whole = n == n.roundToDouble();
  final digits = (whole ? n.round().abs() : n.abs()).toString().split('.');
  final int0 = digits[0];
  final b = StringBuffer();
  for (var i = 0; i < int0.length; i++) {
    if (i > 0 && (int0.length - i) % 3 == 0 && int0.length >= 5) b.write('.');
    b.write(int0[i]);
  }
  return '${n < 0 ? '-' : ''}$b${digits.length > 1 ? ',${digits[1]}' : ''}';
}

String _row(Object? sheet, Object? n) => '$sheet, rândul $n';
String _entityName(Object? e) => _entity[e] ?? '$e';

/// Which rows are listed: of a kind, a state, a problem or decision (`group`), and a person searched (`q`).
class _Filter {
  const _Filter({this.entity, this.outcome, this.group, this.label});
  final String? entity, outcome, group, label;
  _Filter withOutcome(String? o) => _Filter(entity: entity, outcome: o, group: group, label: label);
}

/// ImportPreview.tsx LeftOutNote: the sheets that are not imported, and why; null when every sheet is.
Widget? importLeftOutNote(({List<String> reports, List<String> other}) out) {
  if (out.reports.isEmpty && out.other.isEmpty) return null;
  return PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 6, [
    Text('Foi care nu se importă', style: PaType.title.copyWith(color: Pa.ink)),
    if (out.reports.isNotEmpty) Text('${out.reports.join(', ')}: le face CVISOR singur (prezențe prin QR, puncte, documente emise), nu se aduc din Excel.', style: PaType.sub),
    if (out.other.isNotEmpty) Text('${out.other.join(', ')}: nu par să conțină date de registru (instrucțiuni, sinteze, foi goale).', style: PaType.sub),
  ]));
}

class ImportPreviewStep extends StatefulWidget {
  const ImportPreviewStep({super.key, required this.access, required this.id, required this.onBack, this.canGoBack = true, this.leftOut});
  final RegAccess access;
  /// The sheets left out of the mapping (ImportPreview.tsx LeftOutNote): reports CVISOR makes itself, and the others.
  final ({List<String> reports, List<String> other})? leftOut;
  final int id;
  final VoidCallback onBack;
  final bool canGoBack;
  @override
  State<ImportPreviewStep> createState() => _ImportPreviewStepState();
}

class _ImportPreviewStepState extends State<ImportPreviewStep> {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _busy = false;
  _Filter _filter = const _Filter();
  final _search = TextEditingController();
  String _q = '';
  int _decisionsShown = 10;
  int _teamShown = 10;
  int? _opened;
  // „Registru față de echipă”: the members whose team role or department becomes the Excel's at confirm.
  final Set<int> _teamPicked = {};
  // The rows asked for, a page at a time.
  final List<Map<String, dynamic>> _rows = [];
  int _rowsTotal = 0;
  bool _rowsLoading = false;
  Object? _rowsError;
  int _rowsRequest = 0;

  String get _base => regPath(widget.access.orgId, 'imports/${widget.id}');
  bool get _listing => _filter.entity != null || _filter.group != null || _q.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() { _search.dispose(); super.dispose(); }

  Future<void> _refresh() async {
    try {
      final d = asMap(await regApi.get(_base, {'paged': 1, 'limit': 1}));
      if (mounted) setState(() { _data = d; _error = null; });
      if (_listing) await _loadRows(reset: true);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _loadRows({bool reset = false}) async {
    if (!_listing) return;
    final r = ++_rowsRequest;
    final offset = reset ? 0 : _rows.length;
    setState(() { _rowsLoading = true; _rowsError = null; if (reset) _rows.clear(); });
    try {
      final params = <String, Object?>{'paged': 1, 'entity': _filter.entity, 'outcome': _filter.outcome, 'group': _filter.group, 'q': _q.isEmpty ? null : _q, 'offset': offset, 'limit': _page};
      final page = asMap(await regApi.get(_base, {for (final e in params.entries) if (e.value != null) e.key: e.value}));
      if (!mounted || r != _rowsRequest) return;
      setState(() {
        _rows.addAll(asList(page['rows']));
        _rowsTotal = toInt(page['rows_total'], _rows.length);
      });
    } catch (e) {
      if (mounted && r == _rowsRequest) setState(() => _rowsError = e);
    } finally {
      if (mounted && r == _rowsRequest) setState(() => _rowsLoading = false);
    }
  }

  void _show(_Filter f) {
    setState(() { _filter = f; _search.clear(); _q = ''; });
    _loadRows(reset: true);
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await work();
    } catch (e) {
      toast(regError(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _matchMany(List<(int, Map<String, dynamic>)> list) async {
    await regApi.post<dynamic>('$_base/matches?paged=1&limit=1', {'rows': [for (final (id, choice) in list) {'row_id': id, 'choice': choice}]});
    await _refresh();
  }

  Future<void> _matchOne(int rowId, Map<String, dynamic> choice) async {
    await regApi.post<dynamic>('$_base/rows/$rowId/match?paged=1&limit=1', choice);
    await _refresh();
  }

  Map<String, dynamic> _suggestionChoice(Map<String, dynamic> x) =>
      x.containsKey('person_id') ? {'person_id': x['person_id']} : x.containsKey('person_row') ? {'person_row': x['person_row']} : {'create_new': true};
  String _suggestionText(Map<String, dynamic> x) => x.containsKey('person_id') ? 'Pare a fi ${x['name']} din registru'
      : x.containsKey('person_row') ? 'Același om ca ${_row(x['sheet'], x['row'])}' : 'Primul rând cu acest nume: devine persoana';

  Future<void> _skip(List<int> ids, String description) async {
    if (ids.isEmpty || !await confirmSheet(context, title: 'Sari peste', message: description, confirm: 'Sari peste', danger: true)) return;
    await _run(() => _matchMany([for (final id in ids) (id, {'skip': true})]));
  }

  Future<void> _same(List<Map<String, dynamic>> list) async {
    if (list.isEmpty || !await confirmSheet(context, title: 'Asociază', message: '${list.length} rânduri se asociază cu persoana cu același nume. Verifică întâi că e același om.', confirm: 'Asociază')) return;
    await _run(() => _matchMany([for (final d in list) (toInt(d['id']), _suggestionChoice(asMap(d['suggestion'])))]));
  }

  Future<void> _act(String action) async {
    final title = action == 'commit' ? 'Confirmă importul' : 'Anulează lotul';
    if (!await confirmSheet(context, title: title, message: action == 'commit' ? 'Se scriu în registru rândurile noi și modificate.' : 'Ești sigur?',
        confirm: title, danger: action == 'revert')) { return; }
    await _run(() async {
      final body = action == 'commit' && _teamPicked.isNotEmpty ? {'team_changes': _teamPicked.toList()} : <String, dynamic>{};
      final result = asMap(await regApi.post<dynamic>('$_base/$action', body));
      final team = asMap(result['team_changes']);
      if (team.isNotEmpty) {
        if (toInt(team['applied']) > 0) toast('Echipa a fost schimbată la ${team['applied']} persoane.', success: true);
        for (final f in asList(team['failed'])) { toast('${f['name']}: ${f['reason']}', error: true); }
      }
      await _refresh();
    });
  }

  Future<void> _match(Map<String, dynamic> row) async {
    final targets = asMap(_data?['match_targets']);
    final options = <(String, String)>[
      for (final x in asList(targets['contracts'])) ('contract_id:${x['id']}', 'Contracte · Nr. ${x['year'] != null ? '${x['number']}/${x['year']}' : x['number']}'),
      if (row['entity'] == 'person_contract') ...[
        ('create_new', 'Creează o persoană separată'),
        for (final p in asList(targets['persons'])) ('person_id:${p['id']}', 'Persoana · ${p['name']}'),
      ],
    ];
    await regForm(context, title: 'Asociază', fields: [RegField('choice', 'Asociază', type: RegType.select, required: true, options: options)], onSubmit: (v) async {
      final parts = str(v['choice']).split(':');
      await _matchOne(toInt(row['id']), parts[0] == 'create_new' ? {'create_new': true} : {parts[0]: toInt(parts[1])});
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    final head = Row(children: [
      Expanded(child: Text('Ce se importă', style: PaType.h3)),
      if (widget.canGoBack) PaButton('Înapoi', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: widget.onBack),
    ]);
    if (_error != null && d == null) return RegCol([head, PaError(message: regError(_error!), onRetry: _refresh)]);
    if (d == null) return RegCol([head, const PaSkeleton(height: 84), const PaSkeleton(height: 84)]);

    final imp = asMap(d['import']);
    final status = str(imp['status'], 'preview');
    final inPreview = status == 'preview';
    final counts = asMap(d['counts']);
    final summary = asMap(d['summary']);
    final decisions = asList(summary['decisions']);
    final issues = asList(summary['issues']);
    final notes = asList(summary['notes']);
    final byEntity = asList(summary['by_entity']);
    final team = asMap(summary['team']);
    final reconciliation = asList(d['reconciliation']);
    final imported = _kept.fold(0, (s, k) => s + toInt(counts[k]));
    final actionable = issues.where((i) => !truthy(i['info'])).toList();
    final toResolve = decisions.length;
    final withSuggestion = decisions.where((x) => x['suggestion'] != null).toList();
    final perContract = reconciliation.where((l) => l['kind'] == 'per_contract').toList();
    final created = asMap(d['result'])['departments_created'];
    final createdNames = created is List ? [for (final e in created) '$e'] : const <String>[];

    Widget card(List<Widget> children, {bool decision = false, double gap = 8}) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
              border: decision ? const Border(left: BorderSide(color: Pa.a500, width: 3)) : null),
          child: RegCol(gap: decision ? 6 : gap, children),
        );
    Widget chips(List<Widget> items) => Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: items);
    Widget suggest(String t) => Padding(padding: const EdgeInsets.only(top: 2), child: Text(t, style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700)));

    final zones = <Widget>[
      Row(children: [
        Expanded(child: Text(str(imp['file_name']), style: PaType.title.copyWith(color: Pa.ink))),
        PaStatus(_importStatus[status] ?? status, tone: toneOf(status)),
      ]),
      // The import in one line, with its button: no scrolling to the end to confirm.
      if (inPreview) card([
        Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            AnimatedNumberText('Se importă ${_num(imported)} rânduri', style: PaType.title.copyWith(color: Pa.ink)),
            const SizedBox(height: 2),
            AnimatedNumberText(toResolve > 0 ? 'Mai ai $toResolve de rezolvat mai jos. Apoi poți confirma.' : 'Nu e nimic de rezolvat. Verifică rezumatul și confirmă.', style: PaType.sub),
          ]),
          PaButton('Confirmă importul', onTap: _busy || toResolve > 0 ? null : () => _act('commit')),
        ]),
        Text('Importul nu trimite e-mailuri, notificări sau credite.', style: PaType.hint),
      ]),
      if (inPreview && widget.leftOut != null) ?importLeftOutNote(widget.leftOut!),
      if (status == 'committed') card([
        AnimatedNumberText('Importat: ${toInt(counts['new']) + toInt(counts['modified'])} rânduri scrise, ${toInt(counts['error'])} cu erori sărite.', style: PaType.title.copyWith(color: Pa.ink)),
        if (createdNames.isNotEmpty) Text('Departamente noi create: ${createdNames.join(', ')}.', style: PaType.sub),
        Align(alignment: Alignment.centerLeft, child: PaButton('Anulează lotul', kind: PaBtnKind.red, size: PaBtnSize.sm, onTap: _busy ? null : () => _act('revert'))),
      ]),

      // 1. What holds the import: each decision once, problems of a kind together.
      if (inPreview && (toResolve > 0 || issues.isNotEmpty)) RegCol(gap: 8, [
        Text('De rezolvat', style: PaType.h3),
        Text('Doar ce ține importul pe loc. Rândurile unui contract (ore, cotizații, ședințe, puncte) se rezolvă odată cu el.', style: PaType.sub),
        if (toResolve > 1) chips([
          if (withSuggestion.length > 1) PaButton('Toate sunt aceleași persoane (${withSuggestion.length})', size: PaBtnSize.sm, onTap: _busy ? null : () => _same(withSuggestion)),
          PaButton('Sari peste toate ($toResolve)', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _busy ? null : () => _skip([for (final x in decisions) toInt(x['id'])],
              '$toResolve rânduri nu se vor importa. Orele și cotizațiile legate de contractele sărite nu se importă nici ele.')),
        ]),
        for (final x in decisions.take(_decisionsShown)) Builder(builder: (_) {
          final s = x['suggestion'] == null ? null : asMap(x['suggestion']);
          final deps = toInt(x['dependents_total']);
          final depsText = asMap(x['dependents']).entries.map((e) => '${_entityName(e.key).toLowerCase()} ${e.value}').join(', ');
          return card(decision: true, [
            Text('${str(x['label'], _entityName(x['entity']))}${x['number'] != null ? ' · Nr. ${x['number']}' : ''}', style: PaType.title.copyWith(color: Pa.ink)),
            Text('${_row(x['sheet'], x['row'])}${str(x['message']).isNotEmpty ? ' · ${x['message']}' : ''}', style: PaType.sub),
            if (s != null) suggest(_suggestionText(s)),
            if (deps > 0) Text('De el depind $deps rânduri: $depsText', style: PaType.hint),
            chips([
              if (s != null) PaButton('E aceeași persoană', size: PaBtnSize.sm, onTap: _busy ? null : () => _run(() => _matchOne(toInt(x['id']), _suggestionChoice(s)))),
              PaButton('Asociază', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _match(asMap(x))),
              PaButton('Sari peste', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _busy ? null : () => _skip([toInt(x['id'])], 'Contractul și cele $deps rânduri care depind de el nu se importă.')),
              if (deps > 0) PaLinkButton('Vezi rândurile lui', onTap: () => _show(_Filter(group: 'decision:${x['id']}', label: 'Rândurile lui ${str(x['label'])}'))),
            ]),
          ]);
        }),
        if (toResolve > _decisionsShown) Align(alignment: Alignment.centerLeft, child: PaButton('Vezi încă ${(toResolve - _decisionsShown).clamp(0, 20)}', kind: PaBtnKind.soft, size: PaBtnSize.sm,
            onTap: () => setState(() => _decisionsShown += 20))),
        for (final i in actionable) card(decision: true, [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(str(i['text']), style: PaType.title.copyWith(color: Pa.ink))),
            const SizedBox(width: 10),
            PaStatus(toInt(i['count']) == 1 ? '1 rând' : '${i['count']} rânduri', tone: PaStTone.warn),
          ]),
          Text('în ${(i['sheets'] as List? ?? const []).join(', ')}', style: PaType.hint),
          chips([
            PaButton('Vezi rândurile', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _show(_Filter(group: str(i['key']), label: 'Doar rândurile alese'))),
            PaButton(toInt(i['count']) == 1 ? 'Sari peste' : 'Sari peste toate (${i['count']})', kind: PaBtnKind.soft, size: PaBtnSize.sm,
                onTap: _busy ? null : () => _skip([for (final id in (i['row_ids'] as List? ?? const [])) toInt(id)],
                    '${i['count']} rânduri nu se vor importa. Orele și cotizațiile legate de contractele sărite nu se importă nici ele.')),
          ]),
        ]),
        for (final i in issues.where((i) => truthy(i['info']))) card([
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
            Text('${i['count']} rânduri țin de contracte sărite de tine, deci nu se importă nici ele.', style: PaType.sub),
            PaLinkButton('Vezi rândurile', onTap: () => _show(_Filter(group: str(i['key']), label: 'Doar rândurile alese'))),
          ]),
        ]),
      ]),

      if (inPreview && (asList(team['changes']).isNotEmpty || asList(team['invites_as_member']).isNotEmpty)) _team(team, card, chips),

      // 2. What is imported, by kind: how many, the amounts, and whether the totals match the spreadsheet.
      if (byEntity.isNotEmpty) RegCol(gap: 8, [
        Text('Ce se importă', style: PaType.h3),
        RegCol(gap: 12, [for (final e in byEntity) Builder(builder: (_) {
          final c = asMap(e['counts']);
          final kept = _kept.fold(0, (s, k) => s + toInt(c[k]));
          final out = toInt(c['error']) + toInt(c['skipped']);
          final line = reconciliation.where((l) => l['kind'] == 'total' && l['entity'] == e['entity']).firstOrNull;
          final unit = const {'dues_payment': 'lei', 'activity_hours': 'ore', 'score_entry': 'puncte', 'penalty': 'puncte'}[e['entity']];
          final parts = [
            if (toInt(c['new']) > 0) '${_num(c['new'])} noi', if (toInt(c['identical']) > 0) '${_num(c['identical'])} deja în registru',
            if (toInt(c['modified']) > 0) '${_num(c['modified'])} modificate', if (toInt(c['needs_match']) > 0) '${c['needs_match']} așteaptă o decizie',
            if (out > 0) '${_num(out)} nu se importă',
          ];
          final on = _filter.entity == e['entity'];
          return PaPressable(
            onTap: () => _show(_Filter(entity: str(e['entity']), label: 'Tip: ${_entityName(e['entity'])}')), scale: .99, semanticLabel: _entityName(e['entity']),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: [
                ...Pa.shadow, if (on) const BoxShadow(color: Pa.b100, spreadRadius: 2),
              ], border: Border.all(color: on ? Pa.b600 : Pa.line)),
              child: RegCol(gap: 4, [
                Text(_entityName(e['entity']), style: PaType.sub),
                AnimatedNumberText(_num(kept), style: PaType.text(28, weight: FontWeight.w800, height: 1.1, color: Pa.ink)),
                if (unit != null && line != null) AnimatedNumberText('${_num(line['computed_value'])} $unit', style: PaType.title.copyWith(color: Pa.ink)),
                Text(parts.join(' · '), style: PaType.hint),
                if (line != null) Align(alignment: Alignment.centerLeft, child: truthy(line['ok'])
                    ? const PaStatus('✓ Totalul bate cu Excel-ul', tone: PaStTone.ok)
                    : PaStatus('În Excel: ${_num(line['sheet_value'])} · se importă: ${_num(line['computed_value'])}', tone: PaStTone.info)),
              ]),
            ),
          );
        })]),
        if (perContract.isNotEmpty) _Details(title: 'De verificat (${perContract.length})', children: [
          Text('Contracte la care totalul scris în registru nu e suma rândurilor lor. Nu oprește importul.', style: PaType.sub),
          for (final l in perContract) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(str(l['label']), style: PaType.text(14, color: Pa.ink))),
            const SizedBox(width: 8),
            Flexible(child: PaStatus('Totalul din fișier: ${_num(l['sheet_value'])} · din rândurile lui: ${_num(l['computed_value'])}', tone: PaStTone.warn)),
          ]),
        ]),
        if (notes.isNotEmpty) _Details(title: 'Observații (${notes.fold(0, (s, x) => s + toInt(x['count']))})', children: [
          Text('Doar informații: nu oprește importul.', style: PaType.sub),
          for (final n in notes) _NoteLine(note: n),
        ]),
      ]),

      // 3. The rows, only on request: by kind, by problem, or everything of one person.
      RegCol(gap: 8, [
        Text('Rândurile', style: PaType.h3),
        PaTextField(label: 'Caută un om sau un număr de contract', controller: _search, onChanged: (v) {
          final t = v.trim();
          setState(() { if (v.isNotEmpty) _filter = const _Filter(); });
          Future.delayed(const Duration(milliseconds: 300), () {
            if (!mounted || _search.text.trim() != t || t == _q) return;
            setState(() => _q = t);
            _loadRows(reset: true);
          });
        }),
        Text('Îți arată tot ce se importă pentru el: contractul, actele, orele, cotizațiile, punctele.', style: PaType.hint),
        if (_filter.entity != null || _filter.group != null) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          chips([
            PaChip(str(_filter.label), selected: true, onTap: () {}),
            PaLinkButton('Arată toate', onTap: () => setState(() { _filter = const _Filter(); _rows.clear(); })),
          ]),
          if (_filter.entity != null) Padding(padding: const EdgeInsets.only(top: 8), child: () {
            const outcomes = ['', 'new', 'identical', 'modified', 'error', 'skipped'];
            final cur = _filter.outcome ?? '';
            return SlidingGroup(
              index: outcomes.indexOf(cur),
              count: outcomes.length,
              indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
              tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              builder: (_, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < outcomes.length; i++)
                  tab(i, Semantics(
                    selected: cur == outcomes[i],
                    child: PaPressable(
                      onTap: () { setState(() => _filter = _filter.withOutcome(outcomes[i].isEmpty ? null : outcomes[i])); _loadRows(reset: true); },
                      scale: 0.96,
                      semanticLabel: outcomes[i].isEmpty ? 'Toate' : _outcome[outcomes[i]]!,
                      child: Container(
                        height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                        child: Text(outcomes[i].isEmpty ? 'Toate' : _outcome[outcomes[i]]!,
                            style: PaType.text(14, weight: FontWeight.w600, color: cur == outcomes[i] ? Colors.white : Pa.b800, height: 1)),
                      ),
                    ),
                  )),
              ]),
            );
          }()),
        ]),
        if (!_listing) Text('Alege un tip din rezumat sau caută un om, ca să vezi rândurile.', style: PaType.sub)
        else if (_rowsError != null && _rows.isEmpty) PaError(message: regError(_rowsError!), onRetry: () => _loadRows(reset: true))
        else if (_rows.isEmpty && _rowsLoading) const PaSkeleton(height: 120)
        else if (_rows.isEmpty) Text('Niciun rând pentru căutarea asta.', style: PaType.sub)
        else PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AnimatedReorderList<Map<String, dynamic>>(
            items: _rows,
            keyOf: (r) => toInt(r['id']),
            separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
            itemBuilder: (_, r) => _rowLine(r, inPreview, asMap(d['fields'])),
          ),
          const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
          Container(
            constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, alignment: WrapAlignment.spaceBetween, children: [
              AnimatedNumberText('${_num(_rows.length)} din ${_num(_rowsTotal)}', style: PaType.hint),
              if (_rowsTotal > _rows.length) PaButton('Vezi mai multe (încă ${(_rowsTotal - _rows.length).clamp(0, _page)} din $_rowsTotal)', kind: PaBtnKind.soft, size: PaBtnSize.sm,
                  onTap: _rowsLoading ? null : () => _loadRows()),
            ]),
          ),
        ])),
      ]),
    ];
    return RegCol(gap: 14, [head, ...zones]);
  }

  /// „Registru față de echipă”: the import never moves anyone in the team. Before confirming, the organization sees who
  /// the Excel puts elsewhere than the team, and ticks those whose team role or department should become the Excel's.
  Widget _team(Map<String, dynamic> team, Widget Function(List<Widget>, {bool decision, double gap}) card, Widget Function(List<Widget>) chips) {
    final changes = asList(team['changes']);
    final invites = asList(team['invites_as_member']);
    final free = changes.where((x) => x['blocked_by'] == null).toList();
    String place(Map<String, dynamic> p) => [str(p['role']), str(p['department'])].where((x) => x.isNotEmpty).join(' · ');
    return RegCol(gap: 8, [
      Text('Registru față de echipă', style: PaType.h3),
      Text('Importul nu mută pe nimeni în echipă. Aici vezi cine e trecut în Excel cu alt rol sau alt departament decât are acum în echipă. Alege la fiecare ce rămâne; ce iei din Excel se schimbă în echipă după confirmare (nu se anulează cu lotul).', style: PaType.sub),
      if (free.length > 1) chips([
        PaButton('Ia din Excel la toți (${free.length})', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _busy ? null : () => setState(() { _teamPicked..clear()..addAll(free.map((x) => toInt(x['person_id']))); })),
        if (_teamPicked.isNotEmpty) PaButton('Rămân toți ca în echipă', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _busy ? null : () => setState(_teamPicked.clear)),
      ]),
      for (final x in changes.take(_teamShown)) card(decision: true, [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(str(x['name']), style: PaType.title.copyWith(color: Pa.ink))),
          const SizedBox(width: 10),
          Text(_row(x['sheet'], x['row']), style: PaType.hint),
        ]),
        Text('În echipă: ${place(asMap(x['team']))}', style: PaType.sub),
        Text('În Excel: ${place(asMap(x['excel']))}', style: PaType.sub),
        if (x['blocked_by'] != null) Text('Rolul de ${asMap(x['excel'])['role']} îl are acum ${x['blocked_by']}. Schimbă-i întâi rolul în echipă, apoi aici.', style: PaType.hint)
        else PaSegmented(
          mini: true,
          items: const ['Rămâne ca în echipă', 'Ia din Excel'],
          index: _teamPicked.contains(toInt(x['person_id'])) ? 1 : 0,
          onChanged: (i) {
            if (_busy) return;
            setState(() => i == 1 ? _teamPicked.add(toInt(x['person_id'])) : _teamPicked.remove(toInt(x['person_id'])));
          },
        ),
      ]),
      if (changes.length > _teamShown) Align(alignment: Alignment.centerLeft, child: PaButton('Vezi încă ${(changes.length - _teamShown).clamp(0, 10)}', kind: PaBtnKind.soft, size: PaBtnSize.sm,
          onTap: () => setState(() => _teamShown += 10))),
      if (invites.isNotEmpty) _Details(title: '${invites.length} vor fi invitați ca Voluntar General', children: [
        Text('Nu au încă cont, iar rolul din contract îl are deja cineva în echipă. Când îi inviți din registru intră ca Voluntar General; rolul îl schimbi tu după.', style: PaType.sub),
        for (final x in invites) Text.rich(TextSpan(style: PaType.sub, children: [
          TextSpan(text: '• ${x['name']}: ${x['role']} în Excel, în echipă e ${x['holder']} '),
          TextSpan(text: '· ${_row(x['sheet'], x['row'])}', style: PaType.hint),
        ])),
      ]),
    ]);
  }

  Widget _rowLine(Map<String, dynamic> r, bool inPreview, Map<String, dynamic> fields) {
    final title = str(r['label'], _entityName(r['entity']));
    // A row that only waits for its contract has nothing to do of its own: the decision is taken at the contract.
    final own = inPreview && r['waits_for'] == null && (r['outcome'] == 'needs_match' || r['outcome'] == 'error');
    final who = str(r['who']);
    final sub = [
      if (who.isNotEmpty && who != str(r['label'])) who, _row(r['sheet'], r['row']),
      r['waits_for'] != null ? 'Așteaptă decizia de la contractul lui $who'.trim() : str(r['message']),
    ].where((x) => x.isNotEmpty).join(' · ');
    final s = r['suggestion'] == null ? null : asMap(r['suggestion']);
    final details = asList(r['details']);
    final opened = _opened == toInt(r['id']);
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: PaType.title.copyWith(color: Pa.ink)),
      Text(sub, style: PaType.sub),
      if (s != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(_suggestionText(s), style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700))),
    ]);
    final outcome = str(r['outcome']);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          ConstrainedBox(constraints: const BoxConstraints(minWidth: 240), child: details.isNotEmpty
              ? PaPressable(onTap: () => setState(() => _opened = opened ? null : toInt(r['id'])), semanticLabel: 'Detaliile rândului: $title',
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Flexible(child: text), const SizedBox(width: 6), MorphIcon(child: Text(opened ? '▲' : '▼', key: ValueKey(opened), style: PaType.text(10, color: Pa.soft)))]))
              : text),
          PaStatus(_outcome[outcome] ?? outcome, tone: toneOf(outcome)),
          if (own && s != null) PaButton('E aceeași persoană', size: PaBtnSize.sm, onTap: _busy ? null : () => _run(() => _matchOne(toInt(r['id']), _suggestionChoice(s)))),
          if (own && (outcome == 'needs_match' || (fields[r['entity']] is List && (fields[r['entity']] as List).contains('contract'))))
            PaButton('Asociază', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _match(r)),
          if (own) PaButton('Sari peste', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _busy ? null : () => _run(() => _matchOne(toInt(r['id']), {'skip': true}))),
        ]),
      ),
      ExpandableSection(open: opened, child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: const BoxDecoration(color: Pa.b50, border: Border(top: BorderSide(color: Pa.line))),
        child: RegCol(gap: 8, [for (final x in details) LayoutBuilder(builder: (context, box) {
          final keyW = (box.maxWidth * .36).clamp(96.0, double.infinity);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: keyW, child: Text(_field[x['field']] ?? str(x['field']), style: PaType.text(13, weight: FontWeight.w600, color: Pa.muted))),
            const SizedBox(width: 10),
            Expanded(child: Text(x['field'] == 'status' ? (contractStatusLabels[x['value']] ?? str(x['value'])) : str(x['value']), style: PaType.text(14, weight: FontWeight.w500, color: Pa.ink))),
          ]);
        })]),
      )),
    ]);
  }
}

/// `<details class="card pad stack">` with a `.btn-link` summary: closed until tapped.
class _Details extends StatefulWidget {
  const _Details({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  bool _open = false;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, child: RegCol(gap: 8, [
        Align(alignment: Alignment.centerLeft, child: Semantics(expanded: _open, child: PaPressable(
          onTap: () => setState(() => _open = !_open),
          semanticLabel: widget.title,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(widget.title, style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700, height: PaType.normalGeist)),
            const SizedBox(width: 6),
            MorphChevron(open: _open, child: const PaIcon('down', size: 15, color: Pa.b700)),
          ]),
        ))),
        ExpandableSection(open: _open, child: RegCol(gap: 8, widget.children)),
      ]));
}

/// One kind of note, with where it is in the file (sheet, row, whose), so the Excel can be fixed too.
class _NoteLine extends StatefulWidget {
  const _NoteLine({required this.note});
  final Map<String, dynamic> note;
  @override
  State<_NoteLine> createState() => _NoteLineState();
}

class _NoteLineState extends State<_NoteLine> {
  bool _more = false;
  @override
  Widget build(BuildContext context) {
    final places = asList(widget.note['places']);
    final first = places.firstOrNull;
    final rest = places.skip(1).toList();
    final count = toInt(widget.note['count']);
    String where(Map<String, dynamic> p) => '${_row(p['sheet'], p['row'])}${str(p['label']).isNotEmpty ? ' · ${p['label']}' : ''}';
    return RegCol(gap: 2, [
      Text(str(first?['text'], str(widget.note['text'])), style: PaType.text(14, color: Pa.ink)),
      if (first != null) Text(where(first), style: PaType.hint),
      if (count > 1) ...[
        Align(alignment: Alignment.centerLeft, child: PaLinkButton('încă ${count - 1} asemănătoare', size: 12, onTap: () => setState(() => _more = !_more))),
        ExpandableSection(open: _more, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final p in rest) Text('• ${where(p)}${p['text'] != first?['text'] ? ' · ${p['text']}' : ''}', style: PaType.hint),
          if (count > places.length) Text('• și încă ${count - places.length} rânduri', style: PaType.hint),
        ])),
      ],
    ]);
  }
}
