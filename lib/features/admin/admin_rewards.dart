import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/ui/address_field.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle;
import '../../core/exports/files.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';

import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/numbers.dart';
import '../common/reward_benefit.dart';
import 'activity_chart.dart';
import 'admin_home.dart' show refreshSignals;
import 'admin_media.dart';
import 'ak_kit.dart';
import '../../core/ui/widgets.dart' show cssBorder;
import '../../core/ui/motion.dart';
import '../../core/format.dart';

// app/(admin)/admin/rewards (rewardForm.tsx, PartnerProposals.tsx, RewardStats.tsx):
// rewards, partners, partner proposals/edits and statistics.

const _levels = [1, 2, 3, 4, 5];
const _thresholds = {2: 50, 3: 150, 4: 400, 5: 1000};
num _maxBalanceAt(int l) => _thresholds[l + 1] != null ? _thresholds[l + 1]! - 1 : double.infinity;
const _xpPerWeek = 12;
String _toDateInput(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}');
  return d == null ? '' : bucharestDay(d);
}

List<({int level, String label, bool on})> _ladder(List<Map<String, dynamic>> levels) => [
      for (final l in _levels) () {
        final own = levels.where((t) => toInt(t['level']) == l).firstOrNull;
        if (own != null) return (level: l, label: own['price'] != null ? benefitLabel(null, own['price']) : '${own['percent']}%', on: true);
        return (level: l, label: levels.any((t) => toInt(t['level']) < l) ? '↑' : '–', on: false);
      }(),
    ];

class AdminRewardsScreen extends ConsumerStatefulWidget {
  const AdminRewardsScreen({super.key});
  @override
  ConsumerState<AdminRewardsScreen> createState() => _AdminRewardsScreenState();
}

class _AdminRewardsScreenState extends ConsumerState<AdminRewardsScreen> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() { _undo.dispose(); super.dispose(); }
  String _tab = 'rewards', _error = '';
  int _waiting = 0;
  List<Map<String, dynamic>> _partners = [];
  List<Map<String, dynamic>>? _rewards;

  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); _load(); }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = await Future.wait([api.get('/api/admin/rewards/partners'), api.get('/api/admin/rewards')]);
      final open = await api.get('/api/admin/rewards/proposals', {'status': 'pending'}).then(asList).catchError((_) => <Map<String, dynamic>>[]);
      if (mounted) {
        setState(() {
          _partners = asList(r[0]);
          _rewards = asList(r[1]);
          _waiting = open.length;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca recompensele.'));
    }
  }

  void _rewardSheet(Map<String, dynamic>? r) => showAkSheet(context, wide: true, builder: (_) => _RewardSheet(reward: r, partners: _partners, onSaved: _load));
  void _partnerSheet(Map<String, dynamic>? p) => showAkSheet(context, builder: (_) => _PartnerSheet(partner: p, onSaved: _load));

  void _archive(Map<String, dynamic> r) => _undo.remove(context, r['id'] as Object,
      message: 'Recompensa a fost arhivată.',
      onError: (e) => toast(errMsg(e, 'Nu am putut arhiva recompensa.'), error: true),
      commit: () async {
        await api.delete('/api/admin/rewards/${r['id']}');
        if (mounted) await _load();
      });

  void _confirm(String title, String text, String action, VoidCallback go, {bool danger = false}) => showAkSheet(context, builder: (ctx) => AkSheet(
        title: title,
        footer: [
          AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
          AkButton(action, kind: danger ? AkBtnKind.danger : AkBtnKind.primary, onTap: () { Navigator.of(ctx).pop(); go(); }),
        ],
        children: [Text(text, style: akSub)],
      ));

  void _addChoice() => showAkSheet(context, builder: (ctx) => AkSheet(title: 'Adaugă', children: [
        AkList(flat: true, children: [
          Opacity(opacity: _partners.isEmpty ? .55 : 1, child: AkRow(onTap: _partners.isEmpty ? null : () { Navigator.of(ctx).pop(); _rewardSheet(null); },
              title: 'Recompensă', sub: _partners.isEmpty ? 'Adaugă întâi un partener' : 'O reducere la un partener')),
          AkRow(onTap: () { Navigator.of(ctx).pop(); _partnerSheet(null); }, title: 'Partener', sub: 'Cafenea, magazin sau organizator'),
        ]),
      ]));

  @override
  Widget build(BuildContext context) {
    final rewards = _rewards;
    Widget content;
    if (_tab == 'stats') {
      content = _RewardStats(partners: _partners);
    } else if (_tab == 'proposals') {
      content = _PartnerProposals(partners: _partners, onChanged: _load);
    } else if (_error.isNotEmpty) {
      content = AkLoadFailed(message: _error, onRetry: _load);
    } else if (rewards == null) {
      content = const AkSkeletons(count: 3, height: 140);
    } else if (_tab == 'rewards') {
      content = rewards.isEmpty
          ? AkEmpty(_partners.isEmpty ? 'Adaugă întâi un partener, apoi prima recompensă.' : 'Nicio recompensă încă.',
              action: _partners.isNotEmpty ? AkButton('Recompensă nouă', onTap: () => _rewardSheet(null)) : AkButton('Partener nou', onTap: () => _partnerSheet(null)))
          : AnimatedReorderList<Map<String, dynamic>>(items: _undo.visible(rewards, (r) => r['id'] as Object), keyOf: (r) => r['id'] as Object, spacing: 12, itemBuilder: (context, r) => Opacity(opacity: truthy(r['is_active']) ? 1 : .6, child: AkCard(pad: true, child: Gap(gap: 12, children: [
                Row(children: [
                  AkAvatar(name: str(r['partner_name']), url: str(r['image_url']), color: Pa.e700),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(r['title']), style: akLbl.copyWith(fontSize: 16)),
                    Text('${r['partner_name']} · ${toInt(r['xp_cost']) > 0 ? '${r['xp_cost']} credite' : 'gratuit'} · ${usesLabel(r['uses_per_card'])}', style: akSub),
                  ])),
                  const SizedBox(width: 12),
                  AkTag(truthy(r['is_active']) ? 'La vânzare' : 'Oprită', kind: truthy(r['is_active']) ? AkTagKind.ok : AkTagKind.plain),
                ]),
                Row(children: [
                  for (final s in _ladder(asList(r['levels']))) ...[
                    if (s.level > 1) const SizedBox(width: 6),
                    Expanded(child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(color: s.on ? null : Pa.b50, gradient: s.on ? Ak.tagGrad : null, borderRadius: BorderRadius.circular(12)),
                      child: Column(children: [
                        Text('Nv ${s.level}', style: PaType.text(11, weight: FontWeight.w600, color: s.on ? Pa.b800 : Pa.soft, height: 1.5)),
                        // The `<b>` sets no font-stretch: the display face at its normal width, on a 26px line.
                        Text(s.label, style: PaType.disp(s.label.length > 5 ? 12 : 17, height: 26 / (s.label.length > 5 ? 12 : 17), color: s.on ? Pa.b800 : Pa.soft, tracking: 0).copyWith(
                            fontWeight: FontWeight.w700,
                            fontVariations: const [FontVariation('wght', 700), FontVariation('wdth', 100), FontVariation('opsz', 17)])),
                      ]),
                    )),
                  ],
                ]),
                AnimatedNumberText('${regularPriceOf(r) != null ? 'Preț normal ${lei(regularPriceOf(r)!)} · ' : ''}${r['cards_sold']} carduri · ${r['redemptions_count']} folosiri${r['daily_limit_per_student'] != null ? ' · limită ${r['daily_limit_per_student']} / zi de student' : ' · fără limită zilnică'}${r['ends_at'] != null ? ' · până pe ${roDate(r['ends_at'], 'dd.MM.y')}' : ''}', style: akHint),
                Row(children: [
                  AkButton('Editează', small: true, kind: AkBtnKind.soft, icon: 'EditLine', onTap: () => _rewardSheet(r)),
                  const SizedBox(width: 8),
                  AkButton('Arhivează', small: true, kind: AkBtnKind.ghost, icon: 'ArchiveLine', onTap: () => _confirm('Arhivezi recompensa?',
                      '„${r['title']}” nu se mai poate cumpăra. Cardurile existente rămân valabile, istoricul și rapoartele se păstrează. Arhivarea e definitivă.', 'Arhivează', () => _archive(r), danger: true)),
                ]),
              ]))));
    } else {
      content = _partners.isEmpty
          ? AkEmpty('Niciun partener încă. Adaugă o cafenea, un magazin sau un organizator.', action: AkButton('Partener nou', onTap: () => _partnerSheet(null)))
          : AnimatedReorderList<Map<String, dynamic>>(
              items: _partners,
              keyOf: (p) => '${p['id']}',
              spacing: 12,
              itemBuilder: (context, p) => Opacity(opacity: truthy(p['is_active']) ? 1 : .6, child: AkCard(pad: true, child: Gap(gap: 12, children: [
                Row(children: [
                  AkAvatar(name: str(p['name']), url: str(p['logo_url'])),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(p['name']), style: akLbl.copyWith(fontSize: 16)),
                    Text('${str(p['address']).isNotEmpty ? p['address'] : 'Fără adresă'} · ${truthy(p['is_active']) ? 'activ' : 'inactiv'}', style: akSub),
                    if (str(p['description']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(str(p['description']), style: akSub)),
                  ])),
                ]),
                AkNote(
                  icon: 'MailLine',
                  child: str(p['account_email']).isNotEmpty
                      ? Text.rich(TextSpan(children: [
                          TextSpan(text: 'Cont de partener:', style: PaType.text(13, weight: FontWeight.w700, color: Pa.b800, height: 1.45)),
                          TextSpan(text: ' ${p['account_email']}. Se autentifică pe telefonul de la casă și scanează cardurile studenților.'),
                        ]))
                      : Text.rich(TextSpan(children: [
                          TextSpan(text: 'Fără cont încă.', style: PaType.text(13, weight: FontWeight.w700, color: Pa.b800, height: 1.45)),
                          const TextSpan(text: ' Editează partenerul și scrie e-mailul lui: primește contul și își alege parola.'),
                        ])),
                ),
                AnimatedNumberText('${p['rewards_count']} recompense · ${p['redemptions_count']} folosiri', style: akHint),
                Row(children: [
                  AkButton('Editează', small: true, kind: AkBtnKind.soft, icon: 'EditLine', onTap: () => _partnerSheet(p)),
                ]),
              ]))),
            );
    }
    return AkPage(onRefresh: _load, children: [
      AkHead(title: 'Recompense', back: const AkBack(href: '/admin/platform', label: 'Înapoi la platformă'), trailing: AkButton('Adaugă', small: true, icon: 'AddLine', onTap: _addChoice)),
      AkSeg<String>(
        fit: true,
        value: _tab,
        options: [
          ('rewards', 'Recompense'),
          ('partners', 'Parteneri'),
          ('proposals', _waiting > 0 ? 'Propuneri ($_waiting)' : 'Propuneri'),
          ('stats', 'Statistici'),
        ],
        onChanged: (v) => setState(() => _tab = v),
      ),
      DirectionalSwitcher(index: const ['rewards', 'partners', 'proposals', 'stats'].indexOf(_tab), child: content),
    ]);
  }
}

// ── RewardSheet ───────────────────────────────────────────────────────────────

class _RewardSheet extends StatefulWidget {
  const _RewardSheet({
    required this.reward,
    required this.partners,
    required this.onSaved,
    this.draft,
    this.submit,
    this.heading,
    this.intro,
    this.submitLabel,
  });
  final Map<String, dynamic>? reward;
  final Map<String, dynamic>? draft;
  final List<Map<String, dynamic>> partners;
  final VoidCallback onSaved;
  final Future<void> Function(Map<String, dynamic> body)? submit;
  final String? heading, submitLabel;
  final Widget? intro;
  @override
  State<_RewardSheet> createState() => _RewardSheetState();
}

class _RewardSheetState extends State<_RewardSheet> {
  Map<String, dynamic>? get r => widget.reward;
  Map<String, dynamic>? get _start => widget.reward ?? widget.draft;
  late String _partner = _start?['partner_id'] != null ? str(_start!['partner_id']) : widget.partners.isNotEmpty ? str(widget.partners.first['id']) : '';
  late final _title = TextEditingController(text: str(_start?['title']));
  late final _desc = TextEditingController(text: str(_start?['description']));
  late final _picture = RewardPictureController(_start)..addListener(() { if (mounted) setState(() {}); });
  late bool _fixed = _start?['benefit_type'] == fixedPrice;
  late final _regular = TextEditingController(text: typedAmount(_start?['regular_price']));
  late final Map<int, TextEditingController> _prices = {for (final l in _levels) l: TextEditingController(text: typedPrice(asList(_start?['levels']), l))};
  late String _starts = _toDateInput(_start?['starts_at']), _ends = _toDateInput(_start?['ends_at']);
  late final _daily = TextEditingController(text: _start != null ? (_start!['daily_limit_per_student'] == null ? '' : '${_start!['daily_limit_per_student']}') : '1');
  late final _cost = TextEditingController(text: _start?['xp_cost'] != null ? '${_start!['xp_cost']}' : '');
  late final _uses = TextEditingController(text: _start == null || !_start!.containsKey('uses_per_card') ? '1' : _start!['uses_per_card'] == null ? '' : '${_start!['uses_per_card']}');
  late final _valid = TextEditingController(text: _start != null ? (_start!['card_valid_days'] == null ? '' : '${_start!['card_valid_days']}') : '30');
  late bool _active = _start?['is_active'] == null ? true : truthy(_start!['is_active']);
  late final Map<int, ({bool on, TextEditingController add})> _tiers = () {
    final sorted = [if (_start?['benefit_type'] != fixedPrice) ...asList(_start?['levels'])]..sort((a, b) => toInt(a['level']).compareTo(toInt(b['level'])));
    return {
      for (final l in _levels) l: () {
        final i = sorted.indexWhere((t) => toInt(t['level']) == l);
        if (i == -1) return (on: false, add: TextEditingController());
        final below = i > 0 ? toInt(sorted[i - 1]['percent']) : 0;
        return (on: true, add: TextEditingController(text: '${toInt(sorted[i]['percent']) - below}'));
      }(),
    };
  }();
  bool _busy = false;

  @override
  void dispose() {
    _picture.dispose();
    _regular.dispose();
    for (final c in _prices.values) {
      c.dispose();
    }
    _title.dispose();
    _desc.dispose();
    _daily.dispose();
    _cost.dispose();
    _uses.dispose();
    _valid.dispose();
    for (final t in _tiers.values) {
      t.add.dispose();
    }
    super.dispose();
  }

  List<({int level, bool on, int total})> get _totals {
    var running = 0;
    return [for (final l in _levels) () { if (_tiers[l]!.on) running += int.tryParse(_tiers[l]!.add.text.trim()) ?? 0; return (level: l, on: _tiers[l]!.on, total: running); }()];
  }

  /// Unlimited uses with nothing to end the card.
  bool get _openEnded => _uses.text.trim().isEmpty && _valid.text.trim().isEmpty && _ends.isEmpty;

  Future<void> _save() async {
    final totals = _totals;
    final levels = [for (final t in totals) if (t.on) {'level': t.level, 'percent': t.total}];
    final cost = int.tryParse(_cost.text.trim());
    if (_partner.isEmpty) return toast('Alege partenerul.', error: true);
    if (_title.text.trim().length < 3) return toast('Scrie un titlu de cel puțin 3 litere.', error: true);
    final priced = _fixed ? readPrices(_regular.text, {for (final l in _levels) l: _prices[l]!.text}) : null;
    if (priced?.error != null) return toast(priced!.error!, error: true);
    if (priced == null && levels.isEmpty) return toast('Alege cel puțin un nivel.', error: true);
    for (final l in _levels) {
      if (_fixed || !_tiers[l]!.on) continue;
      final raw = _tiers[l]!.add.text.trim();
      final v = raw.isEmpty ? 0 : int.tryParse(raw);
      if (v == null || v < 0) return toast('Procentul unui nivel nu poate fi negativ.', error: true);
    }
    if (priced == null && toInt(levels.first['percent']) < 1) return toast('Nivelul ${levels.first['level']}, primul bifat, trebuie să dea cel puțin 1%.', error: true);
    if (priced == null && toInt(levels.last['percent']) > 100) return toast('Totalul nu poate trece de 100%.', error: true);
    if (_openEnded) return toast(unlimitedNeedsEnd, error: true);
    final limits = rewardLimitsProblem(uses: _uses.text, days: _valid.text, daily: _daily.text);
    if (limits != null) return toast(limits, error: true);
    if (_starts.isNotEmpty && _ends.isNotEmpty && _ends.compareTo(_starts) < 0) return toast('Data de final trebuie să fie după data de început.', error: true);
    if (_cost.text.trim().isEmpty || cost == null || cost < 0 || cost > 5000) return toast('Costul în credite trebuie să fie între 0 și 5000.', error: true);
    setState(() => _busy = true);
    try {
      final body = <String, dynamic>{
        'partner_id': int.parse(_partner),
        'title': _title.text.trim(),
        'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'image_url': _picture.image.isEmpty ? null : _picture.image,
        'image_original': _picture.original.isEmpty ? null : _picture.original,
        'starts_at': _starts.isEmpty ? null : romanianInstant(_starts, '00:00')?.toIso8601String(),
        'ends_at': _ends.isEmpty ? null : endOfRomanianDay(_ends)?.toIso8601String(),
        'daily_limit_per_student': _daily.text.trim().isEmpty ? null : int.tryParse(_daily.text.trim()),
        'xp_cost': cost,
        'uses_per_card': int.tryParse(_uses.text.trim()),
        'card_valid_days': _valid.text.trim().isEmpty ? null : int.tryParse(_valid.text.trim()),
        'is_active': _active,
        'benefit_type': _fixed ? fixedPrice : 'percent',
        'regular_price': priced?.regular,
        'levels': priced?.levels ?? levels,
      };
      if (widget.submit != null) {
        await widget.submit!(body);
      } else if (r != null) {
        await api.put('/api/admin/rewards/${r!['id']}', body);
        toast('Recompensa a fost actualizată.', success: true);
      } else {
        await api.post('/api/admin/rewards', body);
        toast('Recompensa a fost creată.', success: true);
      }
      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut salva recompensa.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    final lowest = _levels.where((l) => _fixed ? _prices[l]!.text.trim().isNotEmpty : _tiers[l]!.on).firstOrNull;
    final cost = num.tryParse(_cost.text.trim());
    final weeks = cost == null ? 0 : (cost / _xpPerWeek).round();
    final costHint = _cost.text.trim().isEmpty || cost == null
        ? 'Orientativ: 10–25 de credite pentru o reducere mică, 30–60 pentru una medie, 80–150 pentru bilete. Un student activ strânge cam $_xpPerWeek credite pe săptămână.'
        : cost == 0 ? 'Card gratuit: studenții îl iau fără credite.'
        : '≈ ${cost / _xpPerWeek < 1 ? 'sub o săptămână' : weeks == 1 ? 'o săptămână' : '$weeks săptămâni'} de activitate pentru un student activ.';
    Widget num3(String label, TextEditingController c, String? placeholder, [String? hint]) => Expanded(child: AkField(label: label, hint: hint, child: AkInput(controller: c, keyboard: TextInputType.number, formatters: wholeNumberOnly, maxLength: 4, hint: placeholder, onChanged: (_) => setState(() {}))));
    return AkSheet(
      title: widget.heading ?? (r != null ? 'Editează recompensa' : 'Recompensă nouă'),
      footer: [AkButton(_busy ? 'Se salvează…' : (widget.submitLabel ?? 'Salvează'), enabled: !_busy && !_picture.uploading, onTap: _save)],
      children: [
        if (widget.intro != null) widget.intro!,
        if (r != null && widget.submit == null) const AkNote(text: 'După prima cumpărare, beneficiul, partenerul, nivelurile și limita zilnică sunt protejate, ca istoricul să rămână corect. Prețul și folosirile se aplică doar cardurilor cumpărate de acum.'),
        AkField(label: 'Partener', child: AkSelect(title: 'Partener', value: _partner, onChanged: (v) => setState(() => _partner = v),
            options: [for (final p in widget.partners) (str(p['id']), truthy(p['is_active']) ? str(p['name']) : '${p['name']} (inactiv)', false)])),
        AkField(label: 'Titlu', child: AkInput(controller: _title, maxLength: 160, hint: 'Cafea cu reducere')),
        AkField(label: 'Descriere (opțional)', child: AkInput(controller: _desc, lines: 3, minHeight: 80, maxLength: 2000, hint: 'Ce include, unde se aplică, excepții')),
        AkField(label: 'Imagine (opțional)', child: Gap(gap: 8, children: [
          if (_picture.image.isNotEmpty) RewardPicture(src: _picture.image, original: _picture.original, title: _title.text.trim().isEmpty ? 'Imaginea ofertei' : _title.text.trim()),
          Wrap(spacing: 8, runSpacing: 8, children: [
            AkButton(_picture.uploading ? 'Se încarcă…' : _picture.image.isNotEmpty ? 'Altă poză' : 'Alege', small: true, kind: AkBtnKind.soft, enabled: !_picture.uploading, onTap: _picture.pick),
            if (_picture.image.isNotEmpty && !_picture.uploading) ...[
              if (_picture.canReframe) AkButton('Schimbă încadrarea', small: true, kind: AkBtnKind.soft, onTap: _picture.reframe),
              AkButton('Scoate', small: true, kind: AkBtnKind.ghost, onTap: _picture.clear),
            ],
          ]),
        ])),
        AkField(label: 'Ce primește studentul', child: AkSeg<bool>(value: _fixed, fit: true, options: const [(false, 'Reducere în procente'), (true, 'Preț fix')], onChanged: (v) => setState(() => _fixed = v))),
        if (_fixed)
          Gap(gap: 8, children: [
            AkField(label: 'Preț normal (lei)', child: AkInput(controller: _regular, maxLength: 9, keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: decimalNumberOnly, hint: '35', onChanged: (_) => setState(() {}))),
            Text('Scrie prețul cu CVISOR la fiecare nivel. Gol = nivelul păstrează prețul celui de dedesubt; sub primul nivel completat, oferta e blocată.', style: akHint),
            AkGrid(gap: 8, children: [
              for (final l in _levels) AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.curve,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: _prices[l]!.text.trim().isNotEmpty ? Pa.b600 : Pa.line, width: cssBorder(context, 1.5))),
                child: Gap(gap: 6, children: [
                  Text('Nivel $l', style: akLbl),
                  Row(children: [
                    Expanded(child: AkInput(controller: _prices[l]!, compact: true, maxLength: 9, keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: decimalNumberOnly, semanticLabel: 'Prețul în lei la nivelul $l', onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 6), Text('lei', style: akSub),
                  ]),
                  AnimatedNumberText(_prices[l]!.text.trim().isEmpty
                      ? (_levels.any((b) => b < l && _prices[b]!.text.trim().isNotEmpty) ? 'Ca nivelul de dedesubt' : 'Blocată')
                      : priceDiscount(_prices[l]!.text, _regular.text) != null ? '−${priceDiscount(_prices[l]!.text, _regular.text)}%' : 'Mai mic decât cel normal', style: akHint),
                ]),
              ),
            ]),
          ])
        else Gap(gap: 8, children: [
          Text('Reducere pe nivel', style: akLbl),
          Text('Reducerile se adună: fiecare nivel bifat adaugă procentul lui peste cele de dedesubt. Sub cel mai mic nivel bifat, recompensa e blocată.', style: akHint),
          AkGrid(gap: 8, children: [
            for (var i = 0; i < _levels.length; i++) () {
              final l = _levels[i];
              final t = _tiers[l]!;
              return AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.curve,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: t.on ? Pa.b600 : Pa.line, width: cssBorder(context, 1.5))),
                child: Gap(gap: 6, children: [
                  AkCheckbox(value: t.on, label: 'Nivel $l', onChanged: (v) => setState(() => _tiers[l] = (on: v, add: t.add))),
                  Row(children: [
                    Text('+', style: akSub), const SizedBox(width: 6),
                    Expanded(child: AkInput(controller: t.add, compact: true, enabled: t.on, hint: '0', maxLength: 3, formatters: wholeNumberOnly, keyboard: TextInputType.number, semanticLabel: 'Procent adăugat la nivelul $l', onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 6), Text('%', style: akSub),
                  ]),
                  AnimatedNumberText(totals[i].total > 0 ? 'Total: ${totals[i].total}%' : 'Blocată', style: akHint),
                ]),
              );
            }(),
          ]),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [num3('Cost (credite)', _cost, '25'), const SizedBox(width: 10), num3('Folosiri pe card', _uses, 'Nelimitat', 'Gol = nelimitat'), const SizedBox(width: 10), num3('Valabil (zile)', _valid, 'Nu expiră', _ends.isNotEmpty ? 'Gol = până la data de final' : 'Gol = nu expiră')]),
        Text(costHint, style: akHint),
        if (lowest != null && cost != null && cost > _maxBalanceAt(lowest))
          AkAlert('Un student de nivel $lowest nu poate avea peste ${_maxBalanceAt(lowest)} credite (la ${_maxBalanceAt(lowest) + 1} trece la nivelul următor). Scade costul sau scoate nivelul $lowest.', amber: true),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: AkField(label: 'Se vinde de la', hint: 'Gol = de acum', child: AkDateField(title: 'Se vinde de la', value: _starts, onChanged: (v) => setState(() => _starts = v)))),
          const SizedBox(width: 10),
          Expanded(child: AkField(label: 'Până la', hint: 'Gol = până o oprești tu', child: AkDateField(title: 'Până la', value: _ends, onChanged: (v) => setState(() => _ends = v)))),
          const SizedBox(width: 10),
          num3('Folosiri / zi', _daily, 'Fără limită', 'Gol = fără limită'),
        ]),
        if (_uses.text.trim().isEmpty)
          _openEnded ? const AkAlert(unlimitedNeedsEnd, amber: true)
              : Text('Folosiri nelimitate: cardul merge la casă până expiră, ${_daily.text.trim().isEmpty ? 'de oricâte ori pe zi' : 'de cel mult ${_daily.text.trim()} ori pe zi'}.', style: akHint),
        Text('Oprirea ofertei oprește doar vânzarea. Cardurile deja cumpărate merg până se folosesc sau expiră.', style: akHint),
        AkCheck(title: 'La vânzare', hint: 'Vizibilă pentru studenți', value: _active, onChanged: (v) => setState(() => _active = v)),
      ],
    );
  }
}

// ── PartnerSheet ──────────────────────────────────────────────────────────────

class _PartnerSheet extends StatefulWidget {
  const _PartnerSheet({required this.partner, required this.onSaved});
  final Map<String, dynamic>? partner;
  final VoidCallback onSaved;
  @override
  State<_PartnerSheet> createState() => _PartnerSheetState();
}

class _PartnerSheetState extends State<_PartnerSheet> {
  Map<String, dynamic>? get p => widget.partner;
  late final _name = TextEditingController(text: str(p?['name']));
  late final _address = TextEditingController(text: str(p?['address']));
  late final _desc = TextEditingController(text: str(p?['description']));
  late final _hours = TextEditingController(text: str(p?['opening_hours']));
  late final _phone = TextEditingController(text: str(p?['phone']));
  late final _website = TextEditingController(text: str(p?['website']));
  late final _email = TextEditingController();
  late String _logo = str(p?['logo_url']);
  late bool _active = p == null ? true : truthy(p!['is_active']);
  bool _uploading = false, _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _desc.dispose();
    _hours.dispose();
    _phone.dispose();
    _website.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final f = await pickFile(images: true);
    if (f == null) return;
    if (mounted) setState(() => _uploading = true);
    try {
      final url = await uploadImage(f, 'partner');
      if (mounted) setState(() => _logo = url);
    } catch (_) {
      toast('Nu am putut încărca logo-ul.', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    if (_name.text.trim().length < 2) return toast('Scrie numele partenerului.', error: true);
    final web = _website.text.trim();
    if (web.isNotEmpty && !RegExp(r'^https://\S{3,}$').hasMatch(web)) {
      return toast('Linkul trebuie să înceapă cu https://', error: true);
    }
    setState(() => _busy = true);
    try {
      final hasEmail = str(p?['account_email']).isNotEmpty;
      final newEmail = _email.text.trim();
      final body = <String, Object?>{
        'name': _name.text.trim(),
        'address': _address.text.trim().isEmpty ? null : _address.text.trim(),
        'addressToken': ?addressToken(_address.text),
        'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'logo_url': _logo.isEmpty ? null : _logo,
        'is_active': _active,
        'opening_hours': _hours.text.trim().isEmpty ? null : _hours.text.trim(),
        'phone': _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        'website': web.isEmpty ? null : web,
        if (newEmail.isNotEmpty && !hasEmail) 'email': newEmail,
      };
      if (p != null) {
        await api.put('/api/admin/rewards/partners/${p!['id']}', body);
      } else {
        await api.post('/api/admin/rewards/partners', body);
      }
      toast(
        body['email'] != null
            ? 'Gata. Contul a fost creat: ${body['email']} primește e-mailul ca să-și aleagă parola.'
            : p != null
                ? 'Partenerul a fost actualizat.'
                : 'Partenerul a fost adăugat.',
        success: true,
      );
      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut salva partenerul.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accountEmail = str(p?['account_email']);
    return AkSheet(
      title: p != null ? 'Editează partenerul' : 'Partener nou',
      footer: [AkButton(_busy ? 'Se salvează…' : 'Salvează', enabled: !_busy && !_uploading, onTap: _save)],
      children: [
        AkField(label: 'Nume', child: AkInput(controller: _name, maxLength: 120, hint: 'Cafeneaua din Copou')),
        if (accountEmail.isNotEmpty)
          Text.rich(TextSpan(style: akHint, children: [
            const TextSpan(text: 'Cont de partener: '),
            TextSpan(text: accountEmail, style: PaType.text(12, weight: FontWeight.w700, color: Pa.ink, height: 1.5)),
          ]))
        else
          AkField(
            label: 'E-mailul partenerului (contul lui)',
            hint: 'Cu el se autentifică pe telefonul de la casă. Primește un e-mail și își alege singur parola; nu trimitem parole.',
            child: AkInput(controller: _email, maxLength: 255, keyboard: TextInputType.emailAddress, capitalize: TextCapitalization.none),
          ),
        AkField(label: 'Adresă (opțional)', child: PaAddressField(controller: _address, style: paFieldStyle, decoration: paFieldDecoration(hint: 'Strada, număr, oraș'))),
        AkField(label: 'Descriere (opțional)', hint: '${_desc.text.length}/500 · o văd studenții la recompensele partenerului',
            child: AkInput(controller: _desc, lines: 3, minHeight: 90, maxLength: 500, ownCounter: true, hint: 'Ce este locul și ce primesc studenții', onChanged: (_) => setState(() {}))),
        AkField(label: 'Program (opțional)', child: AkInput(controller: _hours, maxLength: 255)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: AkField(label: 'Telefon (opțional)', child: AkInput(controller: _phone, maxLength: 25, keyboard: TextInputType.phone))),
          const SizedBox(width: 10),
          Expanded(child: AkField(label: 'Site (opțional)', child: AkInput(controller: _website, maxLength: 255, keyboard: TextInputType.url, hint: 'https://', capitalize: TextCapitalization.none))),
        ]),
        Text(
          'Programul, telefonul și site-ul le poate schimba și partenerul din contul lui; apar la studenți în fișa recompensei, iar site-ul și pe logo-ul din banda de parteneri de pe prima pagină.',
          style: akHint,
        ),
        AkField(label: 'Logo (opțional)', child: Row(children: [
          AkAvatar(name: '', url: _logo, size: 56, radius: 16, color: Pa.b50, child: const AkIcon('ImageAddLine', size: 22, color: Pa.b700)),
          const SizedBox(width: 10),
          AkButton(_uploading ? 'Se încarcă…' : _logo.isNotEmpty ? 'Schimbă' : 'Alege', small: true, kind: AkBtnKind.soft, enabled: !_uploading, onTap: _pick),
          if (_logo.isNotEmpty) ...[const SizedBox(width: 10), AkButton('Scoate', small: true, kind: AkBtnKind.ghost, onTap: () => setState(() => _logo = ''))],
        ])),
        if (p != null) AkCheck(title: 'Activ', hint: 'Se poate dezactiva după ce toate cardurile au fost folosite sau au expirat; oprește întâi vânzarea recompenselor.', value: _active, onChanged: (v) => setState(() => _active = v)),
      ],
    );
  }
}

// ── PartnerProposals ──────────────────────────────────────────────────────────

const _propKind = {'new': 'Recompensă nouă', 'change': 'Alte condiții', 'stop': 'Oprire'};
const _propStatus = {'pending': 'În așteptare', 'approved': 'Aprobată', 'rejected': 'Respinsă', 'withdrawn': 'Retrasă'};
const _editField = {'address': 'Adresa', 'description': 'Descrierea', 'phone': 'Telefonul', 'website': 'Site-ul', 'opening_hours': 'Programul', 'logo_url': 'Logo-ul'};

String _propWhen(Object? iso) => roDate(iso, 'd MMM, HH:mm');
String _propDate(Object? iso) => iso == null || '$iso'.isEmpty ? 'fără' : roDate(iso, 'dd.MM.y');
String _levelsText(Map<String, dynamic> terms) {
  final levels = asList(terms['levels']);
  if (levels.isEmpty) return '–';
  final text = levels.map((t) => 'Nv ${toInt(t['level'])}: ${benefitLabel(t['percent'], t['price']).replaceFirst('−', '')}').join(', ');
  return regularPriceOf(terms) == null ? text : '$text (în loc de ${lei(regularPriceOf(terms)!)})';
}

List<({String label, String? before, String after})> _proposalChanges(Map<String, dynamic> proposal) {
  final t = proposal['terms'] is Map ? asMap(proposal['terms']) : null;
  if (t == null) return const [];
  final r = proposal['reward'] is Map ? asMap(proposal['reward']) : null;
  final rows = <({String label, String? before, String after})>[
    (label: 'Titlu', before: r == null ? null : str(r['title']), after: str(t['title'])),
    (label: 'Descriere', before: r == null ? null : (str(r['description']).isEmpty ? '–' : str(r['description'])), after: str(t['description']).isEmpty ? '–' : str(t['description'])),
    (label: 'Reducere / preț', before: r == null ? null : _levelsText(r), after: _levelsText(t)),
    (label: 'Folosiri pe card', before: r == null ? null : '${r['uses_per_card'] ?? 'nelimitat'}', after: '${t['uses_per_card'] ?? 'nelimitat'}'),
    (label: 'Valabil (zile)', before: r == null ? null : (r['card_valid_days'] == null ? 'fără limită' : '${r['card_valid_days']}'), after: t['card_valid_days'] == null ? 'fără limită' : '${t['card_valid_days']}'),
    (label: 'Pe zi / student', before: r == null ? null : (r['daily_limit_per_student'] == null ? 'oricâte' : '${r['daily_limit_per_student']}'), after: t['daily_limit_per_student'] == null ? 'oricâte' : '${t['daily_limit_per_student']}'),
    (label: 'Se vinde până pe', before: r == null ? null : _propDate(r['ends_at']), after: _propDate(t['ends_at'])),
  ];
  return r == null ? rows : rows.where((row) => row.before != row.after).toList();
}

class _PartnerProposals extends StatefulWidget {
  const _PartnerProposals({required this.partners, required this.onChanged});
  final List<Map<String, dynamic>> partners;
  final VoidCallback onChanged;
  @override
  State<_PartnerProposals> createState() => _PartnerProposalsState();
}

class _PartnerProposalsState extends State<_PartnerProposals> {
  List<Map<String, dynamic>>? _proposals;
  List<Map<String, dynamic>> _edits = [];
  String _error = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = await Future.wait([
        api.get('/api/admin/rewards/proposals'),
        api.get('/api/admin/rewards/partner-edits'),
      ]);
      if (mounted) {
        setState(() {
          _proposals = asList(r[0]);
          _edits = asList(r[1]);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca propunerile.'));
    }
  }

  void _done() {
    _load();
    widget.onChanged();
  }

  Future<void> _approve(Map<String, dynamic> proposal, [Map<String, dynamic>? body]) async {
    await api.post('/api/admin/rewards/proposals/${proposal['id']}/approve', body != null ? {'reward': body} : {});
    toast(proposal['kind'] == 'stop' ? 'Recompensa a fost oprită.' : 'Propunerea a fost aprobată.', success: true);
    _done();
  }

  Future<void> _revert(Map<String, dynamic> edit) async {
    try {
      await api.post('/api/admin/rewards/partner-edits/${edit['id']}/revert', {});
      toast('${_editField[str(edit['field'])] ?? 'Câmpul'} a revenit la textul de dinainte.', success: true);
      _done();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut anula modificarea.'), error: true);
    }
  }

  void _openApprove(Map<String, dynamic> p) {
    final rewardMap = p['reward'] is Map ? asMap(p['reward']) : <String, dynamic>{};
    final termsMap = p['terms'] is Map ? asMap(p['terms']) : <String, dynamic>{};
    final draft = <String, dynamic>{
      ...rewardMap,
      ...termsMap,
      if (termsMap.containsKey('image_url')) 'image_original': termsMap['image_original'],
      'partner_id': p['partner_id'],
      if (p['reward'] == null) 'is_active': true,
    };
    showAkSheet(
      context,
      wide: true,
      builder: (_) => _RewardSheet(
        reward: null,
        draft: draft,
        partners: widget.partners,
        heading: 'Aprobă propunerea',
        submitLabel: 'Aprobă',
        intro: AkNote(
          text: 'Verifică și stabilește prețul în credite. ${p['kind'] == 'change' ? 'Dacă recompensa are carduri cumpărate, se arhivează și apare una nouă cu aceste condiții; cardurile cumpărate își păstrează reducerea.' : 'Recompensa apare la vânzare după aprobare.'}',
        ),
        submit: (body) => _approve(p, body),
        onSaved: () {},
      ),
    );
  }

  void _openStop(Map<String, dynamic> p) {
    final title = str(asMap(p['reward'])['title']);
    showAkSheet(
      context,
      builder: (ctx) => AkSheet(
        title: 'Oprești recompensa?',
        footer: [
          AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
          AkButton('Oprește', kind: AkBtnKind.danger, onTap: () {
            Navigator.of(ctx).pop();
            _approve(p).catchError((e) => toast(errMsg(e, 'Nu am putut opri recompensa.'), error: true));
          }),
        ],
        children: [
          Text(
            '„$title” de la ${str(p['partner_name'])} se arhivează și nu se mai vinde. Cardurile cumpărate rămân valabile până se folosesc sau expiră.',
            style: akSub,
          ),
        ],
      ),
    );
  }

  void _openReject(Map<String, dynamic> p) {
    final ctrl = TextEditingController();
    var busy = false;
    showAkSheet(
      context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) => AkSheet(
            title: 'Respingi propunerea?',
            footer: [
              AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
              AkButton('Respinge', kind: AkBtnKind.danger, enabled: !busy, onTap: () async {
                if (ctrl.text.trim().length < 3) {
                  toast('Scrie motivul, îl vede partenerul.', error: true);
                  return;
                }
                set(() => busy = true);
                try {
                  await api.post('/api/admin/rewards/proposals/${p['id']}/reject', {'decision_note': ctrl.text.trim()});
                  toast('Propunerea a fost respinsă.', success: true);
                  if (ctx.mounted) Navigator.of(ctx).pop();
                  _done();
                } catch (e) {
                  toast(errMsg(e, 'Nu am putut respinge propunerea.'), error: true);
                  if (ctx.mounted) set(() => busy = false);
                }
              }),
            ],
            children: [
              AkField(label: 'Motivul (îl vede partenerul)', child: AkInput(controller: ctrl, lines: 3, minHeight: 90, maxLength: 500)),
            ],
          )),
    ).whenComplete(ctrl.dispose);
  }

  @override
  Widget build(BuildContext context) {
    if (_error.isNotEmpty) return AkLoadFailed(message: _error, onRetry: _load);
    final proposals = _proposals;
    if (proposals == null) return const AkSkeletons(count: 2, height: 140);
    final pending = proposals.where((p) => p['status'] == 'pending').toList();
    final answered = proposals.where((p) => p['status'] != 'pending').take(10).toList();

    return Gap(gap: 16, children: [
      Gap(gap: 10, children: [
        Text('Propuneri în așteptare', style: akLbl.copyWith(fontSize: 16)),
        if (pending.isEmpty)
          const AkEmpty('Nicio propunere nouă de la parteneri.')
        else
          AnimatedReorderList<Map<String, dynamic>>(
            items: pending,
            keyOf: (p) => '${p['id']}',
            spacing: 12,
            itemBuilder: (context, p) {
              final kind = str(p['kind']);
              final terms = p['terms'] is Map ? asMap(p['terms']) : null;
              final reward = p['reward'] is Map ? asMap(p['reward']) : null;
              final title = str(terms?['title']).isNotEmpty ? str(terms?['title']) : str(reward?['title'], 'Recompensă');
              final diffs = _proposalChanges(p);
              return AkCard(pad: true, child: Gap(gap: 10, children: [
                Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${_propKind[kind] ?? kind} · $title', style: akLbl),
                    Text('${str(p['partner_name'])} · ${_propWhen(p['created_at'])}', style: akSub),
                  ])),
                  const SizedBox(width: 8),
                  AkTag(_propStatus[str(p['status'])] ?? str(p['status']), kind: AkTagKind.plain),
                ]),
                if (kind == 'stop')
                  Text('Partenerul cere oprirea vânzării. ${toInt(reward?['cards_usable'])} carduri încă de folosit rămân valabile.', style: akSub)
                else
                  Gap(gap: 4, children: [
                    for (final row in diffs)
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SizedBox(width: 112, child: Text(row.label, style: akSub)),
                        const SizedBox(width: 8),
                        Expanded(child: Text.rich(TextSpan(style: PaType.text(13, color: Pa.ink, height: 1.5), children: [
                          if (row.before != null) ...[
                            TextSpan(text: row.before!, style: akSub.copyWith(decoration: TextDecoration.lineThrough)),
                            const TextSpan(text: ' → '),
                          ],
                          TextSpan(text: row.after, style: PaType.text(13, weight: FontWeight.w700, color: Pa.ink, height: 1.5)),
                        ]))),
                      ]),
                  ]),
                if (kind != 'stop' && str(terms?['image_url']).isNotEmpty) ...[
                  RewardPicture(src: str(terms?['image_url']), original: str(terms?['image_original']), title: title),
                  if (reward != null && reward['image_url'] != terms?['image_url']) Text('Imagine nouă', style: akHint),
                ] else if (kind != 'stop' && terms != null && terms.containsKey('image_url') && str(reward?['image_url']).isNotEmpty)
                  Text('Scoate imaginea de acum.', style: akHint),
                if (str(p['note']).isNotEmpty) AkNote(text: '„${str(p['note'])}”'),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  AkButton(
                    kind == 'stop' ? 'Oprește recompensa' : 'Verifică și aprobă',
                    small: true,
                    icon: 'CheckLine',
                    onTap: () => kind == 'stop' ? _openStop(p) : _openApprove(p),
                  ),
                  AkButton('Respinge', small: true, kind: AkBtnKind.ghost, icon: 'CloseLine', onTap: () => _openReject(p)),
                ]),
              ]));
            },
          ),
      ]),
      Gap(gap: 10, children: [
        Text('Ce au schimbat partenerii pe pagina lor', style: akLbl.copyWith(fontSize: 16)),
        Text('Apar imediat la studenți. Dacă ceva nu e în regulă, pune înapoi textul de dinainte.', style: akHint),
        if (_edits.isEmpty)
          const AkEmpty('Nicio modificare încă.')
        else
          AkList(children: [
            for (final e in _edits) () {
              final field = str(e['field']);
              final reverted = e['reverted_at'] != null && str(e['reverted_at']).isNotEmpty;
              final sameAsCurrent = (e['current_value'] ?? '') == (e['new_value'] ?? '');
              final tailNote = reverted ? ' · anulată' : !sameAsCurrent ? ' · schimbată din nou după' : '';
              return AkRow(
                crossStart: true,
                body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${str(e['partner_name'])} · ${_editField[field] ?? field}', style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
                  if (field == 'logo_url')
                    Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [
                      for (final (i, v) in [str(e['old_value']), str(e['new_value'])].indexed) ...[
                        if (i > 0) Text('  →  ', style: akSub),
                        v.isEmpty ? Text('gol', style: akSub) : AkAvatar(name: str(e['partner_name']), url: v, size: 44, radius: 12),
                      ],
                    ]))
                  else Text.rich(TextSpan(style: akSub, children: [
                    TextSpan(text: str(e['old_value']).isNotEmpty ? str(e['old_value']) : 'gol', style: akSub.copyWith(decoration: TextDecoration.lineThrough)),
                    const TextSpan(text: ' → '),
                    TextSpan(text: str(e['new_value']).isNotEmpty ? str(e['new_value']) : 'gol', style: PaType.text(13, weight: FontWeight.w700, color: Pa.ink, height: 1.5)),
                  ])),
                  Text('${_propWhen(e['created_at'])}$tailNote', style: akSub),
                ]),
                trailing: !reverted && sameAsCurrent
                    ? AkButton('Anulează', small: true, kind: AkBtnKind.ghost, icon: 'ArrowGoBackLine', onTap: () => _revert(e))
                    : null,
              );
            }(),
          ]),
      ]),
      if (answered.isNotEmpty)
        Gap(gap: 10, children: [
          Text('Răspunse recent', style: akLbl.copyWith(fontSize: 16)),
          AkList(children: [
            for (final p in answered) () {
              final kind = str(p['kind']);
              final terms = p['terms'] is Map ? asMap(p['terms']) : null;
              final reward = p['reward'] is Map ? asMap(p['reward']) : null;
              final title = str(terms?['title']).isNotEmpty ? str(terms?['title']) : str(reward?['title']);
              final decided = str(p['decided_at']).isNotEmpty ? ' pe ${_propWhen(p['decided_at'])}' : '';
              final note = str(p['decision_note']).isNotEmpty ? ' · ${str(p['decision_note'])}' : '';
              return AkRow(
                title: '${str(p['partner_name'])} · ${_propKind[kind] ?? kind} · $title',
                sub: '${_propStatus[str(p['status'])] ?? str(p['status'])}$decided$note',
              );
            }(),
          ]),
        ]),
    ]);
  }
}

// ── RewardStats ───────────────────────────────────────────────────────────────

const _monthsRo = ['ian', 'feb', 'mar', 'apr', 'mai', 'iun', 'iul', 'aug', 'sep', 'oct', 'nov', 'dec'];
String _dayName(String d) => '${int.parse(d.substring(8, 10))} ${_monthsRo[int.parse(d.substring(5, 7)) - 1]} ${d.substring(0, 4)}';
String _shift(String day, int delta) => DateTime.parse('${day}T12:00:00Z').add(Duration(days: delta)).toIso8601String().substring(0, 10);
const _presets = [('today', 'Azi'), ('7d', 'Ultimele 7 zile'), ('30d', 'Ultimele 30 de zile'), ('month', 'Luna aceasta'), ('year', 'Anul acesta'), ('lastYear', 'Anul trecut')];

({String from, String to}) _range(String preset) {
  final now = todayIso();
  final y = int.parse(now.substring(0, 4));
  return switch (preset) {
    'today' => (from: now, to: now),
    '7d' => (from: _shift(now, -6), to: now),
    'month' => (from: '${now.substring(0, 7)}-01', to: now),
    'year' => (from: '$y-01-01', to: now),
    'lastYear' => (from: '${y - 1}-01-01', to: '${y - 1}-12-31'),
    _ => (from: _shift(now, -29), to: now),
  };
}

/// fillBuckets: every bucket of the period, empty ones as zero.
List<({String key, String label, int redemptions, int cards})> _buckets(Map<String, dynamic> s) {
  final unit = str(s['group'], 'day');
  final cut = unit == 'year' ? 4 : unit == 'month' ? 7 : 10;
  final byKey = {for (final r in asList(s['series'])) str(r['bucket']): r};
  String next(String k) {
    if (unit == 'year') return '${int.parse(k) + 1}';
    if (unit == 'month') { final y = int.parse(k.substring(0, 4)), m = int.parse(k.substring(5, 7)); return m == 12 ? '${y + 1}-01' : '$y-${(m + 1).toString().padLeft(2, '0')}'; }
    return _shift(k, 1);
  }
  String label(String k) => unit == 'year' ? k : unit == 'month' ? '${_monthsRo[int.parse(k.substring(5, 7)) - 1]} ${k.substring(2, 4)}' : '${int.parse(k.substring(8, 10))} ${_monthsRo[int.parse(k.substring(5, 7)) - 1]}';
  final out = <({String key, String label, int redemptions, int cards})>[];
  final last = str(s['to']).substring(0, cut);
  for (var k = str(s['from']).substring(0, cut); k.compareTo(last) <= 0 && out.length < 4000; k = next(k)) {
    final r = byKey[k];
    out.add((key: k, label: label(k), redemptions: toInt(r?['redemptions']), cards: toInt(r?['cards_sold'])));
  }
  return out;
}

class _RewardStats extends StatefulWidget {
  const _RewardStats({required this.partners});
  final List<Map<String, dynamic>> partners;
  @override
  State<_RewardStats> createState() => _RewardStatsState();
}

class _RewardStatsState extends State<_RewardStats> {
  String _preset = '30d', _group = '', _partner = '', _measure = 'redemptions', _error = '';
  late ({String from, String to}) _r = _range('30d');
  Map<String, dynamic>? _stats;
  bool _loading = true, _table = false;
  int _req = 0;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    final id = ++_req;
    setState(() { _loading = true; _error = ''; _stats = null; });
    try {
      final s = asMap(await api.get('/api/admin/rewards/stats', {'from': _r.from, 'to': _r.to, if (_group.isNotEmpty) 'group': _group, if (_partner.isNotEmpty) 'partner': _partner}));
      if (id == _req && mounted) setState(() => _stats = s);
    } catch (e) {
      if (id == _req && mounted) setState(() => _error = e is ApiError && e.message.isNotEmpty ? e.message : 'Nu am putut încărca statisticile.');
    } finally {
      if (id == _req && mounted) setState(() => _loading = false);
    }
  }

  String? get _partnerName => _partner.isEmpty ? null : widget.partners.where((p) => str(p['id']) == _partner).map((p) => str(p['name'])).firstOrNull;

  Future<void> _csv() async {
    final s = _stats;
    if (s == null) return;
    final rows = [
      ['Partener', 'Activ', 'Folosiri la casă', 'Carduri vândute', 'Credite cheltuite', 'Studenți unici', 'Reducere medie (%)'],
      for (final p in asList(s['partners'])) [p['name'], truthy(p['is_active']) ? 'da' : 'nu', p['redemptions'], p['cards_sold'], p['xp_spent'], p['students'], p['avg_percent'] ?? ''],
      <Object?>[],
      ['Perioadă', '', 'Folosiri la casă', 'Carduri vândute'],
      for (final b in _buckets(s)) [b.key, '', b.redemptions, b.cards],
    ];
    try { await saveCsv(rows, 'recompense-${s['from']}_${s['to']}.csv'); }
    catch (e) { toast('$e', error: true); }
  }

  Future<void> _pdf() async {
    final s = _stats;
    if (s == null) return;
    final t = asMap(s['totals']);
    String e(Object? v) => const HtmlEscape().convert('${v ?? ''}');
    final html = StringBuffer('<html><head><meta charset="utf-8"><title>Raport recompense ${s['from']} - ${s['to']}</title></head><body style="font-family:sans-serif;color:#0f172a">')
      ..write('<p style="color:#047857;font-size:11px;font-weight:700;letter-spacing:.08em;text-transform:uppercase">CVISOR · Recompense</p><h1 style="font-size:22px">Raport recompense și parteneri</h1>')
      ..write('<p style="color:#475569;font-size:12px">Perioada ${e(_dayName(str(s['from'])))} – ${e(_dayName(str(s['to'])))} · ${e(_partnerName ?? 'toți partenerii')}</p>')
      ..write('<p>Folosiri la casă: ${roNum(toInt(t['redemptions']))} · Carduri vândute: ${roNum(toInt(t['cards_sold']))} · Credite cheltuite: ${roNum(toInt(t['xp_spent']))} · Studenți unici: ${roNum(toInt(t['students']))}</p>')
      ..write('<h2 style="font-size:14px">Pe parteneri</h2><table border="1" cellpadding="4" style="border-collapse:collapse;font-size:11.5px"><tr><th>Partener</th><th>Folosiri</th><th>Carduri vândute</th><th>Credite</th><th>Studenți</th><th>Reducere medie</th></tr>');
    for (final p in asList(s['partners'])) {
      html.write('<tr><td>${e(p['name'])}${truthy(p['is_active']) ? '' : ' (inactiv)'}</td><td>${roNum(toInt(p['redemptions']))}</td><td>${roNum(toInt(p['cards_sold']))}</td><td>${roNum(toInt(p['xp_spent']))}</td><td>${roNum(toInt(p['students']))}</td><td>${p['avg_percent'] != null ? '${p['avg_percent']}%' : '–'}</td></tr>');
    }
    html.write('</table><h2>Evoluție în timp</h2><table><tr><th>Perioadă</th><th>Folosiri la casă</th><th>Carduri vândute</th></tr>');
    for (final b in _buckets(s)) { html.write('<tr><td>${e(b.label)}</td><td>${b.redemptions}</td><td>${b.cards}</td></tr>'); }
    html.write('</table></body></html>');
    final name = 'raport-recompense-${s['from']}_${s['to']}.pdf';
    try {
      await previewPdf(context, PdfExport(title: 'Raport recompense și parteneri', filename: name, build: () => htmlPdf(html.toString(), title: 'Raport recompense și parteneri')));
    } catch (_) {
      toast('Nu am putut deschide raportul. Încearcă din nou.', error: true);
    }
  }

  void _picker() => showAkSheet(context, builder: (_) => StatefulBuilder(builder: (ctx, set) {
        void upd(VoidCallback f) { setState(f); set(() {}); _load(); }
        return AkSheet(
          title: 'Perioadă',
          footer: [AkButton('Gata', onTap: () => Navigator.of(ctx).pop())],
          children: [
            AkSlidingChips<String>(
              value: _preset == 'custom' ? null : _preset,
              options: _presets,
              onChanged: (v) => upd(() { _preset = v; _r = _range(v); }),
            ),
            Row(children: [
              Expanded(child: AkField(label: 'De la', child: AkDateField(title: 'De la', required: true, value: _r.from, max: _r.to, onChanged: (v) { if (v.isNotEmpty) upd(() { _preset = 'custom'; _r = (from: v, to: _r.to); }); }))),
              const SizedBox(width: 10),
              Expanded(child: AkField(label: 'Până la', child: AkDateField(title: 'Până la', required: true, value: _r.to, min: _r.from, max: todayIso(), onChanged: (v) { if (v.isNotEmpty) upd(() { _preset = 'custom'; _r = (from: _r.from, to: v); }); }))),
            ]),
            AkField(label: 'Grupare', child: AkSeg<String>(small: true, value: _group.isEmpty ? 'auto' : _group,
                options: const [('auto', 'Automat'), ('day', 'Zile'), ('month', 'Luni'), ('year', 'Ani')], onChanged: (v) => upd(() => _group = v == 'auto' ? '' : v))),
            AkField(label: 'Partener', child: AkSelect(title: 'Partener', value: _partner, onChanged: (v) => upd(() => _partner = v),
                options: [('', 'Toți partenerii', false), for (final p in widget.partners) (str(p['id']), str(p['name']), false)])),
          ],
        );
      }));

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    final t = s == null ? null : asMap(s['totals']);
    final period = _preset == 'custom' ? '${_dayName(_r.from)} – ${_dayName(_r.to)}' : _presets.firstWhere((p) => p.$1 == _preset).$2;
    final buckets = s == null ? const <({String key, String label, int redemptions, int cards})>[] : _buckets(s);
    String n(Object? v) => roNum(toInt(v));
    return Gap(children: [
      Row(children: [
        Flexible(child: AkButton('$period${_partnerName != null ? ' · $_partnerName' : ''}', small: true, kind: AkBtnKind.ghost, icon: 'CalendarLine', onTap: _picker)),
        const SizedBox(width: 8),
        const Spacer(),
        AkButton('PDF', small: true, kind: AkBtnKind.soft, icon: 'FilePdfLine', enabled: s != null, onTap: _pdf),
        const SizedBox(width: 6),
        AkButton('CSV', small: true, kind: AkBtnKind.soft, icon: 'DownloadLine', enabled: s != null, onTap: _csv),
      ]),
      if (_error.isNotEmpty) AkLoadFailed(message: _error, onRetry: _load)
      else if (s == null || t == null) const AkSkeletons(count: 3, height: 90)
      else AnimatedOpacity(opacity: _loading ? .6 : 1, duration: Motion.of(context, const Duration(milliseconds: 200)), child: Gap(children: [
        AkGrid(children: [
          AkStat(n(t['redemptions']), 'folosiri la casă', color: Pa.b700),
          AkStat(n(t['cards_sold']), 'carduri vândute'),
          AkStat(n(t['xp_spent']), 'credite cheltuite'),
          AkStat(n(t['students']), 'studenți unici', color: Pa.e700),
          AkStat(t['avg_percent'] != null ? '${t['avg_percent']}%' : '–', 'reducere medie'),
          AkStat(n(t['partners_active']), 'parteneri activi din ${n(t['partners_total'])}'),
          AkStat(n(t['rewards_on_sale']), 'recompense la vânzare'),
        ]),
        AkCard(pad: true, child: Gap(gap: 12, children: [
          AkSeg<String>(small: true, value: _measure, options: const [('redemptions', 'Folosiri la casă'), ('cards_sold', 'Carduri vândute')], onChanged: (v) => setState(() => _measure = v)),
          ActivityChart(labels: [for (final b in buckets) b.label],
              series: [(label: _measure == 'redemptions' ? 'Folosiri' : 'Carduri', values: [for (final b in buckets) _measure == 'redemptions' ? b.redemptions : b.cards], b: _measure != 'redemptions')]),
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PressScale(child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _table = !_table),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('Vezi ca tabel', style: akLbl.copyWith(color: Pa.b700)),
                const SizedBox(width: 4),
                MorphChevron(open: _table, child: const AkChevronDown(color: Pa.b700)),
              ]),
            )),
            ExpandableSection(
              open: _table,
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: ConstrainedBox(constraints: const BoxConstraints(maxHeight: 280), child: AkCard(flat: true, child: SingleChildScrollView(child: Column(children: [
                  for (var i = 0; i < buckets.length; i++) ...[
                    if (i > 0) const AkSep(),
                    AkRow(minHeight: 44, title: buckets[i].label, trailing: Text('${n(buckets[i].redemptions)} folosiri · ${n(buckets[i].cards)} carduri', style: akSub)),
                  ],
                ])))),
              ),
            ),
          ]),
        ])),
        AkSec(kicker: 'Pe parteneri', children: [
          AkList(children: asList(s['partners']).isEmpty ? [const AkEmpty('Niciun partener încă.', card: false)] : [
            for (final p in asList(s['partners'])) Opacity(opacity: truthy(p['is_active']) ? 1 : .6, child: AkRow(
              title: '${p['name']}${truthy(p['is_active']) ? '' : ' · inactiv'}',
              sub: '${n(p['redemptions'])} folosiri · ${n(p['cards_sold'])} carduri · ${n(p['xp_spent'])} credite · ${n(p['students'])} studenți${p['avg_percent'] != null ? ' · ${p['avg_percent']}% medie' : ''}',
            )),
          ]),
        ]),
        if (asList(s['rewards']).isNotEmpty) AkSec(kicker: 'Cele mai folosite recompense', children: [
          AkList(children: [
            for (final (i, r) in asList(s['rewards']).indexed) AkRow(
              leading: SizedBox(width: 24, child: Text('${i + 1}', style: akDisp(20, color: Pa.soft))),
              title: str(r['title']), clipTitle: true, sub: str(r['partner_name']), clipSub: true,
              trailing: Text('${n(r['redemptions'])} folosiri\n${n(r['cards_sold'])} carduri', textAlign: TextAlign.right, style: akSub),
            ),
          ]),
        ]),
      ])),
    ]);
  }
}
