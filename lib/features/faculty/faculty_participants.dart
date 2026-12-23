import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/api/api.dart';
import '../../core/exports/preview.dart';
import '../../core/format.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'faculty_ui.dart';

// shared/components/participants/ParticipantsModal.tsx: participants and volunteers of an event, with
// accept / reject / remove (a faculty does not file reports, canReport=false). Its copy is Romanian
// in the web app too.

const _slate900 = Color(0xFF0F172A);
const _slate500 = Color(0xFF64748B);
const _slate200 = Color(0xFFE2E8F0);
const _gray100 = Color(0xFFF3F4F6);
const _gray400 = Color(0xFF9CA3AF);
const _gray500 = Color(0xFF6B7280);
const _gray600 = Color(0xFF4B5563);

const _statusLabel = {'pending': 'În așteptare', 'accepted': 'Acceptat', 'rejected': 'Respins', 'interview': 'Interviu', 'withdrawn': 'Retras'};
const _statusColors = {
  'pending': (Color(0xFFFEF3C7), Color(0xFFB45309), Color(0xFFFDE68A)),
  'accepted': (Color(0xFFD1FAE5), Color(0xFF047857), Color(0xFFA7F3D0)),
  'rejected': (Color(0xFFFEE2E2), Color(0xFFB91C1C), Color(0xFFFECACA)),
  'interview': (Color(0xFFDBEAFE), Color(0xFF1D4ED8), Color(0xFFBFDBFE)),
  'withdrawn': (Color(0xFFF3F4F6), Color(0xFF4B5563), Color(0xFFE5E7EB)),
};

bool _isVolunteer(Map<String, dynamic> p) => p['role'] == 'volunteer' || p['role'] == 'project_manager';

Future<void> openParticipants(BuildContext context, {required Object oppId, required String oppTitle, required String endpoint}) {
  return showGeneralDialog(
    context: context, useRootNavigator: true, barrierDismissible: true, barrierLabel: 'Închide', barrierColor: const Color(0xA60F172A),
    transitionDuration: const Duration(milliseconds: 200),
    pageBuilder: (ctx, _, _) => SafeArea(child: Padding(
      padding: const EdgeInsets.all(16),
      child: Center(child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 1024, maxHeight: MediaQuery.sizeOf(ctx).height * .9),
        child: _Participants(oppTitle: oppTitle, base: endpoint),
      )),
    )),
    transitionBuilder: (ctx, a, _, child) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .95, end: 1.0).animate(a), child: child)),
  );
}

class _Participants extends StatefulWidget {
  const _Participants({required this.oppTitle, required this.base});
  final String oppTitle, base;
  @override
  State<_Participants> createState() => _ParticipantsState();
}

class _ParticipantsState extends State<_Participants> {
  List<Map<String, dynamic>> _all = [];
  bool _loading = true, _loadError = false;
  bool _volunteers = false;
  String _filter = 'all';
  int? _updating;
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    setState(() { _loading = true; _loadError = false; });
    try {
      final data = asMap(await api.get('${widget.base}/participants'));
      if (mounted) setState(() => _all = asList(data['participants']));
    } catch (e) {
      if (mounted) setState(() => _loadError = true);
      toast(e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Eroare la preluarea participanților', error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _remove(Map<String, dynamic> p) async {
    final ok = await confirmSheet(context, title: 'Elimini participantul?', message: 'Sigur dorești să elimini pe ${str(p['name'])} din acest eveniment?', confirm: 'Elimină', danger: true);
    if (!ok) return;
    if (!mounted) return;
    final id = toInt(p['userId']);
    _undo.remove(context, id, message: 'Participant eliminat.',
        onError: (e) => toast(e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Eroare la eliminare', error: true),
        commit: () async {
          await api.delete('${widget.base}/participants/$id');
          if (mounted) setState(() => _all.removeWhere((x) => toInt(x['userId']) == id));
        });
  }

  Future<void> _status(Map<String, dynamic> p, String status) async {
    final id = toInt(p['userId']);
    setState(() => _updating = id);
    try {
      await api.patch('${widget.base}/participants/$id/status', {'status': status});
      if (mounted) setState(() { for (final x in _all) { if (toInt(x['userId']) == id) x['status'] = status; } });
      toast(status == 'accepted' ? 'Participant acceptat.' : 'Participant respins.', success: true);
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Eroare la actualizare', error: true);
    } finally {
      if (mounted) setState(() => _updating = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final volunteerCount = _all.where(_isVolunteer).length;
    final inTab = _undo.visible(_all, (p) => toInt(p['userId'])).where((p) => _volunteers ? _isVolunteer(p) : !_isVolunteer(p)).toList();
    int count(String k) => k == 'all' ? inTab.length : inTab.where((p) => p['status'] == k).length;
    final visible = _filter == 'all' ? inTab : inTab.where((p) => p['status'] == _filter).toList();
    const cards = [('all', 'Total', _slate900), ('accepted', 'Acceptați', Color(0xFF059669)), ('pending', 'În așteptare', Color(0xFFD97706)), ('rejected', 'Respinși', Color(0xFFDC2626))];

    Widget empty(String text, {bool icon = false}) => Padding(
          padding: EdgeInsets.all(icon ? 48 : 40),
          child: Column(children: [
            if (icon) ...[const Text('👥', style: TextStyle(fontSize: 36)), const SizedBox(height: 16)],
            Text(text, textAlign: TextAlign.center, style: PaType.text(icon ? 16 : 14, color: _gray400)),
          ]),
        );

    final Widget body;
    if (_loadError) {
      body = FacLoadError(message: 'Participanții nu au putut fi încărcați.', onRetry: _fetch);
    } else if (_loading) {
      body = Padding(padding: const EdgeInsets.all(16), child: Column(children: [for (var i = 0; i < 4; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: PaSkeleton(height: 64))]));
    } else if (_all.isEmpty) {
      body = empty('Niciun participant înscris.', icon: true);
    } else if (visible.isEmpty) {
      body = empty('Nicio persoană cu acest status.');
    } else {
      body = _Table(rows: visible, volunteers: _volunteers, updating: _updating, onStatus: _status, onRemove: _remove);
    }

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: _slate200)),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          // ModalHeader
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Color(0xB3E2E8F0)))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDBEAFE))),
                  child: const Center(child: PaIcon('team', size: 20, color: Color(0xFF2563EB)))),
              const SizedBox(width: 14),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Participanți și voluntari', style: PaType.text(20, weight: FontWeight.w700, color: _slate900, height: 1.4, tracking: -.5)),
                const SizedBox(height: 6),
                Text(widget.oppTitle, style: PaType.text(14, color: _slate500, height: 1.625)),
              ])),
              const SizedBox(width: 16),
              PaPressable(
                onTap: () => Navigator.of(context).pop(), semanticLabel: 'Închide',
                child: Container(width: 36, height: 36, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: _slate200)),
                    child: const Center(child: PaIcon('close', size: 18, color: _slate500))),
              ),
            ]),
          ),
          if (!_loading && _all.isNotEmpty) Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (volunteerCount > 0) ...[
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(999)),
                  child: SlidingTabIndicator(index: _volunteers ? 1 : 0, indicator: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]), tabs: [
                    for (final vol in [false, true]) PaPressable(
                      onTap: () => setState(() { _volunteers = vol; _filter = 'all'; }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                                child: AnimatedNumberText(vol ? 'Voluntari ($volunteerCount)' : 'Participanți (${_all.length - volunteerCount})',
                            style: PaType.text(14, weight: FontWeight.w600, color: _volunteers == vol ? const Color(0xFF1D4ED8) : _slate500, height: 20 / 14)),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
              ],
              for (var r = 0; r < 2; r++) ...[
                if (r > 0) const SizedBox(height: 12),
                Row(children: [
                  for (var c = 0; c < 2; c++) ...[
                    if (c > 0) const SizedBox(width: 12),
                    Expanded(child: Builder(builder: (_) {
                      final (k, label, tone) = cards[r * 2 + c];
                      final on = _filter == k;
                      return PaPressable(
                        onTap: () => setState(() => _filter = k),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: on ? const Color(0x99EFF6FF) : Colors.white, borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: on ? const Color(0xFF60A5FA) : _gray100)),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            AnimatedNumberText('${count(k)}', style: PaType.text(24, weight: FontWeight.w700, color: tone, height: 32 / 24)),
                            Text(label, style: PaType.text(12, weight: FontWeight.w600, color: _gray500, height: 16 / 12)),
                          ]),
                        ),
                      );
                    })),
                  ],
                ]),
              ],
            ]),
          ),
          Flexible(child: SingleChildScrollView(padding: const EdgeInsets.all(20),
              // Another tab or filter: the rows cross-fade instead of jumping.
              child: AnimatedSwitcher(duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260),
                  child: KeyedSubtree(key: ValueKey('$_volunteers/$_filter/$_loading'), child: body)))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: const BoxDecoration(color: Color(0xB3F8FAFC), border: Border(top: BorderSide(color: Color(0xB3E2E8F0)))),
            child: Align(alignment: Alignment.centerRight, child: FacSecondaryButton('Închide', onTap: () => Navigator.of(context).pop())),
          ),
        ]),
      ),
    );
  }
}

/// The table: Student, Status, Actions (email, date and department hide on a phone, as on the web).
class _Table extends StatelessWidget {
  const _Table({required this.rows, required this.volunteers, required this.updating, required this.onStatus, required this.onRemove});
  final List<Map<String, dynamic>> rows;
  final bool volunteers;
  final int? updating;
  final void Function(Map<String, dynamic>, String) onStatus;
  final void Function(Map<String, dynamic>) onRemove;

  @override
  Widget build(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    final showDept = volunteers && w >= 640;
    final showEmail = w >= 768;
    final showDate = w >= 1024;
    Widget th(String t, {TextAlign align = TextAlign.left}) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Text(t.toUpperCase(), textAlign: align, style: PaType.text(12, weight: FontWeight.w700, color: _gray400, tracking: .6)),
        );
    Widget td(Widget c) => Padding(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), child: c);
    Widget actionBtn(String label, IconData icon, Color bg, Color fg, Color border, VoidCallback? onTap) => Opacity(
          opacity: onTap == null ? .5 : 1,
          child: PaPressable(onTap: onTap, child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: border)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 10, color: fg), const SizedBox(width: 4), Text(label, style: PaType.text(12, weight: FontWeight.w700, color: fg, height: 16 / 12))]),
          )),
        );

    final header = TableRow(
      decoration: const BoxDecoration(color: Color(0x80F9FAFB), border: Border(bottom: BorderSide(color: _gray100))),
      children: [
        th('Student'),
        if (showEmail) th('Email'),
        if (showDate) th('Data aplicării'),
        if (showDept) th('Departament'),
        th('Status', align: TextAlign.center),
        th('Acțiuni', align: TextAlign.right),
      ],
    );
    TableRow row(int i, Map<String, dynamic> p) {
        final busy = updating == toInt(p['userId']);
        final name = str(p['name']).isNotEmpty ? str(p['name']) : 'Profil necompletat';
        final status = str(p['status']);
        final (sbg, sfg, sbd) = _statusColors[status] ?? _statusColors['withdrawn']!;
        final avatar = str(p['avatarUrl']);
        return TableRow(
          decoration: BoxDecoration(border: i == rows.length - 1 ? null : const Border(bottom: BorderSide(color: Color(0xFFF9FAFB)))),
          children: [
            td(ConstrainedBox(constraints: const BoxConstraints(minWidth: 180), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 40, height: 40, clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(shape: BoxShape.circle, border: avatar.isNotEmpty ? Border.all(color: _gray100, width: 2) : null,
                    gradient: avatar.isEmpty ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF60A5FA), Color(0xFF3B82F6)]) : null),
                child: avatar.isNotEmpty ? avatarImage(avatar, fallback: Center(child: Text(str(p['name']).isNotEmpty ? str(p['name']).characters.first.toUpperCase() : '?', style: PaType.text(14, weight: FontWeight.w700, color: Colors.white)))) : Center(child: Text(str(p['name']).isNotEmpty ? str(p['name']).characters.first.toUpperCase() : '?', style: PaType.text(14, weight: FontWeight.w700, color: Colors.white))),
              ),
              const SizedBox(width: 12),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                PaPressable(
                  onTap: str(p['slug']).isEmpty ? null : () => context.push('/cv/${p['slug']}'), button: str(p['slug']).isNotEmpty,
                  child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF111827), height: 20 / 14)),
                ),
                if (str(p['headline']).isNotEmpty) Text(str(p['headline']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, color: _gray400, height: 16 / 12)),
                if (!showEmail) Text(str(p['email']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, color: _gray400, height: 16 / 12)),
                if (str(p['externalResumeUrl']).isNotEmpty) Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: PaPressable(
                    onTap: () async {
                      final source = str(p['externalResumeUrl']);
                      final path = Uri.parse(source).path;
                      if (path.startsWith('/api/upload/resumes/') || path.startsWith('/uploads/resumes/')) {
                        try { await previewUploadedCv(context, source, str(p['name'], 'Student')); } catch (e) { toast('$e', error: true); }
                      } else { await launchUrl(Uri.parse(mediaUrl(source)), mode: LaunchMode.externalApplication); }
                    },
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.picture_as_pdf, size: 12, color: Color(0xFFEF4444)),
                      const SizedBox(width: 4),
                      Text('CV extern', style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF2563EB), height: 16 / 12)),
                    ]),
                  ),
                ),
              ])),
            ]))),
            if (showEmail) td(ConstrainedBox(constraints: const BoxConstraints(maxWidth: 220), child: Text(str(p['email']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, color: _gray600)))),
            if (showDate) td(Text(fmtDate(p['appliedAt'], 'd MMM y', 'ro', capitalize: false), style: PaType.text(14, color: _gray500))),
            if (showDept) td(Text.rich(TextSpan(style: PaType.text(14, color: _gray600), children: [
              TextSpan(text: str(p['departmentName']).isNotEmpty ? str(p['departmentName']) : '—'),
              if (p['role'] == 'project_manager') TextSpan(text: ' · PM', style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF2563EB))),
            ]))),
            td(Center(child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: sbg, borderRadius: BorderRadius.circular(999), border: Border.all(color: sbd)),
              child: Text(_statusLabel[status] ?? status, maxLines: 1, style: PaType.text(12, weight: FontWeight.w700, color: sfg, height: 16 / 12)),
            ))),
            td(Row(mainAxisAlignment: MainAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              if (status != 'accepted') ...[actionBtn('Acceptă', Icons.check, const Color(0xFFECFDF5), const Color(0xFF047857), const Color(0xFFA7F3D0), busy ? null : () => onStatus(p, 'accepted')), const SizedBox(width: 6)],
              if (status != 'rejected') ...[actionBtn('Respinge', Icons.close, const Color(0xFFFEF2F2), const Color(0xFFB91C1C), const Color(0xFFFECACA), busy ? null : () => onStatus(p, 'rejected')), const SizedBox(width: 6)],
              Opacity(opacity: busy ? .5 : 1, child: PaPressable(
                onTap: busy ? null : () => onRemove(p), semanticLabel: 'Elimină din eveniment',
                child: const SizedBox(width: 44, height: 44, child: Center(child: Icon(Icons.delete, size: 12, color: _slate900))),
              )),
            ])),
          ],
        );
    }
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: _gray100)),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Table(defaultColumnWidth: const IntrinsicColumnWidth(), defaultVerticalAlignment: TableCellVerticalAlignment.middle, children: [header, for (final (i, p) in rows.indexed) row(i, p)]),
      ),
    );
  }
}
