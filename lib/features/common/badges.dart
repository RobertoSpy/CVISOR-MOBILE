import 'package:flutter/material.dart';
import 'package:phosphor_icons/phosphor_icons.dart';

// shared/lib/gamification.ts (badge names and descriptions) and shared/components/profile/BadgeMedallion.tsx.

const _levelFeature = ['Level 1', 'Level 2', 'Level 3', 'Level 4', 'Level 5'];

const achievementBadges = {
  'apply_0': ('Primul Pas', '📝'), 'apply_1': ('Aplicant Activ', '📋'), 'apply_2': ('Voluntar Dedicat', '🏆'),
  'follow_0': ('Primul Follow', '👋'), 'follow_1': ('Conectat', '🤝'), 'follow_2': ('Social Pro', '🌐'),
  'post_opp_0': ('Prima Oportunitate', '🚀'), 'post_opp_1': ('Activ în Comunitate', '🌟'), 'post_opp_2': ('Lider Activ', '👑'),
};

const _enNames = {
  'apply_0': 'First Step', 'apply_1': 'Active Applicant', 'apply_2': 'Dedicated Volunteer',
  'follow_0': 'First Follow', 'follow_1': 'Connected', 'follow_2': 'Social Pro',
  'post_opp_0': 'First Opportunity', 'post_opp_1': 'Community Active', 'post_opp_2': 'Active Leader',
  'lvl1': 'Level 1', 'lvl2': 'Level 2', 'lvl3': 'Level 3', 'lvl4': 'Level 4', 'lvl5': 'Level 5',
};

String badgeEmoji(String code) {
  if (RegExp(r'^leader_student_lvl\d+$', caseSensitive: false).hasMatch(code)) return '🥇';
  if (RegExp(r'^leader_org_lvl\d+$', caseSensitive: false).hasMatch(code)) return '🏆';
  final a = achievementBadges[code];
  if (a != null) return a.$2;
  return const {'lvl1': '🌱', 'lvl2': '🌿', 'lvl3': '🌳', 'lvl4': '🍎', 'lvl5': '👑'}[code] ?? '🎖️';
}

String badgeName(String code, {String? fallback, String locale = 'ro'}) {
  final ls = RegExp(r'^leader_student_lvl(\d+)$', caseSensitive: false).firstMatch(code);
  final lo = RegExp(r'^leader_org_lvl(\d+)$', caseSensitive: false).firstMatch(code);
  if (locale == 'en') {
    if (ls != null) return 'Season ${ls[1]} Leader';
    if (lo != null) return 'Season ${lo[1]} Top Org';
    if (_enNames[code] != null) return _enNames[code]!;
  }
  if (ls != null) return 'Lider Sezonul ${ls[1]}';
  if (lo != null) return 'Organizația Sezonului ${lo[1]}';
  final a = achievementBadges[code];
  if (a != null) return a.$1;
  final lvl = RegExp(r'^lvl([1-5])$').firstMatch(code);
  if (lvl != null) return _levelFeature[int.parse(lvl[1]!) - 1];
  if (fallback != null && fallback.trim().isNotEmpty) return fallback;
  return code.split('_').where((p) => p.isNotEmpty).map((p) => p[0].toUpperCase() + p.substring(1)).join(' ');
}

const _descRo = {
  'lvl1': 'Nivelul inițial al contului.',
  'lvl2': 'Nivel obținut prin folosirea a 50 de credite pentru această promovare.',
  'lvl3': 'Nivel obținut prin folosirea a 150 de credite pentru această promovare.',
  'lvl4': 'Nivel obținut prin folosirea a 400 de credite pentru această promovare.',
  'lvl5': 'Nivel obținut prin folosirea a 1000 de credite pentru această promovare.',
  'apply_0': 'Acordat la trimiterea primei aplicații oficiale către o oportunitate pe platformă.',
  'apply_1': 'Acordat pentru atingerea pragului de 10 aplicații și implicare activă în comunitate.',
  'apply_2': 'Acordat pentru atingerea pragului de 30 de aplicații — dedicare și perseverență excepțională.',
  'follow_0': 'Acordat la prima organizație universitară urmărită în rețea.',
  'follow_1': 'Acordat la atingerea pragului de 10 organizații urmărite.',
  'follow_2': 'Acordat la atingerea pragului de 30 de organizații urmărite.',
  'post_opp_0': 'Acordat la publicarea primei oportunități în cadrul platformei.',
  'post_opp_1': 'Acordat la publicarea a 10 oportunități; întâlnirile interne sunt excluse.',
  'post_opp_2': 'Acordat la publicarea a 30 de oportunități; întâlnirile interne sunt excluse.',
};

const _descEn = {
  'lvl1': 'The initial account level.',
  'lvl2': 'Level earned by spending 50 credits on this upgrade.',
  'lvl3': 'Level earned by spending 150 credits on this upgrade.',
  'lvl4': 'Level earned by spending 400 credits on this upgrade.',
  'lvl5': 'Level earned by spending 1000 credits on this upgrade.',
  'apply_0': 'Awarded upon submitting your first official opportunity application on CVISOR.',
  'apply_1': 'Awarded for reaching 10 submitted applications and active community participation.',
  'apply_2': 'Awarded for reaching 30 submitted applications — outstanding dedication and perseverance.',
  'follow_0': 'Awarded upon following your first university partner organization.',
  'follow_1': 'Awarded upon following 10 organizations.',
  'follow_2': 'Awarded upon following 30 organizations.',
  'post_opp_0': 'Awarded upon publishing the first community opportunity on CVISOR.',
  'post_opp_1': 'Awarded upon publishing 10 opportunities; internal meetings are excluded.',
  'post_opp_2': 'Awarded upon publishing 30 opportunities; internal meetings are excluded.',
};

String badgeDescription(String code, {String? fallback, String locale = 'ro'}) {
  final en = locale == 'en';
  final ls = RegExp(r'^leader_student_lvl(\d+)$', caseSensitive: false).firstMatch(code);
  if (ls != null) {
    return en ? 'Rank #1 distinction awarded in the official CVISOR Student Leaderboard for Season ${ls[1]}.'
        : 'Distincție de excelență: Locul 1 în clasamentul oficial al studenților în Sezonul ${ls[1]}.';
  }
  final lo = RegExp(r'^leader_org_lvl(\d+)$', caseSensitive: false).firstMatch(code);
  if (lo != null) {
    return en ? 'Rank #1 distinction awarded in the official CVISOR Organization Leaderboard for Season ${lo[1]}.'
        : 'Distincție de excelență: Locul 1 în clasamentul oficial al organizațiilor în Sezonul ${lo[1]}.';
  }
  final m = (en ? _descEn : _descRo)[code];
  if (m != null) return m;
  if (fallback != null && fallback.trim().isNotEmpty) return fallback;
  return en ? 'Verified achievement badge recognized and issued via the CVISOR platform.' : 'Insignă de realizare recunoscută și emisă oficial prin platforma CVISOR.';
}

// Tailwind colours used by the medallions.
const _c = {
  'emerald-300': Color(0xFF6EE7B7), 'emerald-400': Color(0xFF34D399), 'emerald-500': Color(0xFF10B981), 'emerald-600': Color(0xFF059669),
  'teal-300': Color(0xFF6EE7B7), 'teal-400': Color(0xFF34D399), 'cyan-500': Color(0xFF3B82F6), 'cyan-600': Color(0xFF2563EB),
  'sky-300': Color(0xFF93C5FD), 'sky-500': Color(0xFF3B82F6), 'blue-300': Color(0xFF93C5FD), 'blue-500': Color(0xFF3B82F6), 'blue-600': Color(0xFF2563EB), 'blue-700': Color(0xFF1D4ED8),
  'violet-300': Color(0xFFC4B5FD), 'violet-500': Color(0xFF8B5CF6), 'indigo-500': Color(0xFF3B82F6), 'indigo-600': Color(0xFF2563EB), 'indigo-700': Color(0xFF1D4ED8),
  'amber-100': Color(0xFFFEF3C7), 'amber-200': Color(0xFFFDE68A), 'amber-300': Color(0xFFFCD34D), 'amber-400': Color(0xFFFBBF24), 'amber-500': Color(0xFFF59E0B), 'amber-600': Color(0xFFD97706),
  'rose-300': Color(0xFFFDA4AF), 'rose-400': Color(0xFFFB7185), 'pink-500': Color(0xFFEC4899), 'pink-600': Color(0xFFDB2777),
  'fuchsia-300': Color(0xFFF0ABFC), 'fuchsia-500': Color(0xFFD946EF), 'fuchsia-700': Color(0xFFA21CAF), 'purple-700': Color(0xFF7E22CE),
  'orange-300': Color(0xFFFDBA74), 'orange-400': Color(0xFFFB923C), 'orange-500': Color(0xFFF97316), 'orange-600': Color(0xFFEA580C),
};

typedef _Style = (IconData, String, String, String, String, String);

const Map<String, _Style> _styles = {
  'lvl1': (PhosphorIconsFill.leaf, 'emerald-300', 'emerald-600', 'emerald-400', 'emerald-600', 'emerald-500'),
  'lvl2': (PhosphorIconsFill.plant, 'teal-300', 'cyan-600', 'teal-400', 'cyan-600', 'cyan-500'),
  'lvl3': (PhosphorIconsFill.tree, 'sky-300', 'blue-700', 'sky-500', 'blue-700', 'blue-500'),
  'lvl4': (PhosphorIconsFill.medal, 'violet-300', 'indigo-700', 'violet-500', 'indigo-700', 'violet-500'),
  'lvl5': (PhosphorIconsFill.crownSimple, 'amber-200', 'amber-600', 'amber-400', 'amber-600', 'amber-500'),
  'apply_0': (PhosphorIconsFill.notePencil, 'sky-300', 'blue-600', 'sky-500', 'blue-600', 'sky-500'),
  'apply_1': (PhosphorIconsFill.clipboardText, 'blue-300', 'indigo-700', 'blue-500', 'indigo-700', 'indigo-500'),
  'apply_2': (PhosphorIconsFill.trophy, 'amber-200', 'amber-600', 'amber-400', 'amber-600', 'amber-500'),
  'follow_0': (PhosphorIconsFill.handWaving, 'rose-300', 'pink-600', 'rose-400', 'pink-600', 'pink-500'),
  'follow_1': (PhosphorIconsFill.handshake, 'fuchsia-300', 'fuchsia-700', 'fuchsia-500', 'fuchsia-700', 'fuchsia-500'),
  'follow_2': (PhosphorIconsFill.globeHemisphereWest, 'violet-300', 'purple-700', 'violet-500', 'purple-700', 'violet-500'),
  'post_opp_0': (PhosphorIconsFill.rocketLaunch, 'orange-300', 'orange-600', 'orange-400', 'orange-600', 'orange-500'),
  'post_opp_1': (PhosphorIconsFill.star, 'amber-200', 'orange-500', 'amber-400', 'orange-500', 'amber-500'),
  'post_opp_2': (PhosphorIconsFill.crownSimple, 'amber-200', 'amber-600', 'amber-400', 'amber-600', 'amber-500'),
};
const _Style _leader = (PhosphorIconsFill.trophy, 'amber-100', 'amber-500', 'amber-300', 'amber-600', 'amber-500');
const _Style _fallback = (PhosphorIconsFill.sealCheck, 'blue-300', 'blue-700', 'blue-500', 'indigo-600', 'blue-500');

/// BadgeMedallion: a metallic medallion (rim and face gradients, a shine, the white vector icon).
class BadgeMedallion extends StatelessWidget {
  const BadgeMedallion({super.key, required this.code, this.size = 52});
  final String code;
  /// sm 36, md 52, lg 64, xl 112
  final double size;
  @override
  Widget build(BuildContext context) {
    final s = _styles[code] ?? (RegExp(r'^leader_(student|org)_lvl\d+$', caseSensitive: false).hasMatch(code) ? _leader : _fallback);
    final (icon, rim1, rim2, face1, face2, glow) = s;
    const br = (Alignment.topLeft, Alignment.bottomRight);
    return Container(
      width: size, height: size, padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: br.$1, end: br.$2, colors: [_c[rim1]!, _c[rim2]!]),
          boxShadow: [BoxShadow(color: _c[glow]!.withValues(alpha: .3), blurRadius: 15, spreadRadius: -3, offset: const Offset(0, 10)),
            BoxShadow(color: _c[glow]!.withValues(alpha: .3), blurRadius: 6, spreadRadius: -4, offset: const Offset(0, 4))]),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(begin: br.$1, end: br.$2, colors: [_c[face1]!, _c[face2]!]),
            border: Border.all(color: Colors.white.withValues(alpha: .3))),
        child: Stack(alignment: Alignment.center, children: [
          Positioned(left: 0, right: 0, top: 0, height: (size - 6) / 2, child: Container(
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x59FFFFFF), Color(0x00FFFFFF)])))),
          Icon(icon, size: (size - 6) * .52, color: Colors.white, shadows: const [Shadow(color: Color(0x59000000), blurRadius: 2, offset: Offset(0, 1))]),
        ]),
      ),
    );
  }
}
