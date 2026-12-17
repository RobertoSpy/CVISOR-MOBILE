import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'contract_docs.dart';
import 'form_kit.dart';
import 'more_kit.dart';
import 'student_common.dart';
import '../../core/ui/motion.dart';

// app/(student)/app/contracte/page.tsx: the volunteer's contracts with their organizations (Law 78/2014),
// the certificates issued, asking for a certificate or ending a contract. The page writes its Romanian
// copy itself, as on the web.

const _base = '/api/volunteer-contracts';

class StudentContractsScreen extends ConsumerStatefulWidget {
  const StudentContractsScreen({super.key});
  @override
  ConsumerState<StudentContractsScreen> createState() => _StudentContractsScreenState();
}

class _StudentContractsScreenState extends ConsumerState<StudentContractsScreen> {
  List<Map<String, dynamic>> _contracts = [];
  bool _loading = volunteerContractsEnabled;
  String? _loadError;
  int? _busy;

  @override
  void initState() {
    super.initState();
    if (volunteerContractsEnabled) _load();
  }

  Future<void> _load() async {
    try {
      final r = asMap(await api.get('$_base/me'));
      if (!mounted) return;
      setState(() { _contracts = asList(r['contracts']); _loadError = null; });
    } catch (e) {
      // A failed request is not "no contracts": say so and offer a retry.
      if (mounted) setState(() => _loadError = e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : 'Contractele nu au putut fi încărcate.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _requestCertificate(Map<String, dynamic> c) async {
    setState(() => _busy = toInt(c['id']));
    try {
      await api.post('$_base/me/${c['id']}/certificate-request');
      toast('Am trimis cererea. Organizația îți eliberează certificatul.', success: true);
      await _load();
    } catch (e) {
      toast(_message(e, 'Cererea nu a putut fi trimisă.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _pdf(Map<String, dynamic> c) async {
    try {
      await printContract(asMap(await api.get('$_base/${c['id']}')));
    } catch (_) {
      toast('Documentul nu a putut fi generat.', error: true);
    }
  }

  Future<void> _sign(Map<String, dynamic> c) async {
    final signed = await showUiModal<bool>(context, builder: (ctx) => _SignContract(contract: c), dismissible: true);
    if (signed == true) _load();
  }

  Future<void> _end(Map<String, dynamic> c) async {
    final done = await showUiModal<bool>(context, builder: (ctx) => _TerminateContract(contract: c));
    if (done == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final header = Row(children: [
      const PaBack(href: '/app/parcurs'),
      const SizedBox(width: 12),
      Expanded(child: Text('Contracte și certificate', style: PaType.stitle)),
    ]);
    if (!volunteerContractsEnabled) {
      return PaPage(children: [
        header,
        LayoutBuilder(builder: (context, box) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
              gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, transform: CssGradientTransform(140), colors: const [Pa.a50, Colors.white, Colors.white], stops: const [0, .6, 1])),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const PaStatus('În curând', tone: PaStTone.warn),
            const SizedBox(height: 10),
            Text('Contractul și certificatul de voluntariat, direct în aplicație', style: PaType.h3),
            const SizedBox(height: 10),
            Text('În curând îți semnezi aici contractul de voluntariat cu organizațiile tale și primești certificatul de voluntariat, '
                'cu orele calculate automat din evenimentele la care ai fost voluntar.', style: PaType.sub.copyWith(fontSize: 14, height: 1.5)),
          ]),
        )),
      ]);
    }

    final toSign = _contracts.where((c) => c['status'] == 'awaiting_volunteer').toList();
    final children = <Widget>[
      header,
      Text('Contractele de voluntariat cu organizațiile tale și certificatele de voluntariat, conform Legii nr. 78/2014.', style: PaType.sub),
      if (_loadError == null && toSign.isNotEmpty) PaNote(null, tone: PaNoteTone.blue,
          child: AnimatedNumberText('Ai ${toSign.length == 1 ? 'un contract' : '${toSign.length} contracte'} de semnat.', style: const TextStyle(fontWeight: FontWeight.w700))),
    ];
    if (_loading) {
      children.add(Column(children: [for (var i = 0; i < 3; i++) ...[if (i > 0) const SizedBox(height: 12), const PaSkeleton(height: 150)]]));
    } else if (_loadError != null) {
      children.add(LoadError(message: _loadError!, onRetry: () { setState(() => _loading = true); _load(); }));
    } else if (_contracts.isEmpty) {
      children.add(PaCard(pad: true, child: Column(children: [
        const PaIco('doc'),
        const SizedBox(height: 8),
        Text('Niciun contract de voluntariat încă.', textAlign: TextAlign.center, style: PaType.title.copyWith(color: Pa.ink)),
        const SizedBox(height: 8),
        Text('Când o organizație îți trimite contractul, îl găsești aici și îl semnezi din aplicație.', textAlign: TextAlign.center, style: PaType.sub),
      ])));
    } else {
      children.add(Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final (i, c) in _contracts.indexed) ...[if (i > 0) const SizedBox(height: 12), PaRise(index: i, child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, clipBehavior: Clip.none, child: _card(c)))],
      ]));
    }
    return PaPage(onRefresh: volunteerContractsEnabled ? _load : null, children: children);
  }

  Widget _card(Map<String, dynamic> c) {
    final status = str(c['status']);
    final awaiting = status == 'awaiting_volunteer';
    final certs = asList(c['certificate_list']);
    final role = [str(c['role_name']), str(c['department_name'])].where((e) => e.isNotEmpty).join(' · ');
    final until = c['terminated_at'] != null ? docDay(c['terminated_at']) : c['end_date'] != null ? docDay(c['end_date']) : 'nedeterminat';
    final actions = <Widget>[
      if (awaiting) PaButton('Citește și semnează', size: PaBtnSize.sm, onTap: () => _sign(c))
      else PaButton('Contract PDF', icon: 'download', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => _pdf(c)),
      if (status == 'active' || status == 'terminated')
        c['certificate_requested_at'] != null
            ? PaStatus('Certificat cerut la ${docDay(c['certificate_requested_at'])}', tone: PaStTone.warn)
            : PaButton('Cere certificatul de voluntariat', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _busy == toInt(c['id']) ? null : () => _requestCertificate(c)),
      if (status == 'active') PaButton('Renunț la contract', kind: PaBtnKind.red, size: PaBtnSize.sm, onTap: () => _end(c)),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), boxShadow: Pa.shadow,
          border: awaiting ? Border.all(color: Pa.b300, width: cssBorder(context, 1.5)) : null),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Contract nr. ${str(c['register_number'])} · ${docDay(c['registered_at'])}', style: PaType.hint),
            Text(str(c['org_name']), style: PaType.title.copyWith(fontSize: 17, color: Pa.ink)),
            Text('${role.isNotEmpty ? role : 'Voluntar'} · ${docDay(c['start_date'])} – $until', style: PaType.sub),
            if (c['termination_type'] != null) Text('Încetare: ${endLabels[str(c['termination_type'])] ?? ''}${str(c['termination_reason']).isNotEmpty ? ' · ${c['termination_reason']}' : ''}', style: PaType.hint),
          ])),
          const SizedBox(width: 10),
          PaStatus(statusLabels[status] ?? status, tone: status == 'active' ? PaStTone.ok : awaiting ? PaStTone.isNew : PaStTone.off),
        ]),
        if (certs.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (final (i, v) in certs.indexed) ...[
            if (i > 0) const SizedBox(height: 6),
            Material(
              color: Pa.e50, borderRadius: BorderRadius.circular(22), clipBehavior: Clip.antiAlias,
              child: PressScale(child: InkWell(
                onTap: () => printCertificate(v).catchError((_) {}),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    const PaIco('trophy', tone: PaIcoTone.em),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Certificat de voluntariat nr. ${v['number']}', style: PaType.title.copyWith(color: Pa.ink)),
                      Text('${v['hours']} ore · ${docDay(v['period_start'])} – ${docDay(v['period_end'])}', style: PaType.sub),
                    ])),
                    const SizedBox(width: 12),
                    const PaIcon('download', color: Pa.ink),
                  ]),
                ),
              )),
            ),
          ],
        ],
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.only(top: 10),
          decoration: const BoxDecoration(border: Border(top: BorderSide(color: Pa.line))),
          child: Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
        ),
      ]),
    );
  }
}

String _message(Object e, String fallback) => e is ApiError && e.message.isNotEmpty && e.message != 'Something went wrong' ? e.message : fallback;

/// SignContractModal: the contract with its annexes, the identification the law asks for, the consent.
class _SignContract extends ConsumerStatefulWidget {
  const _SignContract({required this.contract});
  final Map<String, dynamic> contract;
  @override
  ConsumerState<_SignContract> createState() => _SignContractState();
}

class _SignContractState extends ConsumerState<_SignContract> {
  late final _name = TextEditingController(text: str(widget.contract['student_name']));
  final _series = TextEditingController(), _number = TextEditingController(), _address = TextEditingController();
  String _birth = '', _doc = 'CI';
  bool _accepted = false, _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final c in [_name, _series, _number, _address]) { c.addListener(() => setState(() {})); }
  }

  String? _invalid() {
    if (_name.text.trim().length < 3) return 'Numele complet, ca în actul de identitate *';
    if (_birth.isEmpty) return 'Data nașterii *';
    if (!RegExp(r'^[A-Za-z0-9]{4,12}$').hasMatch(_number.text)) return 'Numărul *';
    if (_address.text.trim().length < 5) return 'Domiciliul *';
    return null;
  }

  Future<void> _submit() async {
    if (!_accepted) return;
    final missing = _invalid();
    if (missing != null) { setState(() => _error = missing); return; }
    setState(() { _saving = true; _error = null; });
    try {
      await api.post('$_base/me/${widget.contract['id']}/sign', {
        'legal_name': _name.text, 'birth_date': _birth, 'address': _address.text, 'id_document': _doc,
        'id_series': _doc == 'CI' ? _series.text : '', 'id_number': _number.text, 'accepted': true,
      });
      toast('Ai semnat contractul. Este în vigoare.', success: true);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      toast(_message(e, 'Contractul nu a putut fi semnat.'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contract;
    Widget field(String label, Widget child) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [UiCapsLabel(label), child]);
    final items = <Widget>[
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Contract de voluntariat nr. ${str(c['register_number'])} · ${str(c['org_name'])}', style: PaType.text(20, weight: FontWeight.w900, color: slate900, height: 28 / 20)),
        Text('Citește contractul și fișele anexate, apoi completează datele de identificare cerute de lege și semnează.', style: PaType.text(14, color: slate500, height: 20 / 14)),
      ]),
      ContractDocument(contract: c),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        field('Numele complet, ca în actul de identitate *', UiInput(controller: _name, maxLength: 150, padding: const EdgeInsets.all(12))),
        const SizedBox(height: 16),
        field('Data nașterii *', UiDatePicker(value: _birth, required: true, onChanged: (v) => setState(() => _birth = v))),
        const SizedBox(height: 16),
        field('Act de identitate *', CustomSelect(value: _doc, placeholder: '', options: const [('CI', 'Carte de identitate'), ('pasaport', 'Pașaport')], onChanged: (v) => setState(() => _doc = v))),
        ExpandableSection(open: _doc == 'CI', child: Padding(padding: const EdgeInsets.only(top: 16), child: field('Seria', UiInput(controller: _series, maxLength: 3, hint: 'ex: IS', upper: true, padding: const EdgeInsets.all(12))))),
        const SizedBox(height: 16),
        field('Numărul *', UiInput(controller: _number, maxLength: 12, padding: const EdgeInsets.all(12))),
        const SizedBox(height: 16),
        field('Domiciliul *', UiInput(controller: _address, maxLength: 300, hint: 'Localitatea, strada, numărul', padding: const EdgeInsets.all(12))),
      ]),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text('Datele rămân doar pe acest contract și le vede doar organizația. Nu apar în profilul sau în CV-ul tău.', style: PaType.text(12, color: slate500, height: 16 / 12)),
        ExpandableSection(open: _error != null, child: _error == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 20), child: PaNote('Completează: $_error', tone: PaNoteTone.red))),
      ]),
      PaPressable(
        onTap: () => setState(() => _accepted = !_accepted),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: slate200)),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: AnimatedContainer(
                duration: Motion.of(context, Motion.fast), width: 20, height: 20,
                decoration: BoxDecoration(color: _accepted ? Pa.b600 : Colors.white, borderRadius: BorderRadius.circular(4), border: Border.all(color: _accepted ? Pa.b600 : slate300)),
                child: MorphIcon(child: _accepted
                    ? const Center(key: ValueKey(true), child: PaIcon('fiCheck', size: 14, color: Colors.white, strokeWidth: 3))
                    : const SizedBox.shrink(key: ValueKey(false))))),
            const SizedBox(width: 12),
            Expanded(child: Text('Am citit contractul, fișa de voluntariat și fișa de protecție a voluntarului și sunt de acord cu ele. Semnez electronic din contul meu CVISOR.',
                style: PaType.text(14, color: slate700, height: 20 / 14))),
          ]),
        ),
      ),
      Row(children: [
        Expanded(child: UiButton('Mai târziu', ghost: true, block: true, onTap: _saving ? null : () => Navigator.of(context).pop(false))),
        const SizedBox(width: 12),
        Expanded(child: UiButton(_saving ? 'Se semnează…' : 'Semnează contractul', primary: true, block: true, onTap: _saving || !_accepted ? null : _submit)),
      ]),
    ];
    return PopScope(canPop: !_saving, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 20), items[i]],
    ]));
  }
}

/// TerminateContractModal (by the volunteer): a written, reasoned denunciation with 15 days' notice.
class _TerminateContract extends ConsumerStatefulWidget {
  const _TerminateContract({required this.contract});
  final Map<String, dynamic> contract;
  @override
  ConsumerState<_TerminateContract> createState() => _TerminateContractState();
}

class _TerminateContractState extends ConsumerState<_TerminateContract> {
  final _reason = TextEditingController();
  bool _saving = false;

  @override
  void initState() { super.initState(); _reason.addListener(() => setState(() {})); }

  Future<void> _submit() async {
    if (_reason.text.trim().length < 5) return;
    setState(() => _saving = true);
    try {
      final updated = asMap(await api.post('$_base/me/${widget.contract['id']}/terminate', {'reason': _reason.text}));
      toast('Contractul încetează la ${updated['terminated_at']}.', success: true);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      toast(_message(e, 'Contractul nu a putut fi încetat.'), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.contract;
    final items = <Widget>[
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Încetarea contractului nr. ${str(c['register_number'])}', style: PaType.text(20, weight: FontWeight.w900, color: slate900, height: 28 / 20)),
        Text(str(c['org_name']), style: PaType.text(14, color: slate500, height: 20 / 14)),
      ]),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: const Color(0xFFFFFBEB), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFFDE68A))),
        child: Text('Denunțarea unilaterală se face în scris și motivat. Contractul încetează după un preaviz de 15 zile, iar cealaltă parte este anunțată.',
            style: PaType.text(12, color: const Color(0xFF78350F), height: 16 / 12)),
      ),
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const UiCapsLabel('Motivul *'),
        UiInput(controller: _reason, maxLength: 1000, lines: 3),
      ]),
      Row(children: [
        Expanded(child: UiButton('Renunță', ghost: true, block: true, onTap: _saving ? null : () => Navigator.of(context).pop(false))),
        const SizedBox(width: 12),
        Expanded(child: UiButton(_saving ? 'Se procesează…' : 'Încetează contractul', danger: true, block: true, onTap: _saving || _reason.text.trim().length < 5 ? null : _submit)),
      ]),
    ];
    return SizedBox(width: 448, child: PopScope(canPop: !_saving, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (var i = 0; i < items.length; i++) ...[if (i > 0) const SizedBox(height: 16), items[i]],
    ])));
  }
}
