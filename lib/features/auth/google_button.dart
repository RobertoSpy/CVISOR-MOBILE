import 'dart:async';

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
import 'auth_ui.dart' show AuthAlert;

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
  /// Dictionary key under `auth.google.errors.*` so switching RO/EN updates the alert cleanly.
  String? _errorKey;
  /// Fallback verbatim error message when the API returns a custom error outside the known codes.
  String? _errorText;

  static String? _codeToKey(String code) => switch (code.toUpperCase()) {
    'GOOGLE_ROLE' => 'google_role',
    'GOOGLE_UNAVAILABLE' => 'google_unavailable',
    'GOOGLE_EXPIRED' => 'google_expired',
    'GOOGLE_CANCELLED' => 'google_cancelled',
    'GOOGLE_INVALID_TOKEN' || 'GOOGLE_FAILED' => 'google_failed',
    _ => null,
  };

  static bool _isAndroidConfigOrReauthError(GoogleSignInException e) {
    final desc = (e.description ?? '').toLowerCase();
    return desc.contains('reauth') ||
        desc.contains('[16]') ||
        desc.contains('[10]') ||
        desc.contains('developer') ||
        desc.contains('unregistered') ||
        desc.contains('client') ||
        desc.contains('config');
  }

  String? _resolveError(Dict d) {
    if (_errorKey != null) {
      final translated = d.node('auth.google.errors.$_errorKey');
      if (translated is String && translated.isNotEmpty) return translated;
    }
    if (_errorText != null && _errorText!.isNotEmpty) return _errorText;
    return null;
  }

  void _showError({String? key, String? text}) {
    final d = ref.read(dictProvider);
    if (mounted) {
      setState(() {
        _errorKey = key;
        _errorText = text;
      });
    }
    final resolved = key != null && d.node('auth.google.errors.$key') is String
        ? d.t('auth.google.errors.$key')
        : (text ?? d.t('auth.google.errors.google_failed'));
    toast(resolved, error: true, duration: const Duration(seconds: 4));
  }

  Future<void> _signIn(Map<String, dynamic> providers) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _errorKey = null;
      _errorText = null;
    });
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
          _showError(key: 'google_unavailable');
        }
        return;
      }
      final clientId = str(providers['googleServerClientId']);
      if (clientId.isEmpty) {
        _showError(key: 'google_unavailable');
        return;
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
      if (role == null) {
        _showError(key: 'google_failed');
        return;
      }
      context.go(safeRedirect(widget.redirect, role) ?? roleHome(role));
    } on GoogleSignInException catch (e) {
      // Android Credential Manager maps `[16] Account reauth failed` (e.g. unregistered SHA-1
      // on Google Cloud Console) to `GoogleSignInExceptionCode.canceled`. Never swallow errors
      // silently — match React's inline alert for both genuine cancel and failure.
      if (e.code == GoogleSignInExceptionCode.canceled && !_isAndroidConfigOrReauthError(e)) {
        _showError(key: 'google_cancelled');
      } else {
        _showError(key: 'google_failed');
      }
    } on ApiError catch (e) {
      // Clear cached Google selection so the user can pick a different (student) account next time.
      unawaited(forgetGoogleAccount());
      final mapped = _codeToKey(e.code ?? str(asMap(e.data)['code']));
      if (mapped != null) {
        _showError(key: mapped);
      } else if (e.status == 403 && e.message.toLowerCase().contains('google')) {
        _showError(key: 'google_role');
      } else {
        _showError(text: e.message.isNotEmpty ? e.message : null, key: e.message.isEmpty ? 'google_failed' : null);
      }
    } catch (e) {
      unawaited(forgetGoogleAccount());
      final msg = '$e'.replaceFirst('Bad state: ', '').trim();
      _showError(text: msg.isNotEmpty ? msg : null, key: msg.isEmpty ? 'google_failed' : null);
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

  // GoogleSignInButton.tsx + login/page.tsx: inline rose-50 alert above the pill, terms line (sign-up) and "or with email" rule.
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
    final inlineError = _resolveError(d);
    const slate200 = Color(0xFFE2E8F0), slate300 = Color(0xFFCBD5E1), slate400 = Color(0xFF94A3B8), slate500 = Color(0xFF64748B), slate800 = Color(0xFF1E293B);
    final link = PaType.text(12, color: Pa.b700, height: 1.625).copyWith(decoration: TextDecoration.underline, decorationColor: Pa.b700);
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (inlineError != null) ...[
            AuthAlert(child: Text(inlineError)),
            const SizedBox(height: 16),
          ],
          PaPressable(
            onTap: _busy ? null : () => _signIn(providers),
            semanticLabel: d.t('auth.google.continue'),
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
            // text-xs leading-relaxed: 19.5px lines, which a plain Text would round up to 20.
            CssText('',
              style: PaType.text(12, color: slate500, height: 1.625),
              spans: [
                TextSpan(text: '${d.t('auth.google.termsPrefix')} '),
                TextSpan(text: d.t('auth.google.terms'), style: link, recognizer: _termsTap),
                TextSpan(text: ' ${d.t('auth.google.and')} '),
                TextSpan(text: d.t('auth.google.privacy'), style: link, recognizer: _privacyTap),
                const TextSpan(text: '.'),
              ],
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
