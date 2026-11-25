import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/exports/files.dart';
import '../../core/exports/pdf_document.dart';
import '../../core/exports/preview.dart';

import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import 'activity_chart.dart';
import 'admin_home.dart' show refreshSignals;
import 'admin_media.dart';
import 'ak_kit.dart';
import '../../core/ui/widgets.dart' show cssBorder;

// app/(admin)/admin/rewards (and RewardStats.tsx): rewards, partners and their statistics.

const _levels = [1, 2, 3, 4, 5];
const _thresholds = {2: 50, 3: 150, 4: 400, 5: 1000};
num _maxBalanceAt(int l) => _thresholds[l + 1] != null ? _thresholds[l + 1]! - 1 : double.infinity;
const _xpPerWeek = 12;
String _scanLink(String secret) => '${Env.siteBase}/partener#k=$secret';
String _toDateInput(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}')?.toLocal();
  return d == null ? '' : '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

List<({int level, String label, bool on})> _ladder(List<Map<String, dynamic>> levels) => [
      for (final l in _levels) () {
        final own = levels.where((t) => toInt(t['level']) == l).firstOrNull;
        if (own != null) return (level: l, label: '${own['percent']}%', on: true);
        return (level: l, label: levels.any((t) => toInt(t['level']) < l) ? '↑' : '–', on: false);
      }(),
    ];

class AdminRewardsScreen extends ConsumerStatefulWidget {
  const AdminRewardsScreen({super.key});
  @override
  ConsumerState<AdminRewardsScreen> createState() => _AdminRewardsScreenState();
}

class _AdminRewardsScreenState extends ConsumerState<AdminRewardsScreen> {
  String _tab = 'rewards', _error = '';
  List<Map<String, dynamic>> _partners = [];
  List<Map<String, dynamic>>? _rewards;

  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); _load(); }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = await Future.wait([api.get('/api/admin/rewards/partners'), api.get('/api/admin/rewards')]);
      if (mounted) setState(() { _partners = asList(r[0]); _rewards = asList(r[1]); });
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca recompensele.'));
    }
  }

  void _rewardSheet(Map<String, dynamic>? r) => showAkSheet(context, builder: (_) => _RewardSheet(reward: r, partners: _partners, onSaved: _load));
  void _partnerSheet(Map<String, dynamic>? p) => showAkSheet(context, builder: (_) => _PartnerSheet(partner: p, onSaved: (link) { if (link != null) _showLink(link.$1, link.$2); _load(); }));

  void _showLink(String partner, String link) => showAkSheet(context, builder: (ctx) => AkSheet(
        title: 'Linkul pentru $partner',
        footer: [
          AkButton('Gata', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
          AkButton('Copiază', icon: 'FileCopyLine', onTap: () async {
            try { await Clipboard.setData(ClipboardData(text: link)); toast('Link copiat.', success: true); } catch (_) { toast('Copiază linkul manual.', error: true); }
          }),
        ],
        children: [
          Text.rich(TextSpan(style: akSub, children: [
            const TextSpan(text: 'Partenerul îl deschide pe telefonul de la casă și scanează de acolo codurile studenților. '),
            TextSpan(text: 'Linkul apare doar acum', style: akSub.copyWith(fontWeight: FontWeight.w700)),
            const TextSpan(text: '; dacă se pierde, generezi altul.'),
          ])),
          AkCard(flat: true, pad: true, child: SelectableText(link, style: const TextStyle(fontFamily: PaType.mono, fontSize: 12, color: Pa.ink))),
        ],
      ));

  Future<void> _archive(Map<String, dynamic> r) async {
    try {
      await api.delete('/api/admin/rewards/${r['id']}');
      toast('Recompensa a fost arhivată.', success: true);
      _load();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut arhiva recompensa.'), error: true);
    }
  }

  Future<void> _rotate(Map<String, dynamic> p) async {
    try {
      final r = asMap(await api.post('/api/admin/rewards/partners/${p['id']}/scan-key', {}));
      _showLink(str(p['name']), _scanLink(str(r['scan_key'])));
      _load();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut genera linkul.'), error: true);
    }
  }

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
    } else if (_error.isNotEmpty) {
      content = AkLoadFailed(message: _error, onRetry: _load);
    } else if (rewards == null) {
      content = const AkSkeletons(count: 3, height: 140);
    } else if (_tab == 'rewards') {
      content = rewards.isEmpty
          ? AkEmpty(_partners.isEmpty ? 'Adaugă întâi un partener, apoi prima recompensă.' : 'Nicio recompensă încă.',
              action: _partners.isNotEmpty ? AkButton('Recompensă nouă', onTap: () => _rewardSheet(null)) : AkButton('Partener nou', onTap: () => _partnerSheet(null)))
          : Gap(gap: 12, children: [
              for (final r in rewards) Opacity(opacity: truthy(r['is_active']) ? 1 : .6, child: AkCard(pad: true, child: Gap(gap: 12, children: [
                Row(children: [
                  AkAvatar(name: str(r['partner_name']), url: str(r['image_url']), color: Pa.e700),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(r['title']), style: akLbl.copyWith(fontSize: 16)),
                    Text('${r['partner_name']} · ${toInt(r['xp_cost']) > 0 ? '${r['xp_cost']} credite' : 'gratuit'} · ${toInt(r['uses_per_card']) == 1 ? '1 folosire pe card' : '${r['uses_per_card']} folosiri pe card'}', style: akSub),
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
                        Text('Nv ${s.level}', style: PaType.text(11, weight: FontWeight.w600, color: s.on ? Pa.b800 : Pa.soft)),
                        Text(s.label, style: PaType.disp(17, height: 1.3, color: s.on ? Pa.b800 : Pa.soft, tracking: 0)),
                      ]),
                    )),
                  ],
                ]),
                Text('${r['cards_sold']} carduri · ${r['redemptions_count']} folosiri${r['daily_limit_per_student'] != null ? ' · limită ${r['daily_limit_per_student']} / zi de student' : ' · fără limită zilnică'}${r['ends_at'] != null ? ' · până pe ${roDate(r['ends_at'], 'dd.MM.y')}' : ''}', style: akHint),
                Row(children: [
                  AkButton('Editează', small: true, kind: AkBtnKind.soft, icon: 'EditLine', onTap: () => _rewardSheet(r)),
                  const SizedBox(width: 8),
                  AkButton('Arhivează', small: true, kind: AkBtnKind.ghost, icon: 'ArchiveLine', onTap: () => _confirm('Arhivezi recompensa?',
                      '„${r['title']}” nu se mai poate cumpăra. Cardurile existente rămân valabile, istoricul și rapoartele se păstrează. Arhivarea e definitivă.', 'Arhivează', () => _archive(r), danger: true)),
                ]),
              ]))),
            ]);
    } else {
      content = _partners.isEmpty
          ? AkEmpty('Niciun partener încă. Adaugă o cafenea, un magazin sau un organizator.', action: AkButton('Partener nou', onTap: () => _partnerSheet(null)))
          : Gap(gap: 12, children: [
              for (final p in _partners) Opacity(opacity: truthy(p['is_active']) ? 1 : .6, child: AkCard(pad: true, child: Gap(gap: 12, children: [
                Row(children: [
                  AkAvatar(name: str(p['name']), url: str(p['logo_url'])),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(p['name']), style: akLbl.copyWith(fontSize: 16)),
                    Text('${str(p['address']).isNotEmpty ? p['address'] : 'Fără adresă'} · ${truthy(p['is_active']) ? 'activ' : 'inactiv'}', style: akSub),
                    if (str(p['description']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(str(p['description']), style: akSub)),
                  ])),
                ]),
                AkNote(icon: 'LinkM', child: Text.rich(TextSpan(children: [
                  TextSpan(text: 'Linkul de scanare al partenerului.', style: PaType.text(13, weight: FontWeight.w700, color: Pa.b800, height: 1.45)),
                  TextSpan(text: ' Partenerul scanează cardurile studenților cu el, fără cont. Se arată o singură dată.${truthy(p['has_scanner']) ? '' : ' Nu are încă un link.'}'),
                ]))),
                Text('${p['rewards_count']} recompense · ${p['redemptions_count']} folosiri', style: akHint),
                Row(children: [
                  AkButton('Editează', small: true, kind: AkBtnKind.soft, icon: 'EditLine', onTap: () => _partnerSheet(p)),
                  const SizedBox(width: 8),
                  AkButton(truthy(p['has_scanner']) ? 'Link nou' : 'Creează link', small: true, kind: AkBtnKind.ghost, icon: truthy(p['has_scanner']) ? 'RefreshLine' : 'LinkM',
                      onTap: () => truthy(p['has_scanner'])
                          ? _confirm('Link nou de scanare?', 'Linkul vechi al „${p['name']}” nu va mai funcționa. Trimite-i partenerului linkul nou.', 'Generează', () => _rotate(p))
                          : _rotate(p)),
                ]),
              ]))),
            ]);
    }
    return AkPage(onRefresh: _load, children: [
      AkHead(title: 'Recompense', back: const AkBack(href: '/admin/platform', label: 'Înapoi la platformă'), trailing: AkButton('Adaugă', small: true, icon: 'AddLine', onTap: _addChoice)),
      AkSeg<String>(value: _tab, options: const [('rewards', 'Recompense'), ('partners', 'Parteneri'), ('stats', 'Statistici')], onChanged: (v) => setState(() => _tab = v)),
      content,
    ]);
  }
}

// ── RewardSheet ───────────────────────────────────────────────────────────────

class _RewardSheet extends StatefulWidget {
  const _RewardSheet({required this.reward, required this.partners, required this.onSaved});
  final Map<String, dynamic>? reward;
  final List<Map<String, dynamic>> partners;
  final VoidCallback onSaved;
  @override
  State<_RewardSheet> createState() => _RewardSheetState();
}

class _RewardSheetState extends State<_RewardSheet> {
  Map<String, dynamic>? get r => widget.reward;
  late String _partner = r != null ? str(r!['partner_id']) : widget.partners.isNotEmpty ? str(widget.partners.first['id']) : '';
  late final _title = TextEditingController(text: str(r?['title']));
  late final _desc = TextEditingController(text: str(r?['description']));
  late String _image = str(r?['image_url']);
  late String _starts = _toDateInput(r?['starts_at']), _ends = _toDateInput(r?['ends_at']);
  late final _daily = TextEditingController(text: r != null ? (r!['daily_limit_per_student'] == null ? '' : '${r!['daily_limit_per_student']}') : '1');
  late final _cost = TextEditingController(text: r != null ? '${r!['xp_cost']}' : '');
  late final _uses = TextEditingController(text: r != null ? '${r!['uses_per_card']}' : '1');
  late final _valid = TextEditingController(text: r != null ? (r!['card_valid_days'] == null ? '' : '${r!['card_valid_days']}') : '30');
  late bool _active = r == null ? true : truthy(r!['is_active']);
  late final Map<int, ({bool on, TextEditingController add})> _tiers = () {
    final sorted = [...asList(r?['levels'])]..sort((a, b) => toInt(a['level']).compareTo(toInt(b['level'])));
    return {
      for (final l in _levels) l: () {
        final i = sorted.indexWhere((t) => toInt(t['level']) == l);
        if (i == -1) return (on: false, add: TextEditingController());
        final below = i > 0 ? toInt(sorted[i - 1]['percent']) : 0;
        return (on: true, add: TextEditingController(text: '${toInt(sorted[i]['percent']) - below}'));
      }(),
    };
  }();
  bool _uploading = false, _busy = false;

  List<({int level, bool on, int total})> get _totals {
    var running = 0;
    return [for (final l in _levels) () { if (_tiers[l]!.on) running += int.tryParse(_tiers[l]!.add.text) ?? 0; return (level: l, on: _tiers[l]!.on, total: running); }()];
  }

  Future<void> _pick() async {
    final f = await pickFile(images: true);
    if (f == null) return;
    setState(() => _uploading = true);
    try {
      final url = await uploadImage(f, 'reward');
      if (mounted) setState(() => _image = url);
    } catch (_) {
      toast('Nu am putut încărca imaginea.', error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _save() async {
    final totals = _totals;
    final levels = [for (final t in totals) if (t.on) {'level': t.level, 'percent': t.total}];
    final cost = int.tryParse(_cost.text);
    if (_partner.isEmpty) return toast('Alege partenerul.', error: true);
    if (_title.text.trim().length < 2) return toast('Scrie un titlu.', error: true);
    if (levels.isEmpty) return toast('Alege cel puțin un nivel.', error: true);
    if (_levels.any((l) => _tiers[l]!.on && (int.tryParse(_tiers[l]!.add.text) ?? 0) < 1)) return toast('Fiecare nivel bifat adaugă cel puțin 1%.', error: true);
    if (toInt(levels.last['percent']) > 100) return toast('Totalul nu poate trece de 100%.', error: true);
    if (cost == null || cost < 0 || cost > 5000) return toast('Costul în credite trebuie să fie între 0 și 5000.', error: true);
    setState(() => _busy = true);
    try {
      final body = {
        'partner_id': int.parse(_partner), 'title': _title.text.trim(), 'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(), 'image_url': _image.isEmpty ? null : _image,
        'starts_at': _starts.isEmpty ? null : DateTime.parse('${_starts}T00:00:00').toUtc().toIso8601String(),
        'ends_at': _ends.isEmpty ? null : DateTime.parse('${_ends}T23:59:59.999').toUtc().toIso8601String(),
        'daily_limit_per_student': _daily.text.isEmpty ? null : int.tryParse(_daily.text), 'xp_cost': cost, 'uses_per_card': int.tryParse(_uses.text) ?? 1,
        'card_valid_days': _valid.text.isEmpty ? null : int.tryParse(_valid.text), 'is_active': _active, 'levels': levels,
      };
      if (r != null) {
        await api.put('/api/admin/rewards/${r!['id']}', body);
      } else {
        await api.post('/api/admin/rewards', body);
      }
      toast(r != null ? 'Recompensa a fost actualizată.' : 'Recompensa a fost creată.', success: true);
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
    final lowest = _levels.where((l) => _tiers[l]!.on).firstOrNull;
    final cost = num.tryParse(_cost.text);
    final costHint = _cost.text.isEmpty || cost == null
        ? 'Orientativ: 10–25 de credite pentru o reducere mică, 30–60 pentru una medie, 80–150 pentru bilete. Un student activ strânge cam $_xpPerWeek credite pe săptămână.'
        : cost == 0 ? 'Card gratuit: studenții îl iau fără credite.'
        : '≈ ${cost / _xpPerWeek < 1 ? 'sub o săptămână' : '${(cost / _xpPerWeek).round()} săptămâni'} de activitate pentru un student activ.';
    Widget num3(String label, TextEditingController c, String? hint) => Expanded(child: AkField(label: label, child: AkInput(controller: c, keyboard: TextInputType.number, hint: hint, onChanged: (_) => setState(() {}))));
    return AkSheet(
      title: r != null ? 'Editează recompensa' : 'Recompensă nouă',
      footer: [AkButton(_busy ? 'Se salvează…' : 'Salvează', enabled: !_busy && !_uploading, onTap: _save)],
      children: [
        if (r != null) const AkNote(text: 'După prima cumpărare, beneficiul, partenerul, nivelurile și limita zilnică sunt protejate, ca istoricul să rămână corect. Prețul și folosirile se aplică doar cardurilor cumpărate de acum.'),
        AkField(label: 'Partener', child: AkSelect(title: 'Partener', value: _partner, onChanged: (v) => setState(() => _partner = v),
            options: [for (final p in widget.partners) (str(p['id']), truthy(p['is_active']) ? str(p['name']) : '${p['name']} (inactiv)', false)])),
        AkField(label: 'Titlu', child: AkInput(controller: _title, maxLength: 160, hint: 'Cafea cu reducere')),
        AkField(label: 'Descriere (opțional)', child: AkInput(controller: _desc, lines: 3, minHeight: 80, maxLength: 2000, hint: 'Ce include, unde se aplică, excepții')),
        AkField(label: 'Imagine (opțional)', child: Row(children: [
          AkAvatar(name: '', url: _image, size: 56, radius: 16, color: Pa.b50, child: const AkIcon('ImageAddLine', size: 22, color: Pa.b700)),
          const SizedBox(width: 10),
          AkButton(_uploading ? 'Se încarcă…' : _image.isNotEmpty ? 'Schimbă' : 'Alege', small: true, kind: AkBtnKind.soft, enabled: !_uploading, onTap: _pick),
          if (_image.isNotEmpty) ...[const SizedBox(width: 10), AkButton('Scoate', small: true, kind: AkBtnKind.ghost, onTap: () => setState(() => _image = ''))],
        ])),
        Gap(gap: 8, children: [
          Text('Reducere pe nivel', style: akLbl),
          Text('Reducerile se adună: fiecare nivel bifat adaugă procentul lui peste cele de dedesubt. Sub cel mai mic nivel bifat, recompensa e blocată.', style: akHint),
          AkGrid(gap: 8, children: [
            for (var i = 0; i < _levels.length; i++) () {
              final l = _levels[i];
              final t = _tiers[l]!;
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: t.on ? Pa.b600 : Pa.line, width: cssBorder(context, 1.5))),
                child: Gap(gap: 6, children: [
                  AkCheckbox(value: t.on, label: 'Nivel $l', onChanged: (v) => setState(() => _tiers[l] = (on: v, add: t.add))),
                  Row(children: [
                    Text('+', style: akSub), const SizedBox(width: 6),
                    Expanded(child: AkInput(controller: t.add, compact: true, enabled: t.on, keyboard: TextInputType.number, semanticLabel: 'Procent adăugat la nivelul $l', onChanged: (_) => setState(() {}))),
                    const SizedBox(width: 6), Text('%', style: akSub),
                  ]),
                  Text(totals[i].total > 0 ? 'Total: ${totals[i].total}%' : 'Blocată', style: akHint),
                ]),
              );
            }(),
          ]),
        ]),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [num3('Cost (credite)', _cost, '25'), const SizedBox(width: 10), num3('Folosiri pe card', _uses, null), const SizedBox(width: 10), num3('Valabil (zile)', _valid, 'Până la final')]),
        Text(costHint, style: akHint),
        if (lowest != null && cost != null && cost > _maxBalanceAt(lowest))
          AkAlert('Un student de nivel $lowest nu poate avea peste ${_maxBalanceAt(lowest)} credite (la ${_maxBalanceAt(lowest) + 1} trece la nivelul următor). Scade costul sau scoate nivelul $lowest.', amber: true),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: AkField(label: 'Se vinde de la', child: AkDateField(title: 'Se vinde de la', value: _starts, onChanged: (v) => setState(() => _starts = v)))),
          const SizedBox(width: 10),
          Expanded(child: AkField(label: 'Până la', child: AkDateField(title: 'Până la', value: _ends, onChanged: (v) => setState(() => _ends = v)))),
          const SizedBox(width: 10),
          num3('Folosiri / zi', _daily, 'Fără limită'),
        ]),
        AkCheck(title: 'La vânzare', hint: 'Vizibilă pentru studenți', value: _active, onChanged: (v) => setState(() => _active = v)),
      ],
    );
  }
}

// ── PartnerSheet ──────────────────────────────────────────────────────────────

class _PartnerSheet extends StatefulWidget {
  const _PartnerSheet({required this.partner, required this.onSaved});
  final Map<String, dynamic>? partner;
  final void Function((String, String)? link) onSaved;
  @override
  State<_PartnerSheet> createState() => _PartnerSheetState();
}

class _PartnerSheetState extends State<_PartnerSheet> {
  Map<String, dynamic>? get p => widget.partner;
  late final _name = TextEditingController(text: str(p?['name']));
  late final _address = TextEditingController(text: str(p?['address']));
  late final _desc = TextEditingController(text: str(p?['description']));
  late String _logo = str(p?['logo_url']);
  late bool _active = p == null ? true : truthy(p!['is_active']);
  bool _uploading = false, _busy = false;

  Future<void> _pick() async {
    final f = await pickFile(images: true);
    if (f == null) return;
    setState(() => _uploading = true);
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
    setState(() => _busy = true);
    try {
      final body = {'name': _name.text.trim(), 'address': _address.text.trim().isEmpty ? null : _address.text.trim(), 'description': _desc.text.trim().isEmpty ? null : _desc.text.trim(),
        'logo_url': _logo.isEmpty ? null : _logo, 'is_active': _active};
      if (p != null) {
        await api.put('/api/admin/rewards/partners/${p!['id']}', body);
        toast('Partenerul a fost actualizat.', success: true);
        if (mounted) Navigator.of(context).pop();
        widget.onSaved(null);
      } else {
        final c = asMap(await api.post('/api/admin/rewards/partners', body));
        if (mounted) Navigator.of(context).pop();
        widget.onSaved((str(c['name']), _scanLink(str(c['scan_key']))));
      }
    } catch (e) {
      toast(errMsg(e, 'Nu am putut salva partenerul.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: p != null ? 'Editează partenerul' : 'Partener nou',
        footer: [AkButton(_busy ? 'Se salvează…' : 'Salvează', enabled: !_busy && !_uploading, onTap: _save)],
        children: [
          AkField(label: 'Nume', child: AkInput(controller: _name, maxLength: 120, hint: 'Cafeneaua din Copou')),
          AkField(label: 'Adresă (opțional)', child: AkInput(controller: _address, maxLength: 255, hint: 'Strada, număr, oraș')),
          AkField(label: 'Descriere (opțional)', hint: '${_desc.text.length}/500 · o văd studenții la recompensele partenerului',
              child: AkInput(controller: _desc, lines: 3, minHeight: 90, maxLength: 500, hint: 'Ce este locul și ce primesc studenții', onChanged: (_) => setState(() {}))),
          AkField(label: 'Logo (opțional)', child: Row(children: [
            AkAvatar(name: '', url: _logo, size: 56, radius: 16, color: Pa.b50, child: const AkIcon('ImageAddLine', size: 22, color: Pa.b700)),
            const SizedBox(width: 10),
            AkButton(_uploading ? 'Se încarcă…' : _logo.isNotEmpty ? 'Schimbă' : 'Alege', small: true, kind: AkBtnKind.soft, enabled: !_uploading, onTap: _pick),
            if (_logo.isNotEmpty) ...[const SizedBox(width: 10), AkButton('Scoate', small: true, kind: AkBtnKind.ghost, onTap: () => setState(() => _logo = ''))],
          ])),
          if (p != null) AkCheck(title: 'Activ', hint: 'Se poate dezactiva după ce toate cardurile au fost folosite sau au expirat; oprește întâi vânzarea recompenselor.', value: _active, onChanged: (v) => setState(() => _active = v)),
          if (p == null) Text('După salvare primești linkul de scanare pentru casa partenerului.', style: akHint),
        ],
      );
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
            AkChips(children: [for (final p in _presets) AkChip(p.$2, selected: _preset == p.$1, onTap: () => upd(() { _preset = p.$1; _r = _range(p.$1); }))]),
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
      else AnimatedOpacity(opacity: _loading ? .6 : 1, duration: const Duration(milliseconds: 200), child: Gap(children: [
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
          GestureDetector(onTap: () => setState(() => _table = !_table), child: Text('Vezi ca tabel', style: akLbl.copyWith(color: Pa.b700))),
          if (_table) ConstrainedBox(constraints: const BoxConstraints(maxHeight: 280), child: AkCard(flat: true, child: SingleChildScrollView(child: Column(children: [
            for (var i = 0; i < buckets.length; i++) ...[
              if (i > 0) const AkSep(),
              AkRow(minHeight: 44, title: buckets[i].label, trailing: Text('${n(buckets[i].redemptions)} folosiri · ${n(buckets[i].cards)} carduri', style: akSub)),
            ],
          ])))),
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
