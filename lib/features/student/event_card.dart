import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/feed_strip.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';

/// useSavedEvents: the ids the student saved with the heart, one shared set, updated optimistically.
final savedEventsProvider = NotifierProvider<SavedEvents, Set<int>?>(SavedEvents.new);

class SavedEvents extends Notifier<Set<int>?> {
  @override
  Set<int>? build() {
    Future.microtask(load);
    return null;
  }

  Future<void> load() async {
    try {
      final r = asMap(await api.get('/api/students/saved-opportunities/ids'));
      state = ((r['ids'] as List?) ?? const []).map((e) => toInt(e)).toSet();
    } catch (_) {
      state ??= <int>{};
    }
  }

  bool isSaved(Object id) => state?.contains(toInt(id)) ?? false;

  /// A heart waiting for its answer ignores further taps.
  final _inFlight = <int>{};

  /// Answers true only once the server confirmed the change.
  Future<bool> toggle(Object id, String failed) async {
    final n = toInt(id);
    if (!_inFlight.add(n)) return false;
    final was = isSaved(n);
    final before = state ?? <int>{};
    state = was ? ({...before}..remove(n)) : {n, ...before};
    try {
      if (was) {
        await api.delete('/api/students/saved-opportunities/$n');
      } else {
        await api.post('/api/students/saved-opportunities/$n');
      }
      return true;
    } catch (_) {
      state = before;
      toast(failed, error: true);
      return false;
    } finally {
      _inFlight.remove(n);
    }
  }
}

/// CategoryBanner.opportunityTypeLabel.
String opportunityTypeLabel(Dict d, String? type) => switch (type) {
      'petrecere' => d.t('opportunityFallbackBanner.party'),
      'autodezvoltare' => d.t('common.selfDev'),
      'recrutare' => d.t('opportunityFallbackBanner.recruitment'),
      'sedinta' => d.t('opportunityFallbackBanner.meeting'),
      _ => d.t('common.announcement'),
    };

/// `.tag.plain` / `.tag.cr` / `.sk` / `.okline` as used on the event cards.
class SkillChip extends StatelessWidget {
  const SkillChip(this.label, {super.key, this.onDark = false});
  final String label;
  final bool onDark;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: onDark ? const Color(0x2EFFFFFF) : null, gradient: onDark ? null : Pa.tagGradient, borderRadius: BorderRadius.circular(7)),
        child: Text(label, style: PaType.text(11.5, weight: FontWeight.w600, color: onDark ? Colors.white : Pa.b800)),
      );
}

int? _programWeeks(dynamic start, dynamic end) {
  final s = DateTime.tryParse('${start ?? ''}'), e = DateTime.tryParse('${end ?? ''}');
  if (s == null || e == null) return null;
  final days = e.difference(s).inHours / 24;
  return days > 0 ? (days / 7).round().clamp(1, 1 << 30) : null;
}

/// StudentEventCard: an event in the student's lists, its cover with flags, when, who, where, what it gives.
class StudentEventCard extends ConsumerWidget {
  const StudentEventCard({super.key, required this.opp, this.href, this.onUnsaved});
  /// Called after the server confirmed that the heart was taken off.
  final VoidCallback? onUnsaved;
  final Map<String, dynamic> opp;
  final String? href;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    ref.watch(savedEventsProvider);
    final saved = ref.read(savedEventsProvider.notifier).isSaved(opp['id']);
    final e = 'events';
    final l = d.locale;
    final org = str(opp['orgName'] ?? opp['org_name'] ?? opp['organization_name']);
    final type = opp['type']?.toString();
    final day = opp['event_start_date'] ?? opp['deadline'];
    final weeks = truthy(opp['is_program']) ? _programWeeks(opp['event_start_date'], opp['event_end_date']) : null;
    final when = type == 'recrutare' || type == 'anunt'
        ? (opp['deadline'] != null ? d.s('$e.deadline', {'date': fmtDate(opp['deadline'], 'd MMM', l)}) : null)
        : day != null ? fmtDate(day, 'EEE, d MMM', l) : null;
    final ticketed = toDouble(opp['price']) > 0;
    final inCv = type == 'autodezvoltare';
    final official = truthy(opp['is_admin_opportunity']);
    final expired = opp['status'] == 'expired' || opp['status'] == 'archived';
    final spots = toInt(opp['available_spots']);
    final soldOut = !expired && spots > 0 && toInt(opp['participant_count']) >= spots;
    final closed = expired ? d.s('$e.expired') : soldOut ? d.s('$e.soldOut') : null;
    final skills = ((opp['skills'] as List?) ?? const []).map((s) => '$s').toList();
    final fg = official ? Colors.white : Pa.ink; // .hcard{color:var(--ink)}

    final cover = PaCover(
      tone: CoverTone.forType(type), seed: opp['id'] ?? 0, banner: opp['banner_image']?.toString(), height: 128,
      child: Positioned.fill(child: Stack(children: [
        Positioned(left: 12, top: 12, child: CoverFlag(weeks != null ? '${d.s('$e.program')} · ${d.s('$e.weeks', {'n': weeks})}' : opportunityTypeLabel(d, type))),
        if (when != null) Positioned(right: 12, top: 12, child: CoverFlag(when)),
        if (closed != null) Positioned(left: 12, bottom: 12, child: CoverFlag(closed, tone: 'red'))
        else if (opp['promo_video'] != null && '${opp['promo_video']}'.isNotEmpty)
          Positioned(left: 12, bottom: 12, child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(Icons.play_arrow_rounded, size: 14, color: Pa.b800), const SizedBox(width: 3), Text(d.s('$e.video'), style: PaType.text(12, weight: FontWeight.w700, color: Pa.b800))]),
          )),
        Positioned(right: 12, bottom: 12, child: Semantics(
          button: true, selected: saved, label: saved ? d.s('$e.unsave') : d.s('$e.save'),
          child: PaPressable(
            onTap: () async {
              final done = await ref.read(savedEventsProvider.notifier).toggle(opp['id'], d.s('$e.saveFailed'));
              if (done && saved) onUnsaved?.call();
            }, scale: .9,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
              child: MorphIcon(child: Icon(saved ? Icons.favorite_rounded : Icons.favorite_border_rounded, key: ValueKey(saved), size: 16, color: saved ? Pa.danger : Pa.b800)),
            ),
          ),
        )),
      ])),
    );

    final body = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (official) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
            decoration: BoxDecoration(color: const Color(0x33FFFFFF), borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const PaIcon('check', size: 12, color: Colors.white, strokeWidth: 3), const SizedBox(width: 5),
              Text(d.s('$e.official').toUpperCase(), style: PaType.text(11, weight: FontWeight.w800, color: Colors.white, tracking: .44)),
            ]),
          ),
          const SizedBox(height: 6),
        ],
        Text(str(opp['title']), style: PaType.text(17, weight: FontWeight.w700, height: 1.25, color: fg)),
        const SizedBox(height: 6),
        Text([org, opp['location']].where((x) => x != null && '$x'.isNotEmpty).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis,
            style: PaType.sub.copyWith(color: official ? const Color(0xD1FFFFFF) : Pa.muted)),
        if (opp['audience'] == 'students' || ticketed || inCv || skills.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            if (opp['audience'] == 'students') official ? SkillChip(d.s('$e.studentsOnly'), onDark: true) : PaTag(d.s('$e.studentsOnly'), kind: PaTagKind.plain),
            if (ticketed) official ? SkillChip(d.s('$e.tickets'), onDark: true) : PaTag(d.s('$e.tickets'), kind: PaTagKind.credit),
            if (inCv) Row(mainAxisSize: MainAxisSize.min, children: [
              PaIcon('checkCircle', size: 14, color: official ? Colors.white : Pa.e700), const SizedBox(width: 4),
              Text(d.s('$e.inCv'), style: PaType.text(12, weight: FontWeight.w600, color: official ? Colors.white : Pa.e700)),
            ]),
            if (inCv) for (final s in skills.take(2)) SkillChip(s, onDark: official),
          ]),
        ],
      ]),
    );

    return PaPressable(
      onTap: () => context.push(href ?? '/app/opportunities/${opp['id']}'), scale: .99,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: official ? null : Colors.white,
          gradient: official ? const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.b800, Pa.b600, Pa.e500], stops: [0, .45, 1]) : null,
          borderRadius: BorderRadius.circular(22),
          boxShadow: official ? const [BoxShadow(color: Color(0xB32563EB), blurRadius: 36, spreadRadius: -20, offset: Offset(0, 18))] : Pa.shadow,
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          closed != null ? ColorFiltered(colorFilter: const ColorFilter.matrix(_saturate55), child: cover) : cover,
          body,
        ]),
      ),
    );
  }
}

/// filter: saturate(.55)
const _saturate55 = <double>[
  0.6789, 0.3216, 0.0325, 0, 0,
  0.0963, 0.9042, 0.0325, 0, 0,
  0.0963, 0.3216, 0.6119, 0, 0,
  0, 0, 0, 1, 0,
];
