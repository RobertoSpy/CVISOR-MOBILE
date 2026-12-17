import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../student/event_detail.dart' show competencies;

// features/cv/components/public/PublicCvView.tsx with CvEntriesList.tsx: the CV document, the same for
// the student's preview (embedded) and the public page.

const _blue700 = Color(0xFF1D4ED8);
const _s900 = Color(0xFF0F172A), _s800 = Color(0xFF1E293B), _s700 = Color(0xFF334155), _s600 = Color(0xFF475569),
    _s500 = Color(0xFF64748B), _s400 = Color(0xFF94A3B8), _s300 = Color(0xFFCBD5E1), _s200 = Color(0xFFE2E8F0), _s100 = Color(0xFFF1F5F9);

final _degreesKey = key('/api/university/education-degrees');
final _languagesKey = key('/api/university/languages');

bool _verified(dynamic level) => level == 'org_confirmed' || level == 'cvisor_verified';

/// features/cv/period.ts
String cvDate(dynamic v) {
  if (v is! String) return '';
  final m = RegExp(r'^(\d{4})-(\d{2})(?:-(\d{2}))?').firstMatch(v.trim());
  return m == null ? '' : '${m[1]}-${m[2]}-${m[3] ?? '01'}';
}

({String start, String end, bool current}) cvPeriod(Map<String, dynamic> s) {
  final start = cvDate(s['start'] ?? s['start_date']);
  final end = cvDate(s['end'] ?? s['end_date']);
  final flag = s['is_ongoing'] ?? s['current'];
  final current = flag == true || flag == 'true' || flag == 1 || (flag == null && start.isNotEmpty && end.isEmpty);
  return (start: start, end: current ? '' : end, current: current);
}

const _monthsRo = ['ian.', 'feb.', 'mar.', 'apr.', 'mai', 'iun.', 'iul.', 'aug.', 'sept.', 'oct.', 'nov.', 'dec.'];
const _monthsEn = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sept', 'Oct', 'Nov', 'Dec'];

String formatCvPeriod(Map<String, dynamic> s, String locale, String present) {
  final p = cvPeriod(s);
  String f(String v) {
    if (v.isEmpty) return '';
    final parts = v.split('-').map(int.parse).toList();
    final m = (locale == 'en' ? _monthsEn : _monthsRo)[parts[1] - 1];
    return '${parts[2].toString().padLeft(2, '0')} $m ${parts[0]}';
  }
  return [f(p.start), p.current ? present : f(p.end)].where((x) => x.isNotEmpty).join(' – ');
}

/// toLocaleDateString(..., { month: 'short', year: 'numeric' })
String monthYear(dynamic v, String locale) {
  final d = DateTime.tryParse('${v ?? ''}');
  if (d == null) return '';
  return locale == 'en' ? '${_monthsEn[d.month - 1]} ${d.year}' : '${_monthsRo[d.month - 1]} ${d.year}';
}

/// Only a published CV can be shared. A successful public GET also establishes its route slug.
String? publicCvUrl(Map<String, dynamic> cv, String locale, {String? publicRouteSlug, String? siteOrigin}) {
  if (cv['visibility'] != 'public' && !(cv['visibility'] == null && publicRouteSlug != null)) return null;
  final slug = [cv['public_slug'], cv['slug'], publicRouteSlug].whereType<String>()
      .map((s) => s.trim()).where((s) => s.isNotEmpty).firstOrNull;
  if (slug == null || slug == '.' || slug == '..' || slug.contains('/')) return null;
  final origin = Uri.parse(siteOrigin ?? Env.siteBase);
  return origin.replace(pathSegments: [if (locale == 'en') 'en', 'cv', slug]).toString();
}

class CvDocument extends ConsumerWidget {
  const CvDocument({super.key, required this.data, this.publicRouteSlug, this.embedded = false, this.previewMode = false});
  final Map<String, dynamic> data;
  final String? publicRouteSlug;
  /// Inside the app (the preview sheet): `.pa` headings are condensed, and there is no page frame.
  final bool embedded;
  final bool previewMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final l = d.locale;
    String c(String k, [Map<String, Object?> v = const {}]) => d.t('cvDocument.$k', v);
    final degrees = asList(asMap(ref.watch(swr(_degreesKey)).value)['degrees']);
    final catalog = asList(asMap(ref.watch(swr(_languagesKey)).value)['languages']);
    final cv = asMap(data['cv']).isNotEmpty ? asMap(data['cv']) : data;
    final profile = asMap(data['profile']);
    final entries = asList(data['entries']).where((e) => _verified(e['validation_level']) && str(e['title'] ?? e['event_title']).trim().isNotEmpty
        && e['opportunity_id'] != null && !str(e['event_title']).startsWith('Voluntar — ') && !str(e['title']).startsWith('Voluntar — ')).toList();
    final metrics = asMap(data['metrics']);
    final fullName = str(cv['full_name'], str(profile['name']));
    final headline = str(cv['headline'], str(profile['headline']));
    final bio = str(cv['summary'], str(profile['bio']));
    final location = str(profile['location'], c('locationFallback'));
    final university = str(profile['faculty_name']).isNotEmpty
        ? (str(profile['university_name']).isNotEmpty ? '${profile['faculty_name']}, ${profile['university_name']}' : str(profile['faculty_name']))
        : str(profile['university_name'], str(cv['faculty'], str(cv['university'])));
    final avatar = str(profile['avatarUrl'], str(profile['avatar_url'], str(cv['avatar_url'])));
    final publicUrl = previewMode ? null : publicCvUrl(cv, l, publicRouteSlug: publicRouteSlug);
    final education = asList(profile['education']).where((e) => '${e['degree'] ?? ''}${e['school'] ?? ''}${e['faculty'] ?? ''}${e['details'] ?? ''}'.trim().isNotEmpty).toList();
    final declared = ((profile['skills'] ?? profile['declared_skills']) as List? ?? const []).whereType<String>().where((s) => s.trim().isNotEmpty).toList();
    final verifiedSkills = ((profile['verified_skills'] as List?) ?? const []).map((s) => s is String ? s : str(asMap(s)['name'])).where((s) => s.trim().isNotEmpty).toList();
    final languages = asList(profile['languages']).where((x) => str(x['language']).trim().isNotEmpty).toList();
    final memberships = asList(data['memberships']).where((m) => '${m['org_name'] ?? ''}${m['role_label'] ?? ''}${m['org_role'] ?? ''}'.trim().isNotEmpty).toList();
    final honors = asList(data['honors']).where((h) => str(h['name']).trim().isNotEmpty).toList();
    final work = asList(profile['experience']);
    final orgAwards = asList(data['org_awards']).where((a) => str(a['awarded_by']).trim().isNotEmpty).toList();
    final isEmpty = entries.isEmpty && education.isEmpty && work.isEmpty && memberships.isEmpty && honors.isEmpty && orgAwards.isEmpty;

    String degreeLabel(String v) {
      final n = v.trim().toLowerCase();
      final e = degrees.where((x) => [x['code'], x['name_ro'], x['name_en']].any((y) => '$y'.toLowerCase() == n)).firstOrNull;
      if (e != null) return str(l == 'en' ? e['name_en'] : e['name_ro']);
      final opt = d.node('profileWizard.edu.degreeOptions.$v');
      return opt is String ? opt : v;
    }

    // type: headings in the display face (condensed inside the app), text in Geist, slate colours
    // The compiled site's styles: h1 24/32 bold, h2 18/28, h3 14/20 bold, slate-900; the display face inside the app only.
    // `.ui-page-title` is tracking-tight (-.025em) on the public page too; the app's display style already is.
    TextStyle h1() => embedded ? _cvHeading(24, 32 / 24, true, FontWeight.w700)
        : _cvHeading(24, 32 / 24, false, FontWeight.w700).copyWith(letterSpacing: 24 * -.025);
    TextStyle h2() => _cvHeading(18, 28 / 18, embedded, FontWeight.w600);
    TextStyle h3() => _cvHeading(14, 20 / 14, embedded, FontWeight.w700);
    TextStyle t(double size, {FontWeight w = FontWeight.w400, Color color = _s700, double? lh}) => PaType.text(size, weight: w, color: color, height: lh ?? (size == 12 ? 16 / 12 : size == 14 ? 20 / 14 : 1.5));
    // `gap` is the section's space-y; a child's own top padding (the site's pt-1) comes on top of it.
    Widget section(String title, List<Widget> children, {Widget? trailing, double gap = 8}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.only(bottom: 4),
            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _s900))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [Expanded(child: Text(title.toUpperCase(), style: h2())), ?trailing]),
          ),
          SizedBox(height: gap),
          ...children,
        ]);
    Widget link(String text, VoidCallback onTap, {Color color = _s500}) => PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap,
        child: Text(text, style: t(12, w: FontWeight.w600, color: color).copyWith(decoration: TextDecoration.underline, decorationColor: color))));

    final contact = <Widget>[
      _iconText('pin', location, t(12, w: FontWeight.w500, color: _s600)),
      if (str(profile['email']).isNotEmpty) PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => launchUrl(Uri.parse('mailto:${profile['email']}')), child: _iconText('mail', str(profile['email']), t(12, w: FontWeight.w500, color: _s600)))),
      if (str(profile['mobile_phone']).isNotEmpty) _iconText('phone', [profile['mobile_phone_prefix'], profile['mobile_phone']].where((x) => x != null && '$x'.isNotEmpty).join(' '), t(12, w: FontWeight.w500, color: _s600)),
      if (university.isNotEmpty) Text(university, style: t(12, w: FontWeight.w600, color: _s700)),
    ];
    final social = asMap(profile['social']).entries.where((e) => e.value is String && RegExp(r'^https?://', caseSensitive: false).hasMatch(e.value)).toList();

    final sections = <Widget>[
      // 1. header
      Container(
        padding: const EdgeInsets.only(bottom: 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _s900, width: 2))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (avatar.isNotEmpty) ...[
            Container(width: 80, height: 80, clipBehavior: Clip.antiAlias, decoration: BoxDecoration(shape: BoxShape.circle, color: _s100, border: Border.all(color: _s200)),
                child: Image.network(mediaUrl(avatar), fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())),
            const SizedBox(width: 16),
          ],
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text((fullName.isEmpty ? c('candidateFallback') : fullName).toUpperCase(), style: h1()),
            if (headline.isNotEmpty) ...[const SizedBox(height: 6), Text(headline, style: t(14, w: FontWeight.w600, color: _s700))],
            const SizedBox(height: 8),
            Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: contact),
            if (social.isNotEmpty) ...[
              const SizedBox(height: 10), // space-y-1.5 (6) + the row's pt-1 (4)
              Wrap(spacing: 16, runSpacing: 4, children: [for (final e in social) PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
                onTap: () => launchUrl(Uri.parse(e.value), mode: LaunchMode.externalApplication),
                // `.break-all`: the label may break between any two characters (Flutter would only break at the hyphens).
                child: _iconText('globe', '${e.key}: ${(e.value as String).replaceFirst(RegExp(r'^https?://', caseSensitive: false), '')}'.characters.join('​'),
                    t(12, w: FontWeight.w600, color: _blue700).copyWith(decoration: TextDecoration.underline), iconSize: 12),
              ))]),
            ],
          ])),
          if (publicUrl != null && MediaQuery.sizeOf(context).width >= 640) ...[
            const SizedBox(width: 16),
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFF8FAFC), borderRadius: BorderRadius.circular(12), border: Border.all(color: _s200)),
                child: Column(children: [QrImageView(data: publicUrl, size: 70, padding: const EdgeInsets.all(8), backgroundColor: Colors.white),
                  const SizedBox(height: 4), Text(c('officialQr').toUpperCase(), style: t(12, w: FontWeight.w800, color: _s500).copyWith(letterSpacing: .6))])),
          ],
        ]),
      ),
      if (bio.isNotEmpty) section(c('summary'), [Padding(padding: const EdgeInsets.only(top: 4), child: Text(bio, style: t(12, color: _s700, lh: 1.625)))], gap: 6),
      if (education.isNotEmpty) section(c('education'), [
        for (final (i, e) in education.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 4 : 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(e['school'], c('educationFallback')), style: h3()),
          if (e['start'] != null || e['end'] != null || e['is_ongoing'] != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(formatCvPeriod(e, l, c('present')), style: t(12, w: FontWeight.w600, color: _s600))),
          // `.cv-entry.space-y-0.5`: 2px between the lines of an entry
          if (str(e['faculty']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(str(e['faculty']), style: t(12, w: FontWeight.w600, color: _s700))),
          if (str(e['degree']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(degreeLabel(str(e['degree'])), style: t(12, color: _s600))),
          if (str(e['details']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• ${e['details']}', style: t(12, color: _s600, lh: 1.625))), // + pt-0.5
        ])),
      ]),
      if (work.isNotEmpty) section(l == 'ro' ? 'Experiență profesională' : 'Work experience', [
        for (final (i, e) in work.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 4 : 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(e['role']), style: h3()),
          Padding(padding: const EdgeInsets.only(top: 4), child: Text(formatCvPeriod(e, l, c('present')), style: t(12, w: FontWeight.w600, color: _s600))),
          Padding(padding: const EdgeInsets.only(top: 2), child: Text(str(e['company']), style: t(12, w: FontWeight.w600, color: _s700))),
          if (str(e['details']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text(str(e['details']), style: t(12, color: _s600, lh: 1.625))),
        ])),
      ]),
      // Organization distinctions (volunteer of the month…), each with its organization.
      if (orgAwards.isNotEmpty) section(d.t('orgAwards.cvTitle'), [
        for (final (i, a) in orgAwards.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 4 : 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const PaIcon('award', size: 14, color: Color(0xFFD97706), strokeWidth: 2), const SizedBox(width: 6),
            Expanded(child: Text(str(d.t('orgAwards.kinds.${a['kind']}.name')).startsWith('orgAwards.') ? str(a['name']) : d.t('orgAwards.kinds.${a['kind']}.name'), style: h3())),
          ]),
          Text(str(a['event_title']).isNotEmpty ? str(a['event_title'])
              : str(asMap(a['period_label'])[d.isEn ? 'en' : 'ro']).isNotEmpty ? str(asMap(a['period_label'])[d.isEn ? 'en' : 'ro'])
              : '${DateTime.tryParse(str(a['awarded_at']))?.year ?? ''}', style: t(12, w: FontWeight.w600, color: _s600)),
          if (str(a['note']).isNotEmpty) Text('„${a['note']}”', style: t(12, color: _s600)),
          const SizedBox(height: 4),
          Text(c('awardedBy', {'name': a['awarded_by']}), style: t(12, w: FontWeight.w600, color: _s700)),
        ])),
      ]),
      if (honors.isNotEmpty) section(c('honors'), [
        for (final (i, h) in honors.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 4 : 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [const PaIcon('award', size: 14, color: Color(0xFFD97706), strokeWidth: 2), const SizedBox(width: 6), Expanded(child: Text(str(h['name']), style: h3()))]),
          if (h['awarded_at'] != null) Text('${DateTime.tryParse(str(h['awarded_at']))?.year ?? ''}', style: t(12, w: FontWeight.w600, color: _s600)),
          if (str(h['description']).isNotEmpty) Text(str(h['description']), style: t(12, color: _s600)),
          const SizedBox(height: 4),
          Wrap(spacing: 8, children: [
            Text(c('awardedBy', {'name': h['awarded_by']}), style: t(12, w: FontWeight.w600, color: _s700)),
            link(c('verify'), () => context.push('/verify/${h['verify_uuid']}')),
          ]),
        ])),
      ]),
      if (memberships.isNotEmpty) section(c('leadership'), [
        for (final (i, m) in memberships.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 4 : 10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.end, children: [
            Text(str(m['role_label'], str(m['org_role'], c('roleFallback'))), style: h3()),
            Text('·', style: t(14, color: _s400)),
            Text(str(m['org_name']), style: t(14, w: FontWeight.w600, color: _s800)),
            if (str(m['department_name']).isNotEmpty) ...[Text('·', style: t(14, color: _s300)), Text(str(m['department_name']), style: t(12, w: FontWeight.w500, color: _s600))],
          ]),
          const SizedBox(height: 4),
          Text('${str(m['start_date_formatted'], c('enrolled'))} ${m['status'] == 'active' ? '– ${c('present')}' : m['left_at'] != null ? '– ${monthYear(m['left_at'], l)}' : ''}', style: t(12, w: FontWeight.w600, color: _s600)),
          if (asList(m['role_history']).length > 1) Padding(padding: const EdgeInsets.only(top: 2), child: Text.rich(TextSpan(style: t(12, color: _s600), children: [
            TextSpan(text: '${c('earlierRoles')}: ', style: const TextStyle(fontWeight: FontWeight.w600, color: _s700)),
            TextSpan(text: asList(m['role_history']).skip(1).map((r) => '${str(r['org_role'], c('roleFallback'))}${str(r['department_name']).isNotEmpty ? ' · ${r['department_name']}' : ''} (${monthYear(r['started_on'], l)}${r['ended_on'] != null ? ' – ${monthYear(r['ended_on'], l)}' : ''})').join('; ')),
          ]))),
          if (str(m['learnings']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 2), child: Text('• ${m['learnings']}', style: t(12, color: _s700, lh: 1.625))),
          // What the organization confirmed in its volunteer register: time, up to 3 results, certificates.
          if (toInt(asMap(m['confirmed'])['total_minutes']) > 0) Padding(padding: const EdgeInsets.only(top: 2), child: Text(c('confirmedHours', {'hours': _hours(asMap(m['confirmed'])['total_minutes'], l)}), style: t(12, w: FontWeight.w600, color: const Color(0xFF065F46)))),
          for (final r in asList(asMap(m['confirmed'])['results']).take(3))
            Padding(padding: const EdgeInsets.only(top: 2), child: Text('• ${str(r['title'])}${str(r['result']).isNotEmpty ? ': ${r['result']}' : ''} · ${c('byCoordinator')}', style: t(12, color: _s700))),
          for (final cert in asList(asMap(m['confirmed'])['certificates']))
            Padding(padding: const EdgeInsets.only(top: 2), child: link(c('certificateLine', {'hours': _hours(cert['total_minutes'], l), 'org': str(m['org_name'])}), () => context.push('/document/${cert['verify_uuid']}'))),
        ])),
      ]),
      if (entries.isNotEmpty) section(c('activities'), [Padding(padding: const EdgeInsets.only(top: 6), child: _Entries(entries: entries, d: d, embedded: embedded))], gap: 4),
      if (languages.isNotEmpty) section(c('languages'), [
        const SizedBox(height: 4),
        for (final x in languages) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text.rich(TextSpan(style: t(12, color: _s700), children: [
          TextSpan(text: '${() {
            final n = str(x['language']).trim().toLowerCase();
            final e = catalog.where((c) => '${c['id']}' == '${x['language_id']}').firstOrNull
                ?? catalog.where((c) => [c['code'], c['name_en'], c['name_ro']].any((y) => '$y'.toLowerCase() == n)).firstOrNull;
            return e != null ? str(l == 'ro' ? e['name_ro'] : e['name_en']) : str(x['language']);
          }()}:', style: const TextStyle(fontWeight: FontWeight.w700, color: _s900)),
          TextSpan(text: ' ${x['level'] == 'native' ? c('native') : str(x['level'])}${str(x['certificate']).isNotEmpty ? ' (${x['certificate']})' : ''}'),
        ]))),
      ]),
      if (declared.isNotEmpty || verifiedSkills.isNotEmpty) section(c('skills'), [
        const SizedBox(height: 4),
        if (verifiedSkills.isNotEmpty) ...[
          Text(c('verifiedSkills').toUpperCase(), style: t(12, w: FontWeight.w800, color: _s500).copyWith(letterSpacing: .6)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final s in verifiedSkills) Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(4), border: Border.all(color: const Color(0xFFA7F3D0))),
            child: Row(mainAxisSize: MainAxisSize.min, children: [const PaIcon('fiCheck', size: 11, color: Color(0xFF059669), strokeWidth: 2), const SizedBox(width: 4), Text(s, style: t(12, w: FontWeight.w700, color: const Color(0xFF064E3B)))]),
          )]),
        ],
        if (declared.isNotEmpty) ...[
          SizedBox(height: verifiedSkills.isNotEmpty ? 12 : 4), // space-y-2 and the group's pt-1
          Text(c('declaredSkills').toUpperCase(), style: t(12, w: FontWeight.w800, color: _s500).copyWith(letterSpacing: .6)),
          const SizedBox(height: 4),
          Wrap(spacing: 6, runSpacing: 6, children: [for (final s in declared) Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: _s100, borderRadius: BorderRadius.circular(4), border: Border.all(color: _s200)),
            child: Text(s, style: t(12, w: FontWeight.w500, color: _s800)),
          )]),
        ],
      ], gap: 10),
      if (metrics.isNotEmpty && (toDouble(metrics['hours_volunteered']) > 0 || entries.isNotEmpty)) Container(
        padding: const EdgeInsets.only(top: 8),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: _s200))),
        child: Wrap(spacing: 8, runSpacing: 8, alignment: WrapAlignment.spaceBetween, children: [
          Text.rich(TextSpan(style: t(12, w: FontWeight.w600, color: _s700), children: [
            TextSpan(text: '${c('statsLabel')} '),
            TextSpan(text: '${entries.length}', style: const TextStyle(fontWeight: FontWeight.w700, color: _s900)),
            TextSpan(text: ' ${c('confirmedActivities')}'),
            if (toDouble(metrics['hours_volunteered']) > 0) ...[
              const TextSpan(text: ' · '),
              TextSpan(text: '${metrics['hours_volunteered']}', style: const TextStyle(fontWeight: FontWeight.w700, color: _s900)),
              TextSpan(text: ' ${c('validatedHours')}'),
            ],
          ])),
        ]),
      ),
      if (entries.length > 3) _AllByOrganization(entries: entries, d: d, embedded: embedded),
      if (isEmpty) DottedEmpty(title: c('emptyTitle'), text: c('emptyText')),
      Container(
        padding: const EdgeInsets.only(top: 20),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: _s200))),
        child: Column(children: [
          Text.rich(TextSpan(style: t(12, color: _s500), children: [
            TextSpan(text: '${c('footer')} '),
            const TextSpan(text: 'CVISOR', style: TextStyle(fontWeight: FontWeight.w700, color: _s800)),
          ]), textAlign: TextAlign.center),
          if (publicUrl != null) ...[const SizedBox(height: 4), Text('${c('verificationUrl')} $publicUrl', textAlign: TextAlign.center, style: t(12, color: _s400))],
        ]),
      ),
    ];

    return DefaultTextStyle.merge(
      style: const TextStyle(color: _s900),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < sections.length; i++) ...[if (i > 0) const SizedBox(height: 16), sections[i]]]),
      ),
    );
  }
}

Widget _iconText(String icon, String text, TextStyle style, {Color iconColor = _s400, double iconSize = 11}) => Row(mainAxisSize: MainAxisSize.min, children: [
      PaIcon(icon, size: iconSize, color: iconColor, strokeWidth: 2), const SizedBox(width: 4), Flexible(child: Text(text, style: style)),
    ]);

class DottedEmpty extends StatelessWidget {
  const DottedEmpty({super.key, required this.title, required this.text});
  final String title, text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: _s300)),
        child: Column(children: [
          Text(title, textAlign: TextAlign.center, style: PaType.text(14, weight: FontWeight.w700, color: _s800)),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: PaType.text(12, color: _s500)),
        ]),
      );
}

String _entryRole(Dict d, dynamic role) {
  final r = d.node('cvDocument.roles.$role');
  return r is String ? r : '$role';
}

/// EntryRow of CvEntriesList.
/// A heading of the CV document, in slate-900. On the public page it is set in the text face at its own weight; inside
/// the app the shell gives headings the condensed display face, bold.
TextStyle _cvHeading(double size, double height, bool embedded, FontWeight weight) => !embedded
    ? PaType.text(size, weight: weight, color: const Color(0xFF0F172A), height: height)
    : PaType.disp(size, height: height, weight: FontWeight.w700, color: const Color(0xFF0F172A), tracking: -.025).copyWith(
        fontVariations: [const FontVariation('wght', 700), const FontVariation('wdth', 78), FontVariation('opsz', size)]);

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.e, required this.d, this.embedded = false});
  final Map<String, dynamic> e;
  final Dict d;
  final bool embedded;
  @override
  Widget build(BuildContext context) {
    final l = d.locale;
    final org = str(e['organization_name'], str(e['organizer_name']));
    final date = monthYear(e['event_date'] ?? e['start_date'] ?? e['created_at'], l);
    final hours = toDouble(e['duration_hours']) > 0 ? toDouble(e['duration_hours']) : null;
    final sessions = asMap(asMap(e['confirmation'])['sessions']);
    final skills = <String>[];
    for (final id in (e['competency_group_ids'] as List?) ?? const []) { final n = competencies[toInt(id)]; if (n != null && !skills.contains(n)) skills.add(n); }
    for (final p in (e['pillar_names'] as List?) ?? const []) { if (p is String && p.isNotEmpty && !skills.contains(p)) skills.add(p); }
    final tags = ((e['tags'] as List?) ?? const []).whereType<String>().where((x) => x.trim().isNotEmpty).take(2).toList();
    TextStyle t(double s, {FontWeight w = FontWeight.w400, Color c = _s700, double? lh}) => PaType.text(s, weight: w, color: c, height: lh ?? (s == 12 ? 16 / 12 : 20 / 14));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(str(e['title'], str(e['event_title'], d.t('cvDocument.activityFallback'))), style: _cvHeading(14, 1.375, embedded, FontWeight.w700)),
      if (date.isNotEmpty) ...[const SizedBox(height: 4), Text(date, style: t(12, w: FontWeight.w600, c: _s500))],
      const SizedBox(height: 6),
      Wrap(spacing: 10, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
        if (org.isNotEmpty) Text(org, style: t(12, w: FontWeight.w600, c: _s800)),
        Text('·', style: t(12, c: _s300)),
        Text(_entryRole(d, e['role']), style: t(12, w: FontWeight.w500, c: _s700)),
        if (hours != null) ...[
          Text('·', style: t(12, c: _s300)),
          Text.rich(TextSpan(style: t(12, w: FontWeight.w700, c: _s800), children: [
            TextSpan(text: '${hours % 1 == 0 ? hours.toInt() : hours} '),
            TextSpan(text: d.t('cvDocument.validatedHours'), style: const TextStyle(fontWeight: FontWeight.w500, color: _s600)),
          ])),
        ],
        if (toInt(sessions['held']) > 0) Text(d.t('cvDocument.attendedMeetings', {'attended': sessions['attended'], 'held': sessions['held']}), style: t(12, w: FontWeight.w500, c: _s600)),
      ]),
      if (str(e['learnings']).isNotEmpty) ...[const SizedBox(height: 6), Text('• ${e['learnings']}', style: t(12, c: _s700, lh: 1.625))],
      if (skills.isNotEmpty || tags.isNotEmpty) ...[
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Padding(padding: const EdgeInsets.only(right: 4), child: Text(d.t('cvDocument.competencies').toUpperCase(), style: t(12, w: FontWeight.w700, c: _s400).copyWith(letterSpacing: .6))),
          for (final s in skills) Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(color: _s100, borderRadius: BorderRadius.circular(4), border: Border.all(color: _s200)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [const PaIcon('fiCheck', size: 10, color: Color(0xFF059669), strokeWidth: 2), const SizedBox(width: 4), Text(s, style: t(12, w: FontWeight.w600, c: _s700))]),
          ),
          for (final tag in tags) Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(4), border: Border.all(color: _s300)),
            child: Text(tag, style: t(12, w: FontWeight.w500, c: _s600)),
          ),
        ]),
      ],
    ]);
  }
}

/// CvEntriesList: the starred (or three most recent) activities.
class _Entries extends StatelessWidget {
  const _Entries({required this.entries, required this.d, this.embedded = false});
  final bool embedded;
  final List<Map<String, dynamic>> entries;
  final Dict d;
  @override
  Widget build(BuildContext context) {
    final starred = entries.where((e) => truthy(e['is_featured'])).take(3).toList();
    final highlights = starred.isNotEmpty ? starred : entries.take(3).toList();
    final others = entries.length - highlights.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final (i, e) in highlights.indexed) Container(
        padding: EdgeInsets.only(top: i > 0 ? 14 : 0, bottom: 14),
        decoration: BoxDecoration(border: i < highlights.length - 1 ? const Border(bottom: BorderSide(color: _s100)) : null),
        child: _EntryRow(e: e, d: d, embedded: embedded),
      ),
      if (others > 0) Text(d.t('cvDocument.seeAll', {'count': entries.length}), style: PaType.text(12, weight: FontWeight.w600, color: _s500, height: 16 / 12).copyWith(decoration: TextDecoration.underline)),
    ]);
  }
}

/// AllActivitiesByOrganization: every verified activity grouped by the organization that confirmed it.
class _AllByOrganization extends StatelessWidget {
  const _AllByOrganization({required this.entries, required this.d, this.embedded = false});
  final bool embedded;
  final List<Map<String, dynamic>> entries;
  final Dict d;
  @override
  Widget build(BuildContext context) {
    final groups = <String, ({List<Map<String, dynamic>> list, double hours, String? by})>{};
    for (final e in entries) {
      final name = str(e['organization_name'], str(e['organizer_name'], d.t('cvDocument.otherOrganizations')));
      final g = groups[name] ?? (list: <Map<String, dynamic>>[], hours: 0.0, by: null);
      groups[name] = (list: [...g.list, e], hours: g.hours + toDouble(e['duration_hours']), by: g.by ?? asMap(e['confirmation'])['recognized_by']?.toString());
    }
    DateTime at(Map<String, dynamic> e) => DateTime.tryParse(str(e['event_date'] ?? e['start_date'] ?? e['created_at'])) ?? DateTime(0);
    final ordered = groups.entries.toList()..sort((a, b) {
      final c = b.value.list.length.compareTo(a.value.list.length);
      if (c != 0) return c;
      final h = b.value.hours.compareTo(a.value.hours);
      return h != 0 ? h : a.key.compareTo(b.key);
    });
    TextStyle t(double s, {FontWeight w = FontWeight.w400, Color c = _s700}) => PaType.text(s, weight: w, color: c, height: s == 12 ? 16 / 12 : 20 / 14);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.only(bottom: 4),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: _s900))),
        child: Row(children: [
          Expanded(child: Text(d.t('cvDocument.allActivities').toUpperCase(), style: PaType.disp(18, height: 28 / 18, weight: FontWeight.w700, color: _s900, tracking: -.015))),
          Text('${entries.length} ${d.t('cvDocument.activityMany')} · ${ordered.length} ${ordered.length == 1 ? d.t('cvDocument.organizationOne') : d.t('cvDocument.organizationMany')}', style: t(12, w: FontWeight.w700, c: _s500)),
        ]),
      ),
      for (final g in ordered) Padding(padding: const EdgeInsets.only(top: 16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: g.key, style: t(14, w: FontWeight.w900, c: _s900)),
          if (g.value.by != null) TextSpan(text: '  ${d.t('cvDocument.groupRecognizedBy', {'name': g.value.by})}', style: t(12, w: FontWeight.w600, c: const Color(0xFF047857))),
        ])),
        Text('${g.value.list.length} ${g.value.list.length == 1 ? d.t('cvDocument.activityOne') : d.t('cvDocument.activityMany')}${g.value.hours > 0 ? ' · ${d.t('cvDocument.hours', {'count': g.value.hours % 1 == 0 ? g.value.hours.toInt() : g.value.hours})}' : ''}', style: t(12, w: FontWeight.w600, c: _s500)),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: const BoxDecoration(border: Border(left: BorderSide(color: _s100, width: 2))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, e) in (g.value.list..sort((a, b) => at(b).compareTo(at(a)))).indexed) Container(
              padding: EdgeInsets.only(top: i > 0 ? 12 : 0, bottom: 12),
              decoration: BoxDecoration(border: i < g.value.list.length - 1 ? const Border(bottom: BorderSide(color: _s100)) : null),
              child: _EntryRow(e: e, d: d, embedded: embedded),
            ),
          ]),
        ),
      ])),
    ]);
  }
}

/// Confirmed time as a CV states it: "1 oră", "5 ore", "120 de ore"; with minutes, "2 h 30 min".
String _hours(Object? minutes, Object? locale) {
  final m = toInt(minutes), h = m ~/ 60, rest = m % 60, ro = !'$locale'.startsWith('en');
  if (rest != 0) return h == 0 ? '$rest min' : '$h h $rest min';
  if (!ro) return '$h ${h == 1 ? 'hour' : 'hours'}';
  final tail = h % 100;
  return h == 1 ? '1 oră' : tail == 0 || tail >= 20 ? '$h de ore' : '$h ore';
}
