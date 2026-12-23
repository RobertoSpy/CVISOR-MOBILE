import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api.dart';
import '../../core/exports/files.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/motion.dart';
import 'partner_parts.dart';

const _monthsRoLong = [
  'ianuarie', 'februarie', 'martie', 'aprilie', 'mai', 'iunie',
  'iulie', 'august', 'septembrie', 'octombrie', 'noiembrie', 'decembrie',
];
const _weekdaysRo = ['luni', 'marți', 'miercuri', 'joi', 'vineri', 'sâmbătă', 'duminică'];

/// "2026-10" -> "octombrie 2026".
String _monthName(String month) {
  final parts = month.split('-');
  if (parts.length != 2) return month;
  final m = int.tryParse(parts[1]) ?? 1;
  return '${_monthsRoLong[(m - 1).clamp(0, 11)]} ${parts[0]}';
}

/// "2026-12" -> "2026-11".
String _previousMonth(String month) {
  final parts = month.split('-');
  final y = int.tryParse(parts[0]) ?? 2026;
  final m = int.tryParse(parts[1]) ?? 1;
  return m == 1 ? '${y - 1}-12' : '$y-${(m - 1).toString().padLeft(2, '0')}';
}

/// The current month and the eleven before it, newest first, as YYYY-MM in Romanian time.
List<String> _recentMonths() {
  final now = bucharest(DateTime.now());
  var y = now.year;
  var m = now.month;
  return List.generate(12, (_) {
    final value = '$y-${m.toString().padLeft(2, '0')}';
    m -= 1;
    if (m == 0) {
      m = 12;
      y -= 1;
    }
    return value;
  });
}

({int? percent, String text})? _monthChange(Map<String, dynamic> report) {
  final prev = asMap(report['previous']);
  final totals = asMap(report['totals']);
  final before = toInt(prev['redemptions']);
  final now = toInt(totals['redemptions']);
  final month = str(report['month']);
  if (month.isEmpty) return null;
  final name = _monthName(_previousMonth(month)).split(' ').first;
  final untilDay = prev['until_day'] == null ? null : toInt(prev['until_day']);
  final period = untilDay != null && untilDay > 0 ? '1–$untilDay $name' : name;
  if (before == 0 && now == 0) return null;
  if (before == 0) return (percent: null, text: 'prima lună cu reduceri ($period: 0)');
  final percent = (((now - before) / before) * 100).round();
  return (percent: percent, text: '${percent > 0 ? '+' : ''}$percent% față de $period ($before)');
}

({String weekday, String hour})? _busiest(Map<String, dynamic> report) {
  Map<String, dynamic>? top(List<Map<String, dynamic>> rows) {
    Map<String, dynamic>? best;
    for (final row in rows) {
      if (best == null || toInt(row['redemptions']) > toInt(best['redemptions'])) best = row;
    }
    return best;
  }

  final day = top(asList(report['weekdays']));
  final hour = top(asList(report['hours']));
  if (day == null || hour == null) return null;
  final w = toInt(day['weekday'], 1);
  final h = toInt(hour['hour']);
  String hh(int v) => '${v.toString().padLeft(2, '0')}:00';
  return (weekday: _weekdaysRo[(w - 1).clamp(0, 6)], hour: '${hh(h)}–${hh((h + 1) % 24)}');
}

final _currentReportKey = key('/api/partner/report');

/// `/partener/statistici` (frontend/src/app/partener/statistici/page.tsx + MonthStats):
/// This month's figures, always the current month.
class PartnerStatsScreen extends ConsumerStatefulWidget {
  const PartnerStatsScreen({super.key});
  @override
  ConsumerState<PartnerStatsScreen> createState() => _PartnerStatsScreenState();
}

class _PartnerStatsScreenState extends ConsumerState<PartnerStatsScreen> {
  int? _picked;

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(swr(_currentReportKey));
    final report = v.hasValue ? asMap(v.value) : null;

    return PaPage(
      narrow: true,
      onRefresh: () async => revalidate(ref, _currentReportKey),
      children: [
        Text('Statistici', style: PaType.h2),
        if (v.hasError && !v.hasValue)
          PaError(
            message: v.error is ApiError && (v.error as ApiError).message.isNotEmpty
                ? (v.error as ApiError).message
                : 'Nu am putut încărca statisticile.',
            onRetry: () => revalidate(ref, _currentReportKey),
          )
        else if (report == null || str(report['month']).isEmpty)
          const PaSkeleton(height: 360)
        else
          _buildStatsCard(report),
      ],
    );
  }

  Widget _buildStatsCard(Map<String, dynamic> report) {
    final month = str(report['month']);
    final parts = month.split('-');
    final y = int.tryParse(parts[0]) ?? 2026;
    final m = int.tryParse(parts[1]) ?? 1;
    final daysInMonth = DateTime.utc(y, m + 1, 0).day;
    final byDay = {for (final d in asList(report['days'])) str(d['day']): toInt(d['redemptions'])};
    final days = List<int>.generate(daysInMonth, (i) => byDay['$month-${(i + 1).toString().padLeft(2, '0')}'] ?? 0);
    final peak = math.max(1, days.fold<int>(0, math.max));
    final t = asMap(report['totals']);
    final change = _monthChange(report);
    final busy = _busiest(report);
    final rewards = asList(report['rewards']);
    final picked = _picked != null && _picked! < days.length ? _picked : null;
    final shortMonth = _monthName(month).split(' ').first;

    final tiles = [
      ('Reduceri', '${toInt(t['redemptions'])}'),
      ('Studenți diferiți', '${toInt(t['students'])}'),
      ('Clienți noi', '${toInt(t['new_students'])}'),
      ('Au revenit', '${toInt(t['returning_students'])}'),
      ('Reducere medie', t['avg_percent'] == null ? '–' : '${toDouble(t['avg_percent']).round()}%'),
      ('Carduri cumpărate', '${toInt(t['cards_sold'])}'),
    ];

    Widget tileRow((String, String) left, (String, String) right) => Row(children: [
          for (final (idx, tile) in [left, right].indexed) ...[
            if (idx > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tile.$1, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: PaType.text(12, color: const Color(0xFF64748B), height: 16 / 12)),
                  AnimatedNumberText(tile.$2, style: paDisplayWide(24, height: 32 / 24, color: const Color(0xFF0F172A))),
                ]),
              ),
            ),
          ],
        ]);

    return PartnerUiCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Statistici · ${_monthName(month)}', style: PaType.disp(16, height: 24 / 16, weight: FontWeight.w600, color: const Color(0xFF0F172A))),
        if (change != null) ...[
          const SizedBox(height: 16),
          Text.rich(TextSpan(
            style: PaType.text(14, color: const Color(0xFF334155), height: 20 / 14),
            children: [
              const TextSpan(text: 'Reduceri: '),
              TextSpan(
                text: change.text,
                style: PaType.text(
                  14,
                  height: 20 / 14,
                  weight: FontWeight.w700,
                  color: change.percent != null && change.percent! < 0 ? const Color(0xFFBE123C) : Pa.e700,
                ),
              ),
            ],
          )),
        ],
        const SizedBox(height: 16),
        tileRow(tiles[0], tiles[1]),
        const SizedBox(height: 8),
        tileRow(tiles[2], tiles[3]),
        const SizedBox(height: 8),
        tileRow(tiles[4], tiles[5]),
        const SizedBox(height: 16),
        Row(children: [
          Text('Pe zile', style: PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF64748B), height: 16 / 12)),
          const SizedBox(width: 12),
          Expanded(
            child: AnimatedNumberText(picked == null
                  ? 'Atinge o bară'
                  : '${picked + 1} $shortMonth: ${days[picked] == 1 ? 'o reducere' : '${days[picked]} reduceri'}', style: PaType.text(12, color: const Color(0xFF334155), height: 16 / 12), textAlign: TextAlign.right),
          ),
        ]),
        const SizedBox(height: 6),
        SizedBox(
          height: 96,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (var i = 0; i < days.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(
                child: Semantics(
                  label: '${i + 1}: ${days[i]} reduceri',
                  selected: picked == i,
                  button: true,
                  child: PressScale(child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _picked = picked == i ? null : i),
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: Opacity(
                        opacity: picked != null && picked != i
                            ? (days[i] > 0 ? 0.45 : 0.12)
                            : (days[i] > 0 ? 1.0 : 0.18),
                        child: Container(
                          width: double.infinity,
                          height: 96 * (days[i] > 0 ? math.max(0.08, days[i] / peak) : 0.03),
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                            gradient: const LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [Pa.b600, Pa.e500]),
                            border: picked == i ? Border.all(color: Pa.b300, width: 1.5) : null,
                          ),
                        ),
                      ),
                    ),
                  )),
                ),
              ),
            ],
          ]),
        ),
        const SizedBox(height: 4),
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('1', style: PaType.text(11, color: const Color(0xFF94A3B8), height: 1.5)),
          Text('${days.length}', style: PaType.text(11, color: const Color(0xFF94A3B8), height: 1.5)),
        ]),
        if (busy != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(16)),
            child: Text.rich(TextSpan(
              style: PaType.text(14, color: const Color(0xFF334155), height: 20 / 14),
              children: [
                const TextSpan(text: 'Cel mai aglomerat: '),
                TextSpan(text: busy.weekday, style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF0F172A), height: 20 / 14)),
                const TextSpan(text: ', în intervalul '),
                TextSpan(text: busy.hour, style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF0F172A), height: 20 / 14)),
                const TextSpan(text: '.'),
              ],
            )),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          '„Clienți noi”: prima reducere la voi luna aceasta. „Au revenit”: veniseră și înainte. „Carduri cumpărate”: studenți care și-au luat cardul vostru luna aceasta, deci urmează să vină.',
          style: PaType.text(12, color: const Color(0xFF64748B), height: 1.625),
        ),
        if (rewards.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Cele mai folosite', style: PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF64748B), height: 16 / 12)),
          const SizedBox(height: 6),
          for (var i = 0; i < math.min(3, rewards.length); i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(children: [
              Expanded(
                child: Text(
                  str(rewards[i]['title']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF1E293B), height: 20 / 14),
                ),
              ),
              const SizedBox(width: 12),
              AnimatedNumberText('${toInt(rewards[i]['redemptions'])}×', style: PaType.text(14, color: const Color(0xFF64748B), height: 20 / 14)),
            ]),
          ],
        ],
      ]),
    );
  }
}

/// `/partener/raport` (frontend/src/app/partener/raport/page.tsx + MonthlyReport):
/// Every discount of a month, for the partner's records (server-generated PDF or CSV for Excel).
class PartnerReportScreen extends StatefulWidget {
  const PartnerReportScreen({super.key});
  @override
  State<PartnerReportScreen> createState() => _PartnerReportScreenState();
}

class _PartnerReportScreenState extends State<PartnerReportScreen> {
  late final List<String> _months = _recentMonths();
  late String _month = _months.first;
  String? _busy;
  String _error = '';

  Future<void> _pickMonth() async {
    final chosen = await showPaSheet<String>(
      context,
      title: 'Luna raportului',
      builder: (ctx) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < _months.length; i++) ...[
          if (i > 0) const Divider(height: 1, thickness: 1, color: Pa.line),
          PaPressable(
            onTap: () => Navigator.of(ctx).pop(_months[i]),
            scale: 0.99,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 14),
              child: Row(children: [
                Expanded(
                  child: Text(
                    _monthName(_months[i]),
                    style: PaType.text(15, weight: _months[i] == _month ? FontWeight.w700 : FontWeight.w500, color: _months[i] == _month ? Pa.b700 : Pa.ink),
                  ),
                ),
                if (_months[i] == _month) const PaIcon('check', size: 18, color: Pa.b700),
              ]),
            ),
          ),
        ],
      ]),
    );
    if (chosen != null && mounted) setState(() { _month = chosen; _error = ''; });
  }

  Future<void> _run(String kind) async {
    setState(() {
      _busy = kind;
      _error = '';
    });
    try {
      if (kind == 'pdf') {
        final bytes = await api.bytes('/api/partner/report/pdf', {'month': _month});
        if (bytes.length < 5 || String.fromCharCodes(bytes.take(5)) != '%PDF-') {
          throw ApiError('Nu am putut genera raportul.');
        }
        if (!mounted) return;
        final doc = PdfExport(
          title: 'Raport ${_monthName(_month)}',
          filename: 'raport-cvisor-$_month.pdf',
          build: () async => bytes,
        );
        await previewPdf(context, doc);
      } else {
        final report = asMap(await api.get('/api/partner/report', {'month': _month}));
        final uses = asList(report['uses']);
        final m = str(report['month'], _month);
        await saveCsv([
          ['Data și ora', 'Recompensă', 'Nivel', 'Reducere (%)', 'Preț plătit (lei)', 'Preț normal (lei)'],
          for (final u in uses) [
            fmtDate(u['redeemed_at'], 'dd.MM.y, HH:mm', 'ro', capitalize: false),
            str(u['reward_title']),
            toInt(u['level']),
            toInt(u['percent']),
            u['price'] ?? '',
            u['price'] != null ? u['regular_price'] ?? '' : '',
          ],
        ], 'raport-cvisor-$m.csv');
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiError
          ? (e.status == null || e.status == 0
              ? 'Fără conexiune. Încearcă din nou.'
              : (e.message.isNotEmpty ? e.message : 'Nu am putut genera raportul.'))
          : 'Fără conexiune. Încearcă din nou.';
      setState(() => _error = msg);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) => PaPage(
        narrow: true,
        children: [
          Text('Raport lunar', style: PaType.h2),
          PartnerUiCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Raport lunar', style: PaType.disp(16, height: 24 / 16, weight: FontWeight.w600, color: const Color(0xFF0F172A))),
              const SizedBox(height: 2),
              Text(
                'Ce v-a adus CVISOR într-o lună și toate reducerile, pentru verificarea cu bonurile. Fără numele studenților. Lunile încheiate rămân salvate exact cum au fost.',
                style: PaType.text(12, color: const Color(0xFF64748B), height: 1.625),
              ),
              const SizedBox(height: 12),
              PaPressable(
                onTap: _busy != null ? null : _pickMonth,
                scale: 0.99,
                semanticLabel: 'Luna raportului: ${_monthName(_month)}',
                child: Container(
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBFDFF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Pa.b100),
                  ),
                  child: Row(children: [
                    Expanded(child: Text(_monthName(_month), style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink))),
                    const PaIcon('down', size: 18, color: Pa.soft),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: PaButton(
                    _busy == 'pdf' ? 'Se pregătește…' : 'PDF',
                    icon: 'doc',
                    kind: PaBtnKind.blue,
                    size: PaBtnSize.ui,
                    block: true,
                    busy: _busy == 'pdf',
                    onTap: _busy != null ? null : () => _run('pdf'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: PaButton(
                    _busy == 'csv' ? 'Se pregătește…' : 'Excel (CSV)',
                    icon: 'download',
                    kind: PaBtnKind.secondary,
                    size: PaBtnSize.ui,
                    block: true,
                    busy: _busy == 'csv',
                    onTap: _busy != null ? null : () => _run('csv'),
                  ),
                ),
              ]),
              if (_error.isNotEmpty) ...[
                const SizedBox(height: 12),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF1F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFFECDD3)),
                    ),
                    child: Text(_error, style: PaType.text(14, weight: FontWeight.w500, color: const Color(0xFFBE123C))),
                  ),
                ),
              ],
            ]),
          ),
        ],
      );
}
