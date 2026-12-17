import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/social.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/media_upload.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../common/profile_editor.dart';
import '../common/profile_entries.dart';
import '../common/image_crop.dart';
import '../auth/auth_ui.dart' show citiesProvider;
import 'profile_model.dart';
import '../../core/ui/motion.dart';

/// The student's section definitions; form/list/upload mechanics are shared across roles.
class StudentProfileEditors extends ConsumerStatefulWidget {
  const StudentProfileEditors({
    super.key,
    required this.profile,
    required this.onSaved,
    this.initialSection,
    this.buttons = true,
  });
  final Map<String, dynamic> profile;
  final Future<void> Function() onSaved;
  final String? initialSection;
  /// The list of "Edit …" buttons; off when the preview's pens open the editors instead.
  final bool buttons;
  @override
  ConsumerState<StudentProfileEditors> createState() => StudentProfileEditorsState();
}

class StudentProfileEditorsState extends ConsumerState<StudentProfileEditors> {
  // Removing the picture can be taken back for a few seconds (rule 13).
  final _undo = UndoableDelete<Object>();

  /// Opens the editor of a preview section (the web's ProfileSection names: `studies`, `photo`, …).
  void open(String section) {
    if (_working) return;
    if (section == 'photo') {
      _run(_photo);
    } else {
      _editSection(section == 'studies' ? 'education' : section);
    }
  }

  bool _working = false;
  int? _uploadProgress;
  bool _openedInitial = false;
  Future<void> _editSection(String section) => _run(() => switch (section) {
    'about' => _about(), 'contact' => _contact(), 'links' => _links(), _ => _entries(section),
  });
  /// page.tsx:490: a manual save says "Profil salvat!"; the 1.2 s autosave (page.tsx:229-246) stays silent.
  Future<void> _save(Map<String, dynamic> changes, {bool silent = false}) async {
    await api.put(
      '/api/users/me',
      studentProfilePayload({...widget.profile, ...changes}),
    );
    if (!silent) toast(ref.read(dictProvider).t('profileWizard.common.saved'), success: true);
    await widget.onSaved();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_working) return;
    if (mounted) setState(() => _working = true);
    try {
      await task();
    } catch (error) {
      toast('$error', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _working = false;
          _uploadProgress = null;
        });
      }
    }
  }

  Future<void> _photo() async {
    final file = await pickProfileImage(context);
    if (file == null) return;
    final d = ref.read(dictProvider);
    if (!isAcceptedImage(file.name)) {
      throw ApiError(d.t('profileWizard.common.selectImage'));
    }
    final url = await uploadImage(
      file,
      'avatar',
      onProgress: (value) {
        if (mounted) setState(() => _uploadProgress = value);
      },
    );
    await _save({'avatarDataUrl': url, 'avatarUrl': url, 'avatar_url': url});
  }

  Future<void> _about() async {
    final d = ref.read(dictProvider);
    final p = widget.profile;
    final names = str(
      p['name'],
      str(p['full_name']),
    ).trim().split(RegExp(r'\s+'));
    final lastChange = DateTime.tryParse(str(p['nameLastUpdatedAt']));
    final canRename =
        lastChange == null ||
        DateTime.now().difference(lastChange).inDays >= 30;
    // RomaniaCitySelect: the city comes from /api/cities (a city saved before stays selectable).
    List<(String, String)> cities = const [];
    try { cities = await ref.read(citiesProvider.future); } catch (_) {}
    final location = str(p['location']);
    if (location.isNotEmpty && !cities.any((c) => c.$1 == location)) cities = [(location, location), ...cities];
    if (!mounted) return;
    Map<String, dynamic> withName(Map<String, String> changes) => {
          ...changes,
          'name': canRename
              ? '${changes['first_name']} ${changes['last_name']}'.trim()
              : str(p['name'], str(p['full_name'])),
        };
    await editProfileSection(
      context,
      title: d.s('profile.about'),
      values: {
        ...p,
        'first_name': str(p['first_name']).isNotEmpty ? p['first_name'] : names.first,
        'last_name': str(p['last_name']).isNotEmpty ? p['last_name'] : names.skip(1).join(' '),
      },
      saveLabel: d.s('profile.save'),
      fields: [
        ProfileField(
          'first_name',
          d.isEn ? 'First name' : 'Prenume',
          required: true,
          maxLength: 100,
          enabled: canRename,
        ),
        ProfileField(
          'last_name',
          d.isEn ? 'Last name' : 'Nume',
          required: true,
          maxLength: 100,
          enabled: canRename,
        ),
        // page.tsx:752-775: marked required (*), not blocking the save.
        ProfileField('headline', '${d.t('profileWizard.basics.headline')} *'),
        ProfileField(
          'bio',
          '${d.t('profileWizard.basics.bio')} *',
          lines: 6,
          maxLength: 5000,
        ),
        if (cities.isNotEmpty)
          ProfileField('location', '${d.t('profileWizard.basics.location')} *', options: cities)
        else
          ProfileField('location', '${d.t('profileWizard.basics.location')} *'),
      ],
      // The web's name notes: the 30-day rule, the CV link the new name gives (POST /api/cv/me/slug-preview), or the lock.
      footer: (values) => _NameNotes(
        saved: names.join(' ').trim(),
        name: '${values['first_name'] ?? ''} ${values['last_name'] ?? ''}'.trim(),
        canRename: canRename,
        daysLeft: lastChange == null ? 0 : (30 - DateTime.now().difference(lastChange).inDays).clamp(1, 30),
      ),
      onSave: (changes) => _save(withName(changes)),
      // A name change waits for Save: the backend allows one every 30 days.
      onAutosave: (changes) async {
        final next = withName(changes);
        if (next['name'] != str(p['name'], str(p['full_name'])).trim()) return;
        await _save(next, silent: true);
      },
    );
  }

  Future<void> _contact() async {
    final d = ref.read(dictProvider);
    final data = asMap(await api.get('/api/university/phone-country-codes'));
    final countries = asList(data['phoneCountryCodes']);
    if (!mounted) return;
    final options = [
      for (final country in countries)
        (
          str(country['country_iso2']),
          '${country[d.isEn ? 'country_name_en' : 'country_name_ro']} (${country['calling_code']})',
        ),
    ];
    final defaults = countries
        .where((c) => truthy(c['is_default']))
        .firstOrNull;
    await editProfileSection(
      context,
      title: d.s('profile.contact'),
      values: {
        ...widget.profile,
        for (final field in [
          'mobile_phone_country_iso2',
          'landline_phone_country_iso2',
        ])
          field: str(widget.profile[field]).isEmpty
              ? str(defaults?['country_iso2'])
              : widget.profile[field],
      },
      fields: [
        for (final kind in ['mobile', 'landline']) ...[
          ProfileField(
            '${kind}_phone_country_iso2',
            d.t('profileWizard.basics.phonePrefixPlaceholder'),
            options: options,
          ),
          ProfileField(
            '${kind}_phone',
            d.t(
              'profileWizard.basics.${kind == 'mobile' ? 'mobilePhone' : 'landlinePhone'}',
            ),
            maxLength: 32,
            keyboard: TextInputType.phone,
            // No client check, as on the web: the server answers with the field's message.
          ),
        ],
      ],
      saveLabel: d.s('profile.save'),
      onSave: _save,
      onAutosave: (changes) => _save(changes, silent: true),
    );
  }

  Future<void> _links() async {
    final d = ref.read(dictProvider);
    // backend/src/shared/utils/socialLinks.js:12-18: the accepted hosts of each network.
    final hosts = {
      'instagram': [RegExp(r'^(www\.)?instagram\.com$')],
      'facebook': [RegExp(r'^(www\.|m\.)?facebook\.com$'), RegExp(r'^(www\.)?fb\.com$')],
      'tiktok': [RegExp(r'^(www\.|vm\.|vt\.)?tiktok\.com$')],
      'linkedin': [RegExp(r'^(www\.|[a-z]{2}\.)?linkedin\.com$')],
    };
    const labels = {'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok', 'linkedin': 'LinkedIn'};
    String? check(String network, String value) {
      if (value.isEmpty) return null;
      final invalid = d.s('profile.socialInvalidOne', {'network': labels[network]});
      if (value.length > 300 || RegExp(r'[\s\\\x00-\x1f\x7f]').hasMatch(value)) return invalid;
      final url = Uri.tryParse(value);
      if (url == null || !['http', 'https'].contains(url.scheme) || url.userInfo.isNotEmpty || url.hasPort) return invalid;
      final host = url.host.toLowerCase().replaceFirst(RegExp(r'\.$'), '');
      if (!hosts[network]!.any((h) => h.hasMatch(host))) return invalid;
      final path = url.path.replaceFirst(RegExp(r'/+$'), '');
      if (path.isEmpty) return invalid;
      if (path == '/profile.php' && !(host.endsWith('facebook.com') && RegExp(r'^\d{1,30}$').hasMatch(url.queryParameters['id'] ?? ''))) return invalid;
      return null;
    }
    Map<String, dynamic> social(Map<String, String> changes) => {
          'social': {
            for (final entry in changes.entries)
              if (entry.value.isNotEmpty) entry.key: entry.key == 'instagram' ? instagramLink(entry.value) : entry.value,
          },
        };
    await editProfileSection(
      context,
      title: d.s('profile.links'),
      values: {...asMap(widget.profile['social']), 'instagram': instagramHandle(str(asMap(widget.profile['social'])['instagram']))},
      fields: [
        for (final network in hosts.keys)
          ProfileField(
            network,
            labels[network]!,
            maxLength: 300,
            keyboard: TextInputType.url,
            validator: (value) => check(network, network == 'instagram' ? instagramLink(value) : value),
          ),
      ],
      saveLabel: d.s('profile.save'),
      onSave: (changes) => _save(social(changes)),
      onAutosave: (changes) => _save(social(changes), silent: true),
    );
  }

  Future<void> _entries(String kind) async {
    final d = ref.read(dictProvider);
    var values = asList(studentProfilePayload(widget.profile)[kind]);
    final fields = <ProfileField>[];
    Map<String, dynamic> Function(List<Map<String, dynamic>>)? newEntry;
    String Function(String code) degreeLabel = (code) => code;
    String title, addLabel;
    List<Map<String, dynamic>> universities = [];
    List<Map<String, dynamic>> languageCatalog = [];
    String? dateError(String value) {
      if (value.isEmpty) return null;
      final date = DateTime.tryParse(value.length == 7 ? '$value-01' : value);
      return date != null && date.toIso8601String().startsWith(value)
          ? null
          : (d.isEn ? 'Use YYYY-MM-DD' : 'Folosește AAAA-LL-ZZ');
    }

    if (kind == 'languages') {
      title = d.s('profile.languages');
      addLabel = d.t('profileWizard.languages.add');
      languageCatalog = asList(
        asMap(await api.get('/api/university/languages'))['languages'],
      );
      final names = <String>{
        for (final row in languageCatalog)
          str(row[d.isEn ? 'name_en' : 'name_ro'], str(row['name'])),
        for (final row in values) str(row['language']),
      }..remove('');
      fields.addAll([
        ProfileField(
          'language',
          d.t('profileWizard.languages.language'),
          required: true,
          maxLength: 40,
          options: [for (final name in names) (name, name)],
        ),
        ProfileField(
          'level',
          d.t('profileWizard.languages.level'),
          required: true,
          options: [
            for (final level in ['native', 'C2', 'C1', 'B2', 'B1', 'A2', 'A1'])
              (level, d.t('profileWizard.languages.levels.$level')),
          ],
        ),
        // ProfileEditors.tsx:443-446: the first language starts as native, the next ones as B1.
        ProfileField(
          'certificate',
          d.t('profileWizard.languages.certificate'),
          maxLength: 80,
        ),
      ]);
      newEntry = (rows) => {'level': rows.isEmpty ? 'native' : 'B1'};
    } else {
      final education = kind == 'education';
      title = d.s(education ? 'profile.studies' : 'profile.experience');
      addLabel = d.t('profileWizard.${education ? 'edu' : 'exp'}.add');
      List<Map<String, dynamic>> degreeCatalog = [];
      if (education) {
        final loaded = await Future.wait([
          api.get('/api/university/dictionary'),
          api.get('/api/university/education-degrees').catchError((_) => <String, dynamic>{}),
        ]);
        universities = asList(asMap(loaded[0])['dictionary']);
        degreeCatalog = asList(asMap(loaded[1])['degrees']);
      }
      // ProfileEditors.tsx:139-146: the degree catalog of the API (the dictionary's list while it is unavailable).
      final degrees = degreeCatalog.isNotEmpty
          ? [for (final g in degreeCatalog) (str(g['code']), str(g[d.isEn ? 'name_en' : 'name_ro'], str(g['code'])))]
          : [for (final e in asMap(d.node('profileWizard.edu.degreeOptions')).entries) (e.key, str(e.value))];
      degreeLabel = (code) => degrees.where((g) => g.$1 == code).firstOrNull?.$2 ?? code;
      const other = 'other';
      Map<String, dynamic>? universityNamed(String? name) => universities.where((u) => str(u['name']) == name).firstOrNull;
      List<(String, String)> faculties(String? school) => [
            for (final f in asList(universityNamed(school)?['faculties'])) (str(f['name']), str(f['name'])),
          ];
      if (education) {
        // ProfileEditors.tsx:179-183: a value outside the catalogs shows as "other" with its text.
        values = [
          for (final row in values)
            () {
              final school = str(row['school']);
              final schoolPick = school.isEmpty ? '' : (universities.isEmpty || universityNamed(school) != null ? school : other);
              final degree = str(row['degree']);
              final faculty = str(row['faculty']);
              return {
                ...row,
                'school_pick': universities.isEmpty && school.isNotEmpty ? other : schoolPick,
                'degree_pick': degree.isEmpty ? '' : (degrees.any((g) => g.$1 == degree) ? degree : other),
                'faculty_pick': faculty.isEmpty || schoolPick == other ? '' : (faculties(school).any((f) => f.$1 == faculty) ? faculty : other),
              };
            }(),
        ];
        // page.tsx:599-602: a new study starts with the student's verified university (ongoing if none is).
        final verified = truthy(widget.profile['is_verified_student'])
            ? universities.where((u) => str(u['domain']).isNotEmpty && str(u['domain']) == str(widget.profile['university_domain'])).firstOrNull
            : null;
        newEntry = (rows) {
          final name = str(verified?['name']);
          if (name.isEmpty || rows.any((r) => str(r['school']) == name)) return const {};
          return {'school': name, 'school_pick': name, 'is_ongoing': rows.any((r) => r['is_ongoing'] == true || r['is_ongoing'] == 'true') ? '' : 'true'};
        };
      }
      fields.addAll(
        education
            ? [
                // ProfileEditors.tsx:190-279: university, degree and faculty from the catalogs, or "other" and a text.
                ProfileField(
                  'school_pick',
                  d.t('profileWizard.edu.school'),
                  required: true,
                  optionsFor: (_) => [
                    for (final u in universities) (str(u['name']), str(u['name'])),
                    (other, d.t('profileEditors.other')),
                  ],
                  onPicked: (v) => {'school': v == other ? '' : v, 'faculty': '', 'faculty_pick': ''},
                ),
                ProfileField(
                  'school',
                  d.t('profileEditors.universityOtherLabel'),
                  required: true,
                  maxLength: 150,
                  visibleWhen: (v) => v['school_pick'] == other,
                ),
                ProfileField(
                  'degree_pick',
                  d.t('profileWizard.edu.degree'),
                  required: true,
                  options: [...degrees, (other, d.t('profileWizard.edu.degreeOther'))],
                  onPicked: (v) => {'degree': v == other ? '' : v},
                ),
                ProfileField(
                  'degree',
                  d.t('profileWizard.edu.degreeOtherLabel'),
                  required: true,
                  maxLength: 150,
                  visibleWhen: (v) => v['degree_pick'] == other,
                ),
                ProfileField(
                  'faculty_pick',
                  d.t('profileWizard.edu.faculty'),
                  required: true,
                  optionsFor: (v) => [...faculties(v['school_pick']), (other, d.t('profileEditors.other'))],
                  visibleWhen: (v) => v['school_pick'] != other,
                  enabledWhen: (v) => (v['school_pick'] ?? '').isNotEmpty,
                  onPicked: (v) => {'faculty': v == other ? '' : v},
                ),
                ProfileField(
                  'faculty',
                  d.t('profileEditors.facultyOtherLabel'),
                  required: true,
                  maxLength: 150,
                  visibleWhen: (v) => v['school_pick'] == other || v['faculty_pick'] == other,
                ),
              ]
            : [
                ProfileField(
                  'role',
                  d.t('profileWizard.exp.role'),
                  required: true,
                  maxLength: 150,
                ),
                ProfileField(
                  'company',
                  d.t('profileWizard.exp.company'),
                  required: true,
                  maxLength: 150,
                ),
              ],
      );
      fields.addAll([
        ProfileField(
          'start',
          d.t('profileWizard.edu.start'),
          required: true,
          maxLength: 10,
          keyboard: TextInputType.datetime,
          validator: dateError,
        ),
        // ProfileEditors.tsx: "Studii în curs" / "Încă lucrez aici" hides the end date; otherwise the end is required.
        ProfileField('is_ongoing', d.t(education ? 'profileWizard.edu.ongoing' : 'profileWizard.exp.ongoing'), toggle: true),
        ProfileField(
          'end',
          d.t('profileWizard.edu.end'),
          required: true,
          hideWhen: 'is_ongoing',
          maxLength: 10,
          keyboard: TextInputType.datetime,
          validator: dateError,
        ),
        ProfileField(
          'details',
          d.t('profileWizard.edu.details'),
          lines: 4,
          maxLength: 1000,
        ),
      ]);
    }
    if (!mounted) return;
    Future<void> persist(List<Map<String, dynamic>> rows, {bool silent = false}) =>
        _persistEntries(kind, rows, languageCatalog, universities, silent: silent);
    await editProfileEntries(
      context,
      title: title,
      entries: values,
      fields: fields,
      addLabel: addLabel,
      saveLabel: d.s('profile.save'),
      removeLabel: d.t('profileEditors.remove'),
      emptyLabel: d.s('profile.empty'),
      newEntry: newEntry,
      summary: (row) => [
        row['language'] ?? (row['degree'] == null ? null : degreeLabel(str(row['degree']))) ?? row['role'],
        row['level'] ?? row['school'] ?? row['company'],
      ].where((v) => str(v).isNotEmpty).join(' · '),
      onSave: (rows) => persist(rows),
      onAutosave: (rows) => persist(rows, silent: true),
    );
  }

  Future<void> _persistEntries(String kind, List<Map<String, dynamic>> rows, List<Map<String, dynamic>> languageCatalog,
      List<Map<String, dynamic>> universities, {bool silent = false}) async {
        final d = ref.read(dictProvider);
        final normalized = [
          for (final row in rows)
            {
              ...row,
              // Ticked, or (an entry saved before the toggle existed) without an end date.
              if (kind != 'languages') 'is_ongoing': row['is_ongoing'] == true || row['is_ongoing'] == 'true' || str(row['end']).isEmpty,
              if (kind != 'languages' && (row['is_ongoing'] == true || row['is_ongoing'] == 'true')) 'end': '',
            },
        ];
        for (final row in normalized) {
          if (kind == 'languages') {
            final language = str(row['language']).toLowerCase();
            final match = languageCatalog.where((entry) => [entry['code'], entry['name_ro'], entry['name_en']].any((value) => str(value).toLowerCase() == language)).firstOrNull;
            if (match != null) { row['language_id'] = match['id']; row['language'] = match['name_en']; }
          }
          if (str(row['end']).isNotEmpty &&
              str(row['end']).compareTo(str(row['start'])) < 0) {
            throw ApiError(
              d.isEn
                  ? 'The end must follow the start.'
                  : 'Sfârșitul trebuie să fie după început.',
            );
          }
        }
        final affiliation = <String, dynamic>{};
        if (kind == 'education') {
          final ongoing = normalized
              .where((r) => r['is_ongoing'] == true)
              .firstOrNull;
          final university = universities
              .where((u) => str(u['name']) == str(ongoing?['school']))
              .firstOrNull;
          // profile.utils.tsx deriveAffiliation: a verified student's university stays the verified one.
          final locked = truthy(widget.profile['is_verified_student']) &&
              university != null && str(university['domain']) != str(widget.profile['university_domain']);
          if (university != null && str(university['domain']).isNotEmpty && !locked) {
            final faculty = asList(university['faculties'])
                .where((f) => str(f['name']) == str(ongoing?['faculty']))
                .firstOrNull;
            affiliation.addAll({
              'university_domain': university['domain'],
              'faculty_id': faculty?['id'] ?? (str(university['domain']) == str(widget.profile['university_domain']) ? widget.profile['faculty_id'] : null),
            });
          }
        }
        await _save({kind: normalized, ...affiliation}, silent: silent);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    if (!_openedInitial && const ['about', 'education', 'experience', 'languages', 'contact', 'links'].contains(widget.initialSection)) {
      _openedInitial = true;
      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _editSection(widget.initialSection!); });
    }
    if (!widget.buttons) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final section in [
          ('about', d.s('profile.about')),
          ('education', d.s('profile.studies')),
          ('experience', d.s('profile.experience')),
          ('languages', d.s('profile.languages')),
          ('contact', d.s('profile.contact')),
          ('links', d.s('profile.links')),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: PaButton(
              d.s('profile.editSection', {'section': section.$2}),
              icon: 'edit',
              kind: PaBtnKind.soft,
              onTap: _working
                  ? null
                  : () => _editSection(section.$1),
            ),
          ),
        PaButton(
          _uploadProgress == null
              ? d.s('profile.changePhoto')
              : '${_uploadProgress!}%',
          icon: 'user',
          kind: PaBtnKind.soft,
          busy: _working && _uploadProgress != null,
          onTap: _working ? null : () => _run(_photo),
        ),
        if (str(
          widget.profile['avatar_url'],
          str(
            widget.profile['avatarDataUrl'],
            str(widget.profile['avatarUrl']),
          ),
        ).isNotEmpty)
          PressScale(enabled: !_working, child: TextButton(
            onPressed: _working
                ? null
                : () => _undo.remove(context, 'avatar', message: d.t('profileWizard.basics.deleteAvatar'),
                    commit: () => _run(() => _save({'avatar_url': '', 'avatarUrl': '', 'avatarDataUrl': ''}))),
            child: Text(d.t('profileWizard.basics.deleteAvatar')),
          )),
      ],
    );
  }
}


/// Under the name fields (app/(student)/app/profile): the notice while the name changes, the CV link the new
/// name would get (amber when someone already has that name), and the 30-day lock.
class _NameNotes extends ConsumerStatefulWidget {
  const _NameNotes({required this.saved, required this.name, required this.canRename, required this.daysLeft});
  final String saved, name;
  final bool canRename;
  final int daysLeft;
  @override
  ConsumerState<_NameNotes> createState() => _NameNotesState();
}

class _NameNotesState extends ConsumerState<_NameNotes> {
  Timer? _timer;
  ({String name, String slug, bool taken})? _preview;

  @override
  void initState() { super.initState(); _schedule(); }

  @override
  void didUpdateWidget(_NameNotes old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) _schedule();
  }

  void _schedule() {
    _timer?.cancel();
    final next = widget.name;
    if (!widget.canRename || next.isEmpty || next == widget.saved) return;
    _timer = Timer(const Duration(milliseconds: 500), () async {
      try {
        final r = asMap(await api.post('/api/cv/me/slug-preview', {'name': next}));
        if (mounted) setState(() => _preview = (name: next, slug: str(r['slug']), taken: truthy(r['taken'])));
      } catch (_) {}
    });
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    final help = PaType.text(13, color: Pa.muted, height: 1.5);
    final changed = widget.name != widget.saved;
    final preview = _preview != null && _preview!.name == widget.name && changed ? _preview : null;
    final link = preview == null ? '' : 'cvisor.ro/cv/${preview.slug}';
    final children = <Widget>[
      if (widget.canRename && changed) Text('${d.t('studentProfilePage.nameChangeNotice')} ${d.s('profile.nameLinkNotice')}', style: help),
      if (preview != null) preview.taken
          ? PaNote(d.s('profile.nameTaken', {'name': widget.name, 'link': link}), tone: PaNoteTone.amber)
          : Text(d.s('profile.nameLink', {'link': link}), style: help),
      if (!widget.canRename) PaNote(d.t('studentProfilePage.nameChangeLockedNotice', {
        'days': d.t(widget.daysLeft == 1 ? 'common.dayCount' : 'common.dayCountPlural', {'count': widget.daysLeft}),
      }), tone: PaNoteTone.amber),
    ];
    return AnimatedSize(
      duration: Motion.of(context, Motion.base),
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      clipBehavior: Clip.none,
      child: children.isEmpty
          ? const SizedBox.shrink()
          : Padding(padding: const EdgeInsets.only(bottom: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, c) in children.indexed) Padding(padding: EdgeInsets.only(top: i == 0 ? 0 : 8), child: c),
            ])),
    );
  }
}
