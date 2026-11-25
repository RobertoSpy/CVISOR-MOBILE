import '../../core/api/api.dart';

/// Both organization and official-platform editors use the backend's organization contract.
/// Saving one section preserves the other sections and strips GET-only fields.
Map<String, dynamic> organizationProfilePayload(Map<String, dynamic> p, {bool official = false}) {
  String value(String camel, String snake) => str(p[camel] ?? p[snake]);
  List<Map<String, dynamic>> people(dynamic rows, {bool leaders = false}) => [
    for (final row in asList(rows)) {
      if (row['id'] != null) 'id': '${row['id']}',
      for (final k in ['name', 'role', 'email', 'phone', if (leaders) 'responsibilities'])
        k: str(row[k]).trim(),
    },
  ];
  return {
    for (final k in ['name', 'headline', 'bio', 'history', 'location', 'address']) k: str(p[k]).trim(),
    'volunteerOffer': value('volunteerOffer', 'volunteer_offer'),
    'avatarUrl': value('avatarUrl', 'avatar_url'),
    'bannerUrl': value('bannerUrl', 'banner_url'),
    'videoUrl': value('videoUrl', 'video_url'),
    'founded_year': ?int.tryParse(str(p['founded_year'])),
    'social': p['social'] is List
        ? {for (final r in asList(p['social'])) if (str(r['name']).isNotEmpty) str(r['name']): str(r['url'])}
        : asMap(p['social']),
    'contactPersons': people(p['contactPersons'] ?? p['contact_persons']),
    'keyPeople': people(p['keyPeople'], leaders: true),
    'faq': [for (final f in asList(p['faq'])) {
      'question': str(f['question'] ?? f['q']),
      'answer': str(f['answer'] ?? f['a']),
    }],
    if (official) ...{'website': str(p['website']), 'org_type': 'platform', 'is_verified': true}
    else ...{
      if (str(p['org_type']).isNotEmpty) 'org_type': p['org_type'],
      'university_domain': str(p['university_domain']),
      'faculty_id': p['faculty_id'],
    },
  };
}
