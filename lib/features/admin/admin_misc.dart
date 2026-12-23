import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/session.dart';
import '../../core/ui/overlays.dart' show toast;
import 'admin_home.dart' show refreshSignals;
import 'admin_sheets.dart';
import 'ak_kit.dart';

// app/(admin)/admin/create and platform.

// ── /admin/create ─────────────────────────────────────────────────────────────

/// Which account the admin opens, and a note that CVISOR events are published from the association's account.
class AdminCreateScreen extends ConsumerStatefulWidget {
  const AdminCreateScreen({super.key});
  @override
  ConsumerState<AdminCreateScreen> createState() => _AdminCreateScreenState();
}

class _AdminCreateScreenState extends ConsumerState<AdminCreateScreen> {
  bool _pageLoaded = false;
  Map<String, dynamic>? _page;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    api.get('/api/admin/official-page').then((r) {
      if (!mounted) return;
      final org = asMap(r)['org'];
      setState(() {
        _pageLoaded = true;
        _page = org is Map ? asMap(org) : null;
      });
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final orgName = _page != null ? (str(_page!['name']).isNotEmpty ? str(_page!['name']) : 'aleasă') : '';
    return AkPage(children: [
      const AkHead(title: 'Creează', lead: 'Un eveniment sau un cont'),
      AkSec(head: Text('Eveniment', style: akDisp(22)), children: [
        AkList(children: [
          AkRow(onTap: () => context.push('/admin/publish'), leading: const AkIco('CalendarEventLine', tone: AkTone.am), title: 'Publică pentru o organizație',
              sub: 'Vezi ce are deja și adaugă un eveniment sau un anunț în numele ei', chevron: true),
        ]),
      ]),
      AkCard(
        padding: const EdgeInsets.all(14),
        child: Gap(gap: 6, children: [
          Text('Evenimentele CVISOR se postează din contul asociației', style: akLbl),
          Text(
            'Adminii nu publică în nume propriu. Asociația CVISOR${_page != null ? ' ($orgName)' : ''} postează din contul ei, ca orice organizație: autodezvoltare, petreceri, anunțuri, recrutări și ședințe, cu credite, participanți și rapoarte.${_pageLoaded && _page == null ? ' Alege-o din Utilizatori → fișa asociației → „Pagina oficială CVISOR”.' : ''}',
            style: akSub,
          ),
        ]),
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
final _programKey = key('/api/admin/referral-program');

/// The invitations switch (features/admin/ReferralProgramCard.tsx): students never see these days.
class _ReferralProgramCard extends ConsumerStatefulWidget {
  const _ReferralProgramCard();
  @override
  ConsumerState<_ReferralProgramCard> createState() => _ReferralProgramCardState();
}

class _ReferralProgramCardState extends ConsumerState<_ReferralProgramCard> {
  String? _from, _until;
  bool _busy = false;

  Future<void> _save(String? from, String? until) async {
    setState(() => _busy = true);
    try {
      await api.put('/api/admin/referral-program', {'from': from, 'until': until});
      if (mounted) revalidate(ref, _programKey);
      toast(from != null ? 'Perioada de invitații a fost salvată.' : 'Invitațiile sunt oprite.', success: true);
    } catch (e) {
      toast(errMsg(e, 'Nu am putut salva. Încearcă din nou.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(swr(_programKey)).value;
    if (value == null) return const SizedBox.shrink();
    final data = asMap(value);
    final from = str(data['from']), until = str(data['until']);
    final on = data['open'] == true;
    String day(String v) => roDate(v, 'd MMMM yyyy');
    final state = from.isEmpty ? 'Oprite' : on ? 'Pornite până pe ${day(until)}' : 'Programate: ${day(from)} – ${day(until)}';
    final start = _from ?? from, end = _until ?? until;
    final valid = start.isNotEmpty && end.isNotEmpty && end.compareTo(start) >= 0;
    return AkCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // `.ak-sec-h`: the title and the state on one row, at least 28 tall.
      ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 28),
        child: Row(children: [
          Expanded(child: Text('Invitații (puncte pentru prieteni aduși)', style: akLbl)),
          const SizedBox(width: 12),
          AkTag(state, kind: on ? AkTagKind.ok : AkTagKind.am),
        ]),
      ),
      const SizedBox(height: 12),
      Text('Studenții nu văd datele. Cât timp sunt oprite, văd doar „Stai pe fază”.', style: akHint),
      const SizedBox(height: 12),
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: AkField(label: 'De la', child: AkDateField(value: start, title: 'De la', onChanged: (v) => setState(() => _from = v)))),
        const SizedBox(width: 10),
        Expanded(child: AkField(label: 'Până la', child: AkDateField(value: end, title: 'Până la', min: start.isEmpty ? null : start, onChanged: (v) => setState(() => _until = v)))),
      ]),
      const SizedBox(height: 12),
      Wrap(spacing: 10, runSpacing: 10, children: [
        AkButton(from.isEmpty ? 'Pornește' : 'Salvează perioada', enabled: !_busy && valid, onTap: () => _save(start, end)),
        if (from.isNotEmpty)
          AkButton('Oprește', kind: AkBtnKind.dangerSoft, enabled: !_busy, onTap: () { setState(() => _from = _until = null); _save(null, null); }),
      ]),
    ]));
  }
}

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
        const _ReferralProgramCard(),
        if (_error.isNotEmpty) Semantics(liveRegion: true, child: AkAlert(_error)),
        AkButton(_busy ? 'Se iese…' : 'Ieși din cont', kind: AkBtnKind.ghost, block: true, icon: 'LogoutBoxRLine', enabled: !_busy, onTap: _logout),
      ]);
}
