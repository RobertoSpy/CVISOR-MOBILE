import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/celebration.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/widgets.dart';
import '../common/badges.dart';

// shared/components/modals/BadgeUnlockModal.tsx and SeasonRewardModal.tsx: centred white cards over the
// dimmed page, with confetti over them. The cards, texts and buttons are the same as on the web.

const _slate50 = Color(0xFFF8FAFC);
const _slate100 = Color(0xFFF1F5F9);
const _slate400 = Color(0xFF94A3B8);
const _slate500 = Color(0xFF64748B);
const _slate600 = Color(0xFF475569);
const _slate700 = Color(0xFF334155);
const _slate900 = Color(0xFF0F172A);
const _gray500 = Color(0xFF6B7280);
const _gray900 = Color(0xFF111827);

Future<void> _showCard(BuildContext context, Widget Function(BuildContext) builder) => showGeneralDialog(
      context: context, useRootNavigator: true, barrierDismissible: true, barrierLabel: 'Închide', barrierColor: const Color(0x99000000),
      transitionDuration: Motion.of(context, const Duration(milliseconds: 300)),
      pageBuilder: (ctx, _, _) => Celebration(child: SafeArea(child: Center(child: Padding(padding: const EdgeInsets.all(16), child: Material(color: Colors.transparent, child: builder(ctx)))))),
      transitionBuilder: (ctx, a, _, child) {
        final v = Curves.easeOutBack.transform(a.value.clamp(0, 1));
        return Opacity(opacity: a.value, child: Transform.translate(offset: Offset(0, 20 * (1 - v)), child: Transform.scale(scale: .8 + .2 * v, child: child)));
      },
    );

Widget _closeButton(VoidCallback onTap) => PaPressable(
      onTap: onTap, semanticLabel: 'Închide', scale: .9,
      child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFE2E8F0))),
          child: const Icon(Icons.close_rounded, size: 18, color: _slate700)),
    );

/// BadgeUnlockModal: the medallion, "Nivel Nou!", the badge's name in a pill, the message, "Continuă".
Future<void> showBadgeUnlock(BuildContext context, {String? code, required String emoji, required String name, required String message}) => _showCard(context, (ctx) => ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 448),
      child: Container(
        padding: const EdgeInsets.all(32),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(32),
            boxShadow: const [BoxShadow(color: Color(0x801E3A8A), blurRadius: 50, spreadRadius: -12, offset: Offset(0, 25))]),
        child: Stack(clipBehavior: Clip.none, children: [
          Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: CelebrationMedal(child: code != null ? BadgeMedallion(code: code, size: 112) : Text(emoji, style: const TextStyle(fontSize: 72))),
            ),
            CelebrationRise(delay: 450, child: Text(code != null && RegExp(r'^lvl\d+$', caseSensitive: false).hasMatch(code) ? 'Nivel Nou!' : 'Insignă nouă!', textAlign: TextAlign.center, style: PaType.disp(24, color: _gray900, height: 1.2))),
            const SizedBox(height: 8),
            CelebrationRise(delay: 600, child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(gradient: const LinearGradient(colors: [Color(0xFFEFF6FF), Color(0xFFEFF6FF)]), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFDBEAFE))),
              child: ShaderMask(
                blendMode: BlendMode.srcIn,
                shaderCallback: (r) => const LinearGradient(colors: [Color(0xFF2563EB), Color(0xFF2563EB)]).createShader(r),
                child: Text(name, style: PaType.text(18, weight: FontWeight.w700, color: Colors.white)),
              ),
            )),
            const SizedBox(height: 16),
            CelebrationRise(delay: 750, child: Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: Text(message, textAlign: TextAlign.center, style: PaType.text(14, weight: FontWeight.w500, color: _gray500)))),
            const SizedBox(height: 32),
            CelebrationRise(delay: 900, child: PaButton('Continuă', size: PaBtnSize.lg, block: true, onTap: () => Navigator.of(ctx).pop())),
          ]),
          Positioned(top: -16, right: -16, child: _closeButton(() => Navigator.of(ctx).pop())),
        ]),
      ),
    ));

/// SeasonRewardModal: the podium place of the past season, its badge and what it means.
Future<void> showSeasonReward(BuildContext context, Map<String, dynamic> reward) => _showCard(context, (ctx) => _SeasonReward(reward: reward));

class _SeasonReward extends StatefulWidget {
  const _SeasonReward({required this.reward});
  final Map<String, dynamic> reward;
  @override
  State<_SeasonReward> createState() => _SeasonRewardState();
}

class _SeasonRewardState extends State<_SeasonReward> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.reward;
    final rank = toInt(r['rank']);
    final rank1 = rank == 1, rank2 = rank == 2;
    final title = rank1 ? (r['role'] == 'student' ? 'Campionul Sezonului!' : 'Organizația Sezonului!') : rank2 ? 'Vice-Campionul Sezonului!' : 'Podium de Excelență!';
    final subtitle = rank1 ? 'Locul 1 — Distincție Supremă de Leadership' : 'Locul $rank în Clasamentul Oficial';
    final emoji = str(r['badgeEmoji']).isNotEmpty ? str(r['badgeEmoji']) : rank1 ? '🥇' : rank2 ? '🥈' : '🥉';
    final badge = str(r['badgeName']).isNotEmpty ? str(r['badgeName']) : rank1 ? 'Campion de Sezon 🥇' : rank2 ? 'Vice-Campion Sezon 🥈' : 'Top 3 Sezon 🥉';
    final (List<Color> banner, Color fg, Color border) = rank1
        ? (const [Color(0xFFF59E0B), Color(0xFFFACC15), Color(0xFFF59E0B)], const Color(0xFF020617), const Color(0xFFFCD34D))
        : rank2
            ? (const [Color(0xFFCBD5E1), Color(0xFFE2E8F0), Color(0xFFCBD5E1)], _slate900, const Color(0xFFCBD5E1))
            : (const [Color(0xFFD97706), Color(0xFFFB923C), Color(0xFFD97706)], Colors.white, const Color(0xFFFB923C));
    final glow = rank1 ? const Color(0x4DFBBF24) : rank2 ? const Color(0x4DCBD5E1) : const Color(0x4DD97706);

    Future<void> share() async {
      final text = '🏆 Am obținut Locul $rank în ${r['seasonName']} pe CVISOR cu un scor de ${r['score']} puncte!';
      final url = Env.siteBase;
      try {
        await SharePlus.instance.share(ShareParams(title: 'CVISOR — $title', text: '$text\n$url'));
      } catch (_) {
        await Clipboard.setData(ClipboardData(text: '$text\n$url'));
        if (!mounted) return;
        setState(() => _copied = true);
        Future.delayed(const Duration(seconds: 3), () { if (mounted) setState(() => _copied = false); });
      }
    }

    Widget why(String strong, String rest) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('✓', style: PaType.text(12, weight: FontWeight.w700, color: Pa.e500)),
            const SizedBox(width: 8),
            Expanded(child: Text.rich(TextSpan(style: PaType.text(12, weight: FontWeight.w500, color: _slate600), children: [
              TextSpan(text: strong, style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
              TextSpan(text: ' $rest'),
            ]))),
          ]),
        );

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: 512, maxHeight: MediaQuery.sizeOf(context).height * .9),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(40), border: Border.all(color: _slate100),
            boxShadow: const [BoxShadow(color: Color(0x66082F49), blurRadius: 50, spreadRadius: -12, offset: Offset(0, 25))]),
        child: Stack(children: [
          Positioned(left: -96, top: -96, child: Container(width: 288, height: 288, decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: glow, blurRadius: 64, spreadRadius: 20)]))),
          Positioned(right: -96, bottom: -96, child: Container(width: 288, height: 288, decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [BoxShadow(color: glow, blurRadius: 64, spreadRadius: 20)]))),
          SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const SizedBox(height: 8),
              Stack(clipBehavior: Clip.none, children: [
                Container(width: 112, height: 112, alignment: Alignment.center,
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: _slate50, width: 4),
                        boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 25, spreadRadius: -5, offset: Offset(0, 20))]),
                    child: Text(emoji, style: const TextStyle(fontSize: 70))),
                if (rank1) const Positioned(top: -14, right: 4, child: Text('👑', style: TextStyle(fontSize: 24))),
              ]),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(color: _slate100, borderRadius: BorderRadius.circular(999)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.workspace_premium_rounded, size: 14, color: Color(0xFFF59E0B)),
                  const SizedBox(width: 6),
                  Text(str(r['seasonName']).toUpperCase(), style: PaType.text(12, weight: FontWeight.w900, color: _slate700, tracking: .6)),
                ]),
              ),
              const SizedBox(height: 8),
              Text(title, textAlign: TextAlign.center, style: PaType.disp(24, color: _slate900, height: 1.2)),
              const SizedBox(height: 4),
              Text(subtitle, textAlign: TextAlign.center, style: PaType.text(12, weight: FontWeight.w700, color: _slate500)),
              const SizedBox(height: 20),
              Container(
                width: double.infinity, padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(gradient: LinearGradient(colors: banner), borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
                child: Column(children: [
                  Text('DISTINCȚIE OFICIALĂ ATRIBUITĂ', textAlign: TextAlign.center, style: PaType.text(12, weight: FontWeight.w900, color: fg.withValues(alpha: .8), tracking: 1.2)),
                  const SizedBox(height: 2),
                  Text(badge, textAlign: TextAlign.center, style: PaType.text(18, weight: FontWeight.w900, color: fg)),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(12)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('Punctaj Final:  ', style: PaType.text(12, weight: FontWeight.w900, color: _slate900)),
                      AnimatedNumberText('${r['score']} puncte', style: PaType.text(14, weight: FontWeight.w900, color: const Color(0xFF2563EB))),
                    ]),
                  ),
                ]),
              ),
              const SizedBox(height: 20),
              Container(
                width: double.infinity, padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: _slate50, borderRadius: BorderRadius.circular(16), border: Border.all(color: _slate100)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.star_rounded, size: 12, color: Color(0xFFEAB308)),
                    const SizedBox(width: 6),
                    Expanded(child: Text('CE ÎNSEAMNĂ ACEST REZULTAT PE CVISOR:', style: PaType.text(12, weight: FontWeight.w900, color: _slate400, tracking: .6))),
                  ]),
                  const SizedBox(height: 2),
                  why('Insignă Oficială pe CV:', 'Distincția a fost adăugată permanent pe profilul tău public.'),
                  why('Înregistrat în Galeria de onoare:', 'Rămâi înscris în Istoricul Sezoanelor din platformă.'),
                  why('Recunoaștere & Vizibilitate:', 'Statut de excelență apreciat de organizații și universități.'),
                ]),
              ),
              const SizedBox(height: 24),
              PaButton(_copied ? 'Link Copiat în Clipboard!' : 'Distribuie Realizarea', icon: _copied ? 'check' : 'share', block: true, onTap: share),
              const SizedBox(height: 12),
              PaButton('Mulțumesc! 🎉', block: true, onTap: () => Navigator.of(context).pop()),
            ]),
          ),
          Positioned(top: 16, right: 16, child: _closeButton(() => Navigator.of(context).pop())),
        ]),
      ),
    );
  }
}
