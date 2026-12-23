import 'package:intl/intl.dart';

/// Romania's wall clock (Europe/Bucharest: UTC+2, UTC+3 from the last Sunday of March to the last
/// Sunday of October, 01:00 UTC), where every event time is set.
DateTime bucharest(DateTime t) {
  final u = t.toUtc();
  DateTime lastSunday(int year, int month) {
    final last = DateTime.utc(year, month + 1, 0);
    return DateTime.utc(year, month, last.day - (last.weekday % 7), 1);
  }
  final dst = !u.isBefore(lastSunday(u.year, 3)) && u.isBefore(lastSunday(u.year, 10));
  final w = u.add(Duration(hours: dst ? 3 : 2));
  return DateTime(w.year, w.month, w.day, w.hour, w.minute, w.second);
}

/// Parses an API date: "YYYY-MM-DD" is a calendar day (noon, so no zone moves it); anything else an instant.
DateTime? parseDate(Object? v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  final s = v.toString();
  final day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  if (day.hasMatch(s)) {
    final p = s.split('-').map(int.parse).toList();
    return DateTime(p[0], p[1], p[2], 12);
  }
  final d = DateTime.tryParse(s);
  return d == null ? null : bucharest(d);
}

/// useDateFormat: Intl.DateTimeFormat in ro-RO / en-GB at Bucharest time, first letter upper case.
/// [pattern] is an intl skeleton such as 'EEEE d MMMM', 'd MMM', 'EEE HH:mm'.
String fmtDate(Object? value, String pattern, String locale, {bool capitalize = true}) {
  final d = value is DateTime && value.isUtc ? bucharest(value) : parseDate(value);
  if (d == null) return '';
  final text = DateFormat(pattern, locale == 'en' ? 'en_GB' : 'ro').format(d);
  return capitalize && text.isNotEmpty ? text[0].toUpperCase() + text.substring(1) : text;
}

/// Today in Romania as YYYY-MM-DD (bucharestDay).
String bucharestDay([DateTime? at]) {
  final d = bucharest(at ?? DateTime.now());
  return '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// The instant of a day ("2026-07-01") and an hour ("10:00") on Romania's clock, summer or winter; null when either is
/// wrong. The phone's own zone does not count: a form filled in from London still means Romania's hour.
DateTime? romanianInstant(String day, String clock) {
  final d = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(day.trim());
  final h = RegExp(r'^([01]?\d|2[0-3]):([0-5]\d)(?::([0-5]\d))?$').firstMatch(clock.trim());
  if (d == null || h == null) return null;
  final wall = DateTime.utc(int.parse(d[1]!), int.parse(d[2]!), int.parse(d[3]!), int.parse(h[1]!), int.parse(h[2]!), int.parse(h[3] ?? '0'));
  if (wall.day != int.parse(d[3]!)) return null;
  for (final offset in const [3, 2]) {
    final instant = wall.subtract(Duration(hours: offset));
    final shown = bucharest(instant);
    if (shown.day == wall.day && shown.hour == wall.hour && shown.minute == wall.minute) return instant;
  }
  return null;
}

/// The last moment of a day in Romania, for "is it past" checks; null when there is no date.
DateTime? endOfRomanianDay(Object? value) {
  if (value == null || '$value'.trim().isEmpty) return null;
  final text = '$value'.trim();
  final day = RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(text) ? text : DateTime.tryParse(text) == null ? null : bucharestDay(DateTime.parse(text));
  return day == null ? null : romanianInstant(day, '23:59:59');
}

String _foldPlace(String text) {
  const from = 'ăâîșşțţ', to = 'aaisstt';
  final lower = text.toLowerCase().split('').map((c) => from.contains(c) ? to[from.indexOf(c)] : c);
  return lower.join();
}

/// "Aula Magna, Iași": the place with its city, which an address picked from the suggestions already ends with.
String placeWithCity(Object? location, Object? city) {
  final place = '${location ?? ''}'.trim(), town = '${city ?? ''}'.trim();
  if (place.isEmpty || town.isEmpty) return place.isEmpty ? town : place;
  return _foldPlace(place).contains(_foldPlace(town)) ? place : '$place, $town';
}

/// opportunity.ts getIsOver: archived or expired, or its last day has passed: a program's end; else the event's own day,
/// which comes after the deadline when sign-ups close earlier; else the deadline.
bool eventIsOver(Map<String, dynamic> o) {
  if (o['status'] == 'archived' || o['status'] == 'expired') return true;
  final program = o['is_program'] == true || o['is_program'] == 1 || o['is_program'] == 'true';
  bool given(Object? v) => v != null && '$v'.isNotEmpty;
  final last = program || given(o['event_end_date']) ? o['event_end_date'] : given(o['event_start_date']) ? o['event_start_date'] : o['deadline'];
  final end = endOfRomanianDay(last);
  return end != null && end.isBefore(DateTime.now());
}

/// Short relative time ("acum 5 min", "ieri") as the notification lists show it.
String relativeTime(Object? value, String locale) {
  final d = value is DateTime ? value : DateTime.tryParse('$value');
  if (d == null) return '';
  final diff = DateTime.now().difference(d.toLocal());
  final en = locale == 'en';
  if (diff.inMinutes < 1) return en ? 'just now' : 'acum';
  if (diff.inMinutes < 60) return en ? '${diff.inMinutes} min ago' : 'acum ${diff.inMinutes} min';
  if (diff.inHours < 24) return en ? '${diff.inHours} h ago' : 'acum ${diff.inHours} h';
  if (diff.inDays == 1) return en ? 'yesterday' : 'ieri';
  if (diff.inDays < 7) return en ? '${diff.inDays} days ago' : 'acum ${diff.inDays} zile';
  return fmtDate(d, 'd MMM', locale);
}

/// Initials of a name (two words at most), "C" when there is none.
String initials(String name) {
  final s = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p[0].toUpperCase()).join();
  return s.isEmpty ? 'C' : s;
}
