import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/api/api.dart';
import '../../core/environment.dart';
import '../../core/google_identity.dart';
import '../../core/i18n.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/overlays.dart';
import 'auth_screens.dart' show safeRedirect;

final _providers = FutureProvider(
  (ref) async => asMap(await api.get('/api/auth/providers')),
);

class GoogleButton extends ConsumerStatefulWidget {
  const GoogleButton({
    super.key,
    this.redirect,
    this.referralCode,
    this.signup = false,
    this.rememberMe = false,
  });
  final String? redirect, referralCode;
  final bool signup, rememberMe;
  @override
  ConsumerState<GoogleButton> createState() => _GoogleButtonState();
}

class _GoogleButtonState extends ConsumerState<GoogleButton> {
  bool _busy = false;
  Future<void> _signIn(Map<String, dynamic> providers) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (kIsWeb) {
        // Reuse the site's HttpOnly-cookie OAuth flow; return to this hosted Flutter application.
        final base = Uri.base;
        final returnTo = '${base.path}#${widget.redirect ?? '/app'}';
        final url =
            Uri.parse('${AppEnvironment.current.api}/api/auth/oauth/google')
                .replace(
                  queryParameters: {
                    'redirect': returnTo,
                    'remember': widget.rememberMe ? '1' : '0',
                    'intent': widget.signup ? 'signup' : 'login',
                    if (widget.referralCode?.isNotEmpty == true)
                      'ref': widget.referralCode!,
                  },
                );
        if (!await launchUrl(url, webOnlyWindowName: '_self')) {
          throw StateError('Google nu a putut fi deschis.');
        }
        return;
      }
      final clientId = str(providers['googleServerClientId']);
      if (clientId.isEmpty) {
        throw StateError('Google nu este configurat pe server.');
      }
      final token = await nativeGoogleIdToken(clientId);
      if (!mounted) return;
      final response = asMap(
        await api.post('/api/auth/google/native', {
          'idToken': token,
          'rememberMe': widget.rememberMe,
          if (widget.referralCode?.isNotEmpty == true)
            'referralCode': widget.referralCode,
        }),
      );
      if (!mounted) return;
      await ref.read(sessionProvider.notifier).adopt(response);
      if (!mounted) return;
      final role = ref.read(sessionProvider).user?.role;
      if (role == null) throw StateError('Sesiunea nu a putut fi deschisă.');
      context.go(safeRedirect(widget.redirect, role) ?? roleHome(role));
    } on GoogleSignInException catch (e) {
      if (e.code != GoogleSignInExceptionCode.canceled) {
        toast('Google nu a putut fi deschis. Încearcă din nou.', error: true);
      }
    } catch (e) {
      toast(e is ApiError ? e.message : '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()..onTap = () => context.push('/termeni');
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()..onTap = () => context.push('/gdpr');

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  // GoogleSignInButton.tsx: a full-width pill, the terms line (sign-up) and the "or with email" rule, spaced 12px apart.
  @override
  Widget build(BuildContext context) {
    if (!kIsWeb &&
        defaultTargetPlatform == TargetPlatform.iOS &&
        const String.fromEnvironment('GOOGLE_IOS_CLIENT_ID').isEmpty) {
      return const SizedBox.shrink();
    }
    final providers = ref.watch(_providers).value ?? const <String, dynamic>{};
    if (!truthy(providers[kIsWeb ? 'google' : 'googleNative'])) {
      return const SizedBox.shrink();
    }
    final d = ref.watch(dictProvider);
    const slate200 = Color(0xFFE2E8F0), slate300 = Color(0xFFCBD5E1), slate400 = Color(0xFF94A3B8), slate500 = Color(0xFF64748B), slate800 = Color(0xFF1E293B);
    final link = PaType.text(12, color: Pa.b700, height: 1.625).copyWith(decoration: TextDecoration.underline, decorationColor: Pa.b700);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PaPressable(
            onTap: _busy ? null : () => _signIn(providers),
            semanticLabel: d.t('auth.google.continue'),
            scale: 1,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: slate300),
                boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _busy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : SvgPicture.asset('assets/images/google-mark.svg', width: 18, height: 18),
                  const SizedBox(width: 12),
                  Text(d.t('auth.google.continue'), style: PaType.text(14, weight: FontWeight.w600, color: slate800, height: 20 / 14)),
                ],
              ),
            ),
          ),
          if (widget.signup) ...[
            const SizedBox(height: 12),
            Text.rich(
              TextSpan(style: PaType.text(12, color: slate500, height: 1.625), children: [
                TextSpan(text: '${d.t('auth.google.termsPrefix')} '),
                TextSpan(text: d.t('auth.google.terms'), style: link, recognizer: _termsTap),
                TextSpan(text: ' ${d.t('auth.google.and')} '),
                TextSpan(text: d.t('auth.google.privacy'), style: link, recognizer: _privacyTap),
                const TextSpan(text: '.'),
              ]),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: Container(height: 1, color: slate200)),
            const SizedBox(width: 12),
            Text(
              (widget.signup ? d.t('auth.google.orEmailSignup') : d.t('auth.google.orEmailLogin')).toUpperCase(),
              style: PaType.text(12, weight: FontWeight.w600, color: slate400, height: 16 / 12, tracking: 0.6),
            ),
            const SizedBox(width: 12),
            Expanded(child: Container(height: 1, color: slate200)),
          ]),
        ],
      ),
    );
  }
}
