import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../common/organization_editors.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle, paLabeled;

import '../../core/api/api.dart';
import '../../core/exports/files.dart';
import '../../core/exports/markup.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/select_field.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../student/contract_docs.dart';
import '../student/more_kit.dart' show volunteerContractsEnabled;
import 'org_b_admin.dart' show OrgBRegisterScreen;
import '../../core/ui/motion.dart';

const _base = '/api/volunteer-contracts';
String _day(Object? value) => str(value).split('T').first;
String _name(Map<String, dynamic> c) => str(
  asMap(c['volunteer_identity'])['legal_name'],
  str(c['student_name'], str(c['student_email'], 'Voluntar')),
);
List<Map<String, dynamic>> registeredContracts(
  List<Map<String, dynamic>> rows,
) => rows.where((c) => toInt(c['register_number']) > 0).toList()
  ..sort(
    (a, b) =>
        toInt(a['register_number']).compareTo(toInt(b['register_number'])),
  );
List<List<Object?>> registerCsvRows(List<Map<String, dynamic>> contracts) => [
  [
    'Nr.',
    'Data înregistrării',
    'Voluntar',
    'Email',
    'Rol',
    'Departament',
    'Început',
    'Sfârșit',
    'Situație',
    'Încetare',
    'Certificate',
  ],
  for (final c in registeredContracts(contracts))
    [
      c['register_number'],
      docDay(c['registered_at']),
      _name(c),
      c['student_email'],
      c['role_name'],
      c['department_name'],
      docDay(c['start_date']),
      docDay(c['end_date']),
      statusLabels[c['status']],
      docDay(c['terminated_at']),
      asList(c['certificate_list'])
          .map((v) => 'nr. ${v['number']} / ${docDay(v['issued_at'])}')
          .join('; '),
    ],
];
PdfExport registerPdf(
  Map<String, dynamic> legal,
  List<Map<String, dynamic>> contracts,
) {
  const title = 'Registrul de evidență a voluntarilor';
  final rows = registeredContracts(contracts);
  final source =
      '<h1>$title</h1><p>${exportText(legal['legal_name'] ?? legal['name'])} · CUI ${exportText(legal['fiscal_code'])}</p>${exportTable(['Nr.', 'Înregistrare', 'Voluntar', 'Rol / departament', 'Perioada', 'Situație', 'Certificate'], [
        for (final c in rows) [
            c['register_number'],
            docDay(c['registered_at']),
            _name(c),
            [c['role_name'], c['department_name']].where((v) => str(v).isNotEmpty).join(' / '),
            '${docDay(c['start_date'])} – ${c['terminated_at'] != null
                ? docDay(c['terminated_at'])
                : c['end_date'] != null
                ? docDay(c['end_date'])
                : 'nedeterminat'}',
            '${statusLabels[c['status']] ?? c['status']}${c['termination_type'] != null ? ' (${endLabels[c['termination_type']]})' : ''}',
            asList(c['certificate_list']).map((v) => 'nr. ${v['number']} / ${docDay(v['issued_at'])}').join('\n'),
          ],
      ])}${rows.isEmpty ? '<p>Niciun contract înregistrat.</p>' : ''}';
  return PdfExport(
    title: title,
    filename: 'registru-voluntari.pdf',
    build: () => htmlPdf(source, title: title),
  );
}

class OrganizationRegisterScreen extends StatefulWidget {
  const OrganizationRegisterScreen({super.key});
  @override
  State<OrganizationRegisterScreen> createState() => _RegisterState();
}

class _RegisterState extends State<OrganizationRegisterScreen> {
  late final _undo = UndoableDelete<int>()
    ..addListener(() {
      if (mounted) setState(() {});
    });
  Map<String, dynamic> _legal = {};
  List<Map<String, dynamic>> _contracts = [], _volunteers = [];
  bool _loading = true, _acting = false;
  String? _error;
  String _query = '', _filter = 'all';
  @override
  void initState() {
    super.initState();
    if (volunteerContractsEnabled) _load();
  }

  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await Future.wait([
        api.get('$_base/org/legal'),
        api.get('$_base/org/register'),
        api.get('/api/volunteers/org'),
      ]);
      if (mounted) {
        setState(() {
          _legal = asMap(data[0]);
          _contracts = asList(asMap(data[1])['contracts']);
          _volunteers = asList(asMap(data[2])['volunteers']);
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ApiError
              ? e.message
              : 'Registrul nu a putut fi încărcat.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _action(Future<void> Function() action) async {
    if (_acting) return;
    setState(() => _acting = true);
    try {
      await action();
    } catch (e) {
      toast(e is ApiError ? e.message : '$e', error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _editLegal() async {
    final d = ProviderScope.containerOf(context).read(dictProvider);
    await editLegalProfile(context, d);
    if (mounted) {
      await _load();
    }
  }

  Future<bool> _confirm(String title, String description) => confirmSheet(
    context,
    title: title,
    message: description,
    confirm: 'Confirmă',
  );
  List<Map<String, dynamic>> get _candidates {
    final open = _contracts
        .where((c) => c['status'] != 'terminated')
        .map((c) => toInt(c['student_id']))
        .toSet();
    return _volunteers
        .where(
          (v) =>
              ['active', 'invited', 'pending'].contains(v['status']) &&
              !open.contains(toInt(v['student_id'])),
        )
        .toList();
  }

  Future<void> _form(String mode, {Map<String, dynamic>? contract}) async {
    final volunteers = mode == 'paper'
        ? _volunteers
        : mode == 'bulk'
        ? _candidates.where((v) => v['status'] == 'active').toList()
        : _candidates;
    final saved = await showPaSheet<bool>(
      context,
      title: switch (mode) {
        'paper' => 'Contract semnat pe hârtie',
        'bulk' => 'Contracte pentru mai mulți voluntari',
        'certificate' => 'Certificat de voluntariat',
        'terminate' => 'Încetarea contractului',
        _ => contract == null ? 'Contract nou' : 'Editează ciorna',
      },
      builder: (ctx) => _ContractForm(
        mode: mode,
        contract: contract,
        volunteers: volunteers,
        legal: _legal,
      ),
    );
    if (saved == true && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!volunteerContractsEnabled) return const OrgBRegisterScreen();
    final statuses = ['all', ...statusLabels.keys];
    final visible = _undo.visible(
      _contracts.where(
        (c) =>
            (_filter == 'all' || c['status'] == _filter) &&
            '${_name(c)} ${c['student_email']} ${c['register_number']}'
                .toLowerCase()
                .contains(_query.toLowerCase()),
      ),
      (c) => toInt(c['id']),
    );
    return PaPage(
      onRefresh: _load,
      children: [
        Row(
          children: [
            const PaBack(href: '/organization/students', label: 'Voluntari'),
            const SizedBox(width: 12),
            Expanded(child: Text('Registru', style: PaType.stitle)),
            if (_acting)
              const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
          ],
        ),
        if (_loading)
          const PaSkeleton(height: 180)
        else if (_error != null)
          PaCard(
            pad: true,
            child: Column(
              children: [
                Text(_error!),
                PaButton('Reîncearcă', onTap: _load),
              ],
            ),
          )
        else ...[
          if (!truthy(_legal['complete']))
            PaCard(
              pad: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Completează datele legale înainte să semnezi și să trimiți contracte.',
                  ),
                  PaButton(
                    'Date legale',
                    kind: PaBtnKind.soft,
                    onTap: _editLegal,
                  ),
                ],
              ),
            ),
          if (_contracts.any((c) => c['certificate_requested_at'] != null))
            PaCard(
              pad: true,
              child: AnimatedNumberText(
                '${_contracts.where((c) => c['certificate_requested_at'] != null).length} cereri de certificat așteaptă eliberarea.',
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              PaButton(
                'Contract nou',
                onTap: _acting || _candidates.isEmpty
                    ? null
                    : () => _form('draft'),
              ),
              PaButton(
                'Mai mulți voluntari',
                kind: PaBtnKind.soft,
                onTap:
                    _acting || !_candidates.any((v) => v['status'] == 'active')
                    ? null
                    : () => _form('bulk'),
              ),
              PaButton(
                'Importă de pe hârtie',
                kind: PaBtnKind.soft,
                onTap: _acting || _volunteers.isEmpty
                    ? null
                    : () => _form('paper'),
              ),
              PaButton(
                'Registru PDF',
                kind: PaBtnKind.soft,
                onTap: _acting
                    ? null
                    : () => _action(
                        () => previewPdf(
                          context,
                          registerPdf(_legal, _contracts),
                        ),
                      ),
              ),
              PaButton(
                'Export CSV / Excel',
                kind: PaBtnKind.soft,
                onTap: _acting
                    ? null
                    : () => _action(
                        () => saveCsv(
                          registerCsvRows(_contracts),
                          'registru-voluntari.csv',
                        ),
                      ),
              ),
            ],
          ),
          TextField(
            style: paFieldStyle,
            decoration: paFieldDecoration(hint: 'Caută voluntar sau număr'),
            onChanged: (v) => setState(() => _query = v),
          ),
          SlidingGroup(
            index: statuses.indexOf(_filter),
            count: statuses.length,
            indicator: BoxDecoration(
              gradient: Pa.chipGradient,
              borderRadius: BorderRadius.circular(999),
            ),
            tabBackground: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Pa.b100),
            ),
            builder: (_, tab) => Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (var i = 0; i < statuses.length; i++)
                  tab(
                    i,
                    Semantics(
                      selected: _filter == statuses[i],
                      child: PaPressable(
                        onTap: () => setState(() => _filter = statuses[i]),
                        scale: 0.96,
                        semanticLabel: statuses[i] == 'all'
                            ? 'Toate'
                            : statusLabels[statuses[i]]!,
                        child: Container(
                          height: 40,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          alignment: Alignment.center,
                          child: Text(
                            statuses[i] == 'all'
                                ? 'Toate'
                                : statusLabels[statuses[i]]!,
                            style: PaType.text(
                              14,
                              weight: FontWeight.w600,
                              color: _filter == statuses[i]
                                  ? Colors.white
                                  : Pa.b800,
                              height: 1,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (visible.isEmpty)
            const PaCard(
              pad: true,
              child: Text('Niciun contract la filtrele alese.'),
            )
          else
            AnimatedReorderList<Map<String, dynamic>>(
              items: visible,
              keyOf: (c) => toInt(c['id']),
              spacing: 12,
              itemBuilder: (_, c) => PaCard(
                pad: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${c['register_number'] != null ? 'Nr. ${c['register_number']} · ' : ''}${_name(c)}',
                      style: PaType.title,
                    ),
                    Text(statusLabels[c['status']] ?? str(c['status'])),
                    Text(
                      '${str(c['role_name'], 'Voluntar')} · ${docDay(c['start_date'])} – ${docDay(c['terminated_at'] ?? c['end_date'])}',
                    ),
                    if (c['certificate_requested_at'] != null)
                      const Text('Certificat solicitat'),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        PaButton(
                          'Contract PDF',
                          kind: PaBtnKind.soft,
                          size: PaBtnSize.sm,
                          onTap: _acting
                              ? null
                              : () => _action(() async {
                                  final data = asMap(
                                    await api.get('$_base/${c['id']}'),
                                  );
                                  if (context.mounted) {
                                    await previewPdf(
                                      context,
                                      contractPdf(data),
                                    );
                                  }
                                }),
                        ),
                        if (c['status'] == 'draft') ...[
                          PaButton(
                            'Editează',
                            kind: PaBtnKind.soft,
                            size: PaBtnSize.sm,
                            onTap: _acting
                                ? null
                                : () => _form('draft', contract: c),
                          ),
                          PaButton(
                            'Semnează și trimite',
                            kind: PaBtnKind.soft,
                            size: PaBtnSize.sm,
                            onTap: _acting || !truthy(_legal['complete'])
                                ? null
                                : () => _action(() async {
                                    if (await _confirm(
                                      'Semnezi și trimiți contractul?',
                                      'Primește număr în registru și nu mai poate fi modificat.',
                                    )) {
                                      await api.post(
                                        '$_base/org/${c['id']}/send',
                                        {},
                                      );
                                      await _load();
                                    }
                                  }),
                          ),
                          PaButton(
                            'Șterge',
                            kind: PaBtnKind.red,
                            size: PaBtnSize.sm,
                            onTap: _acting
                                ? null
                                : () => _undo.remove(
                                    context,
                                    toInt(c['id']),
                                    message: 'Ciorna a fost ștearsă.',
                                    commit: () async {
                                      await api.delete('$_base/org/${c['id']}');
                                      if (mounted) await _load();
                                    },
                                    onError: (e) => toast(
                                      e is ApiError ? e.message : '$e',
                                      error: true,
                                    ),
                                  ),
                          ),
                        ],
                        if (['active', 'terminated'].contains(c['status']) &&
                            (c['volunteer_signed_at'] != null ||
                                c['source'] == 'paper'))
                          PaButton(
                            'Certificat de voluntariat',
                            kind: PaBtnKind.soft,
                            size: PaBtnSize.sm,
                            onTap: _acting
                                ? null
                                : () => _form('certificate', contract: c),
                          ),
                        if ([
                          'active',
                          'awaiting_volunteer',
                        ].contains(c['status']))
                          PaButton(
                            'Încetează',
                            kind: PaBtnKind.soft,
                            size: PaBtnSize.sm,
                            onTap: _acting
                                ? null
                                : () => _form('terminate', contract: c),
                          ),
                        for (final cert in asList(c['certificate_list']))
                          PaButton(
                            'Certificat nr. ${cert['number']}',
                            kind: PaBtnKind.soft,
                            size: PaBtnSize.sm,
                            onTap: _acting
                                ? null
                                : () => _action(() async {
                                    final data = asMap(
                                      await api.get(
                                        '$_base/certificates/${cert['id']}',
                                      ),
                                    );
                                    if (context.mounted) {
                                      await previewPdf(
                                        context,
                                        certificatePdf(data),
                                      );
                                    }
                                  }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    );
  }
}

typedef _Field = ({String key, String label, int min, int max, int lines});
const _draftFields = <_Field>[
  (
    key: 'activities',
    label: 'Activitățile convenite',
    min: 10,
    max: 5000,
    lines: 3,
  ),
  (key: 'schedule', label: 'Timpul activității', min: 3, max: 500, lines: 1),
  (key: 'role_name', label: 'Rol', min: 0, max: 150, lines: 1),
  (key: 'department_name', label: 'Departament', min: 0, max: 150, lines: 1),
  (key: 'coordinator_name', label: 'Coordonator', min: 0, max: 150, lines: 1),
  (
    key: 'requirements',
    label: 'Cerințe profesionale și de sănătate',
    min: 0,
    max: 2000,
    lines: 2,
  ),
  (
    key: 'rights_obligations',
    label: 'Drepturile și obligațiile',
    min: 20,
    max: 10000,
    lines: 5,
  ),
  (key: 'protection', label: 'Fișa de protecție', min: 20, max: 5000, lines: 4),
];
const _certificateFields = <_Field>[
  (
    key: 'activities',
    label: 'Activitățile desfășurate',
    min: 5,
    max: 8000,
    lines: 3,
  ),
  (
    key: 'responsibilities',
    label: 'Responsabilitățile asumate',
    min: 0,
    max: 3000,
    lines: 2,
  ),
  (key: 'skills', label: 'Competențele dobândite', min: 0, max: 3000, lines: 3),
  (key: 'coordinator_name', label: 'Coordonator', min: 0, max: 150, lines: 1),
];

class _ContractForm extends StatefulWidget {
  const _ContractForm({
    required this.mode,
    required this.volunteers,
    required this.legal,
    this.contract,
  });
  final String mode;
  final List<Map<String, dynamic>> volunteers;
  final Map<String, dynamic> legal;
  final Map<String, dynamic>? contract;
  @override
  State<_ContractForm> createState() => _ContractFormState();
}

class _ContractFormState extends State<_ContractForm> {
  final _form = GlobalKey<FormState>();
  final _controllers = <String, TextEditingController>{};
  final _selected = <int>{};
  bool _busy = false, _loading = true, _send = false;
  String? _loadError;
  int? _student;
  String _endType = 'agreement';
  String get _mode => widget.mode;
  String get _today => DateTime.now().toIso8601String().substring(0, 10);
  num? get _enteredHours =>
      num.tryParse(_c('hours').text.trim().replaceAll(',', '.'));
  TextEditingController _c(String name) =>
      _controllers.putIfAbsent(name, () => TextEditingController());
  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final data = Map<String, dynamic>.from(widget.contract ?? {});
      if (_mode == 'certificate') {
        data.addAll(
          asMap(await api.get('$_base/org/${data['id']}/certificate-preview')),
        );
      }
      if (_mode == 'draft' && widget.contract == null) {
        data.addAll(asMap(await api.get('$_base/org/defaults')));
      }
      if (!mounted) return;
      data['start_date'] ??= _today;
      data['coordinator_name'] ??= widget.legal['volunteer_coordinator'];
      for (final entry in data.entries) {
        _c(entry.key).text =
            entry.key.endsWith('_date') ||
                ['period_start', 'period_end'].contains(entry.key)
            ? _day(entry.value)
            : str(entry.value);
      }
      if (_mode == 'paper') _c('register_number').text = '';
      if (_mode == 'bulk') {
        _selected.addAll(
          widget.volunteers.take(200).map((v) => toInt(v['student_id'])),
        );
      }
      if (widget.contract == null &&
          ['draft', 'paper'].contains(_mode) &&
          widget.volunteers.length == 1) {
        _selectStudent(toInt(widget.volunteers.first['student_id']));
      }
      setState(() {
        _loadError = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadError = e is ApiError
              ? e.message
              : 'Formularul nu a putut fi încărcat.';
          _loading = false;
        });
      }
    }
  }

  void _selectStudent(int? value) {
    _student = value;
    final v = widget.volunteers
        .where((v) => toInt(v['student_id']) == value)
        .firstOrNull;
    if (v != null) {
      _c('role_name').text = str(v['org_role']);
      _c('department_name').text = str(v['department_name']);
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<_Field> get _fields => switch (_mode) {
    'certificate' => _certificateFields,
    'terminate' => [
      (
        key: 'reason',
        label: 'Motivul încetării',
        min: _endType == 'denunciation' ? 5 : 0,
        max: 1000,
        lines: 3,
      ),
    ],
    'paper' => [
      (
        key: 'volunteer_legal_name',
        label: 'Numele din contract',
        min: 0,
        max: 150,
        lines: 1,
      ),
      ..._draftFields
          .where(
            (f) => ![
              'rights_obligations',
              'requirements',
              'protection',
            ].contains(f.key),
          )
          .map(
            (f) => f.key == 'activities'
                ? (
                    key: f.key,
                    label: f.label,
                    min: 3,
                    max: f.max,
                    lines: f.lines,
                  )
                : f.key == 'schedule'
                ? (
                    key: f.key,
                    label: f.label,
                    min: 0,
                    max: f.max,
                    lines: f.lines,
                  )
                : f,
          ),
      (key: 'paper_note', label: 'Mențiuni', min: 0, max: 500, lines: 2),
      (
        key: 'termination_reason',
        label: 'Motivul încetării (contract vechi)',
        min: 0,
        max: 1000,
        lines: 2,
      ),
    ],
    'bulk' =>
      _draftFields
          .where(
            (f) => ![
              'role_name',
              'department_name',
              'rights_obligations',
              'protection',
            ].contains(f.key),
          )
          .toList(),
    _ => _draftFields,
  };
  Widget _date(String name, String label, {bool required = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: paLabeled(
      label,
      required: required,
      TextFormField(
        key: ValueKey(name),
        controller: _c(name),
        readOnly: true,
        style: paFieldStyle,
        decoration: paFieldDecoration().copyWith(
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!required && _c(name).text.isNotEmpty)
                PaLinkButton(
                  'Șterge data',
                  onTap: _busy
                      ? null
                      : () => setState(() => _c(name).clear()),
                ),
              PaIconButton(
                'calendar',
                flat: true,
                small: true,
                iconSize: 18,
                color: Pa.b700,
                label: 'Alege data',
                onTap: _busy
                    ? null
                    : () async {
                        final value = await showDatePicker(
                          context: context,
                          initialDate:
                              DateTime.tryParse(_c(name).text) ??
                              DateTime.now(),
                          firstDate: DateTime(1900),
                          lastDate: DateTime(2200),
                        );
                        if (value != null && mounted) {
                          setState(
                            () => _c(name).text = value
                                .toIso8601String()
                                .substring(0, 10),
                          );
                        }
                      },
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
        validator: (v) => required && (v ?? '').isEmpty ? 'Alege data' : null,
      ),
    ),
  );
  Future<void> _save() async {
    if (_busy || !(_form.currentState?.validate() ?? false)) return;
    if (['paper', 'draft'].contains(_mode) &&
        widget.contract == null &&
        _student == null) {
      toast('Alege voluntarul.', error: true);
      return;
    }
    if (_mode == 'bulk' && (_selected.isEmpty || _selected.length > 200)) {
      toast('Alege între 1 și 200 de voluntari.', error: true);
      return;
    }
    final start = _c(_mode == 'certificate' ? 'period_start' : 'start_date')
        .text;
    final end = _c(_mode == 'certificate' ? 'period_end' : 'end_date').text;
    if (end.isNotEmpty && start.isNotEmpty && end.compareTo(start) < 0) {
      toast('Sfârșitul nu poate fi înaintea începutului.', error: true);
      return;
    }
    if (_mode == 'terminate' &&
        _endType != 'denunciation' &&
        _c('ends_on').text.isNotEmpty &&
        _c('ends_on').text.compareTo(_day(widget.contract?['start_date'])) <
            0) {
      toast(
        'Încetarea nu poate fi înaintea începerii contractului.',
        error: true,
      );
      return;
    }
    setState(() => _busy = true);
    try {
      final body = <String, dynamic>{
        for (final field in _fields) field.key: _c(field.key).text.trim(),
      };
      dynamic result;
      if (_mode == 'terminate') {
        body['type'] = _endType;
        body['ends_on'] = _endType == 'denunciation'
            ? null
            : (_c('ends_on').text.isEmpty ? null : _c('ends_on').text);
        result = await api.post(
          '$_base/org/${widget.contract!['id']}/terminate',
          body,
        );
      } else if (_mode == 'certificate') {
        body.addAll({
          'period_start': start,
          'period_end': end,
          'hours': _enteredHours!,
        });
        result = await api.post(
          '$_base/org/${widget.contract!['id']}/certificates',
          body,
        );
      } else {
        body.addAll({
          'start_date': start,
          'end_date': end.isEmpty ? null : end,
        });
        if (_mode == 'bulk') {
          body.addAll({'student_ids': _selected.toList(), 'send': _send});
          result = await api.post('$_base/org/bulk', body);
          final r = asMap(result);
          toast(
            '${asList(r['created']).length} create · ${toInt(r['sent'])} trimise · ${asList(r['skipped']).length} sărite',
            success: true,
          );
        } else if (_mode == 'paper') {
          body.addAll({
            'student_id': _student,
            'register_number': int.parse(_c('register_number').text),
            'registered_on': _c('registered_on').text.isEmpty
                ? null
                : _c('registered_on').text,
            'terminated_at': _c('terminated_at').text.isEmpty
                ? null
                : _c('terminated_at').text,
            'termination_type': _c('terminated_at').text.isEmpty
                ? null
                : _endType,
          });
          result = await api.post('$_base/org/paper', body);
        } else if (widget.contract != null) {
          result = await api.patch(
            '$_base/org/${widget.contract!['id']}',
            body,
          );
        } else {
          body['student_id'] = _student;
          result = await api.post('$_base/org', body);
        }
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
      toast('Modificările au fost salvate.', success: true);
      if (_mode == 'certificate') await printCertificate(asMap(result));
    } catch (e) {
      toast(e is ApiError ? e.message : '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const PaSkeleton(height: 180);
    if (_loadError != null) {
      return Column(
        children: [
          Text(_loadError!),
          PaButton(
            'Reîncearcă',
            onTap: () {
              setState(() => _loading = true);
              _initialize();
            },
          ),
        ],
      );
    }
    return PopScope(
      canPop: !_busy,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.contract != null)
              Text(_name(widget.contract!), style: PaType.title),
            if (['draft', 'paper'].contains(_mode) && widget.contract == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: paLabeled(
                  'Voluntar',
                  required: true,
                  PaSelectField(
                    initialValue: _student?.toString(),
                    title: 'Voluntar',
                    decoration: paFieldDecoration(),
                    style: paFieldStyle,
                    options: [
                      for (final v in widget.volunteers)
                        ('${toInt(v['student_id'])}', _name(v)),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) => setState(
                            () => _selectStudent(
                              v == null ? null : int.tryParse(v),
                            ),
                          ),
                    validator: (v) =>
                        v == null || v.isEmpty ? 'Alege voluntarul' : null,
                  ),
                ),
              ),
            if (_mode == 'bulk') ...[
              AnimatedNumberText('${_selected.length} selectați (maximum 200)'),
              PaButton(
                'Selectează / deselectează tot',
                kind: PaBtnKind.soft,
                size: PaBtnSize.sm,
                onTap: _busy
                    ? null
                    : () => setState(() {
                        if (_selected.isNotEmpty) {
                          _selected.clear();
                        } else {
                          _selected.addAll(
                            widget.volunteers
                                .take(200)
                                .map((v) => toInt(v['student_id'])),
                          );
                        }
                      }),
              ),
              for (final v in widget.volunteers)
                PressScale(child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: Pa.b600,
                  checkboxShape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(6),
                  ),
                  side: const BorderSide(color: Pa.b200, width: 1.5),
                  title: Text(_name(v), style: paFieldStyle),
                  value: _selected.contains(toInt(v['student_id'])),
                  onChanged: _busy
                      ? null
                      : (on) => setState(() {
                          final id = toInt(v['student_id']);
                          if (on == true && _selected.length < 200) {
                            _selected.add(id);
                          } else {
                            _selected.remove(id);
                          }
                        }),
                )),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Semnează și trimite imediat',
                            style: PaType.text(
                              14,
                              weight: FontWeight.w600,
                              color: Pa.ink,
                            ),
                          ),
                          Text(
                            'Contractele primesc numere în registru și nu mai pot fi editate.',
                            style: PaType.text(
                              13,
                              color: Pa.muted,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    PaSwitch(
                      value: _send,
                      label: 'Semnează și trimite imediat',
                      onChanged: _busy || !truthy(widget.legal['complete'])
                          ? null
                          : (v) => setState(() => _send = v),
                    ),
                  ],
                ),
              ),
            ],
            if (_mode == 'paper') ...[
              const Text(
                'Originalul semnat rămâne la organizație. Păstrează numărul și data din registrul vechi.',
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: paLabeled(
                  'Număr în registru',
                  required: true,
                  TextFormField(
                    controller: _c('register_number'),
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.next,
                    style: paFieldStyle,
                    decoration: paFieldDecoration(),
                    validator: (v) {
                      final n = int.tryParse(v ?? '');
                      return n == null || n < 1 || n > 1000000
                          ? 'Număr între 1 și 1000000'
                          : null;
                    },
                  ),
                ),
              ),
              _date('registered_on', 'Data înregistrării'),
            ],
            if (_mode == 'terminate' || _mode == 'paper')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: paLabeled(
                  'Motiv legal',
                  PaSelectField(
                    initialValue: _endType,
                    title: 'Motiv legal',
                    style: paFieldStyle,
                    options: [
                      for (final e in endLabels.entries) (e.key, e.value),
                    ],
                    onChanged: _busy
                        ? null
                        : (v) {
                            if (v != null) setState(() => _endType = v);
                          },
                    decoration: paFieldDecoration(),
                  ),
                ),
              ),
            if (_mode == 'terminate') ...[
              ExpandableSection(
                open: _endType == 'denunciation',
                child: const Text(
                  'Denunțarea este motivată în scris. Preavizul de 15 zile este calculat de server.',
                ),
              ),
              ExpandableSection(
                open: _endType != 'denunciation',
                child: _date('ends_on', 'Data încetării (gol = azi)'),
              ),
            ] else ...[
              _date(
                _mode == 'certificate' ? 'period_start' : 'start_date',
                'Data de început',
                required: true,
              ),
              _date(
                _mode == 'certificate' ? 'period_end' : 'end_date',
                'Data de sfârșit',
                required: _mode == 'certificate',
              ),
            ],
            if (_mode == 'paper')
              _date('terminated_at', 'Data încetării (opțional)'),
            if (_mode == 'certificate')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: paLabeled(
                  'Ore de voluntariat',
                  required: true,
                  TextFormField(
                    controller: _c('hours'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    style: paFieldStyle,
                    decoration: paFieldDecoration(),
                    validator: (v) {
                      final n = _enteredHours;
                      return n == null || !n.isFinite || n < 0 || n > 100000
                          ? 'Ore între 0 și 100000'
                          : null;
                    },
                  ),
                ),
              ),
            for (final field in _fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: paLabeled(
                  field.label,
                  required: field.min > 0,
                  TextFormField(
                    key: ValueKey(field.key),
                    controller: _c(field.key),
                    enabled: !_busy,
                    maxLines: field.lines,
                    maxLength: field.max,
                    textInputAction: field.lines > 1 ? null : field == _fields.last ? TextInputAction.done : TextInputAction.next,
                    onFieldSubmitted: field.lines == 1 && field == _fields.last ? (_) { if (!_busy) _save(); } : null,
                    style: paFieldStyle,
                    decoration: paFieldDecoration(counter: field.lines > 1),
                    validator: (v) => (v ?? '').trim().length < field.min
                        ? 'Minimum ${field.min} caractere'
                        : null,
                  ),
                ),
              ),
            const SizedBox(height: 12),
            PaButton(
              switch (_mode) {
                'certificate' => 'Eliberează certificatul',
                'terminate' => 'Încetează contractul',
                'paper' => 'Înregistrează contractul',
                'bulk' => _send ? 'Semnează și trimite' : 'Creează ciorne',
                _ => 'Salvează ciorna',
              },
              busy: _busy,
              onTap: _busy ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
