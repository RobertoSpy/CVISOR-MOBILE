import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import 'admin_home.dart' show refreshSignals;
import 'admin_sheets.dart';
import 'ak_kit.dart';
import 'personal_account_status.dart';
import '../../core/ui/motion.dart';

// app/(admin)/admin/reports: reports from users and the warnings sent, open and solved.

const _targetLabel = {'organization': 'Organizație', 'opportunity': 'Eveniment'};
String _targetName(Map<String, dynamic> report) => report['target_type'] == 'student'
    ? personalAccountStatus(report).$1 : _targetLabel[report['target_type']] ?? str(report['target_type']);
String _key(Map<String, dynamic> r) => '${r['entry_type']}-${r['id']}';

class AdminReportsScreen extends ConsumerStatefulWidget {
  const AdminReportsScreen({super.key});
  @override
  ConsumerState<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends ConsumerState<AdminReportsScreen> {
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() { _undo.dispose(); super.dispose(); }
  List<Map<String, dynamic>>? _reports;
  String _error = '', _tab = 'open';

  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); _load(); }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = await api.get('/api/admin/reports');
      if (mounted) setState(() => _reports = asList(r));
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca rapoartele.'));
    }
  }

  Future<void> _resolve(Map<String, dynamic> r) async {
    try {
      await api.post('/api/admin/reports/${r['id']}/resolve', {'entryType': r['entry_type']});
      if (mounted) setState(() => _reports = [for (final x in _reports ?? <Map<String, dynamic>>[]) _key(x) == _key(r) ? {...x, 'status': 'resolved'} : x]);
      toast('Marcat ca rezolvat.', success: true);
      refreshSignals(ref);
    } catch (e) {
      toast(errMsg(e, 'Nu am putut marca raportul.'), error: true);
    }
  }


  void _remove(Map<String, dynamic> r) => _undo.remove(context, _key(r),
      message: 'Intrarea a fost ștearsă din istoric.',
      onError: (e) => toast(errMsg(e, 'Nu am putut șterge intrarea.'), error: true),
      commit: () async {
        await api.delete('/api/admin/reports/${r['id']}', {'entryType': r['entry_type']});
        if (!mounted) return;
        setState(() => _reports = (_reports ?? []).where((x) => _key(x) != _key(r)).toList());
        refreshSignals(ref);
      });

  void _view(Map<String, dynamic> r) {
    if (r['target_type'] == 'opportunity') {
      openPreviewById(context, r['target_id'], failed: 'Evenimentul nu mai există.');
      return;
    }
    context.push('/admin/users/${r['target_id']}');
  }

  void _confirmDelete(Map<String, dynamic> r) => showAkSheet(context, builder: (ctx) => AkSheet(
        title: 'Ștergi intrarea?',
        footer: [
          AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
          AkButton('Șterge definitiv', kind: AkBtnKind.danger, onTap: () { Navigator.of(ctx).pop(); _remove(r); }),
        ],
        children: [Text('Raportul dispare din istoric. Dacă vrei doar să-l închizi, folosește „Rezolvat”.', style: akSub)],
      ));

  void _detail(Map<String, dynamic> r) {
    final warning = r['entry_type'] == 'warning';
    final created = DateTime.tryParse(str(r['created_at']))?.toLocal();
    Widget mail(String m) => PaPressableLink(m, onTap: () => openExternal('mailto:$m'));
    showAkSheet(context, builder: (ctx) => AkSheet(
          title: warning ? 'Avertisment' : 'Raport',
          footer: [
            AkButton('Șterge', kind: AkBtnKind.dangerSoft, icon: 'DeleteBin6Line', onTap: () { Navigator.of(ctx).pop(); _confirmDelete(r); }),
            if (r['status'] != 'resolved') AkButton('Rezolvat', icon: 'CheckLine', onTap: () { _resolve(r); Navigator.of(ctx).pop(); }),
          ],
          children: [
            if (created != null) Text('${created.day}.${created.month.toString().padLeft(2, '0')}.${created.year}, ${created.hour.toString().padLeft(2, '0')}:${created.minute.toString().padLeft(2, '0')}:${created.second.toString().padLeft(2, '0')}', style: akHint),
            AkList(flat: true, children: [
              AkRow(body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('De la', style: akSub), Text(str(r['reporter_name']), style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink)), mail(str(r['reporter_email'])),
              ])),
              AkRow(body: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Despre · ${_targetName(r)}', style: akSub),
                Text(str(r['targetName']), style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink)),
                if (str(r['targetEmail']).isNotEmpty && r['targetEmail'] != '?') mail(str(r['targetEmail'])),
              ])),
            ]),
            AkField(label: 'Motiv', child: Text(str(r['reason']), style: PaType.text(15, color: Pa.ink))),
            AkField(label: 'Mesajul complet', child: Text(str(r['description']).isNotEmpty ? str(r['description']) : 'Fără descriere.', style: akSub)),
          ],
        ));
  }

  @override
  Widget build(BuildContext context) {
    final all = _reports ?? const <Map<String, dynamic>>[];
    final open = all.where((r) => r['status'] != 'resolved').toList();
    final solved = all.where((r) => r['status'] == 'resolved').toList();
    final list = _tab == 'open' ? open : solved;
    return AkPage(onRefresh: _load, children: [
      const AkHead(title: 'Rapoarte'),
      AkSeg<String>(value: _tab, options: [('open', 'Deschise · ${open.length}'), ('solved', 'Rezolvate')], onChanged: (v) => setState(() => _tab = v)),
      DirectionalSwitcher(index: _tab == 'open' ? 0 : 1, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error.isNotEmpty) AkLoadFailed(message: _error, onRetry: _load)
      else if (_reports == null) const AkSkeletons(count: 3, height: 150)
      else if (_undo.visible(list, _key).isEmpty && list.isEmpty) AkEmpty(_tab == 'open' ? 'Niciun raport deschis. Totul e în regulă.' : 'Niciun raport rezolvat încă.')
      else AnimatedReorderList<Map<String, dynamic>>(items: _undo.visible(list, _key), keyOf: _key, spacing: 12, itemBuilder: (context, r) {
          final warning = r['entry_type'] == 'warning';
          final ownerId = r['target_owner_id'];
          final ownerName = r['target_type'] == 'opportunity' && str(r['target_owner_name']).isNotEmpty ? str(r['target_owner_name']) : str(r['targetName']);
          return AkCard(pad: true, child: Gap(gap: 8, children: [
            Row(children: [
              AkTag(warning ? 'Avertisment trimis' : (_targetName(r)),
                  kind: warning ? AkTagKind.am : r['target_type'] == 'student' ? AkTagKind.plain : AkTagKind.brand),
              const Spacer(),
              Text(timeAgo(r['created_at']), style: akHint),
            ]),
            PressScale(child: GestureDetector(
              behavior: HitTestBehavior.opaque, onTap: () => _detail(r),
              child: Gap(gap: 4, children: [
                Text(str(r['targetName']), style: akDisp(22, height: 1.05)),
                Text.rich(TextSpan(style: PaType.text(14, color: Pa.ink), children: [
                  TextSpan(text: 'Motiv:', style: PaType.text(14, weight: FontWeight.w700, color: Pa.ink)), TextSpan(text: ' ${str(r['reason'])}'),
                ])),
                Text(warning ? 'Trimis de ${r['reporter_name']}' : 'Raportat de ${r['reporter_name']}', style: akSub),
              ]),
            )),
            Padding(padding: const EdgeInsets.only(top: 4), child: r['status'] != 'resolved'
                ? Wrap(spacing: 8, runSpacing: 8, children: [
                    AkButton('Vezi', small: true, kind: AkBtnKind.soft, icon: 'EyeLine', onTap: () => _view(r)),
                    if (!warning && ownerId != null && toInt(ownerId) > 0)
                      AkButton('Avertizează', small: true, kind: AkBtnKind.ghost, icon: 'ErrorWarningLine', onTap: () => showWarnSheet(context, id: ownerId, name: ownerName, onSent: _load)),
                    AkButton('Rezolvat', small: true, icon: 'CheckLine', onTap: () => _resolve(r)),
                  ])
                : Row(children: [AkButton('Detalii', small: true, kind: AkBtnKind.soft, onTap: () => _detail(r))])),
          ]));
      }),
      ])),
    ]);
  }
}

/// `a.s`: a 13px link line (mailto).
class PaPressableLink extends StatelessWidget {
  const PaPressableLink(this.text, {super.key, required this.onTap});
  final String text;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PressScale(child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: onTap, child: Text(text, style: PaType.text(13, color: Pa.b700))));
}
