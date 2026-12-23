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
import '../student/event_card.dart' show opportunityTypeLabel;
import '../student/student_common.dart' show levelProgress, levelPoints;
import 'org_a_common.dart' show oaPct;
import 'org_b_common.dart';
import '../faculty/faculty_ui.dart' show fmtNum;
import '../../core/ui/motion.dart';
import '../../core/format.dart';
// app/(organization)/organization: sezon, raport and registru-voluntari.

Widget _backTitle(BuildContext context, Dict d, String title, {Widget? trailing}) => Row(children: [
      PaBack(href: '/organization/profile', label: d.t('common.back'), history: false),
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
          AnimatedNumberText(v, style: PaType.disp(26, height: 1, color: color, tracking: -.02)),
          const SizedBox(height: 2),
          Text(l, style: PaType.text(12, weight: FontWeight.w500, color: Pa.muted)),
        ]));
    // `.stats3`: the columns start at the top and the rules run the whole height.
    Widget vsep() => Container(width: 1, margin: const EdgeInsets.symmetric(horizontal: 12), color: Pa.line);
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
          AnimatedNumberText(fmt(score(r).isNaN ? 0 : score(r)), style: PaType.text(14, weight: FontWeight.w700, color: Pa.b800)),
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
        Padding(padding: const EdgeInsets.fromLTRB(16, 14, 16, 16), child: IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          stat(progress?['rankPosition'] != null ? '#${progress!['rankPosition']}' : '–', d.t('$c.place'), Pa.b700),
          vsep(),
          stat(d.t('$c.level', {'n': level.level}), level.next != null ? d.t('$c.toNext', {'n': level.remaining, 'level': level.level + 1}) : '${levelPoints.length}/${levelPoints.length}', Pa.ink),
          vsep(),
          stat('${points < 0 ? 0 : points}', d.t('$c.credits'), Pa.e700),
        ]))),
      ])),
      orgBStack([
        Text(d.t('$c.board'), style: PaType.h3),
        if (rows.isEmpty) Text(d.t('$c.noBoard'), style: PaType.sub)
        else OrgBList(children: [
          AnimatedReorderList<Map<String, dynamic>>(items: rows, keyOf: (r) => '${r['user_id']}', itemBuilder: (context, r) => lb(r, rows.indexOf(r))),
          if (meRow != null && !rows.any((r) => '${r['user_id']}' == me)) Container(
            constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), color: Pa.b50,
            child: Row(children: [
              SizedBox(width: 24, child: AnimatedNumberText(str(meRow['rank_position']), style: PaType.disp(20, height: 1, tracking: -.02))),
              const SizedBox(width: 12),
              Expanded(child: Text(d.t('$c.you'), style: PaType.title.copyWith(color: Pa.ink))),
              AnimatedNumberText(fmt(score(meRow).isNaN ? 0 : score(meRow)), style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink)),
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
  final n = bucharest(DateTime.now());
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
  String _presetId = 'custom';
  late (String, String) _range = (_launch, bucharestDay());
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
      if (mounted && request == _request) setState(() { _report = r; _status = 'ready'; });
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

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const r = 'orgReport', c = 'orgApp.report';
    final rep = _report;

    return Stack(children: [
      PaPage(children: [
        _backTitle(context, d, d.t('$r.title')),
        orgBStack([
        PaSegmented(items: [for (final id in ['month', 'quarter', 'year', 'custom']) d.t('$c.$id')], index: ['month', 'quarter', 'year', 'custom'].indexOf(_presetId),
            onChanged: (i) => _pick(['month', 'quarter', 'year', 'custom'][i])),
        ExpandableSection(open: _presetId == 'custom', child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: OrgBField(label: d.t('$r.from'), child: OrgBDateField(value: _custom.$1, title: d.t('$r.from'), min: _launch, max: _custom.$2, required: true, onChanged: (v) => setState(() => _custom = (v, _custom.$2))))),
            const SizedBox(width: 10),
            Expanded(child: OrgBField(label: d.t('$r.to'), child: OrgBDateField(value: _custom.$2, title: d.t('$r.to'), min: _custom.$1, required: true, onChanged: (v) => setState(() => _custom = (_custom.$1, v))))),
          ]),
          const SizedBox(height: 10),
          PaButton(d.t('$r.apply'), kind: PaBtnKind.soft, block: true, onTap: () {
            if (_custom.$1.isNotEmpty && _custom.$2.isNotEmpty && _custom.$1.compareTo(_custom.$2) <= 0) { setState(() => _range = _custom); _load(); }
          }),
        ])),
        // The official activity report (letterhead, signature, number) is issued in the register.
        PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PaIco('doc', tone: PaIcoTone.em), const SizedBox(width: 12),
            Expanded(child: CssText(d.t('$r.official'), style: PaType.sub.copyWith(height: 1.45))),
          ]),
          const SizedBox(height: 8),
          PaButton(d.t('$r.officialCta'), block: true, onTap: () => context.push('/organization/registru-voluntari?tab=documents&new=org-report')),
        ])),
        ]),
        if (_status == 'loading') const PaSkeleton(height: 420),
        if (_status == 'error') PaCard(pad: true, child: Row(children: [
          Expanded(child: Text(d.t('$r.error'), style: PaType.sub)), const SizedBox(width: 10),
          PaButton(d.t('$r.retry'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _load),
        ])),
        if (_status == 'ready' && rep != null) _ReportStats(report: rep),
        const SizedBox(height: 110),
      ]),
      if (_status == 'ready') OrgBActionBar(child: Row(children: [
        Expanded(child: PaButton(d.t('$r.csv'), icon: 'download', kind: PaBtnKind.soft, block: true, onTap: () => _exportCsv(d))),
      ])),
    ]);
  }
}

/// The organization's numbers for the period, on screen: events, views, conversion, types, faculties and every event.
class _ReportStats extends ConsumerWidget {
  const _ReportStats({required this.report});
  final Map<String, dynamic> report;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const r = 'orgReport';
    final t = asMap(report['totals']);
    final period = asMap(report['period']);
    String n(Object? v) => fmtNum(d, toInt(v));
    String pct(Object? part, Object? whole) => oaPct(toInt(part), toInt(whole), decimals: 0, empty: '—');
    String longDate(Object? v) => orgBDate(v, 'd MMMM y', d.locale);
    String type(Object? v) => opportunityTypeLabel(d, v?.toString());
    Widget between(String label, String value) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(label, style: PaType.sub)),
          const SizedBox(width: 8),
          AnimatedNumberText(value, style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink)),
        ]);
    Widget section(List<Widget> children) => PaCard(pad: true, textColor: Pa.ink, child: orgBStack(children, gap: 8));
    // .kpis: three columns, 8px apart; .kpi: b50, radius 14, padding 10×4, a 22px display number and an 11.5px label.
    final kpis = [
      ('events', t['events']), ('views', t['views']), ('applications', t['applications']), ('attended', t['attended']),
      ('uniqueAttendees', t['uniqueAttendees']), ('shares', t['shares']), ('volunteersJoined', t['volunteersJoined']), ('volunteersActive', t['volunteersActive']),
    ];
    Widget kpi((String, Object?) k) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            AnimatedNumberText(n(k.$2), style: PaType.disp(22, height: 1, color: Pa.b700, tracking: 0), textAlign: TextAlign.center),
            const SizedBox(height: 3),
            Text(d.t('$r.kpi.${k.$1}'), textAlign: TextAlign.center, style: PaType.text(11.5, color: Pa.muted)),
          ]),
        );
    final byType = asMap(report['byType']);
    final faculties = asList(report['faculties']);
    final events = asList(report['events']);
    final head = PaType.text(12, weight: FontWeight.w600, color: Pa.muted);
    final cell = PaType.text(14, color: Pa.ink);
    Widget th(String s) => Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8), child: Text(s, style: head));
    Widget td(String s) => Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 9), child: Text(s, style: cell));
    return orgBStack([
      Text(d.t('orgApp.report.period', {'from': longDate(period['from']), 'to': longDate(period['to'])}), style: PaType.sub),
      PaCard(pad: true, child: LayoutBuilder(builder: (context, box) {
        final w = (box.maxWidth - 16) / 3;
        return Wrap(spacing: 8, runSpacing: 8, children: [for (final k in kpis) SizedBox(width: w, child: kpi(k))]);
      })),
      // On a phone the web stacks these two cards with no space between them (.halves is a grid only on wide
      // screens); here they keep the column's 14px.
      section([
        Text(d.t('$r.rates.title'), style: PaType.h3),
        between(d.t('$r.rates.viewToApply'), pct(t['applications'], t['views'])),
        between(d.t('$r.rates.applyToAttend'), pct(t['attended'], t['applications'])),
      ]),
      section([
        Text(d.t('$r.byType'), style: PaType.h3),
        if (byType.isEmpty) Text(d.t('$r.empty'), style: PaType.sub)
        else for (final e in byType.entries) between(type(e.key), '${n(asMap(e.value)['events'])} · ${n(asMap(e.value)['attended'])} ${d.t('$r.col.attended').toLowerCase()}'),
      ]),
      if (faculties.isNotEmpty) section([
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.t('$r.faculties'), style: PaType.h3),
          const SizedBox(height: 4),
          Text(d.t('$r.facultiesHint'), style: PaType.hint),
        ]),
        for (final f in faculties) between(str(f['faculty']), d.t('$r.people', {'count': f['people']})),
      ]),
      section([
        Text(d.t('$r.eventsTable'), style: PaType.h3),
        if (toInt(t['events']) == 0) Text(d.t('$r.empty'), style: PaType.sub)
        else SingleChildScrollView(scrollDirection: Axis.horizontal, child: Table(
          defaultColumnWidth: const IntrinsicColumnWidth(),
          border: const TableBorder(horizontalInside: BorderSide(color: Pa.line), bottom: BorderSide(color: Pa.line)),
          children: [
            TableRow(children: [for (final k in ['date', 'event', 'type', 'views', 'applications', 'attended']) th(d.t('$r.col.$k'))]),
            for (final e in events) TableRow(children: [
              td(orgBDate(e['day'], 'dd.MM.y', d.locale)), td(str(e['title'])), td(type(e['type'])), td(n(e['views'])), td(n(e['applications'])), td(n(e['attended'])),
            ]),
          ],
        )),
        Text(d.t('$r.notes'), style: PaType.hint),
      ]),
    ], gap: 14);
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
