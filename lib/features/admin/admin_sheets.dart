import '../../core/external_links.dart';
export '../../core/external_links.dart';
import '../common/opportunity_banner.dart';
export '../common/opportunity_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:share_plus/share_plus.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../student/event_card.dart' show opportunityTypeLabel;
import 'activity_chart.dart';
import 'ak_kit.dart';
import '../../core/ui/motion.dart';
// The sheets the admin screens share: features/admin/opportunities/components (preview, statistics),
// users/components (warning, deleting, new accounts) and the participants dialog.

/// opportunity.ts getIsExpired: archived or expired, or the deadline's day is over.
bool isExpiredOpp(Map<String, dynamic> o) {
  if (o['status'] == 'archived' || o['status'] == 'expired') return true;
  final raw = str(o['deadline']);
  if (raw.isEmpty) return false;
  final day = raw.contains('T') ? raw.split('T').first : raw;
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(day.trim());
  DateTime? end;
  if (m != null) {
    end = DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!), 23, 59, 59, 999);
  } else {
    final d = DateTime.tryParse(raw)?.toLocal();
    if (d != null) end = DateTime(d.year, d.month, d.day, 23, 59, 59, 999);
  }
  return end != null && end.isBefore(DateTime.now());
}

/// shareOpportunity: the system share sheet with the student page's address.
Future<void> shareOpportunity(Map<String, dynamic> opp) async {
  final url = '${Env.siteBase}/app/opportunities/${opp['id']}';
  try {
    await SharePlus.instance.share(ShareParams(title: str(opp['title']), uri: Uri.parse(url)));
  } catch (_) {
    toast('Linkul nu a putut fi distribuit. Încearcă din nou.', error: true);
  }
}

String _dayLong(Object? v) => roDate(v, 'd MMMM y');

// ── OpportunityPreviewSheet ───────────────────────────────────────────────────

/// An opportunity at a glance: banner, who and when, a few lines of description and the numbers, the
/// button to its page, then statistics, participants, edit (what CVISOR published) and share.
Future<void> showOpportunityPreview(BuildContext context, Map<String, dynamic> opp,
        {void Function(Map<String, dynamic>)? onEdit, void Function(Map<String, dynamic>)? onStats, void Function(Map<String, dynamic>)? onParticipants}) =>
    showAkSheet(context, builder: (_) => _PreviewSheet(opp: opp, onEdit: onEdit, onStats: onStats, onParticipants: onParticipants));

class _PreviewSheet extends ConsumerWidget {
  const _PreviewSheet({required this.opp, this.onEdit, this.onStats, this.onParticipants});
  final Map<String, dynamic> opp;
  final void Function(Map<String, dynamic>)? onEdit, onStats, onParticipants;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final isOfficial = opp['user_role'] == 'admin' || opp['is_admin_opportunity'] == true;
    final orgName = [opp['orgName'], opp['org_name'], opp['organization_name']].map((e) => str(e)).firstWhere((e) => e.isNotEmpty, orElse: () => isOfficial ? 'CVISOR' : 'Organizație');
    final banner = str(opp['banner_image']).trim();
    final spots = opp['available_spots'] != null ? ' din ${opp['available_spots']}' : '';
    final expired = isExpiredOpp(opp);
    final hasPage = opp['status'] != 'archived';
    final facts = [
      if (str(opp['location']).isNotEmpty) str(opp['location']),
      if (str(opp['deadline']).isNotEmpty) '${expired ? 'Încheiat' : 'Până'} ${_dayLong(opp['deadline'])}',
    ].join(' · ');
    final nav = Navigator.of(context);
    void closeThen(void Function(Map<String, dynamic>) f) { nav.pop(); f(opp); }

    return AkSheet(title: 'Previzualizare', children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: ColoredBox(color: Pa.b50, child: banner.isNotEmpty
            ? Image.network(mediaUrl(banner), height: 190, width: double.infinity, fit: BoxFit.cover, errorBuilder: (_, _, _) => CategoryBanner(type: str(opp['type'])))
            : CategoryBanner(type: str(opp['type']))),
      ),
      Gap(gap: 6, children: [
        Text('${opportunityTypeLabel(d, str(opp['type']))} · $orgName', style: akKicker),
        Text(str(opp['title']), style: akH(24, height: 1.1)),
        if (facts.isNotEmpty) Text(facts, style: akHint),
      ]),
      AkGrid(children: [
        AkStat('${toInt(opp['participant_count'])}', 'înscriși$spots', color: Pa.b700),
        AkStat('${toInt(opp['view_count'])}', 'vizualizări'),
      ]),
      if (str(opp['description']).isNotEmpty)
        Text(str(opp['description']), maxLines: 3, overflow: TextOverflow.ellipsis, style: PaType.text(15, color: Pa.muted, height: 1.5)),
      if (hasPage)
        AkButton('Deschide pagina evenimentului', block: true, trailingIcon: 'ArrowRightLine', onTap: () {
          nav.pop();
          context.push('/admin/opportunities/${opp['id']}');
        }),
      if (opp['type'] == 'anunt' && str(opp['cta_url']).isNotEmpty)
        AkButton('Deschide linkul anunțului', kind: AkBtnKind.soft, block: true, trailingIcon: 'ExternalLinkLine', onTap: () => openExternal(str(opp['cta_url']))),
      AkChips(center: true, children: [
        if (onStats != null) AkButton('Statistici', small: true, kind: AkBtnKind.soft, icon: 'LineChartLine', onTap: () => closeThen(onStats!)),
        if (onParticipants != null && opp['type'] != 'anunt') AkButton('Participanți', small: true, kind: AkBtnKind.soft, icon: 'TeamLine', onTap: () => closeThen(onParticipants!)),
        if (onEdit != null && isOfficial) AkButton('Editează', small: true, kind: AkBtnKind.soft, icon: 'EditLine', onTap: () => closeThen(onEdit!)),
        AkButton('Distribuie', small: true, kind: AkBtnKind.ghost, icon: 'ShareLine', onTap: () => shareOpportunity(opp)),
      ]),
    ]);
  }
}

/// GET /api/admin/users/opportunities/:id, then the preview; a toast when it cannot be read.
Future<void> openPreviewById(BuildContext context, Object id, {String failed = 'Nu am putut încărca previzualizarea.'}) async {
  try {
    final opp = asMap(await api.get('/api/admin/users/opportunities/$id'));
    if (context.mounted) await showOpportunityPreview(context, opp);
  } catch (e) {
    toast(errMsg(e, failed), error: true);
  }
}

// ── OpportunityStatsSheet ─────────────────────────────────────────────────────

/// The funnel the organization sees: views, shares, sign-ups (link clicks for an announcement), by day.
Future<void> showOpportunityStats(BuildContext context, {required Object oppId, required String title, VoidCallback? onEdit}) =>
    showAkSheet(context, builder: (_) => _StatsSheet(oppId: oppId, title: title, onEdit: onEdit));

class _StatsSheet extends StatefulWidget {
  const _StatsSheet({required this.oppId, required this.title, this.onEdit});
  final Object oppId;
  final String title;
  final VoidCallback? onEdit;
  @override
  State<_StatsSheet> createState() => _StatsSheetState();
}

class _StatsSheetState extends State<_StatsSheet> {
  Map<String, dynamic>? _data;
  String _error = '';

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = asMap(await api.get('/api/admin/opportunities/${widget.oppId}/reach'));
      if (mounted) setState(() => _data = r);
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca statisticile.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final opp = asMap(data?['opportunity']);
    final m = data?['metrics'] is Map ? asMap(data!['metrics']) : null;
    final isAnn = opp['type'] == 'anunt';
    final views = m == null ? 0 : (m['totalViews'] ?? asMap(m['views'])['total'] ?? 0);
    final timeline = asList(data?['dailyTimeline']);
    final apps = asMap(m?['applications']);
    Widget row(String label, String value) => AkRow(body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: PaType.text(13, color: Pa.muted)),
          Text(value, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink)),
        ]));
    final nav = Navigator.of(context);
    return AkSheet(
      title: 'Statistici',
      actions: [AkIconButton('RefreshLine', label: 'Reîmprospătează', onTap: _load)],
      footer: widget.onEdit == null ? null : [AkButton('Editează', onTap: () { nav.pop(); widget.onEdit!(); })],
      children: [
        Transform.translate(offset: const Offset(0, -6), child: Text('${str(opp['title']).isNotEmpty ? str(opp['title']) : widget.title}${str(opp['org_name']).isNotEmpty ? ' · ${opp['org_name']}' : ''}', style: akSub)),
        if (_error.isNotEmpty) AkLoadFailed(message: _error, onRetry: _load)
        else if (data == null || m == null) const AkSkeletons(count: 2, height: 110)
        else ...[
          AkGrid(columns: 3, children: [
            _StatBox(value: '$views', label: 'vizualizări', color: Pa.b700, hint: '${asMap(m['views'])['organic'] ?? views} direct · ${asMap(m['views'])['notification'] ?? 0} din notificări'),
            _StatBox(value: '${m['shares'] ?? 0}', label: 'distribuiri'),
            _StatBox(
              value: '${isAnn ? (m['ctaClicks'] ?? 0) : (apps['total'] ?? m['applied'] ?? 0)}',
              label: isAnn ? 'accesări link' : 'înscrieri', color: Pa.e700,
              hint: isAnn ? '${m['conversionRate'] ?? '0.0'}% din vizualizări' : '${apps['accepted'] ?? 0} acceptați · ${apps['pending'] ?? 0} în așteptare',
            ),
          ]),
          if (timeline.isNotEmpty)
            AkCard(flat: true, pad: true, child: Gap(gap: 10, children: [
              Text('Pe zile', style: akLbl),
              ActivityChart(
                labels: [for (final t in timeline) roDate(t['day'], 'd MMM')],
                series: [
                  (label: 'Vizualizări', values: [for (final t in timeline) toInt(t['views'])], b: false),
                  (label: isAnn ? 'Accesări' : 'Înscrieri', values: [for (final t in timeline) toInt(isAnn ? t['clicks'] : t['applications'])], b: true),
                ],
              ),
              AkLegend(items: [('Vizualizări', Pa.b600), (isAnn ? 'Accesări link' : 'Înscrieri', Pa.e500)]),
            ])),
          AkList(flat: true, children: [
            row('Publicat', opp['created_at'] == null ? '—' : _dayLong(opp['created_at'])),
            row('Termen', str(opp['deadline']).isNotEmpty ? _dayLong(opp['deadline']) : 'Fără termen'),
            if (str(opp['location']).isNotEmpty) row('Locație', str(opp['location'])),
            if (str(opp['cta_url']).isNotEmpty)
              AkRow(
                onTap: () => openExternal(str(opp['cta_url'])),
                body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Link extern', style: PaType.text(13, color: Pa.muted)),
                  Text(str(opp['cta_url']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink)),
                ]),
                trailing: const AkIcon('ArrowRightUpLine', size: 22, color: Pa.soft),
              ),
          ]),
        ],
      ],
    );
  }
}

/// `.ak-card.ak-stat` without the shadow, a b100 line around it, with an optional `.hint` line.
class _StatBox extends StatelessWidget {
  const _StatBox({required this.value, required this.label, this.color = Pa.ink, this.hint});
  final String value, label;
  final Color color;
  final String? hint;
  @override
  Widget build(BuildContext context) => AkCard(
        flat: true, padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AnimatedNumberText(value, style: PaType.disp(28, height: 1, color: color, tracking: 0)),
          const SizedBox(height: 4),
          Text(label, style: PaType.text(12, color: Pa.muted)),
          if (hint != null) ...[const SizedBox(height: 4), Text(hint!, style: akHint)],
        ]),
      );
}

// ── UserActionSheets ──────────────────────────────────────────────────────────

const _otherReason = 'Alt motiv (specifică în descriere)';
const _deleteReasons = [
  'Încălcarea Termenilor și Condițiilor platformei CVISOR',
  'Profil fals / date de identitate nevalide sau frauduloase',
  'SPAM / Comportament abuziv sau conținut neconform',
  'Solicitare directă de ștergere cont din partea utilizatorului (GDPR)',
  'Inactivitate prelungită sau cont duplicat',
  _otherReason,
];

/// An official warning: the user gets it in the app and by email, with the reason written here.
Future<void> showWarnSheet(BuildContext context, {required Object id, required String name, VoidCallback? onSent}) =>
    showAkSheet(context, builder: (_) => _WarnSheet(id: id, name: name, onSent: onSent));

class _WarnSheet extends StatefulWidget {
  const _WarnSheet({required this.id, required this.name, this.onSent});
  final Object id;
  final String name;
  final VoidCallback? onSent;
  @override
  State<_WarnSheet> createState() => _WarnSheetState();
}

class _WarnSheetState extends State<_WarnSheet> {
  final _reason = TextEditingController();
  bool _busy = false;
  @override
  void dispose() { _reason.dispose(); super.dispose(); }

  Future<void> _send() async {
    if (_reason.text.trim().length < 5) { toast('Scrie motivul, în cel puțin 5 caractere.', error: true); return; }
    setState(() => _busy = true);
    try {
      await api.post('/api/admin/users/${widget.id}/warn', {'reason': _reason.text.trim()});
      toast('Avertismentul a fost trimis.', success: true);
      widget.onSent?.call();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut trimite avertismentul.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: 'Avertisment oficial',
        footer: [
          AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(context).pop()),
          AkButton(_busy ? 'Se trimite…' : 'Trimite', enabled: !_busy, onTap: _send),
        ],
        children: [
          Text('${widget.name} îl primește în aplicație și pe email. Spune clar ce regulă a încălcat.', style: akSub),
          AkField(label: 'Motivul', child: AkInput(controller: _reason, lines: 4, maxLength: 1000, hint: 'Ex.: linkul de bilete duce la alt site decât cel anunțat.')),
        ],
      );
}

/// Credits as a gift: the student sees the reason in the notification and the credits in their history.
Future<void> showGiftCreditsSheet(BuildContext context, {required Object id, required String name, VoidCallback? onGiven}) =>
    showAkSheet(context, builder: (_) => _GiftSheet(id: id, name: name, onGiven: onGiven));

class _GiftSheet extends StatefulWidget {
  const _GiftSheet({required this.id, required this.name, this.onGiven});
  final Object id;
  final String name;
  final VoidCallback? onGiven;
  @override
  State<_GiftSheet> createState() => _GiftSheetState();
}

class _GiftSheetState extends State<_GiftSheet> {
  final _amount = TextEditingController(text: '25'), _reason = TextEditingController();
  // One key per open sheet: a retry after a timeout is the same gift, never a second one.
  final _key = 'gift-${DateTime.now().microsecondsSinceEpoch}-${identityHashCode(Object())}';
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    // The button repeats the amount as it is typed (UserActionSheets.tsx:156).
    _amount.addListener(_onAmount);
  }
  void _onAmount() { if (mounted) setState(() {}); }
  @override
  void dispose() { _amount.removeListener(_onAmount); _amount.dispose(); _reason.dispose(); super.dispose(); }

  Future<void> _give() async {
    final n = int.tryParse(_amount.text.trim());
    if (n == null || n < 1 || n > 1000) { toast('Alege între 1 și 1000 de credite.', error: true); return; }
    if (_reason.text.trim().length < 3) { toast('Scrie motivul, în cel puțin 3 caractere.', error: true); return; }
    setState(() => _busy = true);
    try {
      await api.post('/api/admin/users/${widget.id}/credits', {'amount': n, 'reason': _reason.text.trim(), 'idempotency_key': _key});
      toast('${widget.name} a primit $n credite.', success: true);
      widget.onGiven?.call();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut da creditele.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: 'Credite cadou',
        footer: [
          AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(context).pop()),
          AkButton(_busy ? 'Se trimite…' : 'Dă ${_amount.text.isEmpty ? '0' : _amount.text} credite', enabled: !_busy, onTap: _give),
        ],
        children: [
          Text('${widget.name} le primește imediat, cu motivul de mai jos în notificare. Nu contează în clasamentul sezonului.', style: akSub),
          AkSlidingChips<int>(
            value: int.tryParse(_amount.text.trim()),
            options: const [(10, '10'), (25, '25'), (50, '50'), (100, '100')],
            onChanged: (v) => setState(() => _amount.text = '$v'),
          ),
          AkField(label: 'Credite', child: AkInput(controller: _amount, keyboard: TextInputType.number, onChanged: (_) => setState(() {}))),
          AkField(label: 'Motivul', child: AkInput(controller: _reason, lines: 3, maxLength: 200, hint: 'De ce primește creditele')),
        ],
      );
}

/// Deleting an account: irreversible, the user gets an email with the reason.
Future<void> showDeleteUserSheet(BuildContext context, {required Object id, required String name, required String email, required String roleLabel, required VoidCallback onDeleted}) =>
    showAkSheet(context, builder: (_) => _DeleteUserSheet(id: id, name: name, email: email, roleLabel: roleLabel, onDeleted: onDeleted));

class _DeleteUserSheet extends StatefulWidget {
  const _DeleteUserSheet({required this.id, required this.name, required this.email, required this.roleLabel, required this.onDeleted});
  final Object id;
  final String name, email, roleLabel;
  final VoidCallback onDeleted;
  @override
  State<_DeleteUserSheet> createState() => _DeleteUserSheetState();
}

class _DeleteUserSheetState extends State<_DeleteUserSheet> {
  String _reason = _deleteReasons.first;
  final _notes = TextEditingController();
  bool _busy = false;
  @override
  void dispose() { _notes.dispose(); super.dispose(); }

  Future<void> _remove() async {
    if (_reason == _otherReason && _notes.text.trim().length < 5) { toast('Descrie motivul, în cel puțin 5 caractere.', error: true); return; }
    setState(() => _busy = true);
    try {
      await api.delete('/api/admin/users/${widget.id}', {'reason': _reason, 'customNotes': _notes.text.trim()});
      toast('Contul a fost șters, iar utilizatorul a primit emailul.', success: true);
      if (mounted) Navigator.of(context).pop();
      widget.onDeleted();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut șterge contul.'), error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: 'Șterge contul',
        footer: [
          AkButton('Renunță', kind: AkBtnKind.ghost, enabled: !_busy, onTap: () => Navigator.of(context).pop()),
          AkButton(_busy ? 'Se șterge…' : 'Șterge definitiv', kind: AkBtnKind.danger, enabled: !_busy, onTap: _remove),
        ],
        children: [
          AkCard(pad: true, flat: true, color: Pa.dangerBg, border: const Border(), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.name, style: akLbl),
            Text('${widget.email} · ${widget.roleLabel}', style: akSub),
          ])),
          Text('Contul și datele lui se șterg definitiv. Utilizatorul primește un email cu motivul de mai jos.', style: akSub),
          AkField(label: 'Motivul', child: AkSelect(title: 'Motivul', value: _reason, options: [for (final r in _deleteReasons) (r, r, false)], onChanged: (v) => setState(() => _reason = v))),
          AkField(label: 'Detalii pentru email ${_reason == _otherReason ? '' : '(opțional)'}', child: AkInput(controller: _notes, lines: 4, maxLength: 1000)),
        ],
      );
}

// ── CreateAccountSheets ───────────────────────────────────────────────────────

const _orgTypes = [
  ('student_association', 'Asociație studențească'),
  ('ngo', 'ONG'),
  ('company', 'Companie'),
  ('public_institution', 'Instituție publică'),
  ('other', 'Altele'),
];

const _welcome = 'Primește un email de bun venit și își setează singur parola din „Ai uitat parola?”. Nu trimitem parole pe email.';

Future<void> showCreateOrganizationSheet(BuildContext context, {VoidCallback? onCreated}) => showAkSheet(context, builder: (_) => _CreateOrgSheet(onCreated: onCreated));

class _CreateOrgSheet extends StatefulWidget {
  const _CreateOrgSheet({this.onCreated});
  final VoidCallback? onCreated;
  @override
  State<_CreateOrgSheet> createState() => _CreateOrgSheetState();
}

class _CreateOrgSheetState extends State<_CreateOrgSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  String _type = 'student_association';
  bool _verified = true, _busy = false;
  @override
  void dispose() { _name.dispose(); _email.dispose(); super.dispose(); }

  Future<void> _create() async {
    if (_name.text.trim().length < 2 || !_email.text.contains('@')) { toast('Completează numele și un email valid.', error: true); return; }
    setState(() => _busy = true);
    try {
      await api.post('/api/admin/users/organization', {'fullName': _name.text.trim(), 'email': _email.text.trim(), 'orgType': _type, 'verified': _verified});
      toast('Contul organizației a fost creat.', success: true);
      widget.onCreated?.call();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut crea contul.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AkSheet(
        title: 'Cont de organizație',
        footer: [AkButton(_busy ? 'Se creează…' : 'Creează contul', enabled: !_busy, onTap: _create)],
        children: [
          Text(_welcome, style: akSub),
          AkField(label: 'Numele organizației', child: AkInput(controller: _name, maxLength: 200, hint: 'Liga Studenților Iași')),
          AkField(label: 'Email de autentificare', child: AkInput(controller: _email, keyboard: TextInputType.emailAddress, hint: 'contact@liga.ro', capitalize: TextCapitalization.none)),
          AkField(label: 'Tip', child: AkSelect(title: 'Tip', value: _type, options: [for (final t in _orgTypes) (t.$1, t.$2, false)], onChanged: (v) => setState(() => _type = v))),
          AkCheck(title: 'Verificată din start', hint: 'Poate publica imediat', value: _verified, onChanged: (v) => setState(() => _verified = v)),
        ],
      );
}

Future<void> showCreateFacultySheet(BuildContext context, {VoidCallback? onCreated}) => showAkSheet(context, builder: (_) => _CreateFacultySheet(onCreated: onCreated));

class _CreateFacultySheet extends StatefulWidget {
  const _CreateFacultySheet({this.onCreated});
  final VoidCallback? onCreated;
  @override
  State<_CreateFacultySheet> createState() => _CreateFacultySheetState();
}

class _CreateFacultySheetState extends State<_CreateFacultySheet> {
  List<Map<String, dynamic>> _universities = [];
  String _domain = '', _facultyId = '';
  final _email = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    api.get('/api/university/dictionary').then((r) {
      if (mounted) setState(() => _universities = asList(asMap(r)['dictionary']));
    }).catchError((_) {
      toast('Nu am putut încărca universitățile.', error: true);
    });
  }

  @override
  void dispose() { _email.dispose(); super.dispose(); }

  Map<String, dynamic>? get _university => _universities.where((u) => str(u['domain']) == _domain).firstOrNull;

  Future<void> _create() async {
    if (_domain.isEmpty || !_email.text.contains('@')) { toast('Alege universitatea și scrie un email valid.', error: true); return; }
    final faculties = asList(_university?['faculties']);
    final accountName = _facultyId.isNotEmpty ? str(faculties.where((f) => str(f['id']) == _facultyId).firstOrNull?['name']) : str(_university?['name']);
    setState(() => _busy = true);
    try {
      await api.post('/api/faculty/admin/create', {'fullName': accountName, 'email': _email.text.trim(), 'domain': _domain, 'facultyId': _facultyId.isEmpty ? null : _facultyId});
      toast('Contul de facultate a fost creat.', success: true);
      widget.onCreated?.call();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut crea contul.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final faculties = asList(_university?['faculties']);
    return AkSheet(
      title: 'Cont de facultate',
      footer: [AkButton(_busy ? 'Se creează…' : 'Creează contul de facultate', enabled: !_busy, onTap: _create)],
      children: [
        Text('$_welcome Creează-l doar după ce ai verificat că persoana reprezintă instituția.', style: akSub),
        AkField(label: 'Universitatea', child: AkSelect(title: 'Universitatea', value: _domain,
            options: [('', 'Alege universitatea', false), for (final u in _universities) (str(u['domain']), str(u['name']), false)],
            onChanged: (v) => setState(() { _domain = v; _facultyId = ''; }))),
        AkField(
          label: 'Facultatea',
          hint: 'Contul vede și răsplătește doar studenții facultății alese; fără facultate, pe toți ai universității. Nu se mai schimbă din cont.',
          child: AkSelect(title: 'Facultatea', value: _facultyId, enabled: _domain.isNotEmpty,
              options: [('', 'Toată universitatea (birou central)', false), for (final f in faculties) (str(f['id']), str(f['name']), false)],
              onChanged: (v) => setState(() => _facultyId = v)),
        ),
        AkField(label: 'Email de autentificare', child: AkInput(controller: _email, keyboard: TextInputType.emailAddress, hint: 'decanat@facultatea.edu.ro', capitalize: TextCapitalization.none)),
      ],
    );
  }
}

// ── ParticipantsModal ─────────────────────────────────────────────────────────

const _slate = (s50: Color(0xFFF8FAFC), s100: Color(0xFFF1F5F9), s200: Color(0xFFE2E8F0), s400: Color(0xFF94A3B8), s500: Color(0xFF64748B), s600: Color(0xFF475569), s700: Color(0xFF334155), s900: Color(0xFF0F172A));
const _gray = (g50: Color(0xFFF9FAFB), g100: Color(0xFFF3F4F6), g200: Color(0xFFE5E7EB), g400: Color(0xFF9CA3AF), g500: Color(0xFF6B7280), g600: Color(0xFF4B5563), g900: Color(0xFF111827));

const _statusLabel = {'pending': 'În așteptare', 'accepted': 'Acceptat', 'rejected': 'Respins', 'interview': 'Interviu', 'withdrawn': 'Retras'};
const _statusTone = {
  'pending': (Color(0xFFFEF3C7), Color(0xFFB45309), Color(0xFFFDE68A)),
  'accepted': (Color(0xFFD1FAE5), Color(0xFF047857), Color(0xFFA7F3D0)),
  'rejected': (Color(0xFFFEE2E2), Color(0xFFB91C1C), Color(0xFFFECACA)),
  'interview': (Color(0xFFDBEAFE), Color(0xFF1D4ED8), Color(0xFFBFDBFE)),
  'withdrawn': (Color(0xFFF3F4F6), Color(0xFF4B5563), Color(0xFFE5E7EB)),
};

/// ParticipantsModal: who signed up (participants and volunteers), counted by status, with accept,
/// reject, report and remove; the admin's routes under /api/admin/users/opportunities/:id.
Future<void> showParticipants(BuildContext context, {required Object oppId, required String title}) => showDialog(
      context: context, useRootNavigator: true, barrierColor: const Color(0x800F172A),
      builder: (_) => _ParticipantsDialog(oppId: oppId, title: title),
    );

class _ParticipantsDialog extends StatefulWidget {
  const _ParticipantsDialog({required this.oppId, required this.title});
  final Object oppId;
  final String title;
  @override
  State<_ParticipantsDialog> createState() => _ParticipantsDialogState();
}

class _ParticipantsDialogState extends State<_ParticipantsDialog> {
  List<Map<String, dynamic>> _people = [];
  bool _loading = true, _failed = false;
  String _tab = 'participants', _filter = 'all';
  int? _updating;
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }
  String get _base => '/api/admin/users/opportunities/${widget.oppId}';

  @override
  void initState() { super.initState(); _fetch(); }

  Future<void> _fetch() async {
    setState(() { _loading = true; _failed = false; });
    try {
      final r = asMap(await api.get('$_base/participants'));
      if (mounted) setState(() => _people = asList(r['participants']));
    } catch (e) {
      if (mounted) setState(() => _failed = true);
      toast(errMsg(e, 'Eroare la preluarea participanților'), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool _isVolunteer(Map<String, dynamic> p) => p['role'] == 'volunteer' || p['role'] == 'project_manager';

  Future<void> _remove(Map<String, dynamic> p) async {
    final ok = await confirmSheet(context, title: 'Elimini participantul?', message: 'Sigur dorești să elimini pe ${str(p['name'])} din acest eveniment?', confirm: 'Elimină', danger: true);
    if (!ok) return;
    if (!mounted) return;
    final id = toInt(p['userId']);
    _undo.remove(context, id, message: 'Participant eliminat.',
        onError: (e) => toast(errMsg(e, 'Eroare la eliminare'), error: true),
        commit: () async {
          await api.delete('$_base/participants/$id');
          if (mounted) setState(() => _people.removeWhere((x) => toInt(x['userId']) == id));
        });
  }

  Future<void> _status(Map<String, dynamic> p, String status) async {
    final id = toInt(p['userId']);
    setState(() => _updating = id);
    try {
      await api.patch('$_base/participants/$id/status', {'status': status});
      if (mounted) setState(() => _people = [for (final x in _people) toInt(x['userId']) == id ? {...x, 'status': status} : x]);
      toast(status == 'accepted' ? 'Participant acceptat.' : 'Participant respins.', success: true);
    } catch (e) {
      toast(errMsg(e, 'Eroare la actualizare'), error: true);
    } finally {
      if (mounted) setState(() => _updating = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final volunteers = _people.where(_isVolunteer).length;
    final inTab = _undo.visible(_people, (p) => toInt(p['userId'])).where((p) => _tab == 'volunteers' ? _isVolunteer(p) : !_isVolunteer(p)).toList();
    int count(String k) => k == 'all' ? inTab.length : inTab.where((p) => p['status'] == k).length;
    final visible = _filter == 'all' ? inTab : inTab.where((p) => p['status'] == _filter).toList();
    const cards = [('all', 'Total', Color(0xFF111827)), ('accepted', 'Acceptați', Color(0xFF059669)), ('pending', 'În așteptare', Color(0xFFD97706)), ('rejected', 'Respinși', Color(0xFFDC2626))];

    Widget body;
    if (_failed) {
      body = Padding(padding: const EdgeInsets.all(20), child: Column(children: [
        Text('Participanții nu au putut fi încărcați.', textAlign: TextAlign.center, style: PaType.text(14, color: _slate.s600)),
        const SizedBox(height: 12),
        PaButton('Încearcă din nou', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _fetch),
      ]));
    } else if (_loading) {
      body = const Padding(padding: EdgeInsets.all(16), child: AkSkeletons(count: 4, height: 64)); // skeleton while the list loads
    } else if (_people.isEmpty) {
      body = Padding(padding: const EdgeInsets.all(48), child: Column(children: [
        const Text('👥', style: TextStyle(fontSize: 36)),
        const SizedBox(height: 16),
        Text('Niciun participant înscris.', textAlign: TextAlign.center, style: PaType.text(16, color: _gray.g400)),
      ]));
    } else if (visible.isEmpty) {
      body = Padding(padding: const EdgeInsets.all(40), child: Text('Nicio persoană cu acest status.', textAlign: TextAlign.center, style: PaType.text(14, color: _gray.g400)));
    } else {
      body = Container(
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: _gray.g100)),
        clipBehavior: Clip.antiAlias,
        child: AnimatedReorderList<Map<String, dynamic>>(
          items: visible, keyOf: (p) => '${p['userId']}', separator: Container(height: 1, color: _gray.g50),
          itemBuilder: (_, p) => _PersonRow(p: p, busy: _updating == toInt(p['userId']), volunteers: _tab == 'volunteers',
              onAccept: () => _status(p, 'accepted'), onReject: () => _status(p, 'rejected'),
              onReport: () => showDialog(context: context, useRootNavigator: true, barrierColor: const Color(0x800F172A), builder: (_) => _ReportDialog(oppId: widget.oppId, person: p)),
              onRemove: () => _remove(p)),
        ),
      );
    }

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .9, maxWidth: 1024),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _ModalHeader(title: 'Participanți și voluntari', description: widget.title, icon: const AkIcon('TeamLine', size: 20, color: Pa.b600), onClose: () => Navigator.of(context).pop()),
          if (!_loading && _people.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (volunteers > 0) ...[
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(color: _slate.s100, borderRadius: BorderRadius.circular(999)),
                    child: SlidingTabIndicator(index: _tab == 'volunteers' ? 1 : 0, indicator: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]), tabs: [
                      for (final t in ['participants', 'volunteers']) PaPressable(
                        onTap: () => setState(() { _tab = t; _filter = 'all'; }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                                    child: AnimatedNumberText(t == 'participants' ? 'Participanți (${_people.length - volunteers})' : 'Voluntari ($volunteers)',
                              style: PaType.text(14, weight: FontWeight.w600, color: _tab == t ? const Color(0xFF1D4ED8) : _slate.s500)),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),
                ],
                SlidingGroup(
                  index: cards.indexWhere((c) => c.$1 == _filter),
                  count: cards.length,
                  indicator: BoxDecoration(color: const Color(0x99EFF6FF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFF60A5FA))),
                  tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: _gray.g100)),
                  builder: (context, tab) => AkGrid(gap: 12, children: [
                    for (var i = 0; i < cards.length; i++) tab(
                      i,
                      PaPressable(
                        onTap: () => setState(() => _filter = cards[i].$1),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            AnimatedNumberText('${count(cards[i].$1)}', style: PaType.text(24, weight: FontWeight.w700, color: cards[i].$3, height: 1.33)),
                            Text(cards[i].$2, style: PaType.text(12, weight: FontWeight.w600, color: _gray.g500)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
              ]),
            ),
          Flexible(child: SingleChildScrollView(padding: const EdgeInsets.all(20), child: DirectionalSwitcher(index: _tab == 'volunteers' ? 1 : 0, child: body))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(color: const Color(0xB3F8FAFC), border: Border(top: BorderSide(color: _slate.s200.withValues(alpha: .7)))),
            child: Align(alignment: Alignment.centerRight, child: PaButton('Închide', kind: PaBtnKind.ghost, onTap: () => Navigator.of(context).pop())),
          ),
        ]),
      ),
    );
  }
}

class _ModalHeader extends StatelessWidget {
  const _ModalHeader({required this.title, this.description, required this.icon, required this.onClose, this.disabled = false});
  final String title;
  final String? description;
  final Widget icon;
  final VoidCallback onClose;
  final bool disabled;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: _slate.s200.withValues(alpha: .7)))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(width: 44, height: 44, decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(16), border: Border.all(color: const Color(0xFFDBEAFE))),
              child: Center(child: icon)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: PaType.text(20, weight: FontWeight.w700, color: _slate.s900, height: 1.4, tracking: -.5)),
            if (description != null && description!.isNotEmpty) ...[const SizedBox(height: 6), Text(description!, style: PaType.text(14, color: _slate.s500, height: 1.625))],
          ])),
          const SizedBox(width: 16),
          PaPressable(
            onTap: disabled ? null : onClose, semanticLabel: 'Închide',
            child: Container(width: 36, height: 36, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: _slate.s200)),
                child: const Center(child: AkIcon('CloseLine', size: 18, color: Color(0xFF475569)))),
          ),
        ]),
      );
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({required this.p, required this.busy, required this.volunteers, required this.onAccept, required this.onReject, required this.onReport, required this.onRemove});
  final Map<String, dynamic> p;
  final bool busy, volunteers;
  final VoidCallback onAccept, onReject, onReport, onRemove;
  @override
  Widget build(BuildContext context) {
    final name = str(p['name']);
    final status = str(p['status']);
    final tone = _statusTone[status] ?? _statusTone['withdrawn']!;
    Widget small(String label, IconData icon, Color bg, Color fg, Color border, VoidCallback onTap) => Opacity(
          opacity: busy ? .5 : 1,
          child: PaPressable(
            onTap: busy ? null : onTap, semanticLabel: label,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8), border: Border.all(color: border)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(icon, size: 10, color: fg), const SizedBox(width: 4), Text(label, style: PaType.text(12, weight: FontWeight.w700, color: fg))]),
            ),
          ),
        );
    Widget ghost(IconData icon, String label, VoidCallback onTap) => Opacity(
          opacity: busy ? .5 : 1,
          child: PaPressable(onTap: busy ? null : onTap, semanticLabel: label,
              child: SizedBox(width: 36, height: 36, child: Center(child: Icon(icon, size: 12, color: _slate.s600)))),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ClipOval(child: SizedBox(width: 40, height: 40, child: str(p['avatarUrl']).isNotEmpty
              ? Image.network(mediaUrl(str(p['avatarUrl'])), fit: BoxFit.cover)
              : DecoratedBox(
                  decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF60A5FA), Color(0xFF3B82F6)])),
                  child: Center(child: Text(name.isNotEmpty ? name[0].toUpperCase() : '?', style: PaType.text(14, weight: FontWeight.w700, color: Colors.white)))))),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PaPressable(
              onTap: str(p['slug']).isNotEmpty ? () => context.push('/cv/${p['slug']}') : null,
              child: Text(name.isNotEmpty ? name : 'Profil necompletat', maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(14, weight: FontWeight.w700, color: _gray.g900)),
            ),
            if (str(p['headline']).isNotEmpty) Text(str(p['headline']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, color: _gray.g400)),
            Text(str(p['email']), maxLines: 1, overflow: TextOverflow.ellipsis, style: PaType.text(12, color: _gray.g400)),
            if (volunteers) Text('${str(p['departmentName']).isNotEmpty ? str(p['departmentName']) : '—'}${p['role'] == 'project_manager' ? ' · PM' : ''}', style: PaType.text(12, color: _gray.g600)),
            if (str(p['externalResumeUrl']).isNotEmpty)
              PaPressable(
                onTap: () => openExternal(mediaUrl(str(p['externalResumeUrl']))),
                child: Padding(padding: const EdgeInsets.only(top: 4), child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(PhosphorIconsFill.filePdf, size: 12, color: Color(0xFFEF4444)),
                  const SizedBox(width: 4),
                  Text('CV extern', style: PaType.text(12, weight: FontWeight.w700, color: const Color(0xFF2563EB))),
                ])),
              ),
          ])),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: tone.$1, borderRadius: BorderRadius.circular(999), border: Border.all(color: tone.$3)),
            child: Text(_statusLabel[status] ?? status, style: PaType.text(12, weight: FontWeight.w700, color: tone.$2)),
          ),
        ]),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          if (status != 'accepted') ...[small('Acceptă', Icons.check_rounded, const Color(0xFFECFDF5), const Color(0xFF047857), const Color(0xFFA7F3D0), onAccept), const SizedBox(width: 6)],
          if (status != 'rejected') ...[small('Respinge', Icons.close_rounded, const Color(0xFFFEF2F2), const Color(0xFFB91C1C), const Color(0xFFFECACA), onReject), const SizedBox(width: 6)],
          ghost(PhosphorIconsFill.flag, 'Raportează utilizator', onReport),
          ghost(PhosphorIconsFill.trash, 'Elimină din eveniment', onRemove),
        ]),
      ]),
    );
  }
}

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({required this.oppId, required this.person});
  final Object oppId;
  final Map<String, dynamic> person;
  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final _reason = TextEditingController();
  final _details = TextEditingController();
  bool _busy = false;
  @override
  void dispose() { _reason.dispose(); _details.dispose(); super.dispose(); }

  Future<void> _submit() async {
    if (_busy) return;
    if (_reason.text.trim().length < 3) { toast('Completează motivul.', error: true); return; }
    setState(() => _busy = true);
    try {
      await api.post('/api/admin/users/opportunities/${widget.oppId}/participants/${widget.person['userId']}/report', {'reason': _reason.text, 'description': _details.text});
      toast('Raport înregistrat.', success: true);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Eroare la raportare'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_busy,
        child: Dialog(
          insetPadding: const EdgeInsets.all(16),
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 512),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              _ModalHeader(title: 'Raportează utilizator', description: str(widget.person['name']), icon: const Icon(PhosphorIconsFill.flag, size: 20, color: Pa.b600),
                  disabled: _busy, onClose: () => Navigator.of(context).pop()),
              Flexible(child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Gap(gap: 20, children: [
                  PaTextField(label: 'Motiv *', hint: 'Ex: Comportament abuziv, profil fals...', controller: _reason),
                  PaTextField(label: 'Detalii (opțional)', hint: 'Descrie situația...', controller: _details, maxLines: 3),
                  Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                    PaButton('Anulează', kind: PaBtnKind.ghost, onTap: _busy ? null : () => Navigator.of(context).pop()),
                    const SizedBox(width: 12),
                    PaButton('Trimite Raport', kind: PaBtnKind.soft, busy: _busy, onTap: _submit),
                  ]),
                ]),
              )),
            ]),
          ),
        ),
      );
}
