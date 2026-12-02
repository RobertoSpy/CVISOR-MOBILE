import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/widgets.dart';
import 'admin_home.dart' show refreshSignals;
import 'admin_sheets.dart';
import 'ak_kit.dart';

// app/(admin)/admin/create and platform.

// ── /admin/create ─────────────────────────────────────────────────────────────

const _types = [
  ('autodezvoltare', 'Autodezvoltare', 'Workshop, conferință sau program', 'LightbulbFlashLine', [Pa.b700, Pa.b500]),
  ('petrecere', 'Petrecere', 'Cu înscriere sau bilete', 'Music2Line', [Pa.a500, Ak.am400]),
  ('recrutare', 'Recrutare', 'Voluntari pentru echipa CVISOR', 'UserAddLine', [Pa.e700, Pa.e500]),
  ('anunt', 'Anunț', 'Informare pentru toată platforma', 'MegaphoneLine', [Pa.b600, Pa.e500]),
];

/// What the admin publishes as CVISOR (four kinds) or which account it opens.
class AdminCreateScreen extends ConsumerStatefulWidget {
  const AdminCreateScreen({super.key});
  @override
  ConsumerState<AdminCreateScreen> createState() => _AdminCreateScreenState();
}

class _AdminCreateScreenState extends ConsumerState<AdminCreateScreen> {
  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); }

  @override
  Widget build(BuildContext context) => AkPage(children: [
        const AkHead(title: 'Creează', lead: 'Ce publici din partea CVISOR sau ce cont deschizi'),
        AkSec(
          head: Row(children: [
            Flexible(child: Text('Publică din partea CVISOR', style: akDisp(22))),
            const SizedBox(width: 8),
            Semantics(label: 'Cont oficial', child: const AkIcon('VerifiedBadgeFill', size: 20, color: Pa.b600)),
          ]),
          children: [
            AkGrid(children: [
              for (final t in _types) PaPressable(
                onTap: () => context.push('/admin/publish?type=${t.$1}'), semanticLabel: t.$2, scale: .99,
                child: AkCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(width: 44, height: 44,
                        decoration: BoxDecoration(gradient: cssLinearGradient(140, const Size(44, 44), t.$5), borderRadius: BorderRadius.circular(14)),
                        child: Center(child: AkIcon(t.$4, size: 20, color: Colors.white))),
                    const SizedBox(height: 10),
                    Text(t.$2, style: PaType.text(16, weight: FontWeight.w600, color: Pa.ink, height: 1.5)), // .lbl 16/24
                    // span.sub inline after the block label: its lines take the card's 24px line box
                    Text(t.$3, style: akSub.copyWith(height: 24 / 13, leadingDistribution: TextLeadingDistribution.even)),
                  ]),
                ),
              ),
            ]),
            Text('Apare la studenți cu bifa de cont oficial. Ședințele interne nu există pentru contul CVISOR.', style: akHint),
          ],
        ),
        AkSec(
          head: Text('Cont nou', style: akDisp(22)),
          children: [
            AkList(children: [
              AkRow(onTap: () => showCreateOrganizationSheet(context), leading: const AkIco('Building2Line', tone: AkTone.em), title: 'Organizație',
                  sub: 'Asociație, ONG, companie sau instituție publică', chevron: true),
              AkRow(onTap: () => showCreateFacultySheet(context), leading: const AkIco('GraduationCapLine'), title: 'Facultate',
                  sub: 'Decanat sau toată universitatea', chevron: true),
            ]),
          ],
        ),
      ]);
}

// ── /admin/platform ───────────────────────────────────────────────────────────

const _links = [
  ('/admin/opportunities', 'Oportunități', 'Tot ce s-a publicat, cu statistici și participanți', 'Compass3Line', AkTone.blue),
  ('/admin/leadership', 'Sezoane și clasamente', 'Sezonul curent, istoric, campioni', 'TrophyLine', AkTone.am),
  ('/admin/rewards', 'Recompense și parteneri', 'Reduceri, linkuri de scanare, statistici', 'Gift2Line', AkTone.em),
  ('/admin/universities', 'Universități', 'Domenii de email și facultăți', 'GraduationCapLine', AkTone.blue),
  ('/admin/profile', 'Profilul oficial CVISOR', 'Ce văd utilizatorii la contul oficial', 'VerifiedBadgeLine', AkTone.blue),
  ('/settings', 'Setări', 'Cont, parolă, sesiuni, limbă', 'Settings3Line', AkTone.blue),
];

/// The rest of the admin's tools, and signing out.
class AdminPlatformScreen extends ConsumerStatefulWidget {
  const AdminPlatformScreen({super.key});
  @override
  ConsumerState<AdminPlatformScreen> createState() => _AdminPlatformScreenState();
}

class _AdminPlatformScreenState extends ConsumerState<AdminPlatformScreen> {
  bool _busy = false;
  String _error = '';

  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); }

  Future<void> _logout() async {
    setState(() { _busy = true; _error = ''; });
    try {
      await ref.read(sessionProvider.notifier).logout();
      if (mounted) context.go('/login');
    } catch (_) {
      if (mounted) setState(() { _error = 'Deconectarea nu a reușit. Încearcă din nou.'; _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) => AkPage(children: [
        const AkHead(title: 'Platformă'),
        AkList(children: [
          for (final l in _links) AkRow(onTap: () => context.push(l.$1), leading: AkIco(l.$4, tone: l.$5), title: l.$2, sub: l.$3, chevron: true),
        ]),
        if (_error.isNotEmpty) Semantics(liveRegion: true, child: AkAlert(_error)),
        AkButton(_busy ? 'Se iese…' : 'Ieși din cont', kind: AkBtnKind.ghost, block: true, icon: 'LogoutBoxRLine', enabled: !_busy, onTap: _logout),
      ]);
}
