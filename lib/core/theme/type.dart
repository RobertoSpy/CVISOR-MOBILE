import 'package:flutter/widgets.dart';
import 'tokens.dart';

/// Type of the web app: Bricolage Grotesque for headlines (800, condensed to width 78, tracking -.025em)
/// and Geist for text. Sizes and line heights are the CSS ones (paper-app.css).
abstract final class PaType {
  static const display = 'Bricolage Grotesque';
  static const sans = 'Geist';
  static const mono = 'Geist Mono';

  /// Tailwind's preflight sets `line-height: 1.5` on the document; every element without its own
  /// line-height inherits it. Rules written with the `font:` shorthand reset to the font's normal
  /// (Geist 1.3, Bricolage 1.2): pass [normalGeist] / [normalDisplay] there.
  static const inherit = 1.5;
  static const normalGeist = 1.3;
  static const normalDisplay = 1.2;

  /// `.disp` / h1-h3 inside `.pa`: font 800, font-stretch 78%, letter-spacing -.025em (.disp: -.02em).
  /// `.av` initials: the display face, 800, at its normal width (the avatar sets no font-stretch).
  // The initials inherit Tailwind's 1.5 body line height in React; always centred in their tile, so only the box grows.
  static TextStyle av(double size, {Color color = const Color(0xFFFFFFFF)}) => disp(size, height: 1.5, color: color, tracking: 0)
      .copyWith(fontVariations: [const FontVariation('wght', 800), const FontVariation('wdth', 100), FontVariation('opsz', size.clamp(12, 96).toDouble())]);

  static TextStyle disp(double size, {double? height = inherit, Color color = Pa.ink, double tracking = -0.025, FontWeight weight = FontWeight.w800}) => TextStyle(
        fontFamily: display,
        fontSize: size,
        height: height,
        fontWeight: weight,
        letterSpacing: size * tracking,
        color: color,
        fontVariations: [FontVariation('wght', weight.value.toDouble()), const FontVariation('wdth', 78), FontVariation('opsz', size.clamp(12, 96).toDouble())],
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// Body text (Geist).
  static TextStyle text(double size, {FontWeight weight = FontWeight.w400, Color? color, double? height = inherit, double tracking = 0}) => TextStyle(
        fontFamily: sans,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: tracking,
        fontVariations: [FontVariation('wght', weight.value.toDouble())],
        leadingDistribution: TextLeadingDistribution.even,
      );

  /// Labels set in Geist Mono, uppercase, tracked .08em (.mono / .eyebrow).
  static TextStyle monoLabel({double size = 11, Color color = Pa.soft, FontWeight weight = FontWeight.w600, double height = inherit}) => TextStyle(
        fontFamily: mono,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: size * 0.08,
        height: height,
        fontVariations: [FontVariation('wght', weight.value.toDouble())],
        leadingDistribution: TextLeadingDistribution.even,
      );

  // The fixed sizes of paper-app.css.
  /// `.num`: font-variant-numeric: tabular-nums.
  static TextStyle num(TextStyle s) => s.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  static TextStyle get h1 => disp(34, height: .95);                         // .h1, .ptitle
  static TextStyle get stitle => disp(30, height: .95);                     // .stitle (a screen next to its back button)
  static TextStyle get h2 => disp(22, height: 1.05);           // .h2
  static TextStyle get h3 => disp(20, height: 1.05);           // .h3
  static TextStyle get title => text(15, weight: FontWeight.w700, height: 1.3);   // .title
  static TextStyle get sub => text(13, color: Pa.muted, height: 1.4);             // .sub
  static TextStyle get hint => text(12, color: Pa.soft, height: 1.4);             // .hint
}
