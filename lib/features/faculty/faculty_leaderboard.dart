import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'faculty_ui.dart';

// app/(faculty)/faculty/leaderboard/page.tsx and features/faculty/InterFacultyRanking.tsx (Fac-Clasament).

const _pageSize = 20;

class FacultyLeaderboardScreen extends ConsumerStatefulWidget {
  const FacultyLeaderboardScreen({super.key, this.tab});
  final String? tab;
  @override
  ConsumerState<FacultyLeaderboardScreen> createState() => _FacultyLeaderboardScreenState();
}

class _FacultyLeaderboardScreenState extends ConsumerState<FacultyLeaderboardScreen> {
  late bool _faculties = widget.tab == 'faculties';
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;
  String _error = '';
  int _page = 1, _totalPages = 1, _req = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(FacultyLeaderboardScreen old) {
    super.didUpdateWidget(old);
    if (old.tab != widget.tab && widget.tab == 'faculties') setState(() => _faculties = true);
  }

  Future<void> _load() async {
    final r = ++_req;
    final d = ref.read(dictProvider);
    setState(() { _loading = true; _error = ''; });
    try {
      final data = asMap(await api.get('/api/faculty/leaderboard', {'page': _page, 'pageSize': _pageSize}));
      if (r != _req || !mounted) return;
      setState(() {
        _rows = asList(data['leaderboard']);
        _totalPages = toInt(data['totalPages']) > 0 ? toInt(data['totalPages']) : 1;
      });
    } catch (_) {
      if (r == _req && mounted) setState(() => _error = d.t('facultyLeaderboard.loadFailed'));
    } finally {
      if (r == _req && mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String s(String k, [Map<String, Object?> v = const {}]) => d.t('facultyApp.students.$k', v);
    String lb(String k) => d.t('facultyLeaderboard.$k');

    final Widget pane;
    if (_faculties) {
      pane = const KeyedSubtree(key: ValueKey('faculties'), child: InterFacultyRanking());
    } else {
      pane = KeyedSubtree(key: const ValueKey('students'), child: FacStack(gap: 14, children: [
        Text(s('hint'), style: PaType.sub),
        if (_loading) const PaSkeleton(height: 320)
        else if (_error.isNotEmpty) FacLoadError(message: _error, onRetry: _load)
        else if (_rows.isEmpty) PaCard(pad: true, child: Text(lb('empty'), style: PaType.sub))
        else FacList(children: [
          AnimatedReorderList<Map<String, dynamic>>(items: _rows, keyOf: (e) => '${e['user_id'] ?? e['student_id'] ?? e['full_name']}', separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)), itemBuilder: (context, e) => Builder(builder: (context) {
            final idx = _rows.indexOf(e);
            final rank = (_page - 1) * _pageSize + idx + 1;
            return FacRow(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              leading: FacAv(text: facInitials(str(e['full_name'])), color: facTints[idx % facTints.length]),
              title: '$rank · ${str(e['full_name'])}', titleEllipsis: true,
              sub: s('meta', {'level': e['level'] ?? 1, 'n': fmtNum(d, e['season_points'])}),
              trailing: rank <= 3 ? PaStatus('#$rank', tone: PaStTone.warn) : null,
            );
          })),
        ]),
        Row(children: [
          PaButton(lb('previous'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _loading || _page == 1 ? null : () { setState(() => _page = (_page - 1).clamp(1, 1 << 30)); _load(); }),
          Expanded(child: Text(s('pageOf', {'page': _page, 'total': _totalPages}), textAlign: TextAlign.center, style: PaType.hint)),
          PaButton(lb('next'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _loading || _page >= _totalPages ? null : () { setState(() => _page++); _load(); }),
        ]),
      ]));
    }

    return PaPage(narrow: true, onRefresh: () async { revalidate(ref, interRankingKey); await _load(); }, children: [
      Text(s('title'), style: PaType.disp(34, height: .95, tracking: -.02)),
      PaSegmented(items: [s('ours'), s('between')], index: _faculties ? 1 : 0, onChanged: (i) => setState(() => _faculties = i == 1)),
      DirectionalSwitcher(index: _faculties ? 1 : 0, child: pane),
    ]);
  }
}

/// Every faculty in the city by engagement, this one marked ("Between faculties").
class InterFacultyRanking extends ConsumerWidget {
  const InterFacultyRanking({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String c(String k, [Map<String, Object?> v = const {}]) => d.t('facultyRanking.$k', v);
    final r = watchInterRanking(ref);
    if (r.value.hasError && !r.value.hasValue) return FacLoadError(message: d.t('common.loadFailed'), onRetry: () => revalidate(ref, interRankingKey));
    final data = r.data;
    if (data == null) return Semantics(label: d.t('common.loading'), child: const PaSkeleton(height: 220));
    final season = asMap(data['season']);
    return FacStack(gap: 14, children: [
      Text(c('explanation', {'count': data['min_students']}), style: PaType.sub),
      if (r.rows.isEmpty)
        PaCard(pad: true, child: Text(c('empty', {'count': data['min_students']}), style: PaType.sub))
      else
        FacList(children: [
          for (final (i, f) in r.rows.indexed) Builder(builder: (context) {
            final me = '${f['faculty_id']}' == '${r.myFacultyId}';
            final uni = str(f['university_short_name']).isNotEmpty ? str(f['university_short_name']) : str(f['university_name']);
            return FacRow(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              background: me ? Pa.b50 : null,
              leading: FacAv(text: facInitials(str(f['faculty_name'])), color: facTints[i % facTints.length], fontSize: 13),
              title: '${i + 1} · $uni, ${str(f['faculty_name'])}',
              sub: '${f['engagement_rate']}% · ${c('hours', {'count': f['total_hours']})}',
              trailing: me ? PaStatus(d.t('facultyApp.students.you'), tone: PaStTone.ok) : null,
            );
          }),
        ]),
      if (season.isNotEmpty) Text(str(season['name']), style: PaType.hint),
    ]);
  }
}
