import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'org_a_common.dart';

// features/organization/meetings/meetingSeries.ts and MeetingSeriesPanel.tsx: a recurring meeting (migration 062),
// its rule text, the API, and the panel on a meeting's page (skip / pause / resume / stop; the organization only).

const msCopy = 'orgApp.meetingSeries';

/// A series still posting (or paused): an organization has one at a time.
bool isOpenSeries(Map<String, dynamic>? series) => series != null && (series['status'] == 'active' || series['status'] == 'paused');

/// "În fiecare marți", "La două săptămâni, marți", "În ultima joi a fiecărei luni", from the first meeting's day.
String ruleLabel(Dict d, String? frequency, String? startsOn) {
  if (frequency == null || frequency.isEmpty || startsOn == null || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(startsOn)) return '';
  final date = DateTime.parse('${startsOn}T00:00:00Z');
  final weekdays = ((d.node('$msCopy.weekdays') as List?) ?? const []).map((e) => '$e').toList();
  final nths = ((d.node('$msCopy.nth') as List?) ?? const []).map((e) => '$e').toList();
  final wd = date.weekday % 7; // JS getUTCDay: Sunday is 0.
  final day = wd < weekdays.length ? weekdays[wd] : '';
  if (frequency == 'weekly') return d.t('$msCopy.ruleWeekly', {'day': day});
  if (frequency == 'biweekly') return d.t('$msCopy.ruleBiweekly', {'day': day});
  final dayOfMonth = date.day;
  final daysInMonth = DateTime.utc(date.year, date.month + 1, 0).day;
  // As the server: a first meeting in its month's last week stays on the month's last one.
  final i = dayOfMonth + 7 > daysInMonth ? 4 : (dayOfMonth / 7).ceil() - 1;
  return d.t('$msCopy.ruleMonthly', {'nth': i < nths.length ? nths[i] : '', 'day': day});
}

/// meetingSeriesApi.
class MeetingSeriesApi {
  static Future<List<Map<String, dynamic>>> list() async => asList(asMap(await api.get('/api/meeting-series'))['series']);
  static Future<Map<String, dynamic>> get(Object id) async => asMap(asMap(await api.get('/api/meeting-series/$id'))['series']);
  /// `{series, opportunity}`: the series and its first meeting.
  static Future<Map<String, dynamic>> create(Map<String, dynamic> input) async => asMap(await api.post('/api/meeting-series', input));
  static Future<Map<String, dynamic>> update(Object id, Map<String, dynamic> input) async => asMap(asMap(await api.patch('/api/meeting-series/$id', input))['series']);
  static Future<Map<String, dynamic>> pause(Object id) async => asMap(asMap(await api.post('/api/meeting-series/$id/pause', <String, dynamic>{}))['series']);
  static Future<Map<String, dynamic>> resume(Object id) async => asMap(asMap(await api.post('/api/meeting-series/$id/resume', <String, dynamic>{}))['series']);
  static Future<Map<String, dynamic>> stop(Object id, bool removeUpcoming) async =>
      asMap(asMap(await api.post('/api/meeting-series/$id/stop', {'remove_upcoming': removeUpcoming}))['series']);
  static Future<Map<String, dynamic>> skipNext(Object id) async => asMap(asMap(await api.post('/api/meeting-series/$id/skip-next', <String, dynamic>{}))['series']);
}

/// The opportunities page's scope sheet: "Doar această ședință" ('one') or "Aceasta și următoarele" ('all').
Future<String?> askSeriesScope(BuildContext context, Dict d) => showPaSheet<String>(context, title: d.t('$msCopy.scopeTitle'), builder: (ctx) => OaStack(gap: 10, children: [
      for (final scope in const ['one', 'all']) PaPressable(
        onTap: () => Navigator.of(ctx).pop(scope), scale: .99,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: Pa.shadow),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.t(scope == 'one' ? '$msCopy.scopeOne' : '$msCopy.scopeAll'), style: PaType.text(15, weight: FontWeight.w700, color: Pa.foreground)),
              const SizedBox(height: 2),
              Text(d.t(scope == 'one' ? '$msCopy.scopeOneHint' : '$msCopy.scopeAllHint'), style: PaType.hint),
            ])),
            const PaIcon('chevron', size: 18, color: Pa.ink),
          ]),
        ),
      ),
    ]));

/// MeetingSeriesPanel: the rule, the next meeting, and skip / pause / resume / stop.
class MeetingSeriesPanel extends ConsumerStatefulWidget {
  const MeetingSeriesPanel({super.key, required this.seriesId, required this.meetingId, required this.onMeetingRemoved});
  final int seriesId;
  /// The meeting whose page this is: when skipping or stopping takes it down, the page moves on.
  final int meetingId;
  final void Function(int? nextMeetingId) onMeetingRemoved;
  @override
  ConsumerState<MeetingSeriesPanel> createState() => _MeetingSeriesPanelState();
}

class _MeetingSeriesPanelState extends ConsumerState<MeetingSeriesPanel> {
  Map<String, dynamic>? _series;
  bool _busy = false;
  // Skipping takes the next meeting down, so it waits for the undo window (rule 13).
  late final _skip = UndoableDelete<int>()..addListener(() { if (mounted) setState(() {}); });

  @override
  void dispose() {
    _skip.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    // Only the organization account reads a series: for anyone else the panel stays hidden.
    MeetingSeriesApi.get(widget.seriesId).then((s) { if (mounted) setState(() => _series = s); }).catchError((_) {});
  }

  /// Runs one action; when it took this meeting down, the page goes to the next one (or back to the list).
  Future<bool> _run(Future<Map<String, dynamic>> Function() action, String done) async {
    final failed = ref.read(dictProvider).t('$msCopy.failed');
    final upcomingId = _series?['upcoming'] is Map ? toInt(_series!['upcoming']['id']) : null;
    if (mounted) setState(() => _busy = true);
    try {
      final next = await action();
      if (mounted) setState(() => _series = next);
      toast(done, success: true);
      final nextUpcoming = next['upcoming'] is Map ? toInt(next['upcoming']['id']) : null;
      // A skip sent because the page was left must not pull the person back from where they went.
      if (mounted && upcomingId == widget.meetingId && nextUpcoming != widget.meetingId) widget.onMeetingRemoved(nextUpcoming);
      return true;
    } catch (e) {
      final data = e is ApiError ? e.data : null;
      final msg = data is Map ? str(data['message']) : '';
      toast(msg.isNotEmpty ? msg : failed, error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopSheet(String Function(String) dayLabel) async {
    final d = ref.read(dictProvider);
    final upcoming = _series?['upcoming'] is Map ? asMap(_series!['upcoming']) : null;
    var removeUpcoming = false;
    final ok = await showPaSheet<bool>(context, title: d.t('$msCopy.stopTitle'), builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => OaStack(gap: 14, children: [
          Text(d.t('$msCopy.stopBody'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
          if (upcoming != null && !truthy(upcoming['has_presences'])) PaPressable(
            onTap: () => setSheet(() => removeUpcoming = !removeUpcoming),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
              child: Row(children: [
                Checkbox(value: removeUpcoming, onChanged: (v) => setSheet(() => removeUpcoming = v ?? false)),
                const SizedBox(width: 6),
                Expanded(child: Text(d.t('$msCopy.stopRemove', {'date': dayLabel(str(upcoming['meeting_day']))}), style: PaType.text(14, color: Pa.ink))),
              ]),
            ),
          ),
          Row(children: [
            PaButton(d.t('$msCopy.cancel'), kind: PaBtnKind.soft, onTap: () => Navigator.of(ctx).pop(false)),
            const SizedBox(width: 10),
            Expanded(child: PaButton(d.t('$msCopy.stopConfirm'), kind: PaBtnKind.red, block: true, onTap: () => Navigator.of(ctx).pop(true))),
          ]),
        ])));
    if (ok != true || !mounted) return;
    await _run(() => MeetingSeriesApi.stop(widget.seriesId, removeUpcoming), d.t('$msCopy.stopped'));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final s = _series;
    if (s == null) return const SizedBox.shrink();
    String dayLabel(String day) => day.isEmpty ? '' : fmtDate(day, 'EEE d MMM', d.locale, capitalize: false);
    final status = str(s['status']);
    final active = status == 'active', paused = status == 'paused', open = active || paused;
    final upcoming = s['upcoming'] is Map ? asMap(s['upcoming']) : null;
    final statusText = switch (status) {
      'active' => d.t('$msCopy.statusActive'), 'paused' => d.t('$msCopy.statusPaused'),
      'stopped' => d.t('$msCopy.statusStopped'), _ => d.t('$msCopy.statusEnded'),
    };
    final until = oaDay(s['until_date']);
    final maxCount = s['max_count'] == null ? 0 : toInt(s['max_count']);
    final endText = until.isNotEmpty ? d.t('$msCopy.endsOn', {'date': dayLabel(until)}) : maxCount > 0 ? d.t('$msCopy.endsAfter', {'n': maxCount}) : '';
    final held = toInt(s['held']);
    final rule = [ruleLabel(d, str(s['frequency']), oaDay(s['starts_on'])), endText].where((x) => x.isNotEmpty).join(' · ');
    final skipping = upcoming != null && _skip.isHidden(toInt(upcoming['id']));
    final buttons = <Widget>[
      if (active && upcoming != null && !truthy(upcoming['has_presences']) && !skipping)
        Tooltip(message: d.t('$msCopy.skipHint'), child: PaButton(d.t('$msCopy.skip'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true,
            onTap: _busy ? null : () => _skip.remove(context, toInt(upcoming['id']), message: d.t('$msCopy.skipped'), commit: () async {
              if (!await _run(() => MeetingSeriesApi.skipNext(widget.seriesId), d.t('$msCopy.skipped'))) throw StateError('skip failed');
            }))),
      if (active) PaButton(d.t('$msCopy.pause'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true,
          onTap: _busy ? null : () => _run(() => MeetingSeriesApi.pause(widget.seriesId), d.t('$msCopy.paused'))),
      if (paused) PaButton(d.t('$msCopy.resume'), kind: PaBtnKind.blue, size: PaBtnSize.sm, block: true,
          onTap: _busy ? null : () => _run(() => MeetingSeriesApi.resume(widget.seriesId), d.t('$msCopy.resumed'))),
      PaButton(d.t('$msCopy.stop'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true, onTap: _busy ? null : () => _stopSheet(dayLabel)),
    ];
    return Container(
      key: const ValueKey('meeting-series-panel'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: Pa.shadow),
      // Rule 4: the card grows when its actions open.
      child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, child: OaStack(gap: 10, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: PaIcon('calendar', size: 22, color: Pa.b600)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.t('$msCopy.panelTitle'), style: PaType.h3),
            const SizedBox(height: 2),
            if (rule.isNotEmpty) Text(rule, style: PaType.text(14, color: Pa.muted)),
          ])),
          const SizedBox(width: 8),
          PaTag(statusText),
        ]),
        ExpandableSection(open: open && !skipping, child: Text(
          '${upcoming != null ? d.t('$msCopy.next', {'date': dayLabel(str(upcoming['meeting_day']))}) : d.t('$msCopy.noneNext')}'
          '${held > 0 ? ' · ${d.t('$msCopy.held', {'n': held})}' : ''}',
          style: PaType.text(14, color: Pa.muted),
        )),
        // Three buttons do not fit one phone row: the first gets its own, the rest share one.
        ExpandableSection(open: open, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (buttons.length > 2) ...[buttons.first, const SizedBox(height: 8)],
          Row(children: [
            for (final (i, b) in (buttons.length > 2 ? buttons.sublist(1) : buttons).indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: b)],
          ]),
        ])),
      ])),
    );
  }
}
