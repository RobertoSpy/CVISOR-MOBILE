import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import 'admin_home.dart' show refreshSignals;
import 'ak_kit.dart';
import '../../core/ui/motion.dart';

// app/(admin)/admin/leadership/[id]/page.tsx: a season's results before they count —
// frozen podiums, organizations championship (probes and places), and per-side approval.

const _kindLabels = {
  'physical': 'Probă fizică',
  'knowledge': 'Cunoștințe',
  'creative': 'Creativitate',
  'other': 'Altă probă',
};
const _kindOrder = ['physical', 'knowledge', 'creative', 'other'];
const _rankColors = [Pa.a700, Pa.muted, Color(0xFF92400E)];

String _day(Object? v) => roDate(v, 'd MMM y');

String _fmtScore(Object? v) {
  final n = toDouble(v);
  return n == n.roundToDouble() ? '${n.round()}' : '$n';
}

class AdminSeasonReviewScreen extends ConsumerStatefulWidget {
  const AdminSeasonReviewScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<AdminSeasonReviewScreen> createState() => _AdminSeasonReviewScreenState();
}

class _AdminSeasonReviewScreenState extends ConsumerState<AdminSeasonReviewScreen> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  Map<String, dynamic>? _data;
  String _error = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    _load();
  }

  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }

  void _removeProbe(int seasonId, Map<String, dynamic> probe) => _undo.remove(
        context,
        probe['id'] as Object,
        message: 'Proba a fost ștearsă.',
        onError: (e) => toast(errMsg(e, 'Nu am putut șterge proba.'), error: true),
        commit: () async {
          await api.delete('/api/admin/season-review/$seasonId/probes/${toInt(probe['id'])}');
          if (mounted) await _load();
        },
      );

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = asMap(await api.get('/api/admin/season-review/${widget.id}'));
      if (mounted) setState(() => _data = r);
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca sezonul.'));
    }
  }

  void _openAddProbe(int seasonId) => showAkSheet(
        context,
        builder: (_) => _ProbeSheet(seasonId: seasonId, onSaved: _load),
      );

  void _openApprove(int seasonId, String side, bool championship) => showAkSheet(
        context,
        builder: (_) => _ApproveSheet(seasonId: seasonId, side: side, championship: championship, onDone: _load),
      );

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_error.isNotEmpty) {
      return AkPage(onRefresh: _load, children: [
        const AkHead(title: 'Sezon', back: AkBack(href: '/admin/leadership', label: 'Înapoi la sezoane')),
        AkLoadFailed(message: _error, onRetry: _load),
      ]);
    }
    if (data == null) {
      return const AkPage(children: [AkSkeletons(count: 3, height: 140)]);
    }

    final season = asMap(data['season']);
    final seasonId = toInt(season['id']);
    final closed = truthy(season['closed']);
    final studentsPublished = truthy(season['students_published']);
    final orgsPublished = truthy(season['orgs_published']);
    final students = asList(data['students']);
    final organizations = asList(data['organizations']);
    final championship = data['championship'] is Map ? asMap(data['championship']) : null;
    final rules = asMap(data['rules']);
    final placePoints = (rules['place_points'] as List? ?? const []).map((e) => '$e').join(', ');
    final platformWeight = toInt(rules['platform_weight'], 30);
    final participation = toInt(rules['participation']);

    final probes = championship != null ? asList(championship['probes']) : const <Map<String, dynamic>>[];
    final results = championship != null ? asList(championship['results']) : const <Map<String, dynamic>>[];
    final eligible = championship != null ? asList(championship['eligible']) : const <Map<String, dynamic>>[];
    final standings = championship != null ? asList(championship['standings']) : const <Map<String, dynamic>>[];
    final champFinal = championship != null && truthy(championship['final']);
    final orgsReady = championship == null || standings.isNotEmpty;

    final studentSec = AkSec(children: [
      _SideHead(
        title: 'Studenți',
        published: studentsPublished,
        closed: closed,
        onApprove: () => _openApprove(seasonId, 'student', false),
      ),
      _Podium(
        rows: students,
        empty: closed ? 'Niciun student în clasamentul final.' : 'Clasamentul final apare la încheierea sezonului.',
      ),
    ]);

    final orgSec = AkSec(children: [
      _SideHead(
        title: championship != null ? 'Organizații · campionat' : 'Organizații',
        published: orgsPublished,
        closed: closed,
        ready: orgsReady,
        onApprove: () => _openApprove(seasonId, 'organization', championship != null),
      ),
      if (championship != null) ...[
        Text(
          'Intră organizațiile de la nivelul ${toInt(championship['min_level'])} în sus (${eligible.length}). Scor final = $platformWeight% platformă + ${100 - platformWeight}% probe. Locurile la o probă dau $placePoints puncte, apoi $participation pentru participare, înmulțite cu ponderea probei.',
          style: akHint,
        ),
        _Standings(rows: standings, isFinal: champFinal),
      ] else
        _Podium(
          rows: organizations,
          empty: closed ? 'Nicio organizație în clasamentul final.' : 'Clasamentul final apare la încheierea sezonului.',
        ),
    ]);

    final wide = MediaQuery.sizeOf(context).width >= 768;

    return AkPage(onRefresh: _load, children: [
      AkHead(
        title: str(season['name']),
        back: const AkBack(href: '/admin/leadership', label: 'Înapoi la sezoane'),
      ),
      Text(
        '${_day(season['start_date'])} – ${_day(season['end_date'])} · ${closed ? 'încheiat: clasamentul final e înghețat' : 'în desfășurare'}',
        style: akSub,
      ),
      if (closed && (!studentsPublished || !orgsPublished))
        const AkNote(text: 'Nimic nu se premiază și nimic nu apare public până nu aprobi. Aprobi separat studenții și organizațiile.'),
      if (wide)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: studentSec),
          const SizedBox(width: 16),
          Expanded(child: orgSec),
        ])
      else ...[
        studentSec,
        orgSec,
      ],
      if (championship != null)
        AkSec(children: [
          Row(children: [
            Expanded(child: AnimatedNumberText('Probe (${_undo.visible(probes, (p) => p['id'] as Object).length})', style: akKicker)),
            if (!orgsPublished)
              AkButton('Probă', small: true, icon: 'AddLine', onTap: () => _openAddProbe(seasonId)),
          ]),
          if (_undo.visible(probes, (p) => p['id'] as Object).isEmpty)
            const AkEmpty('Adaugă probele campionatului (fizice, de cunoștințe…), apoi locurile fiecărei organizații.')
          else
            AnimatedReorderList<Map<String, dynamic>>(
              items: _undo.visible(probes, (p) => p['id'] as Object),
              keyOf: (p) => '${p['id']}',
              spacing: 12,
              itemBuilder: (context, probe) => _ProbeCard(
                key: ValueKey(probe['id']),
                seasonId: seasonId,
                probe: probe,
                eligible: eligible,
                locked: orgsPublished,
                results: results.where((r) => toInt(r['probe_id']) == toInt(probe['id'])).toList(),
                onChanged: _load,
                onRemove: () => _removeProbe(seasonId, probe),
              ),
            ),
        ]),
    ]);
  }
}

class _SideHead extends StatelessWidget {
  const _SideHead({required this.title, required this.published, required this.closed, this.ready = true, required this.onApprove});
  final String title;
  final bool published, closed, ready;
  final VoidCallback onApprove;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Text(title, style: akKicker)),
        const SizedBox(width: 8),
        if (published)
          const AkTag('Aprobat', kind: AkTagKind.ok)
        else if (closed)
          AkButton('Aprobă', small: true, icon: 'CheckLine', enabled: ready, onTap: onApprove)
        else
          const AkTag('În desfășurare', kind: AkTagKind.plain),
      ]);
}

class _Podium extends StatelessWidget {
  const _Podium({required this.rows, required this.empty});
  final List<Map<String, dynamic>> rows;
  final String empty;
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return AkEmpty(empty);
    return AkList(children: [
      for (final row in rows)
        AkRow(
          leading: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 28,
              child: Text(
                '${toInt(row['rank_position'])}',
                style: akDisp(
                  22,
                  color: toInt(row['rank_position']) >= 1 && toInt(row['rank_position']) <= 3
                      ? _rankColors[toInt(row['rank_position']) - 1]
                      : Pa.soft,
                ),
              ),
            ),
            const SizedBox(width: 12),
            AkAvatar(name: str(row['name'])),
          ]),
          title: str(row['name']),
          bold: true,
          clipTitle: true,
          trailing: AnimatedNumberText('${_fmtScore(row['score'])} p', style: akDisp(20, color: Pa.b700)),
        ),
    ]);
  }
}

class _Standings extends StatelessWidget {
  const _Standings({required this.rows, required this.isFinal});
  final List<Map<String, dynamic>> rows;
  final bool isFinal;
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) return const AkEmpty('Clasamentul campionatului apare după rezultatele primei probe.');
    return AkCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const AkSep(),
          AkRow(
            leading: SizedBox(
              width: 28,
              child: Text(
                '${toInt(rows[i]['rank_position'])}',
                style: akDisp(
                  22,
                  color: toInt(rows[i]['rank_position']) >= 1 && toInt(rows[i]['rank_position']) <= 3
                      ? _rankColors[toInt(rows[i]['rank_position']) - 1]
                      : Pa.soft,
                ),
              ),
            ),
            title: str(rows[i]['name']),
            bold: true,
            clipTitle: true,
            sub: 'platformă ${_fmtScore(rows[i]['platform_score'])} · probe ${_fmtScore(rows[i]['probes_score'])}',
            trailing: AnimatedNumberText(_fmtScore(rows[i]['final_score']), style: akDisp(20, color: Pa.b700)),
          ),
        ],
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            isFinal ? 'Clasament final aprobat.' : 'Previzualizare: se recalculează la fiecare rezultat introdus.',
            style: akHint,
          ),
        ),
      ]),
    );
  }
}

class _ProbeCard extends StatefulWidget {
  const _ProbeCard({
    super.key,
    required this.seasonId,
    required this.probe,
    required this.eligible,
    required this.results,
    required this.locked,
    required this.onChanged,
    required this.onRemove,
  });
  final int seasonId;
  final Map<String, dynamic> probe;
  final List<Map<String, dynamic>> eligible;
  final List<Map<String, dynamic>> results;
  final bool locked;
  final VoidCallback onChanged, onRemove;
  @override
  State<_ProbeCard> createState() => _ProbeCardState();
}

class _ProbeCardState extends State<_ProbeCard> {
  final Map<int, TextEditingController> _controllers = {};
  String _savedSignature = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _syncFromProps();
  }

  @override
  void didUpdateWidget(_ProbeCard old) {
    super.didUpdateWidget(old);
    _syncFromProps();
  }

  void _syncFromProps() {
    final map = {for (final r in widget.results) toInt(r['org_id']): '${toInt(r['place'])}'};
    final sig = (map.entries.toList()..sort((a, b) => a.key.compareTo(b.key))).map((e) => '${e.key}:${e.value}').join(',');
    if (sig == _savedSignature && _controllers.isNotEmpty) return;
    _savedSignature = sig;
    for (final org in widget.eligible) {
      final oid = toInt(org['org_id']);
      final next = map[oid] ?? '';
      final c = _controllers.putIfAbsent(oid, () => TextEditingController(text: next));
      if (c.text != next) c.text = next;
    }
  }

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get _base => '/api/admin/season-review/${widget.seasonId}/probes/${toInt(widget.probe['id'])}';

  Future<void> _save() async {
    final list = <Map<String, int>>[];
    for (final org in widget.eligible) {
      final oid = toInt(org['org_id']);
      final raw = (_controllers[oid]?.text ?? '').trim();
      if (raw.isEmpty) continue;
      final place = int.tryParse(raw);
      if (place == null || place < 1) {
        toast('Locul e un număr întreg, de la 1.', error: true);
        return;
      }
      list.add({'org_id': oid, 'place': place});
    }
    setState(() => _busy = true);
    try {
      await api.put('$_base/results', {'results': list});
      toast('Rezultatele probei au fost salvate.', success: true);
      widget.onChanged();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut salva rezultatele.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.probe;
    final weight = toInt(p['weight'], 1);
    final meta = [
      _kindLabels[str(p['kind'])] ?? str(p['kind']),
      if (str(p['held_on']).isNotEmpty) _day(p['held_on']),
      if (weight > 1) 'pondere ×$weight',
    ].join(' · ');

    return AkCard(
      padding: const EdgeInsets.all(14),
      child: Gap(gap: 10, children: [
        Row(children: [
          const AkIco('TrophyLine', tone: AkTone.am),
          const SizedBox(width: 8),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(p['name']), style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink, height: 1.4)),
              Text(meta, style: akSub),
            ]),
          ),
          if (!widget.locked)
            AkIconButton('DeleteBin6Line', label: 'Șterge ${str(p['name'])}', enabled: !_busy, onTap: widget.onRemove),
        ]),
        if (widget.eligible.isEmpty)
          Text('Nicio organizație nu are încă nivelul minim.', style: akHint)
        else
          Gap(gap: 6, children: [
            for (final org in widget.eligible)
              Row(children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(children: [
                      TextSpan(text: str(org['name']), style: PaType.text(14, color: Pa.ink)),
                      TextSpan(text: ' · nivel ${toInt(org['level'])}', style: akHint),
                    ]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 84,
                  child: AkInput(
                    controller: _controllers.putIfAbsent(toInt(org['org_id']), () => TextEditingController()),
                    keyboard: TextInputType.number,
                    hint: 'loc',
                    semanticLabel: 'Locul ${str(org['name'])}',
                    enabled: !widget.locked,
                  ),
                ),
              ]),
            Text('Lasă gol pentru cine n-a participat. Locurile egale se pot repeta.', style: akHint),
            if (!widget.locked)
              Align(
                alignment: Alignment.centerLeft,
                child: AkButton(_busy ? 'Se salvează…' : 'Salvează locurile', small: true, kind: AkBtnKind.soft, enabled: !_busy, onTap: _save),
              ),
          ]),
      ]),
    );
  }
}

class _ProbeSheet extends StatefulWidget {
  const _ProbeSheet({required this.seasonId, required this.onSaved});
  final int seasonId;
  final VoidCallback onSaved;
  @override
  State<_ProbeSheet> createState() => _ProbeSheetState();
}

class _ProbeSheetState extends State<_ProbeSheet> {
  final _name = TextEditingController();
  String _kind = 'physical';
  String _heldOn = '';
  int _weight = 1;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) {
      toast('Scrie numele probei.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await api.post('/api/admin/season-review/${widget.seasonId}/probes', {
        'name': _name.text.trim(),
        'kind': _kind,
        'weight': _weight,
        if (_heldOn.isNotEmpty) 'held_on': _heldOn,
      });
      toast('Proba a fost adăugată.', success: true);
      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut adăuga proba.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: 'Probă nouă',
        footer: [AkButton(_busy ? 'Se salvează…' : 'Adaugă', enabled: !_busy, onTap: _save)],
        children: [
          AkField(label: 'Numele probei', child: AkInput(controller: _name, maxLength: 120)),
          Row(children: [
            Expanded(
              child: AkField(
                label: 'Tipul',
                child: AkSelect(
                  title: 'Tipul',
                  value: _kind,
                  options: [for (final k in _kindOrder) (k, _kindLabels[k]!, false)],
                  onChanged: (v) => setState(() => _kind = v),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AkField(
                label: 'Pondere',
                child: AkSelect(
                  title: 'Pondere',
                  value: '$_weight',
                  options: [for (final w in [1, 2, 3, 4, 5]) ('$w', w == 1 ? '×1 (normală)' : '×$w', false)],
                  onChanged: (v) => setState(() => _weight = int.parse(v)),
                ),
              ),
            ),
          ]),
          AkField(
            label: 'Data (opțional)',
            child: AkDateField(title: 'Data (opțional)', value: _heldOn, onChanged: (v) => setState(() => _heldOn = v)),
          ),
        ],
      );
}

class _ApproveSheet extends StatefulWidget {
  const _ApproveSheet({required this.seasonId, required this.side, required this.championship, required this.onDone});
  final int seasonId;
  final String side;
  final bool championship;
  final VoidCallback onDone;
  @override
  State<_ApproveSheet> createState() => _ApproveSheetState();
}

class _ApproveSheetState extends State<_ApproveSheet> {
  bool _busy = false;

  Future<void> _approve() async {
    setState(() => _busy = true);
    try {
      await api.post('/api/admin/season-review/${widget.seasonId}/publish', {'role': widget.side});
      toast('Rezultatele au fost aprobate. Câștigătorii primesc premiile.', success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut aproba rezultatele.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final who = widget.side == 'student'
        ? 'primii 3 studenți'
        : widget.championship
            ? 'primele 3 organizații din campionat'
            : 'primele 3 organizații';
    return AkSheet(
      title: 'Aprobi rezultatele?',
      footer: [
        AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(context).pop()),
        AkButton(_busy ? 'Se aprobă…' : 'Aprobă și premiază', enabled: !_busy, onTap: _approve),
      ],
      children: [
        Text(
          'Pentru $who: insigna de loc, creditele de premiu, notificarea și emailul. Clasamentul sezonului apare public după ce aprobi ambele părți. Nu se poate anula.',
          style: akSub,
        ),
        if (widget.championship)
          const AkNote(text: 'După aprobare, probele și locurile nu se mai pot schimba.'),
      ],
    );
  }
}
