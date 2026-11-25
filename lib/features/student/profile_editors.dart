import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/media_upload.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import '../common/profile_editor.dart';
import '../common/profile_entries.dart';
import '../common/image_crop.dart';
import 'profile_model.dart';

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
  Future<void> _save(Map<String, dynamic> changes) async {
    await api.put(
      '/api/users/me',
      studentProfilePayload({...widget.profile, ...changes}),
    );
    await widget.onSaved();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_working) return;
    setState(() => _working = true);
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
        ProfileField('headline', d.t('profileWizard.basics.headline')),
        ProfileField(
          'bio',
          d.t('profileWizard.basics.bio'),
          lines: 6,
          maxLength: 5000,
        ),
        ProfileField('location', d.t('profileWizard.basics.location')),
      ],
      onSave: (changes) => _save({
        ...changes,
        'name': canRename
            ? '${changes['first_name']} ${changes['last_name']}'.trim()
            : str(p['name'], str(p['full_name'])),
      }),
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
            validator: (value) => RegExp(r'^\+?[0-9()\s.-]*$').hasMatch(value)
                ? null
                : d.t('profileEditors.required'),
          ),
        ],
      ],
      saveLabel: d.s('profile.save'),
      onSave: _save,
    );
  }

  Future<void> _links() async {
    final d = ref.read(dictProvider);
    const hosts = {
      'instagram': ['instagram.com'],
      'facebook': ['facebook.com', 'fb.com'],
      'tiktok': ['tiktok.com'],
      'linkedin': ['linkedin.com'],
    };
    await editProfileSection(
      context,
      title: d.s('profile.links'),
      values: asMap(widget.profile['social']),
      fields: [
        for (final network in hosts.keys)
          ProfileField(
            network,
            '${network[0].toUpperCase()}${network.substring(1)}',
            maxLength: 300,
            keyboard: TextInputType.url,
            validator: (value) {
              if (value.isEmpty) return null;
              final url = Uri.tryParse(value);
              final host =
                  url?.host.toLowerCase().replaceFirst(RegExp(r'^www\.'), '') ??
                  '';
              return url != null &&
                      ['http', 'https'].contains(url.scheme) &&
                      hosts[network]!.contains(host) &&
                      url.path.length > 1
                  ? null
                  : d.s('profile.socialInvalidOne', {'network': network});
            },
          ),
      ],
      saveLabel: d.s('profile.save'),
      onSave: (changes) => _save({
        'social': {
          for (final entry in changes.entries)
            if (entry.value.isNotEmpty) entry.key: entry.value,
        },
      }),
    );
  }

  Future<void> _entries(String kind) async {
    final d = ref.read(dictProvider);
    final values = asList(studentProfilePayload(widget.profile)[kind]);
    final fields = <ProfileField>[];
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
        ProfileField(
          'certificate',
          d.t('profileWizard.languages.certificate'),
          maxLength: 80,
        ),
      ]);
    } else {
      final education = kind == 'education';
      title = d.s(education ? 'profile.studies' : 'profile.experience');
      addLabel = d.t('profileWizard.${education ? 'edu' : 'exp'}.add');
      if (education) {
        universities = asList(
          asMap(await api.get('/api/university/dictionary'))['dictionary'],
        );
      }
      final degrees = asMap(d.node('profileWizard.edu.degreeOptions'));
      fields.addAll(
        education
            ? [
                ProfileField(
                  'school',
                  d.t('profileWizard.edu.school'),
                  required: true,
                  maxLength: 150,
                ),
                ProfileField(
                  'degree',
                  d.t('profileWizard.edu.degree'),
                  required: true,
                  maxLength: 150,
                  options: [
                    for (final entry in degrees.entries)
                      (entry.key, str(entry.value)),
                    for (final degree in values.map((row) => str(row['degree'])).toSet())
                      if (degree.isNotEmpty && !degrees.containsKey(degree)) (degree, degree),
                  ],
                ),
                ProfileField(
                  'faculty',
                  d.t('profileWizard.edu.faculty'),
                  maxLength: 150,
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
        ProfileField(
          'end',
          d.t('profileWizard.edu.end'),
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
    await editProfileEntries(
      context,
      title: title,
      entries: values,
      fields: fields,
      addLabel: addLabel,
      saveLabel: d.s('profile.save'),
      removeLabel: d.t('profileEditors.remove'),
      emptyLabel: d.s('profile.empty'),
      summary: (row) => [
        row['language'] ?? row['degree'] ?? row['role'],
        row['level'] ?? row['school'] ?? row['company'],
      ].where((v) => str(v).isNotEmpty).join(' · '),
      onSave: (rows) async {
        final normalized = [
          for (final row in rows)
            {
              ...row,
              if (kind != 'languages') 'is_ongoing': str(row['end']).isEmpty,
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
          if (university != null) {
            final faculty = asList(university['faculties'])
                .where((f) => str(f['name']) == str(ongoing?['faculty']))
                .firstOrNull;
            affiliation.addAll({
              'university_domain': university['domain'],
              'faculty_id': faculty?['id'],
            });
          }
        }
        await _save({kind: normalized, ...affiliation});
      },
    );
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
          TextButton(
            onPressed: _working
                ? null
                : () => _run(
                    () => _save({
                      'avatar_url': '',
                      'avatarUrl': '',
                      'avatarDataUrl': '',
                    }),
                  ),
            child: Text(d.t('profileWizard.basics.deleteAvatar')),
          ),
      ],
    );
  }
}
