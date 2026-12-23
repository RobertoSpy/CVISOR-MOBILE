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
import 'registry_availability.dart';
import '../../core/ui/motion.dart';
import '../../core/format.dart';

// The volunteer sheets of features/organization/volunteers/components: accept, reject, role,
// interview, end of activity (one or many), invite, CSV import and the activity record.

/// volunteers/engagement.ts ENGAGEMENT_LABELS (the web app writes them in Romanian only).
/// A volunteer's activity level this semester, in confirmed hours or the organization's points, against its thresholds.
const orgBEngagement = <String, (String, String, String)>{
  'very_active': ('Foarte activ', '🔥', 'Peste pragul „Foarte activ” setat de organizație'),
  'active': ('Activ', '✅', 'Peste pragul „Activ” setat de organizație'),
  'low': ('Minim implicat', '⚠', 'A atins minimul, e sub „Activ”'),
  'inactive': ('Inactiv', '💤', 'Sub minimul setat de organizație, în semestrul acesta'),
  'new': ('Abia a intrat', '🌱', 'A intrat de mai puțin de 30 de zile'),
};

/// engagementSummary: "12 h în semestrul acesta · încă 3 h până la Activ".
String orgBEngagementSummary(Map<String, dynamic> e) {
  String amount(Object? v) {
    final n = v is num ? v : num.tryParse('$v') ?? 0;
    final t = n == n.roundToDouble() ? '${n.round()}' : '$n';
    return e['measure'] == 'points' ? '$t ${n == 1 ? 'punct' : 'puncte'}' : '$t h';
  }
  final total = '${amount(e['total'])} în semestrul acesta';
  final next = asMap(e['next']);
  return next.isNotEmpty ? '$total · încă ${amount(next['missing'])} până la ${orgBEngagement[next['level']]?.$1 ?? ''}' : total;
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
      ExpandableSection(open: role == _customRole, child: OrgBField(label: customLabel, child: OrgBInput(controller: custom, maxLength: 100, hint: customPh))),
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
  late DateTime _when = () { final n = bucharest(DateTime.now()).add(const Duration(days: 1)); return DateTime(n.year, n.month, n.day, 10); }();
  final _location = TextEditingController(text: 'Google Meet');
  final _notes = TextEditingController();
  bool _loading = false;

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
    final name = str(widget.v['student_name'], str(widget.v['first_name'], 'Studentul'));
    final dept = str(widget.v['department_name']);
    // The hour is Romania's, as the server reads it, whatever the phone's own zone says.
    final past = _when.isBefore(bucharest(DateTime.now()));
    return orgBSheetBody([
      orgBLead('', name, ' primește data, locul și mesajul pe email și în aplicație.${dept.isNotEmpty ? ' Departament: $dept.' : ''}'),
      // The day from the calendar, the hour from the round clock: both open in a sheet and fit on a phone.
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(child: OrgBField(label: 'Data', child: OrgBDateField(value: _stamp(_when).substring(0, 10), title: 'Data interviului', min: bucharestDay(), required: true,
            onChanged: (v) { final p = DateTime.tryParse(v); if (p != null) setState(() => _when = DateTime(p.year, p.month, p.day, _when.hour, _when.minute)); }))),
        const SizedBox(width: 10),
        Expanded(child: OrgBField(label: 'Ora', child: OrgBTimeField(value: _stamp(_when).substring(11, 16), title: 'Ora interviului', required: true,
            onChanged: (v) { final hm = v.split(':'); if (hm.length == 2) setState(() => _when = DateTime(_when.year, _when.month, _when.day, int.parse(hm[0]), int.parse(hm[1]))); }))),
      ]),
      if (past) const PaNote('Alege o oră care nu a trecut.', tone: PaNoteTone.amber),
      OrgBField(label: 'Locul sau linkul', child: OrgBInput(controller: _location, maxLength: 255, onChanged: (_) => setState(() {}), onSubmitted: () { if (!_loading && _location.text.trim().isNotEmpty) _go(); })),
      Transform.translate(offset: const Offset(0, -4), child: orgBChips(gap: 6, [
        for (final p in _places) OrgBPick(p, on: _location.text == p, onTap: () => setState(() => _location.text = p)),
      ])),
      OrgBField(label: 'Mesaj (opțional)', child: OrgBInput(controller: _notes, minLines: 3, maxLength: 1000, hint: 'Ce să aducă, cu cine vorbește')),
      const PaNote('La interviu îi scanezi QR-ul din Prezență și apare „A venit la interviu”. În CV intră doar dacă îl acceptați.'),
      orgBSheetActions(cancel: 'Renunță', onCancel: _loading ? null : () => Navigator.of(context).pop(),
          main: PaButton(_loading ? 'Se programează…' : 'Programează interviul', size: PaBtnSize.lg, block: true,
              onTap: _loading || past || _location.text.trim().isEmpty ? null : _go)),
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
      Text(count == 1 ? d.t('$c.confirmOne') : d.t('$c.confirmDescription', {'count': count}), style: PaType.text(14, color: Pa.muted, height: 1.5)),
      OrgBField(label: d.t('$c.reason'), child: SlidingGroup(
        index: orgBExitCategories.indexWhere((e) => e.$1 == _category),
        count: orgBExitCategories.length,
        indicator: BoxDecoration(gradient: Pa.chipGradient, borderRadius: BorderRadius.circular(999)),
        tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
        builder: (_, tab) => orgBChips([
          for (var i = 0; i < orgBExitCategories.length; i++)
            tab(i, Semantics(
              selected: _category == orgBExitCategories[i].$1,
              child: PaPressable(
                onTap: () => setState(() => _category = orgBExitCategories[i].$1),
                scale: 0.96,
                semanticLabel: d.t('volunteerExit.${orgBExitCategories[i].$2}'),
                child: Container(
                  height: 40, padding: const EdgeInsets.symmetric(horizontal: 16), alignment: Alignment.center,
                  child: Text(d.t('volunteerExit.${orgBExitCategories[i].$2}'), style: PaType.text(14, weight: FontWeight.w600, color: _category == orgBExitCategories[i].$1 ? Colors.white : Pa.b800, height: 1)),
                ),
              ),
            )),
        ]),
      )),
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
      OrgBField(label: d.t('$c.studentEmail'), child: OrgBInput(controller: _email, maxLength: 255, keyboard: TextInputType.emailAddress, hint: 'nume@student.uaic.ro', onChanged: (_) => setState(() {}), onSubmitted: () { if (!_loading && _email.text.trim().isNotEmpty) _go(); })),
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

const _sample = 'email, nume, rol, departament, data\nstudent1@exemplu.ro, Andrei Popescu, Voluntar General, IT, 2024-01-15\nstudent2@exemplu.ro, Ioana Rusu, Vicepreședinte, , 2023-11-20';
const _sampleCsv = 'email,nume,rol,departament,data_inrolarii\nstudent1@exemplu.ro,Andrei Popescu,Voluntar General,IT,2024-01-15\nstudent2@exemplu.ro,Ioana Rusu,Coordonator Departament,Marketing,2023-10-01\nstudent3@exemplu.ro,Mihai Lungu,Președinte,,2023-09-01\n';

/// A row of the import, with the line of the file it came from (to name it in an error).
class _ImportLine {
  _ImportLine(this.line, this.row);
  final int line;
  Map<String, String> row;
}

/// Something wrong on one line: the whole import waits until it is fixed (utils.ts `BulkImportProblem`).
class _ImportProblem {
  const _ImportProblem(this.line, this.kind, this.value, [this.column, this.max]);
  final int line;
  final String kind, value;
  final String? column;
  final int? max;
}

/// The same limits the server applies to an import row.
const _limits = {'email': 255, 'fullName': 120, 'orgRole': 100, 'departmentName': 150, 'joinedAt': 30};

/// Without a header the columns are the original four, in this order.
const _defaultColumns = <String?>['email', 'orgRole', 'departmentName', 'joinedAt'];

/// Which field a header cell names ("Nume complet", "E-mail", "Rol", "Departament", "Data înrolării"…).
String? _headerColumn(String cell) {
  final h = orgBFold(cell).toLowerCase().replaceAll(RegExp('[^a-z]+'), ' ').trim();
  if (h.isEmpty) return null;
  if (RegExp(r'\be ?mail\b').hasMatch(h)) return 'email';
  if (RegExp(r'\b(nume|name|prenume)\b').hasMatch(h)) return 'fullName';
  if (RegExp(r'\b(rol|role|functie|functia)\b').hasMatch(h)) return 'orgRole';
  if (RegExp(r'\b(departament|department|dept)').hasMatch(h)) return 'departmentName';
  if (RegExp(r'\b(data|date|inrol|joined|inceput|start)').hasMatch(h)) return 'joinedAt';
  return null;
}

List<String> _splitLine(String line) => line.contains(';') ? line.split(';') : line.contains('\t') ? line.split('\t') : line.split(',');
const _maxRows = 500;
final _emailRe = RegExp(r'^[^\s@]+@[^\s@.]+(\.[^\s@.]+)+$');

/// readBulkImport: every row with its line, and every line that cannot be imported as it is.
({List<_ImportLine> rows, List<_ImportProblem> problems}) _readImport(String text) {
  final rows = <_ImportLine>[];
  final problems = <_ImportProblem>[];
  var first = true;
  var columns = _defaultColumns;
  final lines = text.split(RegExp(r'\r?\n'));
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    if (line.isEmpty) continue;
    final isHeader = first && line.toLowerCase().contains('mail') && !_emailRe.hasMatch(_splitLine(line).first.trim());
    first = false;
    if (isHeader) {
      final named = _splitLine(line).map(_headerColumn).toList();
      // Only a header with a name column reorders: any other file reads as before (email, rol, departament, data).
      if (named.contains('email') && named.contains('fullName')) {
        columns = [for (var j = 0; j < named.length; j++) named[j] != null && named.indexOf(named[j]) == j ? named[j] : null];
      }
      continue;
    }
    final parts = _splitLine(line);
    String? cell(String column) {
      final at = columns.indexOf(column);
      return at >= 0 && parts.length > at && parts[at].trim().isNotEmpty ? parts[at].trim() : null;
    }
    final row = {'email': cell('email') ?? '', for (final k in ['orgRole', 'departmentName', 'joinedAt', 'fullName']) if (cell(k) != null) k: cell(k)!};
    if (!_emailRe.hasMatch(row['email']!)) {
      problems.add(_ImportProblem(i + 1, 'email', row['email']!.isEmpty ? line : row['email']!));
      continue;
    }
    for (final e in _limits.entries) {
      final v = row[e.key];
      if (v != null && v.length > e.value) problems.add(_ImportProblem(i + 1, 'tooLong', v, e.key, e.value));
    }
    rows.add(_ImportLine(i + 1, row));
  }
  return (rows: rows, problems: problems);
}

/// Compared without case or diacritics, as the server matches department names.
String _fold(String v) => orgBFold(v).toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();
const _leaders = {'presedinte', 'presedinta', 'vicepresedinte', 'vicepresedinta', 'vice presedinte', 'vice presedinta', 'vp',
  'secretar general', 'secretara generala', 'secretar', 'secretara'};
bool _leads(String? role) => _leaders.contains(_fold(role ?? ''));

/// Edit distance, to suggest the department a typo most likely meant ("Logisitca" → "Logistică").
int _distance(String a, String b) {
  final row = List<int>.generate(b.length + 1, (j) => j);
  for (var i = 1; i <= a.length; i++) {
    var prev = row[0];
    row[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cur = row[j];
      row[j] = [row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] == b[j - 1] ? 0 : 1)].reduce((x, y) => x < y ? x : y);
      prev = cur;
    }
  }
  return row[b.length];
}

Map<String, dynamic>? _closest(String name, List<Map<String, dynamic>> departments) {
  final target = _fold(name);
  Map<String, dynamic>? best;
  var score = 1 << 30;
  for (final d in departments) {
    final s = _distance(target, _fold(str(d['name'])));
    if (s < score) { best = d; score = s; }
  }
  // Close enough to be the same word misspelled: at most 2 edits, or a third of the name.
  return best != null && score <= (target.length ~/ 3 > 2 ? target.length ~/ 3 : 2) ? best : null;
}

/// A department named in the file that the organization does not have, and what to do with it.
class _Unknown {
  _Unknown(this.name, this.suggestion, this.existingId) : choice = suggestion != null ? 'existing' : 'create';
  final String name;
  final Map<String, dynamic>? suggestion;
  int rows = 1;
  String choice;
  int? existingId;
}

class _BulkImport extends ConsumerStatefulWidget {
  const _BulkImport({required this.onDone});
  final VoidCallback onDone;
  @override
  ConsumerState<_BulkImport> createState() => _BulkImportState();
}

class _BulkImportState extends ConsumerState<_BulkImport> {
  static const c = 'bulkImportVolunteersModal';
  final _text = TextEditingController();
  String _file = '';
  bool _importing = false;
  Map<String, dynamic>? _result;
  // Why the import did not start: every problem, named by the line of the file. Nothing was sent.
  ({String title, List<String> items})? _problems;
  // Step 2, when the file names departments the organization does not have.
  List<_Unknown>? _unknown;
  List<Map<String, dynamic>> _departments = const [];
  List<_ImportLine> _rows = const [];
  int get _lines => _text.text.split(RegExp(r'\r?\n')).where((l) => l.trim().isNotEmpty).length;

  Future<void> _pickFile() async {
    final f = await pickFile(extensions: ['csv', 'txt']);
    if (f == null) return;
    final text = utf8.decode(f.bytes, allowMalformed: true);
    if (text.isNotEmpty) setState(() { _text.text = text; _file = f.name; _unknown = null; _result = null; _problems = null; });
  }

  String _lineLabel(Dict d, int? line) => line == null ? d.t('$c.listLabel') : d.t('$c.lineLabel', {'line': line});

  String _describe(Dict d, _ImportProblem p) => p.kind == 'email'
      ? '${_lineLabel(d, p.line)}: ${d.t('$c.problemEmail', {'value': p.value})}'
      : '${_lineLabel(d, p.line)}: ${d.t('$c.problemTooLong', {'column': d.t('$c.columns.${p.column ?? 'email'}'), 'max': p.max ?? 0})}';

  /// Sends the whole list; a list the server refuses comes back with every problem, by line.
  Future<void> _send(List<_ImportLine> lines) async {
    final d = ref.read(dictProvider);
    try {
      final res = asMap(await api.post('/api/volunteers/bulk-import', {'volunteers': [for (final l in lines) l.row]}));
      if (!mounted) return;
      setState(() { _result = res; _unknown = null; });
      widget.onDone();
      if (toInt(res['invitedCount']) > 0) toast(d.t('$c.importSuccess', {'count': toInt(res['invitedCount'])}), success: true);
    } on ApiError catch (e) {
      final data = e.data is Map ? e.data as Map : const {};
      final errors = asList(data['errors']);
      if (errors.isEmpty) rethrow;
      final items = [
        for (final entry in errors)
          () {
            final m = RegExp(r'^volunteers\.(\d+)').firstMatch(str(asMap(entry)['field']));
            final i = m == null ? null : int.parse(m.group(1)!);
            final line = i != null && i < lines.length ? lines[i].line : null;
            return '${_lineLabel(d, line)}: ${str(asMap(entry)['message'])}';
          }(),
      ];
      if (mounted) setState(() { _unknown = null; _problems = (title: str(data['message'], d.t('$c.notStarted')), items: items); });
    }
  }

  /// Step 1: read the text, and stop to ask about departments the organization does not have.
  Future<void> _go() async {
    final d = ref.read(dictProvider);
    if (_lines == 0) { toast(d.t('$c.inputRequired'), error: true); return; }
    final read = _readImport(_text.text);
    setState(() { _result = null; _problems = null; });
    // Anything wrong stops the whole import: nothing is sent until the list is right.
    if (read.problems.isNotEmpty || read.rows.length > _maxRows) {
      final items = [
        if (read.rows.length > _maxRows) d.t('$c.problemTooMany', {'n': read.rows.length, 'max': _maxRows}),
        for (final p in read.problems) _describe(d, p),
      ];
      setState(() => _problems = (title: d.t('$c.notStartedCount', {'n': items.length}), items: items));
      return;
    }
    if (read.rows.isEmpty) { toast(d.t('$c.noValidEmails'), error: true); return; }
    setState(() => _importing = true);
    try {
      final own = [for (final x in asList(asMap(await api.get('/api/departments/org'))['departments'])) asMap(x)];
      final known = {for (final x in own) _fold(str(x['name']))};
      final missing = <String, _Unknown>{};
      for (final l in read.rows) {
        final name = (l.row['departmentName'] ?? '').trim();
        if (name.isEmpty || _leads(l.row['orgRole']) || known.contains(_fold(name))) continue;
        final entry = missing[_fold(name)];
        if (entry != null) { entry.rows++; continue; }
        final suggestion = _closest(name, own);
        missing[_fold(name)] = _Unknown(name, suggestion, suggestion != null ? toInt(suggestion['id']) : (own.isNotEmpty ? toInt(own.first['id']) : null));
      }
      if (missing.isEmpty) {
        await _send(read.rows);
        return;
      }
      if (mounted) setState(() { _departments = own; _rows = read.rows; _unknown = missing.values.toList(); });
    } catch (e) {
      toast(orgBError(e, d.t('$c.bulkImportFailed')), error: true);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  /// Step 2: create the departments chosen, point every row at its department, then import once.
  Future<void> _continue() async {
    final d = ref.read(dictProvider);
    final unknown = _unknown;
    if (unknown == null) return;
    setState(() => _importing = true);
    try {
      final rename = <String, String>{};
      for (final u in unknown) {
        if (u.choice == 'create') {
          try {
            final created = asMap(asMap(await api.post('/api/departments', {'name': u.name}))['department']);
            rename[_fold(u.name)] = str(created['name'], u.name);
          } catch (e) {
            toast(d.t('$c.createDeptFailed', {'name': u.name, 'reason': orgBError(e, d.t('$c.bulkImportFailed'))}), error: true);
            return;
          }
        } else if (u.choice == 'existing') {
          rename[_fold(u.name)] = str(_departments.where((x) => toInt(x['id']) == u.existingId).firstOrNull?['name']);
        } else {
          rename[_fold(u.name)] = '';
        }
      }
      final mapped = [
        for (final l in _rows)
          () {
            final name = (l.row['departmentName'] ?? '').trim();
            if (name.isEmpty || !rename.containsKey(_fold(name))) return l;
            final next = rename[_fold(name)]!;
            return _ImportLine(l.line, {...l.row}..remove('departmentName')..addAll({if (next.isNotEmpty) 'departmentName': next}));
          }(),
      ];
      await _send(mapped);
    } catch (e) {
      toast(orgBError(e, d.t('$c.bulkImportFailed')), error: true);
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Widget _list(List<Object?> items, Color color, String Function(Object?) text) => ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 128),
        child: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final e in items) Padding(padding: const EdgeInsets.only(left: 6), child: Text('•  ${text(e)}', style: TextStyle(color: color))),
        ])),
      );

  Widget _unknownStep(Dict d, List<_Unknown> unknown) => orgBSheetBody([
        Text(d.t('$c.unknownTitle'), style: PaType.title),
        Text(d.t('$c.unknownLead'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
        for (final u in unknown) PaCard(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(u.name, style: PaType.text(15, weight: FontWeight.w700))),
            Text(u.rows == 1 ? d.t('$c.rowsCountOne') : d.t('$c.rowsCount', {'n': u.rows}), style: PaType.hint),
          ]),
          const SizedBox(height: 10),
          () {
            final choices = ['create', if (_departments.isNotEmpty) 'existing', 'none'];
            final labels = {'create': d.t('$c.optCreate'), 'existing': d.t('$c.optExisting'), 'none': d.t('$c.optNone')};
            return PaSegmented(items: [for (final k in choices) labels[k]!], index: choices.indexOf(u.choice).clamp(0, choices.length - 1),
                onChanged: (i) => setState(() => u.choice = choices[i]), mini: true);
          }(),
          const SizedBox(height: 10),
          if (u.choice == 'existing') OrgBField(
            label: d.t('$c.existingLabel'),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              OrgBSelect(title: d.t('$c.existingLabel'), value: '${u.existingId ?? ''}',
                  options: [for (final x in _departments) ('${toInt(x['id'])}', str(x['name']), false)],
                  onChanged: (v) => setState(() => u.existingId = int.tryParse(v))),
              if (u.suggestion != null) ...[const SizedBox(height: 4), Text(d.t('$c.suggestion', {'name': str(u.suggestion!['name'])}), style: PaType.hint)],
            ]),
          ),
          if (u.choice == 'create') Text(d.t('$c.createHint', {'name': u.name}), style: PaType.hint),
          if (u.choice == 'none') Text(d.t('$c.noneHint'), style: PaType.hint),
        ])),
        orgBSheetActions(cancel: d.t('common.back'), onCancel: _importing ? null : () => setState(() => _unknown = null),
            main: PaButton(_importing ? d.t('$c.importing') : d.t('$c.continueImport'), size: PaBtnSize.lg, block: true, onTap: _importing ? null : _continue)),
      ]);

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    return DirectionalSwitcher(
      index: _unknown != null ? 1 : 0,
      child: _unknown != null ? _unknownStep(d, _unknown!) : _inputStep(d),
    );
  }

  Widget _inputStep(Dict d) {
    final r = _result;
    final ok = toInt(r?['invitedCount']) > 0;
    final errors = asList(r?['errors']);
    final warnings = asList(r?['warnings']);
    final problems = _problems;
    String row(Object? e) => '${str(asMap(e)['email'])}: ${str(asMap(e)['reason'])}';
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
        await saveExport(Uint8List.fromList(utf8.encode('﻿$_sampleCsv')), 'volunteers_template.csv', 'text/csv');
      })),
      OrgBField(
        label: d.t('$c.pasteLabel'),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          OrgBInput(controller: _text, minLines: 5, hint: _sample, mono: true, onChanged: (_) => setState(() { _file = ''; _result = null; _problems = null; })),
          const SizedBox(height: 6),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Text(d.t('$c.rolesHint'), style: PaType.hint)),
            if (_lines > 0) ...[const SizedBox(width: 10), AnimatedNumberText('$_lines ${d.t('$c.linesDetected')}', style: PaType.num(PaType.hint.copyWith(fontWeight: FontWeight.w700)))],
          ]),
        ]),
      ),
      if (problems != null) Semantics(liveRegion: true, child: Container(
        width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: Pa.dangerBg, borderRadius: BorderRadius.circular(14)),
        child: DefaultTextStyle(
          style: PaType.text(13, color: Pa.danger, height: 1.45),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(problems.title, style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
            const SizedBox(height: 8),
            _list(problems.items, Pa.danger, (e) => '$e'),
          ]),
        ),
      )),
      if (r != null) PaRise(child: Container(
        width: double.infinity, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: ok ? Pa.e50 : Pa.a50, borderRadius: BorderRadius.circular(14)),
        child: DefaultTextStyle(
          style: PaType.text(13, color: ok ? Pa.e800 : Pa.a700, height: 1.45),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(d.t('$c.importSummary'), style: const TextStyle(fontWeight: FontWeight.w700, fontVariations: [FontVariation('wght', 700)])),
            Text(d.t('$c.summary', {'invited': toInt(r['invitedCount'])})),
            const SizedBox(height: 6),
            PaLinkButton(d.t('$c.seeInvitations'), onTap: () {
              final router = GoRouter.of(context);
              Navigator.of(context).pop();
              router.push('/organization/invitations');
            }),
            if (errors.isNotEmpty) ...[const SizedBox(height: 8), _list(errors, Pa.danger, row)],
            if (warnings.isNotEmpty) ...[const SizedBox(height: 8), _list(warnings, Pa.a700, row)],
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

/// volunteer-contracts/api.ts STATUS_LABELS.
const _contractStatus = {'draft': 'Ciornă', 'awaiting_volunteer': 'Așteaptă semnătura voluntarului', 'awaiting_org': 'Așteaptă verificarea organizației', 'active': 'În vigoare', 'suspended': 'Suspendat', 'terminated': 'Încetat'};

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
    final contract = asMap(r?['contract']);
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
            AnimatedNumberText(value, style: PaType.disp(22, height: 1, color: color, tracking: 0)),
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
            if (!ref.watch(organizationRegistryAvailable)) Text.rich(TextSpan(style: PaType.sub, children: [
              const WidgetSpan(alignment: PlaceholderAlignment.middle, child: Padding(padding: EdgeInsets.only(right: 6), child: OrgBStatus('În curând', tone: PaStTone.warn))),
              const TextSpan(text: 'Contractele, registrul și certificatele sunt în curs de lansare. Puteți completa de pe acum datele legale ale organizației.'),
            ]))
            else if (contract.isNotEmpty) ...[
              Text.rich(TextSpan(style: PaType.sub.copyWith(color: Pa.ink), children: [
                TextSpan(text: str(contract['register_number']).isNotEmpty ? 'Nr. ${contract['register_number']}' : 'Ciornă', style: const TextStyle(fontWeight: FontWeight.w700)),
                TextSpan(text: ' · ${_contractStatus[contract['status']] ?? ''} · din ${day(contract['start_date'])}'
                    '${contract['terminated_at'] != null ? ' până la ${day(contract['terminated_at'])}' : ''}'
                    '${toInt(contract['certificates']) > 0 ? ' · ${toInt(contract['certificates'])} ${toInt(contract['certificates']) == 1 ? 'certificat' : 'certificate'}' : ''}'
                    // A paper contract has its original at the organization: nothing to open here unless a scan was uploaded.
                    '${contract['volunteer_sign_method'] == 'paper' && !truthy(contract['has_signed_copy']) ? ' · pe hârtie' : ''}'),
              ])),
              // The contract is read in the volunteer's file of the register: the real one (signed copy, packet or paper note).
              Wrap(spacing: 8, runSpacing: 8, children: [
                if (contract['status'] != 'draft') PaButton('Deschide contractul', kind: PaBtnKind.white, size: PaBtnSize.sm,
                    onTap: () => _open('/organization/registru-voluntari?student=${widget.v['student_id']}&s=documents&doc=contract:${contract['id']}')),
                PaButton('Fișa din registru', kind: PaBtnKind.white, size: PaBtnSize.sm, onTap: () => _open('/organization/registru-voluntari?student=${widget.v['student_id']}')),
              ]),
            ] else Row(children: [
              Expanded(child: Text('Nu are încă un contract de voluntariat.', style: PaType.sub)),
              const SizedBox(width: 8),
              PaButton('Creează contractul', kind: PaBtnKind.white, size: PaBtnSize.sm, onTap: () => _open('/organization/registru-voluntari?student=${widget.v['student_id']}')),
            ]),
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
              return Material(color: Colors.transparent, child: PressScale(child: InkWell(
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
              )));
            }),
          ]),
        ]),
      ],
      PaButton('Închide', kind: PaBtnKind.soft, size: PaBtnSize.lg, block: true, onTap: () => Navigator.of(context).pop()),
    ]);
  }
}
