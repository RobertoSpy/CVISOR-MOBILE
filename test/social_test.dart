import 'package:cvisor/core/social.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a username or @username becomes the profile link, and shows as the username again', () {
    for (final typed in ['numele.tau', '@numele.tau', ' numele.tau ']) {
      expect(instagramLink(typed), 'https://instagram.com/numele.tau');
    }
    expect(instagramHandle('https://instagram.com/numele.tau'), 'numele.tau');
    expect(instagramHandle('https://www.instagram.com/numele.tau/?igsh=abc'), 'numele.tau');
  });
  test('a pasted link stays a link; nothing stays nothing', () {
    expect(instagramLink('instagram.com/ana'), 'https://instagram.com/ana');
    expect(instagramLink('https://instagram.com/ana'), 'https://instagram.com/ana');
    expect(instagramLink(''), '');
    expect(instagramHandle('https://instagram.com/p/abc'), 'https://instagram.com/p/abc');
  });
}
