import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/api/api.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../common/reward_benefit.dart';
import 'partner_parts.dart';
import 'partner_shell.dart';
import '../../core/ui/motion.dart';
/// `/partener/scaneaza` (frontend/src/app/partener/scaneaza/page.tsx):
/// The till: the camera, the answer for the code just read, and today's count.
class PartnerScanScreen extends ConsumerWidget {
  const PartnerScanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PaPage(
        narrow: true,
        onRefresh: () async => revalidate(ref, partnerSummaryKey),
        children: [
          Text('Scanează', style: PaType.h2),
          const _PartnerScanner(),
          const PartnerCounters(),
        ],
      );
}

sealed class _Outcome {
  const _Outcome();
}

class _OutcomeOk extends _Outcome {
  const _OutcomeOk({required this.name, required this.benefit, required this.fixed, required this.regular, required this.level, required this.reward, required this.usesLeft});
  final String name, reward, benefit;
  /// A price to charge, not a percent.
  final bool fixed;
  final num? regular;
  final int level;
  /// Null: unlimited.
  final int? usesLeft;
}

class _OutcomeError extends _Outcome {
  const _OutcomeError(this.message);
  final String message;
}

/// PartnerScanner (frontend/src/features/rewards/partner/PartnerScanner.tsx):
/// Starts the camera as soon as the page opens, reads one student QR per transaction,
/// and shows the server's validation answer.
class _PartnerScanner extends ConsumerStatefulWidget {
  const _PartnerScanner();
  @override
  ConsumerState<_PartnerScanner> createState() => _PartnerScannerState();
}

class _PartnerScannerState extends ConsumerState<_PartnerScanner> with WidgetsBindingObserver {
  static const _sameCodeCooldown = Duration(seconds: 4);

  MobileScannerController? _controller;
  _Outcome? _outcome;
  bool _submitting = false;
  String _cameraError = '';
  String _lastToken = '';
  DateTime? _lastAt;

  bool get _running => _controller != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _running) _stop();
  }

  void _start() {
    if (_submitting || _running) return;
    final ctrl = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
    if (mounted) {
      setState(() {
        _cameraError = '';
        _outcome = null;
        _controller = ctrl;
      });
    } else {
      ctrl.dispose();
    }
  }

  /// A camera that cannot start is closed and reported under the button, as `describeCameraError` does on the web.
  void _cameraFailed(MobileScannerController? failed, MobileScannerException error) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || failed == null || !identical(_controller, failed)) return;
      _cameraError = _describeCameraError(error);
      _stop();
    });
  }

  void _stop() {
    final ctrl = _controller;
    _controller = null;
    ctrl?.dispose();
    if (mounted) setState(() {});
  }

  Future<void> _submit(String token) async {
    if (_submitting) return;
    setState(() => _submitting = true);
    try {
      final data = asMap(await api.post('/api/partner/redeem', {'token': token}));
      HapticFeedback.mediumImpact();
      if (!mounted) return;
      setState(() {
        _outcome = _OutcomeOk(
          name: str(data['student_name']),
          benefit: benefitLabel(data['percent'], data['price']),
          fixed: data['price'] != null,
          regular: data['price'] == null ? null : regularPriceOf(data),
          level: toInt(data['level']),
          reward: str(data['reward_title']),
          usesLeft: data['uses_left'] == null ? null : toInt(data['uses_left']),
        );
      });
      revalidate(ref, partnerSummaryKey);
    } catch (e) {
      HapticFeedback.heavyImpact();
      if (!mounted) return;
      final message = e is ApiError
          ? (e.status == null || e.status == 0
              ? 'Fără conexiune. Încearcă din nou.'
              : (e.message.isNotEmpty ? e.message : 'Codul nu a putut fi validat.'))
          : 'Fără conexiune. Încearcă din nou.';
      setState(() => _outcome = _OutcomeError(message));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  void _onDetect(BarcodeCapture capture) {
    if (_submitting || !_running) return;
    final code = capture.barcodes.map((b) => b.rawValue).whereType<String>().where((v) => v.isNotEmpty).firstOrNull;
    if (code == null) return;
    final now = DateTime.now();
    if (code == _lastToken && _lastAt != null && now.difference(_lastAt!) < _sameCodeCooldown) return;
    _lastToken = code;
    _lastAt = now;
    // One deliberate scan per transaction: stop the camera before submitting.
    _stop();
    _submit(code);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 768;
    final maxH = MediaQuery.sizeOf(context).height * 0.6;
    final outcome = _outcome;

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (outcome is _OutcomeOk) ...[
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Pa.e500, Pa.e600]),
              boxShadow: const [BoxShadow(color: Color(0xE610B981), blurRadius: 48, spreadRadius: -24, offset: Offset(0, 24))],
            ),
            child: Column(children: [
              const Icon(Icons.check_circle_rounded, size: 48, color: Colors.white),
              const SizedBox(height: 8),
              Text('VALID', style: PaType.text(14, weight: FontWeight.w600, color: Pa.e50, tracking: 0.7)),
              // The price to charge is never shown in flight.
              if (outcome.fixed)
                Text(outcome.benefit, textAlign: TextAlign.center, style: PaType.disp(60, height: 1, color: Colors.white, tracking: -.02))
              else
                AnimatedNumberText(outcome.benefit, style: PaType.disp(60, height: 1, color: Colors.white, tracking: -.02)),
              if (outcome.regular != null) ...[
                const SizedBox(height: 4),
                Text('de încasat, în loc de ${lei(outcome.regular!)}', textAlign: TextAlign.center, style: PaType.text(14, weight: FontWeight.w600, color: Pa.e50)),
              ],
              const SizedBox(height: 12),
              Text(outcome.name, textAlign: TextAlign.center, style: PaType.text(18, weight: FontWeight.w700, color: Colors.white, height: 1.3)),
              Text('Nivel ${outcome.level} · ${outcome.reward}', textAlign: TextAlign.center, style: PaType.text(14, color: Pa.e50)),
              if ((outcome.usesLeft ?? 0) > 0) ...[
                const SizedBox(height: 4),
                Text('Pe card mai rămân ${outcome.usesLeft} folosiri.', textAlign: TextAlign.center, style: PaType.text(12, color: Pa.e100)),
              ],
            ]),
          ),
        ),
        const SizedBox(height: 20),
      ] else if (outcome is _OutcomeError) ...[
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF43F5E), Color(0xFFE11D48)]),
            ),
            child: Column(children: [
              const Icon(Icons.cancel_rounded, size: 48, color: Colors.white),
              const SizedBox(height: 8),
              Text('Nu se aplică reducerea', textAlign: TextAlign.center, style: PaType.text(18, weight: FontWeight.w700, color: Colors.white, height: 1.3)),
              const SizedBox(height: 4),
              Text(outcome.message, textAlign: TextAlign.center, style: PaType.text(14, color: const Color(0xFFFFF1F2))),
            ]),
          ),
        ),
        const SizedBox(height: 20),
      ],
      if (_running) ...[
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Container(
            color: const Color(0xFF0F172A),
            constraints: wide ? BoxConstraints(maxHeight: maxH) : const BoxConstraints(),
            child: AspectRatio(
              aspectRatio: wide ? 4 / 3 : 1,
              child: Stack(fit: StackFit.expand, children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _onDetect,
                  errorBuilder: (_, error) {
                    _cameraFailed(_controller, error);
                    return const SizedBox.shrink();
                  },
                ),
                IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.all(40),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xB3FFFFFF), width: 2),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
      // The web's `space-y-5` also counts the hidden video box, so the idle button keeps its 20px top margin.
      if (!_running && outcome == null) const SizedBox(height: 20),
      if (_running)
        PaButton('Oprește camera', icon: 'close', kind: PaBtnKind.soft, block: true, onTap: _stop)
      else
        PaButton(
          _submitting
              ? 'Se validează…'
              : outcome != null
                  ? 'Scanează următorul cod'
                  : 'Scanează codul studentului',
          icon: 'camera',
          block: true,
          busy: _submitting,
          onTap: _submitting ? null : _start,
        ),
      if (_cameraError.isNotEmpty) ...[
        const SizedBox(height: 20),
        Semantics(
          liveRegion: true,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF1F2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFFECDD3)),
            ),
            child: Text(_cameraError, style: PaType.text(14, weight: FontWeight.w500, color: const Color(0xFFBE123C), height: 20 / 14)),
          ),
        ),
      ],
      if (!_running && outcome == null && _cameraError.isEmpty) ...[
        const SizedBox(height: 20),
        Text(
          'Cere studentului cardul de reducere din aplicație și ține QR-ul în fața camerei.',
          textAlign: TextAlign.center,
          style: PaType.hint,
        ),
      ],
    ]);
  }
}

String _describeCameraError(MobileScannerException error) => switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied => 'Accesul la cameră a fost refuzat. Permite accesul din setările dispozitivului și încearcă din nou.',
      MobileScannerErrorCode.unsupported => 'Dispozitivul sau browserul tău nu oferă suport pentru accesul direct la cameră.',
      _ => 'Nu am putut porni camera. Încearcă din nou${kIsWeb ? ' sau deschide pagina în browser' : ''}.',
    };
