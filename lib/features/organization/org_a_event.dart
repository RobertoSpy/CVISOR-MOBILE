import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/sheets.dart' show PaVideoBox;
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../shells.dart';
import '../student/event_detail.dart' show publicSite;
import 'org_a_common.dart';
import 'org_a_presence.dart';
import 'org_meeting_series.dart';
import '../../core/ui/motion.dart';
// app/(organization)/organization/opportunities/[id]/page.tsx: the organizer's panel over the event page.

class OrgEventScreen extends ConsumerStatefulWidget {
  const OrgEventScreen({super.key, required this.id, this.presence = false});
  final String id;
  final bool presence;
  @override
  ConsumerState<OrgEventScreen> createState() => _OrgEventScreenState();
}

class _OrgEventScreenState extends ConsumerState<OrgEventScreen> {
  Map<String, dynamic>? _opp;
  bool _loading = true, _notFound = false;
  String _range = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool initial = true}) async {
    try {
      final data = asMap(await api.get('/api/organizations/opportunities/${widget.id}'));
      _opp = data['opportunity'] is Map ? asMap(data['opportunity']) : data;
    } catch (e) {
      if (e is ApiError && e.status == 404) _notFound = true;
    } finally {
      if (mounted) {
        setState(() => _loading = false);
        if (initial && widget.presence && _opp != null) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _qrSheet(); });
      }
    }
  }

  bool get _locked => ref.read(currentProfileProvider).completion < organizationCompletionThreshold;
  String get _publicUrl => '$publicSite/oportunitati/${str(_opp?['slug']).isNotEmpty ? _opp!['slug'] : (_opp?['id'] ?? widget.id)}';

  void _qrSheet() {
    final d = ref.read(dictProvider);
    final o = _opp!;
    const pr = 'orgApp.presence';
    final isRec = o['type'] == 'recrutare';
    final archived = o['status'] == 'archived';
    showPaSheet(context, title: isRec ? d.t('$pr.interviewTitle') : d.t('$pr.title'), builder: (ctx) => isRec
        ? OaStack(gap: 14, children: [
            Text(d.t('$pr.interviewBody'), style: PaType.text(14, color: Pa.muted, height: 1.4)),
            archived ? PaNote(d.t('$pr.interviewClosed'), tone: PaNoteTone.blue) : OaScanner(oppId: widget.id),
          ])
        : OaStack(gap: 14, children: [
            OaPresence(oppId: widget.id, expired: oaIsOver(o)),
            if (o['type'] != 'sedinta' && !_locked) PaButton(d.t('$pr.manual'), kind: PaBtnKind.soft, size: PaBtnSize.lg, block: true, onTap: () {
              Navigator.of(ctx).pop();
              context.push('/organization/opportunities/${widget.id}/confirmare');
            }),
          ]));
  }

  void _shareSheet(String kind, String whenText, String place) {
    final d = ref.read(dictProvider);
    const ev = 'orgApp.event';
    final o = _opp!;
    final url = _publicUrl;
    showPaSheet(context, title: d.t('$ev.shareTitle'), builder: (ctx) => _Share(opp: o, id: widget.id, kind: kind, url: url,
        line: [whenText, str(o['event_time']), place].where((s) => s.isNotEmpty).join(' · '), showLine: whenText.isNotEmpty));
  }

  Future<void> _deleteSheet() async {
    final d = ref.read(dictProvider);
    const ev = 'orgApp.event';
    final router = GoRouter.of(context);
    await showPaSheet(context, title: d.t('$ev.deleteTitle'), builder: (ctx) => _Delete(title: str(_opp!['title']), onDelete: () async {
      try {
        await api.delete('/api/organizations/opportunities/${widget.id}');
        toast(d.t('$ev.deleted'), success: true);
        revalidate(ref, key('/api/organizations/opportunities'));
        // React router.push remounts the list; go() may reuse the list page already in the stack, so tell it to reload.
        orgEventsChanged.value++;
        if (ctx.mounted) Navigator.of(ctx).pop();
        router.go('/organization/opportunities');
        return true;
      } catch (_) {
        toast(d.t('$ev.deleteFailed'), error: true);
        return false;
      }
    }));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const ev = 'orgApp.event';
    if (_loading) return const OaDetailSkeleton();
    final o = _opp;
    if (o == null || _notFound) return OaNotFound(backLabel: d.t('$ev.backToEvents'), backHref: '/organization/opportunities', message: d.t('$ev.notFound'));
    final locked = ref.watch(currentProfileProvider).completion < organizationCompletionThreshold;
    final type = str(o['type']);
    final hasRoster = !['recrutare', 'anunt', 'sedinta'].contains(type);
    final funnel = asMap(ref.watch(swr(key('/api/organizations/opportunities/${widget.id}/funnel', {'days': _range == 'week' ? 7 : null}))).value);
    final roster = hasRoster && !locked ? asMap(ref.watch(swr(key('/api/organizations/opportunities/${widget.id}/confirmation-roster', {'summary': true}))).value) : const <String, dynamic>{};

    final expired = oaIsOver(o);
    final archived = o['status'] == 'archived';
    final isRec = type == 'recrutare', isMeeting = type == 'sedinta', isAnn = type == 'anunt', isParty = type == 'petrecere';
    final kind = oaKind(d, type);
    final today = bucharestDay();
    final last = [oaDay(o['event_end_date']), oaDay(o['event_start_date']), oaDay(o['deadline'])].firstWhere((s) => s.isNotEmpty, orElse: () => '');
    final daysLeft = last.isEmpty ? null : DateTime.parse(last).difference(DateTime.parse(today)).inDays;
    final statusText = archived ? d.t('$ev.statusArchived') : expired ? d.t('$ev.statusOver')
        : '${d.t('$ev.statusActive')}${daysLeft != null && daysLeft >= 0 ? ' · ${daysLeft == 0 ? d.t('$ev.lastDay') : d.t('$ev.daysLeft', {'n': daysLeft})}' : ''}';
    // A roster that does not say how many is unknown, not zero (the site's `?? null`).
    final accepted = roster['accepted'] == null ? null : toInt(roster['accepted']);
    final present = roster['present'] == null ? null : toInt(roster['present']);
    final views = toInt(asMap(funnel['views'])['total']);
    final rows = funnel.isEmpty ? <(String, int, Color)>[] : [
      (d.t('$ev.seen'), views, Pa.b300),
      (d.t('$ev.applied'), toInt(funnel['applied']), Pa.b500),
      if (_range == 'all' && accepted != null) ...[(d.t('$ev.acceptedF'), accepted, Pa.e500), (d.t('$ev.presentF'), present ?? 0, Pa.e600)],
    ];
    final funnelMax = rows.fold<int>(1, (m, r) => r.$2 > m ? r.$2 : m);
    final conv = views > 0 ? oaPct(toInt(funnel['applied']), views) : '–';
    final fromNotif = oaPct(toInt(asMap(funnel['views'])['notification']), views, decimals: 0);
    final start = oaDay(o['event_start_date']), end = oaDay(o['event_end_date']);
    String fmtDay(String v) => fmtDate(v, 'EEE d MMM', d.locale, capitalize: false);
    final whenText = start.isEmpty ? '' : (end.isNotEmpty && end != start ? '${fmtDay(start)} – ${fmtDay(end)}' : fmtDay(start));
    final place = truthy(o['event_is_online']) ? d.t('$ev.online') : [str(o['location']), str(o['city'])].where((s) => s.isNotEmpty).join(', ');
    final spots = o['available_spots'] == null ? 0 : toInt(o['available_spots']);
    final taken = toInt(o['participant_count']);
    final pending = toInt(o['pending_count']);
    final participantsHref = isRec ? '/organization/students?status=pending' : '/organization/opportunities/${widget.id}/participants';
    final agenda = oaContentRows(o['agenda']);
    final faq = oaContentRows(o['faq']);
    final banner = str(o['banner_image']).trim();

    Widget ptile({required Widget top, required String label, VoidCallback? onTap, bool disabled = false}) => Expanded(child: Opacity(
          opacity: disabled ? .55 : 1,
          child: PaPressable(onTap: disabled ? null : onTap, semanticLabel: label, child: Container(
            constraints: const BoxConstraints(minHeight: 82), padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: Pa.shadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              top,
              const SizedBox(height: 6),
              Text(label, style: PaType.text(12, weight: FontWeight.w600, color: Pa.muted, height: 1.25)),
            ]),
          )),
        ));
    TextStyle num([Color c = Pa.ink]) => PaType.num(PaType.disp(24, height: 1, color: c, tracking: -.02));
    final qrTop = const PaIcon('qr', size: 26, color: Pa.b700);
    final tiles = <Widget>[
      locked
          ? ptile(top: const PaIcon('lock', size: 22, color: Pa.ink), label: d.t('$ev.participants'), disabled: true)
          : ptile(top: isMeeting ? const PaIcon('team', size: 24, color: Pa.ink) : AnimatedNumberText('$taken', style: num()),
              label: isMeeting ? d.t('$ev.meetingAttendance') : isRec ? d.t('$ev.candidates') : '${d.t('$ev.applications')}${pending > 0 ? ' · ${d.t('$ev.newOnes', {'n': pending})}' : ''}',
              onTap: () => context.push(participantsHref)),
      if (!isMeeting && !isRec) accepted != null
          ? ptile(top: AnimatedNumberText('$accepted', style: num(Pa.e700)), label: d.t('$ev.accepted'), onTap: () => context.push('/organization/opportunities/${widget.id}/participants?tab=accepted'))
          : ptile(top: AnimatedNumberText(spots > 0 ? '$taken/$spots' : '$taken', style: num()), label: d.t('$ev.spots')),
      isRec ? ptile(top: qrTop, label: d.t('$ev.interviewQr'), onTap: _qrSheet, disabled: archived) : ptile(top: qrTop, label: d.t('$ev.qr'), onTap: _qrSheet),
    ];

    final panel = CustomPaint(
      foregroundPainter: _DashedBorder(),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), gradient: cssLinearGradient(160, const Size(358, 400), [Pa.tintBlue, Colors.white], [0, .6])),
        child: OaStack(gap: 14, children: [
          Row(children: [
            Expanded(child: Text(d.t('$ev.onlyYou'), style: PaType.text(13, weight: FontWeight.w700, color: Pa.b700))),
            PaStatus(statusText, tone: archived || expired ? PaStTone.off : PaStTone.ok),
          ]),
          if (!isAnn) IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (var i = 0; i < tiles.length; i++) ...[if (i > 0) const SizedBox(width: 8), tiles[i]],
            for (var i = tiles.length; i < 3; i++) ...[const SizedBox(width: 8), const Expanded(child: SizedBox())],
          ])),
          if (funnel.isNotEmpty) OaStack(gap: 10, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: Text(d.t('$ev.stats'), style: PaType.text(15, weight: FontWeight.w700, color: Pa.foreground))),
              SizedBox(width: 120, child: PaSegmented(mini: true, items: [d.t('$ev.total'), d.t('$ev.week')], index: _range == 'all' ? 0 : 1,
                  onChanged: (i) => setState(() => _range = i == 0 ? 'all' : 'week'))),
            ]),
            DirectionalSwitcher(index: _range == 'all' ? 0 : 1, child: OaStack(gap: 10, children: [
              for (final (label, n, color) in rows) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [Expanded(child: Text(label, style: PaType.text(13, color: Pa.muted))), AnimatedNumberText('$n', style: PaType.text(13, weight: FontWeight.w700, color: Pa.foreground))]),
                const SizedBox(height: 5),
                ClipRRect(borderRadius: BorderRadius.circular(6), child: Container(height: 10, color: Pa.b50, child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ((n / funnelMax) * 100).round().clamp(2, 100) / 100), duration: Motion.of(context, const Duration(milliseconds: 1100)), curve: Pa.ease,
                  builder: (_, v, _) => FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: v, child: ColoredBox(color: color)),
                ))),
              ]),
            ])),
            Row(children: [
              for (final (i, (v, l)) in [(conv, d.t('$ev.conversion')), ('${toInt(funnel['shares'])}', d.t('$ev.shares')), (fromNotif, d.t('$ev.fromNotif'))].indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                  child: Column(children: [
                    AnimatedNumberText(v, style: PaType.disp(22, height: 1, color: Pa.b700, tracking: 0)),
                    const SizedBox(height: 3),
                    Text(l, textAlign: TextAlign.center, style: PaType.text(11.5, color: Pa.muted)),
                  ]),
                )),
              ],
            ]),
            if (_range == 'week' && accepted != null) Text(d.t('$ev.weekNote'), style: PaType.hint),
          ]),
          Row(children: [
            if (!archived && o['status'] != 'expired') ...[
              Expanded(child: PaButton(d.t('$ev.edit'), kind: PaBtnKind.soft, size: PaBtnSize.sm, block: true, onTap: () async {
                // Back from the edit (the list) returns here: reload, as React remounts the page from history.
                await context.push('/organization/opportunities?edit=${widget.id}');
                if (mounted) _load(initial: false);
              })),
              const SizedBox(width: 8),
            ],
            Expanded(child: PaButton(d.t('$ev.delete'), kind: PaBtnKind.red, size: PaBtnSize.sm, block: true, onTap: _deleteSheet)),
          ]),
          if (isMeeting && o['meeting_series_id'] != null) MeetingSeriesPanel(
            seriesId: toInt(o['meeting_series_id']),
            meetingId: toInt(o['id'] ?? widget.id),
            onMeetingRemoved: (next) {
              revalidate(ref, key('/api/organizations/opportunities'));
              if (next != null) { context.pushReplacement('/organization/opportunities/$next'); } else { context.go('/organization/opportunities'); }
            },
          ),
          if (isMeeting) Text(d.t('$ev.meetingNote'), style: PaType.hint),
          Text(d.t('$ev.asStudents'), textAlign: TextAlign.center, style: PaType.hint),
        ]),
      ),
    );

    return PaPage(
      gap: 18,
      padding: EdgeInsets.fromLTRB(16, 0, 16, (ShellScope.tabbarOf(context) ? 120 : 40) + MediaQuery.paddingOf(context).bottom),
      onRefresh: () async { revalidateWhere(ref, (k) => k.contains('/opportunities/${widget.id}/')); await _load(); },
      children: [
        OaHeroCover(opp: o, seed: o['id'] ?? widget.id, backHref: '/organization/opportunities', backLabel: d.t('$ev.back'), extra: [
          Positioned(right: 16, top: 16, child: PaIconButton('share', label: d.t('$ev.share'), onTap: () => _shareSheet(kind, whenText, place))),
          Positioned(left: 16, bottom: 16, child: OaCoverTag('$kind${truthy(o['is_program']) ? ' · Program' : ''}')),
        ]),
        Text(str(o['title']), style: PaType.disp(38, height: .92, tracking: -.02)),
        panel,
        OaInfoGrid(items: oaFacts(d, o, seats: spots > 0 ? d.t('$ev.seatsFree', {'n': (spots - taken).clamp(0, spots), 'total': spots}) : d.t('$ev.unlimited'))),
        if (!isAnn && !isMeeting && !isRec) PaCard(pad: true, child: OaStack(gap: 6, children: [
          Text(d.t('$ev.whatTheyGet'), style: PaType.h3),
          Text(isParty ? d.t('$ev.cvVolunteers') : d.t('$ev.cvLine'), style: PaType.text(14, color: Pa.muted, height: 1.4)),
        ])),
        if (((o['competency_group_ids'] as List?) ?? const []).isNotEmpty || oaTags(o['tags']).isNotEmpty || ((o['skills'] as List?) ?? const []).isNotEmpty) OaSkills(opp: o),
        if (str(o['description']).isNotEmpty) OaAbout(text: str(o['description'])),
        if (agenda.isNotEmpty) OaAgenda(rows: agenda),
        if (str(o['promo_video']).isNotEmpty) OaSection(title: d.t('$ev.video'), child: PaCard(padding: const EdgeInsets.all(24), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: const Color(0xFFFEF2F2), borderRadius: BorderRadius.circular(8)),
                child: Text('▶', style: PaType.text(14, color: const Color(0xFFDC2626)))),
            const SizedBox(width: 8),
            Text('Video Promo', style: PaType.text(20, weight: FontWeight.w700, color: const Color(0xFF111827))),
          ]),
          const SizedBox(height: 24),
          PaVideoBox(url: str(o['promo_video']), label: d.t('opportunityPage.videoTitle'),
              poster: AppCover(type: type, seed: '${o['id']}-video', banner: banner.isEmpty ? null : banner, height: 200)),
        ]))),
        if (faq.isNotEmpty) OaFaq(rows: faq),
        if (str(o['cta_url']).isNotEmpty) OaExternalLink(label: d.t('$ev.external'), url: str(o['cta_url']), hint: d.t('$ev.externalHint')),
      ],
    );
  }
}

class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(RRect.fromRectAndRadius((Offset.zero & size).deflate(.75), const Radius.circular(22)));
    final p = Paint()..color = Pa.b200..style = PaintingStyle.stroke..strokeWidth = 1.5;
    for (final m in path.computeMetrics()) {
      for (var dist = 0.0; dist < m.length; dist += 9) { canvas.drawPath(m.extractPath(dist, dist + 5), p); }
    }
  }
  @override
  bool shouldRepaint(_DashedBorder old) => false;
}

class _Share extends ConsumerStatefulWidget {
  const _Share({required this.opp, required this.id, required this.kind, required this.url, required this.line, required this.showLine});
  final Map<String, dynamic> opp;
  final String id, kind, url, line;
  final bool showLine;
  @override
  ConsumerState<_Share> createState() => _ShareState();
}

class _ShareState extends ConsumerState<_Share> {
  bool _copied = false;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const ev = 'orgApp.event';
    final o = widget.opp;
    final banner = str(o['banner_image']).trim();
    return OaStack(gap: 14, children: [
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppCover(type: str(o['type']), seed: o['id'] ?? widget.id, banner: banner.isEmpty ? null : banner, height: 84,
              child: Positioned(left: 12, top: 12, child: OaCoverTag(widget.kind))),
          Padding(padding: const EdgeInsets.all(14), child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(o['title']), style: PaType.text(17, weight: FontWeight.w700, height: 1.2, color: Pa.foreground)),
              if (widget.showLine) ...[const SizedBox(height: 4), Text(widget.line, style: PaType.sub)],
              const SizedBox(height: 8),
              Text(d.t('$ev.shareHint'), style: PaType.hint),
            ])),
            const SizedBox(width: 14),
            Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), boxShadow: Pa.shadow),
                child: QrImageView(data: widget.url, size: 96, padding: const EdgeInsets.all(4))),
          ])),
        ]),
      ),
      Container(
        constraints: const BoxConstraints(minHeight: 52), padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
        decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
        child: Row(children: [
          Expanded(child: Text(widget.url.replaceFirst(RegExp(r'^https?://'), ''), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w600, color: Pa.b800))),
          const SizedBox(width: 8),
          PaButton(_copied ? d.t('$ev.copied') : d.t('$ev.copy'), size: PaBtnSize.sm, onTap: () async {
            await Clipboard.setData(ClipboardData(text: widget.url));
            if (mounted) setState(() => _copied = true);
            Future.delayed(const Duration(milliseconds: 1600), () { if (mounted) setState(() => _copied = false); });
          }),
        ]),
      ),
      Row(children: [
        Expanded(child: PaButton(d.t('$ev.whatsapp'), kind: PaBtnKind.soft, block: true, onTap: () => launchUrl(
            Uri.parse('https://wa.me/?text=${Uri.encodeComponent('${o['title']} ${widget.url}')}'), mode: LaunchMode.externalApplication))),
        const SizedBox(width: 8),
        Expanded(child: PaButton(d.t('$ev.more'), kind: PaBtnKind.soft, block: true, onTap: () => SharePlus.instance.share(ShareParams(title: str(o['title']), uri: Uri.parse(widget.url))))),
      ]),
    ]);
  }
}

class _Delete extends ConsumerStatefulWidget {
  const _Delete({required this.title, required this.onDelete});
  final String title;
  final Future<bool> Function() onDelete;
  @override
  ConsumerState<_Delete> createState() => _DeleteState();
}

class _DeleteState extends ConsumerState<_Delete> {
  bool _busy = false;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const ev = 'orgApp.event';
    return PopScope(canPop: !_busy, child: OaStack(gap: 14, children: [
      Text(d.t('$ev.deleteBody', {'title': widget.title}), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      Row(children: [
        PaButton(d.t('$ev.cancel'), kind: PaBtnKind.soft, onTap: _busy ? null : () => Navigator.of(context).pop()),
        const SizedBox(width: 10),
        Expanded(child: PaButton(d.t('$ev.deleteConfirm'), kind: PaBtnKind.red, block: true, onTap: _busy ? null : () async {
          setState(() => _busy = true);
          final ok = await widget.onDelete();
          if (!ok && mounted) setState(() => _busy = false);
        })),
      ]),
    ]));
  }
}
