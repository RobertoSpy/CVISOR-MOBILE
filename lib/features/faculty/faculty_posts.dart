import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/shell.dart';
import 'faculty_publish.dart';
import 'faculty_ui.dart';

// app/(faculty)/faculty/posts/page.tsx: events and announcements (Fac-Evenimente), published step by step.

class FacultyPostsScreen extends ConsumerStatefulWidget {
  const FacultyPostsScreen({super.key, this.openNew = false, this.edit});
  final bool openNew;
  final String? edit;
  @override
  ConsumerState<FacultyPostsScreen> createState() => _FacultyPostsScreenState();
}

class _FacultyPostsScreenState extends ConsumerState<FacultyPostsScreen> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() { _undo.dispose(); super.dispose(); }
  String _status = 'active';
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true, _loadError = false;
  String? _pendingEdit;
  int _req = 0;

  @override
  void initState() {
    super.initState();
    _pendingEdit = widget.edit;
    _load();
    if (widget.openNew) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _openCreate(); });
  }

  Future<void> _load() async {
    final r = ++_req;
    setState(() { _loading = true; _loadError = false; });
    try {
      final list = await api.get('/api/faculty/opportunities', {'status': _status});
      if (r != _req || !mounted) return;
      setState(() => _posts = list is List ? asList(list) : []);
    } catch (_) {
      if (r == _req && mounted) setState(() => _loadError = true);
    } finally {
      if (r == _req && mounted) setState(() => _loading = false);
    }
    final want = _pendingEdit;
    if (want != null && mounted) {
      final post = _posts.where((p) => '${p['id']}' == want).firstOrNull;
      _pendingEdit = null;
      if (post != null) _openEdit(post);
    }
  }

  String? _invalid(Map<String, dynamic> f, {required bool creating}) {
    final d = ref.read(dictProvider);
    if (str(f['title']).trim().isEmpty || str(f['description']).trim().isEmpty) return d.t('facultyEvents.required');
    if (str(f['deadline']).isEmpty) return d.t('facultyEvents.deadlineRequired');
    final dates = facultyDateIssue(f, creating: creating);
    if (dates != null) return d.t('facultyEvents.$dates');
    if (str(f['tags']).split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).length > 2) return d.t('facultyEvents.tooManyTags');
    return null;
  }

  Future<bool> _save(Map<String, dynamic> f, List<(String, String)> agenda, List<(String, String)> faq, {Object? id}) async {
    final d = ref.read(dictProvider);
    final reason = _invalid(f, creating: id == null);
    if (reason != null) { toast(reason, error: true); return false; }
    try {
      final body = buildPayload(f, agenda, faq);
      if (id == null) { await api.post('/api/faculty/opportunities', body); } else { await api.put('/api/faculty/opportunities/$id', body); }
      toast(d.t(id == null ? 'facultyEvents.published' : 'facultyEvents.updated'), success: true);
      _load();
      return true;
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : d.t('facultyEvents.saveFailed'), error: true);
      return false;
    }
  }

  void _openCreate() => openPublishFlow(context, mode: 'create', form: {...facultyEventPreset(), 'type': ''}, submit: (f, a, q) => _save(f, a, q));

  void _openEdit(Map<String, dynamic> post) => openPublishFlow(context, mode: 'edit', form: formFromOpportunity(post),
      agenda: parseAgenda(post['agenda']), faq: parseFaq(post['faq']), submit: (f, a, q) => _save(f, a, q, id: post['id']));

  void _delete(Map<String, dynamic> post) {
    final d = ref.read(dictProvider);
    facConfirmSheet(context, title: d.t('facultyEvents.deleteTitle'), body: d.t('facultyEvents.deleteDescription', {'title': post['title']}),
        cancel: d.t('common.cancel'), confirm: d.t('facultyEvents.delete'), run: () async {
      if (!mounted) return true;
      _undo.remove(context, post['id'] as Object, message: d.t('facultyEvents.deleted'), undoLabel: d.isEn ? 'Undo' : 'Anulează',
          onError: (e) => toast(e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : d.t('facultyEvents.deleteFailed'), error: true),
          commit: () async {
            await api.delete('/api/faculty/opportunities/${post['id']}');
            if (mounted) setState(() => _posts.removeWhere((p) => p['id'] == post['id']));
          });
      return true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String fe(String k) => d.t('facultyEvents.$k');
    String ev(String k, [Map<String, Object?> v = const {}]) => d.t('facultyApp.events.$k', v);
    final children = <Widget>[
      Row(children: [
        Expanded(child: Text(ev('title'), style: PaType.disp(30, height: .95, tracking: -.02))),
        const SizedBox(width: 10),
        PaButton(fe('newPost'), icon: 'plus', size: PaBtnSize.sm, onTap: _openCreate),
      ]),
      PaSegmented(
        counting: true,
        items: [for (final s in ['active', 'archived']) '${s == 'active' ? ev('active') : ev('archived')}${_status == s && !_loading ? ' · ${_posts.length}' : ''}'],
        index: _status == 'active' ? 0 : 1,
        onChanged: (i) { setState(() => _status = i == 0 ? 'active' : 'archived'); _load(); },
      ),
    ];
    if (_loading) {
      children.add(const FacStack(gap: 12, children: [PaSkeleton(height: 130), PaSkeleton(height: 130)]));
    } else if (_loadError) {
      children.add(FacLoadError(message: fe('loadFailed'), onRetry: _load));
    } else if (_posts.isEmpty) {
      children.add(PaCard(pad: true, child: FacStack(gap: 10, center: true, children: [
        const PaIco('calendar'),
        Text(fe('empty'), textAlign: TextAlign.center, style: PaType.title),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: Text(fe('emptyHint'), textAlign: TextAlign.center, style: PaType.sub)),
      ])));
    } else {
      children.add(AnimatedReorderList<Map<String, dynamic>>(items: _undo.visible(_posts, (p) => p['id'] as Object), keyOf: (p) => p['id'] as Object, spacing: 12, itemBuilder: (context, post) => Builder(builder: (_) {
          final isEvent = post['type'] != 'anunt';
          final archived = post['status'] == 'archived';
          final kind = isEvent ? ev('event') : ev('announcement');
          final when = post['deadline'] == null ? '' : isEvent ? dayShort(d, post['deadline']) : ev('deadline', {'date': dayShort(d, post['deadline'])});
          final cat = announcementCategoryLabel(d, post['announcement_category']);
          return PaCard(pad: true, child: FacStack(gap: 10, children: [
            PaPressable(
              onTap: () => context.push('/faculty/posts/${post['id']}'), scale: .99,
              child: FacStack(children: [
                Wrap(spacing: 6, runSpacing: 6, children: [
                  PaStatus([kind, when].where((x) => x.isNotEmpty).join(' · '), tone: isEvent ? PaStTone.info : PaStTone.warn),
                  if (toInt(post['pending_count']) > 0) PaStatus(d.t('facultyApp.home.todoApplications', {'n': toInt(post['pending_count'])}), tone: PaStTone.isNew),
                ]),
                Text(str(post['title']), style: PaType.text(17, weight: FontWeight.w700, color: Pa.ink, height: 1.25)),
                Text(isEvent ? ev('eventMeta', {'n': toInt(post['participant_count'])}) : [cat, ev('announcementMeta')].where((x) => x.isNotEmpty).join(' · '), style: PaType.sub),
              ]),
            ),
            Row(children: [
              if (isEvent) ...[PaButton(ev('participants'), kind: PaBtnKind.soft, size: PaBtnSize.sm,
                  onTap: () => context.push('/faculty/posts/${post['id']}')), const SizedBox(width: 8)],
              if (!archived) PaButton(ev('edit'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _openEdit(post)),
              const Spacer(),
              FacIconBtn('trash', label: ev('delete'), background: Pa.dangerBg, color: Pa.danger, onTap: () => _delete(post)),
            ]),
          ]));
        })));
    }
    return PaPage(onRefresh: _load, children: children);
  }
}

/// What is wrong with a post's dates (a facultyEvents key), if anything; the server repeats these checks.
/// A post already published keeps its past dates when it is corrected.
String? facultyDateIssue(Map<String, dynamic> f, {required bool creating}) {
  String day(String key) => str(f[key]).split('T').first;
  final deadline = day('deadline'), start = day('event_start_date'), end = day('event_end_date');
  if (creating && deadline.compareTo(bucharestDay()) < 0) return 'deadlinePast';
  if (f['is_program'] == true) {
    if (start.isNotEmpty && end.isNotEmpty && end.compareTo(start) <= 0) return 'programTooShort';
    if (end.isNotEmpty && deadline.compareTo(end) > 0) return 'deadlineAfterProgram';
  } else if ((f['type'] == 'autodezvoltare' || f['type'] == 'petrecere') && start.isNotEmpty && deadline.compareTo(start) > 0) {
    return 'deadlineAfterEvent';
  }
  return null;
}
