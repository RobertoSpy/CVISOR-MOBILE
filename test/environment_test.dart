import 'package:flutter_test/flutter_test.dart';
import 'package:cvisor/core/environment.dart';

void main() {
  test('production native defaults use the existing API/site/CDN deployment', () {
    final env = AppEnvironment.resolve(name: 'production', web: false);
    env.validate();
    expect(env.api, 'https://api.cvisor.ro'); expect(env.site, 'https://cvisor.ro');
    expect(env.uploadedMedia('/uploads/avatars/a.png'), 'https://cdn.cvisor.ro/uploads/avatars/a.png');
    expect(env.uploadedMedia('/api/upload/resumes/a.pdf'), 'https://api.cvisor.ro/api/upload/resumes/a.pdf');
  });
  test('production web uses same-origin API cookies and the common CDN', () {
    final env = AppEnvironment.resolve(name: 'production', web: true);
    env.validate(); expect(env.api, '');
    expect(env.uploadedMedia('/api/upload/resumes/a.pdf'), '/api/upload/resumes/a.pdf');
  });
  test('development keeps emulator and iOS simulator addresses separate', () {
    expect(AppEnvironment.resolve(name: 'development', web: false).api, 'http://10.0.2.2:5000');
    expect(AppEnvironment.resolve(name: 'development', web: false, android: false).api, 'http://127.0.0.1:5000');
    expect(AppEnvironment.resolve(name: 'test', web: true, verify: true).api, '');
  });
  test('staging and production reject local, HTTP, placeholders and verification hooks', () {
    for (final url in ['http://api.cvisor.ro', 'https://localhost', 'https://10.0.2.2', 'https://api.staging.example.com', 'https://api.cvisor.ro/api', 'https://secret@api.cvisor.ro']) {
      expect(() => AppEnvironment.resolve(name: 'production', web: false, api: url).validate(), throwsStateError);
    }
    expect(() => AppEnvironment.resolve(name: 'production', web: true, verify: true).validate(), throwsStateError);
  });
  test('native credentials are isolated by environment and API origin', () {
    final scopes = [
      AppEnvironment.resolve(name: 'production', web: false),
      AppEnvironment.resolve(name: 'staging', web: false, api: 'https://api.staging.cvisor.ro'),
      AppEnvironment.resolve(name: 'development', web: false),
      AppEnvironment.resolve(name: 'development', web: false, api: 'http://192.168.1.20:5000'),
    ].map((e) => e.storageScope).toSet();
    expect(scopes.length, 4);
  });
}
