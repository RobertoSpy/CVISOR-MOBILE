import 'dart:math' as math;
import '../../core/format.dart';

class MapPin {
  const MapPin({
    required this.id,
    required this.entityId,
    required this.kind,
    required this.lat,
    required this.lng,
    required this.title,
    required this.subtitle,
    required this.description,
    required this.badge,
    this.avatar,
    this.avatarLabel = '',
    required this.image,
    required this.address,
    required this.city,
    required this.href,
    required this.meta,
  });

  final String id;
  final int entityId;
  final String kind; // 'event' | 'partner'
  final double lat;
  final double lng;
  final String title;
  final String subtitle;
  final String description;
  final String badge;
  final String? avatar;
  final String avatarLabel;
  final String? image;
  final String address;
  final String? city;
  final String href;
  final Map<String, dynamic> meta;

  bool get isEvent => kind == 'event';
  bool get isPartner => kind == 'partner';
  bool get isFree => meta['isFree'] == true;
  int? get spotsLeft => meta['spotsLeft'] is num ? (meta['spotsLeft'] as num).toInt() : null;
  int get offersCount => meta['offersCount'] is num ? (meta['offersCount'] as num).toInt() : 0;
  String? get startsAt => meta['startsAt'] is String ? meta['startsAt'] as String : null;
  String? get openingHours => meta['openingHours'] is String ? meta['openingHours'] as String : null;
  String? get avatarSource => (avatar != null && avatar!.isNotEmpty) ? avatar : (isPartner ? image : null);

  String get monogram {
    final organizer = meta['organizerName'] is String ? (meta['organizerName'] as String) : '';
    final fallback = isPartner
        ? title
        : (organizer.isNotEmpty ? organizer : (subtitle.isNotEmpty ? subtitle : title));
    final raw = (avatarLabel.isNotEmpty ? avatarLabel : fallback).trim();
    if (raw.isEmpty) return 'CV';
    final parts = raw.split(RegExp(r'\s+')).where((s) => s.isNotEmpty).toList();
    if (parts.length >= 2) return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    return raw.substring(0, math.min(2, raw.length)).toUpperCase();
  }

  factory MapPin.fromJson(Map<String, dynamic> raw) => MapPin(
        id: '${raw['id'] ?? ''}',
        entityId: (raw['entityId'] is num) ? (raw['entityId'] as num).toInt() : 0,
        kind: raw['kind'] == 'partner' ? 'partner' : 'event',
        lat: (raw['lat'] is num) ? (raw['lat'] as num).toDouble() : 0,
        lng: (raw['lng'] is num) ? (raw['lng'] as num).toDouble() : 0,
        title: '${raw['title'] ?? ''}',
        subtitle: '${raw['subtitle'] ?? ''}',
        description: '${raw['description'] ?? ''}',
        badge: '${raw['badge'] ?? ''}',
        avatar: raw['avatar'] is String && (raw['avatar'] as String).isNotEmpty ? raw['avatar'] as String : null,
        avatarLabel: '${raw['avatarLabel'] ?? ''}',
        image: raw['image'] is String && (raw['image'] as String).isNotEmpty ? raw['image'] as String : null,
        address: '${raw['address'] ?? ''}',
        city: raw['city'] is String && (raw['city'] as String).isNotEmpty ? raw['city'] as String : null,
        href: '${raw['href'] ?? '/app/opportunities'}',
        meta: raw['meta'] is Map ? Map<String, dynamic>.from(raw['meta'] as Map) : const {},
      );
}

class MapClusterItem {
  const MapClusterItem.single(this.pin)
      : id = '',
        lat = 0,
        lng = 0,
        spread = false,
        count = 1,
        pins = const [];

  /// A pin drawn next to its venue because others share the same spot.
  const MapClusterItem.spread(MapPin this.pin, {required this.lat, required this.lng})
      : id = '',
        spread = true,
        count = 1,
        pins = const [];

  const MapClusterItem.group({
    required this.id,
    required this.lat,
    required this.lng,
    required this.pins,
  })  : pin = null,
        spread = false,
        count = pins.length;

  final MapPin? pin;
  final String id;
  final double lat;
  final double lng;
  final int count;
  final bool spread;
  final List<MapPin> pins;

  bool get isCluster => pin == null;
  double get markerLat => spread ? lat : (pin?.lat ?? lat);
  double get markerLng => spread ? lng : (pin?.lng ?? lng);
  String get key => pin?.id ?? id;
}

const _spreadZoom = 16.5;
const _pinWidthPx = 84;

/// Pins sharing a venue never separate by zooming, so at street zoom they are laid out in a ring around it.
List<MapClusterItem> _spreadPins(List<MapPin> group, double lat, double lng, double zoom) {
  final radiusPx = math.max(46.0, group.length * _pinWidthPx / (2 * math.pi));
  final lngRadius = radiusPx * 360 / (256 * math.pow(2, zoom));
  final latRadius = lngRadius * math.cos(lat * math.pi / 180);
  return [
    for (var i = 0; i < group.length; i++)
      MapClusterItem.spread(
        group[i],
        lat: lat + latRadius * math.sin(math.pi + 2 * math.pi * i / group.length),
        lng: lng + lngRadius * math.cos(math.pi + 2 * math.pi * i / group.length),
      ),
  ];
}

/// Pins closer than this on the screen would cover each other.
const _touchPx = 46.0, _touchStreetPx = 24.0;

/// Pins that would cover each other at this zoom, together; each joins the nearest group already within reach.
List<List<MapPin>> _groupPins(List<MapPin> pins, double zoom) {
  final world = 256 * math.pow(2, zoom), reach = zoom >= _spreadZoom ? _touchStreetPx : _touchPx;
  final centers = <math.Point<double>>[], groups = <List<MapPin>>[];
  for (final pin in pins) {
    final sin = math.sin(pin.lat * math.pi / 180);
    final at = math.Point<double>((pin.lng / 360 + .5) * world, (.5 - math.log((1 + sin) / (1 - sin)) / (4 * math.pi)) * world);
    var near = -1;
    var best = reach;
    for (final (i, center) in centers.indexed) {
      final d = center.distanceTo(at);
      if (d < best) { best = d; near = i; }
    }
    if (near < 0) { centers.add(at); groups.add([pin]); continue; }
    final n = groups[near].length, c = centers[near];
    centers[near] = math.Point((c.x * n + at.x) / (n + 1), (c.y * n + at.y) / (n + 1));
    groups[near].add(pin);
  }
  return groups;
}

/// What is drawn at this zoom: single pins, and groups where pins would cover each other.
List<MapClusterItem> clusterMapPins(List<MapPin> pins, double zoom) {
  final out = <MapClusterItem>[];
  for (final group in _groupPins(pins, zoom)) {
    if (group.length == 1) {
      out.add(MapClusterItem.single(group.first));
    } else {
      final avgLat = group.fold<double>(0, (s, p) => s + p.lat) / group.length;
      final avgLng = group.fold<double>(0, (s, p) => s + p.lng) / group.length;
      if (zoom >= _spreadZoom) {
        out.addAll(_spreadPins(group, avgLat, avgLng, zoom));
        continue;
      }
      out.add(MapClusterItem.group(id: 'cluster:${group.map((p) => p.id).join('+')}', lat: avgLat, lng: avgLng, pins: group));
    }
  }
  return out;
}

Map<String, String> buildMapQuery({
  required String layer,
  required String city,
  required String q,
  required String window,
  required bool freeOnly,
  required List<String> types,
}) {
  final out = <String, String>{'layers': layer};
  if (city.trim().isNotEmpty) out['city'] = city.trim();
  if (q.trim().isNotEmpty) out['q'] = q.trim();
  if (window.isNotEmpty) out['window'] = window;
  if (freeOnly) out['free'] = 'true';
  if (types.isNotEmpty) out['types'] = types.join(',');
  return out;
}

String buildMapRoute({String layer = 'all', String city = '', String from = ''}) {
  final q = <String, String>{};
  if (layer != 'all' && layer.isNotEmpty) q['layer'] = layer;
  if (city.trim().isNotEmpty) q['city'] = city.trim();
  if (from.isNotEmpty) q['from'] = from;
  if (q.isEmpty) return '/app/harta';
  return Uri(path: '/app/harta', queryParameters: q).toString();
}

Uri directionsUri(double lat, double lng) =>
    Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${Uri.encodeComponent('$lat,$lng')}');

double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  double toRad(double d) => d * math.pi / 180;
  final dLat = toRad(lat2 - lat1);
  final dLng = toRad(lng2 - lng1);
  final sinLat = math.sin(dLat / 2);
  final sinLng = math.sin(dLng / 2);
  final h = sinLat * sinLat + math.cos(toRad(lat1)) * math.cos(toRad(lat2)) * sinLng * sinLng;
  return 6371 * 2 * math.atan2(math.sqrt(h), math.sqrt(1 - h));
}

String formatDistanceRo(double km) {
  if (!km.isFinite || km < 0) return '';
  if (km < 1) return '${math.max(10, ((km * 1000) / 10).round() * 10)} m';
  if (km < 10) return '${km.toStringAsFixed(1).replaceAll('.', ',')} km';
  return '${km.round()} km';
}

class MapPinFocus {
  const MapPinFocus.point({required this.lat, required this.lng, required this.zoom})
      : isBounds = false,
        minLat = lat,
        maxLat = lat,
        minLng = lng,
        maxLng = lng,
        maxZoom = zoom;

  const MapPinFocus.bounds({
    required this.minLat,
    required this.maxLat,
    required this.minLng,
    required this.maxLng,
    required this.maxZoom,
  })  : isBounds = true,
        lat = (minLat + maxLat) / 2,
        lng = (minLng + maxLng) / 2,
        zoom = maxZoom;

  final bool isBounds;
  final double lat;
  final double lng;
  final double zoom;
  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;
  final double maxZoom;
}

/// Computes the tightest camera focus covering all visible pins so the map opens
/// zoomed directly onto active events/partners rather than showing the whole country.
MapPinFocus? computePinFocus(List<MapPin> pins) {
  if (pins.isEmpty) return null;
  if (pins.length == 1) {
    return MapPinFocus.point(lat: pins.first.lat, lng: pins.first.lng, zoom: 16.0);
  }
  double minLat = double.infinity;
  double maxLat = -double.infinity;
  double minLng = double.infinity;
  double maxLng = -double.infinity;
  for (final p in pins) {
    if (p.lat < minLat) minLat = p.lat;
    if (p.lat > maxLat) maxLat = p.lat;
    if (p.lng < minLng) minLng = p.lng;
    if (p.lng > maxLng) maxLng = p.lng;
  }
  if ((maxLat - minLat) <= 0.0004 && (maxLng - minLng) <= 0.0004) {
    return MapPinFocus.point(lat: (minLat + maxLat) / 2, lng: (minLng + maxLng) / 2, zoom: 16.5);
  }
  return MapPinFocus.bounds(
    minLat: minLat,
    maxLat: maxLat,
    minLng: minLng,
    maxLng: maxLng,
    maxZoom: 16.5,
  );
}

/// Looks a word up in the `map` section of the student copy, as the site does.
typedef MapWords = String Function(String key, [Map<String, Object?> vars]);

String pinBadge(MapPin pin, MapWords c) {
  if (pin.isEvent) {
    final price = pin.meta['price'];
    return price is num && price > 0 ? c('price', {'n': price % 1 == 0 ? price.toInt() : price}) : c('free');
  }
  final discount = pin.meta['maxDiscount'];
  if (discount is num && discount > 0) return '−${discount % 1 == 0 ? discount.toInt() : discount}%';
  if (pin.offersCount > 0) return pin.offersCount == 1 ? c('offerBadge1') : c('offersBadgeN', {'n': pin.offersCount});
  return c('partner');
}

/// Who organizes an event, or a partner's best offer.
String pinSubtitle(MapPin pin, MapWords c) {
  if (pin.isEvent) {
    final organizer = pin.meta['organizerName'];
    return organizer is String && organizer.isNotEmpty ? organizer : pin.subtitle;
  }
  final top = pin.meta['topOffer'];
  if (top is String && top.isNotEmpty) return top;
  if (pin.offersCount > 0) return pin.offersCount == 1 ? c('offer1') : c('offersN', {'n': pin.offersCount});
  return c('partner');
}

/// Days from today to an event, on Romania's calendar; null without a date.
int? daysUntil(String? iso, [DateTime? now]) {
  final date = parseDate(iso);
  if (date == null) return null;
  final today = now ?? bucharest(DateTime.now());
  return DateTime.utc(date.year, date.month, date.day).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
}

const _daysRo = ['lun.', 'mar.', 'mie.', 'joi', 'vin.', 'sâm.', 'dum.'];
const _daysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _monthsRo = ['ian.', 'feb.', 'mar.', 'apr.', 'mai', 'iun.', 'iul.', 'aug.', 'sept.', 'oct.', 'nov.', 'dec.'];
const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sept', 'Oct', 'Nov', 'Dec'];

String pinWhen(MapPin pin, MapWords c, {bool en = false, DateTime? now}) {
  if (!pin.isEvent) return '';
  final days = daysUntil(pin.startsAt, now);
  if (days == null) return '';
  if (days == 0) return c('today');
  if (days == 1) return c('tomorrow');
  final date = parseDate(pin.startsAt)!;
  return '${(en ? _daysEn : _daysRo)[date.weekday - 1]}, ${date.day} ${(en ? _monthsEn : _monthsRo)[date.month - 1]}';
}
