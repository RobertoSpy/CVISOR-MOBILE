import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart' show PaPressable;
import 'admin_home.dart' show refreshSignals;
import 'ak_kit.dart';
import '../../core/ui/motion.dart';

// app/(admin)/admin/leadership: seasons, the leaderboard and its history.

String _today() => bucharestDay();
String _phase(Map<String, dynamic> s) {
  if (s['closed'] == true) return 'closed';
  final start = str(s['start_date']);
  if (start.length < 10) return 'running';
  return start.substring(0, 10).compareTo(_today()) > 0 ? 'scheduled' : 'running';
}
bool _awaitsApproval(Map<String, dynamic> s) => s['closed'] == true && (!truthy(s['students_published']) || !truthy(s['orgs_published']));
String _day(Object? v) => roDate(v, 'd MMM y');
int _daysLeft(String end) {
  if (end.length < 10) return 0;
  final parsed = DateTime.tryParse(end.substring(0, 10));
  if (parsed == null) return 0;
  return (parsed.difference(DateTime.parse(_today())).inHours / 24).ceil().clamp(0, 1 << 30);
}
const _rankColors = [Pa.a700, Pa.muted, Color(0xFF92400E)];

class AdminLeadershipScreen extends ConsumerStatefulWidget {
  const AdminLeadershipScreen({super.key});
  @override
  ConsumerState<AdminLeadershipScreen> createState() => _AdminLeadershipScreenState();
}

class _AdminLeadershipScreenState extends ConsumerState<AdminLeadershipScreen> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  Map<String, dynamic>? _overview;
  List<Map<String, dynamic>> _history = [], _seasons = [];
  String _error = '', _board = 'students';
  int _shown = 10;

  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); _load(); }

  @override
  void dispose() { _undo.dispose(); super.dispose(); }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = await Future.wait([api.get('/api/admin/stats/leadership?limit=500'), api.get('/api/admin/stats/leadership/history'), api.get('/api/admin/seasons')]);
      if (mounted) setState(() { _overview = asMap(r[0]); _history = asList(r[1]); _seasons = asList(r[2]); });
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca sezoanele.'));
    }
  }

  Future<void> _details(Map<String, dynamic> row) async {
    try {
      final d = asMap(await api.get('/api/admin/stats/leadership/${_board == 'students' ? 'student' : 'organization'}/${row['userId']}'));
      if (!mounted) return;
      Widget stat(String v, String l, [Color c = Pa.ink]) => AkStat(v, l, color: c, flat: true);
      showAkSheet(context, builder: (ctx) => AkSheet(title: str(d['displayName']), children: [
            Transform.translate(offset: const Offset(0, -6), child: Text(str(d['email']), style: akSub)),
            AkGrid(children: [
              stat('${d['score']}', 'scor în sezon · locul ${d['rankPosition']} din ${d['totalUsers']}', Pa.b700),
              stat('${d['totalPoints']}', 'credite în total'),
              stat('${d['leadershipLevel']}', 'nivel de leadership'),
              stat('${d['badgesCount']}', 'insigne · top ${d['topPercent']}%', Pa.e700),
            ]),
            AkButton('Deschide contul', kind: AkBtnKind.soft, trailingIcon: 'ArrowRightSLine', onTap: () { Navigator.of(ctx).pop(); context.push('/admin/users/${d['userId']}'); }),
          ]));
    } catch (e) {
      toast(errMsg(e, 'Nu am putut încărca detaliile.'), error: true);
    }
  }

  void _remove(Map<String, dynamic> s) => _undo.remove(
        context,
        s['id'] as Object,
        message: 'Sezonul a fost șters.',
        onError: (e) => toast(errMsg(e, 'Nu am putut șterge sezonul.'), error: true),
        commit: () async {
          await api.delete('/api/admin/seasons/${s['id']}');
          if (mounted) await _load();
        },
      );

  void _form(Map<String, dynamic>? s) => showAkSheet(context, builder: (_) => _SeasonSheet(season: s, onSaved: _load));

  @override
  Widget build(BuildContext context) {
    final o = _overview;
    final running = _seasons.where((s) => _phase(s) == 'running').firstOrNull;
    final rows = o == null ? <Map<String, dynamic>>[] : asList(o[_board]);
    final others = _undo.visible(_seasons.where((s) => s['id'] != running?['id']).toList(), (s) => s['id'] as Object);
    final pending = _seasons.where(_awaitsApproval).toList();
    String? champion(String name) => _history.where((h) => h['seasonName'] == name).expand((h) => asList(h['winners']))
        .where((w) => toInt(w['rank']) == 1 && w['role'] == 'student').map((w) => str(w['fullName'])).firstOrNull;

    return AkPage(onRefresh: _load, children: [
      AkHead(title: 'Sezoane', back: const AkBack(href: '/admin/platform', label: 'Înapoi la platformă'),
          trailing: AkButton('Sezon', small: true, icon: 'AddLine', onTap: () => _form(null))),
      if (_error.isNotEmpty) AkLoadFailed(message: _error, onRetry: _load)
      else if (o == null) const AkSkeletons(count: 3, height: 120)
      else ...[
        for (final s in pending)
          AkCard(
            child: AkRow(
              onTap: () => context.push('/admin/leadership/${s['id']}'),
              leading: const AkIco('TrophyLine', tone: AkTone.am),
              title: '${s['name']}: rezultatele așteaptă aprobarea ta',
              bold: true,
              sub: '${[if (!truthy(s['students_published'])) 'studenți', if (!truthy(s['orgs_published'])) (truthy(s['has_championship']) ? 'organizații (campionat)' : 'organizații')].join(' · ')} · nimic nu se premiază până nu aprobi',
              chevron: true,
            ),
          ),
        if (running != null)
          AkStage(children: [
            Text('În desfășurare', style: akKicker.copyWith(color: Pa.b700)),
            Text(str(running['name']), style: akDisp(34, height: .92, color: Pa.b700)),
            Text('${_day(running['start_date'])} – ${_day(running['end_date'])} · ${_daysLeft(str(running['end_date'])) == 1 ? 'mai e o zi' : 'mai sunt ${_daysLeft(str(running['end_date']))} de zile'}',
                style: akSub.copyWith(fontSize: 14)),
            Padding(padding: const EdgeInsets.only(top: 6), child: Wrap(spacing: 8, runSpacing: 8, children: [
              AkButton('Editează', small: true, kind: AkBtnKind.ghost, icon: 'EditLine', onTap: () => _form(running)),
              if (truthy(running['has_championship']))
                AkButton('Campionat', small: true, kind: AkBtnKind.ghost, icon: 'TrophyLine', onTap: () => context.push('/admin/leadership/${running['id']}')),
              AkButton('Încheie sezonul', small: true, icon: 'FlagLine', onTap: () => showAkSheet(context, builder: (_) => _EndSheet(season: running, onEnded: _load))),
            ])),
          ])
        else
          AkEmpty('Niciun sezon în desfășurare. Clasamentul pornește când începe un sezon.', action: AkButton('Sezon nou', icon: 'AddLine', onTap: () => _form(null))),
        Gap(children: [
          AkSec(children: [
            AkSeg<String>(value: _board, options: const [('students', 'Top studenți'), ('organizations', 'Top organizații')], onChanged: (v) => setState(() { _board = v; _shown = 10; })),
            DirectionalSwitcher(
              index: _board == 'students' ? 0 : 1,
              child: rows.isEmpty
                  ? const AkEmpty('Clasamentul apare după primele activități confirmate în sezon.')
                  : AkList(children: [
                      AnimatedReorderList<Map<String, dynamic>>(
                        items: rows.take(_shown).toList(),
                        keyOf: (r) => '${r['userId']}',
                        separator: const AkSep(),
                        itemBuilder: (context, r) => AkRow(
                          onTap: () => _details(r),
                          leading: Row(mainAxisSize: MainAxisSize.min, children: [
                            SizedBox(width: 28, child: Text('${r['rankPosition']}', style: akDisp(22, color: toInt(r['rankPosition']) >= 1 && toInt(r['rankPosition']) <= 3 ? _rankColors[toInt(r['rankPosition']) - 1] : Pa.soft))),
                            const SizedBox(width: 12),
                            AkAvatar(name: str(r['displayName']), color: _board == 'students' ? Pa.b600 : Pa.e700),
                          ]),
                          title: str(r['displayName']), bold: true, clipTitle: true, clipSub: true,
                          sub: 'Nivel ${r['leadershipLevel']} · ${r['badgesCount']} insigne · top ${r['topPercent']}%',
                          trailing: AnimatedNumberText('${r['score']} p', style: akDisp(20, color: Pa.b700)),
                        ),
                      ),
                    ]),
            ),
            if (rows.length > _shown) AkButton('Arată mai mulți', kind: AkBtnKind.ghost, block: true, onTap: () => setState(() => _shown += 20)),
            Text('La încheiere, clasamentul se îngheață și așteaptă aprobarea ta; abia după aprobare primii 3 studenți și primele 3 organizații (sau primele 3 din campionat) primesc premiile.${o['snapshotDate'] != null ? ' Clasament calculat pe ${_day(o['snapshotDate'])}.' : ''}', style: akHint),
          ]),
          AkSec(kicker: 'Istoric', children: [
            if (others.isEmpty) const AkEmpty('Niciun alt sezon încă.')
            else AkList(children: [
              AnimatedReorderList<Map<String, dynamic>>(
                items: others,
                keyOf: (s) => '${s['id']}',
                separator: const AkSep(),
                itemBuilder: (context, s) {
                  final p = _phase(s);
                  final winner = p == 'closed' ? champion(str(s['name'])) : null;
                  return AkRow(
                    leading: AkAvatar(name: str(s['name']), color: p == 'scheduled' ? Pa.b400 : Pa.b800),
                    title: str(s['name']), clipTitle: true,
                    sub: p == 'closed' ? 'Încheiat${winner != null ? ' · campion: $winner' : ''}' : 'Programat · începe pe ${_day(s['start_date'])}',
                    trailing: p == 'scheduled'
                        ? Row(mainAxisSize: MainAxisSize.min, children: [
                            AkIconButton('EditLine', label: 'Editează ${s['name']}', onTap: () => _form(s)),
                            const SizedBox(width: 4),
                            AkIconButton('DeleteBin6Line', label: 'Șterge ${s['name']}', onTap: () => showAkSheet(context, builder: (ctx) => AkSheet(
                                  title: 'Ștergi sezonul?',
                                  footer: [
                                    AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
                                    AkButton('Șterge', kind: AkBtnKind.danger, onTap: () { Navigator.of(ctx).pop(); _remove(s); }),
                                  ],
                                  children: [Text('${s['name']} nu a început încă, așa că nu se pierd puncte.', style: akSub)],
                                ))),
                          ])
                        : _awaitsApproval(s)
                            ? PaPressable(onTap: () => context.push('/admin/leadership/${s['id']}'), child: const AkTag('De aprobat', kind: AkTagKind.am))
                            : PaPressable(onTap: () => context.push('/admin/leadership/${s['id']}'), child: const AkTag('Încheiat', kind: AkTagKind.plain)),
                  );
                },
              ),
            ]),
            if (_history.isNotEmpty) AkList(children: [
              for (final h in _history) AkRow(
                crossStart: true,
                leading: const AkIco('TrophyLine', tone: AkTone.am),
                body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(str(h['seasonName']), style: akLbl.copyWith(fontSize: 15)),
                  for (final w in (asList(h['winners'])..sort((a, b) => toInt(a['rank']).compareTo(toInt(b['rank'])))))
                    Text('#${w['rank']} ${w['fullName']} · ${w['role'] == 'student' ? 'student' : 'organizație'} · ${w['score']} p', style: akSub),
                ]),
              ),
            ]),
          ]),
        ]),
      ],
    ]);
  }
}

class _SeasonSheet extends StatefulWidget {
  const _SeasonSheet({required this.season, required this.onSaved});
  final Map<String, dynamic>? season;
  final VoidCallback onSaved;
  @override
  State<_SeasonSheet> createState() => _SeasonSheetState();
}

class _SeasonSheetState extends State<_SeasonSheet> {
  late final _name = TextEditingController(text: widget.season != null ? str(widget.season!['name']) : 'Sezon nou · ${DateTime.now().year}');
  late String _start = widget.season != null ? str(widget.season!['start_date']).substring(0, 10) : _today();
  late String _end = widget.season != null ? str(widget.season!['end_date']).substring(0, 10) : DateTime.now().toUtc().add(const Duration(days: 90)).toIso8601String().substring(0, 10);
  late bool _active = widget.season != null && truthy(widget.season!['is_active']);
  late bool _hasChampionship = widget.season != null && truthy(widget.season!['has_championship']);
  late int _minLevel = widget.season != null ? toInt(widget.season!['championship_min_level'], 2) : 2;
  bool get _championshipLocked => widget.season != null && truthy(widget.season!['orgs_published']);
  bool _busy = false;
  @override
  void dispose() { _name.dispose(); super.dispose(); }

  Future<void> _save() async {
    if (_name.text.trim().length < 2 || _start.isEmpty || _end.isEmpty || _end.compareTo(_start) < 0) { toast('Completează numele și o perioadă validă.', error: true); return; }
    setState(() => _busy = true);
    try {
      final body = {
        'name': _name.text.trim(),
        'startDate': _start,
        'endDate': _end,
        'isActive': _active,
        if (!_championshipLocked) ...{'hasChampionship': _hasChampionship, 'championshipMinLevel': _minLevel},
      };
      if (widget.season != null) {
        await api.put('/api/admin/seasons/${widget.season!['id']}', body);
      } else {
        await api.post('/api/admin/seasons', body);
      }
      toast(widget.season != null ? 'Sezonul a fost actualizat.' : 'Sezonul a fost creat.', success: true);
      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut salva sezonul.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: widget.season != null ? 'Editează sezonul' : 'Sezon nou',
        footer: [AkButton(_busy ? 'Se salvează…' : 'Salvează', enabled: !_busy, onTap: _save)],
        children: [
          AkField(label: 'Numele', child: AkInput(controller: _name, maxLength: 100, hint: 'Sezonul de toamnă')),
          Row(children: [
            Expanded(child: AkField(label: 'Începe pe', child: AkDateField(title: 'Începe pe', value: _start, max: _end.isEmpty ? null : _end, onChanged: (v) => setState(() => _start = v)))),
            const SizedBox(width: 10),
            Expanded(child: AkField(label: 'Se încheie pe', child: AkDateField(title: 'Se încheie pe', value: _end, min: _start.isEmpty ? null : _start, onChanged: (v) => setState(() => _end = v)))),
          ]),
          AkCheck(title: 'Sezonul activ', hint: 'Doar un sezon poate fi activ; punctele de sezon se adună în el.', value: _active, onChanged: (v) => setState(() => _active = v)),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AkCheck(
              title: 'Campionat între organizații',
              hint: 'Opțional. Probele (fizice, de cunoștințe…) le introduci tu; scorul final al organizațiilor = 30% platformă + 70% probe.',
              value: _hasChampionship,
              enabled: !_championshipLocked,
              onChanged: (v) => setState(() => _hasChampionship = v),
            ),
            ExpandableSection(
              open: _hasChampionship,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: AkField(
                  label: 'Nivelul minim ca să intre în campionat',
                  child: AkSelect(
                    title: 'Nivelul minim ca să intre în campionat',
                    value: '$_minLevel',
                    enabled: !_championshipLocked,
                    options: [for (final l in [1, 2, 3, 4, 5]) ('$l', 'Nivelul $l', false)],
                    onChanged: (v) => setState(() => _minLevel = int.parse(v)),
                  ),
                ),
              ),
            ),
          ]),
        ],
      );
}

class _EndSheet extends StatefulWidget {
  const _EndSheet({required this.season, required this.onEnded});
  final Map<String, dynamic> season;
  final VoidCallback onEnded;
  @override
  State<_EndSheet> createState() => _EndSheetState();
}

class _EndSheetState extends State<_EndSheet> {
  bool _busy = false, _done = false;
  Future<void> _end() async {
    setState(() => _busy = true);
    try {
      await api.post('/api/admin/seasons/${widget.season['id']}/end', {});
      if (mounted) setState(() => _done = true);
      widget.onEnded();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut încheia sezonul.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: _done ? 'Sezon încheiat' : 'Închei sezonul?',
        footer: _done
            ? [AkButton('Gata', onTap: () => Navigator.of(context).pop())]
            : [AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(context).pop()), AkButton(_busy ? 'Se încheie…' : 'Încheie sezonul', enabled: !_busy, onTap: _end)],
        children: _done
            ? [
                Text('Clasamentul final e înghețat. Verifică-l și aprobă-l: abia atunci primesc câștigătorii premiile.', style: akSub),
                AkButton('Verifică rezultatele', kind: AkBtnKind.soft, trailingIcon: 'ArrowRightSLine', onTap: () {
                  Navigator.of(context).pop();
                  context.push('/admin/leadership/${widget.season['id']}');
                }),
              ]
            : [
                Text('${widget.season['name']} se încheie azi: data de final devine data de azi și nu se mai adună puncte de sezon. Nu se poate anula.', style: akSub),
                AkNote(text: 'Nu se premiază nimic încă: rezultatele așteaptă aprobarea ta, separat pentru studenți și pentru organizații${truthy(widget.season['has_championship']) ? ' (după probele campionatului)' : ''}.'),
              ],
      );
}
