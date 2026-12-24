import 'dart:convert';

import 'package:cvisor/features/student/map_tiles.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vector_map_tiles/vector_map_tiles.dart';

Map<String, dynamic> _style(String version) => {
  'version': 8,
  'name': 'CVISOR Local Paper OSM',
  'sources': {'cvisor': {'type': 'vector', 'tiles': ['https://api.test/api/map/tiles/{z}/{x}/{y}.mvt?v=$version'], 'minzoom': 0, 'maxzoom': 15}},
  'layers': [
    {'id': 'background', 'type': 'background', 'paint': {'background-color': '#f6f8fb'}},
    {'id': 'water', 'type': 'fill', 'source': 'cvisor', 'source-layer': 'water', 'paint': {'fill-color': '#dbeafe'}},
  ],
};

String _tilesOf(Style style) => (style.providers.get('cvisor') as MapTileProvider).template;

class _Adapter implements HttpClientAdapter {
  _Adapter(this.answer);
  final ResponseBody Function(Uri) answer;
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? body, Future<void>? cancel) async => answer(options.uri);
  @override
  void close({bool force = false}) {}
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the second opening starts from the phone, and works without a network', () async {
    expect((await MapTiles.styles(() async => _style('a')).toList()).length, 1);
    final offline = await MapTiles.styles(() async => throw Exception('no network')).toList();
    expect(offline.map(_tilesOf), ['https://api.test/api/map/tiles/{z}/{x}/{y}.mvt?v=a']);
  });

  test('an unchanged map is not drawn twice, a new one replaces the saved one', () async {
    await MapTiles.styles(() async => _style('a')).toList();
    expect((await MapTiles.styles(() async => _style('a')).toList()).length, 1);
    final changed = await MapTiles.styles(() async => _style('b')).toList();
    expect(changed.map((s) => _tilesOf(s).split('=').last), ['a', 'b']);
    expect((await MapTiles.styles(() async => throw Exception()).toList()).map((s) => _tilesOf(s).split('=').last), ['b']);
  });

  test('a server without the map file leaves plain paper and is not remembered', () async {
    expect(await MapTiles.styles(() async => {'version': 8, 'sources': <String, dynamic>{}, 'layers': []}).toList(), isEmpty);
    expect((await SharedPreferences.getInstance()).getKeys(), isEmpty);
  });

  test('a tile outside the country is empty, a busy server is tried again', () async {
    final client = Dio(BaseOptions(responseType: ResponseType.bytes, validateStatus: (_) => true))
      ..httpClientAdapter = _Adapter((uri) => switch (uri.path) {
        '/9/1/2' => ResponseBody.fromBytes(utf8.encode('tile'), 200),
        '/9/3/4' => ResponseBody.fromBytes(const [], 204),
        _ => ResponseBody.fromBytes(const [], 429),
      });
    final tiles = MapTileProvider('https://api.test/{z}/{x}/{y}', minimumZoom: 0, maximumZoom: 15, client: client);
    expect(utf8.decode(await tiles.provide(TileIdentity(9, 1, 2))), 'tile');
    expect(await tiles.provide(TileIdentity(9, 3, 4)), isEmpty);
    expect(tiles.provide(TileIdentity(9, 5, 6)), throwsA(isA<ProviderException>().having((e) => e.retryable, 'retryable', Retryable.retry)));
  });
}
