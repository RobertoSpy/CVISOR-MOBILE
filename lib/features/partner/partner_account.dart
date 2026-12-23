import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/address_field.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle;
import '../../core/api/api.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../../core/media_upload.dart';
import '../common/image_crop.dart';
import 'partner_parts.dart';
import 'partner_shell.dart';

final _profileKey = key('/api/partner/profile');

class _FieldSpec {
  const _FieldSpec({
    required this.key,
    required this.label,
    required this.max,
    this.hint,
    this.long = false,
    this.keyboard,
    this.placeholder,
  });
  final String key, label;
  final String? hint, placeholder;
  final int max;
  final bool long;
  final TextInputType? keyboard;
}

const _fields = [
  _FieldSpec(
    key: 'description',
    label: 'Descriere (opțional)',
    hint: 'Ce sunteți și ce primesc studenții. O văd la recompensele voastre.',
    max: 500,
    long: true,
  ),
  _FieldSpec(key: 'address', label: 'Adresa (opțional)', max: 255),
  _FieldSpec(key: 'opening_hours', label: 'Program (opțional)', max: 255),
  _FieldSpec(key: 'phone', label: 'Telefon (opțional)', max: 25, keyboard: TextInputType.phone),
  _FieldSpec(key: 'website', label: 'Site sau pagină (opțional)', max: 255, keyboard: TextInputType.url, placeholder: 'https://'),
];

/// `/partener/cont` (frontend/src/features/rewards/partner/PartnerAccount.tsx):
/// Partner details (auto-saved field by field on blur), link to offer, home-screen instructions, and sign-out.
class PartnerAccountScreen extends ConsumerStatefulWidget {
  const PartnerAccountScreen({super.key});
  @override
  ConsumerState<PartnerAccountScreen> createState() => _PartnerAccountScreenState();
}

class _PartnerAccountScreenState extends ConsumerState<PartnerAccountScreen> {
  final Map<String, TextEditingController> _ctrls = {};
  final Map<String, FocusNode> _nodes = {};
  final Map<String, String> _saved = {};
  bool _initialized = false;
  bool _leaving = false;
  final Map<String, ({String text, bool error})> _status = {};
  bool _logoBusy = false;
  // Serializes field saves so a quick second blur never overtakes the first.
  Future<void> _queue = Future.value();

  @override
  void initState() {
    super.initState();
    for (final f in _fields) {
      _ctrls[f.key] = TextEditingController();
      final node = FocusNode();
      node.addListener(() {
        if (!node.hasFocus) _save(f.key);
      });
      _nodes[f.key] = node;
    }
  }

  @override
  void dispose() {
    for (final c in _ctrls.values) {
      c.dispose();
    }
    for (final n in _nodes.values) {
      n.dispose();
    }
    super.dispose();
  }

  void _syncInitial(Map<String, dynamic> data) {
    if (_initialized || data.isEmpty) return;
    _initialized = true;
    for (final f in _fields) {
      final value = str(data[f.key]);
      _saved[f.key] = value;
      _ctrls[f.key]!.text = value;
    }
    _saved['logo_url'] = str(data['logo_url']);
  }

  /// The logo is framed as the rounded square it is shown in, uploaded, and saved at once.
  Future<void> _pickLogo() async {
    final file = await pickProfileImage(context);
    if (file == null || !mounted) return;
    setState(() => _logoBusy = true);
    try {
      final url = await uploadImage(file, 'avatar');
      if (mounted) _save('logo_url', url);
    } catch (e) {
      if (mounted) setState(() => _status['logo_url'] = (text: e is ApiError && e.message.isNotEmpty ? e.message : 'Nu am putut încărca logo-ul.', error: true));
    } finally {
      if (mounted) setState(() => _logoBusy = false);
    }
  }

  /// [value]: what to save when it is not the text of a field (the logo).
  void _save(String field, [String? value]) {
    if (!_initialized) return;
    final next = value ?? _ctrls[field]!.text.trim();
    if (next == (_saved[field] ?? '')) return;
    setState(() => _status[field] = (text: 'Se salvează…', error: false));
    _queue = _queue.then((_) async {
      try {
        final saved = asMap(await api.patch('/api/partner/profile', {field: next, if (field == 'address') 'addressToken': ?addressToken(next)}));
        if (!mounted) return;
        for (final f in _fields) {
          if (saved.containsKey(f.key)) _saved[f.key] = str(saved[f.key]);
        }
        _saved[field] = saved.containsKey(field) ? str(saved[field]) : next;
        revalidate(ref, _profileKey);
        revalidate(ref, partnerSummaryKey);
        setState(() => _status[field] = (text: 'Salvat. Studenții îl văd de acum.', error: false));
      } catch (e) {
        if (!mounted) return;
        final msg = e is ApiError && e.message.isNotEmpty ? e.message : 'Nu am putut salva.';
        setState(() => _status[field] = (text: msg, error: true));
      }
    });
  }

  Widget _logoField(String name) {
    final url = _saved['logo_url'] ?? '';
    final status = _status['logo_url'];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Logo (opțional)', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
      const SizedBox(height: 6),
      Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(20), child: PaAvatar(name: name, url: url, size: 72, radius: 20, color: Pa.b600)),
        const SizedBox(width: 14),
        Expanded(child: Wrap(spacing: 8, runSpacing: 8, children: [
          PaButton(_logoBusy ? 'Se încarcă…' : url.isEmpty ? 'Alege logo-ul' : 'Schimbă', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _logoBusy ? null : _pickLogo),
          if (url.isNotEmpty && !_logoBusy) PaButton('Scoate', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _save('logo_url', '')),
        ])),
      ]),
      const SizedBox(height: 6),
      Semantics(liveRegion: status != null, child: Text(status?.text ?? 'Apare la recompensele voastre și pe prima pagină CVISOR.',
          style: status == null ? PaType.hint : PaType.text(12, color: status.error ? const Color(0xFFBE123C) : const Color(0xFF64748B)))),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final summaryData = asMap(ref.watch(swr(partnerSummaryKey)).value);
    final pausedAt = asMap(summaryData['partner'])['sales_paused_at'];
    final paused = pausedAt != null && '$pausedAt'.isNotEmpty;

    final profileAsync = ref.watch(swr(_profileKey));
    if (profileAsync.hasValue) _syncInitial(asMap(profileAsync.value));

    return PaPage(
      narrow: true,
      onRefresh: () async {
        revalidate(ref, partnerSummaryKey);
        revalidate(ref, _profileKey);
      },
      children: [
        const PartnerHeader(title: 'Contul partenerului'),
        PaCard(
          pad: true,
          onTap: () => context.push('/partener/cont/oferta'),
          child: Row(children: [
            const PaIcon('gift', size: 22, color: Pa.ink),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Oferta ta', style: PaType.text(16, weight: FontWeight.w600, color: const Color(0xFF0F172A), height: 24 / 16)),
                Text(
                  paused ? 'Vânzarea cardurilor e oprită.' : 'Recompensele, propuneri noi, oprirea vânzării.',
                  style: PaType.text(14, color: const Color(0xFF475569), height: 20 / 14),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            const PaIcon('chevron', size: 18, color: Pa.ink),
          ]),
        ),
        PaCard(
          pad: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Ce văd studenții despre voi', style: PaType.h3),
            Text('Se salvează singur când treci la alt câmp. Numele îl schimbă echipa CVISOR.', style: PaType.hint),
            const SizedBox(height: 16),
            if (!_initialized)
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (var i = 0; i < 4; i++) ...[const PaSkeleton(height: 14, radius: 7, width: 120), const SizedBox(height: 6), const PaSkeleton(height: 48, radius: 14), const SizedBox(height: 16)]])
            else ...[
              _logoField(str(asMap(summaryData['partner'])['name'])),
              const SizedBox(height: 16),
              for (var i = 0; i < _fields.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                _ProfileField(
                  spec: _fields[i],
                  controller: _ctrls[_fields[i].key]!,
                  focusNode: _nodes[_fields[i].key]!,
                  status: _status[_fields[i].key],
                  onPicked: () => _save(_fields[i].key),
                ),
              ],
            ],
          ]),
        ),
        PaCard(
          pad: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('Pune scanerul pe ecranul telefonului', style: PaType.h3),
            const SizedBox(height: 8),
            Text.rich(TextSpan(
              style: PaType.text(14, color: const Color(0xFF475569), height: 1.6),
              children: [
                TextSpan(text: 'iPhone: ', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF0F172A), height: 1.6)),
                const TextSpan(text: 'în Safari, butonul Partajează (pătratul cu săgeată) → „Adaugă pe ecranul principal”.'),
              ],
            )),
            const SizedBox(height: 8),
            Text.rich(TextSpan(
              style: PaType.text(14, color: const Color(0xFF475569), height: 1.6),
              children: [
                TextSpan(text: 'Android: ', style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF0F172A), height: 1.6)),
                const TextSpan(text: 'în Chrome, meniul ⋮ → „Instalează aplicația” sau „Adaugă pe ecranul principal”.'),
              ],
            )),
            const SizedBox(height: 8),
            Text(
              'Iconița CVISOR deschide direct aplicația partenerului. Te autentifici o singură dată pe telefon.',
              style: PaType.text(12, color: const Color(0xFF64748B), height: 1.6),
            ),
          ]),
        ),
        PaButton(
          'Deconectează-te',
          icon: 'logout',
          kind: PaBtnKind.soft,
          block: true,
          busy: _leaving,
          onTap: _leaving
              ? null
              : () {
                  setState(() => _leaving = true);
                  logOutPartner(context, ref);
                },
        ),
      ],
    );
  }
}

class _ProfileField extends StatelessWidget {
  const _ProfileField({required this.spec, required this.controller, required this.focusNode, this.status, required this.onPicked});
  final VoidCallback onPicked;
  final _FieldSpec spec;
  final TextEditingController controller;
  final FocusNode focusNode;
  final ({String text, bool error})? status;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color c, [double w = 1]) =>
        OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(spec.label, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
      const SizedBox(height: 6),
      // `.pa .ctl`: 48 tall, 12px 14px; `textarea.ctl`: 100 tall. The height is set here, so the platform's
      // visual density cannot shrink the outline.
      if (spec.key == 'address')
        PaAddressField(controller: controller, title: spec.label, style: paFieldStyle, decoration: paFieldDecoration(), onPicked: (_) => onPicked())
      else
      Theme(
        data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
        child: SizedBox(
          height: spec.long ? 100 : null,
          child: TextField(
            controller: controller,
            focusNode: focusNode,
            keyboardType: spec.keyboard,
            expands: spec.long,
            maxLines: spec.long ? null : 1,
            textAlignVertical: spec.long ? TextAlignVertical.top : null,
            maxLength: spec.max,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            style: PaType.text(15, weight: FontWeight.w500, height: spec.long ? 1.5 : PaType.normalGeist),
            decoration: InputDecoration(
              counterText: '',
              hintText: spec.placeholder,
              hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: spec.long ? 1.5 : PaType.normalGeist),
              filled: true,
              fillColor: const Color(0xFFFBFDFF),
              isDense: true,
              // Material adds 4px beside an outlined field: 11 puts the text where the web's 1 + 14 does.
              contentPadding: EdgeInsets.symmetric(horizontal: 11, vertical: spec.long ? 12 : 14.25),
              border: border(Pa.b100),
              enabledBorder: border(Pa.b100),
              focusedBorder: border(Pa.b600, 1.5),
            ),
          ),
        ),
      ),
      if (status != null) ...[
        const SizedBox(height: 6),
        Semantics(
          liveRegion: true,
          child: Text(
            status!.text,
            style: PaType.text(12, color: status!.error ? const Color(0xFFBE123C) : const Color(0xFF64748B)),
          ),
        ),
      ] else if (spec.hint != null) ...[
        const SizedBox(height: 6),
        Text(spec.hint!, style: PaType.hint),
      ],
    ]);
  }
}
