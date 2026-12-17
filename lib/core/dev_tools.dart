import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'api/api.dart';
import 'environment.dart';
import 'session.dart';
import 'theme/tokens.dart';
import 'theme/type.dart';
import 'ui/overlays.dart';
import '../router.dart';
import 'ui/motion.dart';

/// Dev tools: the admin's account switcher (the web app's DevRoleSwitcher). Only a build made with
/// `--dart-define=DEV_TOOLS=true` contains it (see [devToolsEnabled]); a production build refuses to start with it,
/// and the API answers 404 on /api/dev unless it runs with DEV_IMPERSONATION=true. Only @cvisor.test accounts
/// can be entered.

class DevAccount {
  const DevAccount({required this.id, required this.email, required this.name, required this.role});
  final int id;
  final String email;
  final String? name;
  final String role;

  String get label => '${(name ?? '').isNotEmpty ? name : email} · ${email.replaceAll('@cvisor.test', '')}';

  factory DevAccount.fromJson(Map<String, dynamic> json) => DevAccount(
        id: toInt(json['id']), email: str(json['email']), name: json['name'] as String?, role: str(json['role']),
      );
}

class DevOverview {
  const DevOverview({required this.currentUserId, required this.switched, required this.adminId, required this.adminName, required this.accounts});
  final int currentUserId;
  /// This session is a test account an admin switched into.
  final bool switched;
  final int adminId;
  final String adminName;
  final List<DevAccount> accounts;

  /// The sheet's groups, in the web switcher's order (students, organizations, faculties).
  Map<String, List<DevAccount>> get groups => {
        for (final role in const ['student', 'organization', 'faculty_official'])
          if (accounts.any((a) => a.role == role)) role: [for (final a in accounts) if (a.role == role) a],
      };

  /// null when the answer is not the expected shape: the switcher is optional and must never break the app.
  static DevOverview? tryParse(dynamic body) {
    if (body is! Map) return null;
    final accounts = body['accounts'];
    final admin = body['admin'];
    if (accounts is! List || admin is! Map) return null;
    return DevOverview(
      currentUserId: toInt(body['currentUserId']),
      switched: truthy(body['switched']),
      adminId: toInt(admin['id']),
      adminName: str(admin['name']),
      accounts: [for (final a in accounts) if (a is Map) DevAccount.fromJson(Map<String, dynamic>.from(a))],
    );
  }
}

class DevTools {
  DevTools(this.api);
  final Api api;

  /// null when the switch is off on the API (404), the user is not allowed (403), or anything else goes wrong.
  Future<DevOverview?> overview() async {
    try {
      return DevOverview.tryParse(await api.get<dynamic>('/api/dev/accounts'));
    } catch (_) {
      return null;
    }
  }

  /// Signs in as [userId] (or back as the admin). A phone keeps the tokens and the marker the answer carries; the web
  /// build has them in cookies. Returns the role switched into, for the screen to go to.
  Future<String?> switchTo(int userId) async {
    final res = asMap(await api.post<dynamic>('/api/dev/switch', {'userId': userId}));
    await api.tokens.save(access: res['token'] as String?, refresh: res['refreshToken'] as String?);
    // On a phone the answer always carries `devMarker` (null = forget it); a browser's answer has no such key.
    if (res.containsKey('devMarker')) await api.tokens.saveDevMarker(res['devMarker'] as String?);
    return res['role'] as String?;
  }
}

final devToolsProvider = Provider<DevTools>((ref) => DevTools(api));

/// What the switcher offers for the signed-in user; null hides it. Re-read when the account changes.
final devOverviewProvider = FutureProvider<DevOverview?>((ref) {
  final id = ref.watch(sessionProvider.select((s) => s.user?.id));
  if (!devToolsEnabled || id == null) return null;
  return ref.watch(devToolsProvider).overview();
});

const _roleLabel = {'student': 'Utilizatori', 'organization': 'Organizații', 'faculty_official': 'Facultăți'};

/// A small DEV button above the content, on every screen, once the API has said the switch is on.
class DevSwitcherOverlay extends ConsumerWidget {
  const DevSwitcherOverlay({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final overview = ref.watch(devOverviewProvider).value;
    return Stack(children: [
      child,
      if (overview != null)
        Positioned(
          right: 12,
          bottom: MediaQuery.paddingOf(context).bottom + 112,
          child: Material(
            color: Colors.transparent,
            child: PressScale(child: InkWell(
              key: const ValueKey('dev-switcher'),
              borderRadius: BorderRadius.circular(999),
              onTap: () => _open(ref, overview),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: overview.switched ? Pa.b600 : Pa.ink,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [BoxShadow(color: Color(0x40132A63), blurRadius: 12, offset: Offset(0, 4))],
                ),
                child: Text(overview.switched ? 'DEV · test' : 'DEV', style: PaType.text(12, weight: FontWeight.w800, color: Colors.white, tracking: .6)),
              ),
            )),
          ),
        ),
    ]);
  }

  void _open(WidgetRef ref, DevOverview overview) {
    final context = rootNavigatorKey.currentContext;
    if (context == null) return;
    showPaSheet<void>(
      context,
      title: 'Cont de test (doar dev)',
      builder: (sheet) => DevAccountList(
        overview: overview,
        onPick: (id) async {
          Navigator.of(sheet).pop();
          await _switch(ref, id);
        },
      ),
    );
  }

  Future<void> _switch(WidgetRef ref, int userId) async {
    final role = await ref.read(devToolsProvider).switchTo(userId);
    await ref.read(sessionProvider.notifier).refresh();
    ref.invalidate(devOverviewProvider);
    // The role's own shell and caches start over, as the web switcher's full page load does.
    final home = roleHome(roleOf(role));
    ref.read(routerProvider).go(home);
  }
}

/// The accounts, grouped: the admin first (the way back), then students, organizations, faculties.
class DevAccountList extends StatelessWidget {
  const DevAccountList({super.key, required this.overview, required this.onPick});
  final DevOverview overview;
  final void Function(int userId) onPick;

  @override
  Widget build(BuildContext context) {
    Widget row(int id, String label, {bool current = false, Key? key}) => PressScale(child: InkWell(
          key: key,
          onTap: current ? null : () => onPick(id),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(children: [
              Expanded(child: Text(label, style: PaType.text(15, weight: current ? FontWeight.w800 : FontWeight.w600))),
              if (current) Text('acum', style: PaType.text(12, color: Pa.soft)),
            ]),
          ),
        ));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      row(overview.adminId, 'Admin${overview.switched ? ' · înapoi la ${overview.adminName}' : ''}',
          current: overview.currentUserId == overview.adminId, key: ValueKey('dev-account-${overview.adminId}')),
      for (final group in overview.groups.entries) ...[
        Padding(padding: const EdgeInsets.only(top: 14, bottom: 2), child: Text((_roleLabel[group.key] ?? group.key).toUpperCase(), style: PaType.monoLabel())),
        for (final a in group.value) row(a.id, a.label, current: overview.currentUserId == a.id, key: ValueKey('dev-account-${a.id}')),
      ],
    ]);
  }
}
