import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/i18n.dart';
import '../../core/theme/type.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/widgets.dart';
import 'site_page.dart';

class PublicContactScreen extends ConsumerStatefulWidget {
  const PublicContactScreen({super.key, this.topic});
  final String? topic;
  @override
  ConsumerState<PublicContactScreen> createState() => _ContactState();
}

class _ContactState extends ConsumerState<PublicContactScreen> {
  final _name = TextEditingController(),
      _email = TextEditingController(),
      _message = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _sending = false, _sent = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    if (widget.topic != null) {
      _message.text = ref
          .read(dictProvider)
          .t('pages.contact.studentVerificationTemplate');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _message.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
      _sent = false;
    });
    try {
      final response = asMap(
        await api.post('/api/contact', {
          'name': _name.text.trim(),
          'email': _email.text.trim(),
          'message': _message.text.trim(),
        }),
      );
      if (response['ok'] != true) {
        throw ApiError(
          str(
            response['error'],
            ref.read(dictProvider).t('contactForm.sendFailed'),
          ),
        );
      }
      if (!mounted) return;
      setState(() {
        _sent = true;
        _name.clear();
        _email.clear();
        _message.clear();
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String c(String key) => d.t('pages.contact.$key');
    return PublicPage(ribbon: true, tail: 64, ribbonHeight: 1434, top: 144, 
      maxWidth: 1100,
      children: [
        // .hero .ct on a phone: the title and lead, the direct line, the socials, then the form in its viewfinder.
        Text.rich(TextSpan(style: PaType.disp(46, height: .9, color: const Color(0xFF0B1630)), children: [
          TextSpan(text: c('heading1')),
          if (c('heading2').isNotEmpty) TextSpan(text: ' ${c('heading2')}', style: const TextStyle(color: Pa.b600)),
        ]), textAlign: TextAlign.center),
        const SizedBox(height: 24),
        Text(c('lead'), textAlign: TextAlign.center, style: PaType.text(17, color: const Color(0xFF475673), height: 1.6)),
        for (final (i, (label, cards)) in [
          (c('directLineLabel'), [('mail', c('emailLabel'), 'contact@cvisor.ro', 'mailto:contact@cvisor.ro')]),
          (c('socialPulseLabel'), [
            ('instagram', c('instagram'), '@cvisor.ro', 'https://www.instagram.com/cvisor.ro'),
            ('tiktok', c('tiktok'), '@cvisor', 'https://www.tiktok.com/@cvisor'),
            ('linkedin', c('linkedin'), 'CVISOR', 'https://www.linkedin.com/company/cvisor/'),
          ]),
        ].indexed) ...[
          const SizedBox(height: 30),
          Text(label.toUpperCase(), style: PaType.monoLabel(size: 12, color: const Color(0xFF475673), weight: FontWeight.w400, height: 1.5).copyWith(letterSpacing: .96)),
          for (final (icon, kind, value, href) in cards) ...[
            const SizedBox(height: 12),
            _LineCard(icon: _icons[icon]!, kind: kind, value: value, onTap: () => openExternal(href)),
          ],
          if (i == 1) const SizedBox(height: 32),
        ],
        Viewfinder(child: Container(
          padding: const EdgeInsets.all(24),
          decoration: paperDecoration,
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(c('formTitle'), style: PaType.disp(30, height: 1, color: const Color(0xFF0B1630))),
                const SizedBox(height: 18),
                Text(c('nameLabel'), style: PaType.text(14.5, weight: FontWeight.w600, color: const Color(0xFF2A3754))),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _name,
                  enabled: !_sending,
                  maxLength: 100,
                  autofillHints: const [AutofillHints.name],
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDeco(c('namePlaceholder')),
                  validator: (v) => (v?.trim().length ?? 0) < 2
                      ? d.t('contactForm.nameLength')
                      : null,
                ),
                const SizedBox(height: 14),
                Text(c('emailLabel'), style: PaType.text(14.5, weight: FontWeight.w600, color: const Color(0xFF2A3754))),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _email,
                  enabled: !_sending,
                  maxLength: 255,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  decoration: _fieldDeco(c('emailPlaceholder')),
                  validator: (v) =>
                      !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch(v?.trim() ?? '')
                      ? d.t('contactForm.emailInvalid')
                      : null,
                ),
                const SizedBox(height: 14),
                Text(c('messageLabel'), style: PaType.text(14.5, weight: FontWeight.w600, color: const Color(0xFF2A3754))),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _message,
                  enabled: !_sending,
                  maxLength: 2000,
                  maxLines: 5,
                  decoration: _fieldDeco(c('messagePlaceholder')),
                  validator: (v) => (v?.trim().length ?? 0) < 10
                      ? d.t('contactForm.messageLength')
                      : null,
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: PaPressable(
                    enabled: !_sending,
                    onTap: _sending
                        ? null
                        : () => setState(() {
                            _message.text = c('studentVerificationTemplate');
                            _error = null;
                            _sent = false;
                          }),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: Pa.b300),
                        color: Pa.b50.withValues(alpha: .5),
                      ),
                      child: Text(
                        c('verificationTopic'),
                        style: PaType.text(14, weight: FontWeight.w600, color: Pa.b700),
                      ),
                    ),
                  ),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEF2F2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _error!,
                        style: PaType.text(14.5, weight: FontWeight.w500, color: const Color(0xFFB91C1C)),
                      ),
                    ),
                  ),
                ],
                if (_sent) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD1FAE5),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.check_circle_rounded, size: 20, color: Color(0xFF047857)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              c('successMessage'),
                              style: PaType.text(15, weight: FontWeight.w600, color: const Color(0xFF047857)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                PaButton(
                  c('submitButton'),
                  icon: 'send',
                  block: true,
                  busy: _sending,
                  onTap: _send,
                ),
              ],
            ),
          ),
        )),
      ],
    );
  }

  static InputDecoration _fieldDeco(String hint) {
    OutlineInputBorder b(Color c, [double w = 1.5]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      hintText: hint,
      hintStyle: PaType.text(15.5, color: const Color(0xFF6B7A99)),
      filled: true,
      fillColor: const Color(0xFFF7FAFF),
      counterText: '',
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: b(const Color(0xFFDBE3F0)),
      enabledBorder: b(const Color(0xFFDBE3F0)),
      focusedBorder: b(Pa.b500, 1.8),
      errorBorder: b(const Color(0xFFB91C1C)),
      focusedErrorBorder: b(const Color(0xFFB91C1C), 1.8),
    );
  }

  static const _icons = {
    'mail': '<rect x="3" y="5" width="18" height="14" rx="3"/><path d="M4 8l8 6 8-6"/>',
    'instagram': '<rect x="3.5" y="3.5" width="17" height="17" rx="5"/><circle cx="12" cy="12" r="4"/><circle cx="17.2" cy="6.8" r="1" fill="currentColor" stroke="none"/>',
    'tiktok': '<path d="M14 3.5v11a3.5 3.5 0 1 1-3.5-3.5"/><path d="M14 3.5c.6 2.8 2.6 4.6 5.5 4.9"/>',
    'linkedin': '<rect x="3.5" y="3.5" width="17" height="17" rx="3.5"/><path d="M8 10.5V16.5M8 7.6v.01M12 16.5v-3.5a2 2 0 0 1 4 0v3.5M12 10.5v6"/>',
  };
}

/// `.paper.line-card` on the contact page: the 52px icon tile, the mono kind over the value, the arrow.
class _LineCard extends StatelessWidget {
  const _LineCard({required this.icon, required this.kind, required this.value, required this.onTap});
  final String icon, kind, value;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap,
        scale: .99,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          decoration: paperDecoration,
          child: Row(children: [
            Container(width: 52, height: 52, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
                child: Center(child: paperIcon(icon.replaceAll('currentColor', '#1D4ED8'), size: 24, color: Pa.b700))),
            const SizedBox(width: 16),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(kind.toUpperCase(), style: PaType.monoLabel(size: 11.5, color: const Color(0xFF475673), weight: FontWeight.w400, height: 24 / 11.5)
                  .copyWith(letterSpacing: .92, leadingDistribution: TextLeadingDistribution.even)),
              const SizedBox(height: 3),
              Text(value, style: PaType.text(17, weight: FontWeight.w600, color: const Color(0xFF0B1630), height: 1.5)),
            ])),
            const SizedBox(width: 16),
            Container(width: 40, height: 40, decoration: const BoxDecoration(color: Pa.b50, shape: BoxShape.circle),
                child: Center(child: paperIcon('<path d="M7 17L17 7M9 7h8v8"/>', size: 18, color: Pa.b700))),
          ]),
        ),
      );
}
