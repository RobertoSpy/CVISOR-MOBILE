import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/exports/files.dart';
import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'org_b_common.dart';
import '../../core/features.dart';

// The volunteer sheets of features/organization/volunteers/components: accept, reject, role,
// interview, end of activity (one or many), invite, CSV import and the activity record.

/// FEATURES.ENABLE_VOLUNTEER_CONTRACTS: built, not launched (NEXT_PUBLIC_FEATURE_VOLUNTEER_CONTRACTS is unset).
const orgBContractsLaunched = volunteerContractsEnabled;

/// volunteers/engagement.ts ENGAGEMENT_LABELS (the web app writes them in Romanian only).
const orgBEngagement = <String, (String, String, String)>{
  'very_active': ('Foarte activ', '🔥', 'Cel puțin 2 evenimente și 75% din ședințe'),
  'active': ('Activ', '✅', 'Cel puțin jumătate din ședințe'),
  'low': ('Puțin activ', '⚠', 'Ceva activitate, sub jumătate din ședințe'),
  'inactive': ('Inactiv', '💤', 'Nicio ședință și niciun eveniment'),
  'new': ('Nou', '🌱', 'A intrat de mai puțin de 30 de zile'),
};

/// engagementSummary: "2 din 4 ședințe · 1 eveniment, ultimele 30 de zile".
String orgBEngagementSummary(Map<String, dynamic> e) {
  final held = toInt(e['meetings_held']);
  final meetings = held > 0 ? '${toInt(e['meetings_attended'])} din $held ședințe' : 'nicio ședință ținută';
  final n = toInt(e['events']);
  final events = n == 1 ? '1 eveniment' : '$n evenimente';
  return '$meetings · $events, ultimele ${toInt(e['window_days'])} de zile';
}

/// MembershipExitCategory, in order, with getExitCategoryLabels' keys.
const orgBExitCategories = [
  ('graduated', 'graduated'), ('time_constraints', 'timeConstraints'), ('moved', 'moved'),
  ('mandate_ended', 'mandateEnded'), ('inactivity', 'inactivity'), ('other', 'other'),
];
String orgBExitLabel(Dict d, String? category) {
  final k = orgBExitCategories.where((c) => c.$1 == category).map((c) => c.$2).firstOrNull;
  return k == null ? '' : d.t('volunteerExit.$k');
}

const _defaultRole = 'Voluntar General';
const _customRole = 'custom';
/// They serve the whole organization, so they sit in no department.
const _wholeOrgRoles = {'Președinte', 'Vicepreședinte', 'Secretar General'};
const _noDepartment = 'none';
const _standardRoles = [_defaultRole, 'Președinte', 'Vicepreședinte', 'Secretar General', 'Coordonator Departament'];

String _foldRole(String v) => orgBFold(v).replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();

/// canonicalRole: a standard role written another way.
String _canonicalRole(String orgRole) {
  final f = _foldRole(orgRole);
  if (f == 'vice presedinte' || f == 'vp') return 'Vicepreședinte';
  if (f == 'secretar') return 'Secretar General';
  if (f == 'coordonator' || f == 'sef departament' || f == 'sef de departament') return 'Coordonator Departament';
  if (f == 'voluntar' || f == 'membru') return _defaultRole;
  return _standardRoles.where((r) => _foldRole(r) == f).firstOrNull ?? orgRole;
}

/// splitRole: the select value and the custom text of an existing role.
(String, String) _splitRole(String? orgRole) {
  final role = orgRole != null && orgRole.isNotEmpty ? _canonicalRole(orgRole) : '';
  if (role.isNotEmpty && !_standardRoles.contains(role)) return (_customRole, role);
  return (role.isEmpty ? _defaultRole : role, '');
}

String _effectiveRole(String role, String custom) => role == _customRole ? (custom.trim().isEmpty ? _defaultRole : custom.trim()) : role;
int? _departmentId(String v) => v == _noDepartment ? null : int.tryParse(v);

/// The display name of a membership (getDisplayName).
String orgBDisplayName(Map<String, dynamic> v) {
  final n = str(v['student_name']);
  if (n.isNotEmpty) return n;
  final full = '${str(v['first_name'])} ${str(v['last_name'])}'.trim();
  return full.isEmpty ? 'Student' : full;
}

/// `.st` with an optional leading icon.
class OrgBStatus extends StatelessWidget {
  const OrgBStatus(this.label, {super.key, this.tone = PaStTone.info, this.icon});
  final String label;
  final PaStTone tone;
  final String? icon;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PaStTone.info => (Pa.b50, Pa.b700),
      PaStTone.ok => (Pa.e100, Pa.e700),
      PaStTone.isNew => (Pa.b600, Colors.white),
      PaStTone.off => (Pa.b50, Pa.soft),
      PaStTone.warn => (Pa.a50, Pa.a700),
      PaStTone.bad => (Pa.dangerBg, Pa.danger),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[PaIcon(icon!, size: icon == 'doc' ? 14 : 13, color: fg, strokeWidth: icon == 'check' ? 2.6 : 1.8), SizedBox(width: icon == 'doc' ? 4 : 3)],
        Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, weight: FontWeight.w700, color: fg, height: 1.5))),
      ]),
    );
  }
}

// ── RoleDepartmentFields ───────────────────────────────────────────────────

class _RoleDepartment extends ConsumerWidget {
  const _RoleDepartment({required this.role, required this.custom, required this.department, required this.onRole, required this.onDepartment,
      this.roleLabel = 'Rol în organizație', this.customLabel = 'Numele rolului', this.customPh = 'Ex.: Trezorier, Director PR',
      this.departmentLabel = 'Departament', this.noDepartment = 'Fără departament'});
  final String role, department, roleLabel, customLabel, customPh, departmentLabel, noDepartment;
  final TextEditingController custom;
  final ValueChanged<String> onRole, onDepartment;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final departments = orgBDepartments(ref).where((x) => truthy(x['is_active']) || x['is_active'] == null).toList();
    final wholeOrg = _wholeOrgRoles.contains(role);
    final roles = [
      (_defaultRole, d.t('volunteerRoles.general'), false), ('Președinte', d.t('volunteerRoles.president'), false),
      ('Vicepreședinte', d.t('volunteerRoles.vicePresident'), false), ('Secretar General', d.isEn ? 'Secretary General' : 'Secretar General', false), ('Coordonator Departament', d.t('volunteerRoles.departmentCoordinator'), false),
      (_customRole, d.t('volunteerRoles.custom'), false),
    ];
    return orgBSheetBody([
      OrgBField(label: roleLabel, child: OrgBSelect(value: role, options: roles, title: roleLabel, onChanged: (v) {
        onRole(v);
        if (_wholeOrgRoles.contains(v) && department != _noDepartment) onDepartment(_noDepartment);
      })),
      if (role == _customRole) OrgBField(label: customLabel, child: OrgBInput(controller: custom, maxLength: 100, hint: customPh)),
      if (wholeOrg)
        Text(d.isEn ? 'The president, the vice-president and the secretary general serve the whole organization, so they are in no department.' : 'Președintele, vicepreședintele și secretarul general țin de toată organizația, deci nu țin de un departament.', style: PaType.hint)
      else
        OrgBField(label: departmentLabel, child: OrgBSelect(
          value: department, title: departmentLabel, onChanged: onDepartment,
          options: [
            role == 'Coordonator Departament' ? (_noDepartment, d.isEn ? 'Pick the department' : 'Alege departamentul', true) : (_noDepartment, noDepartment, false),
            for (final x in departments) ('${x['id']}', str(x['name']), false),
          ],
        )),
    ]);
  }
}

// ── Accept ─────────────────────────────────────────────────────────────────

Future<void> openAcceptVolunteer(BuildContext context, Map<String, dynamic> v, VoidCallback onDone) =>
    showPaSheet(context, title: 'Acceptă voluntarul', builder: (_) => _Accept(v: v, onDone: onDone));

class _Accept extends ConsumerStatefulWidget {
  const _Accept({required this.v, required this.onDone});
  final Map<String, dynamic> v;
  final VoidCallback onDone;
  @override
  ConsumerState<_Accept> createState() => _AcceptState();
}

class _AcceptState extends ConsumerState<_Accept> {
  String _role = _defaultRole;
  final _custom = TextEditingController();
  late String _dept = widget.v['department_id'] != null ? '${widget.v['department_id']}' : _noDepartment;
  bool _loading = false;

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    setState(() => _loading = true);
    try {
      await api.patch('/api/volunteers/${widget.v['student_id']}/accept', {'departmentId': _departmentId(_dept), 'orgRole': _effectiveRole(_role, _custom.text)});
      toast(d.t('acceptVolunteerModal.success'), success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(orgBError(e, d.t('acceptVolunteerModal.failed')), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => orgBSheetBody([
        orgBLead('', str(widget.v['student_name'], str(widget.v['first_name'])), ' intră în echipă cu rolul și departamentul de mai jos. Le poți schimba oricând.'),
        _RoleDepartment(role: _role, custom: _custom, department: _dept, onRole: (v) => setState(() => _role = v), onDepartment: (v) => setState(() => _dept = v)),
        orgBSheetActions(cancel: 'Renunță', onCancel: _loading ? null : () => Navigator.of(context).pop(),
            main: PaButton(_loading ? 'Se acceptă…' : 'Acceptă', kind: PaBtnKind.em, size: PaBtnSize.lg, block: true, onTap: _loading ? null : _go)),
      ]);
}

// ── Reject ─────────────────────────────────────────────────────────────────

Future<void> openRejectVolunteer(BuildContext context, Map<String, dynamic> v, VoidCallback onDone) =>
    showPaSheet(context, title: 'Respinge cererea', builder: (_) => _Reject(v: v, onDone: onDone));

class _Reject extends ConsumerStatefulWidget {
  const _Reject({required this.v, required this.onDone});
  final Map<String, dynamic> v;
  final VoidCallback onDone;
  @override
  ConsumerState<_Reject> createState() => _RejectState();
}

class _RejectState extends ConsumerState<_Reject> {
  final _reason = TextEditingController();
  bool _loading = false;

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    setState(() => _loading = true);
    try {
      await api.patch('/api/volunteers/${widget.v['student_id']}/reject', {'reason': _reason.text});
      toast(d.t('rejectVolunteerModal.success'), success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(orgBError(e, 'Eroare'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => orgBSheetBody([
        orgBLead('', str(widget.v['student_name'], str(widget.v['first_name'])), ' primește un email că nu a fost acceptat. Motivul e opțional și apare în email.'),
        OrgBField(label: 'Motivul (opțional)', child: OrgBInput(controller: _reason, minLines: 3, maxLength: 500,
            hint: 'Ex.: Am ocupat locurile de la Logistică. Te așteptăm la recrutarea de primăvară.')),
        orgBSheetActions(cancel: 'Renunță', onCancel: _loading ? null : () => Navigator.of(context).pop(),
            main: PaButton(_loading ? 'Se trimite…' : 'Respinge cererea', kind: PaBtnKind.red, size: PaBtnSize.lg, block: true, onTap: _loading ? null : _go)),
      ]);
}

// ── Role and department ────────────────────────────────────────────────────

Future<void> openEditVolunteerRole(BuildContext context, Map<String, dynamic> v, VoidCallback onDone) =>
    showPaSheet(context, title: 'Rol și departament', builder: (_) => _EditRole(v: v, onDone: onDone));

class _EditRole extends ConsumerStatefulWidget {
  const _EditRole({required this.v, required this.onDone});
  final Map<String, dynamic> v;
  final VoidCallback onDone;
  @override
  ConsumerState<_EditRole> createState() => _EditRoleState();
}

class _EditRoleState extends ConsumerState<_EditRole> {
  late final (String, String) _initial = _splitRole(widget.v['org_role']?.toString());
  late String _role = _initial.$1;
  late final _custom = TextEditingController(text: _initial.$2);
  late String _dept = widget.v['department_id'] != null ? '${widget.v['department_id']}' : _noDepartment;
  bool _loading = false;

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    setState(() => _loading = true);
    try {
      await api.patch('/api/volunteers/${widget.v['student_id']}/role', {'orgRole': _effectiveRole(_role, _custom.text), 'departmentId': _departmentId(_dept)});
      toast(d.t('editVolunteerRoleModal.success'), success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(orgBError(e, d.t('editVolunteerRoleModal.failed')), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => orgBSheetBody([
        orgBLead('Pentru ', str(widget.v['student_name'], str(widget.v['first_name'])), '. Rolurile de conducere apar automat pe profilul public, la Echipă.'),
        _RoleDepartment(role: _role, custom: _custom, department: _dept, onRole: (v) => setState(() => _role = v), onDepartment: (v) => setState(() => _dept = v)),
        orgBSheetActions(cancel: 'Renunță', onCancel: _loading ? null : () => Navigator.of(context).pop(),
            main: PaButton(_loading ? 'Se salvează…' : 'Salvează', size: PaBtnSize.lg, block: true, onTap: _loading ? null : _go)),
      ]);
}

// ── Interview ──────────────────────────────────────────────────────────────

Future<void> openScheduleInterview(BuildContext context, Map<String, dynamic> v, VoidCallback onDone) =>
    showPaSheet(context, title: 'Programează interviul', builder: (_) => _Interview(v: v, onDone: onDone));

const _places = ['Google Meet', 'Zoom', 'Sediul asociației', 'Apel telefonic'];
String _pad(int n) => n.toString().padLeft(2, '0');
String _stamp(DateTime d) => '${d.year}-${_pad(d.month)}-${_pad(d.day)}T${_pad(d.hour)}:${_pad(d.minute)}';

class _Interview extends ConsumerStatefulWidget {
  const _Interview({required this.v, required this.onDone});
  final Map<String, dynamic> v;
  final VoidCallback onDone;
  @override
  ConsumerState<_Interview> createState() => _InterviewState();
}

class _InterviewState extends ConsumerState<_Interview> {
  late DateTime _when = () { final n = DateTime.now().add(const Duration(days: 1)); return DateTime(n.year, n.month, n.day, 10); }();
  final _location = TextEditingController(text: 'Google Meet');
  final _notes = TextEditingController();
  bool _loading = false;

  Future<void> _pick() async {
    final d = ref.read(dictProvider);
    final today = DateTime.now();
    final day = await showPaSheet<String>(context, title: 'Data și ora', builder: (_) => OrgBCalendar(value: _stamp(_when).substring(0, 10), min: _stamp(today).substring(0, 10), en: d.isEn));
    if (day == null || day.isEmpty || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when),
        builder: (c, child) => MediaQuery(data: MediaQuery.of(c).copyWith(alwaysUse24HourFormat: true), child: child!));
    final p = DateTime.parse(day);
    setState(() => _when = DateTime(p.year, p.month, p.day, t?.hour ?? _when.hour, t?.minute ?? _when.minute));
  }

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    if (_location.text.trim().isEmpty) return;
    setState(() => _loading = true);
    try {
      await api.patch('/api/volunteers/${widget.v['student_id']}/interview', {'scheduledAt': _stamp(_when), 'location': _location.text.trim(), 'notes': _notes.text});
      toast(d.t('scheduleVolunteerInterview.success'), success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(orgBError(e, d.t('scheduleVolunteerInterview.failed')), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final name = str(widget.v['student_name'], str(widget.v['first_name'], 'Studentul'));
    final dept = str(widget.v['department_name']);
    return orgBSheetBody([
      orgBLead('', name, ' primește data, locul și mesajul pe email și în aplicație.${dept.isNotEmpty ? ' Departament: $dept.' : ''}'),
      OrgBField(label: 'Data și ora', child: OrgBPicker(label: orgBDate(_when, 'd MMM y, HH:mm', d.locale), icon: 'calendar', onTap: _pick)),
      OrgBField(label: 'Locul sau linkul', child: OrgBInput(controller: _location, maxLength: 255, onChanged: (_) => setState(() {}))),
      Transform.translate(offset: const Offset(0, -4), child: orgBChips(gap: 6, [
        for (final p in _places) OrgBPick(p, on: _location.text == p, onTap: () => setState(() => _location.text = p)),
      ])),
      OrgBField(label: 'Mesaj (opțional)', child: OrgBInput(controller: _notes, minLines: 3, maxLength: 1000, hint: 'Ce să aducă, cu cine vorbește')),
      const PaNote('La interviu îi scanezi QR-ul din Prezență și apare „A venit la interviu”. În CV intră doar dacă îl acceptați.'),
      orgBSheetActions(cancel: 'Renunță', onCancel: _loading ? null : () => Navigator.of(context).pop(),
          main: PaButton(_loading ? 'Se programează…' : 'Programează interviul', size: PaBtnSize.lg, block: true,
              onTap: _loading || _location.text.trim().isEmpty ? null : _go)),
    ]);
  }
}

// ── End of activity (one or many) ──────────────────────────────────────────

Future<void> openBulkOffboard(BuildContext context, List<int> ids, VoidCallback onDone) {
  final d = ProviderScope.containerOf(context).read(dictProvider);
  return showPaSheet(context, title: d.t('bulkOffboardModal.reasonTitle'), builder: (_) => _Offboard(ids: ids, onDone: onDone));
}

class _Offboard extends ConsumerStatefulWidget {
  const _Offboard({required this.ids, required this.onDone});
  final List<int> ids;
  final VoidCallback onDone;
  @override
  ConsumerState<_Offboard> createState() => _OffboardState();
}

class _OffboardState extends ConsumerState<_Offboard> {
  String _category = 'graduated';
  final _note = TextEditingController();
  bool _loading = false;

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    if (widget.ids.isEmpty) return;
    setState(() => _loading = true);
    try {
      await api.patch('/api/volunteers/bulk-offboard', {
        'studentIds': widget.ids, 'exitCategory': _category,
        if (_note.text.trim().isNotEmpty) 'exitReason': _note.text.trim(),
      });
      toast(d.t('bulkOffboardModal.success'), success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(orgBError(e, d.t('bulkOffboardModal.failed')), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'bulkOffboardModal';
    final count = widget.ids.length;
    return orgBSheetBody([
      Text(d.t('$c.confirmDescription', {'count': count}), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      OrgBField(label: d.t('$c.reason'), child: orgBChips([
        for (final (v, k) in orgBExitCategories) PaChip(d.t('volunteerExit.$k'), selected: _category == v, onTap: () => setState(() => _category = v)),
      ])),
      ValueListenableBuilder(valueListenable: _note, builder: (_, _, _) => OrgBField(
        label: d.t('$c.detailsLabel'), hint: '${_note.text.length}/500', hintRight: true,
        child: OrgBInput(controller: _note, minLines: 3, maxLength: 500, hint: d.t('$c.visibleHint')),
      )),
      orgBSheetActions(cancel: d.t('common.cancel'), onCancel: _loading ? null : () => Navigator.of(context).pop(),
          main: PaButton(_loading ? d.t('$c.processing') : count == 1 ? d.t('$c.submitOne') : d.t('$c.submit', {'count': count}),
              kind: PaBtnKind.red, size: PaBtnSize.lg, block: true, onTap: _loading || count == 0 ? null : _go)),
    ]);
  }
}

// ── Invite one (manual add) ────────────────────────────────────────────────

Future<void> openManualAdd(BuildContext context, VoidCallback onDone) {
  final d = ProviderScope.containerOf(context).read(dictProvider);
  return showPaSheet(context, title: d.t('manualAddVolunteerModal.title'), builder: (_) => _ManualAdd(onDone: onDone));
}

class _ManualAdd extends ConsumerStatefulWidget {
  const _ManualAdd({required this.onDone});
  final VoidCallback onDone;
  @override
  ConsumerState<_ManualAdd> createState() => _ManualAddState();
}

class _ManualAddState extends ConsumerState<_ManualAdd> {
  final _email = TextEditingController();
  final _custom = TextEditingController();
  String _dept = _noDepartment, _role = _defaultRole, _joined = '';
  bool _loading = false;

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    const c = 'manualAddVolunteerModal';
    if (_email.text.trim().isEmpty) { toast(d.t('$c.emailRequired'), error: true); return; }
    setState(() => _loading = true);
    try {
      await api.post('/api/volunteers/manual-add', {
        'email': _email.text.trim(), 'departmentId': _departmentId(_dept), 'joinedAt': _joined.isEmpty ? null : _joined, 'orgRole': _effectiveRole(_role, _custom.text),
      });
      toast(d.t('$c.invitationSent'), success: true);
      widget.onDone();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(orgBError(e, d.t('$c.failed')), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'manualAddVolunteerModal';
    return orgBSheetBody([
      Text(d.t('$c.description'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      OrgBField(label: d.t('$c.studentEmail'), child: OrgBInput(controller: _email, maxLength: 255, keyboard: TextInputType.emailAddress, hint: 'nume@student.uaic.ro', onChanged: (_) => setState(() {}))),
      _RoleDepartment(role: _role, custom: _custom, department: _dept, onRole: (v) => setState(() => _role = v), onDepartment: (v) => setState(() => _dept = v),
          roleLabel: d.t('$c.roleLabel'), customLabel: d.t('$c.customRoleLabel'), customPh: 'Ex.: Director PR, Secretar general',
          departmentLabel: d.t('$c.departmentLabel'), noDepartment: d.t('$c.noDepartment')),
      OrgBField(label: d.t('$c.joinedDateLabel'), hint: d.t('$c.dateHint'),
          child: OrgBDateField(value: _joined, title: d.t('$c.joinedDateLabel'), onChanged: (v) => setState(() => _joined = v))),
      orgBSheetActions(cancel: d.t('common.cancel'), onCancel: _loading ? null : () => Navigator.of(context).pop(),
          main: PaButton(_loading ? d.t('$c.adding') : d.t('$c.submit'), size: PaBtnSize.lg, block: true, onTap: _loading || _email.text.trim().isEmpty ? null : _go)),
    ]);
  }
}

// ── CSV import ─────────────────────────────────────────────────────────────

Future<void> openBulkImport(BuildContext context, VoidCallback onDone) {
  final d = ProviderScope.containerOf(context).read(dictProvider);
  return showPaSheet(context, title: d.t('bulkImportVolunteersModal.title'), builder: (_) => _BulkImport(onDone: onDone));
}

const _sample = 'student1@exemplu.ro, Voluntar General, IT, 2024-01-15\nstudent2@exemplu.ro, Vicepreședinte, PR, 2023-11-20\nstudent3@exemplu.ro, Voluntar General, , 2024-02-01';
const _sampleCsv = 'email,rol,departament,data_inrolarii\nstudent1@exemplu.ro,Voluntar General,IT,2024-01-15\nstudent2@exemplu.ro,Coordonator Departament,Marketing,2023-10-01\nstudent3@exemplu.ro,Președinte,,2023-09-01\n';

/// parseBulkImportText.
List<Map<String, String>> _parseRows(String text) {
  final lines = text.split(RegExp(r'\r?\n')).map((l) => l.trim()).where((l) => l.isNotEmpty).toList();
  final rows = <Map<String, String>>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    if (i == 0 && line.toLowerCase().contains('email')) continue;
    final parts = line.contains(';') ? line.split(';') : line.contains('\t') ? line.split('\t') : line.split(',');
    final email = parts.isNotEmpty ? parts[0].trim() : '';
    if (email.isEmpty || !email.contains('@')) continue;
    String? at(int n) => parts.length > n && parts[n].trim().isNotEmpty ? parts[n].trim() : null;
    rows.add({'email': email, if (at(1) != null) 'orgRole': at(1)!, if (at(2) != null) 'departmentName': at(2)!, if (at(3) != null) 'joinedAt': at(3)!});
  }
  return rows;
}

class _BulkImport extends ConsumerStatefulWidget {
  const _BulkImport({required this.onDone});
  final VoidCallback onDone;
  @override
  ConsumerState<_BulkImport> createState() => _BulkImportState();
}

class _BulkImportState extends ConsumerState<_BulkImport> {
  final _text = TextEditingController();
  String _file = '';
  bool _importing = false;
  Map<String, dynamic>? _result;
  int get _lines => _text.text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).length;

  Future<void> _pickFile() async {
    final f = await pickFile(extensions: ['csv', 'txt']);
    if (f == null) return;
    final text = utf8.decode(f.bytes, allowMalformed: true);
    if (text.isNotEmpty) setState(() { _text.text = text; _file = f.name; });
  }

  Future<void> _go() async {
    final d = ref.read(dictProvider);
    const c = 'bulkImportVolunteersModal';
    if (_lines == 0) { toast(d.t('$c.inputRequired'), error: true); return; }
    final rows = _parseRows(_text.text);
    if (rows.isEmpty) { toast(d.t('$c.noValidEmails'), error: true); return; }
    setState(() => _importing = true);
    try {
      final res = asMap(await api.post('/api/volunteers/bulk-import', {'volunteers': rows}));
      setState(() => _result = res);
      widget.onDone();
      if (toInt(res['invitedCount']) > 0) toast(d.t('$c.importSuccess', {'count': toInt(res['invitedCount'])}), success: true);
    } catch (e) {
      toast(orgBError(e, d.t('$c.bulkImportFailed')), error: true);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const c = 'bulkImportVolunteersModal';
    final r = _result;
    final ok = toInt(r?['invitedCount']) > 0;
    final errors = asList(r?['errors']);
    return orgBSheetBody([
      Text(d.t('$c.description'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      PaPressable(
        onTap: _pickFile, scale: .99, semanticLabel: d.t('$c.uploadLabel'),
        child: OrgBDashed(color: Pa.b300, child: Container(
          width: double.infinity, padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(color: const Color(0xFFFBFDFF), borderRadius: BorderRadius.circular(16)),
          child: Column(children: [
            const PaIco('download'),
            const SizedBox(height: 6),
            Text(_file.isNotEmpty ? _file : d.t('$c.uploadLabel'), textAlign: TextAlign.center, style: PaType.title.copyWith(color: Pa.ink)),
            const SizedBox(height: 6),
            Text(d.t('$c.structureTitle'), textAlign: TextAlign.center, style: PaType.hint),
          ]),
        )),
      ),
      Align(alignment: Alignment.centerLeft, child: PaLinkButton(d.t('$c.downloadSample'), onTap: () async {
        await saveExport(Uint8List.fromList(utf8.encode('\uFEFF$_sampleCsv')), 'volunteers_template.csv', 'text/csv');
      })),
      OrgBField(
        label: d.t('$c.pasteLabel'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OrgBInput(controller: _text, minLines: 5, hint: _sample, mono: true, onChanged: (_) => setState(() => _file = '')),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(d.t('$c.rolesHint'), style: PaType.hint)),
            if (_lines > 0) ...[const SizedBox(width: 10), Text('$_lines ${d.t('$c.linesDetected')}', style: PaType.num(PaType.hint.copyWith(fontWeight: FontWeight.w700)))],
          ]),
        ]),
      ),
      if (r != null) PaRise(child: Container(
        width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: ok ? Pa.e50 : Pa.a50, borderRadius: BorderRadius.circular(14)),
        child: DefaultTextStyle(
          style: PaType.text(13, color: ok ? Pa.e800 : Pa.a700, height: 1.45),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.t('$c.importSummary'), style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
            Text(d.t('$c.summary', {'invited': toInt(r['invitedCount'])})),
            if (errors.isNotEmpty) ...[
              const SizedBox(height: 8),
              ConstrainedBox(constraints: const BoxConstraints(maxHeight: 128), child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final e in errors) Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Text.rich(TextSpan(style: const TextStyle(color: Pa.danger), children: [
                    const TextSpan(text: '•  '),
                    TextSpan(text: str(e['email']), style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
                    TextSpan(text: ': ${str(e['reason'])}'),
                  ])),
                ),
              ]))),
            ],
          ]),
        ),
      )),
      orgBSheetActions(cancel: d.t('common.close'), onCancel: _importing ? null : () => Navigator.of(context).pop(),
          main: PaButton(_importing ? d.t('$c.importing') : d.t('$c.submit'), size: PaBtnSize.lg, block: true, onTap: _importing || _text.text.trim().isEmpty ? null : _go)),
    ]);
  }
}

// ── Activity record ────────────────────────────────────────────────────────

Future<void> openVolunteerActivity(BuildContext context, Map<String, dynamic> v) =>
    showPaSheet(context, title: 'Activitatea lui ${orgBDisplayName(v)}', builder: (_) => _Activity(v: v));

const _roleLabels = {'participant': 'Participant', 'volunteer': 'Voluntar', 'project_manager': 'Coordonator (PM)'};
const _statusLabels = {'pending': 'În așteptare', 'interview': 'Interviu', 'accepted': 'Acceptat', 'rejected': 'Respins', 'withdrawn': 'Retras'};

class _Activity extends ConsumerStatefulWidget {
  const _Activity({required this.v});
  final Map<String, dynamic> v;
  @override
  ConsumerState<_Activity> createState() => _ActivityState();
}

class _ActivityState extends ConsumerState<_Activity> {
  Map<String, dynamic>? _record;
  bool _error = false;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final r = asMap(await api.get('/api/volunteers/${widget.v['student_id']}/activity'));
      if (mounted) setState(() => _record = r);
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _open(String href) {
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    router.push(href);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final r = _record;
    String day(dynamic v) => v == null || '$v'.isEmpty ? '—' : orgBDate('$v'.substring(0, '$v'.length >= 10 ? 10 : '$v'.length), 'd MMM y', d.locale);
    final summary = asMap(r?['summary']);
    final engagement = r?['engagement'] is Map ? asMap(r!['engagement']) : null;
    final level = engagement == null ? null : orgBEngagement[str(engagement['level'])];
    final roles = asList(r?['role_history']);
    final meetings = asList(r?['meetings']);
    final events = asList(r?['events']);
    Widget lbl(String s) => Text(s, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink));
    Widget kpi(String value, String label, {Color color = Pa.b700}) => Expanded(child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(14)),
          child: Column(children: [
            Text(value, style: PaType.num(PaType.disp(22, height: 1, color: color, tracking: 0))),
            const SizedBox(height: 3),
            Text(label, textAlign: TextAlign.center, style: PaType.text(11.5, color: Pa.muted)),
          ]),
        ));
    final tone = switch (str(engagement?['level'])) {
      'very_active' => (Pa.e50, Pa.e800), 'active' => (Pa.b50, Pa.b800), 'low' => (Pa.a50, Pa.a700),
      'inactive' => (Pa.dangerBg, Pa.danger), _ => (Pa.b50, Pa.soft),
    };
    return orgBSheetBody([
      Text('La ședințele și evenimentele organizației voastre. Fișa e privată: o vedeți doar voi.', style: PaType.sub.copyWith(fontSize: 14)),
      if (_error) Container(
        padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
        child: orgBStack(cross: CrossAxisAlignment.start, [
          Text(d.t('common.loadFailed'), style: PaType.title.copyWith(color: Pa.ink)),
          PaButton(d.t('orgApp.publicProfile.retry'), kind: PaBtnKind.white, size: PaBtnSize.sm, onTap: _load),
        ]),
      ),
      if (r == null && !_error) const PaSkeleton(height: 180),
      if (r != null) ...[
        if (engagement != null && level != null) Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(color: tone.$1, borderRadius: BorderRadius.circular(16)),
          child: Row(children: [
            Text(level.$2, style: const TextStyle(fontSize: 24)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(level.$1, style: PaType.text(15, weight: FontWeight.w700, color: tone.$2)),
              Text('${orgBEngagementSummary(engagement)} · ${level.$3}', style: PaType.text(12.5, color: tone.$2.withValues(alpha: .85))),
            ])),
          ]),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          kpi(summary['meeting_rate'] == null ? '—' : '${summary['meeting_rate']}%', 'la ședințe (${toInt(summary['meetings_attended'])} din ${toInt(summary['meetings_held'])})'),
          const SizedBox(width: 8),
          kpi('${toInt(summary['events_confirmed'])}', 'prezențe confirmate (din ${toInt(summary['events_accepted'])})', color: Pa.e700),
          const SizedBox(width: 8),
          kpi('${roles.length}', roles.length == 1 ? 'rol în organizație' : 'roluri în organizație'),
        ]),
        Container(
          padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
          child: orgBStack(cross: CrossAxisAlignment.start, [
            lbl('Contract de voluntariat'),
            Text.rich(TextSpan(style: PaType.sub, children: [
              const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: EdgeInsets.only(right: 6), child: OrgBStatus('În curând', tone: PaStTone.warn))),
              const TextSpan(text: 'Contractele, registrul și certificatele sunt în curs de lansare. Puteți completa de pe acum datele legale ale organizației.'),
            ])),
          ]),
        ),
        if (roles.isNotEmpty) orgBStack([
          lbl('Roluri'),
          OrgBList(flat: true, children: [
            for (final x in roles) Container(
              constraints: const BoxConstraints(minHeight: 52), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(str(x['org_role']).isEmpty ? 'Voluntar' : str(x['org_role']), style: PaType.title.copyWith(color: x['ended_on'] != null ? Pa.soft : Pa.ink)),
                  if (str(x['department_name']).isNotEmpty) Text(str(x['department_name']), style: PaType.sub),
                ])),
                const SizedBox(width: 12),
                Text('${day(x['started_on'])} – ${x['ended_on'] != null ? day(x['ended_on']) : 'prezent'}', style: PaType.hint),
              ]),
            ),
          ]),
        ]),
        orgBStack([
          lbl('Ședințe'),
          if (meetings.isEmpty) Text('Nicio ședință ținută de când e voluntar.', style: PaType.sub)
          else OrgBList(flat: true, maxHeight: 240, children: [
            for (final m in meetings) OrgBRow(
              minHeight: 52, chevron: false, title: str(m['title']), onTap: () => _open('/organization/opportunities/${m['id']}'),
              tail: Row(mainAxisSize: MainAxisSize.min, children: [
                Text(day(m['meeting_day']), style: PaType.hint),
                const SizedBox(width: 12),
                OrgBStatus(truthy(m['attended']) ? 'Prezent' : 'Absent', tone: truthy(m['attended']) ? PaStTone.ok : PaStTone.off),
              ]),
            ),
          ]),
        ]),
        orgBStack([
          lbl('Evenimente și recrutări'),
          if (events.isEmpty) Text('Nu a aplicat încă la evenimentele organizației.', style: PaType.sub)
          else OrgBList(flat: true, maxHeight: 320, children: [
            for (final e in events) Builder(builder: (_) {
              final rec = e['type'] == 'recrutare';
              return Material(color: Colors.transparent, child: InkWell(
                onTap: () => _open('/organization/opportunities/${e['id']}'), hoverColor: Pa.b50, highlightColor: Pa.b50, splashColor: Colors.transparent,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Expanded(child: Text(str(e['title']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink, height: 1.3))),
                      const SizedBox(width: 10),
                      Text(day(e['event_day']), style: PaType.hint),
                    ]),
                    const SizedBox(height: 6),
                    orgBChips(gap: 5, [
                      OrgBStatus(rec ? 'Recrutare' : _roleLabels[str(e['role'])] ?? 'Participant'),
                      OrgBStatus(_statusLabels[str(e['status'])] ?? str(e['status']), tone: PaStTone.off),
                      if (rec && e['interview_attended_at'] != null) const OrgBStatus('Prezent la interviu', tone: PaStTone.ok, icon: 'check'),
                      if (!rec && e['status'] == 'accepted')
                        truthy(e['confirmed']) ? const OrgBStatus('Prezență confirmată', tone: PaStTone.ok, icon: 'check') : const OrgBStatus('Prezență neconfirmată', tone: PaStTone.warn),
                    ]),
                  ]),
                ),
              ));
            }),
          ]),
        ]),
      ],
      PaButton('Închide', kind: PaBtnKind.soft, size: PaBtnSize.lg, block: true, onTap: () => Navigator.of(context).pop()),
    ]);
  }
}
