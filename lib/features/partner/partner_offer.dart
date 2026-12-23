import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import '../../core/numbers.dart';
import '../common/image_lightbox.dart';
import '../common/reward_benefit.dart';
import 'partner_parts.dart';
import 'partner_shell.dart';
import '../../core/ui/motion.dart';

final _offerKey = key('/api/partner/offer');
const _levels = [1, 2, 3, 4, 5];

const _kindLabel = {
  'new': 'Recompensă nouă',
  'change': 'Alte condiții',
  'stop': 'Oprire',
};

const _statusLabel = {
  'pending': 'În așteptare',
  'approved': 'Aprobată',
  'rejected': 'Respinsă',
  'withdrawn': 'Retrasă',
};

String _dayLong(Object? iso) => iso == null || '$iso'.isEmpty ? '' : fmtDate(iso, 'd MMMM y', 'ro', capitalize: false);

String _toDateInput(Object? iso) => iso == null || '$iso'.isEmpty ? '' : fmtDate(iso, 'yyyy-MM-dd', 'ro', capitalize: false);

int _totalAt(List<Map<String, dynamic>> levels, int level) {
  final eligible = levels.where((t) => toInt(t['level']) <= level).toList()
    ..sort((a, b) => toInt(b['level']).compareTo(toInt(a['level'])));
  return eligible.isEmpty ? 0 : toInt(eligible.first['percent']);
}

/// What each level really gets: nothing below the first tier, otherwise the percent or price at or below it.
class _Ladder extends StatelessWidget {
  const _Ladder({required this.reward});
  final Map<String, dynamic> reward;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < _levels.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: () {
              final level = _levels[i];
              final gives = benefitAt(reward, level);
              final active = gives != '–';
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                decoration: BoxDecoration(
                  color: active ? Pa.b50 : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(children: [
                  Text('Nv $level', style: PaType.text(11, weight: FontWeight.w600, color: active ? Pa.b800 : const Color(0xFF94A3B8), height: 1.5)),
                  // The `<b>` sets no font-stretch: the display face at its normal width, on a 24px line.
                  AnimatedNumberText(!active ? '0%' : regularPriceOf(reward) != null ? '$gives lei' : gives,
                      style: paDisplayWide(regularPriceOf(reward) != null ? 12 : 16, height: 24 / 16, color: active ? Pa.b800 : const Color(0xFF94A3B8), weight: 700)),
                ]),
              );
            }(),
          ),
        ],
      ]);
}

/// `/partener/cont/oferta` (frontend/src/features/rewards/partner/PartnerOffer.tsx):
/// Card sales pause toggle, the partner's active rewards, and proposals to CVISOR.
class PartnerOfferScreen extends ConsumerStatefulWidget {
  const PartnerOfferScreen({super.key});
  @override
  ConsumerState<PartnerOfferScreen> createState() => _PartnerOfferScreenState();
}

class _PartnerOfferScreenState extends ConsumerState<PartnerOfferScreen> {
  bool _pausing = false;

  Future<void> _togglePause(bool currentlyPaused) async {
    setState(() => _pausing = true);
    try {
      await api.put('/api/partner/pause', {'paused': !currentlyPaused});
      toast(
        currentlyPaused
            ? 'Studenții pot cumpăra din nou cardurile voastre.'
            : 'Vânzarea cardurilor e oprită. Cardurile cumpărate merg în continuare.',
        success: true,
      );
      revalidate(ref, _offerKey);
      revalidate(ref, partnerSummaryKey);
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : 'Nu am putut schimba vânzarea.', error: true);
    } finally {
      if (mounted) setState(() => _pausing = false);
    }
  }

  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });

  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }

  void _withdraw(Map<String, dynamic> proposal) => _undo.remove(context, proposal['id'] as Object,
      message: 'Propunerea a fost retrasă.',
      onError: (e) => toast(e is ApiError && e.message.isNotEmpty ? e.message : 'Nu am putut retrage propunerea.', error: true),
      commit: () async {
        await api.delete('/api/partner/proposals/${proposal['id']}');
        if (mounted) revalidate(ref, _offerKey);
      });

  void _openProposal(String kind, Map<String, dynamic>? reward) {
    final heading = kind == 'new'
        ? 'Recompensă nouă'
        : kind == 'change'
            ? 'Alte condiții'
            : 'Oprești recompensa?';
    showPaSheet<void>(
      context,
      title: heading,
      builder: (ctx) => _ProposalSheetBody(
        kind: kind,
        reward: reward,
        onSent: () {
          Navigator.of(ctx).pop();
          revalidate(ref, _offerKey);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(swr(_offerKey));
    final loaded = v.hasValue;
    final data = asMap(v.value);
    final rewards = asList(data['rewards']);
    final proposals = _undo.visible(asList(data['proposals']), (p) => p['id'] as Object);
    final pausedAt = data['sales_paused_at'];
    final paused = pausedAt != null && '$pausedAt'.isNotEmpty;

    final pendingByReward = <int, Map<String, dynamic>>{};
    for (final p in proposals) {
      if (p['status'] == 'pending') {
        if (p['reward_id'] != null) pendingByReward[toInt(p['reward_id'])] = p;
      }
    }

    return PaPage(
      narrow: true,
      onRefresh: () async {
        revalidate(ref, _offerKey);
        revalidate(ref, partnerSummaryKey);
      },
      children: [
        const PartnerHeader(title: 'Oferta ta'),
        PaCard(
          pad: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Vânzarea cardurilor', style: PaType.h3),
                  const SizedBox(height: 2),
                  Text(
                    paused
                        ? 'Oprită din ${_dayLong(pausedAt)}. Studenții nu pot cumpăra carduri noi.'
                        : 'Pornită: studenții pot cumpăra cardurile voastre cu credite.',
                    style: PaType.text(14, color: const Color(0xFF475569), height: 1.45),
                  ),
                ]),
              ),
              const SizedBox(width: 12),
              PaSwitch(
                value: !paused,
                label: 'Vânzarea cardurilor',
                onChanged: (!loaded || _pausing) ? null : (_) => _togglePause(paused),
              ),
            ]),
            const SizedBox(height: 12),
            Text(
              'Oprește vânzarea când sunteți în concediu sau în renovare. Cardurile deja cumpărate se scanează în continuare.',
              style: PaType.hint,
            ),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text('Recompensele tale', style: PaType.h3)),
            const SizedBox(width: 12),
            // `.btn` at the page's `min-height: 40px`.
            SizedBox(
              height: 40,
              child: PaButton(
                'Propune una nouă',
                icon: 'plus',
                kind: PaBtnKind.soft,
                onTap: !loaded ? null : () => _openProposal('new', null),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          if (v.hasError && !v.hasValue)
            PaCard(
              pad: true,
              child: Text(
                v.error is ApiError && (v.error as ApiError).message.isNotEmpty
                    ? (v.error as ApiError).message
                    : 'Nu am putut încărca oferta.',
                style: PaType.text(14, color: const Color(0xFFBE123C)),
              ),
            )
          else if (!loaded)
            Column(children: [for (var i = 0; i < 2; i++) const Padding(padding: EdgeInsets.only(bottom: 12), child: PaSkeleton(height: 140))])
          else if (rewards.isEmpty)
            PaCard(
              pad: true,
              child: Text(
                'Nicio recompensă încă. Propune prima: echipa CVISOR îi stabilește prețul în credite și o pune la vânzare.',
                style: PaType.text(14, color: const Color(0xFF475569)),
              ),
            )
          else
            for (var i = 0; i < rewards.length; i++) ...[
              if (i > 0) const SizedBox(height: 12),
              _buildRewardCard(rewards[i], pendingByReward[toInt(rewards[i]['id'])]),
            ],
        ]),
        if (loaded && proposals.isNotEmpty)
          PaCard(
            pad: true,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Propunerile tale', style: PaType.h3),
              const SizedBox(height: 12),
              AnimatedReorderList<Map<String, dynamic>>(
                items: proposals,
                keyOf: (p) => p['id'] as Object,
                separator: const Divider(height: 24, thickness: 1, color: Color(0xFFF1F5F9)),
                itemBuilder: (_, p) => _buildProposalItem(p),
              ),
            ]),
          ),
        Text(
          'După aprobare, noile condiții se aplică doar cardurilor cumpărate de atunci. Un card deja cumpărat își păstrează reducerea.',
          style: PaType.hint,
        ),
      ],
    );
  }

  Widget _buildRewardCard(Map<String, dynamic> reward, Map<String, dynamic>? openProposal) {
    final validDays = reward['card_valid_days'] == null ? null : toInt(reward['card_valid_days']);
    final daily = reward['daily_limit_per_student'] == null ? null : toInt(reward['daily_limit_per_student']);
    final endsAt = reward['ends_at'];
    final onSale = truthy(reward['on_sale']);

    final meta = [
      if (regularPriceOf(reward) != null) 'preț normal ${lei(regularPriceOf(reward)!)}',
      usesLabel(reward['uses_per_card']),
      if (validDays != null && validDays > 0) 'valabil ${daysLabel(validDays)}',
      if (daily != null && daily > 0) 'cel mult $daily pe zi',
      if (endsAt != null && '$endsAt'.isNotEmpty) 'până pe ${_dayLong(endsAt)}',
    ].join(' · ');

    return PaCard(
      pad: true,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (str(reward['image_url']).isNotEmpty) ...[
            PaPressable(
              onTap: () => openImageLightbox(context, src: str(reward['image_original'], str(reward['image_url'])), alt: str(reward['title'])),
              semanticLabel: 'Vezi poza: ${str(reward['title'])}',
              child: SizedBox(width: 96, child: PaCover(tone: CoverTone.amber, height: 54, seed: str(reward['title']), banner: str(reward['image_url']), radius: 16)),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(reward['title']), style: PaType.disp(16, height: 24 / 16, weight: FontWeight.w600, color: const Color(0xFF0F172A))), // h3
              Text(meta, style: PaType.text(12, color: const Color(0xFF64748B), height: 16 / 12)),
            ]),
          ),
          const SizedBox(width: 12),
          PaTag(onSale ? 'La vânzare' : 'Nu se vinde', kind: onSale ? PaTagKind.ok : PaTagKind.brand),
        ]),
        const SizedBox(height: 12),
        _Ladder(reward: reward),
        const SizedBox(height: 12),
        Text(
          '${toInt(reward['cards_sold'])} carduri cumpărate · ${toInt(reward['cards_usable'])} încă de folosit · ${toInt(reward['xp_cost'])} credite (prețul îl stabilește CVISOR)',
          style: PaType.text(12, color: const Color(0xFF64748B), height: 16 / 12),
        ),
        const SizedBox(height: 12),
        if (openProposal != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Expanded(
                child: Text(
                  '${_kindLabel[str(openProposal['kind'])] ?? str(openProposal['kind'])}: propunere în așteptare din ${_dayLong(openProposal['created_at'])}.',
                  style: PaType.text(14, color: Pa.b900, height: 1.4),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(height: 36, child: PaButton('Retrage', kind: PaBtnKind.soft, onTap: () => _withdraw(openProposal))),
            ]),
          )
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            SizedBox(height: 40, child: PaButton('Propune alte condiții', icon: 'edit', kind: PaBtnKind.soft, onTap: () => _openProposal('change', reward))),
            SizedBox(height: 40, child: PaButton('Cere oprirea', kind: PaBtnKind.soft, onTap: () => _openProposal('stop', reward))),
          ]),
      ]),
    );
  }

  Widget _buildProposalItem(Map<String, dynamic> p) {
    final kind = str(p['kind']);
    final status = str(p['status']);
    final terms = p['terms'] is Map ? asMap(p['terms']) : null;
    final title = str(terms?['title']).isNotEmpty
        ? str(terms?['title'])
        : (str(p['reward_title']).isNotEmpty ? str(p['reward_title']) : 'Recompensă');
    final decided = p['decided_at'] != null && '${p['decided_at']}'.isNotEmpty ? ' · răspuns pe ${_dayLong(p['decided_at'])}' : '';
    final decisionNote = str(p['decision_note']);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(
            '${_kindLabel[kind] ?? kind} · $title',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF0F172A)),
          ),
        ),
        const SizedBox(width: 12),
        PaTag(_statusLabel[status] ?? status, kind: status == 'approved' ? PaTagKind.ok : PaTagKind.brand),
      ]),
      const SizedBox(height: 4),
      Text('Trimisă pe ${_dayLong(p['created_at'])}$decided', style: PaType.text(12, color: const Color(0xFF64748B))),
      if (decisionNote.isNotEmpty) ...[
        const SizedBox(height: 4),
        Text('Răspuns CVISOR: $decisionNote', style: PaType.text(14, color: const Color(0xFF334155))),
      ],
      if (status == 'pending' && kind == 'new') ...[
        const SizedBox(height: 8),
        SizedBox(height: 36, child: PaButton('Retrage', kind: PaBtnKind.soft, onTap: () => _withdraw(p))),
      ],
    ]);
  }
}

class _ProposalSheetBody extends StatefulWidget {
  const _ProposalSheetBody({required this.kind, required this.reward, required this.onSent});
  final String kind;
  final Map<String, dynamic>? reward;
  final VoidCallback onSent;
  @override
  State<_ProposalSheetBody> createState() => _ProposalSheetBodyState();
}

class _ProposalSheetBodyState extends State<_ProposalSheetBody> {
  late final TextEditingController _title = TextEditingController(text: str(widget.reward?['title']));
  late final TextEditingController _description = TextEditingController(text: str(widget.reward?['description']));
  late final Map<int, TextEditingController> _addCtrls;
  late final TextEditingController _uses = TextEditingController(
    text: widget.reward == null ? '1' : widget.reward!['uses_per_card'] == null ? '' : '${widget.reward!['uses_per_card']}',
  );
  late bool _fixed = widget.reward?['benefit_type'] == fixedPrice;
  late final TextEditingController _regular = TextEditingController(text: typedAmount(widget.reward?['regular_price']));
  late final Map<int, TextEditingController> _prices = {
    for (final l in _levels) l: TextEditingController(text: typedPrice(asList(widget.reward?['levels']), l)),
  };
  late final _picture = RewardPictureController(widget.reward)..addListener(() { if (mounted) setState(() {}); });
  late final TextEditingController _validDays = TextEditingController(
    text: widget.reward != null
        ? (widget.reward!['card_valid_days'] == null ? '' : '${widget.reward!['card_valid_days']}')
        : '30',
  );
  late final TextEditingController _daily = TextEditingController(
    text: widget.reward != null
        ? (widget.reward!['daily_limit_per_student'] == null ? '' : '${widget.reward!['daily_limit_per_student']}')
        : '1',
  );
  late String _endsAt = _toDateInput(widget.reward?['ends_at']);
  final TextEditingController _note = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final levels = _fixed ? const <Map<String, dynamic>>[] : asList(widget.reward?['levels']);
    _addCtrls = {
      for (final l in _levels)
        l: TextEditingController(text: '${_totalAt(levels, l) - (l > 1 ? _totalAt(levels, l - 1) : 0)}'),
    };
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    for (final c in _addCtrls.values) {
      c.dispose();
    }
    for (final c in _prices.values) {
      c.dispose();
    }
    _regular.dispose();
    _picture.dispose();
    _uses.dispose();
    _validDays.dispose();
    _daily.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Unlimited uses with nothing to end the card.
  bool get _openEnded => _uses.text.isEmpty && _validDays.text.isEmpty && _endsAt.isEmpty;

  List<int> get _totals {
    var sum = 0;
    return [for (final l in _levels) sum += int.tryParse(_addCtrls[l]!.text) ?? 0];
  }

  Future<void> _pickEndDate() async {
    final now = bucharest(DateTime.now());
    final initial = _endsAt.isNotEmpty ? (DateTime.tryParse(_endsAt) ?? now) : now;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      locale: const Locale('ro'),
    );
    if (picked != null && mounted) {
      setState(() => _endsAt = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}');
    }
  }

  Future<void> _send() async {
    final body = <String, dynamic>{
      'kind': widget.kind,
      'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      if (widget.reward != null) 'reward_id': toInt(widget.reward!['id']),
    };

    if (widget.kind != 'stop') {
      final title = _title.text.trim();
      if (title.length < 3) {
        toast('Scrie un titlu de cel puțin 3 litere.', error: true);
        return;
      }
      final priced = _fixed ? readPrices(_regular.text, {for (final l in _levels) l: _prices[l]!.text}) : null;
      if (priced?.error != null) {
        toast(priced!.error!, error: true);
        return;
      }
      if (_openEnded) {
        toast(unlimitedNeedsEnd, error: true);
        return;
      }
      final problem = rewardLimitsProblem(uses: _uses.text, days: _validDays.text, daily: _daily.text);
      if (problem != null) {
        toast(problem, error: true);
        return;
      }
      final totals = _totals;
      if (priced == null && totals.last > 100) {
        toast('Totalul la nivelul 5 nu poate trece de 100%.', error: true);
        return;
      }
      final levels = <Map<String, int>>[];
      for (var i = 0; i < _levels.length; i++) {
        final add = int.tryParse(_addCtrls[_levels[i]]!.text) ?? 0;
        if (add > 0) levels.add({'level': _levels[i], 'percent': totals[i]});
      }
      if (priced == null && levels.isEmpty) {
        toast('Adaugă o reducere de cel puțin 1% la un nivel.', error: true);
        return;
      }
      String? endsIso;
      if (_endsAt.isNotEmpty) {
        endsIso = endOfRomanianDay(_endsAt)?.toIso8601String();
      }
      body['terms'] = {
        'title': title,
        'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
        'levels': priced?.levels ?? levels,
        'benefit_type': _fixed ? fixedPrice : 'percent',
        'regular_price': priced?.regular,
        // Sent only when changed: the server keeps the picture the reward has now.
        if (_picture.image != str(widget.reward?['image_url'])) ...{
          'image_url': _picture.image.isEmpty ? null : _picture.image,
          'image_original': _picture.original.isEmpty ? null : _picture.original,
        },
        'starts_at': widget.reward?['starts_at'],
        'ends_at': endsIso,
        'uses_per_card': int.tryParse(_uses.text),
        'card_valid_days': _validDays.text.isEmpty ? null : int.tryParse(_validDays.text),
        'daily_limit_per_student': _daily.text.isEmpty ? null : int.tryParse(_daily.text),
      };
    }

    setState(() => _busy = true);
    try {
      await api.post('/api/partner/proposals', body);
      toast('Propunerea a fost trimisă. Echipa CVISOR îți răspunde aici.', success: true);
      if (mounted) widget.onSent();
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : 'Nu am putut trimite propunerea.', error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  OutlineInputBorder _border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));

  Widget _input(
    String label,
    TextEditingController ctrl, {
    int maxLines = 1,
    int? maxLength,
    String? placeholder,
    bool digits = false,
    bool compactLabel = false,
    bool decimal = false,
    String? hint,
    TextAlign align = TextAlign.start,
  }) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: PaType.text(compactLabel ? 12 : 14, weight: FontWeight.w600, color: Pa.ink, height: 1.3),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: ctrl,
          maxLines: maxLines,
          maxLength: maxLength,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          onChanged: digits || decimal ? (_) => setState(() {}) : null,
          textAlign: align,
          keyboardType: digits ? TextInputType.number : decimal ? const TextInputType.numberWithOptions(decimal: true) : null,
          inputFormatters: digits ? wholeNumberOnly : decimal ? decimalNumberOnly : null,
          style: PaType.text(15, weight: FontWeight.w500, height: maxLines > 1 ? 1.5 : PaType.normalGeist),
          decoration: InputDecoration(
            counterText: '',
            hintText: placeholder,
            hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: maxLines > 1 ? 1.5 : PaType.normalGeist),
            filled: true,
            fillColor: const Color(0xFFFBFDFF),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
            border: _border(Pa.b100),
            enabledBorder: _border(Pa.b100),
            focusedBorder: _border(Pa.b600, 1.5),
          ),
        ),
        if (hint != null) ...[const SizedBox(height: 4), Text(hint, style: PaType.hint)],
      ]);

  @override
  Widget build(BuildContext context) {
    final totals = _totals;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.kind == 'stop')
        Text(
          '„${str(widget.reward?['title'])}” nu se va mai vinde după aprobare. Cele ${toInt(widget.reward?['cards_usable'])} carduri încă de folosit rămân valabile până se folosesc sau expiră.',
          style: PaType.text(14, color: const Color(0xFF475569), height: 1.5),
        )
      else ...[
        _input('Titlu', _title, maxLength: 160),
        const SizedBox(height: 14),
        _input('Descriere (opțional)', _description, maxLines: 3, maxLength: 2000),
        const SizedBox(height: 14),
        Text('Imagine (opțional)', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
        const SizedBox(height: 6),
        if (_picture.image.isNotEmpty) ...[
          RewardPicture(src: _picture.image, original: _picture.original, title: 'Imaginea ofertei'),
          const SizedBox(height: 8),
        ],
        Wrap(spacing: 8, runSpacing: 8, children: [
          SizedBox(height: 40, child: PaButton(_picture.uploading ? 'Se încarcă…' : _picture.image.isNotEmpty ? 'Altă poză' : 'Adaugă o poză',
              icon: _picture.image.isNotEmpty ? 'edit' : 'plus', kind: PaBtnKind.soft, onTap: _picture.uploading ? null : _picture.pick)),
          if (_picture.image.isNotEmpty && !_picture.uploading) ...[
            if (_picture.canReframe) SizedBox(height: 40, child: PaButton('Schimbă încadrarea', icon: 'crop', kind: PaBtnKind.soft, onTap: _picture.reframe)),
            SizedBox(height: 40, child: PaButton('Scoate', kind: PaBtnKind.soft, onTap: _picture.clear)),
          ],
        ]),
        const SizedBox(height: 14),
        PaSegmented(items: const ['Reducere în procente', 'Preț fix'], index: _fixed ? 1 : 0, onChanged: (i) => setState(() => _fixed = i == 1)),
        const SizedBox(height: 14),
        if (_fixed) ...[
          Text('Prețul pe fiecare nivel (lei)', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
          const SizedBox(height: 8),
          _input('Preț normal, fără reducere', _regular, maxLength: 9, placeholder: '35', decimal: true),
          const SizedBox(height: 10),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final l in _levels) ...[
              if (l > 1) const SizedBox(width: 6),
              Expanded(child: Semantics(label: 'Prețul la nivelul $l', child: _input('Nv $l', _prices[l]!, maxLength: 9, placeholder: '–', decimal: true, compactLabel: true, align: TextAlign.center,
                  hint: priceDiscount(_prices[l]!.text, _regular.text) != null ? '−${priceDiscount(_prices[l]!.text, _regular.text)}%'
                      : _levels.any((b) => b < l && _prices[b]!.text.isNotEmpty) ? 'la fel' : 'fără'))),
            ],
          ]),
          const SizedBox(height: 8),
          Text('De exemplu un combo: preț normal 35, nivelul 1 la 30, nivelul 3 la 27. Gol = nivelul păstrează prețul celui de dedesubt.', style: PaType.hint),
        ] else ...[
        Text('Cât adaugă fiecare nivel (%)', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
        const SizedBox(height: 8),
        Row(children: [
          for (var i = 0; i < _levels.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: Column(children: [
                Text('Nv ${_levels[i]}', style: PaType.text(12, weight: FontWeight.w600, color: Pa.ink)),
                const SizedBox(height: 4),
                Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFFFBFDFF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Pa.b100),
                  ),
                  child: Row(children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Text('+', style: PaType.text(13, color: const Color(0xFF94A3B8))),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _addCtrls[_levels[i]],
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        maxLength: 3,
                        maxLengthEnforcement: MaxLengthEnforcement.enforced,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        onChanged: (_) => setState(() {}),
                        style: PaType.text(15, weight: FontWeight.w500, height: 1.2),
                        decoration: InputDecoration(
                          counterText: '',
                          hintText: '0',
                          hintStyle: PaType.text(15, color: Pa.soft),
                          isDense: true,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 11, horizontal: 2),
                        ),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 4),
                Text(
                  totals[i] > 0 ? '= ${totals[i]}%' : 'fără',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: PaType.text(11, weight: totals[i] > 0 ? FontWeight.w600 : FontWeight.w400, color: totals[i] > 0 ? Pa.b800 : const Color(0xFF94A3B8)),
                ),
              ]),
            ),
          ],
        ]),
        const SizedBox(height: 8),
        Text(
          'Reducerile se adună: fiecare nivel adaugă procentul lui peste cele de dedesubt. 0 = nivelul păstrează reducerea celui de dedesubt.',
          style: PaType.hint,
        ),
        ],
        const SizedBox(height: 14),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: _input('Folosiri pe card', _uses, maxLength: 3, placeholder: 'Nelimitat', digits: true, compactLabel: true, hint: 'Gol = nelimitat')),
          const SizedBox(width: 8),
          Expanded(child: _input('Valabil (zile)', _validDays, maxLength: 3, placeholder: 'Nu expiră', digits: true, compactLabel: true, hint: _endsAt.isNotEmpty ? 'Gol = până la final' : 'Gol = nu expiră')),
          const SizedBox(width: 8),
          Expanded(child: _input('Pe zi / student', _daily, maxLength: 2, placeholder: 'Oricâte', digits: true, compactLabel: true, hint: 'Gol = oricâte')),
        ]),
        ExpandableSection(open: _openEnded, alignment: Alignment.topLeft, child: const Padding(padding: EdgeInsets.only(top: 14), child: PaNote(unlimitedNeedsEnd, tone: PaNoteTone.amber))),
        const SizedBox(height: 14),
        Text('Se vinde până pe (opțional)', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
        const SizedBox(height: 6),
        PaPressable(
          onTap: _pickEndDate,
          scale: 0.99,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFFBFDFF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Pa.b100),
            ),
            child: Row(children: [
              const PaIcon('calendar', size: 18, color: Pa.soft),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  _endsAt.isEmpty ? 'Până ceri oprirea' : _dayLong(_endsAt),
                  style: PaType.text(15, weight: FontWeight.w500, color: _endsAt.isEmpty ? Pa.soft : Pa.ink),
                ),
              ),
              if (_endsAt.isNotEmpty)
                PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, 
                  onTap: () => setState(() => _endsAt = ''),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: PaIcon('close', size: 16, color: Pa.soft),
                  ),
                )),
            ]),
          ),
        ),
      ],
      const SizedBox(height: 14),
      _input('Mesaj pentru echipa CVISOR (opțional)', _note, maxLines: 3, maxLength: 500),
      const SizedBox(height: 12),
      Text(
        'Prețul în credite îl stabilește echipa CVISOR.${widget.kind == 'change' ? ' Noile condiții se aplică doar cardurilor cumpărate după aprobare.' : ''}',
        style: PaType.hint,
      ),
      const SizedBox(height: 14),
      PaButton(
        _busy ? 'Se trimite…' : 'Trimite propunerea',
        block: true,
        busy: _busy,
        onTap: _busy || _picture.uploading ? null : _send,
      ),
    ]);
  }
}
