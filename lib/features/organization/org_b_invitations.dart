import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'org_b_common.dart';
import 'registry_availability.dart';
import '../../core/ui/motion.dart';
import '../../core/format.dart';
// app/(organization)/organization/invitations (features/organization/volunteers/components/InvitationsList.tsx).

const _statuses = ['sent', 'accepted', 'declined', 'withdrawn', 'expired'];
const _tones = {'sent': PaStTone.isNew, 'accepted': PaStTone.ok, 'declined': PaStTone.bad, 'withdrawn': PaStTone.off, 'expired': PaStTone.warn};
const _page = 30;
const _invitationsKey = '/api/volunteers/org/invitations';

/// Every invitation to the volunteer team and how it ended: sent (with the day it expires), accepted,
/// declined, withdrawn or expired. A declined or open invitation shows only the address typed.
class OrgBInvitationsScreen extends ConsumerStatefulWidget {
  const OrgBInvitationsScreen({super.key});
  @override
  ConsumerState<OrgBInvitationsScreen> createState() => _OrgBInvitationsScreenState();
}

class _OrgBInvitationsScreenState extends ConsumerState<OrgBInvitationsScreen> {
  String _filter = 'all';
  int _shown = _page;

  String _day(Object? v) {
    final t = parseDate(v);
    if (t == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.day)}.${two(t.month)}.${t.year}';
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'orgInvitations';
    final state = ref.watch(swr(key(_invitationsKey)));
    final all = [for (final x in asList(asMap(state.value)['invitations'])) asMap(x)];
    final counts = {'all': all.length, for (final s in _statuses) s: all.where((i) => i['status'] == s).length};
    final visible = _filter == 'all' ? all : all.where((i) => i['status'] == _filter).toList();
    return PaPage(onRefresh: () async => ref.invalidate(swr(key(_invitationsKey))), children: [
      Row(children: [
        PaBack(href: ref.watch(organizationRegistryAvailable) ? '/organization/registru-voluntari?tab=people' : '/organization/students', label: d.t('$c.back')),
        const SizedBox(width: 12),
        Expanded(child: Text(d.t('$c.title'), style: PaType.stitle)),
      ]),
      Text(d.t('$c.lead'), style: PaType.sub),
      SlidingGroup(
        index: ['all', ..._statuses].indexOf(_filter),
        count: _statuses.length + 1,
        indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
        tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
        builder: (_, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (idx, id) in ['all', ..._statuses].indexed)
            tab(idx, _CountChip(d.t('$c.filters.$id'), counts[id] ?? 0, selected: _filter == id, onTap: () => setState(() { _filter = id; _shown = _page; }))),
        ]),
      ),
      if (state.hasError && !state.hasValue)
        OrgBLoadError(message: d.t('$c.loadFailed'), onRetry: () => ref.invalidate(swr(key(_invitationsKey))))
      else if (!state.hasValue)
        orgBStack(gap: 8, [for (var i = 0; i < 3; i++) const PaSkeleton(height: 72)])
      else if (visible.isEmpty)
        Padding(padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(d.t(_filter == 'all' ? '$c.empty' : '$c.emptyFilter'), textAlign: TextAlign.center, style: PaType.text(14, color: Pa.muted)))
      else
        AnimatedReorderList<Map<String, dynamic>>(
          items: visible.take(_shown).toList(),
          keyOf: (i) => i['id'] ?? '${i['email']}-${i['sent_at']}',
          spacing: 8,
          itemBuilder: (_, i) {
            final status = str(i['status']);
            // The student's name once they joined, else the name the organization wrote in its import.
            final name = str(i['student_name'], str(i['invited_name']));
            final what = [str(i['org_role'], d.t('$c.defaultRole')), str(i['department_name'])].where((x) => x.isNotEmpty).join(' · ');
            final when = status == 'sent'
                ? d.t('$c.sentOn', {'date': _day(i['sent_at']), 'expires': _day(i['expires_at'])})
                : d.t('$c.answeredOn', {'date': _day(i['answered_at'] ?? i['expires_at'])});
            return PaCard(padding: const EdgeInsets.all(16), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: orgBStack(gap: 2, cross: CrossAxisAlignment.start, [
                Text(name.isNotEmpty ? name : str(i['email']), style: PaType.title),
                if (name.isNotEmpty) Text(str(i['email']), style: PaType.hint),
                Text(what, style: PaType.sub),
                Text(when, style: PaType.hint),
              ])),
              const SizedBox(width: 10),
              PaStatus(d.t('$c.status.$status'), tone: _tones[status] ?? PaStTone.info),
            ]));
          },
        ),
      if (visible.length > _shown) PaButton(d.t('$c.more'), kind: PaBtnKind.soft, onTap: () => setState(() => _shown += _page)),
      Text(d.t('$c.expiryNote'), textAlign: TextAlign.center, style: PaType.hint),
    ]);
  }
}

/// InvitationsList.tsx: `.chip` holding the label and `<b class="num">` — an inline-flex row with `gap: 6px` (the space
/// between them collapses), the count `bolder` than the chip's 600, so 900; `font: 600 14px` gives Geist's normal line.
class _CountChip extends StatelessWidget {
  const _CountChip(this.label, this.count, {required this.selected, required this.onTap});
  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.white : Pa.b800;
    return Semantics(selected: selected, child: PaPressable(
      onTap: onTap, scale: 0.96, semanticLabel: '$label $count',
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Text(label, style: PaType.text(14, weight: FontWeight.w600, color: color, height: PaType.normalGeist)),
          const SizedBox(width: 6),
          AnimatedNumberText('$count', style: PaType.text(14, weight: FontWeight.w900, color: color, height: PaType.normalGeist)),
        ]),
      ),
    ));
  }
}
