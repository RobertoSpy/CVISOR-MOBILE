import 'dart:async';
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../api/api.dart';
import '../i18n.dart';
import '../session.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import 'overlays.dart';
import 'pa_icon.dart';
import 'logo_bulb.dart';
import 'motion.dart';
import 'widgets.dart';

class ShellTab {
  const ShellTab(this.href, this.label, this.icon, {this.locked = false});
  final String href, label, icon;
  final bool locked;
}

class ShellLock {
  const ShellLock({required this.title, required this.message, required this.actionHref, required this.actionLabel});
  final String title, actionHref, actionLabel;
  final Widget message;
}

/// What a role's layout passes to PaShell (StudentAppShell, OrgAppShell, FacultyAppShell).
class ShellConfig {
  const ShellConfig({
    required this.homeHref, required this.tabs, required this.action, required this.notificationsHref,
    required this.profileHref, this.settingsHref = '/settings', this.lockedHint = '',
    this.lock, this.aiBubble, this.aiAgent, this.actionIsTab = false, this.userName = '', this.avatarUrl, this.profileLabel = 'Profil',
  });
  /// The accessible name of the profile tab, the same on every role (React: dashboard.nav.profile).
  final String profileLabel;
  /// The account shown on the profile tab (PaShell userName / avatarUrl): its photo, or its initials.
  final String userName;
  final String? avatarUrl;
  final String homeHref, notificationsHref, profileHref, settingsHref, lockedHint;
  final List<ShellTab> tabs; // four: two on each side of the action
  final ShellTab action;
  final bool actionIsTab;
  final ShellLock? lock;
  final String? aiBubble, aiAgent;
}

/// shared/lib/navigation.ts isNavActive.
bool isNavActive(String path, String href) {
  const homes = {'/app', '/organization', '/admin', '/faculty', '/partener'};
  final h = href.split('?').first;
  if (homes.contains(h)) return path == h;
  return path == h || path.startsWith('$h/');
}

/// Tells pages whether the floating tab bar is on screen (their column then ends 120px lower).
class ShellScope extends InheritedWidget {
  const ShellScope({super.key, required this.hasTabbar, required super.child});
  final bool hasTabbar;
  static bool tabbarOf(BuildContext c) => c.dependOnInheritedWidgetOfExactType<ShellScope>()?.hasTabbar ?? false;
  @override
  bool updateShouldNotify(ShellScope old) => old.hasTabbar != hasTabbar;
}

// ── Unread notifications (PaShell useUnreadNotifications) ───────────────────

final unreadProvider = NotifierProvider<UnreadNotifier, int>(UnreadNotifier.new);

class UnreadNotifier extends Notifier<int> {
  Timer? _timer;
  bool _initialized = false;
  static const _seenKey = 'cvisor:last_seen_notification_id';

  @override
  int build() {
    ref.onDispose(() => _timer?.cancel());
    final signedIn = ref.watch(sessionProvider.select((s) => s.user?.id));
    _timer?.cancel();
    _initialized = false;
    if (signedIn == null) return 0;
    Future.microtask(poll);
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => poll());
    return 0;
  }

  Future<void> poll() async {
    try {
      final data = asMap(await api.get('/api/notifications', {'limit': 50}));
      final items = asList(data['notifications']);
      final newest = items.fold<int>(0, (m, n) => toInt(n['id']) > m ? toInt(n['id']) : m);
      final prefs = await SharedPreferences.getInstance();
      final seen = prefs.getInt(_seenKey) ?? 0;
      if (_initialized && newest > seen) {
        final fresh = items.where((n) => toInt(n['id']) > seen).toList()..sort((a, b) => toInt(a['id']).compareTo(toInt(b['id'])));
        for (final n in fresh.take(3)) { toast(str(n['title']), success: true, duration: const Duration(milliseconds: 4500)); }
      }
      _initialized = true;
      if (newest > 0) await prefs.setInt(_seenKey, newest);
      state = toInt(data['unreadCount']);
    } catch (_) {}
  }
}

// ── The CVISOR bulb ─────────────────────────────────────────────────────────

/// CvisorBulb: the bobbing bulb; a tap shows the AI teaser bubble under it for 3.6 s. (The app is
/// installed, so the web's install sheet has no place here.)
class CvisorBulb extends ConsumerStatefulWidget {
  const CvisorBulb({super.key, this.aiBubble, this.aiAgent, this.size = 48});
  final String? aiBubble, aiAgent;
  final double size;
  @override
  ConsumerState<CvisorBulb> createState() => _CvisorBulbState();
}

class _CvisorBulbState extends ConsumerState<CvisorBulb> with SingleTickerProviderStateMixin {
  late final AnimationController _bob = AnimationController(vsync: this, duration: const Duration(milliseconds: 3400))..repeat();
  OverlayEntry? _bubble;
  Timer? _t1, _t2;
  final _out = ValueNotifier(false);

  @override
  void dispose() { _bob.dispose(); _t1?.cancel(); _t2?.cancel(); _bubble?.remove(); super.dispose(); }

  void _tap() {
    final d = ref.read(dictProvider);
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;
    final pos = box.localToGlobal(Offset.zero);
    _t1?.cancel(); _t2?.cancel(); _bubble?.remove();
    _out.value = false;
    final text = widget.aiBubble ?? d.t('bulb.aiBubble');
    final parts = text.split('{agent}');
    final agent = widget.aiAgent ?? d.t('bulb.aiAgent');
    final screenW = MediaQuery.sizeOf(context).width;
    _bubble = OverlayEntry(builder: (_) => Positioned(
          top: pos.dy + box.size.height + 8,
          left: pos.dx.clamp(12, screenW - 262).toDouble(),
          child: ValueListenableBuilder<bool>(valueListenable: _out, builder: (_, out, _) => _Bubble(out: out, before: parts.first, agent: agent, after: parts.length > 1 ? parts[1] : '')),
        ));
    Overlay.of(context).insert(_bubble!);
    _t1 = Timer(const Duration(milliseconds: 3600), () => _out.value = true);
    _t2 = Timer(const Duration(milliseconds: 3850), () { _bubble?.remove(); _bubble = null; });
  }

  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: _tap, scale: .92, semanticLabel: ref.watch(dictProvider).t('bulb.next'),
        child: SizedBox(
          width: widget.size, height: widget.size,
          child: Center(child: AnimatedBuilder(
            animation: _bob,
            builder: (context, child) {
              if (MediaQuery.of(context).disableAnimations) return child!; // reduced motion: the 1 ms pa-bob ends with no fill, transform none
              // pa-bob: 0%,100% translateY(1px) rotate(-2deg); 50% translateY(-3px) rotate(2deg), ease-in-out
              final t = Curves.easeInOut.transform(_bob.value < .5 ? _bob.value * 2 : (1 - _bob.value) * 2);
              return Transform.translate(offset: Offset(0, 1 - 4 * t), child: Transform.rotate(angle: (-2 + 4 * t) * 3.14159 / 180, child: child));
            },
            // filter: drop-shadow(0 6px 6px rgba(37,99,235,.18)): the bulb's own silhouette, tinted, 6px down, blur σ 3.
            child: Stack(clipBehavior: Clip.none, children: [
              Transform.translate(offset: const Offset(0, 6), child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 3, sigmaY: 3, tileMode: TileMode.decal),
                child: ColorFiltered(colorFilter: const ColorFilter.mode(Color(0x2E2563EB), BlendMode.srcIn),
                    child: const LogoBulb()),
              )),
              const LogoBulb(),
            ]),
          )),
        ),
      );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.out, required this.before, required this.agent, required this.after});
  final bool out;
  final String before, agent, after;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: out ? 0 : 1),
        duration: Duration(milliseconds: out ? 220 : 450),
        curve: out ? Curves.ease : const Cubic(.22, 1.3, .36, 1),
        builder: (_, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.translate(offset: Offset(0, -6 * (1 - v)), child: Transform.scale(scale: .9 + .1 * v, alignment: Alignment.topLeft, child: child))),
        child: Material(
          color: Colors.transparent,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 250),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: const BorderRadius.only(topLeft: Radius.circular(4), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(18)),
                border: Border.all(color: Pa.b100), boxShadow: const [BoxShadow(color: Color(0x73132A63), blurRadius: 36, spreadRadius: -18, offset: Offset(0, 18))]),
            child: Text.rich(TextSpan(style: PaType.text(14, height: 1.4), children: [
              TextSpan(text: before),
              WidgetSpan(alignment: PlaceholderAlignment.baseline, baseline: TextBaseline.alphabetic, child: GradientText(agent, style: PaType.text(14, weight: FontWeight.w700, height: 1.4), gradient: const LinearGradient(colors: [Pa.b700, Pa.e500]))),
              TextSpan(text: after),
            ])),
          ),
        ),
      );
}

/// Text painted with a gradient (background-clip: text).
class GradientText extends StatelessWidget {
  const GradientText(this.text, {super.key, required this.style, this.gradient = Pa.wordGradient});
  final String text;
  final TextStyle style;
  final Gradient gradient;
  @override
  Widget build(BuildContext context) => ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => gradient.createShader(Rect.fromLTWH(0, 0, r.width, r.height)),
        child: Text(text, style: style.copyWith(color: Colors.white)),
      );
}

/// The CVISOR wordmark of the phone header (.word): 24px, tracked .04em, blue-to-emerald.
class CvisorWord extends StatelessWidget {
  const CvisorWord({super.key, this.onTap});
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap, semanticLabel: 'CVISOR, acasă',
        child: Padding(padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
            child: GradientText('CVISOR', style: PaType.disp(24, height: 1, tracking: .04))),
      );
}

/// The phone header (.home-top / phone .topbar-in): bulb left, wordmark centred, actions right, 64 tall,
/// white .9 with a blur and the line under it.
class PaPhoneBar extends StatelessWidget {
  const PaPhoneBar({super.key, required this.actions, this.onHome, this.aiBubble, this.aiAgent});
  final List<Widget> actions;
  final VoidCallback? onHome;
  final String? aiBubble, aiAgent;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // Under 360px the bell and the account pill are wider than their half of the bar and pushed the wordmark off
    // centre: tighter spacing (gap 4, padding 0 8) keeps all three on their own columns.
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: EdgeInsets.only(top: top, left: narrow ? 8 : 10, right: narrow ? 8 : 12),
          height: 64 + top,
          decoration: const BoxDecoration(color: Color(0xE6FFFFFF), border: Border(bottom: BorderSide(color: Pa.line))),
          child: Row(children: [
            Expanded(child: Align(alignment: Alignment.centerLeft, child: CvisorBulb(aiBubble: aiBubble, aiAgent: aiAgent))),
            SizedBox(width: narrow ? 4 : 8),
            CvisorWord(onTap: onHome),
            SizedBox(width: narrow ? 4 : 8),
            Expanded(child: Row(mainAxisAlignment: MainAxisAlignment.end, children: actions)),
          ]),
        ),
      ),
    );
  }
}

/// `.ib` header button (44 square, radius 12, transparent; b50 when pressed), with the unread dot.
class PaHeaderButton extends StatelessWidget {
  const PaHeaderButton(this.icon, {super.key, required this.onTap, this.dot = false, this.label, this.circled = false});
  final String icon;
  final VoidCallback onTap;
  final bool dot;
  final String? label;
  /// `.home-top .acct-btn.lines`: the profile's menu button is a white 40px circle with a hairline (--b100) and a faint shadow.
  final bool circled;
  @override
  Widget build(BuildContext context) {
    // `.home-top .ib{width:36px}` and `.acct-btn.lines{36×36}` under 360px.
    final narrow = MediaQuery.sizeOf(context).width < 360;
    return PaPressable(
        onTap: onTap, semanticLabel: label, scale: .94,
        child: Container(
          constraints: BoxConstraints(minWidth: circled ? (narrow ? 36 : 40) : (narrow ? 36 : 44)), height: circled ? (narrow ? 36 : 40) : 44,
          decoration: circled
              ? BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100), boxShadow: const [BoxShadow(color: Color(0x0F132A63), blurRadius: 2, offset: Offset(0, 1))])
              : null,
          child: Stack(alignment: Alignment.center, children: [
            RevealLabel(label: label, size: circled ? (narrow ? 36 : 40) : (narrow ? 36 : 44), onTap: onTap, color: Pa.ink, icon: PaIcon(icon, size: 22, color: Pa.ink)),
            if (dot) const Positioned(top: 10, right: 11, child: PaDot()),
          ]),
        ),
      );
  }
}

/// PaAccountMenu (shown on the profile page only): the account's avatar and name, Settings, and Log out
/// (POST /api/auth/logout, then /login; on failure an inline error). A bottom sheet on the phone.
Future<void> showPaAccountMenu(BuildContext context, WidgetRef ref, ShellConfig config) {
  final d = ref.read(dictProvider);
  final en = d.locale == 'en';
  final router = GoRouter.of(context);
  var busy = false;
  var error = '';
  return showPaSheet<void>(context, title: en ? 'Account menu' : 'Meniul contului', builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        Future<void> logout() async {
          if (busy) return;
          setSheet(() { busy = true; error = ''; });
          try {
            await ref.read(sessionProvider.notifier).logout();
            if (ctx.mounted) Navigator.of(ctx).pop();
            router.go('/login');
          } catch (_) {
            setSheet(() { busy = false; error = en ? 'Could not log out. Please try again.' : 'Deconectarea nu a reușit. Încearcă din nou.'; });
          }
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              PaAvatar(name: config.userName, url: config.avatarUrl, size: 40, radius: 20),
              const SizedBox(width: 12),
              Expanded(child: Text(config.userName, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(15, weight: FontWeight.w700))),
            ]),
          ),
          const Divider(height: 1, thickness: 1, color: Pa.line),
          PaRow(leading: const PaIcon('settings', size: 20, color: Pa.ink), title: d.t('navbar.settings'), chevron: false, onTap: () {
            Navigator.of(ctx).pop();
            router.push(config.settingsHref);
          }),
          const Divider(height: 1, thickness: 1, color: Pa.line),
          PaRow(leading: const PaIcon('logout', size: 20, color: Pa.danger), title: busy ? d.t('settingsPage.loggingOut') : d.t('settingsPage.logout'), chevron: false, onTap: busy ? null : logout),
          if (error.isNotEmpty) Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 0), child: Text(error, style: PaType.text(13, color: Pa.danger))),
        ]);
      }));
}

/// The signed-in shell (PaShell): the phone header, the page, the floating tab bar with its round action.
class PaShell extends ConsumerWidget {
  const PaShell({super.key, required this.config, required this.path, required this.child});
  final ShellConfig config;
  final String path;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final unread = ref.watch(unreadProvider);
    final here = path.length > 1 && path.endsWith('/') ? path.substring(0, path.length - 1) : path;
    final isProfile = here == config.profileHref;
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final bellLabel = unread > 0 ? 'Notificări, $unread necitite' : 'Notificări';
    final lock = config.lock;

    final page = lock != null
        ? ListView(padding: EdgeInsets.fromLTRB(16, 16, 16, wide ? 40 : 120), children: [
            PaRise(child: Padding(
              padding: const EdgeInsets.only(top: 24),
              child: PaCard(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                child: Column(children: [
                  Container(width: 56, height: 56, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)), child: const Center(child: PaIcon('lock', color: Pa.b700))),
                  const SizedBox(height: 12),
                  Text(lock.title, textAlign: TextAlign.center, style: PaType.h2),
                  const SizedBox(height: 12),
                  ConstrainedBox(constraints: const BoxConstraints(maxWidth: 380), child: DefaultTextStyle(style: PaType.text(14, color: Pa.muted, height: 1.4), textAlign: TextAlign.center, child: lock.message)),
                  const SizedBox(height: 12),
                  PaButton(lock.actionLabel, onTap: () => context.go(lock.actionHref)),
                ]),
              ),
            )),
          ])
        : child;

    return ShellScope(
      hasTabbar: !wide,
      child: Scaffold(
        backgroundColor: Pa.ground,
        body: Stack(children: [
          Column(children: [
            if (wide)
              _WideBar(config: config, path: here, unread: unread, bellLabel: bellLabel)
            else
              PaPhoneBar(
                aiBubble: config.aiBubble, aiAgent: config.aiAgent,
                onHome: () { if (here != config.homeHref) context.go(config.homeHref); },
                actions: [
                  PaHeaderButton('bell', label: bellLabel, dot: unread > 0, onTap: () => context.push(config.notificationsHref)),
                  if (isProfile) PaHeaderButton('menu', circled: true, label: d.locale == 'en' ? 'Account menu' : 'Meniul contului', onTap: () => showPaAccountMenu(context, ref, config)),
                ],
              ),
            Expanded(child: MediaQuery.removePadding(context: context, removeTop: true, child: page)),
          ]),
          // With the keyboard up the bar stays where it was, under it, instead of riding on top of the keys.
          if (!wide && MediaQuery.viewInsetsOf(context).bottom == 0) _TabBar(config: config, path: here),
        ]),
      ),
    );
  }
}

/// `.tab-av`: 34px round photo (or initials, display 800 12px on blue-600), a 2px white ring inside a b100 one;
/// on the current page the outer ring is b500 and 4px.
class _TabAvatar extends StatelessWidget {
  const _TabAvatar({required this.name, required this.url, required this.active});
  final String name;
  final String? url;
  final bool active;
  @override
  Widget build(BuildContext context) {
    final letters = Center(child: Text(PaAvatar.initials(name), style: PaType.av(12).copyWith(height: 1.5)));
    return Container(
      width: 34, height: 34,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Pa.b600, boxShadow: [
        BoxShadow(color: active ? Pa.b500 : Pa.b100, spreadRadius: active ? 4 : 3),
        const BoxShadow(color: Colors.white, spreadRadius: 2),
      ]),
      child: ClipOval(child: url != null && url!.isNotEmpty
          ? Image.network(mediaUrl(url), width: 34, height: 34, fit: BoxFit.cover, errorBuilder: (_, _, _) => letters)
          : letters),
    );
  }
}

class _TabBar extends StatelessWidget {
  const _TabBar({required this.config, required this.path});
  final ShellConfig config;
  final String path;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    Widget tab(ShellTab t) {
      final active = isNavActive(path, t.href);
      // The profile tab: the account's photo in place of an icon and label, ringed when it is the current page.
      if (t.href == config.profileHref && !t.locked) {
        // PaShell: `profileActive = onProfile || isNavActive(pathname, settingsHref)`: the settings count as the account's page.
        final profileActive = active || isNavActive(path, '/settings');
        // Its accessible name is the tab's label alone (React: aria-label), not the label plus the initials drawn inside.
        return Expanded(child: Semantics(selected: profileActive, child: PaPressable(onTap: () { if (path != t.href) { context.go(t.href); } else { scrollPageToTop(); } }, scale: .92, semanticLabel: config.profileLabel,
            child: SizedBox(height: 58, child: Center(child: ExcludeSemantics(child: _TabAvatar(name: config.userName, url: config.avatarUrl, active: profileActive)))))));
      }
      final color = active ? Pa.b700 : Pa.soft;
      final content = SizedBox(height: 58, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        PaIcon(t.locked ? 'lock' : t.icon, size: 22, color: color),
        const SizedBox(height: 3),
        // `.tab` is a grid column (minmax(0,1fr)) that centres its label: a label wider than the column ("Evenimente" at
        // 320 px) runs over both sides in full instead of being cut.
        SizedBox(height: 16.5, child: OverflowBox(minWidth: 0, maxWidth: double.infinity,
            child: Text(t.label, maxLines: 1, softWrap: false, style: PaType.text(11, weight: FontWeight.w600, color: color, height: 1.5)))),
      ]));
      if (t.locked) return Expanded(child: Opacity(opacity: .45, child: Tooltip(message: config.lockedHint, child: content)));
      return Expanded(child: Semantics(selected: active, child: PaPressable(onTap: () { if (path != t.href) { context.go(t.href); } else { scrollPageToTop(); } }, scale: .94, semanticLabel: t.label, child: ExcludeSemantics(child: content))));
    }

    final a = config.action;
    Widget scan(double iconSize) => Container(
          width: 58, height: 58,
          decoration: BoxDecoration(gradient: Pa.actionGradient, borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Color(0xBF2563EB), blurRadius: 26, spreadRadius: -10, offset: Offset(0, 14))]),
          child: Center(child: PaIcon(a.locked ? 'lock' : a.icon, size: iconSize, color: Colors.white)),
        );
    Widget center;
    if (config.actionIsTab) {
      final active = isNavActive(path, a.href);
      final inner = Column(mainAxisSize: MainAxisSize.min, children: [
        scan(a.locked ? 24 : 26),
        const SizedBox(height: 3),
        SizedBox(
          height: 16.5,
          child: OverflowBox(
            minWidth: 0,
            maxWidth: double.infinity,
            child: Text(a.label, maxLines: 1, softWrap: false, style: PaType.text(11, weight: FontWeight.w600, color: active ? Pa.b700 : Pa.soft)),
          ),
        ),
      ]);
      final col = _RaisedTab(child: a.locked ? Opacity(opacity: .55, child: inner) : inner);
      center = Expanded(child: a.locked
          ? Tooltip(message: config.lockedHint, child: col)
          : PaPressable(onTap: () { if (!active) context.go(a.href); }, semanticLabel: a.label, child: col));
    } else {
      center = Expanded(child: Transform.translate(offset: const Offset(0, -13), child: Center(child: PaPressable(onTap: () => context.push(a.href), semanticLabel: a.label, child: scan(28)))));
    }

    return Positioned(
      left: 12, right: 12, bottom: 14 + bottom,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Container(
            height: 70,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            decoration: BoxDecoration(
              color: const Color(0xF0FFFFFF), borderRadius: BorderRadius.circular(26), border: Border.all(color: Pa.b100),
              boxShadow: const [BoxShadow(color: Color(0x73172B63), blurRadius: 40, spreadRadius: -18, offset: Offset(0, 16))],
            ),
            child: LayoutBuilder(builder: (context, c) {
              // Rule 2: one soft pill slides to the open tab, moving and resizing with it.
              final slots = [config.tabs[0].href, config.tabs[1].href, config.actionIsTab ? a.href : null, config.tabs[2].href, config.tabs[3].href];
              final open = slots.indexWhere((h) => h != null && h != config.profileHref && h != a.href && isNavActive(path, h));
              final slotW = c.maxWidth / slots.length;
              return Stack(clipBehavior: Clip.none, children: [
                AnimatedPositioned(
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.curve,
                  left: (open < 0 ? 0 : open) * slotW + 4,
                  width: slotW - 8,
                  top: 6,
                  bottom: 6,
                  child: AnimatedOpacity(
                    opacity: open < 0 ? 0 : 1,
                    duration: Motion.of(context, Motion.fast),
                    child: DecoratedBox(decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18))),
                  ),
                ),
                Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                  tab(config.tabs[0]), tab(config.tabs[1]), center, tab(config.tabs[2]), tab(config.tabs[3]),
                ]),
              ]);
            }),
          ),
        ),
      ),
    );
  }
}

/// From 768px: the glass top bar with the same destinations as links (.topbar-in).
class _WideBar extends StatelessWidget {
  const _WideBar({required this.config, required this.path, required this.unread, required this.bellLabel});
  final ShellConfig config;
  final String path, bellLabel;
  final int unread;
  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    final tabs = (config.actionIsTab ? [config.tabs[0], config.tabs[1], config.action, config.tabs[2], config.tabs[3]] : config.tabs)
        .where((t) => t.href != config.profileHref).toList();
    final wideDesk = MediaQuery.sizeOf(context).width >= 1024;
    return Padding(
      padding: EdgeInsets.fromLTRB(wideDesk ? 36 : 28, top + (wideDesk ? 14 : 12), wideDesk ? 36 : 28, 0),
      child: Center(child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wideDesk ? 1240 : 960),
        child: Container(
          height: wideDesk ? 64 : 60,
          padding: EdgeInsets.only(left: wideDesk ? 18 : 14, right: wideDesk ? 10 : 8),
          decoration: BoxDecoration(color: const Color(0xD1FFFFFF), borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100),
              boxShadow: const [BoxShadow(color: Color(0x59172B63), blurRadius: 34, spreadRadius: -18, offset: Offset(0, 12))]),
          child: Row(children: [
            CvisorBulb(aiBubble: config.aiBubble, aiAgent: config.aiAgent, size: 40),
            PaPressable(onTap: () => context.go(config.homeHref), child: Text('CVISOR', style: PaType.disp(20, tracking: -.02, height: 1))),
            const Spacer(),
            SlidingTabIndicator(index: tabs.indexWhere((t) => isNavActive(path, t.href)), indicator: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)), tabs: [
            for (final t in tabs) Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: PaPressable(
                onTap: t.locked ? null : () => context.go(t.href),
                child: Container(
                  height: 44, padding: EdgeInsets.symmetric(horizontal: wideDesk ? 14 : 12),
                  child: Row(children: [
                    if (wideDesk || t.locked) ...[PaIcon(t.locked ? 'lock' : t.icon, size: 18, color: isNavActive(path, t.href) ? Pa.b700 : Pa.muted), const SizedBox(width: 8)],
                    Text(t.label, style: PaType.text(14, weight: FontWeight.w600, color: t.locked ? Pa.soft : (isNavActive(path, t.href) ? Pa.b700 : Pa.muted))),
                  ]),
                ),
              ),
            ),
            ]),
            const Spacer(),
            if (!config.actionIsTab) ...[PaButton(config.action.label, icon: config.action.icon, size: PaBtnSize.sm, onTap: () => context.push(config.action.href)), const SizedBox(width: 8)],
            PaIconButton('bell', flat: true, dot: unread > 0, label: bellLabel, onTap: () => context.push(config.notificationsHref)),
            const SizedBox(width: 8),
            PaIconButton('user', flat: true, label: 'Profil', onTap: () => context.go(config.profileHref)),
            const SizedBox(width: 8),
            PaIconButton('settings', flat: true, label: 'Setări', onTap: () => context.push(config.settingsHref)),
          ]),
        ),
      )),
    );
  }
}

/// The page column (.col .enter): 16px gutters, 640 max, 16 gap, children rising in one after another,
/// pull to refresh. Ends 120px lower when the tab bar floats over it.
class PaPage extends StatelessWidget {
  const PaPage({super.key, required this.children, this.onRefresh, this.gap = 16, this.narrow = false, this.padding, this.controller, this.animate = true,
      this.sticky, this.stickyHeight = 50, this.stickyTop = 8});
  final List<Widget> children;
  final Future<void> Function()? onRefresh;
  final double gap;
  final bool narrow;
  final EdgeInsets? padding;
  final ScrollController? controller;
  final bool animate;
  /// `.segsticky`: the child at this index stays [stickyTop] below the header while the page scrolls.
  final int? sticky;
  final double stickyHeight, stickyTop;

  @override
  Widget build(BuildContext context) {
    final tab = ShellScope.tabbarOf(context);
    final w = MediaQuery.sizeOf(context).width;
    final maxW = w >= 1024 ? (narrow ? 832.0 : 1312.0) : w >= 768 ? (narrow ? 776.0 : 1016.0) : 640.0;
    final pad = padding ?? (w >= 768 ? const EdgeInsets.fromLTRB(28, 24, 28, 64) : EdgeInsets.fromLTRB(16, 16, 16, (tab ? 120 : 40) + MediaQuery.paddingOf(context).bottom));
    Widget column(Iterable<int> range) {
      final items = <Widget>[];
      for (final i in range) {
        if (items.isNotEmpty) items.add(SizedBox(height: gap));
        items.add(animate ? PaRise(index: i, child: children[i]) : children[i]);
      }
      return Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxW), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: items)));
    }
    const physics = AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics());
    return _ScrollTop(controller: controller, builder: (controller) {
    Widget list;
    final st = sticky;
    if (st == null || st >= children.length) {
      list = ListView(controller: controller, physics: physics, padding: pad, children: [column(Iterable.generate(children.length))]);
    } else {
      list = CustomScrollView(controller: controller, physics: physics, slivers: [
        SliverPadding(padding: EdgeInsets.fromLTRB(pad.left, pad.top, pad.right, 0), sliver: SliverToBoxAdapter(child: column(Iterable.generate(st)))),
        if (st > 0) SliverToBoxAdapter(child: SizedBox(height: gap - stickyTop)),
        SliverPadding(
          padding: EdgeInsets.symmetric(horizontal: pad.left),
          sliver: SliverPersistentHeader(pinned: true, delegate: _StickyDelegate(
            height: stickyTop + stickyHeight,
            child: Padding(padding: EdgeInsets.only(top: stickyTop), child: Center(child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxW),
                child: animate ? PaRise(index: st, child: children[st]) : children[st]))),
          )),
        ),
        SliverPadding(padding: EdgeInsets.fromLTRB(pad.left, gap, pad.right, pad.bottom), sliver: SliverToBoxAdapter(child: column(Iterable.generate(children.length - st - 1, (i) => st + 1 + i)))),
      ]);
    }
    if (onRefresh != null) list = RefreshIndicator(color: Pa.b600, onRefresh: onRefresh!, child: list);
    return list;
    });
  }
}

class _StickyDelegate extends SliverPersistentHeaderDelegate {
  _StickyDelegate({required this.height, required this.child});
  final double height;
  final Widget child;
  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;
  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox(height: height, child: child);
  @override
  bool shouldRebuild(_StickyDelegate old) => old.child != child || old.height != height;
}

/// Bumped to send the page on screen back to its top: a tap on the open tab, a change of list page.
final _scrollTop = ValueNotifier<int>(0);
void scrollPageToTop() => _scrollTop.value++;

/// Gives the page a scroll controller (unless it brought one) and scrolls it up when asked, if it is the page on top.
class _ScrollTop extends StatefulWidget {
  const _ScrollTop({this.controller, required this.builder});
  final ScrollController? controller;
  final Widget Function(ScrollController controller) builder;
  @override
  State<_ScrollTop> createState() => _ScrollTopState();
}

class _ScrollTopState extends State<_ScrollTop> {
  ScrollController? _own;
  ScrollController get _controller => widget.controller ?? (_own ??= ScrollController());

  @override
  void initState() {
    super.initState();
    _scrollTop.addListener(_up);
  }

  void _up() {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true) || !_controller.hasClients) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(0);
    } else {
      _controller.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOutCubic);
    }
  }

  @override
  void dispose() {
    _scrollTop.removeListener(_up);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(_controller);
}

/// BackIconLink: the white back button; goes back when there is history, else to [href].
class PaBack extends StatelessWidget {
  const PaBack({super.key, required this.href, this.label = 'Înapoi', this.history = true});
  final String href, label;
  /// false: a plain `Link data-pa-back` in React, which always goes to [href] (the history is not used).
  final bool history;
  @override
  Widget build(BuildContext context) => PaIconButton('back', label: label, onTap: () {
        if (history && context.canPop()) {
          context.pop();
        } else {
          context.go(href);
        }
      });
}

/// A sub-screen's header row: back button, then the title (.stitle 30) beside it.
class PaBackTitle extends StatelessWidget {
  const PaBackTitle({super.key, required this.href, required this.title, this.trailing, this.sub});
  final String href, title;
  final String? sub;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
        PaBack(href: href),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: PaType.stitle),
          if (sub != null) ...[const SizedBox(height: 4), Text(sub!, style: PaType.sub)],
        ])),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ]);
}

/// PaProfileTitle: the screen's name small above (.eyebrow), the account's name as the title.
class PaProfileTitle extends StatelessWidget {
  const PaProfileTitle({super.key, required this.label, required this.name});
  final String label, name;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label.toUpperCase(), style: PaType.monoLabel()),
        const SizedBox(height: 6),
        Text(name, style: PaType.h1),
      ]);
}

/// A view of async data: skeleton while loading the first time, the error card, then the data.
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.data, this.loading, this.onRetry});
  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final Widget? loading;
  final VoidCallback? onRetry;
  @override
  Widget build(BuildContext context) => value.when(
        skipLoadingOnRefresh: true, skipLoadingOnReload: true,
        data: data,
        loading: () => loading ?? const PaContentSkeleton(),
        error: (e, _) => ListView(padding: const EdgeInsets.all(16), children: [PaError(message: e.toString(), onRetry: onRetry)]),
      );
}

/// `.tabc` / `.ak-tabc`: the raised round tab. Its column (58 button, 3, label 16.5) sits with margin-top
/// -30 and is centred in the 70px bar, so its top is 18.75px above the bar's outer edge.
class _RaisedTab extends StatelessWidget {
  const _RaisedTab({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => SizedBox.expand(child: Stack(clipBehavior: Clip.none, children: [
        Positioned(left: 0, right: 0, top: -18.75 - 1, child: Center(child: child)),
      ]));
}

/// The admin's raised tab uses the same geometry.
Widget raisedTab(Widget child) => _RaisedTab(child: child);
