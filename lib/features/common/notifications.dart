import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../student/student_common.dart' show LoadError;
import '../../core/ui/motion.dart';

// app/(student)/app/notifications/page.tsx and features/notifications/components/PaNotifications.tsx
// (organization, faculty): the notifications grouped by day. The phone app is the installed native app, so the
// web page's "install the app for push notifications" card has no place here.

final notificationsKey = key('/api/notifications', {'limit': 50});

/// ICONS of both pages (the student's has the application and event kinds too).
const _icons = <String, (String, PaIcoTone)>{
  'new_application': ('mail', PaIcoTone.blue),
  'application_status': ('checkCircle', PaIcoTone.em),
  'application_expired': ('clock', PaIcoTone.blue),
  'deadline_3d': ('clock', PaIcoTone.blue),
  'deadline_24h': ('clock', PaIcoTone.blue),
  'accepted_event_1d': ('calendar', PaIcoTone.em),
  'followed_org_new_opportunity': ('followers', PaIcoTone.blue),
  'daily_application_summary': ('mail', PaIcoTone.blue),
  'opp_view_milestone': ('eye', PaIcoTone.em),
  'badge': ('star', PaIcoTone.em),
  'points': ('star', PaIcoTone.em),
  'success': ('check', PaIcoTone.em),
  'organization_verified': ('shield', PaIcoTone.em),
  'opportunity_expired': ('clock', PaIcoTone.blue),
  'warning': ('flag', PaIcoTone.blue),
  'admin_warning': ('flag', PaIcoTone.blue),
};
const _studentOnly = {'application_status', 'application_expired', 'deadline_3d', 'deadline_24h', 'accepted_event_1d', 'followed_org_new_opportunity'};

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key, required this.backHref, this.student = false});
  final String backHref;
  /// The student's page: `.col` (not narrow), `.mono` group labels and times, every icon kind.
  final bool student;

  Future<void> _update(WidgetRef ref, Future<void> Function() action) async {
    final en = ref.read(dictProvider).isEn;
    try {
      await action();
      revalidate(ref, notificationsKey);
      ref.read(unreadProvider.notifier).poll();
    } catch (_) {
      toast(en ? 'Could not update notifications. Try again.' : 'Nu am putut actualiza notificările. Încearcă din nou.', error: true);
    }
  }

  void _open(BuildContext context, WidgetRef ref, Map<String, dynamic> item) {
    if (!truthy(item['is_read'])) _update(ref, () => api.patch('/api/notifications/${item['id']}/read'));
    final url = str(item['url']);
    if (url.isEmpty) return;
    if (url.startsWith('/')) {
      context.push(url);
    } else {
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final en = d.isEn;
    String n(String k) => d.t('dashboard.notifications.page.$k');
    final v = ref.watch(swr(notificationsKey));
    final list = asList(asMap(v.value)['notifications'])
      ..sort((a, b) => (parseDate(b['created_at']) ?? DateTime(0)).compareTo(parseDate(a['created_at']) ?? DateTime(0)));

    final now = bucharest(DateTime.now());
    final startOfToday = DateTime(now.year, now.month, now.day);
    final weekAgo = startOfToday.subtract(const Duration(days: 6));
    DateTime at(Map<String, dynamic> x) => parseDate(x['created_at']) ?? DateTime(0);
    final groups = <(String, List<Map<String, dynamic>>)>[
      (d.t('orgApp.home.today'), list.where((x) => !at(x).isBefore(startOfToday)).toList()),
      (en ? 'This week' : 'Săptămâna asta', list.where((x) => at(x).isBefore(startOfToday) && !at(x).isBefore(weekAgo)).toList()),
      (en ? 'Earlier' : 'Mai demult', list.where((x) => at(x).isBefore(weekAgo)).toList()),
    ];
    final loc = en ? 'en_GB' : 'ro';
    String when(Map<String, dynamic> x) {
      final t = at(x);
      return !t.isBefore(startOfToday) ? DateFormat('HH:mm', loc).format(t) : DateFormat(en ? 'EEE d MMM' : 'EEE, d MMM', loc).format(t);
    }

    Widget buildHead(List<Map<String, dynamic>> visibleList) => Row(children: [
      PaBack(href: backHref),
      const SizedBox(width: 12),
      Expanded(child: Text(n('title'), style: PaType.stitle)),
      if (visibleList.any((x) => !truthy(x['is_read']))) ...[
        const SizedBox(width: 12),
        PaButton(n('markAllRead'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _update(ref, () => api.patch('/api/notifications/read-all'))),
      ],
    ]);

    Widget row(Map<String, dynamic> item, UndoableDelete<Object> undo) {
      final type = str(item['type']);
      final (icon, tone) = (!student && _studentOnly.contains(type)) ? ('bell', PaIcoTone.blue) : (_icons[type] ?? ('bell', PaIcoTone.blue));
      final read = truthy(item['is_read']);
      final timeStyle = student ? PaType.monoLabel(weight: FontWeight.w500) : PaType.hint;
      final body = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          PaIco(icon, tone: tone),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(item['title']), style: PaType.text(15, weight: read ? FontWeight.w500 : FontWeight.w700, color: Pa.ink, height: 1.5)),
            Text(str(item['message']), style: PaType.sub),
            const SizedBox(height: 4),
            Text(student ? when(item).toUpperCase() : when(item), style: timeStyle),
          ])),
          if (!read) ...[
            const SizedBox(width: 12),
            Semantics(label: n('markRead'), child: Container(margin: const EdgeInsets.only(top: 6), width: 10, height: 10, decoration: const BoxDecoration(color: Pa.b600, shape: BoxShape.circle))),
          ],
        ]),
      );
      return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: Material(color: Colors.transparent, child: PressScale(child: InkWell(
          onTap: () => _open(context, ref, item), hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
          child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 60), child: body),
        )))),
        Padding(
          padding: const EdgeInsets.only(top: 12, right: 12),
          child: PaIconButton('trash', small: true, flat: true, iconSize: 16, background: Colors.transparent, color: Pa.soft, label: n('delete'),
              onTap: () => undo.remove(context, item['id'] as Object, message: en ? 'Notification deleted' : 'Notificare ștearsă', undoLabel: en ? 'Undo' : 'Anulează',
                  onError: (_) => toast(en ? 'Could not update notifications. Try again.' : 'Nu am putut actualiza notificările. Încearcă din nou.', error: true),
                  commit: () async {
                    await api.delete('/api/notifications/${item['id']}');
                    try { revalidate(ref, notificationsKey); ref.read(unreadProvider.notifier).poll(); } catch (_) {}
                  })),
        ),
      ]);
    }

    return UndoScope(builder: (context, undo) {
    final allVisible = undo.isHidden('all') ? const <Map<String, dynamic>>[] : undo.visible(list, (x) => x['id'] as Object);
    // The phone app is installed already: no "install the app for push notifications" card here.
    final children = <Widget>[buildHead(allVisible)];
    if (v.hasError && !v.hasValue) {
      children.add(LoadError(message: en ? 'Could not load notifications.' : 'Nu am putut încărca notificările.', retry: en ? 'Retry' : 'Reîncearcă',
          onRetry: () => revalidate(ref, notificationsKey)));
    } else if (!v.hasValue) {
      children.add(const PaSkeleton(height: 280));
    } else if (list.isEmpty) {
      children.add(PaCard(pad: true, child: Text(n('noNotifications'), textAlign: TextAlign.center, style: PaType.title)));
    } else {
      children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ExpandableSection(open: allVisible.isEmpty, child: PaCard(pad: true, child: Text(n('noNotifications'), textAlign: TextAlign.center, style: PaType.title))),
        for (final (label, items) in groups.where((g) => g.$2.isNotEmpty)) () {
          final visible = undo.isHidden('all') ? const <Map<String, dynamic>>[] : undo.visible(items, (x) => x['id'] as Object);
          return ExpandableSection(open: visible.isNotEmpty, child: Padding(padding: const EdgeInsets.only(bottom: 14), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            student ? PaMono(label) : Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.soft)),
            const SizedBox(height: 8),
            PaList(children: [AnimatedReorderList<Map<String, dynamic>>(items: visible, keyOf: (x) => x['id'] as Object, separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)), itemBuilder: (context, item) => row(item, undo))]),
          ])));
        }(),
        ExpandableSection(open: allVisible.isNotEmpty, child: Center(child: PaLinkButton(n('deleteAll'), color: Pa.danger, onTap: () => undo.remove(context, 'all', message: en ? 'Notifications deleted' : 'Notificări șterse', undoLabel: en ? 'Undo' : 'Anulează',
            releaseOnCommit: true,
            onError: (_) => toast(en ? 'Could not update notifications. Try again.' : 'Nu am putut actualiza notificările. Încearcă din nou.', error: true),
            commit: () async {
              await api.delete('/api/notifications');
              try { final _ = await ref.refresh(swr(notificationsKey).future); ref.read(unreadProvider.notifier).poll(); } catch (_) {}
            })))),
      ]));
    }

    return PaPage(narrow: !student, onRefresh: () async => revalidate(ref, notificationsKey), children: children);
    });
  }
}

