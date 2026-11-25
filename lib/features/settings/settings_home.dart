import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/pwa_state_stub.dart' if (dart.library.js_interop) '../../core/pwa_state_web.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';

// app/(settings)/settings/page.tsx → StudentSettings with the options of each role.
// The app-install group row is left out (no PWA entries in the phone app).

final sessionsKey = key('/api/auth/sessions');
final _meKey = key('/api/users/me');

class SettingsHomeScreen extends ConsumerStatefulWidget {
  const SettingsHomeScreen({super.key});
  @override
  ConsumerState<SettingsHomeScreen> createState() => _SettingsHomeState();
}

class _SettingsHomeState extends ConsumerState<SettingsHomeScreen> {
  bool? _hall;
  bool _savingHall = false;
  bool _iosHint = false;
  String? _busy; // 'logout' | 'delete'

  Future<void> _toggleHall(bool allow, Dict d) async {
    setState(() { _hall = allow; _savingHall = true; });
    try {
      await api.patch('/api/users/me/hall-of-fame', {'allow': allow});
      revalidate(ref, _meKey);
      toast(d.s('settings.hallSaved'), success: true);
    } catch (_) {
      if (mounted) setState(() => _hall = !allow);
      toast(d.s('settings.hallFailed'), error: true);
    } finally {
      if (mounted) setState(() => _savingHall = false);
    }
  }

  Future<void> _logout() async {
    setState(() => _busy = 'logout');
    await ref.read(sessionProvider.notifier).logout();
    if (mounted) context.go('/login');
  }

  Future<void> _confirmDelete(Dict d, String body) async {
    await showPaSheet<void>(context, title: d.s('settings.deleteTitle'), builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      final deleting = _busy == 'delete';
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(body, style: PaType.text(14, color: Pa.muted, height: 1.5)),
        const SizedBox(height: 16),
        Row(children: [
          PaButton(d.s('settings.cancel'), kind: PaBtnKind.soft, onTap: deleting ? null : () => Navigator.of(ctx).pop()),
          const SizedBox(width: 10),
          Expanded(child: PaButton(deleting ? d.s('settings.deleting') : d.s('settings.deleteConfirm'), kind: PaBtnKind.red, block: true,
              onTap: deleting ? null : () async {
                setState(() => _busy = 'delete');
                setSheet(() {});
                try {
                  await api.delete('/api/students/account');
                  await ref.read(sessionProvider.notifier).logout();
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  if (mounted) context.go('/');
                } catch (e) {
                  toast(e is ApiError && e.message.isNotEmpty ? e.message : d.s('settings.deleteFailed'), error: true);
                  if (mounted) setState(() => _busy = null);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                }
              })),
        ]),
      ]);
    }));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final session = ref.watch(sessionProvider);
    final role = session.user?.role;
    final student = role == Role.student;
    final backHref = switch (role) { Role.organization => '/organization/profile', Role.faculty => '/faculty/profile', Role.admin => '/admin/platform', _ => '/app/profile' };
    final notificationsHref = switch (role) { Role.organization => '/organization/notifications', Role.faculty => '/faculty/notifications', Role.admin => null, _ => '/app/notifications' };
    final allowDelete = role != Role.admin;
    final hallOfFame = student;
    final pushSub = switch (role) {
      Role.organization => d.t('orgApp.settings.pushSub'),
      Role.faculty => d.t('facultyApp.settings.pushSub'),
      Role.admin => 'Rapoarte noi și alerte de pe platformă',
      _ => d.s('settings.pushSub'),
    };
    final deleteBody = switch (role) {
      Role.organization => d.t('orgApp.settings.deleteBody'),
      Role.faculty => d.t('facultyApp.settings.deleteBody'),
      _ => d.s('settings.deleteBody'),
    };
    final me = hallOfFame ? asMap(ref.watch(swr(_meKey)).value) : const <String, dynamic>{};
    final meLoaded = hallOfFame && ref.watch(swr(_meKey)).hasValue;
    final hall = _hall ?? (meLoaded ? truthy(me['allow_hall_of_fame']) : null);
    final sessions = asMap(ref.watch(swr(sessionsKey)).value)['sessions'];
    final email = session.user?.email.isNotEmpty == true ? session.user!.email : str(me['email']);

    final permission = notificationPermission();
    final installed = pwaInstalled();
    Widget group(String title, List<Widget> rows) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaMono(title), const SizedBox(height: 8), PaList(snap: true, children: rows),
        ]);

    return PaPage(children: [
      Row(children: [
        PaBack(href: backHref, label: d.s('settings.back')),
        const SizedBox(width: 12),
        Expanded(child: Text(d.s('settings.title'), style: PaType.stitle)),
      ]),
      group(d.s('settings.account'), [
        PaRow(subBlock: true, leading: const PaIco('mail'), title: d.s('settings.email'), sub: email),
        PaRow(subBlock: true, leading: const PaIco('lock'), title: d.s('settings.password'), onTap: () => context.push('/settings/change-password')),
        PaRow(subBlock: true, leading: const PaIco('phone'), title: d.s('settings.sessions'),
            sub: sessions is List ? d.s('settings.sessionsCount', {'n': sessions.length}) : d.s('settings.sessionsSub'),
            onTap: () => context.push('/settings/sessions')),
      ]),
      group(d.s('settings.notifications'), [
        // No push channel in the phone app yet: the switch stays off and disabled. In a browser the row
        // says why, as the web page does (blocked by the browser, or not supported there).
        PaRow(subBlock: true, leading: const PaIco('bell'), title: d.s('settings.push'),
            sub: permission == 'denied' ? d.s('settings.pushBlocked') : permission == 'unsupported' ? d.s('settings.pushUnsupported') : pushSub,
            trailing: PaSwitch(value: false, onChanged: null, label: d.s('settings.push'))),
        if (notificationsHref != null)
          PaRow(subBlock: true, leading: const PaIco('clock'), title: d.s('settings.history'), onTap: () => context.push(notificationsHref)),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaMono(d.s('settings.language')),
        const SizedBox(height: 8),
        PaSegmented(items: const ['Română', 'English'], index: d.isEn ? 1 : 0,
            onChanged: (i) => ref.read(dictProvider.notifier).setLocale(i == 1 ? 'en' : 'ro')),
      ]),
      if (hallOfFame || kIsWeb)
        group(d.s('settings.app'), [
          // A browser tab can be installed as an app (usePwaInstall); the native app already is one.
          if (kIsWeb)
            installed
                ? PaRow(subBlock: true, leading: const PaIco('checkCircle'), title: d.s('settings.installed'))
                : PaRow(subBlock: true, leading: const PaIco('download'), title: d.s('settings.install'), sub: _iosHint ? d.s('settings.installIos') : d.s('settings.installSub'),
                    onTap: () => setState(() => _iosHint = true)),
          if (hallOfFame)
          PaRow(subBlock: true, leading: const PaIco('trophy'), title: d.s('settings.hallOfFame'), sub: d.s('settings.hallOfFameSub'),
              trailing: PaSwitch(value: hall ?? false, label: d.s('settings.hallOfFame'),
                  onChanged: _savingHall || hall == null ? null : (v) => _toggleHall(v, d))),
        ]),
      group(d.s('settings.privacy'), [
        PaRow(subBlock: true, leading: const PaIco('shield'), title: d.s('settings.cookies'), onTap: () => context.push('/settings/cookies')),
        PaRow(subBlock: true, leading: const PaIco('download'), title: d.s('settings.export'), sub: d.s('settings.exportSub'), onTap: () => context.push('/settings/export')),
        PaRow(subBlock: true, leading: const PaIco('doc'), title: d.s('settings.privacyPolicy'), onTap: () => context.push('/gdpr')),
      ]),
      group(d.s('settings.legal'), [
        PaRow(subBlock: true, leading: const PaIco('doc'), title: d.s('settings.terms'), onTap: () => context.push('/settings/terms')),
        PaRow(subBlock: true, leading: const PaIco('doc'), title: d.s('settings.cookiePolicy'), onTap: () => context.push('/cookies')),
      ]),
      PaList(snap: true, children: [
        PaRow(subBlock: true, leading: const PaIco('logout'), title: _busy == 'logout' ? d.s('settings.loggingOut') : d.s('settings.logout'),
            onTap: _busy != null ? null : _logout, chevron: _busy == null),
        if (allowDelete) _DangerRow(title: d.s('settings.delete'), onTap: () => _confirmDelete(d, deleteBody)),
      ]),
    ]);
  }
}

/// The delete row: `.ico` and title in --cv-danger.
class _DangerRow extends StatelessWidget {
  const _DangerRow({required this.title, required this.onTap});
  final String title;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(color: Colors.transparent, child: InkWell(
        onTap: onTap, hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
        child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(children: [
            Container(width: 40, height: 40, decoration: BoxDecoration(color: Pa.dangerBg, borderRadius: BorderRadius.circular(13)),
                child: const Center(child: PaIcon('trash', size: 20, color: Pa.danger))),
            const SizedBox(width: 12),
            Expanded(child: Text(title, style: PaType.text(15, weight: FontWeight.w600, height: 1.3, color: Pa.danger))),
            const SizedBox(width: 12),
            const PaIcon('chevron', size: 20, color: Pa.b300),
          ]),
        ),
      ));
}
