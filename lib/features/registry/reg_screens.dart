import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/motion.dart';
import '../organization/org_b_team.dart';
import '../organization/org_b_admin.dart' show OrgBRegisterScreen;
import '../routes.dart';
import '../student/contracte.dart';
import 'reg_admin.dart';
import 'reg_contracts.dart';
import 'reg_documents.dart';
import 'reg_dossier.dart';
import 'reg_inbox.dart';
import 'reg_kit.dart';
import 'reg_money.dart';
import 'reg_nav.dart';
import 'reg_team.dart';
import 'reg_work.dart';

/// Routes of the volunteer registry.
void registerRegistryScreens() {
  screens.addAll({
    // The old addresses keep working: they are parts of the volunteer's file now.
    '/app/activitate': (s) => StudentContractsRoute(section: 'activity', orgId: int.tryParse(s.uri.queryParameters['org'] ?? '')),
    '/app/echipa': (s) => const TeamScreen(),
    '/app/cotizatie': (s) => StudentContractsRoute(section: 'dues', orgId: int.tryParse(s.uri.queryParameters['org'] ?? '')),
    '/app/contracte': (s) => StudentContractsRoute(key: ValueKey(s.uri.query), section: dossierSection(s.uri.queryParameters), orgId: int.tryParse(s.uri.queryParameters['org'] ?? ''),
        signId: int.tryParse(s.uri.queryParameters['semneaza'] ?? '')),
    '/organization/registru-voluntari': (s) => OrgRegistryRoute(key: ValueKey(s.uri.query), tab: s.uri.queryParameters['tab'], student: int.tryParse(s.uri.queryParameters['student'] ?? ''), person: int.tryParse(s.uri.queryParameters['person'] ?? ''), section: s.uri.queryParameters['s'], status: s.uri.queryParameters['status'], newDoc: s.uri.queryParameters['new']),
    // An old link to the team, with its status filter, lands in the register; where the server has it off (before
    // launch, or outside its pilot) it is the team as it was. The server decides, not the build.
    '/organization/students': (s) {
      final status = s.uri.queryParameters['status'];
      final team = OrgBTeamScreen(status: status);
      return OrgRegistryRoute(key: ValueKey(s.uri.query), tab: 'people', status: status, fallback: team);
    },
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
        PaBackTitle(href: '/app/parcurs', title: widget.title),
        if (widget.sub != null) Text(widget.sub!, style: PaType.sub),
        RegLoad<List<Map<String, dynamic>>>(
          key: ValueKey(_refresh), load: loadOrganizations,
          builder: (context, all, _) {
            final orgs = all.where((o) => widget.where == null || widget.where!(RegAccess(o))).toList();
            if (orgs.isEmpty) return const PaEmpty(icon: 'org', title: 'În curând', text: 'Nu ești membru activ într-o organizație care folosește registrul.');
            final chosen = orgs.where((o) => toInt(o['org_id']) == _chosenOrg).firstOrNull ?? orgs.first;
            final access = RegAccess(chosen);
            return RegCol(gap: 16, [
              PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 8, [
                if (orgs.length > 1) CustomSelect(value: '${access.orgId}', placeholder: 'Organizația', options: [for (final o in orgs) ('${o['org_id']}', str(o['org_name']))], onChanged: (v) => setState(() => _chosenOrg = int.parse(v)))
                else Text(str(chosen['org_name']), style: PaType.title),
                Text('Acționezi ca ${chosen['role']} · ${str(chosen['department_name'], 'Toată organizația')}', style: PaType.sub),
              ])),
              // A different organization is a different screen: nothing of the old one stays.
              KeyedSubtree(key: ValueKey('org-${access.orgId}'), child: RegCol(gap: 16, widget.builder(context, access))),
            ]);
          },
        ),
      ]);
}

/// The sections this person may open: the organization account all of them, a delegate by permission.
List<String> visibleSections(RegAccess a) {
  bool can(List<String> permissions) => permissions.any(a.has);
  return [
    if (can(['contracts_manage', 'registry_view', 'signature_apply'])) 'contracts',
    if (can(['hours_approve'])) 'approvals',
    if (can(['tasks_manage'])) 'tasks',
    if (can(['registry_view', 'hours_approve', 'tasks_manage'])) 'people',
    if (can(['hours_approve', 'documents_issue'])) 'evaluations',
    if (can(['documents_issue', 'registry_view'])) 'documents',
    if (can(['templates_manage'])) ...['letterhead', 'templates'],
    if (a.isOrg || (a.setting('scoring_enabled') && can(['scoring_manage']))) 'score',
    if (a.isOrg || a.everywhere('scoring_manage')) 'meetings',
    if (a.setting('dues_enabled') && can(['dues_manage'])) 'dues',
    if (can(['import_manage'])) 'excel',
    if (can(['registry_view'])) 'audit',
    if (a.isOrg || a.has('contracts_manage')) 'settings',
  ];
}

/// The legal identity contracts and certificates state; they can be sent only once it is filled in.
class OrgLegalCard extends StatefulWidget {
  const OrgLegalCard({super.key});
  @override
  State<OrgLegalCard> createState() => _OrgLegalCardState();
}

class _OrgLegalCardState extends State<OrgLegalCard> {
  int _refresh = 0;
  bool _editing = false;
  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        key: ValueKey('legal-$_refresh'),
        load: () async => asMap(await regApi.get('/api/volunteer-contracts/org/legal')),
        builder: (context, legal, _) {
          final complete = truthy(legal['complete']);
          if (complete && !_editing) {
            return PaCard(padding: const EdgeInsets.all(20), textColor: Pa.ink, child: RegCol(gap: 10, [
              Row(children: [
                const PaIcon('check', size: 16, color: Pa.e700), const SizedBox(width: 6),
                Expanded(child: Text(str(legal['legal_name']), style: PaType.text(14, weight: FontWeight.w900, color: const Color(0xFF0F172A)))),
              ]),
              Text('CUI ${str(legal['fiscal_code'])} · ${str(legal['registered_office'])} · reprezentant legal ${str(legal['legal_rep_name'])}', style: PaType.text(12, color: const Color(0xFF64748B), height: 16 / 12)),
              Align(alignment: Alignment.centerLeft, child: PaButton('Modifică datele legale', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() => _editing = true))),
            ]));
          }
          return _LegalForm(
            legal: legal,
            onCancel: complete ? () => setState(() => _editing = false) : null,
            onSaved: () { if (mounted) setState(() { _editing = false; _refresh++; }); },
          );
        },
      );
}

class _LegalForm extends StatefulWidget {
  const _LegalForm({required this.legal, required this.onSaved, this.onCancel});
  final Map<String, dynamic> legal;
  final VoidCallback onSaved;
  final VoidCallback? onCancel;
  @override
  State<_LegalForm> createState() => _LegalFormState();
}

class _LegalFormState extends State<_LegalForm> {
  /// (key, label, placeholder, required)
  static const _fields = [
    ('legal_name', 'Denumirea legală *', 'ex: Asociația Studenților din …', true),
    ('fiscal_code', 'Cod de identificare fiscală (CUI) *', 'ex: 12345678', true),
    ('registered_office', 'Sediul *', 'Localitatea, strada, numărul', true),
    ('legal_rep_name', 'Reprezentantul legal *', 'Numele președintelui / directorului', true),
    ('legal_rep_title', 'Funcția reprezentantului', 'ex: Președinte', false),
    ('volunteer_coordinator', 'Coordonatorul voluntarilor', 'Apare pe contracte și certificate', false),
  ];
  late final Map<String, TextEditingController> _values = {
    for (final (key, _, _, _) in _fields) key: TextEditingController(text: str(widget.legal[key], key == 'legal_name' ? str(widget.legal['name']) : '')),
  };
  late final _start = TextEditingController(text: str(widget.legal['register_start_number']));

  @override
  void dispose() {
    for (final c in _values.values) { c.dispose(); }
    _start.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_fields.any((f) => f.$4 && _values[f.$1]!.text.trim().isEmpty)) { toast('Completează câmpurile marcate cu *.', error: true); return; }
    final typed = _start.text.trim(), start = int.tryParse(typed);
    if (typed.isNotEmpty && (start == null || start < 1 || start > 1000000)) { toast('Următorul număr din registru e un număr întreg, de la 1.', error: true); return; }
    String? cut(String key) {
      final text = _values[key]!.text.trim(), most = key == 'registered_office' ? 500 : 255;
      return text.isEmpty ? null : text.length > most ? text.substring(0, most) : text;
    }
    await regApi.put<dynamic>('/api/volunteer-contracts/org/legal', {
      for (final (key, _, _, _) in _fields) key: cut(key),
      // Kept as they are: this form does not ask for them.
      'legal_form': widget.legal['legal_form'], 'association_register_no': widget.legal['association_register_no'],
      'register_start_number': start,
    });
    toast('Datele legale au fost salvate.', success: true);
    widget.onSaved();
  }

  Widget _field(String label, String hint, TextEditingController controller, {TextInputType? keyboard}) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label.toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF334155), tracking: .05, height: 16 / 12)),
        const SizedBox(height: 6),
        Semantics(label: label, child: PaTextField(hint: hint, controller: controller, keyboard: keyboard)),
      ]);

  @override
  Widget build(BuildContext context) => PaCard(padding: const EdgeInsets.all(24), textColor: Pa.ink, child: RegCol(gap: 16, [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Datele legale ale organizației', style: PaType.disp(18, color: const Color(0xFF0F172A), height: 28 / 18)),
          Text('Apar pe fiecare contract și certificat de voluntariat. Fără ele nu poți trimite contracte spre semnare.', style: PaType.text(14, color: const Color(0xFF64748B), height: 20 / 14)),
        ]),
        for (final (key, label, hint, _) in _fields) _field(label, hint, _values[key]!),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _field('Ai deja un registru pe hârtie? Următorul număr din el', '', _start, keyboard: TextInputType.number),
          const SizedBox(height: 4),
          Text('Contractele semnate pe CVISOR continuă numerotarea de aici. Gol dacă pornești registrul acum, de la 1.', style: PaType.text(12, color: const Color(0xFF64748B), height: 16 / 12)),
        ]),
        Wrap(alignment: WrapAlignment.end, spacing: 12, runSpacing: 8, children: [
          if (widget.onCancel != null) PaButton('Anulează', kind: PaBtnKind.soft, onTap: widget.onCancel),
          RegAction('Salvează datele legale', _save, kind: PaBtnKind.blue, size: PaBtnSize.md),
        ]),
      ]));
}

/// The register in five places, by the question a person comes with: what waits for me, who is this volunteer, the
/// team's work, the official record and the set-up done once (the site's RegistryHub.tsx).
const _zones = [
  ('inbox', 'De făcut', 'bell', ['approvals']),
  ('people', 'Voluntari', 'team', ['people']),
  ('activity', 'Activitate', 'route', ['tasks', 'meetings', 'score', 'dues']),
  ('registry', 'Registru', 'register', ['contracts', 'documents', 'audit', 'excel']),
  ('setup', 'Date', 'card', ['settings', 'letterhead', 'templates']),
];
const _sections = {
  'tasks': ('Taskuri', 'check'), 'meetings': ('Ședințe', 'calendar'), 'evaluations': ('Evaluări', 'star'), 'score': ('Punctaj', 'sparkle'), 'dues': ('Cotizații', 'wallet'),
  'contracts': ('Registrul de evidență', 'register'), 'documents': ('Documente emise', 'doc'), 'audit': ('Jurnal', 'clock'), 'excel': ('Import și export', 'download'),
  'settings': ('Organizația', 'org'), 'letterhead': ('Antet și semnătură', 'image'), 'templates': ('Tipizate', 'edit'), 'delegations': ('Delegări', 'lock'),
};
/// Sections of the former register that live elsewhere now: an old link lands where the thing is.
const _moved = {'approvals': 'inbox', 'amendments': 'contracts', 'attestations': 'documents', 'hours': 'people', 'role-sheets': 'settings'};

class RegistryHub extends StatefulWidget {
  const RegistryHub({super.key, required this.access, required this.onSettings, this.initialTab, this.initialStudent, this.initialPerson, this.initialSection, this.status, this.newDoc});
  /// The status filter of the team a link asks for.
  final String? status;
  /// `?new=org-report` opens the organization activity report right away.
  final String? newDoc;
  final RegAccess access;
  final String? initialTab;
  /// A member opened from elsewhere: their file is found by their account.
  final int? initialStudent;
  /// A person of the register opened by a link (RegistryHub.tsx `person` and `s`): their file, on that section.
  final int? initialPerson;
  final String? initialSection;
  final Future<void> Function() onSettings;
  @override
  State<RegistryHub> createState() => _RegistryHubState();
}

class _RegistryHubState extends State<RegistryHub> {
  late String? _asked = widget.initialPerson != null ? 'people' : _moved[widget.initialTab] ?? widget.initialTab;
  late int? _student = widget.initialStudent;
  late int? _person = widget.initialPerson;
  /// A student from their member page who is not in the register (RegistryHub FindPerson): the note and the profile link.
  int? _notInRegister;
  /// The team's status filter: a link's, or the inbox's "Vezi cererea" (React: ?tab=people&status=pending).
  late String? _status = widget.status;
  /// The part and item a line of the register asked for, in the file it opens.
  (String, String, int)? _item;
  /// The file's section a link asked for, until something else is opened.
  late String? _section = widget.initialPerson != null ? widget.initialSection : null;
  InboxData? _inbox;
  int _run = 0;

  RegAccess get a => widget.access;
  bool get _inboxOpen => ['contracts_manage', 'signature_apply', 'documents_issue', 'hours_approve', 'tasks_manage'].any(a.has) || (a.setting('dues_enabled') && a.has('dues_manage'));

  @override
  void initState() {
    super.initState();
    _loadInbox();
    if (_student != null) _findPerson(_student!);
  }

  Future<void> _loadInbox() async {
    if (!_inboxOpen) return;
    final run = ++_run;
    final data = await loadInbox(a);
    if (mounted && run == _run) setState(() => _inbox = data);
  }

  Future<void> _findPerson(int student) async {
    try {
      final people = asList(asMap(await regApi.get(regPath(a.orgId, 'people')))['people']);
      final found = people.where((p) => toInt(p['student_id']) == student).firstOrNull;
      if (!mounted) return;
      setState(() { _student = null; _asked = 'people'; _person = found == null ? null : toInt(found['person_id']); _notInRegister = found == null ? student : null; });
    } catch (e) {
      if (mounted) setState(() => _student = null);
      toast(regError(e, 'Datele nu au putut fi încărcate.'), error: true);
    }
  }

  void _go(String tab, {int? person}) {
    setState(() { _asked = tab; _person = person; _item = null; _section = null; _notInRegister = null; });
    // What was decided elsewhere shows in the count at once.
    _loadInbox();
  }

  /// A line of the register opens the thing in its volunteer's file, where everything about them is.
  void _openInFile(int person, String kind, int id) => setState(() { _asked = 'people'; _person = person; _item = ('documents', kind, id); _section = null; });

  Widget _panel(String section) => switch (section) {
        'contracts' => OrgContracts(access: a, onOpen: (person, id) => _openInFile(person, 'contract', id)),
        'tasks' => TaskList(access: a, scope: 'team'),
        'evaluations' => ContractEvaluations(access: a),
        'documents' => OrgDocuments(access: a, onOpen: (person, id) => _openInFile(person, 'document', id), openNewReport: widget.newDoc == 'org-report'),
        'letterhead' => RegCol([OrgLetterhead(access: a), OrgSignatories(access: a), OrgSignature(access: a)]),
        'templates' => OrgTemplates(access: a),
        'score' => OrgScore(access: a),
        'meetings' => Meetings(access: a, manage: true),
        'dues' => OrgDues(access: a),
        'excel' => OrgExcel(access: a),
        'delegations' => OrgDelegations(access: a),
        'audit' => AuditLog(access: a),
        _ => RegCol(gap: 24, [if (a.isOrg) OrgSettings(access: a, onChanged: widget.onSettings), if (a.has('contracts_manage')) RoleSheets(access: a)]),
      };

  @override
  Widget build(BuildContext context) {
    final visible = visibleSections(a);
    final zones = [
      for (final (key, label, icon, members) in _zones)
        if (key == 'inbox' ? _inboxOpen : members.any(visible.contains)) (key, label, icon, key == 'inbox' ? const <String>[] : members.where(visible.contains).toList()),
    ];
    if (zones.isEmpty) return const PaEmpty(icon: 'lock', title: 'Nu ai delegări în această organizație.');
    final current = zones.where((z) => z.$1 == _asked || z.$4.contains(_asked)).firstOrNull ?? zones.first;
    final zone = current.$1;
    final members = current.$4;
    final section = members.contains(_asked) ? _asked! : members.firstOrNull ?? '';
    final Widget body;
    if (_student != null) {
      body = const PaSkeleton(height: 120);
    } else if (_notInRegister != null) {
      final student = _notInRegister!;
      body = RegCol([
        const PaEmpty(icon: 'team', title: 'Persoana nu apare încă în registru.'),
        Align(alignment: Alignment.centerLeft, child: PaButton('Profilul membrului', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => context.push('/organization/students/$student?profil=1'))),
      ]);
    } else if (zone == 'inbox') {
      body = _inbox == null ? const PaSkeleton(height: 120)
          : RegInbox(access: a, data: _inbox!, onChanged: _loadInbox, onPerson: (id) => _go('people', person: id), onRequests: () { _status = 'pending'; _go('people'); }, onEvaluations: () => _go('evaluations'));
    } else if (zone == 'people') {
      body = _person != null ? OrgDossier(key: ValueKey('person-$_person-${_item?.$3}-$_section'), access: a, personId: _person!, section: _item?.$1 ?? _section, open: _item == null ? null : (_item!.$2, _item!.$3), onBack: () => _go('people'))
          : a.isOrg ? RegTeam(access: a, status: _status, onOpen: (id) => _go('people', person: id))
          : PeopleList(access: a, onOpen: (id) => _go('people', person: id));
    } else {
      body = _panel(section);
    }
    // The organization's register is the site's compact page; a team page keeps the page's own 16.
    return RegCol(gap: widget.access.isOrg ? 12 : 16, [
      RegNav(
        zones: [for (final z in zones) RegNavItem(z.$1, z.$2, z.$3, count: z.$1 == 'inbox' ? _inbox?.count ?? 0 : 0)],
        zone: zone, onZone: (z) => _go(z == 'inbox' || z == 'people' ? z : zones.firstWhere((x) => x.$1 == z).$4.first),
        sections: zone == 'inbox' || zone == 'people' ? const [] : [for (final m in members) RegNavItem(m, _sections[m]!.$1, _sections[m]!.$2)],
        section: section, onSection: _go,
      ),
      // The key drops a panel's forms and filters when the zone or the section changes.
      // Rule 9: a later place or section comes in from the right, an earlier one from the left.
      RegLines(child: DirectionalSwitcher(
        index: zones.indexWhere((z) => z.$1 == zone) * 100 + (members.indexOf(section) + 1),
        child: KeyedSubtree(key: ValueKey('$zone-$section'), child: body),
      )),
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
  // pages.tsx TeamPage: for who leads work (not as an event's staff), the team's tasks and the hours to confirm.
  Widget build(BuildContext context) => OrgScope(title: 'Echipa mea', sub: 'Taskurile echipei și orele de confirmat',
      where: (a) => !truthy(a.raw['event_staff']) && (a.has('tasks_manage') || a.has('hours_approve')),
      builder: (context, access) => [
        if (access.has('tasks_manage')) _TeamTasks(key: ValueKey('tasks-${access.orgId}'), access: access),
        if (access.has('hours_approve')) _TeamApprovals(key: ValueKey('hours-${access.orgId}'), access: access),
      ]);
}

/// TasksPanel.tsx in "Echipa mea": the team's tasks, or one's own ("Ale mele / Ale echipei").
class _TeamTasks extends StatefulWidget {
  const _TeamTasks({super.key, required this.access});
  final RegAccess access;
  @override
  State<_TeamTasks> createState() => _TeamTasksState();
}

class _TeamTasksState extends State<_TeamTasks> {
  String _scope = 'team';
  @override
  Widget build(BuildContext context) => TaskList(access: widget.access, scope: _scope,
      segment: widget.access.isOrg ? null : PaSegmented(items: const ['Ale mele', 'Ale echipei'], index: _scope == 'mine' ? 0 : 1,
          onChanged: (i) => setState(() => _scope = i == 0 ? 'mine' : 'team')));
}

/// HoursPanels.tsx ApprovalsPanel: the hours waiting for a decision, or all of them ("De aprobat / Toate").
class _TeamApprovals extends StatefulWidget {
  const _TeamApprovals({super.key, required this.access});
  final RegAccess access;
  @override
  State<_TeamApprovals> createState() => _TeamApprovalsState();
}

class _TeamApprovalsState extends State<_TeamApprovals> {
  String _scope = 'queue';
  String _status = '';
  @override
  // kit.tsx Section: `stack lg` (14px).
  Widget build(BuildContext context) => RegCol(gap: 14, [
        const RegHead('De aprobat'),
        PaSegmented(items: const ['De aprobat', 'Toate'], index: _scope == 'queue' ? 0 : 1, onChanged: (i) => setState(() => _scope = i == 0 ? 'queue' : 'all')),
        ExpandableSection(open: _scope == 'all', child: RegFilter('Stare', value: _status, options: [('', 'Toate'), ...optionsOf(hoursStatusLabels)], onChanged: (v) => setState(() => _status = v))),
        DirectionalSwitcher(
          index: _scope == 'queue' ? 0 : 1,
          child: HoursList(access: widget.access, scope: _scope, status: _scope == 'all' && _status.isNotEmpty ? _status : null),
        ),
      ]);
}

/// „Dosarul meu”: the volunteer's own file. It stays readable after they leave.
class MyPapersScreen extends ConsumerStatefulWidget {
  const MyPapersScreen({super.key, this.section, this.orgId, this.signId});
  final String? section;
  final int? orgId, signId;
  @override
  ConsumerState<MyPapersScreen> createState() => _MyPapersScreenState();
}

class _MyPapersScreenState extends ConsumerState<MyPapersScreen> {
  int _refresh = 0;
  @override
  Widget build(BuildContext context) {
    final user = ref.watch(sessionProvider).user;
    return PaPage(onRefresh: () async => setState(() => _refresh++), children: [
      const PaBackTitle(href: '/app/parcurs', title: 'Dosarul meu'),
      Text('Contracte, documente, ore, taskuri și cotizație', style: PaType.sub),
      RegLoad<List<Map<String, dynamic>>>(
        key: ValueKey(_refresh), load: loadOrganizations,
        builder: (context, orgs, _) => MyDossier(organizations: orgs, userName: user?.fullName ?? '', email: user?.email ?? '', section: widget.section, orgId: widget.orgId, signId: widget.signId),
      ),
    ]);
  }
}

/// /app/contracte: the registry's file where an organization has it on, else the page as it was.
class StudentContractsRoute extends StatefulWidget {
  const StudentContractsRoute({super.key, this.section, this.orgId, this.signId});
  final String? section;
  /// `?semneaza=ID`: the "Sign the contract" button of the email opens that contract's signing.
  final int? orgId, signId;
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
    builder: (context, available, _) => available ? MyPapersScreen(section: widget.section, orgId: widget.orgId, signId: widget.signId) : const StudentContractsScreen(),
  );
}

/// The part of the volunteer's file an address asks for, in the site's old and new names (?s=, ?sectiune=, ?tab=).
String? dossierSection(Map<String, String> query) {
  const old = {'documente': 'documents', 'activitate': 'activity', 'cotizatie': 'dues', 'contracts': 'documents', 'attestations': 'documents'};
  final raw = query['s'] ?? query['sectiune'] ?? query['tab'];
  return old[raw] ?? raw;
}

/// The organization's registry; before launch (or off its pilot) the page it had.
class OrgRegistryRoute extends ConsumerStatefulWidget {
  const OrgRegistryRoute({super.key, this.tab, this.student, this.person, this.section, this.status, this.newDoc, this.fallback});
  /// What an organization without the register sees (by default, the page it had).
  final Widget? fallback;
  /// The tab a link opens (the site's names), a member to open, and the status filter of the team.
  final String? tab;
  final int? student;
  /// A person of the register to open (the site's `person`) and the section of their file (`s`).
  final int? person;
  final String? section;
  final String? status;
  final String? newDoc;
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
    if (_off) return widget.fallback ?? const OrgBRegisterScreen();
    final a = _access;
    return PaPage(gap: 12, onRefresh: () async { await _load(); if (mounted) setState(() => _refresh++); }, children: [
      Row(children: [const PaBack(href: '/organization'), const SizedBox(width: 12), Expanded(child: Transform.translate(offset: const Offset(0, -2.3), child: Text('Voluntari', style: PaType.stitle.copyWith(fontSize: 28))))]),
      if (a == null && _error != null) PaError(message: regError(_error!), onRetry: _load)
      else if (a == null) const PaSkeleton(height: 180)
      else RegistryHub(key: ValueKey('hub-$_refresh'), access: a, onSettings: _load, initialTab: widget.tab ?? (widget.status != null ? 'people' : null), initialStudent: widget.student, initialPerson: widget.person, initialSection: widget.section, status: widget.status, newDoc: widget.newDoc),
    ]);
  }
}

/// The rows a student sees under "Parcurs" when an organization has the registry on.
/// The parcurs page's "Contracte și certificate": „Echipa mea" only for who leads work (tasks or hours to approve,
/// not as an event's staff, not in a former organization), then the volunteer's own file.
class RegistryLinks extends StatefulWidget {
  const RegistryLinks({super.key, required this.title});
  final String title;
  @override
  State<RegistryLinks> createState() => _RegistryLinksState();
}

class _RegistryLinksState extends State<RegistryLinks> {
  // The page works without the registry: when it cannot be read, „Echipa mea" is simply not shown.
  late final Future<List<Map<String, dynamic>>> _orgs = loadOrganizations().catchError((Object _) => <Map<String, dynamic>>[]);
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(future: _orgs, builder: (context, s) {
        final leads = (s.data ?? const <Map<String, dynamic>>[]).any((o) {
          if (truthy(o['event_staff']) || truthy(o['former'])) return false;
          final a = RegAccess({...o, 'is_org': false});
          return a.has('tasks_manage') || a.has('hours_approve');
        });
        Widget row(String icon, String title, String sub, String path) => PaRow(leading: PaIco(icon), title: title, sub: sub, onTap: () => context.push(path));
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(widget.title, style: PaType.h3),
          const SizedBox(height: 8),
          if (leads) ...[
            PaList(children: [row('team', 'Echipa mea', 'Taskurile echipei și orele de confirmat', '/app/echipa')]),
            const SizedBox(height: 8),
          ],
          PaList(children: [row('doc', 'Dosarul meu', 'Contracte, documente, ore, taskuri și cotizație', '/app/contracte')]),
        ]);
      });
}
