export '../../core/gamification.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/widgets.dart';

// Pieces the student screens share: levels, rewards picks, the student verification sheet.

/// rewardFilters.shownPercent: the student's own discount, or the best one the reward offers.
int shownPercent(Map<String, dynamic> r) {
  if (r['my_percent'] != null) return toInt(r['my_percent']);
  final levels = asList(r['levels']);
  return levels.fold<int>(0, (m, t) => toInt(t['percent']) > m ? toInt(t['percent']) : m);
}

/// rewardFilters.seededRandom (cyrb-style), so a day's picks are the same as on the web.
double Function() _seededRandom(String seed) {
  int imul(int a, int b) => ((a & 0xffffffff) * (b & 0xffffffff)) & 0xffffffff;
  var h = (1779033703 ^ seed.length) & 0xffffffff;
  for (final unit in seed.codeUnits) {
    h = imul(h ^ unit, 3432918353);
    h = ((h << 13) | (h >> 19)) & 0xffffffff;
  }
  return () {
    h = imul(h ^ (h >> 16), 2246822507);
    h = imul(h ^ (h >> 13), 3266489909);
    h = (h ^ (h >> 16)) & 0xffffffff;
    return h / 4294967296;
  };
}

List<Map<String, dynamic>> dailyPicks(List<Map<String, dynamic>> rewards, String seed, [int count = 2]) {
  final pool = rewards.where((r) => truthy(r['on_sale'])).toList();
  final random = _seededRandom(seed);
  final keyed = pool.map((r) => (r, random())).toList()..sort((a, b) => a.$2.compareTo(b.$2));
  return keyed.map((e) => e.$1).take(count).toList();
}

/// dailySeed: today in Romania plus the student.
String dailySeed(String day, Object? userId) => '$day:${userId ?? ''}';

/// useStudentGate: verified flag and the sheet that proves an institutional email.
final verificationKey = key('/api/university/verification');

bool isVerifiedStudent(WidgetRef ref) {
  final u = ref.watch(sessionProvider).user;
  return u?.role == Role.student && u?.isVerifiedStudent == true;
}

/// StudentBenefits: what a verified student gets (✓ list).
class StudentBenefits extends ConsumerWidget {
  const StudentBenefits({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final b in d.list('studentGate.benefits')) Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Padding(padding: EdgeInsets.only(top: 2), child: PaIcon('fiCheck', size: 14, color: Color(0xFF059669), strokeWidth: 2)),
          const SizedBox(width: 8),
          Expanded(child: Text(b, style: PaType.text(14, color: const Color(0xFF334155), height: 1.45))),
        ]),
      ),
    ]);
  }
}

/// VerifyStudentModal as a sheet: email → code → done.
Future<void> openVerifyStudent(BuildContext context, WidgetRef ref, {String? pendingEmail}) async {
  await showPaSheet(context, title: '', builder: (ctx) => _VerifyStudent(pendingEmail: pendingEmail));
}

class _VerifyStudent extends ConsumerStatefulWidget {
  const _VerifyStudent({this.pendingEmail});
  final String? pendingEmail;
  @override
  ConsumerState<_VerifyStudent> createState() => _VerifyStudentState();
}

class _VerifyStudentState extends ConsumerState<_VerifyStudent> {
  late String _step = widget.pendingEmail != null ? 'code' : 'email';
  final _email = TextEditingController();
  final _code = TextEditingController();
  late String _masked = widget.pendingEmail ?? '';
  bool _busy = false;
  String _error = '';
  int _cooldown = 0;
  Map<String, dynamic>? _result;

  @override
  void initState() {
    super.initState();
    _email.addListener(() { if (mounted) setState(() {}); });
    _code.addListener(() { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    super.dispose();
  }

  void _tickCooldown() {
    if (_cooldown <= 0) return;
    Future.delayed(const Duration(seconds: 1), () {
      if (!mounted) return;
      setState(() => _cooldown--);
      _tickCooldown();
    });
  }

  Future<void> _send() async {
    final d = ref.read(dictProvider);
    setState(() { _busy = true; _error = ''; });
    try {
      final r = asMap(await api.post('/api/university/verification/request', {'email': _email.text.trim()}));
      if (mounted) setState(() { _masked = str(r['maskedEmail']); _cooldown = toInt(r['resendAfterSeconds']); _step = 'code'; _code.clear(); });
      _tickCooldown();
    } catch (e) {
      setState(() => _error = e is ApiError && e.message.isNotEmpty ? e.message : d.t('verifyStudentModal.sendFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final d = ref.read(dictProvider);
    setState(() { _busy = true; _error = ''; });
    try {
      final r = asMap(await api.post('/api/university/verification/confirm', {'code': _code.text.trim()}));
      if (mounted) setState(() { _result = r; _step = 'done'; });
      revalidate(ref, verificationKey);
      ref.read(sessionProvider.notifier).refresh();
      toast(d.t('verifyStudentModal.success'), success: true);
    } catch (e) {
      setState(() => _error = e is ApiError && e.message.isNotEmpty ? e.message : d.t('verifyStudentModal.verifyFailed'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final v = 'verifyStudentModal';
    final errBox = ExpandableSection(open: _error.isNotEmpty, child: _error.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 14), child: PaNote(_error, tone: PaNoteTone.red)));
    final stepItems = <Widget>[
      if (_step == 'email') ...[
        Text(d.t('$v.emailPrompt'), style: PaType.text(14, color: Pa.muted, height: 1.5)),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          PaTextField(controller: _email, hint: 'nume@student.universitate.ro', keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email]),
          errBox,
        ]),
        PaButton(_busy ? d.t('$v.sending') : d.t('$v.sendCode'), size: PaBtnSize.lg, block: true, onTap: _busy || !_email.text.contains('@') ? null : _send),
        PaNote(null, tone: PaNoteTone.blue, child: Text.rich(TextSpan(children: [
          TextSpan(text: '${d.t('$v.helpTitle')} ', style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: '${d.t('$v.helpText')} '),
          WidgetSpan(child: PaPressable(onTap: () { Navigator.of(context).pop(); context.push('/contact?subiect=student-verification'); },
              child: Text('${d.t('$v.helpLink')} →', style: PaType.text(13, weight: FontWeight.w700, color: Pa.b700)))),
        ]))),
      ],
      if (_step == 'code') ...[
        Text.rich(TextSpan(style: PaType.text(14, color: Pa.muted, height: 1.5), children: [
          TextSpan(text: d.t('$v.codeSentPrefix')),
          TextSpan(text: _masked, style: const TextStyle(fontWeight: FontWeight.w700)),
          TextSpan(text: d.t('$v.codeValiditySuffix')),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(
            controller: _code, keyboardType: TextInputType.number, maxLength: 6, textAlign: TextAlign.center,
            autofillHints: const [AutofillHints.oneTimeCode],
            onChanged: (s) { final c = s.replaceAll(RegExp(r'\D'), ''); if (c != s) _code.text = c; },
            style: PaType.text(28, weight: FontWeight.w800, tracking: 11.2),
            decoration: InputDecoration(counterText: '', hintText: '000000', hintStyle: PaType.text(28, weight: FontWeight.w800, color: Pa.soft, tracking: 11.2),
                filled: true, fillColor: const Color(0xFFFBFDFF),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pa.b100)),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Pa.b600, width: 1.5))),
          ),
          errBox,
        ]),
        PaButton(_busy ? d.t('$v.checking') : d.t('$v.verify'), size: PaBtnSize.lg, block: true, onTap: _busy || _code.text.length != 6 ? null : _confirm),
        Align(alignment: Alignment.centerLeft, child: PaLinkButton(
          _cooldown > 0 ? d.t('$v.resendIn', {'seconds': _cooldown}) : d.t('$v.changeEmail'),
          onTap: _cooldown > 0 || _busy ? null : () => setState(() { _step = 'email'; _error = ''; }),
        )),
      ],
      if (_step == 'done') Column(children: [
        Container(width: 64, height: 64, decoration: BoxDecoration(color: Pa.e50, borderRadius: BorderRadius.circular(20)), child: const Center(child: PaIcon('school', size: 32, color: Pa.e600))),
        const SizedBox(height: 14),
        Text('${_result?['universityName'] != null ? d.t('$v.linkedTo', {'university': _result!['universityName']}) : d.t('$v.successDescription')} ${d.t('$v.successFacultyHint')}',
            textAlign: TextAlign.center, style: PaType.text(14, color: Pa.muted, height: 1.5)),
        const SizedBox(height: 14),
        PaButton(d.t('$v.facultyChoose'), onTap: () { Navigator.of(context).pop(); context.go('/app/profile?section=studies'); }),
      ]),
    ];
    return DirectionalSwitcher(
      index: const ['email', 'code', 'done'].indexOf(_step).clamp(0, 2),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (var i = 0; i < stepItems.length; i++) ...[if (i > 0) const SizedBox(height: 14), stepItems[i]],
      ]),
    );
  }
}

/// The sheet title is set by the step, so the sheet is opened with an empty title and draws its own.
/// This variant shows the step title in the sheet header instead.
Future<void> openVerifyStudentSheet(BuildContext context, WidgetRef ref, {String? pendingEmail}) {
  final d = ref.read(dictProvider);
  return showPaSheet(context, title: pendingEmail != null ? d.t('common.enterCode') : d.t('common.verifyStudent'), builder: (ctx) => _VerifyStudent(pendingEmail: pendingEmail));
}

/// LoadError: a short message with a retry button in a card.
class LoadError extends StatelessWidget {
  const LoadError({super.key, required this.message, required this.onRetry, this.retry = 'Reîncearcă'});
  final String message, retry;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => PaCard(pad: true, child: Row(children: [
        Expanded(child: Text(message, style: PaType.text(14, color: Pa.muted))),
        const SizedBox(width: 10),
        PaButton(retry, kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: onRetry),
      ]));
}
