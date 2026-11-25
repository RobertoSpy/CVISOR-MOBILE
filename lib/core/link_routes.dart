/// Canonical website links retain query and fragment data when opened natively.
Uri normalizeAppLink(Uri uri) {
  final segments = uri.pathSegments.toList();
  if (segments.isNotEmpty && ['en', 'ro'].contains(segments.first)) segments.removeAt(0);
  if (segments.isNotEmpty && segments.first == 'student') segments[0] = 'app';
  const facultyDashboard = {'posts', 'profile', 'badges', 'leaderboard', 'organizations', 'notifications'};
  if (segments.length == 2 && segments[0] == 'faculty' && !facultyDashboard.contains(segments[1])) {
    final ref = segments[1];
    if (RegExp(r'^[1-9]\d*$').hasMatch(ref) || RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$').hasMatch(ref) && !RegExp(r'^\d+$').hasMatch(ref)) segments[0] = 'faculty-public';
  }
  if (segments.isEmpty || segments.every((s) => s.isEmpty)) return uri.replace(path: '/');
  return uri.replace(pathSegments: ['', ...segments]);
}

String? partnerKeyFromUri(Uri uri) {
  final query = uri.queryParameters['k'];
  if (query != null && query.isNotEmpty) return query;
  try { return Uri.splitQueryString(uri.fragment)['k']; } catch (_) { return null; }
}
