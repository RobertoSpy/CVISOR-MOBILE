import '../../core/api/api.dart';

/// PUT /api/users/me replaces the editable profile. Preserve the other sections when editing one,
/// and omit response metadata: the backend validates a strict schema (as React's ProfilePayload).
Map<String, dynamic> studentProfilePayload(Map<String, dynamic> p) {
  List<Map<String, dynamic>> entries(String key, Set<String> fields) => [
    for (final entry in asList(p[key]))
      {
        for (final field in fields)
          if (entry.containsKey(field)) field: entry[field],
        if (entry.containsKey('id')) 'id': str(entry['id']),
        if ((key == 'education' || key == 'experience') && truthy(entry['is_ongoing'])) 'end': '',
      },
  ];
  return {
    'name': str(p['name'], str(p['full_name'])),
    for (final field in ['first_name', 'last_name'])
      if (str(p[field]).trim().isNotEmpty) field: str(p[field]).trim(),
    for (final field in [
      'headline',
      'bio',
      'location',
      'mobile_phone_country_iso2',
      'mobile_phone',
      'landline_phone_country_iso2',
      'landline_phone',
    ])
      field: str(p[field]),
    'avatarDataUrl': str(
      p['avatar_url'],
      str(p['avatarDataUrl'], str(p['avatarUrl'])),
    ),
    'social': asMap(p['social']),
    'education': entries('education', {
      'id',
      'school',
      'degree',
      'faculty',
      'start',
      'end',
      'is_ongoing',
      'details',
    }),
    'experience': entries('experience', {
      'id',
      'role',
      'company',
      'start',
      'end',
      'is_ongoing',
      'details',
      'participationType',
    }),
    'languages': entries('languages', {
      'id',
      'language_id',
      'language',
      'level',
      'certificate',
    }),
    'opportunityRefs': entries('opportunityRefs', {
      'id',
      'title',
      'role',
      'org',
      'date',
      'tags',
      'rating',
      'testimonial',
      'cover',
      'certificateUrl',
      'media',
    }),
    'videoUrl': str(p['videoUrl'], str(p['video_url'])),
    'allow_hall_of_fame': truthy(p['allow_hall_of_fame']),
    'faculty_id': p['faculty_id'],
    'university_domain': str(p['university_domain']),
  };
}
