import '../../core/ui/motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/format.dart';
import '../../core/i18n.dart';
import '../../core/numbers.dart';
import '../../core/ui/address_field.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle;
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../common/banner_frame.dart';
import 'faculty_confirm.dart' show TickBox;
import 'faculty_media.dart';
import 'faculty_ui.dart';

// features/organization/publish/PaPublishFlow.tsx with the form state of useOpportunityForm and the
// presets / payload of features/admin/opportunities/utils.ts, as the faculty uses them: personal
// development events and announcements, a price for events, a kind for announcements (Fac-Publicare).

const _event = 'autodezvoltare';
/// opportunity.ts hasEventDay: a faculty event that is not a program happens on one day of its own.
bool _facOneDay(Map<String, dynamic> f) => f['is_program'] != true && f['type'] == _event;
const _announcement = 'anunt';
const _facultyTypes = [_event, _announcement];
const _minDescription = 50; // PaPublishFlow.tsx MIN_DESCRIPTION; the API takes 50 too (opportunities.validator.js)
const _categories = [
  ('burse', 'categoryScholarship'),
  ('termen_administrativ', 'categoryDeadline'),
  ('anunt_oficial', 'categoryAnnouncement'),
  ('cerc_stiintific', 'categoryCircle'),
  ('cercetare', 'categoryResearch'),
];
/// shared/lib/constants/competencies.ts
const _competencies = [
  (1, 'Tech & Digital Skills'), (2, 'Leadership'), (3, 'Teamwork'), (4, 'Communication'),
  (5, 'Professionalism'), (6, 'Career Development'), (7, 'Critical Thinking'), (8, 'Equity & Inclusion'),
];

Map<String, dynamic> _base() => {
      'title': '', 'deadline': '', 'type': _announcement, 'available_spots': '', 'price': '0', 'location': '', 'description': '',
      'banner_image': '', 'banner_original': '', 'promo_video': '', 'tags': '', 'cta_url': '', 'duration_hours': '',
      'recruiting_roles': <String>['participant'], 'competency_group_ids': <int>[],
    };

/// FACULTY_EVENT_PRESET
Map<String, dynamic> facultyEventPreset() => {..._base(), 'type': _event, 'location': '', 'tags': '', 'duration_hours': '2'};

/// FACULTY_ANNOUNCEMENT_PRESET
Map<String, dynamic> facultyAnnouncementPreset() => {..._base(), 'location': '', 'tags': '', 'recruiting_roles': <String>[], 'announcement_category': 'anunt_oficial'};

String _day(Object? v) => v == null ? '' : '$v'.split('T').first;

/// formFromOpportunity
Map<String, dynamic> formFromOpportunity(Map<String, dynamic> o) => {
      'title': str(o['title']),
      'deadline': _day(o['deadline']),
      'type': str(o['type']).isNotEmpty ? str(o['type']) : _announcement,
      'available_spots': toInt(o['available_spots']) > 0 ? '${o['available_spots']}' : '',
      'price': o['price'] != null && toDouble(o['price']) != 0 ? '${o['price']}' : '0',
      'location': str(o['location']),
      'city': str(o['city']),
      'description': str(o['description']),
      'banner_image': str(o['banner_image']),
      'banner_original': str(o['banner_original']),
      'promo_video': str(o['promo_video']),
      'tags': o['tags'] is List ? (o['tags'] as List).take(2).join(', ') : str(o['tags']),
      'cta_url': str(o['cta_url']),
      'audience': o['audience'],
      'announcement_category': str(o['announcement_category']),
      'duration_hours': o['duration_hours'] != null && toDouble(o['duration_hours']) != 0 ? '${o['duration_hours']}' : '',
      'recruiting_roles': o['recruiting_roles'] is List ? [for (final r in o['recruiting_roles']) '$r'] : <String>['participant'],
      'competency_group_ids': o['competency_group_ids'] is List ? [for (final c in o['competency_group_ids']) toInt(c)] : <int>[],
      // utils.ts:142-144: an event saved before it had its own day keeps the deadline as its day (as the server does).
      'event_start_date': str(o['event_start_date']).isNotEmpty ? _day(o['event_start_date'])
          : !truthy(o['is_program']) && (o['type'] == _event || o['type'] == 'petrecere') && str(o['deadline']).isNotEmpty ? _day(o['deadline']) : '',
      'event_end_date': _day(o['event_end_date']),
      'is_program': truthy(o['is_program']),
    };

/// parseAgenda / parseFaq: the saved lists, or one empty row.
List<(String, String)> parseAgenda(Object? agenda) {
  final list = <(String, String)>[];
  if (agenda is List) {
    for (final item in agenda) {
      if (item is String) { list.add(('', item)); } else if (item is Map) { list.add((str(item['time']), str(item['title']).isNotEmpty ? str(item['title']) : str(item['text']))); }
    }
  }
  final kept = list.where((x) => x.$1.isNotEmpty || x.$2.isNotEmpty).toList();
  return kept.isEmpty ? [('', '')] : kept;
}

List<(String, String)> parseFaq(Object? faq) {
  final list = <(String, String)>[];
  if (faq is List) {
    for (final item in faq) {
      if (item is String) { list.add(('', item)); } else if (item is Map) { list.add((str(item['question']), str(item['answer']).isNotEmpty ? str(item['answer']) : str(item['text']))); }
    }
  }
  final kept = list.where((x) => x.$1.isNotEmpty || x.$2.isNotEmpty).toList();
  return kept.isEmpty ? [('', '')] : kept;
}

/// buildOpportunityPayload
Map<String, dynamic> buildPayload(Map<String, dynamic> f, List<(String, String)> agenda, List<(String, String)> faq) {
  final type = str(f['type']).isNotEmpty ? str(f['type']) : _announcement;
  final ann = type == _announcement;
  final tags = str(f['tags']).split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
  String? orNull(Object? v) => str(v).trim().isEmpty ? null : str(v).trim();
  return {
    'title': str(f['title']).trim(),
    'type': type,
    'description': str(f['description']).trim(),
    'location': orNull(f['location']),
    'locationToken': ?addressToken(str(f['location'])),
    if (str(f['city']).isNotEmpty) 'city': f['city'],
    'deadline': str(f['deadline']).isEmpty ? null : f['deadline'],
    'duration_hours': ann ? null : parseNumber(f['duration_hours']),
    'available_spots': ann ? null : parseNumber(f['available_spots']),
    'price': ann ? 0 : (parseNumber(f['price']) ?? 0),
    'banner_image': orNull(f['banner_image']),
    'banner_original': orNull(f['banner_original']),
    'promo_video': orNull(f['promo_video']),
    'tags': tags.take(2).toList(),
    'agenda': [for (final a in agenda) if (a.$1.trim().isNotEmpty || a.$2.trim().isNotEmpty) {'time': a.$1, 'title': a.$2}],
    'faq': [for (final q in faq) if (q.$1.trim().isNotEmpty || q.$2.trim().isNotEmpty) {'question': q.$1, 'answer': q.$2}],
    'cta_url': orNull(f['cta_url']),
    if (!ann && f['audience'] != null) 'audience': f['audience'],
    'announcement_category': ann ? (str(f['announcement_category']).isEmpty ? null : f['announcement_category']) : null,
    'competency_group_ids': ann ? <int>[] : (f['competency_group_ids'] ?? <int>[]),
    'recruiting_roles': ann ? <String>[] : (f['recruiting_roles'] ?? <String>['participant']),
    // A program: its first and last day. A one-day event: its day (the deadline only closes sign-ups). Else none.
    'event_start_date': (f['is_program'] == true || _facOneDay(f)) && str(f['event_start_date']).isNotEmpty ? f['event_start_date'] : null,
    'event_end_date': f['is_program'] == true && str(f['event_end_date']).isNotEmpty ? f['event_end_date'] : null,
    'is_program': f['is_program'] == true,
  };
}

List<String> _stepsFor(String type) => switch (type) {
      _event => ['when', 'about', 'who', 'media'],
      _announcement => ['content', 'details', 'media'],
      _ => const [],
    };

/// Opens the step-by-step publishing sheet; resolves true after a save.
/// [submit] receives the form, agenda and FAQ and returns true when the post was saved.
Future<bool?> openPublishFlow(BuildContext context, {required String mode, required Map<String, dynamic> form, List<(String, String)>? agenda, List<(String, String)>? faq,
    required Future<bool> Function(Map<String, dynamic> form, List<(String, String)> agenda, List<(String, String)> faq) submit}) {
  return showFacSheet<bool>(context, builder: (ctx) => _PublishFlow(mode: mode, form: form, agenda: agenda ?? [('', '')], faq: faq ?? [('', '')], submit: submit));
}

class _PublishFlow extends ConsumerStatefulWidget {
  const _PublishFlow({required this.mode, required this.form, required this.agenda, required this.faq, required this.submit});
  final String mode;
  final Map<String, dynamic> form;
  final List<(String, String)> agenda, faq;
  final Future<bool> Function(Map<String, dynamic>, List<(String, String)>, List<(String, String)>) submit;
  @override
  ConsumerState<_PublishFlow> createState() => _PublishFlowState();
}

class _PublishFlowState extends ConsumerState<_PublishFlow> {
  // A removed draft row can be put back for a few seconds (rule 13).
  final _undo = UndoableDelete<Object>();

  late Map<String, dynamic> _f = {...widget.form};
  final _ctl = <String, TextEditingController>{};
  late List<(TextEditingController, TextEditingController)> _agenda = _pairs(widget.agenda);
  late List<(TextEditingController, TextEditingController)> _faq = _pairs(widget.faq);
  int _index = 0;
  bool _submitting = false;
  int? _bannerProgress, _promoProgress;
  int _bannerVersion = 0, _promoVersion = 0;

  bool get _create => widget.mode == 'create';
  String get _type => str(_f['type']);
  bool get _isAnnouncement => _type == _announcement;
  bool get _uploading => _bannerProgress != null || _promoProgress != null;
  List<String> get _steps => _create ? ['pick', ..._stepsFor(_type)] : _stepsFor(_type);

  List<(TextEditingController, TextEditingController)> _pairs(List<(String, String)> items) {
    return [for (final (a, b) in items) (_listen(TextEditingController(text: a)), _listen(TextEditingController(text: b)))];
  }

  TextEditingController _listen(TextEditingController c) => c..addListener(() { if (mounted) setState(() {}); });

  TextEditingController _c(String key) => _ctl.putIfAbsent(key, () {
        final c = TextEditingController(text: str(_f[key]));
        c.addListener(() { if (_f[key] != c.text) setState(() => _f[key] = c.text); });
        return c;
      });

  void _set(String key, Object? value) {
    setState(() => _f[key] = value);
    final c = _ctl[key];
    if (c != null && c.text != str(value)) c.text = str(value);
  }

  /// pickType: the kind's preset (events: roles, duration; announcements: the official kind).
  void _reset(Map<String, dynamic> form) {
    for (final c in _ctl.values) { c.dispose(); }
    _ctl.clear();
    _bannerVersion++;
    _promoVersion++;
    setState(() {
      _f = form;
      _bannerProgress = null;
      _promoProgress = null;
      _agenda = _pairs([('', '')]);
      _faq = _pairs([('', '')]);
    });
  }

  @override
  void dispose() {
    _undo.dispose();
    for (final c in _ctl.values) { c.dispose(); }
    for (final (a, b) in [..._agenda, ..._faq]) { a.dispose(); b.dispose(); }
    super.dispose();
  }

  List<String> _missing(String key, Dict d) {
    String p(String k) => d.t('orgApp.publish.$k');
    final out = <String>[];
    final needsDescription = str(_f['description']).trim().length < _minDescription;
    if (['when', 'period', 'details'].contains(key)) {
      if (str(_f['deadline']).isEmpty) out.add(_facOneDay(_f) ? p('fieldRegistration') : p('fieldDeadline'));
      if (key == 'when' && _facOneDay(_f) && str(_f['event_start_date']).isEmpty) out.add(p('fieldEventDay'));
      if (key != 'period' && str(_f['location']).trim().isEmpty) out.add(p('fieldLocation'));
      if (_f['is_program'] == true && _type == _event && (str(_f['event_start_date']).isEmpty || str(_f['event_end_date']).isEmpty)) out.add(p('fieldProgram'));
    }
    if (['about', 'content', 'agenda'].contains(key)) {
      if (str(_f['title']).trim().length < 3) out.add(p('fieldTitle'));
      if (needsDescription) out.add(p('fieldDescription'));
    }
    if (key == 'who' && (_f['recruiting_roles'] as List? ?? const []).isEmpty) out.add(p('fieldRoles'));
    return out;
  }

  void _next(Dict d) {
    final step = _steps[_index.clamp(0, _steps.length - 1)];
    final gaps = _missing(step, d);
    if (gaps.isNotEmpty) { toast(d.t('orgApp.publish.missing', {'fields': gaps.join(', ')}), error: true); return; }
    setState(() => _index = (_index + 1).clamp(0, _steps.length - 1));
  }

  Future<void> _submit(Dict d) async {
    final gaps = <String>{for (final s in _steps.where((s) => s != 'pick')) ..._missing(s, d)};
    if (gaps.isNotEmpty) { toast(d.t('orgApp.publish.missing', {'fields': gaps.join(', ')}), error: true); return; }
    if (_type == _event || _facOneDay(_f)) {
      final numbers = eventNumbersProblem(price: str(_f['price']), spots: str(_f['available_spots']), hours: str(_f['duration_hours']));
      if (numbers != null) { toast(numbers, error: true); return; }
    }
    setState(() => _submitting = true);
    final ok = await widget.submit(_f, [for (final (a, b) in _agenda) (a.text, b.text)], [for (final (a, b) in _faq) (a.text, b.text)]);
    if (!mounted) return;
    setState(() => _submitting = false);
    if (ok) Navigator.of(context).pop(true);
  }

  Future<void> _pickBanner() async {
    final f = await pickFile(images: true);
    if (f == null) return;
    final version = ++_bannerVersion;
    final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : '';
    if (!['jpg', 'jpeg', 'png', 'webp'].contains(ext)) { toast('Format invalid! Încarcă JPG, PNG, WEBP.', error: true); return; }
    if (mounted) setState(() => _bannerProgress = 0);
    try {
      final framed = await uploadBanner(f, (p) { if (_bannerVersion == version && mounted) setState(() => _bannerProgress = p); });
      if (_bannerVersion == version) _applyFramed(framed);
    } catch (_) {
      if (_bannerVersion == version) toast('Eroare la încărcarea imaginii', error: true);
    } finally {
      Future.delayed(const Duration(milliseconds: 450), () { if (_bannerVersion == version && mounted) setState(() => _bannerProgress = null); });
    }
  }

  /// applyFramed: the cut is the banner, the whole picture its banner_original.
  void _applyFramed(FramedBanner? framed) {
    if (framed == null || !mounted) return;
    setState(() { _f['banner_image'] = framed.bannerImage; _f['banner_original'] = framed.bannerOriginal; });
    toast(_create ? 'Banner încărcat!' : 'Banner actualizat!', success: true);
  }

  /// handleReframeBanner: the framing again, from the whole picture the form has.
  Future<void> _reframeBanner() async {
    final version = ++_bannerVersion;
    if (mounted) setState(() => _bannerProgress = 0);
    try {
      final framed = await reframeBanner(bannerImage: str(_f['banner_image']), bannerOriginal: str(_f['banner_original']),
          onProgress: (p) { if (_bannerVersion == version && mounted) setState(() => _bannerProgress = p); });
      if (_bannerVersion == version) _applyFramed(framed);
    } catch (_) {
      if (_bannerVersion == version) toast(ref.read(dictProvider).t('bannerCrop.failed'), error: true);
    } finally {
      Future.delayed(const Duration(milliseconds: 450), () { if (_bannerVersion == version && mounted) setState(() => _bannerProgress = null); });
    }
  }

  Future<void> _pickPromo() async {
    final d = ref.read(dictProvider);
    final version = ++_promoVersion;
    PickedFile? f;
    try {
      f = await pickVideo();
    } catch (e) {
      toast(videoErrorMessage(d, e), error: true, duration: const Duration(seconds: 7));
      return;
    }
    if (f == null) return;
    if (mounted) setState(() => _promoProgress = 0);
    try {
      final url = await uploadBunny(f, onProgress: (p) { if (_promoVersion == version && mounted) setState(() => _promoProgress = p); });
      if (_promoVersion != version || !mounted) return;
      setState(() => _f['promo_video'] = url);
      toast(_create ? 'Video promo încărcat!' : 'Video promo actualizat!', success: true);
    } catch (e) {
      if (_promoVersion == version) toast(videoErrorMessage(d, e), error: true, duration: const Duration(seconds: 7));
    } finally {
      Future.delayed(const Duration(milliseconds: 450), () { if (_promoVersion == version && mounted) setState(() => _promoProgress = null); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String p(String k, [Map<String, Object?> v = const {}]) => d.t('orgApp.publish.$k', v);
    List<String> typeCopy(String kind) {
      final n = d.node('orgApp.publish.types.$kind');
      return n is List ? n.map((e) => '$e').toList() : [kind, ''];
    }
    final steps = _steps;
    final step = steps.isEmpty ? 'pick' : steps[_index.clamp(0, steps.length - 1)];
    final isLast = _index >= steps.length - 1 && step != 'pick';
    final total = steps.length > (_create ? 5 : steps.length) ? steps.length : (_create ? 5 : steps.length);
    final deadlineLabel = _isAnnouncement ? p('deadlineAnnouncement') : _f['is_program'] == true ? p('deadlineProgram') : p('deadline');
    final audienceStudents = (_f['audience'] ?? 'all') == 'students';
    final banner = str(_f['banner_image']);
    final submitLabel = _submitting ? (_create ? p('publishing') : p('saving')) : _uploading ? p('waitUpload') : _create ? p('publish') : p('save');
    final title = !_create ? p('editTitle') : step == 'pick' ? p('newTitle') : typeCopy(_type)[0];
    final stepTitle = {
      'pick': p('pickHead'), 'when': p('stepWhen'), 'about': p('stepAbout'), 'who': p('stepWho'), 'media': p('stepMedia'),
      'content': p('stepContent'), 'details': p('stepDetails'),
    }[step] ?? '';

    Widget lbl(String t) => Text(t, style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink));
    Widget input(String key, {String? hint, int? max, TextInputType? keyboard, int lines = 1}) =>
        FacInput(controller: _c(key), hint: hint, maxLength: max, keyboard: keyboard, formatters: key == 'price' ? decimalNumberOnly : keyboard == TextInputType.number ? wholeNumberOnly : null, lines: lines, enabled: !_submitting);
    final oneDay = _facOneDay(_f);
    final dayIso = str(_f['event_start_date']);
    final deadlineField = FacField(label: deadlineLabel, hint: oneDay ? p('deadlineHint') : null, child: FacDateField(value: str(_f['deadline']), title: deadlineLabel, isRequired: true,
        min: _create ? bucharestDay() : null, max: oneDay && dayIso.isNotEmpty ? dayIso : null, onChanged: (v) => _set('deadline', v)));
    // PaPublishFlow setEventDay: the day first fills the deadline; moving the day before the deadline pulls it along.
    final eventDayField = FacField(label: p('eventDay'), child: FacDateField(value: dayIso, title: p('eventDay'), isRequired: true,
        min: _create ? bucharestDay() : null, onChanged: (v) {
          final dl = str(_f['deadline']).length >= 10 ? str(_f['deadline']).substring(0, 10) : str(_f['deadline']);
          _set('event_start_date', v);
          if (dl.isEmpty || (v.isNotEmpty && dl.compareTo(v) > 0)) _set('deadline', v);
        }));
    final locationField = FacField(label: p('location'), child: PaAddressField(
        controller: _c('location'), title: p('location'), city: () => str(_f['city']), allowOnline: true, enabled: !_submitting,
        style: paFieldStyle, decoration: paFieldDecoration(hint: p('locationPh'))));
    final cityField = FacField(label: p('city'), hint: p('cityHint'),
        child: FacCitySelect(value: str(_f['city']), placeholder: p('cityPh'), onChanged: (v) => _set('city', v)));
    final titleField = FacField(label: p('title'), child: input('title', hint: p('titlePh'), max: 200));
    final descriptionField = FacField(label: p('description'), hint: p('descriptionCount', {'n': str(_f['description']).length}),
        child: FacInput(controller: _c('description'), hint: p('descriptionPh'), maxLength: 2000, minLines: 4, enabled: !_submitting));
    final tagsField = FacField(label: p('tags'), hint: p('tagsHint'), child: input('tags', hint: p('tagsPh'), max: 300));
    final audienceField = FacField(label: p('audience'), child: PaSegmented(items: [p('audienceAll'), p('audienceStudents')], index: audienceStudents ? 1 : 0,
        onChanged: (i) => _set('audience', i == 1 ? 'students' : 'all')));
    final priceField = FacField(label: p('price'), hint: p('priceHint'), child: input('price', hint: '0', max: 9, keyboard: const TextInputType.numberWithOptions(decimal: true)));
    final spotsField = FacField(label: p('spots'), hint: p('spotsHint'), child: input('available_spots', hint: p('spotsPh'), max: 6, keyboard: TextInputType.number));
    final externalField = FacField(label: p('external'), child: input('cta_url', hint: p('externalPh'), max: 500, keyboard: TextInputType.url));

    Widget roleRow(String role, String path) {
      final copy = d.node('orgApp.publish.$path');
      final label = copy is List && copy.isNotEmpty ? '${copy[0]}' : path;
      final desc = copy is List && copy.length > 1 ? '${copy[1]}' : '';
      final roles = List<String>.from(_f['recruiting_roles'] as List? ?? const []);
      final on = roles.contains(role);
      return PaPressable(
        onTap: () { if (on) { roles.remove(role); } else { roles.add(role); } _set('recruiting_roles', roles); }, scale: .99, semanticLabel: label,
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
              boxShadow: on ? const [BoxShadow(color: Pa.e500, spreadRadius: 2)] : Pa.shadow),
          child: Row(children: [
            TickBox(on: on),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: PaType.title.copyWith(color: Pa.ink)),
              Text(desc, style: PaType.sub),
            ])),
          ]),
        ),
      );
    }

    Widget uploadBox(bool isBanner) {
      final current = isBanner ? banner : str(_f['promo_video']);
      final progress = isBanner ? _bannerProgress : _promoProgress;
      final Widget thumb;
      if (current.isEmpty) {
        thumb = Container(width: 72, height: 52, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)),
            child: Center(child: PaIcon(isBanner ? 'edit' : 'eye', color: Pa.b600)));
      } else if (isBanner) {
        thumb = ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.network(mediaUrl(current), width: 72, height: 52, fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(width: 72, height: 52, color: Pa.b50)));
      } else {
        thumb = Container(width: 72, height: 52, decoration: BoxDecoration(color: const Color(0xFF0B1633), borderRadius: BorderRadius.circular(12)),
            child: const Center(child: PaIcon('play', size: 20, color: Colors.white)));
      }
      return FacField(label: isBanner ? p('banner') : p('video'), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DashedBox(
          onTap: _submitting ? null : (isBanner ? _pickBanner : _pickPromo),
          child: Row(children: [
            thumb,
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(current.isNotEmpty ? p('change') : isBanner ? p('bannerPick') : p('videoPick'), style: PaType.title.copyWith(color: Pa.ink)),
              Text(progress != null ? p('uploading', {'n': progress}) : isBanner ? p('bannerHint') : '', style: PaType.hint),
            ])),
            if (isBanner && current.isNotEmpty && progress == null) ...[
              const SizedBox(width: 12),
              FacIconBtn('crop', label: d.t('bannerCrop.reframe'), onTap: _submitting ? null : _reframeBanner),
            ],
            if (current.isNotEmpty) ...[
              const SizedBox(width: 12),
              FacIconBtn('trash', label: p('remove'), onTap: () {
                setState(() {
                  if (isBanner) { _bannerVersion++; _bannerProgress = null; _f['banner_image'] = ''; _f['banner_original'] = ''; } else { _promoVersion++; _promoProgress = null; _f['promo_video'] = ''; }
                });
              }),
            ],
          ]),
        ),
        if (progress != null) ...[const SizedBox(height: 6), ThinProgress(progress)],
      ]));
    }

    Widget editor(bool agenda) {
      final items = agenda ? _agenda : _faq;
      return FacStack(children: [
        lbl(agenda ? p('agenda') : p('faq')),
        for (final (i, (a, b)) in items.indexed) Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
          child: FacStack(children: [
            Row(children: [
              if (agenda) ...[SizedBox(width: 110, child: FacInput(controller: a, maxLength: 50, hint: p('agendaTime'))), const SizedBox(width: 8)],
              Expanded(child: FacInput(controller: agenda ? b : a, maxLength: 255, hint: agenda ? p('agendaWhat') : p('faqQuestion'))),
              if (items.length > 1) ...[
                const SizedBox(width: 8),
                FacIconBtn('close', iconSize: 16, label: p('remove'), onTap: () {
                  final row = items[i];
                  setState(() => items.removeAt(i));
                  _undo.remove(context, row, message: ref.read(dictProvider).isEn ? 'Removed' : 'Șters', undoLabel: ref.read(dictProvider).isEn ? 'Undo' : 'Anulează',
                      commit: () async => WidgetsBinding.instance.addPostFrameCallback((_) { row.$1.dispose(); row.$2.dispose(); }),
                      restore: () { if (mounted) setState(() => items.insert(i.clamp(0, items.length), row)); });
                }),
              ],
            ]),
            if (!agenda) FacInput(controller: b, maxLength: 1000, minLines: 3, hint: p('faqAnswer')),
          ]),
        ),
        PaButton(agenda ? p('agendaAdd') : p('faqAdd'), icon: 'plus', kind: PaBtnKind.soft, block: true,
            onTap: () => setState(() => items.add((_listen(TextEditingController()), _listen(TextEditingController()))))),
      ]);
    }

    final preview = _type.isEmpty ? null : FacStack(children: [
      lbl(p('preview')),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          AppCover(type: _type, seed: str(_f['title']).isNotEmpty ? str(_f['title']) : _type, banner: banner.isEmpty ? null : banner, height: 110,
              child: Positioned(left: 12, top: 12, child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(9)),
                child: Text(typeCopy(_type)[0], style: PaType.text(12, weight: FontWeight.w700, color: Pa.b800)),
              ))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(str(_f['title']).isNotEmpty ? str(_f['title']) : '…', style: PaType.text(16, weight: FontWeight.w700, color: Pa.foreground)),
            // PaPublishFlow.tsx:353: a one-day event shows its day, else the deadline.
            Text([(_facOneDay(_f) && str(_f['event_start_date']).isNotEmpty ? _day(_f['event_start_date']) : _day(_f['deadline'])), str(_f['location']), str(_f['city'])].where((x) => x.isNotEmpty).join(' · '), style: PaType.sub),
          ])),
        ]),
      ),
    ]);

    final List<Widget> body;
    switch (step) {
      case 'pick':
        body = [FacStack(children: [
          Text(p('pickHint'), style: PaType.sub),
          for (final kind in _facultyTypes) Builder(builder: (_) {
            final copy = typeCopy(kind);
            final on = _type == kind;
            return PaPressable(
              onTap: () { _reset(kind == _announcement ? facultyAnnouncementPreset() : facultyEventPreset()); setState(() => _index = 1); }, scale: .99, semanticLabel: copy[0],
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.curve,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: on ? Pa.b50 : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? Pa.b600 : Pa.b100, width: cssBorder(context, 1.5))),
                child: Row(children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(copy[0], style: PaType.title.copyWith(color: Pa.ink)),
                    const SizedBox(height: 2),
                    Text(copy.length > 1 ? copy[1] : '', style: PaType.sub),
                  ])),
                  const SizedBox(width: 12),
                  const PaIcon('chevron', size: 20, color: Pa.b300),
                ]),
              ),
            );
          }),
          Text(d.t('facultyApp.events.pickNote'), style: PaType.hint),
        ])];
      case 'when':
        body = [
          if (_type == _event) Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            PaPressable(
              onTap: () => _set('is_program', !(_f['is_program'] == true)),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p('program'), style: PaType.title.copyWith(color: Pa.ink)),
                    Text(p('programHint'), style: PaType.hint),
                  ])),
                  const SizedBox(width: 12),
                  PaSwitch(value: _f['is_program'] == true, label: p('program'), onChanged: (v) => _set('is_program', v)),
                ]),
              ),
            ),
            ExpandableSection(
              open: _f['is_program'] == true,
              child: Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: FacField(label: p('programStart'), child: FacDateField(value: str(_f['event_start_date']), title: p('programStart'), onChanged: (v) => _set('event_start_date', v)))),
                  const SizedBox(width: 10),
                  Expanded(child: FacField(label: p('programEnd'), child: FacDateField(value: str(_f['event_end_date']), title: p('programEnd'),
                      min: str(_f['event_start_date']).isEmpty ? null : str(_f['event_start_date']), onChanged: (v) => _set('event_end_date', v)))),
                ]),
              ),
            ),
          ]),
          // PaPublishFlow.tsx:390: the day and the sign-up deadline side by side.
          if (oneDay) Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: eventDayField),
            const SizedBox(width: 10),
            Expanded(child: deadlineField),
          ]) else deadlineField,
          locationField,
          cityField,
          if (_type == _event) FacField(label: p('duration'), hint: p('durationHint'), child: input('duration_hours', keyboard: TextInputType.number)),
        ];
      case 'about':
        final ids = List<int>.from(_f['competency_group_ids'] as List? ?? const []);
        body = [
          titleField,
          descriptionField,
          if (_type == _event) FacField(
            label: '',
            labelWidget: Text.rich(TextSpan(style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink), children: [
              TextSpan(text: '${p('competencies')} · '),
              TextSpan(text: p('competenciesCount', {'n': ids.length}), style: const TextStyle(color: Pa.soft)),
            ])),
            hint: p('competenciesHint'),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (id, name) in _competencies) Opacity(
                opacity: !ids.contains(id) && ids.length >= 2 ? .5 : 1,
                child: PaChip(name, selected: ids.contains(id), onTap: !ids.contains(id) && ids.length >= 2 ? null : () {
                  if (ids.contains(id)) { ids.remove(id); } else if (ids.length < 2) { ids.add(id); }
                  _set('competency_group_ids', ids);
                }),
              ),
            ]),
          ),
          tagsField,
          editor(true),
        ];
      case 'who':
        body = [
          audienceField,
          FacStack(children: [
            lbl(p('roles')),
            roleRow('participant', 'roleParticipant'),
            roleRow('volunteer', 'roleVolunteer'),
            Text(p('rolesHintFaculty'), style: PaType.hint),
          ]),
          spotsField,
          priceField,
          FacStack(children: [lbl(p('presence')), PaNote(p('presenceNote'), tone: PaNoteTone.blue)]),
        ];
      case 'media':
        body = [
          uploadBox(true),
          if (!_isAnnouncement) uploadBox(false),
          if (!_isAnnouncement) externalField,
          if (!_isAnnouncement) editor(false),
          ?preview,
          if (_create) PaNote(_isAnnouncement ? p('announcementNote') : p('points')),
        ];
      case 'content':
        final cat = str(_f['announcement_category']).isNotEmpty ? str(_f['announcement_category']) : 'anunt_oficial';
        final catIdx = _categories.indexWhere((c) => c.$1 == cat);
        body = [
          FacField(
            label: p('category'),
            hint: p('categoryHint'),
            child: SlidingGroup(
              index: catIdx < 0 ? 0 : catIdx,
              count: _categories.length,
              indicator: BoxDecoration(gradient: Pa.brandGradient, borderRadius: BorderRadius.circular(999)),
              tabBackground: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: Pa.b100)),
              builder: (context, tab) => Wrap(spacing: 8, runSpacing: 8, children: [
                for (var i = 0; i < _categories.length; i++) () {
                  final (value, k) = _categories[i];
                  final selected = cat == value;
                  final label = d.t('facultyPublic.$k');
                  return tab(i, Semantics(
                    selected: selected,
                    child: PaPressable(
                      onTap: () => _set('announcement_category', value),
                      semanticLabel: label,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 38),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        alignment: Alignment.center,
                        child: Text(label, style: PaType.text(13, weight: FontWeight.w600, color: selected ? Colors.white : Pa.b800)),
                      ),
                    ),
                  ));
                }(),
              ]),
            ),
          ),
          titleField,
          descriptionField,
        ];
      case 'details':
        body = [deadlineField, locationField, externalField, tagsField, editor(true)];
      default:
        body = const [];
    }

    return PopScope(
      canPop: !_submitting,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        FacSheetHead(title: title, onClose: _submitting ? () {} : null),
        PaSteps(count: total, current: _index),
        const SizedBox(height: 8),
        Row(children: [
          Expanded(child: lbl(stepTitle)),
          Text(p('step', {'n': _index + 1, 'total': steps.length}), style: PaType.hint),
        ]),
        const SizedBox(height: 14),
        IgnorePointer(
          ignoring: _submitting,
          child: DirectionalSwitcher(index: _index, child: FacStack(gap: 14, children: body)),
        ),
        if (step != 'pick') ...[
          const SizedBox(height: 14),
          Container(
            color: Colors.white,
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              if (_index > 0) ...[PaButton(p('back'), kind: PaBtnKind.soft, onTap: _submitting ? null : () => setState(() => _index = (_index - 1).clamp(0, steps.length - 1))), const SizedBox(width: 10)],
              Expanded(child: isLast
                  ? PaButton(submitLabel, key: const ValueKey('submit'), size: PaBtnSize.lg, block: true, onTap: _submitting || _uploading ? null : () => _submit(d))
                  : PaButton(p('next'), key: const ValueKey('next'), size: PaBtnSize.lg, block: true, onTap: () => _next(d))),
            ]),
          ),
        ],
      ]),
    );
  }
}
