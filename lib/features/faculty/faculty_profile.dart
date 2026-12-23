import '../../core/social.dart';
import '../../core/external_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../shells.dart';
import '../common/image_crop.dart';
import 'faculty_media.dart';
import 'faculty_ui.dart';

// app/(faculty)/faculty/profile/page.tsx with FacultyPublicPreview.tsx (Fac-Profil).

final _profileKey = key('/api/faculty/profile');

const _socials = [
  ('website', 'https://facultatea.edu.ro', null),
  ('linkedin', 'https://linkedin.com/school/...', 'linkedin'),
  ('facebook', 'https://facebook.com/...', 'facebook'),
  ('instagram', 'numele.facultatii', 'instagram'),
];
final _patterns = {
  'instagram': RegExp(r'^https?://(www\.)?instagram\.com/.+', caseSensitive: false),
  'facebook': RegExp(r'^https?://(www\.)?(facebook|fb)\.com/.+', caseSensitive: false),
  'linkedin': RegExp(r'^https?://(www\.)?linkedin\.com/.+', caseSensitive: false),
};

String _cleanUniversity(String name) => name
    .replaceFirst(RegExp(r'^Universitatea\s+Na[țt]ional[ăa]\s+de\s+[ȘS]tiin[țt][ăa]\s+[șs]i\s+Tehnologie\s+', caseSensitive: false), '')
    .replaceFirst(RegExp(r'^Universitatea\s+de\s+Medicin[ăa]\s+[șs]i\s+Farmacie\s+', caseSensitive: false), 'UMF ')
    .replaceFirst(RegExp(r'^Universitatea\s+de\s+[ȘS]tiin[țt]e\s+Agronomice\s+[șs]i\s+Medicin[ăa]\s+Veterinar[ăa]\s+', caseSensitive: false), 'USAMV ')
    .replaceFirst(RegExp(r'^Universitatea\s+Na[țt]ional[ăa]\s+de\s+Arte\s+', caseSensitive: false), 'Arte ')
    .replaceFirst(RegExp(r'^Universitatea\s+Na[țt]ional[ăa]\s+de\s+', caseSensitive: false), '')
    .replaceFirst(RegExp(r'^Universitatea\s+din\s+', caseSensitive: false), '')
    .replaceFirst(RegExp(r'^Universitatea\s+', caseSensitive: false), '')
    .replaceFirst(RegExp(r'^Academia\s+de\s+Studii\s+Economice\s+din\s+Bucure[șs]ti', caseSensitive: false), 'ASE București')
    .replaceFirst(RegExp(r'^Academia\s+de\s+Studii\s+Economice', caseSensitive: false), 'ASE')
    .trim();

class FacultyProfileScreen extends ConsumerStatefulWidget {
  const FacultyProfileScreen({super.key});
  @override
  ConsumerState<FacultyProfileScreen> createState() => _FacultyProfileScreenState();
}

class _FacultyProfileScreenState extends ConsumerState<FacultyProfileScreen> {
  Map<String, dynamic> _profile = {};
  List<Map<String, dynamic>> _domains = [];
  bool _loading = true, _loadError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = false; });
    try {
      final r = await Future.wait([api.get('/api/faculty/profile'), api.get('/api/university').catchError((_) => <String, dynamic>{'universities': []})]);
      final p = asMap(asMap(r[0])['profile']);
      if (p.isEmpty) throw Exception('Faculty profile response was empty');
      if (mounted) setState(() { _profile = p; _domains = asList(asMap(r[1])['universities']); });
    } catch (_) {
      if (mounted) setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _sectionTitle(Dict d, String s) => d.t('facultyApp.profile.${s == 'identity' ? 'identity' : s == 'media' ? 'media' : 'links'}');

  void _edit(String section) {
    final d = ref.read(dictProvider);
    showFacSheet(context, builder: (ctx) => _EditSheet(section: section, title: _sectionTitle(d, section), profile: _profile, onSaved: (p) {
      setState(() => _profile = p);
      revalidate(ref, _profileKey);
      revalidateWhere(ref, (k) => RegExp(r'^/api/faculty/.+/public$').hasMatch(k));
    }));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String pr(String k) => d.t('facultyApp.profile.$k');
    String fp(String k) => d.t('facultyProfile.$k');
    if (_loading) return PaPage(animate: false, children: const [PaSkeleton(height: 150), PaSkeleton(height: 260)]);
    if (_loadError) return PaPage(animate: false, children: [FacLoadError(message: fp('loadFailed'), onRetry: _load)]);
    final unread = ref.watch(unreadProvider);
    final uni = _domains.where((x) => x['domain'] == _profile['university_domain']).map((x) => str(x['university_name'])).firstOrNull;

    Widget row(String? icon, String title, String? sub, String? href, [PaIcoTone tone = PaIcoTone.blue]) => FacRow(
          leading: icon == null ? null : PaIco(icon, tone: tone),
          title: title, sub: sub,
          trailing: href != null ? const PaIcon('chevron', size: 20, color: Pa.b300) : const PaIcon('lock', size: 18, color: Pa.soft),
          onTap: href == null ? null : () => context.push(href),
        );
    final footer = [
      FacList(children: [
        row(null, pr('university'), '${uni != null ? _cleanUniversity(uni) : str(_profile['university_domain'])} · ${_profile['faculty_name'] ?? fp('wholeUniversity')}', null),
        row('star', pr('badges'), null, '/faculty/badges', PaIcoTone.amber),
        row('team', pr('organizations'), pr('organizationsSub'), '/faculty/organizations', PaIcoTone.em),
        row('bell', pr('notifications'), unread > 0 ? d.t('orgApp.events.newToSee', {'n': unread}) : null, '/faculty/notifications'),
        row('settings', pr('settings'), null, '/settings'),
      ]),
      Text(fp('universityHint'), style: PaType.hint),
    ];
    return FacultyPublicPreview(
      header: PaProfileTitle(label: d.t('facultyApp.shell.faculty'), name: str(_profile['name'])),
      footer: footer, onEdit: _edit, sectionTitle: (s) => _sectionTitle(d, s), onRefresh: _load,
    );
  }
}

/// FacultyPublicPreview: the profile as students and visitors see it; the pens open its editors.
class FacultyPublicPreview extends ConsumerWidget {
  const FacultyPublicPreview({super.key, required this.header, this.footer = const [], this.onEdit, this.sectionTitle, this.onRefresh, this.reference});
  final String? reference;
  final Widget header;
  final List<Widget> footer;
  final void Function(String)? onEdit;
  final String Function(String)? sectionTitle;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    String v(String k, [Map<String, Object?> x = const {}]) => d.t('facultyApp.preview.$k', x);
    final own = reference == null ? ref.watch(currentProfileProvider).data : <String, dynamic>{};
    final pref = reference ?? (str(own['slug']).isNotEmpty ? str(own['slug']) : str(own['user_id']));
    final k = pref.isEmpty ? null : key('/api/faculty/${Uri.encodeComponent(pref)}/public');
    final val = k == null ? null : ref.watch(swr(k));
    if (val != null && val.hasError && !val.hasValue) return PaPage(children: [FacLoadError(message: v('loadFailed'), onRetry: () => revalidate(ref, k!))]);
    if (val == null || !val.hasValue) return PaPage(animate: false, children: const [PaSkeleton(height: 220), PaSkeleton(height: 160)]);
    final data = asMap(val.value);
    final profile = asMap(data['profile']);
    final name = str(profile['name']);
    final partners = [
      for (final p in asList(data['partnerships'])) {...p, 'sub': str(p['label']).isNotEmpty ? str(p['label']) : v('partner')},
      for (final p in asList(data['recognized'])) {...p, 'sub': v('recognized')},
    ];
    String postSub(Map<String, dynamic> post) {
      if (post['type'] == 'autodezvoltare') return [d.t('facultyApp.events.event'), if (post['deadline'] != null) dayShort(d, post['deadline']), v('withSignup')].join(' · ');
      final cat = announcementCategoryLabel(d, post['category']);
      return [cat.isNotEmpty ? cat : d.t('facultyApp.events.announcement'), if (post['deadline'] != null) v('deadline', {'date': dayShort(d, post['deadline'])})].join(' · ');
    }
    Widget list(List<(String, String, String?, String?)> rows) => FacList(children: [
          for (final (i, (title, sub, avatar, href)) in rows.indexed) FacRow(
            leading: FacAv(text: facInitials(title), color: facTints[i % facTints.length], url: avatar),
            title: title, titleEllipsis: true, sub: sub,
            trailing: href != null ? const PaIcon('chevron', size: 20, color: Pa.b300) : null,
            onTap: href == null ? null : () { if (href.startsWith('http')) { openExternal(href); } else { context.push(href); } },
          ),
        ]);
    Widget empty(String t) => PaCard(pad: true, child: Text(t, style: PaType.sub));
    Widget pen(String s, {String icon = 'edit', bool small = true}) => onEdit == null ? const SizedBox.shrink() :
        FacIconBtn(icon, small: small, flat: false, label: v('editSection', {'section': sectionTitle?.call(s) ?? s}), onTap: () => onEdit?.call(s));
    final recent = asList(data['recentPosts']);
    final hall = asList(data['hallOfFame']);
    final shortName = str(profile['short_name']);

    return PaPage(onRefresh: () async { revalidate(ref, k!); if (onRefresh != null) await onRefresh!(); }, children: [
      header,
      Bleed(child: Stack(clipBehavior: Clip.none, children: [
        AppCover(type: 'autodezvoltare', seed: name, banner: str(profile['banner_url']), height: 170),
        Positioned(right: 16, top: 16, child: pen('media', small: false)),
        Positioned(left: 16, bottom: -40, child: FacAv(text: shortName.isNotEmpty ? shortName : facInitials(name), size: 88, radius: 28, fontSize: 24, color: Pa.b800,
            url: str(profile['avatar_url']), border: Border.all(color: Pa.ground, width: 4))),
      ])),
      Padding(padding: const EdgeInsets.only(top: 44), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          CssText(name, style: PaType.disp(30, height: .95, color: Pa.ink)), // 30×.95 = 28.5 per line: CssText keeps the half pixels
          if (str(profile['headline']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: CssText(str(profile['headline']), style: PaType.sub.copyWith(fontSize: 14))), // 14×1.4 = 19.6
        ])),
        const SizedBox(width: 8),
        pen('links', icon: 'link'),
        const SizedBox(width: 8),
        pen('identity'),
      ])),
      if (str(profile['video_url']).isNotEmpty) PaVideoBox(url: str(profile['video_url']), label: v('playVideo'),
          poster: AppCover(type: 'autodezvoltare', seed: '$name-video', banner: str(profile['banner_url']), height: 190)),
      FacStack(children: [
        PaMono(v('recent')),
        recent.isEmpty ? empty(v('noRecent')) : list([for (final p in recent) (str(p['title']), postSub(p), null, p['kind'] == 'opportunity' ? (reference == null ? '/faculty/posts/${p['id']}' : '/oportunitati/${p['slug'] ?? p['id']}') : p['external_url']?.toString())]),
      ]),
      FacStack(children: [
        PaMono(v('hall')),
        hall.isEmpty ? empty(v('noHall')) : list([for (final s in hall) (str(s['full_name']),
            [v('points', {'n': fmtNum(d, toInt(s['points']))}), if (s['id'] != null) v('optedIn')].join(' · '), s['avatar_url']?.toString(), null)]),
      ]),
      FacStack(children: [
        PaMono(v('partners')),
        partners.isEmpty ? empty(v('noPartners')) : list([for (final p in partners) (str(p['org_name']), str(p['sub']), p['org_logo']?.toString(), null)]),
      ]),
      if (reference == null) PaButton(v('openPublic'), icon: 'eye', kind: PaBtnKind.soft, block: true,
          onTap: () => context.push('/faculty-public/${Uri.encodeComponent(str(profile['slug']).isNotEmpty ? str(profile['slug']) : pref)}')),
      ...footer,
    ]);
  }
}

class _EditSheet extends ConsumerStatefulWidget {
  const _EditSheet({required this.section, required this.title, required this.profile, required this.onSaved});
  final String section, title;
  final Map<String, dynamic> profile;
  final ValueChanged<Map<String, dynamic>> onSaved;
  @override
  ConsumerState<_EditSheet> createState() => _EditSheetState();
}

class _EditSheetState extends ConsumerState<_EditSheet> {
  late final Map<String, dynamic> _draft = {...widget.profile, 'social': {...asMap(widget.profile['social'])}};
  final _ctl = <String, TextEditingController>{};
  bool _saving = false;
  int? _avatarP, _bannerP, _videoP;

  TextEditingController _c(String k, {bool social = false}) => _ctl.putIfAbsent('${social ? 's.' : ''}$k', () {
        final ig = social && k == 'instagram';
        final kept = str(social ? _draft['social'][k] : _draft[k]);
        final c = TextEditingController(text: ig ? instagramHandle(kept) : kept);
        c.addListener(() => setState(() { if (social) { _draft['social'][k] = ig ? instagramLink(c.text) : c.text; } else { _draft[k] = c.text; } }));
        return c;
      });

  @override
  void dispose() { for (final c in _ctl.values) { c.dispose(); } super.dispose(); }

  Future<void> _save() async {
    final d = ref.read(dictProvider);
    for (final pl in ['instagram', 'linkedin', 'facebook']) {
      final u = str(_draft['social'][pl]).trim();
      if (u.isNotEmpty && !_patterns[pl]!.hasMatch(u)) {
        final domain = pl == 'facebook' ? d.t('socialValidation.facebookDomains') : '$pl.com';
        toast(d.t('socialValidation.urlError', {'label': pl[0].toUpperCase() + pl.substring(1), 'domain': domain, 'platform': pl}), error: true);
        return;
      }
    }
    setState(() => _saving = true);
    try {
      final r = asMap(await api.put('/api/faculty/profile', _draft));
      widget.onSaved(asMap(r['profile']));
      toast(d.t('facultyProfile.saved'), success: true);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : d.t('facultyProfile.saveFailed'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _image(String field, String category, void Function(int?) progress, String ok, String fail) async {
    try {
      final f = await pickProfileImage(context, banner: category == 'banner');
      if (f == null || !mounted) return;
      progress(0);
      final url = await uploadImage(f, category, onProgress: progress);
      if (mounted) setState(() => _draft[field] = url);
      toast(ok, success: true);
    } catch (e) {
      toast('$fail: ${e is ApiError ? e.message : e}', error: true);
    } finally {
      Future.delayed(const Duration(milliseconds: 450), () { if (mounted) progress(null); });
    }
  }

  Future<void> _video() async {
    final d = ref.read(dictProvider);
    try {
      final f = await pickVideo();
      if (f == null) return;
      if (mounted) setState(() => _videoP = 0);
      final url = await uploadBunny(f, onProgress: (p) { if (mounted) setState(() => _videoP = p); });
      setState(() => _draft['video_url'] = url);
      toast(d.t('facultyProfile.videoUploaded'), success: true);
    } catch (e) {
      toast(videoErrorMessage(d, e), error: true, duration: const Duration(seconds: 7));
    } finally {
      Future.delayed(const Duration(milliseconds: 500), () { if (mounted) setState(() => _videoP = null); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String fp(String k) => d.t('facultyProfile.$k');
    String pp(String k, [Map<String, Object?> v = const {}]) => d.t('orgApp.publish.$k', v);
    final List<Widget> body;
    if (widget.section == 'identity') {
      body = [
        FacField(label: fp('nameLabel'), child: FacInput(controller: _c('name'), hint: fp('namePlaceholder'), maxLength: 100)),
        FacField(label: fp('shortNameLabel'), child: FacInput(controller: _c('short_name'), hint: fp('shortNamePlaceholder'), maxLength: 20)),
        FacField(label: fp('headlineLabel'), child: FacInput(controller: _c('headline'), hint: fp('headlinePlaceholder'), maxLength: 255)),
        FacField(label: fp('missionLabel'), hint: '${str(_draft['bio']).length}/5000', child: FacInput(controller: _c('bio'), hint: fp('missionPlaceholder'), maxLength: 5000, minLines: 5, ownCounter: true)),
      ];
    } else if (widget.section == 'media') {
      final avatar = str(_draft['avatar_url']), banner = str(_draft['banner_url']), video = str(_draft['video_url']);
      body = [
        FacField(label: fp('logoLabel'), child: Center(child: Column(children: [
          Stack(clipBehavior: Clip.none, children: [
            Container(width: 128, height: 128, clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(32), border: Border.all(color: Colors.white, width: 4),
                    boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 50, spreadRadius: -12, offset: Offset(0, 25))]),
                child: avatar.isNotEmpty ? avatarImage(avatar, fallback: Center(child: Text('AV', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF9CA3AF))))) : Center(child: Text('AV', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF9CA3AF))))),
            Positioned(right: -8, bottom: -8, child: PaPressable(
              onTap: () => _image('avatar_url', 'avatar', (p) => setState(() => _avatarP = p), d.t('profileWizard.common.avatarUploadSuccess'), '! ${d.t('profileWizard.common.avatarUploadError')}'),
              child: Container(width: 40, height: 40, decoration: const BoxDecoration(color: Color(0xFF2563EB), shape: BoxShape.circle), child: const Center(child: PaIcon('camera', size: 20, color: Colors.white))),
            )),
          ]),
          if (_avatarP != null) Padding(padding: const EdgeInsets.only(top: 16), child: SizedBox(width: 160, child: Column(children: [
            ThinProgress(_avatarP!),
            Text('${d.t('profileWizard.common.uploadAvatar')}: $_avatarP%', style: PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF4B5563))),
          ]))),
          if (avatar.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 16), child: FacSecondaryButton(d.t('profileWizard.basics.deleteAvatar'), icon: 'trash', onTap: () => setState(() => _draft['avatar_url'] = ''))),
        ]))),
        FacField(label: fp('bannerLabel'), child: Stack(children: [
          PaPressable(
            onTap: () => _image('banner_url', 'banner', (p) => setState(() => _bannerP = p), 'Banner încărcat cu succes!', 'Eroare la încărcare banner'),
            child: Container(height: 192, clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFE5E7EB))),
                child: banner.isNotEmpty ? Image.network(mediaUrl(banner), fit: BoxFit.cover, width: double.infinity)
                    : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                        const Opacity(opacity: .5, child: Text('🖼', style: TextStyle(fontSize: 36))),
                        const SizedBox(height: 8),
                        Text('Adaugă un Banner de Copertă', style: PaType.text(14, weight: FontWeight.w500, color: const Color(0xFF9CA3AF))),
                      ])),
          ),
          if (banner.isNotEmpty) Positioned(top: 16, right: 16, child: FacIconBtn('trash', small: false, label: 'Șterge Banner', background: const Color(0xFFE11D48), color: Colors.white, onTap: () => setState(() => _draft['banner_url'] = ''))),
          if (_bannerP != null) Positioned(left: 12, right: 12, bottom: 12, child: Container(padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(color: const Color(0xE6FFFFFF), borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [ThinProgress(_bannerP!), Text('Upload banner: $_bannerP%', style: PaType.text(12, weight: FontWeight.w600))]))),
        ])),
        FacField(label: fp('videoLabel'), hint: fp('videoHint'), child: FacStack(gap: 6, children: [
          if (video.isNotEmpty) PaVideoBox(url: video, label: fp('videoLabel'), poster: const AspectRatio(aspectRatio: 16 / 9, child: SizedBox())),
          DashedBox(onTap: _video, child: Row(children: [
            Container(width: 72, height: 52, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)), child: const Center(child: PaIcon('play', color: Pa.b600))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(video.isNotEmpty ? pp('change') : pp('videoPick'), style: PaType.title.copyWith(color: Pa.ink)),
              Text(_videoP != null ? pp('uploading', {'n': _videoP}) : d.t('common.videoLimitsHint', {'seconds': maxVideoSeconds, 'mb': maxVideoMb}), style: PaType.hint),
            ])),
            if (video.isNotEmpty) FacIconBtn('trash', label: fp('deleteVideo'), onTap: () => setState(() => _draft['video_url'] = '')),
          ])),
          if (_videoP != null) ThinProgress(_videoP!),
        ])),
      ];
    } else {
      body = [
        for (final (k, ph, validate) in _socials) Builder(builder: (_) {
          final val = str(_draft['social'][k]);
          final invalid = validate != null && val.isNotEmpty && !val.toLowerCase().contains(validate);
          return FacField(label: k == 'website' ? fp('website') : k[0].toUpperCase() + k.substring(1),
              hint: invalid ? d.t('facultyProfile.mustContain', {'platform': validate}) : null,
              child: FacInput(controller: _c(k, social: true), hint: ph, maxLength: 500, keyboard: k == 'instagram' ? TextInputType.text : TextInputType.url, error: invalid));
        }),
      ];
    }
    return PopScope(
      canPop: !_saving,
      child: FacStack(gap: 14, children: [
        FacSheetHead(title: widget.title, onClose: _saving ? () {} : null),
        IgnorePointer(ignoring: _saving, child: FacStack(gap: 14, children: body)),
        Row(children: [
          PaButton(d.t('facultyApp.profile.cancel'), kind: PaBtnKind.soft, onTap: _saving ? null : () => Navigator.of(context).pop()),
          const SizedBox(width: 10),
          Expanded(child: PaButton(_saving ? fp('saving') : d.t('facultyApp.profile.save'), block: true, onTap: _saving ? null : _save)),
        ]),
      ]),
    );
  }
}
