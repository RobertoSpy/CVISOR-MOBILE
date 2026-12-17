import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/sheets.dart' show PaVideoBox;
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'org_a_common.dart';

// app/(organization)/organization/explore/[id]/page.tsx: another organization's event, as students see it.

class OrgExploreEventScreen extends ConsumerStatefulWidget {
  const OrgExploreEventScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<OrgExploreEventScreen> createState() => _OrgExploreEventScreenState();
}

class _OrgExploreEventScreenState extends ConsumerState<OrgExploreEventScreen> {
  Map<String, dynamic>? _opp;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      _opp = asMap(await api.get('/api/organizations/opportunities/explore/${widget.id}'));
    } catch (_) {
      _opp = null;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const ev = 'orgApp.event', x = 'orgApp.explore';
    const back = '/organization/opportunities?view=explore';
    if (_loading) return const OaDetailSkeleton();
    final o = _opp;
    if (o == null || o.isEmpty) return OaNotFound(backLabel: d.t('$x.back'), backHref: back, message: d.t('$x.notFound'));
    final type = str(o['type']);
    final isParty = type == 'petrecere';
    final over = oaIsOver(o);
    final kind = oaKind(d, type);
    final spots = o['available_spots'] == null ? 0 : toInt(o['available_spots']);
    final taken = toInt(o['participant_count']);
    final seats = o['participant_count'] == null
        ? (truthy(o['is_full']) ? d.t('$x.full') : spots > 0 ? '$spots' : d.t('$ev.unlimited'))
        : spots > 0 ? d.t('$ev.seatsFree', {'n': (spots - taken).clamp(0, spots), 'total': spots}) : d.t('$x.applicants', {'n': taken});
    final roleNames = {
      'participant': ((d.node(isParty ? 'orgApp.publish.roleGuest' : 'orgApp.publish.roleParticipant') as List?) ?? const ['']).first.toString(),
      'volunteer': ((d.node('orgApp.publish.roleVolunteer') as List?) ?? const ['']).first.toString(),
    };
    final roles = ((o['recruiting_roles'] as List?) ?? const []).map((r) => roleNames['$r']).whereType<String>().toList();
    final agenda = oaContentRows(o['agenda']);
    final faq = oaContentRows(o['faq']);
    final banner = str(o['banner_image']).trim();
    final orgName = str(o['organization_name']).isNotEmpty ? str(o['organization_name']) : 'CVISOR';

    return PaPage(
      gap: 18,
      padding: EdgeInsets.fromLTRB(16, 0, 16, (ShellScope.tabbarOf(context) ? 120 : 40) + MediaQuery.paddingOf(context).bottom),
      onRefresh: _load,
      children: [
        OaHeroCover(opp: o, seed: o['id'] ?? widget.id, backHref: back, backLabel: d.t('$x.back'), zoomBottom: over ? 56 : 16, extra: [
          Positioned(left: 16, bottom: 16, child: OaCoverTag('$kind${truthy(o['is_program']) ? ' · Program' : ''}')),
          if (over) Positioned(right: 16, bottom: 16, child: OaFlag(o['status'] == 'archived' ? d.t('$ev.statusArchived') : d.t('$ev.statusOver'), color: Pa.soft)),
        ]),
        Text(str(o['title']), style: PaType.disp(38, height: .92, tracking: -.02)),
        PaCard(child: PaRow(leading: const PaIco('flag'), title: orgName, chevron: false, titleMaxLines: 2, sub: null,
            trailing: null).buildWithHint(d.t('$x.by'), orgName)),
        PaNote(d.t('$x.notYours'), tone: PaNoteTone.blue),
        OaInfoGrid(items: oaFacts(d, o, seats: seats)),
        if (type != 'recrutare' && roles.isNotEmpty) OaSection(title: d.t('$x.recruiting'), child: Wrap(spacing: 6, runSpacing: 6, children: [for (final r in roles) PaTag(r)])),
        if (((o['competency_group_ids'] as List?) ?? const []).isNotEmpty || oaTags(o['tags']).isNotEmpty || ((o['skills'] as List?) ?? const []).isNotEmpty) OaSkills(opp: o),
        if (str(o['description']).isNotEmpty) OaAbout(text: str(o['description'])),
        if (agenda.isNotEmpty) OaAgenda(rows: agenda),
        if (str(o['promo_video']).isNotEmpty) OaSection(title: d.t('$ev.video'), child: PaVideoBox(url: str(o['promo_video']), label: d.t('$ev.video'),
            poster: AppCover(type: type, seed: '${o['id']}-video', banner: banner.isEmpty ? null : banner, height: 200))),
        if (faq.isNotEmpty) OaFaq(rows: faq),
        if (str(o['cta_url']).isNotEmpty) OaExternalLink(label: d.t('$x.external'), url: str(o['cta_url'])),
      ],
    );
  }
}

extension on PaRow {
  /// `.row.static` with the hint "Publicat de" above the organization's name.
  Widget buildWithHint(String hint, String name) => Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(children: [
          leading!,
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(hint, style: PaType.hint),
            Text(name, style: PaType.title.copyWith(color: Pa.ink)),
          ])),
        ]),
      );
}
