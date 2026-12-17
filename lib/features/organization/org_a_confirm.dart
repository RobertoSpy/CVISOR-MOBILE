import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'org_a_common.dart';
import '../../core/ui/motion.dart';

// app/(organization)/organization/opportunities/[id]/confirmare/page.tsx with
// features/organization/presence/PaConfirmAttendance.tsx and useConfirmationRoster.ts.

const _pageSize = 50;
const _maxSelected = 500;
const _good = .75, _low = .5;
const _tints = [Pa.b800, Pa.b600, Pa.e700, Pa.b500];

class OrgConfirmScreen extends ConsumerStatefulWidget {
  const OrgConfirmScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<OrgConfirmScreen> createState() => _OrgConfirmScreenState();
}

class _OrgConfirmScreenState extends ConsumerState<OrgConfirmScreen> {
  Map<String, dynamic>? _roster;
  List<Map<String, dynamic>> _pending = [], _done = [];
  bool _pendingMore = false, _doneMore = false, _loadError = false, _confirming = false;
  String? _loadingMore;
  final Map<int, Map<String, dynamic>> _selected = {};

  String get _url => '/api/organizations/opportunities/${widget.id}/confirmation-roster';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _page(String status, int offset, [Map<String, Object?> extra = const {}]) async =>
      asMap(await api.get(_url, {'limit': _pageSize, 'offset': offset, 'status': status, ...extra}));

  Future<void> _load() async {
    try {
      final r = await Future.wait([_page('pending', 0), _page('done', 0)]);
      if (mounted) { setState(() {
        _roster = {'is_program': r[0]['is_program'], 'meetings_held': r[0]['meetings_held'], 'accepted': r[0]['accepted'], 'present': r[0]['present']};
        _pending = asList(r[0]['participants']); _pendingMore = truthy(r[0]['hasMore']);
        _done = asList(r[1]['participants']); _doneMore = truthy(r[1]['hasMore']);
        _loadError = false;
      }); }
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    }
  }

  Future<void> _loadMore(String which) async {
    setState(() => _loadingMore = which);
    try {
      final list = which == 'pending' ? _pending : _done;
      final next = await _page(which, list.length);
      final add = asList(next['participants']).where((p) => !list.any((x) => x['userId'] == p['userId']));
      if (mounted) { setState(() {
        if (which == 'pending') { _pending = [..._pending, ...add]; _pendingMore = truthy(next['hasMore']); }
        else { _done = [..._done, ...add]; _doneMore = truthy(next['hasMore']); }
      }); }
    } catch (_) {
      toast('Nu am putut încărca lista.', error: true);
    } finally {
      if (mounted) setState(() => _loadingMore = null);
    }
  }

  bool get _isProgram => truthy(_roster?['is_program']);
  int get _held => toInt(_roster?['meetings_held']);
  int get _pendingTotal => _roster == null ? 0 : (toInt(_roster!['accepted']) - toInt(_roster!['present'])).clamp(0, 1 << 30);
  int _percent(int a) => _held > 0 ? (a / _held * 100).round() : 0;
  bool _isLow(Map<String, dynamic> p) => _isProgram && _held > 0 && toInt(p['attended']) / _held < _low;

  void _toggle(Map<String, dynamic> p) {
    final id = toInt(p['userId']);
    setState(() {
      if (_selected.containsKey(id)) {
        _selected.remove(id);
      } else if (_selected.length < _maxSelected) {
        _selected[id] = p;
      } else {
        toast('Poți confirma cel mult $_maxSelected de participanți odată.', error: true);
      }
    });
  }

  Future<void> _selectGood() async {
    try {
      final picked = <int, Map<String, dynamic>>{};
      for (var offset = 0; picked.length < _maxSelected; offset += 100) {
        final res = asMap(await api.get(_url, {'limit': 100, 'offset': offset, 'status': 'pending', 'minShare': _good}));
        for (final p in asList(res['participants'])) { if (picked.length < _maxSelected) picked[toInt(p['userId'])] = p; }
        if (!truthy(res['hasMore'])) break;
      }
      if (mounted) setState(() => _selected..clear()..addAll(picked));
    } catch (_) {
      toast('Nu am putut face selecția.', error: true);
    }
  }

  Future<bool> _confirm() async {
    final chosen = _selected.values.toList();
    if (chosen.isEmpty) return false;
    setState(() => _confirming = true);
    try {
      final r = asMap(await api.post('/api/organizations/opportunities/${widget.id}/confirm-participants',
          {'userIds': [for (final p in chosen) {'id': p['userId'], 'role': p['role']}]}));
      final what = _isProgram ? 'Programul' : 'Evenimentul';
      if (toInt(r['failed']) > 0) toast('${r['failed']} participanți nu au putut fi confirmați.', error: true);
      if (toInt(r['confirmed']) > 0) toast('Ai confirmat ${r['confirmed']} participanți. $what apare acum în CV-ul lor.', success: true);
      if (mounted) setState(() => _selected.clear());
      await _load();
      return true;
    } catch (e) {
      toast(e is ApiError && e.message != 'Something went wrong' ? e.message : 'Confirmarea nu a reușit.', error: true);
      return false;
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  void _review() {
    final d = ref.read(dictProvider);
    const c = 'orgApp.confirm';
    final chosen = _selected.values.toList();
    final low = chosen.where(_isLow).toList();
    showPaSheet(context, title: d.t('$c.sureTitle'), builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) => PopScope(canPop: !_confirming, child: OaStack(gap: 14, children: [
          Text(d.t(_isProgram ? '$c.sureProgram' : '$c.sureBody', {'n': chosen.length}), style: PaType.text(14, color: Pa.muted, height: 1.5)),
          if (low.isNotEmpty) PaNote(null, tone: PaNoteTone.amber, child: Text.rich(TextSpan(children: [
            TextSpan(text: low.length == 1 ? d.t('$c.lowOne') : d.t('$c.lowMany', {'n': low.length}), style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
            TextSpan(text: ' ${d.t('$c.lowBody')}'),
          ]))),
          Container(
            constraints: const BoxConstraints(maxHeight: 260), clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
            child: ListView.separated(
              shrinkWrap: true, itemCount: chosen.length,
              separatorBuilder: (_, _) => const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
              itemBuilder: (_, i) => Container(
                constraints: const BoxConstraints(minHeight: 48), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: Row(children: [
                  Expanded(child: Text(_name(chosen[i]), style: PaType.title.copyWith(color: Pa.ink))),
                  if (_isProgram) PaStatus(d.t('$c.of', {'n': toInt(chosen[i]['attended']), 'held': _held}), tone: _isLow(chosen[i]) ? PaStTone.warn : PaStTone.info),
                ]),
              ),
            ),
          ),
          Row(children: [
            PaButton(d.t('$c.back'), kind: PaBtnKind.soft, onTap: _confirming ? null : () => Navigator.of(ctx).pop()),
            const SizedBox(width: 10),
            Expanded(child: PaButton(_confirming ? d.t('$c.confirming') : d.t('$c.yes', {'n': chosen.length}), kind: PaBtnKind.em, block: true, onTap: _confirming ? null : () async {
              setSheet(() {});
              final ok = await _confirm();
              if (!ctx.mounted) return;
              if (ok) {
                Navigator.of(ctx).pop();
              } else {
                setSheet(() {});
              }
            })),
          ]),
        ]))));
  }

  String _name(Map<String, dynamic> p) => str(p['name']).isNotEmpty ? str(p['name']) : str(p['email']);

  Widget _av(String name, Color color, double size) => Container(width: size, height: size, alignment: Alignment.center,
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(14)),
      child: Text(name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join().isEmpty
          ? '?' : name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join(),
          style: PaType.av(14)));

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgApp.confirm';
    final title = str(asMap(ref.watch(swr(key('/api/organizations/opportunities/${widget.id}'))).value)['title']);
    final n = _selected.length;
    final cta = n == 0 ? d.t('$c.pick') : _isProgram ? d.t('$c.ctaProgram', {'n': n}) : n == 1 ? d.t('$c.ctaOne') : d.t('$c.cta', {'n': n});
    final r = _roster;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final page = PaPage(
      narrow: true,
      padding: EdgeInsets.fromLTRB(16, 16, 16, 140 + bottom),
      children: [
        Row(children: [
          PaBack(href: '/organization/opportunities/${widget.id}', label: d.t('$c.back'), history: false),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_isProgram ? d.t('$c.programTitle') : d.t('$c.title'), style: PaType.stitle),
            if (title.isNotEmpty) Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
          ])),
        ]),
        Text(_isProgram ? d.t('$c.programBody') : d.t('$c.body'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
        if (_loadError) PaCard(pad: true, child: Row(children: [
          Expanded(child: Text(d.t('$c.loadFailed'), style: PaType.sub)),
          const SizedBox(width: 10),
          PaButton(d.t('$c.retry'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _load),
        ])),
        if (r == null && !_loadError) const PaSkeleton(height: 240),
        if (r != null && _isProgram) Row(children: [
          Expanded(child: AnimatedNumberText(d.t('$c.held', {'n': _held}), style: PaType.text(13, weight: FontWeight.w600, color: Pa.muted))),
          if (_pendingTotal > 0 && _held > 0) PaLinkButton(d.t('$c.selectGood', {'pct': (_good * 100).round()}), onTap: _selectGood),
        ]),
        if (r != null)
          toInt(r['accepted']) == 0
              ? PaCard(pad: true, child: Text(d.t('$c.none'), style: PaType.sub))
              : _pendingTotal == 0
                  ? PaNote(d.t('$c.allDone'))
                  : PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      AnimatedReorderList<Map<String, dynamic>>(
                        items: _pending,
                        keyOf: (p) => toInt(p['userId']),
                        separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
                        itemBuilder: (_, p) {
                          final on = _selected.containsKey(toInt(p['userId']));
                          final share = _percent(toInt(p['attended']));
                          return Semantics(selected: on, child: Material(color: Colors.transparent, child: PressScale(child: InkWell(
                            onTap: () => _toggle(p), hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 62), padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              child: Row(children: [
                                OaPickBox(on: on),
                                const SizedBox(width: 12),
                                _av(_name(p), _tints[toInt(p['userId']) % _tints.length], 42),
                                const SizedBox(width: 12),
                                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(_name(p), style: PaType.title.copyWith(color: Pa.ink)),
                                  Text(_isProgram ? d.t('$c.of', {'n': toInt(p['attended']), 'held': _held}) : str(p['email']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
                                ])),
                                if (_isProgram) ...[const SizedBox(width: 12), PaStatus('$share%', tone: _isLow(p) ? PaStTone.warn : share >= _good * 100 ? PaStTone.ok : PaStTone.info)],
                              ]),
                            ),
                          ))));
                        },
                      ),
                      if (_pendingMore) Padding(padding: const EdgeInsets.all(12), child: PaButton(d.t('$c.more'), kind: PaBtnKind.soft, block: true, onTap: _loadingMore == 'pending' ? null : () => _loadMore('pending'))),
                    ])),
        if (r != null && toInt(r['present']) > 0) OaStack(children: [
          AnimatedNumberText(d.t('$c.already', {'n': toInt(r['present'])}), style: PaType.text(13, weight: FontWeight.w600, color: Pa.muted)),
          PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AnimatedReorderList<Map<String, dynamic>>(
              items: _done,
              keyOf: (p) => toInt(p['userId']),
              separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
              itemBuilder: (_, p) => PaRow(leading: _av(_name(p), Pa.e600, 40), title: _name(p), chevron: false, trailing: PaStatus(d.t('$c.inCv'), tone: PaStTone.ok)),
            ),
            if (_doneMore) Padding(padding: const EdgeInsets.all(12), child: PaButton(d.t('$c.more'), kind: PaBtnKind.soft, block: true, onTap: _loadingMore == 'done' ? null : () => _loadMore('done'))),
          ])),
        ]),
      ],
    );
    return Stack(children: [
      page,
      if (_pendingTotal > 0) Positioned(left: 16, right: 16, bottom: (ShellScope.tabbarOf(context) ? 96 : 16) + bottom, child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 608),
        child: PaRise(child: PaButton(cta, kind: PaBtnKind.em, size: PaBtnSize.lg, block: true, onTap: n == 0 ? null : _review)),
      ))),
    ]);
  }
}
