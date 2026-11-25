import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart';
import '../student/student_common.dart' show LoadError;
import 'events.dart';
import 'site_page.dart';
import 'landing_motion.dart';
import 'dart:math' as math;
import 'bitmap_svg.dart';

/// Site landing: the same dictionary, illustration, public feed and section order as React.
class LandingScreen extends ConsumerStatefulWidget {
  const LandingScreen({super.key});
  @override
  ConsumerState<LandingScreen> createState() => _LandingScreenState();
}

class _LandingScreenState extends ConsumerState<LandingScreen> {
  final _scroll = ScrollController();
  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  int? _faq = 0;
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
    Widget benefits(dynamic rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in asList(rows))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(str(row['title']), style: PaType.title),
                const SizedBox(height: 8),
                Text(str(row['text']), style: PaType.text(15, height: 1.6)),
              ],
            ),
          ),
      ],
    );
    return PublicPage(
      scrollController: _scroll,
      top: 40,
      header: LandingHero(d: d, onEvents: () => context.push('/evenimente'), onRegister: () => context.push('/register')),
      children: [
        // .who: the line the hero scene turns to once it has played
        Text.rich(TextSpan(style: PaType.disp(37, height: 1, color: const Color(0xFF0B1630)), children: [
          TextSpan(text: '${l('who.before')} '),
          TextSpan(text: l('who.accent'), style: const TextStyle(color: Pa.b600)),
          TextSpan(text: l('who.after').startsWith('.') ? l('who.after') : ' ${l('who.after')}'),
        ]), textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Text(l('who.text'), textAlign: TextAlign.center, style: PaType.text(15, color: const Color(0xFF475673), height: 1.6)),
        const SizedBox(height: 12),
        Text(l('who.sign'), textAlign: TextAlign.center, style: PaType.disp(19, height: 1.2, weight: FontWeight.w700, color: const Color(0xFF0B1630))),
        heading(l('events.title'), l('events.lead')),
        if (!feed.hasValue && !feed.hasError)
          const PaSkeleton(height: 240)
        else if (feed.hasError && !feed.hasValue)
          LoadError(
            message: d.t('common.loadFailed'),
            onRetry: () => revalidate(ref, feedKey),
          )
        else if (events.isNotEmpty)
          LandingEventFan(
            cards: [for (final e in events) PublicEventCard(event: e)],
          )
        else
          LandingEventFan(
            cards: [
              for (final mock in asList(d.node('landing.events.mock')))
                PaCard(
                  pad: true,
                  onTap: () => context.push('/evenimente'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PaTag(
                        '${str(mock['category'])} · ${l('events.exampleTag')}',
                      ),
                      const SizedBox(height: 14),
                      Text(str(mock['title']), style: PaType.disp(24)),
                      const SizedBox(height: 12),
                      Text('${mock['org']} · ${mock['date']}'),
                    ],
                  ),
                ),
            ],
          ),
        const SizedBox(height: 20),
        Align(
          child: PaButton(
            l('events.rows.seeAll'),
            onTap: () => context.push('/evenimente'),
          ),
        ),
        heading(l('how.title'), l('how.lead')),
        LandingHowMotion(scroll: _scroll, d: d),
        heading(l('roles.title'), l('roles.lead')),
        PaperReveal(
          scroll: _scroll,
          child: PublicGrid(
            children: [
              PaCard(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l('roles.studentsTitle'), style: PaType.disp(28)),
                    const SizedBox(height: 12),
                    Text(l('roles.studentsLead')),
                    benefits(d.node('landing.roles.students')),
                    Text(l('roles.studentsNote'), style: PaType.sub),
                    const SizedBox(height: 20),
                    PaButton(
                      l('roles.studentsCta'),
                      onTap: () => context.push('/register'),
                    ),
                  ],
                ),
              ),
              PaCard(
                padding: const EdgeInsets.all(24),
                color: Pa.b50,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(l('roles.orgsTitle'), style: PaType.disp(28)),
                    const SizedBox(height: 12),
                    Text(l('orgs.lead')),
                    benefits(
                      asList(d.node('landing.orgs.benefits')).take(3).toList(),
                    ),
                    PaButton(
                      l('orgs.ctaPrimary'),
                      onTap: () => context.push('/register'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        heading(l('faculties.title'), l('faculties.lead')),
        LandingFacultyMotion(scroll: _scroll),
        PaperReveal(
          scroll: _scroll,
          horizontal: true,
          child: benefits(d.node('landing.faculties.items')),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: PaButton(
            l('faculties.cta'),
            onTap: () => context.push('/contact'),
          ),
        ),
        if (partners.isNotEmpty) ...[
          heading(l('partners.title'), l('partners.lead')),
          LandingPartnerMotion(
            scroll: _scroll,
            names: [
              for (final partner in partners.take(8)) str(partner['name']),
            ],
          ),
          PaperReveal(
            scroll: _scroll,
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final p in partners.take(16))
                  ActionChip(
                    label: Text(str(p['name'])),
                    onPressed: () => context.push(
                      p['kind'] == 'organization' && str(p['slug']).isNotEmpty
                          ? '/organizatii/${p['slug']}'
                          : '/parteneri',
                    ),
                  ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => context.push('/parteneri'),
            child: Text(l('partners.seeAll')),
          ),
        ],
        heading(l('faq.title'), l('faq.lead')),
        for (final (i, item) in asList(d.node('stats.cards')).indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: PaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                    title: Text(str(item['question']), style: PaType.title),
                    trailing: Icon(_faq == i ? Icons.remove : Icons.add),
                    onTap: () => setState(() => _faq = _faq == i ? null : i),
                  ),
                  AnimatedSize(
                    duration: Duration(
                      milliseconds: reducedMotion(context) ? 0 : 250,
                    ),
                    alignment: Alignment.topCenter,
                    child: _faq == i
                        ? Padding(
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                            child: Text(
                              str(item['answer']),
                              style: PaType.text(16, height: 1.6),
                            ),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          ),
        heading('${l('cta.titleLead')} ${l('cta.titleAccent')}', l('cta.text')),
        PaperReveal(
          scroll: _scroll,
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              PaButton(
                l('cta.primary'),
                onTap: () => context.push('/register'),
              ),
              PaButton(
                l('cta.secondary'),
                kind: PaBtnKind.soft,
                onTap: () => context.push('/evenimente'),
              ),
            ],
          ),
        ),
        LandingPaperWaves(scroll: _scroll),
      ],
    );
  }
}


/// HeroScene's first frame on a phone (act1 at scroll 0): the white frame with the paper tunnel and the
/// crew in the art box (top 7%, 58% tall, .928 of the screen height wide, its centre three quarters across),
/// the tilted proof card and CV chip, and the copy pinned 28px above the bottom.
class LandingHero extends StatelessWidget {
  const LandingHero({super.key, required this.d, required this.onEvents, required this.onRegister});
  final Dict d;
  final VoidCallback onEvents, onRegister;
  static const _user = '<circle cx="12" cy="8.5" r="3.5"/><path d="M5.5 20c0-3.6 2.9-6.5 6.5-6.5s6.5 2.9 6.5 6.5"/>';
  static const _paper = [
    BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
  ];
  @override
  Widget build(BuildContext context) {
    String h(String k) => d.t('landing.hero.$k');
    final size = MediaQuery.sizeOf(context);
    final w = size.width, vh = size.height;
    final artW = vh * .928;
    final artLeft = math.max(w / 2 - artW * .75, w - artW);
    const ink = Color(0xFF0B1630), muted = Color(0xFF475673);
    Widget face(List<Color> colors, {bool first = false}) => Container(
          width: 40, height: 40,
          margin: EdgeInsets.only(left: first ? 0 : -10),
          decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 3),
              gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: const CssGradientTransform(140), colors: colors)),
          child: Center(child: paperIcon(_user, size: 18, color: Colors.white)),
        );
    final title = PaType.disp((w * .16).clamp(48, 72).toDouble(), height: .86, color: ink);
    return SizedBox(height: vh, child: Stack(clipBehavior: Clip.none, children: [
      const Positioned.fill(child: ColoredBox(color: Colors.white)),
      // TunnelCanvas: it fits the art to the box's clientWidth/clientHeight (whole pixels), draws a bitmap that size,
      // and the browser stretches it over the fractional CSS box. The same steps here keep every edge where Chrome puts it.
      Positioned(left: artLeft.roundToDouble(), top: (vh * .07).roundToDouble(), width: artW.roundToDouble(), height: (vh * .58).roundToDouble(),
          child: const BitmapSvg(asset: 'assets/images/landing-hero.svg')),
      // .proof-card: left 14, top 11%, rotated -3deg (floating, caught mid-swing)
      Positioned(left: 14, top: vh * .11 - 1.8, child: Transform.rotate(angle: -3 * math.pi / 180, child: Stack(clipBehavior: Clip.none, children: [
        Container(
          padding: const EdgeInsets.fromLTRB(8, 8, 10, 8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18), boxShadow: const [
            BoxShadow(color: Color(0x290C2060), offset: Offset(-10, 14)),
            BoxShadow(color: Color(0x99C4D9FF), spreadRadius: 1),
          ]),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 34, height: 34, decoration: const BoxDecoration(shape: BoxShape.circle,
                gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b400, Pa.b700])),
                child: Center(child: paperIcon(_user, size: 18, color: Colors.white))),
            const SizedBox(width: 9),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(h('proofTitle'), style: PaType.text(13, weight: FontWeight.w700, color: ink, height: 1.5)),
              const SizedBox(height: 2),
              Text(h('proofMeta'), style: PaType.text(11.5, color: muted, height: 1.5)),
            ]),
            const SizedBox(width: 9 + 2),
            Container(width: 28, height: 28, decoration: const BoxDecoration(shape: BoxShape.circle,
                gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Color(0xFF34D399), Color(0xFF059669)])),
                child: Center(child: paperIcon('<path d="M5 12.5l4.5 4.5L19 7.5"/>', size: 18, stroke: 2.6, color: Colors.white))),
          ]),
        ),
        Positioned(right: 12, top: -11, child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(color: const Color(0xFFFFF7E6), borderRadius: BorderRadius.circular(999)),
          child: Text(h('proofExample'), style: PaType.text(11, weight: FontWeight.w600, color: const Color(0xFF92400E), height: 1.2)),
        )),
      ]))),
      // .cv-chip: right 14, top 50%, rotated 4deg
      Positioned(right: 14, top: vh * .5, child: Transform.rotate(angle: 4 * math.pi / 180, child: Container(
        padding: const EdgeInsets.fromLTRB(7, 7, 12, 7),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999),
            boxShadow: const [BoxShadow(color: Color(0x290C2060), offset: Offset(-8, 12))]),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 24, height: 24, decoration: const BoxDecoration(color: Pa.b50, shape: BoxShape.circle),
              child: Center(child: paperIcon('<path d="M7 3h7l5 5v13H7z"/><path d="M14 3v5h5M10 13h6M10 17h4"/>', size: 16, color: Pa.b700))),
          const SizedBox(width: 8),
          Text(h('cvChip'), style: PaType.text(12.5, weight: FontWeight.w600, color: ink, height: 1.5)),
        ]),
      ))),
      // .hero-copy: 24px sides, 28px above the bottom, centred
      Positioned(left: 24, right: 24, bottom: 28, child: Column(mainAxisSize: MainAxisSize.min, children: [
        // One line of text ("Dovada ta."), the accent painted with its own gradient box, as background-clip:text does.
        LayoutBuilder(builder: (context, c) {
          final scaler = MediaQuery.textScalerOf(context);
          final lead = h('titleLead'), accent = h('titleAccent'), tail = h('titleTail');
          // The accent's own box, from the same layout the Text gets (full width, centred), so the shader's
          // coordinates are the paragraph's: background-clip:text paints the <b>'s box, not the line's.
          final tp = TextPainter(text: TextSpan(style: title, text: '$lead$accent$tail'), textDirection: TextDirection.ltr, textScaler: scaler,
              textAlign: TextAlign.center, maxLines: 1)..layout(minWidth: c.maxWidth, maxWidth: c.maxWidth);
          final boxes = tp.getBoxesForSelection(TextSelection(baseOffset: lead.length, extentOffset: lead.length + accent.length));
          final box = boxes.isEmpty ? Rect.fromLTWH(0, 0, c.maxWidth, tp.height) : Rect.fromLTRB(boxes.first.left, 0, boxes.last.right, tp.height);
          tp.dispose();
          final paint = Paint()..shader = const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(95),
              colors: [Pa.b600, Color(0xFF10B981)], stops: [.10, .95]).createShader(box);
          return SizedBox(width: c.maxWidth, child: Text.rich(TextSpan(style: title, children: [
            if (lead.isNotEmpty) TextSpan(text: lead),
            TextSpan(text: accent, style: TextStyle(inherit: false, fontFamily: title.fontFamily, fontSize: title.fontSize, height: title.height,
                fontWeight: title.fontWeight, letterSpacing: title.letterSpacing, fontVariations: title.fontVariations,
                leadingDistribution: title.leadingDistribution, textBaseline: TextBaseline.alphabetic, foreground: paint)),
            TextSpan(text: tail),
          ]), textAlign: TextAlign.center, maxLines: 1, softWrap: false));
        }),
        const SizedBox(height: 12),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 430), child: CssText(h('lead'), textAlign: TextAlign.center,
            style: PaType.text(15, color: muted, height: 1.5))),
        const SizedBox(height: 18),
        Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 14, children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), boxShadow: [..._paper, const BoxShadow(color: Color(0xB3C4D9FF), spreadRadius: 1)]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Padding(padding: const EdgeInsets.only(left: 4), child: Row(mainAxisSize: MainAxisSize.min, children: [
                face(const [Pa.b400, Pa.b700], first: true),
                face(const [Color(0xFF6EE7B7), Color(0xFF059669)]),
                face(const [Color(0xFFFCD34D), Color(0xFFF59E0B)]),
              ])),
              const SizedBox(width: 10),
              PaPressable(onTap: onEvents, child: Container(
                height: 48,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                decoration: BoxDecoration(borderRadius: BorderRadius.circular(999),
                    gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100),
                        colors: [Color(0xFF2563EB), Color(0xFF3F80F6), Color(0xFF10B981)], stops: [0, .55, 1]), // the page's --b500 is #3f80f6
                    boxShadow: const [BoxShadow(color: Color(0xA62563EB), blurRadius: 30, spreadRadius: -12, offset: Offset(0, 14))]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(h('ctaEvents'), style: PaType.text(15, weight: FontWeight.w600, color: Colors.white, height: 1)),
                  const SizedBox(width: 10),
                  paperIcon('<path d="M5 12h14M13 6l6 6-6 6"/>', size: 18, color: Colors.white),
                ]),
              )),
            ]),
          ),
          PaPressable(onTap: onRegister, child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            child: Text(h('ctaOrganizations'), style: PaType.text(15.5, weight: FontWeight.w600, color: Pa.b700, height: 1.5).copyWith(
                decoration: TextDecoration.underline, decorationThickness: 2, decorationColor: Pa.b200)),
          )),
        ]),
      ])),
    ]));
  }
}
