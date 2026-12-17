
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/tokens.dart';
import '../../core/i18n.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart' show GradientText;
import 'package:phosphor_icons/phosphor_icons.dart';

import '../../core/external_links.dart';
import 'landing_motion.dart' show PaperEased, paperScreenTop;
import 'paper_ribbon.dart';
import '../../core/ui/logo_bulb.dart';
import '../../core/ui/widgets.dart' show PaPressable;
import '../auth/auth_ui.dart' show SiteHeader, SiteWordmark;

/// PublicPage / SiteShell: all guest pages share the header, paper background and document width.
class PublicPage extends ConsumerWidget {
  const PublicPage({
    super.key,
    required this.children,
    this.maxWidth = 1152,
    this.scrollController,
    this.top = 128,
    this.ribbon = false,
    this.ribbonOnPhones = false,
    this.tail = 48,
    this.ribbonHeight,
    this.side = 20,
    this.glows = false,
    this.header,
    this.showSiteHeader = true,
    this.showSiteFooter = true,
  });
  /// Full-bleed opener above the padded column (the landing's hero scene).
  final Widget? header;
  /// Reuse public page content inside an authenticated role shell without adding guest navigation.
  final bool showSiteHeader, showSiteFooter;
  /// Side padding of the content column.
  final double side;
  /// The app frame's two fixed glows (blue top left, emerald right) behind the page.
  final bool glows;
  /// See [PaperBackdrop.height].
  final double? ribbonHeight;
  /// Space under the last section, still inside the ribbon (the page's own bottom padding on the web).
  final double tail;
  /// SiteShell `ribbon`: the folded paper ribbon and the `.sub-main` glow behind the content.
  final bool ribbon;
  /// The folded strips are drawn on narrow screens only where asked (the landing).
  final bool ribbonOnPhones;
  /// Where the first section starts under the floating header (`.hero` pages use 124).
  final double top;
  final ScrollController? scrollController;
  final List<Widget> children;
  final double maxWidth;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    backgroundColor: Pa.ground,
    body: Stack(
      children: [
        if (glows) const Positioned.fill(child: AppGlows()),
        Positioned.fill(
          child: SingleChildScrollView(
            controller: scrollController,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ?header,
            // SiteShell's <main>: the ribbon and the glow cover the content and its bottom padding, not the footer.
            Stack(children: [
              if (ribbon) Positioned.fill(child: PaperBackdrop(height: ribbonHeight, legs: ribbonOnPhones || MediaQuery.sizeOf(context).width >= 640)),
              Padding(
                padding: EdgeInsets.fromLTRB(side, (header == null ? MediaQuery.paddingOf(context).top : 0) + top, side, tail),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: RepaintBoundary(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)),
                  ),
                ),
              ),
            ]),
            if (showSiteFooter) const SiteFooter(),
            ]),
          ),
        ),
        // The page scrolls under a solid strip, so its text never runs into the clock and the battery.
        if (showSiteHeader) Positioned(top: 0, left: 0, right: 0, height: MediaQuery.paddingOf(context).top, child: const ColoredBox(color: Pa.ground)),
        if (showSiteHeader) const SiteHeader(),
      ],
    ),
  );
}

class PublicTitle extends StatelessWidget {
  const PublicTitle(this.title, {super.key, this.intro, this.meta, this.highlight});
  final String title;
  final String? intro, meta;
  /// The last word(s) in the brand gradient (`nx-gradient-text`: 100deg, blue-600 to emerald-500 at 75%).
  final String? highlight;
  @override
  Widget build(BuildContext context) {
    final style = PaType.disp(
      MediaQuery.sizeOf(context).width >= 640 ? 60 : 40,
      height: 1.02,
      color: const Color(0xFF0F172A),
      tracking: -.025,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 40),
      child: Column(
        children: [
          Text.rich(
            TextSpan(style: style, children: [
              TextSpan(text: title),
              if (highlight?.isNotEmpty == true) ...[
                const TextSpan(text: ' '),
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: GradientText(highlight!, style: style, gradient: const LinearGradient(
                    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100), colors: [Pa.b600, Pa.e500], stops: [0, .75])),
                ),
              ],
            ]),
            textAlign: TextAlign.center,
          ),
          if (meta?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Text(
                meta!,
                textAlign: TextAlign.center,
                style: PaType.text(16, color: const Color(0xFF475569), height: 24 / 16),
              ),
            ),
          if (intro?.isNotEmpty == true)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: Text(
                intro!,
                textAlign: TextAlign.center,
                style: PaType.text(18, color: const Color(0xFF334155)),
              ),
            ),
        ],
      ),
    );
  }
}

/// `.hero` of the public pages: the mono eyebrow with its dot, the `.pg-h1` (last words in blue `<em>`) and the `.pg-lead`.
class PublicHero extends StatelessWidget {
  const PublicHero({super.key, required this.eyebrow, required this.title, this.highlight, this.lead, this.crumbs = const [], this.extra});
  /// Shown 40px under the lead (the universities' search).
  final Widget? extra;
  final String eyebrow, title;
  final String? highlight, lead;
  /// `.crumbs.mono` above the eyebrow: (label, href) pairs, the last one is the current page.
  final List<(String, String?)> crumbs;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 64),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (crumbs.isNotEmpty) ...[
        SizedBox(height: 32, child: Row(children: [
          for (final (i, (label, href)) in crumbs.indexed) ...[
            if (i > 0) ...[const SizedBox(width: 8), Text('/', style: _crumb), const SizedBox(width: 8)],
            href == null ? Text(label.toUpperCase(), style: _crumb)
                : PaPressable(onTap: () => context.go(href), child: Text(label.toUpperCase(), style: _crumb)),
          ],
        ])),
        const SizedBox(height: 22),
      ],
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        Container(width: 8, height: 8, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle)),
        const SizedBox(width: 8),
        Flexible(child: Text(eyebrow.toUpperCase(), style: PaType.monoLabel(size: 12, color: Pa.b700, weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96))),
      ]),
      SizedBox(height: crumbs.isEmpty ? 20 : 18),
      // .pg-h1 { text-wrap: balance }
      BalancedText(title, textAlign: TextAlign.center, style: PaType.disp(46, height: .9, color: const Color(0xFF0B1630), tracking: -.025), spans: [
        TextSpan(text: title),
        if (highlight?.isNotEmpty == true) TextSpan(text: ' $highlight', style: const TextStyle(color: Pa.b600)),
      ]),
      if (lead?.isNotEmpty == true) ...[
        const SizedBox(height: 24),
        Text(lead!, textAlign: TextAlign.center, style: PaType.text(17, color: const Color(0xFF475673), height: 1.6)),
      ],
      if (extra != null) ...[const SizedBox(height: 40), extra!],
    ]),
  );
  static final _crumb = PaType.monoLabel(size: 12, color: const Color(0xFF475673), weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96);
}

class PublicGrid extends StatelessWidget {
  const PublicGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns = box.maxWidth >= 1000
          ? 3
          : box.maxWidth >= 640
          ? 2
          : 1;
      return Wrap(
        spacing: 20,
        runSpacing: 20,
        children: [
          for (final child in children)
            SizedBox(
              width: (box.maxWidth - 20 * (columns - 1)) / columns,
              child: child,
            ),
        ],
      );
    },
  );
}


/// CSS `text-wrap: balance`: the same number of lines, in the narrowest box that still holds them.
class BalancedText extends StatelessWidget {
  const BalancedText(this.text, {super.key, required this.style, this.textAlign = TextAlign.start, this.spans});
  final String text;
  final TextStyle style;
  final TextAlign textAlign;
  /// Rich text (a title with its `<em>`): drawn and measured instead of [text].
  final List<InlineSpan>? spans;
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final scaler = MediaQuery.textScalerOf(context);
        final span = TextSpan(text: spans == null ? text : null, style: style, children: spans);
        int lines(double w) {
          final tp = TextPainter(text: span, textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: w);
          final n = tp.computeLineMetrics().length;
          tp.dispose();
          return n;
        }
        final max = c.maxWidth;
        final target = lines(max);
        var width = max;
        if (target > 1 && max.isFinite) {
          var lo = max / target, hi = max;
          while (hi - lo > .5) {
            final mid = (lo + hi) / 2;
            if (lines(mid) <= target) { hi = mid; } else { lo = mid; }
          }
          width = hi;
        }
        final align = switch (textAlign) { TextAlign.center => Alignment.topCenter, TextAlign.right || TextAlign.end => Alignment.topRight, _ => Alignment.topLeft };
        final line = scaler.scale(style.fontSize ?? 14) * (style.height ?? 1.2);
        return Align(alignment: align, child: SizedBox(width: width + .5, height: target * line,
            child: OverflowBox(alignment: Alignment.topLeft, maxHeight: double.infinity, child: Text.rich(span, textAlign: textAlign))));
      });
}

/// PaperIcon: 24px grid, stroke 2, round caps.
Widget paperIcon(String body, {double size = 18, Color color = const Color(0xFF0B1630), double stroke = 2}) {
  final hex = '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
  return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="$hex" stroke-width="$stroke" stroke-linecap="round" stroke-linejoin="round">$body</svg>',
      width: size, height: size);
}
const paperIconMail = '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M4 8l8 6 8-6"/>';
const paperIconCal = '<rect x="4" y="5" width="16" height="15" rx="3"/><path d="M8 3v4M16 3v4M4 10h16"/>';
const paperIconExt = '<path d="M7 17L17 7M9 7h8v8"/>';

/// `.btn`: a 52px pill, 26px sides, 16px semibold, the icon 10px before the label. `.btn-paper` is white on the paper shadow.
class PaperBtn extends StatelessWidget {
  const PaperBtn(this.label, {super.key, required this.onTap, this.icon, this.trailing, this.blue = false, this.small = false, this.grad = false});
  /// `.btn-grad`: blue-600, blue-500 at 55%, emerald-500 at 100deg.
  final bool grad;
  final String label;
  final VoidCallback onTap;
  final String? icon, trailing;
  final bool blue, small;
  @override
  Widget build(BuildContext context) {
    final fg = blue || grad ? Colors.white : const Color(0xFF0B1630);
    return PaPressable(
      onTap: onTap,
      child: Container(
        height: small ? 44 : 52,
        padding: EdgeInsets.symmetric(horizontal: small ? 18 : 26),
        decoration: BoxDecoration(
          color: blue || grad ? null : Colors.white,
          gradient: grad
              ? const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100), colors: [Color(0xFF2563EB), Color(0xFF3B82F6), Color(0xFF10B981)], stops: [0, .55, 1])
              : blue ? const LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF1D4ED8)]) : null,
          borderRadius: BorderRadius.circular(999),
          boxShadow: grad
              ? const [BoxShadow(color: Color(0xA62563EB), blurRadius: 30, spreadRadius: -12, offset: Offset(0, 14))]
              : const [
                  BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
                  BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
                ],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[paperIcon(icon!, color: fg), const SizedBox(width: 10)],
          Text(label, style: PaType.text(small ? 15 : 16, weight: FontWeight.w600, color: fg, height: 1)),
          if (trailing != null) ...[const SizedBox(width: 10), paperIcon(trailing!, color: fg)],
        ]),
      ),
    );
  }
}


/// SiteFooter: the brand with the tagline and the socials, the site's pages, the legal links, the copyright,
/// over a faint top wash and a giant fading CVISOR.
class SiteFooter extends ConsumerWidget {
  const SiteFooter({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String f(String k) => d.t('footer.$k');
    String n(String k) => d.t('siteNav.$k');
    const slate600 = Color(0xFF475569), slate900 = Color(0xFF0F172A);
    final link = PaType.text(14, color: slate600, height: 20 / 14);
    final head = PaType.text(14, weight: FontWeight.w600, color: slate900, height: 20 / 14);
    final width = MediaQuery.sizeOf(context).width;
    Widget links(String title, List<(String, VoidCallback)> items) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: head),
          const SizedBox(height: 12),
          for (final (i, (label, onTap)) in items.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            PaPressable(onTap: onTap, child: Text(label, style: link)),
          ],
        ]);
    Widget social(IconData icon, String label, String url) => Semantics(
          link: true,
          label: label,
          child: PaPressable(onTap: () => openExternal(url), child: Container(
            width: 44, height: 44,
            decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
            child: Icon(icon, size: 18, color: const Color(0xFF334155)),
          )),
        );
    final giant = (width * .22).clamp(0.0, 208.0);
    // `.nx-theme` paints the page ground: the footer covers whatever glows sit behind it.
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const _FooterWaves(),
      ColoredBox(color: const Color(0xFFF8FAFF), child: Stack(children: [
      // the top wash: blue then emerald, barely there
      const Positioned(left: 0, right: 0, top: 0, height: 160, child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter,
          colors: [Color(0x003B82F6), Color(0x063B82F6), Color(0x0810B981), Color(0x0010B981)], stops: [0, .38, .64, 1])))),
      Positioned.fill(child: IgnorePointer(child: Center(child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x1F2563EB), Color(0x002563EB)])
            .createShader(Rect.fromLTWH(0, 0, r.width, r.height)),
        child: Text('CVISOR', maxLines: 1, softWrap: false, style: PaType.disp(giant, height: .8, tracking: -.05)
            .copyWith(fontVariations: [const FontVariation('wght', 800), const FontVariation('wdth', 100), FontVariation('opsz', giant.clamp(12, 96).toDouble())])),
      )))),
      Padding(
        padding: EdgeInsets.fromLTRB(20, 48, 20, 20 + MediaQuery.paddingOf(context).bottom),
        child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1152), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Align(alignment: Alignment.centerLeft, child: PaPressable(
            onTap: () => context.go('/'), scale: .98, semanticLabel: n('home'),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              SizedBox(width: 44, height: 44, child: Transform.scale(scale: 1.4, child: Center(child: const LogoBulb()))),
              const SizedBox(width: 12),
              const SiteWordmark(),
            ]),
          )),
          const SizedBox(height: 16),
          Align(alignment: Alignment.centerLeft, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 384),
              child: Text(f('tagline'), style: PaType.text(14, color: slate600, height: 1.625)))),
          const SizedBox(height: 16),
          Row(children: [
            social(PhosphorIconsRegular.instagramLogo, f('instagramLabel'), 'https://www.instagram.com/cvisor.ro'),
            const SizedBox(width: 12),
            social(PhosphorIconsRegular.tiktokLogo, f('tiktokLabel'), 'https://www.tiktok.com/@cvisor'),
            const SizedBox(width: 12),
            social(PhosphorIconsRegular.linkedinLogo, f('linkedinLabel'), 'https://www.linkedin.com/company/cvisor/'),
          ]),
          const SizedBox(height: 32),
          links(f('ecosystem'), [
            for (final (href, key) in const [('/', 'howItWorks'), ('/evenimente', 'events'), ('/about', 'about'), ('/studies', 'studies'), ('/contact', 'contact')])
              (n(key), () => context.go(href)),
            (f('cityEvents'), () => context.go('/evenimente')),
            (f('partners'), () => context.go('/parteneri')),
            (n('register'), () => context.go('/register')),
          ]),
          const SizedBox(height: 32),
          links(f('legal'), [
            (f('terms'), () => context.go('/termeni')),
            (f('gdpr'), () => context.go('/gdpr')),
            (f('cookies'), () => context.go('/cookies')),
            // No consent banner in the app: the preferences are explained on the cookie policy page.
            (f('cookiePreferences'), () => context.go('/cookies')),
          ]),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.only(top: 16),
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE2E8F0)))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('© ${DateTime.now().year} CVISOR. ${f('copyright')}', style: link),
              const SizedBox(height: 8),
              Text.rich(TextSpan(style: link, children: [
                TextSpan(text: '${f('madeWith')} '),
                const TextSpan(text: '♥', style: TextStyle(color: Color(0xFF10B981))),
                TextSpan(text: ' ${f('forStudents')}'),
              ])),
            ]),
          ),
        ]))),
      ),
    ])),
    ]);
  }
}

/// PaperFooter.tsx places three moving waves before the footer's torn top edge.
class _FooterWaves extends StatelessWidget {
  const _FooterWaves();

  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: SizedBox(
    height: 280,
    child: PaperEased(
      scroll: Scrollable.maybeOf(context)?.position,
      target: (context) {
        final top = paperScreenTop(context.findRenderObject());
        if (top == null) return null;
        final viewport = MediaQuery.sizeOf(context).height;
        return (((viewport - top - 10) / (viewport * .6)).clamp(0.0, 1.0), top + 280 < 0 || top > viewport);
      },
      builder: (context, reveal) => Flow(
        delegate: _FooterWaveLayout(reveal),
        children: [
          for (final part in ['wa', 'wb', 'wc', 'edge'])
            SvgPicture.asset('assets/images/footer-$part.svg', fit: BoxFit.fill),
        ],
      ),
    ),
  ));
}

class _FooterWaveLayout extends FlowDelegate {
  _FooterWaveLayout(this.reveal);

  final double reveal;

  @override
  BoxConstraints getConstraintsForChild(int index, BoxConstraints constraints) =>
      BoxConstraints.tightFor(width: constraints.maxWidth, height: index == 3 ? 120 : 260);

  @override
  void paintChildren(FlowPaintingContext flow) {
    const travel = [140.0, 200.0, 260.0];
    for (var index = 0; index < travel.length; index++) {
      flow.paintChild(index, transform: Matrix4.translationValues(0, 80 + travel[index] * (1 - reveal), 0));
    }
    flow.paintChild(3, transform: Matrix4.translationValues(0, 200, 0));
  }

  @override
  bool shouldRepaint(_FooterWaveLayout oldDelegate) => oldDelegate.reveal != reveal;
}


/// `.paper`: white, radius 28, a hairline drop and a long soft one.
const paperDecoration = BoxDecoration(color: Colors.white, borderRadius: BorderRadius.all(Radius.circular(28)), boxShadow: [
  BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
  BoxShadow(color: Color(0x52172B63), blurRadius: 44, spreadRadius: -22, offset: Offset(0, 22)),
]);

/// `.vf`: four 30px corner marks, 3px strokes with an 8px joint, 12px outside the child.
class Viewfinder extends StatelessWidget {
  const Viewfinder({super.key, required this.child, this.color = const Color(0xFF2563EB)});
  final Widget child;
  final Color color;
  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        child,
        for (final (l, t) in const [(true, true), (false, true), (true, false), (false, false)])
          Positioned(left: l ? -12 : null, right: l ? null : -12, top: t ? -12 : null, bottom: t ? null : -12,
              child: CustomPaint(size: const Size(30, 30), painter: _ViewfinderCorner(color: color, left: l, top: t))),
      ]);
}

class _ViewfinderCorner extends CustomPainter {
  const _ViewfinderCorner({required this.color, required this.left, required this.top});
  final Color color;
  final bool left, top;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(left ? 0 : size.width, top ? 0 : size.height);
    canvas.scale(left ? 1 : -1, top ? 1 : -1);
    final path = Path()
      ..moveTo(1.5, size.height)
      ..lineTo(1.5, 8)
      ..arcToPoint(const Offset(8, 1.5), radius: const Radius.circular(6.5))
      ..lineTo(size.width, 1.5);
    canvas.drawPath(path, Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.restore();
  }
  @override
  bool shouldRepaint(covariant _ViewfinderCorner old) => old.color != color;
}


/// The app frame's ambient light: a blue glow off the top left, an emerald one on the right, both blurred.
class AppGlows extends StatelessWidget {
  const AppGlows({super.key});
  static Widget _glow(Color c) => DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(radius: .7071, colors: [c, c.withValues(alpha: c.a * .5), c.withValues(alpha: 0)], stops: const [0, .42, .9])));
  @override
  Widget build(BuildContext context) => IgnorePointer(child: ClipRect(child: Stack(clipBehavior: Clip.none, children: [
        Positioned(left: -192, top: -256, width: 736, height: 736, child: _glow(const Color(0x423B82F6))),
        Positioned(right: -224, top: 96, width: 672, height: 672, child: _glow(const Color(0x3310B981))),
      ])));
}
