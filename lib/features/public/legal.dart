
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/session.dart';
import '../../core/ui/shell.dart' show PaBack;
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../settings/settings_pages.dart' show CookiesScreen;
import 'site_page.dart';

/// React LegalDocument: one renderer, dictionaries provide terms, privacy and cookie documents.
class PublicLegalScreen extends ConsumerWidget {
  const PublicLegalScreen({super.key, required this.kind});
  final String kind;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final p = asMap(d.node('pages.$kind'));
    final sections = asList(p['sections']);
    // The web pages split the dictionary heading: the gradient word is the part after "(" (GDPR) or "&" (terms).
    final heading = str(p['heading']);
    String title = heading;
    String? highlight;
    if (kind == 'cookies') {
      highlight = str(p['highlight']);
    } else if (kind == 'gdpr') {
      title = heading.split('(').first.trim();
      if (heading.contains('(')) highlight = 'GDPR';
    } else {
      final parts = heading.split('&');
      title = parts.first.trim();
      final rest = parts.skip(1).join('&').trim();
      if (rest.isNotEmpty) highlight = rest;
    }
    const slate600 = Color(0xFF475569), slate700 = Color(0xFF334155), slate900 = Color(0xFF0F172A);
    final wide = MediaQuery.sizeOf(context).width >= 640;
    final h2 = PaType.disp(20, weight: FontWeight.w600, height: 28 / 20, color: slate900);
    final body = PaType.text(wide ? 17 : 16, height: 1.75, color: slate700);
    // The way back sits above the opener without moving it (React LegalBack: absolute, 76px from the top):
    // the page starts there and the 44px button plus 8px bring the title back to 128.
    return PublicPage(ribbon: true, tail: 130, top: 76,
      maxWidth: 1152,
      children: [
        // The opener sits on the Aurora, which fills the whole header band (the page's 20px gutters and 128px top are inside it).
        Stack(
          clipBehavior: Clip.none,
          children: [
            const Positioned(left: -20, right: -20, top: -76, bottom: 0, child: RepaintBoundary(child: _Aurora())),
            // Phones have no browser back: these pages are opened from Settings, the sign-up form and the footer.
            // It sits above the Aurora, which is painted first.
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Align(alignment: Alignment.centerLeft, child: PaBack(href: ref.watch(sessionProvider).signedIn ? '/settings' : '/')),
              const SizedBox(height: 8),
              PublicTitle(title, highlight: highlight, meta: kind == 'cookies' ? str(p['updatedAt']) : null),
            ]),
          ],
        ),
        // nx-glass nx-card: white 85% to 60% at 160deg, 1px white border, 28 radius, blue lift shadow.
        Container(
          padding: EdgeInsets.all(wide ? 40 : 24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(160), colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFF)]),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: const Color(0xFFE3ECFF)),
            // A short shadow: a wide one over a card this tall is repainted on every scroll frame.
            boxShadow: const [BoxShadow(color: Color(0x1A2563EB), offset: Offset(0, 6), blurRadius: 16, spreadRadius: -8)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (str(p['intro']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 40),
                  child: Text(str(p['intro']), style: PaType.text(wide ? 20 : 18, color: slate900, height: wide ? 1.625 : 28 / 18)), // text-lg = 18/28; sm:text-xl leading-relaxed
                ),
              // Every section has its hairline and 32 px above its title; the intro's 40 px (or 40 between sections) sits above the line.
              for (final (i, section) in sections.indexed) ...[
                if (i > 0 || str(p['intro']).isNotEmpty)
                  Container(
                    margin: EdgeInsets.only(top: i > 0 ? 40 : 0),
                    padding: const EdgeInsets.only(top: 32),
                    decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xCCE2E8F0)))),
                    child: _section(h2, body, section, wide),
                  )
                else
                  _section(h2, body, section, wide),
              ],
              const SizedBox(height: 48),
              // The closing card: emerald-50 to blue-50, emerald-300/70 border, soft emerald glow.
              Container(
                padding: EdgeInsets.all(wide ? 32 : 24),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFECFDF5), Color(0xFFEFF6FF)]),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xB36EE7B7)),
                  boxShadow: const [BoxShadow(color: Color(0xB310B981), blurRadius: 40, spreadRadius: -18)],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (kind == 'cookies') ...[
                      Text(str(p['manageTitle']), style: h2.copyWith(fontWeight: FontWeight.w600)),
                      Text(str(p['manageText']), style: PaType.text(14, color: slate700, height: 20 / 14)),
                      const SizedBox(height: 16),
                      PaButton(
                        str(p['manageButton']),
                        onTap: () => showPaSheet(
                          context,
                          title: d.t('cookie.settingsTitle'),
                          builder: (_) => const CookiesScreen(embedded: true),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Text.rich(
                        TextSpan(style: PaType.text(14, color: slate600, height: 20 / 14), children: [
                          TextSpan(text: '${p['moreDetails'] ?? ''} '),
                          TextSpan(
                            text: str(p['gdprLink']),
                            style: PaType.text(14, weight: FontWeight.w500, color: Pa.b700, height: 20 / 14).copyWith(decoration: TextDecoration.underline, decorationColor: Pa.b700),
                            recognizer: _gdprTap(context),
                          ),
                          const TextSpan(text: '.'),
                        ]),
                      ),
                    ] else ...[
                      Text(str(p[kind == 'gdpr' ? 'dpoTitle' : 'questionsTitle']), style: h2),
                      Text(str(p[kind == 'gdpr' ? 'dpoText' : 'questionsText']), style: PaType.text(16, color: slate700, height: 1.75)),
                      const SizedBox(height: 24),
                      Text(str(p['updatedAt']), style: PaType.text(14, color: slate600, height: 20 / 14)),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section(TextStyle h2, TextStyle body, dynamic section, bool wide) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(str(section['title']), style: wide ? h2.copyWith(fontSize: 24, height: 32 / 24) : h2)),
          // React `h2.mb-3`.
          const SizedBox(height: 12),
          SelectableText(str(section['content']), style: body),
        ],
      );

  // A one-shot recognizer: the page is rebuilt rarely and the gesture holds no state.
  TapGestureRecognizer _gdprTap(BuildContext context) => TapGestureRecognizer()..onTap = () => context.push('/gdpr');
}

/// Aurora.tsx: a blue and an emerald glow, the faint 56px grid and a fade into the page ground at the bottom.
class _Aurora extends StatelessWidget {
  const _Aurora();
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ClipRect(
          child: Stack(children: [
            Positioned(left: -160, top: -160, width: 544, height: 544, child: _glow(const Color(0x4D60A5FA))),
            Positioned(right: -128, top: 40, width: 448, height: 448, child: _glow(const Color(0x4034D399))),
            const Positioned.fill(child: CustomPaint(painter: _GridPainter())),
            Positioned(
              left: 0, right: 0, bottom: 0, height: 160,
              child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Pa.ground.withValues(alpha: 0), Pa.ground]))),
            ),
          ]),
        ),
      );

  // The web blurs a disc by 120px; a radial gradient looks the same and costs no blur pass.
  static Widget _glow(Color c) => DecoratedBox(
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [c, c.withValues(alpha: c.a * .6), c.withValues(alpha: 0)], stops: const [0, .55, 1])),
      );
}

/// `.nx-grid`: 1px blue-600 at 7% every 56px, masked by an ellipse (opaque to 20%, gone by 72% of the farthest corner).
class _GridPainter extends CustomPainter {
  const _GridPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.saveLayer(rect, Paint());
    final line = Paint()..color = const Color(0x122563EB)..strokeWidth = 1;
    for (double x = 0.5; x < size.width; x += 56) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), line);
    }
    for (double y = 0.5; y < size.height; y += 56) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 2 * 1.4142, size.height / 2 * 1.4142);
    final mask = Paint()
      ..blendMode = BlendMode.dstIn
      ..shader = const RadialGradient(radius: 1, colors: [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)], stops: [0, .2, .72])
          .createShader(const Rect.fromLTRB(-1, -1, 1, 1));
    canvas.drawRect(const Rect.fromLTRB(-1, -1, 1, 1), mask);
    canvas.restore();
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}
