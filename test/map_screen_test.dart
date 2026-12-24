import 'dart:async';

import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/student/map_logic.dart';
import 'package:cvisor/features/student/map_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';

final _samplePins = <Map<String, dynamic>>[
  {
    'id': 'event:101',
    'entityId': 101,
    'kind': 'event',
    'lat': 47.17412,
    'lng': 27.57184,
    'title': 'Hackathon CVISOR Iași',
    'subtitle': 'ASII Iași',
    'description': '24 de ore de cod și prototipare în Copou.',
    'badge': 'Gratuit',
    'image': null,
    'address': 'Bulevardul Carol I 11, Iași',
    'city': 'Iași',
    'href': '/app/opportunities/101',
    'meta': {'isFree': true, 'spotsLeft': 18, 'startsAt': '2026-12-20'},
  },
  {
    'id': 'partner:7',
    'entityId': 7,
    'kind': 'partner',
    'lat': 47.16742,
    'lng': 27.57981,
    'title': 'Cafeneaua Studenților',
    'subtitle': '20% reducere la espresso',
    'description': 'Cafea de specialitate aproape de universitate.',
    'badge': '-20%',
    'image': null,
    'address': 'Strada Lăpușneanu 14, Iași',
    'city': 'Iași',
    'href': '/app/partners/7',
    'meta': {'maxDiscount': 20, 'offersCount': 2, 'openingHours': 'L-V 08:00–20:00'},
  },
];

Future<Map<String, dynamic>> _mockFetcher(Map<String, String> query) async {
  final layers = query['layers'] ?? 'all';
  final free = query['free'] == 'true';
  final filtered = _samplePins.where((p) {
    if (layers == 'events' && p['kind'] != 'event') return false;
    if (layers == 'partners' && p['kind'] != 'partner') return false;
    if (free && p['kind'] == 'event' && (p['meta'] as Map)['isFree'] != true) return false;
    return true;
  }).toList();
  return {
    'pins': filtered,
    'counts': {
      'total': filtered.length,
      'events': filtered.where((p) => p['kind'] == 'event').length,
      'partners': filtered.where((p) => p['kind'] == 'partner').length,
    },
    'center': {'lat': 47.171, 'lng': 27.575, 'zoom': 14.5},
  };
}

Future<void> _pumpMap(WidgetTester tester, {required MapPinsFetcher fetcher, MapLocator? locator}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(ProviderScope(child: MaterialApp(home: StudentMapScreen(fetcher: fetcher, locator: locator, enableVectorTiles: false))));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => DictNotifier.initial = await loadDict('ro'));

  group('map_logic pure functions', () {
    test('clusters nearby points at city zoom and separates them at street zoom', () {
      final pins = _samplePins.map(MapPin.fromJson).toList();
      final clustered = clusterMapPins(pins, 9.0);
      expect(clustered.length, 1);
      expect(clustered.first.isCluster, true);
      expect(clustered.first.count, 2);

      final separated = clusterMapPins(pins, 16.8);
      expect(separated.length, 2);
      expect(separated.every((c) => !c.isCluster), true);
    });

    test('events at the same venue stay reachable at street zoom', () {
      final pins = [
        for (var i = 1; i <= 3; i++) MapPin.fromJson({..._samplePins.first, 'id': 'event:$i'}),
      ];
      expect(clusterMapPins(pins, 14).single.isCluster, true);
      final spread = clusterMapPins(pins, 17);
      expect(spread.every((c) => !c.isCluster), true);
      expect(spread.map((c) => '${c.markerLat}:${c.markerLng}').toSet().length, 3);
      expect(spread.every((c) => haversineKm(c.markerLat, c.markerLng, pins.first.lat, pins.first.lng) < 0.08), true);
    });

    test('formats distance and builds routes cleanly', () {
      expect(formatDistanceRo(0.42), '420 m');
      expect(formatDistanceRo(2.34), '2,3 km');
      expect(buildMapRoute(layer: 'events', city: 'Iași', from: 'events'),
          '/app/harta?layer=events&city=Ia%C8%99i&from=events');
      expect(directionsUri(47.16, 27.58).toString(), contains('google.com/maps/dir'));
    });

    test('computePinFocus zooms tightly onto single pin or tight bounds for multiple pins', () {
      expect(computePinFocus(const []), isNull);
      final pins = _samplePins.map(MapPin.fromJson).toList();

      final single = computePinFocus([pins.first]);
      expect(single, isNotNull);
      expect(single!.isBounds, false);
      expect(single.zoom, 16.0);

      final multi = computePinFocus(pins);
      expect(multi, isNotNull);
      expect(multi!.isBounds, true);
      expect(multi.maxZoom, 16.5);
      expect(multi.minLat, closeTo(47.16742, 0.0001));
      expect(multi.maxLat, closeTo(47.17412, 0.0001));
      expect(pins.first.monogram, 'AI');
      expect(pins.last.monogram, 'CS');
    });
  });

  for (final size in const [Size(320, 690), Size(390, 844)]) {
    testWidgets('StudentMapScreen stays compact with zero overflow and full pin -> popup -> modal flow at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = GoRouter(
        initialLocation: '/app/opportunities',
        routes: [
          GoRoute(
            path: '/app/opportunities',
            builder: (ctx, _) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  key: const Key('open-map'),
                  onPressed: () => ctx.push('/app/harta?layer=all&from=events'),
                  child: const Text('Hartă'),
                ),
              ),
            ),
          ),
          GoRoute(
            path: '/app/harta',
            builder: (ctx, s) => StudentMapScreen(
              initialLayer: s.uri.queryParameters['layer'] ?? 'all',
              from: s.uri.queryParameters['from'] ?? '',
              fetcher: _mockFetcher,
              enableVectorTiles: false,
            ),
          ),
        ],
      );

      await tester.pumpWidget(ProviderScope(child: MaterialApp.router(routerConfig: router)));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('open-map')));
      await tester.pumpAndSettle();

      // Sticky top bar stays compact (< 18% of screen height) so >82% is open map.
      final topRect = tester.getRect(find.byKey(const Key('map-sticky-top')));
      expect(topRect.height / size.height, lessThan(0.18));
      expect(find.byKey(const Key('map-back-btn')), findsOneWidget);

      // Both pins visible on "Toate".
      expect(find.byKey(const Key('map-pin-event')), findsOneWidget);
      expect(find.byKey(const Key('map-pin-partner')), findsOneWidget);

      // No pin starts under the search or the cards.
      final cards = tester.getRect(find.byKey(const Key('map-cards')));
      expect(cards.height / size.height, lessThan(0.2));
      for (final kind in ['event', 'partner']) {
        final pin = tester.getRect(find.byKey(Key('map-pin-$kind')));
        expect(pin.top, greaterThan(topRect.bottom - 12), reason: kind);
        expect(pin.bottom, lessThan(cards.top), reason: kind);
      }

      // A pin brings its card to the front.
      await tester.tap(find.byKey(const Key('map-pin-partner')));
      await tester.pumpAndSettle();
      final partnerCard = find.byKey(const Key('map-card-partner:7'));
      expect(tester.getCenter(partnerCard).dx, closeTo(size.width / 2, 2));
      expect(find.descendant(of: partnerCard, matching: find.text('−20%')), findsOneWidget);

      // Turning the deck back flies to the event's pin, in the open part of the map.
      await tester.fling(find.byKey(const Key('map-cards')), const Offset(200, 0), 900);
      await tester.pumpAndSettle();
      final eventCard = find.byKey(const Key('map-card-event:101'));
      expect(tester.getCenter(eventCard).dx, closeTo(size.width / 2, 2));
      final pin = tester.getRect(find.byKey(const Key('map-pin-event')));
      expect(pin.center.dx, closeTo(size.width / 2, 3));
      expect(pin.bottom, lessThan(cards.top));

      // The card opens the place, with the way there and its page.
      await tester.tap(eventCard);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-detail')), findsOneWidget);
      expect(find.text('18 locuri disponibile'), findsOneWidget);
      expect(find.byKey(const Key('map-open-page')), findsOneWidget);
      expect(find.byKey(const Key('map-directions')), findsOneWidget);
      await tester.tap(find.byKey(const Key('map-detail-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-detail')), findsNothing);

      // Only the partners are left on "Parteneri".
      await tester.ensureVisible(find.byKey(const Key('map-layer-partners')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('map-layer-partners')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('map-pin-event')), findsNothing);
      expect(find.byKey(const Key('map-pin-partner')), findsOneWidget);

      // Top-left back button returns cleanly to /app/opportunities.
      await tester.tap(find.byKey(const Key('map-back-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('open-map')), findsOneWidget);
    });
  }

  test('pin words follow the language and the calendar', () {
    String c(String key, [Map<String, Object?> vars = const {}]) => DictNotifier.initial.s('map.$key', vars);
    MapPin pin(String kind, Map<String, dynamic> meta) => MapPin.fromJson({..._samplePins.first, 'kind': kind, 'meta': meta});
    expect(pinBadge(pin('event', {'price': 0}), c), 'Gratuit');
    expect(pinBadge(pin('event', {'price': 15}), c), '15 lei');
    expect(pinBadge(pin('partner', {'offersCount': 1}), c), '1 ofertă');
    expect(pinSubtitle(pin('partner', {'offersCount': 2, 'topOffer': 'Cafea'}), c), 'Cafea');
    final now = DateTime(2026, 12, 22, 23, 30);
    expect(pinWhen(pin('event', {'startsAt': '2026-12-22'}), c, now: now), 'Azi');
    expect(pinWhen(pin('event', {'startsAt': '2026-12-23'}), c, now: now), 'Mâine');
    expect(pinWhen(pin('event', {'startsAt': '2026-12-28'}), c, now: now), 'lun., 28 dec.');
  });

  testWidgets('the map credit folds behind the i after five seconds and opens again from it', (tester) async {
    await tester.pumpWidget(ProviderScope(child: MaterialApp(home: StudentMapScreen(fetcher: _mockFetcher, enableVectorTiles: false))));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('© OpenStreetMap'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('© OpenStreetMap'), findsNothing);
    await tester.tap(find.byKey(const Key('map-credit-info')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('© OpenStreetMap'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map-credit-info')), findsOneWidget);
  });

  testWidgets('an older, slower answer does not replace the newer one', (tester) async {
    final slow = Completer<Map<String, dynamic>>();
    await _pumpMap(tester, fetcher: (q) => q['layers'] == 'events' ? slow.future : _mockFetcher(q));
    await tester.tap(find.byKey(const Key('map-layer-events')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('map-layer-partners')));
    await tester.pumpAndSettle();
    slow.complete(await _mockFetcher({'layers': 'events'}));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('map-pin-event')), findsNothing);
    expect(find.byKey(const Key('map-pin-partner')), findsOneWidget);
  });

  testWidgets('filters chosen in the sheet apply when it is dismissed without the button', (tester) async {
    final asked = <Map<String, String>>[];
    await _pumpMap(tester, fetcher: (q) { asked.add(q); return _mockFetcher(q); });
    await tester.tap(find.byKey(const Key('map-filters-btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Petreceri'));
    await tester.pumpAndSettle();
    expect(asked.length, 1);
    await tester.tapAt(const Offset(195, 20));
    await tester.pumpAndSettle();
    expect(asked.last['types'], 'petrecere');
  });

  testWidgets('my location puts the nearest place first and shows how far it is', (tester) async {
    await _pumpMap(tester, fetcher: _mockFetcher, locator: () async => const LatLng(47.16742, 27.57981));
    await tester.tap(find.byKey(const Key('map-locate-btn')));
    await tester.pumpAndSettle();
    final near = find.byKey(const Key('map-card-partner:7'));
    expect(tester.getCenter(near).dx, closeTo(195, 2));
    expect(find.descendant(of: near, matching: find.text('10 m')), findsOneWidget);
  });
}
