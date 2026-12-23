import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/sheets.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../common/cv_document.dart';
import 'event_detail.dart' show DashedBox;
import 'student_common.dart';

// features/student/cv/StudentCv.tsx with cvModel.ts and CvPreviewSheet.tsx

final cvMeKey = key('/api/cv/me');
final cvPreviewKey = key('/api/cv/me/preview');

bool _confirmed(Map<String, dynamic> e) {
  final title = str(e['title'] ?? e['event_title']).trim();
  return (e['validation_level'] == 'org_confirmed' || e['validation_level'] == 'cvisor_verified') && title.isNotEmpty && e['opportunity_id'] != null && !title.startsWith('Voluntar — ');
}

class StudentCvScreen extends ConsumerStatefulWidget {
  const StudentCvScreen({super.key});
  @override
  ConsumerState<StudentCvScreen> createState() => _StudentCvScreenState();
}

class _StudentCvScreenState extends ConsumerState<StudentCvScreen> {
  String _tab = 'volunteering';
  bool _switching = false;
  Map<String, dynamic>? _local; // optimistic copy of /api/cv/me
  Object? _optimisticBase;

  void _setOptimistic(Map<String, dynamic> data) {
    setState(() { _optimisticBase = ref.read(swr(cvMeKey)).value; _local = data; });
    revalidate(ref, cvMeKey);
    revalidate(ref, cvPreviewKey);
  }

  Map<String, dynamic>? get _data => _local ?? (ref.read(swr(cvMeKey)).value is Map ? asMap(ref.read(swr(cvMeKey)).value) : null);

  Future<void> _setVisibility(bool public) async {
    final d = ref.read(dictProvider);
    final data = _data;
    if (data == null || _switching) return;
    final isPublic = asMap(data['cv'])['visibility'] == 'public';
    if (public == isPublic) return;
    if (!public) {
      // Going private breaks every link already sent, so it asks first.
      final ok = await confirmSheet(context, title: d.s('cv.privateConfirmTitle'), message: d.s('cv.privateConfirmBody'), cancel: d.s('cv.keepPublic'), confirm: d.s('cv.makePrivate'));
      if (!ok) return;
    }
    if (mounted) setState(() => _switching = true);
    try {
      final result = asMap(await api.patch('/api/cv/me/visibility', {'visibility': public ? 'public' : 'private'}));
      if (mounted) {
        _setOptimistic({...data, 'cv': {...asMap(data['cv']), ...asMap(result['cv'])}});
      }
    } catch (_) {
      toast(d.s('cv.visibilityFailed'), error: true);
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  Future<void> _toggleFeatured(Map<String, dynamic> e) async {
    final data = _data;
    if (data == null) return;
    try {
      await api.patch('/api/cv/entries/${e['id']}/featured', {'is_featured': !truthy(e['is_featured'])});
      if (mounted) _setOptimistic({...data, 'entries': [for (final x in asList(data['entries'])) x['id'] == e['id'] ? {...x, 'is_featured': !truthy(e['is_featured'])} : x]});
    } catch (_) {
      // StudentCv.tsx:78: the star simply stays as it was.
    }
  }

  Future<void> _edit(Map<String, dynamic> e) async {
    final d = ref.read(dictProvider);
    final text = TextEditingController(text: str(e['learnings']));
    final saved = await showPaSheet<String>(context, title: d.s('cv.whatDid'), builder: (ctx) => _DescriptionSheet(entry: e, controller: text));
    if (saved == null || !mounted) return;
    final data = _data;
    if (data == null) return;
    _setOptimistic({...data, 'entries': [for (final x in asList(data['entries'])) x['id'] == e['id'] ? {...x, 'learnings': saved} : x]});
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final l = d.locale;
    final v = ref.watch(swr(cvMeKey));
    if (v.hasValue && !v.isLoading && _local != null && v.value is Map && !identical(v.value, _optimisticBase)) {
      _local = null;
      _optimisticBase = null;
    }
    final data = _local ?? (v.value is Map ? asMap(v.value) : null);
    if (v.hasError && data == null) return PaPage(children: [LoadError(message: d.s('cv.loadFailed'), onRetry: () => revalidate(ref, cvMeKey))]);
    if (data == null) return const PaPage(children: [PaSkeleton(height: 180), PaSkeleton(height: 120), PaSkeleton(height: 260)]);

    // cvModel.buildCvModel
    final p = asMap(data['profile']);
    final cv = asMap(data['cv']);
    final confirmed = asList(data['entries']).where(_confirmed).toList();
    bool volunteerRole(dynamic r) => r == 'volunteer' || r == 'project_manager';
    final volunteering = confirmed.where((e) => volunteerRole(e['role'])).toList();
    final events = confirmed.where((e) => !volunteerRole(e['role'])).toList();
    final skillCount = <String, int>{};
    for (final e in confirmed) { for (final n in (e['pillar_names'] as List?) ?? const []) { skillCount['$n'] = (skillCount['$n'] ?? 0) + 1; } }
    final skills = skillCount.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final memberships = asList(data['memberships']).where((m) => str(m['org_name']).isNotEmpty).toList();
    final honors = asList(data['honors']);
    // Distinctions organizations gave ("Voluntarul lunii" …).
    final orgAwards = asList(data['org_awards']);
    final distinctionCount = honors.length + orgAwards.length;
    final name = str(p['name'], str(cv['full_name']));
    final avatar = str(p['avatarUrl'], str(p['avatar_url'], str(cv['avatar_url'])));
    final bio = str(p['bio'], str(cv['summary']));
    final hours = confirmed.fold<double>(0, (s, e) => s + toDouble(e['duration_hours']));
    final isPublic = cv['visibility'] == 'public';
    final publicUrl = publicCvUrl(cv, d.locale);
    final verified = isVerifiedStudent(ref);
    final sub = [verified ? d.s('common.verifiedStudent') : null, [p['university_name'], p['faculty_name']].where((x) => x != null && '$x'.isNotEmpty).join(', ')].where((x) => x != null && x.isNotEmpty).join(' · ');

    String roleName(dynamic r) => r == 'project_manager' ? d.s('cv.rolePm') : r == 'volunteer' ? d.s('cv.roleVolunteer') : d.s('cv.roleParticipant');
    final tabs = [('volunteering', d.s('cv.volunteering'), memberships.length + volunteering.length), ('events', d.s('cv.events'), events.length), ('distinctions', d.s('cv.distinctions'), distinctionCount)];

    Widget entryCard(Map<String, dynamic> e) {
      final featured = truthy(e['is_featured']);
      final sessions = asMap(asMap(e['confirmation'])['sessions']);
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pa.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PaAvatar(name: str(e['organization_name'], str(e['title'])), size: 40),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${roleName(e['role'])}, ${str(e['title'], str(e['event_title']))}', style: PaType.title),
              Text([str(e['organization_name'], str(e['organizer_name'])), e['event_date'] != null ? fmtDate(e['event_date'], 'd MMM y', l) : null,
                toDouble(e['duration_hours']) > 0 ? '${e['duration_hours']} h' : null, sessions.isNotEmpty ? d.s('cv.sessions', sessions) : null].where((x) => x != null && x.toString().isNotEmpty).join(' · '), style: PaType.sub),
            ])),
            const SizedBox(width: 12),
            Semantics(selected: featured, child: PaIconButton('star', small: true, flat: true, fill: featured, label: featured ? d.s('cv.featured') : d.s('cv.feature'),
                color: featured ? Pa.a500 : Pa.b300, onTap: () => _toggleFeatured(e))),
          ]),
          const SizedBox(height: 12),
          str(e['learnings']).isNotEmpty
              ? PaPressable(onTap: () => _edit(e), scale: .99, semanticLabel: d.s('cv.editDescription'), child: Container(
                  width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Text(str(e['learnings']), style: PaType.text(14, color: Pa.muted, height: 1.5))),
                    const SizedBox(width: 8), const PaIcon('edit', size: 16, color: Pa.muted),
                  ])))
              : Align(alignment: Alignment.centerLeft, child: PaPressable(onTap: () => _edit(e), child: DashedBox(radius: 12, fill: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  child: Text(d.s('cv.describe'), style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700, height: PaType.normalGeist))))),
          if (((e['pillar_names'] as List?) ?? const []).isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [for (final s in (e['pillar_names'] as List)) PaTag('$s', kind: PaTagKind.ok)]),
          ],
        ]),
      );
    }

    Widget empty(String text) => Container(padding: const EdgeInsets.all(16), child: Text(text, style: PaType.text(14, color: Pa.muted)));

    final entryList = <Widget>[];
    if (_tab == 'volunteering') {
      for (final m in memberships) {
        final history = asList(m['role_history']);
        final current = history.firstOrNull;
        final former = m['status'] == 'former';
        entryList.add(Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pa.line))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              PaAvatar(name: str(m['org_name']), size: 40, color: former ? Pa.b600 : Pa.e700),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${str(current?['org_role'], str(m['org_role'], str(m['role_label'], d.s('cv.roleVolunteer'))))}${str(m['org_name']).isNotEmpty ? ', ${m['org_name']}' : ''}', style: PaType.title),
                Text([str(current?['department_name'], str(m['department_name'])),
                  former ? d.s('cv.formerPeriod', {'from': str(m['start_date_formatted']), 'to': m['left_at'] != null ? fmtDate(m['left_at'], 'MMM y', l) : ''})
                      : current != null ? d.s('cv.since', {'date': fmtDate(current['started_on'], 'MMM y', l)}) : str(m['start_date_formatted'])].where((x) => x.isNotEmpty).join(' · '), style: PaType.sub),
              ])),
              const SizedBox(width: 12),
              PaStatus(former ? d.s('cv.statusFormer') : d.s('cv.statusActive'), tone: former ? PaStTone.off : PaStTone.ok),
            ]),
            if (history.length > 1) ...[
              const SizedBox(height: 8),
              Container(
                margin: const EdgeInsets.only(left: 0), padding: const EdgeInsets.only(left: 8),
                child: Container(
                  decoration: const BoxDecoration(border: Border(left: BorderSide(color: Pa.b200, width: 2))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    for (final (j, r) in history.indexed) Padding(
                      padding: EdgeInsets.fromLTRB(16, 0, 0, j == history.length - 1 ? 0 : 12),
                      child: Stack(clipBehavior: Clip.none, children: [
                        Positioned(left: -23, top: 4, child: Container(width: 12, height: 12, decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: Colors.white, width: 2),
                            color: r['ended_on'] != null || former ? Pa.b300 : Pa.e500))),
                        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${str(r['org_role'], d.s('cv.roleVolunteer'))}${str(r['department_name']).isNotEmpty ? ' · ${r['department_name']}' : ''}',
                              style: PaType.text(13, weight: r['ended_on'] != null || former ? FontWeight.w500 : FontWeight.w700)),
                          const SizedBox(height: 4),
                          Text('${fmtDate(r['started_on'], 'MMM y', l)} – ${r['ended_on'] != null ? fmtDate(r['ended_on'], 'MMM y', l) : former && m['left_at'] != null ? fmtDate(m['left_at'], 'MMM y', l) : d.s('cv.present')}', style: PaType.hint),
                        ]),
                      ]),
                    ),
                  ]),
                ),
              ),
            ],
            if (str(m['learnings']).isNotEmpty) ...[const SizedBox(height: 8), Text(str(m['learnings']), style: PaType.text(14, color: Pa.muted, height: 1.5))],
          ]),
        ));
      }
      entryList.addAll(volunteering.map(entryCard));
      if (memberships.length + volunteering.length == 0) entryList.add(empty(d.s('cv.emptyVolunteering')));
      entryList.add(PaPressable(
        onTap: () => context.push('/app/parcurs'), scale: .99,
        child: Container(padding: const EdgeInsets.all(16), child: Row(children: [
          const PaIco('route', tone: PaIcoTone.em), const SizedBox(width: 12),
          Expanded(child: Text(d.s('cv.journey'), style: PaType.title.copyWith(color: Pa.ink))), chevron,
        ])),
      ));
    } else if (_tab == 'events') {
      entryList.addAll(events.isEmpty ? [empty(d.s('cv.emptyEvents'))] : events.map(entryCard));
    } else {
      entryList.addAll([
        for (final a in orgAwards) Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pa.line))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(width: 40, height: 40, decoration: BoxDecoration(color: Pa.a50, borderRadius: BorderRadius.circular(13)), child: const Center(child: PaIcon('trophy', size: 20, color: Pa.a700))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.t('orgAwards.kinds.${a['kind']}.name'), style: PaType.title),
                Text([str(a['awarded_by']), str(a['event_title'], str(asMap(a['period_label'])[d.isEn ? 'en' : 'ro']))].where((x) => x.isNotEmpty).join(' · '), style: PaType.sub),
              ])),
            ]),
            if (str(a['note']).isNotEmpty) ...[const SizedBox(height: 8), Text('„${a['note']}”', style: PaType.text(14, color: Pa.muted))],
          ]),
        ),
      ]);
      entryList.addAll(honors.isEmpty ? (orgAwards.isNotEmpty ? const <Widget>[] : [empty(d.s('cv.emptyDistinctions'))]) : honors.map((h) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Pa.line))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: Pa.a50, borderRadius: BorderRadius.circular(13)), child: const Center(child: PaIcon('trophy', size: 20, color: Pa.a700))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(h['name']), style: PaType.title),
              Text('${h['awarded_by']} · ${fmtDate(h['awarded_at'], 'y', l)}', style: PaType.sub),
            ])),
            PaLinkButton('↗', link: true, onTap: () => context.push('/verify/${h['verify_uuid']}')),
          ]),
          if (str(h['description']).isNotEmpty) ...[const SizedBox(height: 8), Text(str(h['description']), style: PaType.text(14, color: Pa.muted))],
        ]),
      )));
    }

    return PaPage(
      sticky: 3,
      onRefresh: () async { setState(() => _local = null); revalidate(ref, cvMeKey); },
      children: [
        Row(children: [
          Expanded(child: Text(d.s('cv.title'), style: PaType.h1)),
          SizedBox(width: 170, child: PaSegmentedIcons(mini: true, index: isPublic ? 1 : 0, enabled: !_switching,
              items: [('lock', d.s('cv.private')), ('globe', d.s('cv.public'))], onChanged: (i) => _setVisibility(i == 1))),
        ]),
        PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            PaAvatar(name: name, url: avatar, size: 52, radius: 16),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(name, style: PaType.disp(24, tracking: -.02))),
                if (verified) ...[const SizedBox(width: 6), Semantics(label: d.s('common.verifiedStudent'), child: Container(width: 22, height: 22, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle),
                    child: const Center(child: PaIcon('check', size: 12, color: Colors.white))))],
              ]),
              // An inline span in a 16/24 block on the web: each of its lines takes the parent's 24px line box.
              if (sub.isNotEmpty) Text(sub, style: PaType.sub.copyWith(height: 24 / 13, leadingDistribution: TextLeadingDistribution.even)),
            ])),
          ]),
          const SizedBox(height: 14),
          PaKpis(start: true, items: [('${confirmed.length + memberships.length}', d.s('cv.confirmed')), ('${hours % 1 == 0 ? hours.toInt() : hours} h', d.s('cv.hours')),
            ('$distinctionCount', distinctionCount == 1 ? d.s('cv.honorOne') : d.s('cv.honors'))]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: PaButton(d.s('cv.preview'), icon: 'eye', block: true, onTap: () => context.push('/app/cv/preview'))),
            if (publicUrl != null) ...[const SizedBox(width: 8), PaIconButton('share', label: d.s('cv.shareLink'), onTap: () => _share(publicUrl, name, str(p['headline'], sub)))],
            const SizedBox(width: 8),
            PaButton(d.s('cv.pdf'), icon: 'download', kind: PaBtnKind.soft, onTap: () => context.push('/app/cv/preview?print=1')),
          ]),
        ])),
        PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [Expanded(child: Text(d.s('cv.about'), style: PaType.h3)), PaLinkButton(d.s('cv.edit'), link: true, onTap: () => context.go('/app/profile?section=about'))]),
          const SizedBox(height: 12),
          CssText(bio.isNotEmpty ? bio : d.s('cv.aboutEmpty'), style: PaType.text(15, color: bio.isNotEmpty ? Pa.muted : Pa.soft, height: 1.55)),
          if (skills.isNotEmpty) ...[
            const SizedBox(height: 12),
            for (final (i, s) in skills.take(3).indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 10), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [Expanded(child: Text(s.key, style: PaType.sub)), AnimatedNumberText('${s.value}', style: PaType.monoLabel(color: Pa.soft, weight: FontWeight.w500, height: 1.5))]),
              const SizedBox(height: 4),
              PaFill((s.value / skills.first.value).clamp(0, 1), thin: true, track: Pa.b100),
            ])),
          ],
        ])),
        PaSegmented(counting: true, items: [for (final t in tabs) '${t.$2} · ${t.$3}'], index: tabs.indexWhere((t) => t.$1 == _tab), onChanged: (i) => setState(() => _tab = tabs[i].$1)),
        DirectionalSwitcher(index: tabs.indexWhere((t) => t.$1 == _tab), child: PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: entryList))),
        Text(d.s('cv.note'), textAlign: TextAlign.center, style: PaType.hint),
      ],
    );
  }

  void _share(String url, String name, String line) {
    final d = ref.read(dictProvider);
    openShareSheet(context, ref, title: d.s('cv.shareLink'), hint: d.s('cv.note'), url: url, heading: name, line: line);
  }


}

/// CvPreviewDocument: the student's CV as the public page shows it (GET /api/cv/me/preview).
class CvPreviewDocument extends ConsumerWidget {
  const CvPreviewDocument({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final v = ref.watch(swr(cvPreviewKey));
    if (v.hasError && !v.hasValue) return LoadError(message: d.s('cv.loadFailed'), onRetry: () => revalidate(ref, cvPreviewKey));
    if (!v.hasValue) return const PaSkeleton(height: 420);
    final data = asMap(v.value);
    return CvDocument(data: data, embedded: true);
  }
}

class _DescriptionSheet extends ConsumerStatefulWidget {
  const _DescriptionSheet({required this.entry, required this.controller});
  final Map<String, dynamic> entry;
  final TextEditingController controller;
  @override
  ConsumerState<_DescriptionSheet> createState() => _DescriptionSheetState();
}

class _DescriptionSheetState extends ConsumerState<_DescriptionSheet> {
  bool _saving = false;
  @override
  void initState() { super.initState(); widget.controller.addListener(() => setState(() {})); }
  @override
  void dispose() { widget.controller.dispose(); super.dispose(); }

  Future<void> _save() async {
    final d = ref.read(dictProvider);
    setState(() => _saving = true);
    try {
      await api.patch('/api/cv/entries/${widget.entry['id']}/learnings', {'learnings': widget.controller.text.trim()});
      toast(d.s('cv.saved'), success: true);
      if (mounted) Navigator.of(context).pop(widget.controller.text.trim());
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : d.s('cv.saveFailed'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final c = widget.controller;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Transform.translate(offset: const Offset(0, -6), child: Text(str(widget.entry['title'], str(widget.entry['event_title'])), style: PaType.sub)),
      const SizedBox(height: 8),
      PaTextField(label: d.s('cv.description'), hint: d.s('cv.descriptionPh'), controller: c, maxLines: 5, maxLength: 500, ownCounter: true),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: Text(d.s('cv.appearsUnder'), style: PaType.hint)),
        AnimatedNumberText(d.s('cv.countLabel', {'n': c.text.length}), style: PaType.hint),
      ]),
      const SizedBox(height: 14),
      Text(d.s('cv.ideas'), style: PaType.hint),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final idea in [d.s('cv.idea1'), d.s('cv.idea2'), d.s('cv.idea3')]) PaPressable(
        onTap: () {
          final add = idea.replaceAll('…', ' ');
          c.text = c.text.isEmpty ? add : '${c.text.trimRight()} $add';
          if (c.text.length > 500) c.text = c.text.substring(0, 500);
        },
        child: DashedBox(radius: 999, color: Pa.b300, fill: Colors.white, padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Text(idea, style: PaType.text(13, weight: FontWeight.w600, color: Pa.b800, height: PaType.normalGeist))),
      )]),
      const SizedBox(height: 14),
      Row(children: [
        PaButton(d.s('common.cancel'), kind: PaBtnKind.soft, onTap: _saving ? null : () => Navigator.of(context).pop()),
        const SizedBox(width: 10),
        Expanded(child: PaButton(_saving ? d.s('common.saving') : d.s('common.save'), size: PaBtnSize.lg, block: true, onTap: _saving ? null : _save)),
      ]),
    ]);
  }
}

/// `.seg.mini` whose buttons carry an icon before the label (CV visibility), with sliding white pill.
class PaSegmentedIcons extends StatelessWidget {
  const PaSegmentedIcons({super.key, required this.items, required this.index, required this.onChanged, this.mini = false, this.enabled = true});
  final List<(String, String)> items;
  final int index;
  final ValueChanged<int> onChanged;
  final bool mini, enabled;
  @override
  Widget build(BuildContext context) {
    final count = items.length;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
      child: LayoutBuilder(
        builder: (context, c) {
          const gap = 4.0;
          final slotW = count > 0 ? (c.maxWidth - gap * (count - 1)) / count : 0.0;
          final active = count > 0 ? index.clamp(0, count - 1) : 0;
          return Stack(
            children: [
              if (count > 0 && slotW > 0)
                AnimatedPositioned(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.curve,
                  left: active * (slotW + gap),
                  top: 0,
                  bottom: 0,
                  width: slotW,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(mini ? 10 : 12),
                      boxShadow: const [BoxShadow(color: Color(0x1A172B63), blurRadius: 6, offset: Offset(0, 2))],
                    ),
                  ),
                ),
              Row(children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  Expanded(child: Semantics(selected: i == index, child: PaPressable(
                    onTap: enabled ? () { if (i != index) onChanged(i); } : null,
                    child: SizedBox(
                      height: mini ? 32 : 42,
                      child: Center(
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          PaIcon(items[i].$1, size: 14, color: i == index ? Pa.b800 : Pa.soft),
                          const SizedBox(width: 4),
                          AnimatedDefaultTextStyle(
                            duration: Motion.of(context, Motion.fast),
                            style: PaType.text(mini ? 12 : 13.5, weight: FontWeight.w600, color: i == index ? Pa.b800 : Pa.soft, height: PaType.normalGeist),
                            child: Text(items[i].$2),
                          ),
                        ]),
                      ),
                    ),
                  ))),
                ],
              ]),
            ],
          );
        },
      ),
    );
  }
}
