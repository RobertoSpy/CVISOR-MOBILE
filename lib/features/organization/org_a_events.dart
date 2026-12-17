import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../common/badges.dart';
import '../student/student_common.dart' show LoadError;
import 'org_a_common.dart';
import 'org_a_modals.dart';
import 'org_a_publish.dart';
import 'org_meeting_series.dart';

// app/(organization)/organization/opportunities/page.tsx: the organization's events and the others'
// (Explore), the filters, deleting, and the publish / edit flow (?new=1, ?edit=<id>).

const _page = 12;
const _explorePage = 100;
const _exploreMaxPages = 10;

class OrgEventsScreen extends ConsumerStatefulWidget {
  const OrgEventsScreen({super.key, this.view, this.wantsNew = false, this.wantsMeeting = false, this.editId});
  /// A meeting asked for from the register: the publish flow opens past the choice of kind.
  final bool wantsMeeting;
  final String? view;
  final bool wantsNew;
  final String? editId;
  @override
  ConsumerState<OrgEventsScreen> createState() => _OrgEventsScreenState();
}

class _OrgEventsScreenState extends ConsumerState<OrgEventsScreen> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  late String _view = widget.view == 'explore' ? 'explore' : 'mine';
  String _query = '';
  List<String> _cats = [];
  String _when = 'any';
  String _orgType = 'all';
  String _status = 'active';
  int _shown = _page;

  List<Map<String, dynamic>> _mine = [];
  bool _loading = true, _loadFailed = false;
  int _loadId = 0;
  bool _loadedOnce = false;

  List<Map<String, dynamic>>? _explore;
  bool _exploreFailed = false, _exploreLoading = false;
  Map<String, String?> _orgTypeByName = {};

  final _createForm = OaForm();
  final _editForm = OaForm();
  bool _newHandled = false, _editHandled = false;

  @override
  void initState() {
    super.initState();
    _load();
    orgEventsChanged.addListener(_load);
  }

  @override
  void dispose() { _undo.dispose(); 
    orgEventsChanged.removeListener(_load);
    _createForm.dispose();
    _editForm.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = ++_loadId;
    setState(() { _loading = true; _loadFailed = false; });
    try {
      final data = await api.get('/api/organizations/opportunities', {'status': _status});
      if (id != _loadId || !mounted) return;
      setState(() => _mine = asList(data));
    } catch (_) {
      if (id != _loadId || !mounted) return;
      setState(() { _mine = []; _loadFailed = true; });
    } finally {
      if (id == _loadId && mounted) {
        setState(() => _loading = false);
        if (!_loadedOnce) { _loadedOnce = true; _maybeOpenEdit(); }
      }
    }
  }

  /// Explore reads every page (100 at a time, up to 1000 events), so search and filters run on the whole list.
  Future<void> _loadExplore() async {
    if (_exploreLoading) return;
    setState(() { _exploreLoading = true; _exploreFailed = false; });
    try {
      final all = <Map<String, dynamic>>[];
      for (var page = 1; page <= _exploreMaxPages; page++) {
        final rows = await api.get('/api/organizations/opportunities/explore', {'page': page, 'limit': _explorePage});
        all.addAll(asList(rows));
        if (rows is! List || rows.length < _explorePage) break;
      }
      if (mounted) setState(() => _explore = all);
    } catch (_) {
      if (mounted) setState(() => _exploreFailed = true);
    } finally {
      if (mounted) setState(() => _exploreLoading = false);
    }
    try {
      final orgs = asList(asMap(await api.get('/api/organizations/users/all'))['organizations']);
      if (mounted) setState(() => _orgTypeByName = {for (final o in orgs) str(o['name']): o['orgType']?.toString()});
    } catch (_) {}
  }

  Map<String, dynamic> get _profile {
    final k = profileKey(Role.organization);
    return k == null ? const {} : asMap(ref.read(swr(k)).value);
  }

  bool _locked(Map<String, dynamic> p) => toDouble(p['completionPercentage'] ?? 100) < organizationCompletionThreshold;
  bool _pending(Map<String, dynamic> p) => p['is_verified'] == false;

  Future<List<Map<String, dynamic>>> _departments() async {
    try {
      final data = await api.get('/api/departments/org');
      return data is List ? asList(data) : asList(asMap(data)['departments']);
    } catch (_) {
      return const [];
    }
  }

  String _orgBanner(Map<String, dynamic> p) => str(p['bannerUrl']).isNotEmpty ? str(p['bannerUrl']) : str(p['banner_url']);

  void _maybeOpenNew(Map<String, dynamic> profile) {
    if (!(widget.wantsNew || widget.wantsMeeting) || _newHandled || profile.isEmpty) return;
    _newHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final d = ref.read(dictProvider);
      if (!_locked(profile) && !_pending(profile)) {
        _openCreate();
      } else {
        toast(_pending(profile) ? d.t('orgApp.events.publishPending') : d.t('orgApp.events.publishLocked', {'threshold': organizationCompletionThreshold}), error: true);
      }
    });
  }

  void _maybeOpenEdit() {
    final id = widget.editId;
    if (id == null || _editHandled) return;
    _editHandled = true;
    final target = _mine.where((o) => '${o['id']}' == id).firstOrNull;
    final p = _profile;
    if (target != null && !_locked(p) && !_pending(p)) _openEdit(target);
  }

  Future<void> _openCreate() async {
    final deps = await _departments();
    if (!mounted) return;
    if (widget.wantsMeeting) _createForm.pickType('sedinta', _orgBanner(_profile));
    await openPublishFlow(context, mode: 'create', form: _createForm, departments: deps, orgBanner: _orgBanner(_profile), startAt: widget.wantsMeeting ? 1 : 0, onSubmit: () async {
      final created = await oaCreateEvent(_createForm, onBadges: _celebrate, d: ref.read(dictProvider));
      if (created == null) return false;
      if (mounted) setState(() => _mine = [created, ..._mine]);
      revalidate(ref, key('/api/organizations/opportunities'));
      return true;
    });
  }

  void _celebrate(List<Map<String, dynamic>> badges) {
    final first = badges.first;
    final code = str(first['code']);
    final name = badgeName(code, fallback: first['name']?.toString());
    if (!mounted) return;
    showBadgeUnlock(context, code: code, emoji: badgeEmoji(code), name: name, message: 'Felicitări! Ai deblocat: $name');
  }

  /// startEdit: a meeting of a running series asks "only this one" or "this one and the next ones" first; a stopped
  /// series does not (the meeting is then edited as one on its own, and may start a new one).
  Future<void> _openEdit(Map<String, dynamic> opp) async {
    final d = ref.read(dictProvider);
    final seriesId = opp['type'] == 'sedinta' && opp['meeting_series_id'] != null ? toInt(opp['meeting_series_id']) : null;
    Map<String, dynamic>? series;
    var scope = 'one';
    if (seriesId != null) {
      try {
        series = await MeetingSeriesApi.get(seriesId);
      } catch (_) {
        toast(d.t('$msCopy.failed'), error: true);
        return;
      }
      if (!mounted) return;
      if (isOpenSeries(series)) {
        final picked = await askSeriesScope(context, d);
        if (picked == null || !mounted) return;
        scope = picked;
      }
    }
    var departments = <int>[];
    if (opp['type'] == 'recrutare') {
      try {
        final data = asMap(await api.get('/api/departments/opportunity/${opp['id']}'));
        departments = asList(data['departments']).map((x) => toInt(x['id'])).toList();
      } catch (_) {
        toast('Nu am putut încărca departamentele recrutării. Încearcă din nou.', error: true);
        return;
      }
    }
    _editForm.fill(opp, departments);
    _editForm.fillSeries(isOpenSeries(series) ? series : null, scope);
    final deps = await _departments();
    if (!mounted) return;
    final id = opp['id'];
    await openPublishFlow(context, mode: 'edit', form: _editForm, departments: deps, onSubmit: () async {
      Map<String, dynamic>? added;
      final saved = await oaUpdateEvent(id, _editForm, original: opp, d: d, onAdded: (next) => added = next);
      if (saved == null) return false;
      if (mounted) setState(() => _mine = [?added, for (final o in _mine) toInt(o['id']) == toInt(id) ? saved : o]);
      revalidate(ref, key('/api/organizations/opportunities'));
      return true;
    });
  }

  Future<void> _delete(Map<String, dynamic> opp) async {
    final d = ref.read(dictProvider);
    const e = 'orgApp.events';
    final ok = await showPaSheet<bool>(context, title: d.t('$e.deleteTitle'), builder: (ctx) => OaStack(gap: 14, children: [
          Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
              child: Text(str(opp['title']), style: PaType.text(16, weight: FontWeight.w700, color: Pa.ink))),
          Text(d.t('$e.deleteBody'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
          Row(children: [
            PaButton(d.t('$e.cancel'), kind: PaBtnKind.soft, onTap: () => Navigator.of(ctx).pop(false)),
            const SizedBox(width: 10),
            Expanded(child: PaButton(d.t('$e.deleteConfirm'), kind: PaBtnKind.red, block: true, onTap: () => Navigator.of(ctx).pop(true))),
          ]),
        ]));
    if (ok != true) return;
    if (!mounted) return;
    _undo.remove(context, toInt(opp['id']), message: 'Oportunitate ștearsă', undoLabel: d.isEn ? 'Undo' : 'Anulează',
        onError: (_) => toast('Eroare la ștergere', error: true),
        commit: () async {
          await api.delete('/api/organizations/opportunities/${opp['id']}');
          if (!mounted) return;
          setState(() => _mine = _mine.where((o) => toInt(o['id']) != toInt(opp['id'])).toList());
          revalidate(ref, key('/api/organizations/opportunities'));
        });
  }

  List<Map<String, dynamic>> _visible() {
    final isMine = _view == 'mine';
    final source = isMine ? _mine : (_explore ?? const []);
    final q = oaFold(_query.trim());
    return source.where((o) {
      final matchCat = _cats.isEmpty || _cats.contains(o['type']) || (_cats.contains('program') && truthy(o['is_program']));
      final matchText = q.isEmpty || oaFold('${o['title']} ${o['organization_name'] ?? ''} ${o['org_name'] ?? ''}').contains(q);
      final matchOrg = isMine || _orgType == 'all' || _orgTypeByName[str(o['organization_name'])] == _orgType;
      return matchCat && matchText && matchOrg && oaInRange(o, _when);
    }).toList();
  }

  int get _filterCount => _cats.length + (_when != 'any' ? 1 : 0) + (_view != 'mine' && _orgType != 'all' ? 1 : 0);

  void _resetFilters() {
    final statusChanged = _status != 'active';
    setState(() { _cats = []; _when = 'any'; _orgType = 'all'; _status = 'active'; _shown = _page; });
    if (statusChanged) _load();
  }

  void _openFilters() {
    final d = ref.read(dictProvider);
    const e = 'orgApp.events';
    const so = 'studentOrganizations';
    showPaSheet(context, title: d.t('$e.filters'), builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      void update(VoidCallback fn) { setState(() { fn(); _shown = _page; }); setSheet(() {}); }
      final isMine = _view == 'mine';
      final categories = [
        ('petrecere', d.t('$e.parties')), ('autodezvoltare', d.t('$e.selfDev')), ('recrutare', d.t('$e.recruitments')),
        ('anunt', d.t('$e.announcements')), ('program', d.t('$e.programs')), if (isMine) ('sedinta', d.t('$e.meetings')),
      ];
      final orgTypes = [
        ('all', d.t('$so.allOrganizations')), ('student_association', d.t('$so.studentAssociations')), ('ngo', d.t('$so.ngos')),
        ('public_institution', d.t('$so.publicInstitutions')), ('company', d.t('$so.companies')),
      ];
      final whens = [('week', d.t('$e.week')), ('any', d.t('$e.any')), ('month', d.t('$e.month'))];
      return OaStack(gap: 14, children: [
        OaStack(children: [
          OaLbl(d.t('$e.category')),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (id, label) in categories) PaChip(label, selected: _cats.contains(id), onTap: () => update(() => _cats = _cats.contains(id) ? _cats.where((c) => c != id).toList() : [..._cats, id])),
          ]),
        ]),
        if (!isMine) OaStack(children: [
          OaLbl(d.t('$e.orgType')),
          SlidingGroup(
            index: orgTypes.indexWhere((t) => t.$1 == _orgType),
            count: orgTypes.length,
            indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
            tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
            builder: (_, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
              for (var i = 0; i < orgTypes.length; i++) tab(i, Semantics(
                selected: _orgType == orgTypes[i].$1,
                child: PaPressable(
                  onTap: () => update(() => _orgType = orgTypes[i].$1),
                  scale: 0.96,
                  semanticLabel: orgTypes[i].$2,
                  child: Container(
                    height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                    child: Text(orgTypes[i].$2, style: PaType.text(14, weight: FontWeight.w600, color: _orgType == orgTypes[i].$1 ? Colors.white : Pa.b800, height: 1)),
                  ),
                ),
              )),
            ]),
          ),
        ]),
        OaStack(children: [
          OaLbl(d.t('$e.when')),
          PaSegmented(items: [for (final w in whens) w.$2], index: whens.indexWhere((w) => w.$1 == _when), onChanged: (i) => update(() => _when = whens[i].$1)),
        ]),
        Row(children: [
          PaButton(d.t('$e.reset'), kind: PaBtnKind.soft, onTap: () { _resetFilters(); setSheet(() {}); }),
          const SizedBox(width: 10),
          Expanded(child: PaButton(d.t('$e.show', {'n': _visible().length}), block: true, onTap: () => Navigator.of(ctx).pop())),
        ]),
      ]);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const e = 'orgApp.events';
    final pk = profileKey(Role.organization);
    final profileV = pk == null ? null : ref.watch(swr(pk));
    final profile = asMap(profileV?.value);
    _maybeOpenNew(profileV?.hasValue == true ? profile : const {});
    final locked = _locked(profile);
    final pending = _pending(profile);
    final isMine = _view == 'mine';
    if (!isMine && !locked && _explore == null && !_exploreLoading && !_exploreFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _loadExplore(); });
    }
    final visible = _visible();
    final listLoading = isMine ? _loading : (_explore == null && !_exploreFailed);
    final failed = isMine ? _loadFailed : _exploreFailed;
    final q = _query.trim();
    final countText = visible.length == 1 ? d.t('$e.countOne') : d.t('$e.count', {'n': visible.length});
    final source = isMine ? _mine : (_explore ?? const []);

    Widget list;
    if (failed) {
      list = LoadError(message: d.t('orgOpportunities.loadFailed'), retry: d.t('common.retry'), onRetry: () => isMine ? _load() : _loadExplore());
    } else if (listLoading) {
      list = const OaStack(gap: 12, children: [PaSkeleton(height: 230), PaSkeleton(height: 230), PaSkeleton(height: 230)]);
    } else if (visible.isEmpty) {
      list = Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text(
          isMine && source.isEmpty && _filterCount == 0 && q.isEmpty ? d.t('$e.emptyMine') : d.t('$e.empty'),
          textAlign: TextAlign.center, style: PaType.text(14, color: Pa.muted, height: 1.4)));
    } else {
      list = OaStack(gap: 14, children: [
        AnimatedReorderList<Map<String, dynamic>>(
          items: _undo.visible(visible, (o) => toInt(o['id'])).take(_shown).toList(), keyOf: (o) => toInt(o['id']), spacing: 12,
          itemBuilder: (context, o) => OaEventCard(
            key: ValueKey('${o['id']}'), event: o, own: isMine, canEdit: !pending,
            onEdit: () => _openEdit(o), onDelete: () => _delete(o),
          ),
        ),
        if (visible.length > _shown) PaButton(d.t('$e.more'), kind: PaBtnKind.soft, block: true, onTap: () => setState(() => _shown += _page)),
      ]);
    }

    return PaPage(
      onRefresh: () async {
        if (pk != null) revalidate(ref, pk);
        if (isMine) {
          await _load();
        } else {
          if (mounted) setState(() => _explore = null);
          await _loadExplore();
        }
      },
      children: [
        Text(d.t('$e.title'), style: PaType.h1),
        if (pending) PaNote(null, tone: PaNoteTone.amber, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.t('$e.pendingTitle'), style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
          const SizedBox(height: 2),
          Text(d.t('$e.pendingBody')),
        ])),
        Semantics(label: d.t('$e.title'), child: PaSegmented(items: [d.t('$e.mine'), d.t('$e.explore')], index: isMine ? 0 : 1, onChanged: (i) => setState(() {
          _view = i == 0 ? 'mine' : 'explore';
          _cats = [];
          _shown = _page;
        }))),
        if (!isMine && locked)
          OaPane(key: const ValueKey('locked'), child: PaCard(pad: true, child: OaStack(gap: 12, cross: CrossAxisAlignment.start, children: [
            const PaIco('lock'),
            Text(d.t('$e.exploreLocked', {'threshold': organizationCompletionThreshold}), style: PaType.text(14, color: Pa.muted, height: 1.4)),
            PaButton(d.t('$e.completeProfile'), size: PaBtnSize.sm, onTap: () => context.go('/organization/profile')),
          ])))
        else
          DirectionalSwitcher(index: _view == 'mine' ? 0 : 1, child: OaStack(gap: 14, children: [
            Row(children: [
              Expanded(child: PaSearchField(key: ValueKey('search-$_view'), hint: isMine ? d.t('$e.searchMine') : d.t('$e.searchExplore'),
                  onChanged: (v) => setState(() { _query = v; _shown = _page; }))),
              if (isMine) ...[
                const SizedBox(width: 8),
                _TallChip(label: d.t('$e.archived'), icon: 'clock', selected: _status == 'archived', onTap: () {
                  setState(() { _status = _status == 'archived' ? 'active' : 'archived'; _shown = _page; });
                  _load();
                }),
              ],
              const SizedBox(width: 8),
              _FilterButton(count: _filterCount, label: _filterCount > 0 ? d.t('$e.filtersActive', {'n': _filterCount}) : d.t('$e.filters'), onTap: _openFilters),
            ]),
            if (!isMine) Text(d.t('$e.exploreNote'), style: PaType.text(13, color: Pa.muted, height: 1.45)),
            if (isMine && _status == 'archived') Text(d.t('$e.archNote'), style: PaType.text(13, color: Pa.muted, height: 1.45)),
            if (_filterCount > 0) Row(children: [
              Expanded(child: AnimatedNumberText(countText, style: PaType.sub)),
              PaLinkButton(d.t('$e.clearFilters'), onTap: _resetFilters),
            ]),
            list,
          ])),
      ],
    );
  }
}

/// `.chip` 48 tall with its icon (the "Arhivate" toggle next to the search).
class _TallChip extends StatelessWidget {
  const _TallChip({required this.label, required this.icon, required this.selected, required this.onTap});
  final String label, icon;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(selected: selected, child: PaPressable(
        onTap: onTap, scale: .96, semanticLabel: label,
        child: Container(
          height: 48, padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(color: selected ? null : Colors.white, gradient: selected ? Pa.chipGradient : null, borderRadius: BorderRadius.circular(999),
              border: Border.all(color: selected ? Colors.transparent : Pa.b100)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            PaIcon(icon, size: 16, color: selected ? Colors.white : Pa.b800),
            const SizedBox(width: 6),
            Text(label, style: PaType.text(14, weight: FontWeight.w600, color: selected ? Colors.white : Pa.b800, height: 1)),
          ]),
        ),
      ));
}

/// `.iconbtn` 48 square with the filter icon and the dot when filters are on.
class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.label, required this.onTap});
  final int count;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap, semanticLabel: label,
        child: Container(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: Pa.shadow),
          child: RevealLabel(
            label: label, size: 48, onTap: onTap, color: Pa.ink,
            icon: SizedBox(width: 48, height: 48, child: Stack(children: [
              const Center(child: PaIcon('filter', size: 22, color: Pa.ink)),
              if (count > 0) const Positioned(top: 9, right: 10, child: PaDot()),
            ])),
          ),
        ),
      );
}
