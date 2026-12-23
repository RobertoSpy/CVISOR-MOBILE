import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/format.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart' show PaSkeleton;
import 'activity_chart.dart';
import 'admin_sheets.dart';
import 'admin_shell.dart';
import 'ak_kit.dart';
import 'personal_account_status.dart';
import '../../core/ui/motion.dart';

// app/(admin)/admin/page.tsx: the platform today.

const _kinds = [
  ('signups', 'Conturi noi', 'conturi noi'),
  ('logins', 'Logări', 'logări'),
  ('opportunities', 'Oportunități', 'oportunități publicate'),
];

const _roleLabel = {'student': 'Utilizator', 'organization': 'Organizație', 'faculty_official': 'Facultate', 'admin': 'Admin', 'partner': 'Partener'};

String _comparison(num now, num before) {
  if (before == 0) return now > 0 ? 'prima activitate față de perioada anterioară' : 'la fel ca în perioada anterioară';
  // Within ±100%, like the season trend.
  final change = ((now - before) / before * 100).round().clamp(-100, 100);
  if (change == 0) return 'la fel ca în perioada anterioară';
  return '${change > 0 ? '+' : ''}$change% față de perioada anterioară';
}

/// The signals of the shell (bell dot, home) re-read on every admin screen, as useAdminSignals does on a route change.
void refreshSignals(WidgetRef ref) => revalidate(ref, adminSignalsKey);

class AdminHomeScreen extends ConsumerStatefulWidget {
  const AdminHomeScreen({super.key});
  @override
  ConsumerState<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends ConsumerState<AdminHomeScreen> {
  Map<String, dynamic>? _data;
  String _error = '';
  String _period = '7', _kind = 'signups';
  bool _trend = false;
  bool _periodLoading = false;
  int _reqVer = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    _load();
  }

  Future<void> _load({bool chartOnly = false}) async {
    final ver = ++_reqVer;
    setState(() {
      _error = '';
      if (chartOnly && _data != null) _periodLoading = true;
    });
    try {
      final r = asMap(await api.get('/api/admin/stats/dashboard', {'days': int.parse(_period)}));
      if (mounted && ver == _reqVer) {
        setState(() {
          _data = r;
          _periodLoading = false;
        });
      }
    } catch (e) {
      if (mounted && ver == _reqVer) {
        setState(() {
          _error = errMsg(e, 'Nu am putut încărca statisticile.');
          _periodLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // page.tsx: toLocaleDateString("ro-RO", { weekday: "long", day: "numeric", month: "long" }) under `text-transform: capitalize`.
    final today = fmtDate(DateTime.now().toUtc(), 'EEEE, d MMMM', 'ro', capitalize: false)
        .split(' ')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
    final hello = _Hello(today: today);
    final data = _data;
    if (data == null) {
      return AkPage(children: [
        hello,
        _error.isNotEmpty ? AkLoadFailed(message: _error, onRetry: _load) : const _AdminDashboardSkeleton(),
      ]);
    }

    final days = asList(data['chartData']);
    final labels = [for (final d in days) roDate(d['date'], 'd MMM')];
    List<num> col(String k) => [for (final d in days) toInt(d[k])];
    final List<ChartSeries> series = _kind == 'signups'
        ? [(label: 'Utilizatori', values: col('student_signups'), b: false), (label: 'Organizații', values: col('org_signups'), b: true)]
        : _kind == 'logins'
            ? [(label: 'Utilizatori', values: col('student_logins'), b: false), (label: 'Organizații', values: col('org_logins'), b: true)]
            : [(label: 'Oportunități', values: col('opp_count'), b: false)];
    final total = series.fold<num>(0, (sum, s) => sum + s.values.fold<num>(0, (a, b) => a + b));
    final unit = _kinds.firstWhere((k) => k.$1 == _kind).$3;
    final stats = asMap(data['stats']);
    final signals = asMap(data['signals']);
    final openReports = toInt(signals['openReports']);
    final pending = toInt(signals['pendingOrganizations']);
    final season = data['season'] is Map ? asMap(data['season']) : null;
    final users = asList(data['recentUsers']);
    final opps = asList(data['recentOpportunities']);

    String seasonLine() {
      if (season == null) return 'Pornește un sezon nou din Sezoane.';
      final parts = [if (str(season['top_student']).isNotEmpty) 'Lider: ${season['top_student']}', if (str(season['top_organization']).isNotEmpty) str(season['top_organization'])];
      return parts.isNotEmpty ? parts.join(' · ') : 'Clasamentul se calculează după primele activități.';
    }

    return AkPage(onRefresh: _load, children: [
      hello,
      AkGrid(fillLast: true, children: [
        AkStat(roNum(toInt(stats['totalStudents'])), 'utilizatori', color: Pa.b700),
        AkStat(roNum(toInt(stats['verifiedStudents'])), 'studenți'),
        AkStat(roNum(toInt(stats['totalOrganizations'])), 'organizații'),
        AkStat(roNum(toInt(stats['loginsToday'])), 'logări azi'),
        AkStat(roNum(toInt(stats['opportunitiesToday'])), 'oportunități azi', color: Pa.e700),
      ]),
      Gap(children: [
        AkCard(pad: true, child: Gap(gap: 12, children: [
          Row(children: [
            Expanded(child: Text('Activitate', style: akLbl)),
            const SizedBox(width: 12),
            SizedBox(width: MediaQuery.sizeOf(context).width < 360 ? 160 : 190, child: AkSeg<String>(small: true, value: _period, options: const [('7', '7 zile'), ('30', '30'), ('90', '90')],
                onChanged: (v) { setState(() => _period = v); _load(chartOnly: true); })),
          ]),
          AkSlidingChips<String>(
            value: _kind,
            options: [for (final k in _kinds) (k.$1, k.$2)],
            height: 34,
            padX: 12,
            fontSize: 13,
            onChanged: (v) => setState(() => _kind = v),
          ),
          ActivityChart(series: series, labels: labels, trend: _trend, smoothing: int.parse(_period) >= 30 ? 7 : 3, loading: _periodLoading),
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 34),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: AnimatedOpacity(
                    duration: Motion.of(context, const Duration(milliseconds: 180)),
                    opacity: series.length > 1 ? 1 : 0,
                    child: const AkLegend(items: [('Utilizatori', Pa.b600), ('Organizații', Pa.e500)]),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(width: 150, child: AkSeg<bool>(small: true, value: _trend, options: const [(false, 'Bare'), (true, 'Trend')], onChanged: (v) => setState(() => _trend = v))),
              ],
            ),
          ),
          AnimatedOpacity(
            duration: Motion.of(context, const Duration(milliseconds: 180)),
            opacity: _periodLoading ? .45 : 1,
            child: AnimatedNumberText('${roNum(total)} $unit în ultimele $_period zile · ${_comparison(total, toInt(asMap(data['previous'])[_kind]))}', style: akHint),
          ),
        ])),
        AkSec(kicker: 'De verificat', children: [
          if (pending == 0 && openReports == 0)
            const AkList(children: [
              AkRow(leading: AkIco('CheckDoubleLine', tone: AkTone.em), title: 'Nimic de verificat', sub: 'Organizațiile sunt verificate și rapoartele închise.'),
            ])
          else
            AkList(children: [
              AkRow(
                onTap: () => context.go('/admin/users?filter=pending'),
                leading: const AkIco('Building2Line'),
                title: pending == 1 ? 'O organizație neverificată' : '$pending organizații neverificate',
                sub: 'Nu pot publica până nu le verifici',
                trailing: AkTag('$pending'),
              ),
              AkRow(
                onTap: () => context.go('/admin/reports'),
                leading: const AkIco('Flag2Line', tone: AkTone.red),
                title: openReports == 1 ? 'Un raport deschis' : '$openReports rapoarte deschise',
                sub: 'Sesizări de la utilizatori și avertismente',
                trailing: AkTag('$openReports'),
              ),
            ]),
        ]),
        AkStage(onTap: () => context.push('/admin/leadership'), children: [
          Text(season != null ? 'Sezon în desfășurare' : 'Sezoane', style: akKicker.copyWith(color: Pa.b700)),
          AnimatedNumberText(season != null ? '${season['name']} · ${toInt(season['days_left']) == 1 ? 'o zi' : '${toInt(season['days_left'])} de zile'}' : 'Niciun sezon activ',
              style: akDisp(34, height: .92, color: Pa.b700)),
          Text(seasonLine(), style: PaType.text(14, color: Pa.muted)),
        ]),
      ]),
      Gap(children: [
        AkList(title: 'Conturi noi', link: 'Toate', onLink: () => context.go('/admin/users'), children: users.isEmpty
              ? [const AkEmpty('Niciun cont nou.', card: false)]
              : [
                  for (final u in users) AkRow(
                    onTap: () => context.push('/admin/users/${u['id']}'),
                    leading: AkAvatar(name: str(u['full_name']), url: str(u['avatar_url']), color: u['role'] == 'organization' ? Pa.e700 : Pa.b600),
                    title: str(u['full_name']), bold: true, clipTitle: true, clipSub: true,
                    sub: '${u['role'] == 'student' ? personalAccountStatus(u).$1 : _roleLabel[u['role']] ?? str(u['role'])}${u['role'] == 'organization' && u['org_verified'] == false ? ' · neverificată' : ''} · ${timeAgo(u['created_at'])}',
                    trailing: u['role'] == 'organization' && u['org_verified'] == false ? const AkTag('Verifică', kind: AkTagKind.am) : null,
                  ),
                ]),
        AkList(title: 'Publicate recent', link: 'Toate', onLink: () => context.push('/admin/opportunities'), children: opps.isEmpty
              ? [const AkEmpty('Nicio oportunitate nouă.', card: false)]
              : [
                  for (final o in opps) AkRow(
                    onTap: () => openPreviewById(context, o['id']),
                    title: str(o['title']), clipTitle: true, clipSub: true,
                    sub: '${str(o['org_name'])} · ${timeAgo(o['created_at'])}',
                    chevron: true,
                  ),
                ]),
      ]),
    ]);
  }
}

class _AdminDashboardSkeleton extends StatelessWidget {
  const _AdminDashboardSkeleton();
  @override
  Widget build(BuildContext context) => Gap(children: [
        const AkGrid(children: [
          PaSkeleton(height: 82, radius: 18),
          PaSkeleton(height: 82, radius: 18),
          PaSkeleton(height: 82, radius: 18),
          PaSkeleton(height: 82, radius: 18),
        ]),
        AkCard(
          pad: true,
          child: Gap(gap: 12, children: const [
            Row(children: [
              Expanded(child: PaSkeleton(height: 18, radius: 8)),
              SizedBox(width: 24),
              PaSkeleton(width: 160, height: 34, radius: 14),
            ]),
            Wrap(spacing: 8, runSpacing: 8, children: [
              PaSkeleton(width: 96, height: 32, radius: 999),
              PaSkeleton(width: 72, height: 32, radius: 999),
              PaSkeleton(width: 98, height: 32, radius: 999),
            ]),
            ActivityChart(series: [], labels: [], loading: true),
            PaSkeleton(width: 220, height: 14, radius: 7),
          ]),
        ),
        const AkSkeletons(count: 2, height: 118),
      ]);
}

/// Hello: the day (capitalised), "Platforma azi" and the administrator tag.
class _Hello extends StatelessWidget {
  const _Hello({required this.today});
  final String today;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Salut',
        child: Column(children: [
          Text(today, textAlign: TextAlign.center, style: akKicker),
          const SizedBox(height: 6),
          Text.rich(TextSpan(style: akH(30, height: 1.05), children: [
            const TextSpan(text: 'Platforma '),
            TextSpan(text: 'azi', style: akH(30, height: 1.05, color: Pa.b600)),
          ]), textAlign: TextAlign.center),
          const SizedBox(height: 8),
          const AkTag('Administrator CVISOR'),
        ]),
      );
}
