import '../../core/ui/motion.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/api/api.dart';
import '../../core/exports/qr.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/overlays.dart';
import '../student/presence.dart' show ScanStage, cameraError;
import 'faculty_ui.dart';

// features/organization/presence/PaPresence.tsx, useValidationCode.ts, PaScanner.tsx and
// useCheckinScanner.ts: attendance at an event, both ways (a faculty event works the same).

const _durations = [4, 8, 24];

class FacPresence extends ConsumerStatefulWidget {
  const FacPresence({super.key, required this.oppId, this.isOppExpired = false});
  final String oppId;
  final bool isOppExpired;
  @override
  ConsumerState<FacPresence> createState() => _FacPresenceState();
}

class _FacPresenceState extends ConsumerState<FacPresence> {
  String? _code, _expiresAt;
  int _duration = 8;
  bool _qrExpired = false, _generating = false, _loadingInitial = true, _downloading = false, _savingMode = false;
  String _error = '';
  String _mode = 'student_scans';

  bool get _organizerScans => _mode == 'organizer_scans';
  String? get _qrValue => _code == null ? null : '${Env.siteBase}/app/validate/${widget.oppId}/$_code';

  @override
  void initState() {
    super.initState();
    _fetchActive();
  }

  Future<void> _fetchActive() async {
    try {
      final data = asMap(await api.get('/api/cv/generate-code/${widget.oppId}'));
      if (!mounted) return;
      setState(() {
        if (data['checkin_mode'] != null) _mode = str(data['checkin_mode']);
        final active = asMap(data['active_code']);
        if (active.isNotEmpty) {
          _code = str(active['code']);
          _expiresAt = active['expires_at']?.toString();
          _duration = toInt(active['valid_duration_hours'], 8) == 0 ? 8 : toInt(active['valid_duration_hours'], 8);
          _qrExpired = truthy(active['is_expired']);
        }
      });
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loadingInitial = false);
    }
  }

  Future<void> _generate() async {
    if (widget.isOppExpired) return;
    final duration = _duration;
    setState(() { _generating = true; _error = ''; });
    try {
      final data = asMap(await api.post('/api/cv/generate-code/${widget.oppId}', {'duration_hours': duration}));
      if (mounted) { setState(() {
        _code = str(data['code']);
        _expiresAt = data['expires_at']?.toString();
        _duration = toInt(data['valid_duration_hours']) > 0 ? toInt(data['valid_duration_hours']) : duration;
        _qrExpired = false;
      }); }
    } catch (e) {
      setState(() => _error = e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Eroare la generare cod QR.');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  // Switching to organizer scans retires the shown code on the server, so it is cleared here too.
  Future<void> _setMode(String mode) async {
    if (mode == _mode || widget.isOppExpired) return;
    setState(() { _savingMode = true; _error = ''; });
    try {
      await api.patch('/api/cv/checkin-mode/${widget.oppId}', {'mode': mode});
      if (mounted) { setState(() {
        _mode = mode;
        if (mode == 'organizer_scans') { _code = null; _expiresAt = null; }
      }); }
    } catch (e) {
      setState(() => _error = e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Nu am putut schimba modul de prezență.');
    } finally {
      if (mounted) setState(() => _savingMode = false);
    }
  }

  Future<void> _download() async {
    final value = _qrValue;
    if (value == null) return;
    setState(() => _downloading = true);
    try {
      await facSaveFile(await qrPng(value), 'cod-qr-validare-eveniment-${widget.oppId}.png', 'image/png');
    } catch (e) {
      toast('$e', error: true);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String p(String k, [Map<String, Object?> v = const {}]) => d.t('orgApp.presence.$k', v);
    final expired = widget.isOppExpired;
    final until = _expiresAt == null ? '' : fmtDate(DateTime.tryParse(_expiresAt!)?.toUtc(), 'HH:mm', 'ro');
    final dim = expired || _qrExpired;

    final Widget pane;
    if (_loadingInitial) {
      pane = const PaSkeleton(height: 320);
    } else if (_organizerScans && !expired) {
      pane = KeyedSubtree(key: const ValueKey('scan'), child: _Scanner(oppId: widget.oppId));
    } else {
      pane = KeyedSubtree(key: const ValueKey('show'), child: FacStack(gap: 14, children: [
        PaCard(pad: true, child: FacStack(gap: 12, center: true, children: [
          if (_qrValue != null)
            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 260), child: AspectRatio(aspectRatio: 1, child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Opacity(opacity: dim ? .5 : 1, child: ColorFiltered(
                colorFilter: dim ? const ColorFilter.matrix([.2126, .7152, .0722, 0, 0, .2126, .7152, .0722, 0, 0, .2126, .7152, .0722, 0, 0, 0, 0, 0, 1, 0])
                    : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                child: QrImageView(data: _qrValue!, backgroundColor: Colors.white, padding: const EdgeInsets.all(10)),
              )),
            )))
          else
            const FacIco('qr', size: 72, radius: 22, iconSize: 36),
          if (_code != null && !expired)
            PaStatus(_qrExpired ? p('qrExpired') : p('validUntil', {'time': until}), tone: _qrExpired ? PaStTone.bad : PaStTone.ok),
          Text(_code != null ? p('showHint') : p('noCode'), textAlign: TextAlign.center, style: PaType.sub),
        ])),
        if (!expired) FacStack(children: [
          Text(p('validity'), style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
          PaSegmented(items: [for (final h in _durations) p('hours', {'n': h})], index: _durations.indexOf(_duration),
              onChanged: (i) => setState(() => _duration = _durations[i])),
        ]),
        if (_code == null)
          PaButton(_generating ? p('generating') : p('generate', {'n': _duration}), icon: 'qr', size: PaBtnSize.lg, block: true,
              onTap: _generating || expired ? null : _generate)
        else
          Row(children: [
            Expanded(child: PaButton(p('download'), icon: 'download', kind: PaBtnKind.soft, block: true, onTap: _downloading || expired ? null : _download)),
            const SizedBox(width: 10),
            Expanded(child: PaButton(_generating ? p('generating') : p('regenerate'), kind: PaBtnKind.soft, block: true, onTap: _generating || expired ? null : _generate)),
          ]),
        if (_code != null) Text(p('regenerateHint'), style: PaType.hint),
      ]));
    }

    return FacStack(gap: 14, children: [
      if (!expired) Opacity(
        opacity: _savingMode ? .7 : 1,
        child: PaSegmented(items: [p('theyScan'), p('iScan')], index: _organizerScans ? 1 : 0,
            onChanged: (i) { if (!_savingMode) _setMode(i == 1 ? 'organizer_scans' : 'student_scans'); }),
      ),
      if (expired) PaNote(p('expired'), tone: PaNoteTone.amber),
      if (_error.isNotEmpty) PaNote(_error, tone: PaNoteTone.red),
      DirectionalSwitcher(index: _organizerScans ? 1 : 0, child: pane),
    ]);
  }
}

/// The organizer's camera at the door, on the emerald stage; every scan is listed below.
class _Scanner extends ConsumerStatefulWidget {
  const _Scanner({required this.oppId});
  final String oppId;
  @override
  ConsumerState<_Scanner> createState() => _ScannerState();
}

class _ScannerState extends ConsumerState<_Scanner> {
  MobileScannerController? _camera;
  String _cameraError = '';
  Map<String, dynamic>? _outcome;
  final _checkedIn = <String>[];
  bool _busy = false;
  String _lastToken = '';
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() { _camera?.dispose(); super.dispose(); }

  void _start() => setState(() {
        _cameraError = '';
        _outcome = null;
        _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
      });

  void _stop() {
    _camera?.dispose();
    setState(() => _camera = null);
  }

  void _found(BarcodeCapture capture) {
    if (_busy) return;
    final token = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (token == null) return;
    final now = DateTime.now();
    if (token == _lastToken && now.difference(_lastAt).inMilliseconds < 4000) return;
    _lastToken = token;
    _lastAt = now;
    _submit(token);
  }

  Future<void> _submit(String token) async {
    _busy = true;
    try {
      final data = asMap(await api.post('/api/cv/checkin/${widget.oppId}', {'token': token}));
      if (!mounted) return;
      final program = truthy(data['program']);
      setState(() {
        _outcome = {
          'kind': 'ok', 'name': str(data['student_name']), 'already': truthy(data['already_checked_in']),
          'attended': program ? data['attended'] : null, 'held': program ? data['held'] : null,
          'interview': truthy(data['interview']), 'meeting': truthy(data['meeting']),
        };
        if (!truthy(data['already_checked_in'])) _checkedIn.insert(0, str(data['student_name']));
      });
      HapticFeedback.mediumImpact();
    } catch (e) {
      if (!mounted) return;
      final msg = e is ApiError && e.status != null && e.status! > 0
          ? (e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Scanarea nu a reușit.')
          : 'Fără conexiune. Încearcă din nou.';
      setState(() => _outcome = {'kind': 'error', 'message': msg});
    } finally {
      _busy = false;
    }
  }

  /// outcomeText: what the scanner says after one QR.
  static String _text(Map<String, dynamic> o) {
    final already = o['already'] == true;
    if (o['meeting'] == true) return already ? 'Prezența la ședință era deja notată.' : 'Prezent(ă) la ședință. Apare în fișa lui de activitate, nu în CV.';
    if (o['interview'] == true) return already ? 'Prezența la interviu era deja notată.' : 'Prezent(ă) la interviu. Devine voluntar doar după ce îl/o accepți.';
    if (o['held'] != null) return already ? 'Era deja notat(ă) la întâlnirea de azi.' : 'Prezent(ă) la întâlnirea de azi.';
    return already ? 'Era deja scanat(ă). Nu s-a schimbat nimic.' : 'Prezență confirmată. Activitatea a fost adăugată în CV.';
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String p(String k, [Map<String, Object?> v = const {}]) => d.t('orgApp.presence.$k', v);
    final running = _camera != null;
    final o = _outcome;
    return FacStack(gap: 14, children: [
      ScanStage(child: Stack(fit: StackFit.expand, children: [
        if (running)
          MobileScanner(controller: _camera, onDetect: _found, errorBuilder: (context, error) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _camera != null) { setState(() => _cameraError = cameraError(error.errorCode)); _stop(); }
            });
            return const SizedBox();
          })
        else
          const Center(child: PaIcon('qr', size: 44, color: Color(0xBFFFFFFF))),
        const _ScanFrame(),
        Positioned(left: 0, right: 0, bottom: 18, child: Text(running ? p('scanHint') : p('scanIdle'), textAlign: TextAlign.center,
            style: PaType.text(13, weight: FontWeight.w600, color: Pa.e100))),
      ])),
      if (running) PaButton(p('stopCamera'), kind: PaBtnKind.soft, size: PaBtnSize.lg, block: true, onTap: _stop)
      else PaButton(p('startCamera'), icon: 'qr', size: PaBtnSize.lg, block: true, onTap: _start),
      if (_cameraError.isNotEmpty) PaNote(_cameraError, tone: PaNoteTone.red),
      if (o != null && o['kind'] == 'ok') PaRise(key: ValueKey(o), child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          color: o['already'] == true ? Pa.a50 : null,
          gradient: o['already'] == true ? null : const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.e700, Pa.e500]),
        ),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: o['already'] == true ? Pa.a700 : Colors.white),
          child: Row(children: [
            Container(width: 44, height: 44, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                child: const Center(child: PaIcon('check', size: 26, color: Pa.e700))),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(o['name']), style: PaType.text(16, weight: FontWeight.w700)),
              Text(_text(o), style: PaType.text(13)),
              if (o['held'] != null) Padding(padding: const EdgeInsets.only(top: 2),
                  child: Text(p('meetingsSoFar', {'n': o['attended'] ?? 0, 'held': o['held']}), style: PaType.text(12, weight: FontWeight.w700))),
            ])),
          ]),
        ),
      )),
      if (o != null && o['kind'] == 'error') PaNote(str(o['message']), tone: PaNoteTone.red),
      if (_checkedIn.isNotEmpty) PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: Text(p('scannedNow', {'n': _checkedIn.length}), style: PaType.hint.copyWith(fontWeight: FontWeight.w700))),
        for (final (i, name) in _checkedIn.indexed) ...[
          if (i > 0) const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
          FacRow(leading: const PaIco('check', tone: PaIcoTone.em), title: name),
        ],
      ])),
    ]);
  }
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
