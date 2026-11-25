import 'dart:typed_data';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/exports/markup.dart';
import '../../core/exports/pdf_document.dart';
import '../student/event_detail.dart' show competencies;
import 'cv_document.dart' show formatCvPeriod, monthYear, publicCvUrl;

PdfExport cvPdf(Map<String, dynamic> data, Dict d, {String? publicRouteSlug, List<Map<String, dynamic>> degrees = const [], List<Map<String, dynamic>> languages = const []}) {
  final cv = asMap(data['cv']).isNotEmpty ? asMap(data['cv']) : data, p = asMap(data['profile']);
  String c(String k, [Map<String, Object?> values = const {}]) => d.t('cvDocument.$k', values);
  final name = str(cv['full_name'], str(p['name'], c('candidateFallback')));
  final out = StringBuffer('<h1>${exportText(name)}</h1>');
  final avatar = str(p['avatarUrl'], str(p['avatar_url'], str(cv['avatar_url'])));
  if (avatar.isNotEmpty) out.write('<img src="portrait">');
  void paragraph(Object? value) { if (str(value).trim().isNotEmpty) out.write('<p>${exportText(value)}</p>'); }
  void heading(String value) => out.write('<h2>${exportText(value)}</h2>');
  void sub(Object? value) { if (str(value).trim().isNotEmpty) out.write('<h3>${exportText(value)}</h3>'); }
  String label(List<Map<String, dynamic>> list, String value, {Object? id}) {
    final match = list.where((e) => (id != null && '${e['id']}' == '$id') || [e['code'], e['name_ro'], e['name_en']].any((n) => '$n'.toLowerCase() == value.toLowerCase())).firstOrNull;
    return match == null ? value : str(d.isEn ? match['name_en'] : match['name_ro'], value);
  }
  paragraph(str(cv['headline'], str(p['headline'])));
  paragraph([p['location'], p['email'], [p['mobile_phone_prefix'], p['mobile_phone']].where((v) => str(v).isNotEmpty).join(' '), p['faculty_name'], p['university_name']].where((v) => str(v).isNotEmpty).join(' · '));
  for (final e in asMap(p['social']).entries) { if (e.value is String && RegExp(r'^https?://', caseSensitive: false).hasMatch(e.value)) paragraph('${e.key}: ${e.value}'); }
  final uuid = str(cv['public_uuid']);
  if (uuid.isNotEmpty) paragraph('ID: ${uuid.substring(0, uuid.length.clamp(0, 8)).toUpperCase()}');
  final bio = str(cv['summary'], str(p['bio']));
  if (bio.isNotEmpty) { heading(c('summary')); paragraph(bio); }
  final education = asList(p['education']).where((e) => '${e['degree'] ?? ''}${e['school'] ?? ''}${e['faculty'] ?? ''}${e['details'] ?? ''}'.trim().isNotEmpty);
  if (education.isNotEmpty) heading(c('education'));
  for (final e in education) { sub(str(e['school'], c('educationFallback'))); paragraph(formatCvPeriod(e, d.locale, c('present'))); paragraph(e['faculty']); paragraph(label(degrees, str(e['degree']))); paragraph(e['details']); }
  final work = asList(p['experience']);
  if (work.isNotEmpty) heading(d.isEn ? 'Work experience' : 'Experiență profesională');
  for (final e in work) { sub(e['role']); paragraph(formatCvPeriod(e, d.locale, c('present'))); paragraph(e['company']); paragraph(e['details']); }
  final honors = asList(data['honors']).where((e) => str(e['name']).trim().isNotEmpty);
  if (honors.isNotEmpty) heading(c('honors'));
  for (final e in honors) { sub(e['name']); paragraph(monthYear(e['awarded_at'], d.locale)); paragraph(e['description']); paragraph(c('awardedBy', {'name': e['awarded_by']})); if (e['verify_uuid'] != null) paragraph('${Env.siteBase}/verify/${e['verify_uuid']}'); }
  final memberships = asList(data['memberships']).where((e) => '${e['org_name'] ?? ''}${e['role_label'] ?? ''}${e['org_role'] ?? ''}'.trim().isNotEmpty);
  if (memberships.isNotEmpty) heading(c('leadership'));
  for (final e in memberships) {
    sub('${str(e['role_label'], str(e['org_role'], c('roleFallback')))} · ${str(e['org_name'])}'); paragraph(e['department_name']);
    paragraph('${str(e['start_date_formatted'], c('enrolled'))} ${e['status'] == 'active' ? '– ${c('present')}' : e['left_at'] != null ? '– ${monthYear(e['left_at'], d.locale)}' : ''}');
    for (final h in asList(e['role_history']).skip(1)) { paragraph('${c('earlierRoles')}: ${str(h['org_role'], c('roleFallback'))} · ${str(h['department_name'])} (${monthYear(h['started_on'], d.locale)} – ${monthYear(h['ended_on'], d.locale)})'); }
    paragraph(e['learnings']);
  }
  final entries = asList(data['entries']).where((e) => ['org_confirmed', 'cvisor_verified'].contains(e['validation_level']) && str(e['title'] ?? e['event_title']).trim().isNotEmpty && e['opportunity_id'] != null && !str(e['event_title']).startsWith('Voluntar — ') && !str(e['title']).startsWith('Voluntar — '));
  if (entries.isNotEmpty) heading(c('allActivities'));
  for (final e in entries) {
    sub(str(e['title'], str(e['event_title']))); paragraph(str(e['organization_name'], str(e['organizer_name']))); paragraph(monthYear(e['event_date'] ?? e['start_date'] ?? e['created_at'], d.locale));
    final role = d.node('cvDocument.roles.${e['role']}'); paragraph(role is String ? role : e['role']);
    if (toDouble(e['duration_hours']) > 0) paragraph('${e['duration_hours']} ${c('validatedHours')}');
    final sessions = asMap(asMap(e['confirmation'])['sessions']);
    if (toInt(sessions['held']) > 0) paragraph(c('attendedMeetings', {'attended': sessions['attended'], 'held': sessions['held']}));
    paragraph(e['learnings']);
    final skills = <String>{for (final id in e['competency_group_ids'] as List? ?? const []) if (competencies[toInt(id)] != null) competencies[toInt(id)]!, for (final item in e['pillar_names'] as List? ?? const []) if (item is String) item};
    paragraph([...skills, ...(e['tags'] as List? ?? const []).whereType<String>().take(2)].join(' · '));
  }
  final langs = asList(p['languages']).where((e) => str(e['language']).trim().isNotEmpty);
  if (langs.isNotEmpty) heading(c('languages'));
  for (final e in langs) {
    paragraph('${label(languages, str(e['language']), id: e['language_id'])}: ${e['level'] == 'native' ? c('native') : str(e['level'])}${str(e['certificate']).isNotEmpty ? ' (${e['certificate']})' : ''}');
  }
  final verified = (p['verified_skills'] as List? ?? const []).map((v) => v is String ? v : str(asMap(v)['name'])).where((v) => v.trim().isNotEmpty);
  final declared = (p['skills'] ?? p['declared_skills']) as List? ?? const [];
  if (verified.isNotEmpty || declared.isNotEmpty) heading(c('skills'));
  if (verified.isNotEmpty) paragraph('${c('verifiedSkills')}: ${verified.join(' · ')}');
  if (declared.isNotEmpty) paragraph('${c('declaredSkills')}: ${declared.whereType<String>().join(' · ')}');
  final metrics = asMap(data['metrics']);
  if (toDouble(metrics['hours_volunteered']) > 0 || entries.isNotEmpty) paragraph('${c('statsLabel')} ${c('hours', {'count': metrics['hours_volunteered'] ?? 0})} · ${entries.length} ${c('activityMany')}');
  final url = publicCvUrl(cv, d.locale, publicRouteSlug: publicRouteSlug);
  final source = out.toString();
  return PdfExport(title: 'CV $name', filename: 'CV $name.pdf', build: () async {
    final images = <String, Uint8List>{};
    if (avatar.isNotEmpty) { try { images['portrait'] = await api.publicBytes(mediaUrl(avatar)); } catch (_) { /* Optional portrait may be unavailable offline. */ } }
    return htmlPdf(source, title: 'CV $name', images: images, qrLink: url);
  });
}
