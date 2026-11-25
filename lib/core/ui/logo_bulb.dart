import 'dart:math' as math;
import 'package:flutter/widgets.dart';

/// The CVISOR bulb as the site draws it: next/image sends a q75 WebP sized to the slot (32 px wide on a normal screen,
/// 48 px at 2x) instead of the 720 px original, and the browser shrinks that. Shrinking the 720 px original by 30x
/// instead leaves every edge of the bulb different, on almost every screen. Same files, same steps.
class LogoBulb extends StatelessWidget {
  const LogoBulb({super.key, this.width = 24, this.height = 38});
  final double width, height;
  @override
  Widget build(BuildContext context) {
    final px = width * math.min(MediaQuery.devicePixelRatioOf(context), 2.0);
    final asset = px <= 32 ? 'assets/images/logo-bulb-32.webp' : px <= 48 ? 'assets/images/logo-bulb-48.webp' : 'assets/images/logo-bulb.png';
    return Image.asset(asset, width: width, height: height, fit: BoxFit.contain);
  }
}
