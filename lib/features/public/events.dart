import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/pa_icon.dart';
import '../student/event_card.dart' show opportunityTypeLabel;
import '../student/event_detail.dart'
    show contentRows, endOfDay, isTicketed, resolvedAudience;
import '../student/student_common.dart' show LoadError;
import '../common/opportunity_banner.dart' show CategoryBanner;
import '../common/image_lightbox.dart';
import 'resource.dart';
import 'site_page.dart';
import '../../core/ui/motion.dart';

const publicEventCategories = {
  'soon': null,
  'announcements': 'anunt',
  'development': 'autodezvoltare',
  'parties': 'petrecere',
  'volunteering': 'recrutare',
};
const publicCategoryPageSize = 21;
bool publicEventExpired(Map<String, dynamic> row) => eventIsOver(row);

List<Map<String, dynamic>> publicEvents(dynamic payload) {
  final data = asMap(payload);
  final rows = asList(
    payload is List
        ? payload
        : data['items'] ?? data['opportunities'] ?? data['data'],
  );
  return rows
      .where(
        (row) =>
            str(row['title']).isNotEmpty &&
            row['id'] != null &&
            !publicEventExpired(row),
      )
      .toList();
}

class PublicEventCard extends ConsumerWidget {
  const PublicEventCard({super.key, required this.event});
  final Map<String, dynamic> event;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final category = str(event['type']);
    final spots = toInt(event['available_spots']);
    final participants = event['participant_count'];
    final orgAndPlace = [
      str(
        event['orgName'] ??
            event['org_name'] ??
            event['organization_name'],
      ),
      str(event['location']),
    ].where((v) => v.isNotEmpty).join(' · ');
    return PaCard(
      padding: const EdgeInsets.all(14),
      onTap: () =>
          context.push('/oportunitati/${event['slug'] ?? event['id']}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Stack(
              children: [
                AppCover(
                  type: category,
                  seed: event['id'],
                  banner: str(event['banner_image']),
                  height: 150,
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xF0FFFFFF),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      opportunityTypeLabel(d, category),
                      style: PaType.text(12, weight: FontWeight.w700, color: Pa.b800),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 14, 6, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  str(event['title']),
                  style: PaType.disp(21, height: 1.08),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                if (orgAndPlace.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 15, color: Pa.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          orgAndPlace,
                          style: PaType.text(14, color: Pa.muted),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      fmtDate(
                        event['event_start_date'] ?? event['deadline'],
                        'd MMM',
                        d.locale,
                      ),
                      style: PaType.text(13.5, weight: FontWeight.w600, color: const Color(0xFF2A3754)),
                    ),
                    if (category != 'recrutare' &&
                        participants != null &&
                        spots > 0)
                      Text(
                        d.s('events.spots', {
                          'n': (spots - toInt(participants)).clamp(0, spots),
                        }),
                        style: PaType.text(13.5, weight: FontWeight.w600, color: const Color(0xFF2A3754)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class PublicEventsScreen extends ConsumerStatefulWidget {
  const PublicEventsScreen({
    super.key,
    this.city,
    this.category = '',
    this.when = '',
    this.search = '',
    this.page = 1,
    this.volunteering = false,
    this.cityPage = false,
  });
  final bool cityPage;
  final String? city;
  final String category, when, search;
  final int page;
  final bool volunteering;
  @override
  ConsumerState<PublicEventsScreen> createState() => _EventsState();
}

class _EventsState extends ConsumerState<PublicEventsScreen> {
  late final _search = TextEditingController(text: widget.search);
  @override
  void didUpdateWidget(covariant PublicEventsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.search != widget.search) _search.text = widget.search;
  }
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _filter({String? category, String? when, String? city, int page = 1}) {
    final values = <String, String>{
      'categorie': category ?? widget.category,
      'cand': when ?? widget.when,
      'q': _search.text.trim(),
      if (page > 1) 'pagina': '$page',
    }..removeWhere((_, value) => value.isEmpty);
    final selectedCity = city ?? widget.city;
    final path = widget.volunteering && selectedCity != null
        ? '/voluntariat/${Uri.encodeComponent(selectedCity)}'
        : selectedCity == null || selectedCity.isEmpty
        ? '/evenimente'
        : '/evenimente/${Uri.encodeComponent(selectedCity)}';
    context.go(
      Uri(
        path: path,
        queryParameters: values.isEmpty ? null : values,
      ).toString(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String e(String field) => d.t('cityPages.eventsIndex.$field');
    final cityKey = widget.city == null
        ? null
        : key('/api/cities/${Uri.encodeComponent(widget.city!)}');
    final cityValue = cityKey == null ? null : ref.watch(swr(cityKey));
    if (cityValue?.hasError == true && !cityValue!.hasValue) {
      return PublicPage(children: [LoadError(
        message: cityValue.error is ApiError && (cityValue.error as ApiError).status == 404
            ? (d.isEn ? 'City not found.' : 'Orașul nu a fost găsit.')
            : d.t('common.loadFailed'),
        onRetry: () => revalidate(ref, cityKey!),
      )]);
    }
    final cityName = str(asMap(cityValue?.value)['name']);
    final cityRows = ref.watch(swr(key('/api/opportunities/cities'))).value;
    final cities = cityRows is List
        ? asList(cityRows)
        : <Map<String, dynamic>>[];
    final category = widget.volunteering ? 'volunteering' : widget.category;
    final categories = publicEventCategories.containsKey(category)
        ? [category]
        : publicEventCategories.keys
              .where((c) => widget.when.isEmpty || c != 'soon')
              .toList();
    final sections = <Widget>[];
    // The overview with nothing open anywhere says so once, in place of its empty sections (the site's EventsByCategory).
    var read = 0, open = 0;
    for (final selected in categories) {
      final type = publicEventCategories[selected];
      final k = key('/api/opportunities', {
        if (cityName.isNotEmpty) 'city': cityName,
        if (cityName.isNotEmpty) 'city_strict': true,
        'types': ?type,
        if (selected != 'soon') 'upcoming': true,
        if (selected == 'soon')
          'window': 'two_days'
        else if (widget.when.isNotEmpty)
          'window': widget.when,
        if (widget.search.isNotEmpty) 'q': widget.search,
        'sort': 'soonest',
        'limit': category.isEmpty ? 10 : publicCategoryPageSize + 1,
        'page': widget.page,
      });
      final result = ref.watch(swr(k));
      if (result.hasError && !result.hasValue) {
        sections.add(
          LoadError(
            message: d.t('common.loadFailed'),
            onRetry: () => revalidate(ref, k),
          ),
        );
      } else if (!result.hasValue ||
          (cityValue != null && !cityValue.hasValue && !cityValue.hasError)) {
        sections.add(const PaSkeleton(height: 250));
      } else {
        final events = publicEvents(result.value);
        read++;
        open += events.length;
        if (events.isEmpty && categories.length > 1 && selected != 'soon') {
          continue;
        }
        final hasMore = category.isEmpty && events.length > 9;
        sections.add(
          Padding(
            padding: const EdgeInsets.only(top: 56),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (category.isEmpty)
                  _EventsSectionHead(
                    title: e('categories.$selected'),
                    lead: e('${selected}Lead'),
                    seeAll: hasMore ? e('seeAll') : null,
                    onSeeAll: () => _filter(category: selected),
                  ),
                if (events.isEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 24),
                    padding: const EdgeInsets.all(28),
                    decoration: _eventsPaper,
                    child: Text(e(selected == 'soon' ? 'soonEmpty' : 'empty'), textAlign: TextAlign.center,
                        style: PaType.text(16, color: _muted, height: 1.5)),
                  )
                else ...[
                  const SizedBox(height: 24),
                  _EventsGrid(events: (category.isEmpty ? events.take(9) : events.take(publicCategoryPageSize)).toList()),
                ],
                if (category.isNotEmpty && events.length > publicCategoryPageSize && widget.page < 20)
                  Padding(
                    padding: const EdgeInsets.only(top: 40),
                    child: Center(child: PaButton(e('more'), kind: PaBtnKind.secondary, onTap: () => _filter(page: widget.page + 1))),
                  ),
              ],
            ),
          ),
        );
      }
    }
    if (categories.length > 1 && read == categories.length && open == 0) {
      sections
        ..clear()
        ..add(Container(
          margin: const EdgeInsets.only(top: 24),
          padding: const EdgeInsets.all(28),
          decoration: _eventsPaper,
          child: Text(widget.when.isNotEmpty || widget.search.isNotEmpty ? e('empty')
              : widget.cityPage && cityName.isNotEmpty ? '${d.t('cityPages.emptyEvents', {'city': cityName})} ${d.t('cityPages.emptyHint')}'
              : d.t('cityPages.indexEmpty'), textAlign: TextAlign.center,
              style: PaType.text(16, color: _muted, height: 1.5)),
        ));
    }
    final c = 'cityPages';
    final cityPage = cityName.isNotEmpty && (widget.volunteering || widget.category.isEmpty);
    final title = cityPage
        ? d.t('$c.${widget.volunteering ? 'volunteeringTitle' : 'eventsTitle'}', {'city': cityName})
        : '${category.isEmpty ? e('title') : e('categories.$category')}${cityName.isEmpty ? '' : ' ${d.t('cityPages.eventsIndex.inCity', {'city': cityName})}'}';
    final intro = cityPage
        ? d.t('$c.${widget.volunteering ? 'volunteeringIntro' : 'eventsIntro'}', {'city': cityName})
        : category.isEmpty ? e('intro') : e('${category}Lead');
    final signUp = cityPage ? Container(
      margin: const EdgeInsets.only(top: 48),
      padding: const EdgeInsets.all(24),
      decoration: _cityUiCard,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(d.t('$c.ctaTitle', {'city': cityName}), style: PaType.disp(18, height: 28 / 18, weight: FontWeight.w700, tracking: -.015, color: const Color(0xFF0F172A))),
        const SizedBox(height: 4),
        Text(d.t('$c.ctaText'), style: PaType.text(14, color: const Color(0xFF475569), height: 20 / 14)),
        const SizedBox(height: 16),
        PaButton(d.t('$c.ctaButton'), size: PaBtnSize.ui, onTap: () => context.push('/register')),
      ]),
    ) : null;
    final crumbs = <(String, String?)>[
      (d.t('$c.home'), '/'),
      if (category.isNotEmpty || cityName.isNotEmpty) (d.t('$c.allEvents'), '/evenimente') else (d.t('$c.allEvents'), null),
      if (cityName.isNotEmpty) (cityName, category.isEmpty ? null : '/evenimente/${Uri.encodeComponent(widget.city!)}'),
      if (category.isNotEmpty) (e('categories.$category'), null),
    ];
    final active = [widget.city ?? '', widget.volunteering ? '' : widget.category, widget.when].where((v) => v.isNotEmpty).length;
    if (widget.volunteering && cityName.isNotEmpty) {
      final k = key('/api/opportunities', {'city': cityName, 'city_strict': true, 'types': 'recrutare', 'upcoming': true, 'sort': 'soonest', 'limit': 50});
      final result = ref.watch(swr(k));
      final rows = publicEvents(result.value);
      return PublicPage(ribbon: true, tail: 40, top: 124, children: [
        _EventsCrumbs([(d.t('$c.home'), '/'), (d.t('$c.allEvents'), '/evenimente'), (cityName, null)]),
        Text(d.t('$c.volunteeringEyebrow', {'city': cityName}).toUpperCase(),
            style: PaType.text(12, weight: FontWeight.w900, color: const Color(0xFF047857), height: 16 / 12, tracking: 2.4)),
        // React h1 `mt-3` (ui-page-title does not reset it; measured 12 px at 320).
        const SizedBox(height: 12),
        Text(title, style: PaType.disp(33.6, height: 1.08, color: const Color(0xFF0F172A))),
        const SizedBox(height: 16),
        Text(intro, style: PaType.text(16, color: const Color(0xFF475569), height: 1.625)),
        const SizedBox(height: 20),
        Align(alignment: Alignment.centerLeft, child: PaButton(d.t('$c.seeEvents', {'city': cityName}), kind: PaBtnKind.secondary, size: PaBtnSize.ui,
            onTap: () => context.go('/evenimente/${Uri.encodeComponent(widget.city!)}'))),
        if (result.hasError && !result.hasValue)
          LoadError(message: d.t('common.loadFailed'), onRetry: () => revalidate(ref, k))
        else if (!result.hasValue)
          const Padding(padding: EdgeInsets.only(top: 40), child: PaSkeleton(height: 250))
        else if (rows.isEmpty)
          Container(
            margin: const EdgeInsets.only(top: 40),
            padding: const EdgeInsets.all(32),
            decoration: _cityUiCard,
            child: Column(children: [
              Text(d.t('$c.emptyVolunteering', {'city': cityName}), textAlign: TextAlign.center,
                  style: PaType.text(16, weight: FontWeight.w700, color: const Color(0xFF1E293B), height: 1.5)),
              const SizedBox(height: 4),
              Text(d.t('$c.emptyHint'), textAlign: TextAlign.center, style: PaType.text(14, color: const Color(0xFF64748B), height: 20 / 14)),
            ]),
          )
        else
          for (final (i, row) in rows.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 40 : 20), child: _CityOpportunityCard(opp: row)),
        signUp!,
      ]);
    }
    return PublicPage(ribbon: true, tail: 40, top: 124,
      children: [
        _EventsCrumbs(crumbs),
        const SizedBox(height: 22),
        Text(title, textAlign: TextAlign.center, style: PaType.disp(46, height: .9, color: const Color(0xFF0B1630))),
        const SizedBox(height: 24),
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 680), child: Text(
          intro,
          textAlign: TextAlign.center,
          style: PaType.text(17, color: _muted, height: 1.6),
        ))),
        // Flutter rounds the lead's line boxes differently from Chromium on phones.
        const SizedBox(height: 38),
        _EventsFilterBar(
          controller: _search,
          placeholder: e('searchPlaceholder'),
          today: e('when.today'),
          todayOn: widget.when == 'today',
          filtersLabel: active > 0 ? d.t('cityPages.eventsIndex.filtersActive', {'n': active}) : e('filters'),
          active: active,
          onSearch: () => _filter(),
          onToday: () => _filter(when: widget.when == 'today' ? '' : 'today'),
          onFilters: () => _showEventsFilters(context, e: e, cities: cities, city: widget.city, category: widget.volunteering ? '' : widget.category,
              when: widget.when, apply: (city, category, when) => _filter(city: city ?? '', category: category, when: when)),
        ),
        if ((cityName.isNotEmpty && !widget.cityPage) || (!widget.volunteering && widget.category.isNotEmpty) || widget.when.isNotEmpty || widget.search.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              if (cityName.isNotEmpty && !widget.cityPage) _FilterChip(cityName, () => _filter(city: '')),
              if (!widget.volunteering && widget.category.isNotEmpty) _FilterChip(e('categories.${widget.category}'), () => _filter(category: '')),
              if (widget.when.isNotEmpty) _FilterChip(e('when.${widget.when}'), () => _filter(when: '')),
              if (widget.search.isNotEmpty) _FilterChip('„${widget.search}”', () { _search.clear(); _filter(); }),
            ]),
          ),
        const SizedBox(height: 18),
        Text(e('noAccount').toUpperCase(), style: PaType.monoLabel(size: 12, color: _muted, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96)),
        ...sections,
        ?signUp,
      ],
    );
  }
}

/// React's `ui-alert ui-alert-error` with a secondary button (shared/components/ui/LoadError.tsx).
class _AdminMissingAlert extends StatelessWidget {
  const _AdminMissingAlert({required this.onRetry});
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Semantics(
        liveRegion: true,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: const Color(0xFFFFF1F2), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFFFECDD3))),
          child: Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, runSpacing: 12, children: [
            Text('Evenimentul nu mai există.', style: PaType.text(14, color: const Color(0xFF9F1239), height: 20 / 14)),
            PaPressable(
              onTap: onRetry,
              scale: .97,
              semanticLabel: 'Reîncearcă',
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Reîncearcă', style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF0F172A), height: 20 / 14)),
                ]),
              ),
            ),
          ]),
        ),
      );
}

class PublicOpportunityScreen extends ConsumerWidget {
  const PublicOpportunityScreen({super.key, required this.id, this.backHref = '/evenimente', this.inAdminShell = false});
  final String id;
  final String backHref;
  final bool inAdminShell;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final user = ref.watch(sessionProvider).user;
    final path = '/api/opportunities/${Uri.encodeComponent(id)}';
    return PublicResource(
      path: path,
      inAdminShell: inAdminShell,
      // admin/opportunities/[id]/page.tsx: a 404 there is the rose LoadError alert with a secondary Reîncearcă.
      onMissing: inAdminShell
          ? () => PublicPage(maxWidth: 1024, top: 16, side: 16, tail: 104, glows: false, showSiteHeader: false, showSiteFooter: false, children: [
                _AdminMissingAlert(onRetry: () => revalidate(ref, key(path))),
              ])
          : null,
      builder: (data) {
        final opp = data['opportunity'] is Map
            ? asMap(data['opportunity'])
            : data;
        final expired = publicEventExpired(opp);
        // Sign-ups may close earlier, while the event is still ahead.
        final closed = expired || (endOfDay(opp['deadline']) ?? DateTime.now().millisecondsSinceEpoch + 1) < DateTime.now().millisecondsSinceEpoch;
        final organizer = str(
          opp['orgName'] ?? opp['org_name'] ?? opp['organization_name'],
        );
        final orgRef = str(
          opp['org_slug'] ?? opp['organization_slug'] ?? opp['organization_id'],
        );
        final ticketed = isTicketed(opp);
        final announcement = opp['type'] == 'anunt';
        final students = resolvedAudience(opp) == 'students';
        final body = str(opp['description']);
        final agenda = contentRows(opp['agenda']);
        final faq = contentRows(opp['faq']);
        final link = '${Env.siteBase}/oportunitati/${opp['slug'] ?? id}';
        const gray500 = Color(0xFF6B7280), gray600 = Color(0xFF4B5563);
        final deadline = str(opp['deadline']);
        final location = str(opp['location']);
        final banner = str(opp['banner_image']);
        Widget chip(String text, Color bg, Color fg, Color border) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999), border: Border.all(color: border)),
              child: Text(text.toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: fg, height: 16 / 12, tracking: .6)),
            );
        // PublicOpportunityFrame + OpportunityMetaBar, the banner card and the description card.
        return PublicPage(
          maxWidth: inAdminShell ? 1024 : 1152,
          top: inAdminShell ? 40 : 102,
          side: inAdminShell ? 32 : 16,
          tail: inAdminShell ? 104 : 48,
          glows: !inAdminShell,
          showSiteHeader: !inAdminShell,
          showSiteFooter: !inAdminShell,
          children: [
            Align(alignment: Alignment.centerLeft, child: PaPressable(
              onTap: () => context.canPop() ? context.pop() : context.go(backHref),
              scale: .97,
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFE2E8F0)),
                    boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(width: 24, height: 24, decoration: const BoxDecoration(color: Pa.b50, shape: BoxShape.circle),
                      child: const Center(child: PaIcon('arrowLeft', size: 14, color: Pa.b600, strokeWidth: 2))),
                  const SizedBox(width: 8),
                  Text(d.t('common.back'), style: PaType.text(14, weight: FontWeight.w600, color: inAdminShell ? Pa.b700 : const Color(0xFF0F172A), height: 20 / 14)),
                ]),
              ),
            )),
            const SizedBox(height: 24),
            Wrap(spacing: 8, runSpacing: 8, children: [
              chip(d.t('opportunityPage.types.${str(opp['type'])}'), Pa.b100, Pa.b700, Pa.b200),
              if (deadline.isNotEmpty)
                expired
                    ? chip(d.t('opportunityPage.expired'), const Color(0xFFFEE2E2), const Color(0xFFB91C1C), const Color(0xFFFECACA))
                    : chip(d.t('opportunityPage.active'), const Color(0xFFD1FAE5), const Color(0xFF047857), const Color(0xFFA7F3D0)),
            ]),
            const SizedBox(height: 12),
            Text(str(opp['title']), style: PaType.disp(24, height: 32 / 24, weight: FontWeight.w700, color: const Color(0xFF111827))
                .copyWith(fontVariations: [const FontVariation('wght', 700), FontVariation('wdth', inAdminShell ? 78 : 100), const FontVariation('opsz', 24)])),
            if (organizer.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(children: [
                Text(d.t('opportunityPage.from'), style: PaType.text(14, weight: FontWeight.w500, color: gray500, height: 20 / 14)),
                const SizedBox(width: 8),
                Flexible(child: orgRef.isNotEmpty
                    ? PaPressable(onTap: () => context.push('/organizatii/${Uri.encodeComponent(orgRef)}'),
                        child: Text(organizer, style: PaType.text(14, weight: FontWeight.w700, color: inAdminShell ? Pa.b700 : Pa.b600, height: 20 / 14)))
                    : Text(organizer, style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF1F2937), height: 20 / 14))),
              ]),
            ],
            if (location.isNotEmpty || deadline.isNotEmpty) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: _oppUiCard,
                child: Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (location.isNotEmpty) PaPressable(
                    onTap: () => openExternal('https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(location)}'),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const PaIcon('pin', size: 14, color: Pa.b500),
                      const SizedBox(width: 8),
                      Flexible(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 200), child: Text(location, maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: PaType.text(14, weight: FontWeight.w500, color: gray600, height: 20 / 14)))),
                    ]),
                  ),
                  if (deadline.isNotEmpty) Row(mainAxisSize: MainAxisSize.min, children: [
                    const PaIcon('calendar', size: 14, color: Pa.b500),
                    const SizedBox(width: 8),
                    Text(fmtDate(deadline, 'd MMMM y', d.locale, capitalize: false), style: PaType.text(14, weight: FontWeight.w500, color: gray600, height: 20 / 14)),
                  ]),
                ]),
              ),
            ],
            const SizedBox(height: 32),
            // OpportunityBannerImage: the image in an 8px ui-card, or the large category banner (aspect 16:9, at least 260 tall).
            Container(
              padding: const EdgeInsets.all(8),
              decoration: _oppUiCard,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: banner.isNotEmpty
                    ? Stack(children: [
                        Image.network(mediaUrl(banner), width: double.infinity, fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => SizedBox(height: 260, child: CategoryBanner(type: str(opp['type']), large: true))),
                        BannerZoom(src: str(opp['banner_original']).isNotEmpty ? str(opp['banner_original']) : banner, title: str(opp['title'])),
                      ])
                    : LayoutBuilder(builder: (context, c) => SizedBox(
                        height: (c.maxWidth * 9 / 16).clamp(260.0, 500.0),
                        child: CategoryBanner(type: str(opp['type']), large: true))),
              ),
            ),
            if (body.isNotEmpty) ...[
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(24),
                decoration: _oppUiCard,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Container(width: 34, height: 34, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(8)),
                        child: const Center(child: Icon(Icons.format_list_bulleted_rounded, size: 18, color: Pa.b600))),
                    const SizedBox(width: 8),
                    Text(d.t('opportunityPage.about'), style: inAdminShell
                        ? PaType.disp(18, height: 28 / 18, weight: FontWeight.w600, tracking: -.025, color: const Color(0xFF111827))
                        : PaType.disp(18, height: 28 / 18, weight: FontWeight.w700, tracking: -.015, color: const Color(0xFF111827))
                            .copyWith(fontVariations: const [FontVariation('wght', 700), FontVariation('wdth', 100), FontVariation('opsz', 18)])),
                  ]),
                  // Inside .ak, `.ak :where(h1,h2,h3){margin:0}` comes after Tailwind's mb-6 and cancels it.
                  if (!inAdminShell) const SizedBox(height: 24),
                  SelectableText(body, style: PaType.text(16, color: gray600, height: 26 / 16)),
                ]),
              ),
            ],
            for (final (title, entries) in [
              (d.t('opportunityPage.agenda'), agenda),
              (d.t('opportunityPage.faq'), faq),
            ])
              if (entries.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: PaCard(
                    pad: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(title, style: PaType.disp(28)),
                        for (final (i, entry) in entries.indexed)
                          _PublicAccordionRow(
                            title: entry is Map
                                ? str(
                                    entry['time'] ?? entry['question'],
                                    '${i + 1}',
                                  )
                                : '${i + 1}',
                            body: entry is Map
                                ? str(
                                    entry['title'] ??
                                        entry['answer'] ??
                                        entry['text'],
                                  )
                                : '$entry',
                            divided: i > 0,
                          ),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 24),
            PaCard(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!announcement) ...[
                    Text(
                      toDouble(opp['price']) > 0
                          ? '${opp['price']} RON'
                          : d.t('opportunityPage.free'),
                      style: PaType.disp(32),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      d.t('eventAccess.${students ? 'students' : 'all'}'),
                      style: PaType.title,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      d.t(
                        'eventAccess.${students ? 'studentsHint' : 'allHint'}',
                      ),
                      style: PaType.sub,
                    ),
                    const SizedBox(height: 20),
                  ],
                  if (closed && !announcement)
                    PaNote('${d.t(expired ? 'opportunityPage.expiredTitle' : 'opportunityPage.closedTitle')} ${d.t('opportunityPage.expiredHint')}', tone: PaNoteTone.blue)
                  else if (!expired &&
                      (ticketed || announcement) &&
                      str(opp['cta_url']).isNotEmpty)
                    PaButton(
                      ticketed
                          ? d.t('eventAccess.buyTicket')
                          : (d.isEn ? 'Official source' : 'Sursa oficială'),
                      onTap: () => openExternal(str(opp['cta_url'])),
                    )
                  else if (!expired && !announcement && user == null) ...[
                    // PublicActionCard.tsx:274-290: a visitor gets "create account" (register) and "have an account" (login).
                    PaButton(
                      students
                          ? d.t('opportunityPage.registerApply')
                          : d.t('eventAccess.registerJoin'),
                      onTap: () => context.push(
                        '/register?redirect=${Uri.encodeComponent('/app/opportunities/${opp['id'] ?? id}')}',
                      ),
                    ),
                    const SizedBox(height: 10),
                    PaButton(
                      d.t('opportunityPage.haveAccount'),
                      kind: PaBtnKind.soft,
                      onTap: () => context.push(
                        '/login?redirect=${Uri.encodeComponent('/app/opportunities/${opp['id'] ?? id}')}',
                      ),
                    ),
                  ] else if (!expired &&
                      !announcement &&
                      user?.role == Role.student)
                    PaButton(
                      d.t('eventAccess.join'),
                      onTap: () =>
                          context.push('/app/opportunities/${opp['id'] ?? id}'),
                    ),
                  const SizedBox(height: 12),
                  PaButton(
                    d.t('opportunityPage.share'),
                    kind: PaBtnKind.soft,
                    onTap: () => SharePlus.instance.share(
                      ShareParams(
                        uri: Uri.parse(link),
                        title: str(opp['title']),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}


/// `.paper`: white, radius 28, a hairline drop and a long soft one.
const _eventsPaper = BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [
  BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
  BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
]);
const _muted = Color(0xFF475673);

/// PaperIcon: 24px grid, stroke 2, round caps.
Widget _paperIcon(String body, {double size = 20, Color color = Pa.ink}) {
  final hex = '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  return SvgPicture.string(
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">$body</svg>',
    width: size, height: size);
}
const _iconSearch = '<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>';
const _iconFilter = '<path d="M4 6h16M7 12h10M10 18h4"/>';
const _iconPin = '<path d="M12 21s-6.5-5.4-6.5-11a6.5 6.5 0 0 1 13 0c0 5.6-6.5 11-6.5 11z"/><circle cx="12" cy="10" r="2.4"/>';
const _iconArrow = '<path d="M5 12h14M13 6l6 6-6 6"/>';

/// `.crumbs.mono`: Home / All events / ...; the last one is the page.
class _EventsCrumbs extends StatelessWidget {
  const _EventsCrumbs(this.items);
  final List<(String, String?)> items;
  static final _style = PaType.monoLabel(size: 12, color: _muted, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96);
  @override
  Widget build(BuildContext context) => SizedBox(height: 32, child: Row(children: [
        for (final (i, (label, href)) in items.indexed) ...[
          if (i > 0) ...[const SizedBox(width: 8), Text('/', style: _style.copyWith(color: const Color(0xFF9AA8C4))), const SizedBox(width: 8)],
          if (href == null)
            Flexible(child: Text(label.toUpperCase(), style: _style, overflow: TextOverflow.ellipsis, maxLines: 1))
          else
            PaPressable(onTap: () => context.go(href), child: Text(label.toUpperCase(), style: _style, maxLines: 1)),
        ],
      ]));
}

/// `.pfbar`: the search pill, the "Today" pill and the filter button (label hidden on phones).
class _EventsFilterBar extends StatelessWidget {
  const _EventsFilterBar({required this.controller, required this.placeholder, required this.today, required this.todayOn,
      required this.onSearch, required this.onToday, required this.onFilters, required this.filtersLabel, required this.active});
  final TextEditingController controller;
  final String placeholder, today, filtersLabel;
  final bool todayOn;
  final int active;
  final VoidCallback onSearch, onToday, onFilters;
  @override
  Widget build(BuildContext context) => SizedBox(height: 52, child: Row(children: [
        Expanded(child: Container(
          height: 52,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: _eventsPaper.copyWith(borderRadius: BorderRadius.circular(999)),
          child: Row(children: [
            _paperIcon(_iconSearch, color: _muted),
            const SizedBox(width: 10),
            Expanded(child: TextField(
              controller: controller,
              onSubmitted: (_) => onSearch(),
              textInputAction: TextInputAction.search,
              style: PaType.text(16, weight: FontWeight.w500, color: Pa.ink),
              decoration: InputDecoration.collapsed(hintText: placeholder, hintStyle: PaType.text(16, weight: FontWeight.w500, color: const Color(0xFF757575))),
            )),
          ]),
        )),
        const SizedBox(width: 10),
        _FPill(label: today, on: todayOn, onTap: onToday, height: 52, padX: 14),
        const SizedBox(width: 10),
        Semantics(
          button: true,
          label: filtersLabel,
          child: PaPressable(onTap: onFilters, child: Container(
            height: 52, padding: const EdgeInsets.symmetric(horizontal: 15), alignment: Alignment.center,
            decoration: _eventsPaper.copyWith(borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              _paperIcon(_iconFilter),
              if (active > 0) ...[
                const SizedBox(width: 8),
                Container(
                  constraints: const BoxConstraints(minWidth: 22), height: 22, padding: const EdgeInsets.symmetric(horizontal: 6), alignment: Alignment.center,
                  decoration: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(999)),
                  child: AnimatedNumber(active, style: PaType.text(12, weight: FontWeight.w600, color: Colors.white, height: 1.5)),
                ),
              ],
            ]),
          )),
        ),
      ]));
}

/// `.fpill`: white pill with a b100 hairline; `.on` is solid blue-600.
class _FPill extends StatelessWidget {
  const _FPill({required this.label, required this.on, required this.onTap, this.height = 44, this.padX = 18});
  final String label;
  final bool on;
  final VoidCallback onTap;
  final double height, padX;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap,
        child: Container(
          height: height,
          padding: EdgeInsets.symmetric(horizontal: padX),
          decoration: BoxDecoration(
            color: on ? Pa.b600 : Colors.white,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: on ? Pa.b600 : Pa.b100),
            boxShadow: on ? const [BoxShadow(color: Color(0xB32563EB), blurRadius: 22, spreadRadius: -10, offset: Offset(0, 10))] : null,
          ),
          child: Center(widthFactor: 1, child: Text(label, style: PaType.text(15, weight: FontWeight.w600, color: on ? Colors.white : const Color(0xFF2A3754), height: PaType.normalGeist))),
        ),
      );
}

/// `.pfs`: the filter sheet (city, category, time) with Reset and Show results.
Future<void> _showEventsFilters(BuildContext context, {required String Function(String) e, required List<Map<String, dynamic>> cities,
    required String? city, required String category, required String when,
    required void Function(String? city, String category, String when) apply}) {
  var draftCity = city ?? '', draftCategory = category, draftWhen = when;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (context) => StatefulBuilder(builder: (context, setState) {
      Widget group(String label, List<(String, String)> options, String value, void Function(String) pick) {
        final idx = options.indexWhere((o) => o.$1 == value);
        return Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label.toUpperCase(), style: PaType.monoLabel(size: 12, color: _muted, weight: FontWeight.w400)),
            const SizedBox(height: 10),
            SlidingGroup(
              index: idx,
              count: options.length,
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
              builder: (_, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (i, (v, l)) in options.indexed)
                  tab(
                    i,
                    Semantics(
                      selected: value == v,
                      button: true,
                      child: PaPressable(
                        onTap: () => setState(() => pick(v)),
                        child: Container(
                          height: 44,
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), border: Border.all(color: Colors.transparent)),
                          child: Center(
                            widthFactor: 1,
                            child: AnimatedDefaultTextStyle(
                              duration: Motion.of(context, Motion.fast),
                              curve: Motion.curve,
                              style: PaType.text(15, weight: FontWeight.w600, color: value == v ? Colors.white : const Color(0xFF2A3754), height: PaType.normalGeist),
                              child: Text(l),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ]),
        );
      }
      return SafeArea(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(e('filters'), style: PaType.disp(24))),
            PressScale(child: IconButton(tooltip: e('close'), onPressed: () => Navigator.pop(context), icon: const Text('×', style: TextStyle(fontSize: 26)))),
          ]),
          const SizedBox(height: 12),
          Flexible(child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            group(e('selectCity'), [('', e('allCities')), for (final c in cities) (str(c['slug']), str(c['city']))], draftCity, (v) => draftCity = v),
            group(e('categoryLabel'), [('', e('categories.all')), for (final c in publicEventCategories.keys.where((c) => c != 'soon')) (c, e('categories.$c'))],
                draftCategory, (v) => draftCategory = v),
            group(e('whenLabel'), [('', e('when.any')), for (final w in ['today', 'weekend', 'week']) (w, e('when.$w'))], draftWhen, (v) => draftWhen = v),
          ]))),
          Row(children: [
            Expanded(child: PaButton(e('reset'), kind: PaBtnKind.secondary, onTap: () => setState(() { draftCity = ''; draftCategory = ''; draftWhen = ''; }))),
            const SizedBox(width: 10),
            Expanded(child: PaButton(e('showResults'), onTap: () {
              Navigator.pop(context);
              apply(draftCity.isEmpty ? null : draftCity, draftCategory, draftWhen);
            })),
          ]),
        ]),
      ));
    }),
  );
}

/// `.esec-head`: the section title (display 30, line-height 1), its lead, and "See all" when there are more.
class _EventsSectionHead extends StatelessWidget {
  const _EventsSectionHead({required this.title, required this.lead, this.seeAll, this.onSeeAll});
  final String title, lead;
  final String? seeAll;
  final VoidCallback? onSeeAll;
  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 24,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.end,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(title, style: PaType.disp(30, height: 1)),
            if (lead.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(lead, style: PaType.text(16.5, color: _muted, height: 1.5)),
            ],
          ]),
          if (seeAll != null) PaPressable(onTap: onSeeAll ?? () {}, child: SizedBox(height: 44, child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(seeAll!, style: PaType.text(16, weight: FontWeight.w600, color: Pa.b700, height: 1.5)),
            const SizedBox(width: 6),
            _paperIcon(_iconArrow, size: 16, color: Pa.b700),
          ]))),
        ],
      );
}

/// `.egrid` on a phone: two columns, 12px gaps, the cards of a row as tall as the tallest.
class _EventsGrid extends StatelessWidget {
  const _EventsGrid({required this.events});
  final List<Map<String, dynamic>> events;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final columns = box.maxWidth >= 1000 ? 3 : 2;
        final gap = box.maxWidth > 640 ? 20.0 : 12.0;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < events.length; i += columns) ...[
            if (i > 0) SizedBox(height: gap),
            IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var j = 0; j < columns; j++) ...[
                if (j > 0) SizedBox(width: gap),
                Expanded(child: i + j < events.length ? PaperEventCard(event: events[i + j]) : const SizedBox()),
              ],
            ])),
          ],
        ]);
      });
}

/// PaperEventCard on a phone: the 104px banner (or the paper tone of its kind) with the category tag,
/// the title, who and where, then the date and the spots at the bottom.
class PaperEventCard extends ConsumerWidget {
  const PaperEventCard({super.key, required this.event});
  final Map<String, dynamic> event;
  static const _tones = {
    'autodezvoltare': [Color(0xFFC4D9FF), Color(0xFF3F80F6)],
    'petrecere': [Color(0xFFDDE8FF), Color(0xFF6A9FFC)],
    'recrutare': [Color(0xFF97BDFF), Color(0xFF1D4ED8)],
    'anunt': [Color(0xFFEEF4FF), Color(0xFF97BDFF)],
  };
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final words = 'landing.events';
    final type = str(event['type']);
    final banner = str(event['banner_image'], str(event['bannerUrl']));
    final total = toInt(event['available_spots']);
    final participants = event['participant_count'];
    final spots = event['is_full'] == true
        ? d.t('$words.soldOut')
        : total > 0
            ? d.t('$words.spotsLeft', {'count': participants == null ? total : (total - toInt(participants)).clamp(0, total)})
            : d.t('$words.unlimited');
    final date = event['event_start_date'] ?? event['deadline'];
    final org = [str(event['orgName'], str(event['org_name'])), str(event['location'])].where((v) => v.isNotEmpty).join(' · ');
    final meta = PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF2A3754), height: 1.5);
    return PaPressable(
      onTap: () => context.push('/oportunitati/${event['slug'] ?? event['id']}'),
      scale: .99,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: _eventsPaper,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(height: 104, child: Stack(fit: StackFit.expand, children: [
              if (banner.isNotEmpty)
                AppCover(type: type, seed: event['id'] ?? 0, banner: banner, height: 104)
              else ...[
                DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: const CssGradientTransform(150),
                    colors: _tones[type] ?? const [Color(0xFF6A9FFC), Color(0xFF1E40AF)]))),
                LayoutBuilder(builder: (context, c) => DecoratedBox(decoration: BoxDecoration(gradient: CssRadialGradient(
                    size: c.biggest, rx: .45, ry: .55, at: const Alignment(-.5, .5),
                    colors: const [Color(0xA6FFFFFF), Color(0x00FFFFFF)], stops: const [0, .7])))),
              ],
              Positioned(left: 8, top: 8, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: const Color(0xF0FFFFFF), borderRadius: BorderRadius.circular(999)),
                child: Text(opportunityTypeLabel(d, type), style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700, height: 1.5)),
              )),
            ])),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
            child: Text(str(event['title']), style: PaType.disp(16, height: 1.08, weight: FontWeight.w700)),
          ),
          if (org.isNotEmpty) Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(padding: const EdgeInsets.only(top: 2), child: _paperIcon(_iconPin, size: 15, color: _muted)),
              const SizedBox(width: 6),
              Expanded(child: Text(org, style: PaType.text(12.5, color: _muted, height: 1.5))),
            ]),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 2),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (date != null) Text(fmtDate(date, 'd MMMM', d.locale, capitalize: false), style: meta),
              const SizedBox(height: 2),
              Text(spots, style: meta),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// `.ui-card`: white, 1px slate-200, radius 20, a hairline plus a soft lift.
final _cityUiCard = BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0)), boxShadow: const [
  BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
]);

/// CityOpportunitiesPage's OpportunityCard: a 16:9 banner (or the category banner) with the kind,
/// the title, the organization, then when, where and the price.
class _CityOpportunityCard extends ConsumerWidget {
  const _CityOpportunityCard({required this.opp});
  final Map<String, dynamic> opp;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const c = 'cityPages';
    final type = str(opp['type']);
    final banner = str(opp['banner_image']);
    String? day(Object? v) => v == null || str(v).isEmpty ? null : fmtDate(v, 'd MMMM', d.locale, capitalize: false);
    final start = day(opp['event_start_date']), end = day(opp['event_end_date']), deadline = day(opp['deadline']);
    final when = type == 'recrutare'
        ? (deadline == null ? null : d.t('$c.applyBy', {'date': deadline}))
        : start != null && end != null && start != end ? d.t('$c.programRuns', {'start': start, 'end': end})
        : start ?? (deadline == null ? null : d.t('$c.applyBy', {'date': deadline}));
    final price = num.tryParse(str(opp['price'])) ?? 0;
    final label = d.t('$c.${type == 'recrutare' ? 'typeRecruitment' : type == 'petrecere' ? 'typeParty' : 'typeEvent'}');
    final meta = PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF64748B), height: 16 / 12);
    final org = str(opp['orgName'], str(opp['org_name']));
    return PaPressable(
      onTap: () => context.push('/oportunitati/${opp['slug'] ?? opp['id']}'),
      scale: .99,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: _cityUiCard,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AspectRatio(aspectRatio: 16 / 9, child: Stack(fit: StackFit.expand, children: [
            banner.isNotEmpty
                ? Image.network(mediaUrl(banner), fit: BoxFit.cover, errorBuilder: (_, _, _) => CategoryBanner(type: type))
                : CategoryBanner(type: type),
            Positioned(left: 12, top: 12, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(999),
                  boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
              child: Text(label, style: PaType.text(11, weight: FontWeight.w700, color: const Color(0xFF334155), height: 16.5 / 11)),
            )),
          ])),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(opp['title']), style: PaType.disp(18, height: 1.375, weight: FontWeight.w700, color: const Color(0xFF0F172A))),
              if (org.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(org, style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF475569), height: 20 / 14)),
              ],
              const SizedBox(height: 16),
              Wrap(spacing: 12, runSpacing: 4, children: [
                if (when != null) Text(when, style: meta),
                if (str(opp['location']).isNotEmpty) Text(str(opp['location']), style: meta, overflow: TextOverflow.ellipsis),
                if (type != 'recrutare') Text(price > 0 ? '$price RON' : d.t('$c.free'), style: meta.copyWith(color: const Color(0xFF047857))),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// `.pfchip`: a b50 pill with the filter and a white round x.
class _FilterChip extends StatelessWidget {
  const _FilterChip(this.label, this.onRemove);
  final String label;
  final VoidCallback onRemove;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onRemove,
        child: Container(
          height: 36,
          padding: const EdgeInsets.only(left: 14, right: 8),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.b800, height: 1.5)),
            const SizedBox(width: 8),
            Container(width: 22, height: 22, alignment: Alignment.center, decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                child: Text('×', style: PaType.text(15, weight: FontWeight.w600, color: Pa.b800, height: 1))),
          ]),
        ),
      );
}


/// `.ui-card` in the app theme: white, 1px slate-200, radius 20, a hairline plus a soft lift.
final _oppUiCard = BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0)), boxShadow: const [
  BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
  BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
]);

/// Rule 4 + 7 expandable row for public opportunity Agenda & FAQ sections.
class _PublicAccordionRow extends StatefulWidget {
  const _PublicAccordionRow({required this.title, required this.body, required this.divided});
  final String title, body;
  final bool divided;
  @override
  State<_PublicAccordionRow> createState() => _PublicAccordionRowState();
}

class _PublicAccordionRowState extends State<_PublicAccordionRow> {
  bool _open = false;
  @override
  Widget build(BuildContext context) => Container(
        decoration: widget.divided ? const BoxDecoration(border: Border(top: BorderSide(color: Pa.line))) : null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaPressable(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
              child: Row(children: [
                Expanded(child: Text(widget.title, style: PaType.text(15.5, weight: FontWeight.w600, color: Pa.ink))),
                const SizedBox(width: 12),
                MorphChevron(open: _open, child: const PaIcon('down', size: 18, color: Pa.b700)),
              ]),
            ),
          ),
          ExpandableSection(
            open: _open,
            alignment: Alignment.topLeft,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
              child: Text(widget.body, style: PaType.text(15, color: Pa.muted, height: 1.55)),
            ),
          ),
        ]),
      );
}
