/// shared/lib/social-links.ts: Instagram is typed as a username; what is stored and sent stays the full link.
library;

final _profile = RegExp(r'^https?://(?:www\.)?instagram\.com/@?([A-Za-z0-9._]{1,30})/?(?:\?.*)?$', caseSensitive: false);
final _bare = RegExp(r'^(?:www\.)?instagram\.com/', caseSensitive: false);
final _name = RegExp(r'^@?([A-Za-z0-9._]{1,30})$');

/// What the field shows: the username of a profile link; anything else as it is.
String instagramHandle(String value) => _profile.firstMatch(value)?.group(1) ?? value;

/// What is kept for what was typed: "name" or "@name" becomes the profile link, a pasted link stays a link.
String instagramLink(String input) {
  final value = input.trim();
  if (_bare.hasMatch(value)) return 'https://$value';
  final name = _name.firstMatch(value)?.group(1);
  return name == null ? value : 'https://instagram.com/$name';
}
