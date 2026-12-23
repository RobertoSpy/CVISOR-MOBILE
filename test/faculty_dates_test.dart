import 'package:cvisor/core/i18n.dart';
import 'package:cvisor/features/faculty/faculty_posts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a faculty post is checked for its dates like on the server', () {
    String? issue(Map<String, dynamic> f, {bool creating = true}) => facultyDateIssue(f, creating: creating);
    const program = {'type': 'autodezvoltare', 'is_program': true, 'event_start_date': '2099-03-01'};
    expect(issue({'type': 'anunt', 'deadline': '2001-01-01'}), 'deadlinePast');
    expect(issue({'type': 'anunt', 'deadline': '2001-01-01'}, creating: false), isNull);
    expect(issue({'type': 'petrecere', 'deadline': '2099-03-02', 'event_start_date': '2099-03-01'}), 'deadlineAfterEvent');
    expect(issue({...program, 'deadline': '2099-03-01', 'event_end_date': '2099-03-01'}), 'programTooShort');
    expect(issue({...program, 'deadline': '2099-03-09', 'event_end_date': '2099-03-08'}), 'deadlineAfterProgram');
    expect(issue({...program, 'deadline': '2099-03-05T00:00:00.000Z', 'event_end_date': '2099-03-08'}), isNull);
  });

  test('every date message exists in both languages', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final lang in ['ro', 'en']) {
      final d = await loadDict(lang);
      for (final key in ['deadlinePast', 'deadlineAfterEvent', 'programTooShort', 'deadlineAfterProgram']) {
        expect(d.t('facultyEvents.$key'), isNot(contains('facultyEvents')));
      }
    }
  });
}
