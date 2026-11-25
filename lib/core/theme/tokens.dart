import 'dart:math' as math;
import 'package:flutter/material.dart';

/// The design tokens of the web app's signed-in theme ("Paper Tide"), one for one from
/// frontend/src/shared/components/app/paper-app.css (`.pa` custom properties). Keep the names.
abstract final class Pa {
  // Blue
  static const b50 = Color(0xFFEEF4FF);
  static const b100 = Color(0xFFDDE8FF);
  static const b200 = Color(0xFFC4D9FF);
  static const b300 = Color(0xFF97BDFF);
  static const b400 = Color(0xFF6A9FFC);
  static const b500 = Color(0xFF3F80F6);
  static const b600 = Color(0xFF2563EB);
  static const b700 = Color(0xFF1D4ED8);
  static const b800 = Color(0xFF1E40AF);
  static const b900 = Color(0xFF172F6E);
  // Emerald
  static const e50 = Color(0xFFECFDF5);
  static const e100 = Color(0xFFD1FAE5);
  static const e200 = Color(0xFFA7F3D0);
  static const e300 = Color(0xFF6EE7B7);
  static const e400 = Color(0xFF34D399);
  static const e500 = Color(0xFF10B981);
  static const e600 = Color(0xFF059669);
  static const e700 = Color(0xFF047857);
  static const e800 = Color(0xFF065F46);
  // Amber
  static const a50 = Color(0xFFFFF8E8);
  static const a200 = Color(0xFFFDE3A7);
  static const a500 = Color(0xFFF59E0B);
  static const a700 = Color(0xFFB45309);
  // Text and ground
  static const ink = Color(0xFF132A63);
  static const muted = Color(0xFF475A80);
  static const soft = Color(0xFF5B6C92);
  static const ground = Color(0xFFF3F6FB);
  static const tintBlue = Color(0xFFE8F0FF);
  static const tintEmerald = Color(0xFFDCF8EC);
  static const danger = Color(0xFFB42318);
  static const dangerBg = Color(0xFFFDF0F0);
  static const line = b100;
  static const white = Color(0xFFFFFFFF);
  /// --foreground of the app theme: the text colour `.card` / `.ui-card` set for everything inside them.
  static const foreground = Color(0xFF0F172A);

  /// --shadow: 0 2px 6px rgba(23,43,99,.06), 0 18px 36px -22px rgba(23,43,99,.32)
  static const shadow = [
    BoxShadow(color: Color(0x0F172B63), blurRadius: 6, offset: Offset(0, 2)),
    BoxShadow(color: Color(0x52172B63), blurRadius: 36, spreadRadius: -22, offset: Offset(0, 18)),
  ];

  /// .btn-blue: linear-gradient(100deg, b700 0%, b600 50%, e500 130%)
  /// The CSS runs to e500 at 130%, so the box ends on the colour 62.5% of the way from b600 to e500.
  static const brandGradient = LinearGradient(
    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100),
    colors: [b700, b600, Color(0xFF1899A9)], stops: [0, 0.5, 1],
  );

  /// .chip[aria-pressed=true]: linear-gradient(100deg, b700, b600 55%, e500)
  static const chipGradient = LinearGradient(
    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100),
    colors: [b700, b600, e500], stops: [0, 0.55, 1],
  );

  /// .scanbtn: linear-gradient(140deg, b700, b600 55%, e500)
  static const actionGradient = LinearGradient(
    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140),
    colors: [b700, b600, e500], stops: [0, 0.55, 1],
  );

  /// .btn-em: linear-gradient(100deg, e700, e500)
  static const emeraldGradient = LinearGradient(
    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(100), colors: [e700, e500],
  );

  /// .fill > span: linear-gradient(90deg, b600, e500)
  static const fillGradient = LinearGradient(colors: [b600, e500]);

  /// .word (the CVISOR wordmark): linear-gradient(95deg, b700 0%, b600 38%, e500 100%)
  static const wordGradient = LinearGradient(
    begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(95),
    colors: [b700, b600, e500], stops: [0, 0.38, 1],
  );

  /// .tag: linear-gradient(95deg, tint-blue, tint-emerald)
  static const tagGradient = LinearGradient(colors: [tintBlue, tintEmerald]);

  /// --ease: cubic-bezier(.22,1,.36,1)
  static const ease = Cubic(0.22, 1, 0.36, 1);

  /// The page column: 16px gutters, 640 max on phones (.pa .col).
  static const gutter = 16.0;
  static const colMax = 640.0;
}


/// CSS `linear-gradient(<angle>, ...)` on any box: the gradient line runs through the centre at the angle and is
/// |w·sin a| + |h·cos a| long (the corner-to-corner rule), which an `Alignment` pair cannot express on a non-square box.
/// Use it with `begin: centerLeft, end: centerRight`.
class CssGradientTransform extends GradientTransform {
  const CssGradientTransform(this.degrees);
  final double degrees;
  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) {
    final a = degrees * math.pi / 180;
    final dx = math.sin(a), dy = -math.cos(a);
    final length = bounds.width * dx.abs() + bounds.height * dy.abs();
    final c = bounds.center;
    return Matrix4.translationValues(c.dx, c.dy, 0) *
        Matrix4.rotationZ(math.atan2(dy, dx)) *
        Matrix4.diagonal3Values(bounds.width == 0 ? 1 : length / bounds.width, 1, 1) *
        Matrix4.translationValues(-c.dx, -c.dy, 0);
  }
}
