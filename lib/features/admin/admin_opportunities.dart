import '../../core/ui/motion.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart' show CssText;
import 'admin_home.dart' show refreshSignals;
import 'admin_sheets.dart';
import 'ak_kit.dart';
import '../organization/org_b_common.dart' show OrgBWrapEnd;

// app/(admin)/admin/opportunities: everything published, by status tile, search and filters.

const _tiles = [('active', 'Active', Pa.b700), ('expired', 'Expirate', Pa.muted), ('archived', 'Arhivate', Pa.b800), ('reported', 'Raportate', Pa.danger)];
const _kind = {'autodezvoltare': 'Autodezvoltare', 'recrutare': 'Recrutare', 'petrecere': 'Petrecere', 'anunt': 'Anunț', 'sedinta': 'Ședință'};
const _palette = {
  'autodezvoltare': [Pa.b100, Pa.b300, Pa.b600],
  'recrutare': [Pa.e100, Pa.e300, Pa.e500],
  'petrecere': [Color(0xFFFFF1D1), Pa.a200, Pa.a500],
  'anunt': [Pa.b50, Pa.b200, Pa.b500],
};
const _categories = [('petrecere', 'Petreceri'), ('autodezvoltare', 'Autodezvoltare'), ('recrutare', 'Recrutări'), ('anunt', 'Anunțuri')];
const _publishers = [('organization', 'Organizații'), ('faculty', 'Facultăți'), ('cvisor', 'Asociația CVISOR')];

class _Filters {
  const _Filters({this.types = const [], this.publishers = const [], this.cities = const [], this.reported = false});
  final List<String> types, publishers, cities;
  final bool reported;
  int get count => types.length + publishers.length + cities.length + (reported ? 1 : 0);
  _Filters copy({List<String>? types, List<String>? publishers, List<String>? cities, bool? reported}) =>
      _Filters(types: types ?? this.types, publishers: publishers ?? this.publishers, cities: cities ?? this.cities, reported: reported ?? this.reported);
}

String _when(Map<String, dynamic> o) {
  final day = o['event_start_date'] ?? o['deadline'];
  if (day == null || '$day'.isEmpty) return 'fără dată';
  final label = roDate(day, 'EEE, d MMM');
  return o['type'] == 'recrutare' ? 'până pe $label' : label;
}

String _stats(Map<String, dynamic> o) => [
      '${roNum(toInt(o['view_count']))} vizualizări',
      if (o['type'] != 'anunt' && toInt(o['participant_count']) > 0) '${o['participant_count']} înscriși',
    ].join(' · ');

class AdminOpportunitiesScreen extends ConsumerStatefulWidget {
  const AdminOpportunitiesScreen({super.key, this.publisher});
  final String? publisher;
  @override
  ConsumerState<AdminOpportunitiesScreen> createState() => _AdminOpportunitiesScreenState();
}

class _AdminOpportunitiesScreenState extends ConsumerState<AdminOpportunitiesScreen> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _items = [];
  Map<String, dynamic>? _tileCounts;
  List<String> _cities = [];
  int _total = 0, _page = 1, _totalPages = 1, _request = 0;
  bool _loading = true;
  String _error = '', _status = 'active', _query = '';
  late _Filters _filters = ['cvisor', 'organization', 'faculty'].contains(widget.publisher) ? _Filters(publishers: [widget.publisher!]) : const _Filters();

  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); _load(1); }

  @override
  void dispose() { _undo.dispose();  _debounce?.cancel(); _search.dispose(); super.dispose(); }

  // Taken out of the list by an action: a page read again must not bring them back.
  final _gone = <Object?>{};

  Future<void> _load(int page, {bool merge = false}) async {
    if (page == 1 && !merge) _gone.clear();
    final id = ++_request;
    setState(() { _loading = true; _error = ''; });
    try {
      final f = _filters;
      final params = <String, Object?>{
        'page': page, 'limit': 20, 'status': _status,
        if (f.types.isNotEmpty) 'type': f.types.join(','),
        if (f.publishers.isNotEmpty) 'publisher': f.publishers.join(','),
        if (f.cities.isNotEmpty) 'city': f.cities.join(','),
        if (f.reported) 'reported': 'true',
        if (_query.isNotEmpty) 'search': _query,
      };
      final r = asMap(await api.get('/api/admin/opportunities', params));
      if (id != _request || !mounted) return;
      setState(() {
        _items = page == 1 && !merge
            ? asList(r['items'])
            : [..._items, ...asList(r['items']).where((o) => !_gone.contains(o['id']) && !_items.any((p) => p['id'] == o['id']))];
        _tileCounts = r['tiles'] is Map ? asMap(r['tiles']) : null;
        _cities = [for (final c in (r['cities'] as List? ?? const [])) '$c'];
        _total = toInt(r['total']);
        _totalPages = toInt(r['totalPages'], 1).clamp(1, 1 << 30);
        _page = page;
      });
    } catch (e) {
      if (id == _request && mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca oportunitățile.'));
    } finally {
      if (id == _request && mounted) setState(() => _loading = false);
    }
  }

  void _patch(Object id, Map<String, dynamic>? change) {
    if (change != null) {
      setState(() => _items = [for (final o in _items) o['id'] == id ? {...o, ...change} : o]);
      return;
    }
    _gone.add(id);
    setState(() => _items = _items.where((o) => o['id'] != id).toList());
    // The next item moved up into the pages already shown: read the last one again, or it would be skipped.
    _load(_page, merge: true);
  }

  Future<void> _togglePin(Map<String, dynamic> o) async {
    final pinned = !truthy(o['is_pinned']);
    try {
      await api.patch('/api/admin/opportunities/${o['id']}/pin', {'pinned': pinned});
      _patch(o['id'], {'is_pinned': pinned});
      toast(pinned ? 'Fixată sus în liste.' : 'Nu mai e fixată.', success: true);
    } catch (e) {
      toast(errMsg(e, 'Nu am putut schimba fixarea.'), error: true);
    }
  }

  Future<void> _archive(Map<String, dynamic> o) async {
    try {
      await api.post('/api/admin/opportunities/${o['id']}/archive', {});
      _patch(o['id'], null);
      toast('Arhivată. Rămâne în istoric și în CV-uri.', success: true);
    } catch (e) {
      toast(errMsg(e, 'Nu am putut arhiva.'), error: true);
    }
  }

  void _remove(Map<String, dynamic> o) => _undo.remove(context, o['id'] as Object,
      message: 'Oportunitatea a fost ștearsă.',
      onError: (e) => toast(errMsg(e, 'Nu am putut șterge.'), error: true),
      commit: () async {
        await api.delete('/api/admin/opportunities/${o['id']}');
        if (mounted) _patch(o['id'], null);
      });

  void _edit(Map<String, dynamic> o) => context.push('/admin/publish?id=${o['id']}');

  void _confirm(Map<String, dynamic> o, {required bool delete}) => showAkSheet(context, builder: (ctx) => AkSheet(
        title: delete ? 'Ștergi oportunitatea?' : 'Arhivezi?',
        footer: [
          AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
          delete
              ? AkButton('Șterge definitiv', kind: AkBtnKind.danger, onTap: () { Navigator.of(ctx).pop(); _remove(o); })
              : AkButton('Arhivează', onTap: () { Navigator.of(ctx).pop(); _archive(o); }),
        ],
        children: [
          Text(str(o['title']), style: akLbl),
          Text(delete ? 'Dispare de pe platformă. Nu se poate anula. Dacă vrei doar s-o scoți din liste, arhiveaz-o.'
              : 'Iese din liste și din căutări. Istoricul, prezențele confirmate și rândurile din CV rămân. Coordonatorii redevin voluntari.', style: akSub),
        ],
      ));

  void _preview(Map<String, dynamic> o) => showOpportunityPreview(context, o,
        onStats: (x) => showOpportunityStats(context, oppId: x['id'], title: str(x['title']), onEdit: x['user_role'] == 'admin' ? () => _edit(x) : null),
        onParticipants: (x) async { await showParticipants(context, oppId: x['id'], title: str(x['title'])); _load(1); },
        onEdit: _edit,
      );

  void _openFilters() => showAkSheet(context, builder: (_) => _FilterSheet(initial: _filters, cities: _cities, onApply: (f) { setState(() => _filters = f); _load(1); }));

  @override
  Widget build(BuildContext context) {
    final count = _filters.count;
    final lead = _filters.publishers.isNotEmpty
        ? 'Publicate de: ${_filters.publishers.map((p) => _publishers.where((o) => o.$1 == p).map((o) => o.$2).firstOrNull ?? p).join(', ')}'
        : 'Tot ce s-a publicat pe platformă: organizații, facultăți și asociația CVISOR';
    return AkPage(onRefresh: () => _load(1), children: [
      AkHead(title: 'Oportunități', lead: lead, back: const AkBack(href: '/admin/platform', label: 'Înapoi la platformă')),
      SlidingGroup(
        index: _tiles.indexWhere((t) => t.$1 == _status),
        count: _tiles.length,
        indicator: BoxDecoration(gradient: Ak.grad, borderRadius: BorderRadius.circular(16)),
        tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pa.b100)),
        builder: (context, tab) => Row(children: [
          for (var i = 0; i < _tiles.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: tab(i, AkTile(
              value: _tileCounts != null ? roNum(toInt(_tileCounts![_tiles[i].$1])) : '–', label: _tiles[i].$2, color: _tiles[i].$3,
              selected: _status == _tiles[i].$1, transparent: true,
              onTap: () { setState(() => _status = _tiles[i].$1); _load(1); },
            ))),
          ],
        ]),
      ),
      Row(children: [
        Expanded(child: AkSearch(controller: _search, hint: 'Titlu sau organizator', onChanged: (v) {
          _debounce?.cancel();
          _debounce = Timer(const Duration(milliseconds: 300), () { if (v.trim() != _query) { _query = v.trim(); _load(1); } });
        })),
        const SizedBox(width: 8),
        AkRound('EqualizerLine', label: 'Filtre, $count active', dot: count > 0, dotTop: 8, dotRight: 8, onTap: _openFilters),
      ]),
      if (count > 0)
        Row(children: [
          Expanded(child: AnimatedNumberText('${roNum(_total)} oportunități', style: akSub)),
          const SizedBox(width: 12),
          AkButton('Șterge filtrele', small: true, kind: AkBtnKind.soft, onTap: () { setState(() => _filters = const _Filters()); _load(1); }),
        ]),
      if (_error.isNotEmpty) AkLoadFailed(message: _error, onRetry: () => _load(1))
      else if (_items.isEmpty && _loading) const AkSkeletons(count: 4, height: 150)
      else if (_items.isEmpty) const AkEmpty('Nimic la filtrele alese.')
      else AnimatedReorderList<Map<String, dynamic>>(items: _undo.visible(_items, (o) => o['id'] as Object), keyOf: (o) => o['id'] as Object, spacing: 12, itemBuilder: (context, o) {
          final pal = _palette[o['type']] ?? _palette['anunt']!;
          final official = o['user_role'] == 'admin';
          final pinned = truthy(o['is_pinned']);
          final reports = toInt(o['open_reports']);
          return AkCard(padding: const EdgeInsets.all(12), child: Gap(gap: 10, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AkCover(c0: pal[0], c1: pal[1], c2: pal[2], banner: str(o['banner_image']), width: 64, height: 64, radius: 16),
              const SizedBox(width: 12),
              Expanded(child: Gap(gap: 4, children: [
                Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  CssText('${_kind[o['type']] ?? str(o['type'])} · ${_when(o)}', style: akHint),
                  if (pinned) const AkTag('Fixat sus', kind: AkTagKind.plain, icon: 'Pushpin2Fill'),
                  if (reports > 0) AkTag(reports == 1 ? '1 raport' : '$reports rapoarte', kind: AkTagKind.red),
                ]),
                Text(str(o['title']), style: PaType.text(16, weight: FontWeight.w600, color: Pa.ink, height: 1.25)),
                CssText('${official ? 'CVISOR · cont oficial' : str(o['orgName'])} · ${_stats(o)}', style: akSub),
              ])),
            ]),
            // one wrapping row; the bin has margin-left:auto, so it ends its line (on the next one when the three fill the first)
            OrgBWrapEnd(gap: 6, children: [
              AkButton('Vezi', small: true, kind: AkBtnKind.soft, icon: 'EyeLine', onTap: () => _preview(o)),
              if (_status != 'archived') AkButton(pinned ? 'Fixat' : 'Fixează', small: true, kind: AkBtnKind.ghost, icon: pinned ? 'Pushpin2Fill' : 'Pushpin2Line', onTap: () => _togglePin(o)),
              if (_status != 'archived') AkButton('Arhivează', small: true, kind: AkBtnKind.ghost, icon: 'ArchiveLine', onTap: () => _confirm(o, delete: false)),
              AkButton('', small: true, kind: AkBtnKind.dangerSoft, icon: 'DeleteBin6Line', semanticLabel: 'Șterge ${o['title']}', onTap: () => _confirm(o, delete: true)),
            ]),
          ]));
      }),
      if (_page < _totalPages && _error.isEmpty)
        AkButton(_loading ? 'Se încarcă…' : 'Arată mai multe', kind: AkBtnKind.ghost, block: true, enabled: !_loading, onTap: () => _load(_page + 1)),
    ]);
  }
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.cities, required this.onApply});
  final _Filters initial;
  final List<String> cities;
  final ValueChanged<_Filters> onApply;
  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late _Filters _d = widget.initial;
  List<String> _toggle(List<String> l, String v) => l.contains(v) ? l.where((x) => x != v).toList() : [...l, v];

  @override
  Widget build(BuildContext context) => AkSheet(
        title: 'Filtre',
        footer: [
          AkButton('Resetează', kind: AkBtnKind.ghost, onTap: () => setState(() => _d = const _Filters())),
          AkButton('Aplică', onTap: () { widget.onApply(_d); Navigator.of(context).pop(); }),
        ],
        children: [
          AkField(label: 'Categorie', child: AkChips(children: [
            for (final c in _categories) AkChip(c.$2, selected: _d.types.contains(c.$1), onTap: () => setState(() => _d = _d.copy(types: _toggle(_d.types, c.$1)))),
          ])),
          AkField(label: 'Cine a publicat', child: AkChips(children: [
            for (final c in _publishers) AkChip(c.$2, selected: _d.publishers.contains(c.$1), onTap: () => setState(() => _d = _d.copy(publishers: _toggle(_d.publishers, c.$1)))),
          ])),
          if (widget.cities.isNotEmpty)
            AkField(label: 'Oraș', child: AkChips(children: [
              for (final c in widget.cities) AkChip(c, selected: _d.cities.contains(c), onTap: () => setState(() => _d = _d.copy(cities: _toggle(_d.cities, c)))),
            ])),
          AkCheck(title: 'Doar cele raportate', hint: 'Au cel puțin un raport deschis de la utilizatori', value: _d.reported, onChanged: (v) => setState(() => _d = _d.copy(reported: v))),
        ],
      );
}
