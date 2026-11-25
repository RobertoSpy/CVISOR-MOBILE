import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/overlays.dart';
import '../../core/exports/files.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';
import 'report_export.dart';
import '../student/event_card.dart' show opportunityTypeLabel;
import '../student/student_common.dart' show levelProgress, levelPoints;
import 'org_b_common.dart';
import '../../core/format.dart';
import '../faculty/faculty_ui.dart' show fmtNum;

// app/(organization)/organization: sezon, raport and registru-voluntari.

Widget _backTitle(BuildContext context, Dict d, String title, {Widget? trailing}) => Row(children: [
      PaBack(href: '/organization/profile', label: d.t('common.back')),
      const SizedBox(width: 12),
      Expanded(child: Text(title, style: PaType.stitle)),
      ?trailing,
    ]);

// ── /organization/sezon ────────────────────────────────────────────────────

const _seasonTints = [Pa.e700, Pa.b600, Pa.b800, Pa.b500, Pa.b900];

class OrgBSeasonScreen extends ConsumerWidget {
  const OrgBSeasonScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.season';
    final me = '${ref.watch(sessionProvider).user?.id ?? ''}';
    final points = toInt(asMap(ref.watch(swr(orgBPointsKey)).value)['points']);
    final badges = ((asMap(ref.watch(swr(orgBBadgesKey)).value)['badges'] as List?) ?? const []).map((e) => '$e').toList();
    final board = asMap(ref.watch(swr(key('/api/organizations/leaderboard'))).value);
    final pv = ref.watch(swr(key('/api/organizations/stats/progress-share')));
    final progress = pv.hasValue ? asMap(pv.value) : null;
    final reward = asMap(ref.watch(swr(key('/api/organizations/season-reward'))).value);
    final level = levelProgress(points, badges);
    final rows = asList(board['organizations']);
    final meRow = board['me'] is Map ? asMap(board['me']) : null;
    final top = rows.firstOrNull;
    double score(Map<String, dynamic>? r) => r == null ? double.nan : toDouble(r['current_score'], double.nan);
    final gap = top != null && '${top['user_id']}' != me && score(meRow).isFinite ? (score(top) - score(meRow)).clamp(0, double.infinity) : null;
    final season = asMap(progress?['season']);
    final end = DateTime.tryParse(str(season['endDate']));
    final daysLeft = end == null ? null : (end.difference(DateTime.now()).inMinutes / 1440).ceil().clamp(0, 1 << 30);
    String fmt(num n) => (n * 10).round() % 10 == 0 ? '${n.round()}' : n.toStringAsFixed(1).replaceAll('.', ',');
    final dir = str(progress?['trendDirection']);
    final pct = toDouble(progress?['trendPercent']).round().abs();
    final trend = progress == null ? null : dir == 'up' ? d.t('$c.trendUp', {'n': pct}) : dir == 'down' ? d.t('$c.trendDown', {'n': pct}) : d.t('$c.trendFlat');
    final flag = [str(season['displayName']), if (daysLeft != null) d.t('$c.endsIn', {'n': daysLeft})].where((x) => x.isNotEmpty).join(' · ');
    Widget stat(String v, String l, Color color) => Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: PaType.num(PaType.disp(26, height: 1, color: color, tracking: -.02))),
          const SizedBox(height: 2),
          Text(l, style: PaType.text(12, weight: FontWeight.w500, color: Pa.muted)),
        ]));
    Widget vsep() => Container(width: 1, height: 44, margin: const EdgeInsets.symmetric(horizontal: 12), color: Pa.line);
    Widget lb(Map<String, dynamic> r, int i) {
      final mine = '${r['user_id']}' == me;
      return Container(
        constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), color: mine ? Pa.b50 : null,
        child: Row(children: [
          SizedBox(width: 24, child: Text('${i + 1}', style: PaType.num(PaType.disp(20, height: 1, color: i < 3 ? Pa.b700 : Pa.soft, tracking: -.02)))),
          const SizedBox(width: 12),
          OrgBAv(name: str(r['display_name'], '?'), size: 40, fontSize: 14, color: _seasonTints[i % _seasonTints.length]),
          const SizedBox(width: 12),
          Expanded(child: Text('${str(r['display_name'])}${mine ? ' · ${d.t('$c.you')}' : ''}', maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.title.copyWith(color: Pa.ink))),
          Text(fmt(score(r).isNaN ? 0 : score(r)), style: PaType.num(PaType.text(14, weight: FontWeight.w700, color: Pa.b800))),
        ]),
      );
    }
    return PaPage(onRefresh: () async => revalidateWhere(ref, (k) => k.startsWith('/api/organizations/')), children: [
      _backTitle(context, d, d.t('$c.title')),
      PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(height: 96, decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(160), colors: [Pa.b100, Pa.b300])),
            child: Stack(children: [if (flag.isNotEmpty) Positioned(left: 12, top: 12, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
              child: Text(flag, style: PaType.text(12, weight: FontWeight.w700, color: Pa.b800))))])),
        Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), child: Row(children: [
          stat(progress?['rankPosition'] != null ? '#${progress!['rankPosition']}' : '–', d.t('$c.place'), Pa.b700),
          vsep(),
          stat(d.t('$c.level', {'n': level.level}), level.next != null ? d.t('$c.toNext', {'n': level.remaining, 'level': level.level + 1}) : '${levelPoints.length}/${levelPoints.length}', Pa.ink),
          vsep(),
          stat('${points < 0 ? 0 : points}', d.t('$c.credits'), Pa.e700),
        ])),
      ])),
      orgBStack([
        Text(d.t('$c.board'), style: PaType.h3),
        if (rows.isEmpty) Text(d.t('$c.noBoard'), style: PaType.sub)
        else OrgBList(children: [
          for (var i = 0; i < rows.length; i++) lb(rows[i], i),
          if (meRow != null && !rows.any((r) => '${r['user_id']}' == me)) Container(
            constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), color: Pa.b50,
            child: Row(children: [
              SizedBox(width: 24, child: Text(str(meRow['rank_position']), style: PaType.num(PaType.disp(20, height: 1, tracking: -.02)))),
              const SizedBox(width: 12),
              Expanded(child: Text(d.t('$c.you'), style: PaType.title.copyWith(color: Pa.ink))),
              Text(fmt(score(meRow).isNaN ? 0 : score(meRow)), style: PaType.num(PaType.text(15, weight: FontWeight.w700, color: Pa.ink))),
            ]),
          ),
        ]),
        if (gap != null) Text(d.t('$c.gap', {'n': fmt(gap)}), style: PaType.sub)
        else if (top != null && '${top['user_id']}' == me) Text(d.t('$c.leading'), style: PaType.sub),
      ]),
      if (progress != null) PaCard(pad: true, child: orgBStack(gap: 14, [
        Row(children: [
          Expanded(child: Text(d.t('$c.last30'), style: PaType.h3)),
          if (trend != null) PaStatus(trend, tone: dir == 'up' ? PaStTone.ok : dir == 'down' ? PaStTone.warn : PaStTone.info),
        ]),
        PaKpis(items: [('${toInt(progress['posts30d'])}', d.t('$c.events')), ('${toInt(progress['applications30d'])}', d.t('$c.applications')), ('${toInt(progress['shares30d'])}', d.t('$c.shares'))]),
        if (progress['topPercent'] != null && toDouble(progress['topPercent']) < 100)
          Text(d.t('$c.top', {'n': toDouble(progress['topPercent']).round().clamp(1, 100)}), style: PaType.sub),
        PaButton(d.t('$c.share'), icon: 'share', onTap: () {
          final text = d.t('$c.shareText', {'name': str(progress['displayName']), 'rank': progress['rankPosition'] ?? '–'});
          SharePlus.instance.share(ShareParams(text: '$text ${Env.siteBase}/organizatii/$me'));
        }),
      ])),
      if (truthy(reward['hasReward']) && reward['reward'] is Map) PaCard(child: OrgBRow(
        leading: const PaIco('trophy', tone: PaIcoTone.em), title: d.t('$c.reward'), titleWeight: FontWeight.w700, subEllipsis: false,
        sub: d.t('$c.rewardText', {'season': asMap(reward['reward'])['seasonName'], 'rank': asMap(reward['reward'])['rank']}),
      )),
      PaCard(pad: true, child: orgBStack([
        Text(d.t('$c.how'), style: PaType.h3),
        for (final f in (d.node('$c.factors') as List? ?? const [])) Row(children: [
          Expanded(child: Text('${(f as List)[0]}', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink))),
          PaStatus('${f[1]}'),
        ]),
        Text(d.t('$c.howHint'), style: PaType.hint),
      ])),
      PaCard(pad: true, child: orgBStack(gap: 6, [
        Text(d.t('$c.points'), style: PaType.h3),
        Text(d.t('$c.pointsText'), style: PaType.sub.copyWith(fontSize: 14, height: 1.5)),
      ])),
    ]);
  }
}

// ── /organization/raport ───────────────────────────────────────────────────

const _launch = '2026-10-01';
String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

(String, String) _preset(String p) {
  final n = DateTime.now().toUtc();
  final y = n.year, m = n.month - 1;
  late DateTime from, to;
  if (p == 'month') { from = DateTime.utc(y, m, 1); to = DateTime.utc(y, m + 1, 0); }
  else if (p == 'quarter') { final q = m ~/ 3; from = DateTime.utc(y, (q - 1) * 3 + 1, 1); to = DateTime.utc(y, q * 3 + 1, 0); }
  else { from = DateTime.utc(y - 1, 1, 1); to = DateTime.utc(y - 1, 12, 31); }
  final start = _iso(from).compareTo(_launch) < 0 ? _launch : _iso(from);
  return (start, _iso(to).compareTo(start) < 0 ? start : _iso(to));
}

class OrgBReportScreen extends ConsumerStatefulWidget {
  const OrgBReportScreen({super.key});
  @override
  ConsumerState<OrgBReportScreen> createState() => _OrgBReportState();
}

class _OrgBReportState extends ConsumerState<OrgBReportScreen> {
  PdfExport? _document;
  String? _documentLocale;
  bool _exporting = false;
  String _presetId = 'custom';
  late (String, String) _range = (_launch, _iso(DateTime.now()));
  late (String, String) _custom = _range;
  Map<String, dynamic>? _report;
  String _status = 'loading';
  int _request = 0;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final request = ++_request;
    setState(() => _status = 'loading');
    try {
      final r = asMap(await api.get('/api/organizations/report', {'from': _range.$1, 'to': _range.$2}));
      if (mounted && request == _request) setState(() { _report = r; _document = null; _status = 'ready'; });
    } catch (_) {
      if (mounted && request == _request) setState(() => _status = 'error');
    }
  }

  void _pick(String id) {
    setState(() => _presetId = id);
    if (id != 'custom') { final v = _preset(id); setState(() { _range = v; _custom = v; }); _load(); }
  }

  Future<void> _exportCsv(Dict d) async {
    final r = _report;
    if (r == null) return;
    const col = 'orgReport.col';
    final rows = [
      [d.t('$col.event'), d.t('$col.date'), d.t('$col.type'), d.t('$col.views'), d.t('$col.shares'), d.t('$col.applications'), d.t('$col.accepted'), d.t('$col.attended')],
      for (final e in asList(r['events'])) [e['title'], orgBDate(e['day'], 'dd.MM.y', d.locale), opportunityTypeLabel(d, e['type']?.toString()), e['views'], e['shares'], e['applications'], e['accepted'], e['attended']],
    ];
    final period = asMap(r['period']);
    try { await saveCsv(rows, 'raport-cvisor-${period['from']}-${period['to']}.csv', delimiter: ';'); }
    catch (e) { toast('$e', error: true); }
  }

  Future<void> _exportPdf() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final document = _document;
      if (document != null) await previewPdf(context, document);
    } catch (e) { toast('$e', error: true); }
    finally { if (mounted) setState(() => _exporting = false); }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const r = 'orgReport', c = 'orgApp.report';
    final rep = _report;
    if (rep != null && (_document == null || _documentLocale != d.locale)) {
      _document = organizationReportPdf(rep, d); _documentLocale = d.locale;
    }

    return Stack(children: [
      PaPage(children: [
        _backTitle(context, d, d.t('$r.title')),
        orgBStack([
        PaSegmented(items: [for (final id in ['month', 'quarter', 'year', 'custom']) d.t('$c.$id')], index: ['month', 'quarter', 'year', 'custom'].indexOf(_presetId),
            onChanged: (i) => _pick(['month', 'quarter', 'year', 'custom'][i])),
        if (_presetId == 'custom') Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: OrgBField(label: d.t('$r.from'), child: OrgBDateField(value: _custom.$1, title: d.t('$r.from'), min: _launch, max: _custom.$2, required: true, onChanged: (v) => setState(() => _custom = (v, _custom.$2))))),
            const SizedBox(width: 10),
            Expanded(child: OrgBField(label: d.t('$r.to'), child: OrgBDateField(value: _custom.$2, title: d.t('$r.to'), min: _custom.$1, required: true, onChanged: (v) => setState(() => _custom = (_custom.$1, v))))),
          ]),
          const SizedBox(height: 10),
          PaButton(d.t('$r.apply'), kind: PaBtnKind.soft, block: true, onTap: () {
            if (_custom.$1.isNotEmpty && _custom.$2.isNotEmpty && _custom.$1.compareTo(_custom.$2) <= 0) { setState(() => _range = _custom); _load(); }
          }),
        ]),
        PaCard(pad: true, child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const PaIco('shield', tone: PaIcoTone.em), const SizedBox(width: 12),
          Expanded(child: CssText(d.t('$c.intro'), style: PaType.sub.copyWith(height: 1.45))),
        ])),
        ]),
        if (_status == 'loading') const PaSkeleton(height: 420),
        if (_status == 'error') PaCard(pad: true, child: Row(children: [
          Expanded(child: Text(d.t('$r.error'), style: PaType.sub)), const SizedBox(width: 10),
          PaButton(d.t('$r.retry'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _load),
        ])),
        // The web shows the report as a paper document (.paperdoc); the PDF is what "Descarcă PDF" opens.
        if (_status == 'ready' && rep != null) _ReportDoc(report: rep),
        const SizedBox(height: 110),
      ]),
      if (_status == 'ready') OrgBActionBar(child: Row(children: [
        PaButton(d.t('$r.csv'), kind: PaBtnKind.soft, onTap: () => _exportCsv(d)),
        const SizedBox(width: 8),
        Expanded(child: PaButton(d.t('$r.pdf'), icon: 'download', block: true, busy: _exporting, onTap: _exporting ? null : _exportPdf)),
      ])),
    ]);
  }
}

// ── /organization/registru-voluntari (not launched: the "coming soon" page) ─

class OrgBRegisterScreen extends ConsumerWidget {
  const OrgBRegisterScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final legalV = ref.watch(swr(key('/api/volunteer-contracts/org/legal')));
    const items = [
      'Contracte de voluntariat cu fișa de voluntariat și fișa de protecție, trimise spre semnare din aplicație.',
      'Registrul de evidență numerotat automat, continuat de la registrul pe hârtie, exportabil PDF și Excel.',
      'Certificate de voluntariat cu raport de activitate, cu orele calculate din evenimente, verificabile prin QR.',
      'Contracte trimise în masă și contractele vechi, semnate pe hârtie, aduse în registru.',
    ];
    return PaPage(children: [
      Row(children: [
        const PaBack(href: '/organization/students', label: 'Voluntari'),
        const SizedBox(width: 12),
        Expanded(child: Text('Registru', style: PaType.stitle)),
        const PaStatus('În curând'),
      ]),
      PaCard(pad: true, child: orgBStack(gap: 14, cross: CrossAxisAlignment.start, [
        const OrgBIco('register', size: 56, radius: 18),
        Text('Contracte și registru, direct din CVISOR', style: PaType.h2),
        Text('Contractele de voluntariat după Legea 78/2014, semnate din aplicație și numerotate automat, apoi registrul gata de tipărit. Lucrăm la ele.', style: PaType.sub.copyWith(fontSize: 14, height: 1.5)),
        orgBStack([
          for (final i in items) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const OrgBIco('check', em: true, size: 28, radius: 9, iconSize: 16), const SizedBox(width: 12),
            Expanded(child: CssText(i, style: PaType.sub.copyWith(fontSize: 14))),
          ]),
        ]),
      ])),
      PaCard(child: OrgBRow(
        leading: const PaIco('shield'), title: 'Până atunci, completați datele legale', titleWeight: FontWeight.w700, subEllipsis: false, subInline: true,
        sub: legalV.hasError ? d.t('common.loadFailed') : truthy(asMap(legalV.value)['complete']) ? 'Sunt complete.' : 'Din Organizația › Date legale pentru contracte',
        onTap: () => context.go('/organization/profile'),
      )),
    ]);
  }
}



/// `.paperdoc.ui-report`: the activity report as a sheet of paper (Times, 12/1.45), the identification and
/// result key-value grids, the events table and the two signature blocks.
class _ReportDoc extends ConsumerWidget {
  const _ReportDoc({required this.report});
  final Map<String, dynamic> report;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.report', r = 'orgReport';
    String t(String k, [Map<String, Object?> v = const {}]) => d.t('$c.$k', v);
    final loc = d.locale;
    String long(Object? v) => fmtDate(str(v), 'd MMMM y', loc, capitalize: false);
    String short(Object? v) => fmtDate(str(v), 'dd.MM.y', loc, capitalize: false);
    String n(Object? v) => fmtNum(d, toInt(v));
    String pct(Object? part, Object? whole) => toInt(whole) > 0 ? '${(toInt(part) / toInt(whole) * 100).round()}%' : '—';
    final org = asMap(report['organization']);
    final totals = asMap(report['totals']);
    final period = asMap(report['period']);
    final events = asList(report['events']);
    const ink = Color(0xFF111111), grey = Color(0xFF444444), mid = Color(0xFF555555);
    TextStyle serif(double size, {FontWeight weight = FontWeight.w400, Color color = ink, FontStyle style = FontStyle.normal}) =>
        TextStyle(fontFamily: 'Tinos', fontFamilyFallback: const ['Times New Roman', 'Georgia', 'serif'], fontSize: size, height: 1.45, fontWeight: weight, color: color, fontStyle: style);
    Widget h3(String text) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 6), child: Text(text, style: serif(12.5, weight: FontWeight.w700)));
    Widget kv(List<(String, String)> rows) => Column(children: [
          for (final (i, (label, value)) in rows.indexed) Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 3),
            child: LayoutBuilder(builder: (context, box) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: box.maxWidth * .44, child: Text(label, style: serif(12, color: grey))), // minmax(0,44%): 44% of the whole grid, gap included
              const SizedBox(width: 12),
              Expanded(child: Text(value.isEmpty ? '—' : value, style: serif(12, weight: FontWeight.w600))),
            ])),
          ),
        ]);
    final cell = serif(11);
    final head = serif(11, weight: FontWeight.w700);
    Widget td(String text, {bool th = false}) => Padding(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4), child: Text(text, style: th ? head : cell));
    final rep = [str(org['legalRepName']), str(org['legalRepTitle'])].where((x) => x.isNotEmpty).join(', ');
    final byType = asMap(report['byType']);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), boxShadow: const [
        BoxShadow(color: Color(0x0F000000), blurRadius: 2, offset: Offset(0, 1)),
        BoxShadow(color: Color(0x59172B63), blurRadius: 40, spreadRadius: -24, offset: Offset(0, 18)),
      ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(t('generated', {'date': short(str(report['generatedAt']).length >= 10 ? str(report['generatedAt']).substring(0, 10) : report['generatedAt'])}),
            textAlign: TextAlign.right, style: serif(10, color: grey)),
        const SizedBox(height: 6),
        Text(t('docTitle'), textAlign: TextAlign.center, style: serif(16, weight: FontWeight.w700)),
        Text(t('period', {'from': long(period['from']), 'to': long(period['to'])}), textAlign: TextAlign.center, style: serif(11)),
        h3(t('s1')),
        kv([
          (t('name'), str(org['legalName'], str(org['name']))), (t('legalForm'), str(org['legalForm'])), (t('fiscalCode'), str(org['fiscalCode'])),
          (t('registerNo'), str(org['associationRegisterNo'])), (t('office'), str(org['registeredOffice'])), (t('rep'), rep), (t('coordinator'), str(org['volunteerCoordinator'])),
        ]),
        if (str(org['fiscalCode']).isEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: PaPressable(
          onTap: () => context.go('/organization/profile'), scale: 1,
          child: Text('${t('missingLegal')} →', style: serif(11, color: const Color(0xFFB45309))),
        )),
        h3(t('s2')),
        Text(t('toFill'), style: serif(12, color: mid, style: FontStyle.italic)),
        h3(t('s3')),
        if (toInt(totals['events']) == 0) Text(d.t('$r.empty'), style: serif(12))
        else SingleChildScrollView(scrollDirection: Axis.horizontal, child: Table(
          border: TableBorder.all(color: const Color(0xFFBBBBBB)),
          defaultColumnWidth: const IntrinsicColumnWidth(),
          children: [
            TableRow(decoration: const BoxDecoration(color: Color(0xFFF3F3F3)), children: [
              for (final h in [t('nr'), d.t('$r.col.date'), d.t('$r.col.event'), d.t('$r.col.type'), d.t('$r.col.applications'), d.t('$r.col.accepted'), d.t('$r.col.attended')]) td(h, th: true),
            ]),
            for (final (i, e) in events.indexed) TableRow(children: [
              td('${i + 1}'), td(short(e['day'])), td(str(e['title'])), td(opportunityTypeLabel(d, str(e['type']))),
              td(n(e['applications'])), td(n(e['accepted'])), td(n(e['attended'])),
            ]),
            TableRow(decoration: const BoxDecoration(color: Color(0xFFF3F3F3)), children: [
              td(t('total'), th: true), td('', th: true), td('', th: true), td('', th: true),
              td(n(totals['applications']), th: true), td(n(totals['accepted']), th: true), td(n(totals['attended']), th: true),
            ]),
          ],
        )),
        h3(t('s4')),
        kv([(t('volActive'), n(totals['volunteersActive'])), (t('volNew'), n(totals['volunteersJoined']))]),
        h3(t('s5')),
        kv([
          (t('uniqueAttendees'), n(totals['uniqueAttendees'])), (t('uniqueApplicants'), n(totals['uniqueApplicants'])), (t('confirmed'), n(totals['attended'])),
          (t('viewToApply'), pct(totals['applications'], totals['views'])), (t('applyToAttend'), pct(totals['attended'], totals['applications'])),
          for (final e in byType.entries) (opportunityTypeLabel(d, e.key), '${n(asMap(e.value)['events'])} · ${n(asMap(e.value)['attended'])} ${d.t('$r.col.attended').toLowerCase()}'),
          (t('faculties'), asList(report['faculties']).map((f) => '${f['faculty']} ${f['people']}').join(', ')),
        ]),
        h3(t('s6')),
        Text(t('toFill'), style: serif(12, color: mid, style: FontStyle.italic)),
        const SizedBox(height: 22),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text('${t('drafted')}\n${str(org['volunteerCoordinator'], '—')}', style: serif(12))),
          const SizedBox(width: 20),
          Expanded(child: Text('${t('legalRep')}\n${rep.isEmpty ? '—' : rep}\n${t('signature')}', style: serif(12))),
        ]),
        const SizedBox(height: 14),
        Text('${t('footer')} ${d.t('$r.notes')}', style: serif(9, color: mid)),
      ]),
    );
  }
}
