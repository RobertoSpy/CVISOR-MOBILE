import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart';
import 'landing_motion.dart' show BlinkingRecDot, LandingStripedBand;
import 'site_page.dart';
import '../../core/ui/motion.dart';

/// A photo of the About page as the site serves it. next/image hands the browser a q75 WebP sized to the slot
/// (640 px on a normal screen, 750 px at 2x); a screen that needs more keeps the original JPEG. Using the same
/// bytes and the medium filter makes the pixels match the site's, which resampling a bigger JPEG never did.
class _SitePhoto extends StatelessWidget {
  const _SitePhoto(this.name, {required this.label});
  final String name;
  final String label;
  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(builder: (context, box) {
      final width = box.hasBoundedWidth ? box.maxWidth * dpr : double.infinity;
      final asset = width <= 640 ? '$name-640.webp' : width <= 750 ? '$name-750.webp' : '$name.jpg';
      return Image.asset('assets/images/$asset', semanticLabel: label, fit: BoxFit.cover, filterQuality: FilterQuality.medium);
    });
  }
}

class PublicAboutScreen extends ConsumerWidget {
  const PublicAboutScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String a(String path) => d.t('pages.about.$path');
    return PublicPage(ribbon: true, tail: 80, ribbonHeight: 2957, top: 124, 
      children: [
        // AboutHero on a phone: eyebrow, the balanced two-line title with its blue <em>, the lead, the CTA,
        // then the team photo on two tilted sheets, in the viewfinder, with the three audiences around it.
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(d.t('pages.about.hero.badge', {'city': 'Iași'}).toUpperCase(),
              style: PaType.monoLabel(size: 12, color: Pa.b700, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96)),
        ]),
        const SizedBox(height: 20),
        BalancedText('', textAlign: TextAlign.center, style: PaType.disp(46, height: .9, color: const Color(0xFF0B1630)), spans: [
          TextSpan(text: '${a('hero.title1')} '),
          TextSpan(text: a('hero.title2'), style: const TextStyle(color: Pa.b600)),
        ]),
        const SizedBox(height: 24),
        CssText(a('hero.subtitle'), textAlign: TextAlign.center, style: PaType.text(17, color: const Color(0xFF475673), height: 1.6)),
        const SizedBox(height: 34),
        Align(alignment: Alignment.centerLeft, child: Magnetic(child: PaPressable(
          onTap: () => context.push('/register'),
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 26),
            decoration: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(999),
                boxShadow: const [BoxShadow(color: Color(0xB32563EB), blurRadius: 30, spreadRadius: -12, offset: Offset(0, 14))]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(a('hero.ctaButton'), style: PaType.text(16, weight: FontWeight.w600, color: Colors.white, height: 1)),
              const SizedBox(width: 10),
              paperIcon('<path d="M5 12h14M13 6l6 6-6 6"/>', color: Colors.white),
            ]),
          ),
        ))),
        const SizedBox(height: 40),
        AspectRatio(aspectRatio: 4 / 3, child: Stack(clipBehavior: Clip.none, children: [
          for (final (bg, angle, dx, dy) in const [(Color(0xFFC4D9FF), 3.0, 14.0, 14.0), (Color(0xFFDDE8FF), -4.0, -12.0, 10.0)])
            Positioned.fill(child: Transform.rotate(angle: angle * 3.1415926535 / 180, child: Transform.translate(offset: Offset(dx, dy),
                child: DecoratedBox(decoration: paperDecoration.copyWith(color: bg, borderRadius: BorderRadius.circular(32)))))),
          Positioned.fill(child: Viewfinder(child: DecoratedBox(
            decoration: paperDecoration.copyWith(color: Pa.b100),
            child: ClipRRect(borderRadius: BorderRadius.circular(28), child: Stack(fit: StackFit.expand, children: [
              _SitePhoto('about-team-hero', label: a('heroPhotoAlt')),
              Positioned(left: 18, top: 16, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const BlinkingRecDot(size: 9),
                  const SizedBox(width: 8),
                  Text(a('photoTag').toUpperCase(), style: PaType.monoLabel(size: 12, color: const Color(0xFF0B1630), weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96)),
                ]),
              )),
            ])),
          ))),
          for (final (i, label) in d.list('pages.about.hero.blocks').indexed)
            _AboutChip(index: i, label: label),
        ])),
        const SizedBox(height: 64),
        PaMono(a('story.sysLog')),
        const SizedBox(height: 14),
        PublicTitle('${a('story.title1')} ${a('story.title2')}'),
        PaCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Transform.flip(
                flipX: true,
                child: _SitePhoto('about-team-story', label: a('storyPhotoAlt')),
              ),
              Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a('story.p1'), style: PaType.text(17, height: 1.7)),
                    const SizedBox(height: 20),
                    Text(
                      'CVISOR ${a('story.p2')}',
                      style: PaType.text(17, height: 1.7),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 80),
        PublicTitle('${a('mission.heading1')} ${a('mission.heading2')}'),
        PublicGrid(
          children: [
            for (final (idx, card) in asList(d.node('pages.about.mission.cards')).indexed)
              PaCard(
                radius: 28,
                padding: const EdgeInsets.all(24),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        color: idx.isOdd ? const Color(0xFFD1FAE5) : Pa.b50,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Center(
                        child: paperIcon(
                          const [
                            '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
                            '<path d="M12 3l8 4v6c0 5-3.5 7.5-8 9-4.5-1.5-8-4-8-9V7l8-4z"/>',
                            '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
                            '<path d="M12 2l2.5 6.5L21 11l-6.5 2.5L12 20l-2.5-6.5L3 11l6.5-2.5z"/>',
                          ][idx % 4],
                          size: 24,
                          color: idx.isOdd ? const Color(0xFF047857) : Pa.b700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            str(card['title']),
                            style: PaType.disp(24, height: 1.05, color: _siteInk),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            str(card['desc']),
                            style: PaType.text(16, height: 1.55, color: _siteMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 80),
        PublicCallToAction(
          title: '${a('cta.heading1')}${a('cta.heading2')}',
          intro: a('cta.subtitle'),
          button: a('cta.button'),
        ),
      ],
    );
  }
}

class PublicStudiesScreen extends ConsumerWidget {
  const PublicStudiesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String s(String path) => d.t('pages.studies.$path');
    // StudiesHero: the part after the last comma of the title is the blue <em>.
    final title = s('hero.title');
    final cut = title.lastIndexOf(',');
    return PublicPage(ribbon: true, tail: 80, 
      top: 124,
      children: [
        PublicHero(
          eyebrow: s('eyebrow'),
          title: cut > 0 ? title.substring(0, cut + 1) : title,
          highlight: cut > 0 ? title.substring(cut + 1).trim() : null,
          lead: s('hero.subtitle'),
        ),
        // SourcedStats: `.sec-title` (36/0.95, --ink), `.pg-lead` (24 above, 17/1.6, --muted), `.stats-list` (52 above, 20 apart).
        const SizedBox(height: 25.7),
        BalancedText(s('stats.heading'), style: PaType.disp(36, height: .95, color: _siteInk)),
        const SizedBox(height: 24),
        Text(s('stats.lead'), style: PaType.text(17, height: 1.6, color: _siteMuted)),
        const SizedBox(height: 52),
        Column(children: [
          for (final (i, card) in asList(d.node('pages.studies.stats.cards')).indexed) ...[
            if (i > 0) const SizedBox(height: 20),
            _StatCard(
              value: str(card['value']), title: str(card['title']), desc: str(card['desc']),
              sourceLabel: s('stats.sourceLabel'), source: str(card['source']),
              period: '${s('stats.periodLabel')}: ${card['period']}',
              visit: s('visitSource'), onVisit: () => openExternal(str(card['href'])),
            ),
          ],
        ]),
        const SizedBox(height: 80),
        PublicCallToAction(
          title: s('cta.heading'),
          intro: s('cta.subtitle'),
          button: s('cta.button'),
        ),
      ],
    );
  }
}

const _siteInk = Color(0xFF0B1630), _siteMuted = Color(0xFF475673);

/// `.paper.stat` of the studies page: a big number, its title and description, then the source block
/// (mono source line, period tag, "visit source" link) under a hairline.
class _StatCard extends StatelessWidget {
  const _StatCard({required this.value, required this.title, required this.desc, required this.sourceLabel, required this.source, required this.period, required this.visit, required this.onVisit});
  final String value, title, desc, sourceLabel, source, period, visit;
  final VoidCallback onVisit;
  @override
  Widget build(BuildContext context) {
    final mono = PaType.monoLabel(size: 11.5, color: const Color(0xFF2A3754), weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: 11.5 * .06);
    return PaCard(
      radius: 28,
      padding: const EdgeInsets.all(26),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: double.infinity, child: AnimatedNumberText(value, style: PaType.disp(56, height: .88, color: Pa.b600, tracking: -.03))),
        const SizedBox(height: 18),
        Text(title, style: PaType.disp(24, height: 1.02, color: _siteInk)),
        const SizedBox(height: 10),
        Text(desc, style: PaType.text(16.5, height: 1.55, color: _siteMuted)),
        const SizedBox(height: 24),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.only(top: 18),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE3E9F4)))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(style: mono, children: [
              TextSpan(text: '${sourceLabel.toUpperCase()} ', style: mono.copyWith(color: Pa.b700)),
              TextSpan(text: source.toUpperCase()),
            ])),
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.spaceBetween, crossAxisAlignment: WrapCrossAlignment.center, spacing: 14, runSpacing: 10, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)),
                child: Text(period, style: PaType.text(12, weight: FontWeight.w600, color: Pa.b700)),
              ),
              PressScale(child: InkWell(
                onTap: onVisit,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text(visit, style: PaType.text(14.5, weight: FontWeight.w600, color: Pa.b700)),
                      const SizedBox(width: 6),
                      paperIcon('<path d="M7 17L17 7M9 7h8v8"/>', size: 16, color: Pa.b700),
                    ]),
                  ),
                ),
              )),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class PublicCallToAction extends StatelessWidget {
  const PublicCallToAction({
    super.key,
    required this.title,
    required this.intro,
    required this.button,
  });
  final String title, intro, button;
  @override
  Widget build(BuildContext context) => LandingStripedBand(
    radius: 32,
    padding: const EdgeInsets.all(32),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: PaType.disp(36, height: .96, color: Colors.white),
        ),
        const SizedBox(height: 16),
        Text(
          intro,
          style: PaType.text(16.5, height: 1.6, color: const Color(0xFFDBE7FF)),
        ),
        const SizedBox(height: 26),
        Magnetic(child: PaButton(
          button,
          kind: PaBtnKind.white,
          trailingIcon: 'arrowRight',
          onTap: () => context.push('/register'),
        )),
      ],
    ),
  );
}


/// `.chipf`: a white pill with a blue dot, pinned around the photo (cf1 left/8%, cf2 right/44%, cf3 10%/bottom).
class _AboutChip extends StatelessWidget {
  const _AboutChip({required this.index, required this.label});
  final int index;
  final String label;
  @override
  Widget build(BuildContext context) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: paperDecoration.copyWith(borderRadius: BorderRadius.circular(999)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Text(label, style: PaType.text(15, weight: FontWeight.w600, color: const Color(0xFF0B1630), height: 1.5)),
      ]),
    );
    return Positioned.fill(child: LayoutBuilder(builder: (context, c) => Stack(clipBehavior: Clip.none, children: [
      switch (index) {
        0 => Positioned(left: -8, top: c.maxHeight * .08, child: chip),
        1 => Positioned(right: -8, top: c.maxHeight * .44, child: chip),
        _ => Positioned(left: c.maxWidth * .10, bottom: -22, child: chip),
      },
    ])));
  }
}
