import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/session.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../organization/org_register.dart';
import '../routes.dart';
import '../student/contracte.dart';
import 'reg_admin.dart';
import 'reg_contracts.dart';
import 'reg_documents.dart';
import 'reg_kit.dart';
import 'reg_money.dart';
import 'reg_work.dart';

/// Routes of the volunteer registry.
void registerRegistryScreens() {
  screens.addAll({
    '/app/activitate': (s) => const ActivityScreen(),
    '/app/echipa': (s) => const TeamScreen(),
    '/app/cotizatie': (s) => const MyMoneyScreen(),
    '/app/contracte': (s) => StudentContractsRoute(tab: s.uri.queryParameters['tab']),
    '/organization/registru-voluntari': (s) => OrgRegistryRoute(tab: s.uri.queryParameters['tab']),
    '/document/:uuid': (s) => VerifyDocumentScreen(uuid: s.pathParameters['uuid']!),
  });
}

/// The organizations where the student acts; empty when none has the registry on.
Future<List<Map<String, dynamic>>> loadOrganizations() async => asList(asMap(await regApi.get('/api/registry/me/organizations'))['organizations']);

/// The last organization chosen, kept between the registry's screens.
int? _chosenOrg;

/// A student's screen of one organization: the switcher, then [builder] for the chosen one.
class OrgScope extends StatefulWidget {
  const OrgScope({super.key, required this.title, required this.builder, this.sub, this.where});
  final String title;
  final String? sub;
  final bool Function(RegAccess access)? where;
  final List<Widget> Function(BuildContext context, RegAccess access) builder;
  @override
  State<OrgScope> createState() => _OrgScopeState();
}

class _OrgScopeState extends State<OrgScope> {
  int _refresh = 0;
  @override
  Widget build(BuildContext context) => PaPage(onRefresh: () async => setState(() => _refresh++), children: [
        Row(children: [const PaBack(href: '/app/parcurs'), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title, style: PaType.stitle), if (widget.sub != null) Text(widget.sub!, style: PaType.sub),
        ]))]),
        RegLoad<List<Map<String, dynamic>>>(
          key: ValueKey(_refresh), load: loadOrganizations,
          builder: (context, all, _) {
            final orgs = all.where((o) => widget.where == null || widget.where!(RegAccess(o))).toList();
            if (orgs.isEmpty) return const PaEmpty(icon: 'org', title: 'În curând', text: 'Nu ești membru activ într-o organizație care folosește registrul.');
            final chosen = orgs.where((o) => toInt(o['org_id']) == _chosenOrg).firstOrNull ?? orgs.first;
            final access = RegAccess(chosen);
            return RegCol(gap: 16, [
              if (orgs.length > 1) CustomSelect(value: '${access.orgId}', placeholder: 'Organizația', options: [for (final o in orgs) ('${o['org_id']}', str(o['org_name']))], onChanged: (v) => setState(() => _chosenOrg = int.parse(v))),
              PaNote('${chosen['org_name']} · acționezi ca ${chosen['role']} · ${str(chosen['department_name'], 'Toată organizația')}', tone: PaNoteTone.blue),
              // A different organization is a different screen: nothing of the old one stays.
              KeyedSubtree(key: ValueKey('org-${access.orgId}'), child: RegCol(gap: 16, widget.builder(context, access))),
            ]);
          },
        ),
      ]);
}

class ActivityScreen extends StatefulWidget {
  const ActivityScreen({super.key});
  @override
  State<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends State<ActivityScreen> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) => OrgScope(title: 'Activitatea mea', sub: 'Taskuri, ore și deciziile primite', builder: (context, access) => [
        PaSegmented(items: const ['Ore', 'Taskuri', 'Ședințe'], index: _tab, onChanged: (i) => setState(() => _tab = i)),
        switch (_tab) { 0 => HoursList(access: access, scope: 'mine'), 1 => TaskList(access: access, scope: 'mine'), _ => Meetings(access: access) },
      ]);
}

/// The tabs an account may open in an organization: (id, label, body).
List<(String, String, Widget Function())> registryTabs(RegAccess a, {required Future<void> Function() onSettings}) => [
      if (a.has('contracts_manage') || a.has('registry_view') || a.has('signature_apply')) ('contracts', 'Contracte', () => OrgContracts(access: a)),
      if (a.has('hours_approve')) ('approvals', 'De aprobat', () => HoursList(access: a, scope: 'queue')),
      if (a.has('tasks_manage')) ('tasks', 'Taskuri', () => TaskList(access: a, scope: 'team')),
      if (a.has('hours_approve') || a.has('registry_view')) ('hours', 'Ore', () => HoursList(access: a, scope: 'all')),
      if (a.has('registry_view') || a.has('hours_approve') || a.has('tasks_manage')) ('people', 'Oameni', () => PeopleList(access: a)),
      if (a.has('contracts_manage')) ('role-sheets', 'Fișe de rol', () => RoleSheets(access: a)),
      if (a.has('documents_issue') || a.has('registry_view')) ('documents', 'Documente', () => OrgDocuments(access: a)),
      if (a.has('hours_approve') || a.has('documents_issue')) ('evaluations', 'Evaluări', () => ContractEvaluations(access: a)),
      if (a.has('documents_issue')) ('attestations', 'Adeverințe', () => OrgAttestations(access: a)),
      if (a.has('templates_manage')) ('templates', 'Modele și antet', () => OrgTemplates(access: a)),
      if (a.setting('scoring_enabled') && a.has('scoring_manage')) ('score', 'Punctaj', () => OrgScore(access: a)),
      if (a.has('scoring_manage') || a.has('hours_approve')) ('meetings', 'Ședințe', () => Meetings(access: a, manage: true)),
      if (a.setting('dues_enabled') && a.has('dues_manage')) ('dues', 'Cotizații', () => OrgDues(access: a)),
      if (a.has('import_manage')) ('excel', 'Excel', () => OrgExcel(access: a)),
      if (a.isOrg) ('delegations', 'Delegări', () => OrgDelegations(access: a)),
      if (a.has('registry_view')) ('audit', 'Jurnal', () => AuditLog(access: a)),
      if (a.isOrg) ('settings', 'Setări', () => OrgSettings(access: a, onChanged: onSettings)),
    ];

class RegistryHub extends StatefulWidget {
  const RegistryHub({super.key, required this.access, required this.onSettings, this.initialTab});
  final RegAccess access;
  final String? initialTab;
  final Future<void> Function() onSettings;
  @override
  State<RegistryHub> createState() => _RegistryHubState();
}

class _RegistryHubState extends State<RegistryHub> {
  late String? _tab = widget.initialTab;
  @override
  Widget build(BuildContext context) {
    final tabs = registryTabs(widget.access, onSettings: widget.onSettings);
    if (tabs.isEmpty) return const PaEmpty(icon: 'lock', title: 'Nu ai delegări în această organizație.');
    final current = tabs.where((t) => t.$1 == _tab).firstOrNull ?? tabs.first;
    return RegCol(gap: 16, [
      RegChips(items: [for (final t in tabs) (t.$1, t.$2)], value: current.$1, onChanged: (v) => setState(() => _tab = v)),
      KeyedSubtree(key: ValueKey(current.$1), child: current.$3()),
    ]);
  }
}

class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});
  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  @override
  Widget build(BuildContext context) => OrgScope(title: 'Echipa mea', sub: 'Aprobări, taskuri și oameni', where: (a) => a.managesAnything,
      builder: (context, access) => [RegistryHub(access: access, onSettings: () async {})]);
}

class MyPapersScreen extends StatefulWidget {
  const MyPapersScreen({super.key, required this.tab});
  final String tab;
  @override
  State<MyPapersScreen> createState() => _MyPapersScreenState();
}

class _MyPapersScreenState extends State<MyPapersScreen> {
  late String _tab = widget.tab;
  int _refresh = 0;
  static const _tabs = ['documents', 'contracts', 'attestations'];
  @override
  Widget build(BuildContext context) => PaPage(onRefresh: () async => setState(() => _refresh++), children: [
        Row(children: [const PaBack(href: '/app/parcurs'), const SizedBox(width: 12), Expanded(child: Text('Documentele mele', style: PaType.stitle))]),
        PaSegmented(items: const ['Documente', 'Contracte', 'Adeverințe'], index: _tabs.indexOf(_tab).clamp(0, 2), onChanged: (i) => setState(() => _tab = _tabs[i])),
        RegLoad<List<Map<String, dynamic>>>(
          key: ValueKey('$_tab-$_refresh'), load: loadOrganizations,
          builder: (context, orgs, _) => switch (_tab) {
            'contracts' => MyContracts(settingsOf: {for (final o in orgs) toInt(o['org_id']): asMap(o['settings'])}),
            'attestations' => MyAttestations(organizations: orgs),
            _ => const MyDocuments(),
          },
        ),
      ]);
}

class MyMoneyScreen extends StatefulWidget {
  const MyMoneyScreen({super.key});
  @override
  State<MyMoneyScreen> createState() => _MyMoneyScreenState();
}

class _MyMoneyScreenState extends State<MyMoneyScreen> {
  String _tab = 'dues';
  @override
  Widget build(BuildContext context) => OrgScope(title: 'Cotizație și punctaj', sub: 'Plăți, puncte interne și contestații', where: (a) => a.setting('dues_enabled') || a.setting('scoring_enabled'), builder: (context, access) {
        final items = [if (access.setting('dues_enabled')) ('dues', 'Cotizație'), if (access.setting('scoring_enabled')) ('score', 'Punctaj')];
        final tab = items.any((i) => i.$1 == _tab) ? _tab : items.first.$1;
        return [
          if (items.length > 1) PaSegmented(items: [for (final i in items) i.$2], index: items.indexWhere((i) => i.$1 == tab), onChanged: (i) => setState(() => _tab = items[i].$1)),
          tab == 'dues' ? MyDues(access: access) : MyScore(access: access),
        ];
      });
}

/// /app/contracte: the registry's contracts where an organization has it on, else the page as it was.
class StudentContractsRoute extends StatefulWidget {
  const StudentContractsRoute({super.key, this.tab});
  final String? tab;
  @override
  State<StudentContractsRoute> createState() => _StudentContractsRouteState();
}

class _StudentContractsRouteState extends State<StudentContractsRoute> {
  @override
  Widget build(BuildContext context) => RegLoad<bool>(
    load: () async {
      try { await loadOrganizations(); return true; }
      on ApiError catch (e) { if (e.status == 404) return false; rethrow; }
    },
    builder: (context, available, _) => available ? MyPapersScreen(tab: widget.tab ?? 'contracts') : const StudentContractsScreen(),
  );
}

/// The organization's registry; before launch (or off its pilot) the page it had.
class OrgRegistryRoute extends ConsumerStatefulWidget {
  const OrgRegistryRoute({super.key, this.tab});
  /// The tab a link opens (the site's names; its "letterhead" lives under "templates" here).
  final String? tab;
  @override
  ConsumerState<OrgRegistryRoute> createState() => _OrgRegistryRouteState();
}

class _OrgRegistryRouteState extends ConsumerState<OrgRegistryRoute> {
  RegAccess? _access;
  Object? _error;
  bool _off = false;
  int _refresh = 0;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    final user = ref.read(sessionProvider).user;
    if (user == null) return;
    try {
      final c = asMap(await regApi.get(regPath(user.id, 'context')));
      if (mounted) setState(() { _access = RegAccess({...c, 'org_name': user.fullName}); _error = null; _off = false; });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _access = null;
        final code = asMap(asMap(e.data)['data'])['code'] ?? e.code;
        _off = e.status == 404 || code == 'FEATURE_COMING_SOON';
        _error = e;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_off) return const OrganizationRegisterScreen();
    final a = _access;
    return PaPage(onRefresh: () async { await _load(); if (mounted) setState(() => _refresh++); }, children: [
      Row(children: [const PaBack(href: '/organization/students', label: 'Voluntari'), const SizedBox(width: 12), Expanded(child: Text('Registrul voluntarilor', style: PaType.stitle))]),
      if (a == null && _error != null) PaError(message: regError(_error!), onRetry: _load)
      else if (a == null) const PaSkeleton(height: 180)
      else RegistryHub(key: ValueKey('hub-$_refresh'), access: a, onSettings: _load, initialTab: widget.tab == 'letterhead' ? 'templates' : widget.tab),
    ]);
  }
}

/// The rows a student sees under "Parcurs" when an organization has the registry on.
class RegistryLinks extends StatefulWidget {
  const RegistryLinks({super.key, this.fallback = const SizedBox.shrink()});
  final Widget fallback;
  @override
  State<RegistryLinks> createState() => _RegistryLinksState();
}

class _RegistryLinksState extends State<RegistryLinks> {
  // The page works without the registry: when it cannot be read, its links are simply not shown.
  late final Future<List<Map<String, dynamic>>> _orgs = loadOrganizations();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(future: _orgs, builder: (context, s) {
        final access = [for (final o in s.data ?? const <Map<String, dynamic>>[]) RegAccess(o)];
        if (!s.hasData) return widget.fallback;
        Widget row(String icon, String title, String sub, String path) => PaRow(leading: PaIco(icon), title: title, sub: sub, onTap: () => context.push(path));
        return Padding(padding: const EdgeInsets.only(bottom: 16), child: PaList(children: [
          if (access.isNotEmpty) row('clock', 'Activitatea mea', 'Taskuri, ore și deciziile primite', '/app/activitate'),
          if (access.any((a) => a.managesAnything)) row('team', 'Echipa mea', 'Aprobări, taskuri și oameni', '/app/echipa'),
          row('doc', 'Documentele mele', 'Contracte, certificate și adeverințe', '/app/contracte?tab=documents'),
          if (access.any((a) => a.setting('dues_enabled') || a.setting('scoring_enabled'))) row('ticket', 'Cotizație și punctaj', 'Plăți, puncte interne și contestații', '/app/cotizatie'),
        ]));
      });
}
