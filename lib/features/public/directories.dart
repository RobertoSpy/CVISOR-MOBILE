import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../student/student_common.dart' show LoadError;
import 'resource.dart';
import 'site_page.dart';
import '../../core/ui/motion.dart';

/// app/[locale]/(public)/faculty/[ref]: no site header; the violet banner, the profile card over it
/// (🏛️ tile, name and short name, headline, about), the recent posts, the Hall of Fame and the partners.
class PublicFacultyScreen extends ConsumerWidget {
  const PublicFacultyScreen({super.key, required this.reference});
  final String reference;
  static const _slate400 = Color(0xFF94A3B8), _slate500 = Color(0xFF64748B), _slate600 = Color(0xFF475569),
      _slate700 = Color(0xFF334155), _slate800 = Color(0xFF1E293B), _slate900 = Color(0xFF0F172A);
  static final _card = BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0)), boxShadow: const [
    BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
  ]);
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String f(String k) => d.t('facultyPublic.$k');
    final k = key('/api/faculty/${Uri.encodeComponent(reference)}/public');
    final value = ref.watch(swr(k));
    Widget frame(Widget child) => Scaffold(backgroundColor: const Color(0xFFF8FAFC), body: child);
    if (value.hasError && !value.hasValue) {
      return frame(Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('🏛️', style: TextStyle(fontSize: 60, height: 1)),
        const SizedBox(height: 16),
        Text(f('notFoundTitle'), textAlign: TextAlign.center, style: PaType.text(30, weight: FontWeight.w900, color: _slate800, height: 1.25, tracking: -.75)),
        const SizedBox(height: 16),
        Text(f('notFoundText'), textAlign: TextAlign.center, style: PaType.text(16, color: _slate500, height: 1.5)),
        const SizedBox(height: 32),
        PaPressable(onTap: () => context.go('/'), child: Text(f('backHome'), style: PaType.text(16, weight: FontWeight.w700, color: const Color(0xFF7C3AED)))),
      ]))));
    }
    if (!value.hasValue) {
      return frame(SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: const [
          PaSkeleton(height: 180, radius: 22),
          SizedBox(height: 16),
          PaSkeleton(height: 150, radius: 20),
          SizedBox(height: 20),
          PaSkeleton(height: 96, radius: 20),
          SizedBox(height: 12),
          PaSkeleton(height: 96, radius: 20),
        ]),
      ));
    }
    final data = asMap(value.value);
    final profile = asMap(data['profile']);
    final posts = asList(data['recentPosts']);
    final hall = asList(data['hallOfFame']);
    final partners = [
      ...asList(data['partnerships']),
      for (final o in asList(data['recognized'])) {...o, 'label': d.t('facultyApp.preview.recognized')},
    ];
    const labels = {'burse': 'categoryScholarship', 'termen_administrativ': 'categoryDeadline', 'anunt_oficial': 'categoryAnnouncement', 'cerc_stiintific': 'categoryCircle', 'cercetare': 'categoryResearch'};
    final h2 = PaType.text(20, weight: FontWeight.w700, color: _slate900, height: 27.5 / 20, tracking: -.5);
    final banner = str(profile['banner_url']), avatar = str(profile['avatar_url']);
    return frame(SingleChildScrollView(child: Stack(children: [
      SizedBox(height: 256, width: double.infinity, child: banner.isNotEmpty
          ? Image.network(mediaUrl(banner), fit: BoxFit.cover)
          // `to bottom right`: the angle whose 50% line runs through the other two corners
          : LayoutBuilder(builder: (context, c) => DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
              begin: Alignment.centerLeft, end: Alignment.centerRight,
              transform: CssGradientTransform(180 - math.atan(c.maxHeight / c.maxWidth) * 180 / math.pi),
              colors: const [Color(0xFF7B3AEC), Color(0xFF1E40AF)]))))),
      Padding(
        padding: EdgeInsets.fromLTRB(16, 160, 16, 80 + MediaQuery.paddingOf(context).bottom),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: _card,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              // the 128px tile rides 64px above the card
              SizedBox(height: 64, child: OverflowBox(alignment: Alignment.bottomLeft, maxHeight: 128, child: Align(alignment: Alignment.bottomLeft, child: Container(
                width: 128, height: 128,
                clipBehavior: Clip.antiAlias,
                decoration: _card.copyWith(color: const Color(0xFFF1F5F9), border: Border.all(color: Colors.white)),
                child: avatar.isNotEmpty ? avatarImage(avatar, fallback: const Center(child: Text('🏛️', style: TextStyle(fontSize: 48, height: 1)))) : const Center(child: Text('🏛️', style: TextStyle(fontSize: 48, height: 1))),
              )))),
              const SizedBox(height: 32),
              CssText('', style: PaType.text(30, weight: FontWeight.w900, color: _slate900, height: 37.5 / 30, tracking: -.75), spans: [
                TextSpan(text: str(profile['name'], f('unnamed'))),
                if (str(profile['short_name']).isNotEmpty) ...[
                  const TextSpan(text: ' ', style: TextStyle(fontSize: 1, letterSpacing: 11.7)), // ml-3
                  TextSpan(text: '(${profile['short_name']})', style: PaType.text(24, weight: FontWeight.w700, color: _slate400, height: 32 / 24)),
                ],
              ]),
              if (str(profile['headline']).isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(str(profile['headline']), style: PaType.text(18, weight: FontWeight.w500, color: _slate600, height: 28 / 18)),
              ],
              if (asMap(profile['social']).values.any((v) => str(v).isNotEmpty)) ...[
                const SizedBox(height: 24),
                Wrap(spacing: 12, runSpacing: 12, children: [
                  for (final e in asMap(profile['social']).entries) if (str(e.value).isNotEmpty) PaPressable(
                    onTap: () => openExternal(str(e.value)),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(12)),
                      child: Text('${e.key == 'website' ? '🌐' : e.key == 'linkedin' ? '💼' : '🔗'} ${e.key[0].toUpperCase()}${e.key.substring(1)}',
                          style: PaType.text(14, weight: FontWeight.w700, color: _slate700, height: 20 / 14)),
                    ),
                  ),
                ]),
              ],
              if (str(profile['bio']).isNotEmpty) Container(
                margin: const EdgeInsets.only(top: 40),
                padding: const EdgeInsets.only(top: 32),
                decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFF1F5F9)))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('DESPRE NOI', style: h2.copyWith(color: _slate400)),
                  const SizedBox(height: 16),
                  SelectableText(str(profile['bio']), style: PaType.text(16, color: _slate700, height: 26 / 16)),
                ]),
              ),
            ]),
          ),
          const SizedBox(height: 32),
          Text(f('posts'), style: h2),
          const SizedBox(height: 24),
          if (posts.isEmpty)
            Container(padding: const EdgeInsets.all(32), decoration: _card, child: Text(f('noPosts'), textAlign: TextAlign.center, style: PaType.text(16, color: _slate400, height: 1.5)))
          else
            for (final (i, post) in posts.indexed) ...[
              if (i > 0) const SizedBox(height: 16),
              PaPressable(
                scale: .99,
                onTap: post['kind'] == 'opportunity' ? () => context.push('/oportunitati/${post['slug'] ?? post['id']}') : null,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: _card,
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFEDE9FE), borderRadius: BorderRadius.circular(999)),
                          child: Text(labels.containsKey(post['category']) ? f(labels[post['category']]!) : d.t(post['type'] == 'anunt' ? 'facultyEvents.typeAnnouncement' : 'facultyEvents.typeEvent'),
                              style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF6D28D9), height: 16 / 12))),
                      if (str(post['deadline']).isNotEmpty)
                        Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2), decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(999)),
                            child: Text('📅 ${fmtDate(post['deadline'], 'd.M.y', d.locale)}', style: PaType.text(12, weight: FontWeight.w500, color: const Color(0xFFD97706), height: 16 / 12))),
                    ]),
                    const SizedBox(height: 8),
                    Text(str(post['title']), style: PaType.text(16, weight: FontWeight.w700, color: _slate800, height: 1.5)),
                    if (str(post['external_url']).isNotEmpty) ...[
                      const SizedBox(height: 8),
                      PaPressable(onTap: () => openExternal(str(post['external_url'])),
                          child: Text('Vezi detalii →', style: PaType.text(14, weight: FontWeight.w500, color: const Color(0xFF7C3AED), height: 20 / 14))),
                    ],
                  ]),
                ),
              ),
            ],
          const SizedBox(height: 32),
          Text(f('hallOfFame'), style: h2),
          const SizedBox(height: 16),
          if (hall.isEmpty)
            Container(padding: const EdgeInsets.all(24), decoration: _card, child: Text('Topul este momentan gol.', textAlign: TextAlign.center, style: PaType.text(14, color: _slate400, height: 20 / 14)))
          else
            Container(clipBehavior: Clip.antiAlias, decoration: _card, child: Column(children: [
              for (final (i, st) in hall.indexed) PaPressable(
                // Only a student who opted in and keeps a public CV has a page to open: the CV.
                onTap: str(st['cv_slug']).isEmpty ? null : () => context.push('/cv/${Uri.encodeComponent(str(st['cv_slug']))}'),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(border: i == hall.length - 1 ? null : const Border(bottom: BorderSide(color: Color(0xFFF8FAFC)))),
                  child: Row(children: [
                    Container(width: 32, height: 32, alignment: Alignment.center,
                        decoration: BoxDecoration(shape: BoxShape.circle,
                            color: [const Color(0xFFFEF3C7), const Color(0xFFF1F5F9), const Color(0xFFFFEDD5)].elementAtOrNull(i) ?? Colors.white,
                            border: i > 2 ? Border.all(color: const Color(0xFFE2E8F0)) : null),
                        child: Text('${i + 1}', style: PaType.text(12, weight: FontWeight.w900, height: 1,
                            color: [const Color(0xFFB45309), _slate600, const Color(0xFFC2410C)].elementAtOrNull(i) ?? _slate400))),
                    const SizedBox(width: 12),
                    Container(width: 40, height: 40, clipBehavior: Clip.antiAlias, decoration: const BoxDecoration(color: Color(0xFFE2E8F0), shape: BoxShape.circle),
                        child: str(st['avatar_url']).isNotEmpty ? avatarImage(str(st['avatar_url']), fallback: const Center(child: Text('👤'))) : const Center(child: Text('👤'))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(str(st['full_name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w700, color: _slate800, height: 20 / 14)),
                      Text(str(st['headline'], 'Student'), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, color: _slate500, height: 16 / 12)),
                    ])),
                    const SizedBox(width: 12),
                    AnimatedNumberText('${st['points'] ?? 0} pct', style: PaType.text(12, weight: FontWeight.w900, color: const Color(0xFF6D28D9), height: 16 / 12)),
                  ]),
                ),
              ),
            ])),
          const SizedBox(height: 32),
          Text(f('partners'), style: h2),
          const SizedBox(height: 16),
          if (partners.isEmpty)
            Container(padding: const EdgeInsets.all(24), decoration: _card, child: Text(f('noPartners'), textAlign: TextAlign.center, style: PaType.text(14, color: _slate400, height: 20 / 14)))
          else
            Container(padding: const EdgeInsets.all(16), decoration: _card, child: Column(children: [
              for (final (i, pt) in partners.indexed) ...[
                if (i > 0) const SizedBox(height: 12),
                Padding(padding: const EdgeInsets.all(8), child: Row(children: [
                  Container(width: 40, height: 40, clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFE2E8F0))),
                      child: str(pt['org_logo']).isNotEmpty ? avatarImage(str(pt['org_logo'])) : null),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(pt['org_name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w700, color: _slate800, height: 20 / 14)),
                    if (str(pt['label']).isNotEmpty) Text(str(pt['label']), style: PaType.text(12, weight: FontWeight.w500, color: const Color(0xFF7C3AED), height: 16 / 12)),
                  ])),
                ])),
              ],
            ])),
        ]),
      ),
    ])));
  }
}

class UniversityDirectoryScreen extends ConsumerStatefulWidget {
  const UniversityDirectoryScreen({super.key});
  @override
  ConsumerState<UniversityDirectoryScreen> createState() =>
      _UniversitiesState();
}

class _UniversitiesState extends ConsumerState<UniversityDirectoryScreen> {
  String _search = '';
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String u(String key) => d.t('universityList.$key', {'city': 'Iași'});
    return PublicResource(
      path: '/api/university/',
      builder: (data) {
        final all = asList(data['universities']);
        final query = _search.trim().toLowerCase();
        final universities = all
            .where(
              (row) => [
                row['university_name'],
                row['short_name'],
                row['city'],
              ].any((v) => str(v).toLowerCase().contains(query)),
            )
            .toList();
        return PublicPage(ribbon: true, tail: 94, ribbonHeight: 2553, 
          top: 124,
          children: [
            PublicHero(
              crumbs: [(d.t('pages.partners.home'), '/'), (u('crumb'), null)],
              eyebrow: u('eyebrow'),
              title: u('titleLead'),
              highlight: u('titleAccent'),
              lead: u('description'),
              // .paper.uni-search: a 68px white pill, the search icon, a 17px field.
              extra: Container(
                height: 68,
                padding: const EdgeInsets.only(left: 22, right: 8),
                decoration: _paper,
                child: Row(children: [
                  const PaIcon('search', size: 20, color: Pa.b700),
                  const SizedBox(width: 12),
                  Expanded(child: TextField(
                    onChanged: (value) => setState(() => _search = value),
                    style: PaType.text(17, color: const Color(0xFF0B1630)),
                    decoration: InputDecoration.collapsed(hintText: u('searchPlaceholder'), hintStyle: PaType.text(17, color: const Color(0xFF8A94AD))),
                  )),
                ]),
              ),
            ),
            // `.paper.eempty`
            if (universities.isEmpty)
              Container(
                margin: const EdgeInsets.only(top: 24),
                padding: const EdgeInsets.all(28),
                decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [
                  BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
                  BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
                ]),
                child: Text(u(query.isEmpty ? 'emptyAll' : 'emptySearch'), textAlign: TextAlign.center, style: PaType.text(16, color: const Color(0xFF475673), height: 1.5)),
              ),
            if (universities.isNotEmpty)
              AnimatedReorderList<Map<String, dynamic>>(
                items: universities,
                spacing: 16,
                keyOf: (u) => '${u['domain'] ?? u['id'] ?? u['university_name']}',
                itemBuilder: (_, university) => _UniCard(
                  university: university,
                  students: (n) => u(n == 1 ? 'studentOne' : 'studentMany'),
                ),
              ),
            const SizedBox(height: 72),
            const FacultyRanking(),
          ],
        );
      },
    );
  }
}

class FacultyRanking extends ConsumerStatefulWidget {
  const FacultyRanking({super.key});
  @override
  ConsumerState<FacultyRanking> createState() => _RankingState();
}

class _RankingState extends ConsumerState<FacultyRanking> {
  bool _hours = false;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final k = key('/api/faculty/inter-ranking');
    final result = ref.watch(swr(k));
    if (result.hasError && !result.hasValue) {
      return LoadError(
        message: d.t('common.loadFailed'),
        onRetry: () => revalidate(ref, k),
      );
    }
    if (!result.hasValue) return const PaSkeleton(height: 160);
    final data = asMap(result.value);
    final rows = asList(data['faculties']);
    if (_hours) {
      rows.sort(
        (a, b) =>
            toDouble(b['total_hours']).compareTo(toDouble(a['total_hours'])),
      );
    }
    const muted = Color(0xFF475673);
    final season = asMap(data['season']);
    String r(String k, [Map<String, Object?> v = const {}]) => d.t('facultyRanking.$k', v);
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [
        BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
        BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
      ]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(r('title'), style: PaType.disp(30, height: 1)),
          const SizedBox(height: 10),
          Text((season.isEmpty ? r('noSeason') : r(truthy(season['is_current']) ? 'seasonCurrent' : 'seasonLast', {'name': season['name']})).toUpperCase(),
              style: PaType.monoLabel(size: 12, color: muted, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96)),
          const SizedBox(height: 16),
          SlidingGroup(
            index: _hours ? 1 : 0, count: 2,
            indicator: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(999)),
            tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
            builder: (_, tab) => Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final hours in [false, true])
                tab(hours ? 1 : 0, Semantics(selected: _hours == hours, button: true, child: PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
                  onTap: () => setState(() => _hours = hours),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.transparent)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(r(hours ? 'byHours' : 'byEngagement'), style: PaType.text(15, weight: FontWeight.w600, color: _hours == hours ? Colors.white : const Color(0xFF2A3754))),
                    ]),
                  ),
                )))),
            ],
          )),
          if (rows.isEmpty) Padding(padding: const EdgeInsets.only(top: 20), child: Text(r('empty', {'count': data['min_students'] ?? 0}), style: PaType.text(16, color: muted, height: 1.5)))
          else const SizedBox(height: 24),
          AnimatedReorderList<Map<String, dynamic>>(items: rows, keyOf: (row) => '${row['faculty_id'] ?? row['id'] ?? '${row['faculty_name']}-${row['university_name']}'}', itemBuilder: (context, row) {
            final i = rows.indexOf(row);
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3E9F4)))),
              child: Row(
                children: [
                  Container(width: 38, height: 38, alignment: Alignment.center, decoration: BoxDecoration(shape: BoxShape.circle, color: i == 0 ? Pa.b600 : Pa.b50),
                      child: Text('${i + 1}', style: PaType.text(15, weight: FontWeight.w700, color: i == 0 ? Colors.white : Pa.b700))),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(row['faculty_name']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(16.5, weight: FontWeight.w700, color: Pa.ink)),
                    Text('${str(row['university_short_name'], str(row['university_name']))} · ${r('engagedOf', {'engaged': row['engaged_students'] ?? 0, 'total': row['verified_students'] ?? 0})}',
                        style: PaType.text(14, color: muted)),
                  ])),
                  const SizedBox(width: 12),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    AnimatedNumberText(_hours ? r('hours', {'count': row['total_hours'] ?? 0}) : '${row['engagement_rate'] ?? 0}%', style: PaType.disp(26, height: 1, color: Pa.b600)),
                    Text(_hours ? '${row['engagement_rate'] ?? 0}%' : r('hours', {'count': row['total_hours'] ?? 0}), style: PaType.text(13, color: muted)),
                  ]),
                ],
              ),
            );
          }),
          Container(
            margin: const EdgeInsets.only(top: 20),
            padding: const EdgeInsets.only(top: 16),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3E9F4)))),
            child: Text(r('explanation', {'count': data['min_students'] ?? 0}), style: PaType.text(14, color: muted, height: 1.6)),
          ),
        ],
      ),
    );
  }
}

class UniversityFeedScreen extends ConsumerStatefulWidget {
  const UniversityFeedScreen({super.key, required this.domain});
  final String domain;
  @override
  ConsumerState<UniversityFeedScreen> createState() => _UniversityFeedState();
}

class _UniversityFeedState extends ConsumerState<UniversityFeedScreen> {
  String _category = 'all';
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const labels = {
      'burse': 'categoryScholarship',
      'termen_administrativ': 'categoryDeadline',
      'anunt_oficial': 'categoryAnnouncement',
      'cerc_stiintific': 'categoryCircle',
      'cercetare': 'categoryResearch',
    };
    final universities = asList(
      asMap(ref.watch(swr(key('/api/university/'))).value)['universities'],
    );
    final university = universities
        .where((row) => row['domain'] == widget.domain)
        .firstOrNull;
    return PublicResource(
      path:
          '/api/university/${Uri.encodeComponent(widget.domain)}/posts?limit=50',
      builder: (data) {
        final posts = asList(data['posts'])
            .where(
              (post) => _category == 'all' || post['category'] == _category,
            )
            .toList();
        String u(String k, [Map<String, Object?> args = const {}]) => d.t('universityDetail.$k', args);
        const muted = Color(0xFF475673);
        final contact = 'mailto:secretariat@${widget.domain}';
        String day(Object? v) => fmtDate(v, 'dd MMMM y', d.locale, capitalize: false);
        posts.sort((a, b) => (truthy(b['is_pinned']) ? 1 : 0) - (truthy(a['is_pinned']) ? 1 : 0));
        return PublicPage(ribbon: true, tail: 72, ribbonHeight: 1148, top: 124,
          children: [
            SizedBox(height: 32, child: Row(children: [
              for (final (i, (label, href)) in [
                (d.t('universityList.home'), '/'),
                (d.t('universityList.crumb'), '/universitati'),
                (str(university?['short_name'], widget.domain), null),
              ].indexed) ...[
                if (i > 0) ...[const SizedBox(width: 8), Text('/', style: _crumb.copyWith(color: const Color(0xFF9AA8C4))), const SizedBox(width: 8)],
                href == null
                    ? Flexible(child: Text(label.toUpperCase(), style: _crumb, maxLines: 1, overflow: TextOverflow.ellipsis))
                    : PaPressable(onTap: () => context.go(href), child: Text(label.toUpperCase(), style: _crumb)),
              ],
            ])),
            const SizedBox(height: 22),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle)),
              const SizedBox(width: 8),
              Text(u('officialAnnouncements').toUpperCase(), style: PaType.monoLabel(size: 12, color: Pa.b700, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96)),
            ]),
            const SizedBox(height: 18),
            BalancedText(str(university?['university_name'], widget.domain), style: PaType.disp(40, height: .92, color: const Color(0xFF0B1630))),
            if (university != null) ...[
              const SizedBox(height: 24),
              Text('${[str(university['short_name']), str(university['city'])].where((x) => x.isNotEmpty).join(' · ')} · ${u('studentsVerified', {'count': university['student_count'] ?? 0})}',
                  textAlign: TextAlign.center, style: PaType.text(17, color: muted, height: 1.6)),
            ],
            const SizedBox(height: 20),
            Align(alignment: Alignment.centerLeft, child: PaperBtn(u('contact'), icon: paperIconMail, onTap: () => openExternal(contact))),
            // .paper.filters: the mono label on its own line, the pills under it.
            Container(
              margin: const EdgeInsets.only(top: 44),
              padding: const EdgeInsets.all(18),
              decoration: _paper,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(u('filterLabel').toUpperCase(), style: PaType.monoLabel(size: 11.5, color: muted, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .92)),
                const SizedBox(height: 10),
                Builder(builder: (context) {
                  final cats = ['all', ...labels.keys];
                  final selectedIdx = cats.indexOf(_category);
                  return SlidingGroup(
                    index: selectedIdx,
                    count: cats.length,
                    indicator: BoxDecoration(
                      color: Pa.b600,
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: const [BoxShadow(color: Color(0xB32563EB), blurRadius: 22, spreadRadius: -10, offset: Offset(0, 10))],
                    ),
                    tabBackground: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: Pa.b100),
                    ),
                    builder: (_, tab) => Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (idx, category) in cats.indexed)
                          tab(
                            idx,
                            Semantics(
                              selected: _category == category,
                              button: true,
                              child: PaPressable(
                                onTap: () => setState(() => _category = category),
                                child: Container(
                                  height: 44,
                                  padding: const EdgeInsets.symmetric(horizontal: 18),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: Colors.transparent),
                                  ),
                                  child: Center(
                                    widthFactor: 1,
                                    child: AnimatedDefaultTextStyle(
                                      duration: Motion.of(context, Motion.fast),
                                      curve: Motion.curve,
                                      style: PaType.text(
                                        15,
                                        weight: FontWeight.w600,
                                        color: _category == category ? Colors.white : const Color(0xFF2A3754),
                                        height: 1.2,
                                      ),
                                      child: Text(u(labels[category] ?? 'filterAll')),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  );
                }),
              ]),
            ),
            const SizedBox(height: 40 + 24 + 24),
            if (posts.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: _paper,
                child: Column(children: [
                  Text(u(_category == 'all' ? 'emptyAll' : 'emptyCategory'), textAlign: TextAlign.center, style: PaType.text(16, color: muted, height: 1.5)),
                  if (_category != 'all') ...[
                    const SizedBox(height: 16),
                    PaperBtn(u('viewAll'), onTap: () => setState(() => _category = 'all')),
                  ],
                ]),
              )
            else
              AnimatedReorderList<Map<String, dynamic>>(
                items: posts,
                spacing: 16,
                keyOf: (post) => '${post['id'] ?? '${post['title']}-${post['created_at']}'}',
                itemBuilder: (_, post) => _UniPost(
                  post: post,
                  label: u(labels[post['category']] ?? 'categoryAnnouncement'),
                  u: u,
                  day: day,
                  contact: contact,
                ),
              ),
          ],
        );
      },
    );
  }
  static final _crumb = PaType.monoLabel(size: 12, color: const Color(0xFF475673), weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96);
}

/// `.paper.uni-post`: the category tag (and "pinned"), the date at the right, the title, the text, then the deadline and the links.
class _UniPost extends StatelessWidget {
  const _UniPost({required this.post, required this.label, required this.u, required this.day, required this.contact});
  final Map<String, dynamic> post;
  final String label, contact;
  final String Function(String, [Map<String, Object?>]) u;
  final String Function(Object?) day;
  @override
  Widget build(BuildContext context) {
    Widget tag(String text, {bool ex = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(color: ex ? const Color(0xFFFFF7E6) : Pa.b50, borderRadius: BorderRadius.circular(999)),
          child: Text(text, style: PaType.text(12, weight: FontWeight.w600, color: ex ? const Color(0xFF92400E) : Pa.b700, height: 1.5)),
        );
    final deadline = post['deadline'];
    int? days;
    if (str(deadline).isNotEmpty) {
      final dt = DateTime.tryParse(str(deadline))?.toLocal();
      if (dt != null) {
        final end = DateTime(dt.year, dt.month, dt.day, 23, 59, 59, 999);
        days = (end.difference(DateTime.now()).inMilliseconds / 86400000).ceil();
      }
    }
    final expired = days != null && days < 0;
    final urgent = days != null && days >= 0 && days <= 5;
    final dueText = days == null ? null : expired
        ? u('deadlinePassed', {'date': day(deadline)})
        : urgent ? (days == 0 ? u('urgentToday') : u(days == 1 ? 'urgentDaysOne' : 'urgentDaysMany', {'days': days}))
        : u('deadline', {'date': day(deadline)});
    final dueFg = expired ? const Color(0xFF475673) : urgent ? const Color(0xFFB91C1C) : const Color(0xFF92400E);
    final dueBg = expired ? const Color(0xFFF1F4F9) : urgent ? const Color(0xFFFEF2F2) : const Color(0xFFFFF7E6);
    return Opacity(
      opacity: expired ? .6 : 1,
      child: Container(
        padding: const EdgeInsets.all(22),
        decoration: _paper,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            tag(label, ex: post['category'] == 'termen_administrativ'),
            if (truthy(post['is_pinned'])) ...[const SizedBox(width: 8), tag(u('pinned'), ex: true)],
            const Spacer(),
            Text(day(post['created_at']).toUpperCase(), style: PaType.monoLabel(size: 11.5, color: const Color(0xFF475673), weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .92)),
          ]),
          const SizedBox(height: 14),
          Text(str(post['title']), style: PaType.disp(24, height: 1.05, color: const Color(0xFF0B1630))),
          const SizedBox(height: 10),
          SelectableText(str(post['content']), style: PaType.text(16.5, color: const Color(0xFF2A3754), height: 1.6)),
          Container(
            margin: const EdgeInsets.only(top: 20),
            padding: const EdgeInsets.only(top: 18),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3E9F4)))),
            child: Wrap(spacing: 12, runSpacing: 12, alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, children: [
              if (dueText != null) Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(color: dueBg, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  paperIcon(paperIconCal, size: 16, color: dueFg),
                  const SizedBox(width: 8),
                  Text(dueText, style: PaType.text(14, weight: FontWeight.w600, color: dueFg, height: 1.5)),
                ]),
              ),
              Wrap(spacing: 10, runSpacing: 10, children: [
                if (str(post['external_url']).isNotEmpty)
                  PaperBtn(u('officialSource'), trailing: paperIconExt, blue: true, small: true, onTap: () => openExternal(str(post['external_url']))),
                PaperBtn(u('askFaculty'), icon: paperIconMail, small: true,
                    onTap: () => openExternal('$contact?subject=${Uri.encodeComponent(str(post['title']))}')),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

class PublicPartnersScreen extends ConsumerWidget {
  const PublicPartnersScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String p(String key) => d.t('pages.partners.$key');
    return PublicResource(
      path: '/api/public/partners',
      builder: (data) {
        final all = asList(data['partners']);
        final orgs = all.where((row) => row['kind'] != 'partner').length;
        return PublicPage(ribbon: true, tail: 72, ribbonHeight: 1632, 
          top: 124,
          children: [
            PublicHero(
              crumbs: [(p('home'), '/'), (p('crumb'), null)],
              eyebrow: d.t('pages.partners.eyebrow', {'orgs': orgs, 'partners': all.length - orgs}),
              title: p('titleLead'),
              highlight: p('titleAccent'),
              lead: p('lead'),
            ),
            // .sec.pn-sec: 72px above each list (the second one sits right under the first), 72px under the last.
            for (final partner in [false, true]) ...[
              if (!partner) const SizedBox(height: 72),
              BalancedText(p(partner ? 'partnersTitle' : 'orgsTitle'), style: PaType.disp(36, height: .95, color: const Color(0xFF0B1630))),
              const SizedBox(height: 14),
              Text(p(partner ? 'partnersLead' : 'orgsLead'), style: PaType.text(16, color: const Color(0xFF475673), height: 1.55)),
              const SizedBox(height: 28),
              if (!all.any((row) => (row['kind'] == 'partner') == partner && (partner || str(row['slug']).isNotEmpty)))
                Container(
                  padding: const EdgeInsets.all(28),
                  decoration: _paper,
                  child: Text(p(partner ? 'emptyPartners' : 'emptyOrgs'), textAlign: TextAlign.center,
                      style: PaType.text(16, color: const Color(0xFF475673), height: 1.5)),
                )
              else
                _PairGrid(children: [
                  for (final row in all.where((row) => (row['kind'] == 'partner') == partner && (partner || str(row['slug']).isNotEmpty)))
                    _PartnerCard(row: row, partner: partner),
                ]),
              if (!partner) const SizedBox(height: 72),
            ],
            // .paper.pn-cta
            Container(
              margin: const EdgeInsets.only(top: 32),
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
              decoration: _paper,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p('ctaTitle'), style: PaType.disp(22, height: 1.5, color: Pa.ink)),
                const SizedBox(height: 6),
                Text(p('ctaBody'), style: PaType.text(16, color: const Color(0xFF475673), height: 1.5)),
                const SizedBox(height: 18),
                PaButton(p('ctaButton'), trailingIcon: 'arrowRight', onTap: () => context.push('/contact')),
              ]),
            ),
          ],
        );
      },
    );
  }
}


/// `.paper`: white, radius 28, a top highlight, a hairline and a long soft drop.
const _paper = BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [
  BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
  BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
]);

/// `.paper.line-card.uni-card`: icon, the mono "SHORT · CITY" over the name, the student count, the arrow.
class _UniCard extends StatelessWidget {
  const _UniCard({required this.university, required this.students});
  final Map<String, dynamic> university;
  final String Function(int) students;
  @override
  Widget build(BuildContext context) {
    final count = toInt(university['student_count']);
    final tag = [str(university['short_name']), str(university['city'])].where((x) => x.isNotEmpty).join(' · ');
    return PaPressable(
      onTap: () => context.push('/universitati/${Uri.encodeComponent(str(university['domain']))}'),
      scale: .99,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: _paper,
        child: LayoutBuilder(builder: (context, box) {
          const icon = SizedBox(width: 52, height: 52, child: DecoratedBox(decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.all(Radius.circular(16))),
              child: Center(child: PaIcon('school', size: 24, color: Pa.b700))));
          final nameStyle = PaType.text(18, weight: FontWeight.w600, color: const Color(0xFF0B1630), height: 1.25);
          final title = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            // the mono sits in the card's 24px line box
            Text(tag.toUpperCase(), style: PaType.monoLabel(size: 11.5, color: const Color(0xFF475673), weight: FontWeight.w400, height: 24 / 11.5).copyWith(letterSpacing: .92, leadingDistribution: TextLeadingDistribution.even)),
            const SizedBox(height: 3),
            Text(str(university['university_name']), style: nameStyle),
          ]);
          final number = AnimatedNumberText(count > 0 ? '$count' : '—', style: PaType.disp(30, height: 1, color: Pa.b600));
          final label = Text(students(count), style: PaType.text(12.5, color: const Color(0xFF475673), height: 24 / 12.5).copyWith(leadingDistribution: TextLeadingDistribution.even));
          const arrow = SizedBox(width: 40, height: 40, child: DecoratedBox(decoration: BoxDecoration(color: Pa.b50, shape: BoxShape.circle),
              child: Center(child: PaIcon('arrowRight', size: 18, color: Pa.b700, strokeWidth: 2))));
          // The web keeps one row. On a narrow phone its name column shrinks until words break inside
          // ("Universi-tatea"), so only there the name gets the card's width and the count goes under it.
          double widthOf(String value, TextStyle style) {
            final painter = TextPainter(text: TextSpan(text: value, style: DefaultTextStyle.of(context).style.merge(style)),
                textDirection: TextDirection.ltr, textScaler: MediaQuery.textScalerOf(context))..layout();
            final width = painter.width;
            painter.dispose();
            return width;
          }
          final countWidth = math.max(widthOf(number.text, number.style!), widthOf(label.data!, label.style!));
          final nameWidth = box.maxWidth - 52 - 16 - 16 - countWidth - 22 - 40;
          final longestWord = str(university['university_name']).split(' ').map((word) => widthOf(word, nameStyle)).fold(0.0, math.max);
          if (longestWord > nameWidth) {
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [icon, const SizedBox(width: 16), Expanded(child: title)]),
              const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                number, const SizedBox(width: 8), label, const Spacer(), arrow,
              ]),
            ]);
          }
          return Row(children: [
            icon,
            const SizedBox(width: 16),
            Expanded(child: title),
            const SizedBox(width: 16),
            // .uni-count: right-aligned, the label inline in a 24px line box.
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [number, label]),
            const SizedBox(width: 22), // gap 16 + the arrow's margin-left 6
            arrow,
          ]);
        }),
      ),
    );
  }
}


/// `.uni-grid.pn-grid` on a phone: two columns, 10px gaps, each row as tall as its tallest card.
class _PairGrid extends StatelessWidget {
  const _PairGrid({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < children.length; i += 2) ...[
          if (i > 0) const SizedBox(height: 10),
          IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: children[i]),
            const SizedBox(width: 10),
            Expanded(child: i + 1 < children.length ? children[i + 1] : const SizedBox()),
          ])),
        ],
      ]);
}

/// `.paper.line-card.uni-card` of the partners page on a phone: the ringed logo, the mono kind and place,
/// the name and two lines of headline. A partner opens in place (`details`) with the map and the discount link.
class _PartnerCard extends ConsumerStatefulWidget {
  const _PartnerCard({required this.row, required this.partner});
  final Map<String, dynamic> row;
  final bool partner;
  @override
  ConsumerState<_PartnerCard> createState() => _PartnerCardState();
}

class _PartnerCardState extends ConsumerState<_PartnerCard> {
  bool _open = false;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final row = widget.row;
    final partner = widget.partner;
    const muted = Color(0xFF475673);
    final name = str(row['name']);
    final logo = str(row['logoUrl']);
    final types = {
      'student_association': 'studentOrganizations.studentAssociations',
      'ngo': 'studentOrganizations.ngos',
      'company': 'studentOrganizations.companies',
      'public_institution': 'studentOrganizations.publicInstitutions',
    };
    final type = types[str(row['orgType'])];
    final mono = partner
        ? (str(row['address']).isNotEmpty ? str(row['address']) : d.t('pages.partners.partner'))
        : [if (type != null) d.t(type), str(row['location'])].where((x) => x.isNotEmpty).join(' · ');
    final sub = str(partner ? row['description'] : row['headline']);
    final initials = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w[0].toUpperCase()).join();
    return PaPressable(
      scale: partner && _open ? 1 : .99,
      onTap: partner
          ? () => setState(() => _open = !_open)
          : () => context.push('/organizatii/${Uri.encodeComponent(str(row['slug']))}'),
      child: Container(
        decoration: _paper,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 44, height: 44,
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), boxShadow: [
              // CSS paints its first shadow on top, Flutter its last: the white ring goes over the colored one.
              BoxShadow(color: partner ? const Color(0xFFA7F3D0) : Pa.b200, spreadRadius: 4),
              const BoxShadow(color: Colors.white, spreadRadius: 3),
            ]),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: DecoratedBox(
                decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: const CssGradientTransform(140),
                    colors: partner ? const [Color(0xFF6EE7B7), Color(0xFF059669)] : const [Pa.b400, Pa.b700])),
                child: logo.isNotEmpty
                    ? avatarImage(logo, size: 44)
                    : Center(child: Text(initials, style: PaType.text(15, weight: FontWeight.w800, color: Colors.white, height: 1.5))),
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (mono.isNotEmpty || !partner)
            Text((mono.isEmpty ? d.t('pages.partners.organization') : mono).toUpperCase(),
                style: PaType.monoLabel(size: 11.5, color: muted, weight: FontWeight.w400, height: 24 / 11.5).copyWith(letterSpacing: .92, leadingDistribution: TextLeadingDistribution.even)),
          const SizedBox(height: 3),
          Text(name, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink, height: 1.25)),
          if (sub.isNotEmpty && !_open) ...[
            const SizedBox(height: 4),
            Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.text(14, color: muted, height: 1.45)),
          ],
          if (partner)
            ExpandableSection(
              open: _open,
              alignment: Alignment.topLeft,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const SizedBox(height: 12),
                if (sub.isNotEmpty) ...[Text(sub, style: PaType.text(15.5, color: muted, height: 1.55)), const SizedBox(height: 12)],
                if (str(row['address']).isNotEmpty) ...[
                  PaPressable(
                    onTap: () => openExternal('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(str(row['address']))}'),
                    child: Text(d.t('pages.partners.map'), style: PaType.text(15.5, weight: FontWeight.w600, color: Pa.b700).copyWith(
                        decoration: TextDecoration.underline, decorationColor: Pa.b700)),
                  ),
                  const SizedBox(height: 12),
                ],
                PaButton(d.t('pages.partners.useDiscount'), onTap: () => context.push('/login?redirect=/app/rewards')),
              ]),
            ),
        ]),
      ),
    );
  }
}
