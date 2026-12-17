import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../common/image_lightbox.dart';
import '../student/event_card.dart' show opportunityTypeLabel;
import '../../core/ui/motion.dart';

// Pieces the organization screens of part A share: features/organization/events/eventDisplay.ts,
// OrgEventCard.tsx, the event page sections (infogrid, skills, about, agenda, FAQ) and small CSS pieces.

/// shared/lib/constants/competencies.ts COMPETENCIES (id → name), in their order.
const oaCompetencies = <(int, String)>[
  (1, 'Tech & Digital Skills'), (2, 'Leadership'), (3, 'Teamwork'), (4, 'Communication'),
  (5, 'Professionalism'), (6, 'Career Development'), (7, 'Critical Thinking'), (8, 'Equity & Inclusion'),
];

/// eventDisplay `day`: the first ten characters of a date (YYYY-MM-DD), empty when unset.
String oaDay(dynamic v) {
  if (v == null) return '';
  final s = v.toString();
  return s.length > 10 ? s.substring(0, 10) : s;
}

/// The type label of CategoryBanner (opportunityTypeLabel).
String oaKind(Dict d, dynamic type) => opportunityTypeLabel(d, type?.toString());

/// Local calendar day as YYYY-MM-DD (getEndOfDayTimestamp works in the device's day).
String _localDay(DateTime t) => '${t.year.toString().padLeft(4, '0')}-${t.month.toString().padLeft(2, '0')}-${t.day.toString().padLeft(2, '0')}';

/// shared/lib/opportunity.ts getIsOver: archived or expired, or its last day (a program's end, else the deadline) has passed.
bool oaIsOver(Map<String, dynamic> o) {
  final status = str(o['status']);
  if (status == 'archived' || status == 'expired') return true;
  final last = truthy(o['is_program']) ? o['event_end_date'] : o['deadline'];
  if (last == null || '$last'.isEmpty) return false;
  final s = '$last'.split('T').first.trim();
  if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s)) return s.compareTo(_localDay(DateTime.now())) < 0;
  final d = DateTime.tryParse('$last');
  return d != null && _localDay(d.toLocal()).compareTo(_localDay(DateTime.now())) < 0;
}

/// eventDisplay.whenLabel: "Azi", "Lun 27 oct", "Din 3 nov" for a program, "Până pe 30.10" for a recruitment.
String oaWhenLabel(Map<String, dynamic> e, Dict d) {
  final en = d.isEn;
  final start = oaDay(e['event_start_date']);
  final today = bucharestDay();
  final type = str(e['type']);
  if (type == 'recrutare' || type == 'anunt' || start.isEmpty) {
    final until = oaDay(e['deadline']);
    if (until.isEmpty) return '';
    return d.t('orgApp.events.until', {'date': fmtDate(until, en ? 'dd/MM' : 'dd.MM', d.locale, capitalize: false)});
  }
  if (truthy(e['is_program']) && start.compareTo(today) > 0) {
    return d.t('orgApp.events.from', {'date': fmtDate(start, 'd MMM', d.locale, capitalize: false).replaceFirst('.', '')});
  }
  final end = oaDay(e['event_end_date']).isNotEmpty ? oaDay(e['event_end_date']) : start;
  if (start.compareTo(today) <= 0 && today.compareTo(end) <= 0) return d.t('orgApp.events.today');
  final label = fmtDate(start, d.isEn ? 'EEE d MMM' : 'EEE, d MMM', d.locale, capitalize: false).replaceAll('.', '');
  return label.isEmpty ? label : label[0].toUpperCase() + label.substring(1);
}

/// eventDisplay.inRange: the event falls in this week or month (its day, its weeks, or the days left to apply).
bool oaInRange(Map<String, dynamic> e, String range) {
  if (range == 'any') return true;
  final today = bucharestDay();
  final horizon = bucharestDay(DateTime.now().add(Duration(days: range == 'week' ? 7 : 31)));
  final start = oaDay(e['event_start_date']).isNotEmpty ? oaDay(e['event_start_date']) : oaDay(e['deadline']);
  final end = oaDay(e['event_end_date']).isNotEmpty ? oaDay(e['event_end_date']) : start;
  if (start.isEmpty) return false;
  return start.compareTo(horizon) <= 0 && end.compareTo(today) >= 0;
}

/// eventDisplay.fold: lower case without diacritics.
String oaFold(String s) {
  const from = 'ăâîșşțţáàäéèëíìïóòöúùüçñ';
  const to = 'aaissttaaaeeeiiiooouuucn';
  var out = s.toLowerCase();
  for (var i = 0; i < from.length; i++) { out = out.replaceAll(from[i], to[i]); }
  return out;
}

/// eventDisplay.contentRows: agenda and FAQ as rows (a list of objects or lines, one text, or {text}).
List<dynamic> oaContentRows(dynamic field) {
  if (field == null) return const [];
  if (field is List) {
    return field.where((item) => item is String ? item.trim().isNotEmpty : item is Map && item.values.any((v) => v != null && v != '' && v != false && v != 0)).toList();
  }
  List<String> lines(String s) => s.split('\n').map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  if (field is String) return lines(field);
  if (field is Map && field['text'] is String) return lines(field['text']);
  return const [];
}

/// Tags arrive as a list or one comma-separated text.
List<String> oaTags(dynamic tags) {
  if (tags is List) return tags.map((t) => '$t').toList();
  if (tags is String) return tags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  return const [];
}

/// "1,5%": one decimal with a comma, as the web's toFixed(1).replace(".", ",").
/// percent.ts formatSharePercent: `part` as a share of `whole`, between 0 and 100 (applications can outnumber the counted
/// views: shares, direct links, one view per device), "12,5%" or "13%" ([decimals] 0), "–" when there is nothing to divide.
String oaPct(num part, num whole, {int decimals = 1, String empty = '–'}) {
  if (!(whole > 0)) return empty;
  final share = (part / whole * 100).clamp(0, 100);
  return '${decimals > 0 ? share.toStringAsFixed(decimals).replaceAll('.', ',') : share.round()}%';
}

/// toLocaleString("ro-RO") of a whole number: 12.345.
String oaThousands(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '${n < 0 ? '-' : ''}$b';
}

/// `.flag` on a cover: a white pill, 12/700 b800 (or the given colour), gap 5 to a leading mark.
class OaFlag extends StatelessWidget {
  const OaFlag(this.text, {super.key, this.color = Pa.b800, this.leading});
  final String text;
  final Color color;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (leading != null) ...[leading!, const SizedBox(width: 5)],
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, weight: FontWeight.w700, color: color))),
        ]),
      );
}

/// `.live`: the emerald dot with its pulse ring (pa-live, 1.6 s).
class OaLiveDot extends StatefulWidget {
  const OaLiveDot({super.key});
  @override
  State<OaLiveDot> createState() => _OaLiveDotState();
}

class _OaLiveDotState extends State<OaLiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final t = MediaQuery.of(context).disableAnimations ? 1.0 : (_c.value / .7).clamp(0.0, 1.0);
          return Container(width: 8, height: 8, decoration: BoxDecoration(color: Pa.e500, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Pa.e500.withValues(alpha: .6 * (1 - t)), spreadRadius: 8 * t)]));
        },
      );
}

/// `.lbl`: a 14/600 label.
class OaLbl extends StatelessWidget {
  const OaLbl(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(text, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink));
}

/// A column with the `.stack` gap (8, `.lg` 14) between its children.
class OaStack extends StatelessWidget {
  const OaStack({super.key, required this.children, this.gap = 8, this.cross = CrossAxisAlignment.stretch});
  final List<Widget> children;
  final double gap;
  final CrossAxisAlignment cross;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: cross, mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < children.length; i++) ...[if (i > 0) SizedBox(height: gap), children[i]],
      ]);
}

/// `.btn.btn-soft.sm` with something after the label (the `.count` of new applications).
class OaSoftButton extends StatelessWidget {
  const OaSoftButton(this.label, {super.key, this.onTap, this.trailing, this.icon, this.small = true});
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;
  final String? icon;
  final bool small;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap, semanticLabel: label,
        child: Container(
          height: small ? 38 : 46, padding: EdgeInsets.symmetric(horizontal: small ? 14 : 18),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (icon != null) ...[PaIcon(icon!, size: 18, color: Pa.b700), const SizedBox(width: 8)],
            Text(label, style: PaType.text(small ? 13 : 14, weight: FontWeight.w600, color: Pa.b700, height: 1)),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          ]),
        ),
      );
}

/// `.iconbtn.sm` (38, radius 12) with its own colours and an 18px icon.
class OaSmallIconButton extends StatelessWidget {
  const OaSmallIconButton(this.icon, {super.key, required this.onTap, required this.label, this.bg = Pa.b50, this.color = Pa.ink, this.size = 18});
  final String icon, label;
  final VoidCallback? onTap;
  final Color bg, color;
  final double size;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap, semanticLabel: label,
        child: Container(height: 38, constraints: const BoxConstraints(minWidth: 38), decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
            child: RevealLabel(label: label, size: 38, onTap: onTap, color: color, icon: MorphIcon(child: PaIcon(icon, key: ValueKey(icon), size: size, color: color)))),
      );
}

/// OrgEventCard: cover with kind and date, the numbers that matter, its actions.
class OaEventCard extends ConsumerWidget {
  const OaEventCard({super.key, required this.event, required this.own, required this.canEdit, this.onEdit, this.onDelete});
  final Map<String, dynamic> event;
  final bool own, canEdit;
  final VoidCallback? onEdit, onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    const e = 'orgApp.events';
    final status = str(event['status']);
    final archived = status == 'archived';
    final type = str(event['type']);
    final kind = oaKind(d, type) + (truthy(event['is_program']) ? ' · ${d.t('$e.program')}' : '') + (event['meeting_series_id'] != null ? ' · ${d.t('orgApp.meetingSeries.chip')}' : '');
    final when = oaWhenLabel(event, d);
    final id = event['id'];
    final href = own ? '/organization/opportunities/$id' : '/organization/explore/$id';
    final views = toInt(event['view_count']);
    final participants = toInt(event['participant_count']);
    final pending = toInt(event['pending_count']);
    final sub = own
        ? [
            if (views > 0) d.t('$e.seen', {'n': views}),
            if (type != 'anunt' && type != 'sedinta') participants == 1 ? d.t('$e.applicationsOne') : d.t('$e.applications', {'n': participants}),
            if (pending > 0) d.t('$e.newToSee', {'n': pending}),
          ].join(' · ')
        : [str(event['organization_name']).isNotEmpty ? str(event['organization_name']) : str(event['org_name']),
            str(event['location']).isNotEmpty ? str(event['location']) : str(event['city'])].where((s) => s.isNotEmpty).join(' · ');

    return PaCard(
      textColor: Pa.ink,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaPressable(
          onTap: () => context.push(href), scale: .99,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AppCover(type: type, seed: id ?? '', banner: event['banner_image']?.toString(), child: Positioned.fill(child: Stack(children: [
              Positioned(left: 12, top: 12, right: when.isNotEmpty ? null : 12, child: Align(alignment: Alignment.topLeft, child: OaFlag(kind))),
              if (when.isNotEmpty) Positioned(right: 12, top: 12, child: OaFlag(when)),
              if (archived) Positioned(left: 12, bottom: 12, child: OaFlag(d.t('$e.archivedFlag'), color: Pa.soft)),
            ]))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(str(event['title']), style: PaType.text(17, weight: FontWeight.w700, height: 1.25)),
                if (sub.isNotEmpty) ...[const SizedBox(height: 4), Text(sub, style: PaType.sub)],
              ]),
            ),
          ]),
        ),
        if (own) Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
          child: Row(children: [
            if (!archived && status != 'expired' && canEdit && onEdit != null) ...[PaButton(d.t('$e.edit'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: onEdit), const SizedBox(width: 8)],
            if (type != 'anunt') OaSoftButton(d.t('$e.participants'),
                // A recruitment's candidates are the team's requests to join; any other event has its own list.
                onTap: () => context.push(type == 'recrutare' ? '/organization/students?status=pending' : '/organization/opportunities/$id/participants'),
                trailing: pending > 0 ? PaCount(pending) : null),
            const Spacer(),
            if (canEdit && onDelete != null) OaSmallIconButton('trash', label: d.t('$e.delete'), onTap: onDelete, bg: Pa.dangerBg, color: Pa.danger),
          ]),
        ),
      ]),
    );
  }
}

/// A section of the event page: the `.h3` title over its content (`.stack`).
class OaSection extends StatelessWidget {
  const OaSection({super.key, required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(title, style: PaType.h3),
        const SizedBox(height: 8),
        child,
      ]);
}

/// `.tag` / `.tag.ok` chips of competencies, skills and tags.
class OaSkills extends ConsumerWidget {
  const OaSkills({super.key, required this.opp});
  final Map<String, dynamic> opp;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final ids = ((opp['competency_group_ids'] as List?) ?? const []).map(toInt).toList();
    final comps = [for (final id in ids) ...oaCompetencies.where((c) => c.$1 == id).map((c) => c.$2)];
    final skills = ((opp['skills'] as List?) ?? const []).map((s) => '$s').toList();
    final tags = oaTags(opp['tags']);
    if (comps.isEmpty && skills.isEmpty && tags.isEmpty) return const SizedBox.shrink();
    return OaSection(title: d.t('orgApp.event.skills'), child: Wrap(spacing: 6, runSpacing: 6, children: [
      for (final c in comps) PaTag(c, kind: PaTagKind.ok),
      for (final s in skills) PaTag(s),
      for (final t in tags) PaTag('#${t.replaceFirst(RegExp('^#'), '')}'),
    ]));
  }
}

/// "Despre": the description, three lines until "Citește tot".
class OaAbout extends ConsumerStatefulWidget {
  const OaAbout({super.key, required this.text});
  final String text;
  @override
  ConsumerState<OaAbout> createState() => _OaAboutState();
}

class _OaAboutState extends ConsumerState<OaAbout> {
  bool _expanded = false;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    return OaSection(title: d.t('orgApp.event.about'), child: PaCard(pad: true, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topLeft, child: Text(widget.text, maxLines: _expanded ? null : 3, overflow: _expanded ? null : TextOverflow.ellipsis, style: PaType.text(15, color: Pa.muted, height: 1.6))),
      if (widget.text.length > 220) ...[
        const SizedBox(height: 8),
        PaLinkButton(_expanded ? d.t('orgApp.event.readLess') : d.t('orgApp.event.readMore'), onTap: () => setState(() => _expanded = !_expanded)),
      ],
    ])));
  }
}

/// The agenda as static rows: the time (54 wide, b700) and what happens.
class OaAgenda extends ConsumerWidget {
  const OaAgenda({super.key, required this.rows});
  final List<dynamic> rows;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    return OaSection(title: d.t('orgApp.event.agenda'), child: PaList(children: [
      for (final item in rows) Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (item is Map && str(item['time']).isNotEmpty) ...[
            SizedBox(width: 54, child: Text(str(item['time']), style: PaType.num(PaType.text(14, weight: FontWeight.w700, color: Pa.b700)))),
            const SizedBox(width: 12),
          ],
          Expanded(child: Text(item is String ? item : (str(item['title']).isNotEmpty ? str(item['title']) : str(item['text'])), style: PaType.text(15, color: Pa.ink))),
        ]),
      ),
    ]));
  }
}

/// Questions that open their answer, the first one open.
class OaFaq extends ConsumerStatefulWidget {
  const OaFaq({super.key, required this.rows});
  final List<dynamic> rows;
  @override
  ConsumerState<OaFaq> createState() => _OaFaqState();
}

class _OaFaqState extends ConsumerState<OaFaq> {
  int? _open = 0;
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    return OaSection(title: d.t('orgApp.event.faq'), child: PaList(children: [
      for (var i = 0; i < widget.rows.length; i++) Builder(builder: (context) {
        final item = widget.rows[i];
        final q = item is String ? item : (str(item['question']).isNotEmpty ? str(item['question']) : str(item['text']));
        final a = item is String ? '' : str(item['answer']);
        final open = _open == i;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Material(color: Colors.transparent, child: PressScale(child: InkWell(
            onTap: () => setState(() => _open = open ? null : i),
            hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
            child: Container(
              constraints: const BoxConstraints(minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                Expanded(child: Text(q, style: PaType.title.copyWith(color: Pa.ink))),
                const SizedBox(width: 12),
                MorphChevron(open: open, child: const PaIcon('down', size: 20, color: Pa.b300)),
              ]),
            ),
          ))),
          ExpandableSection(open: open && a.isNotEmpty, child: _Pane(child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 14), child: Text(a, style: PaType.text(14, color: Pa.muted, height: 1.4))))),
        ]);
      }),
    ]));
  }
}

/// `.pane`: slides in from 18px to the right (pa-pane .38s).
class _Pane extends StatelessWidget {
  const _Pane({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1), duration: Motion.of(context, const Duration(milliseconds: 380)), curve: Pa.ease,
        builder: (_, v, c) => Opacity(opacity: v, child: Transform.translate(offset: Offset(18 * (1 - v), 0), child: c)),
        child: child,
      );
}

/// `.pane` for others in this folder.
class OaPane extends StatelessWidget {
  const OaPane({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => _Pane(child: child);
}

/// One cell of `.infogrid`: label, value, the small line, the maps link.
class OaInfo {
  const OaInfo(this.label, this.value, {this.small, this.link, this.linkLabel});
  final String label, value;
  final String? small, link, linkLabel;
}

/// `.infogrid`: the key facts two by two, 1px hairlines between them (radius 22, shadow).
class OaInfoGrid extends StatelessWidget {
  const OaInfoGrid({super.key, required this.items});
  final List<OaInfo> items;
  @override
  Widget build(BuildContext context) {
    Widget cell(OaInfo c) => Container(
          color: Colors.white, padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.label, style: PaType.text(12, weight: FontWeight.w600, color: Pa.soft)),
            const SizedBox(height: 3),
            Text(c.value, style: PaType.text(15, weight: FontWeight.w700, height: 1.3, color: Pa.foreground)),
            if (c.small != null && c.small!.isNotEmpty) ...[const SizedBox(height: 3), Text(c.small!, style: PaType.text(12.5, color: Pa.muted))],
            if (c.link != null) ...[
              const SizedBox(height: 3),
              PaPressable(onTap: () => launchUrl(Uri.parse(c.link!), mode: LaunchMode.externalApplication),
                  child: Text(c.linkLabel ?? '', style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700))),
            ],
          ]),
        );
    if (items.isEmpty) return const SizedBox.shrink();
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      rows.add(IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: cell(items[i])),
        const SizedBox(width: 1),
        Expanded(child: i + 1 < items.length ? cell(items[i + 1]) : const ColoredBox(color: Pa.line)),
      ])));
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: Pa.line, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < rows.length; i++) ...[if (i > 0) const SizedBox(height: 1), rows[i]]]),
    );
  }
}

/// The facts both event pages show: when, where, seats, registrations.
List<OaInfo> oaFacts(Dict d, Map<String, dynamic> opp, {required String seats}) {
  const ev = 'orgApp.event';
  final type = str(opp['type']);
  final start = oaDay(opp['event_start_date']);
  final end = oaDay(opp['event_end_date']);
  String fmtDay(String v) => fmtDate(v, d.isEn ? 'EEE d MMM' : 'EEE, d MMM', d.locale, capitalize: false);
  final whenText = start.isEmpty ? '' : (end.isNotEmpty && end != start ? '${fmtDay(start)} – ${fmtDay(end)}' : fmtDay(start));
  final online = truthy(opp['event_is_online']);
  final place = online ? d.t('$ev.online') : [str(opp['location']), str(opp['city'])].where((s) => s.isNotEmpty).join(', ');
  final time = str(opp['event_time']);
  final hours = opp['duration_hours'];
  final hasHours = hours != null && '$hours'.isNotEmpty && '$hours' != '0';
  final price = toDouble(opp['price']);
  final priceText = price == price.roundToDouble() ? '${price.toInt()}' : '$price';
  return [
    if (whenText.isNotEmpty) OaInfo(d.t('$ev.when'), whenText, small: time.isNotEmpty ? '$time${hasHours ? ' · $hours h' : ''}' : null),
    if (place.isNotEmpty) OaInfo(d.t('$ev.where'), place,
        link: !online && str(opp['location']).isNotEmpty
            ? 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent([str(opp['location']), str(opp['city'])].where((s) => s.isNotEmpty).join(', '))}'
            : null,
        linkLabel: d.t('$ev.openMaps')),
    if (type != 'anunt' && type != 'sedinta') OaInfo(d.t('$ev.seats'), seats, small: opp['audience'] == 'students' ? d.t('$ev.audienceStudents') : d.t('$ev.audienceAll')),
    if (str(opp['deadline']).isNotEmpty && type != 'sedinta') OaInfo(d.t('$ev.registrations'), d.t('$ev.until', {'date': fmtDate(opp['deadline'], 'd MMM', d.locale, capitalize: false)}),
        small: price > 0 ? '${d.t('$ev.price')}: $priceText RON' : type == 'petrecere' ? d.t('$ev.free') : null),
  ];
}

/// `.tag` on a cover, white .94 (the kind under an event's cover).
class OaCoverTag extends StatelessWidget {
  const OaCoverTag(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: const Color(0xF0FFFFFF), borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: PaType.text(12, weight: FontWeight.w600, color: Pa.b800)),
      );
}

/// Bumped when the organization's own events change (an event deleted or edited from its page): the events
/// list reloads, as React's list does when router.push remounts it.
final orgEventsChanged = ValueNotifier<int>(0);

/// The event page's top: the 220 cover reaching the screen edges with the back button and the kind.
class OaHeroCover extends StatelessWidget {
  const OaHeroCover({super.key, required this.opp, required this.seed, required this.backHref, required this.backLabel, this.extra = const [], this.zoomBottom = 16});
  final Map<String, dynamic> opp;
  final Object seed;
  final String backHref, backLabel;
  final List<Widget> extra;
  /// BannerZoom's `bottom`: above a flag that sits in the bottom-right corner.
  final double zoomBottom;
  @override
  Widget build(BuildContext context) => Bleed(child: AppCover(
        type: str(opp['type']), seed: seed, banner: str(opp['banner_image']).trim().isEmpty ? null : str(opp['banner_image']), height: 220,
        child: Positioned.fill(child: Stack(children: [
          // Tapping the banner opens the whole picture (banner_original, or the banner itself).
          BannerZoom(src: str(opp['banner_original']).trim().isNotEmpty ? str(opp['banner_original']) : str(opp['banner_image']), title: str(opp['title']), bottom: zoomBottom),
          // React: a plain `Link data-pa-back` to the parent page, never the history (opportunities/[id]:206, explore/[id]:80).
          Positioned(left: 16, top: 16, child: PaIconButton('back', label: backLabel, onTap: () => context.go(backHref))),
          ...extra,
        ])),
      ));
}

/// The page shown while an event loads: the two placeholders.
class OaDetailSkeleton extends StatelessWidget {
  const OaDetailSkeleton({super.key});
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: const [
        PaSkeleton(height: 260),
        SizedBox(height: 16),
        PaSkeleton(height: 180),
      ]);
}

/// Not found: the soft back button and a card with the message.
class OaNotFound extends StatelessWidget {
  const OaNotFound({super.key, required this.backLabel, required this.backHref, required this.message});
  final String backLabel, backHref, message;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        PaRise(child: Align(alignment: Alignment.centerLeft, child: PaButton(backLabel, icon: 'back', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => context.go(backHref)))),
        const SizedBox(height: 16),
        PaRise(index: 1, child: PaCard(pad: true, child: Text(message, style: PaType.title))),
      ]);
}

/// The external link card of an event page.
class OaExternalLink extends StatelessWidget {
  const OaExternalLink({super.key, required this.label, required this.url, this.hint});
  final String label, url;
  final String? hint;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, child: OaStack(gap: 6, children: [
        OaLbl(label),
        PaPressable(onTap: () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication),
            child: Text(url, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700))),
        if (hint != null) Text(hint!, style: PaType.hint),
      ]));
}

/// A redirect page of the web app (Next's redirect()): goes on at once.
class OaRedirect extends StatefulWidget {
  const OaRedirect({super.key, required this.to});
  final String to;
  @override
  State<OaRedirect> createState() => _OaRedirectState();
}

class _OaRedirectState extends State<OaRedirect> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) context.go(widget.to); });
  }
  @override
  Widget build(BuildContext context) => const PaSpinner();
}

/// `.pickrow`: a 26px check box (b300 border; ticked e500), then the content.
class OaPickBox extends StatelessWidget {
  const OaPickBox({super.key, required this.on});
  final bool on;
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 200), width: 26, height: 26,
        decoration: BoxDecoration(color: on ? Pa.e500 : Colors.white, borderRadius: BorderRadius.circular(9), border: Border.all(color: on ? Pa.e500 : Pa.b300, width: 2)),
        child: const Center(child: PaIcon('check', size: 15, color: Colors.white, strokeWidth: 2.6)),
      );
}
