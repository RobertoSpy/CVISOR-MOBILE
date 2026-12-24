// The app's logic, checked against what the web app does with the same input. Where the web app has
// its own test (frontend/tests/*.test.mjs) the expected values come from running its code.
import 'package:cvisor/core/api/api.dart';
import 'package:cvisor/core/format.dart';
import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/core/session.dart';
import 'package:cvisor/core/ui/sheets.dart';
import 'package:cvisor/features/auth/auth_screens.dart' show safeRedirect;
import 'package:cvisor/features/student/event_detail.dart' show contentRows, countsInCv, isTicketed, resolvedAudience, endOfDay;
import 'package:cvisor/features/student/student_common.dart';
import 'package:cvisor/features/student/profile_model.dart';
import 'package:cvisor/features/common/organization_profile_model.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cvisor/core/ui/cover.dart';

void main() {
  test('organization section saves preserve snake-case response fields and strip server metadata', () {
    final payload = organizationProfilePayload({
      'user_id': 2, 'name': 'Organizație', 'bio': 'Descriere nouă',
      'avatar_url': '/uploads/logo.png', 'banner_url': '/uploads/banner.png',
      'history': 'Istorie', 'volunteer_offer': 'Mentorat', 'founded_year': '2012',
      'contact_persons': [{'id': 1, 'name': 'Contact', 'email': 'contact@example.test', 'avatar_url': 'server-only'}],
      'social': [{'name': 'LinkedIn', 'url': 'https://linkedin.com/company/test'}],
      'faq': [{'id': 'draft-only', 'q': 'Întrebare?', 'a': 'Răspuns'}],
      'faculty_id': 'f1', 'university_domain': 'uni.test', 'affiliation_status': 'approved',
    });
    expect(payload['avatarUrl'], '/uploads/logo.png');
    expect(payload['bannerUrl'], '/uploads/banner.png');
    expect(payload['volunteerOffer'], 'Mentorat');
    expect(payload['founded_year'], 2012);
    expect(payload['social'], {'LinkedIn': 'https://linkedin.com/company/test'});
    expect((payload['contactPersons'] as List).single['id'], '1');
    expect((payload['faq'] as List).single, {'question': 'Întrebare?', 'answer': 'Răspuns'});
    expect(payload['faculty_id'], 'f1');
    expect(payload.containsKey('user_id'), false);
    expect(payload.containsKey('affiliation_status'), false);
    // The association's official page sends what an organization's own form sends (PUT /api/admin/profile, orgProfileSchema).
    final official = organizationProfilePayload({...payload, 'org_type': 'ngo'}, official: true);
    expect(official, organizationProfilePayload({...payload, 'org_type': 'ngo'}));
    expect(official['org_type'], 'ngo');
    expect(official['faculty_id'], 'f1');
    expect(official.containsKey('is_verified'), false);
  });
  test('editing a profile preserves stored sections and excludes strict API metadata', () {
    final payload = studentProfilePayload({
      'user_id': 7, 'completionPercentage': 65, 'name': 'Student Test', 'avatar_url': '/uploads/avatar.png',
      'bio': 'Descriere modificată', 'mobile_phone': '0712345678',
      'first_name': 'Ana Maria', 'last_name': 'Popescu',
      'education': [{'id': 'e1', 'school': 'Universitate', 'degree': 'bachelor', 'start': '2024-10-01', 'end': '2028-07-01', 'is_ongoing': true, 'server_metadata': true}],
      'experience': [{'id': 'x1', 'company': 'Organizație', 'role': 'Voluntar', 'start': '2025-01-01'}],
      'languages': [{'id': 'l1', 'language': 'English', 'level': 'B2'}], 'social': {'instagram': 'https://instagram.com/test'},
    });
    expect(payload.containsKey('user_id'), false);
    expect(payload.containsKey('completionPercentage'), false);
    expect(payload['avatarDataUrl'], '/uploads/avatar.png');
    expect(payload['mobile_phone'], '0712345678');
    expect(payload['first_name'], 'Ana Maria');
    expect(payload['last_name'], 'Popescu');
    expect((payload['education'] as List).single, {'id': 'e1', 'school': 'Universitate', 'degree': 'bachelor', 'start': '2024-10-01', 'end': '', 'is_ongoing': true});
    expect((payload['experience'] as List).single['role'], 'Voluntar');
    expect((payload['languages'] as List).single['level'], 'B2');
    expect(payload['social'], {'instagram': 'https://instagram.com/test'});
  });
  group('i18n', () {
    test('a counted noun is singular after 1', () {
      expect(Dict.interpolate('{n} organizații', {'n': 1}), '1 organizație');
      expect(Dict.interpolate('{n} organizații', {'n': 2}), '2 organizații');
      expect(Dict.interpolate('Expiră în {n} zile', {'n': 1}), 'Expiră în 1 zi');
      expect(Dict.interpolate('{n} zile', {'n': 11}), '11 zile');
    });

    test('interpolate fills {placeholders} and keeps unknown ones', () {
      expect(Dict.interpolate('Bună, {name}!', {'name': 'Ana'}), 'Bună, Ana!');
      expect(Dict.interpolate('{a} și {b}', {'a': 1}), '1 și {b}');
    });
  });

  group('gamification (shared/lib/gamification.ts getLevelProgress)', () {
    test('level 1 with no badges, cost of level 2', () {
      final p = levelProgress(20, const []);
      expect([p.level, p.next, p.cost, p.pct, p.remaining], [1, 2, 50, 40, 30]);
    });
    test('the highest lvlN badge decides the level', () {
      final p = levelProgress(321, const ['lvl2', 'lvl3', 'konami_code']);
      expect([p.level, p.next, p.cost, p.remaining], [3, 4, 400, 79]);
    });
    test('the last level has no next one', () {
      final p = levelProgress(5000, const ['lvl5']);
      expect([p.level, p.next, p.pct, p.remaining], [5, null, 100, 0]);
    });
  });

  group('rewards (features/rewards/rewardFilters.ts)', () {
    final rewards = List.generate(10, (i) => <String, dynamic>{'id': i + 1, 'on_sale': i != 3, 'levels': <dynamic>[], 'partner': <String, dynamic>{}});
    // Expected ids come from the web app's dailyPicks with the same seeds.
    test('dailyPicks matches the web app for the same seed', () {
      expect(dailyPicks(rewards, '2026-11-13:1', 4).map((r) => r['id']), [8, 3, 7, 2]);
      expect(dailyPicks(rewards, '2026-01-01:42', 4).map((r) => r['id']), [10, 1, 9, 3]);
      expect(dailyPicks(rewards, 'x', 4).map((r) => r['id']), [10, 2, 9, 5]);
    });
    test('shownPercent: own discount, else the best tier', () {
      expect(shownPercent({'my_percent': 15, 'levels': []}), 15);
      expect(shownPercent({'levels': [{'percent': 10}, {'percent': 30}]}), 30);
    });
  });

  group('navigation (shared/lib/navigation.ts)', () {
    test('roleHome', () {
      expect(roleHome(Role.student), '/app');
      expect(roleHome(Role.faculty), '/faculty');
      expect(roleHome(null), '/');
    });
    test('safeRedirect keeps own pages and refuses others', () {
      expect(safeRedirect('/app/cv?x=1', Role.student), '/app/cv?x=1');
      expect(safeRedirect('/organization', Role.student), isNull);
      expect(safeRedirect('//evil.example', Role.student), isNull);
      expect(safeRedirect('/login', Role.student), isNull);
      expect(safeRedirect('/register/cont', Role.student), isNull);
    });
  });

  group('media (shared/lib/media/mediaUrl.ts)', () {
    test('absolute URLs stay, uploads go to the API, local site files to the site', () {
      expect(mediaUrl('https://cdn.cvisor.ro/a.png'), 'https://cdn.cvisor.ro/a.png');
      expect(mediaUrl('/uploads/avatars/a.png'), endsWith('/uploads/avatars/a.png'));
      expect(mediaUrl('http://localhost:3000/logo-bulb.png'), endsWith('/logo-bulb.png'));
      expect(mediaUrl(''), '');
    });
  });

  group('API errors (interceptors.ts extractErrorMessage)', () {
    test('field errors are listed after the message', () {
      expect(extractErrorMessage({'message': 'Invalid', 'errors': [{'field': 'email', 'message': 'required'}]}), 'email: required');
      expect(extractErrorMessage({'message': 'Date invalide', 'errors': [{'field': 'deadline', 'message': 'Data limită nu este o dată validă.'}]}), 'Data limită nu este o dată validă.');
      expect(extractErrorMessage({'error': 'Nope'}), 'Nope');
      expect(extractErrorMessage('x'), 'Something went wrong');
    });
  });

  group('events (features/opportunities/audience.ts, eventDisplay.ts)', () {
    test('audience', () {
      expect(resolvedAudience({'type': 'anunt', 'audience': 'students'}), 'all');
      expect(resolvedAudience({'type': 'recrutare'}), 'students');
      expect(resolvedAudience({'type': 'autodezvoltare'}), 'all');
    });
    test('CV and tickets', () {
      expect(countsInCv({'type': 'autodezvoltare'}), isTrue);
      expect(countsInCv({'type': 'petrecere'}), isFalse);
      expect(isTicketed({'type': 'petrecere', 'cta_url': 'https://bilete.ro'}), isTrue);
    });
    test('contentRows: list, lines, {text}', () {
      expect(contentRows(['a', ' ', 'b']), ['a', 'b']);
      expect(contentRows('x\n\n y '), ['x', 'y']);
      expect(contentRows({'text': 'p\nq'}), ['p', 'q']);
    });
    test('endOfDay is the last millisecond of the calendar day', () {
      // Romania's day, whatever the zone of the phone (or of the CI machine, which runs in UTC): 23:59 there is 20:59 UTC.
      final t = DateTime.fromMillisecondsSinceEpoch(endOfDay('2026-05-04')!, isUtc: true);
      expect([t.year, t.month, t.day, t.hour, t.minute], [2026, 5, 4, 20, 59]);
    });
  });

  group('dates (Europe/Bucharest)', () {
    test('winter is UTC+2, summer UTC+3', () {
      expect(bucharest(DateTime.utc(2026, 1, 10, 22, 30)).hour, 0);
      expect(bucharest(DateTime.utc(2026, 7, 10, 22, 30)).hour, 1);
    });
    test('a calendar day keeps its day in any zone', () {
      expect(parseDate('2026-03-29')!.day, 29);
    });
    test('initials', () {
      expect(initials('Andrei Popescu Ion'), 'AP');
      expect(initials('  '), 'C');
    });
  });

  group('calendar (.ics of the share sheet)', () {
    test('a timed event in Bucharest time, an all-day one otherwise', () {
      final timed = buildIcs(const CalendarEvent(title: 'Gala; 2', start: '2026-05-04', time: '18:30 - 20:00', url: 'https://cvisor.ro/oportunitati/1'));
      expect(timed, contains('DTSTART;TZID=Europe/Bucharest:20260504T183000'));
      expect(timed, contains('DTEND;TZID=Europe/Bucharest:20260504T200000'));
      expect(timed, contains(r'SUMMARY:Gala\; 2'));
      final allDay = buildIcs(const CalendarEvent(title: 'Zi', start: '2026-05-31', url: 'u'));
      expect(allDay, contains('DTEND;VALUE=DATE:20260601'));
    });
  });

  group('CSS geometry', () {
    test('linear-gradient(160deg) runs as long as CSS makes it', () {
      final g = cssLinearGradient(160, const Size(390, 240), const [Color(0xFF000000), Color(0xFFFFFFFF)]);
      // |w·sin| + |h·cos| = 390·0.342 + 240·0.940 = 359; half of it along the direction, per half side.
      expect((g.end as Alignment).x, closeTo(0.342 * 179.9 / 195, 0.01));
      expect((g.end as Alignment).y, closeTo(0.940 * 179.9 / 120, 0.01));
    });
  });

  group('session', () {
    test('profile keys per role', () {
      expect(profileKey(Role.student), '/api/users/me');
      expect(profileKey(Role.faculty), '/api/faculty/profile');
      expect(profileSummary(Role.faculty, {'profile': {'name': 'FII'}})['name'], 'FII');
    });
  });
}
