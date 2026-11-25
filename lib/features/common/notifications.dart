import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import 'dart:ui' show ImageFilter;

import '../../core/api/api.dart';
import '../../core/pwa_state_stub.dart' if (dart.library.js_interop) '../../core/pwa_state_web.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../student/student_common.dart' show LoadError;

// app/(student)/app/notifications/page.tsx and features/notifications/components/PaNotifications.tsx
// (organization, faculty): the notifications grouped by day. The PWA install banner shows only where the
// web page shows it: in a browser tab, not in the installed (or native) app.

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

    final head = Row(children: [
      PaBack(href: backHref),
      const SizedBox(width: 12),
      Expanded(child: Text(n('title'), style: PaType.stitle)),
      if (list.any((x) => !truthy(x['is_read']))) ...[
        const SizedBox(width: 12),
        PaButton(n('markAllRead'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _update(ref, () => api.patch('/api/notifications/read-all'))),
      ],
    ]);

    Widget row(Map<String, dynamic> item) {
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
        Expanded(child: Material(color: Colors.transparent, child: InkWell(
          onTap: () => _open(context, ref, item), hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
          child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 60), child: body),
        ))),
        Padding(
          padding: const EdgeInsets.only(top: 12, right: 12),
          child: PaIconButton('trash', small: true, flat: true, background: Colors.transparent, color: Pa.soft, label: n('delete'),
              onTap: () => _update(ref, () => api.delete('/api/notifications/${item['id']}'))),
        ),
      ]);
    }

    final children = <Widget>[head, if (!pwaInstalled()) _PwaInstallBanner(desc: n(student ? 'pwa.installDesc' : 'pwa.installDescOrg'), t: n)];
    if (v.hasError && !v.hasValue) {
      children.add(LoadError(message: en ? 'Could not load notifications.' : 'Nu am putut încărca notificările.', retry: en ? 'Retry' : 'Reîncearcă',
          onRetry: () => revalidate(ref, notificationsKey)));
    } else if (!v.hasValue) {
      children.add(const PaSkeleton(height: 280));
    } else if (list.isEmpty) {
      children.add(PaCard(pad: true, child: Text(n('noNotifications'), textAlign: TextAlign.center, style: PaType.title)));
    } else {
      for (final (label, items) in groups.where((g) => g.$2.isNotEmpty)) {
        children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          student ? PaMono(label) : Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.soft)),
          const SizedBox(height: 8),
          PaList(children: [for (final item in items) row(item)]),
        ]));
      }
      children.add(Center(child: PaLinkButton(n('deleteAll'), color: Pa.danger, onTap: () => _update(ref, () => api.delete('/api/notifications')))));
    }

    return PaPage(narrow: !student, onRefresh: () async => revalidate(ref, notificationsKey), children: children);
  }
}


/// PWAInstallBanner (not installed): the blue card with the lock, the "push notifications" kicker, the
/// title, why it matters and how to install on Android and iPhone; ✕ hides it for this visit.
class _PwaInstallBanner extends StatefulWidget {
  const _PwaInstallBanner({required this.desc, required this.t});
  final String desc;
  final String Function(String) t;
  @override
  State<_PwaInstallBanner> createState() => _PwaInstallBannerState();
}

class _PwaInstallBannerState extends State<_PwaInstallBanner> {
  bool _dismissed = false;
  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    String t(String k) => widget.t('pwa.$k');
    const line = Color(0xFF4B5563); // gray-600
    final lineStyle = PaType.text(12, weight: FontWeight.w500, color: line, height: 16 / 12);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(32), border: Border.all(color: const Color(0xFFBFDBFE))),
      child: Stack(children: [
        Positioned(top: 0, right: 0, width: 160, height: 160, child: ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: 64, sigmaY: 64, tileMode: TileMode.decal),
          child: const DecoratedBox(decoration: BoxDecoration(color: Color(0x66BFDBFE), shape: BoxShape.circle)),
        )),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(width: 48, height: 48, decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFBFDBFE))),
                child: const Center(child: Icon(Icons.lock, size: 20, color: Pa.b600))),
            const SizedBox(width: 20),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t('pushNotifications').toUpperCase(), style: PaType.text(12, weight: FontWeight.w900, color: Pa.b600, height: 16 / 12, tracking: 2.4)),
              const SizedBox(height: 4),
              Text(t('installTitle'), style: PaType.disp(16, height: 20 / 16, color: Pa.ink)),
              CssText(widget.desc, style: PaType.text(12, color: const Color(0xFF6B7280), height: 1.625)),
              const SizedBox(height: 16),
              Text(t('installAndroid'), style: lineStyle, strutStyle: const StrutStyle(fontSize: 12, height: 16 / 12, forceStrutHeight: true)),
              const SizedBox(height: 8),
              Text(t('installIphone'), style: lineStyle, strutStyle: const StrutStyle(fontSize: 12, height: 16 / 12, forceStrutHeight: true)),
              const SizedBox(height: 20),
            ])),
            const SizedBox(width: 20),
            PaPressable(
              onTap: () => setState(() => _dismissed = true), scale: .96, semanticLabel: '✕',
              child: SizedBox(width: 51.4, height: 44, child: Center(child: Text('✕', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 20 / 14)))),
            ),
          ]),
        ),
      ]),
    );
  }
}
