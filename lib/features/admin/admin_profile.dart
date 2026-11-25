import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart' show CssText;
import '../common/organization_editors.dart';
import '../organization/org_b_common.dart' show orgBDepartmentsKey;
import 'admin_home.dart' show refreshSignals;
import 'ak_kit.dart';

final _legalKey = key('/api/volunteer-contracts/org/legal');
final _officialKey = key('/api/admin/opportunities', {'publisher': 'cvisor', 'status': 'active', 'limit': 1});

/// admin/profile: the official account as a card (cover, logo, name with the badge, completeness and the
/// public page link), then its public profile by section and the administration rows. Each row opens
/// the editor of that section; the official account shares the organizations' payload contract.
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
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final response = asMap(await api.get('/api/admin/profile'));
      if (mounted) setState(() { _profile = asMap(response['profile']); _error = null; });
    } catch (e) { if (mounted) setState(() => _error = '$e'); }
  }

  /// completeness(): eleven checks, the missing ones named.
  (int, List<String>) _completeness(Map<String, dynamic> p) {
    final social = p['social'];
    final checks = <(bool, String)>[
      (str(p['name']).isNotEmpty, 'numele'), (str(p['headline']).isNotEmpty, 'sloganul'), (str(p['bio']).length >= 40, 'descrierea'),
      (str(p['avatarUrl'] ?? p['avatar_url']).isNotEmpty, 'logo-ul'), (str(p['bannerUrl'] ?? p['banner_url']).isNotEmpty, 'coperta'),
      (str(p['videoUrl'] ?? p['video_url']).isNotEmpty, 'video-ul de prezentare'), (str(p['founded_year']).isNotEmpty, 'anul înființării'),
      (str(p['location']).isNotEmpty, 'orașul'), (asList(p['contactPersons'] ?? p['contact_persons']).isNotEmpty, 'o persoană de contact'),
      (social is Map ? social.values.any((v) => str(v).isNotEmpty) : asList(social).isNotEmpty, 'rețelele sociale'),
      (asList(p['faq']).isNotEmpty, 'întrebările frecvente'),
    ];
    final done = checks.where((c) => c.$1).length;
    return ((done / checks.length * 100).round(), [for (final c in checks) if (!c.$1) c.$2]);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final p = _profile;
    if (_error != null) return AkPage(onRefresh: _load, children: [AkLoadFailed(message: _error!, onRetry: _load)]);
    if (p == null) return const AkPage(children: [AkSkeletons(count: 3, height: 120)]);
    final legal = asMap(ref.watch(swr(_legalKey)).value);
    final official = ref.watch(swr(_officialKey));
    final departments = asList(asMap(ref.watch(swr(orgBDepartmentsKey)).value)['departments']).where((x) => x['is_active'] != false).toList();
    final (percent, missing) = _completeness(p);
    final name = str(p['name'], 'CVISOR');
    final bio = str(p['bio']);
    final contacts = asList(p['contactPersons'] ?? p['contact_persons']);
    final faq = asList(p['faq']);
    final media = [
      if (str(p['avatarUrl'] ?? p['avatar_url']).isNotEmpty) 'logo',
      if (str(p['bannerUrl'] ?? p['banner_url']).isNotEmpty) 'copertă',
      if (str(p['videoUrl'] ?? p['video_url']).isNotEmpty) 'video',
    ];
    final sections = <(String, String, String, String, bool)>[
      ('identity', 'Identitate', [str(p['name']), str(p['founded_year']), str(p['location'])].where((x) => x.isNotEmpty).join(' · ').ifEmpty('Nume, slogan, an, oraș, adresă'), 'FileTextLine', false),
      ('about', 'Despre', bio.isEmpty ? 'Descrierea contului oficial' : '${bio.length > 60 ? bio.substring(0, 60) : bio}${bio.length > 60 ? '…' : ''}', 'Building2Line', bio.isEmpty),
      ('media', 'Imagini și video', media.isEmpty ? 'Logo, copertă, video de 20 s' : media.join(', '), 'ImageLine', media.length < 3),
      ('departments', 'Departamente și roluri', departments.isEmpty ? 'Niciun departament încă' : departments.map((x) => str(x['name'])).join(', '), 'GroupLine', false),
      ('team', 'Echipă și contact', contacts.isEmpty ? 'Persoane de contact, rețele sociale' : '${contacts.length} persoane de contact', 'TeamLine', contacts.isEmpty),
      ('faq', 'Întrebări frecvente', faq.isEmpty ? 'Nicio întrebare încă' : '${faq.length} întrebări', 'QuestionLine', faq.isEmpty),
    ];
    const warn = Color(0xFFB45309); // --am-700
    Widget row(String icon, String title, String sub, VoidCallback onTap, {bool warnSub = false, AkTone tone = AkTone.blue}) => AkRow(
          leading: AkIco(icon, tone: tone), title: title, sub: sub, clipSub: true, chevron: true, onTap: onTap, subColor: warnSub ? warn : null);
    final h2 = PaType.disp(22, height: 1.5); // .ak-sec h2.disp: line-height 1.5 (33px)

    return AkPage(onRefresh: () async { await _load(); revalidate(ref, _legalKey); revalidate(ref, orgBDepartmentsKey); }, children: [
      AkCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AkCover(c0: Pa.b100, c1: Pa.b300, c2: const Color(0xFF34D399), banner: str(p['bannerUrl'] ?? p['banner_url']), height: 140,
            child: Positioned(left: 12, top: 12, child: AkRound('ArrowLeftSLine', label: 'Înapoi la platformă', onTap: () => context.canPop() ? context.pop() : context.go('/admin/platform')))),
        Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Gap(gap: 10, children: [
          // .ak-av.lg with a 4px white border and margin-top -36: it rides over the cover's edge
          // .ak is border-box: the 4px border is inside the 72px box (64px of avatar), outer radius 22.
          SizedBox(height: 72 - 36, child: OverflowBox(alignment: Alignment.bottomLeft, minHeight: 72, maxHeight: 72, child: Align(alignment: Alignment.bottomLeft, child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), border: Border.all(color: Colors.white, width: 4)),
            child: AkAvatar(name: name, url: str(p['avatarUrl'] ?? p['avatar_url']), large: true, size: 64, radius: 18, text: 'CV'),
          )))),
          Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(name, style: PaType.disp(30, height: 1.5)), // h1.disp: line-height 1.5 (45px)
            const AkIcon('VerifiedBadgeFill', size: 22, color: Pa.b600),
            const AkTag('Cont oficial', kind: AkTagKind.ok),
          ]),
          if (str(p['headline']).isNotEmpty) CssText(str(p['headline']), style: PaType.text(13, color: Pa.muted, height: 1.5)), // .ak .sub: 13/19.5, CssText keeps the half pixels
          Gap(gap: 6, children: [
            Row(children: [
              Expanded(child: Text('Profil completat $percent%', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5))), // .lbl
              if (percent >= 80) const AkTag('Prag atins', kind: AkTagKind.ok),
            ]),
            AkBar(percent / 100),
            CssText('Apare la studenți ca organizație, cu eticheta „Cont oficial”.${missing.isNotEmpty ? ' Lipsesc: ${missing.join(', ')}.' : ''}', style: PaType.hint),
          ]),
          Align(alignment: Alignment.centerLeft, child: AkButton('Vezi pagina publică', kind: AkBtnKind.ghost, small: true, icon: 'ExternalLinkLine',
              onTap: () => openExternal('${Env.siteBase}/organizatii/${str(p['slug'], str(p['userId'] ?? p['user_id']))}'))),
        ])),
      ])),
      AkSec(head: Text('Profilul public', style: h2), children: [
        AkList(children: [
          for (final (id, title, sub, icon, w) in sections) row(icon, title, sub, () => _editors.currentState?.open(id), warnSub: w),
        ]),
      ]),
      AkSec(head: Text('Administrare', style: h2), children: [
        AkList(children: [
          row('Scales3Line', 'Date legale pentru contracte', truthy(legal['complete']) ? str(legal['legal_name']) : 'Denumire, CIF, sediu, reprezentant',
              () async { await editLegalProfile(context, d); revalidate(ref, _legalKey); }, warnSub: !truthy(legal['complete'])),
          row('Compass3Line', 'Ce a publicat CVISOR', official.hasValue ? '${toInt(asMap(official.value)['total'])} active' : 'Oportunitățile contului oficial',
              () => context.push('/admin/opportunities?publisher=cvisor'), tone: AkTone.em),
        ]),
      ]),
      OrganizationEditors(key: _editors, profile: p, official: true, buttons: false, onSaved: () async { await _load(); ref.invalidate(swr(profileKey(Role.admin)!)); refreshSignals(ref); }),
    ]);
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
