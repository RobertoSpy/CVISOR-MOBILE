import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'faculty_participants.dart';
import 'faculty_presence.dart';
import 'faculty_ui.dart';
import '../../core/ui/motion.dart';
// app/(faculty)/faculty/posts/[id]/page.tsx: one faculty event or announcement (Fac-Eveniment).

class FacultyPostScreen extends ConsumerStatefulWidget {
  const FacultyPostScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<FacultyPostScreen> createState() => _FacultyPostScreenState();
}

class _FacultyPostScreenState extends ConsumerState<FacultyPostScreen> {
  Map<String, dynamic>? _post;
  bool _loading = true, _loadError = false;

  String get _rosterKey => key('/api/organizations/opportunities/${widget.id}/confirmation-roster', {'summary': 'true'});

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _loading = true; _loadError = false; _post = null; });
    try {
      final p = asMap(await api.get('/api/faculty/opportunities/${widget.id}'));
      if (mounted) setState(() => _post = p.isEmpty ? null : p);
    } catch (e) {
      if (mounted && !(e is ApiError && e.status == 404)) setState(() => _loadError = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _participants(Map<String, dynamic> post) =>
      openParticipants(context, oppId: post['id'], oppTitle: str(post['title']), endpoint: '/api/organizations/opportunities/${post['id']}');

  void _presence(Map<String, dynamic> post, bool over) {
    final d = ref.read(dictProvider);
    showPaSheet(context, title: d.t('facultyApp.event.presence'), builder: (ctx) => FacPresence(oppId: '${post['id']}', isOppExpired: over));
  }

  /// React remounts the page when it comes back from Confirmare, so useSWR re-reads the roster (posts/[id]/page.tsx:53).
  Future<void> _openConfirm(String href) async {
    await context.push(href);
    if (!mounted) return;
    ref.invalidate(swr(_rosterKey));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String fe(String k, [Map<String, Object?> v = const {}]) => d.t('facultyEvents.$k', v);
    String ev(String k) => d.t('facultyApp.event.$k');

    if (_loading) {
      return PaPage(animate: false, children: const [PaSkeleton(height: 60), PaSkeleton(height: 90), PaSkeleton(height: 200)]);
    }
    final post = _post;
    if (post == null) {
      return PaPage(children: [
        FacPageHead(back: '/faculty/posts', title: d.t('facultyApp.events.title')),
        if (_loadError) FacLoadError(message: d.t('common.loadFailed'), onRetry: _load)
        else PaCard(pad: true, child: Text(fe('notFound'), style: PaType.title)),
      ]);
    }

    final isEvent = post['type'] != 'anunt';
    final rosterV = isEvent ? ref.watch(swr(_rosterKey)) : null;
    final roster = rosterV?.value is Map ? asMap(rosterV!.value) : null;
    final over = isOver(post);
    final kind = isEvent ? d.t('facultyApp.events.event') : (announcementCategoryLabel(d, post['announcement_category']).isNotEmpty
        ? announcementCategoryLabel(d, post['announcement_category']) : d.t('facultyApp.events.announcement'));
    final day = post['deadline'] != null ? dayShort(d, post['deadline']) : '';
    final accepted = roster == null ? '–' : '${toInt(roster['accepted'])}';
    final present = roster == null ? '–' : '${toInt(roster['present'])}';
    final confirmHref = '/faculty/posts/${post['id']}/confirmare';

    final actions = <(String, String, String, VoidCallback)>[
      ('team', ev('participants'), ev('participantsSub'), () => _participants(post)),
      ('qr', ev('presence'), ev('presenceSub'), () => _presence(post, over)),
      ('checkCircle', ev('confirm'), ev('confirmSub'), () => _openConfirm(confirmHref)),
    ];

    Widget tile(String value, String label, VoidCallback onTap, {Color color = Pa.ink}) => Expanded(child: PaPressable(
          onTap: onTap, scale: .97,
          child: Container(
            constraints: const BoxConstraints(minHeight: 82),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), boxShadow: Pa.shadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              AnimatedNumberText(value, style: PaType.disp(24, height: 1, color: color, tracking: 0)),
              const SizedBox(height: 6),
              Text(label, style: PaType.text(12, weight: FontWeight.w600, color: Pa.muted, height: 1.25)),
            ]),
          ),
        ));

    final children = <Widget>[
      FacPageHead(
        back: '/faculty/posts',
        title: str(post['title']),
        sub: [kind, day, over ? fe('expired') : ''].where((x) => x.isNotEmpty).join(' · '),
        action: PaButton(d.t('facultyApp.events.edit'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () async {
          await context.push('/faculty/posts?edit=${post['id']}');
          if (mounted) _load();
        }),
      ),
    ];
    if (isEvent) {
      children.addAll([
        IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          tile('${toInt(post['pending_count'])}', ev('newOnes'), () => _participants(post)),
          const SizedBox(width: 8),
          tile(accepted, ev('accepted'), () => _participants(post), color: Pa.e700),
          const SizedBox(width: 8),
          tile(present, ev('present'), () => _openConfirm(confirmHref)),
        ])),
        PaNote(ev('note'), tone: PaNoteTone.blue),
        FacList(children: [
          for (final (i, (icon, title, sub, onTap)) in actions.indexed) FacRow(
            leading: PaIco(icon, tone: i == 2 ? PaIcoTone.em : PaIcoTone.blue),
            title: title, sub: sub,
            trailing: const PaIcon('chevron', size: 20, color: Pa.b300),
            onTap: onTap,
          ),
        ]),
        Text('${fe('participants', {'count': toInt(post['participant_count'])})}'
            '${toInt(post['available_spots']) > 0 ? ' / ${post['available_spots']}' : ''}'
            '${str(post['location']).isNotEmpty ? ' · ${post['location']}' : ''}', style: PaType.hint),
      ]);
    } else {
      children.add(PaCard(pad: true, child: FacStack(children: [
        if (post['deadline'] != null) Text(fe('deadline', {'date': fmtDate(post['deadline'], d.isEn ? 'dd/MM/yyyy' : 'dd.MM.yyyy', d.locale)}), style: PaType.title),
        Text(ev('announcementNote'), style: PaType.sub),
      ])));
    }
    return PaPage(narrow: true, onRefresh: () async { if (isEvent) revalidate(ref, _rosterKey); await _load(); }, children: children);
  }
}
