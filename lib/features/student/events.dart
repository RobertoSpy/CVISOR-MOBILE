import '../../core/ui/motion.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../shells.dart';
import 'event_card.dart';
import 'student_common.dart';

// app/(student)/app/opportunities/page.tsx: the Events tab (events, organizations, city, filters).

const _cityKey = 'cvisor:student_city';
String fold(String s) => s.toLowerCase()
    .replaceAll(RegExp('[ăâáà]'), 'a').replaceAll(RegExp('[îí]'), 'i').replaceAll(RegExp('[șş]'), 's').replaceAll(RegExp('[țţ]'), 't').replaceAll(RegExp('[éè]'), 'e');

class StudentEventsScreen extends ConsumerStatefulWidget {
  const StudentEventsScreen({super.key, required this.view});
  final String view;
  @override
  ConsumerState<StudentEventsScreen> createState() => _StudentEventsScreenState();
}

class _StudentEventsScreenState extends ConsumerState<StudentEventsScreen> {
  String _city = '';
  final _query = TextEditingController();
  String _debounced = '';
  Timer? _deb;
  List<String> _category = [];
  String _when = '';
  bool _canJoin = false, _savedOnly = false;
  int _page = 1;
  List<Map<String, dynamic>> _items = [];
  int _total = 0;
  bool _loading = true, _error = false;
  int _req = 0;

  // One organization's events, picked in the filters sheet; only events of followed organizations.
  ({String id, String name})? _org;
  bool _followedOnly = false;

  // Organizations: paged and filtered by the server, like the events.
  final _orgQuery = TextEditingController();
  String _orgDebounced = '';
  Timer? _orgDeb;
  List<String> _faculty = [], _orgType = [];
  bool _recruiting = false, _followingOnly = false;
  final Map<String, bool> _followOverride = {};
  int _orgPage = 1;
  List<Map<String, dynamic>> _orgList = [];
  int _orgTotal = 0;
  List<String> _faculties = [];
  bool _orgLoading = true, _orgError = false, _orgStarted = false;
  int _orgReq = 0;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) { if (mounted) { setState(() => _city = p.getString(_cityKey) ?? ''); _load(reset: true); } });
    _query.addListener(() {
      _deb?.cancel();
      _deb = Timer(const Duration(milliseconds: 300), () { if (_query.text.trim() != _debounced) { _debounced = _query.text.trim(); _load(reset: true); } });
    });
    _orgQuery.addListener(() {
      _orgDeb?.cancel();
      _orgDeb = Timer(const Duration(milliseconds: 300), () { if (_orgQuery.text.trim() != _orgDebounced) { _orgDebounced = _orgQuery.text.trim(); _loadOrgs(reset: true); } });
    });
  }

  @override
  void dispose() { _deb?.cancel(); _orgDeb?.cancel(); _query.dispose(); _orgQuery.dispose(); super.dispose(); }

  void _pickCity(String name) {
    setState(() => _city = name);
    SharedPreferences.getInstance().then((p) => p.setString(_cityKey, name));
    _load(reset: true);
    if (_orgStarted) _loadOrgs(reset: true);
  }

  /// GET /api/organizations/users/all, a page of 12 with the filters; new filters start again from the first page.
  Future<void> _loadOrgs({bool reset = false}) async {
    _orgStarted = true;
    if (reset) _orgPage = 1;
    final page = _orgPage;
    final r = ++_orgReq;
    setState(() { _orgLoading = true; _orgError = false; });
    final q = <String, Object?>{
      'page': page, 'limit': 12,
      if (_orgDebounced.isNotEmpty) 'q': _orgDebounced,
      if (_faculty.isNotEmpty) 'faculties': _faculty.join(','),
      if (_orgType.isNotEmpty) 'orgTypes': _orgType.join(','),
      if (_recruiting) 'recruiting': 'true',
      if (_followingOnly) 'following': 'true',
      if (_city.isNotEmpty) 'city': _city,
    };
    try {
      final res = asMap(await api.get('/api/organizations/users/all', q));
      if (r != _orgReq || !mounted) return;
      final rows = asList(res['items']);
      setState(() {
        _orgList = page == 1 ? rows : [..._orgList, ...rows.where((x) => !_orgList.any((p) => p['id'] == x['id']))];
        _orgTotal = toInt(res['total']);
        if (res['faculties'] is List) _faculties = [for (final f in res['faculties'] as List) '$f'];
      });
    } catch (_) {
      if (r == _orgReq && mounted) setState(() => _orgError = true);
    } finally {
      if (r == _orgReq && mounted) setState(() => _orgLoading = false);
    }
  }

  Map<String, Object?> _eventQuery(int page) {
    final types = _category.where((x) => x != 'program' && x != 'all').toList();
    final q = <String, Object?>{
      'limit': 12, 'page': page,
      if (_debounced.isNotEmpty) 'q': _debounced,
      if (types.isNotEmpty) 'types': types.join(','),
      if (_category.contains('program')) 'program': 'true',
      if (_when.isNotEmpty) 'window': _when,
      if (_canJoin && !isVerifiedStudent(ref)) 'audience': 'all',
      if (_city.isNotEmpty) 'city': _city,
      if (_savedOnly) 'saved': 'true',
      if (_org != null) 'orgId': _org!.id,
      if (_followedOnly) 'following': 'true',
    };
    return q;
  }

  // Under "saved only", an unsaved event leaves once the server said so; the empty card waits for it to be gone.
  bool _emptying = false;
  Future<void> _dropUnsaved(Object? id) async {
    if (!mounted || !_savedOnly) return;
    final more = _items.length < _total;
    final req = _req;
    setState(() {
      _emptying = true;
      _items = _items.where((o) => o['id'] != id).toList();
      if (_total > 0) _total--;
    });
    Future.delayed(const Duration(milliseconds: 320), () { if (mounted) setState(() => _emptying = false); });
    if (!more) return;
    // With more pages on the server, the next event moved up into the pages already shown: fetch it.
    try {
      final res = await api.get('/api/students/opportunities', _eventQuery(_page));
      final rows = res is List ? asList(res) : asList(asMap(res)['items']);
      if (mounted && _savedOnly && _req == req) setState(() => _items = [..._items, ...rows.where((x) => x['id'] != id && !_items.any((p) => p['id'] == x['id']))]);
    } catch (_) {/* "see more" still brings it */}
  }

  Future<void> _load({bool reset = false}) async {
    if (reset) _page = 1;
    final page = _page;
    final r = ++_req;
    setState(() { _loading = true; _error = false; });
    final q = _eventQuery(page);
    try {
      final res = await api.get('/api/students/opportunities', q);
      if (r != _req || !mounted) return;
      final rows = res is List ? asList(res) : asList(asMap(res)['items']);
      setState(() {
        _items = page == 1 ? rows : [..._items, ...rows.where((x) => !_items.any((p) => p['id'] == x['id']))];
        _total = res is List ? rows.length : toInt(asMap(res)['total']);
      });
    } catch (_) {
      if (r == _req && mounted) setState(() => _error = true);
    } finally {
      if (r == _req && mounted) setState(() => _loading = false);
    }
  }

  int get _eventFilterCount => _category.length + (_when.isNotEmpty ? 1 : 0) + (_canJoin ? 1 : 0) + (_org != null ? 1 : 0) + (_followedOnly ? 1 : 0);

  void _clearEvents() {
    _category = []; _when = ''; _canJoin = false; _savedOnly = false; _org = null; _followedOnly = false;
    _query.clear(); _debounced = '';
    _load(reset: true);
  }

  void _setView(String v) => context.go(v == 'orgs' ? '/app/opportunities?view=orgs' : '/app/opportunities');

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const e = 'events';
    final profile = ref.watch(currentProfileProvider);
    final orgsUnlocked = profile.completion >= studentCompletionThreshold;
    final view = widget.view == 'orgs' ? 'orgs' : 'events';

    final header = Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(child: Text(_city.isNotEmpty ? d.s('$e.title', {'city': _city}) : d.s('$e.titleAll'), style: PaType.h1)),
      const SizedBox(width: 10),
      PaPressable(
        onTap: _openCity, semanticLabel: d.s('$e.cityAria', {'city': _city.isNotEmpty ? _city : d.s('$e.allCities')}),
        child: Container(
          height: 40, padding: const EdgeInsets.fromLTRB(10, 0, 12, 0),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: Pa.b100), boxShadow: Pa.shadow),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            const PaIcon('pin', size: 16, color: Pa.b700), const SizedBox(width: 6),
            Text(_city.isNotEmpty ? _city : d.s('$e.allCities'), style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700)),
            const SizedBox(width: 6), const PaIcon('down', size: 14, color: Pa.b700),
          ]),
        ),
      ),
    ]);

    final seg = PaSegmented(items: [d.s('$e.tabEvents'), d.s('$e.tabOrgs')], index: view == 'orgs' ? 1 : 0, onChanged: (i) => _setView(i == 1 ? 'orgs' : 'events'));

    Widget body;
    if (view == 'events') {
      final list = <Widget>[
        Row(children: [
          Expanded(child: PaSearchField(hint: d.s('$e.searchEvents'), controller: _query)),
          const SizedBox(width: 8),
          AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, clipBehavior: Clip.none, child: _org == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(right: 8),
              child: _BarChip(name: _org!.name, label: d.s('$e.orgRemove', {'name': _org!.name}), onTap: () { setState(() => _org = null); _load(reset: true); }))),
          PaIconButton('heart', iconSize: 20, fill: _savedOnly, color: _savedOnly ? Pa.b700 : Pa.ink, label: d.s('$e.savedOnly'),
              onTap: () { setState(() => _savedOnly = !_savedOnly); _load(reset: true); }),
          const SizedBox(width: 8),
          PaIconButton('filter', dot: _eventFilterCount > 0, onTap: _openFilters, label: _eventFilterCount > 0 ? d.s('$e.filtersActive', {'n': _eventFilterCount}) : d.s('$e.filters')),
        ]),
        if (!_loading && !_error && (_eventFilterCount > 0 || _debounced.isNotEmpty || _when.isNotEmpty))
          AnimatedNumberText(_total == 1 ? d.s('$e.resultsOne') : d.s('$e.results', {'n': _total}), style: PaType.hint),
        if (_error)
          LoadError(message: d.s('$e.loadFailed'), onRetry: () => _load(reset: true))
        else if (_loading && _page == 1)
          Column(children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(height: 12), const PaSkeleton(height: 230)]])
        else if (_items.isEmpty && !_emptying)
          PaCard(pad: true, child: Column(children: [
            Text(_savedOnly && _debounced.isEmpty && _eventFilterCount == 0 && _when.isEmpty ? d.s('$e.emptySaved') : d.s('$e.empty'), textAlign: TextAlign.center, style: PaType.title),
            if (_eventFilterCount > 0 || _debounced.isNotEmpty || _when.isNotEmpty || _savedOnly) ...[const SizedBox(height: 10), PaButton(d.s('$e.clear'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _clearEvents)],
          ]))
        else ...[
          AnimatedReorderList<Map<String, dynamic>>(items: _items, keyOf: (o) => '${o['id']}', spacing: 12,
              itemBuilder: (context, opp) => PaRise(index: _items.indexOf(opp).clamp(0, 1000) % 4, child: StudentEventCard(opp: opp, onUnsaved: () => _dropUnsaved(opp['id'])))),
          if (_items.length < _total) PaButton(d.s('$e.more'), kind: PaBtnKind.soft, onTap: _loading ? null : () { _page++; _load(); }),
        ],
      ];
      body = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < list.length; i++) ...[if (i > 0) const SizedBox(height: 14), list[i]]]);
    } else if (!orgsUnlocked) {
      body = PaCard(pad: true, child: Column(children: [
        const PaIco('lock'),
        const SizedBox(height: 12),
        Text(d.s('$e.orgsLocked', {'n': studentCompletionThreshold}), textAlign: TextAlign.center, style: PaType.text(14, color: Pa.muted, height: 1.4)),
        const SizedBox(height: 12),
        PaButton(d.s('shell.completeProfile'), size: PaBtnSize.sm, onTap: () => context.go('/app/profile')),
      ]));
    } else {
      body = _orgsView(d);
    }

    return PaPage(
      onRefresh: () async { if (view == 'events') { await _load(reset: true); } else { revalidate(ref, key('/api/users/follows')); await _loadOrgs(reset: true); } },
      children: [header, seg, DirectionalSwitcher(index: view == 'events' ? 0 : 1, child: body)],
    );
  }

  Widget _orgsView(Dict d) {
    const e = 'events';
    if (!_orgStarted) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && !_orgStarted) _loadOrgs(reset: true); });
    final followsV = ref.watch(swr(key('/api/users/follows')));
    final followed = asList(asMap(followsV.value)['follows']).map((f) => '${f['orgId']}').toSet();
    final list = _orgList;
    final filterCount = _faculty.length + _orgType.length + (_recruiting ? 1 : 0) + (_followingOnly ? 1 : 0);

    final children = <Widget>[
      Row(children: [
        Expanded(child: PaSearchField(hint: d.s('$e.searchOrgs'), controller: _orgQuery)),
        const SizedBox(width: 8),
        PaIconButton('filter', dot: filterCount > 0, onTap: _openOrgFilters, label: filterCount > 0 ? d.s('$e.filtersActive', {'n': filterCount}) : d.s('$e.filters')),
      ]),
    ];
    if (_orgError) {
      children.add(LoadError(message: d.s('common.loadFailed'), onRetry: () => _loadOrgs(reset: true)));
    } else if (_orgLoading && _orgPage == 1) {
      children.add(const PaSkeleton(height: 300));
    } else if (list.isEmpty) {
      children.add(PaCard(pad: true, child: Text(d.s('$e.noOrgs'), textAlign: TextAlign.center, style: PaType.title)));
    } else {
      children.add(AnimatedNumberText(d.s('$e.orgResults', {'n': _orgTotal}), style: PaType.hint));
      final cards = <String, Widget>{};
      for (final (i, org) in list.indexed) {
        final id = '${org['id']}';
        final isFollowing = _followOverride[id] ?? followed.contains(id);
        final count = (toInt(org['followerCount']) + (_followOverride[id] == null ? 0 : (isFollowing ? 1 : 0) - (followed.contains(id) ? 1 : 0))).clamp(0, 1 << 30);
        final next = asMap(org['nextEvent']);
        cards[id] = PaRise(index: i % 4, child: PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaCover(tone: CoverTone.em, seed: org['id'] ?? 0, height: 120, child: org['recognizedBy'] != null ? Positioned(left: 12, top: 12, child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xEBFFFFFF), borderRadius: BorderRadius.circular(999)),
            child: Text(d.s('$e.recognizedBy', {'fac': org['recognizedBy']}), style: PaType.text(12, weight: FontWeight.w600, color: Pa.ink)),
          )) : null),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              PaPressable(
                onTap: () => context.push('/app/organizations/${org['id']}'), scale: .99,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  // .av 60 with a 3px white border, margin-top -26: it reaches 26px into the cover
                  SizedBox(height: 34, child: OverflowBox(
                    alignment: Alignment.bottomLeft, minHeight: 60, maxHeight: 60,
                    child: Container(
                      width: 60, height: 60,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                      padding: const EdgeInsets.all(3),
                      child: PaAvatar(name: str(org['name']), url: org['avatarUrl']?.toString(), size: 54, radius: 11),
                    ),
                  )),
                  const SizedBox(height: 8),
                  Text(str(org['name']), style: PaType.title.copyWith(color: Pa.ink)),
                  if (str(org['headline']).isNotEmpty) Text(str(org['headline']), maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.sub),
                ]),
              ),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.start, children: [
                if (truthy(org['recruitingNow'])) PaStatus(d.s('$e.recruitingNow'), tone: PaStTone.isNew),
                AnimatedNumberText([org['location'], d.s('$e.followers', {'n': count})].where((x) => x != null && '$x'.isNotEmpty).join(' · '), style: PaType.sub),
              ]),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.only(top: 10),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pa.line))),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (next.isNotEmpty) Expanded(child: Align(alignment: Alignment.centerLeft, child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)),
                    child: Text(d.s('$e.next', {'title': next['title'], 'date': fmtDate(str(next['day']).length >= 10 ? str(next['day']).substring(0, 10) : next['day'], 'd MMM', d.locale)}), style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700)),
                  ))),
                  // `.between` with no next event leaves the button alone, on the left.
                  if (next.isNotEmpty) const SizedBox(width: 10),
                  PaButton(isFollowing ? d.s('$e.following') : d.s('$e.follow'), icon: isFollowing ? 'check' : null, size: PaBtnSize.sm,
                      kind: isFollowing ? PaBtnKind.soft : PaBtnKind.blue, onTap: () => _toggleFollow(org, followed)),
                ]),
              ),
            ]),
          ),
        ])));
      }
      // A filter or a search moves the cards that stay to their new place (micro-ui rule 10).
      children.add(AnimatedReorderList<String>(items: cards.keys.toList(), keyOf: (id) => id, spacing: 12, itemBuilder: (context, id) => cards[id] ?? const SizedBox.shrink()));
      if (list.length < _orgTotal) children.add(PaButton(d.s('$e.more'), kind: PaBtnKind.soft, onTap: _orgLoading ? null : () { _orgPage++; _loadOrgs(); }));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 14), children[i]]]);
  }

  Future<void> _toggleFollow(Map<String, dynamic> org, Set<String> followed) async {
    final d = ref.read(dictProvider);
    final id = '${org['id']}';
    final now = _followOverride[id] ?? followed.contains(id);
    setState(() => _followOverride[id] = !now);
    try {
      if (now) {
        await api.delete('/api/users/follows/$id');
      } else {
        await api.post('/api/users/follows', {'orgId': id});
      }
    } catch (_) {
      if (mounted) setState(() => _followOverride[id] = now);
      toast(d.s('events.followFailed'), error: true);
    }
  }

  void _openFilters() {
    final d = ref.read(dictProvider);
    const e = 'events';
    final verified = isVerifiedStudent(ref);
    showPaSheet(context, title: d.s('$e.filters'), builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      final cats = [('all', d.s('$e.catAll')), ('petrecere', d.s('$e.catParty')), ('autodezvoltare', d.s('$e.catDev')), ('program', d.s('$e.program')), ('recrutare', d.s('$e.catRecruit')), ('anunt', d.s('$e.catNews'))];
      final whens = [('', d.s('$e.whenAny')), ('today', d.s('$e.whenToday')), ('week', d.s('$e.whenWeek')), ('weekend', d.s('$e.whenWeekend'))];
      final orgsUnlocked = ref.read(currentProfileProvider).completion >= studentCompletionThreshold;
      void update(VoidCallback f) { set(f); setState(() {}); _load(reset: true).then((_) { if (ctx.mounted) set(() {}); }); }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaMono(d.s('$e.category')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (id, label) in cats) PaChip(label, selected: id == 'all' ? _category.isEmpty : _category.contains(id),
            onTap: () => update(() => _category = id == 'all' ? [] : _category.contains(id) ? (_category.where((x) => x != id).toList()) : [..._category, id]))]),
        const SizedBox(height: 8),
        Text(d.s('$e.catHint'), style: PaType.hint),
        const SizedBox(height: 14),
        PaMono(d.s('$e.when')),
        const SizedBox(height: 8),
        SlidingGroup(
          index: whens.indexWhere((w) => w.$1 == _when),
          count: whens.length,
          tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
          indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
          builder: (context, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, (id, label)) in whens.indexed)
              tab(i, Semantics(selected: _when == id, child: PaPressable(
                onTap: () => update(() => _when = id),
                scale: .96, semanticLabel: label,
                child: Container(
                  height: 40, padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    AnimatedDefaultTextStyle(
                      duration: Motion.of(context, Motion.fast),
                      style: PaType.text(14, weight: FontWeight.w600, color: _when == id ? Colors.white : Pa.b800, height: 1),
                      child: Text(label),
                    ),
                  ]),
                ),
              ))),
          ]),
        ),
        if (orgsUnlocked) ...[
          const SizedBox(height: 14),
          PaMono(d.s('$e.organization')),
          const SizedBox(height: 8),
          _OrgPicker(org: _org, onPick: (o) => update(() => _org = o)),
        ],
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(d.s('$e.followedEvents'), style: PaType.title), Text(d.s('$e.followedEventsHint'), style: PaType.hint)])),
          const SizedBox(width: 12),
          PaSwitch(value: _followedOnly, onChanged: (v) => update(() => _followedOnly = v)),
        ]),
        if (!verified) ...[
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(d.s('$e.canJoin'), style: PaType.title), Text(d.s('$e.canJoinHint'), style: PaType.hint)])),
            const SizedBox(width: 12),
            PaSwitch(value: _canJoin, onChanged: (v) => update(() => _canJoin = v)),
          ]),
        ],
        const SizedBox(height: 14),
        Row(children: [
          PaButton(d.s('$e.reset'), kind: PaBtnKind.ghost, onTap: () => update(() { _category = []; _when = ''; _canJoin = false; _org = null; _followedOnly = false; })),
          const SizedBox(width: 10),
          Expanded(child: PaButton(_loading ? d.s('$e.show') : d.s('$e.showN', {'n': _total}), size: PaBtnSize.lg, block: true, onTap: () => Navigator.of(ctx).pop())),
        ]),
      ]);
    }));
  }

  void _openOrgFilters() {
    final d = ref.read(dictProvider);
    const e = 'events';
    showPaSheet(context, title: d.s('$e.filters'), builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      void update(VoidCallback f) { set(f); setState(() {}); _loadOrgs(reset: true).then((_) { if (ctx.mounted) set(() {}); }); }
      final faculties = _faculties;
      final types = [('', d.s('$e.facAll')), ('student_association', d.t('studentOrganizations.studentAssociations')), ('ngo', d.t('studentOrganizations.ngos')),
        ('company', d.t('studentOrganizations.companies')), ('public_institution', d.t('studentOrganizations.publicInstitutions'))];
      Widget toggle(String title, String hint, bool v, ValueChanged<bool> on) => Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(title, style: PaType.title), Text(hint, style: PaType.hint)])),
            const SizedBox(width: 12),
            PaSwitch(value: v, onChanged: on),
          ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (faculties.isNotEmpty) ...[
          Text(d.s('$e.faculty'), style: PaType.text(14, weight: FontWeight.w600)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [for (final (id, label) in [('', d.s('$e.facAll')), ...faculties.map((f) => (f, f))]) PaChip(label,
              selected: id.isEmpty ? _faculty.isEmpty : _faculty.contains(id),
              onTap: () => update(() => _faculty = id.isEmpty ? [] : _faculty.contains(id) ? _faculty.where((x) => x != id).toList() : [..._faculty, id]))]),
          const SizedBox(height: 14),
        ],
        Text(d.s('$e.orgType'), style: PaType.text(14, weight: FontWeight.w600)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final (id, label) in types) PaChip(label, selected: id.isEmpty ? _orgType.isEmpty : _orgType.contains(id),
            onTap: () => update(() => _orgType = id.isEmpty ? [] : _orgType.contains(id) ? _orgType.where((x) => x != id).toList() : [..._orgType, id]))]),
        const SizedBox(height: 14),
        toggle(d.s('$e.recruiting'), d.s('$e.recruitingHint'), _recruiting, (v) => update(() => _recruiting = v)),
        const SizedBox(height: 14),
        toggle(d.s('$e.followingOnly'), d.s('$e.followingOnlyHint'), _followingOnly, (v) => update(() => _followingOnly = v)),
        const SizedBox(height: 14),
        Row(children: [
          PaButton(d.s('$e.reset'), kind: PaBtnKind.ghost, onTap: () => update(() { _faculty = []; _orgType = []; _recruiting = false; _followingOnly = false; })),
          const SizedBox(width: 10),
          Expanded(child: PaButton(_orgLoading ? d.s('$e.show') : d.s('$e.showOrgs', {'n': _orgTotal}), size: PaBtnSize.lg, block: true, onTap: () => Navigator.of(ctx).pop())),
        ]),
      ]);
    }));
  }

  void _openCity() {
    final d = ref.read(dictProvider);
    const e = 'events';
    showPaSheet(context, title: d.s('$e.cityPick'), scrollable: false, builder: (ctx) => _CitySheet(current: _city, onPick: (c) { _pickCity(c); Navigator.of(ctx).pop(); }));
  }
}

class _CitySheet extends ConsumerStatefulWidget {
  const _CitySheet({required this.current, required this.onPick});
  final String current;
  final ValueChanged<String> onPick;
  @override
  ConsumerState<_CitySheet> createState() => _CitySheetState();
}

class _CitySheetState extends ConsumerState<_CitySheet> {
  String _q = '';
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const e = 'events';
    final cities = asList(asMap(ref.watch(swr(key('/api/cities'))).value)['cities']).where((x) => _q.trim().isEmpty || fold(str(x['name'])).contains(fold(_q.trim()))).toList();
    Widget row(String icon, String title, String? hint, bool on, VoidCallback tap) => PaPressable(
          onTap: tap, scale: .99,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52), padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(children: [
              PaIco(icon), const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, style: PaType.text(15, weight: FontWeight.w600)),
                if (hint != null) Text(hint, style: PaType.hint),
              ])),
              if (on) const PaIcon('check', color: Pa.e600),
            ]),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PaSearchField(hint: d.s('$e.citySearch'), onChanged: (v) => setState(() => _q = v)),
      const SizedBox(height: 14),
      Flexible(child: PaCard(child: ListView(shrinkWrap: true, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
        row('globe', d.s('$e.allCities'), d.s('$e.cityAllNote'), widget.current.isEmpty, () => widget.onPick('')),
        for (final c in cities) ...[
          const Divider(height: 1, thickness: 1, color: Pa.line),
          row('pin', str(c['name']), null, widget.current == c['name'], () => widget.onPick(str(c['name']))),
        ],
      ]))),
    ]);
  }
}

/// `.chip.bar-chip` beside the search: the picked organization (name up to 96px, then …) and a close icon.
class _BarChip extends StatelessWidget {
  const _BarChip({required this.name, required this.label, required this.onTap});
  final String name, label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap, semanticLabel: label, scale: .96,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48), padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(16)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 96),
                child: Text(name, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: PaType.text(12, weight: FontWeight.w600, color: Colors.white))),
            const SizedBox(width: 4),
            const PaIcon('close', size: 14, color: Colors.white),
          ]),
        ),
      );
}

/// The organization field of the filters sheet: type, and the matching organizations show underneath (six, by the
/// server). The picked name stays in the field; editing or clearing it removes the filter.
class _OrgPicker extends ConsumerStatefulWidget {
  const _OrgPicker({required this.org, required this.onPick});
  final ({String id, String name})? org;
  final ValueChanged<({String id, String name})?> onPick;
  @override
  ConsumerState<_OrgPicker> createState() => _OrgPickerState();
}

class _OrgPickerState extends ConsumerState<_OrgPicker> {
  late final _ctl = TextEditingController(text: widget.org?.name ?? '');
  Timer? _deb;
  String _search = '';
  List<Map<String, dynamic>>? _options;
  int _req = 0;

  @override
  void didUpdateWidget(_OrgPicker old) {
    super.didUpdateWidget(old);
    if (old.org != null && widget.org == null && _ctl.text.isNotEmpty) {
      _ctl.clear();
      _search = '';
      _options = null;
    }
  }

  @override
  void dispose() { _deb?.cancel(); _ctl.dispose(); super.dispose(); }

  void _changed(String v) {
    if (widget.org != null) widget.onPick(null);
    _deb?.cancel();
    _deb = Timer(const Duration(milliseconds: 300), () async {
      final q = v.trim();
      setState(() => _search = q);
      if (q.isEmpty) return;
      final r = ++_req;
      try {
        final res = asMap(await api.get('/api/organizations/users/all', {'page': 1, 'limit': 6, 'q': q}));
        if (mounted && r == _req) setState(() => _options = asList(res['items']));
      } catch (_) {/* the suggestions stay as they were (keepPreviousData) */}
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const e = 'events';
    final picked = widget.org;
    final suggestions = _ctl.text.trim().isNotEmpty && picked == null && _search.isNotEmpty ? _options : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      PaSearchField(hint: d.s('$e.searchOrgs'), controller: _ctl, onChanged: _changed,
          trailing: picked == null ? null : PaIconButton('close', small: true, flat: true, iconSize: 16, label: d.s('$e.orgRemove', {'name': picked.name}),
              onTap: () { _ctl.clear(); setState(() { _search = ''; _options = null; }); widget.onPick(null); })),
      ExpandableSection(open: suggestions != null, child: suggestions == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 8), child:
        suggestions.isEmpty ? Text(d.s('$e.noOrgs'), style: PaType.hint)
        : PaList(children: [
          for (final o in suggestions) PaPressable(
            onTap: () { _ctl.text = str(o['name']); setState(() { _search = ''; _options = null; }); widget.onPick((id: '${o['id']}', name: str(o['name']))); },
            child: Container(
              constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                PaAvatar(name: str(o['name']), url: o['avatarUrl']?.toString(), size: 36, radius: 14),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(str(o['name']), maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis, style: PaType.title.copyWith(color: Pa.ink)),
                  if (str(o['location']).isNotEmpty) Text(str(o['location']), style: PaType.sub),
                ])),
              ]),
            ),
          ),
        ]))),
    ]);
  }
}
