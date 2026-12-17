import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../core/api/api.dart';
import '../../core/ui/web_qr.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/widgets.dart';

// features/student/presence/StudentPresence.tsx

/// The path a CVISOR attendance QR opens: `/app/validate/{event}/{code}`, from a full URL or a bare one.
String? validatePath(String text) {
  final m = RegExp(r'/app/validate/(\d+)/([A-Za-z0-9_-]+)').firstMatch(text.trim());
  return m == null ? null : '/app/validate/${m[1]}/${m[2]}';
}

/// CheckinQr: the student's rotating pass (GET /api/cv/checkin-pass), refreshed every 20 s, with the
/// seconds it has left.
class CheckinQr extends ConsumerStatefulWidget {
  const CheckinQr({super.key, this.size = 248, this.active = true});
  final double size;
  final bool active;
  @override
  ConsumerState<CheckinQr> createState() => _CheckinQrState();
}

class _CheckinQrState extends ConsumerState<CheckinQr> with WidgetsBindingObserver {
  Map<String, dynamic>? _pass;
  String _error = '';
  int _left = 0;
  Timer? _refresh, _tick;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) {
      _load();
      _refresh = Timer.periodic(const Duration(seconds: 20), (_) => _load());
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _count());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // A phone that was locked comes back with a stale code: refresh as soon as it is visible again.
    if (state == AppLifecycleState.resumed && widget.active) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refresh?.cancel();
    _tick?.cancel();
    super.dispose();
  }

  void _count() {
    final exp = DateTime.tryParse(str(_pass?['expires_at']));
    if (exp == null || !mounted) return;
    setState(() => _left = (exp.difference(DateTime.now()).inMilliseconds / 1000).round().clamp(0, 1 << 30));
  }

  Future<void> _load() async {
    final d = ref.read(dictProvider);
    try {
      final p = asMap(await api.get('/api/cv/checkin-pass'));
      if (!mounted) return;
      setState(() { _pass = p; _error = ''; });
      _count();
    } catch (e) {
      if (mounted) setState(() => _error = e is ApiError && e.message.isNotEmpty ? e.message : d.s('presence.failed'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final expired = _pass != null && _left == 0;
    final showing = _pass != null && !expired;
    return Column(children: [
      // The web's frame keeps its 278px when the card is narrower (320px phones): it runs over the card's padding, centred.
      SizedBox(height: widget.size + 28, child: OverflowBox(minWidth: 0, maxWidth: widget.size + 28, child: Semantics(
        label: d.s('presence.qrAria'),
        child: Container(
          width: widget.size + 28, height: widget.size + 28, padding: const EdgeInsets.all(14), alignment: Alignment.center,
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(26), boxShadow: Pa.shadow),
          child: showing
              ? WebQr(data: str(_pass!['token']), size: widget.size)
              : _error.isNotEmpty
                  ? Text(d.s('presence.unavailable'), textAlign: TextAlign.center, style: PaType.hint)
                  : PaSkeleton(width: widget.size, height: widget.size, radius: 0),
        ),
      ))),
      if (showing) ...[
        const SizedBox(height: 10),
        Row(mainAxisSize: MainAxisSize.min, children: [
          const _LiveDot(),
          const SizedBox(width: 6),
          Text('${d.s('presence.changesAuto')} · ${d.s('presence.validFor', {'n': _left})}', style: PaType.num(PaType.text(13, weight: FontWeight.w600, color: Pa.e700))),
        ]),
        const SizedBox(height: 10),
        ConstrainedBox(constraints: BoxConstraints(maxWidth: widget.size + 28),
            child: Text(d.s('presence.scanInApp'), textAlign: TextAlign.center, style: PaType.hint)),
      ],
      ExpandableSection(open: expired || _error.isNotEmpty, child: Column(children: [
        const SizedBox(height: 10),
        PaButton(d.s('presence.regenerate'), icon: 'clock', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _load),
        if (_error.isNotEmpty) ...[const SizedBox(height: 10), Text(_error, textAlign: TextAlign.center, style: PaType.hint)],
      ])),
    ]);
  }
}

/// `.live`: the emerald dot with its pulse ring.
class _LiveDot extends StatefulWidget {
  const _LiveDot();
  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat();
  @override
  void dispose() { _c.dispose(); super.dispose(); }
  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, _) {
          final t = MediaQuery.of(context).disableAnimations ? 1.0 : (_c.value / .7).clamp(0.0, 1.0);
          return Container(width: 8, height: 8, decoration: BoxDecoration(color: Pa.e500, shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Pa.e500.withValues(alpha: .6 * (1 - t)), spreadRadius: 8 * t)]));
        },
      );
}

/// OrganizerQrScanner: the camera reads the organizer's QR and opens its confirmation page in the app.
class OrganizerQrScanner extends ConsumerStatefulWidget {
  const OrganizerQrScanner({super.key});
  @override
  ConsumerState<OrganizerQrScanner> createState() => _OrganizerQrScannerState();
}

class _OrganizerQrScannerState extends ConsumerState<OrganizerQrScanner> {
  MobileScannerController? _camera;
  String _message = '';

  @override
  void dispose() { _camera?.dispose(); super.dispose(); }

  void _start() {
    setState(() { _message = ''; _camera = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates, formats: const [BarcodeFormat.qrCode]); });
  }

  void _stop() {
    _camera?.dispose();
    setState(() => _camera = null);
  }

  void _found(BarcodeCapture capture) {
    final d = ref.read(dictProvider);
    for (final b in capture.barcodes) {
      final path = b.rawValue == null ? null : validatePath(b.rawValue!);
      if (path != null) {
        _stop();
        Navigator.of(context, rootNavigator: true).maybePop();
        context.push(path);
        return;
      }
    }
    setState(() => _message = d.s('presence.notCvisor'));
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final running = _camera != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Semantics(label: d.s('presence.cameraAria'), child: ScanStage(
        child: running
            ? Stack(fit: StackFit.expand, children: [
                MobileScanner(controller: _camera, onDetect: _found, errorBuilder: (context, error) {
                  WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && _camera != null) setState(() => _message = cameraError(error.errorCode)); });
                  return const SizedBox();
                }),
                const _ScanFrame(),
                Positioned(left: 0, right: 0, bottom: 18, child: Text(d.s('presence.holdQr'), textAlign: TextAlign.center, style: PaType.text(13, weight: FontWeight.w600, color: Pa.e100))),
              ])
            : const Center(child: PaIcon('camera', size: 44, color: Color(0xBFFFFFFF))),
      )),
      ExpandableSection(open: _message.isNotEmpty, child: _message.isEmpty ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 10), child: PaNote(_message, tone: PaNoteTone.blue))),
      const SizedBox(height: 10),
      PaButton(running ? d.s('presence.stopCamera') : d.s('presence.startCamera'), icon: running ? 'close' : 'camera', size: PaBtnSize.lg, block: true,
          kind: running ? PaBtnKind.soft : PaBtnKind.em, onTap: running ? _stop : _start),
    ]);
  }
}

/// `.scanstage`: the square emerald stage of the scanner (radius 26).
class ScanStage extends StatelessWidget {
  const ScanStage({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => AspectRatio(
        aspectRatio: 1,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0xBF064E3B), blurRadius: 40, spreadRadius: -22, offset: Offset(0, 22))]),
          child: Stack(fit: StackFit.expand, children: [
            // radial-gradient(120% 120% at 100% 0%, e500, e700 46%, #064e3b)
            LayoutBuilder(builder: (context, c) => DecoratedBox(decoration: BoxDecoration(gradient: CssRadialGradient(
                size: c.biggest, rx: 1.2, ry: 1.2, at: Alignment.topRight, colors: const [Pa.e500, Pa.e700, Color(0xFF064E3B)], stops: const [0, .46, 1])))),
            child,
          ]),
        ),
      );
}

/// `.scanframe`: inset 16%, 3px white frame, the rest dimmed.
class _ScanFrame extends StatelessWidget {
  const _ScanFrame();
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final inset = c.maxWidth * .16;
        return Stack(children: [
          Positioned(left: inset, top: inset, right: inset, bottom: inset, child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xD9FFFFFF), width: 3),
                boxShadow: const [BoxShadow(color: Color(0x40064E3B), spreadRadius: 999)]),
          )),
        ]);
      });
}

/// shared/utils/camera.ts describeCameraError: the same Romanian messages for a camera that will not start. The installed
/// app is not a site in a browser, so there it points to the app's own camera permission instead.
String cameraError(MobileScannerErrorCode code) => switch (code) {
      MobileScannerErrorCode.permissionDenied when !kIsWeb =>
        'Aplicația nu are acces la cameră. Deschide Setări → Aplicații → CVISOR → Permisiuni → Cameră, permite accesul și încearcă din nou.',
      MobileScannerErrorCode.permissionDenied =>
        'Camera este blocată pentru acest site. Android: în Chrome apasă ⋮ → Setări → Setările site-ului → Cameră și permite site-ul (la aplicația instalată: apasă lung pe pictogramă → Informații aplicație → Permisiuni). iPhone: Setări → Safari → Cameră → Permite. Apoi reîncarcă pagina.',
      MobileScannerErrorCode.unsupported => 'Nu a fost detectată nicio cameră video disponibilă pe acest dispozitiv.',
      _ when !kIsWeb => 'Nu am putut porni camera. Închide alte aplicații care o folosesc și încearcă din nou.',
      _ => 'Nu am putut porni camera. Încearcă din nou sau deschide pagina în browser.',
    };
