import 'package:flutter_test/flutter_test.dart';
import 'package:cvisor/core/link_routes.dart';

void main() {
  test('locale and legacy web links resolve without losing query parameters', () {
    expect(normalizeAppLink(Uri.parse('/')).toString(), '/');
    expect(normalizeAppLink(Uri.parse('/en')).toString(), '/');
    expect(normalizeAppLink(Uri.parse('/en/oportunitati/workshop?oras=iasi')).toString(), '/oportunitati/workshop?oras=iasi');
    expect(normalizeAppLink(Uri.parse('/student/cv?preview=1')).toString(), '/app/cv?preview=1');
    expect(normalizeAppLink(Uri.parse('/app/profile?section=about')).toString(), '/app/profile?section=about');
    expect(normalizeAppLink(Uri.parse('/app/applications?applicationId=123')).toString(), '/app/applications?applicationId=123');
    expect(normalizeAppLink(Uri.parse('/en/cv/a%2Fb?q=a%2Bb#details')).toString(), '/cv/a%2Fb?q=a%2Bb#details');
    expect(normalizeAppLink(Uri.parse('/en/faculty/uaic-fii')).toString(), '/faculty-public/uaic-fii');
    expect(normalizeAppLink(Uri.parse('/faculty/profile')).toString(), '/faculty/profile');
  });
  test('partner keys survive canonical fragment links without moving into URL queries', () {
    expect(partnerKeyFromUri(Uri.parse('https://cvisor.ro/partener#k=example-only')), 'example-only');
    expect(partnerKeyFromUri(Uri.parse('/partener?k=legacy-only')), 'legacy-only');
    expect(partnerKeyFromUri(Uri.parse('/partener')), isNull);
  });
}
