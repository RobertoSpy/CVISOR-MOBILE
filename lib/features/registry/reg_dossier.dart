import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../student/contract_docs.dart' show ContractDocument;
import 'reg_contracts.dart';
import 'reg_documents.dart';
import 'reg_inbox.dart';
import 'reg_kit.dart';
import 'reg_money.dart';
import 'reg_nav.dart';
import 'reg_pdf.dart';
import 'reg_team.dart';
import 'reg_work.dart';
import 'sheet/sheet_editors.dart';
import '../../core/ui/motion.dart';

// A volunteer's file, as the organization keeps it and as the volunteer sees their own („Dosarul meu”): the person on
// top, a „Secțiuni” menu, then the part's list or the item opened from it (the site's hub/Dossier.tsx, MyDossier.tsx).

typedef _Map = Map<String, dynamic>;

/// A contract's own papers are read inside the contract, not listed again.
const _partOfContract = {'contract', 'volunteer_sheet', 'protection_sheet', 'amendment'};
const _kindIcon = {'contract': 'register', 'volunteer_sheet': 'doc', 'protection_sheet': 'shield', 'amendment': 'edit', 'attestation': 'shield', 'certificate': 'trophy', 'activity_report': 'chart'};

String _join(Iterable<String?> parts) => parts.whereType<String>().where((p) => p.isNotEmpty).join(' · ');
String _initials(String name) => name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0]).join().toUpperCase();
String _number(Object? n) => 'Nr. ${n ?? '—'}';
String _contractName(_Map c) => 'Contract ${_number(c['register_number'])}';
String _docTitle(_Map d) => '${documentKindLabels[d['kind']] ?? ''}${d['number'] != null ? ' ${_number(d['number'])}' : ''}';
String _period(_Map c) => '${fmtDay(c['start_date'])} – ${fmtDay(c['terminated_at'] ?? c['end_date'])}';
/// The contract as it was signed, else as it was sent to be signed.
String? _contractFile(_Map c) => truthy(c['has_signed_copy']) ? '/api/registry/contracts/${c['id']}/signed-copy'
    : truthy(c['has_signing_packet']) ? '/api/registry/contracts/${c['id']}/signing-packet' : null;
PaStatus _status(Object? value, Map<String, String> labels) => PaStatus(labels[value] ?? str(value), tone: toneOf(str(value)));

/// One part of a file: its key, label, icon and how many things it holds.
class DossierSection {
  const DossierSection(this.key, this.label, this.icon, {this.count = 0});
  final String key, label, icon;
  final int count;
}

/// `.dossier-head`: the way back, the initials, the name, one line about them and their state.
class DossierHead extends StatelessWidget {
  const DossierHead({super.key, required this.name, required this.sub, this.chips = const [], this.onBack});
  final String name, sub;
  final List<Widget> chips;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => PaCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: LayoutBuilder(builder: (context, box) {
          final initials = Container(
            width: 40, height: 40, alignment: Alignment.center,
            decoration: const BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Pa.b600, Color(0xFF10B981)])),
            child: Text(_initials(name.isEmpty ? '?' : name), style: PaType.text(15, weight: FontWeight.w800, color: Colors.white, tracking: .02)),
          );
          final about = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: PaType.h3.copyWith(fontSize: 18, height: 1.05)),
            if (sub.isNotEmpty) Text(sub, style: PaType.sub.copyWith(height: 1.4)),
          ]);
          final line = TextPainter(text: TextSpan(text: sub, style: PaType.sub.copyWith(height: 1.4)), textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context), maxLines: 1)..layout();
          final stacked = line.width > box.maxWidth - 52 - (onBack == null ? 0 : 48);
          line.dispose();
          final back = onBack == null ? null : SizedBox.square(dimension: 36,
              child: PaIconButton('back', label: 'Toți voluntarii', small: true, flat: true, onTap: onBack));
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (stacked) ...[
              Row(children: [if (back != null) ...[back, const SizedBox(width: 12)], initials]),
              const SizedBox(height: 12),
              about,
            ] else Row(children: [if (back != null) ...[back, const SizedBox(width: 12)], initials, const SizedBox(width: 12), Expanded(child: about)]),
            if (chips.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 12), child: Wrap(spacing: 8, runSpacing: 8, children: chips)),
          ]);
        }),
      );
}

/// Under 1024px the site folds the file's sidebar into a button over the content; so does the app.
class DossierMenu extends StatefulWidget {
  const DossierMenu({super.key, required this.groups, required this.current, required this.onPick, this.search, this.onSearch});
  /// What is searched in the file, when the file can be searched.
  final String? search;
  final ValueChanged<String>? onSearch;
  /// (group title, icon, sections)
  final List<(String, String, List<DossierSection>)> groups;
  final String current;
  final ValueChanged<String> onPick;
  @override
  State<DossierMenu> createState() => _DossierMenuState();
}

class _DossierMenuState extends State<DossierMenu> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final all = [for (final g in widget.groups) ...g.$3];
    final searching = (widget.search ?? '').trim().isNotEmpty;
    final label = searching ? 'Rezultate' : all.where((s) => s.key == widget.current).map((s) => s.label).firstOrNull ?? 'Secțiuni';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Align(alignment: Alignment.centerLeft, child: Semantics(expanded: _open, child: PaButton(label, kind: PaBtnKind.soft, icon: 'menu', trailing: MorphChevron(open: _open, child: const PaIcon('down', size: 18, color: Pa.b700)), onTap: () => setState(() => _open = !_open)))),
      ExpandableSection(open: _open, child: Padding(padding: const EdgeInsets.only(top: 12), child: PaCard(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.onSearch != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: PaSearchField(hint: 'Caută în dosar…', onChanged: widget.onSearch)),
          for (final (title, icon, sections) in widget.groups) ...[
            Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8), child: Row(children: [
              Container(width: 26, height: 26, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(9)), child: Center(child: PaIcon(icon, size: 15, color: Pa.b700))),
              const SizedBox(width: 10),
              Expanded(child: Text(title.toUpperCase(), style: PaType.text(12, weight: FontWeight.w800, color: Pa.soft))),
            ])),
            for (final s in sections) _link(s),
          ],
        ]),
      ))),
    ]);
  }

  Widget _link(DossierSection s) {
    final active = s.key == widget.current;
    return Semantics(selected: active, child: PaPressable(
      semanticLabel: s.label, scale: .99,
      onTap: () { setState(() => _open = false); widget.onPick(s.key); },
      child: ClipRRect(borderRadius: BorderRadius.circular(12), child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.only(left: 14, right: 10),
        decoration: BoxDecoration(color: active ? Pa.b50 : Colors.transparent, border: Border(left: BorderSide(width: 3, color: active ? Pa.b600 : Colors.transparent))),
        child: Row(children: [
          PaIcon(s.icon, size: 17, color: active ? Pa.b700 : Pa.soft), const SizedBox(width: 10),
          Expanded(child: Text(s.label, style: PaType.text(14, weight: FontWeight.w600, color: active ? Pa.b800 : Pa.ink))),
          if (s.count > 0) RegBadge(s.count),
        ]),
      )),
    ));
  }
}

/// One line of a section's list: what it is, a line about it and its state; opens the item in the same place.
class DossierItem extends StatelessWidget {
  const DossierItem({super.key, required this.icon, required this.title, this.sub = '', this.status, this.onTap});
  final String icon, title, sub;
  final Widget? status;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) {
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        PaIco(icon, size: 36), const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: PaType.title.copyWith(color: Pa.ink)),
          if (sub.isNotEmpty) Text(sub, style: PaType.sub),
          // Under the text, so a long state never squeezes the title on a narrow phone.
          if (status != null) Padding(padding: const EdgeInsets.only(top: 6), child: status),
        ])),
        if (onTap != null) ...[const SizedBox(width: 8), const PaIcon('chevron', size: 20, color: Pa.b300)],
      ]),
    );
    return onTap == null ? row : Semantics(button: true, child: Material(color: Colors.transparent, child: PressScale(child: InkWell(onTap: onTap, hoverColor: Pa.b50, highlightColor: Pa.b50, child: row))));
  }
}

class DossierList extends StatelessWidget {
  const DossierList({super.key, required this.children, this.empty = 'Nimic aici încă.'});
  final List<Widget> children;
  final String empty;
  @override
  Widget build(BuildContext context) => children.isEmpty ? PaCard(pad: true, child: Text(empty, style: PaType.sub)) : PaList(children: children);
}

/// `.dossier-tiles`: two to a row on a phone, each opens its part.
class DossierTiles extends StatelessWidget {
  const DossierTiles(this.tiles, {super.key});
  final List<(String, String, VoidCallback)> tiles;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final columns = ((box.maxWidth + 12) ~/ 182).clamp(1, tiles.length);
        return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final (label, value, onTap) in tiles)
          SizedBox(width: (box.maxWidth - 12 * (columns - 1)) / columns, child: PaCard(
            onTap: onTap, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 56), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: PaType.text(11.5, weight: FontWeight.w600, color: Pa.muted, height: 1.2)),
              const SizedBox(height: 2),
              AnimatedNumberText(value, style: PaType.disp(18, height: 1)),
            ])),
          )),
      ]);
      });
}

/// Label and value lines of a person (`.dossier-field`).
class DossierFields extends StatelessWidget {
  const DossierFields(this.rows, {super.key});
  final List<(String, String)> rows;
  @override
  Widget build(BuildContext context) => PaList(children: [
        for (final (label, value) in rows)
          Container(width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: PaType.text(13, weight: FontWeight.w600, color: Pa.soft, height: 1.5)),
            const SizedBox(height: 2),
            Text(value.isEmpty ? '—' : value, style: PaType.text(16, color: Pa.ink, height: 1.5)),
          ])),
      ]);
}

/// The card of an opened item (`.doc-card`): the way back, what it is and its state, its actions.
class DossierDocCard extends StatelessWidget {
  const DossierDocCard({super.key, required this.title, required this.onBack, this.status, this.sub = '', this.notes = const [], this.actions = const []});
  final String title, sub;
  final Widget? status;
  final VoidCallback onBack;
  final List<Widget> notes, actions;
  @override
  Widget build(BuildContext context) => PaCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        textColor: Pa.ink,
        child: RegCol(gap: 10, [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PaIconButton('back', label: 'Înapoi', small: true, flat: true, onTap: onBack), const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: PaType.title.copyWith(color: Pa.ink)),
              if (sub.isNotEmpty) Text(sub, style: PaType.sub),
              if (status != null) Padding(padding: const EdgeInsets.only(top: 6), child: status),
            ])),
          ]),
          ...notes,
          if (actions.isNotEmpty) RegActions(actions),
        ]),
      );
}

Widget _sectionTitle(String title, Widget body) => RegCol(gap: 16, [Text(title, style: PaType.h3), body]);

/// Loads each list on its own: one the person may not read is simply empty.
Future<List<_Map>> _list(bool allowed, String path, String key, [_Map? query]) async {
  if (!allowed) return const [];
  try {
    return asList(asMap(await regApi.get(path, query))[key]);
  } on ApiError catch (e) {
    if (e.status == 403 || e.status == 404) return const [];
    rethrow;
  }
}

Future<_Map> _map(bool allowed, String path, [_Map? query]) async {
  if (!allowed) return const {};
  try {
    return asMap(await regApi.get(path, query));
  } on ApiError catch (e) {
    if (e.status == 403 || e.status == 404) return const {};
    rethrow;
  }
}

// ── The organization's file of one volunteer ────────────────────────────────

class OrgDossier extends StatefulWidget {
  const OrgDossier({super.key, required this.access, required this.personId, required this.onBack, this.section, this.open});
  /// An item to open at once: its kind and id.
  final (String, int)? open;
  final RegAccess access;
  final int personId;
  final VoidCallback onBack;
  final String? section;
  @override
  State<OrgDossier> createState() => _OrgDossierState();
}

class _Opened {
  const _Opened(this.kind, this.id);
  final String kind;
  final int id;
}

class _OrgDossierState extends State<OrgDossier> {
  late String _section = const {'contracts': 'documents', 'amendments': 'documents'}[widget.section] ?? widget.section ?? 'summary';
  late _Opened? _open = widget.open == null ? null : _Opened(widget.open!.$1, widget.open!.$2);
  String _docType = '', _query = '';

  RegAccess get a => widget.access;
  String _path(String p) => regPath(a.orgId, p);
  void _go(String section, [_Opened? item]) => setState(() { _section = section; _open = item; _query = ''; });

  Future<_Map> _load() async {
    final people = await _list(true, _path('people'), 'people');
    final person = people.where((p) => toInt(p['person_id']) == widget.personId).firstOrNull ?? const <String, dynamic>{};
    final student = person['student_id'] == null ? null : toInt(person['student_id']);
    final docs = a.has('documents_issue') || a.has('registry_view');
    final r = await Future.wait<Object>([
      _list(a.has('contracts_manage') || a.has('registry_view') || a.has('signature_apply') || a.has('documents_issue'), _path('contracts'), 'contracts'),
      _list(docs, _path('documents'), 'documents', {'person_id': widget.personId}),
      _map(true, _path('ledger'), {'person_id': widget.personId}),
      _list(a.has('tasks_manage'), _path('tasks'), 'tasks', {'scope': 'team'}),
      _list(a.has('documents_issue'), _path('attestations'), 'attestations'),
      _list(a.setting('dues_enabled') && a.has('dues_manage'), _path('dues'), 'members'),
      _map(a.has('contracts_manage') && student != null, _path('contracts/volunteer/$student')),
      _list(a.setting('scoring_enabled') && a.has('scoring_manage'), _path('score/entries'), 'entries', {'person_id': widget.personId}),
    ]);
    final [contracts as List<_Map>, documents as List<_Map>, ledger as _Map, tasks as List<_Map>, attestations as List<_Map>, dues as List<_Map>, details as _Map, score as List<_Map>] = r;
    return {
      'person': person, 'student': student, 'documents': documents, 'ledger': ledger, 'details': details, 'score': score,
      'contracts': contracts.where((c) => toInt(c['person_id']) == widget.personId).toList(),
      'tasks': student == null ? <_Map>[] : tasks.where((t) => toInt(t['assignee_id']) == student).toList(),
      'attestations': student == null ? <_Map>[] : attestations.where((x) => toInt(x['student_id']) == student).toList(),
      'dues': dues.where((m) => toInt(m['person_id']) == widget.personId).firstOrNull ?? <String, dynamic>{},
    };
  }

  @override
  Widget build(BuildContext context) => RegLoad<_Map>(
        key: ValueKey('file-${a.orgId}-${widget.personId}'),
        load: _load,
        builder: (context, data, reload) {
          final person = asMap(data['person']), contracts = asList(data['contracts']), docs = asList(data['documents']);
          final ledger = asMap(data['ledger']), tasks = asList(data['tasks']), dues = asMap(data['dues']);
          final attestations = asList(data['attestations']);
          final requests = attestations.where((x) => x['document_id'] == null).toList();
          final listed = docs.where((d) => !(_partOfContract.contains(d['kind']) && contracts.any((c) => c['id'] == d['contract_id']))).toList();
          final current = contracts.where((c) => c['status'] != 'terminated').firstOrNull ?? contracts.firstOrNull;
          final canDocs = a.has('documents_issue') || a.has('registry_view');
          final hours = fmtMinutes(ledger['total_minutes'] ?? person['approved_minutes']);
          final groups = <(String, String, List<DossierSection>)>[
            ('Persoana', 'user', const [DossierSection('summary', 'Sumar', 'chart'), DossierSection('profile', 'Profil', 'user')]),
            if (canDocs || contracts.isNotEmpty) ('Voluntariat', 'register', [DossierSection('documents', 'Documente', 'doc', count: contracts.length + listed.length + requests.length)]),
            ('Activitate', 'route', [const DossierSection('hours', 'Ore confirmate', 'clock'), if (a.has('tasks_manage')) DossierSection('tasks', 'Taskuri', 'check', count: tasks.length),
              if (a.setting('scoring_enabled') && a.has('scoring_manage')) const DossierSection('score', 'Punctaj', 'sparkle')]),
            if (dues.isNotEmpty) ('Cotizație', 'wallet', const [DossierSection('dues', 'Cotizație', 'wallet')]),
          ];
          final known = [for (final g in groups) for (final s in g.$3) s];
          final section = known.any((s) => s.key == _section) ? _section : 'summary';
          final opened = _open == null ? null : _opened(context, data, contracts, docs, attestations, reload);
          return RegCol(gap: 12, [
            DossierHead(
              name: str(person['full_name'], '…'), sub: _join([str(person['role']), str(person['department_name'])]), onBack: widget.onBack,
              chips: [current == null ? const PaStatus('nu are contract', tone: PaStTone.warn) : _status(current['status'], contractStatusLabels), PaStatus(hours)],
            ),
            DossierMenu(groups: groups, current: section, onPick: (k) => _go(k), search: _query, onSearch: (v) => setState(() => _query = v)),
            DirectionalSwitcher(
              index: _query.trim().isNotEmpty ? known.length + 1 : opened != null ? known.length : known.indexWhere((s) => s.key == section),
              child: _query.trim().isNotEmpty
                  ? _sectionTitle('Rezultate', _results(context, contracts, docs, tasks, asList(ledger['lines']), reload))
                  : opened ?? _sectionTitle(known.firstWhere((s) => s.key == section).label, switch (section) {
                      'profile' => _profile(context, data, current),
                      'documents' => _documents(context, data, contracts, listed, requests, current, reload),
                      'hours' => PaCard(pad: true, child: RegCol([AnimatedNumberText('Total confirmat: $hours', style: PaType.title), LedgerLines(lines: asList(ledger['lines']), excluded: asList(ledger['excluded']))])),
                      'tasks' => DossierList(empty: 'Niciun task.', children: [
                          for (final t in tasks) DossierItem(icon: 'check', title: str(t['title']), sub: _join([str(t['department_name']), if (t['due_on'] != null) 'Termen: ${fmtDay(t['due_on'])}']), status: _status(t['status'], taskStatusLabels),
                              onTap: () => showPaSheet<void>(context, title: 'Task', builder: (_) => TaskDetail(access: a, id: toInt(t['id']), mine: false, onChanged: reload))),
                        ]),
                      'score' => DossierList(children: [
                          for (final e in asList(data['score'])) DossierItem(icon: 'sparkle', title: str(e['rule_name'], scoreKindLabels[e['kind']] ?? ''), sub: _join([fmtDay(e['occurred_on']), str(e['reason'])]),
                              status: PaStatus('${toDouble(e['points']) > 0 ? '+' : ''}${fmtPoints(e['points'])}', tone: toDouble(e['points']) < 0 ? PaStTone.bad : PaStTone.ok)),
                        ]),
                      'dues' => PaCard(pad: true, child: RegCol(gap: 8, [
                          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('Cotizații', style: PaType.title), _status(dues['status'], duesStatusLabels)]),
                          if (dues['covered_until'] != null) Text('Acoperit până la ${fmtDay(dues['covered_until'])}', style: PaType.sub),
                        ])),
                      _ => _summary(context, data, contracts, current, docs, attestations, hours, dues, canDocs, reload),
                    }),
            ),
          ]);
        },
      );

  /// The search runs over everything listed in the file.
  Widget _results(BuildContext context, List<_Map> contracts, List<_Map> docs, List<_Map> tasks, List<_Map> hours, Future<void> Function() reload) {
    final term = _query.trim().toLowerCase();
    bool has(List<Object?> texts) => texts.any((t) => str(t).toLowerCase().contains(term));
    return DossierList(empty: 'Nimic găsit în dosar.', children: [
      for (final c in contracts) if (has([_contractName(c), contractStatusLabels[c['status']], c['role_name'], c['department_name']]))
        DossierItem(icon: 'register', title: _contractName(c), sub: contractStatusLabels[c['status']] ?? '', onTap: () => _go('documents', _Opened('contract', toInt(c['id'])))),
      for (final c in contracts) for (final m in asList(c['amendments'])) if (has([amendmentTypeLabels[m['type']], amendmentStatusLabels[m['status']]]))
        DossierItem(icon: 'edit', title: 'Act adițional · ${amendmentTypeLabels[m['type']] ?? ''}', sub: amendmentStatusLabels[m['status']] ?? '', onTap: () => _go('documents', _Opened('contract', toInt(c['id'])))),
      for (final d in docs) if (has([_docTitle(d), documentStatusLabels[d['status']]]))
        DossierItem(icon: 'doc', title: _docTitle(d), sub: fmtDay(d['issued_on']), onTap: () => _go('documents', _Opened('document', toInt(d['id'])))),
      for (final t in tasks) if (has([t['title'], t['description']]))
        DossierItem(icon: 'check', title: str(t['title']), sub: taskStatusLabels[t['status']] ?? '',
            onTap: () => showPaSheet<void>(context, title: 'Task', builder: (_) => TaskDetail(access: a, id: toInt(t['id']), mine: false, onChanged: reload))),
      for (final h in hours) if (has([h['title'], h['description']]))
        DossierItem(icon: 'clock', title: str(h['title']), sub: fmtMinutes(h['approved_minutes']), onTap: () => _go('hours')),
    ]);
  }

  Widget _summary(BuildContext context, _Map data, List<_Map> contracts, _Map? current, List<_Map> docs, List<_Map> attestations, String hours, _Map dues, bool canDocs, Future<void> Function() reload) {
    final waiting = <(String, String, VoidCallback)>[
      for (final c in contracts.where((c) => c['status'] == 'awaiting_org')) (_contractName(c), 'a semnat contractul', () => _go('documents', _Opened('contract', toInt(c['id'])))),
      for (final c in contracts) for (final _ in asList(c['amendments']).where((m) => m['status'] == 'awaiting_org')) ('Act adițional · ${_contractName(c)}', 'a semnat actul adițional', () => _go('documents', _Opened('contract', toInt(c['id'])))),
      for (final x in attestations.where((x) => x['status'] == 'requested')) ('Adeverință', 'cere o adeverință', () => _go('documents', _Opened('attestation', toInt(x['id'])))),
      for (final c in contracts.where((c) => c['certificate_requested_at'] != null)) ('Certificat', 'cere certificatul de voluntariat', () => _go('documents', _Opened('contract', toInt(c['id'])))),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (a.isOrg && data['student'] != null) RegMemberCard(studentId: data['student'] as int, onChanged: reload),
      RegCol(gap: 16, [DossierTiles([
        ('Contract', current == null ? 'nu are contract' : contractStatusLabels[current['status']] ?? '', () => _go('documents', current == null ? null : _Opened('contract', toInt(current['id'])))),
        ('Ore confirmate', hours, () => _go('hours')),
        if (canDocs) ('Documente', '${docs.length}', () => _go('documents')),
        if (dues.isNotEmpty) ('Cotizație', duesStatusLabels[dues['status']] ?? '', () => _go('dues')),
      ]),
      InboxGroup(icon: 'bell', title: 'Ce așteaptă pentru el', emptyText: 'Nimic nu așteaptă pentru acest voluntar.', children: [
        for (final (title, what, open) in waiting) PaRow(title: title, sub: what, titleMaxLines: 2, onTap: open),
      ]),
      ]),
    ]);
  }

  Widget _profile(BuildContext context, _Map data, _Map? current) {
    final id = asMap(current?['volunteer_identity']), details = asMap(data['details']), person = asMap(data['person']);
    final student = data['student'];
    // Dossier.tsx profileView: the register's own columns of the latest imported contract that has some (import_extra).
    final byStart = [...asList(data['contracts'])]..sort((x, y) => str(y['start_date']).compareTo(str(x['start_date'])));
    final extra = byStart.where((c) => asList(c['import_extra']).isNotEmpty).firstOrNull;
    final extraNo = extra == null ? '' : extra['register_year'] != null ? '${str(extra['register_number'])}/${str(extra['register_year'])}' : str(extra['register_number']);
    return RegCol(gap: 12, [
      DossierFields([
        ('Nume din actul de identitate', str(id['legal_name'])), ('Domiciliu', str(id['address'], str(details['address']))), ('Telefon', str(details['phone'])), ('E-mail', str(details['email'])),
        ('Data nașterii', id['birth_date'] == null ? '' : fmtDay(id['birth_date'])), ('Act de identitate', [str(id['id_document']), str(id['id_series']), str(id['id_number'])].where((v) => v.isNotEmpty).join(' ')),
        ('Rol', str(person['role'])), ('Departament', str(person['department_name'])),
      ]),
      if (extra != null) ...[
        Text('Date suplimentare din registru', style: PaType.h3),
        DossierFields([for (final x in asList(extra['import_extra'])) (str(asMap(x)['label']), str(asMap(x)['value']))]),
        Text('Coloanele registrului vostru pe care CVISOR nu le are ca rubrici, așa cum erau în Excel la contractul $extraNo. Le vede doar organizația; se schimbă reimportând registrul.', style: PaType.hint),
      ],
      if (truthy(details['has_cnp'])) Text('CNP-ul e păstrat criptat în registru și apare doar pe documentele care îl cer.', style: PaType.hint),
      if (id.isEmpty) Text('Datele de identitate le completează voluntarul când semnează contractul.', style: PaType.hint),
      if (a.isOrg && student != null) Align(alignment: Alignment.centerLeft, child: PaLinkButton('Vezi profilul public al studentului', onTap: () => context.push('/organization/students/$student?profil=1'))),
    ]);
  }

  /// What can be issued for this person, from here; what waits for something says what, instead of a dead end.
  Future<void> _newDocument(BuildContext context, _Map data, List<_Map> contracts, _Map? current, Future<void> Function() reload) async {
    final student = data['student'] as int?;
    final status = str(current?['status']);
    final ended = ['active', 'suspended', 'terminated'].contains(status) ? current : null;
    final inForce = status == 'active' || status == 'suspended' ? current : null;
    final open = contracts.any((c) => c['status'] != 'terminated');
    final options = <(String, String, String, String?)>[
      if (a.has('documents_issue')) ('attestation', 'shield', 'Adeverință', student == null ? 'Persoana nu are cont în aplicație' : null),
      if (a.has('documents_issue')) ('certificate', 'trophy', 'Certificat', ended == null ? 'Cere un contract semnat' : null),
      // Dossier.tsx:377: without a signed contract, the activity report alone, from the hours of the file.
      if (a.has('documents_issue') && ended == null) ('report', 'register', 'Raport de activitate (fără contract)', null),
      if (a.has('contracts_manage')) ('amendment', 'edit', 'Act adițional', inForce == null ? 'Cere un contract în vigoare' : null),
      if (a.has('contracts_manage')) ('contract', 'register', 'Contract', open ? 'Are deja un contract; modificările se fac prin act adițional' : student == null ? 'Persoana nu are cont în aplicație' : null),
    ];
    final picked = await showPaSheet<String>(context, title: 'Document nou', builder: (ctx) => DossierList(children: [
          for (final (key, icon, label, why) in options)
            Opacity(opacity: why == null ? 1 : .55, child: DossierItem(icon: icon, title: label, sub: why ?? '', onTap: why == null ? () => Navigator.of(ctx).pop(key) : null)),
        ]));
    if (picked == null || !context.mounted) return;
    switch (picked) {
      case 'attestation':
        if (await openAttestationSheet(context, a, student!)) await reload();
      case 'certificate':
        if (await openCertificateSheet(context, a, ended!)) await reload();
      case 'report':
        if (await openActivityReportSheet(context, a, personId: widget.personId, name: str(asMap(data['person'])['full_name']), studentId: student)) await reload();
      case 'amendment':
        await amendContract(context, a, inForce!, reload);
      case 'contract':
        if (await draftContract(context, a, studentId: student)) await reload();
    }
  }

  Widget _documents(BuildContext context, _Map data, List<_Map> contracts, List<_Map> listed, List<_Map> requests, _Map? current, Future<void> Function() reload) {
    final kinds = {if (contracts.isNotEmpty) 'contract', for (final d in listed) str(d['kind']), if (requests.isNotEmpty) 'attestation'};
    final type = kinds.contains(_docType) ? _docType : '';
    final items = <(String, Widget)>[
      if (type.isEmpty || type == 'contract') for (final c in contracts)
        ('c-${c['id']}', DossierItem(icon: 'register', title: _contractName(c),
            sub: _join([str(c['role_name']), str(c['department_name']), _period(c), 'cu anexele', if (asList(c['amendments']).isNotEmpty) '${asList(c['amendments']).length} acte adiționale']),
            status: _status(c['status'], contractStatusLabels), onTap: () => _go('documents', _Opened('contract', toInt(c['id']))))),
      if (type.isEmpty || type == 'attestation') for (final r in requests)
        ('r-${r['id']}', DossierItem(icon: 'shield', title: 'Adeverință · ${r['type'] == 'member' ? 'De membru' : 'De voluntar'}', sub: _join(['Cerere', str(r['purpose']), fmtDay(r['created_at'])]),
            status: _status(r['status'], requestStatusLabels), onTap: () => _go('documents', _Opened('attestation', toInt(r['id']))))),
      for (final d in listed) if (type.isEmpty || d['kind'] == type)
        ('d-${d['id']}', DossierItem(icon: _kindIcon[d['kind']] ?? 'doc', title: _docTitle(d), sub: _join([fmtDay(d['issued_on']), if (d['total_minutes'] != null) fmtMinutes(d['total_minutes'])]),
            status: _status(d['status'], documentStatusLabels), onTap: () => _go('documents', _Opened('document', toInt(d['id']))))),
    ];
    return RegCol(gap: 16, [
      RegFilter('Tipul documentului', value: type, options: [('', 'Toate tipurile'), for (final k in kinds) (k, documentKindLabels[k] ?? k)], onChanged: (v) => setState(() => _docType = v)),
      if (a.has('documents_issue') || a.has('contracts_manage')) Align(alignment: Alignment.centerLeft, child: RegAction('Document nou', () => _newDocument(context, data, contracts, current, reload), kind: PaBtnKind.blue, icon: 'plus')),
      if (items.isEmpty) PaCard(pad: true, child: Text('Nimic aici încă.', style: PaType.sub))
      else PaCard(child: AnimatedReorderList<(String, Widget)>(
        items: items,
        keyOf: (entry) => entry.$1,
        separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
        itemBuilder: (_, entry) => entry.$2,
      )),
    ]);
  }

  Widget? _opened(BuildContext context, _Map data, List<_Map> contracts, List<_Map> docs, List<_Map> attestations, Future<void> Function() reload) {
    void back() => setState(() => _open = null);
    final item = _open!;
    if (item.kind == 'contract') {
      final c = contracts.where((c) => toInt(c['id']) == item.id).firstOrNull;
      if (c == null) return null;
      return RegCol(gap: 12, [
        Align(alignment: Alignment.centerLeft, child: PaButton('Înapoi la documente', icon: 'back', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: back)),
        OrgContractCard(access: a, contract: c, onChanged: reload, onEdit: () async { if (await draftContract(context, a, contract: c)) await reload(); }),
        if (_contractFile(c) != null) RegPdfView(key: ValueKey(_contractFile(c)), path: _contractFile(c)!, name: 'contract-${c['register_number'] ?? c['id']}'),
      ]);
    }
    if (item.kind == 'document') {
      final d = docs.where((d) => toInt(d['id']) == item.id).firstOrNull;
      if (d == null) return null;
      return RegCol(gap: 12, [
        Align(alignment: Alignment.centerLeft, child: PaButton('Înapoi la documente', icon: 'back', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: back)),
        DocumentCard(document: d, access: a, onChanged: reload),
        if (!const ['pending', 'failed'].contains(d['status'])) RegPdfView(key: ValueKey('doc-${d['id']}-${d['signed_at']}'), path: '/api/registry/documents/${d['id']}/file', name: 'document-${d['id']}'),
      ]);
    }
    final r = attestations.where((r) => toInt(r['id']) == item.id).firstOrNull;
    if (r == null) return null;
    final issue = r['status'] == 'requested' && a.has('documents_issue');
    return DossierDocCard(
      title: 'Adeverință · ${r['type'] == 'member' ? 'De membru' : 'De voluntar'}', onBack: back, status: _status(r['status'], requestStatusLabels),
      sub: _join([str(r['purpose']), if (truthy(r['include_hours'])) 'Include orele confirmate', fmtDay(r['created_at'])]),
      notes: [if (str(r['reason']).isNotEmpty) PaNote(str(r['reason']), tone: PaNoteTone.amber)],
      actions: [
        if (r['status'] == 'requested') RegAction('Previzualizează', () => openPrivateFile(context, _path('attestations/${r['id']}/preview'), 'previzualizare-adeverinta-${r['id']}'), icon: 'eye'),
        if (issue) RegAction('Respinge', () async { final reason = await askReason(context, 'Respinge', danger: true, max: 500); if (reason != null) { await regApi.post<dynamic>(_path('attestations/${r['id']}/reject'), {'reason': reason}); await reload(); } }),
        // Dossier.tsx:515: the number first (NumberSheet).
        if (issue) RegAction('Emite', () async {
          if (await askDocumentNumber(context, a, kind: 'attestation', title: 'Emite adeverința', submit: 'Emite',
              onSubmit: (n) => regApi.post<dynamic>(_path('attestations/${r['id']}/issue'), {'idempotency_key': 'attestation-${r['id']}', 'number': ?n}))) {
            await reload();
          }
        }, kind: PaBtnKind.em),
        if (r['document_id'] != null) RegAction('Descarcă', () => openPrivateFile(context, '/api/registry/documents/${r['document_id']}/file', 'adeverinta-${r['id']}')),
      ],
    );
  }
}

// ── „Dosarul meu” ───────────────────────────────────────────────────────────

class MyDossier extends StatefulWidget {
  const MyDossier({super.key, required this.organizations, required this.userName, required this.email, this.section, this.orgId, this.signId});
  /// me/organizations: where the volunteer is active.
  final List<Map<String, dynamic>> organizations;
  final String userName, email;
  final String? section;
  final int? orgId;
  /// A contract to open for signing once the papers are loaded (the email's link).
  final int? signId;
  @override
  State<MyDossier> createState() => _MyDossierState();
}

class _MyDossierState extends State<MyDossier> {
  late String _section = widget.section ?? 'summary';
  late int? _org = widget.orgId;
  _Opened? _open;
  late bool _signAsked = widget.signId == null;

  List<_Map> get orgs => widget.organizations;
  void _go(String section, [_Opened? item, int? org]) => setState(() { _section = section; _open = item; _org = org ?? _org; });
  _Map _settingsOf(Object? orgId) => asMap(orgs.where((o) => toInt(o['org_id']) == toInt(orgId)).firstOrNull?['settings']);

  Future<_Map> _load() async {
    final r = await Future.wait<Object>([
      _list(true, '/api/registry/me/contracts', 'contracts'),
      _list(true, '/api/registry/me/documents', 'documents'),
      _list(true, '/api/registry/me/attestations', 'attestations'),
      _list(true, '/api/registry/me/change-requests', 'requests'),
      _map(true, '/api/registry/me/identity'),
      // What each organization waits for: dues to pay, tasks to do, hours to explain.
      Future.wait([for (final o in orgs) _todo(o)]),
    ]);
    return {'contracts': r[0], 'documents': r[1], 'attestations': r[2], 'changes': r[3], 'identity': asMap((r[4] as _Map)['identity']), 'todo': (r[5] as List).expand((x) => x as List<_Map>).toList()};
  }

  Future<List<_Map>> _todo(_Map org) async {
    final id = toInt(org['org_id']);
    Future<_Map> quiet(Future<_Map> load) async { try { return await load; } on ApiError { return const {}; } }
    final dues = await quiet(_map(truthy(asMap(org['settings'])['dues_enabled']), regPath(id, 'dues/me')));
    final tasks = await quiet(_map(true, regPath(id, 'tasks'), {'scope': 'mine'}));
    final hours = await quiet(_map(true, regPath(id, 'hours'), {'scope': 'mine'}));
    final name = str(org['org_name']);
    final status = str(dues['status']);
    return [
      if (asMap(dues['plan']).isNotEmpty && (status == 'due_soon' || status == 'overdue')) {'text': 'Cotizația e ${(duesStatusLabels[status] ?? status).toLowerCase()}', 'place': name, 'section': 'dues', 'org': id},
      for (final t in asList(tasks['tasks']).where((t) => t['status'] == 'assigned' || t['status'] == 'in_progress'))
        {'text': 'Task de făcut: ${t['title']}', 'place': _join([name, if (t['due_on'] != null) 'Termen: ${fmtDay(t['due_on'])}']), 'section': 'activity', 'org': id},
      for (final h in asList(hours['hours']).where((h) => h['status'] == 'needs_info')) {'text': 'Ți se cer detalii despre ore: ${h['title']}', 'place': name, 'section': 'activity', 'org': id},
    ];
  }

  @override
  Widget build(BuildContext context) => RegLoad<_Map>(
        load: _load,
        builder: (context, data, reload) {
          final all = asList(data['contracts']);
          final contracts = all.where((c) => c['status'] != 'draft').toList();
          // The email's "Sign the contract" link: its signing sheet opens once, if it still waits for the volunteer.
          if (!_signAsked) {
            _signAsked = true;
            final waiting = contracts.where((c) => toInt(c['id']) == widget.signId && c['status'] == 'awaiting_volunteer').firstOrNull;
            if (waiting != null) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _sign(context, asMap(waiting), reload); });
          }
          final docs = asList(data['documents']), attestations = asList(data['attestations']);
          final listed = docs.where((d) => !(_partOfContract.contains(d['kind']) && all.any((c) => c['id'] == d['contract_id']))).toList();
          final requests = attestations.where((x) => x['document_id'] == null).toList();
          final current = contracts.where((c) => c['status'] != 'terminated').firstOrNull ?? contracts.firstOrNull;
          final duesOrgs = orgs.where((o) => truthy(asMap(o['settings'])['dues_enabled']) || truthy(asMap(o['settings'])['scoring_enabled'])).toList();
          final groups = <(String, String, List<DossierSection>)>[
            ('Persoana', 'user', const [DossierSection('summary', 'Sumar', 'chart'), DossierSection('profile', 'Datele mele', 'user')]),
            ('Voluntariat', 'register', [DossierSection('documents', 'Documente', 'doc', count: contracts.length + listed.length + requests.length)]),
            if (orgs.isNotEmpty) ('Activitate', 'route', const [DossierSection('activity', 'Taskuri, ore și ședințe', 'clock')]),
            if (duesOrgs.isNotEmpty) ('Cotizație', 'wallet', const [DossierSection('dues', 'Cotizație și punctaj', 'wallet')]),
          ];
          final known = [for (final g in groups) for (final s in g.$3) s];
          final section = known.any((s) => s.key == _section) ? _section : 'summary';
          final name = str(asMap(current?['volunteer_identity'])['legal_name'], widget.userName);
          final opened = _open == null ? null : _opened(context, contracts, docs, attestations, asList(data['changes']), reload);
          return RegCol(gap: 12, [
            DossierHead(
              name: name,
              sub: orgs.isEmpty ? 'Nu ești membru activ al unei organizații.' : orgs.map((o) => '${o['role']} · ${o['org_name']}').join(' — '),
              chips: [current == null ? const PaStatus('nu are contract', tone: PaStTone.warn) : _status(current['status'], contractStatusLabels)],
            ),
            DossierMenu(groups: groups, current: section, onPick: (k) => _go(k)),
            DirectionalSwitcher(
              index: opened != null ? known.length : known.indexWhere((s) => s.key == section),
              child: opened ?? _sectionTitle(known.firstWhere((s) => s.key == section).label, switch (section) {
                'profile' => _profile(data, current),
                'documents' => _documents(context, contracts, listed, requests, reload),
                // MyDossier.tsx: event staff see their tasks; a former member reads tasks and hours; a member gets MemberActivity.
                'activity' => _orgScope(orgs, (a) {
                  final o = orgs.where((o) => toInt(o['org_id']) == a.orgId).firstOrNull ?? const <String, dynamic>{};
                  if (o['event_staff'] == true) {
                    return RegCol(gap: 24, [Text('Ești în echipa unui eveniment al lor: aici sunt taskurile primite acolo.', style: PaType.sub), TaskList(access: a, scope: 'mine')]);
                  }
                  if (o['former'] == true) {
                    return RegCol(gap: 24, [Text('Ai plecat din această organizație: orele și taskurile tale de aici rămân de citit, dar nu mai poți declara ore sau lua taskuri noi.', style: PaType.sub),
                      TaskList(access: a, scope: 'mine'), HoursList(access: a, scope: 'mine')]);
                  }
                  return _MemberActivity(key: ValueKey('act-${a.orgId}'), access: a);
                }),
                'dues' => _orgScope(duesOrgs, (a) => RegCol(gap: 24, [MyDues(access: a)])),
                _ => _summary(context, data, contracts, docs, current, reload),
              }),
            ),
          ]);
        },
      );

  /// Which organization the volunteer is looking at, with their role there.
  Widget _orgScope(List<_Map> usable, Widget Function(RegAccess a) body) {
    if (usable.isEmpty) return const PaEmpty(icon: 'org', title: 'Nu ești membru activ într-o organizație care folosește registrul.');
    final chosen = usable.where((o) => toInt(o['org_id']) == _org).firstOrNull ?? usable.first;
    final access = RegAccess(chosen);
    return RegCol(gap: 16, [
      PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 8, [
        if (usable.length > 1) ...[
          Text('Organizația', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
          CustomSelect(value: '${access.orgId}', placeholder: 'Organizația', options: [for (final o in usable) ('${o['org_id']}', str(o['org_name']))], onChanged: (v) => setState(() => _org = int.parse(v))),
        ] else Text(str(chosen['org_name']), style: PaType.title),
        Text('Acționezi ca ${chosen['role']} · ${str(chosen['department_name'], 'Toată organizația')}', style: PaType.sub),
      ])),
      KeyedSubtree(key: ValueKey('mine-${access.orgId}'), child: body(access)),
    ]);
  }

  Widget _summary(BuildContext context, _Map data, List<_Map> contracts, List<_Map> docs, _Map? current, Future<void> Function() reload) {
    Widget todo(String text, String place, String action, Future<void> Function() onTap) => InboxRow(who: text, meta: place, actions: [RegAction(action, onTap, kind: PaBtnKind.blue)]);
    return RegCol(gap: 16, [
      DossierTiles([
        ('Contract', current == null ? 'nu are contract' : contractStatusLabels[current['status']] ?? '', () => _go('documents', current == null ? null : _Opened('contract', toInt(current['id'])))),
        ('Documente', '${docs.length}', () => _go('documents')),
        if (orgs.isNotEmpty) ('Organizații', '${orgs.length}', () => _go('activity')),
      ]),
      InboxGroup(icon: 'check', title: 'De făcut', emptyText: 'Nimic de făcut acum. Când ai ceva de semnat, de plătit sau de lucrat, apare aici.', children: [
        for (final c in contracts.where((c) => c['status'] == 'awaiting_volunteer'))
          todo('Ai de semnat contractul de voluntariat', _join([str(c['org_name']), if (str(c['return_reason']).isNotEmpty) 'Întors: ${c['return_reason']}']), 'Citește și semnează', () => _sign(context, c, reload)),
        for (final c in contracts) for (final m in asList(c['amendments']).where((m) => m['status'] == 'awaiting_volunteer'))
          todo('Ai de semnat un act adițional', _join([str(c['org_name']), amendmentTypeLabels[m['type']]]), 'Semnează actul', () async { if (await signAmendment(context, m, _settingsOf(c['org_id']))) await reload(); }),
        for (final t in asList(data['todo'])) todo(str(t['text']), str(t['place']), 'Deschide', () async => _go(str(t['section']), null, toInt(t['org']))),
      ]),
    ]);
  }

  Future<void> _sign(BuildContext context, _Map contract, Future<void> Function() reload) async {
    if (await showPaSheet<bool>(context, title: 'Semnează contractul', builder: (_) => SignSheet(contract: contract, settings: _settingsOf(contract['org_id']))) == true) await reload();
  }

  Widget _profile(_Map data, _Map? current) {
    final id = {...asMap(data['identity']), ...asMap(current?['volunteer_identity'])};
    return RegCol(gap: 12, [
      // MyDossier.tsx profileView: a field without a value is left out, not shown as "—".
      DossierFields([
        ('Nume din actul de identitate', str(id['legal_name'], widget.userName)), ('Domiciliu', str(id['address'])), ('Telefon', str(id['phone'])), ('E-mail', widget.email),
        ('Data nașterii', id['birth_date'] == null ? '' : fmtDay(id['birth_date'])),
        ('Act de identitate', [str(id['id_document']), str(id['id_series']), str(id['id_number'])].where((v) => v.isNotEmpty).join(' ')),
        for (final o in orgs) (str(o['org_name']), _join([str(o['role']), str(o['department_name'])])),
      ].where((r) => r.$2.trim().isNotEmpty).toList()),
      Text('Datele de identitate le dai când semnezi contractul și se păstrează la organizație. Dacă s-a schimbat ceva, le corectezi la următoarea semnare sau îi spui organizației.', style: PaType.hint),
    ]);
  }

  Widget _documents(BuildContext context, List<_Map> contracts, List<_Map> listed, List<_Map> requests, Future<void> Function() reload) => RegCol(gap: 16, [
        Text('Documentele emise pentru tine și adeverințele cerute. Le citești aici sau le descarci.', style: PaType.hint),
        if (orgs.isNotEmpty) Align(alignment: Alignment.centerLeft, child: RegAction('Cere o adeverință', () async { if (await requestAttestation(context, orgs)) await reload(); }, kind: PaBtnKind.blue, icon: 'plus')),
        DossierList(children: [
          for (final c in contracts) DossierItem(icon: 'register', title: '${_contractName(c)} · ${c['org_name']}',
              sub: _join([str(c['role_name']), _period(c), 'cu anexele', if (asList(c['amendments']).isNotEmpty) '${asList(c['amendments']).length} acte adiționale']),
              status: _status(c['status'], contractStatusLabels), onTap: () => _go('documents', _Opened('contract', toInt(c['id'])))),
          for (final r in requests) DossierItem(icon: 'shield', title: 'Adeverință · ${r['type'] == 'member' ? 'De membru' : 'De voluntar'}', sub: _join([str(r['org_name']), str(r['purpose']), fmtDay(r['created_at'])]),
              status: _status(r['status'], requestStatusLabels), onTap: () => _go('documents', _Opened('attestation', toInt(r['id'])))),
          for (final d in listed) DossierItem(icon: _kindIcon[d['kind']] ?? 'doc', title: _docTitle(d), sub: _join([str(d['org_name']), fmtDay(d['issued_on']), if (d['total_minutes'] != null) fmtMinutes(d['total_minutes'])]),
              status: _status(d['status'], documentStatusLabels), onTap: () => _go('documents', _Opened('document', toInt(d['id'])))),
        ]),
      ]);

  static const _wholeOrgRoles = ['Președinte', 'Vicepreședinte', 'Secretar General'];
  static const _roleChoices = [
    ('Voluntar General', 'Voluntar General'),
    ('Coordonator Departament', 'Coordonator Departament'),
    ('Președinte', 'Președinte'),
    ('Vicepreședinte', 'Vicepreședinte'),
    ('Secretar General', 'Secretar General'),
    ('custom', 'Alt rol'),
  ];

  String _changeLine(_Map r) {
    final what = r['kind'] == 'extension'
        ? 'prelungire cu ${r['months'] ?? ''} luni'
        : 'alt rol (${[str(r['role_name']), str(r['department_name'])].where((e) => e.isNotEmpty).join(', ')})';
    return switch (r['status']) {
      'rejected' => 'Cerere respinsă: $what. Motiv: ${str(r['decision_reason'])}',
      'issued' => 'Cerere acceptată: $what. Actul adițional vine la semnat.',
      _ => 'Cerere trimisă: $what',
    };
  }

  Future<void> _askExtension(BuildContext context, _Map c, Future<void> Function() reload) async {
    if (await regForm(context, title: 'Cere prelungirea contractului', done: null, submit: 'Trimite cererea', fields: const [
      RegField('months', 'Cu cât', type: RegType.select, required: true, initial: '12', options: [('6', '6 luni'), ('12', '12 luni'), ('24', '24 luni')]),
      RegField('reason', 'De ce (opțional)', type: RegType.multiline, max: 1000),
    ], onSubmit: (v) async {
      await regApi.post<dynamic>('/api/registry/me/contracts/${c['id']}/change-requests', {
        'kind': 'extension',
        'months': int.tryParse(str(v['months'], '12')) ?? 12,
        if (v['reason'] != null) 'reason': v['reason'],
      });
      toast('Cererea a ajuns la organizație.', success: true);
    })) { await reload(); }
  }

  Future<void> _askRoleChange(BuildContext context, _Map c, Future<void> Function() reload) async {
    final depts = await _list(c['org_id'] != null, '/api/departments/public/${c['org_id']}', 'departments');
    if (!context.mounted) return;
    final curRole = str(c['role_name'], 'Voluntar General');
    final isStd = _roleChoices.any((o) => o.$1 != 'custom' && o.$1 == curRole);
    final initRole = isStd ? curRole : 'custom';
    final deptOptions = [for (final d in depts) if (str(d['name']).isNotEmpty) (str(d['name']), str(d['name']))];
    if (await regForm(context, title: 'Cere alt rol sau alt departament', done: null, submit: 'Trimite cererea', fields: [
      RegField('role', 'Rolul dorit', type: RegType.select, required: true, initial: initRole, options: _roleChoices),
      RegField('custom_role', 'Scrie rolul', required: true, max: 150, initial: isStd ? null : curRole, visible: (v) => v['role'] == 'custom'),
      RegField('department_name', 'Departamentul dorit', type: RegType.select, initial: str(c['department_name']), options: deptOptions, visible: (v) => !_wholeOrgRoles.contains(str(v['role']))),
      const RegField('reason', 'De ce (opțional)', type: RegType.multiline, max: 1000),
    ], onSubmit: (v) async {
      final role = v['role'] == 'custom' ? str(v['custom_role']) : str(v['role']);
      final dept = _wholeOrgRoles.contains(str(v['role'])) ? '' : str(v['department_name']);
      await regApi.post<dynamic>('/api/registry/me/contracts/${c['id']}/change-requests', {
        'kind': 'role_change',
        if (role.isNotEmpty) 'role_name': role,
        if (dept.isNotEmpty) 'department_name': dept,
        if (v['reason'] != null) 'reason': v['reason'],
      });
      toast('Cererea a ajuns la organizație.', success: true);
    })) { await reload(); }
  }

  Widget? _opened(BuildContext context, List<_Map> contracts, List<_Map> docs, List<_Map> attestations, List<_Map> changes, Future<void> Function() reload) {
    void back() => setState(() => _open = null);
    final item = _open!;
    if (item.kind == 'contract') {
      final c = contracts.where((c) => toInt(c['id']) == item.id).firstOrNull;
      if (c == null) return null;
      final status = str(c['status']);
      final done = const ['active', 'suspended', 'terminated'].contains(status);
      final inForce = status == 'active' || status == 'suspended';
      final asked = changes.where((r) => toInt(r['contract_id']) == toInt(c['id'])).toList();
      bool openKind(String kind) => asked.any((r) => r['kind'] == kind && r['status'] == 'requested');
      final shownRequests = <_Map>[];
      for (var i = 0; i < asked.length; i++) {
        final r = asked[i];
        if (r['status'] == 'requested' || asked.indexWhere((y) => y['kind'] == r['kind'] && y['status'] != 'requested') == i) shownRequests.add(r);
      }
      final amendments = asList(c['amendments']).where((m) => m['status'] != 'draft').toList();
      final file = truthy(c['has_signed_copy']) ? 'signed-copy' : truthy(c['has_signing_packet']) ? 'signing-packet' : null;
      return RegCol(gap: 12, [
        DossierDocCard(
          title: _contractName(c), onBack: back, status: _status(status, contractStatusLabels),
          sub: _join([str(c['org_name']), str(c['role_name']), str(c['department_name']), _period(c), signMethodLabels[c['volunteer_sign_method']]]),
          notes: [
            if (str(c['return_reason']).isNotEmpty) PaNote('Întors: ${c['return_reason']}', tone: PaNoteTone.amber),
            if (status == 'awaiting_org') Text('Ai semnat. Contractul așteaptă acum semnătura organizației.', style: PaType.hint),
            if (inForce) for (final r in shownRequests) PaNote(_changeLine(r), tone: r['status'] == 'rejected' ? PaNoteTone.amber : PaNoteTone.blue),
            if (done && c['certificate_requested_at'] != null) const Align(alignment: Alignment.centerLeft, child: PaStatus('Certificat cerut', tone: PaStTone.warn)),
          ],
          actions: [
            if (status == 'awaiting_volunteer') RegAction('Citește și semnează', () => _sign(context, c, reload), kind: PaBtnKind.blue),
            if (file != null) RegAction('Descarcă', () => openPrivateFile(context, '/api/registry/contracts/${c['id']}/$file', 'contract-${c['register_number'] ?? c['id']}'), icon: 'eye')
            else RegAction('Vezi contractul', () async => showPaSheet<void>(context, title: 'Contract', builder: (_) => ContractDocument(contract: c)), icon: 'eye'),
            if (done && c['certificate_requested_at'] == null) RegAction('Cere certificatul', () async { await regApi.post<dynamic>('/api/registry/me/contracts/${c['id']}/certificate-request'); toast('Am trimis cererea.', success: true); await reload(); }),
            if (inForce && c['end_date'] != null && !openKind('extension')) RegAction('Cere prelungirea', () => _askExtension(context, c, reload)),
            if (inForce && !openKind('role_change')) RegAction('Cere alt rol', () => _askRoleChange(context, c, reload)),
            if (inForce) RegAction('Renunț la contract', () async {
              final reason = await askReason(context, 'Renunț la contract', label: 'Motivul (contractul încetează după un preaviz de 15 zile)', submit: 'Încetează', danger: true);
              if (reason != null) { await regApi.post<dynamic>('/api/registry/me/contracts/${c['id']}/terminate', {'reason': reason}); await reload(); }
            }, kind: PaBtnKind.red),
          ],
        ),
        if (amendments.isNotEmpty) Text('Acte adiționale', style: PaType.text(14, weight: FontWeight.w600)),
        for (final m in amendments) MyAmendment(amendment: m, settings: _settingsOf(c['org_id']), onChanged: reload),
        if (_contractFile(c) != null) RegPdfView(key: ValueKey(_contractFile(c)), path: _contractFile(c)!, name: 'contract-${c['register_number'] ?? c['id']}'),
      ]);
    }
    if (item.kind == 'document') {
      final d = docs.where((d) => toInt(d['id']) == item.id).firstOrNull;
      if (d == null) return null;
      return RegCol(gap: 12, [
        Align(alignment: Alignment.centerLeft, child: PaButton('Înapoi la documente', icon: 'back', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: back)),
        DocumentCard(document: d, onChanged: reload),
        // Read once it is theirs to read: a document signed by hand only after the signed copy is back.
        if (!const ['pending', 'failed'].contains(d['status']) && (d['manual_signature'] != true || d['signed_at'] != null))
          RegPdfView(key: ValueKey('doc-${d['id']}-${d['signed_at']}'), path: '/api/registry/documents/${d['id']}/file', name: 'document-${d['id']}'),
      ]);
    }
    final r = attestations.where((r) => toInt(r['id']) == item.id).firstOrNull;
    if (r == null) return null;
    return DossierDocCard(
      title: 'Adeverință · ${r['type'] == 'member' ? 'De membru' : 'De voluntar'}', onBack: back, status: _status(r['status'], requestStatusLabels),
      sub: _join([str(r['org_name']), str(r['purpose']), if (truthy(r['include_hours'])) 'Include orele confirmate', fmtDay(r['created_at'])]),
      notes: [
        if (str(r['reason']).isNotEmpty) PaNote(str(r['reason']), tone: PaNoteTone.amber),
        if (r['status'] == 'requested') Text('Cererea a ajuns la organizație. Când e emisă, adeverința apare aici.', style: PaType.hint),
      ],
      actions: [if (r['document_id'] != null) RegAction('Descarcă', () => openPrivateFile(context, '/api/registry/documents/${r['document_id']}/file', 'adeverinta-${r['id']}'))],
    );
  }
}


/// MyDossier.tsx MemberActivity: Implicare · Taskuri · Ore · Ședințe, the level first.
class _MemberActivity extends StatefulWidget {
  const _MemberActivity({super.key, required this.access});
  final RegAccess access;
  @override
  State<_MemberActivity> createState() => _MemberActivityState();
}

class _MemberActivityState extends State<_MemberActivity> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => RegCol(gap: 24, [
        PaSegmented(items: const ['Implicare', 'Taskuri', 'Ore', 'Ședințe'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
        DirectionalSwitcher(index: _tab, child: switch (_tab) {
          0 => MyScore(access: widget.access),
          1 => TaskList(access: widget.access, scope: 'mine'),
          2 => HoursList(access: widget.access, scope: 'mine'),
          _ => Meetings(access: widget.access),
        }),
      ]);
}
