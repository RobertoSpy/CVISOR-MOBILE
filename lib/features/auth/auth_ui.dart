import '../../core/ui/motion.dart';
import 'dart:ui' show ImageFilter;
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
import '../../core/ui/shell.dart';
import '../../core/ui/logo_bulb.dart';
import '../../core/ui/widgets.dart';

// The public site's paper shell as the sign-in, sign-up and password pages use it (AuthShell,
// SiteHeader, auth-paper.css): the floating nav pill, the folds behind, one white card.

const _slate900 = Color(0xFF0F172A);
const _slate800 = Color(0xFF1E293B);
const _slate700 = Color(0xFF334155);
const _slate600 = Color(0xFF475569);
const _slate500 = Color(0xFF64748B);
const _slate400 = Color(0xFF94A3B8);

/// The CVISOR wordmark of the public site (.pt .wm): one word, condensed display face, 24px, tracked .04em,
/// blue-to-emerald as the app's bar draws it.
class SiteWordmark extends StatelessWidget {
  const SiteWordmark({super.key, this.size = 24});
  final double size;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        child: GradientText('CVISOR', style: PaType.disp(size, height: 1, tracking: .04)),
      );
}

/// SiteHeader on phones: guests get the floating translucent pill; signed-in users get a full-width
/// authenticated app bar with their account pill, app navigation and quick settings/logout.
class SiteHeader extends ConsumerStatefulWidget {
  const SiteHeader({super.key});
  @override
  ConsumerState<SiteHeader> createState() => _SiteHeaderState();
}

String _siteRoleLabel(Role? role, bool en) => switch (role) {
      Role.admin => 'Admin',
      Role.organization => en ? 'Organization' : 'Organizație',
      Role.faculty => en ? 'Faculty' : 'Facultate',
      Role.partner => en ? 'Partner' : 'Partener',
      Role.student || null => 'Student',
    };

String _siteInitials(AuthUser user) {
  final raw = user.fullName.trim().isNotEmpty ? user.fullName.trim() : user.email.trim();
  final parts = raw.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2).map((p) => p.characters.first.toUpperCase()).join();
  return parts.isEmpty ? 'U' : parts;
}

String _siteShortName(AuthUser user, bool en) {
  final first = user.firstName.trim();
  if (first.isNotEmpty) return first;
  final full = user.fullName.trim();
  if (full.isNotEmpty) return full.split(RegExp(r'\s+')).first;
  return _siteRoleLabel(user.role, en);
}

class _SiteHeaderState extends ConsumerState<SiteHeader> {
  bool _open = false;
  bool _loggingOut = false;

  Widget _avatar(AuthUser user, {double size = 28, double fontSize = 11}) {
    final fallback = Center(child: Text(_siteInitials(user), style: PaType.text(fontSize, weight: FontWeight.w800, color: Colors.white, height: 1)));
    final url = user.avatar;
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(shape: BoxShape.circle, gradient: Pa.brandGradient),
      child: url != null && url.isNotEmpty
          ? Image.network(mediaUrl(url), width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback)
          : fallback,
    );
  }

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() { _loggingOut = true; _open = false; });
    try {
      await ref.read(sessionProvider.notifier).logout();
    } finally {
      if (mounted) {
        setState(() => _loggingOut = false);
        context.go('/login');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final en = d.isEn;
    final user = ref.watch(sessionProvider).user;
    final top = MediaQuery.paddingOf(context).top;
    final guestItems = [
      ('/', d.t('siteNav.howItWorks')),
      ('/evenimente', d.t('siteNav.events')),
      ('/about', d.t('siteNav.about')),
      ('/studies', d.t('siteNav.studies')),
      ('/contact', d.t('siteNav.contact')),
    ];
    final authItems = [
      ('/evenimente', d.t('siteNav.events')),
      ('/about', d.t('siteNav.about')),
      ('/studies', d.t('siteNav.studies')),
      ('/contact', d.t('siteNav.contact')),
    ];
    void go(String href) {
      setState(() => _open = false);
      if (GoRouterState.of(context).uri.path != href) context.go(href);
    }
    Widget sheetLink(String label, VoidCallback onTap, {String? icon, Color? color}) => PaPressable(
          onTap: onTap, scale: .98,
          child: Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            alignment: Alignment.centerLeft,
            child: Row(children: [
              if (icon != null) ...[PaIcon(icon, size: 18, color: color ?? Pa.b700), const SizedBox(width: 10)],
              Expanded(child: Text(label, style: PaType.text(16, weight: FontWeight.w600, color: color ?? Pa.ink))),
            ]),
          ),
        );

    Widget langRow() => Padding(
          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
          child: Row(children: [
            Expanded(child: Text(d.t('siteNav.language').toUpperCase(), style: PaType.monoLabel(color: const Color(0xFF5B6A8A)))),
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              child: SlidingTabIndicator(
                index: d.locale == 'en' ? 1 : 0,
                spacing: 4,
                indicator: BoxDecoration(color: Pa.b600, borderRadius: BorderRadius.circular(999)),
                tabs: [
                  for (final (code, label) in const [('ro', 'RO'), ('en', 'EN')])
                    Semantics(
                      selected: d.locale == code,
                      button: true,
                      child: PaPressable(
                        onTap: () => ref.read(dictProvider.notifier).setLocale(code),
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 52),
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          child: AnimatedDefaultTextStyle(
                            duration: Motion.of(context, Motion.fast),
                            curve: Motion.curve,
                            style: PaType.text(14, weight: FontWeight.w600, color: d.locale == code ? Colors.white : const Color(0xFF2A3754)),
                            child: Text(label),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ]),
        );

    if (user != null) {
      final home = roleHome(user.role);
      final roleLabel = _siteRoleLabel(user.role, en);
      final shortName = _siteShortName(user, en);
      return Positioned(
        top: 0, left: 0, right: 0,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRect(
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
              child: Container(
                decoration: const BoxDecoration(
                  color: Color(0xF0FFFFFF),
                  boxShadow: [BoxShadow(color: Color(0x14172B63), blurRadius: 18, offset: Offset(0, 6))],
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Padding(
                    padding: EdgeInsets.fromLTRB(14, top, 12, 0),
                    child: SizedBox(
                      height: 60,
                      child: Row(children: [
                        PaPressable(
                          onTap: () => go(home), scale: .98, semanticLabel: d.t('siteNav.myAccount'),
                          child: SizedBox(height: 44, child: Row(children: [
                            const LogoBulb(),
                            const SizedBox(width: 8),
                            const SiteWordmark(size: 22),
                          ])),
                        ),
                        const Spacer(),
                        PaPressable(
                          onTap: () => go(home), scale: .97, semanticLabel: '${d.t('siteNav.myAccount')}: $shortName',
                          child: Container(
                            height: 40,
                            padding: const EdgeInsets.fromLTRB(5, 4, 12, 4),
                            decoration: BoxDecoration(
                              color: Pa.b50,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: Pa.b200),
                            ),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              _avatar(user, size: 28, fontSize: 11),
                              const SizedBox(width: 8),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 96),
                                child: Text(shortName, maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: PaType.text(13, weight: FontWeight.w700, color: Pa.ink, height: 1.1)),
                              ),
                            ]),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PaPressable(
                          onTap: () => setState(() => _open = !_open),
                          semanticLabel: _open ? d.t('siteNav.closeMenu') : d.t('siteNav.openMenu'),
                          child: Container(
                            width: 40, height: 40,
                            decoration: BoxDecoration(
                              color: _open ? Pa.b50 : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: _open ? Pa.b200 : Pa.b100),
                            ),
                            child: Center(child: MorphIcon(child: _open ? const PaIcon('close', key: ValueKey('x'), size: 20) : const _MenuGlyph(key: ValueKey('menu')))),
                          ),
                        ),
                      ]),
                    ),
                  ),
                  Container(height: 2.5, decoration: const BoxDecoration(gradient: Pa.brandGradient)),
                ]),
              ),
            ),
          ),
          ExpandableSection(
            open: _open,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: const Color(0xFAFFFFFF), borderRadius: BorderRadius.circular(24), border: Border.all(color: Pa.b100), boxShadow: Pa.shadow),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pa.b100)),
                    child: Row(children: [
                      _avatar(user, size: 40, fontSize: 14),
                      const SizedBox(width: 12),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(user.fullName.trim().isNotEmpty ? user.fullName.trim() : shortName,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(15, weight: FontWeight.w700, color: Pa.ink)),
                        if (user.email.isNotEmpty)
                          Text(user.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, color: Pa.muted)),
                      ])),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(gradient: Pa.brandGradient, borderRadius: BorderRadius.circular(999)),
                        child: Text(roleLabel, style: PaType.text(11, weight: FontWeight.w700, color: Colors.white, height: 1.1)),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 10),
                  PaButton(en ? 'Back to app' : 'Înapoi în aplicație', icon: 'home', block: true, onTap: () => go(home)),
                  const SizedBox(height: 4),
                  sheetLink(en ? 'Settings' : 'Setări', () => go('/settings'), icon: 'settings'),
                  Container(height: 1, margin: const EdgeInsets.fromLTRB(12, 8, 12, 6), color: Pa.b100),
                  Padding(padding: const EdgeInsets.fromLTRB(14, 4, 14, 2), child: Text(d.t('siteNav.pages').toUpperCase(), style: PaType.monoLabel(color: const Color(0xFF5B6A8A)))),
                  for (final (href, label) in authItems) sheetLink(label, () => go(href)),
                  Container(height: 1, margin: const EdgeInsets.fromLTRB(12, 8, 12, 6), color: Pa.b100),
                  langRow(),
                  Container(height: 1, margin: const EdgeInsets.fromLTRB(12, 6, 12, 4), color: Pa.b100),
                  sheetLink(_loggingOut ? (en ? 'Logging out…' : 'Se deconectează…') : (en ? 'Log out' : 'Deconectare'), _logout, icon: 'logout', color: Pa.danger),
                ]),
              ),
            ),
          ),
        ]),
      );
    }

    return Positioned(
      top: top + 14, left: 16, right: 16,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // CSS paints a box-shadow only outside the box; a Flutter shadow would show through the translucent pill.
        Stack(children: [
          const Positioned.fill(child: _OutsideShadow()),
          ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
              decoration: BoxDecoration(color: const Color(0xB8FFFFFF), borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xB3C4D9FF))),
              child: Row(children: [
                PaPressable(
                  onTap: () => go('/'), scale: .98, semanticLabel: d.t('siteNav.home'),
                  child: SizedBox(height: 44, child: Row(children: [
                    const LogoBulb(),
                    const SizedBox(width: 9),
                    const SiteWordmark(),
                  ])),
                ),
                const Spacer(),
                PaPressable(
                  onTap: () => setState(() => _open = !_open), semanticLabel: _open ? d.t('siteNav.closeMenu') : d.t('siteNav.openMenu'),
                  child: Container(width: 44, height: 44, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: Pa.b100)),
                      child: Center(child: MorphIcon(child: _open ? const PaIcon('close', key: ValueKey('x'), size: 20) : const _MenuGlyph(key: ValueKey('menu'))))),
                ),
              ]),
            ),
          ),
        ),
        ]),
        ExpandableSection(
          open: _open,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: const Color(0xF5FFFFFF), borderRadius: BorderRadius.circular(28), border: Border.all(color: Pa.b100), boxShadow: Pa.shadow),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 4), child: Text(d.t('siteNav.pages').toUpperCase(), style: PaType.monoLabel(color: const Color(0xFF5B6A8A)))),
                for (final (href, label) in guestItems) sheetLink(label, () => go(href)),
                Container(height: 1, margin: const EdgeInsets.fromLTRB(12, 10, 12, 6), color: Pa.b100),
                Padding(padding: const EdgeInsets.fromLTRB(16, 6, 16, 4), child: Text(d.t('siteNav.account').toUpperCase(), style: PaType.monoLabel(color: const Color(0xFF5B6A8A)))),
                sheetLink(d.t('siteNav.login'), () => go('/login')),
                Padding(padding: const EdgeInsets.only(top: 6), child: PaButton(d.t('siteNav.register'), block: true, onTap: () => go('/register'))),
                Container(height: 1, margin: const EdgeInsets.fromLTRB(12, 10, 12, 6), color: Pa.b100),
                langRow(),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}

/// PaperIcon "menu": three lines, the last shorter.
class _MenuGlyph extends StatelessWidget {
  const _MenuGlyph({super.key});
  @override
  Widget build(BuildContext context) => SizedBox(width: 20, height: 20, child: CustomPaint(painter: _MenuPainter()));
}

class _MenuPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()..color = Pa.ink..strokeWidth = 1.8..strokeCap = StrokeCap.round;
    final k = s.width / 24;
    c.drawLine(Offset(4 * k, 7 * k), Offset(20 * k, 7 * k), p);
    c.drawLine(Offset(4 * k, 12 * k), Offset(20 * k, 12 * k), p);
    c.drawLine(Offset(4 * k, 17 * k), Offset(14 * k, 17 * k), p);
  }
  @override
  bool shouldRepaint(_) => false;
}

/// AuthShell: the ground with the three paper folds, the header, the page scrolled under it.
class AuthShell extends StatelessWidget {
  const AuthShell({super.key, required this.children, this.maxWidth = 448});
  final List<Widget> children;
  final double maxWidth;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    Widget fold(double d, Color c) => Container(width: d, height: d, decoration: BoxDecoration(color: c, shape: BoxShape.circle,
        boxShadow: const [BoxShadow(color: Color(0x0F132A63), offset: Offset(-12, 16))]));
    return Scaffold(
      backgroundColor: Pa.ground,
      resizeToAvoidBottomInset: true,
      body: Stack(children: [
        Positioned.fill(child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: size.height * .8),
            child: Stack(clipBehavior: Clip.hardEdge, children: [
              // .auth-folds: absolute inside the section, so their places follow its height
              Positioned.fill(child: LayoutBuilder(builder: (context, box) => Stack(clipBehavior: Clip.hardEdge, children: [
                Positioned(right: -340, top: box.maxHeight * .10, child: fold(560, Pa.b100)),
                Positioned(left: -220, bottom: box.maxHeight * .05, child: fold(320, Pa.e100)),
                Positioned(right: -100, top: box.maxHeight * .24, child: fold(200, Pa.b200)),
              ]))),
              Padding(
                padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 112, 16, 80),
                child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))),
              ),
            ]),
          ),
        )),
        const SiteHeader(),
      ]),
    );
  }
}

/// `.card.auth-card`: radius 26, white, the paper shadow, padding 24.
class AuthCard extends StatelessWidget {
  const AuthCard({super.key, required this.children, this.padding = const EdgeInsets.all(24), this.center = false});
  final List<Widget> children;
  final EdgeInsets padding;
  final bool center;
  @override
  Widget build(BuildContext context) => PaRise(child: Container(
        padding: padding,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: Pa.shadow),
        child: Column(crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.stretch, children: children),
      ));
}

/// The auth title (.disp 32, ink) and its 14px slate-600 subtitle.
class AuthTitle extends StatelessWidget {
  const AuthTitle(this.title, {super.key, this.sub, this.center = false, this.gradientTitle = false});
  final String title;
  final String? sub;
  final bool center, gradientTitle;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(crossAxisAlignment: center ? CrossAxisAlignment.center : CrossAxisAlignment.start, children: [
          Text(title, textAlign: center ? TextAlign.center : TextAlign.start, style: PaType.disp(32, height: 1, tracking: -.02, color: gradientTitle ? Pa.b700 : Pa.ink)),
          // The compiled site applies the h1's `mb-2` (only the old Turbopack dev server computed it as 0).
          if (sub != null) ...[const SizedBox(height: 8), Text(sub!, textAlign: center ? TextAlign.center : TextAlign.start, style: PaType.text(14, color: _slate600, height: 1.625))],
        ]),
      );
}

/// A form label with its Feather icon (text-sm medium slate-900, icon slate-500).
class AuthLabel extends StatelessWidget {
  const AuthLabel(this.text, {super.key, this.icon, this.required = false, this.trailing, this.color = _slate900, this.iconColor = _slate500, this.formField = false, this.inline = false});
  final String text;
  final String? icon;
  final bool required;
  /// FormField's label: indented 4 (ml-1), 6 above its control.
  final bool formField;
  /// A plain inline <label> in a block: its line box is the block's 24px strut.
  final bool inline;
  final Widget? trailing;
  final Color color, iconColor;
  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: formField ? 6 : inline ? 9 : 8, left: formField ? 4 : 0, top: inline ? 3 : 0),
        child: Row(children: [
          if (icon != null) ...[PaIcon(icon!, size: 14, color: iconColor, strokeWidth: 2), const SizedBox(width: 6)],
          if (trailing != null) Expanded(child: Text(text, style: PaType.text(14, weight: FontWeight.w500, color: color, height: 20 / 14)))
          else Flexible(child: Text(text, style: PaType.text(14, weight: FontWeight.w500, color: color, height: 20 / 14))),
          if (required) ...[const SizedBox(width: 6), Container(width: 6, height: 6, decoration: const BoxDecoration(color: Color(0xFFF43F5E), shape: BoxShape.circle))],
          ?trailing,
        ]),
      );
}

/// `.ui-control` of the auth pages: 48+ tall, radius 14, b200 border, white; focus b600 + b100 ring.
class AuthInput extends StatefulWidget {
  const AuthInput({super.key, required this.controller, this.hint, this.keyboard, this.autofill, this.password = false, this.onChanged, this.textAlign = TextAlign.start,
      this.maxLength, this.leadingIcon, this.error = false, this.ok = false, this.enabled = true, this.onSubmitted, this.action, this.uppercase = false,
      this.tall = false, this.wideLeft = false, this.lockIcon = false});
  final TextEditingController controller;
  final String? hint, leadingIcon;
  final TextInputType? keyboard;
  final Iterable<String>? autofill;
  final bool password, error, ok, enabled, uppercase;
  /// `py-4`: 54 tall instead of the 48 minimum.
  final bool tall;
  /// `pl-14`: the text starts 56px in (room for an icon), even when no icon is drawn.
  final bool wideLeft;
  /// PasswordInput's lock icon on the left (showLockIcon).
  final bool lockIcon;
  final ValueChanged<String>? onChanged, onSubmitted;
  final TextAlign textAlign;
  final int? maxLength;
  final TextInputAction? action;
  @override
  State<AuthInput> createState() => _AuthInputState();
}

class _AuthInputState extends State<AuthInput> {
  bool _visible = false;
  final _focus = FocusNode();
  @override
  void initState() { super.initState(); _focus.addListener(() => setState(() {})); }
  @override
  void dispose() { _focus.dispose(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    final borderColor = widget.error ? const Color(0xFFF87171) : widget.ok ? const Color(0xFF34D399) : focused ? Pa.b600 : Pa.b200;
    final icon = widget.leadingIcon ?? (widget.lockIcon ? 'lock' : null);
    final left = icon != null || widget.wideLeft ? 56.0 : 20.0;
    final right = widget.password ? 56.0 : 24.0;
    // .ui-control: text-sm (14/20); min-height 48, or py-4 (16 + 20 + 16 + borders).
    final height = widget.tall || widget.password ? 54.0 : 48.0;
    const textStyleHeight = 20 / 14;
    // focus: outline 3px b100, offset 1px, drawn outside the box without moving it
    return Stack(clipBehavior: Clip.none, children: [
      if (focused) Positioned(left: -4, top: -4, right: -4, bottom: -4, child: IgnorePointer(child: Container(
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: Pa.b100, width: 3))))),
      Container(
        height: height,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderColor)),
        child: Stack(children: [
          Positioned.fill(child: Padding(
            padding: EdgeInsets.only(left: left - 1, right: right - 1),
            child: Center(child: TextField(
              controller: widget.controller, focusNode: _focus,
              obscureText: widget.password && !_visible,
              keyboardType: widget.keyboard, autofillHints: widget.autofill,
              onChanged: widget.onChanged, onSubmitted: widget.onSubmitted, textInputAction: widget.action,
              textAlign: widget.textAlign, enabled: widget.enabled, maxLength: widget.maxLength,
              textCapitalization: widget.uppercase ? TextCapitalization.characters : TextCapitalization.none,
              style: PaType.text(14, weight: FontWeight.w600, color: _slate800, height: textStyleHeight),
              decoration: InputDecoration(
                isCollapsed: true, border: InputBorder.none, counterText: '',
                // a placeholder longer than the field is clipped, as in the browser (no ellipsis)
                hint: widget.hint == null ? null : Text(widget.hint!, maxLines: 1, softWrap: false, overflow: TextOverflow.clip, textAlign: widget.textAlign,
                    style: PaType.text(14, weight: FontWeight.w500, color: _slate400, height: textStyleHeight)),
              ),
            )),
          )),
          if (icon != null) Positioned(left: 19, top: 0, bottom: 0, child: Center(child: PaIcon(icon, size: 16, color: focused ? Pa.b700 : _slate500, strokeWidth: 2))),
          // Out of the focus order, so the keyboard's "next" goes to the following field.
          if (widget.password) Positioned(right: 7, top: 0, bottom: 0, child: Center(child: ExcludeFocusTraversal(child: PaPressable(
            onTap: () => setState(() => _visible = !_visible),
            semanticLabel: _visible ? 'Ascunde parola' : 'Arată parola',
            child: Container(width: 44, height: 44, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white, border: Border.all(color: Pa.b100)),
                child: Center(child: MorphIcon(child: PaIcon(_visible ? 'eyeOff' : 'fiEye', key: ValueKey(_visible), size: 16, color: Pa.b700, strokeWidth: 2)))),
          )))),
        ]),
      ),
    ]);
  }
}

/// The primary auth button (.ui-button-primary .ui-button-lg): 48 tall, the gradient pill.
class AuthButton extends StatelessWidget {
  const AuthButton(this.label, {super.key, this.onTap, this.busy = false, this.arrow = true});
  final String label;
  final VoidCallback? onTap;
  final bool busy, arrow;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null || busy ? .55 : 1,
        child: PaPressable(
          onTap: busy ? null : onTap, semanticLabel: label,
          child: Container(
            height: 46,
            decoration: BoxDecoration(gradient: Pa.brandGradient, borderRadius: BorderRadius.circular(999),
                boxShadow: const [BoxShadow(color: Color(0x802563EB), blurRadius: 24, spreadRadius: -12, offset: Offset(0, 12))]),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(label, style: PaType.text(14, weight: FontWeight.w600, color: Colors.white)),
              if (arrow && !busy) ...[const SizedBox(width: 8), const PaIcon('arrowRight', size: 14, color: Colors.white, strokeWidth: 2)],
            ]),
          ),
        ),
      );
}

/// `.ui-button-ghost`: a white pill with a b100 border (resend code, referral toggle).
class AuthGhostButton extends StatelessWidget {
  const AuthGhostButton(this.label, {super.key, this.onTap, this.icon, this.color = Pa.b800, this.small = false});
  final String label;
  final String? icon;
  final VoidCallback? onTap;
  final Color color;
  final bool small;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .55 : 1,
        child: PaPressable(
          onTap: onTap, semanticLabel: label,
          child: Container(
            constraints: BoxConstraints(minHeight: small ? 36 : 46),
            padding: EdgeInsets.symmetric(horizontal: icon != null ? 8 : small ? 12 : 20, vertical: icon != null ? 8 : 10),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (icon != null) ...[PaIcon(icon!, size: 14, color: color, strokeWidth: 2), const SizedBox(width: 8)],
              Flexible(child: Text(label, textAlign: TextAlign.center, style: PaType.text(small ? 12 : 14, weight: FontWeight.w600, color: color, height: small ? 16 / 12 : 20 / 14))),
            ]),
          ),
        ),
      );
}

/// BackLink (.ui-button-secondary): white pill with a round arrow and the label.
class AuthBackLink extends StatelessWidget {
  const AuthBackLink({super.key, required this.label, required this.href, this.gap = 16});
  final String label, href;
  final double gap;
  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: PaPressable(
            // BackLink without preferHistory: always its href (register/cont/page.tsx:131, verify/page.tsx:158).
            onTap: () => context.go(href), semanticLabel: label,
            child: Container(
              height: 46, padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))]),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 24, height: 24, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFF1F5F9)),
                    boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
                    child: const Center(child: PaIcon('arrowLeft', size: 14, color: Pa.b600, strokeWidth: 2))),
                const SizedBox(width: 8),
                Text(label, style: PaType.text(14, weight: FontWeight.w600, color: _slate900)),
              ]),
            ),
          ),
        ),
      );
}

enum AlertTone { error, warn, ok }

/// The rounded alert boxes of the auth forms (rose / amber / emerald).
class AuthAlert extends StatelessWidget {
  const AuthAlert({super.key, required this.child, this.tone = AlertTone.error, this.icon = 'alertCircle'});
  final Widget child;
  final AlertTone tone;
  final String icon;
  @override
  Widget build(BuildContext context) {
    final (bg, border, fg, ic) = switch (tone) {
      AlertTone.error => (const Color(0xFFFFF1F2), const Color(0xFFFECDD3), const Color(0xFF9F1239), const Color(0xFFE11D48)),
      AlertTone.warn => (const Color(0xFFFFFBEB), const Color(0xFFFCD34D), const Color(0xFF78350F), const Color(0xFFD97706)),
      AlertTone.ok => (const Color(0xFFECFDF5), const Color(0xFF6EE7B7), const Color(0xFF064E3B), const Color(0xFF059669)),
    };
    return PaRise(child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
      child: DefaultTextStyle(
        style: PaType.text(14, weight: FontWeight.w500, color: fg, height: 20 / 14),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.only(top: 1), child: PaIcon(icon, size: 20, color: ic, strokeWidth: 2)),
          const SizedBox(width: 12),
          Expanded(child: child),
        ]),
      ),
    ));
  }
}

/// AuthSuccessCard: the end of an auth flow, one card with the check and one next step.
class AuthSuccessCard extends StatelessWidget {
  const AuthSuccessCard({super.key, required this.title, required this.text, required this.actionLabel, required this.onAction});
  final String title, text, actionLabel;
  final VoidCallback onAction;
  @override
  Widget build(BuildContext context) => AuthCard(center: true, padding: const EdgeInsets.all(32), children: [
        Container(width: 80, height: 80, decoration: BoxDecoration(color: const Color(0xFFECFDF5), shape: BoxShape.circle, border: Border.all(color: const Color(0xFFA7F3D0))),
            child: const Center(child: PaIcon('fiCheck', size: 30, color: Color(0xFF047857), strokeWidth: 2))),
        const SizedBox(height: 24),
        Text(title, textAlign: TextAlign.center, style: PaType.disp(32, height: 1, tracking: -.02)),
        const SizedBox(height: 12),
        Text(text, textAlign: TextAlign.center, style: PaType.text(14, color: _slate600, height: 1.625)),
        const SizedBox(height: 32),
        AuthButton(actionLabel, onTap: onAction),
      ]);
}

/// The checkbox of the forms ("Ține-mă minte"): 16 square, emerald when checked.
class AuthCheck extends StatelessWidget {
  const AuthCheck({super.key, required this.value, required this.onChanged, required this.label});
  final bool value;
  final ValueChanged<bool> onChanged;
  final String label;
  @override
  Widget build(BuildContext context) => Semantics(
        checked: value,
        child: PaPressable(
          onTap: () => onChanged(!value),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              AnimatedContainer(
                duration: Motion.of(context, Motion.fast), curve: Motion.curve, width: 16, height: 16,
                decoration: BoxDecoration(color: value ? const Color(0xFF059669) : Colors.white, borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: value ? const Color(0xFF10B981) : _slate400)),
                child: MorphIcon(child: value ? const Center(key: ValueKey('on'), child: PaIcon('fiCheck', size: 10, color: Colors.white, strokeWidth: 3)) : const SizedBox.shrink(key: ValueKey('off'))),
              ),
              const SizedBox(width: 10),
              Text(label, style: PaType.text(14, color: _slate600, height: 20 / 14)),
            ]),
          ),
        ),
      );
}

/// RomaniaCitySelect / CustomSelect: a control showing the choice, a sheet with the list (and search).
class PaSelectField extends StatelessWidget {
  const PaSelectField({super.key, required this.value, required this.options, required this.onChanged, required this.placeholder, this.title, this.small = false, this.enabled = true, this.search = true});
  final String? value;
  final List<(String, String)> options; // value, label
  final ValueChanged<String> onChanged;
  final String placeholder;
  final String? title;
  final bool small, enabled, search;
  @override
  Widget build(BuildContext context) {
    final label = options.where((o) => o.$1 == value).map((o) => o.$2).firstOrNull;
    return Opacity(
      opacity: enabled ? 1 : .6,
      child: PaPressable(
        scale: .99,
        onTap: enabled ? () => _open(context) : null,
        child: Container(
          height: small ? 36 : 48,
          padding: EdgeInsets.symmetric(horizontal: small ? 12 : 16),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: Pa.b200)),
          child: Row(children: [
            Expanded(child: Text(label ?? placeholder, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: PaType.text(small ? 13 : 14, weight: label == null ? FontWeight.w500 : FontWeight.w600, color: label == null ? _slate500 : _slate800))),
            const PaIcon('down', size: 16, color: _slate400),
          ]),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context) async {
    final picked = await showPaSheet<String>(context, title: title ?? placeholder, scrollable: false, builder: (ctx) => _SelectList(options: options, value: value, search: search && options.length > 10));
    if (picked != null) onChanged(picked);
  }
}

class _SelectList extends StatefulWidget {
  const _SelectList({required this.options, required this.value, required this.search});
  final List<(String, String)> options;
  final String? value;
  final bool search;
  @override
  State<_SelectList> createState() => _SelectListState();
}

class _SelectListState extends State<_SelectList> {
  String _q = '';
  String _fold(String s) => s.toLowerCase()
      .replaceAll(RegExp('[ăâ]'), 'a').replaceAll('î', 'i').replaceAll(RegExp('[șş]'), 's').replaceAll(RegExp('[țţ]'), 't');
  @override
  Widget build(BuildContext context) {
    final items = widget.options.where((o) => _q.isEmpty || _fold(o.$2).contains(_fold(_q))).toList();
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.search) ...[PaSearchField(hint: 'Caută…', onChanged: (v) => setState(() => _q = v)), const SizedBox(height: 10)],
      Flexible(child: ListView.builder(
        shrinkWrap: true,
        itemCount: items.length,
        itemBuilder: (ctx, i) {
          final o = items[i];
          final on = o.$1 == widget.value;
          return PaPressable(
            onTap: () => Navigator.of(ctx).pop(o.$1), scale: .99,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: on ? Pa.b50 : Colors.transparent, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Expanded(child: Text(o.$2, style: PaType.text(15, weight: on ? FontWeight.w700 : FontWeight.w500, color: on ? Pa.b800 : Pa.ink))),
                if (on) const PaIcon('check', size: 18, color: Pa.b700),
              ]),
            ),
          );
        },
      )),
    ]);
  }
}

/// The cities of /api/cities for the location pickers.
final citiesProvider = FutureProvider<List<(String, String)>>((ref) async {
  final data = asMap(await api.get('/api/cities'));
  return asList(data['cities']).map((c) => (str(c['name']), str(c['name']))).toList();
});

/// Error message of a caught call (the API's message, or [fallback]).
String errorText(Object e, String fallback) => e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : fallback;

/// The link under a form ("Nu ai un cont? Înregistrare").
class AuthFootLink extends StatelessWidget {
  const AuthFootLink({super.key, required this.text, required this.link, required this.onTap, this.center = false});
  final String text, link;
  final VoidCallback onTap;
  final bool center;
  @override
  Widget build(BuildContext context) => Wrap(alignment: center ? WrapAlignment.center : WrapAlignment.start, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Text('$text ', style: PaType.text(14, color: _slate600, height: 20 / 14)),
        PaPressable(onTap: onTap, child: Text(link, style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700, height: 20 / 14))),
      ]);
}

const slate600 = _slate600;
const slate700 = _slate700;
const slate900 = _slate900;

/// The `.nav-in` shadow (0 12px 34px -18px, blue ink at 35%), drawn only outside the pill like CSS does.
class _OutsideShadow extends StatelessWidget {
  const _OutsideShadow();
  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ClipPath(
          clipper: const _OutsidePillClipper(),
          child: DecoratedBox(decoration: BoxDecoration(borderRadius: BorderRadius.circular(999), boxShadow: const [BoxShadow(color: Color(0x59172B63), blurRadius: 34, spreadRadius: -18, offset: Offset(0, 12))])),
        ),
      );
}

class _OutsidePillClipper extends CustomClipper<Path> {
  const _OutsidePillClipper();
  @override
  Path getClip(Size size) => Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTRB(-120, -120, size.width + 120, size.height + 220)),
        Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2))),
      );
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}
