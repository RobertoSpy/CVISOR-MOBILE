import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/ui/widgets.dart';

/// Shared camera lifecycle, duplicate suppression and scan submission for attendance and rewards.
class QrCapture extends StatefulWidget {
  const QrCapture({
    super.key,
    required this.onCode,
    required this.startLabel,
    required this.stopLabel,
    required this.cameraError,
    this.hint,
  });
  final Future<void> Function(String code) onCode;
  final String startLabel, stopLabel, cameraError;
  final String? hint;
  @override
  State<QrCapture> createState() => _QrCaptureState();
}

class _QrCaptureState extends State<QrCapture> with WidgetsBindingObserver {
  MobileScannerController? _controller;
  bool _busy = false;
  String? _error;
  String? _last;
  DateTime? _lastAt;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && _controller != null) _stop();
  }

  void _start() => setState(() {
    _error = null;
    _controller = MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
    );
  });
  void _stop() {
    final camera = _controller;
    _controller = null;
    camera?.dispose();
    if (mounted) setState(() {});
  }

  Future<void> _found(BarcodeCapture capture) async {
    if (_busy) return;
    final code = capture.barcodes
        .map((b) => b.rawValue)
        .whereType<String>()
        .where((v) => v.isNotEmpty)
        .firstOrNull;
    if (code == null ||
        (code == _last && DateTime.now().difference(_lastAt!).inSeconds < 4)) {
      return;
    }
    _last = code;
    _lastAt = DateTime.now();
    // One deliberate scan per redemption, including a rejected code. A rotating QR must not
    // silently trigger another transaction while the person still holds it in front of us.
    _stop();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onCode(code);
      if (mounted) _stop();
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_controller != null)
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              fit: StackFit.expand,
              children: [
                MobileScanner(
                  controller: _controller,
                  onDetect: _found,
                  errorBuilder: (_, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        widget.cameraError,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
                IgnorePointer(
                  child: Container(
                    margin: const EdgeInsets.all(36),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.white, width: 2),
                      borderRadius: BorderRadius.circular(18),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      if (widget.hint != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(widget.hint!, textAlign: TextAlign.center),
        ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Semantics(
            liveRegion: true,
            child: Text(_error!, style: const TextStyle(color: Colors.red)),
          ),
        ),
      PaButton(
        _controller == null ? widget.startLabel : widget.stopLabel,
        icon: 'camera',
        block: true,
        busy: _busy,
        onTap: _busy
            ? null
            : _controller == null
            ? _start
            : _stop,
      ),
    ],
  );
}
