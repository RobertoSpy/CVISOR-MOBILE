import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/pa_icon.dart';

// shared/components/media/BannerZoom.tsx + ImageLightbox.tsx.

const _maxScale = 5.0;
const _tapScale = 2.5;
const _zoomIcon =
    '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="#ffffff" stroke-width="2" '
    'stroke-linecap="round" stroke-linejoin="round"><path d="M9 4H4v5M15 4h5v5M9 20H4v-5M15 20h5v-5"/></svg>';

/// BannerZoom: makes a banner tappable. Place it first inside the cover's Stack, under its own buttons.
/// [src] is the whole picture (banner_original) or the banner itself when it was never framed.
class BannerZoom extends ConsumerWidget {
  const BannerZoom({
    super.key,
    required this.src,
    required this.title,
    this.bottom = 16,
  });
  final String? src;
  final String title;
  final double bottom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = src?.trim() ?? '';
    if (url.isEmpty) return const SizedBox.shrink();
    final label = ref.watch(dictProvider).t('bannerCrop.open');
    return Positioned.fill(
      child: Semantics(
        button: true,
        label: label,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: PressScale(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => openImageLightbox(context, src: url, alt: title),
              child: MouseRegion(
                cursor: SystemMouseCursors.zoomIn,
                child: Stack(
                  children: [
                    Positioned(
                      right: 16,
                      bottom: bottom,
                      child: PressScale(
                        child: ClipOval(
                          child: BackdropFilter(
                            filter: ui.ImageFilter.blur(sigmaX: 4, sigmaY: 4),
                            child: Container(
                              width: 36,
                              height: 36,
                              color: const Color(0x8C0F172A), // slate-900 / 55%
                              alignment: Alignment.center,
                              child: SvgPicture.string(
                                _zoomIcon,
                                width: 18,
                                height: 18,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens [src] whole over the dimmed page (ImageLightbox).
/// A profile photo that opens full size when tapped; without a photo it stays as it is.
Widget zoomablePhoto(
  BuildContext context, {
  required String src,
  required String alt,
  required Widget child,
}) => src.trim().isEmpty
    ? child
    : Semantics(
        button: true,
        label: alt,
        child: PressScale(
          child: GestureDetector(
            onTap: () => openImageLightbox(context, src: src.trim(), alt: alt),
            child: child,
          ),
        ),
      );

Future<void> openImageLightbox(
  BuildContext context, {
  required String src,
  required String alt,
}) {
  final reduced = MediaQuery.disableAnimationsOf(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 420),
      reverseTransitionDuration: reduced
          ? Duration.zero
          : const Duration(milliseconds: 300),
      pageBuilder: (_, animation, _) =>
          ImageLightbox(src: src, alt: alt, appear: animation),
      transitionsBuilder: (_, _, _, child) => child,
    ),
  );
}

/// The whole picture: tap it to zoom (2.5×) or back, pinch up to 5×, drag to move, tap beside it or the button to close.
class ImageLightbox extends ConsumerStatefulWidget {
  const ImageLightbox({
    super.key,
    required this.src,
    required this.alt,
    this.appear,
  });
  final String src, alt;

  /// The route's animation: the backdrop fades in over 0.2 s, the picture grows from 0.94 over 0.25 s.
  final Animation<double>? appear;
  @override
  ConsumerState<ImageLightbox> createState() => _ImageLightboxState();
}

class _ImageLightboxState extends ConsumerState<ImageLightbox> {
  double _scale = 1, _startScale = 1;
  Offset _offset = Offset.zero;
  bool _dragging = false;
  Size? _natural;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener((info, _) {
    if (mounted) {
      setState(
        () => _natural = Size(
          info.image.width.toDouble(),
          info.image.height.toDouble(),
        ),
      );
    }
  });

  late final ImageProvider _provider = NetworkImage(mediaUrl(widget.src));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = _provider.resolve(createLocalImageConfiguration(context));
    if (next.key != _stream?.key) {
      _stream?.removeListener(_listener);
      _stream = next..addListener(_listener);
    }
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  /// The picture's box at scale 1: contained in the screen.
  Size _fitted(Size screen) {
    final n = _natural;
    if (n == null || n.isEmpty) return Size.zero;
    final k = math.min(screen.width / n.width, screen.height / n.height);
    return Size(n.width * k, n.height * k);
  }

  /// Keeps the picture's edges from being dragged past the screen's.
  void _clamp(Size screen) {
    if (_scale <= 1) {
      _scale = 1;
      _offset = Offset.zero;
      return;
    }
    final fit = _fitted(screen);
    final lx = math.max(0.0, (fit.width * _scale - screen.width) / 2);
    final ly = math.max(0.0, (fit.height * _scale - screen.height) / 2);
    _offset = Offset(_offset.dx.clamp(-lx, lx), _offset.dy.clamp(-ly, ly));
  }

  /// Zooms keeping the point under the finger in place; [move] is how far the fingers slid meanwhile.
  void _zoomAt(
    Offset at,
    double scale,
    Size screen, [
    Offset move = Offset.zero,
  ]) {
    final next = scale.clamp(1.0, _maxScale);
    final ratio = next / _scale;
    final p = at - screen.center(Offset.zero);
    _offset = p - (p - _offset) * ratio + move;
    _scale = next;
    _clamp(screen);
  }

  bool _onPicture(Offset at, Size screen) {
    final fit = _fitted(screen);
    final box = Rect.fromCenter(
      center: screen.center(Offset.zero) + _offset,
      width: fit.width * _scale,
      height: fit.height * _scale,
    );
    return box.contains(at);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final reduced = MediaQuery.disableAnimationsOf(context);
    final top = MediaQuery.paddingOf(context).top;
    final appear = widget.appear ?? const AlwaysStoppedAnimation<double>(1);
    final fade = CurvedAnimation(
      parent: appear,
      curve: const Interval(0, .8, curve: Curves.easeOutCubic),
    );
    final grow = Tween<double>(begin: .86, end: 1).animate(
      CurvedAnimation(parent: appear, curve: const Cubic(0.22, 1, 0.36, 1)),
    );
    return FadeTransition(
      opacity: fade,
      child: Material(
        color: const Color(0xE0020617), // rgb(2 6 23 / 88%)
        child: LayoutBuilder(
          builder: (context, box) {
            final screen = box.biggest;
            return Stack(
              children: [
                Positioned.fill(
                  child: Semantics(
                    label: widget.alt,
                    image: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) {
                        if (_onPicture(details.localPosition, screen)) {
                          setState(
                            () => _zoomAt(
                              details.localPosition,
                              _scale > 1 ? 1 : _tapScale,
                              screen,
                            ),
                          );
                        } else {
                          Navigator.of(context).pop();
                        }
                      },
                      onScaleStart: (_) => setState(() {
                        _startScale = _scale;
                        _dragging = true;
                      }),
                      onScaleUpdate: (details) => setState(() {
                        if (details.pointerCount > 1) {
                          _zoomAt(
                            details.localFocalPoint,
                            _startScale * details.scale,
                            screen,
                            details.focalPointDelta,
                          );
                        } else {
                          _offset += details.focalPointDelta;
                          _clamp(screen);
                        }
                      }),
                      onScaleEnd: (_) => setState(() => _dragging = false),
                      child: ScaleTransition(
                        scale: grow,
                        child: Center(
                          child: AnimatedContainer(
                            duration: _dragging || reduced
                                ? Duration.zero
                                : const Duration(milliseconds: 420),
                            curve: Curves.easeOut,
                            transformAlignment: Alignment.center,
                            transform: Matrix4.identity()
                              ..translateByDouble(_offset.dx, _offset.dy, 0, 1)
                              ..scaleByDouble(_scale, _scale, 1, 1),
                            child: Image(
                              image: _provider,
                              fit: BoxFit.contain,
                              width: screen.width,
                              height: screen.height,
                              gaplessPlayback: true,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: math.max(12, top),
                  right: 12,
                  child: Semantics(
                    button: true,
                    label: d.t('bannerCrop.close'),
                    child: PressScale(
                      child: GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: const BoxDecoration(
                            color: Color(0xA60F172A),
                            shape: BoxShape.circle,
                          ), // rgb(15 23 42 / 65%)
                          alignment: Alignment.center,
                          child: const PaIcon(
                            'close',
                            size: 22,
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
