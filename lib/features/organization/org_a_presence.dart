import '../../core/ui/motion.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../core/exports/files.dart';
import '../../core/exports/qr.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../../core/ui/overlays.dart';
import '../student/event_detail.dart' show publicSite;
import '../student/presence.dart' show ScanStage, cameraError;
import 'org_a_common.dart';

// features/organization/presence/PaPresence.tsx (useValidationCode) and PaScanner.tsx (useCheckinScanner).

const _durations = [4, 8, 24];

class OaPresence extends ConsumerStatefulWidget {
  const OaPresence({super.key, required this.oppId, this.expired = false});
  final String oppId;
  final bool expired;
  @override
  ConsumerState<OaPresence> createState() => _OaPresenceState();
}

class _OaPresenceState extends ConsumerState<OaPresence> {
  String? _code, _expiresAt;
  int _hours = 8;
  bool _qrExpired = false, _generating = false, _loading = true, _savingMode = false, _downloading = false;
  String _error = '';
  String _mode = 'student_scans';

  bool get _organizerScans => _mode == 'organizer_scans';
  String? get _qrValue => _code == null ? null : '$publicSite/app/validate/${widget.oppId}/$_code';

  @override
  void initState() {
    super.initState();
    _fetch();
  }

  Future<void> _fetch() async {
    try {
      final data = asMap(await api.get('/api/cv/generate-code/${widget.oppId}'));
      if (data['checkin_mode'] != null) _mode = str(data['checkin_mode']);
      final a = asMap(data['active_code']);
      if (a.isNotEmpty) {
        _code = str(a['code']);
        _expiresAt = a['expires_at']?.toString();
        _hours = toInt(a['valid_duration_hours'], 8);
        _qrExpired = truthy(a['is_expired']);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _generate() async {
    if (widget.expired) return;
    setState(() { _generating = true; _error = ''; });
    try {
      final data = asMap(await api.post('/api/cv/generate-code/${widget.oppId}', {'duration_hours': _hours}));
      if (mounted) { setState(() {
        _code = str(data['code']);
        _expiresAt = data['expires_at']?.toString();
        _hours = toInt(data['valid_duration_hours'], _hours);
        _qrExpired = false;
      }); }
    } catch (e) {
      setState(() => _error = e is ApiError && e.message != 'Something went wrong' ? e.message : 'Eroare la generare cod QR.');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<void> _setMode(String mode) async {
    if (mode == _mode || widget.expired) return;
    setState(() { _savingMode = true; _error = ''; });
    try {
      await api.patch('/api/cv/checkin-mode/${widget.oppId}', {'mode': mode});
      if (mounted) { setState(() {
        _mode = mode;
        if (mode == 'organizer_scans') { _code = null; _expiresAt = null; }
      }); }
    } catch (e) {
      setState(() => _error = e is ApiError && e.message != 'Something went wrong' ? e.message : 'Nu am putut schimba modul de prezență.');
    } finally {
      if (mounted) setState(() => _savingMode = false);
    }
  }

  Future<void> _download() async {
    final v = _qrValue;
    if (v == null) return;
    setState(() => _downloading = true);
    try {
      await saveExport(await qrPng(v), 'cod-qr-validare-eveniment-${widget.oppId}.png', 'image/png');
    } catch (e) { toast('$e', error: true);
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const p = 'orgApp.presence';
    final exp = widget.expired;
    final until = _expiresAt == null ? '' : fmtDate(DateTime.tryParse(_expiresAt!)?.toUtc(), 'HH:mm', d.locale);
    Widget body;
    if (_loading) {
      body = const PaSkeleton(height: 320);
    } else if (_organizerScans && !exp) {
      body = OaPane(key: const ValueKey('scan'), child: OaScanner(oppId: widget.oppId));
    } else {
      body = OaPane(key: const ValueKey('show'), child: OaStack(gap: 14, children: [
        PaCard(pad: true, child: OaStack(gap: 12, cross: CrossAxisAlignment.center, children: [
          if (_qrValue != null)
            Opacity(opacity: exp || _qrExpired ? .5 : 1, child: ColorFiltered(
              colorFilter: exp || _qrExpired ? const ColorFilter.matrix([.33, .33, .33, 0, 0, .33, .33, .33, 0, 0, .33, .33, .33, 0, 0, 0, 0, 0, 1, 0]) : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
              child: ClipRRect(borderRadius: BorderRadius.circular(18), child: QrImageView(data: _qrValue!, size: 260, padding: const EdgeInsets.all(12), backgroundColor: Colors.white)),
            ))
          else
            Container(width: 72, height: 72, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(22)), child: const Center(child: PaIcon('qr', size: 36, color: Pa.b700))),
          if (_code != null && !exp) PaStatus(_qrExpired ? d.t('$p.qrExpired') : d.t('$p.validUntil', {'time': until}), tone: _qrExpired ? PaStTone.bad : PaStTone.ok),
          Text(_code != null ? d.t('$p.showHint') : d.t('$p.noCode'), textAlign: TextAlign.center, style: PaType.sub),
        ])),
        if (!exp) OaStack(children: [
          OaLbl(d.t('$p.validity')),
          PaSegmented(items: [for (final h in _durations) d.t('$p.hours', {'n': h})], index: _durations.indexOf(_hours).clamp(0, 2), onChanged: (i) => setState(() => _hours = _durations[i])),
        ]),
        if (_code == null)
          PaButton(_generating ? d.t('$p.generating') : d.t('$p.generate', {'n': _hours}), icon: 'qr', size: PaBtnSize.lg, block: true, onTap: _generating || exp ? null : _generate)
        else
          Row(children: [
            Expanded(child: PaButton(d.t('$p.download'), icon: 'download', kind: PaBtnKind.soft, block: true, onTap: _downloading || exp ? null : _download)),
            const SizedBox(width: 10),
            Expanded(child: PaButton(_generating ? d.t('$p.generating') : d.t('$p.regenerate'), kind: PaBtnKind.soft, block: true, onTap: _generating || exp ? null : _generate)),
          ]),
        if (_code != null) Text(d.t('$p.regenerateHint'), style: PaType.hint),
      ]));
    }
    return OaStack(gap: 14, children: [
      if (!exp) Semantics(label: d.t('$p.whoScans'), child: PaSegmented(items: [d.t('$p.theyScan'), d.t('$p.iScan')], index: _organizerScans ? 1 : 0,
          onChanged: (i) { if (!_savingMode) _setMode(i == 1 ? 'organizer_scans' : 'student_scans'); })),
      if (exp) PaNote(d.t('$p.expired'), tone: PaNoteTone.amber),
      if (_error.isNotEmpty) PaNote(_error, tone: PaNoteTone.red),
      DirectionalSwitcher(index: _organizerScans ? 1 : 0, child: body),
    ]);
  }
}

/// PaScanner: the camera at the door reads each student's personal QR and confirms the presence.
class OaScanner extends ConsumerStatefulWidget {
  const OaScanner({super.key, required this.oppId});
  final String oppId;
  @override
  ConsumerState<OaScanner> createState() => _OaScannerState();
}

class _OaScannerState extends ConsumerState<OaScanner> {
  MobileScannerController? _camera;
  String _cameraError = '';
  Map<String, dynamic>? _outcome;
  final List<(int, String)> _checked = [];
  int _scanSeq = 0;
  bool _busy = false;
  String _lastToken = '';
  DateTime _lastAt = DateTime.fromMillisecondsSinceEpoch(0);
  /// How long a scan's result stays over the camera: a success closes the camera after it, an error lets it scan again.
  static const _flashMs = 1500;
  Map<String, dynamic>? _flash;
  Timer? _flashTimer;
  final _resultKey = GlobalKey();

  @override
  void dispose() { _flashTimer?.cancel(); _camera?.dispose(); super.dispose(); }

  /// Once per scan: the result over the camera, then (a success) the camera closes and the card comes into view.
  void _showFlash(Map<String, dynamic> outcome) {
    if (_camera == null) return;
    _flashTimer?.cancel();
    setState(() => _flash = outcome);
    _flashTimer = Timer(const Duration(milliseconds: _flashMs), () {
      if (!mounted) return;
      setState(() => _flash = null);
      if (outcome['ok'] != true) return;
      _stop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _resultKey.currentContext;
        if (ctx != null && ctx.mounted) {
          Scrollable.ensureVisible(ctx, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
              duration: MediaQuery.disableAnimationsOf(ctx) ? Duration.zero : const Duration(milliseconds: 300));
        }
      });
    });
  }

  void _start() => setState(() { _cameraError = ''; _outcome = null; _camera = MobileScannerController(formats: const [BarcodeFormat.qrCode]); });
  void _stop() { _camera?.dispose(); setState(() => _camera = null); }

  Future<void> _found(BarcodeCapture c) async {
    final token = c.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (token == null || _busy) return;
    final now = DateTime.now();
    if (token == _lastToken && now.difference(_lastAt).inMilliseconds < 4000) return;
    _lastToken = token; _lastAt = now;
    _busy = true;
    try {
      final data = asMap(await api.post('/api/cv/checkin/${widget.oppId}', {'token': token}));
      final program = truthy(data['program']);
      if (mounted) { setState(() {
        _outcome = {
          'ok': true, 'name': str(data['student_name']), 'already': truthy(data['already_checked_in']),
          if (program) 'attended': toInt(data['attended']), if (program) 'held': toInt(data['held']),
          'interview': truthy(data['interview']), 'meeting': truthy(data['meeting']),
        };
        if (!truthy(data['already_checked_in'])) _checked.insert(0, (++_scanSeq, str(data['student_name'])));
      }); }
      _showFlash(_outcome!);
      HapticFeedback.mediumImpact();
    } catch (e) {
      setState(() => _outcome = {'ok': false, 'message': e is ApiError ? (e.status == null ? 'Fără conexiune. Încearcă din nou.' : e.message == 'Something went wrong' ? 'Scanarea nu a reușit.' : e.message) : 'Fără conexiune. Încearcă din nou.'});
      _showFlash(_outcome!);
    } finally {
      _busy = false;
    }
  }

  String _text(Map<String, dynamic> o) {
    final already = o['already'] == true;
    if (o['meeting'] == true) return already ? 'Prezența la ședință era deja notată.' : 'Prezent(ă) la ședință. Apare în fișa lui de activitate, nu în CV.';
    if (o['interview'] == true) return already ? 'Prezența la interviu era deja notată.' : 'Prezent(ă) la interviu. Devine voluntar doar după ce îl/o accepți.';
    if (o['held'] != null) return already ? 'Era deja notat(ă) la întâlnirea de azi.' : 'Prezent(ă) la întâlnirea de azi.';
    return already ? 'Era deja scanat(ă). Nu s-a schimbat nimic.' : 'Prezență confirmată. Activitatea a fost adăugată în CV.';
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const p = 'orgApp.presence';
    final running = _camera != null;
    final o = _outcome;
    final again = o?['already'] == true;
    return OaStack(gap: 14, children: [
      ScanStage(child: Stack(fit: StackFit.expand, children: [
        if (running) MobileScanner(controller: _camera, onDetect: _found, errorBuilder: (context, error) {
          WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && _camera != null) { setState(() => _cameraError = cameraError(error.errorCode)); _stop(); } });
          return const SizedBox();
        }) else const Center(child: PaIcon('qr', size: 44, color: Color(0xBFFFFFFF))),
        LayoutBuilder(builder: (context, c) {
          final inset = c.maxWidth * .16;
          return Stack(children: [Positioned(left: inset, top: inset, right: inset, bottom: inset, child: Container(
            decoration: BoxDecoration(borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xD9FFFFFF), width: 3),
                boxShadow: const [BoxShadow(color: Color(0x40064E3B), spreadRadius: 999)]),
          ))]);
        }),
        Positioned(left: 0, right: 0, bottom: 18, child: Text(running ? d.t('$p.scanHint') : d.t('$p.scanIdle'), textAlign: TextAlign.center, style: PaType.text(13, weight: FontWeight.w600, color: Pa.e100))),
        if (_flash != null) _ScanFlash(key: ValueKey(_flash), ok: _flash!['ok'] == true, name: str(_flash!['name']), text: _flash!['ok'] == true ? _text(_flash!) : str(_flash!['message'])),
      ])),
      running
          ? PaButton(d.t('$p.stopCamera'), kind: PaBtnKind.soft, size: PaBtnSize.lg, block: true, onTap: _stop)
          : PaButton(_checked.isNotEmpty || o != null ? d.t('$p.scanNext') : d.t('$p.startCamera'), icon: 'qr', size: PaBtnSize.lg, block: true, onTap: _start),
      if (!running) Text(d.t('$p.inAppOnly'), textAlign: TextAlign.center, style: PaType.hint),
      if (_cameraError.isNotEmpty) PaNote(_cameraError, tone: PaNoteTone.red),
      if (o != null && o['ok'] == true) PaRise(key: ValueKey(o), child: Container(
        key: _resultKey,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), color: again ? Pa.a50 : null,
            gradient: again ? null : const LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: [Pa.e700, Pa.e500])),
        child: Row(children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)), child: const Center(child: PaIcon('check', size: 26, color: Pa.e700))),
          const SizedBox(width: 12),
          Expanded(child: DefaultTextStyle(style: TextStyle(color: again ? Pa.a700 : Colors.white), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(o['name']), style: PaType.text(16, weight: FontWeight.w700, color: again ? Pa.a700 : Colors.white)),
            Text(_text(o), style: PaType.text(13, color: again ? Pa.a700 : Colors.white)),
            if (o['held'] != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(d.t('$p.meetingsSoFar', {'n': o['attended'] ?? 0, 'held': o['held']}),
                style: PaType.text(12, weight: FontWeight.w700, color: again ? Pa.a700 : Colors.white))),
          ]))),
        ]),
      )),
      if (o != null && o['ok'] == false) PaNote(str(o['message']), tone: PaNoteTone.red),
      if (_checked.isNotEmpty) PaCard(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(padding: const EdgeInsets.fromLTRB(16, 12, 16, 0), child: AnimatedNumberText(d.t('$p.scannedNow', {'n': _checked.length}), style: PaType.hint.copyWith(fontWeight: FontWeight.w700, fontVariations: const [FontVariation('wght', 700)]))),
        AnimatedReorderList<(int, String)>(
          items: _checked,
          keyOf: (entry) => entry.$1,
          separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
          itemBuilder: (_, entry) => PaRow(leading: const PaIco('check', tone: PaIcoTone.em), title: entry.$2, chevron: false),
        ),
      ])),
    ]);
  }
}

/// `.scanflash` over the camera: emerald (a success, with the name) or red (an error), a white tile with the mark.
class _ScanFlash extends StatelessWidget {
  const _ScanFlash({super.key, required this.ok, required this.name, required this.text});
  final bool ok;
  final String name, text;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        // pa-fade .25s; the tile pops in over .4s
        tween: Tween(begin: 0, end: 1), duration: Motion.of(context, const Duration(milliseconds: 400)), curve: Pa.ease,
        builder: (context, t, _) => Opacity(
          opacity: (t / .625).clamp(0, 1),
          child: Container(
            color: ok ? const Color(0xD1064E3B) : const Color(0xC77F1D1D),
            padding: const EdgeInsets.all(24),
            alignment: Alignment.center,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Transform.scale(scale: .8 + .2 * t, child: Container(
                width: 72, height: 72,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24)),
                child: Center(child: PaIcon(ok ? 'check' : 'close', size: 40, color: ok ? Pa.e700 : Pa.danger)),
              )),
              const SizedBox(height: 10),
              if (ok) ...[
                Text(name, textAlign: TextAlign.center, style: PaType.text(20, weight: FontWeight.w800, color: Colors.white, height: 1.2)),
                const SizedBox(height: 10),
              ],
              Opacity(opacity: .9, child: Text(text, textAlign: TextAlign.center, style: PaType.text(13, color: Colors.white))),
            ]),
          ),
        ),
      );
}
