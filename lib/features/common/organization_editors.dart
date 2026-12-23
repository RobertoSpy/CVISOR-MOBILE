import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/address_field.dart';
import '../../core/social.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/media_upload.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/select_field.dart';
import '../../core/theme/type.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/widgets.dart';
import 'organization_profile_model.dart';
import 'profile_editor.dart';
import 'profile_entries.dart';
import 'image_crop.dart';
import '../faculty/faculty_media.dart' show citiesProvider;
import '../../core/ui/motion.dart';

/// Shared section definitions for organization owners and the official CVISOR account.
class OrganizationEditors extends ConsumerStatefulWidget {
  const OrganizationEditors({super.key, required this.profile, required this.onSaved, this.official = false, this.initialSection, this.buttons = true});
  /// The column of section buttons; off where the page has a pen on each section instead ([OrganizationEditorsState.open]).
  final bool buttons;
  final Map<String, dynamic> profile;
  final Future<void> Function() onSaved;
  final bool official;
  final String? initialSection;
  @override
  ConsumerState<OrganizationEditors> createState() => OrganizationEditorsState();
}

class OrganizationEditorsState extends ConsumerState<OrganizationEditors> {
  List<(String, Future<void> Function())> _actions = const [];
  /// Opens one section's editor (the pen on that section).
  Future<void> open(String section) async {
    const aliases = {'basics': 'identity', 'people': 'team', 'contact': 'team'};
    final wanted = aliases[section] ?? section;
    final action = _actions.where((a) => a.$1 == wanted).firstOrNull;
    if (action == null) return;
    try { await action.$2(); } catch (e) { toast('$e', error: true); }
  }

  bool _busy = false;
  // Removing the logo, the cover or the video can be taken back for a few seconds (rule 13).
  final _undo = UndoableDelete<Object>();
  int? _progress;
  bool _openedInitial = false;
  String get _endpoint => widget.official ? '/api/admin/profile' : '/api/organizations/users/profile';
  Future<void> _save(Map<String, dynamic> changes) async {
    final payload = organizationProfilePayload({...widget.profile, ...changes}, official: widget.official);
    if (widget.official) { await api.put(_endpoint, payload); }
    else { await api.post(_endpoint, payload); }
    await widget.onSaved();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    if (mounted) setState(() => _busy = true);
    try { await task(); }
    catch (error) { toast('$error', error: true); }
    finally { if (mounted) setState(() { _busy = false; _progress = null; }); }
  }

  Future<void> _fields(String section, List<ProfileField> fields, {Map<String, dynamic>? values}) async {
    final d = ref.read(dictProvider);
    await editProfileSection(context, title: d.t('orgApp.editor.sections.$section.0'),
      values: values ?? widget.profile, fields: fields, saveLabel: d.t('orgApp.profile.save'), onSave: _save);
  }

  /// OrgProfileEditor IdentityFields: name (200), tagline (255), type, year founded (1800 to this year),
  /// city from /api/cities (RomaniaCitySelect), address (500); labels from the dictionary.
  Future<void> _identity() async {
    final d = ref.read(dictProvider);
    const e = 'orgApp.editor';
    final en = d.locale == 'en';
    var cities = const <String>[];
    try { cities = await ref.read(citiesProvider.future); } catch (_) {}
    final current = str(widget.profile['location']).trim();
    final year = DateTime.now().year;
    await _fields('identity', [
      ProfileField('name', d.t('$e.name'), required: true, maxLength: 200),
      ProfileField('headline', d.t('$e.slogan'), maxLength: 255),
      ProfileField('org_type', d.t('$e.type'), options: [('', d.t('$e.typePick')), for (final t in asMap(d.node('$e.types')).entries) (t.key, str(t.value))]),
      ProfileField('founded_year', d.t('$e.founded'), keyboard: TextInputType.number,
          validator: (v) => v.isEmpty || ((int.tryParse(v) ?? 0) >= 1800 && (int.tryParse(v) ?? 0) <= year) ? null : (en ? 'Enter a year between 1800 and $year.' : 'Introdu un an între 1800 și $year.')),
      // RomaniaCitySelect; a city saved before the list existed stays selectable. Free text only if the list cannot load.
      cities.isEmpty
          ? ProfileField('location', d.t('$e.city'))
          : ProfileField('location', d.t('$e.city'), options: [('', d.t('$e.cityPh')), if (current.isNotEmpty && !cities.contains(current)) (current, current), for (final c in cities) (c, c)]),
      ProfileField('address', d.t('$e.address'), maxLength: 500, address: true),
    ]);
  }

  Future<void> _list(String field, String title, List<ProfileField> fields, {int max = 10}) => editProfileEntries(
    context, title: title, entries: asList(widget.profile[field] ?? (field == 'contactPersons' ? widget.profile['contact_persons'] : null)),
    fields: fields, addLabel: 'Adaugă', saveLabel: 'Salvează', removeLabel: 'Elimină', emptyLabel: 'Nicio înregistrare', maxEntries: max,
    summary: (row) => str(row[field == 'faq' ? 'question' : 'name']),
    onSave: (rows) => _save({field: rows}),
  );

  Future<void> _media() => showPaSheet<void>(context, title: ref.read(dictProvider).t('orgApp.editor.sections.media.0'), builder: (ctx) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final entry in [('avatarUrl', 'avatar', 'Logo'), ('bannerUrl', 'banner', 'Copertă'), ('videoUrl', 'video', 'Video')]) ...[
        PaButton('Încarcă ${entry.$3.toLowerCase()}', onTap: () async {
          Navigator.of(ctx).pop();
          await _run(() async {
            final file = entry.$2 == 'video' ? await pickVideo() : await pickProfileImage(context, banner: entry.$2 == 'banner');
            if (file == null) return;
            if (entry.$2 != 'video' && !isAcceptedImage(file.name)) throw ApiError('Selectează o imagine JPG, PNG sau WebP.');
            void progress(int value) { if (mounted) setState(() => _progress = value); }
            final url = entry.$2 == 'video' ? await uploadBunny(file, onProgress: progress) : await uploadImage(file, entry.$2, onProgress: progress);
            await _save({entry.$1: url});
          });
        }),
        if (str(widget.profile[entry.$1] ?? widget.profile[{'avatarUrl': 'avatar_url', 'bannerUrl': 'banner_url', 'videoUrl': 'video_url'}[entry.$1]]).isNotEmpty)
          PressScale(child: TextButton(onPressed: () { Navigator.of(ctx).pop(); if (mounted) _undo.remove(context, entry.$1, message: '${entry.$3} eliminat', commit: () => _run(() => _save({entry.$1: ''}))); }, child: Text('Elimină ${entry.$3.toLowerCase()}'))),
        const SizedBox(height: 14),
      ],
    ],
  ));

  Future<void> _team() => showPaSheet<void>(context, title: 'Echipă și contact', builder: (ctx) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      PaButton('Persoane de contact', onTap: () { Navigator.pop(ctx); _list('contactPersons', 'Persoane de contact', _peopleFields); }),
      const SizedBox(height: 12),
      PaButton('Vezi echipa', onTap: () { Navigator.pop(ctx); context.push('/organization/students'); }),
      const SizedBox(height: 12),
      PaButton('Rețele sociale', onTap: () async {
        Navigator.pop(ctx);
        final raw = organizationProfilePayload(widget.profile, official: widget.official)['social'];
        await editProfileEntries(context, title: 'Rețele sociale', entries: [for (final e in asMap(raw).entries) {'name': e.key, 'url': e.key.toLowerCase() == 'instagram' ? instagramHandle(str(e.value)) : e.value}],
          fields: [const ProfileField('name', 'Rețea', required: true, maxLength: 50), ProfileField('url', 'URL sau username Instagram', required: true, validator: (v) => _url(instagramLink(v)))],
          addLabel: 'Adaugă', saveLabel: 'Salvează', removeLabel: 'Elimină', emptyLabel: 'Niciun link',
          summary: (r) => str(r['name']), onSave: (rows) => _save({'social': {for (final r in rows) str(r['name']): str(r['name']).trim().toLowerCase() == 'instagram' ? instagramLink(str(r['url'])) : str(r['url'])}}));
      }),
    ],
  ));

  Future<void> _affiliation() async {
    final dictionary = asList(asMap(await api.get('/api/university/dictionary'))['dictionary']);
    if (!mounted) return;
    var uniId = str(widget.profile['university_domain']);
    for (final u in dictionary) {
      if ([u['id'], u['domain'], u['name']].map(str).contains(uniId)) uniId = str(u['id']);
    }
    var facultyId = str(widget.profile['faculty_id']);
    var saving = false;
    String? error;
    await showPaSheet<void>(context, title: ref.read(dictProvider).t('orgApp.editor.sections.affiliation.0'), builder: (ctx) => StatefulBuilder(builder: (ctx, change) {
      final uni = dictionary.where((u) => str(u['id']) == uniId).firstOrNull;
      final faculties = asList(uni?['faculties']);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        paLabeled('Universitate', PaSelectField(title: 'Universitate', key: ValueKey('uni-$uniId'), initialValue: uni == null ? '' : uniId,
          decoration: paFieldDecoration(), style: paFieldStyle,
          options: [('', 'Fără afiliere'), for (final u in dictionary) (str(u['id']), str(u['name']))],
              onChanged: saving ? null : (v) => change(() { uniId = v ?? ''; facultyId = ''; }))),
        const SizedBox(height: 16),
        paLabeled('Facultate', PaSelectField(title: 'Facultate', key: ValueKey('faculty-$uniId-$facultyId'), initialValue: faculties.any((f) => str(f['id']) == facultyId) ? facultyId : '',
          decoration: paFieldDecoration(), style: paFieldStyle,
          options: [('', 'Selectează facultatea'), for (final f in faculties) (str(f['id']), str(f['name']))],
              onChanged: saving || uni == null ? null : (v) => change(() => facultyId = v ?? ''))),
        const SizedBox(height: 12), Text(ref.read(dictProvider).t('orgApp.editor.affChangeNote'), style: PaType.hint),
        ExpandableSection(open: error != null, alignment: Alignment.topLeft, child: error == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: PaType.text(13, color: Pa.danger)))),
        const SizedBox(height: 16), PaButton('Salvează', block: true, busy: saving, onTap: saving ? null : () async {
          change(() { saving = true; error = null; });
          try { await _save({'university_domain': uniId, 'faculty_id': facultyId.isEmpty ? null : facultyId}); if (ctx.mounted) Navigator.pop(ctx); }
          catch (e) { if (ctx.mounted) change(() { saving = false; error = '$e'; }); }
        }),
      ]);
    }));
  }

  static String? _url(String value) {
    if (value.isEmpty) return null;
    final uri = Uri.tryParse(value);
    return uri != null && ['http', 'https'].contains(uri.scheme) && uri.host.contains('.') ? null : 'Introdu un URL http sau https valid.';
  }
  static String? _email(String value) => value.isEmpty || RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value) ? null : 'Email invalid';
  static final _peopleFields = [
    const ProfileField('name', 'Nume', required: true, maxLength: 100), const ProfileField('role', 'Rol', maxLength: 100),
    ProfileField('email', 'Email', maxLength: 255, validator: _email, keyboard: TextInputType.emailAddress),
    const ProfileField('phone', 'Telefon', maxLength: 25, keyboard: TextInputType.phone),
  ];

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final p = widget.profile;
    final actions = <(String, Future<void> Function())>[
      ('identity', _identity),
      ('about', () => _fields('about', const [ProfileField('bio', 'Descriere', lines: 6, maxLength: 5000), ProfileField('history', 'Povestea organizației', lines: 4, maxLength: 3000), ProfileField('volunteerOffer', 'Ce oferiți voluntarilor', lines: 4, maxLength: 2000)], values: {...p, 'volunteerOffer': p['volunteerOffer'] ?? p['volunteer_offer']})),
      ('media', _media), ('departments', () => showPaSheet<void>(context, title: 'Departamente', builder: (_) => const DepartmentEditor())),
      ('team', _team),
      ('affiliation', _affiliation),
      ('faq', () => _list('faq', 'Întrebări frecvente', [
        ProfileField('question', 'Întrebare', required: true, maxLength: 200, validator: (v) => v.length >= 3 ? null : 'Cel puțin 3 caractere'),
        ProfileField('answer', 'Răspuns', required: true, lines: 5, maxLength: 1000, validator: (v) => v.length >= 3 ? null : 'Cel puțin 3 caractere'),
      ])),
    ];
    _actions = actions;
    if (!_openedInitial && widget.initialSection != null) {
      _openedInitial = true;
      const aliases = {'basics': 'identity', 'people': 'team', 'contact': 'team'};
      final wanted = aliases[widget.initialSection] ?? widget.initialSection;
      final action = actions.where((a) => a.$1 == wanted).firstOrNull;
      if (action != null) WidgetsBinding.instance.addPostFrameCallback((_) async { if (mounted) { try { await action.$2(); } catch (e) { toast('$e', error: true); } } });
    }
    if (!widget.buttons) return _busy ? LinearProgressIndicator(value: _progress == null ? null : _progress! / 100) : const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_busy) LinearProgressIndicator(value: _progress == null ? null : _progress! / 100),
      for (final action in actions) Padding(padding: const EdgeInsets.only(bottom: 8), child: PaButton(
        d.t('orgApp.editor.sections.${action.$1}.0'), kind: PaBtnKind.soft, icon: 'edit', block: true, onTap: _busy ? null : () async {
          try { await action.$2(); } catch (e) { toast('$e', error: true); }
        },
      )),
    ]);
  }
}

Future<void> editLegalProfile(BuildContext context, Dict d) async {
  const keys = ['legal_name', 'legal_form', 'fiscal_code', 'association_register_no', 'registered_office', 'legal_rep_name', 'legal_rep_title', 'volunteer_coordinator', 'register_start_number'];
  final legal = asMap(await api.get('/api/volunteer-contracts/org/legal'));
  if (!context.mounted) return;
  await editProfileSection(context, title: d.t('orgApp.profile.legal'), values: legal, saveLabel: d.t('orgApp.profile.save'),
    fields: [for (final k in keys) ProfileField(k, d.t('orgApp.profile.legalFields.$k'), maxLength: 500,
      address: k == 'registered_office',
      keyboard: k == 'register_start_number' ? TextInputType.number : null,
      validator: k == 'register_start_number' ? (v) => v.isEmpty || (int.tryParse(v) != null && int.parse(v) > 0) ? null : 'Introdu un număr întreg pozitiv.' : null)],
    onSave: (changes) async { await api.put('/api/volunteer-contracts/org/legal', {
      for (final k in keys) k: k == 'register_start_number' ? int.tryParse(changes[k] ?? '') : (changes[k]?.isEmpty == true ? null : changes[k]),
      'registered_office_token': ?addressToken(changes['registered_office']),
    }); });
}

class DepartmentEditor extends StatefulWidget {
  const DepartmentEditor({super.key});
  @override
  State<DepartmentEditor> createState() => _DepartmentEditorState();
}
class _DepartmentEditorState extends State<DepartmentEditor> {
  List<Map<String, dynamic>>? _rows;
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });
  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }
  String? _error;
  @override
  void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final rows = asList(asMap(await api.get('/api/departments/org'))['departments']);
      if (mounted) setState(() { _rows = rows; _error = null; });
    } catch (e) { if (mounted) setState(() => _error = '$e'); }
  }
  Future<void> _edit([Map<String, dynamic>? row]) => editProfileSection(context, title: row == null ? 'Adaugă departament' : 'Editează departament', values: row ?? {}, saveLabel: 'Salvează',
    fields: [ProfileField('name', 'Nume', required: true, maxLength: 100, validator: (v) => v.length >= 2 ? null : 'Cel puțin 2 caractere'), const ProfileField('description', 'Descriere', lines: 4, maxLength: 2000), const ProfileField('roles', 'Roluri', lines: 3, maxLength: 2000), const ProfileField('expectations_benefits', 'Așteptări și beneficii', lines: 4, maxLength: 2000)],
    onSave: (changes) async { if (row == null) { await api.post('/api/departments', changes); } else { await api.patch('/api/departments/${row['id']}', changes); } await _load(); });
  Future<void> _archive(Map<String, dynamic> row) async {
    final yes = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(title: Text('Arhivezi ${row['name']}?'), actions: [PressScale(child: TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Anulează'))), PressScale(child: TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Arhivează')))]));
    if (yes != true || !mounted) return;
    _undo.remove(context, row['id'] as Object, message: 'Departament arhivat',
        onError: (e) { if (mounted) setState(() => _error = '$e'); },
        commit: () async { await api.delete('/api/departments/${row['id']}'); if (mounted) await _load(); });
  }
  @override
  Widget build(BuildContext context) {
    final visible = _undo.visible((_rows ?? <Map<String, dynamic>>[]).where((r) => r['is_active'] != false), (r) => r['id'] as Object);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_error != null) ...[Text(_error!), PressScale(child: TextButton(onPressed: _load, child: const Text('Reîncearcă')))],
      if (_rows == null && _error == null) const LinearProgressIndicator(),
      ExpandableSection(open: _rows != null && visible.isEmpty, alignment: Alignment.topLeft, child: const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Niciun departament activ.'))),
      AnimatedReorderList<Map<String, dynamic>>(items: visible, keyOf: (r) => r['id'] as Object, itemBuilder: (context, row) => Padding(padding: const EdgeInsets.only(bottom: 10), child: PaPressable(onTap: () => _edit(row), scale: .98, child: PaCard(pad: true, child: Row(children: [
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(str(row['name']), style: PaType.title),
          if (str(row['description']).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(str(row['description']), maxLines: 2, overflow: TextOverflow.ellipsis, style: PaType.sub)),
        ])),
        const SizedBox(width: 8),
        PressScale(child: IconButton(tooltip: 'Arhivează', onPressed: () => _archive(row), icon: const Icon(Icons.archive_outlined, color: Pa.b700))),
      ]))))),
      const SizedBox(height: 12), PaButton('Adaugă departament', icon: 'plus', block: true, onTap: () => _edit()),
    ]);
  }
}
