import 'dart:convert';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../core/exports/files.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';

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
import 'settings_home.dart' show sessionsKey;
import '../../core/ui/motion.dart';

// The /settings/<section> pages (SettingsStandalonePage and its children).

const _slate900 = Color(0xFF0F172A), _slate700 = Color(0xFF334155), _slate600 = Color(0xFF475569), _slate500 = Color(0xFF64748B);
const _slate200 = Color(0xFFE2E8F0), _slate100 = Color(0xFFF1F5F9);

/// SettingsStandalonePage: back to /settings, the title, the subtitle and one `.card.pad`.
/// For the admin account the web renders it in the public look instead (AdminShell content="nx"):
/// ambient glows, a back pill, a 30px title and one `.ui-card` with 24px padding.
class _Standalone extends ConsumerWidget {
  const _Standalone({required this.title, this.subtitle, required this.child});
  final String title;
  final String? subtitle;
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(sessionProvider).user?.role == Role.admin) return _AdminStandalone(title: title, subtitle: subtitle, child: child);
    return PaPage(narrow: true, children: [
      Row(children: [
        const PaBack(href: '/settings'),
        const SizedBox(width: 12),
        Expanded(child: Text(title, style: PaType.stitle)),
      ]),
      if (subtitle != null) CssText(subtitle!, style: PaType.sub.copyWith(fontSize: 14)),
      PaCard(pad: true, child: child),
    ]);
  }
}

class _AdminStandalone extends StatelessWidget {
  const _AdminStandalone({required this.title, this.subtitle, required this.child});
  final String title;
  final String? subtitle;
  final Widget child;

  // A radial light that fades out at 68% of the corner distance, softened by blur-3xl (64px).
  static Widget _glow(Color c) => ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
        child: DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(radius: .7071, colors: [c, c.withValues(alpha: 0)], stops: const [0, .68]))), // CSS `circle` reaches the farthest corner
      );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 768;
    return Stack(children: [
      // `fixed inset-0`: positioned against the viewport; the page body starts under the 64px header.
      Positioned.fill(child: IgnorePointer(child: ClipRect(child: Stack(clipBehavior: Clip.none, children: [
        Positioned(left: -192, top: -256 - 64, width: 736, height: 736, child: _glow(const Color(0x3D3B82F6))),
        Positioned(right: -224, top: 96 - 64, width: 672, height: 672, child: _glow(const Color(0x2E10B981))),
      ])))),
      PaPage(narrow: true, gap: 0, padding: EdgeInsets.fromLTRB(32, 16, 32, 120 + MediaQuery.paddingOf(context).bottom), children: [
        // PageHeader: pt-6, the back link on its own row, 16 gap, then the title block.
        const SizedBox(height: 24),
        Align(alignment: Alignment.centerLeft, child: PaPressable(
          onTap: () => context.canPop() ? context.pop() : context.go('/settings'),
          scale: .97,
          semanticLabel: 'Înapoi',
          child: Container(
            height: 46,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: _slate200),
                boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))]),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              // BackLink: the arrow in a 24px white circle (border-slate-100, shadow-sm), RiArrowLeftLine h-3.5 text-blue-600
              Container(width: 24, height: 24, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFF1F5F9)),
                      boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
                  child: const Center(child: PaIcon('arrowLeft', size: 14, color: Pa.b600, strokeWidth: 2))),
              const SizedBox(width: 8),
              Text('Înapoi', style: PaType.text(14, weight: FontWeight.w600, color: _slate900, height: 20 / 14)),
            ]),
          ),
        )),
        const SizedBox(height: 16),
        Text(title, style: PaType.disp(wide ? 44 : 30, height: wide ? 1.05 : 36 / 30)),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!, style: PaType.text(wide ? 16 : 14, color: _slate600, height: 1.625)),
        ],
        const SizedBox(height: 32),
        Container(padding: EdgeInsets.all(wide ? 40 : 24), decoration: _uiCard(), child: child),
      ]),
    ]);
  }
}

/// `.ui-card`: white, slate-200 border, radius 16.
/// `.ui-card`: white, 1px slate-200, radius 20, a hairline plus a soft lift. Tinted variants (alerts, hints) keep 16 and no shadow.
BoxDecoration _uiCard({Color border = _slate200, Color color = Colors.white}) => color == Colors.white && border == _slate200
    ? BoxDecoration(color: color, borderRadius: BorderRadius.circular(20), border: Border.all(color: border), boxShadow: const [
        BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
        BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
      ])
    : BoxDecoration(color: color, borderRadius: BorderRadius.circular(16), border: Border.all(color: border));

Widget _alert(String text, {required bool ok}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: _uiCard(color: ok ? const Color(0xFFECFDF5) : const Color(0xFFFEF2F2), border: ok ? const Color(0xFFA7F3D0) : const Color(0xFFFECACA)),
      child: Text(text, style: PaType.text(14, weight: FontWeight.w700, color: ok ? const Color(0xFF065F46) : const Color(0xFFB91C1C))),
    );

// ── /settings/change-password ───────────────────────────────────────────────

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends ConsumerState<ChangePasswordScreen> {
  final _cur = TextEditingController(), _new = TextEditingController(), _conf = TextEditingController();
  final _visible = <int>{};
  bool _loading = false;
  String _error = '', _success = '';

  @override
  void dispose() { _cur.dispose(); _new.dispose(); _conf.dispose(); super.dispose(); }

  Future<void> _submit(Dict d) async {
    setState(() { _error = ''; _success = ''; });
    if (_new.text != _conf.text) { setState(() => _error = d.t('common.passwordsMismatch')); return; }
    setState(() => _loading = true);
    try {
      final res = asMap(await api.post('/api/auth/change-password', {'currentPassword': _cur.text, 'newPassword': _new.text, 'confirmPassword': _conf.text}));
      if (mounted) setState(() { _success = str(res['message']).isNotEmpty ? str(res['message']) : d.t('common.passwordChanged'); });
      _cur.clear(); _new.clear(); _conf.clear();
      // The server ends the session after a password change.
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      if (!mounted) return;
      final router = GoRouter.of(context);
      ref.read(sessionProvider.notifier).clear();
      await api.tokens.clear();
      router.go('/login');
    } catch (e) {
      setState(() => _error = e is ApiError && e.message.isNotEmpty ? e.message : d.t('common.passwordChangeFailed'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _field(Dict d, int i, String label, TextEditingController c, Iterable<String> autofill, {String? help, VoidCallback? onDone}) {
    final shown = _visible.contains(i);
    // FormField + PasswordInput on the web: 14/600 gray-700 label with a 6px red-400 dot, then a 36px slate-200 pill.
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 6),
        child: Row(children: [
          const PaIcon('lock', size: 14, color: _slate500), const SizedBox(width: 6),
          Text(label, style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF374151), height: 20 / 14)),
          const SizedBox(width: 6),
          Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFF87171), shape: BoxShape.circle)),
        ]),
      ),
      SizedBox(
        height: 36,
        child: Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))],
            ),
            padding: const EdgeInsets.only(left: 20, right: 56),
            alignment: Alignment.center,
            child: TextField(
              controller: c, obscureText: !shown, autofillHints: autofill,
              // Enter moves to the next field; on the last one it sends the form, as the web's <form> does.
              textInputAction: onDone == null ? TextInputAction.next : TextInputAction.done,
              onSubmitted: onDone == null ? null : (_) => onDone(),
              style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF1E293B), height: 20 / 14),
              decoration: const InputDecoration(isCollapsed: true, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
            ),
          )),
          Positioned(right: 8, top: -4, child: ExcludeFocusTraversal(child: SizedBox(width: 44, height: 44, child: PressScale(child: IconButton(
            tooltip: shown ? d.t('auth.hidePassword') : d.t('auth.showPassword'),
            onPressed: () => setState(() => shown ? _visible.remove(i) : _visible.add(i)),
            icon: MorphIcon(child: PaIcon(shown ? 'eyeOff' : 'eye', key: ValueKey(shown), size: 16, color: _slate900)), // ui-button-ghost: color inherit (the page's slate-900)
          ))))),
        ]),
      ),
      if (help != null) Padding(padding: const EdgeInsets.only(left: 4, top: 8), child: Text(help, style: PaType.text(12, weight: FontWeight.w500, color: _slate500, height: 16 / 12))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    return _Standalone(title: d.t('changePasswordPage.title'), subtitle: d.t('changePasswordPage.description'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: _uiCard(color: const Color(0x80EFF6FF), border: const Color(0xFFDBEAFE)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(d.t('changePasswordPage.forgotHint'), style: PaType.text(14, color: _slate700)),
          const SizedBox(height: 8),
          PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
            onTap: () => context.push('/forgot-password?from=settings'),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Text(d.t('changePasswordPage.forgotPassword'), style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF2563EB))),
              const SizedBox(width: 6),
              const PaIcon('arrowRight', size: 14, color: Color(0xFF2563EB)),
            ]),
          )),
        ]),
      ),
      const SizedBox(height: 24),
      _field(d, 0, d.t('common.currentPassword'), _cur, const [AutofillHints.password]),
      const SizedBox(height: 20),
      _field(d, 1, d.t('common.newPassword'), _new, const [AutofillHints.newPassword], help: d.t('auth.forgotPassword.passwordRuleError')),
      const SizedBox(height: 20),
      _field(d, 2, d.t('common.confirmNewPassword'), _conf, const [AutofillHints.newPassword], onDone: () { if (!_loading) _submit(d); }),
      if (_error.isNotEmpty) ...[const SizedBox(height: 20), _alert(_error, ok: false)],
      if (_success.isNotEmpty) ...[const SizedBox(height: 20), _alert(_success, ok: true)],
      const SizedBox(height: 20),
      PaButton(_loading ? d.t('common.processing') : d.t('common.updatePassword'), size: PaBtnSize.ui, block: true, busy: _loading, onTap: _loading ? null : () => _submit(d)),
    ]));
  }
}

// ── /settings/cookies ───────────────────────────────────────────────────────

const _prefsKey = 'cookie_preferences', _consentKey = 'cookie_consent';

class CookiesScreen extends ConsumerStatefulWidget {
  const CookiesScreen({super.key, this.embedded = false});
  final bool embedded;
  @override
  ConsumerState<CookiesScreen> createState() => _CookiesState();
}

class _CookiesState extends ConsumerState<CookiesScreen> {
  bool _analytics = false;
  String? _updatedAt;
  bool _saving = false;

  @override
  void initState() { super.initState(); _read(); }

  Future<void> _read() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_prefsKey);
    var analytics = false;
    String? at;
    if (ref.read(sessionProvider).signedIn) {
      try {
        final m = asMap(await api.get('/api/auth/cookie-preferences'));
        analytics = truthy(m['analytics']);
        at = str(m['updatedAt'] ?? m['updated_at']);
        // readCookiePreferences stamps a stored choice that has no date with the time it is read.
        if (at.isEmpty) at = DateTime.now().toIso8601String();
        await p.setString(_prefsKey, jsonEncode({'necessary': true, 'analytics': analytics, 'marketing': false, 'updatedAt': at}));
        if (p.getString(_consentKey) == null) await p.setString(_consentKey, 'custom');
        if (mounted) setState(() { _analytics = analytics; _updatedAt = at; });
        return;
      } catch (_) {/* fall back to the copy kept on the device */}
    }
    if (raw != null) {
      try {
        final m = asMap(jsonDecode(raw));
        analytics = truthy(m['analytics']);
        at = str(m['updatedAt'] ?? m['updated_at'], DateTime.now().toIso8601String());
      } catch (_) {}
    }
    if (mounted) setState(() { _analytics = analytics; _updatedAt = at; });
  }

  /// saveCookiePreferencesBackend: POST for the signed-in account, always kept on the device too.
  Future<void> _save(bool analytics, String consent) async {
    setState(() => _saving = true);
    try { if (ref.read(sessionProvider).signedIn) await api.post('/api/auth/cookie-preferences', {'analytics': analytics, 'marketing': false}); } catch (_) {}
    final p = await SharedPreferences.getInstance();
    await p.setString(_prefsKey, jsonEncode({'necessary': true, 'analytics': analytics, 'marketing': false, 'updatedAt': DateTime.now().toIso8601String()}));
    await p.setString(_consentKey, consent);
    await _read();
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final t = DateTime.tryParse(_updatedAt ?? '');
    final updated = t == null ? '-' : fmtDate(t, d.isEn ? 'dd/MM/yyyy, HH:mm:ss' : 'dd.MM.yyyy, HH:mm:ss', d.locale, capitalize: false);
    Widget head(String title, String desc) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // The web's h3: Bricolage 16/24 in slate-900 with its mb-0.5 (as the compiled site applies it).
          Text(title, style: PaType.disp(16, height: 24 / 16, color: const Color(0xFF0F172A))),
          const SizedBox(height: 2),
          CssText(desc, style: PaType.text(14, weight: FontWeight.w500, color: _slate600, height: 20 / 14)), // text-sm: 14/20
        ]);
    final label = PaType.text(12, color: _slate500, tracking: 1.2);
    final content = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(padding: const EdgeInsets.all(20), decoration: _uiCard(), child: Row(children: [
        Expanded(child: head(d.t('cookie.necessary'), d.t('cookie.necessaryDesc'))),
        const SizedBox(width: 16),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 640 ? 90 : double.infinity),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFECFDF5), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFA7F3D0))),
            child: Text(d.t('cookie.alwaysOn').toUpperCase(), textAlign: TextAlign.center, textWidthBasis: TextWidthBasis.longestLine, style: PaType.text(12, weight: FontWeight.w900, color: const Color(0xFF047857), tracking: 1.2, height: 16 / 12)),
          ),
        ),
      ])),
      const SizedBox(height: 16),
      PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
        onTap: () => setState(() => _analytics = !_analytics),
        child: Container(padding: const EdgeInsets.all(20), decoration: _uiCard().copyWith(borderRadius: BorderRadius.circular(16), boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]) /* rounded-2xl shadow-sm */, child: Row(children: [
          Expanded(child: head(d.t('cookie.analytics'), d.t('cookie.analyticsDesc'))),
          const SizedBox(width: 16),
          Container(
            width: 13, height: 13,
            decoration: BoxDecoration(color: _analytics ? const Color(0xFF2563EB) : Colors.white, borderRadius: BorderRadius.circular(2), border: Border.all(color: _analytics ? const Color(0xFF2563EB) : const Color(0xFF767676))),
            child: _analytics ? const Center(child: PaIcon('check', size: 10, color: Colors.white, strokeWidth: 3)) : null,
          ),
        ])),
      )),
      const SizedBox(height: 24),
      const Divider(height: 1, thickness: 1, color: _slate100),
      const SizedBox(height: 24),
      Wrap(spacing: 12, runSpacing: 12, children: [
        PaButton(_saving ? d.t('cookie.saving') : d.t('cookie.savePreferences'), size: PaBtnSize.ui, onTap: _saving ? null : () => _save(_analytics, 'custom')),
        PaButton(d.t('cookie.acceptEverything'), kind: PaBtnKind.secondary, size: PaBtnSize.ui, onTap: _saving ? null : () => _save(true, 'accepted')),
        PaButton(d.t('cookie.onlyNecessary'), kind: PaBtnKind.secondary, size: PaBtnSize.ui, onTap: _saving ? null : () => _save(false, 'declined')),
        PaButton(d.t('cookie.openBanner'), kind: PaBtnKind.secondary, size: PaBtnSize.ui, onTap: _saving ? null : () => showCookieBanner(context, analytics: _analytics, onSave: _save)),
      ]),
      const SizedBox(height: 20),
      Text('${d.t('cookie.lastUpdated')}: $updated'.toUpperCase(), style: label),
      const SizedBox(height: 4),
      Text(d.t('cookie.note').toUpperCase(), style: label),
    ]);
    return widget.embedded ? content : _Standalone(title: d.t('cookie.settingsTitle'), subtitle: d.t('cookie.body'), child: content);
  }
}

// ── /settings/export ────────────────────────────────────────────────────────

final _exportKey = key('/api/users/privacy/export');

String _esc(Object? v) => const HtmlEscape().convert('$v');
String _cell(Object? v) {
  if (v == null || v == '') return '-';
  final s = v is Map || v is List ? jsonEncode(v) : '$v';
  return s;
}

/// Semantic content of the personal-data PDF; JSON retains the complete server response.
String personalDataReport(Map<String, dynamic> data, Dict d) {
  String l(String k) => d.t('dataReport.$k');
  String sec(String k) => d.t('dataReport.sections.$k');
  final user = asMap(data['user']), profile = asMap(data['profile']), activity = asMap(data['activity']);
  final vol = asMap(data['volunteering']), gam = asMap(data['gamification']), ver = asMap(data['verification']);
  final refs = asMap(gam['referrals']);
  final sessions = (data['security'] is Map ? data['security']['sessions'] : null);
  int len(Object? v) => v is List ? v.length : 0;
  String fields(String label, Map<String, dynamic> src, List<String> keys) {
    final ks = keys.where((k) => src[k] != null && src[k] != '' && !(src[k] is List && (src[k] as List).isEmpty)).toList();
    if (ks.isEmpty) return '';
    return '<h2>${_esc(label)}</h2><dl>${ks.map((k) => '<div><dt>${_esc(k)}</dt><dd>${_esc(_cell(src[k]))}</dd></div>').join()}</dl>';
  }
  String table(String label, Object? rows) {
    if (rows is! List || rows.isEmpty || rows.any((r) => r is! Map)) return '';
    final cols = <String>{for (final r in rows) ...(r as Map).keys.map((k) => '$k')}.toList();
    return '<h2>${_esc(label)} (${rows.length})</h2><table><tr>${cols.map((c) => '<th>${_esc(c)}</th>').join()}</tr>'
        '${rows.map((r) => '<tr>${cols.map((c) => '<td>${_esc(_cell((r as Map)[c]))}</td>').join()}</tr>').join()}</table>';
  }
  final rows = <(String, Object?)>[
    (l('fullName'), user['full_name'] ?? user['name'] ?? profile['name']), ('Email', user['email']), (l('role'), user['role']), ('ID', user['id']),
    (l('points'), profile['points'] ?? 0), (l('badges'), len(profile['badges'])),
    (l('applications'), len(activity['applications'])), (l('followedOrganizations'), len(activity['followedOrganizations'])),
    (l('activeSessions'), sessions is List ? sessions.where((s) => !(s is Map && truthy(s['is_revoked']))).length : 0),
    (l('profileCompletion'), '${profile['completionPercentage'] ?? profile['completion_percentage'] ?? 0}%'),
  ];
  final details = [
    fields(sec('account'), user, user.keys.toList()),
    fields(sec('profile'), profile, const ['name', 'first_name', 'last_name', 'email', 'headline', 'bio', 'location', 'mobile_phone_prefix', 'mobile_phone',
      'landline_phone_prefix', 'landline_phone', 'university_name', 'faculty_name', 'videoUrl', 'avatarUrl', 'social', 'languages', 'cv_visibility', 'cv_slug']),
    table(sec('education'), profile['education']), table(sec('experience'), profile['experience']),
    fields(sec('cv'), asMap(data['cv']), const ['title', 'visibility', 'public_slug', 'headline', 'summary', 'created_at', 'updated_at']),
    table(sec('cvEntries'), asMap(data['cv'])['entries']),
    table(sec('applications'), activity['applications']), table(sec('savedOpportunities'), activity['savedOpportunities']),
    table(sec('followedOrganizations'), activity['followedOrganizations']), table(sec('attendance'), activity['attendance']),
    table(sec('validations'), activity['validations']), table(sec('eventRoles'), activity['eventRoles']),
    table(sec('memberships'), vol['memberships']), table(sec('roleHistory'), vol['roleHistory']),
    table(sec('contracts'), vol['contracts']), table(sec('certificates'), vol['certificates']),
    table(sec('badges'), profile['badges']), table(sec('pointEvents'), gam['pointEvents']), table(sec('seasonPoints'), gam['seasonPoints']),
    table(sec('facultyAwards'), gam['facultyAwards']), table(sec('referralsSent'), refs['sent']),
    table(sec('referralReceived'), refs['received'] == null ? null : [refs['received']]),
    table(sec('rewardCards'), gam['rewardCards']), table(sec('rewardRedemptions'), gam['rewardRedemptions']),
    table(sec('studentEmails'), ver['studentEmails']), table(sec('signInProviders'), ver['signInProviders']),
    table(sec('uploads'), data['uploads']), table(sec('sessions'), sessions), table(sec('notifications'), activity['notifications']),
  ].join();
  return '<!doctype html><html lang="${d.isEn ? 'en' : 'ro'}"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">'
      '<title>${_esc(l('title'))}</title><style>body{font-family:sans-serif;color:#0f172a;padding:16px}dl{display:grid;grid-template-columns:1fr 1fr;gap:12px}'
      'dl div{border:1px solid #e2e8f0;border-radius:12px;padding:12px}dt{color:#64748b;font-size:12px}dd{margin:0;font-weight:600;word-break:break-word}'
      'h2{margin-top:32px}table{width:100%;border-collapse:collapse;font-size:12px}th,td{border:1px solid #e2e8f0;padding:4px;text-align:left;vertical-align:top;word-break:break-word}</style></head>'
      '<body><h1>CVISOR — ${_esc(l('title'))}</h1><p>${_esc(data['exportedAt'] ?? DateTime.now().toIso8601String())}</p>'
      '<dl>${rows.map((r) => '<div><dt>${_esc(r.$1)}</dt><dd>${_esc(r.$2 ?? '-')}</dd></div>').join()}</dl>$details<p>${_esc(l('jsonHint'))}</p></body></html>';
}

class ExportScreen extends ConsumerStatefulWidget {
  const ExportScreen({super.key});
  @override
  ConsumerState<ExportScreen> createState() => _ExportState();
}

class _ExportState extends ConsumerState<ExportScreen> {
  bool _printing = false, _printError = false;

  String _day(Map<String, dynamic> data) {
    final s = str(data['exportedAt'], DateTime.now().toIso8601String());
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  Future<void> _print(Map<String, dynamic> data, Dict d) async {
    setState(() { _printing = true; _printError = false; });
    try { await previewPdf(context, PdfExport(title: d.t('dataReport.title'), filename: 'cvisor-date-personale-${_day(data)}.pdf', build: () => htmlPdf(personalDataReport(data, d), title: d.t('dataReport.title')))); }
    catch (_) { if (mounted) setState(() => _printError = true); }
    finally { if (mounted) setState(() => _printing = false); }
  }

  Future<void> _json(Map<String, dynamic> data) async {
    try { await saveJson(data, 'cvisor-date-personale-${_day(data)}.json'); }
    catch (e) { toast('$e', error: true); }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final v = ref.watch(swr(_exportKey));
    final data = v.hasValue ? asMap(v.value) : null;
    final loading = v.isLoading;
    return _Standalone(title: d.t('settingsExport.title'), subtitle: d.t('settingsExport.description'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(padding: const EdgeInsets.all(24), decoration: _uiCard(), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(d.t('dataExportPanel.title'), style: PaType.disp(18, height: 28 / 18, weight: FontWeight.w700, tracking: -.015)),
        const SizedBox(height: 16),
        CssText(d.t('dataExportPanel.description'), style: PaType.text(14, color: _slate500, height: 22.75 / 14)),
        if (v.hasError && !loading) ...[const SizedBox(height: 16), PaError(message: d.t('dataExportPanel.loadFailed'), onRetry: () => revalidate(ref, _exportKey))],
        if (_printError) ...[const SizedBox(height: 16), _alert(d.t('dataExportPanel.printFailed'), ok: false)],
        const SizedBox(height: 16),
        Wrap(spacing: 12, runSpacing: 12, children: [
          PaButton(loading || _printing ? d.t('dataExportPanel.preparing') : d.t('dataExportPanel.download'), size: PaBtnSize.ui,
              onTap: data == null || loading || _printing ? null : () => _print(data, d)),
          PaButton(d.t('dataExportPanel.downloadJson'), kind: PaBtnKind.secondary, size: PaBtnSize.ui,
              onTap: data == null || loading ? null : () => _json(data)),
        ]),
      ])),
    ]));
  }
}

// ── /settings/sessions ──────────────────────────────────────────────────────

class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});
  @override
  ConsumerState<SessionsScreen> createState() => _SessionsState();
}

class _SessionsState extends ConsumerState<SessionsScreen> {
  List<Map<String, dynamic>> _sessions = [];
  bool _loading = true;
  String? _revoking, _error, _success;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final en = ref.read(dictProvider).isEn;
    setState(() { _loading = true; _error = null; });
    try {
      final list = asMap(await api.get('/api/auth/sessions'))['sessions'];
      if (list is! List) throw ApiError(en ? 'Unexpected sessions response' : 'Răspuns neașteptat de la server');
      _sessions = asList(list);
    } catch (e) {
      _error = e is ApiError && e.message.isNotEmpty ? e.message : (en ? 'Failed to load sessions' : 'Nu s-au putut încărca sesiunile');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _flash(String msg) {
    setState(() => _success = msg);
    Future.delayed(const Duration(seconds: 3), () { if (mounted) setState(() => _success = null); });
  }

  Future<void> _revoke(String id) async {
    if (!await confirmSheet(context, title: 'Revoci dispozitivul?', message: 'Ești sigur că vrei să revoci acest dispozitiv?', confirm: 'Revocă', danger: true)) return;
    if (mounted) setState(() => _revoking = id);
    try {
      await api.delete('/api/auth/sessions/$id');
      _sessions = _sessions.where((s) => str(s['id']) != id).toList();
      _flash('Sesiunea a fost revocată cu succes');
      revalidate(ref, sessionsKey);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiError ? e.message : 'Eroare la revocarea sesiunii');
    } finally {
      if (mounted) setState(() => _revoking = null);
    }
  }

  Future<void> _logoutOthers() async {
    if (!await confirmSheet(context, title: 'Deconectezi celelalte dispozitive?', message: 'Toate celelalte dispozitive vor fi deconectate.', confirm: 'Deconectează', danger: true)) return;
    if (mounted) setState(() => _revoking = 'logout_other');
    try {
      await api.post('/api/auth/sessions/logout-other-devices', {});
      _flash('Toate celelalte sesiuni au fost revocate');
      await _load();
      revalidate(ref, sessionsKey);
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiError ? e.message : 'Eroare la revocarea altor sesiuni');
    } finally {
      if (mounted) setState(() => _revoking = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final en = d.isEn;
    String when(Object? v) => fmtDate(v, 'd MMM yyyy, HH:mm', en ? 'en_GB' : 'ro', capitalize: false);
    Widget line(String label, String value, {bool strong = false}) => Text.rich(TextSpan(children: [
          TextSpan(text: label, style: const TextStyle(color: _slate500)),
          TextSpan(text: value, style: strong ? const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1E293B)) : null),
        ]), style: PaType.text(12, weight: FontWeight.w500, color: _slate600, height: 16 / 12)); // text-xs = 12/16

    final manager = _loading
        ? const Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PaSkeleton(height: 24, width: 160, radius: 8),
            SizedBox(height: 12),
            PaSkeleton(height: 92, radius: 18),
            SizedBox(height: 10),
            PaSkeleton(height: 92, radius: 18),
            SizedBox(height: 10),
            PaSkeleton(height: 92, radius: 18),
          ])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            // ActiveSessionsManager: h3 `text-lg font-black text-slate-900 mb-1`.
            Text(en ? 'Active Sessions' : 'Sesiuni active', style: PaType.disp(18, weight: FontWeight.w900, color: _slate900, height: 28 / 18)),
            const SizedBox(height: 4),
            Text(en
                ? 'Manage your active sessions and devices. You can revoke any session to log out on that device.'
                : 'Gestionează sesiunile și dispozitivele tale active. Poți revoca orice sesiune pentru a te deconecta pe acel dispozitiv.',
                style: PaType.text(14, color: _slate600, height: 1.625)),
            if (_error != null) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: _uiCard(color: const Color(0xFFFEF2F2), border: const Color(0xFFFECACA)),
                child: Row(children: [
                  Expanded(child: Text(_error!, style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFFB91C1C)))),
                  const SizedBox(width: 16),
                  PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _load, child: Text(en ? 'Try again' : 'Încearcă din nou',
                      style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFFB91C1C)).copyWith(decoration: TextDecoration.underline, decorationColor: const Color(0xFFB91C1C))))),
                ]),
              ),
            ],
            if (_success != null) ...[const SizedBox(height: 24), _alert(_success!, ok: true)],
            if (_error == null) ...[
              // space-y-6 after the two 22.75px lines Flutter rounds up to 23, and the h3's line box: 2px less here keeps the cards on the web's rows.
              const SizedBox(height: 22),
              if (_sessions.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 32), child: Text(en ? 'No active sessions' : 'Nicio sesiune activă',
                    textAlign: TextAlign.center, style: PaType.text(16, weight: FontWeight.w500, color: _slate500)))
              else
                for (final (i, s) in _sessions.indexed) ...[
                  if (i > 0) const SizedBox(height: 12),
                  Container(padding: const EdgeInsets.all(20), decoration: _uiCard(), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(color: const Color(0xFF10B981), shape: BoxShape.circle,
                            boxShadow: [BoxShadow(color: const Color(0xFF10B981).withValues(alpha: .2), spreadRadius: 4)])),
                        const SizedBox(width: 10),
                        Expanded(child: Text(str(s['displayName']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w700, color: _slate900, height: 20 / 14))),
                      ]),
                      const SizedBox(height: 8),
                      line(en ? 'IP Address: ' : 'Adresa IP: ', str(s['ipAddress']).isEmpty ? 'N/A' : str(s['ipAddress']), strong: true),
                      const SizedBox(height: 4),
                      line(en ? 'Last Activity: ' : 'Ultima activitate: ', when(s['lastActivityAt'])),
                      const SizedBox(height: 4),
                      line(en ? 'Logged in: ' : 'Conectat: ', when(s['createdAt'])),
                    ])),
                    const SizedBox(width: 16),
                    _RevokeButton(
                      label: _revoking == str(s['id']) ? (en ? 'Revoking...' : 'Se revocă...') : (en ? 'Revoke' : 'Revocă'),
                      busy: _revoking == str(s['id']),
                      onTap: () => _revoke(str(s['id'])),
                    ),
                  ])),
                ],
            ],
            if (_sessions.length > 1) ...[
              const SizedBox(height: 24),
              const Divider(height: 1, thickness: 1, color: _slate200),
              const SizedBox(height: 16),
              PaPressable(
                onTap: _revoking == 'logout_other' ? null : _logoutOthers,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(999),
                      color: _revoking == 'logout_other' ? _slate100 : null,
                      gradient: _revoking == 'logout_other' ? null : const LinearGradient(colors: [Color(0xFFF59E0B), Color(0xFFD97706)])),
                  child: Text(_revoking == 'logout_other'
                      ? (en ? 'Logging out...' : 'Se deconectează...')
                      : (en ? 'Logout From All Other Devices' : 'Deconectare de pe toate celelalte dispozitive'),
                      textAlign: TextAlign.center,
                      style: PaType.text(14, weight: FontWeight.w700, color: _revoking == 'logout_other' ? const Color(0xFF94A3B8) : Colors.white)),
                ),
              ),
              const SizedBox(height: 8),
              Text(en ? 'This will log you out on all devices except this one' : 'Aceasta te va deconecta pe toate dispozitivele, cu excepția acestuia',
                  textAlign: TextAlign.center, style: PaType.text(12, weight: FontWeight.w500, color: _slate500)),
            ],
          ]);

    final tips = en
        ? ['Review active sessions regularly and revoke unfamiliar devices.', 'Use logout-all-devices when you suspect unauthorized access.',
           'Keep a strong password and change it periodically.', 'Avoid authentication from public Wi-Fi or shared computers.']
        : ['Revizuiește sesiunile active regulat și revocă dispozitivele necunoscute.', 'Folosește deconectarea de pe toate dispozitivele dacă suspectezi acces neautorizat.',
           'Păstrează o parolă puternică și schimb-o periodic.', 'Evită autentificarea de pe Wi-Fi public sau calculatoare partajate.'];

    return _Standalone(
      title: en ? 'Active sessions' : 'Sesiuni active',
      subtitle: en ? 'Review all connected devices and remove sessions you no longer trust.' : 'Verifică toate dispozitivele conectate și elimină sesiunile în care nu mai ai încredere.',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(padding: const EdgeInsets.all(20), decoration: _uiCard(color: const Color(0xB3FFFFFF)), child: manager),
        const SizedBox(height: 32),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: _uiCard(color: const Color(0x80EFF6FF), border: const Color(0xFFDBEAFE)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(en ? 'Security tips' : 'Sfaturi de securitate', style: PaType.disp(18, height: 28 / 18, weight: FontWeight.w700, color: _slate900)), // h3.text-lg.font-bold.text-slate-900
            const SizedBox(height: 16),
            for (final (i, tip) in tips.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('•', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF2563EB), height: 20 / 14)),
                const SizedBox(width: 12),
                Expanded(child: Text(tip, style: PaType.text(14, color: _slate700, height: 20 / 14))),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }
}

/// The rose `.ui-button` of a session row (slate while revoking).
class _RevokeButton extends StatelessWidget {
  const _RevokeButton({required this.label, required this.busy, required this.onTap});
  final String label;
  final bool busy;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: busy ? null : onTap, scale: .95,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44), // .ui-button
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), color: busy ? _slate100 : const Color(0xFFFFF1F2),
              border: busy ? null : Border.all(color: const Color(0xFFFECDD3))),
          child: Text(label, style: PaType.text(14, weight: FontWeight.w600, color: busy ? const Color(0xFF94A3B8) : const Color(0xFFBE123C), height: 20 / 14)),
        ),
      );
}

// ── /settings/terms ─────────────────────────────────────────────────────────

class TermsScreen extends ConsumerWidget {
  const TermsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final sections = asList(d.node('pages.termeni.sections'));
    return _Standalone(title: d.t('pages.termeni.heading'), subtitle: d.t('pages.termeni.intro'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (i, s) in sections.indexed) ...[
        if (i > 0) const SizedBox(height: 20),
        Container(padding: const EdgeInsets.all(24), decoration: _uiCard(), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          // h3.text-base.font-black.text-slate-900
          Text(str(s['title']), style: PaType.disp(16, height: 24 / 16, weight: FontWeight.w900, color: _slate900)),
          const SizedBox(height: 8),
          CssText(str(s['content']), style: PaType.text(14, color: _slate700, height: 1.625)),
        ])),
      ],
      const SizedBox(height: 32),
      Text(d.t('pages.termeni.updatedAt'), style: PaType.text(12, weight: FontWeight.w600, color: _slate500, tracking: .3)),
    ]));
  }
}


/// CookieConsent: the floating glass banner (title, the text with the policy link, the optional
/// toggles, and Accept all / Only necessary / Options or Save, all the same size).
Future<void> showCookieBanner(BuildContext context, {required bool analytics, required Future<void> Function(bool analytics, String consent) onSave}) =>
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      barrierColor: Colors.transparent,
      elevation: 0,
      builder: (context) => _CookieBanner(analytics: analytics, onSave: onSave),
    );

class _CookieBanner extends ConsumerStatefulWidget {
  const _CookieBanner({required this.analytics, required this.onSave});
  final bool analytics;
  final Future<void> Function(bool analytics, String consent) onSave;
  @override
  ConsumerState<_CookieBanner> createState() => _CookieBannerState();
}

class _CookieBannerState extends ConsumerState<_CookieBanner> {
  late bool _analytics = widget.analytics;
  bool _customize = false;
  Future<void> _done(bool analytics, String consent) async {
    Navigator.of(context).pop();
    await widget.onSave(analytics, consent);
  }
  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    Widget button(String label, VoidCallback onTap, {bool primary = true}) => PaPressable(
          onTap: onTap,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: primary ? Pa.brandGradient : null,
              color: primary ? null : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(label, maxLines: 1, style: PaType.text(12, weight: FontWeight.w600, color: primary ? Colors.white : _slate600, height: 16 / 12)),
          ),
        );
    return SafeArea(child: Padding(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xEBFFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xB3C4D9FF)),
              boxShadow: const [BoxShadow(color: Color(0x29172B63), blurRadius: 30, offset: Offset(0, 12))]),
          child: Stack(children: [
            Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(d.t('cookie.title'), style: PaType.disp(18, height: 28 / 18, weight: FontWeight.w700, tracking: -.015, color: _slate900)),
              const SizedBox(height: 2),
              Text.rich(TextSpan(style: PaType.text(12, color: _slate600, height: 1.625), children: [
                TextSpan(text: '${d.t('cookie.body')} '),
                WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: PaPressable(
                  onTap: () { Navigator.of(context).pop(); context.push('/cookies'); },
                  child: Text(d.t('cookie.policy'), style: PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF1D4ED8), height: 1.625)),
                )),
              ])),
              const SizedBox(height: 8),
              if (_customize) Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xCCFFFFFF), borderRadius: BorderRadius.circular(16), border: Border.all(color: _slate200)),
                child: Column(children: [
                  Row(children: [
                    Expanded(child: Text(d.t('cookie.necessary'), style: PaType.text(12, weight: FontWeight.w600, color: _slate900, height: 16 / 12))),
                    Text(d.t('cookie.active').toUpperCase(), style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF059669), height: 16 / 12, tracking: .6)),
                  ]),
                  const SizedBox(height: 6),
                  PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
                    onTap: () => setState(() => _analytics = !_analytics),
                    child: Row(children: [
                      Expanded(child: Text(d.t('cookie.analytics'), style: PaType.text(12, weight: FontWeight.w500, color: const Color(0xFF334155), height: 16 / 12))),
                      Checkbox(value: _analytics, onChanged: (v) => setState(() => _analytics = v == true), activeColor: const Color(0xFF10B981),
                          visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
                    ]),
                  )),
                ]),
              ),
              Row(children: [
                Expanded(child: button(d.t('cookie.acceptAll'), () => _done(true, 'accepted'))),
                const SizedBox(width: 6),
                // Refusing is as visible as accepting (EDPB guidance).
                Expanded(child: button(d.t('cookie.necessaryShort'), () => _done(false, 'declined'))),
                const SizedBox(width: 6),
                _customize
                    ? button(d.t('cookie.savePrefs'), () => _done(_analytics, 'custom'), primary: false)
                    : button(d.t('cookie.options'), () => setState(() => _customize = true), primary: false),
              ]),
            ]),
            const Positioned(left: -12, right: -12, top: -12, height: 2, child: DecoratedBox(decoration: BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF3B82F6), Color(0xFF10B981)])))),
          ]),
        ),
      ),
    ));
  }
}
