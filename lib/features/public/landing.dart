import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/widgets.dart';
import '../student/event_card.dart' show opportunityTypeLabel;
import '../student/student_common.dart' show LoadError;
import 'events.dart';
import 'landing_motion.dart';
import 'site_page.dart';

/// Site landing: the same dictionary, scroll-driven hero & stories, public feed and section order as React.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});
  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

/// `.ui-collapse`: the answer keeps its content while the card grows or shrinks (.3s).
/// `.split` of the roles on a phone: the two halves full width, one right under the other, with the soft
/// shadow the web casts above them.
class _Split extends StatelessWidget {
  const _Split({required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
    final width = MediaQuery.sizeOf(context).width;
    final extra = (width - box.maxWidth) / 2;
    final column = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final child in children) DecoratedBox(decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x1F102878), blurRadius: 22, offset: Offset(0, -12))]), child: child),
    ]);
    return width >= 1000 ? PublicGrid(children: children) : LandingBleed(extra: extra, child: column);
  });
}

class _Collapse extends StatelessWidget {
  const _Collapse({required this.open, required this.child});
  final bool open;
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: open ? 1 : 0),
    duration: Motion.of(context, const Duration(milliseconds: 320)),
    curve: Motion.curve,
    builder: (_, t, child) => t == 0
        ? const SizedBox(width: double.infinity)
        : t == 1
            ? child!
            : ClipRect(child: Align(alignment: Alignment.topCenter, heightFactor: t, child: child)),
    child: SizedBox(width: double.infinity, child: child),
  );
}

/// Isolated FAQ accordion state so toggling an answer only rebuilds the FAQ list, not the entire LandingScreen.
class _LandingFaqList extends StatefulWidget {
  const _LandingFaqList({required this.items});
  final List<Map<String, dynamic>> items;

  @override
  State<_LandingFaqList> createState() => _LandingFaqListState();
}

class _LandingFaqListState extends State<_LandingFaqList> {
  int? _open = 0;

  @override
  Widget build(BuildContext context) {
    final fast = Motion.of(context, Motion.fast);
    final base = Motion.of(context, Motion.base);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in widget.items.indexed)
          RepaintBoundary(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AnimatedContainer(
                duration: fast,
                curve: Motion.curve,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: _open == i ? Pa.b200 : Colors.transparent,
                    width: 2,
                  ),
                  boxShadow: Pa.shadow,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PaPressable(
                      onTap: () => setState(() => _open = _open == i ? null : i),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 18, 18, 18),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                str(item['question']),
                                style: PaType.disp(19, height: 1.15, color: const Color(0xFF0B1630)),
                              ),
                            ),
                            const SizedBox(width: 14),
                            AnimatedContainer(
                              duration: fast,
                              curve: Motion.curve,
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: _open == i ? Pa.b600 : Pa.b50,
                              ),
                              child: Center(
                                // .pm: the plus turns 45deg into a cross
                                child: AnimatedRotation(
                                  turns: _open == i ? .125 : 0,
                                  duration: base,
                                  curve: Motion.curve,
                                  child: Icon(Icons.add_rounded, size: 20, color: _open == i ? Colors.white : Pa.b700),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    _Collapse(
                      open: _open == i,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
                        child: Text(
                          str(item['answer']),
                          style: PaType.text(15.5, height: 1.65, color: Pa.muted),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LandingScreenState extends ConsumerState<LandingScreen> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String l(String key) => d.t('landing.$key');
    final feedKey = key('/api/opportunities', {
      'upcoming': true,
      'sort': 'soonest',
      'limit': 5,
    });
    final feed = ref.watch(swr(feedKey));
    final events = publicEvents(feed.value);
    final partnerKey = key('/api/public/partners');
    final partners = asList(
      asMap(ref.watch(swr(partnerKey)).value)['partners'],
    );
    Widget heading(String title, String lead) => PaperReveal(
      scroll: _scroll,
      child: Padding(
        padding: const EdgeInsets.only(top: 64, bottom: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: PaType.disp(34, height: 1.05)),
            const SizedBox(height: 16),
            Text(lead, style: PaType.text(17, height: 1.6, color: Pa.muted)),
          ],
        ),
      ),
    );
    const studentIcons = [
      ('<circle cx="11" cy="11" r="7"/><path d="M20 20l-3.5-3.5"/>', 'blue'),
      ('<path d="M5 12.5l4.5 4.5L19 7.5"/>', 'ok'),
      ('<path d="M10 13a5 5 0 0 0 7.07 0l2.83-2.83a5 5 0 0 0-7.07-7.07L11 4.93"/><path d="M14 11a5 5 0 0 0-7.07 0L4.1 13.83a5 5 0 0 0 7.07 7.07L13 19.07"/>', 'blue'),
      ('<circle cx="12" cy="12" r="8"/><path d="M12 8v8M9.5 10.5c0-1 1-1.5 2.5-1.5s2.5.6 2.5 1.5-1 1.5-2.5 1.5-2.5.6-2.5 1.5 1 1.5 2.5 1.5 2.5-.6 2.5-1.5"/>', 'cr'),
    ];
    const orgIcons = [
      ('<circle cx="9" cy="8" r="3.5"/><path d="M3 19a6 6 0 0 1 12 0"/><circle cx="17" cy="9" r="2.5"/><path d="M16 19a5 5 0 0 1 5-4"/>', 'glass'),
      ('<path d="M3 11v2a1 1 0 0 0 1 1h2l5 4V6L6 10H4a1 1 0 0 0-1 1z"/><path d="M15 9a4 4 0 0 1 0 6M18 7a7 7 0 0 1 0 10"/>', 'glass'),
      ('<path d="M5 12.5l4.5 4.5L19 7.5"/>', 'okDark'),
    ];
    const facIcons = [
      '<path d="M3 11v2a1 1 0 0 0 1 1h2l5 4V6L6 10H4a1 1 0 0 0-1 1z"/><path d="M15 9a4 4 0 0 1 0 6M18 7a7 7 0 0 1 0 10"/>',
      '<path d="M2 10l10-5 10 5-10 5-10-5z"/><path d="M6 12v5c0 1.5 2.7 3 6 3s6-1.5 6-3v-5"/>',
      '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
    ];
    Widget roleRow(Map<String, dynamic> row, String svgPath, String tone, {bool onDark = false}) {
      final (Color bg, Color fg) = switch (tone) {
        'ok' => (const Color(0xFFD1FAE5), const Color(0xFF047857)),
        'cr' => (const Color(0xFFFFF7E6), const Color(0xFF92400E)),
        'glass' => (Colors.white.withValues(alpha: .16), Colors.white),
        'okDark' => (const Color(0xFF10B981), Colors.white),
        _ => (Pa.b50, Pa.b700),
      };
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(13)),
              child: Center(child: paperIcon(svgPath, size: 20, color: fg)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    str(row['title']),
                    style: PaType.text(16, weight: FontWeight.w700, color: onDark ? Colors.white : const Color(0xFF0B1630)),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    str(row['text']),
                    style: PaType.text(14.5, height: 1.5, color: onDark ? const Color(0xFFDBE7FF) : Pa.muted),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return PublicPage(
      scrollController: _scroll,
      ribbon: true,
      ribbonOnPhones: true,
      top: 24,
      header: LandingHero(
        scroll: _scroll,
        d: d,
        onEvents: () => context.push('/evenimente'),
        onRegister: () => context.push('/register'),
      ),
      children: [
        // Act IV: blue band with rolling diagonal stripes + auto-rotating event fan
        LandingStripedBand(
          scroll: _scroll,
          bleed: 20,
          padding: const EdgeInsets.fromLTRB(20, 62, 20, 66),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PaperReveal(
                scroll: _scroll,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(l('events.title'), style: PaType.disp(36, height: .98, color: Colors.white)),
                    const SizedBox(height: 14),
                    Text(l('events.lead'), style: PaType.text(16, height: 1.6, color: const Color(0xFFDBE7FF))),
                    const SizedBox(height: 28),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Magnetic(
                        child: PaPressable(
                          onTap: () => context.push('/evenimente'),
                          child: Container(
                            height: 48,
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: const [BoxShadow(color: Color(0x55081446), blurRadius: 24, spreadRadius: -10, offset: Offset(0, 12))],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(l('events.rows.seeAll'), style: PaType.text(15, weight: FontWeight.w600, color: Pa.b700)),
                                const SizedBox(width: 8),
                                paperIcon('<path d="M5 12h14M13 6l6 6-6 6"/>', size: 17, color: Pa.b700),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              if (!feed.hasValue && !feed.hasError)
                const PaSkeleton(height: 240)
              else if (feed.hasError && !feed.hasValue)
                LoadError(
                  message: d.t('common.loadFailed'),
                  onRetry: () => revalidate(ref, feedKey),
                )
              else if (events.isNotEmpty)
                LandingEventFan(cards: [for (final e in events) _fanEvent(context, d, asMap(e))])
              else
                LandingEventFan(
                  cards: [
                    for (final (index, mock) in asList(d.node('landing.events.mock')).indexed)
                      LandingFanCard(
                        title: str(mock['title']),
                        subtitle: [str(mock['org']), str(mock['location'])].where((v) => v.isNotEmpty).join(' · '),
                        date: str(mock['date']),
                        spots: str(mock['spots']),
                        category: '${str(mock['category'])} · ${l('events.exampleTag')}',
                        tone: index % 5,
                        onTap: () => context.push('/evenimente'),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 40),
        LandingHowMotion(scroll: _scroll, d: d),
        // Act III: Split Roles (Student paper half + Organization deep blue gradient half)
        heading(l('roles.title'), l('roles.lead')),
        _Split(
          children: [
            PaperReveal(
              scroll: _scroll,
              dx: -.06,
              dy: 0,
              from: .3,
              child: ClipRRect(
                borderRadius: BorderRadius.zero,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.zero,
                    boxShadow: Pa.shadow,
                  ),
                  child: Stack(
                    children: [
                      // Decorative concentric pale-blue circles top-right (.half.stu .deco)
                      Positioned(
                        right: -70,
                        top: -70,
                        child: IgnorePointer(
                          child: SizedBox(
                            width: 220,
                            height: 220,
                            child: CustomPaint(painter: const _RoleDecoPainter(dark: false)),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 48, 24, 56),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(l('roles.studentsTitle'), style: PaType.disp(34, height: .96, color: const Color(0xFF0B1630))),
                            const SizedBox(height: 12),
                            Text(l('roles.studentsLead'), style: PaType.text(16, height: 1.55, color: Pa.muted)),
                            for (final (idx, row) in asList(d.node('landing.roles.students')).indexed)
                              roleRow(row, studentIcons[idx % studentIcons.length].$1, studentIcons[idx % studentIcons.length].$2),
                            const SizedBox(height: 18),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle)),
                                const SizedBox(width: 8),
                                Expanded(child: Text(l('roles.studentsNote'), style: PaType.text(13.5, color: const Color(0xFF5B6A8A)))),
                              ],
                            ),
                            const SizedBox(height: 24),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Magnetic(child: PaButton(
                                l('roles.studentsCta'),
                                onTap: () => context.push('/register'),
                              )),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            PaperReveal(
              scroll: _scroll,
              dx: .06,
              dy: 0,
              from: .3,
              child: ClipRRect(
                borderRadius: BorderRadius.zero,
                child: Spotlight(borderRadius: BorderRadius.zero, color: const Color(0x3DFFFFFF), child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.zero,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF2563EB), Color(0xFF1D4ED8), Color(0xFF1E40AF)],
                      stops: [0, .7, 1],
                    ),
                    boxShadow: Pa.shadow,
                  ),
                  child: Stack(
                    children: [
                      // Decorative glowing blue circles bottom-right (.half.org .deco)
                      Positioned(
                        right: -90,
                        bottom: -100,
                        child: IgnorePointer(
                          child: SizedBox(
                            width: 280,
                            height: 280,
                            child: CustomPaint(painter: const _RoleDecoPainter(dark: true)),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(24, 48, 24, 56),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(l('roles.orgsTitle'), style: PaType.disp(34, height: .96, color: Colors.white)),
                            const SizedBox(height: 12),
                            Text(l('orgs.lead'), style: PaType.text(16, height: 1.55, color: const Color(0xFFDBE7FF))),
                            for (final (idx, row) in asList(d.node('landing.orgs.benefits')).take(3).indexed)
                              roleRow(row, orgIcons[idx % orgIcons.length].$1, orgIcons[idx % orgIcons.length].$2, onDark: true),
                            const SizedBox(height: 22),
                            // 3-column mock stats box (.stats)
                            Row(
                              children: [
                                for (final (idx, row) in asList(d.node('landing.orgs.mock.rows')).indexed) ...[
                                  if (idx > 0) const SizedBox(width: 8),
                                  Expanded(
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: .11),
                                        borderRadius: BorderRadius.circular(16),
                                        border: Border.all(color: Colors.white.withValues(alpha: .22)),
                                      ),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          AnimatedNumberText(
                                            str(row['value']),
                                            style: PaType.disp(
                                              24,
                                              height: 1,
                                              color: idx == asList(d.node('landing.orgs.mock.rows')).length - 1
                                                  ? const Color(0xFF6EE7B7)
                                                  : Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            str(row['label']),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: PaType.text(12, color: const Color(0xFFDBE7FF), height: 1.25),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 24),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Magnetic(child: PaButton(
                                l('orgs.ctaPrimary'),
                                kind: PaBtnKind.white,
                                onTap: () => context.push('/register'),
                              )),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )),
              ),
            ),
          ],
        ),
        // Act V: Faculties — rounded white .fac-panel with 3 pale-blue icon tiles + 4-layer parallax university
        const SizedBox(height: 64),
        RepaintBoundary(
          child: PaperRevealProgress(
            scroll: _scroll,
            builder: (context, rv) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Opacity(
                opacity: .3 + .7 * rv,
                child: FractionalTranslation(
                  translation: Offset(-.08 * (1 - rv), 0),
                  child: RepaintBoundary(
                    child: Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: const Color(0x333F80F6)),
                        boxShadow: [
                          ...Pa.shadow,
                          const BoxShadow(
                            color: Color(0x663F80F6),
                            blurRadius: 56,
                            spreadRadius: -20,
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l('faculties.title'), style: PaType.disp(36, height: .96, color: const Color(0xFF0B1630))),
                          const SizedBox(height: 14),
                          Text(l('faculties.lead'), style: PaType.text(16.5, height: 1.6, color: Pa.muted)),
                          const SizedBox(height: 22),
                          for (final (idx, row) in asList(d.node('landing.faculties.items')).indexed) ...[
                            if (idx > 0) const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF7FAFF),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: const Color(0xFFE3EDFF)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(10)),
                                    child: Center(child: paperIcon(facIcons[idx % facIcons.length], size: 18, color: Pa.b700)),
                                  ),
                                  const SizedBox(height: 10),
                                  Text(str(row['title']), style: PaType.text(16, weight: FontWeight.w700, color: const Color(0xFF0B1630))),
                                  const SizedBox(height: 4),
                                  Text(str(row['text']), style: PaType.text(14, height: 1.45, color: Pa.muted)),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 22),
                          Magnetic(
                            child: PaButton(
                              l('faculties.cta'),
                              onTap: () => context.push('/contact'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Align(
                alignment: Alignment.centerRight,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: LandingFacultyMotion(progress: rv),
                ),
              ),
            ]),
          ),
        ),
        // Partners Racetrack (PartnersStrip.tsx 1:1)
        if (partners.isNotEmpty) ...[
          RevealOnce(scroll: _scroll, child: Padding(
            padding: const EdgeInsets.only(top: 64, bottom: 28),
            child: Column(children: [
              Text(l('partners.title'), textAlign: TextAlign.center, style: PaType.disp(34, height: 1.05)),
              const SizedBox(height: 16),
              Text(l('partners.lead'), textAlign: TextAlign.center, style: PaType.text(16, height: 1.6, color: Pa.muted)),
            ]),
          )),
          LandingPartnerMotion(
            scroll: _scroll,
            items: partners,
            orgLabel: l('partners.organizationLabel'),
            partnerLabel: l('partners.partnerLabel'),
          ),
          const SizedBox(height: 20),
          RevealOnce(
            scroll: _scroll,
            delay: const Duration(milliseconds: 120),
            dy: 14,
            child: Center(
              child: PaPressable(
                onTap: () => context.push('/parteneri'),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Text(
                    '${l('partners.seeAll')} →',
                    style: PaType.text(15.5, weight: FontWeight.w600, color: Pa.b700).copyWith(
                      decoration: TextDecoration.underline,
                      decorationThickness: 2,
                      decorationColor: Pa.b200,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
        // Act VI: FAQ (.qa cards with 2px open blue ring + 45deg rotating + button)
        heading(l('faq.title'), l('faq.lead')),
        _LandingFaqList(items: asList(d.node('stats.cards'))),
        // Act VII: Final CTA with blue accent word + 3-layer parallax wave tide
        PaperReveal(
          scroll: _scroll,
          child: Padding(
            padding: const EdgeInsets.only(top: 68, bottom: 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: PaType.disp(46, height: .9, color: const Color(0xFF0B1630)),
                    children: [
                      TextSpan(text: '${l('cta.titleLead')} '),
                      TextSpan(text: l('cta.titleAccent'), style: const TextStyle(color: Pa.b600)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  l('cta.text').isNotEmpty ? l('cta.text') : l('cta.lead'),
                  style: PaType.text(17, height: 1.55, color: Pa.muted),
                ),
                const SizedBox(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    Magnetic(child: PaButton(
                      l('cta.primary'),
                      onTap: () => context.push('/register'),
                    )),
                    PaButton(
                      l('cta.secondary'),
                      kind: PaBtnKind.white,
                      onTap: () => context.push('/evenimente'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// Act I (HeroScene.tsx + TunnelCanvas.tsx + paper.css):
/// Pinned for 3.1 screens. Scrolling (--a) flies through the 9 paper tunnel sheets while the 3 students
/// walk in and the floating proof stickers + hero copy clear away; then (--b) light blooms into the
/// glowing bulb and red REC viewfinder corners close in; last (--c) the light rays, blue link-lines,
/// 4 orbit chips and "CVISOR e vizorul tău." rise into place.
class LandingHero extends StatefulWidget {
  const LandingHero({
    super.key,
    required this.scroll,
    required this.d,
    required this.onEvents,
    required this.onRegister,
  });
  final ScrollController scroll;
  final Dict d;
  final VoidCallback onEvents, onRegister;

  @override
  State<LandingHero> createState() => _LandingHeroState();
}

class _LandingHeroState extends State<LandingHero>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const _paper = [
    BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
  ];
  static final Widget _bulbAsset = RepaintBoundary(
    child: Image.asset(
      'assets/images/logo-bulb.png',
      cacheWidth: 180,
      fit: BoxFit.contain,
    ),
  );

  // Cached parsed tunnel paths + circles (single CustomPainter, zero offscreen saveLayers).
  List<_TunnelSheet> _sheets = _TunnelSheet.cached ?? const [];
  /// landing-crew.svg cut in four: the lip, then each student.
  List<Widget> _crew = const [];

  Future<void> _loadAssets() async {
    final sheetsFuture = _TunnelSheet.loadAll();
    final crewFuture = rootBundle.loadString('assets/images/landing-crew.svg');
    final sheets = await sheetsFuture;
    final svg = await crewFuture;
    if (!mounted) return;
    final head = svg.substring(0, svg.indexOf('>') + 1);
    final starts = [for (final m in RegExp('<g transform=').allMatches(svg)) m.start];
    final cuts = [head.length, ...starts, svg.lastIndexOf('</svg>')];
    setState(() {
      _sheets = sheets;
      _crew = [
        for (var i = 0; i + 1 < cuts.length; i++)
          RepaintBoundary(child: SvgPicture.string('$head${svg.substring(cuts[i], cuts[i + 1])}</svg>', fit: BoxFit.cover)),
      ];
    });
  }

  // Continuous ambient clock (never wraps, so 10s/12s/6.4s/4.5s/1.2s cycles never snap).
  final ValueNotifier<double> _clock = ValueNotifier<double>(0.0);
  late final Ticker _ticker;
  double _baseSec = 0.0;
  Duration? _startAt;
  bool _resumed = true;

  void _onTick(Duration elapsed) {
    _startAt ??= elapsed;
    _clock.value = _baseSec + (elapsed - _startAt!).inMicroseconds / 1e6;
  }

  void _syncAmbient() {
    if (!mounted) return;
    final vh = MediaQuery.sizeOf(context).height;
    final off = widget.scroll.hasClients ? widget.scroll.offset : 0.0;
    final onScreen = off < vh * 3.15;
    final run = _resumed && onScreen && !reducedMotion(context) && TickerMode.valuesOf(context).enabled;
    if (run && !_ticker.isActive) {
      _startAt = null;
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _baseSec = _clock.value;
      _ticker.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    _loadAssets();
    WidgetsBinding.instance.addObserver(this);
    widget.scroll.addListener(_syncAmbient);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncAmbient());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _resumed = state == AppLifecycleState.resumed;
    _syncAmbient();
  }

  @override
  void didUpdateWidget(LandingHero old) {
    super.didUpdateWidget(old);
    if (old.scroll != widget.scroll) {
      old.scroll.removeListener(_syncAmbient);
      widget.scroll.addListener(_syncAmbient);
    }
  }

  @override
  void dispose() {
    widget.scroll.removeListener(_syncAmbient);
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final w = size.width, vh = size.height;
    final reduced = reducedMotion(context);

    // Pre-build static hero pieces once per layout/dict inside RepaintBoundaries so neither
    // ambient _clock ticks nor scroll frames re-rasterize them or re-run TextPainter.
    final proofCard = RepaintBoundary(child: _HeroProofCard(d: widget.d));
    final cvChip = RepaintBoundary(child: _HeroCvChip(d: widget.d));
    final openingCopy = RepaintBoundary(
      child: _HeroOpeningCopy(
        d: widget.d,
        w: w,
        onEvents: widget.onEvents,
        onRegister: widget.onRegister,
      ),
    );
    final whoBlock = RepaintBoundary(child: _HeroWhoBlock(d: widget.d));

    if (reduced) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: vh,
            child: _frame(
              context,
              w,
              vh,
              0.0,
              proofCard: proofCard,
              cvChip: cvChip,
              openingCopy: openingCopy,
              whoBlock: whoBlock,
              bulbAsset: _bulbAsset,
              reduced: true,
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
            child: whoBlock,
          ),
        ],
      );
    }

    const screens = 3.1;
    final totalHeight = vh * screens;
    final travel = vh * (screens - 1);
    final stage = ClipRect(
      child: PaperEased(
        scroll: widget.scroll,
        target: (_) {
          final at = widget.scroll.hasClients ? widget.scroll.offset : 0.0;
          return ((at / travel).clamp(0.0, 1.0), at > totalHeight);
        },
        builder: (context, p) => _frame(
          context,
          w,
          vh,
          p,
          proofCard: proofCard,
          cvChip: cvChip,
          openingCopy: openingCopy,
          whoBlock: whoBlock,
          bulbAsset: _bulbAsset,
          reduced: false,
        ),
      ),
    );
    return SizedBox(
      height: totalHeight,
      child: AnimatedBuilder(
        animation: widget.scroll,
        child: stage,
        builder: (context, child) {
          final rawOffset = widget.scroll.hasClients ? widget.scroll.offset : 0.0;
          final offset = rawOffset.clamp(0.0, travel).toDouble();
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: offset,
                left: 0,
                right: 0,
                height: vh,
                child: child!,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _frame(
    BuildContext context,
    double w,
    double vh,
    double p, {
    required Widget proofCard,
    required Widget cvChip,
    required Widget openingCopy,
    required Widget whoBlock,
    required Widget bulbAsset,
    required bool reduced,
  }) {
    final d = widget.d;
    String h(String k) => d.t('landing.hero.$k');
    final a = phase(p, 0, .42);
    final b = phase(p, .18, .58);
    final c = phase(p, .50, .92);
    final hud = phase(b, .35, .75);

    const ink = Color(0xFF0B1630);
    final artW = vh * .928;
    final artH = vh * .58;
    final artLeft = math.max(w / 2 - artW * .75, w - artW);
    final artTop = vh * .07;
    final artFit = math.max(artW / 1440, artH / 900);

    // Phone portal geometry (paper.css @media max-width:900px)
    final u = math.min(w * 0.0014, vh * 0.00065);
    final cx = math.max(w * 0.5, w - artW * 0.25);
    final cy = vh * 0.26;
    final shx = math.min(0.0, artW * 0.25 - w * 0.5);
    final shy = u * 80.0;
    final portalX = cx + b * shx;
    final portalY = cy + b * shy;
    final bulbWrapW = u * 820.0;
    final bulbWrapH = bulbWrapW * (560.0 / 880.0);
    final bulbOpacity = ((b - .3) * 2.6).clamp(0.0, 1.0);
    final glowOpacity = ((b - .25) * 1.8).clamp(0.0, 1.0);
    final copyOpacity = (1.0 - a * 2.4).clamp(0.0, 1.0);
    final stickerOpacity = (1.0 - a * 2.6).clamp(0.0, 1.0);
    final crewOpacity = (1.0 - ((a - .35) * 2.4).clamp(0.0, 1.0)).clamp(0.0, 1.0);
    final whoOpacity = (c * 2.2 - .2).clamp(0.0, 1.0);

    final orbitLabels = (d.node('landing.hero.orbit') as List?)?.map((e) => '$e').toList() ?? const <String>[];
    Widget synChip(int idx, String label, double fracX, double fracY, {bool cta = false}) {
      final t = (c * 3.0 - idx * 0.5 - 0.4).clamp(0.0, 1.0);
      if (t <= 0.01) return const SizedBox.shrink();
      final chip = RepaintBoundary(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: cta ? Pa.b600 : Colors.white,
            borderRadius: BorderRadius.circular(999),
            boxShadow: cta
                ? const [BoxShadow(color: Color(0xBF2563EB), blurRadius: 22, spreadRadius: -8, offset: Offset(0, 10))]
                : _paper,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: cta ? Colors.white : Pa.b600, shape: BoxShape.circle),
              ),
              const SizedBox(width: 7),
              Text(
                label,
                style: PaType.text(12.5, weight: FontWeight.w600, color: cta ? Colors.white : ink, height: 1.1),
              ),
              if (cta) ...[
                const SizedBox(width: 6),
                paperIcon('<path d="M5 12h14M13 6l6 6-6 6"/>', size: 14, stroke: 2.4, color: Colors.white),
              ],
            ],
          ),
        ),
      );
      return Positioned(
        left: bulbWrapW * fracX,
        top: bulbWrapH * fracY,
        child: FractionalTranslation(
          translation: const Offset(-0.5, -0.5),
          child: Opacity(
            opacity: t,
            child: Transform.scale(
              scale: 0.8 + 0.2 * t,
              child: cta && p > 0.62 ? PaPressable(onTap: widget.onEvents, child: chip) : IgnorePointer(child: chip),
            ),
          ),
        ),
      );
    }

    final topInset = MediaQuery.paddingOf(context).top;

    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        // Base white paper frame
        const Positioned.fill(child: ColoredBox(color: Colors.white)),

        // 1. Animated 9-sheet Paper Tunnel (single CustomPainter, zero offscreen saveLayers) + 3 Students
        if (glowOpacity < 0.99)
          Positioned(
            left: artLeft,
            top: artTop,
            width: artW,
            height: artH,
            child: ClipRect(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      painter: _TunnelPainter(sheets: _sheets, a: a),
                    ),
                  ),
                  // .lip sinks 260 art units while the sheets fly past.
                  if (_crew.isNotEmpty)
                    Transform.translate(offset: Offset(0, a * 260 * artFit), child: _crew.first),
                  if (crewOpacity > 0.01 && _crew.length > 1)
                    Opacity(
                      opacity: crewOpacity,
                      child: Transform.scale(
                        scale: 1.0 - a * 0.72,
                        alignment: const Alignment(0.5, -0.111),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            // pt-breathe 3.2s alternate, the second and third student 1.1s and 2s ahead.
                            // Only these 3 cached student layers listen to _clock.
                            for (final (i, person) in _crew.skip(1).indexed)
                              reduced
                                  ? person
                                  : ValueListenableBuilder<double>(
                                      valueListenable: _clock,
                                      child: person,
                                      builder: (_, sec, child) => Transform.translate(
                                        offset: Offset(
                                          0,
                                          -1.5 * artFit * (1 - math.cos((sec + const [0.0, 1.1, 2.0][i % 3]) * math.pi / 3.2)),
                                        ),
                                        child: child,
                                      ),
                                    ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

        // 2. Rising Light Glow (--b)
        if (glowOpacity > 0.01)
          Positioned.fill(
            child: IgnorePointer(
              child: Opacity(
                opacity: glowOpacity,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment((cx / w) * 2 - 1, (cy / vh) * 2 - 1),
                      radius: 1.1,
                      colors: const [Color(0xF7FFFFFF), Color(0xF2EEF4FF), Color(0xEBDCF8EC)],
                      stops: const [0.0, 0.55, 1.0],
                    ),
                  ),
                ),
              ),
            ),
          ),

        // 3. Rising Bulb Portal + Breathing Halo + Curved Link Lines + Light Rays + 4 Orbit Chips (--b, --c)
        if (bulbOpacity > 0.01)
          Positioned(
            left: portalX - bulbWrapW / 2,
            top: portalY - bulbWrapH / 2 + (1 - b) * bulbWrapH * 0.08,
            width: bulbWrapW,
            height: bulbWrapH,
            child: Opacity(
              opacity: bulbOpacity,
              child: Transform.scale(
                scale: 0.6 + b * 0.4,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // Breathing halo driven directly by _clock via repaint listenable (zero widget rebuilds)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _PortalHaloPainter(clock: _clock, c: c, reduced: reduced),
                          ),
                        ),
                      ),
                    ),
                    // Scroll-only curved blue link-lines & 5 light rays (never repainted by _clock)
                    if (c > 0.01)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              painter: _PortalLinesPainter(c: c),
                            ),
                          ),
                        ),
                      ),
                    // Rotating glowing bulb (downsampled via cacheWidth: 180)
                    Positioned(
                      left: bulbWrapW * 0.5 - (u * 132) / 2,
                      top: bulbWrapH * 0.38 - (u * 132 * 1.575) / 2,
                      width: u * 132,
                      height: u * 132 * 1.575,
                      child: IgnorePointer(
                        child: Transform.rotate(
                          angle: (1 - b) * -8 * math.pi / 180,
                          child: bulbAsset,
                        ),
                      ),
                    ),
                    if (orbitLabels.isNotEmpty) synChip(0, orbitLabels[0], w <= 640 ? 0.21 : 0.09, w <= 640 ? 0.12 : 0.22),
                    if (orbitLabels.length > 1) synChip(1, orbitLabels[1], w <= 640 ? 0.78 : 0.91, w <= 640 ? 0.16 : 0.28),
                    if (orbitLabels.length > 2) synChip(2, orbitLabels[2], w <= 640 ? 0.78 : 0.88, w <= 640 ? 0.86 : 0.74),
                    synChip(3, h('eventsChip'), w <= 640 ? 0.25 : 0.13, w <= 640 ? 0.90 : 0.79, cta: true),
                  ],
                ),
              ),
            ),
          ),

        // 4. Floating .proof-card sticker (only its vertical bob listens to _clock; interior is cached)
        if (stickerOpacity > 0.01)
          Positioned(
            left: 14,
            top: vh * .11 - 1.8,
            child: IgnorePointer(
              child: Opacity(
                opacity: stickerOpacity,
                child: Transform.translate(
                  offset: Offset(-a * 260, -a * 80),
                  child: Transform.rotate(
                    angle: (-3 - a * 12) * math.pi / 180,
                    child: reduced
                        ? proofCard
                        : ValueListenableBuilder<double>(
                            valueListenable: _clock,
                            child: proofCard,
                            builder: (_, sec, child) => Transform.translate(
                              offset: Offset(0, -5.0 * (1 - math.cos(sec * math.pi / 5.0))),
                              child: child,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),

        // 5. Floating .cv-chip sticker (only its vertical bob listens to _clock; interior is cached)
        if (stickerOpacity > 0.01)
          Positioned(
            right: 14,
            top: vh * .5,
            child: IgnorePointer(
              child: Opacity(
                opacity: stickerOpacity,
                child: Transform.translate(
                  offset: Offset(a * 240, a * 120),
                  child: Transform.rotate(
                    angle: (4 + a * 14) * math.pi / 180,
                    child: reduced
                        ? cvChip
                        : ValueListenableBuilder<double>(
                            valueListenable: _clock,
                            child: cvChip,
                            builder: (_, sec, child) => Transform.translate(
                              offset: Offset(0, -5.0 * (1 - math.cos((sec + 2.0) * math.pi / 6.0))),
                              child: child,
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ),

        // 6. Opening Hero Copy ("Dovada ta." + CTA row — static RepaintBoundary, never touched by _clock)
        if (copyOpacity > 0.01)
          Positioned(
            left: 24,
            right: 24,
            bottom: 28,
            child: IgnorePointer(
              ignoring: p > 0.2,
              child: Opacity(
                opacity: copyOpacity,
                child: Transform.translate(
                  offset: Offset(0, a * 60),
                  child: openingCopy,
                ),
              ),
            ),
          ),

        // 7. .who ("CVISOR e vizorul tău.", rises in at bottom on --c)
        if (whoOpacity > 0.01)
          Positioned(
            left: 24,
            right: 24,
            bottom: 64,
            child: IgnorePointer(
              child: Opacity(
                opacity: whoOpacity,
                child: Transform.translate(
                  offset: Offset(0, (1 - c) * 60),
                  child: whoBlock,
                ),
              ),
            ),
          ),

        // 8. Red REC Viewfinder HUD (4 closing red corners + canvas-only blinking REC dot + tagline, --b)
        if (hud > 0.01)
          Positioned(
            left: 14,
            right: 14,
            top: topInset + 72,
            bottom: 18,
            child: IgnorePointer(
              child: Opacity(
                opacity: hud,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: RepaintBoundary(
                        child: CustomPaint(painter: _HeroHudPainter(hud)),
                      ),
                    ),
                    Positioned(
                      left: 44,
                      top: 6,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          RepaintBoundary(
                            child: CustomPaint(
                              size: const Size(9, 9),
                              painter: _RecDotPainter(clock: _clock, reduced: reduced),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            h('hudRec').toUpperCase(),
                            style: PaType.monoLabel(size: 12, color: const Color(0xFFEF4444)),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 44,
                      bottom: 2,
                      child: Text.rich(
                        TextSpan(
                          style: PaType.disp(18, height: 1.1, color: ink),
                          children: [
                            TextSpan(text: '${h('hudTagLead')} '),
                            TextSpan(text: h('hudTagAccent'), style: const TextStyle(color: Pa.b600)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Cached gradient title: computes the accent TextPainter bounding rect ONLY when text,
/// width, font size, or textScaler changes — never during ambient ticks or scroll frames.
class _HeroGradientTitle extends StatefulWidget {
  const _HeroGradientTitle({
    required this.lead,
    required this.accent,
    required this.tail,
    required this.style,
  });
  final String lead, accent, tail;
  final TextStyle style;

  @override
  State<_HeroGradientTitle> createState() => _HeroGradientTitleState();
}

class _HeroGradientTitleState extends State<_HeroGradientTitle> {
  Object? _cacheKey;
  Paint? _cachedPaint;

  Paint _paintFor(double maxWidth, TextScaler scaler) {
    final key = Object.hash(
      maxWidth.roundToDouble(),
      scaler,
      widget.lead,
      widget.accent,
      widget.tail,
      widget.style.fontSize,
    );
    if (_cacheKey == key && _cachedPaint != null) return _cachedPaint!;
    final tp = TextPainter(
      text: TextSpan(style: widget.style, text: '${widget.lead}${widget.accent}${widget.tail}'),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      textAlign: TextAlign.center,
      maxLines: 1,
    )..layout(minWidth: maxWidth, maxWidth: maxWidth);
    final boxes = tp.getBoxesForSelection(
      TextSelection(baseOffset: widget.lead.length, extentOffset: widget.lead.length + widget.accent.length),
    );
    final box = boxes.isEmpty
        ? Rect.fromLTWH(0, 0, maxWidth, tp.height)
        : Rect.fromLTRB(boxes.first.left, 0, boxes.last.right, tp.height);
    tp.dispose();
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        transform: CssGradientTransform(95),
        colors: [Pa.b600, Color(0xFF10B981)],
        stops: [.10, .95],
      ).createShader(box);
    _cacheKey = key;
    _cachedPaint = paint;
    return paint;
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.style;
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, cBox) {
        final paint = _paintFor(cBox.maxWidth, scaler);
        return SizedBox(
          width: cBox.maxWidth,
          child: Text.rich(
            TextSpan(
              style: title,
              children: [
                if (widget.lead.isNotEmpty) TextSpan(text: widget.lead),
                TextSpan(
                  text: widget.accent,
                  style: TextStyle(
                    inherit: false,
                    fontFamily: title.fontFamily,
                    fontSize: title.fontSize,
                    height: title.height,
                    fontWeight: title.fontWeight,
                    letterSpacing: title.letterSpacing,
                    fontVariations: title.fontVariations,
                    leadingDistribution: title.leadingDistribution,
                    textBaseline: TextBaseline.alphabetic,
                    foreground: paint,
                  ),
                ),
                TextSpan(text: widget.tail),
              ],
            ),
            textAlign: TextAlign.center,
            maxLines: 1,
            softWrap: false,
          ),
        );
      },
    );
  }
}

class _HeroOpeningCopy extends StatelessWidget {
  const _HeroOpeningCopy({
    required this.d,
    required this.w,
    required this.onEvents,
    required this.onRegister,
  });
  final Dict d;
  final double w;
  final VoidCallback onEvents, onRegister;

  static const _user = '<circle cx="12" cy="8.5" r="3.5"/><path d="M5.5 20c0-3.6 2.9-6.5 6.5-6.5s6.5 2.9 6.5 6.5"/>';
  static const _paper = [
    BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
  ];

  Widget _face(List<Color> colors, {bool first = false}) => Align(
    widthFactor: first ? 1 : .75,
    heightFactor: 1,
    alignment: Alignment.centerRight,
    child: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        gradient: LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          transform: const CssGradientTransform(140),
          colors: colors,
        ),
      ),
      child: Center(child: paperIcon(_user, size: 18, color: Colors.white)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    String h(String k) => d.t('landing.hero.$k');
    const ink = Color(0xFF0B1630), muted = Color(0xFF475673);
    final title = PaType.disp((w * .16).clamp(48, 72).toDouble(), height: .86, color: ink);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: _HeroGradientTitle(
            lead: h('titleLead'),
            accent: h('titleAccent'),
            tail: h('titleTail'),
            style: title,
          ),
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 430),
          child: CssText(h('lead'), textAlign: TextAlign.center, style: PaType.text(15, color: muted, height: 1.5)),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          runSpacing: 14,
          children: [
            Container(
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                boxShadow: [..._paper, const BoxShadow(color: Color(0xB3C4D9FF), spreadRadius: 1)],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _face(const [Pa.b400, Pa.b700], first: true),
                        _face(const [Color(0xFF6EE7B7), Color(0xFF059669)]),
                        _face(const [Color(0xFFFCD34D), Color(0xFFF59E0B)]),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Magnetic(
                      child: PaPressable(
                        onTap: onEvents,
                        child: Container(
                          height: 48,
                          padding: EdgeInsets.symmetric(horizontal: w < 360 ? 10 : 18),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: const LinearGradient(
                              begin: Alignment.centerLeft,
                              end: Alignment.centerRight,
                              transform: CssGradientTransform(100),
                              colors: [Color(0xFF2563EB), Color(0xFF3F80F6), Color(0xFF10B981)],
                              stops: [0, .55, 1],
                            ),
                            boxShadow: const [BoxShadow(color: Color(0xA62563EB), blurRadius: 30, spreadRadius: -12, offset: Offset(0, 14))],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(child: Text(h('ctaEvents'), textAlign: TextAlign.center, style: PaType.text(15, weight: FontWeight.w600, color: Colors.white, height: 1.2))),
                              SizedBox(width: w < 360 ? 6 : 10),
                              paperIcon('<path d="M5 12h14M13 6l6 6-6 6"/>', size: 18, color: Colors.white),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            PaPressable(
              onTap: onRegister,
              child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.center,
                child: Text(
                  h('ctaOrganizations'),
                  style: PaType.text(15.5, weight: FontWeight.w600, color: Pa.b700, height: 1.5).copyWith(
                    decoration: TextDecoration.underline,
                    decorationThickness: 2,
                    decorationColor: Pa.b200,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _HeroProofCard extends StatelessWidget {
  const _HeroProofCard({required this.d});
  final Dict d;
  static const _user = '<circle cx="12" cy="8.5" r="3.5"/><path d="M5.5 20c0-3.6 2.9-6.5 6.5-6.5s6.5 2.9 6.5 6.5"/>';

  @override
  Widget build(BuildContext context) {
    String h(String k) => d.t('landing.hero.$k');
    const ink = Color(0xFF0B1630), muted = Color(0xFF475673);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            boxShadow: const [
              BoxShadow(color: Color(0x290C2060), offset: Offset(-10, 14)),
              BoxShadow(color: Color(0x99C4D9FF), spreadRadius: 1),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    transform: CssGradientTransform(140),
                    colors: [Pa.b400, Pa.b700],
                  ),
                ),
                child: Center(child: paperIcon(_user, size: 18, color: Colors.white)),
              ),
              const SizedBox(width: 9),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(h('proofTitle'), style: PaType.text(13, weight: FontWeight.w700, color: ink, height: 1.5)),
                  const SizedBox(height: 2),
                  Text(h('proofMeta'), style: PaType.text(11.5, color: muted, height: 1.5)),
                ],
              ),
              const SizedBox(width: 11),
              Container(
                width: 28,
                height: 28,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    transform: CssGradientTransform(140),
                    colors: [Color(0xFF34D399), Color(0xFF059669)],
                  ),
                ),
                child: Center(child: paperIcon('<path d="M5 12.5l4.5 4.5L19 7.5"/>', size: 18, stroke: 2.6, color: Colors.white)),
              ),
            ],
          ),
        ),
        Positioned(
          right: 12,
          top: -11,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: const Color(0xFFFFF7E6), borderRadius: BorderRadius.circular(999)),
            child: Text(h('proofExample'), style: PaType.text(11, weight: FontWeight.w600, color: const Color(0xFF92400E), height: 1.2)),
          ),
        ),
      ],
    );
  }
}

class _HeroCvChip extends StatelessWidget {
  const _HeroCvChip({required this.d});
  final Dict d;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF0B1630);
    return Container(
      padding: const EdgeInsets.fromLTRB(7, 7, 12, 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(999),
        boxShadow: const [BoxShadow(color: Color(0x290C2060), offset: Offset(-8, 12))],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: const BoxDecoration(color: Pa.b50, shape: BoxShape.circle),
            child: Center(child: paperIcon('<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5M10 13h6M10 17h4"/>', size: 16, color: Pa.b700)),
          ),
          const SizedBox(width: 8),
          Text(d.t('landing.hero.cvChip'), style: PaType.text(12.5, weight: FontWeight.w600, color: ink, height: 1.5)),
        ],
      ),
    );
  }
}

class _HeroWhoBlock extends StatelessWidget {
  const _HeroWhoBlock({required this.d});
  final Dict d;

  @override
  Widget build(BuildContext context) {
    String l(String k) => d.t('landing.$k');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(
          TextSpan(
            style: PaType.disp(36, height: .94, color: const Color(0xFF0B1630)),
            children: [
              TextSpan(text: '${l('who.before')} '),
              TextSpan(text: l('who.accent'), style: const TextStyle(color: Pa.b600)),
              TextSpan(text: l('who.after').startsWith('.') ? l('who.after') : ' ${l('who.after')}'),
            ],
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 12),
        Text(
          l('who.text'),
          textAlign: TextAlign.center,
          style: PaType.text(15, color: const Color(0xFF475673), height: 1.55),
        ),
        const SizedBox(height: 12),
        Text(
          l('who.sign'),
          textAlign: TextAlign.center,
          style: PaType.disp(19, height: 1.2, weight: FontWeight.w700, color: const Color(0xFF0B1630)),
        ),
      ],
    );
  }
}

class _TunnelCircle {
  const _TunnelCircle({
    required this.cx,
    required this.cy,
    required this.r,
    this.fill,
    this.stroke,
    this.strokeWidth = 0,
  });
  final double cx, cy, r, strokeWidth;
  final Color? fill, stroke;
}

/// Parsed paper tunnel sheet (M/H/V/C/Z path + optional circles), loaded & cached ONCE from the SVG assets.
class _TunnelSheet {
  const _TunnelSheet({
    required this.path,
    required this.fill,
    required this.shadowFill,
    required this.shadowOffset,
    this.stroke,
    this.strokeWidth = 0,
    this.circles = const [],
  });
  final Path path;
  final Color fill;
  final Color? shadowFill;
  final Offset shadowOffset;
  final Color? stroke;
  final double strokeWidth;
  final List<_TunnelCircle> circles;

  static List<_TunnelSheet>? cached;
  static Future<List<_TunnelSheet>>? _loading;

  static Future<List<_TunnelSheet>> loadAll() {
    if (cached != null) return Future.value(cached!);
    return _loading ??= _loadAllUncached();
  }

  static Future<List<_TunnelSheet>> _loadAllUncached() async {
    final svgs = await Future.wait([
      for (var k = 0; k < 9; k++) rootBundle.loadString('assets/images/landing-layer-$k.svg'),
    ]);
    final sheets = [for (final svg in svgs) _parseSvg(svg)];
    cached = sheets;
    return sheets;
  }

  static String? _attr(String attrs, String name) =>
      RegExp('(?:^|\\s)$name="([^"]*)"').firstMatch(attrs)?.group(1);

  static Color? _parseColor(String? raw) {
    if (raw == null || raw.isEmpty || raw == 'none') return null;
    if (raw.startsWith('#')) {
      final hex = raw.substring(1);
      if (hex.length == 6) return Color(0xFF000000 | int.parse(hex, radix: 16));
      if (hex.length == 3) {
        final exp = '${hex[0]}${hex[0]}${hex[1]}${hex[1]}${hex[2]}${hex[2]}';
        return Color(0xFF000000 | int.parse(exp, radix: 16));
      }
      return null;
    }
    if (raw.startsWith('rgb')) {
      final nums = [for (final m in RegExp(r'[\d.]+').allMatches(raw)) double.parse(m.group(0)!)];
      if (nums.length >= 3) {
        return Color.fromRGBO(
          nums[0].round(),
          nums[1].round(),
          nums[2].round(),
          nums.length >= 4 ? nums[3] : 1.0,
        );
      }
    }
    return null;
  }

  static Path _parsePath(String d) {
    final path = Path()..fillType = PathFillType.evenOdd;
    final tokens = [for (final m in RegExp(r'[MLHVCZmlhvcz]|-?(?:\d+\.?\d*|\.\d+)').allMatches(d)) m.group(0)!];
    var i = 0;
    var cmd = '';
    var cx = 0.0, cy = 0.0, sx = 0.0, sy = 0.0;

    double numAt() => double.parse(tokens[i++]);
    bool isCmd(String t) => t.length == 1 && RegExp(r'[MLHVCZmlhvcz]').hasMatch(t);

    while (i < tokens.length) {
      if (isCmd(tokens[i])) {
        cmd = tokens[i++];
        if (cmd == 'Z' || cmd == 'z') {
          path.close();
          cx = sx;
          cy = sy;
          continue;
        }
      }
      switch (cmd) {
        case 'M':
          cx = numAt();
          cy = numAt();
          sx = cx;
          sy = cy;
          path.moveTo(cx, cy);
          cmd = 'L';
        case 'm':
          cx += numAt();
          cy += numAt();
          sx = cx;
          sy = cy;
          path.moveTo(cx, cy);
          cmd = 'l';
        case 'L':
          cx = numAt();
          cy = numAt();
          path.lineTo(cx, cy);
        case 'l':
          cx += numAt();
          cy += numAt();
          path.lineTo(cx, cy);
        case 'H':
          cx = numAt();
          path.lineTo(cx, cy);
        case 'h':
          cx += numAt();
          path.lineTo(cx, cy);
        case 'V':
          cy = numAt();
          path.lineTo(cx, cy);
        case 'v':
          cy += numAt();
          path.lineTo(cx, cy);
        case 'C':
          final x1 = numAt(), y1 = numAt(), x2 = numAt(), y2 = numAt();
          cx = numAt();
          cy = numAt();
          path.cubicTo(x1, y1, x2, y2, cx, cy);
        case 'c':
          final x1 = cx + numAt(), y1 = cy + numAt(), x2 = cx + numAt(), y2 = cy + numAt();
          cx += numAt();
          cy += numAt();
          path.cubicTo(x1, y1, x2, y2, cx, cy);
        default:
          i++;
      }
    }
    return path;
  }

  static _TunnelSheet _parseSvg(String svg) {
    final pathMatches = RegExp(r'<path\b([^>]*)/?>').allMatches(svg).toList();
    Color? shadowFill;
    var shadowOffset = const Offset(-14, 18);
    String mainD = '';
    Color mainFill = Colors.white;
    Color? mainStroke;
    double mainStrokeWidth = 0;

    for (final m in pathMatches) {
      final attrs = m.group(1) ?? '';
      final transform = _attr(attrs, 'transform');
      if (transform != null && transform.contains('translate')) {
        shadowFill = _parseColor(_attr(attrs, 'fill'));
        final nums = [for (final n in RegExp(r'-?[\d.]+').allMatches(transform)) double.parse(n.group(0)!)];
        if (nums.length >= 2) shadowOffset = Offset(nums[0], nums[1]);
      } else {
        mainD = _attr(attrs, 'd') ?? mainD;
        mainFill = _parseColor(_attr(attrs, 'fill')) ?? mainFill;
        mainStroke = _parseColor(_attr(attrs, 'stroke'));
        final sw = _attr(attrs, 'stroke-width');
        mainStrokeWidth = sw != null ? (double.tryParse(sw) ?? 0) : 0;
      }
    }

    final circles = <_TunnelCircle>[];
    for (final m in RegExp(r'<circle\b([^>]*)/?>').allMatches(svg)) {
      final attrs = m.group(1) ?? '';
      final cx = double.tryParse(_attr(attrs, 'cx') ?? '');
      final cy = double.tryParse(_attr(attrs, 'cy') ?? '');
      final r = double.tryParse(_attr(attrs, 'r') ?? '');
      if (cx == null || cy == null || r == null) continue;
      final sw = _attr(attrs, 'stroke-width');
      circles.add(_TunnelCircle(
        cx: cx,
        cy: cy,
        r: r,
        fill: _parseColor(_attr(attrs, 'fill')),
        stroke: _parseColor(_attr(attrs, 'stroke')),
        strokeWidth: sw != null ? (double.tryParse(sw) ?? 0) : 0,
      ));
    }

    return _TunnelSheet(
      path: _parsePath(mainD),
      fill: mainFill,
      shadowFill: shadowFill,
      shadowOffset: shadowOffset,
      stroke: mainStroke,
      strokeWidth: mainStrokeWidth,
      circles: circles,
    );
  }
}

/// Draws the deep tunnel radial glow and all 9 paper sheets directly onto a single canvas
/// with per-sheet alpha (`Paint()..color = color.withValues(alpha: ...)`), ZERO offscreen saveLayers.
class _TunnelPainter extends CustomPainter {
  const _TunnelPainter({required this.sheets, required this.a});
  final List<_TunnelSheet> sheets;
  final double a;

  static const _artW = 1440.0;
  static const _artH = 900.0;
  static const _ox = 1080.0;
  static const _oy = 400.0;

  @override
  void paint(Canvas canvas, Size size) {
    final fit = math.max(size.width / _artW, size.height / _artH);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate((size.width - _artW * fit) / 2, (size.height - _artH * fit) / 2);
    canvas.scale(fit, fit);

    // Deep tunnel light behind the sheets
    final bgPaint = Paint()
      ..shader = const RadialGradient(
        colors: [Colors.white, Color(0xFFE3F7EF), Color(0xFF6AA3FF), Color(0xFF1E4FD6)],
        stops: [0.0, 0.16, 0.42, 1.0],
      ).createShader(const Rect.fromLTWH(_ox - 420, _oy - 420, 840, 840));
    canvas.drawRect(const Rect.fromLTWH(-400, -400, 2240, 1700), bgPaint);

    final fillPaint = Paint()..style = PaintingStyle.fill;
    final strokePaint = Paint()..style = PaintingStyle.stroke;

    for (var k = sheets.length - 1; k >= 0; k--) {
      final grow = ((a * 1.3 - k * 0.075) / 0.55).clamp(0.0, 1.0);
      final alpha = (1.0 - ((grow - 0.55) * 2.4).clamp(0.0, 1.0)).clamp(0.0, 1.0);
      if (alpha <= 0.01) continue;
      final scale = 1.0 + grow * grow * 7.0;
      final sheet = sheets[k];

      canvas.save();
      canvas.translate(_ox, _oy);
      canvas.scale(scale, scale);
      canvas.translate(-_ox, -_oy);

      if (sheet.shadowFill != null) {
        canvas.save();
        canvas.translate(sheet.shadowOffset.dx, sheet.shadowOffset.dy);
        fillPaint.color = sheet.shadowFill!.withValues(alpha: sheet.shadowFill!.a * alpha);
        canvas.drawPath(sheet.path, fillPaint);
        canvas.restore();
      }

      fillPaint.color = sheet.fill.withValues(alpha: sheet.fill.a * alpha);
      canvas.drawPath(sheet.path, fillPaint);

      if (sheet.stroke != null && sheet.strokeWidth > 0) {
        strokePaint
          ..color = sheet.stroke!.withValues(alpha: sheet.stroke!.a * alpha)
          ..strokeWidth = sheet.strokeWidth;
        canvas.drawPath(sheet.path, strokePaint);
      }

      for (final circle in sheet.circles) {
        final center = Offset(circle.cx, circle.cy);
        if (circle.fill != null) {
          fillPaint.color = circle.fill!.withValues(alpha: circle.fill!.a * alpha);
          canvas.drawCircle(center, circle.r, fillPaint);
        }
        if (circle.stroke != null && circle.strokeWidth > 0) {
          strokePaint
            ..color = circle.stroke!.withValues(alpha: circle.stroke!.a * alpha)
            ..strokeWidth = circle.strokeWidth;
          canvas.drawCircle(center, circle.r, strokePaint);
        }
      }

      canvas.restore();
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(_TunnelPainter old) => old.a != a || old.sheets != sheets;
}

/// Draws ONLY the breathing halo behind the bulb via `super(repaint: clock)` — zero widget rebuilds.
class _PortalHaloPainter extends CustomPainter {
  _PortalHaloPainter({required this.clock, required this.c, required this.reduced})
      : super(repaint: reduced ? null : clock);
  final ValueListenable<double> clock;
  final double c;
  final bool reduced;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 880.0;
    final sy = size.height / 560.0;
    final center = Offset((200.0 + 240.0) * sx, 190.0 * sy);
    final haloScale = reduced ? 1.0 : 1.0 + 0.03 * (1 - math.cos(clock.value * math.pi / 2.25));
    final haloR = 250.0 * math.min(sx, sy) * haloScale;
    final strength = .55 + c * .45;
    final haloPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white.withValues(alpha: strength * .95),
          const Color(0xFFDCF8EC).withValues(alpha: strength * .45),
          const Color(0xFFDDE8FF).withValues(alpha: 0),
        ],
        stops: const [0, .55, 1],
      ).createShader(Rect.fromCircle(center: center, radius: haloR));
    canvas.drawCircle(center, haloR, haloPaint);
  }

  @override
  bool shouldRepaint(_PortalHaloPainter old) =>
      old.c != c || old.reduced != reduced || old.clock != clock;
}

/// Draws the 4 curved blue link-lines and 5 emerald/blue light rays (scroll-driven only, never repainted by _clock)
/// matching HeroScene.tsx viewBox="-240 0 880 560".
class _PortalLinesPainter extends CustomPainter {
  const _PortalLinesPainter({required this.c});
  final double c;

  static Size? _cachedSize;
  static List<Path>? _cachedLinks;

  static List<Path> _linksFor(Size size) {
    if (_cachedSize == size && _cachedLinks != null) return _cachedLinks!;
    final sx = size.width / 880.0;
    final sy = size.height / 560.0;
    Offset pt(double x, double y) => Offset((x + 240.0) * sx, y * sy);
    final links = [
      Path()
        ..moveTo(pt(120, 140).dx, pt(120, 140).dy)
        ..cubicTo(pt(80, 132).dx, pt(80, 132).dy, pt(0, 124).dx, pt(0, 124).dy, pt(-110, 122).dx, pt(-110, 122).dy),
      Path()
        ..moveTo(pt(280, 140).dx, pt(280, 140).dy)
        ..cubicTo(pt(380, 142).dx, pt(380, 142).dy, pt(430, 150).dx, pt(430, 150).dy, pt(500, 152).dx, pt(500, 152).dy),
      Path()
        ..moveTo(pt(260, 260).dx, pt(260, 260).dy)
        ..cubicTo(pt(360, 292).dx, pt(360, 292).dy, pt(420, 380).dx, pt(420, 380).dy, pt(480, 410).dx, pt(480, 410).dy),
      Path()
        ..moveTo(pt(140, 260).dx, pt(140, 260).dy)
        ..cubicTo(pt(50, 320).dx, pt(50, 320).dy, pt(-30, 410).dx, pt(-30, 410).dy, pt(-92, 434).dx, pt(-92, 434).dy),
    ];
    _cachedSize = size;
    _cachedLinks = links;
    return links;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (c <= 0.01) return;
    final sx = size.width / 880.0;
    final sy = size.height / 560.0;
    Offset pt(double x, double y) => Offset((x + 240.0) * sx, y * sy);

    // 1. Four curved blue link-lines to the 4 orbit chips (HeroScene.tsx lines 101-104)
    final linkPaint = Paint()
      ..color = const Color(0xFF3F80F6)
      ..strokeWidth = 2.5 * sx
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final links = _linksFor(size);
    for (var i = 0; i < links.length; i++) {
      final t = (c * 3.0 - i * 0.5).clamp(0.0, 1.0);
      if (t <= 0.01) continue;
      if (t >= 0.999) {
        canvas.drawPath(links[i], linkPaint);
      } else {
        for (final m in links[i].computeMetrics()) {
          canvas.drawPath(m.extractPath(0, m.length * t), linkPaint);
        }
      }
    }

    // 2. Five straight light rays above/beside the bulb (direct Offset.lerp + drawLine)
    final rays = [
      (pt(200, 30), pt(200, 8), const Color(0xFF10B981)),
      (pt(128, 58), pt(113, 43), Pa.b600),
      (pt(272, 58), pt(287, 43), const Color(0xFF10B981)),
      (pt(100, 128), pt(78, 128), Pa.b600),
      (pt(300, 128), pt(322, 128), const Color(0xFF10B981)),
    ];
    final rayPaint = Paint()
      ..strokeWidth = 6.0 * sx
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < rays.length; i++) {
      final (from, to, color) = rays[i];
      final t = (c * 4.0 - i * 0.4).clamp(0.0, 1.0);
      if (t <= 0.01) continue;
      rayPaint.color = color;
      canvas.drawLine(from, Offset.lerp(from, to, t)!, rayPaint);
    }
  }

  @override
  bool shouldRepaint(_PortalLinesPainter old) => old.c != c;
}

/// Blinking red REC dot driven directly by _clock via repaint listenable (zero widget rebuilds).
class _RecDotPainter extends CustomPainter {
  _RecDotPainter({required this.clock, required this.reduced})
      : super(repaint: reduced ? null : clock);
  final ValueListenable<double> clock;
  final bool reduced;
  static final _paint = Paint()..color = const Color(0xFFEF4444);

  @override
  void paint(Canvas canvas, Size size) {
    final visible = reduced || ((clock.value / 0.6).floor() % 2) == 0;
    if (!visible) return;
    canvas.drawCircle(size.center(Offset.zero), math.min(size.width, size.height) / 2, _paint);
  }

  @override
  bool shouldRepaint(_RecDotPainter old) => old.reduced != reduced || old.clock != clock;
}

/// Red REC viewfinder corners closing in on the frame (paper.css lines 142-146 & 421).
class _HeroHudPainter extends CustomPainter {
  const _HeroHudPainter(this.h);
  final double h;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFEF4444)
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    const len = 32.0;
    final push = (1 - h) * 48.0;
    // Top-left
    canvas.drawPath(Path()..moveTo(-push, len - push)..lineTo(-push, -push)..lineTo(len - push, -push), paint);
    // Top-right
    canvas.drawPath(Path()..moveTo(size.width - len + push, -push)..lineTo(size.width + push, -push)..lineTo(size.width + push, len - push), paint);
    // Bottom-left
    canvas.drawPath(Path()..moveTo(-push, size.height - len + push)..lineTo(-push, size.height + push)..lineTo(len - push, size.height + push), paint);
    // Bottom-right
    canvas.drawPath(Path()..moveTo(size.width - len + push, size.height + push)..lineTo(size.width + push, size.height + push)..lineTo(size.width + push, size.height - len + push), paint);
  }

  @override
  bool shouldRepaint(_HeroHudPainter old) => old.h != h;
}

class _RoleDecoPainter extends CustomPainter {
  const _RoleDecoPainter({required this.dark});
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width * .62, size.height * .42);
    final radii = [size.width * .47, size.width * .34, size.width * .21];
    final colors = dark
        ? const [Color(0x8C3F80F6), Color(0x736A9FFC), Color(0x6697BDFF)]
        : const [Color(0xFFEEF4FF), Color(0xFFDDE8FF), Color(0xFFC4D9FF)];
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(c + Offset(i * 6.0, dark ? i * 6.0 : -i * 6.0), radii[i], Paint()..color = colors[i]);
    }
  }

  @override
  bool shouldRepaint(_RoleDecoPainter old) => old.dark != dark;
}

/// `toPaperCard` of the site: what one real event says on its card of the fan.
Widget _fanEvent(BuildContext context, Dict d, Map<String, dynamic> e) {
  final total = toInt(e['available_spots']);
  final joined = e['participant_count'] == null ? 0 : toInt(e['participant_count']);
  final type = str(e['type']);
  final when = e['event_start_date'] ?? e['deadline'];
  return LandingFanCard(
    title: str(e['title']),
    subtitle: [str(e['orgName']), str(e['location'])].where((v) => v.isNotEmpty).join(' · '),
    date: str(when).isEmpty ? '' : fmtDate(when, 'd MMMM', d.locale, capitalize: false),
    spots: truthy(e['is_full'])
        ? d.t('landing.events.soldOut')
        : total > 0
            ? d.t('landing.events.spotsLeft', {'count': (total - joined).clamp(0, total)})
            : d.t('landing.events.unlimited'),
    category: opportunityTypeLabel(d, type),
    banner: str(e['banner_image']),
    tone: const {'autodezvoltare': 0, 'petrecere': 1, 'recrutare': 2, 'anunt': 3}[type] ?? 4,
    onTap: () => context.push('/oportunitati/${e['slug'] ?? e['id']}'),
  );
}
