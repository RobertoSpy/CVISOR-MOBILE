import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import 'site_page.dart';
import '../common/profile_previews.dart';
import 'resource.dart';

class PublicOrganizationScreen extends StatelessWidget {
  const PublicOrganizationScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context) => PublicResource(
    path: '/api/organizations/public/${Uri.encodeComponent(id)}',
    // EventsPageShell: the paper hero (124px down), its 12px column padding, the ribbon and the footer.
    builder: (profile) => OrganizationProfilePreview(
      profile: profile,
      opportunities: asList(profile['opportunities']),
      backHref: '/parteneri',
      backLabel: 'Înapoi',
      onOpenOpportunity: (id) => context.push('/oportunitati/$id'),
      // The profile's own box (min-h-screen, px-3 pt-3 pb-16) paints a radial wash over the ribbon.
      paperFrame: (children) => PublicPage(ribbon: true, ribbonHeight: 1008, top: 124, side: 20, tail: 40, children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height),
          child: CustomPaint(
            painter: const _CornerWash(),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 64),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            ),
          ),
        ),
      ]),
    ),
  );
}

/// `bg-[radial-gradient(ellipse_at_top_right)] from-slate-50 via-slate-50 to-blue-50/40`: an ellipse
/// from the top right corner out to the farthest corner, interpolated premultiplied as CSS does.
class _CornerWash extends CustomPainter {
  const _CornerWash();

  @override
  void paint(Canvas canvas, Size size) {
    final rx = size.width * 1.4142135623730951, ry = size.height * 1.4142135623730951;
    const n = 8;
    final colors = <Color>[const Color(0xFFF8FAFC)], stops = <double>[0];
    for (var i = 0; i <= n; i++) {
      final t = i / n, a = 1 - .6 * t;
      // premultiplied mix of (248,250,252,1) and (239,246,255,.4), then un-premultiplied
      double ch(double from, double to) => ((from * (1 - t) + to * .4 * t) / a).clamp(0, 255);
      colors.add(Color.fromARGB((a * 255).round(), ch(248, 239).round(), ch(250, 246).round(), ch(252, 255).round()));
      stops.add(.5 + .5 * t);
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width, 0);
    canvas.scale(1, ry / rx);
    canvas.drawRect(Rect.fromLTWH(-size.width, 0, size.width, size.height * rx / ry),
        Paint()..shader = ui.Gradient.radial(Offset.zero, rx, colors, stops));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CornerWash oldDelegate) => false;
}
