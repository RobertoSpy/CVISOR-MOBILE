
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/environment.dart';
import '../../core/format.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/select_field.dart';
import '../../core/ui/widgets.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle, paLabeled;
import '../common/qr_scanner.dart';
import '../../core/exports/files.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';
import '../../core/exports/markup.dart';
import 'site_page.dart';
import '../../core/ui/motion.dart';
class PartnerScannerScreen extends StatefulWidget {
  const PartnerScannerScreen({super.key, this.secret});
  final String? secret;
  @override
  State<PartnerScannerScreen> createState() => _PartnerState();
}

class _PartnerState extends State<PartnerScannerScreen> {
  static const _storage = FlutterSecureStorage();
  static final _storageKey = '${AppEnvironment.current.storageScope}.partner_scan_key';
  final _keyInput = TextEditingController();
  String? _secret, _error;
  Map<String, dynamic>? _summary, _outcome, _report;
  bool _loading = true, _reporting = false;
  late String _month = bucharestDay().substring(0, 7);
  PdfExport? _document;
  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _keyInput.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    String? saved;
    try {
      saved = await _storage.read(key: _storageKey);
    } catch (_) {}
    final secret = widget.secret ?? saved;
    if (secret == null || secret.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    await _load(secret);
    if (mounted && widget.secret != null) context.replace('/partener');
  }

  Future<void> _load(String secret) async {
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      secret = secret.trim();
      final link = Uri.tryParse(secret);
      if (link != null && link.hasScheme) {
        try {
          secret = link.queryParameters['k'] ?? Uri.splitQueryString(link.fragment)['k'] ?? '';
        } catch (_) { throw ApiError('Link de scanare invalid.'); }
        if (secret.isEmpty) throw ApiError('Link de scanare invalid.');
      }
      final data = asMap(await api.partner('GET', '/api/partner/me', secret));
      if (asMap(data['partner']).isEmpty) {
        throw ApiError('Link de scanare invalid.');
      }
      try {
        await _storage.write(key: _storageKey, value: secret);
      } catch (_) {}
      if (mounted) {
        setState(() {
          _secret = secret;
          _summary = data;
        });
      }
    } catch (error) {
      if (error case ApiError(status: 401)) {
        try {
          await _storage.delete(key: _storageKey);
        } catch (_) {}
      }
      if (mounted) {
        setState(() {
          _error = '$error';
          _summary = null;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _redeem(String code) async {
    if (mounted) setState(() => _outcome = null);
    final data = asMap(
      await api.partner(
        'POST',
        '/api/partner/redeem',
        _secret!,
        body: {'token': code},
      ),
    );
    if (mounted) setState(() => _outcome = data);
    await _load(_secret!);
  }

  Future<void> _loadReport() async {
    if (mounted) { setState(() {
      _reporting = true;
      _error = null;
    }); }
    try {
      final data = asMap(
        await api.partner(
          'GET',
          '/api/partner/report',
          _secret!,
          params: {'month': _month},
        ),
      );
      if (mounted) {
        setState(() {
        _report = data;
        final title = '${asMap(_summary?['partner'])['name']} · $_month';
        final source = '<h1>${exportText(title)}</h1><h2>Raport lunar</h2>${exportTable(['Data și ora', 'Student', 'Recompensă', 'Nivel', 'Reducere (%)'], [for (final r in asList(data['uses'])) [fmtDate(r['redeemed_at'], 'dd.MM.y HH:mm', 'ro'), r['student_name'], r['reward_title'], r['level'], r['percent']]])}';
        _document = PdfExport(title: title, filename: 'raport-cvisor-$_month.pdf', build: () => htmlPdf(source, title: title));
      });
      }
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _reporting = false);
    }
  }

  Future<void> _csv() async {
    final rows = asList(_report?['uses']);
    try {
      await saveCsv([
        ['Data și ora', 'Student', 'Recompensă', 'Nivel', 'Reducere (%)'],
        for (final row in rows) [row['redeemed_at'], row['student_name'], row['reward_title'], row['level'], row['percent']],
      ], 'raport-cvisor-$_month.csv');
    } catch (error) { if (mounted) setState(() => _error = '$error'); }
  }

  Future<void> _pdf() async {
    final document = _document;
    if (document != null) await previewPdf(context, document);
  }

  @override
  Widget build(BuildContext context) {
    final partner = asMap(_summary?['partner']);
    final now = bucharest(DateTime.now());
    final months = [
      for (var i = 0; i < 12; i++)
        '${DateTime(now.year, now.month - i).year}-${DateTime(now.year, now.month - i).month.toString().padLeft(2, '0')}',
    ];
    if (!_loading && _summary == null) {
      // app/partener: no header; the card in a 448px column over two soft glows, then the site footer.
      return Scaffold(
        backgroundColor: Pa.ground,
        body: Stack(children: [
          Positioned.fill(child: IgnorePointer(child: ClipRect(child: Stack(clipBehavior: Clip.none, children: [
            Positioned(left: -160, top: -224, width: 576, height: 576, child: _glow(const Color(0x3D3B82F6))),
            Positioned(right: -192, top: 160, width: 544, height: 544, child: _glow(const Color(0x3310B981))),
          ])))),
          SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 448), child: Padding(
              padding: EdgeInsets.fromLTRB(16, MediaQuery.paddingOf(context).top + 24 + 40, 16, 40),
              child: Container(
                padding: const EdgeInsets.all(32),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: const Color(0xFFE2E8F0)), boxShadow: const [
                  BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)),
                  BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8)),
                ]),
                child: Column(children: [
                  Text('Scanner recompense CVISOR', textAlign: TextAlign.center, style: PaType.disp(24, height: 32 / 24, color: const Color(0xFF0F172A))
                      .copyWith(fontVariations: const [FontVariation('wght', 800), FontVariation('wdth', 100), FontVariation('opsz', 24)])),
                  const SizedBox(height: 12),
                  Text(_error ?? 'Deschide linkul de scanare primit de la echipa CVISOR. Linkul identifică locația ta și rămâne salvat pe acest telefon.',
                      textAlign: TextAlign.center, style: PaType.text(14, color: const Color(0xFF475569), height: 1.625)),
                  // In the installed app the link may open in the browser instead: the key can be pasted here.
                  if (!kIsWeb) ...[
                    const SizedBox(height: 16),
                    paLabeled('Cheia de scanare', TextField(controller: _keyInput, obscureText: true, autocorrect: false, enableSuggestions: false,
                        style: paFieldStyle, decoration: paFieldDecoration())),
                    const SizedBox(height: 16),
                    PaButton('Conectează locația', onTap: () => _load(_keyInput.text.trim())),
                  ],
                ]),
              ),
            ))),
            const SiteFooter(),
          ])),
        ]),
      );
    }
    return PublicPage(
      maxWidth: 720,
      children: [
        PublicTitle(str(partner['name'], 'Scanner recompense CVISOR')),
        if (_loading) const PaSkeleton(height: 160),
        if (_error != null) Semantics(liveRegion: true, child: PaNote(_error!)),
        if (!_loading && _summary == null)
          PaCard(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Deschide linkul de scanare primit de la echipa CVISOR. Linkul identifică locația ta și rămâne salvat pe acest telefon.',
                ),
                const SizedBox(height: 16),
                paLabeled('Cheia de scanare', TextField(
                  controller: _keyInput,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  style: paFieldStyle,
                  decoration: paFieldDecoration(),
                )),
                const SizedBox(height: 16),
                PaButton(
                  'Conectează locația',
                  onTap: () => _load(_keyInput.text.trim()),
                ),
              ],
            ),
          ),
        if (_summary != null) ...[
          PaCard(
            pad: true,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    children: [
                      const Text('Azi'),
                      AnimatedNumber(
                        toInt(_summary!['today']),
                        style: PaType.disp(36),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Column(
                    children: [
                      const Text('Total studenți'),
                      AnimatedNumber(
                        toInt(_summary!['total']),
                        style: PaType.disp(36),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if (_outcome != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: PaCard(
                padding: const EdgeInsets.all(24),
                color: Pa.e100,
                child: Column(
                  children: [
                    const Text('Valid'),
                    AnimatedNumberText('-${_outcome!['percent']}%', style: PaType.disp(60)),
                    Text(str(_outcome!['student_name']), style: PaType.title),
                    Text(
                      'Nivel ${_outcome!['level']} · ${_outcome!['reward_title']}',
                    ),
                    if (toInt(_outcome!['uses_left']) > 0)
                      Text(
                        'Pe card mai rămân ${_outcome!['uses_left']} folosiri.',
                      ),
                  ],
                ),
              ),
            ),
          QrCapture(
            onCode: _redeem,
            startLabel: _outcome == null
                ? 'Scanează codul studentului'
                : 'Scanează următorul cod',
            stopLabel: 'Oprește camera',
            cameraError: 'Camera nu este disponibilă. Verifică permisiunea camerei și încearcă din nou.',
          ),
          const SizedBox(height: 24),
          PaCard(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Ultimele reduceri', style: PaType.h3),
                for (final row in asList(_summary!['recent']))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(str(row['student_name'])),
                    subtitle: Text(str(row['reward_title'])),
                    trailing: Text('-${row['percent']}%'),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          PaCard(
            pad: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Raport lunar', style: PaType.h3),
                const SizedBox(height: 16),
                paLabeled('Luna raportului', PaSelectField(
                  key: ValueKey(_month),
                  title: 'Luna raportului',
                  initialValue: _month,
                  decoration: paFieldDecoration(),
                  style: paFieldStyle,
                  options: [for (final month in months) (month, month)],
                  onChanged: _reporting
                      ? null
                      : (value) {
                          if (value == null) return;
                          setState(() {
                            _month = value;
                            _report = null;
                          });
                        },
                )),
                const SizedBox(height: 16),
                PaButton(
                  'Generează raport',
                  busy: _reporting,
                  onTap: _loadReport,
                ),
                if (_report != null) ...[
                  const SizedBox(height: 20),
                  if (_document != null) EmbeddedPdf(document: _document!),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    children: [
                      PaButton('CSV', kind: PaBtnKind.soft, onTap: _csv),
                      PaButton('PDF', kind: PaBtnKind.soft, onTap: _pdf),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// A soft round glow: `radial-gradient(circle, c, transparent 68%)` under `blur-3xl`.
Widget _glow(Color c) => DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(radius: .7071, colors: [c, c.withValues(alpha: c.a * .5), c.withValues(alpha: 0)], stops: const [0, .42, .9])));
