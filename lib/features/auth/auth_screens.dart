import '../../core/ui/motion.dart';
import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'auth_ui.dart';
import 'google_button.dart';

/// navigation.ts safeRedirect: only an app path the signed-in role may open.
String? safeRedirect(String? value, Role? role) {
  if (value == null || !value.startsWith('/') || value.startsWith('//')) return null;
  final path = Uri.tryParse(value)?.path ?? value;
  for (final r in Role.values) {
    final home = roleHome(r);
    if ((path == home || path.startsWith('$home/')) && r != role) return null;
  }
  if (path == '/login' || path == '/forgot-password' || path == '/register' || path.startsWith('/register/')) return null;
  return value;
}

String _q(Map<String, String?> params) {
  final e = params.entries.where((e) => e.value != null && e.value!.isNotEmpty).map((e) => '${e.key}=${Uri.encodeQueryComponent(e.value!)}').join('&');
  return e.isEmpty ? '' : '?$e';
}

// ── Login ──────────────────────────────────────────────────────────────────

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.redirect, this.error});
  final String? redirect, error;
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _remember = false;
  String _status = 'idle';
  String _error = '';
  bool _unverified = false;

  @override
  void dispose() { _email.dispose(); _password.dispose(); super.dispose(); }

  Future<void> _submit() async {
    final d = ref.read(dictProvider);
    if (_email.text.trim().isEmpty || _password.text.isEmpty) return;
    setState(() { _status = 'loading'; _error = ''; _unverified = false; });
    try {
      final role = await ref.read(sessionProvider.notifier).login(_email.text.trim(), _password.text, _remember);
      if (!mounted) return;
      context.go(safeRedirect(widget.redirect, role) ?? roleHome(role));
    } catch (e) {
      final err = e is ApiError ? e : ApiError('$e');
      final data = asMap(err.data);
      if (str(data['code']) == 'EMAIL_NOT_VERIFIED') {
        final msg = d.t('auth.login.errorEmailNotValidated');
        setState(() { _status = 'error'; _unverified = true; _error = msg; });
        toast(msg, error: true, duration: const Duration(seconds: 3));
        final target = str(data['email'], _email.text.trim());
        Timer(const Duration(milliseconds: 1500), () {
          if (mounted) context.push('/register/verify${_q({'email': target, 'redirect': widget.redirect})}');
        });
        return;
      }
      final msg = err.status == 401 ? d.t('auth.login.errorInvalidCredentials') : (err.message.isNotEmpty ? err.message : d.t('auth.login.errorGeneric'));
      setState(() { _status = 'error'; _error = msg; });
      toast(msg, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final googleError = widget.error != null ? d.node('auth.google.errors.${widget.error}') : null;
    return AuthShell(maxWidth: 512, children: [
      AuthCard(children: [
        AuthTitle(d.t('auth.login.title'), sub: d.t('auth.login.subtitle')),
        if (googleError is String) ...[AuthAlert(child: Text(googleError)), const SizedBox(height: 20)],
        GoogleButton(redirect: widget.redirect, rememberMe: _remember),
        AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AuthLabel(d.t('auth.login.emailLabel'), icon: 'mail'),
          AuthInput(controller: _email, maxLength: 255, hint: d.t('auth.login.emailPlaceholder'), keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], action: TextInputAction.next),
          const SizedBox(height: 16),
          AuthLabel(d.t('auth.login.passwordLabel'), icon: 'lock', trailing: PaPressable(
            onTap: () => context.push('/forgot-password'),
            child: Text(d.t('auth.login.forgotPassword'), style: PaType.text(14, weight: FontWeight.w500, color: Pa.b700)),
          )),
          AuthInput(controller: _password, maxLength: 128, hint: d.t('auth.login.passwordPlaceholder'), password: true, autofill: const [AutofillHints.password], action: TextInputAction.done, onSubmitted: (_) => _submit()),
        ])),
        const SizedBox(height: 16),
        Align(alignment: Alignment.centerLeft, child: AuthCheck(value: _remember, onChanged: (v) => setState(() => _remember = v), label: d.t('auth.login.rememberMe'))),
        if (_status == 'error') ...[
          const SizedBox(height: 16),
          AuthAlert(tone: _unverified ? AlertTone.warn : AlertTone.error, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_error.isNotEmpty ? _error : d.t('auth.login.errorInvalidCredentials')),
            if (_unverified) Padding(
              padding: const EdgeInsets.only(top: 6),
              child: PaPressable(
                onTap: () => context.push('/register/verify${_q({'email': _email.text.trim(), 'redirect': widget.redirect})}'),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('Introdu codul de verificare acum', style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700).copyWith(decoration: TextDecoration.underline)),
                  const SizedBox(width: 6), const PaIcon('arrowRight', size: 12, color: Pa.b700, strokeWidth: 2),
                ]),
              ),
            ),
          ])),
        ],
        const SizedBox(height: 16),
        AuthButton(_status == 'loading' ? d.t('auth.login.loading') : d.t('auth.login.submit'), busy: _status == 'loading', onTap: _submit),
        const SizedBox(height: 32),
        AuthFootLink(text: d.t('auth.login.noAccount'), link: d.t('auth.login.registerLink'), onTap: () => context.push('/register${_q({'redirect': widget.redirect})}')),
      ]),
    ]);
  }
}

// ── Register: choose ───────────────────────────────────────────────────────

class RegisterChoiceScreen extends ConsumerStatefulWidget {
  const RegisterChoiceScreen({super.key, this.ref, this.redirect});
  final String? ref, redirect;
  @override
  ConsumerState<RegisterChoiceScreen> createState() => _RegisterChoiceScreenState();
}

class _RegisterChoiceScreenState extends ConsumerState<RegisterChoiceScreen> {
  Map<String, dynamic>? _check;
  @override
  void initState() {
    super.initState();
    if ((widget.ref ?? '').isNotEmpty) {
      api.get('/api/referrals/check', {'code': widget.ref}).then((r) { if (mounted) setState(() => _check = asMap(r)); }).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final codeProblem = _check != null && !truthy(_check!['valid']) ? _referralProblem(d, _check!) : null;
    Widget choice({required String icon, required Color tint, required Color fg, required Color glow, required String title, required String desc, required String cta, required Color ctaColor, required VoidCallback onTap}) =>
        PaPressable(
          onTap: onTap, scale: .99,
          child: Container(
            // .auth-choice: p-6 inside a 1px transparent border
            padding: const EdgeInsets.all(25),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(28), boxShadow: Pa.shadow),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // CSS draws a box-shadow only outside the box: the translucent tint sits on the white card, not on its glow
              Container(width: 48, height: 48, decoration: BoxDecoration(color: Color.alphaBlend(tint, Colors.white), borderRadius: BorderRadius.circular(16), boxShadow: [BoxShadow(color: glow, blurRadius: 30, spreadRadius: -8)]),
                  child: Center(child: PaIcon(icon, size: 20, color: fg, strokeWidth: 2))),
              const SizedBox(height: 24),
              Text(title, style: PaType.disp(20, height: 1.4, tracking: -.025, weight: FontWeight.w600, color: slate900)),
              const SizedBox(height: 8),
              Text(desc, style: PaType.text(14, color: slate600, height: 1.625)),
              const SizedBox(height: 32),
              Row(children: [Text(cta, style: PaType.text(14, weight: FontWeight.w600, color: ctaColor, height: 20 / 14)), const SizedBox(width: 8), PaIcon('arrowRight', size: 14, color: ctaColor, strokeWidth: 2)]),
            ]),
          ),
        );
    return AuthShell(maxWidth: 896, children: [
      if (_check != null && truthy(_check!['valid'])) ...[
        Center(child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF6EE7B7))),
          child: Row(mainAxisSize: MainAxisSize.min, children: [const PaIcon('gift', size: 16, color: Color(0xFF064E3B)), const SizedBox(width: 8), Text(d.t('auth.register.inviteBanner'), style: PaType.text(14, weight: FontWeight.w500, color: const Color(0xFF064E3B)))]),
        )),
        const SizedBox(height: 24),
      ],
      if (codeProblem != null) ...[AuthAlert(tone: AlertTone.warn, child: Text(codeProblem)), const SizedBox(height: 24)],
      PaRise(child: Column(children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: '${d.t('auth.register.title')} '),
          TextSpan(text: d.t('auth.register.titleHighlight'), style: const TextStyle(color: Pa.b700)),
        ]), textAlign: TextAlign.center, style: PaType.disp(32, height: 1, tracking: -.02)), // .auth-paper .disp{line-height:1} wins over leading-[1.02]; computed letter-spacing -0.64px
        // The compiled site applies the title's `mb-4`.
        const SizedBox(height: 16),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 512), child: Text(d.t('auth.register.subtitle'), textAlign: TextAlign.center, style: PaType.text(18, color: slate600, height: 28 / 18))),
      ])),
      const SizedBox(height: 32),
      PaRise(index: 1, child: choice(
        icon: 'user', tint: const Color(0x263B82F6), fg: Pa.b700, glow: const Color(0xCC06B6D4),
        title: d.t('auth.register.accountTitle'), desc: d.t('auth.register.accountDesc'), cta: d.t('auth.register.accountCta'), ctaColor: Pa.b800,
        onTap: () => context.push('/register/cont${_q({'ref': widget.ref, 'redirect': widget.redirect})}'),
      )),
      const SizedBox(height: 16),
      PaRise(index: 2, child: choice(
        icon: 'briefcase', tint: const Color(0x2634D399), fg: const Color(0xFF059669), glow: const Color(0xCC10B981),
        title: d.t('auth.register.orgTitle'), desc: d.t('auth.register.orgDesc'), cta: d.t('auth.register.orgCta'), ctaColor: const Color(0xFF065F46),
        onTap: () => context.push('/contact'),
      )),
      const SizedBox(height: 32),
      AuthFootLink(center: true, text: d.t('auth.register.hasAccount'), link: d.t('auth.register.loginLink'), onTap: () => context.go('/login${_q({'redirect': widget.redirect})}')),
    ]);
  }
}

String _referralProblem(Dict d, Map<String, dynamic> check) {
  if (check['reason'] == 'paused' && check['availableAgainAt'] != null) {
    final date = DateTime.tryParse(str(check['availableAgainAt']));
    final months = d.isEn
        ? ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December']
        : ['ianuarie', 'februarie', 'martie', 'aprilie', 'mai', 'iunie', 'iulie', 'august', 'septembrie', 'octombrie', 'noiembrie', 'decembrie'];
    final text = date == null ? '' : '${date.toLocal().day} ${months[date.toLocal().month - 1]}';
    return d.t('auth.register.student.referralPaused', {'date': text});
  }
  if (check['reason'] == 'closed') return d.t('auth.register.student.referralClosed');
  return check['reason'] == 'not_eligible' ? d.t('auth.register.student.referralNotEligible') : d.t('auth.register.student.referralNotFound');
}

// ── Register: the account form ─────────────────────────────────────────────

class RegisterAccountScreen extends ConsumerStatefulWidget {
  const RegisterAccountScreen({super.key, this.ref, this.redirect, this.email});
  final String? ref, redirect, email;
  @override
  ConsumerState<RegisterAccountScreen> createState() => _RegisterAccountScreenState();
}

class _RegisterAccountScreenState extends ConsumerState<RegisterAccountScreen> {
  late final _first = TextEditingController();
  late final _last = TextEditingController();
  late final _email = TextEditingController(text: widget.email ?? '');
  late final _password = TextEditingController();
  late final _confirm = TextEditingController();
  late final _code = TextEditingController(text: (widget.ref ?? '').toUpperCase());
  String _location = '';
  bool _terms = false;
  late bool _showCode = (widget.ref ?? '').isNotEmpty;
  String _status = 'idle';
  String _error = '';
  String _codeState = 'idle';
  String _codeMessage = '';
  Timer? _debounce;
  int _codeVersion = 0;
  late final _termsTap = TapGestureRecognizer()..onTap = () => context.push('/termeni');
  late final _gdprTap = TapGestureRecognizer()..onTap = () => context.push('/gdpr');

  @override
  void initState() {
    super.initState();
    for (final c in [_first, _last, _email, _password, _confirm]) { c.addListener(() => setState(() {})); }
    if (_code.text.isNotEmpty) WidgetsBinding.instance.addPostFrameCallback((_) => _checkCode());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _termsTap.dispose(); _gdprTap.dispose();
    for (final c in [_first, _last, _email, _password, _confirm, _code]) { c.dispose(); }
    super.dispose();
  }

  void _checkCode() {
    final d = ref.read(dictProvider);
    final typed = _code.text.trim();
    _debounce?.cancel();
    final v = ++_codeVersion;
    if (typed.isEmpty) { setState(() { _codeState = 'idle'; _codeMessage = ''; }); return; }
    if (!RegExp(r'^[A-Za-z0-9_-]{1,40}$').hasMatch(typed)) { setState(() { _codeState = 'invalid'; _codeMessage = d.t('auth.register.student.referralNotFound'); }); return; }
    setState(() { _codeState = 'checking'; _codeMessage = d.t('auth.register.student.referralChecking'); });
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      try {
        final r = asMap(await api.get('/api/referrals/check', {'code': typed}));
        if (!mounted || v != _codeVersion) return;
        if (truthy(r['valid'])) {
          setState(() { _codeState = 'valid'; _codeMessage = d.t('auth.register.student.referralValid'); });
        } else {
          setState(() { _codeState = 'invalid'; _codeMessage = _referralProblem(d, r); });
        }
      } catch (_) {
        if (mounted && v == _codeVersion) setState(() { _codeState = 'unknown'; _codeMessage = d.t('auth.register.student.referralCheckFailed'); });
      }
    });
  }

  bool get _codeAccepted => _codeState == 'idle' || _codeState == 'valid' || _codeState == 'unknown';
  bool get _canSubmit => _first.text.trim().isNotEmpty && _last.text.trim().isNotEmpty && _email.text.contains('@') && _password.text.length >= 8
      && _confirm.text == _password.text && _location.isNotEmpty && _terms && _codeAccepted;

  Future<void> _submit() async {
    final d = ref.read(dictProvider);
    if (!_canSubmit) return;
    setState(() { _status = 'loading'; _error = ''; });
    try {
      await api.post('/api/auth/register', {
        'firstName': _first.text.trim(), 'lastName': _last.text.trim(), 'email': _email.text, 'password': _password.text,
        'location': _location, 'agreedToTerms': true, if (_code.text.trim().isNotEmpty) 'referralCode': _code.text.trim(),
      });
      final email = _email.text.trim().toLowerCase();
      PendingVerification.value = (email, _password.text);
      toast(d.t('auth.register.student.success') == 'auth.register.student.success' ? 'Cont creat cu succes! Verifică email-ul.' : d.t('auth.register.student.success'), success: true);
      if (mounted) context.replace('/register/verify${_q({'email': email, 'flow': 'signup', 'redirect': widget.redirect})}');
    } catch (e) {
      final err = e is ApiError ? e : ApiError('$e');
      final msg = err.status == 409 ? 'Această adresă de email este deja înregistrată. Încearcă să te autentifici.'
          : (err.message.isNotEmpty && err.message != 'Something went wrong' ? err.message : d.t('auth.register.student.registrationError'));
      setState(() { _status = 'error'; _error = msg; });
      toast(msg, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final c = 'auth.register.student';
    final cities = ref.watch(citiesProvider);
    final mismatch = _confirm.text.isNotEmpty && _confirm.text != _password.text;
    return AuthShell(maxWidth: 896, children: [
      AuthBackLink(label: d.t('$c.backToSelection'), href: '/register'),
      AuthCard(children: [
        AuthTitle(d.t('$c.accountTitleGeneral'), sub: d.t('$c.accountSubtitle')),
        GoogleButton(redirect: widget.redirect, referralCode: _code.text.trim(), signup: true),
        AutofillGroup(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AuthLabel(d.t('$c.firstNameLabel'), icon: 'user'),
          AuthInput(controller: _first, hint: d.t('$c.firstNamePlaceholder'), autofill: const [AutofillHints.givenName], maxLength: 100, action: TextInputAction.next),
          const SizedBox(height: 16),
          AuthLabel(d.t('$c.lastNameLabel'), icon: 'user'),
          AuthInput(controller: _last, hint: d.t('$c.lastNamePlaceholder'), autofill: const [AutofillHints.familyName], maxLength: 100, action: TextInputAction.next),
          const SizedBox(height: 16),
          AuthLabel(d.t('profileWizard.basics.location'), icon: 'pin', required: true, formField: true),
          CustomSelect(
            size: 'sm',
            value: _location.isEmpty ? null : _location,
            options: cities.value ?? const [],
            enabled: cities.hasValue && (cities.value?.isNotEmpty ?? false),
            placeholder: cities.isLoading ? 'Se încarcă orașele...' : d.t('profileWizard.basics.locationPlaceholder'),
            onChanged: (v) => setState(() => _location = v),
          ),
          const SizedBox(height: 16),
          AuthLabel(d.t('$c.emailLabel'), icon: 'mail'),
          AuthInput(controller: _email, maxLength: 255, hint: d.t('$c.accountEmailPlaceholder'), keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email], action: TextInputAction.next),
          Padding(padding: const EdgeInsets.only(left: 4, top: 8), child: Text(d.t('$c.accountEmailHint'), style: PaType.text(14, color: slate600, height: 1.45))),
          const SizedBox(height: 16),
          AuthLabel(d.t('$c.passwordLabel'), icon: 'lock'),
          AuthInput(controller: _password, maxLength: 128, hint: d.t('$c.passwordPlaceholder'), password: true, wideLeft: true, autofill: const [AutofillHints.newPassword], action: TextInputAction.next),
          Padding(padding: const EdgeInsets.only(left: 4, top: 8), child: Text.rich(TextSpan(style: PaType.text(14, color: slate600, height: 1.45), children: [
            const TextSpan(text: 'Minim 8 caractere (o literă, o cifră și un simbol precum '),
            TextSpan(text: '- _ ! @ #', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF047857))),
            const TextSpan(text: ')'),
          ]))),
          const SizedBox(height: 16),
          AuthLabel(d.t('$c.confirmPasswordLabel'), icon: 'lock', required: true, formField: true),
          AuthInput(controller: _confirm, maxLength: 128, hint: d.t('$c.confirmPasswordPlaceholder'), password: true, wideLeft: true, autofill: const [AutofillHints.newPassword], error: mismatch,
              action: _showCode ? TextInputAction.next : TextInputAction.done, onSubmitted: _showCode ? null : (_) => _submit()),
          if (mismatch) Padding(padding: const EdgeInsets.only(left: 4, top: 6), child: Text(d.t('$c.passwordMismatch'), style: PaType.text(13, color: const Color(0xFFE11D48)))),
        ])),
        const SizedBox(height: 16),
        if (!_showCode)
          Align(alignment: Alignment.centerLeft, child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: AuthGhostButton('Ai un cod de recomandare de la un coleg?', icon: 'tag', color: slate900, onTap: () => setState(() => _showCode = true)),
          )),
        ExpandableSection(
          open: _showCode,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const PaIcon('gift', size: 14, color: Color(0xFF065F46)),
              const SizedBox(width: 6),
              Expanded(child: Text('Cod Recomandare (Bonus +15 credite)', style: PaType.text(14, weight: FontWeight.w500, color: const Color(0xFF065F46)))),
              if ((widget.ref ?? '').isEmpty || _codeState == 'invalid')
                AuthGhostButton('Anulează', small: true, color: slate900, onTap: () { _code.clear(); _checkCode(); setState(() => _showCode = false); }),
            ]),
            const SizedBox(height: 8),
            AuthInput(controller: _code, hint: 'Ex: ALEX-123', leadingIcon: 'tag', uppercase: true, error: _codeState == 'invalid', ok: _codeState == 'valid', action: TextInputAction.done, onSubmitted: (_) => _submit(),
                onChanged: (v) { final up = v.toUpperCase(); if (up != v) _code.value = _code.value.copyWith(text: up); _checkCode(); }),
            if (_codeMessage.isNotEmpty) Padding(
              padding: const EdgeInsets.only(left: 4, top: 8),
              child: Row(children: [
                if (_codeState == 'invalid') const Padding(padding: EdgeInsets.only(right: 6), child: PaIcon('alertCircle', size: 14, color: Color(0xFFB91C1C), strokeWidth: 2)),
                if (_codeState == 'valid') const Padding(padding: EdgeInsets.only(right: 6), child: PaIcon('fiCheck', size: 14, color: Color(0xFF047857), strokeWidth: 2)),
                Expanded(child: Text(_codeMessage, style: PaType.text(14, color: _codeState == 'invalid' ? const Color(0xFFB91C1C) : _codeState == 'valid' ? const Color(0xFF047857) : slate600))),
              ]),
            ),
            if (_codeState != 'invalid') Padding(padding: const EdgeInsets.only(left: 4, top: 8), child: Text('🎁 ${d.t('$c.referralHint')}', style: PaType.text(14, color: slate600, height: 1.45))),
          ]),
        ),
        const SizedBox(height: 16),
        PaPressable(
          onTap: () => setState(() => _terms = !_terms),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.curve,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: _terms ? const Color(0xFFECFDF5) : Colors.white, borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _terms ? const Color(0xFF6EE7B7) : const Color(0xFFCBD5E1))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              AnimatedContainer(
                duration: Motion.of(context, Motion.fast), curve: Motion.curve, width: 24, height: 24, margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(color: _terms ? const Color(0xFF059669) : Colors.white, borderRadius: BorderRadius.circular(6), border: Border.all(color: _terms ? const Color(0xFF10B981) : const Color(0xFF94A3B8), width: 2)),
                child: MorphIcon(child: _terms ? const Center(key: ValueKey('on'), child: PaIcon('fiCheck', size: 14, color: Colors.white, strokeWidth: 3)) : const SizedBox.shrink(key: ValueKey('off'))),
              ),
              const SizedBox(width: 16),
              Expanded(child: Text.rich(TextSpan(style: PaType.text(14, color: slate700, height: 1.625), children: [
                TextSpan(text: '${d.t('$c.termsPrefix')} '),
                TextSpan(text: d.t('$c.termsLink'), style: const TextStyle(color: Pa.b700, decoration: TextDecoration.underline, decorationColor: Pa.b700), recognizer: _termsTap),
                TextSpan(text: ' ${d.t('$c.termsMiddle')} '),
                TextSpan(text: d.t('$c.gdprLink'), style: const TextStyle(color: Pa.b700, decoration: TextDecoration.underline, decorationColor: Pa.b700), recognizer: _gdprTap),
                TextSpan(text: d.t('$c.gdprSuffix')),
              ]))),
            ]),
          ),
        ),
        if (_status == 'error') ...[
          const SizedBox(height: 16),
          AuthAlert(child: Row(children: [
            Expanded(child: Text(_error)),
            if (_error.contains('deja înregistrată')) PaPressable(
              onTap: () => context.go('/login'),
              child: Container(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6), decoration: BoxDecoration(color: const Color(0xFFD1FAE5), borderRadius: BorderRadius.circular(12)),
                  child: Text('Login', style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF064E3B)))),
            ),
          ])),
        ],
        const SizedBox(height: 16),
        AuthButton(_status == 'loading' ? d.t('$c.registeringBtn') : d.t('$c.registerBtn'), busy: _status == 'loading', onTap: _canSubmit ? _submit : null),
        const SizedBox(height: 16),
        AuthFootLink(center: true, text: d.t('$c.hasAccount'), link: d.t('$c.loginLink'), onTap: () => context.go('/login${_q({'redirect': widget.redirect})}')),
      ]),
    ]);
  }
}

/// sessionStorage "pendingEmailVerification": the address and password just registered, so the code
/// screen only asks for the code.
class PendingVerification {
  static (String, String)? value;
}

// ── Verify email ───────────────────────────────────────────────────────────

class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key, this.email, this.flow, this.redirect});
  final String? email, flow, redirect;
  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  late final _email = TextEditingController(text: widget.email ?? '');
  final _password = TextEditingController();
  final _digits = List.generate(6, (_) => TextEditingController());
  final _nodes = List.generate(6, (_) => FocusNode());
  bool _registration = false;
  String _status = 'idle';
  String _error = '';
  bool _mismatch = false;
  int _cooldown = 0;
  bool _resending = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final pending = PendingVerification.value;
    if (widget.flow == 'signup' && pending != null && pending.$1.toLowerCase() == (widget.email ?? '').toLowerCase()) {
      _password.text = pending.$2;
      _registration = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _nodes.first.requestFocus());
    }
    _email.addListener(() => setState(() {}));
    _password.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose(); _password.dispose();
    for (final c in _digits) { c.dispose(); }
    for (final n in _nodes) { n.dispose(); }
    super.dispose();
  }

  String get _code => _digits.map((c) => c.text).join();

  Future<void> _verify() async {
    final d = ref.read(dictProvider);
    final code = _code.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6 || _email.text.trim().isEmpty || _password.text.isEmpty || _status == 'loading') return;
    setState(() { _status = 'loading'; _error = ''; _mismatch = false; });
    try {
      await api.post('/api/auth/verify-email', {'email': _email.text.trim(), 'code': code, 'password': _password.text});
      if (_registration) PendingVerification.value = null;
      if (mounted) setState(() => _status = 'success');
    } catch (e) {
      final err = e is ApiError ? e : ApiError('$e');
      final msg = err.message.isNotEmpty && err.message != 'Something went wrong' ? err.message : d.t('auth.verify.invalidCode');
      setState(() { _status = 'error'; _mismatch = err.code == 'VERIFICATION_PASSWORD_MISMATCH'; _error = msg; });
      toast(msg, error: true);
    }
  }

  void _onDigit(int i, String value) {
    final digits = value.replaceAll(RegExp(r'\D'), '');
    if (digits.isEmpty) { _digits[i].text = ''; setState(() {}); return; }
    final inserted = digits.substring(0, digits.length.clamp(0, 6 - i));
    for (var k = 0; k < inserted.length; k++) {
      _digits[i + k].text = inserted[k];
    }
    final focus = (i + inserted.length).clamp(0, 5);
    _nodes[focus].requestFocus();
    setState(() {});
    if (_code.length == 6) _verify();
  }

  Future<void> _resend() async {
    final d = ref.read(dictProvider);
    if (_email.text.trim().isEmpty || _cooldown > 0 || _resending) return;
    setState(() { _resending = true; _error = ''; });
    try {
      await api.post('/api/auth/resend-verification', {'email': _email.text.trim()});
      toast(d.t('forgotPassword.codeResent'), success: true);
      if (mounted) setState(() => _cooldown = 60);
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return t.cancel();
        setState(() => _cooldown = _cooldown > 0 ? _cooldown - 1 : 0);
        if (_cooldown == 0) t.cancel();
      });
    } catch (e) {
      toast(errorText(e, d.t('auth.verify.resendFailed')), error: true);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final loginHref = '/login${_q({'redirect': widget.redirect})}';
    if (_status == 'success') {
      return AuthShell(children: [AuthSuccessCard(title: d.t('auth.verify.successTitle'), text: d.t('auth.verify.verifiedAccount'), actionLabel: d.t('auth.verify.goToLogin'), onAction: () => context.go(loginHref))]);
    }
    final canSubmit = _code.length == 6 && _email.text.trim().isNotEmpty && _password.text.isNotEmpty;
    return AuthShell(children: [
      AuthBackLink(label: d.t('auth.verify.backToRegister'), href: '/register', gap: 24),
      AuthCard(children: [
        AuthTitle(d.t('auth.verify.title'), sub: d.t('auth.verify.description'), center: true, gradientTitle: true),
        if (!_registration) ...[
          AuthLabel(d.t('auth.verify.email'), inline: true),
          AuthInput(controller: _email, maxLength: 255, hint: 'nume@exemplu.ro', keyboard: TextInputType.emailAddress, leadingIcon: 'mail', tall: true, action: TextInputAction.next),
          const SizedBox(height: 16),
        ],
        Center(child: Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(d.t('auth.verify.code'), style: PaType.text(14, weight: FontWeight.w500, color: slate900, height: 20 / 14)))),
        LayoutBuilder(builder: (context, row) {
        final width = (row.maxWidth + 16).clamp(0.0, 256.0);
        final side = ((width - 5 * 8) / 6).clamp(0.0, 36.0);
        return SizedBox(height: 48, child: OverflowBox(minWidth: width, maxWidth: width, child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < 6; i++) Padding(
            padding: EdgeInsets.only(left: i == 0 ? 0 : 8),
            // .ui-control h-9 w-9 p-0: 36 wide, the 48 minimum of .auth-paper .ui-control tall
            child: AnimatedBuilder(
              animation: _nodes[i],
              builder: (context, _) => Container(
                width: side, height: 48,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(i == 0 ? 12 : 14),
                    border: Border.all(color: _nodes[i].hasFocus ? const Color(0xFF3B82F6) : Pa.b200)),
                child: Center(child: KeyboardListener(
                  focusNode: FocusNode(skipTraversal: true),
                  onKeyEvent: (e) {
                    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.backspace && _digits[i].text.isEmpty && i > 0) _nodes[i - 1].requestFocus();
                  },
                  child: TextField(
                    controller: _digits[i], focusNode: _nodes[i], enabled: _status != 'loading',
                    keyboardType: TextInputType.number, textAlign: TextAlign.center, maxLength: 6,
                    autofillHints: i == 0 ? const [AutofillHints.oneTimeCode] : null,
                    textInputAction: _registration ? TextInputAction.done : TextInputAction.next,
                    onSubmitted: _registration ? (_) => _verify() : null,
                    onChanged: (v) => _onDigit(i, v),
                    style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF1E293B), height: 20 / 14),
                    decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none, counterText: ''),
                  ),
                )),
              ),
            ),
          ),
        ])));
        }),
        if (!_registration) ...[
          const SizedBox(height: 16),
          AuthLabel(d.t('auth.verify.password'), inline: true),
          AuthInput(controller: _password, maxLength: 128, password: true, lockIcon: true, autofill: const [AutofillHints.password], action: TextInputAction.done, onSubmitted: (_) => _verify()),
        ],
        if (_status == 'error') ...[
          const SizedBox(height: 16),
          AuthAlert(child: Text.rich(TextSpan(children: [
            TextSpan(text: _error),
            if (_mismatch) ...[
              const TextSpan(text: ' '),
              WidgetSpan(child: PaPressable(onTap: () => context.push('/forgot-password'), child: Text('Am uitat parola', style: PaType.text(14, weight: FontWeight.w500, color: const Color(0xFF9F1239)).copyWith(decoration: TextDecoration.underline)))),
            ],
          ]))),
        ],
        if (!_registration) ...[
          const SizedBox(height: 16),
          AuthButton(_status == 'loading' ? d.t('auth.verify.verifying') : d.t('auth.verify.verify'), busy: _status == 'loading', onTap: canSubmit ? _verify : null),
        ],
        const SizedBox(height: 24),
        Center(child: AuthGhostButton(
          _cooldown > 0 ? d.t('auth.verify.resendIn').replaceAll('{seconds}', '$_cooldown') : _resending ? d.t('auth.verify.resending') : d.t('auth.verify.resend'),
          icon: 'refresh',
          onTap: _resending || _cooldown > 0 || _email.text.trim().isEmpty ? null : _resend,
        )),
      ]),
    ]);
  }
}

// ── Forgot password ────────────────────────────────────────────────────────

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key, this.from, this.email});
  final String? from, email;
  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  late final _email = TextEditingController(text: widget.email ?? '');
  final _code = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  int _step = 1;
  String _status = 'idle';
  String _error = '';
  bool _resending = false;

  bool get _fromSettings => widget.from == 'settings';
  String get _back => _fromSettings ? '/settings/change-password' : '/login';

  @override
  void dispose() {
    _email.dispose();
    _code.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final d = ref.read(dictProvider);
    if (_email.text.trim().isEmpty) return;
    setState(() { _status = 'loading'; _error = ''; });
    try {
      await api.post('/api/auth/forgot-password', {'email': _email.text});
      if (mounted) setState(() { _step = 2; _status = 'idle'; _error = ''; });
      toast(d.t('forgotPassword.codeSent'), success: true);
    } catch (e) {
      final msg = errorText(e, d.t('forgotPassword.sendCodeFailed'));
      setState(() { _status = 'error'; _error = msg; });
      toast(msg, error: true);
    }
  }

  Future<void> _resend() async {
    final d = ref.read(dictProvider);
    if (_email.text.isEmpty) { toast(d.t('forgotPassword.emailRequired'), error: true); return; }
    setState(() => _resending = true);
    try {
      await api.post('/api/auth/forgot-password', {'email': _email.text});
      _code.clear();
      toast(d.t('forgotPassword.codeResent'), success: true);
    } catch (e) {
      toast(errorText(e, d.t('forgotPassword.resendCodeFailed')), error: true);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _reset() async {
    final d = ref.read(dictProvider);
    final code = _code.text.replaceAll(RegExp(r'\D'), '');
    if (code.length != 6) {
      final msg = d.t('forgotPassword.codeLength');
      setState(() { _status = 'error'; _error = msg; });
      toast(msg, error: true);
      return;
    }
    if (_new.text != _confirm.text) {
      final msg = d.t('forgotPassword.passwordsMismatch');
      setState(() { _status = 'error'; _error = msg; });
      toast(msg, error: true);
      return;
    }
    setState(() { _status = 'loading'; _error = ''; });
    try {
      await api.post('/api/auth/reset-password', {'email': _email.text, 'code': code, 'newPassword': _new.text});
      if (mounted) setState(() { _status = 'success'; _error = ''; });
      toast(d.t('forgotPassword.resetSuccess'), success: true);
      Timer(const Duration(milliseconds: 2500), () { if (mounted) context.go(_back); });
    } catch (e) {
      final msg = errorText(e, d.t('forgotPassword.resetFailed'));
      setState(() { _status = 'error'; _error = msg; });
      toast(msg, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    if (_status == 'success') {
      return AuthShell(children: [AuthSuccessCard(title: d.t('forgotPassword.passwordUpdated'), text: d.t('forgotPassword.passwordUpdatedHint'), actionLabel: d.t('forgotPassword.backToLogin'), onAction: () => context.go(_back))]);
    }
    return AuthShell(children: [
      Align(alignment: Alignment.centerLeft, child: Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 23),
        child: PaPressable(
          onTap: () => context.canPop() ? context.pop() : context.go(_back),
          // React: the arrow and the label are two spans with `gap-2`.
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(width: 15, child: Text('←', style: PaType.text(14, weight: FontWeight.w500, color: slate600))),
            const SizedBox(width: 8),
            Flexible(child: Text(_fromSettings ? d.t('forgotPassword.backToSettings') : d.t('forgotPassword.backToLoginLower'), style: PaType.text(14, weight: FontWeight.w500, color: slate600))),
          ]),
        ),
      )),
      // The switcher clips to its own box: it gets the gutters and room below, so the card keeps its shadow.
      Bleed(by: 16, child: DirectionalSwitcher(index: _step, child: Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 40), child: AuthCard(children: [
        Padding(padding: const EdgeInsets.only(bottom: 8), child: AuthTitle(_step == 1 ? d.t('forgotPassword.resetPassword') : d.t('forgotPassword.enterCode'),
            sub: _step == 1 ? d.t('forgotPassword.emailPrompt') : d.t('forgotPassword.codeSentTo', {'email': _email.text}))),
        if (_step == 1) ...[
          AuthLabel(d.t('forgotPassword.emailAddress'), inline: true),
          AuthInput(controller: _email, maxLength: 255, hint: 'nume@exemplu.ro', keyboard: TextInputType.emailAddress, leadingIcon: 'mail', tall: true, autofill: const [AutofillHints.email], onSubmitted: (_) => _sendCode()),
        ] else ...[
          Center(child: Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(d.t('forgotPassword.codeLabel'), style: PaType.text(14, weight: FontWeight.w500, color: slate900, height: 20 / 14)))),
          AuthInput(controller: _code, hint: '123456', keyboard: TextInputType.number, textAlign: TextAlign.center, tall: true, maxLength: 6, autofill: const [AutofillHints.oneTimeCode], action: TextInputAction.next,
              onChanged: (v) { final clean = v.replaceAll(RegExp(r'\D'), ''); if (clean != v) _code.text = clean; }),
          const SizedBox(height: 8),
          Center(child: AuthGhostButton(_resending ? d.t('forgotPassword.resending') : d.t('forgotPassword.codeNotReceived'), color: slate900, onTap: _resending ? null : _resend)),
          const SizedBox(height: 24),
          AuthLabel(d.t('common.newPassword'), inline: true),
          AuthInput(controller: _new, maxLength: 128, hint: '••••••••', password: true, lockIcon: true, autofill: const [AutofillHints.newPassword], action: TextInputAction.next),
          Padding(padding: const EdgeInsets.only(left: 4, top: 8), child: Text.rich(TextSpan(style: PaType.text(14, color: slate600, height: 1.45), children: [
            const TextSpan(text: '🔒 Minim 8 caractere (o literă, o cifră și un simbol precum '),
            TextSpan(text: '- _ ! @ #', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF047857))),
            const TextSpan(text: ')'),
          ]))),
          const SizedBox(height: 16),
          AuthLabel(d.t('forgotPassword.confirmPassword'), inline: true),
          AuthInput(controller: _confirm, maxLength: 128, hint: '••••••••', password: true, lockIcon: true, autofill: const [AutofillHints.newPassword], action: TextInputAction.done, onSubmitted: (_) { if (_status != 'loading') _reset(); }),
        ],
        if (_error.isNotEmpty) ...[
          const SizedBox(height: 16),
          AuthAlert(child: Text(_error)),
        ],
        const SizedBox(height: 24),
        AuthButton(_status == 'loading' ? d.t('common.processing') : _step == 1 ? d.t('forgotPassword.sendResetCode') : d.t('forgotPassword.updatePassword'),
            arrow: false, busy: _status == 'loading', onTap: _step == 1 ? _sendCode : _reset),
      ])))),
    ]);
  }
}

/// The last-signed-in address, kept for convenience between launches.
Future<void> rememberEmail(String email) async {
  try { (await SharedPreferences.getInstance()).setString('cvisor:last_email', email); } catch (_) {}
}
