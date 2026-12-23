import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/ui/motion.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'faculty_ui.dart';

// app/(faculty)/faculty/badges/page.tsx and features/faculty/AwardHistory.tsx (Fac-Insigne).

/// The one faculty honor a student can win many times; it names the competition and the prize.
const _competitionPrize = 'premiu_concurs';
final awardHistoryKey = key('/api/faculty/badges/awarded');

class FacultyBadgesScreen extends ConsumerStatefulWidget {
  const FacultyBadgesScreen({super.key});
  @override
  ConsumerState<FacultyBadgesScreen> createState() => _FacultyBadgesScreenState();
}

class _FacultyBadgesScreenState extends ConsumerState<FacultyBadgesScreen> {
  List<Map<String, dynamic>> _badges = [];
  final _email = TextEditingController();
  final _competition = TextEditingController();
  final _prize = TextEditingController();
  final _details = TextEditingController();
  String _selected = '';
  String? _requestId;
  bool _submitting = false;
  String _error = '';
  Map<String, dynamic>? _success;

  bool get _isPrize => _selected == _competitionPrize;

  @override
  void initState() {
    super.initState();
    // Keep the same identity after a network failure; editing starts a new submission.
    for (final c in [_email, _competition, _prize, _details]) {
      c.addListener(() => setState(() => _requestId = null));
    }
    _loadBadges();
  }

  @override
  void dispose() {
    for (final c in [_email, _competition, _prize, _details]) { c.dispose(); }
    super.dispose();
  }

  Future<void> _loadBadges() async {
    final d = ref.read(dictProvider);
    try {
      final r = asMap(await api.get('/api/faculty/available-badges'));
      if (mounted) setState(() => _badges = asList(r['badges']));
    } catch (_) {
      // Fallback: the only faculty-granted badge if the endpoint is unavailable
      if (mounted) {
        setState(() => _badges = [
              {'badge_code': 'sef_promotie', 'name': d.t('facultyBadges.valedictorianName'), 'description': d.t('facultyBadges.valedictorianDescription'), 'points': 50},
            ]);
      }
    }
  }

  String? _nameOf(String code) => _badges.where((b) => b['badge_code'] == code).map((b) => str(b['name'])).firstOrNull;

  Future<void> _award() async {
    final d = ref.read(dictProvider);
    String fb(String k) => d.t('facultyBadges.$k');
    if (_email.text.trim().isEmpty || _selected.isEmpty) { setState(() => _error = fb('validation')); return; }
    if (_isPrize && (_competition.text.trim().length < 3 || _prize.text.trim().length < 2)) { setState(() => _error = fb('competitionRequired')); return; }
    setState(() { _submitting = true; _error = ''; _success = null; });
    try {
      if (_isPrize && _requestId == null) _requestId = const Uuid().v4();
      final r = asMap(await api.post('/api/faculty/badges/award', {
        'studentEmail': _email.text.trim(),
        'badgeCode': _selected,
        if (_isPrize) ...{
          'competition': _competition.text.trim(),
          'prize': _prize.text.trim(),
          if (_details.text.trim().isNotEmpty) 'details': _details.text.trim(),
          'requestId': _requestId,
        },
      }));
      revalidate(ref, awardHistoryKey);
      if (mounted) { setState(() {
        _success = r;
        _selected = '';
      }); }
      for (final c in [_email, _competition, _prize, _details]) { c.clear(); }
      _requestId = null;
    } catch (e) {
      setState(() => _error = e is ApiError && e.message.isNotEmpty ? e.message : fb('awardFailed'));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String fb(String k) => d.t('facultyBadges.$k');
    String b(String k) => d.t('facultyApp.badges.$k');
    final selectedName = _nameOf(_selected);
    final canSubmit = !_submitting && _selected.isNotEmpty && _email.text.trim().isNotEmpty && !(_isPrize && (_competition.text.trim().isEmpty || _prize.text.trim().isEmpty));

    final Widget formCard;
    final success = _success;
    if (success != null) {
      final code = str(asMap(success['badge'])['badge_code']);
      formCard = FacStack(gap: 10, center: true, children: [
        const FacIco('checkCircle', tone: PaIcoTone.em, size: 56, radius: 18, iconSize: 28),
        Text(fb('successTitle'), textAlign: TextAlign.center, style: PaType.h3),
        Text.rich(TextSpan(style: PaType.sub, children: [
          TextSpan(text: str(success['studentName']), style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: ' ${fb('awardedPrefix')} '),
          TextSpan(text: _nameOf(code) ?? code, style: const TextStyle(fontWeight: FontWeight.w700)),
          const TextSpan(text: '.'),
        ]), textAlign: TextAlign.center),
        Text(fb('successNotePrefix'), textAlign: TextAlign.center, style: PaType.hint),
        PaButton(fb('awardAnother'), onTap: () => setState(() => _success = null)),
      ]);
    } else {
      formCard = FacStack(gap: 14, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          FacField(plainLabel: true, label: fb('studentIdLabel'), hint: fb('studentIdHint'),
              child: FacInput(controller: _email, maxLength: 254, hint: fb('studentIdPlaceholder'), keyboard: TextInputType.emailAddress, onSubmitted: _isPrize ? null : () { if (!_submitting) _award(); })),
          ExpandableSection(
            open: _isPrize,
            child: Padding(
              padding: const EdgeInsets.only(top: 14),
              child: FacStack(gap: 14, children: [
                FacField(plainLabel: true, label: fb('competitionLabel'), child: FacInput(controller: _competition, maxLength: 200, hint: fb('competitionPlaceholder'))),
                FacField(plainLabel: true, label: fb('prizeLabel'), child: FacInput(controller: _prize, maxLength: 100, hint: fb('prizePlaceholder'))),
                FacField(plainLabel: true, label: fb('detailsLabel'), child: FacInput(controller: _details, maxLength: 500, hint: fb('detailsPlaceholder'), onSubmitted: () { if (!_submitting) _award(); })),
              ]),
            ),
          ),
        ]),
        if (_selected.isEmpty) Text(fb('selectHint'), style: PaType.hint),
        if (_error.isNotEmpty) PaNote(_error, tone: PaNoteTone.red),
        PaButton(_submitting ? fb('processing') : selectedName != null ? '${b('title')}: $selectedName' : b('title'),
            size: PaBtnSize.lg, block: true, onTap: canSubmit ? _award : null),
      ]);
    }

    return PaPage(onRefresh: () async { revalidate(ref, awardHistoryKey); await _loadBadges(); }, children: [
      FacPageHead(back: '/faculty/profile', title: b('title')),
      Semantics(label: b('title'), child: FacStack(gap: 10, children: [
        for (final badge in _badges) Builder(builder: (context) {
          final code = str(badge['badge_code']);
          final on = _selected == code;
          return Semantics(selected: on, child: PaPressable(
            onTap: () => setState(() { _selected = code; _requestId = null; }), scale: .99, semanticLabel: str(badge['name']),
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.curve,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
                  border: Border.all(color: on ? Pa.b600 : Colors.transparent, width: 2)),
              child: Row(children: [
                FacIco(code == _competitionPrize ? 'trophy' : code == 'sef_promotie' ? 'school' : 'star', tone: PaIcoTone.amber, size: 48, radius: 16, iconSize: 24),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  CssText(str(badge['name']), style: PaType.title.copyWith(color: Pa.ink)),
                  CssText(str(badge['description']), style: PaType.sub),
                ])),
                const SizedBox(width: 12),
                PaTag('+${badge['points']}', kind: PaTagKind.credit),
              ]),
            ),
          ));
        }),
      ])),
      PaCard(pad: true, child: formCard),
      Text(b('note'), style: PaType.sub.copyWith(height: 1.5)),
      const AwardHistory(),
    ]);
  }
}

/// The badges and prizes this faculty has given, each one withdrawable.
class AwardHistory extends ConsumerWidget {
  const AwardHistory({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => UndoScope(builder: (context, undo) => _history(context, ref, undo));

  Widget _history(BuildContext context, WidgetRef ref, UndoableDelete<Object> undo) {
    final d = ref.watch(dictProvider);
    String b(String k, [Map<String, Object?> v = const {}]) => d.t('facultyApp.badges.$k', v);
    final v = ref.watch(swr(awardHistoryKey));
    final awards = undo.visible(asList(asMap(v.value)['awards']), (a) => '${a['kind']}-${a['id']}');

    Future<void> withdraw(Map<String, dynamic> a) => facConfirmSheet(context,
        title: b('withdrawTitle'), body: b('withdrawBody', {'badge': a['badge_name'], 'student': a['student_name']}),
        cancel: d.t('common.cancel'), confirm: b('withdrawConfirm'),
        run: () async {
          undo.remove(context, '${a['kind']}-${a['id']}', message: b('withdrawn'), undoLabel: d.isEn ? 'Undo' : 'Anulează',
              onError: (e) => toast(e is ApiError && e.message.isNotEmpty ? e.message : d.t('common.loadFailed'), error: true),
              commit: () async {
                await api.delete('/api/faculty/badges/awarded/${a['kind']}/${a['id']}');
                if (context.mounted) revalidate(ref, awardHistoryKey);
              });
          return true;
        });

    final Widget body;
    if (v.hasError && !v.hasValue) {
      body = FacLoadError(message: d.t('common.loadFailed'), onRetry: () => revalidate(ref, awardHistoryKey));
    } else if (!v.hasValue) {
      body = Semantics(label: d.t('common.loading'), child: const PaSkeleton(height: 120));
    } else if (awards.isEmpty) {
      body = PaCard(pad: true, child: Text(b('historyEmpty'), style: PaType.sub));
    } else {
      body = FacList(children: [
        AnimatedReorderList<Map<String, dynamic>>(
          items: awards,
          keyOf: (a) => '${a['kind']}-${a['id']}',
          separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
          itemBuilder: (context, a) => FacRow(
            top: true,
            title: '${str(a['badge_name'])} · ${str(a['student_name'])}',
            sub: str(a['student_email']),
            extra: [
              if (str(a['competition']).isNotEmpty) Text('${a['competition']} · ${str(a['prize'])}', style: PaType.sub),
              Text(fmtDate(a['awarded_at'], d.isEn ? 'dd/MM/yyyy' : 'dd.MM.yyyy', d.locale), style: PaType.hint),
            ],
            trailing: PaButton(b('withdraw'), kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => withdraw(a)),
          ),
        ),
      ]);
    }
    return FacStack(children: [
      PaMono(b('history')),
      Text(b('historyHint'), style: PaType.hint),
      body,
    ]);
  }
}
