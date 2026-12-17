import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart' show CssText, PaButton;
import '../common/organization_editors.dart';
import '../common/organization_profile_model.dart';
import 'admin_home.dart' show refreshSignals;
import 'ak_kit.dart';

final _officialKey = key('/api/admin/opportunities', {'publisher': 'cvisor', 'status': 'active', 'limit': 1});

/// EDITOR_SECTIONS without "departments" (departments belong to the association's account).
const _sections = <(String, String)>[
  ('identity', 'card'),
  ('about', 'doc'),
  ('media', 'image'),
  ('team', 'team'),
  ('affiliation', 'school'),
  ('faq', 'help'),
];

/// Mirrors organizationMissing() from frontend/src/shared/lib/profileChecklist.ts.
List<String> _organizationMissingKeys(Map<String, dynamic> p) {
  bool hasText(Object? v, [int min = 0]) => v is String && v.trim().length > min;
  bool hasFirst(List<String> keys) => keys.any((k) => p[k] != null && str(p[k]).isNotEmpty);
  final missing = <(String, int)>[];
  if (!hasText(p['name'], 1)) missing.add(('name', 15));
  if (!hasText(p['headline'], 3)) missing.add(('headline', 10));
  if (!hasText(p['bio'], 10)) missing.add(('bio', 15));
  if (!hasFirst(['avatarUrl', 'avatar_url', 'avatar'])) missing.add(('avatar', 25));
  if (!hasFirst(['bannerUrl', 'banner_url'])) missing.add(('banner', 5));
  if (!hasText(p['location'], 1)) missing.add(('location', 10));
  if (!hasFirst(['videoUrl', 'video_url'])) missing.add(('video', 5));
  final contacts = asList(p['contactPersons'] ?? p['contact_persons']);
  if (!contacts.any((c) => hasText(c['email']))) missing.add(('contacts', 10));
  final faq = asList(p['faq']);
  if (!faq.any((f) => (hasText(f['question']) || hasText(f['q'])) && (hasText(f['answer']) || hasText(f['a'])))) {
    missing.add(('faq', 5));
  }
  missing.sort((a, b) => b.$2.compareTo(a.$2));
  return [for (final m in missing) m.$1];
}

/// admin/profile: CVISOR's official association page, edited by every admin.
class AdminProfileScreen extends ConsumerStatefulWidget {
  const AdminProfileScreen({super.key});
  @override
  ConsumerState<AdminProfileScreen> createState() => _AdminProfileScreenState();
}

class _AdminProfileScreenState extends ConsumerState<AdminProfileScreen> {
  Map<String, dynamic>? _profile;
  String? _error;
  final _editors = GlobalKey<OrganizationEditorsState>();

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    _load();
  }

  Future<void> _load() async {
    try {
      final response = asMap(await api.get('/api/admin/profile'));
      if (mounted) {
        final raw = response['profile'];
        setState(() {
          _profile = raw is Map ? asMap(raw) : <String, dynamic>{'officialOrg': null};
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, ref.read(dictProvider).t('common.loadFailed')));
    }
  }

  Future<void> _editAffiliation(Map<String, dynamic> p) async {
    try {
      final dictionary = asList(asMap(await api.get('/api/university/dictionary'))['dictionary']);
      if (!mounted) return;
      final d = ref.read(dictProvider);
      var uniId = str(p['university_domain']);
      for (final u in dictionary) {
        if ([u['id'], u['domain'], u['name']].map(str).contains(uniId)) uniId = str(u['id']);
      }
      var facultyId = str(p['faculty_id']);
      var saving = false;
      String? error;
      await showPaSheet<void>(
        context,
        title: d.t('orgApp.editor.sections.affiliation.0'),
        builder: (ctx) => StatefulBuilder(builder: (ctx, change) {
          final uni = dictionary.where((u) => str(u['id']) == uniId).firstOrNull;
          final faculties = asList(uni?['faculties']);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            DropdownButtonFormField<String>(
              key: ValueKey('uni-$uniId'),
              initialValue: uni == null ? '' : uniId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Universitate'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Fără afiliere')),
                for (final u in dictionary) DropdownMenuItem(value: str(u['id']), child: Text(str(u['name']))),
              ],
              onChanged: saving ? null : (v) => change(() { uniId = v ?? ''; facultyId = ''; }),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              key: ValueKey('faculty-$uniId-$facultyId'),
              initialValue: faculties.any((f) => str(f['id']) == facultyId) ? facultyId : '',
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Facultate'),
              items: [
                const DropdownMenuItem(value: '', child: Text('Selectează facultatea')),
                for (final f in faculties) DropdownMenuItem(value: str(f['id']), child: Text(str(f['name']))),
              ],
              onChanged: saving || uni == null ? null : (v) => change(() => facultyId = v ?? ''),
            ),
            const SizedBox(height: 16),
            Text(d.t('orgApp.editor.affChangeNote'), style: PaType.sub),
            if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: PaType.text(13, weight: FontWeight.w600, color: Pa.danger))),
            const SizedBox(height: 16),
            PaButton(
              'Salvează',
              busy: saving,
              onTap: saving
                  ? null
                  : () async {
                      change(() { saving = true; error = null; });
                      try {
                        final payload = organizationProfilePayload(
                          {...p, 'university_domain': uniId, 'faculty_id': facultyId.isEmpty ? null : facultyId},
                          official: false,
                        );
                        await api.put('/api/admin/profile', payload);
                        await _load();
                        ref.invalidate(swr(profileKey(Role.admin)!));
                        refreshSignals(ref);
                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (e) {
                        if (ctx.mounted) change(() { saving = false; error = errMsg(e, 'Nu am putut salva.'); });
                      }
                    },
            ),
          ]);
        }),
      );
    } catch (e) {
      toast(errMsg(e, 'Nu am putut încărca universitățile.'), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final p = _profile;
    if (_error != null) return AkPage(onRefresh: _load, children: [AkLoadFailed(message: _error!, onRetry: _load)]);
    if (p == null) return const AkPage(children: [AkSkeletons(count: 3, height: 120)]);

    final officialOrg = p['officialOrg'] is Map ? asMap(p['officialOrg']) : null;
    if (officialOrg == null) {
      return AkPage(onRefresh: _load, children: [
        AkCard(
          padding: const EdgeInsets.all(18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text('Pagina CVISOR nu e aleasă', style: akDisp(26)),
            const SizedBox(height: 10),
            Text(
              'Pagina CVISOR e contul asociației: îl alegi o dată, din Utilizatori → fișa asociației → „Pagina oficială CVISOR”. După aceea, orice admin o editează de aici, iar evenimentele CVISOR se postează din contul ei.',
              style: akSub,
            ),
            // `.ak-card` is a 10px grid; Flutter rounds each 19.5px line of the 13px sub up to 20 (+2–3px over 4–6 lines), so the gap before the button gives it back.
            const SizedBox(height: 7.5),
            Align(
              alignment: Alignment.centerLeft,
              child: AkButton('Alege asociația', small: true, onTap: () => context.go('/admin/users')),
            ),
          ]),
        ),
      ]);
    }

    final official = ref.watch(swr(_officialKey));
    final missingLabels = [
      for (final k in _organizationMissingKeys(p)) d.t('studentHomePage.checklist.$k'),
    ];
    final avatar = str(p['avatar_url']).isNotEmpty ? str(p['avatar_url']) : str(p['avatarUrl']);
    final banner = str(p['banner_url']).isNotEmpty ? str(p['banner_url']) : str(p['bannerUrl']);
    final name = str(p['name']).isNotEmpty
        ? str(p['name'])
        : str(officialOrg['name']).isNotEmpty
            ? str(officialOrg['name'])
            : 'CVISOR';
    final slugOrId = str(p['slug']).isNotEmpty
        ? str(p['slug'])
        : str(officialOrg['slug']).isNotEmpty
            ? str(officialOrg['slug'])
            : str(officialOrg['id']);
    final h2 = PaType.disp(22, height: 1.5);

    Widget sectionRow(String sectionKey, String paIcon) => AkRow(
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(13)),
            child: Center(child: PaIcon(paIcon, size: 20, color: Pa.b700)),
          ),
          title: d.t('orgApp.editor.sections.$sectionKey.0'),
          sub: d.t('orgApp.editor.sections.$sectionKey.1'),
          clipSub: true,
          chevron: true,
          onTap: () {
            if (sectionKey == 'affiliation') {
              _editAffiliation(p);
            } else {
              _editors.currentState?.open(sectionKey);
            }
          },
        );

    return AkPage(onRefresh: () async { await _load(); revalidate(ref, _officialKey); }, children: [
      AkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AkCover(
          c0: Pa.b100,
          c1: Pa.b300,
          c2: const Color(0xFF34D399),
          banner: banner,
          height: 140,
          child: Positioned(
            left: 12,
            top: 12,
            child: AkRound('ArrowLeftSLine', label: 'Înapoi la platformă', onTap: () => context.go('/admin/platform')),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Gap(gap: 10, children: [
            SizedBox(
              height: 72 - 36,
              child: OverflowBox(
                alignment: Alignment.bottomLeft,
                minHeight: 72,
                maxHeight: 72,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: Container(
                    decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white, width: 4)),
                    child: AkAvatar(name: name, url: avatar, large: true, size: 64, radius: 18, text: 'CV'),
                  ),
                ),
              ),
            ),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Text(name, style: PaType.disp(30, height: 1.5)),
              const AkIcon('VerifiedBadgeFill', size: 22, color: Pa.b600),
              const AkTag('Pagina CVISOR', kind: AkTagKind.ok),
            ]),
            if (str(p['headline']).isNotEmpty)
              CssText(str(p['headline']), style: PaType.text(13, color: Pa.muted, height: 1.5)),
            CssText(
              'E pagina asociației CVISOR, aceeași pe care o editează contul asociației: orice schimbare făcută aici apare și acolo. Evenimentele, departamentele, recrutările și datele legale se fac din contul asociației.${missingLabels.isNotEmpty ? ' Lipsesc: ${missingLabels.join(', ')}.' : ''}',
              style: PaType.hint,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: AkButton(
                'Vezi pagina publică',
                kind: AkBtnKind.ghost,
                small: true,
                icon: 'ExternalLinkLine',
                onTap: () => openExternal('${Env.siteBase}/organizatii/$slugOrId'),
              ),
            ),
          ]),
        ),
      ])),
      AkSec(head: Text('Profilul public', style: h2), children: [
        AkList(children: [
          for (final (sectionKey, paIcon) in _sections) sectionRow(sectionKey, paIcon),
        ]),
      ]),
      AkSec(head: Text('Administrare', style: h2), children: [
        AkList(children: [
          AkRow(
            leading: const AkIco('Compass3Line', tone: AkTone.em),
            title: 'Ce a publicat CVISOR',
            sub: official.hasValue
                ? '${toInt(asMap(official.value)['total'])} active, ale asociației CVISOR'
                : 'Evenimentele asociației CVISOR',
            clipSub: true,
            chevron: true,
            onTap: () => context.push('/admin/opportunities?publisher=cvisor'),
          ),
        ]),
      ]),
      OrganizationEditors(
        key: _editors,
        profile: p,
        official: true,
        buttons: false,
        onSaved: () async {
          await _load();
          ref.invalidate(swr(profileKey(Role.admin)!));
          refreshSignals(ref);
        },
      ),
    ]);
  }
}
