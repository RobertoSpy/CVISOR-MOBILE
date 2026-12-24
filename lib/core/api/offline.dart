import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// online: the server answers. offline: the phone has no network. unreachable: there is a network, but CVISOR does
/// not answer over it (a Wi-Fi without internet, or the server is down).
enum Link { online, offline, unreachable }

/// Whether the app reaches CVISOR. While the app is open it looks every few seconds whether the phone has any network
/// address (a local question, nothing is sent); a failed request is checked with /health before anything is shown, so
/// one slow answer does not raise the strip.
class Connection extends ValueNotifier<Link> {
  Connection(this._probe, {Future<bool> Function()? hasNetwork}) : _hasNetwork = hasNetwork ?? _anyAddress, super(Link.online);
  final Future<bool> Function() _probe;
  final Future<bool> Function() _hasNetwork;

  static Future<bool> _anyAddress() async => (await NetworkInterface.list()).isNotEmpty;

  /// Counts the actions refused while offline: the strip answers each with a shake.
  final refused = ValueNotifier(0);

  /// Set by the strip, which follows the language of the app.
  bool english = false;

  bool _network = true;
  int _tries = 0;
  Timer? _next;
  Future<void>? _checking;
  Timer? _watch;

  /// Watches while the app is on screen; [stop] when it is not.
  void start() {
    _watch ??= Timer.periodic(const Duration(seconds: 3), (_) => look());
    unawaited(look());
  }

  void stop() {
    _watch?.cancel();
    _watch = null;
  }

  Future<void> look() async {
    final bool now;
    try {
      now = await _hasNetwork();
    } catch (_) {
      return; // Not told: failed requests still say it.
    }
    if (now != _network) network(now);
  }

  void network(bool available) {
    _network = available;
    if (!available) {
      value = Link.offline;
      _later();
    } else if (value != Link.online) {
      _tries = 0;
      unawaited(check());
    }
  }

  void reached() {
    _next?.cancel();
    _tries = 0;
    _network = true;
    value = Link.online;
  }

  Future<void> check() => _checking ??= _check().whenComplete(() => _checking = null);

  Future<void> _check() async {
    if (await _probe()) return reached();
    value = _network ? Link.unreachable : Link.offline;
    _later();
  }

  void _later() {
    _next?.cancel();
    _next = Timer(Duration(seconds: math.min(30, 3 << math.min(_tries++, 4))), check);
  }

  String get message => switch ((value, english)) {
    (Link.unreachable, false) => 'Nu ne putem conecta la CVISOR. Încearcă din nou în câteva momente.',
    (Link.unreachable, true) => 'We cannot reach CVISOR. Try again in a few moments.',
    (_, false) => 'Ai nevoie de internet pentru asta. Încearcă din nou când revine conexiunea.',
    (_, true) => 'You need the internet for this. Try again when the connection is back.',
  };

  @override
  void dispose() {
    _next?.cancel();
    _watch?.cancel();
    refused.dispose();
    super.dispose();
  }
}

/// The answers behind the screens the person opened, kept on the phone so the same screens open without internet.
/// Only their own everyday pages: nothing of other people (participants, volunteers, the admin's lists), no contracts,
/// identity data, codes or sessions. It is erased at sign-out and when another account signs in.
class OfflineStore {
  OfflineStore({Future<Directory> Function()? folder, this.maxBytes = 2 * 1024 * 1024, this.maxAge = const Duration(days: 14)})
      : _root = folder ?? getApplicationCacheDirectory;

  final Future<Directory> Function() _root;

  /// Everything together, gzipped (JSON shrinks five to ten times). The oldest answers leave first.
  final int maxBytes;
  final Duration maxAge;

  static final _kept = RegExp(
    r'^/api/(?:users/me|notifications|cities(?:/[^/]+)?|map/pins|rewards'
    r'|opportunities(?:/\d+|/cities)?|applications(?:/invitations)?|volunteers/(?:me|meetings)|cv/me(?:/preview)?'
    r'|students/(?:opportunities(?:/\d+|/today)?|saved-opportunities(?:/ids)?|points(?:/history)?|badges|leaderboard|stats/presence(?:/day)?|season-reward)'
    r'|organizations/(?:users/me|badges|leaderboard|opportunities(?:/\d+|/explore(?:/\d+)?)?)'
    r'|faculty/(?:profile|stats|opportunities(?:/\d+)?))$',
  );

  static bool keeps(String path) => _kept.hasMatch(Uri.parse(path).path);

  int? _owner;
  Future<void> _work = Future.value();

  Future<Directory> _folder() async => Directory('${(await _root()).path}/offline');
  Future<File> _file(String key) async => File('${(await _folder()).path}/${const Uuid().v5(Namespace.url.value, key)}');

  /// One at a time, and never in the way of the screen: a full or broken disk only means nothing is saved.
  Future<T?> _run<T>(Future<T?> Function() job) {
    final done = _work.then((_) => job()).then<T?>((v) => v, onError: (_) => null);
    _work = done;
    return done;
  }

  /// Whose answers these are. Another account, or none, starts from an empty folder.
  Future<void> own(int? user) => _run<void>(() async {
    if (user != null && user == _owner) return;
    final folder = await _folder();
    final mark = File('${folder.path}/owner');
    _owner = null;
    if (user == null || !await mark.exists() || await mark.readAsString() != '$user') {
      if (await folder.exists()) await folder.delete(recursive: true);
    }
    if (user == null) return;
    await folder.create(recursive: true);
    await mark.writeAsString('$user');
    _owner = user;
  });

  Future<Object?> read(String key) => _run<Object>(() async {
    if (_owner == null) return null;
    final file = await _file(key);
    if (!await file.exists()) return null;
    if (DateTime.now().difference(await file.lastModified()) > maxAge) {
      await file.delete();
      return null;
    }
    return jsonDecode(utf8.decode(gzip.decode(await file.readAsBytes())));
  });

  Future<void> write(String key, Object? data) => _run<void>(() async {
    if (_owner == null || data == null) return;
    final bytes = gzip.encode(utf8.encode(jsonEncode(data)));
    if (bytes.length > maxBytes ~/ 8) return;
    await (await _file(key)).writeAsBytes(bytes, flush: false);
    await _trim();
  });

  Future<void> _trim() async {
    final files = <(File, FileStat)>[
      await for (final entry in (await _folder()).list())
        if (entry is File && !entry.path.endsWith('owner')) (entry, await entry.stat()),
    ];
    var total = files.fold(0, (sum, f) => sum + f.$2.size);
    if (total <= maxBytes) return;
    files.sort((a, b) => a.$2.modified.compareTo(b.$2.modified));
    for (final (file, stat) in files) {
      if (total <= maxBytes) return;
      await file.delete();
      total -= stat.size;
    }
  }
}
