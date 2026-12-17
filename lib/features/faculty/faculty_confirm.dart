import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'faculty_ui.dart';
import '../../core/ui/motion.dart';

// app/(faculty)/faculty/posts/[id]/confirmare: PaConfirmAttendance and useConfirmationRoster
// (Org-Confirmare), the same confirmation as for organizations.

const _good = 0.75;
const _low = 0.5;
const _page = 50;
const _maxSelected = 500;

int _percent(int attended, int held) => held > 0 ? (attended / held * 100).round() : 0;
String _initials(String name) {
  final s = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first.toUpperCase()).join();
  return s.isEmpty ? '?' : s;
}

class FacultyConfirmScreen extends ConsumerStatefulWidget {
  const FacultyConfirmScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<FacultyConfirmScreen> createState() => _FacultyConfirmScreenState();
}

class _FacultyConfirmScreenState extends ConsumerState<FacultyConfirmScreen> {
  Map<String, dynamic>? _roster;
  List<Map<String, dynamic>> _pending = [], _done = [];
  bool _pendingMore = false, _doneMore = false, _loadError = false, _confirming = false;
  String? _loadingMore;
  final _selected = <int, Map<String, dynamic>>{};

  String get _url => '/api/organizations/opportunities/${widget.id}/confirmation-roster';
  bool get _isProgram => truthy(_roster?['is_program']);
  int get _held => toInt(_roster?['meetings_held']);
  int get _pendingTotal => _roster == null ? 0 : (toInt(_roster!['accepted']) - toInt(_roster!['present'])).clamp(0, 1 << 30);
  bool _isLow(Map<String, dynamic> p) => _isProgram && _held > 0 && toInt(p['attended']) / _held < _low;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<Map<String, dynamic>> _fetch(String status, int offset, [Map<String, Object?> extra = const {}]) async =>
      asMap(await api.get(_url, {'limit': _page, 'offset': offset, 'status': status, ...extra}));

  Future<void> _load() async {
    try {
      final r = await Future.wait([_fetch('pending', 0), _fetch('done', 0)]);
      if (!mounted) return;
      setState(() {
        _roster = {'is_program': r[0]['is_program'], 'meetings_held': r[0]['meetings_held'], 'accepted': r[0]['accepted'], 'present': r[0]['present']};
        _pending = asList(r[0]['participants']);
        _pendingMore = truthy(r[0]['hasMore']);
        _done = asList(r[1]['participants']);
        _doneMore = truthy(r[1]['hasMore']);
        _loadError = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    }
  }

  Future<void> _loadMore(String which) async {
    setState(() => _loadingMore = which);
    try {
      final list = which == 'pending' ? _pending : _done;
      final next = await _fetch(which, list.length);
      final add = asList(next['participants']).where((p) => !list.any((x) => x['userId'] == p['userId']));
      if (mounted) { setState(() {
        list.addAll(add);
        if (which == 'pending') { _pendingMore = truthy(next['hasMore']); } else { _doneMore = truthy(next['hasMore']); }
      }); }
    } catch (_) {
      toast('Nu am putut încărca lista.', error: true);
    } finally {
      if (mounted) setState(() => _loadingMore = null);
    }
  }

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

  // The server picks them, so it also covers people on pages not opened yet.
  Future<void> _selectGood() async {
    try {
      final picked = <int, Map<String, dynamic>>{};
      for (var offset = 0; picked.length < _maxSelected; offset += 100) {
        final res = asMap(await api.get(_url, {'limit': 100, 'offset': offset, 'status': 'pending', 'minShare': _good}));
        for (final p in asList(res['participants'])) {
          if (picked.length < _maxSelected) picked[toInt(p['userId'])] = p;
        }
        if (!truthy(res['hasMore'])) break;
      }
      if (mounted) setState(() { _selected..clear()..addAll(picked); });
    } catch (_) {
      toast('Nu am putut face selecția.', error: true);
    }
  }

  Future<bool> _confirmSelected() async {
    final chosen = _selected.values.toList();
    if (chosen.isEmpty) return false;
    setState(() => _confirming = true);
    try {
      final result = asMap(await api.post('/api/organizations/opportunities/${widget.id}/confirm-participants', {
        'userIds': [for (final p in chosen) {'id': p['userId'], 'role': p['role']}],
      }));
      final what = _isProgram ? 'Programul' : 'Evenimentul';
      if (toInt(result['failed']) > 0) toast('${result['failed']} participanți nu au putut fi confirmați.', error: true);
      if (toInt(result['confirmed']) > 0) toast('Ai confirmat ${result['confirmed']} participanți. $what apare acum în CV-ul lor.', success: true);
      if (mounted) setState(() => _selected.clear());
      await _load();
      return true;
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Confirmarea nu a reușit.', error: true);
      return false;
    } finally {
      if (mounted) setState(() => _confirming = false);
    }
  }

  void _review() {
    final d = ref.read(dictProvider);
    showFacSheet(context, builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      String c(String k, [Map<String, Object?> v = const {}]) => d.t('orgApp.confirm.$k', v);
      final chosen = _selected.values.toList();
      final low = chosen.where(_isLow).toList();
      return PopScope(
        canPop: !_confirming,
        child: FacStack(gap: 14, children: [
          FacSheetHead(title: c('sureTitle'), onClose: _confirming ? () {} : null),
          Text(c(_isProgram ? 'sureProgram' : 'sureBody', {'n': chosen.length}), style: PaType.text(14, color: Pa.muted, height: 1.5)),
          if (low.isNotEmpty) PaNote(null, tone: PaNoteTone.amber, child: Text.rich(TextSpan(children: [
            TextSpan(text: low.length == 1 ? c('lowOne') : c('lowMany', {'n': low.length}), style: const TextStyle(fontWeight: FontWeight.w700)),
            TextSpan(text: ' ${c('lowBody')}'),
          ]))),
          Container(
            constraints: const BoxConstraints(maxHeight: 260),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
            child: ListView(shrinkWrap: true, padding: EdgeInsets.zero, children: [
              for (final (i, p) in chosen.indexed) ...[
                if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
                FacRow(minHeight: 48, title: str(p['name']).isNotEmpty ? str(p['name']) : str(p['email']),
                    trailing: _isProgram ? PaStatus(c('of', {'n': toInt(p['attended']), 'held': _held}), tone: _isLow(p) ? PaStTone.warn : PaStTone.info) : null),
              ],
            ]),
          ),
          Row(children: [
            PaButton(c('back'), kind: PaBtnKind.soft, onTap: _confirming ? null : () => Navigator.of(ctx).pop()),
            const SizedBox(width: 10),
            Expanded(child: PaButton(_confirming ? c('confirming') : c('yes', {'n': chosen.length}), kind: PaBtnKind.em, block: true,
                onTap: _confirming ? null : () async {
                  final run = _confirmSelected();
                  setSheet(() {});
                  final ok = await run;
                  if (ok && ctx.mounted) Navigator.of(ctx).pop();
                  if (ctx.mounted) setSheet(() {});
                })),
          ]),
        ]),
      );
    }));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String c(String k, [Map<String, Object?> v = const {}]) => d.t('orgApp.confirm.$k', v);
    final post = asMap(ref.watch(swr(key('/api/faculty/opportunities/${widget.id}'))).value);
    final title = str(post['title']);
    final n = _selected.length;
    final cta = n == 0 ? c('pick') : _isProgram ? c('ctaProgram', {'n': n}) : n == 1 ? c('ctaOne') : c('cta', {'n': n});
    final roster = _roster;

    final children = <Widget>[
      Row(children: [
        PaBack(href: '/faculty/posts/${widget.id}', label: c('back')),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_isProgram ? c('programTitle') : c('title'), style: PaType.disp(30, height: .95, tracking: -.02)),
          if (title.isNotEmpty) Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: PaType.sub),
        ])),
      ]),
      Text(_isProgram ? c('programBody') : c('body'), style: PaType.sub.copyWith(fontSize: 14, height: 1.5)),
      if (_loadError) PaCard(pad: true, child: Row(children: [
        Expanded(child: Text(c('loadFailed'), style: PaType.sub)),
        const SizedBox(width: 10),
        PaButton(c('retry'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _load),
      ])),
      if (roster == null && !_loadError) const PaSkeleton(height: 240),
      if (roster != null) ...[
        if (_isProgram) Row(children: [
          Expanded(child: AnimatedNumberText(c('held', {'n': _held}), style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink))),
          if (_pendingTotal > 0 && _held > 0) PaLinkButton(c('selectGood', {'pct': (_good * 100).round()}), onTap: _selectGood),
        ]),
        if (toInt(roster['accepted']) == 0)
          PaCard(pad: true, child: Text(c('none'), style: PaType.sub))
        else if (_pendingTotal == 0)
          PaNote(c('allDone'))
        else
          PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, p) in _pending.indexed) ...[
              if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
              PaRise(index: i % 5, child: _PickRow(
                on: _selected.containsKey(toInt(p['userId'])),
                onTap: () => _toggle(p),
                avatar: FacAv(text: _initials(str(p['name']).isNotEmpty ? str(p['name']) : str(p['email'])), color: facTints[i % facTints.length]),
                title: str(p['name']).isNotEmpty ? str(p['name']) : str(p['email']),
                sub: _isProgram ? c('of', {'n': toInt(p['attended']), 'held': _held}) : str(p['email']),
                trailing: _isProgram ? Builder(builder: (_) {
                  final share = _percent(toInt(p['attended']), _held);
                  return PaStatus('$share%', tone: _isLow(p) ? PaStTone.warn : share >= _good * 100 ? PaStTone.ok : PaStTone.info);
                }) : null,
              )),
            ],
            if (_pendingMore) Padding(padding: const EdgeInsets.all(12),
                child: PaButton(c('more'), kind: PaBtnKind.soft, onTap: _loadingMore == 'pending' ? null : () => _loadMore('pending'))),
          ])),
        if (toInt(roster['present']) > 0) FacStack(children: [
          AnimatedNumberText(c('already', {'n': roster['present']}), style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
          PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, p) in _done.indexed) ...[
              if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
              FacRow(
                leading: FacAv(text: _initials(str(p['name']).isNotEmpty ? str(p['name']) : str(p['email'])), size: 40, color: Pa.e600),
                title: str(p['name']).isNotEmpty ? str(p['name']) : str(p['email']),
                trailing: PaStatus(c('inCv'), tone: PaStTone.ok),
              ),
            ],
            if (_doneMore) Padding(padding: const EdgeInsets.all(12),
                child: PaButton(c('more'), kind: PaBtnKind.soft, onTap: _loadingMore == 'done' ? null : () => _loadMore('done'))),
          ])),
        ]),
      ],
    ];

    final bottom = MediaQuery.paddingOf(context).bottom;
    final tab = ShellScope.tabbarOf(context);
    return Stack(children: [
      PaPage(narrow: true, onRefresh: _load,
          padding: EdgeInsets.fromLTRB(16, 16, 16, 140 + bottom), children: children),
      if (_pendingTotal > 0) Positioned(
        left: 16, right: 16, bottom: (tab ? 96 : 16) + bottom,
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 608), child: PaRise(
          child: PaButton(cta, kind: PaBtnKind.em, size: PaBtnSize.lg, block: true, onTap: n == 0 ? null : _review),
        ))),
      ),
    ]);
  }
}

/// `.pickrow`: the tick box, the avatar, name and line, and an optional pill.
class _PickRow extends StatelessWidget {
  const _PickRow({required this.on, required this.onTap, required this.avatar, required this.title, required this.sub, this.trailing});
  final bool on;
  final VoidCallback onTap;
  final Widget avatar;
  final String title, sub;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: on,
        child: Material(color: Colors.transparent, child: PressScale(child: InkWell(
          onTap: onTap, hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(minHeight: 62),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(children: [
              TickBox(on: on),
              const SizedBox(width: 12),
              avatar,
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: PaType.title.copyWith(color: Pa.ink)),
                Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: PaType.sub),
              ])),
              if (trailing != null) ...[const SizedBox(width: 12), trailing!],
            ]),
          ),
        ))),
      );
}

/// `.box`: 26 square (radius 9, 2px b300 border, white); ticked: e500 with a white check.
class TickBox extends StatelessWidget {
  const TickBox({super.key, required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        width: 26, height: 26,
        decoration: BoxDecoration(color: on ? Pa.e500 : Colors.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: on ? Pa.e500 : Pa.b300, width: 2)),
        child: Center(
          child: MorphIcon(
            child: on
                ? const PaIcon('check', key: ValueKey('on'), size: 15, color: Colors.white, strokeWidth: 2.6)
                : const SizedBox.shrink(key: ValueKey('off')),
          ),
        ),
      );
}
