import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart' show ThemeReader;

/// The drawing of the map comes from CVisor's server in small tiles, never from the app's package (Romania is hundreds
/// of megabytes). The phone keeps what it has seen: tiles on disk (VectorTileLayer, 30 days) and the style here, so
/// the map opens at once the second time, and places already seen show without a network too.
class MapTiles {
  static const _key = 'cvisor:map_style';

  /// The saved style first, then the server's when it differs. Nothing while the server has no map file.
  static Stream<Style> styles(Future<Object?> Function() fetch) async* {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    if (saved != null) {
      final style = read(saved);
      if (style != null) yield style;
    }
    final String fresh;
    try {
      fresh = jsonEncode(await fetch());
    } catch (_) {
      return; // No network: the saved one stays, or the pins stand on plain paper.
    }
    if (fresh == saved) return;
    final style = read(fresh);
    if (style == null) return;
    await prefs.setString(_key, fresh);
    yield style;
  }

  static Style? read(String text) {
    try {
      final json = jsonDecode(text) as Map<String, dynamic>;
      final providers = <String, VectorTileProvider>{};
      for (final MapEntry(:key, :value) in (json['sources'] as Map<String, dynamic>).entries) {
        final tiles = (value as Map<String, dynamic>)['tiles'] as List;
        providers[key] = MapTileProvider(tiles.first as String, minimumZoom: value['minzoom'] as int, maximumZoom: value['maxzoom'] as int);
      }
      return providers.isEmpty ? null : Style(theme: ThemeReader().read(json), providers: TileProviders(providers));
    } catch (_) {
      return null;
    }
  }
}

/// Tiles over one kept-open connection. The library's own provider opens a new one for each tile, which on a phone's
/// network costs more than the tile.
class MapTileProvider extends VectorTileProvider {
  MapTileProvider(this.template, {required this.minimumZoom, required this.maximumZoom, @visibleForTesting Dio? client}) : _client = client ?? _shared;

  static final _shared = Dio(BaseOptions(
    responseType: ResponseType.bytes, connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(seconds: 20), validateStatus: (_) => true,
  ));

  final String template;
  final Dio _client;
  @override
  final int minimumZoom, maximumZoom;
  @override
  TileOffset get tileOffset => TileOffset.DEFAULT;

  @override
  Future<Uint8List> provide(TileIdentity tile) async {
    final url = template.replaceFirst('{z}', '${tile.z}').replaceFirst('{x}', '${tile.x}').replaceFirst('{y}', '${tile.y}');
    final Response<List<int>> response;
    try {
      response = await _client.get<List<int>>(url);
    } on DioException catch (e) {
      throw ProviderException(message: e.message ?? 'map tile', retryable: Retryable.retry);
    }
    // 204: outside the country, so an empty tile and not a failure to try again.
    if (response.statusCode == 204) return Uint8List(0);
    if (response.statusCode != 200) {
      final status = response.statusCode ?? 0;
      throw ProviderException(message: 'map tile: HTTP $status', statusCode: status, retryable: status == 429 || status >= 500 ? Retryable.retry : Retryable.none);
    }
    return Uint8List.fromList(response.data ?? const []);
  }
}
