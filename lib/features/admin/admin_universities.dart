import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart' show CssText;
import 'admin_home.dart' show refreshSignals;
import 'ak_kit.dart';

// app/(admin)/admin/universities: the student email domains each university verifies.

List<String> _domains(Map<String, dynamic> u) {
  final l = (u['domains'] as List? ?? const []).map((e) => '$e').toList();
  return l.isNotEmpty ? l : [str(u['domain'])];
}

class AdminUniversitiesScreen extends ConsumerStatefulWidget {
  const AdminUniversitiesScreen({super.key});
  @override
  ConsumerState<AdminUniversitiesScreen> createState() => _AdminUniversitiesScreenState();
}

class _AdminUniversitiesScreenState extends ConsumerState<AdminUniversitiesScreen> {
  List<Map<String, dynamic>>? _list;
  String _error = '';

  @override
  void initState() { super.initState(); Future.microtask(() => refreshSignals(ref)); _load(); }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = await api.get('/api/admin/universities');
      if (mounted) setState(() => _list = asList(r));
    } catch (e) {
      if (mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca universitățile.'));
    }
  }

  void _open(Map<String, dynamic>? u) => showAkSheet(context, builder: (_) => _UniversitySheet(university: u, onSaved: _load));

  @override
  Widget build(BuildContext context) {
    final list = _list;
    return AkPage(onRefresh: _load, children: [
      AkHead(title: 'Universități', back: const AkBack(href: '/admin/platform', label: 'Înapoi la platformă'),
          trailing: AkButton('Adaugă', small: true, icon: 'AddLine', onTap: () => _open(null))),
      CssText('Domeniul de email decide cine se poate verifica drept student, de exemplu nume@student.uaic.ro. O universitate inactivă nu mai acceptă verificări noi; cele făcute rămân.', style: akSub, snap: true),
      if (_error.isNotEmpty) AkLoadFailed(message: _error, onRetry: _load)
      else if (list == null) const AkSkeletons(count: 4, height: 64)
      else if (list.isEmpty) const AkEmpty('Nicio universitate încă.')
      else AkList(children: [
        AnimatedReorderList<Map<String, dynamic>>(
          items: list,
          keyOf: (u) => '${u['id']}',
          separator: const AkSep(),
          itemBuilder: (context, u) => AkRow(
            onTap: () => _open(u),
            leading: AkAvatar(name: str(u['short_name']).isNotEmpty ? str(u['short_name']) : str(u['university_name']), color: truthy(u['is_active']) ? Pa.b600 : Pa.b300),
            title: str(u['short_name']).isNotEmpty ? str(u['short_name']) : str(u['university_name']), bold: true, clipTitle: true, clipSub: true,
            sub: '${_domains(u).join(', ')} · ${toInt(u['faculty_count'])} facultăți · ${toInt(u['verified_students'])} verificați',
            trailing: AkTag(truthy(u['is_active']) ? 'Activă' : 'Inactivă', kind: truthy(u['is_active']) ? AkTagKind.ok : AkTagKind.plain),
          ),
        ),
      ]),
    ]);
  }
}

class _UniversitySheet extends StatefulWidget {
  const _UniversitySheet({required this.university, required this.onSaved});
  final Map<String, dynamic>? university;
  final VoidCallback onSaved;
  @override
  State<_UniversitySheet> createState() => _UniversitySheetState();
}

class _UniversitySheetState extends State<_UniversitySheet> {
  // A removed draft row can be put back for a few seconds (rule 13).
  final _undo = UndoableDelete<Object>();

  late String _name = str(widget.university?['university_name']), _short = str(widget.university?['short_name']), _city = str(widget.university?['city']);
  late final List<TextEditingController> _domainsC = [
    for (final d in (widget.university != null ? _domains(widget.university!) : <String>[])) TextEditingController(text: d),
  ];
  late bool _active = widget.university == null ? true : truthy(widget.university!['is_active']);
  bool _busy = false;
  List<Map<String, dynamic>> _catalog = [];
  List<String> _cities = [];

  @override
  void initState() {
    super.initState();
    if (_domainsC.isEmpty) _domainsC.add(TextEditingController());
    api.get('/api/admin/universities/catalog').then((r) { if (mounted) setState(() => _catalog = asList(r)); }).catchError((_) {});
    api.get('/api/cities').then((r) { if (mounted) setState(() => _cities = [for (final c in asList(asMap(r)['cities'])) str(c['name'])]); }).catchError((_) {});
  }

  @override
  void dispose() { _undo.dispose(); for (final c in _domainsC) { c.dispose(); } super.dispose(); }

  void _fill(Map<String, dynamic>? e) {
    if (e == null) return;
    setState(() { _name = str(e['name']); _short = str(e['shortName']); if (str(e['city']).isNotEmpty) _city = str(e['city']); });
  }

  Future<void> _save() async {
    final list = [for (final c in _domainsC) c.text.trim().toLowerCase().replaceFirst(RegExp(r'^@'), '')];
    if (_name.trim().length < 2) { toast('Alege universitatea din listă.', error: true); return; }
    if (list.any((d) => d.isEmpty)) { toast('Completează sau șterge domeniile goale.', error: true); return; }
    if (list.toSet().length != list.length) { toast('Domeniile nu se pot repeta.', error: true); return; }
    setState(() => _busy = true);
    try {
      final body = {'universityName': _name.trim(), 'shortName': _short.trim(), 'city': _city.trim(), 'isActive': _active, 'domains': list};
      if (widget.university != null) {
        await api.put('/api/admin/universities/${widget.university!['id']}', body);
      } else {
        await api.post('/api/admin/universities', body);
      }
      toast(widget.university != null ? 'Universitatea a fost actualizată.' : 'Universitatea a fost adăugată.', success: true);
      widget.onSaved();
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(errMsg(e, 'Nu am putut salva universitatea.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final u = widget.university;
    final removed = u == null ? <String>[] : _domains(u).where((d) => !_domainsC.any((c) => c.text.trim().toLowerCase() == d)).toList();
    return AkSheet(
      title: u != null ? 'Universitatea' : 'Universitate nouă',
      footer: [AkButton(_busy ? 'Se salvează…' : 'Salvează', enabled: !_busy, onTap: _save)],
      children: [
        if (u != null) Transform.translate(offset: const Offset(0, -6), child: Text('${toInt(u['faculty_count'])} facultăți · ${toInt(u['verified_students'])} studenți verificați', style: akSub)),
        AkField(label: 'Numele', hint: 'Alege din listă; nume scurt și oraș se completează singure.', child: AkCombobox(
          strict: true, value: _name, maxLength: 200, hint: 'Caută universitatea…',
          options: [for (final e in _catalog) (value: str(e['name']), sub: [str(e['shortName']), str(e['city'])].where((x) => x.isNotEmpty).join(' · '))],
          onChanged: (v) => setState(() => _name = v),
          onPick: (o) => _fill(_catalog.where((e) => str(e['name']) == o.value).firstOrNull),
        )),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: AkField(label: 'Nume scurt', child: AkCombobox(strict: true, value: _short, maxLength: 50, hint: 'UAIC',
              options: [for (final e in _catalog) (value: str(e['shortName']), sub: str(e['name']))],
              onChanged: (v) => setState(() => _short = v),
              onPick: (o) => _fill(_catalog.where((e) => str(e['shortName']) == o.value && str(e['name']) == o.sub).firstOrNull)))),
          const SizedBox(width: 10),
          Expanded(child: AkField(label: 'Oraș', child: AkCombobox(strict: true, value: _city, maxLength: 100, hint: 'Iași',
              options: [for (final c in _cities) (value: c, sub: null)], onChanged: (v) => setState(() => _city = v)))),
        ]),
        AkField(label: 'Domenii de email pentru studenți', child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, clipBehavior: Clip.none, child: Gap(gap: 6, children: [
          for (var i = 0; i < _domainsC.length; i++) Row(children: [
            Text('@', style: akSub),
            const SizedBox(width: 8),
            Expanded(child: AkInput(controller: _domainsC[i], mono: true, maxLength: 100, capitalize: TextCapitalization.none, hint: i == 0 ? 'student.uaic.ro' : 'info.uaic.ro',
                semanticLabel: 'Domeniul ${i + 1}', onChanged: (v) {
                  if (v.startsWith('@')) _domainsC[i].text = v.substring(1);
                  setState(() {});
                })),
            const SizedBox(width: 8),
            AkIconButton('DeleteBin6Line', label: 'Șterge domeniul ${i + 1}', enabled: _domainsC.length > 1,
                onTap: () {
                  final domain = _domainsC[i];
                  setState(() => _domainsC.removeAt(i));
                  _undo.remove(context, domain, message: 'Domeniu șters', commit: () async => WidgetsBinding.instance.addPostFrameCallback((_) => domain.dispose()), restore: () {
                    if (mounted) setState(() => _domainsC.insert(i.clamp(0, _domainsC.length), domain));
                  });
                }),
          ]),
          Align(alignment: Alignment.centerLeft, child: AkButton('Încă un domeniu', small: true, kind: AkBtnKind.soft, icon: 'AddLine', enabled: _domainsC.length < 50,
              onTap: () => setState(() => _domainsC.add(TextEditingController())))),
          Text('Doar partea de după @, câte unul pe rând.', style: akHint),
          if (removed.isNotEmpty) AkAlert('Scoți ${removed.map((d) => '@$d').join(', ')}. Studenții deja verificați își păstrează statutul.', amber: true),
        ]))),
        AkCheck(title: 'Activă', hint: 'Acceptă verificări noi de studenți', value: _active, onChanged: (v) => setState(() => _active = v)),
      ],
    );
  }
}
