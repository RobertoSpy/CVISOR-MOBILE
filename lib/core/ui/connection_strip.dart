import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api.dart';
import '../api/offline.dart';
import '../i18n.dart';
import '../session.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import 'motion.dart';
import 'pa_icon.dart';

/// A strip at the top of the app, not a phone notification, while there is no internet. It pushes the screen down
/// instead of covering it, shakes when an action has to wait for the connection, and says when it is back.
class ConnectionStrip extends ConsumerStatefulWidget {
  const ConnectionStrip({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<ConnectionStrip> createState() => _ConnectionStripState();
}

class _ConnectionStripState extends ConsumerState<ConnectionStrip> with SingleTickerProviderStateMixin {
  final Connection _link = api.connection;
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late Link _last = _link.value;
  bool _back = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    _link.addListener(_changed);
    _link.refused.addListener(_refused);
  }

  @override
  void dispose() {
    _link.removeListener(_changed);
    _link.refused.removeListener(_refused);
    _hide?.cancel();
    _shake.dispose();
    super.dispose();
  }

  void _changed() {
    final now = _link.value;
    if (now == _last) return;
    final returned = now == Link.online;
    _last = now;
    _hide?.cancel();
    setState(() => _back = returned);
    if (!returned) return;
    // What was shown from the phone is read again from the server.
    revalidateAll();
    _hide = Timer(const Duration(seconds: 2), () { if (mounted) setState(() => _back = false); });
  }

  void _refused() {
    HapticFeedback.mediumImpact();
    if (!Motion.reduced(context)) _shake.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final en = ref.watch(dictProvider.select((d) => d.isEn));
    _link.english = en;
    final shown = _last != Link.online || _back;
    final media = MediaQuery.of(context);
    final text = switch ((_last, en)) {
      (Link.online, false) => 'Ai din nou internet',
      (Link.online, true) => 'You are back online',
      (Link.offline, false) => 'Nu ai internet. Vezi ce ai deschis ultima dată.',
      (Link.offline, true) => 'No internet. You see what you opened last.',
      (Link.unreachable, false) => 'Nu ne putem conecta. Vezi ce ai deschis ultima dată.',
      (Link.unreachable, true) => 'We cannot connect. You see what you opened last.',
    };
    return Column(children: [
      AnimatedSize(
        duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.bottomCenter,
        child: !shown
            ? const SizedBox(width: double.infinity)
            : AnnotatedRegion<SystemUiOverlayStyle>(
                value: SystemUiOverlayStyle.light,
                child: Semantics(
                  liveRegion: true,
                  container: true,
                  child: Material(
                    key: const Key('connection-strip'),
                    color: _last == Link.online ? Pa.e700 : Pa.ink,
                    child: Container(
                      width: double.infinity,
                      padding: EdgeInsets.fromLTRB(16, media.padding.top + 7, 16, 8),
                      child: AnimatedBuilder(
                        animation: _shake,
                        builder: (context, child) => Transform.translate(offset: Offset(math.sin(_shake.value * math.pi * 5) * 7 * (1 - _shake.value), 0), child: child),
                        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                          PaIcon(_last == Link.online ? 'check' : 'wifi-off', size: 15, color: Colors.white),
                          const SizedBox(width: 8),
                          Flexible(child: Text(text, textAlign: TextAlign.center, style: PaType.text(12.5, weight: FontWeight.w600, color: Colors.white, height: 1.3))),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
      ),
      // The strip already stands under the status bar, so the screen must not leave room for it again.
      Expanded(child: MediaQuery(data: shown ? media.removePadding(removeTop: true).removeViewPadding(removeTop: true) : media, child: widget.child)),
    ]);
  }
}
