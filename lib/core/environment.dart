import 'package:flutter/foundation.dart';

/// Dev tools (the admin's account switcher): on only in a build made with `--dart-define=DEV_TOOLS=true`. It is a
/// compile-time constant, so a build without it does not even contain the code, and [AppEnvironment.validate]
/// refuses to start a production build that has it. Needs `DEV_IMPERSONATION=true` on the API to do anything.
const devToolsEnabled = bool.fromEnvironment('DEV_TOOLS');

/// Only public addresses and feature switches belong in dart-define files, never server secrets.
class AppEnvironment {
  const AppEnvironment({required this.name, required this.api, required this.site, required this.media, required this.web, this.verify = false, this.devTools = false});
  final String name, api, site, media;
  final bool web, verify, devTools;
  String get storageScope => 'cvisor.$name.${Uri.encodeComponent(api)}';
  static final current = resolve(
    name: const String.fromEnvironment('APP_ENV', defaultValue: bool.fromEnvironment('VERIFY') ? 'test' : kReleaseMode ? 'production' : 'development'),
    web: kIsWeb, android: defaultTargetPlatform == TargetPlatform.android,
    api: const String.fromEnvironment('API_BASE'), site: const String.fromEnvironment('SITE_BASE'), media: const String.fromEnvironment('MEDIA_BASE'),
    verify: const bool.fromEnvironment('VERIFY'), devTools: devToolsEnabled,
  );

  static AppEnvironment resolve({required String name, required bool web, bool android = true, String api = '', String site = '', String media = '', bool verify = false, bool devTools = false}) {
    final production = name == 'production';
    String trim(String value) => value.trim().replaceFirst(RegExp(r'/+$'), '');
    final local = android ? '10.0.2.2' : '127.0.0.1';
    return AppEnvironment(name: name, web: web, verify: verify, devTools: devTools,
      api: trim(api.isNotEmpty ? api : web ? '' : production ? 'https://api.cvisor.ro' : 'http://$local:5000'),
      site: trim(site.isNotEmpty ? site : production ? 'https://cvisor.ro' : web ? '' : 'http://$local:3000'),
      media: trim(media.isNotEmpty ? media : production ? 'https://cdn.cvisor.ro' : ''),
    );
  }

  void validate() {
    if (!['development', 'test', 'staging', 'production'].contains(name)) throw StateError('APP_ENV invalid: $name');
    final secure = name == 'production' || name == 'staging';
    for (final entry in {'API_BASE': api, 'SITE_BASE': site, 'MEDIA_BASE': media}.entries) {
      if (entry.value.isEmpty && ((web && entry.key != 'MEDIA_BASE') || entry.key == 'MEDIA_BASE' && !secure)) continue;
      final uri = Uri.tryParse(entry.value);
      if (uri == null || !uri.hasAuthority || !['http', 'https'].contains(uri.scheme) || uri.userInfo.isNotEmpty || uri.hasQuery || uri.hasFragment || (entry.key != 'MEDIA_BASE' && uri.path.isNotEmpty && uri.path != '/')) {
        throw StateError('${entry.key} must be a public HTTP(S) origin without /api, credentials or query parameters.');
      }
      if (secure && (uri.scheme != 'https' || ['localhost', '127.0.0.1', '10.0.2.2', '::1'].contains(uri.host) || uri.host.endsWith('.example.com'))) {
        throw StateError('${entry.key} must use the real HTTPS address for $name.');
      }
    }
    if (secure && verify) throw StateError('VERIFY must be false in $name.');
    if (name == 'production' && devTools) throw StateError('DEV_TOOLS must be false in production.');
  }

  String uploadedMedia(String path) => '${media.isNotEmpty && RegExp(r'^/uploads/(avatars|banners)/').hasMatch(path) ? media : api}$path';
}
