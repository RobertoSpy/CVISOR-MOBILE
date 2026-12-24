import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart' show LatLng;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'map_logic.dart';

const _cityKey = 'cvisor:student_city';
const _defaultCenter = LatLng(47.1585, 27.6014);
const _paper = Color(0xFFF6F8FB);
const _pinZoom = 15.4;
const _streetZoom = 16.6;
const _eventTypes = ['autodezvoltare', 'petrecere', 'recrutare', 'anunt'];
const _lift = [BoxShadow(color: Color(0x2B172B63), blurRadius: 22, spreadRadius: -6, offset: Offset(0, 10))];

typedef MapPinsFetcher = Future<Map<String, dynamic>> Function(Map<String, String> query);
typedef MapLocator = Future<LatLng> Function();

Future<LatLng> _deviceLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw StateError('location off');
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
  if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw StateError('location denied');
  final at = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
  return LatLng(at.latitude, at.longitude);
}

/// The map of events and partners (/app/harta), full screen. The places are a deck of cards at the thumb: turning
/// to a card flies the camera to its pin, and a pin brings its card. A card opens the place in a sheet.
/// The map itself is drawn from CVisor's own tiles (`/api/map/style.json`), with no outside service.
class StudentMapScreen extends ConsumerStatefulWidget {
  const StudentMapScreen({
    super.key,
    this.initialLayer = 'all',
    this.initialCity = '',
    this.from = '',
    this.fetcher,
    this.locator,
    this.enableVectorTiles = true,
  });

  final String initialLayer;
  final String initialCity;
  final String from;
  final MapPinsFetcher? fetcher;
  final MapLocator? locator;
  final bool enableVectorTiles;

  @override
  ConsumerState<StudentMapScreen> createState() => _StudentMapScreenState();
}

class _StudentMapScreenState extends ConsumerState<StudentMapScreen> with SingleTickerProviderStateMixin {
  final _mapCtrl = MapController();
  final _searchCtrl = TextEditingController();
  final _cards = PageController(viewportFraction: 0.87);
  late final _flight = AnimationController(vsync: this)..addListener(_onFlight);
  Timer? _debounce;
  // Only the newest request may fill the map: an older, slower answer is dropped.
  int _loadSeq = 0;

  late String _layer = _normalizeLayer(widget.initialLayer);
  late String _city = widget.initialCity.trim();
  String _query = '';
  String _window = '';
  bool _freeOnly = false;
  List<String> _types = [];

  List<MapPin> _pins = const [];
  bool _loading = true;
  bool _error = false;
  double _zoom = 13.0;
  String? _selectedId;
  bool _cardsOpen = true;
  // The deck is being turned by the app, not by a finger: the pages it passes are not choices.
  bool _turning = false;
  LatLng? _me;
  bool _locating = false;
  Style? _vectorStyle;
  final _creditOpen = ValueNotifier(true);

  LatLng _fromAt = _defaultCenter, _toAt = _defaultCenter;
  double _fromZoom = 13, _toZoom = 13, _dip = 0;

  static String _normalizeLayer(String raw) => (raw == 'events' || raw == 'partners') ? raw : 'all';

  String _c(String key, [Map<String, Object?> vars = const {}]) => ref.read(dictProvider).s('map.$key', vars);

  @override
  void initState() {
    super.initState();
    _initCityAndLoad();
    if (widget.enableVectorTiles) _loadLocalStyle();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _flight.dispose();
    _cards.dispose();
    _searchCtrl.dispose();
    _mapCtrl.dispose();
    _creditOpen.dispose();
    super.dispose();
  }

  // ---- Data ----

  Future<void> _initCityAndLoad() async {
    if (_city.isEmpty && widget.fetcher == null) {
      try {
        final saved = (await SharedPreferences.getInstance()).getString(_cityKey) ?? '';
        if (mounted && saved.isNotEmpty) setState(() => _city = saved);
      } catch (_) {}
    }
    if (mounted) await _loadPins();
  }

  Future<void> _loadLocalStyle() async {
    // The web build talks to its own origin.
    final base = Env.apiBase.isEmpty && kIsWeb ? Uri.base.origin : Env.apiBase.replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) return;
    try {
      final style = await StyleReader(uri: '$base/api/map/style.json').read();
      if (mounted) setState(() => _vectorStyle = style);
    } catch (_) {
      // Without the map data the pins still stand on plain paper.
    }
  }

  int get _extraFilters => (_window.isNotEmpty ? 1 : 0) + (_freeOnly ? 1 : 0) + _types.length;

  Future<void> _loadPins() async {
    final seq = ++_loadSeq;
    setState(() { _loading = true; _error = false; });
    final query = buildMapQuery(layer: _layer, city: _city, q: _query, window: _window, freeOnly: _freeOnly, types: _types);
    try {
      final raw = widget.fetcher != null ? await widget.fetcher!(query) : asMap(await api.get<dynamic>('/api/map/pins', query));
      if (!mounted || seq != _loadSeq) return;
      final list = _ordered(asList(raw['pins']).map((e) => MapPin.fromJson(asMap(e))).toList());
      setState(() {
        _pins = list;
        _loading = false;
        if (!list.any((p) => p.id == _selectedId)) _selectedId = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _turnTo(_selectedId, jump: true);
        _fit(center: asMap(raw['center']));
      });
    } catch (_) {
      if (mounted && seq == _loadSeq) setState(() { _loading = false; _error = true; });
    }
  }

  /// Nearest first once the student's own place is known.
  List<MapPin> _ordered(List<MapPin> pins) {
    final me = _me;
    if (me == null) return pins;
    double far(MapPin p) => haversineKm(me.latitude, me.longitude, p.lat, p.lng);
    return [...pins]..sort((a, b) => far(a).compareTo(far(b)));
  }

  String _distance(MapPin pin) => _me == null ? '' : formatDistanceRo(haversineKm(_me!.latitude, _me!.longitude, pin.lat, pin.lng));

  // ---- Camera ----

  double get _cardHeight => 130 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.4);

  /// What the search and the cards cover, so pins land in the open part of the map.
  EdgeInsets get _covered {
    final safe = MediaQuery.paddingOf(context);
    return EdgeInsets.fromLTRB(44, safe.top + 190, 44, safe.bottom + (_cardsOpen && _pins.isNotEmpty ? _cardHeight + 84 : 84));
  }

  void _onFlight() {
    final t = Motion.curve.transform(_flight.value);
    _mapCtrl.move(
      LatLng(_fromAt.latitude + (_toAt.latitude - _fromAt.latitude) * t, _fromAt.longitude + (_toAt.longitude - _fromAt.longitude) * t),
      _fromZoom + (_toZoom - _fromZoom) * t - _dip * math.sin(math.pi * t),
    );
  }

  /// Flies the camera there; over a long way it rises first, so the student sees where it goes.
  void _fly(LatLng to, double zoom) {
    final camera = _mapCtrl.camera;
    if (Motion.reduced(context)) { _flight.stop(); _mapCtrl.move(to, zoom); return; }
    final screens = (camera.projectAtZoom(to) - camera.projectAtZoom(camera.center)).distance / math.max(1, camera.size.longestSide);
    _fromAt = camera.center;
    _fromZoom = camera.zoom;
    _toAt = to;
    _toZoom = zoom;
    _dip = screens < 1 ? 0 : math.min(1.6, math.log(screens + 1));
    _flight.duration = Duration(milliseconds: (520 + 260 * math.min(screens, 2)).round());
    _flight.forward(from: 0);
  }

  void _flyToPin(MapPin pin) {
    final now = math.max(_mapCtrl.camera.zoom, _pinZoom);
    // Close enough to tell it apart: a pin that shares its corner needs a closer look than the others.
    final zoom = [now, 16.0, _streetZoom].firstWhere(
        (z) => z >= now && clusterMapPins(_pins, z).any((item) => !item.isCluster && item.pin!.id == pin.id),
        orElse: () => math.max(now, _streetZoom));
    final item = clusterMapPins(_pins, zoom).firstWhere((i) => i.pin?.id == pin.id, orElse: () => MapClusterItem.single(pin));
    _centerOn(LatLng(item.markerLat, item.markerLng), zoom);
  }

  void _centerOn(LatLng at, double zoom) {
    final covered = _covered, camera = _mapCtrl.camera;
    _fly(camera.unprojectAtZoom(camera.projectAtZoom(at, zoom) + Offset(0, (covered.bottom - covered.top) / 2), zoom), zoom);
  }

  void _openGroup(MapClusterItem item) {
    final zoom = _mapCtrl.camera.zoom;
    _fit(only: item.pins);
    // Places a step apart need more than the first look.
    if (_toZoom < zoom + 1) _centerOn(LatLng(item.markerLat, item.markerLng), math.min(17, zoom + 2));
  }

  void _fit({Map<String, dynamic> center = const {}, List<MapPin>? only}) {
    final focus = computePinFocus(only ?? _pins);
    if (focus == null) {
      final lat = center['lat'], lng = center['lng'], zoom = center['zoom'];
      if (lat is num && lng is num) _centerOn(LatLng(lat.toDouble(), lng.toDouble()), math.max(12.5, zoom is num ? zoom.toDouble() : 13));
      return;
    }
    if (!focus.isBounds) { _centerOn(LatLng(focus.lat, focus.lng), focus.zoom); return; }
    final target = CameraFit.bounds(
      bounds: LatLngBounds(LatLng(focus.minLat, focus.minLng), LatLng(focus.maxLat, focus.maxLng)),
      padding: _covered,
      maxZoom: focus.maxZoom,
    ).fit(_mapCtrl.camera);
    _fly(target.center, target.zoom);
  }

  // ---- Choosing a place ----

  Future<void> _turnTo(String? id, {bool jump = false}) async {
    if (!_cards.hasClients) return;
    final index = math.max(0, _pins.indexWhere((p) => p.id == id));
    if (jump || Motion.reduced(context)) {
      _turning = true;
      _cards.jumpToPage(index);
      _turning = false;
      return;
    }
    _turning = true;
    await _cards.animateToPage(index, duration: Motion.base, curve: Motion.curve);
    _turning = false;
  }

  void _selectPin(MapPin pin) {
    HapticFeedback.selectionClick();
    setState(() { _selectedId = pin.id; _cardsOpen = true; });
    _flyToPin(pin);
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _turnTo(pin.id); });
  }

  void _onCard(int index) {
    if (_turning || index >= _pins.length) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedId = _pins[index].id);
    _flyToPin(_pins[index]);
  }

  void _onMapTap() => setState(() {
        if (_selectedId != null) {
          _selectedId = null;
        } else {
          _cardsOpen = !_cardsOpen;
        }
      });

  Future<void> _openPlace(MapPin pin) async {
    if (_selectedId != pin.id) _selectPin(pin);
    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      barrierColor: const Color(0x3D132A63),
      sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 480), curve: Cubic(0.22, 1.12, 0.36, 1), reverseDuration: Duration(milliseconds: 280)),
      builder: (ctx) => _PlaceSheet(
        pin: pin, c: _c, en: ref.read(dictProvider).isEn, distance: _distance(pin),
        onOpenPage: () { Navigator.of(ctx).pop(); context.push(pin.href); },
        onDirections: () => launchUrl(directionsUri(pin.lat, pin.lng), mode: LaunchMode.externalApplication),
      ),
    );
  }

  Future<void> _locate() async {
    if (_locating) return;
    setState(() => _locating = true);
    try {
      final me = await (widget.locator ?? _deviceLocation)();
      if (!mounted) return;
      setState(() { _me = me; _pins = _ordered(_pins); });
      _turnTo(_selectedId, jump: true);
      _centerOn(me, math.max(_mapCtrl.camera.zoom, 14.5));
    } catch (_) {
      if (mounted) toast(_c('locateFailed'), error: true);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _handleBack() {
    if (context.canPop()) {
      context.pop();
    } else if (widget.from == 'deals') {
      context.go('/app/opportunities?view=deals');
    } else if (widget.from == 'credits' || (_layer == 'partners' && widget.from != 'events')) {
      context.go('/app/credits');
    } else {
      context.go('/app/opportunities');
    }
  }

  // ---- Filters ----

  void _onSearch(String value) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 260), () {
      if (!mounted || _query == value.trim()) return;
      _query = value.trim();
      _loadPins();
    });
  }

  void _change(VoidCallback change) {
    setState(change);
    _loadPins();
  }

  void _resetFilters() {
    _debounce?.cancel();
    _searchCtrl.clear();
    _change(() { _layer = 'all'; _query = ''; _window = ''; _freeOnly = false; _types = []; });
  }

  Future<void> _openCityPicker() async {
    List<String> cities = const [];
    try {
      final res = asMap(await api.get<dynamic>('/api/cities'));
      cities = [for (final c in asList(res['cities'])) str(asMap(c)['name'])].where((s) => s.isNotEmpty).toList();
    } catch (_) {}
    if (!mounted) return;
    final picked = await showPaSheet<String>(context,
        title: _c('chooseCity'), scrollable: false, builder: (_) => _CityPicker(cities: cities, current: _city, c: _c));
    if (picked == null || !mounted) return;
    _change(() => _city = picked);
    try {
      await (await SharedPreferences.getInstance()).setString(_cityKey, picked);
    } catch (_) {}
  }

  Future<void> _openFilters() async {
    String filters() => '$_window|$_freeOnly|${_types.join(',')}';
    final before = filters();
    var reset = false;
    await showPaSheet<void>(context, title: _c('filters'), builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      void set(VoidCallback change) { setSheet(change); setState(() {}); }
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        PaMono(_c('when')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (id, key) in const [('', 'anytime'), ('today', 'today'), ('weekend', 'weekend'), ('week', 'week')])
            PaChip(_c(key), selected: _window == id, onTap: () => set(() => _window = id)),
        ]),
        const SizedBox(height: 18),
        PaMono(_c('type')),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final id in _eventTypes)
            PaChip(_c('types.$id'), selected: _types.contains(id),
                onTap: () => set(() => _types = _types.contains(id) ? _types.where((x) => x != id).toList() : [..._types, id])),
        ]),
        const SizedBox(height: 10),
        SwitchListTile.adaptive(
          contentPadding: EdgeInsets.zero,
          title: Text(_c('freeOnly'), style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink)),
          value: _freeOnly,
          onChanged: (v) => set(() => _freeOnly = v),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: PaButton(_c('reset'), kind: PaBtnKind.soft, onTap: () { reset = true; Navigator.of(ctx).pop(); _resetFilters(); })),
          const SizedBox(width: 10),
          Expanded(child: PaButton(_c('apply'), onTap: () => Navigator.of(ctx).pop())),
        ]),
      ]);
    }));
    // Dragging the sheet away keeps the choices made in it, so the map follows them too.
    if (mounted && !reset && filters() != before) await _loadPins();
  }

  // ---- Drawing ----

  List<Marker> _markers() {
    final items = clusterMapPins(_pins, _zoom);
    // The chosen pin is drawn last, over its neighbours.
    final order = [
      for (final (i, item) in items.indexed) (i, item),
    ]..sort((a, b) => (a.$2.pin?.id == _selectedId && _selectedId != null ? 1 : 0).compareTo(b.$2.pin?.id == _selectedId && _selectedId != null ? 1 : 0));
    return [
      if (_me != null) Marker(point: _me!, width: 26, height: 26, child: const _MeDot()),
      for (final (i, item) in order)
        if (item.isCluster)
          Marker(
            key: ValueKey(item.key), point: LatLng(item.markerLat, item.markerLng), width: 52, height: 52,
            child: _Entrance(order: i, child: _ClusterMarker(
              item: item, label: _c('clusterAria', {'n': item.count}),
              onTap: () => _openGroup(item),
            )),
          )
        else
          Marker(
            key: ValueKey(item.key), point: LatLng(item.markerLat, item.markerLng), width: 100, height: 74, alignment: Alignment.topCenter,
            child: _Entrance(order: i, child: _PinMarker(
              pin: item.pin!, badge: pinBadge(item.pin!, _c),
              today: item.pin!.isEvent && daysUntil(item.pin!.startsAt) == 0,
              selected: _selectedId == item.pin!.id,
              onTap: () => _selectPin(item.pin!),
            )),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final safe = MediaQuery.paddingOf(context);
    final slide = Motion.of(context, Motion.base);
    final cardHeight = _cardHeight;
    final cards = _cardsOpen && _pins.isNotEmpty;
    return Scaffold(
      backgroundColor: _paper,
      resizeToAvoidBottomInset: false,
      body: Stack(children: [
        Positioned.fill(
          child: FlutterMap(
            mapController: _mapCtrl,
            options: MapOptions(
              initialCenter: _defaultCenter,
              initialZoom: _zoom,
              minZoom: 5.5,
              maxZoom: 18,
              backgroundColor: _paper,
              // Turning the map would turn the pins and their words with it.
              interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
              onTap: (_, _) => _onMapTap(),
              onPositionChanged: (camera, byHand) {
                if (byHand) {
                  _flight.stop();
                  _creditOpen.value = false;
                }
                // The street zoom is where shared spots open up, so it always counts.
                if ((camera.zoom - _zoom).abs() >= 0.2 || (camera.zoom >= 16.5) != (_zoom >= 16.5)) setState(() => _zoom = camera.zoom);
              },
            ),
            children: [
              if (_vectorStyle != null)
                VectorTileLayer(tileProviders: _vectorStyle!.providers, theme: _vectorStyle!.theme, layerMode: VectorTileLayerMode.vector),
              MarkerLayer(markers: _markers()),
            ],
          ),
        ),
        // The search stays readable over any street name.
        Positioned(
          top: 0, left: 0, right: 0, height: safe.top + 128,
          child: const IgnorePointer(child: DecoratedBox(decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE6F6F8FB), Color(0x00F6F8FB)])))),
        ),
        Positioned(top: safe.top + 8, left: 0, right: 0, child: _topBar()),
        AnimatedPositioned(
          duration: slide, curve: Motion.curve,
          left: 0, right: 0, bottom: cards ? safe.bottom + 12 : safe.bottom + 12 - cardHeight,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 12), child: _status()),
            SizedBox(
              height: cardHeight,
              child: IgnorePointer(
                ignoring: !cards,
                child: ExcludeSemantics(
                  excluding: !cards,
                  child: AnimatedOpacity(
                    duration: slide, opacity: cards ? 1 : 0,
                    child: PageView.builder(
                      key: const Key('map-cards'),
                      controller: _cards,
                      itemCount: _pins.length,
                      onPageChanged: _onCard,
                      itemBuilder: (_, i) => _DeckCard(
                        controller: _cards, index: i,
                        child: _PlaceCard(
                          key: Key('map-card-${_pins[i].id}'),
                          pin: _pins[i], c: _c, en: d.isEn, distance: _distance(_pins[i]),
                          active: _pins[i].id == _selectedId, onTap: () => _openPlace(_pins[i]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ]),
    );
  }

  Widget _topBar() {
    const layers = ['all', 'events', 'partners'];
    final pill = BoxDecoration(
        color: Colors.white.withValues(alpha: .97), borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100), boxShadow: _lift);
    return Column(key: const Key('map-sticky-top'), mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: pill,
          child: Row(children: [
            _BarButton(key: const Key('map-back-btn'), icon: 'back', label: _c('back'), onTap: _handleBack),
            Expanded(child: TextField(
              key: const Key('map-search-input'),
              controller: _searchCtrl,
              onChanged: _onSearch,
              textInputAction: TextInputAction.search,
              style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink),
              decoration: InputDecoration(
                hintText: _c('search'), hintStyle: PaType.text(15, color: Pa.soft),
                border: InputBorder.none, isDense: true, contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
              ),
            )),
            if (_searchCtrl.text.isNotEmpty)
              _BarButton(icon: 'close', size: 15, label: _c('clearSearch'), onTap: () { _searchCtrl.clear(); _onSearch(''); }),
            PaPressable(
              key: const Key('map-city-btn'),
              onTap: _openCityPicker,
              semanticLabel: _c('cityAria', {'city': _city.isEmpty ? _c('country') : _city}),
              child: Container(
                height: 36,
                constraints: const BoxConstraints(maxWidth: 112),
                padding: const EdgeInsets.fromLTRB(9, 0, 12, 0),
                decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const PaIcon('pin', size: 14, color: Pa.b700),
                  const SizedBox(width: 5),
                  Flexible(child: Text(_city.isEmpty ? _c('country') : _city, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700, height: 1.2))),
                ]),
              ),
            ),
            Stack(clipBehavior: Clip.none, children: [
              _BarButton(key: const Key('map-filters-btn'), icon: 'filter', label: _extraFilters > 0 ? _c('filtersN', {'n': _extraFilters}) : _c('filters'), onTap: _openFilters),
              if (_extraFilters > 0)
                Positioned(right: 1, top: 1, child: IgnorePointer(child: Container(
                  constraints: const BoxConstraints(minWidth: 17), height: 17, alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  decoration: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(99)),
                  child: Text('$_extraFilters', style: PaType.text(10.5, weight: FontWeight.w700, color: Colors.white, height: 1.2)),
                ))),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      // The row runs to the edge and fades there, so a cut chip reads as "there is more".
      ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (rect) => LinearGradient(colors: const [Colors.white, Colors.white, Color(0x00FFFFFF)], stops: [0, 1 - 28 / rect.width, 1]).createShader(rect),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 0, 28, 12),
          child: Row(children: [
            Container(
              height: 40,
              decoration: pill,
              child: SlidingTabIndicator(
                index: layers.indexOf(_layer),
                padding: const EdgeInsets.all(3),
                indicator: BoxDecoration(color: _layer == 'partners' ? Pa.e600 : Pa.b600, borderRadius: BorderRadius.circular(999)),
                tabs: [
                  for (final id in layers)
                    PaPressable(
                      key: Key('map-layer-$id'),
                      onTap: _layer == id ? null : () => _change(() => _layer = id),
                      semanticLabel: _c(id),
                      child: Container(
                        height: 32, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 13),
                        child: AnimatedDefaultTextStyle(
                          duration: Motion.of(context, Motion.fast),
                          style: PaType.text(13, weight: FontWeight.w600, color: _layer == id ? Colors.white : Pa.muted, height: 1.2),
                          child: Text(_c(id)),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (_layer != 'partners') ...[
              for (final id in const ['today', 'weekend']) ...[
                const SizedBox(width: 8),
                _QuickChip(key: Key('map-chip-$id'), label: _c(id), selected: _window == id, onTap: () => _change(() => _window = _window == id ? '' : id)),
              ],
              const SizedBox(width: 8),
              _QuickChip(key: const Key('map-chip-free'), label: _c('free'), selected: _freeOnly, onTap: () => _change(() => _freeOnly = !_freeOnly)),
            ],
          ]),
        ),
      ),
    ]);
  }

  Widget _status() {
    final none = !_loading && !_error && _pins.isEmpty;
    final canReset = _extraFilters > 0 || _query.isNotEmpty || _layer != 'all';
    final credit = _MapCredit(open: _creditOpen, label: _c('source'));
    return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
      Expanded(
        child: _error || none
            ? Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                credit,
                Container(
                  key: Key(_error ? 'map-error' : 'map-empty-state'),
                  padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), boxShadow: _lift),
                  child: Row(children: [
                    Expanded(child: Text(_error ? _c('loadFailed') : _c('empty'), style: PaType.text(13.5, color: Pa.muted, height: 1.35))),
                    if (_error || canReset) ...[
                      const SizedBox(width: 8),
                      PaButton(_error ? _c('retry') : _c('reset'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _error ? _loadPins : _resetFilters),
                    ],
                  ]),
                ),
              ])
            : Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                PaPressable(
                  key: const Key('map-count-pill'),
                  onTap: () { setState(() { _selectedId = null; _cardsOpen = true; }); _fit(); },
                  semanticLabel: '${_pins.length} ${_pins.length == 1 ? _c('place') : _c('places')}. ${_c('showAll')}',
                  child: AnimatedOpacity(
                    duration: Motion.of(context, Motion.fast), opacity: _loading ? .6 : 1,
                    child: Container(
                      height: 40, padding: const EdgeInsets.fromLTRB(13, 0, 16, 0),
                      decoration: BoxDecoration(color: Pa.ink, borderRadius: BorderRadius.circular(999), boxShadow: _lift),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        const PaIcon('map', size: 16, color: Colors.white),
                        const SizedBox(width: 7),
                        AnimatedNumberText('${_pins.length}', style: PaType.num(PaType.text(14, weight: FontWeight.w700, color: Colors.white, height: 1.2))),
                        Text(' ${_pins.length == 1 ? _c('place') : _c('places')}', style: PaType.text(14, weight: FontWeight.w600, color: Colors.white, height: 1.2)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Flexible(child: credit),
              ]),
      ),
      const SizedBox(width: 10),
      PaPressable(
        key: const Key('map-locate-btn'),
        onTap: _locating ? null : _locate,
        semanticLabel: _c('locate'),
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          width: 48, height: 48, alignment: Alignment.center,
          decoration: BoxDecoration(color: _locating ? Pa.b50 : Colors.white, shape: BoxShape.circle, boxShadow: _lift),
          child: PaIcon('locate', size: 21, color: _me != null || _locating ? Pa.b600 : Pa.ink),
        ),
      ),
    ]);
  }
}

/// OpenStreetMap's licence asks for its name on the map. It may fold behind the "i" after five seconds or the first
/// move, as long as the "i" stays (osmfoundation.org/wiki/Licence/Attribution_Guidelines).
class _MapCredit extends StatefulWidget {
  const _MapCredit({required this.open, required this.label});
  final ValueNotifier<bool> open;
  final String label;
  @override
  State<_MapCredit> createState() => _MapCreditState();
}

class _MapCreditState extends State<_MapCredit> {
  Timer? _fold;

  @override
  void initState() {
    super.initState();
    widget.open.addListener(_schedule);
    _schedule();
  }

  @override
  void dispose() {
    _fold?.cancel();
    widget.open.removeListener(_schedule);
    super.dispose();
  }

  void _schedule() {
    _fold?.cancel();
    if (widget.open.value) _fold = Timer(const Duration(seconds: 5), () => widget.open.value = false);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: widget.open,
        builder: (context, open, _) => AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          child: open
              ? PaPressable(
                  key: const Key('map-credit'),
                  onTap: () => launchUrl(Uri.parse('https://www.openstreetmap.org/copyright'), mode: LaunchMode.externalApplication),
                  semanticLabel: '© OpenStreetMap',
                  child: SizedBox(height: 44, child: Center(widthFactor: 1, child: Text('© OpenStreetMap', maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(10.5, color: Pa.muted, height: 1.3)))),
                )
              : PaPressable(
                  key: const Key('map-credit-info'),
                  onTap: () => widget.open.value = true,
                  semanticLabel: widget.label,
                  child: const SizedBox(width: 36, height: 44, child: Center(child: PaIcon('info', size: 15, color: Pa.muted))),
                ),
        ),
      );
}

class _BarButton extends StatelessWidget {
  const _BarButton({super.key, required this.icon, required this.label, required this.onTap, this.size = 20});
  final String icon, label;
  final VoidCallback onTap;
  final double size;
  @override
  Widget build(BuildContext context) => PaPressable(
      onTap: onTap, semanticLabel: label, child: SizedBox(width: size < 18 ? 32 : 42, height: 44, child: Center(child: PaIcon(icon, size: size, color: Pa.ink))));
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(
        selected: selected,
        child: PaPressable(
          onTap: onTap, semanticLabel: label,
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            height: 40, alignment: Alignment.center, padding: const EdgeInsets.symmetric(horizontal: 15),
            decoration: BoxDecoration(
                color: selected ? Pa.ink : Colors.white, borderRadius: BorderRadius.circular(999),
                border: Border.all(color: selected ? Pa.ink : Pa.b100), boxShadow: _lift),
            child: Text(label, style: PaType.text(13, weight: FontWeight.w600, color: selected ? Colors.white : Pa.ink, height: 1.2)),
          ),
        ),
      );
}

/// Pins land one after another when they first show.
class _Entrance extends StatelessWidget {
  const _Entrance({required this.order, required this.child});
  final int order;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final delay = math.min(order, 12) * 28, total = 420 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Motion.of(context, Duration(milliseconds: total)),
      curve: Interval(delay / total, 1, curve: Motion.curve),
      builder: (_, t, child) => Opacity(opacity: t.clamp(0, 1), child: Transform.scale(scale: .4 + .6 * t, alignment: Alignment.bottomCenter, child: child)),
      child: child,
    );
  }
}

class _MeDot extends StatelessWidget {
  const _MeDot();
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(color: Pa.b600.withValues(alpha: .2), shape: BoxShape.circle),
        padding: const EdgeInsets.all(5),
        child: Container(decoration: BoxDecoration(color: Pa.b600, shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2.5))),
      );
}

/// The organizer's or the partner's picture with what it costs or gives; an event of today is marked in amber.
class _PinMarker extends StatelessWidget {
  const _PinMarker({required this.pin, required this.badge, required this.today, required this.selected, required this.onTap});
  final MapPin pin;
  final String badge;
  final bool today, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = today ? Pa.a500 : (pin.isPartner ? Pa.e600 : Pa.b600);
    final letters = Text(pin.monogram, style: PaType.av(15, color: pin.isPartner ? Pa.e700 : Pa.b700));
    final url = pin.avatarSource;
    return PaPressable(
      key: Key('map-pin-${pin.kind}'),
      onTap: onTap,
      semanticLabel: '${pin.title}, $badge',
      child: AnimatedScale(
        scale: selected ? 1.2 : 1,
        alignment: Alignment.bottomCenter,
        duration: Motion.of(context, Motion.fast),
        curve: Motion.curve,
        child: Stack(alignment: Alignment.topCenter, clipBehavior: Clip.none, children: [
          if (selected)
            Positioned(top: 4, child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: 1),
              duration: Motion.of(context, const Duration(milliseconds: 900)),
              curve: Motion.countCurve,
              builder: (_, t, _) => Transform.scale(scale: 1 + 1.5 * t, child: Container(
                  width: 46, height: 46, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: tone.withValues(alpha: .8 * (1 - t)), width: 3)))),
            )),
          Positioned(top: 65, child: CustomPaint(size: const Size(12, 8), painter: _TailPainter(tone))),
          Positioned(top: 4, child: Container(
            width: 46, height: 46,
            decoration: BoxDecoration(shape: BoxShape.circle, color: tone, boxShadow: _lift),
            padding: const EdgeInsets.all(2.5),
            child: Container(
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              padding: const EdgeInsets.all(2),
              child: ClipOval(child: Container(
                color: pin.isPartner ? Pa.e100 : Pa.b100, alignment: Alignment.center,
                child: url == null ? letters : avatarImage(url, size: 37, fallback: letters),
              )),
            ),
          )),
          Positioned(top: 44, child: Container(
            constraints: const BoxConstraints(maxWidth: 98, minHeight: 22),
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(99), border: Border.all(color: Colors.white, width: 1.5)),
            child: Text(badge, maxLines: 1, overflow: TextOverflow.ellipsis, textScaler: TextScaler.noScaling,
                style: PaType.text(11, weight: FontWeight.w700, color: today ? const Color(0xFF3B2300) : Colors.white, height: 1.35)),
          )),
        ]),
      ),
    );
  }
}

class _TailPainter extends CustomPainter {
  const _TailPainter(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
      Path()..moveTo(0, 0)..lineTo(size.width, 0)..lineTo(size.width / 2, size.height)..close(), Paint()..color = color);
  @override
  bool shouldRepaint(_TailPainter old) => old.color != color;
}

/// Nearby places together; the ring shows how many are events (blue) and how many partners (green).
class _ClusterMarker extends StatelessWidget {
  const _ClusterMarker({required this.item, required this.label, required this.onTap});
  final MapClusterItem item;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final share = item.pins.where((p) => p.isEvent).length / item.count;
    return PaPressable(
      key: const Key('map-cluster'),
      onTap: onTap,
      semanticLabel: label,
      child: Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle, boxShadow: _lift,
          gradient: SweepGradient(transform: const GradientRotation(-math.pi / 2), colors: const [Pa.b600, Pa.b600, Pa.e500, Pa.e500], stops: [0, share, share, 1]),
        ),
        padding: const EdgeInsets.all(4),
        child: Container(
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          child: Text('${item.count}', textScaler: TextScaler.noScaling, style: PaType.num(PaType.text(16, weight: FontWeight.w800, color: Pa.ink, height: 1.2))),
        ),
      ),
    );
  }
}

/// The card in front stands full size; its neighbours sit lower and smaller, and follow the finger.
class _DeckCard extends StatelessWidget {
  const _DeckCard({required this.controller, required this.index, required this.child});
  final PageController controller;
  final int index;
  final Widget child;
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: controller,
        builder: (context, child) {
          final page = controller.hasClients && controller.position.haveDimensions ? controller.page ?? 0 : controller.initialPage.toDouble();
          final away = Motion.reduced(context) ? 0.0 : (page - index).abs().clamp(0.0, 1.0);
          return Transform.translate(offset: Offset(0, 8 * away), child: Transform.scale(scale: 1 - .07 * away, child: child));
        },
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 5), child: child),
      );
}

class _Cover extends StatelessWidget {
  const _Cover({required this.pin, this.icon = 28});
  final MapPin pin;
  final double icon;
  @override
  Widget build(BuildContext context) {
    final blank = Container(
      decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topLeft, end: Alignment.bottomRight, colors: pin.isPartner ? const [Pa.e100, Pa.e50] : const [Pa.b100, Pa.b50])),
      alignment: Alignment.center,
      child: PaIcon(pin.isPartner ? 'gift' : 'calendar', size: icon, color: pin.isPartner ? Pa.e600 : Pa.b600),
    );
    return pin.image == null ? blank : Image.network(mediaUrl(pin.image), fit: BoxFit.cover, errorBuilder: (_, _, _) => blank);
  }
}

class _Tags extends StatelessWidget {
  const _Tags({required this.pin, required this.c, required this.en, required this.distance});
  final MapPin pin;
  final MapWords c;
  final bool en;
  final String distance;
  @override
  Widget build(BuildContext context) {
    final when = pinWhen(pin, c, en: en), today = pin.isEvent && daysUntil(pin.startsAt) == 0;
    Widget tag(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Text(text, maxLines: 1, style: PaType.text(11.5, weight: FontWeight.w600, color: fg, height: 1.4)));
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const NeverScrollableScrollPhysics(),
      child: Row(children: [
        tag(pinBadge(pin, c), pin.isPartner ? Pa.e50 : Pa.b50, pin.isPartner ? Pa.e700 : Pa.b700),
        if (when.isNotEmpty) ...[const SizedBox(width: 5), tag(when, today ? Pa.a50 : Pa.ground, today ? Pa.a700 : Pa.muted)],
        if (distance.isNotEmpty) ...[const SizedBox(width: 5), tag(distance, Pa.ground, Pa.muted)],
      ]),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  const _PlaceCard({super.key, required this.pin, required this.c, required this.en, required this.distance, required this.active, required this.onTap});
  final MapPin pin;
  final MapWords c;
  final bool en, active;
  final String distance;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.4,
        child: PaPressable(
          onTap: onTap,
          semanticLabel: '${pin.title}, ${pinBadge(pin, c)}, ${pin.address}',
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: _lift,
              border: Border.all(color: active ? (pin.isPartner ? Pa.e500 : Pa.b500) : Colors.white, width: 1.5),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ClipRRect(borderRadius: BorderRadius.circular(18), child: SizedBox(width: 92, child: _Cover(pin: pin))),
              const SizedBox(width: 13),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                _Tags(pin: pin, c: c, en: en, distance: distance),
                const SizedBox(height: 4),
                Flexible(child: Text(pin.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink, height: 1.22))),
                const SizedBox(height: 2),
                Text(pinSubtitle(pin, c), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12.5, color: Pa.muted, height: 1.3)),
                if (pin.address.isNotEmpty) Row(children: [
                  const PaIcon('pin', size: 12, color: Pa.soft),
                  const SizedBox(width: 4),
                  Expanded(child: Text(pin.address, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, color: Pa.soft, height: 1.3))),
                ]),
              ])),
            ]),
          ),
        ),
      );
}

/// Everything the map knows about a place. Pulls up over the map, the picture first, the actions always at hand.
class _PlaceSheet extends StatelessWidget {
  const _PlaceSheet({required this.pin, required this.c, required this.en, required this.distance, required this.onOpenPage, required this.onDirections});
  final MapPin pin;
  final MapWords c;
  final bool en;
  final String distance;
  final VoidCallback onOpenPage, onDirections;

  @override
  Widget build(BuildContext context) {
    final spots = pin.spotsLeft, cost = pin.meta['minXpCost'];
    final offers = pin.offersCount == 1 ? c('offer1') : c('offersN', {'n': pin.offersCount});
    final rows = [
      ('pin', pin.address),
      ('calendar', pinWhen(pin, c, en: en)),
      if (pin.isEvent && spots != null) ('team', spots == 0 ? c('full') : spots == 1 ? c('spot1') : c('spotsN', {'n': spots})),
      if (pin.isPartner) ('clock', pin.openingHours ?? ''),
      if (pin.isPartner && pin.offersCount > 0) ('gift', cost is num && cost > 0 ? '$offers, ${c('fromCredits', {'n': cost.toInt()})}' : offers),
    ].where((row) => row.$2.isNotEmpty).toList();
    return DraggableScrollableSheet(
      expand: false, snap: true, initialChildSize: .68, minChildSize: .4, maxChildSize: .96,
      builder: (context, scroll) => Material(
        key: const Key('map-detail'),
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        clipBehavior: Clip.antiAlias,
        child: Column(children: [
          Expanded(child: ListView(controller: scroll, padding: EdgeInsets.zero, children: [
            Stack(children: [
              SizedBox(height: 210, width: double.infinity, child: _Cover(pin: pin, icon: 48)),
              Positioned(top: 10, left: 0, right: 0, child: Center(child: Container(
                  width: 44, height: 5, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99), boxShadow: _lift)))),
              Positioned(top: 14, right: 14, child: PaIconButton('close', key: const Key('map-detail-close'), label: c('close'), onTap: () => Navigator.of(context).pop())),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _Tags(pin: pin, c: c, en: en, distance: distance),
                const SizedBox(height: 9),
                Text(pin.title, style: PaType.text(23, weight: FontWeight.w700, color: Pa.ink, height: 1.2, tracking: -.015)),
                const SizedBox(height: 9),
                Row(children: [
                  PaAvatar(name: pin.avatarLabel.isNotEmpty ? pin.avatarLabel : pin.monogram, url: pin.avatarSource, size: 28, radius: 99, color: pin.isPartner ? Pa.e600 : Pa.b600),
                  const SizedBox(width: 9),
                  Expanded(child: Text(pinSubtitle(pin, c), style: PaType.text(14, weight: FontWeight.w600, color: Pa.muted, height: 1.3))),
                ]),
                if (pin.description.isNotEmpty) ...[
                  const SizedBox(height: 13),
                  Text(pin.description, style: PaType.text(14.5, color: Pa.muted, height: 1.5)),
                ],
                const SizedBox(height: 13),
                for (final (icon, text) in rows)
                  Container(
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pa.b100))),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      PaIcon(icon, size: 18, color: pin.isPartner ? Pa.e600 : Pa.b500),
                      const SizedBox(width: 11),
                      Expanded(child: Text(text, style: PaType.text(14, color: Pa.ink, height: 1.35))),
                    ]),
                  ),
              ]),
            ),
          ])),
          Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pa.b100))),
            padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.viewPaddingOf(context).bottom),
            child: Row(children: [
              Expanded(child: PaButton(pin.isEvent ? c('openEvent') : c('openPartner'), key: const Key('map-open-page'), padX: 10,
                  kind: pin.isEvent ? PaBtnKind.blue : PaBtnKind.em, onTap: onOpenPage)),
              const SizedBox(width: 9),
              PaButton(c('directions'), key: const Key('map-directions'), icon: 'route', padX: 14, kind: PaBtnKind.soft, onTap: onDirections),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CityPicker extends StatefulWidget {
  const _CityPicker({required this.cities, required this.current, required this.c});
  final List<String> cities;
  final String current;
  final MapWords c;
  @override
  State<_CityPicker> createState() => _CityPickerState();
}

class _CityPickerState extends State<_CityPicker> {
  String _q = '';

  static String _fold(String s) => s.toLowerCase()
      .replaceAll(RegExp('[ăâ]'), 'a').replaceAll('î', 'i').replaceAll(RegExp('[șş]'), 's').replaceAll(RegExp('[țţ]'), 't');

  @override
  Widget build(BuildContext context) {
    final q = _fold(_q.trim());
    final found = widget.cities.where((name) => _fold(name).contains(q)).toList();
    final options = [if (q.isEmpty) '', ...found];
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(
        key: const Key('map-city-search'),
        onChanged: (v) => setState(() => _q = v),
        style: PaType.text(15, color: Pa.ink),
        decoration: InputDecoration(
          hintText: widget.c('searchCity'), hintStyle: PaType.text(15, color: Pa.soft),
          filled: true, fillColor: Pa.ground, isDense: true, contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
        ),
      ),
      const SizedBox(height: 8),
      if (options.isEmpty)
        Padding(padding: const EdgeInsets.all(14), child: Text(widget.c('noCity'), style: PaType.sub))
      else
        Flexible(child: ListView.builder(
          shrinkWrap: true,
          itemCount: options.length,
          itemBuilder: (context, i) {
            final name = options[i], on = name == widget.current;
            return PaPressable(
              onTap: () => Navigator.of(context).pop(name),
              child: Container(
                constraints: const BoxConstraints(minHeight: 48),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(color: on ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(14)),
                child: Row(children: [
                  Expanded(child: Text(name.isEmpty ? widget.c('allCities') : name,
                      style: PaType.text(15, weight: on ? FontWeight.w700 : FontWeight.w500, color: on ? Pa.b700 : Pa.ink))),
                  if (on) const PaIcon('check', size: 17, color: Pa.b700),
                ]),
              ),
            );
          },
        )),
    ]);
  }
}
