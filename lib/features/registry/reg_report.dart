import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../student/form_kit.dart' show UiDatePicker;
import 'reg_kit.dart';
import 'reg_pdf.dart';
import '../../core/format.dart';

// OrgReportPanel.tsx: the organization's official activity report with register number and live PDF preview.

const _platformLaunch = '2026-10-01';

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

(String, String) _presetRange(String preset) {
  final n = bucharest(DateTime.now());
  final y = n.year, m = n.month - 1;
  late DateTime from, to;
  if (preset == 'month') {
    from = DateTime.utc(y, m, 1);
    to = DateTime.utc(y, m + 1, 0);
  } else if (preset == 'quarter') {
    final q = m ~/ 3;
    from = DateTime.utc(y, (q - 1) * 3 + 1, 1);
    to = DateTime.utc(y, q * 3 + 1, 0);
  } else {
    from = DateTime.utc(y - 1, 1, 1);
    to = DateTime.utc(y - 1, 12, 31);
  }
  final start = _iso(from).compareTo(_platformLaunch) < 0 ? _platformLaunch : _iso(from);
  return (start, _iso(to).compareTo(start) < 0 ? start : _iso(to));
}

/// Opens the fullscreen organization activity report composer; resolves true when issued.
Future<bool> openOrgReportSheet(BuildContext context, RegAccess access) async =>
    await Navigator.of(context, rootNavigator: true).push<bool>(
      MaterialPageRoute<bool>(fullscreenDialog: true, builder: (_) => _OrgReportScreen(access: access)),
    ) == true;

class _OrgReportScreen extends StatefulWidget {
  const _OrgReportScreen({required this.access});
  final RegAccess access;
  @override
  State<_OrgReportScreen> createState() => _OrgReportScreenState();
}

class _OrgReportScreenState extends State<_OrgReportScreen> {
  final _key = newClientKey();
  late final String _today = todayIso();
  String _preset = 'custom';
  late String _from = _platformLaunch, _to = _today;
  final _purpose = TextEditingController();
  final _results = TextEditingController();
  final _resources = TextEditingController();
  bool _dirty = false;
  bool _showPreview = false;
  Map<String, dynamic>? _data;
  Object? _error;
  bool _loading = true;
  int _req = 0;
  Timer? _debounce;
  late Map<String, dynamic> _previewDraft = _buildDraft();

  Map<String, dynamic> _buildDraft() => {
        'period_start': _from,
        'period_end': _to,
        'purpose': _purpose.text,
        'results': _results.text,
        'resources': _resources.text,
      };

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _purpose.dispose();
    _results.dispose();
    _resources.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final req = ++_req;
    setState(() { _loading = true; _error = null; });
    try {
      final d = asMap(await regApi.get(regPath(widget.access.orgId, 'org-report/data'), {'from': _from, 'to': _to}));
      if (mounted && req == _req) {
        setState(() {
          _data = d;
          _loading = false;
          _previewDraft = _buildDraft();
        });
      }
    } catch (e) {
      if (mounted && req == _req) setState(() { _error = e; _loading = false; });
    }
  }

  void _schedulePreview() {
    _dirty = true;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), () {
      if (mounted) setState(() => _previewDraft = _buildDraft());
    });
  }

  void _pickPreset(String p) {
    setState(() => _preset = p);
    if (p != 'custom') {
      final (f, t) = _presetRange(p);
      setState(() { _from = f; _to = t; });
      _loadData();
    }
  }

  Future<void> _close() async {
    if (_dirty) {
      final leave = await confirmSheet(
        context,
        title: 'Renunți la modificări?',
        message: 'Ai modificări nesalvate. Renunți la ele?',
        confirm: 'Renunță',
        danger: true,
      );
      if (!leave || !mounted) return;
    }
    Navigator.of(context).pop(false);
  }

  Future<void> _issue() async {
    final missing = _data == null ? const ['legal'] : ((_data!['missing'] as List?) ?? const []);
    if (missing.isNotEmpty) {
      toast('Completează datele juridice în Voluntari → Date înainte de a emite raportul.', error: true);
      return;
    }
    final issued = await askDocumentNumber(
      context,
      widget.access,
      kind: 'org_report',
      title: 'Raportul de activitate al organizației',
      submit: 'Emite raportul',
      onSubmit: (number) async {
        final body = <String, dynamic>{
          'period_start': _from,
          'period_end': _to,
          'idempotency_key': _key,
          'number': ?number,
          if (_purpose.text.trim().isNotEmpty) 'purpose': _purpose.text.trim(),
          if (_results.text.trim().isNotEmpty) 'results': _results.text.trim(),
          if (_resources.text.trim().isNotEmpty) 'resources': _resources.text.trim(),
        };
        await regApi.post<dynamic>(regPath(widget.access.orgId, 'org-report'), body);
      },
    );
    if (issued && mounted) {
      _dirty = false;
      toast('Raportul a fost emis. Îl găsești în listă.', success: true);
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = asMap(_data?['totals']);
    final missing = ((_data?['missing'] as List?) ?? const []).cast<Object?>();
    final canIssue = !_loading && _data != null && missing.isEmpty;
    final wide = MediaQuery.sizeOf(context).width >= 900;

    final formColumn = RegCol(gap: 14, [
      PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 12, [
        Text('Perioada', style: PaType.h3),
        () {
          const presets = [
            ('month', 'Luna trecută'),
            ('quarter', 'Trimestrul trecut'),
            ('year', 'Anul trecut'),
            ('custom', 'Altă perioadă'),
          ];
          return SlidingGroup(
            index: presets.indexWhere((p) => p.$1 == _preset),
            count: presets.length,
            indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
            tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
            builder: (_, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < presets.length; i++)
                tab(i, Semantics(
                  selected: _preset == presets[i].$1,
                  child: PaPressable(
                    onTap: () => _pickPreset(presets[i].$1),
                    scale: 0.96,
                    semanticLabel: presets[i].$2,
                    child: Container(
                      height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                      child: Text(presets[i].$2, style: PaType.text(14, weight: FontWeight.w600, color: _preset == presets[i].$1 ? Colors.white : Pa.b800, height: 1)),
                    ),
                  ),
                )),
            ]),
          );
        }(),
        ExpandableSection(
          open: _preset == 'custom',
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: RegCol(gap: 6, [
              Text('De la', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
              UiDatePicker(
                value: _from,
                required: true,
                onChanged: (v) {
                  if (v.isEmpty || v.compareTo(_platformLaunch) < 0 || v.compareTo(_to) > 0) return;
                  setState(() => _from = v);
                  _loadData();
                },
              ),
            ])),
            const SizedBox(width: 10),
            Expanded(child: RegCol(gap: 6, [
              Text('Până la', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
              UiDatePicker(
                value: _to,
                required: true,
                onChanged: (v) {
                  if (v.isEmpty || v.compareTo(_from) < 0 || v.compareTo(_today) > 0) return;
                  setState(() => _to = v);
                  _loadData();
                },
              ),
            ])),
          ]),
        ),
        if (_error != null)
          PaError(message: regError(_error!, 'Datele nu au putut fi încărcate.'), onRetry: _loadData)
        else if (_loading && _data == null)
          const PaSkeleton(height: 80)
        else if (_data != null)
          RegCol(gap: 6, [
            Text('Se completează singur din CVISOR', style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink)),
            AnimatedNumberText('${toInt(totals['events'])} evenimente, ${toInt(totals['attended'])} prezențe confirmate, ${toInt(totals['unique_attendees'])} participanți unici', style: PaType.sub),
            AnimatedNumberText(
              '${toInt(totals['volunteers_active'])} voluntari activi, ${toInt(totals['volunteers_new'])} noi${toInt(totals['hours_minutes']) > 0 ? ' · ${fmtMinutes(totals['hours_minutes'])} confirmate în registru, de la ${toInt(totals['hours_people'])} voluntari' : ''}',
              style: PaType.sub,
            ),
            Text('Raportul acoperă ${fmtDay(_data!['period_start'])} – ${fmtDay(_data!['period_end'])}.', style: PaType.hint),
            if (missing.isNotEmpty)
              const PaNote('Completează datele juridice (denumire, CIF, sediu, reprezentant legal) în Voluntari → Date înainte de a emite raportul.', tone: PaNoteTone.amber),
          ]),
      ])),
      PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 12, [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Ce scrieți voi', style: PaType.h3),
          const SizedBox(height: 4),
          Text('Doar ce completați apare pe document; o secțiune lăsată goală nu se tipărește.', style: PaType.hint),
        ]),
        PaTextField(
          label: 'Scopul și obiectivele',
          hint: 'Ce v-ați propus în perioada aceasta',
          controller: _purpose,
          maxLines: 4,
          maxLength: 5000,
          onChanged: (_) => _schedulePreview(),
        ),
        PaTextField(
          label: 'Rezultate',
          hint: 'Ce s-a schimbat datorită activităților',
          controller: _results,
          maxLines: 4,
          maxLength: 5000,
          onChanged: (_) => _schedulePreview(),
        ),
        PaTextField(
          label: 'Resurse utilizate',
          hint: 'Săli, materiale, parteneri, fonduri',
          controller: _resources,
          maxLines: 4,
          maxLength: 5000,
          onChanged: (_) => _schedulePreview(),
        ),
      ])),
      if (!wide) ...[
        PaButton(
          _showPreview ? 'Ascunde previzualizarea PDF' : 'Previzualizare, cu antetul',
          icon: 'eye',
          trailing: MorphChevron(open: _showPreview, child: const PaIcon('down', size: 16, color: Pa.b700)),
          kind: PaBtnKind.soft,
          block: true,
          onTap: () => setState(() {
            _previewDraft = _buildDraft();
            _showPreview = !_showPreview;
          }),
        ),
        ExpandableSection(
          open: _showPreview,
          child: _showPreview
              ? RegPdfView(
                  key: ValueKey('org-report-preview-${_previewDraft.hashCode}'),
                  path: regPath(widget.access.orgId, 'org-report/preview'),
                  name: 'raport-activitate',
                  draft: _previewDraft,
                )
              : const SizedBox.shrink(),
        ),
      ],
    ]);

    return Scaffold(
      backgroundColor: Pa.ground,
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: PaCard(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              textColor: Pa.ink,
              child: Row(children: [
                PaIconButton('back', label: 'Renunță', small: true, flat: true, onTap: _close),
                const SizedBox(width: 10),
                Expanded(child: Text('Raportul de activitate al organizației', maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.title.copyWith(color: Pa.ink))),
                const SizedBox(width: 8),
                PaButton('Emite raportul', size: PaBtnSize.sm, onTap: canIssue ? _issue : null),
              ]),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 1160 : 640),
                    child: wide
                        ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Expanded(flex: 5, child: formColumn),
                            const SizedBox(width: 20),
                            Expanded(
                              flex: 6,
                              child: PaCard(
                                pad: true,
                                child: RegCol(gap: 10, [
                                  Text('Previzualizare, cu antetul', style: PaType.h3),
                                  RegPdfView(
                                    path: regPath(widget.access.orgId, 'org-report/preview'),
                                    name: 'raport-activitate',
                                    draft: _previewDraft,
                                  ),
                                ]),
                              ),
                            ),
                          ])
                        : formColumn,
                  ),
                ),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}
