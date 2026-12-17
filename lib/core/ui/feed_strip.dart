import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';
import '../theme/tokens.dart';
import '../theme/type.dart';
import 'cover.dart';
import 'widgets.dart';

class FeedCard {
  const FeedCard({required this.key, required this.href, required this.title, required this.sub, required this.flag, this.flagTone = '', this.type, this.banner});
  final String key, href, title, sub, flag, flagTone;
  final String? type, banner;
}

/// `.flag` on a cover: white pill, 12/700 (`exp` red text, `par` emerald, `red` white on red).
class CoverFlag extends StatelessWidget {
  const CoverFlag(this.text, {super.key, this.tone = ''});
  final String text, tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      'exp' => (Colors.white, Pa.danger),
      'par' => (Colors.white, Pa.e800),
      'red' => (Pa.danger, Colors.white),
      _ => (Colors.white, Pa.b800),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(9)),
      child: Text(text, maxLines: 1, style: PaType.text(12, weight: FontWeight.w700, color: fg)),
    );
  }
}

/// PaFeedStrip: an endless row of event cards drifting at 30 px/s. A finger moves it freely; four
/// seconds after letting go it drifts on from there.
class PaFeedStrip extends StatefulWidget {
  const PaFeedStrip({super.key, required this.cards});
  final List<FeedCard> cards;
  @override
  State<PaFeedStrip> createState() => _PaFeedStripState();
}

class _PaFeedStripState extends State<PaFeedStrip> with SingleTickerProviderStateMixin {
  static const _w = 232.0, _gap = 16.0, _speed = 30.0;
  final _c = ScrollController();
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  DateTime _touched = DateTime.fromMillisecondsSinceEpoch(0);
  bool _held = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && !MediaQuery.of(context).disableAnimations) _ticker.start(); });
  }

  @override
  void dispose() { _ticker.dispose(); _c.dispose(); super.dispose(); }

  bool get _loops {
    if (!_c.hasClients) return false;
    return widget.cards.length * (_w + _gap) > _c.position.viewportDimension;
  }

  void _tick(Duration now) {
    final dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (!_c.hasClients || !_loops || _held || DateTime.now().difference(_touched).inMilliseconds < 4000 || dt > .1) return;
    final period = widget.cards.length * (_w + _gap);
    var next = _c.offset + _speed * dt;
    if (next > period * 2) next -= period;
    _c.jumpTo(next);
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.cards.length;
    final scaler = MediaQuery.textScalerOf(context);
    // .marq: padding 4 top, 8 bottom; the row is as tall as its tallest card, each card keeps its own height.
    final tallest = widget.cards.fold<double>(0, (m, c) { final h = _FeedTile.heightOf(c, scaler); return h > m ? h : m; });
    return SizedBox(
      height: tallest + 12,
      child: ShaderMask(
        shaderCallback: (r) => LinearGradient(colors: const [Color(0x00000000), Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
            stops: [0, 14 / r.width, 1 - 14 / r.width, 1]).createShader(r),
        blendMode: BlendMode.dstIn,
        child: Listener(
          onPointerDown: (_) { _held = true; _touched = DateTime.now(); },
          onPointerUp: (_) { _held = false; _touched = DateTime.now(); },
          onPointerCancel: (_) { _held = false; _touched = DateTime.now(); },
          child: NotificationListener<UserScrollNotification>(
            onNotification: (u) { if (u.direction != ScrollDirection.idle) _touched = DateTime.now(); return false; },
            child: LayoutBuilder(builder: (context, box) {
              final loops = n * (_w + _gap) > box.maxWidth;
              return ListView.builder(
                controller: _c,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 4, 0, 8),
                itemCount: loops ? null : n,
                itemBuilder: (context, i) {
                  final c = widget.cards[i % n];
                  return Padding(padding: const EdgeInsets.only(right: _gap), child: Align(alignment: Alignment.topCenter, child: SizedBox(width: _w, child: _FeedTile(card: c))));
                },
              );
            }),
          ),
        ),
      ),
    );
  }
}

class _FeedTile extends StatelessWidget {
  const _FeedTile({required this.card});
  final FeedCard card;
  static final titleStyle = PaType.text(15, weight: FontWeight.w700, height: 1.25);

  /// The card's height: the cover, 12 + the title (one or two lines) + 4 + the sub line + 14.
  static double heightOf(FeedCard c, TextScaler scaler) {
    final tp = TextPainter(text: TextSpan(text: c.title, style: titleStyle), maxLines: 2, textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: 232 - 28);
    final sub = TextPainter(text: TextSpan(text: c.sub, style: PaType.sub), maxLines: 1, textDirection: TextDirection.ltr, textScaler: scaler)..layout(maxWidth: 232 - 28);
    return 104 + 12 + tp.height + 4 + (c.sub.isEmpty ? 0 : sub.height) + 14;
  }
  @override
  Widget build(BuildContext context) => PaCard(
        textColor: Pa.ink, // .fycard{color:var(--ink)}
        onTap: () => context.push(card.href),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
          AppCover(type: card.type, seed: card.key, banner: card.banner, height: 104,
              child: Positioned(left: 10, top: 10, child: CoverFlag(card.flag, tone: card.flagTone))),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(card.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: _FeedTile.titleStyle),
              const SizedBox(height: 4),
              // React: an empty `p.sub` has no height.
              if (card.sub.isNotEmpty) Text(card.sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.sub),
            ]),
          ),
        ]),
      );
}
