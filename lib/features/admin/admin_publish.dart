import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/address_field.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle;
import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/numbers.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../common/banner_frame.dart';
import 'admin_home.dart' show refreshSignals;
import 'admin_media.dart';
import 'admin_publish_for.dart';
import 'ak_kit.dart';
import '../../core/ui/widgets.dart' show cssBorder;
import '../../core/ui/motion.dart';

// app/(admin)/admin/publish: posting for an organization (?org=), or editing any event (?id=), in steps.

const _typeChoices = [
  (
    'autodezvoltare',
    'Autodezvoltare',
    'Înscriere, prezență prin QR, intră în CV.',
  ),
  ('petrecere', 'Petrecere', 'Cu înscriere sau link de bilete.'),
  ('anunt', 'Anunț', 'O noutate a organizației, fără înscriere.'),
];
const _types = ['petrecere', 'autodezvoltare', 'recrutare', 'anunt', 'sedinta'];
String _typeLabel(String t) => switch (t) {
  'recrutare' => 'Recrutare voluntari',
  'sedinta' => 'Ședință',
  _ => _typeChoices.where((c) => c.$1 == t).map((c) => c.$2).firstOrNull ?? '',
};
const _minDescription = 50;
List<String> _tagList(String t) =>
    t.split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).toList();

/// presetFor: the type's roles, no tags, no location.
Map<String, dynamic> _preset(String type) {
  final base = {
    'title': '',
    'deadline': '',
    'type': 'anunt',
    'available_spots': '',
    'price': '0',
    'location': '',
    'description': '',
    'banner_image': '',
    'banner_original': '',
    'promo_video': '',
    'tags': '',
    'cta_url': '',
    'duration_hours': '',
    'recruiting_roles': <String>['participant'],
    'competency_group_ids': <int>[],
  };
  if (type == 'recrutare') {
    return {
      ...base,
      'type': 'recrutare',
      'recruiting_roles': <String>['volunteer'],
    };
  }
  if (type == 'anunt') return {...base, 'recruiting_roles': <String>[]};
  return {
    ...base,
    'type': type,
    'duration_hours': type == 'petrecere' ? '' : '2',
    'recruiting_roles': <String>['participant'],
  };
}

String _d10(Object? v) => v == null ? '' : '$v'.split('T').first;

class AdminPublishScreen extends ConsumerStatefulWidget {
  const AdminPublishScreen({super.key, this.editId, this.orgId, this.type});
  final String? editId, orgId, type;
  @override
  ConsumerState<AdminPublishScreen> createState() => _AdminPublishScreenState();
}

class _AdminPublishScreenState extends ConsumerState<AdminPublishScreen> {
  // A removed draft row can be put back for a few seconds (rule 13).
  final _undo = UndoableDelete<Object>();

  late Map<String, dynamic> _f = _preset(
    _types.contains(widget.type) ? widget.type! : 'autodezvoltare',
  );
  List<({TextEditingController time, TextEditingController title})> _agenda =
      [];
  List<({TextEditingController q, TextEditingController a})> _faq = [];
  final Map<String, TextEditingController> _c = {};
  late int _step = widget.editId != null ? 1 : 0;
  bool _busy = false, _showAgenda = false, _showFaq = false;
  late bool _loaded = widget.editId == null && widget.orgId == null;
  /// Whose name the event carries: the organization posted for, or the edited event's owner.
  String _publisher = '', _orgAvatar = '';
  bool _orgVerified = false, _eventsFailed = false;
  List<Map<String, dynamic>>? _orgEvents;
  int _orgTotal = 0;
  bool get _blocked => widget.orgId != null && !_orgVerified;
  String _loadError = '';
  List<String> _cities = [];
  int? _bannerProgress, _promoProgress;

  TextEditingController _ctl(String k) => _c.putIfAbsent(
    k,
    () =>
        TextEditingController(text: str(_f[k]))
          ..addListener(() => _f[k] = _c[k]!.text),
  );

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    _agenda = [_agendaRow('', '')];
    _faq = [_faqRow('', '')];
    api
        .get('/api/cities')
        .then((r) {
          if (mounted) {
            setState(
              () => _cities = [
                for (final c in asList(asMap(r)['cities'])) str(c['name']),
              ],
            );
          }
        })
        .catchError((_) {});
    if (widget.editId != null) {
      _loadEdit();
    } else if (widget.orgId != null) {
      _loadOrg();
      _loadOrgEvents();
    }
  }

  Future<void> _loadOrg() async {
    try {
      final u = asMap(await api.get('/api/admin/users/${widget.orgId}/profile'));
      if (!mounted) return;
      if (u['role'] != 'organization') {
        setState(() => _loadError = 'Contul ales nu este al unei organizații.');
        return;
      }
      final p = asMap(u['profileData']);
      setState(() {
        _publisher = str(p['name']).isNotEmpty ? str(p['name']) : str(u['full_name']);
        _orgAvatar = str(p['avatar_url']);
        _orgVerified = truthy(p['is_verified']);
        _loaded = true;
      });
    } catch (e) {
      if (mounted) setState(() => _loadError = errMsg(e, 'Nu am putut încărca organizația.'));
    }
  }

  Future<void> _loadOrgEvents() async {
    if (_eventsFailed) setState(() => _eventsFailed = false);
    try {
      final r = asMap(await api.get('/api/admin/opportunities', {'orgId': widget.orgId, 'limit': 100}));
      if (mounted) {
        setState(() {
          _orgEvents = asList(r['items']);
          _orgTotal = toInt(r['total'], _orgEvents!.length);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _eventsFailed = true);
    }
  }

  ({TextEditingController time, TextEditingController title}) _agendaRow(
    String a,
    String b,
  ) => (
    time: TextEditingController(text: a),
    title: TextEditingController(text: b),
  );
  ({TextEditingController q, TextEditingController a}) _faqRow(
    String a,
    String b,
  ) => (q: TextEditingController(text: a), a: TextEditingController(text: b));

  Future<void> _loadEdit() async {
    try {
      final o = asMap(
        await api.get('/api/admin/users/opportunities/${widget.editId}'),
      );
      final agenda = [
        for (final i in (o['agenda'] is List ? o['agenda'] as List : const []))
          i is String
              ? ('', i)
              : (
                  str(asMap(i)['time']),
                  str(asMap(i)['title'] ?? asMap(i)['text']),
                ),
      ].where((x) => x.$1.isNotEmpty || x.$2.isNotEmpty).toList();
      final faq = [
        for (final i in (o['faq'] is List ? o['faq'] as List : const []))
          i is String
              ? ('', i)
              : (
                  str(asMap(i)['question']),
                  str(asMap(i)['answer'] ?? asMap(i)['text']),
                ),
      ].where((x) => x.$1.isNotEmpty || x.$2.isNotEmpty).toList();
      final tags = o['tags'] is List
          ? (o['tags'] as List).take(2).join(', ')
          : str(o['tags']);
      if (!mounted) return;
      setState(() {
        _publisher = str(o['orgName'] ?? o['organization_name'] ?? o['org_name'], 'CVISOR');
        _f = {
          'title': str(o['title']),
          'deadline': _d10(o['deadline']),
          'type': str(o['type'], 'anunt'),
          'available_spots': toInt(o['available_spots']) > 0
              ? '${o['available_spots']}'
              : '',
          'price': toDouble(o['price']) > 0 ? '${o['price']}' : '0',
          'location': str(o['location']),
          'city': str(o['city']),
          'description': str(o['description']),
          'banner_image': str(o['banner_image']),
          'banner_original': str(o['banner_original']),
          'promo_video': str(o['promo_video']),
          'tags': tags,
          'cta_url': str(o['cta_url']),
          'audience': o['audience'],
          'announcement_category': str(o['announcement_category']),
          // The API sends a decimal string ("2.00"): toInt would read it as 0 and the edit would clear the hours (utils.ts:139).
          'duration_hours': toDouble(o['duration_hours']) > 0
              ? '${o['duration_hours']}'
              : '',
          'recruiting_roles': o['recruiting_roles'] is List
              ? [for (final r in o['recruiting_roles']) '$r']
              : ['participant'],
          'competency_group_ids': o['competency_group_ids'] is List
              ? [for (final r in o['competency_group_ids']) toInt(r)]
              : <int>[],
          // utils.ts:142-144: an event saved before it had its own day keeps the deadline as its day.
          'event_start_date': str(o['event_start_date']).isNotEmpty
              ? _d10(o['event_start_date'])
              : !truthy(o['is_program']) && (o['type'] == 'autodezvoltare' || o['type'] == 'petrecere') && str(o['deadline']).isNotEmpty
                  ? _d10(o['deadline'])
                  : '',
          'event_end_date': _d10(o['event_end_date']),
          'is_program': truthy(o['is_program']),
        };
        for (final c in _c.values) {
          c.dispose();
        }
        _c.clear();
        if (agenda.isNotEmpty) {
          _agenda = [for (final a in agenda) _agendaRow(a.$1, a.$2)];
        }
        if (faq.isNotEmpty) _faq = [for (final a in faq) _faqRow(a.$1, a.$2)];
        _showAgenda = agenda.isNotEmpty;
        _showFaq = faq.isNotEmpty;
        _loaded = true;
      });
    } catch (e) {
      if (mounted) {
        setState(
          () => _loadError = errMsg(e, 'Nu am putut încărca oportunitatea.'),
        );
      }
    }
  }

  @override
  void dispose() {
    _undo.dispose();
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  String get _type => str(_f['type']);
  bool get _isAnn => _type == 'anunt';
  bool get _isRec => _type == 'recrutare';
  bool get _isParty => _type == 'petrecere';
  bool get _isDev => _type == 'autodezvoltare';
  List<String> get _steps => _isAnn
      ? ['Ce publici', 'Când și unde', 'Despre', 'Previzualizare și publicare']
      : [
          'Ce publici',
          'Când și unde',
          'Despre',
          'Cine participă',
          'Previzualizare și publicare',
        ];
  int get _last => _steps.length - 1;
  bool get _program => _f['is_program'] == true;
  /// opportunity.ts hasEventDay: a one-day workshop or party has its own day; the deadline only closes sign-ups.
  bool get _oneDay => !_program && (_type == 'autodezvoltare' || _type == 'petrecere');

  void _set(String k, Object? v) => setState(() => _f[k] = v);

  void _pickType(String next) {
    if (next == _type) return;
    final keep = {
      for (final k in [
        'title',
        'description',
        'city',
        'location',
        'banner_image',
        'banner_original',
        'promo_video',
        'cta_url',
      ])
        k: _f[k],
    };
    setState(() {
      _f = {..._preset(next), ...keep};
      for (final c in _c.values) {
        c.dispose();
      }
      _c.clear();
    });
  }

  String? _problem(int i) {
    if (i == 1) {
      if (str(_f['title']).trim().length < 3) {
        return 'Scrie un titlu de cel puțin 3 caractere.';
      }
      if (_oneDay && str(_f['event_start_date']).isEmpty) {
        return 'Alege data evenimentului.';
      }
      if (str(_f['deadline']).isEmpty) {
        return _isAnn ? 'Alege până când e vizibil anunțul.' : _oneDay ? 'Alege până când se pot înscrie.' : 'Alege data.';
      }
      if (_oneDay && _d10(_f['deadline']).compareTo(_d10(_f['event_start_date'])) > 0) {
        return 'Înscrierile trebuie să se închidă cel târziu în ziua evenimentului.';
      }
      if (_program &&
          (str(_f['event_start_date']).isEmpty ||
              str(_f['event_end_date']).isEmpty)) {
        return 'Alege prima și ultima zi a programului.';
      }
      if (_program && _d10(_f['event_end_date']).compareTo(_d10(_f['event_start_date'])) <= 0) {
        return 'Programul trebuie să se termine după prima zi.';
      }
      if (_program && _d10(_f['deadline']).compareTo(_d10(_f['event_end_date'])) > 0) {
        return 'Înscrierile trebuie să se închidă cel târziu în ultima zi a programului.';
      }
      // An event already published keeps its past dates when it is corrected.
      if (widget.editId == null && _d10(_f['deadline']).compareTo(todayIso()) < 0) {
        return 'Data limită nu poate fi în trecut.';
      }
      final hours = eventNumbersProblem(price: '', spots: '', hours: _isDev ? str(_f['duration_hours']) : '');
      if (hours != null) return hours;
    }
    if (i == 2) {
      if (str(_f['description']).trim().length < _minDescription) {
        return 'Descrierea are nevoie de minimum $_minDescription de caractere.';
      }
      if (_tagList(str(_f['tags'])).length > 2) return 'Cel mult 2 etichete.';
      final url = str(_f['cta_url']).trim();
      if (url.isNotEmpty &&
          !RegExp(r'^https?://', caseSensitive: false).hasMatch(url)) {
        return 'Linkul trebuie să înceapă cu https://.';
      }
    }
    if (i == 3 && !_isAnn) {
      if ((_f['recruiting_roles'] as List).isEmpty) return 'Alege cine se poate înscrie.';
      return eventNumbersProblem(price: str(_f['price']), spots: str(_f['available_spots']), hours: '');
    }
    return null;
  }

  void _next() {
    final issue = _problem(_step);
    if (issue != null) {
      toast(issue, error: true);
      return;
    }
    setState(() => _step = (_step + 1).clamp(0, _last));
  }

  Map<String, dynamic> _payload() {
    final ann = _isAnn;
    num? n(String k) => parseNumber(_f[k]);
    String? s(String k) => str(_f[k]).trim().isEmpty ? null : str(_f[k]).trim();
    return {
      'title': str(_f['title']).trim(),
      'type': _type,
      'description': str(_f['description']).trim(),
      'location': s('location'),
      'locationToken': ?addressToken(str(_f['location'])),
      if (str(_f['city']).isNotEmpty) 'city': _f['city'],
      'deadline': s('deadline'),
      'duration_hours': ann ? null : n('duration_hours'),
      'available_spots': ann ? null : n('available_spots'),
      'price': ann ? 0 : (n('price') ?? 0),
      'banner_image': s('banner_image'),
      'banner_original': s('banner_original'),
      'promo_video': s('promo_video'),
      'tags': _tagList(str(_f['tags'])).take(2).toList(),
      'agenda': [
        for (final a in _agenda)
          if (a.time.text.trim().isNotEmpty || a.title.text.trim().isNotEmpty)
            {'time': a.time.text, 'title': a.title.text},
      ],
      'faq': [
        for (final a in _faq)
          if (a.q.text.trim().isNotEmpty || a.a.text.trim().isNotEmpty)
            {'question': a.q.text, 'answer': a.a.text},
      ],
      'cta_url': s('cta_url'),
      if (!ann && _f['audience'] != null) 'audience': _f['audience'],
      if (ann && str(_f['announcement_category']).isNotEmpty)
        'announcement_category': _f['announcement_category'],
      if (!ann) 'announcement_category': null,
      'competency_group_ids': ann ? <int>[] : _f['competency_group_ids'],
      'recruiting_roles': ann ? <String>[] : _f['recruiting_roles'],
      'event_start_date': _program || _oneDay ? s('event_start_date') : null,
      'event_end_date': _program ? s('event_end_date') : null,
      'is_program': _program,
    };
  }

  bool get _uploading => _bannerProgress != null || _promoProgress != null;

  Future<void> _publish() async {
    for (var i = 1; i < _last; i++) {
      final issue = _problem(i);
      if (issue != null) {
        setState(() => _step = i);
        toast(issue, error: true);
        return;
      }
    }
    if (_uploading) {
      toast('Așteaptă să se termine încărcarea.', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      if (widget.editId != null) {
        await api.put('/api/admin/opportunities/${widget.editId}', _payload());
      } else {
        await api.post('/api/admin/organizations/${widget.orgId}/opportunities', _payload());
      }
      toast(widget.editId != null ? 'Modificările au fost salvate.' : 'Publicat pentru $_publisher. Le-am trimis o notificare.', success: true);
      if (mounted) context.go('/admin/opportunities');
    } catch (e) {
      toast(errMsg(e, 'Nu am putut publica.'), error: true);
      if (mounted) setState(() => _busy = false);
    }
  }

  void _applyFramed(FramedBanner? framed) {
    if (framed == null || !mounted) return;
    setState(() {
      _f['banner_image'] = framed.bannerImage;
      _f['banner_original'] = framed.bannerOriginal;
    });
    toast(
      widget.editId == null ? 'Banner încărcat!' : 'Banner actualizat!',
      success: true,
    );
  }

  Future<void> _pickBanner() async {
    final f = await pickFile(images: true);
    if (f == null) return;
    if (!isAcceptedImage(f.name)) {
      toast('Format invalid! Încarcă JPG, PNG, WEBP.', error: true);
      return;
    }
    if (mounted) setState(() => _bannerProgress = 0);
    try {
      _applyFramed(await uploadBanner(f, (p) {
        if (mounted) setState(() => _bannerProgress = p);
      }));
    } catch (_) {
      toast('Eroare la încărcarea imaginii', error: true);
    } finally {
      if (mounted) setState(() => _bannerProgress = null);
    }
  }

  /// handleReframeBanner: the framing again, from the whole picture the form has.
  Future<void> _reframeBanner() async {
    if (mounted) setState(() => _bannerProgress = 0);
    try {
      _applyFramed(await reframeBanner(
        bannerImage: str(_f['banner_image']),
        bannerOriginal: str(_f['banner_original']),
        onProgress: (p) {
          if (mounted) setState(() => _bannerProgress = p);
        },
      ));
    } catch (_) {
      toast(ref.read(dictProvider).t('bannerCrop.failed'), error: true);
    } finally {
      if (mounted) setState(() => _bannerProgress = null);
    }
  }

  Future<void> _pickPromo() async {
    final d = ref.read(dictProvider);
    final f = await pickFile(extensions: ['mp4', 'mov', 'm4v', 'webm']);
    if (f == null) return;
    if (mounted) setState(() => _promoProgress = 0);
    try {
      final url = await uploadBunny(
        f,
        onProgress: (p) {
          if (mounted) setState(() => _promoProgress = p);
        },
      );
      _set('promo_video', url);
      toast(
        widget.editId == null
            ? 'Video promo încărcat!'
            : 'Video promo actualizat!',
        success: true,
      );
    } catch (e) {
      toast(
        videoErrorMessage(e, d),
        error: true,
        duration: const Duration(seconds: 7),
      );
    } finally {
      if (mounted) setState(() => _promoProgress = null);
    }
  }

  /// Takes a draft row out at once; [blank] keeps one empty line when it was the only one.
  void _dropRow<T extends Object>(List<T> rows, int i, T? blank) {
    final row = rows[i];
    setState(() {
      rows.removeAt(i);
      if (blank != null) rows.add(blank);
    });
    _undo.remove(context, row, message: 'Rând șters', commit: () async {}, restore: () {
      if (!mounted) return;
      setState(() {
        if (blank != null) rows.remove(blank);
        rows.insert(i.clamp(0, rows.length), row);
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    if (_loadError.isNotEmpty) {
      return AkPage(
        children: [
          AkLoadFailed(
            message: _loadError,
            onRetry: () {
              setState(() => _loadError = '');
              widget.editId != null ? _loadEdit() : _loadOrg();
            },
          ),
        ],
      );
    }
    if (widget.editId == null && widget.orgId == null) return const AdminOrganizationPicker();
    if (!_loaded) {
      return const AkPage(children: [AkSkeletons(count: 3, height: 120)]);
    }
    final steps = _steps;
    // publish/page.tsx: the event's own day is a separate field (below); this one closes sign-ups.
    final dateLabel = _isAnn
        ? 'Vizibil până pe'
        : _isRec
        ? 'Aplicări până pe'
        : 'Înscrieri până pe';
    final today = todayIso();
    final day = _d10(_f['event_start_date']);
    final tags = _tagList(str(_f['tags']));
    final roles = (_f['recruiting_roles'] as List).cast<String>();
    final comps = (_f['competency_group_ids'] as List)
        .map((e) => toInt(e))
        .toList();
    final studentsOnly =
        (_f['audience'] ?? (_isRec ? 'students' : 'all')) == 'students';

    final body = <Widget>[];
    if (_step == 0) {
      body.addAll([
        if (widget.orgId != null)
          AdminOrganizationSummary(name: _publisher, avatarUrl: _orgAvatar, events: _orgEvents, total: _orgTotal, failed: _eventsFailed, onRetry: _loadOrgEvents)
        else
          AkNote(icon: 'VerifiedBadgeFill', text: 'Apare cu numele $_publisher.'),
        if (_blocked) const AkNote(icon: 'InformationLine', text: 'Organizația nu este verificată, deci nu se poate publica pentru ea.'),
        Gap(
          gap: 10,
          children: [
            for (final c in _typeChoices)
              AkChoice(
                title: c.$2,
                hint: c.$3,
                selected: _type == c.$1,
                onTap: () => _pickType(c.$1),
              ),
          ],
        ),
      ]);
    } else if (_step == 1) {
      body.addAll([
        AkField(
          label: 'Titlu',
          child: AkInput(
            controller: _ctl('title'),
            maxLength: 200,
            hint: _isAnn
                ? 'Ce se schimbă în sezonul de iarnă'
                : 'Workshop React pentru începători',
          ),
        ),
        if (_isDev)
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AkCheck(
              title: 'Program cu mai multe întâlniri',
              hint: 'Prezența se ia la fiecare întâlnire; după ultima zi ai 30 de zile să confirmi cine l-a terminat.',
              value: _program,
              onChanged: (v) => _set('is_program', v),
            ),
            ExpandableSection(
              open: _program,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(
                  children: [
                    Expanded(
                      child: AkField(
                        label: 'Prima zi',
                        child: AkDateField(
                          title: 'Prima zi',
                          value: str(_f['event_start_date']),
                          onChanged: (v) => _set('event_start_date', v),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AkField(
                        label: 'Ultima zi',
                        child: AkDateField(
                          title: 'Ultima zi',
                          value: str(_f['event_end_date']),
                          min: str(_f['event_start_date']).isEmpty
                              ? null
                              : str(_f['event_start_date']),
                          onChanged: (v) => _set('event_end_date', v),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ]),
        if (_oneDay)
          AkField(
            label: 'Data evenimentului',
            child: AkDateField(
              title: 'Data evenimentului',
              value: str(_f['event_start_date']),
              min: today,
              // Picking the day first fills the deadline; moving the day before the deadline pulls it along.
              onChanged: (v) {
                final dl = _d10(_f['deadline']);
                _set('event_start_date', v);
                if (dl.isEmpty || (v.isNotEmpty && dl.compareTo(v) > 0)) _set('deadline', v);
              },
            ),
          ),
        if (widget.orgId != null && _oneDay)
          Builder(builder: (context) {
            final same = sameDayEvents(_orgEvents ?? const [], day);
            return ExpandableSection(
              open: same.isNotEmpty,
              child: AkNote(
                icon: 'CalendarEventLine',
                text: '$_publisher are deja în ziua asta: ${same.map((o) => '„${str(o['title'])}”').join(', ')}. Verifică să nu fie același eveniment.',
              ),
            );
          }),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AkField(
                label: dateLabel,
                hint: _oneDay ? 'Poate fi înainte de eveniment. Prezența cu QR se ia în ziua evenimentului.' : null,
                child: AkDateField(
                  title: dateLabel,
                  value: str(_f['deadline']),
                  min: today,
                  max: _oneDay && day.isNotEmpty ? day : null,
                  onChanged: (v) => _set('deadline', v),
                ),
              ),
            ),
            if (_isDev) ...[
              const SizedBox(width: 10),
              Expanded(
                child: AkField(
                  label: 'Durată (ore)',
                  child: AkInput(
                    controller: _ctl('duration_hours'),
                    keyboard: TextInputType.number,
                    formatters: wholeNumberOnly,
                    maxLength: 4,
                  ),
                ),
              ),
            ],
          ],
        ),
        if (_isDev)
          Text(
            'Orele intră în CV-ul participanților după confirmarea prezenței.',
            style: akHint,
          ),
        if (_isRec)
          Text(
            'Voluntariatul începe când accepți aplicația; nu are o zi de start.',
            style: akHint,
          ),
        // One under the other: a street and its number do not fit in half a phone.
        AkField(
          label: 'Oraș',
          child: AkCombobox(
            value: str(_f['city']),
            hint: 'Iași',
            options: [for (final c in _cities) (value: c, sub: null)],
            onChanged: (v) => _set('city', v),
          ),
        ),
        AkField(
          label: 'Locație',
          child: PaAddressField(
            controller: _ctl('location'),
            title: 'Locație',
            city: () => str(_f['city']),
            allowOnline: true,
            style: paFieldStyle,
            decoration: paFieldDecoration(hint: 'Strada, număr sau Online'),
            onPicked: (v) => setState(() => _f['location'] = v),
          ),
        ),
        Text(
          'Fără oraș, îl luăm din locație. Evenimentele online nu au oraș.',
          style: akHint,
        ),
      ]);
    } else if (_step == 2) {
      final len = str(_f['description']).trim().length;
      body.addAll([
        AkField(
          label: 'Descriere',
          extra: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Minimum $_minDescription de caractere',
                    style: akHint,
                  ),
                ),
                Text(
                  '$len',
                  style: akHint.copyWith(
                    color: len >= _minDescription ? Pa.e700 : null,
                  ),
                ),
              ],
            ),
          ],
          child: AkInput(
            controller: _ctl('description'),
            lines: 6,
            minHeight: 150,
            maxLength: 5000,
            onChanged: (_) => setState(() {}),
          ),
        ),
        if (!_isAnn && !_isParty)
          AkField(
            label: 'Aptitudini dezvoltate (maximum 2)',
            child: AkChips(
              children: [
                for (var id = 1; id <= 8; id++)
                  AkChip(
                    d.t('cvDocument.competencyNames.$id'),
                    selected: comps.contains(id),
                    onTap: () {
                      if (comps.contains(id)) {
                        _set(
                          'competency_group_ids',
                          comps.where((x) => x != id).toList(),
                        );
                        return;
                      }
                      if (comps.length >= 2) {
                        toast('Cel mult 2 aptitudini.', error: true);
                        return;
                      }
                      _set('competency_group_ids', [...comps, id]);
                    },
                  ),
              ],
            ),
          ),
        AkField(
          label: 'Etichete (maximum 2, apar pe card și în CV)',
          hint: 'Separate prin virgulă. Spune concret ce exersează participanții la acest eveniment.',
          hintColor: tags.length > 2 ? Pa.danger : null,
          child: AkInput(
            controller: _ctl('tags'),
            maxLength: 300,
            hint: 'programare, începători',
            onChanged: (_) => setState(() {}),
          ),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (!_showAgenda || !_showFaq)
            AkField(
              label: 'Opțional',
              child: AkChips(
                children: [
                  if (!_showAgenda)
                    AkChip(
                      'Agenda (oră și ce se întâmplă)',
                      icon: 'AddLine',
                      onTap: () => setState(() => _showAgenda = true),
                    ),
                  if (!_showFaq)
                    AkChip(
                      'Întrebări frecvente',
                      icon: 'AddLine',
                      onTap: () => setState(() => _showFaq = true),
                    ),
                ],
              ),
            ),
          ExpandableSection(
            open: _showAgenda,
            child: Padding(
              padding: EdgeInsets.only(top: (!_showAgenda || !_showFaq) ? 14 : 0),
              child: AkField(
                label: _program ? 'Agenda, pe întâlniri' : 'Agenda',
                child: AnimatedSize(duration: Motion.of(context, Motion.base), curve: Motion.curve, alignment: Alignment.topCenter, clipBehavior: Clip.none, child: Gap(
                  gap: 6,
                  children: [
                    for (var i = 0; i < _agenda.length; i++)
                      Row(
                        children: [
                          SizedBox(
                            width: 110,
                            child: _program
                                ? AkInput(
                                    controller: _agenda[i].time,
                                    hint: 'Ziua 1',
                                    maxLength: 50,
                                    semanticLabel: 'Ora ${i + 1}',
                                  )
                                : AkTimeField(
                                    title: 'Ora ${i + 1}',
                                    value: _agenda[i].time.text,
                                    onChanged: (v) => setState(() => _agenda[i].time.text = v),
                                  ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: AkInput(
                              controller: _agenda[i].title,
                              hint: 'Ce se întâmplă',
                              maxLength: 255,
                              semanticLabel: 'Ce se întâmplă ${i + 1}',
                            ),
                          ),
                          const SizedBox(width: 8),
                          AkIconButton(
                            'DeleteBin6Line',
                            label: 'Șterge rândul',
                            onTap: () => _dropRow(_agenda, i, _agenda.length > 1 ? null : _agendaRow('', '')),
                          ),
                        ],
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AkButton(
                        'Încă un rând',
                        small: true,
                        kind: AkBtnKind.soft,
                        icon: 'AddLine',
                        onTap: () =>
                            setState(() => _agenda.add(_agendaRow('', ''))),
                      ),
                    ),
                  ],
                )),
              ),
            ),
          ),
          ExpandableSection(
            open: _showFaq,
            child: Padding(
              padding: EdgeInsets.only(top: (_showAgenda || !_showFaq) ? 14 : 0),
              child: AkField(
                label: 'Întrebări frecvente',
                child: Gap(
                  gap: 6,
                  children: [
                    for (var i = 0; i < _faq.length; i++)
                      AkCard(
                        flat: true,
                        padding: const EdgeInsets.all(10),
                        child: Gap(
                          gap: 8,
                          children: [
                            AkInput(
                              controller: _faq[i].q,
                              hint: 'Întrebarea',
                              maxLength: 255,
                              semanticLabel: 'Întrebarea ${i + 1}',
                            ),
                            AkInput(
                              controller: _faq[i].a,
                              lines: 3,
                              minHeight: 70,
                              hint: 'Răspunsul, pe scurt',
                              maxLength: 2000,
                              semanticLabel: 'Răspunsul ${i + 1}',
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: AkButton(
                                'Șterge',
                                small: true,
                                kind: AkBtnKind.ghost,
                                icon: 'DeleteBin6Line',
                                onTap: () => _dropRow(_faq, i, _faq.length > 1 ? null : _faqRow('', '')),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: AkButton(
                        'Încă o întrebare',
                        small: true,
                        kind: AkBtnKind.soft,
                        icon: 'AddLine',
                        onTap: () => setState(() => _faq.add(_faqRow('', ''))),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ]),
        AkField(
          label: _isParty
              ? 'Link de bilete (opțional)'
              : 'Link extern (formular, site)',
          hint: _isParty
              ? 'Cu link de bilete, înscrierea se face acolo, nu pe CVISOR.'
              : null,
          child: AkInput(
            controller: _ctl('cta_url'),
            keyboard: TextInputType.url,
            maxLength: 500,
            hint: 'https://',
            capitalize: TextCapitalization.none,
          ),
        ),
      ]);
    } else if (_step == 3 && !_isAnn) {
      void toggleRole(String r) => _set(
        'recruiting_roles',
        roles.contains(r) ? roles.where((x) => x != r).toList() : [...roles, r],
      );
      body.addAll([
        AkField(
          label: 'Cine se poate înscrie',
          hint: 'Coordonatorul îl alegi tu, după acceptare.',
          child: AkChips(
            children: [
              AkChip(
                'Participanți',
                selected: roles.contains('participant'),
                onTap: () => toggleRole('participant'),
              ),
              AkChip(
                'Voluntari',
                selected: roles.contains('volunteer'),
                onTap: () => toggleRole('volunteer'),
              ),
            ],
          ),
        ),
        Row(
          children: [
            Expanded(
              child: AkField(
                label: 'Locuri',
                child: AkInput(
                  controller: _ctl('available_spots'),
                  keyboard: TextInputType.number,
                  formatters: wholeNumberOnly,
                  maxLength: 6,
                  hint: 'Nelimitat',
                ),
              ),
            ),
            if (!_isRec) ...[
              const SizedBox(width: 10),
              Expanded(
                child: AkField(
                  label: 'Preț (RON)',
                  child: AkInput(
                    controller: _ctl('price'),
                    keyboard: const TextInputType.numberWithOptions(decimal: true),
                    formatters: decimalNumberOnly,
                    maxLength: 9,
                  ),
                ),
              ),
            ],
          ],
        ),
        AkCheck(
          title: 'Doar studenți verificați',
          hint: 'Nebifat: oricine are cont se poate înscrie.',
          value: studentsOnly,
          onChanged: (v) => _set('audience', v ? 'students' : 'all'),
        ),
        const AkNote(
          icon: 'InformationLine',
          text: 'Prezența: după publicare alegi din pagina evenimentului dacă participanții scanează QR-ul vostru sau îi scanați voi. E opțională.',
        ),
      ]);
    } else if (_step == _last) {
      final banner = str(_f['banner_image']);
      body.addAll([
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AdminMediaPick(
                label: 'Copertă',
                hint: '16:9, opțional',
                icon: 'ImageAddLine',
                preview: banner.isEmpty
                    ? null
                    : Image.network(mediaUrl(banner), fit: BoxFit.cover),
                progress: _bannerProgress,
                onPick: _pickBanner,
                onReframe: banner.isNotEmpty && _bannerProgress == null
                    ? _reframeBanner
                    : null,
                onRemove: () => setState(() {
                  _f['banner_image'] = '';
                  _f['banner_original'] = '';
                }),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AdminMediaPick(
                label: 'Video de prezentare',
                hint: 'Maximum 20 de secunde',
                icon: 'VideoAddLine',
                preview: str(_f['promo_video']).isEmpty
                    ? null
                    : const ColoredBox(
                        color: Pa.b100,
                        child: Center(
                          child: AkIcon(
                            'VideoAddLine',
                            size: 28,
                            color: Pa.b700,
                          ),
                        ),
                      ),
                progress: _promoProgress,
                onPick: _pickPromo,
                onRemove: () => _set('promo_video', ''),
              ),
            ),
          ],
        ),
        AkCard(
          flat: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AkCover(
                c0: Pa.b100,
                c1: Pa.b300,
                c2: Pa.b600,
                banner: banner,
                height: 150,
                child: Positioned(
                  left: 12,
                  top: 12,
                  child: AkTag(
                    _publisher,
                    background: const Color(0xEBFFFFFF),
                    color: Pa.ink,
                    icon: 'VerifiedBadgeFill',
                    iconColor: Pa.b600,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      str(_f['title']).isNotEmpty ? str(_f['title']) : 'Titlu',
                      style: akDisp(22),
                    ),
                    Text(
                      '$_publisher · ${_typeLabel(_type)}${tags.isNotEmpty ? ' · ${tags.map((t) => '#$t').join(' ')}' : ''}',
                      style: akSub,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ]);
    }

    return AkPage(
      children: [
        AkHead(
          size: 30,
          title: _step == 0 && widget.orgId != null ? 'Publică pentru $_publisher' : _typeLabel(_type),
          lead: '${_step + 1} · ${steps[_step]}',
          back: AkBack(
            href: widget.editId != null
                ? '/admin/opportunities'
                : '/admin/publish',
            label: 'Înapoi',
          ),
        ),
        Semantics(
          label: 'Pasul ${_step + 1} din ${steps.length}',
          child: Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(child: AkBar(i <= _step ? 1 : 0, height: 6)),
              ],
            ],
          ),
        ),
        DirectionalSwitcher(index: _step, child: AkCard(pad: true, child: Gap(children: body))),
        Row(
          children: [
            if (_step > 0) ...[
              Expanded(
                child: AkButton(
                  'Înapoi',
                  kind: AkBtnKind.ghost,
                  block: true,
                  onTap: () => setState(() => _step--),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              flex: 2,
              child: _step < _last
                  ? AkButton('Continuă', block: true, enabled: !_blocked, onTap: _next)
                  : AkButton(
                      _busy
                          ? (widget.editId != null ? 'Se salvează…' : 'Se publică…')
                          : widget.editId != null
                          ? 'Salvează'
                          : 'Publică',
                      block: true,
                      enabled: !_busy && !_uploading,
                      onTap: _publish,
                    ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A cover or video box with its Schimbă / Încadrează / Scoate buttons; public for its layout test.
class AdminMediaPick extends StatelessWidget {
  const AdminMediaPick({super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.preview,
    required this.progress,
    required this.onPick,
    this.onReframe,
    required this.onRemove,
  });
  final String label, hint, icon;
  final Widget? preview;
  final int? progress;
  final VoidCallback onPick, onRemove;
  final VoidCallback? onReframe;
  @override
  Widget build(BuildContext context) => AkField(
    label: label,
    child: Gap(
      gap: 6,
      children: [
        PaPressableBox(
          onTap: preview == null ? onPick : null,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: Pa.b50,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: Pa.b200, width: cssBorder(context, 1.5)),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  preview ??
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          AkIcon(icon, size: 28, color: Pa.b700),
                          const SizedBox(height: 6),
                          Text(
                            'Alege',
                            style: PaType.text(
                              14,
                              weight: FontWeight.w600,
                              color: Pa.b700,
                            ),
                          ),
                        ],
                      ),
                  if (progress != null)
                    Positioned(
                      left: 10,
                      right: 10,
                      bottom: 10,
                      child: AkBar(progress! / 100),
                    ),
                ],
              ),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(hint, style: akHint),
            if (preview != null)
              // Half the form wide: three buttons wrap onto a second line.
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  AkButton(
                    'Schimbă',
                    small: true,
                    kind: AkBtnKind.soft,
                    onTap: onPick,
                  ),
                  if (onReframe != null)
                    AkButton(
                      'Încadrează',
                      small: true,
                      kind: AkBtnKind.soft,
                      onTap: onReframe,
                    ),
                  AkButton(
                    'Scoate',
                    small: true,
                    kind: AkBtnKind.ghost,
                    onTap: onRemove,
                  ),
                ],
              ),
          ],
        ),
      ],
    ),
  );
}

/// A tappable box without the press scale (the dashed media area).
class PaPressableBox extends StatelessWidget {
  const PaPressableBox({super.key, required this.child, this.onTap});
  final Widget child;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => PressScale(enabled: onTap != null, child: GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTap: onTap,
    child: child,
  ));
}
