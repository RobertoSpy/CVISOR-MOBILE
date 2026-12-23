import 'organization/registry_availability.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api/api.dart';
import '../core/i18n.dart';
import '../core/session.dart';
import '../core/theme/tokens.dart';
import '../core/theme/type.dart';
import '../core/ui/shell.dart';
import 'admin/admin_shell.dart';
import 'partner/partner_shell.dart';

/// useCurrentProfile: the summary of the signed-in account (name, avatar, completion).
class CurrentProfile {
  CurrentProfile(this.data, this.user);
  final Map<String, dynamic> data;
  final AuthUser? user;
  int get completion => toInt(data['completionPercentage'] ?? user?.completion ?? 0);
  bool get loaded => data.isNotEmpty || user?.completion != null;
  String get name => str(data['name'], str(data['full_name'], user?.fullName ?? ''));
  String? get avatar => [data['avatarUrl'], data['avatar_url'], data['avatar'], data['avatarDataUrl'], user?.avatar]
      .map((e) => e?.toString()).firstWhere((e) => e != null && e.isNotEmpty, orElse: () => null);
}

final currentProfileProvider = Provider<CurrentProfile>((ref) {
  final user = ref.watch(sessionProvider).user;
  final k = profileKey(user?.role);
  if (k == null) return CurrentProfile(const {}, user);
  final v = ref.watch(swr(k));
  return CurrentProfile(profileSummary(user?.role, v.value), user);
});

/// The shell of the signed-in area the path belongs to (StudentAppShell, OrgAppShell, FacultyAppShell,
/// AdminShell). /settings takes the shell of the signed-in role.
class RoleShell extends ConsumerWidget {
  const RoleShell({super.key, required this.path, required this.child});
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final session = ref.watch(sessionProvider);
    final role = session.user?.role;
    final p = ref.watch(currentProfileProvider);
    final area = path.startsWith('/app') ? Role.student
        : path.startsWith('/organization') ? Role.organization
        : path.startsWith('/faculty') ? Role.faculty
        : path.startsWith('/admin') ? Role.admin
        : path.startsWith('/partener') ? Role.partner
        : role;
    final clean = path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;

    // The credits guide and the map take the whole screen: no header, no tab bar.
    if (clean == '/app/credits/cum' || clean == '/app/harta') return child;

    switch (area) {
      case Role.student:
        final locked = p.completion < studentCompletionThreshold;
        final routeLocked = locked && ['/app/organizations', '/app/applications', '/app/cv'].any(clean.startsWith);
        final c = 'shell';
        return PaShell(
          path: clean,
          config: ShellConfig(
            homeHref: '/app',
            aiBubble: d.s('home.aiBubble'), aiAgent: d.s('home.aiAgent'),
            tabs: [
              ShellTab('/app', d.s('$c.home'), 'home'),
              ShellTab('/app/opportunities', d.s('$c.events'), 'compass'),
              ShellTab('/app/cv', d.s('$c.cv'), 'doc', locked: locked),
              ShellTab('/app/profile', d.s('$c.profile'), 'user'),
            ],
            action: ShellTab('/app/applications', d.s('$c.applications'), 'ticket', locked: locked),
            actionIsTab: true,
            notificationsHref: '/app/notifications',
            profileHref: '/app/profile', profileLabel: d.t('dashboard.nav.profile'),
            userName: p.name, avatarUrl: p.avatar,
            lockedHint: d.s('$c.lockedHint', {'n': studentCompletionThreshold}),
            lock: routeLocked ? ShellLock(
              title: d.s('$c.lockedTitle'),
              message: Text.rich(TextSpan(children: [
                TextSpan(text: '${d.s('$c.lockedBody', {'n': studentCompletionThreshold})} '),
                TextSpan(text: '${p.completion}%', style: PaType.text(14, weight: FontWeight.w700, color: Pa.e700)),
                const TextSpan(text: '.'),
              ]), textAlign: TextAlign.center),
              actionHref: '/app/profile', actionLabel: d.s('$c.completeProfile'),
            ) : null,
          ),
          child: child,
        );
      case Role.organization:
        final teamHref = ref.watch(organizationRegistryAvailable) ? '/organization/registru-voluntari' : '/organization/students';
        final teamLocked = p.completion < organizationCompletionThreshold;
        final participants = clean.contains('/organization/opportunities/') && clean.endsWith('/participants');
        final isLocked = (clean.startsWith('/organization/explore') || clean.startsWith('/organization/students') || clean.startsWith('/organization/invitations') || participants) && teamLocked;
        // OrgAppShell.tsx: under the threshold only the Team TAB is locked; the register page itself stays open
        // (legal data, activity report, "Ore de confirmat" notifications link there).
        return PaShell(
          path: clean,
          config: ShellConfig(
            homeHref: '/organization',
            aiBubble: d.t('orgApp.home.aiBubble'), aiAgent: d.t('orgApp.home.aiAgent'),
            tabs: [
              ShellTab('/organization', d.t('orgApp.shell.home'), 'home'),
              ShellTab('/organization/opportunities', d.t('orgApp.shell.events'), 'compass'),
              ShellTab(teamHref, d.t('orgApp.shell.team'), 'team', locked: teamLocked),
              ShellTab('/organization/profile', d.t('orgApp.shell.organization'), 'flag'),
            ],
            action: ShellTab('/organization/opportunities?new=1', d.t('orgApp.shell.publish'), 'plus'),
            notificationsHref: '/organization/notifications',
            profileHref: '/organization/profile', profileLabel: d.t('dashboard.nav.profile'),
            userName: p.name, avatarUrl: p.avatar,
            lockedHint: 'Completează profilul organizației (minim $organizationCompletionThreshold%) pentru acces',
            lock: isLocked ? ShellLock(
              title: d.t('orgDashboard.layout.lockedSection.title'),
              message: Text.rich(TextSpan(children: [
                TextSpan(text: d.t('orgDashboard.layout.lockedSection.message')),
                TextSpan(text: ' ${p.completion}%', style: PaType.text(14, weight: FontWeight.w700, color: Pa.e700)),
                const TextSpan(text: '.'),
              ]), textAlign: TextAlign.center),
              actionHref: '/organization/profile', actionLabel: d.t('orgDashboard.layout.lockedSection.completeProfileBtn'),
            ) : null,
          ),
          child: child,
        );
      case Role.faculty:
        return PaShell(
          path: clean,
          config: ShellConfig(
            homeHref: '/faculty',
            aiBubble: d.t('facultyApp.shell.aiBubble'), aiAgent: d.t('orgApp.home.aiAgent'),
            tabs: [
              ShellTab('/faculty', d.t('facultyApp.shell.home'), 'home'),
              ShellTab('/faculty/posts', d.t('facultyApp.shell.events'), 'compass'),
              ShellTab('/faculty/leaderboard', d.t('facultyApp.shell.students'), 'team'),
              ShellTab('/faculty/profile', d.t('facultyApp.shell.faculty'), 'school'),
            ],
            action: ShellTab('/faculty/posts?new=1', d.t('facultyApp.shell.publish'), 'plus'),
            notificationsHref: '/faculty/notifications',
            profileHref: '/faculty/profile', profileLabel: d.t('dashboard.nav.profile'),
            userName: str(p.data['short_name'], p.name), avatarUrl: p.avatar,
          ),
          child: child,
        );
      case Role.admin:
        return AdminShell(path: clean, child: child);
      case Role.partner:
        return PartnerShell(path: clean, child: child);
      case null:
        return Scaffold(backgroundColor: Pa.ground, body: child);
    }
  }
}
