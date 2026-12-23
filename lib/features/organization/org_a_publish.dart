import 'package:flutter/services.dart' show TextInputFormatter;
import '../../core/format.dart';
import '../../core/numbers.dart';
import '../../core/ui/address_field.dart';
import '../common/profile_editor.dart' show paFieldDecoration, paFieldStyle;
import '../../core/ui/motion.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart' show Dio, Options;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/i18n.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/cover.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import '../auth/auth_ui.dart' show citiesProvider;
import '../common/banner_frame.dart';
import '../student/event_detail.dart' show DashedBox;
import 'org_a_common.dart';
import 'org_b_common.dart' show OrgBTimeField;
import 'org_meeting_series.dart';

// features/organization/publish/PaPublishFlow.tsx with the form state, uploads and submit of
// app/(organization)/organization/opportunities/hooks/useOpportunityHandlers.tsx.

const _minDescription = 50;
const _maxTags = 2;
const _types = ['autodezvoltare', 'petrecere', 'recrutare', 'anunt', 'sedinta'];

List<String> _stepsFor(String type) => switch (type) {
      'autodezvoltare' => ['when', 'about', 'who', 'media'],
      'petrecere' => ['when', 'about', 'entry', 'media'],
      'recrutare' => ['period', 'departments', 'publish'],
      'anunt' => ['content', 'details', 'media'],
      'sedinta' => ['when', 'agenda', 'send'],
      _ => const [],
    };

/// OpportunityFormState, with the agenda and FAQ rows and the upload state of the events page.
class OaForm extends ChangeNotifier {
  String title = '', deadline = '', type = '', availableSpots = '', price = '', location = '', city = '', description = '';
  String bannerImage = '', promoVideo = '', tags = '', skills = '', ctaUrl = '', durationHours = '';
  String? audience;
  /// banner_original: the whole picture the banner was framed from; null until a banner is picked or an event is opened (not sent).
  String? bannerOriginal;
  List<String> roles = ['participant'];
  List<int> departmentIds = [], competencies = [];
  bool isProgram = false;
  String eventStart = '', eventEnd = '';
  List<(String, String)> agenda = [('', '')];
  List<(String, String)> faq = [('', '')];
  // A meeting that repeats (features/organization/meetings): its first day is `deadline`.
  bool repeat = false;
  String repeatFrequency = 'weekly', repeatEnd = 'never', repeatUntil = '', repeatCount = '';
  /// Editing a meeting of a series: only this one ('one'), or this one and the next ones ('all', the series itself).
  int? seriesId;
  String seriesScope = 'one';
  // Upload state (useOpportunityHandlers' files and progress).
  Uint8List? bannerBytes;
  bool promoPicked = false;
  int? bannerProgress, promoProgress;

  void changed() => notifyListeners();

  /// The reset after a successful save.
  void reset() {
    title = ''; deadline = ''; type = ''; availableSpots = ''; price = ''; location = ''; city = ''; description = '';
    bannerImage = ''; promoVideo = ''; tags = ''; skills = ''; ctaUrl = ''; durationHours = ''; audience = null; bannerOriginal = null;
    roles = ['participant']; departmentIds = []; competencies = []; isProgram = false; eventStart = ''; eventEnd = '';
    agenda = [('', '')]; faq = [('', '')]; bannerBytes = null; promoPicked = false;
    _resetSeries();
    notifyListeners();
  }

  void _resetSeries() {
    repeat = false; repeatFrequency = 'weekly'; repeatEnd = 'never'; repeatUntil = ''; repeatCount = ''; seriesId = null; seriesScope = 'one';
  }

  /// openEditModal's series part: a running (or paused) series fills the switch and the rule; a stopped one does not.
  void fillSeries(Map<String, dynamic>? series, String scope) {
    _resetSeries();
    if (series != null) {
      seriesId = toInt(series['id']);
      seriesScope = scope;
      repeat = true;
      repeatFrequency = str(series['frequency']).isEmpty ? 'weekly' : str(series['frequency']);
      final until = oaDay(series['until_date']);
      repeatEnd = until.isNotEmpty ? 'date' : series['max_count'] != null ? 'count' : 'never';
      repeatUntil = until;
      repeatCount = series['max_count'] != null ? '${series['max_count']}' : '';
    }
    notifyListeners();
  }

  /// openEditModal: the event's values in the form.
  void fill(Map<String, dynamic> o, List<int> departments) {
    var dl = '';
    final raw = str(o['deadline']);
    if (raw.isNotEmpty) {
      if (RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
        dl = raw;
      } else {
        final p = DateTime.tryParse(raw);
        dl = p == null ? raw : p.toUtc().toIso8601String().substring(0, 10);
      }
    }
    title = str(o['title']); deadline = dl; type = str(o['type']);
    availableSpots = o['available_spots'] == null ? '' : '${o['available_spots']}';
    price = o['price'] == null ? '' : '${o['price']}';
    location = str(o['location']); city = str(o['city']); description = str(o['description']);
    bannerImage = str(o['banner_image']); bannerOriginal = str(o['banner_original']); promoVideo = str(o['promo_video']);
    tags = o['tags'] is List ? (o['tags'] as List).join(', ') : str(o['tags']);
    skills = o['skills'] is List ? (o['skills'] as List).join(', ') : str(o['skills']);
    ctaUrl = str(o['cta_url']);
    audience = o['audience']?.toString();
    roles = o['recruiting_roles'] is List ? (o['recruiting_roles'] as List).map((e) => '$e').toList() : ['participant'];
    departmentIds = departments;
    competencies = ((o['competency_group_ids'] as List?) ?? const []).map(toInt).toList();
    durationHours = o['duration_hours'] != null ? '${o['duration_hours']}' : '';
    isProgram = truthy(o['is_program']);
    eventStart = oaDay(o['event_start_date']);
    eventEnd = oaDay(o['event_end_date']);
    agenda = _agendaRows(o['agenda']);
    faq = _faqRows(o['faq']);
    bannerBytes = null; promoPicked = false;
    _resetSeries();
    notifyListeners();
  }

  static List<(String, String)> _agendaRows(dynamic a) {
    if (a is List) {
      final m = a.map((e) => e is String ? ('', e) : e is Map ? (str(e['time']), str(e['title']).isNotEmpty ? str(e['title']) : str(e['text'])) : ('', ''))
          .where((x) => x.$1.isNotEmpty || x.$2.isNotEmpty).toList();
      if (m.isNotEmpty) return m;
    }
    if (a is Map && str(a['text']).isNotEmpty) return [('', str(a['text']))];
    if (a is String && a.trim().isNotEmpty) return [('', a.trim())];
    return [('', '')];
  }

  static List<(String, String)> _faqRows(dynamic f) {
    if (f is List) {
      final m = f.map((e) => e is String ? ('', e) : e is Map ? (str(e['question']), str(e['answer']).isNotEmpty ? str(e['answer']) : str(e['text'])) : ('', ''))
          .where((x) => x.$1.isNotEmpty || x.$2.isNotEmpty).toList();
      if (m.isNotEmpty) return m;
    }
    if (f is Map && str(f['text']).isNotEmpty) return [('', str(f['text']))];
    if (f is String && f.trim().isNotEmpty) return [('', f.trim())];
    return [('', '')];
  }

  /// pickType: the kind picked sets its defaults (roles, title of a recruitment, the organization's banner).
  void pickType(String t, String orgBanner) {
    final wasProgram = isProgram;
    type = t;
    audience = null;
    isProgram = t == 'autodezvoltare' ? wasProgram : false;
    if (t == 'recrutare' && title.isEmpty) title = 'Recrutare voluntari';
    roles = t == 'recrutare' ? ['volunteer'] : (t == 'anunt' || t == 'sedinta') ? [] : roles.isNotEmpty ? roles : ['participant'];
    if (t == 'recrutare' && bannerImage.isEmpty) bannerImage = orgBanner;
    notifyListeners();
  }
}

// ── useOpportunityHandlers ───────────────────────────────────────────────────

const _blocked = ['idiot', 'prostu', 'stupid', 'cretin', 'retard', 'dumb', 'loser', 'hate', 'rasist', 'sexist'];

bool _allowedToken(String token) {
  final low = token.toLowerCase();
  if (token.length < 2 || token.length > 40) return false;
  if (!RegExp(r"^[\p{L}\p{N} .+#&/()'_-]+$", unicode: true).hasMatch(token)) return false;
  if (RegExp(r'(.)\1{3,}', unicode: true).hasMatch(token)) return false;
  if (_blocked.any(low.contains)) return false;
  return true;
}

List<String> _safeList(String v) => v.split(',').map((i) => i.replaceAll(RegExp(r'\s+'), ' ').trim()).where((i) => i.isNotEmpty && _allowedToken(i)).toList();

bool _checkTags(String tags) {
  final n = tags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).length;
  if (n <= _maxTags) return true;
  toast('Poți adăuga cel mult $_maxTags tag-uri. Păstrează-le pe cele mai importante.', error: true);
  return false;
}

/// A whole number typed by hand, between two limits.
bool _within(String typed, int min, int max) {
  final n = int.tryParse(typed.trim());
  return n != null && n >= min && n <= max;
}

bool _checkNumbers(OaForm f) {
  final problem = eventNumbersProblem(price: f.price, spots: f.availableSpots, hours: f.durationHours);
  if (problem != null) toast(problem, error: true);
  return problem == null;
}

bool _isProgram(OaForm f) => f.isProgram && f.type == 'autodezvoltare';
/// opportunity.ts hasEventDay: a one-day workshop or party has its own day; the deadline then only closes sign-ups.
bool _oneDay(OaForm f) => !f.isProgram && (f.type == 'autodezvoltare' || f.type == 'petrecere');

bool _checkProgramDates(OaForm f) {
  if (_oneDay(f)) {
    if (f.eventStart.isEmpty) { toast('Alege data evenimentului.', error: true); return false; }
    if (f.deadline.isNotEmpty && oaDay(f.deadline).compareTo(f.eventStart) > 0) { toast('Înscrierile trebuie să se închidă cel târziu în ziua evenimentului.', error: true); return false; }
    return true;
  }
  if (!_isProgram(f)) return true;
  if (f.eventStart.isEmpty || f.eventEnd.isEmpty) { toast('Alege prima și ultima zi a programului.', error: true); return false; }
  if (f.eventEnd.compareTo(f.eventStart) <= 0) { toast('Programul trebuie să se termine după prima zi.', error: true); return false; }
  if (f.deadline.isNotEmpty && oaDay(f.deadline).compareTo(f.eventEnd) > 0) { toast('Înscrierile trebuie să se închidă cel târziu în ultima zi a programului.', error: true); return false; }
  return true;
}

bool _deadlineInPast(String deadline) => deadline.isNotEmpty && oaDay(deadline).compareTo(bucharestDay()) < 0;

/// The payload of a create (`edit: false`) or an edit, as handleSubmit / handleEditSubmit build it.
Map<String, dynamic> _payload(OaForm f, {required bool edit}) {
  final program = _isProgram(f);
  final desc = f.description;
  final noHours = f.type == 'recrutare' || f.type == 'petrecere';
  final out = <String, dynamic>{
    'title': f.title, 'deadline': f.deadline, 'location': f.location, 'locationToken': ?addressToken(f.location), 'banner_image': f.bannerImage, 'promo_video': f.promoVideo,
    if (f.bannerOriginal != null) 'banner_original': f.bannerOriginal,
    'recruiting_roles': f.roles, 'departmentIds': f.departmentIds, 'agenda': [
      for (final a in f.agenda) if (a.$1.trim().isNotEmpty || a.$2.trim().isNotEmpty) {'time': a.$1.trim(), 'title': a.$2.trim()},
    ], 'faq': [
      for (final q in f.faq) if (q.$1.trim().isNotEmpty || q.$2.trim().isNotEmpty) {'question': q.$1.trim(), 'answer': q.$2.trim()},
    ],
    'tags': f.tags.isNotEmpty ? _safeList(f.tags) : <String>[],
    'skills': f.skills.isNotEmpty ? _safeList(f.skills) : <String>[],
    'type': f.type.isEmpty ? null : f.type,
    'competency_group_ids': f.competencies,
    'is_program': program,
    'event_start_date': (program || _oneDay(f)) && f.eventStart.isNotEmpty ? f.eventStart : null,
    'event_end_date': program && f.eventEnd.isNotEmpty ? f.eventEnd : null,
    if (f.audience != null) 'audience': f.audience,
    if (f.ctaUrl.isNotEmpty) 'cta_url': f.ctaUrl,
    if (f.city.isNotEmpty) 'city': f.city,
    if (!noHours && f.durationHours.isNotEmpty) 'duration_hours': parseNumber(f.durationHours),
  };
  if (out['type'] == null) out.remove('type');
  if (edit) {
    if (f.price.isNotEmpty) out['price'] = parseNumber(f.price);
    if (f.availableSpots.isNotEmpty) out['available_spots'] = parseNumber(f.availableSpots);
    if (desc.length >= 10) out['description'] = desc;
  } else {
    out['price'] = f.price.isEmpty ? 0 : parseNumber(f.price);
    out['available_spots'] = f.availableSpots.isEmpty ? null : parseNumber(f.availableSpots);
    final d = desc.trim().length >= _minDescription
        ? desc
        : (f.type == 'recrutare' && desc.trim().isEmpty
            ? 'Recrutăm voluntari noi! Aplică, alege departamentul în care vrei să te implici, iar organizația te contactează pentru pașii următori.'
            : null);
    if (d != null) out['description'] = d;
  }
  return out;
}

/// The API's reasons, one toast each (❌ …), as the events page shows a failed save.
void _toastSaveError(Object err, String fallback) {
  final data = err is ApiError ? err.data : null;
  final errors = data is Map ? data['errors'] : null;
  if (errors is List && errors.isNotEmpty) {
    for (final e in errors) { toast('❌ ${e is Map ? (str(e['message']).isNotEmpty ? e['message'] : e['field']) : e}', error: true); }
  } else if (data is Map && (str(data['message']).isNotEmpty || str(data['error']).isNotEmpty)) {
    toast('❌ ${str(data['message']).isNotEmpty ? data['message'] : data['error']}', error: true);
  } else if (err is ApiError && err.message.isNotEmpty) {
    toast('❌ ${err.message}', error: true);
  } else {
    toast(fallback, error: true);
  }
}

/// seriesInput: a repeating meeting's rule and what each of its meetings is posted with, as /api/meeting-series takes it.
Map<String, dynamic> _seriesInput(OaForm f) {
  final description = f.description.trim(), location = f.location.trim();
  return {
    'title': f.title.trim(),
    if (description.isNotEmpty) 'description': description,
    if (location.isNotEmpty) 'location': location,
    'locationToken': ?addressToken(location),
    'duration_hours': parseNumber(f.durationHours),
    'agenda': [
      for (final a in f.agenda) if (a.$1.trim().isNotEmpty || a.$2.trim().isNotEmpty) {'time': a.$1.trim(), 'title': a.$2.trim()},
    ],
    'frequency': f.repeatFrequency,
    'starts_on': oaDay(f.deadline),
    'until_date': f.repeatEnd == 'date' && f.repeatUntil.isNotEmpty ? f.repeatUntil : null,
    'max_count': f.repeatEnd == 'count' ? parseNumber(f.repeatCount) : null,
  };
}

/// handleSubmit: POST the new event; true when saved. [onBadges] gets the badges it unlocked.
/// A meeting that repeats starts a series instead (submitSeries); its first meeting comes back.
Future<Map<String, dynamic>?> oaCreateEvent(OaForm f, {void Function(List<Map<String, dynamic>> badges)? onBadges, Dict? d}) async {
  if (_deadlineInPast(f.deadline)) { toast('Deadline-ul nu poate fi în trecut! Te rugăm să alegi o dată din viitor.', error: true); return null; }
  if (f.type == 'sedinta' && f.repeat) {
    try {
      final data = await MeetingSeriesApi.create(_seriesInput(f));
      toast(d?.t('$msCopy.created') ?? '', success: true);
      f.reset();
      return asMap(data['opportunity']);
    } catch (e) {
      _toastSaveError(e, '❌ ${d?.t('$msCopy.failed') ?? ''}');
      return null;
    }
  }
  final payload = _payload(f, edit: false);
  if (!_checkProgramDates(f) || !_checkNumbers(f) || !_checkTags(f.tags)) return null;
  if (payload['description'] == null) {
    toast('Descrierea trebuie să aibă minim $_minDescription de caractere: ce se întâmplă, cât durează și ce primesc participanții.', error: true);
    return null;
  }
  try {
    final data = asMap(await api.post('/api/organizations/opportunities', payload));
    toast('Oportunitate creată cu succes!', success: true);
    final badges = asList(data['unlockedBadges']);
    if (badges.isNotEmpty) onBadges?.call(badges);
    f.reset();
    return data['opportunity'] is Map ? asMap(data['opportunity']) : data;
  } catch (e) {
    _toastSaveError(e, '❌ Eroare la salvarea oportunității. Verifică datele introduse.');
    return null;
  }
}

/// handleEditSubmit: PUT the event; the saved event when done.
/// A meeting of a series: "this one and the next ones" changes the series (submitSeriesEdit); the switch turned off
/// stops the series, turned on makes this meeting a series' first one ([onAdded] gets the next meeting it posted).
Future<Map<String, dynamic>?> oaUpdateEvent(Object id, OaForm f, {Map<String, dynamic>? original, Dict? d, void Function(Map<String, dynamic> next)? onAdded}) async {
  if (_deadlineInPast(f.deadline)) { toast('Deadline-ul nu poate fi în trecut! Te rugăm să alegi o dată din viitor.', error: true); return null; }
  final failed = '❌ ${d?.t('$msCopy.failed') ?? ''}';
  if (f.seriesScope == 'all' && f.seriesId != null && f.repeat) {
    try {
      final series = await MeetingSeriesApi.update(f.seriesId!, _seriesInput(f));
      toast(d?.t('$msCopy.saved') ?? '', success: true);
      final day = series['upcoming'] is Map ? str(series['upcoming']['meeting_day']) : '';
      f.reset();
      return {...?original, 'title': series['title'], 'location': series['location'], 'description': series['description'] ?? '', if (day.isNotEmpty) 'deadline': day};
    } catch (e) {
      _toastSaveError(e, failed);
      return null;
    }
  }
  final stopSeries = f.seriesId != null && !f.repeat ? f.seriesId : null;
  final startSeries = f.seriesId == null && f.type == 'sedinta' && f.repeat ? _seriesInput(f) : null;
  final payload = _payload(f, edit: true);
  if (!_checkProgramDates(f) || !_checkNumbers(f) || !_checkTags(f.tags)) return null;
  try {
    var data = asMap(await api.put('/api/organizations/opportunities/$id', payload));
    if (stopSeries != null) {
      try {
        await MeetingSeriesApi.stop(stopSeries, false);
        toast(d?.t('$msCopy.stopped') ?? '', success: true);
      } catch (e) {
        _toastSaveError(e, failed);
      }
    }
    if (startSeries != null) {
      try {
        final created = await MeetingSeriesApi.create({...startSeries, 'opportunity_id': toInt(id)});
        toast(d?.t('$msCopy.converted') ?? '', success: true);
        final saved = data['opportunity'] is Map ? asMap(data['opportunity']) : data;
        data = {...data, 'opportunity': {...saved, 'meeting_series_id': asMap(created['series'])['id']}};
        if (created['opportunity'] is Map) onAdded?.call(asMap(created['opportunity']));
      } catch (e) {
        _toastSaveError(e, failed);
      }
    }
    toast('Oportunitate actualizată!', success: true);
    f.reset();
    return data['opportunity'] is Map ? asMap(data['opportunity']) : data;
  } catch (e) {
    _toastSaveError(e, '❌ Eroare la actualizarea oportunității.');
    return null;
  }
}

const _imageExt = ['jpg', 'jpeg', 'png', 'webp', 'gif', 'avif'];

/// handleBannerChange / handleEditBannerChange: pick, frame (uploadBanner), upload the cut and the whole picture, keep both addresses.
Future<void> oaUploadBanner(OaForm f, {required bool edit}) async {
  final picked = await pickFile(images: true);
  if (picked == null) return;
  final ext = picked.name.split('.').last.toLowerCase();
  if (!_imageExt.contains(ext)) {
    toast(edit ? 'Format nedorit! Te rugăm să încarci o imagine validă.' : 'Format nedorit! Te rugăm să încarci o imagine (JPG, PNG, WEBP).', error: true);
    f.bannerProgress = null; f.changed();
    return;
  }
  try {
    final framed = await uploadBanner(picked, (p) { f.bannerProgress = p; f.changed(); });
    if (framed == null) return;
    f.bannerBytes = framed.bytes;
    f.bannerProgress = 100;
    f.bannerImage = framed.bannerImage;
    f.bannerOriginal = framed.bannerOriginal;
    f.changed();
    toast(edit ? 'Banner actualizat!' : 'Banner încărcat!', success: true);
  } catch (_) {
    f.bannerBytes = null; f.bannerProgress = null; f.changed();
    toast('Bannerul nu s-a încărcat, deci nu va apărea pe eveniment. Alege imaginea din nou.', error: true, duration: const Duration(seconds: 7));
  } finally {
    Future.delayed(const Duration(milliseconds: 450), () { f.bannerProgress = null; f.changed(); });
  }
}

/// reframe(): opens the framing again for the banner the form has, from its whole picture.
Future<void> oaReframeBanner(OaForm f, Dict d) async {
  try {
    final framed = await reframeBanner(bannerImage: f.bannerImage, bannerOriginal: f.bannerOriginal ?? '', onProgress: (p) { f.bannerProgress = p; f.changed(); });
    if (framed == null) return;
    f.bannerBytes = framed.bytes;
    f.bannerImage = framed.bannerImage;
    f.bannerOriginal = framed.bannerOriginal;
    f.changed();
  } catch (_) {
    toast(d.t('bannerCrop.failed'), error: true);
  } finally {
    if (f.bannerProgress != null) { f.bannerProgress = 100; f.changed(); }
    Future.delayed(const Duration(milliseconds: 450), () { f.bannerProgress = null; f.changed(); });
  }
}

class _VideoProblem implements Exception {
  const _VideoProblem(this.code, [this.mb = 0]);
  final String code;
  final int mb;
}

String _videoError(Object e, Dict d) {
  if (e is _VideoProblem) {
    return e.code == 'format' ? d.t('common.videoErrorFormat') : d.t('common.videoErrorTooLarge', {'size': e.mb, 'max': 100});
  }
  final data = e is ApiError ? e.data : null;
  if (data is Map && (str(data['message']).isNotEmpty || str(data['error']).isNotEmpty)) return str(data['message']).isNotEmpty ? str(data['message']) : str(data['error']);
  return d.t('common.videoErrorUpload');
}

String _withConsequence(String reason, String consequence) {
  final r = reason.trim();
  return '$r${RegExp(r'[.!?…]$').hasMatch(r) ? '' : '.'} $consequence';
}

/// uploadBunnyDirect: a Bunny upload ticket from the API, then the bytes by TUS straight to Bunny Stream.
Future<String> _uploadBunny(PickedFile file, void Function(int) onProgress) async {
  final res = asMap(await api.post('/api/upload/bunny-ticket', {'title': file.name}));
  final t = asMap(res['ticket']);
  final ext = file.name.split('.').last.toLowerCase();
  final mime = switch (ext) { 'mov' => 'video/quicktime', 'webm' => 'video/webm', 'm4v' => 'video/x-m4v', _ => 'video/mp4' };
  final auth = {
    'AuthorizationSignature': str(t['signature']), 'AuthorizationExpire': '${t['expirationTime']}',
    'VideoId': str(t['guid']), 'LibraryId': '${t['libraryId']}', 'Tus-Resumable': '1.0.0',
  };
  final dio = Dio();
  String b64(String s) => base64.encode(utf8.encode(s));
  const endpoint = 'https://video.bunnycdn.com/tusupload';
  final created = await dio.post(endpoint, options: Options(validateStatus: (_) => true, headers: {
    ...auth, 'Upload-Length': '${file.bytes.length}', 'Upload-Metadata': 'filename ${b64(file.name)},filetype ${b64(mime)}',
  }));
  final location = created.headers.value('location');
  if ((created.statusCode ?? 0) >= 300 || location == null) throw ApiError('Bunny upload failed', status: created.statusCode);
  final url = Uri.parse(endpoint).resolve(location).toString();
  final sent = await dio.patch(url, data: Stream.fromIterable([file.bytes]), onSendProgress: (a, b) { if (b > 0) onProgress((a * 100 / b).round().clamp(0, 100)); },
      options: Options(validateStatus: (_) => true, headers: {
        ...auth, 'Upload-Offset': '0', 'Content-Type': 'application/offset+octet-stream', 'Content-Length': '${file.bytes.length}',
      }));
  if ((sent.statusCode ?? 0) >= 300) throw ApiError('Bunny upload failed', status: sent.statusCode);
  return 'bunny://${t['libraryId']}/${t['guid']}';
}

/// handlePromoChange / handleEditPromoChange: check the video, upload it to Bunny, keep its bunny:// address.
Future<void> oaUploadVideo(OaForm f, Dict d, {required bool edit}) async {
  final picked = await pickFile(extensions: ['mp4', 'mov', 'm4v', 'webm']);
  if (picked == null) return;
  f.promoPicked = true;
  try {
    if (!RegExp(r'\.(mp4|mov|m4v|webm)$', caseSensitive: false).hasMatch(picked.name)) throw const _VideoProblem('format');
    if (picked.size > 100 * 1024 * 1024) throw _VideoProblem('too_large', (picked.size / (1024 * 1024)).ceil());
  } catch (e) {
    toast(_videoError(e, d), error: true, duration: const Duration(seconds: 7));
    f.promoPicked = false; f.promoProgress = null; f.changed();
    return;
  }
  f.promoProgress = 0; f.changed();
  try {
    final url = await _uploadBunny(picked, (p) { f.promoProgress = p; f.changed(); });
    f.promoProgress = 100;
    f.promoVideo = url;
    f.changed();
    toast(edit ? 'Video actualizat!' : 'Video încărcat!', success: true);
  } catch (e) {
    f.promoPicked = false; f.promoProgress = null; f.changed();
    toast(_withConsequence(_videoError(e, d), 'Videoul nu va apărea pe eveniment.'), error: true, duration: const Duration(seconds: 7));
  } finally {
    Future.delayed(const Duration(milliseconds: 450), () { f.promoProgress = null; f.changed(); });
  }
}

// ── The sheet ────────────────────────────────────────────────────────────────

/// PaSheet with a title that follows the step (the kind once it is picked), closable only when not saving.
Future<T?> _showFlowSheet<T>(BuildContext context, {required ValueNotifier<String> title, required ValueNotifier<bool> busy, required Widget Function(BuildContext) builder}) {
  return showModalBottomSheet<T>(
    context: context, useRootNavigator: true, isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.transparent,
    barrierColor: const Color(0x61132A63),
    constraints: BoxConstraints(maxWidth: 640, maxHeight: MediaQuery.sizeOf(context).height * 0.9),
    sheetAnimationStyle: const AnimationStyle(duration: Duration(milliseconds: 480), curve: Cubic(0.22, 1.12, 0.36, 1), reverseDuration: Duration(milliseconds: 280)),
    builder: (ctx) => ValueListenableBuilder<bool>(
      valueListenable: busy,
      builder: (ctx, saving, child) => PopScope(canPop: !saving, child: child!),
      child: Material(
        color: Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 24 + MediaQuery.viewInsetsOf(ctx).bottom),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(child: Container(width: 44, height: 5, decoration: BoxDecoration(color: Pa.b200, borderRadius: BorderRadius.circular(999)))),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: ValueListenableBuilder<String>(valueListenable: title, builder: (_, t, _) => Text(t, style: PaType.disp(24, height: 1.05)))),
                PaIconButton('close', flat: true, label: 'Închide', onTap: () { if (!busy.value) Navigator.of(ctx).pop(); }),
              ]),
              const SizedBox(height: 14),
              Flexible(child: builder(ctx)),
            ]),
          ),
        ),
      ),
    ),
  );
}

/// Opens the publish flow. [onSubmit] saves the form and answers whether it worked (the sheet closes then).
Future<void> openPublishFlow(BuildContext context, {required String mode, required OaForm form, required List<Map<String, dynamic>> departments,
    required Future<bool> Function() onSubmit, String orgBanner = '', int startAt = 0}) {
  final title = ValueNotifier<String>('');
  final busy = ValueNotifier<bool>(false);
  return _showFlowSheet(context, title: title, busy: busy, builder: (ctx) => _PublishFlow(
        mode: mode, form: form, departments: departments, title: title, busy: busy, orgBanner: orgBanner, startAt: startAt,
        onSubmit: () async {
          busy.value = true;
          final ok = await onSubmit();
          busy.value = false;
          if (ok && ctx.mounted) Navigator.of(ctx).pop();
        },
      ));
}

class _PublishFlow extends ConsumerStatefulWidget {
  const _PublishFlow({required this.mode, required this.form, required this.departments, required this.title, required this.busy, required this.onSubmit, required this.orgBanner, this.startAt = 0});
  final String mode, orgBanner;
  /// The step it opens on: past the kind's step when the kind is already chosen.
  final int startAt;
  final OaForm form;
  final List<Map<String, dynamic>> departments;
  final ValueNotifier<String> title;
  final ValueNotifier<bool> busy;
  final Future<void> Function() onSubmit;
  @override
  ConsumerState<_PublishFlow> createState() => _PublishFlowState();
}

class _PublishFlowState extends ConsumerState<_PublishFlow> {
  late int _index = widget.startAt;
  late bool _ticketLink = widget.form.ctaUrl.isNotEmpty;
  final _scroll = ScrollController();
  final Map<String, TextEditingController> _ctl = {};
  final List<(TextEditingController, TextEditingController)> _agenda = [];
  final List<(TextEditingController, TextEditingController)> _faq = [];
  // Rule 13: a removed agenda line or question is only hidden (and left out of the form), so undo puts it back.
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() { _pushAgenda(); _pushFaq(); }); });

  OaForm get f => widget.form;
  bool get _create => widget.mode == 'create';

  // A meeting can repeat: set when publishing, turned on when editing a meeting posted on its own, changed with
  // "this one and the next ones", or turned off (the series stops). An organization runs one series at a time.
  List<Map<String, dynamic>>? _allSeries;
  bool _seriesRequested = false;
  bool get _inSeries => !_create && f.seriesId != null;
  bool get _repeatBlocked => !_inSeries && (_allSeries ?? const []).any((s) => isOpenSeries(s) && toInt(s['id']) != f.seriesId);
  bool get _repeats => f.type == 'sedinta' && f.repeat && !_repeatBlocked && (!_inSeries || f.seriesScope == 'all');

  void _loadSeries() {
    if (_seriesRequested) return;
    _seriesRequested = true;
    MeetingSeriesApi.list().then((all) { if (mounted) setState(() => _allSeries = all); }).catchError((_) {});
  }

  @override
  void initState() {
    super.initState();
    f.addListener(_onForm);
    widget.busy.addListener(_onForm);
    _syncLists();
  }

  @override
  void dispose() {
    f.removeListener(_onForm);
    widget.busy.removeListener(_onForm);
    _scroll.dispose();
    _undo.dispose();
    for (final c in _ctl.values) { c.dispose(); }
    for (final (a, b) in [..._agenda, ..._faq]) { a.dispose(); b.dispose(); }
    super.dispose();
  }

  void _onForm() { if (mounted) setState(() {}); }

  void _syncLists() {
    for (final (a, b) in [..._agenda, ..._faq]) { a.dispose(); b.dispose(); }
    _agenda..clear()..addAll(f.agenda.map((x) => (TextEditingController(text: x.$1), TextEditingController(text: x.$2))));
    _faq..clear()..addAll(f.faq.map((x) => (TextEditingController(text: x.$1), TextEditingController(text: x.$2))));
  }

  List<(TextEditingController, TextEditingController)> get _agendaRows => _undo.visible(_agenda, (r) => r);
  List<(TextEditingController, TextEditingController)> get _faqRows => _undo.visible(_faq, (r) => r);
  void _pushAgenda() => f.agenda = [for (final (a, b) in _agendaRows) (a.text, b.text)];
  void _pushFaq() => f.faq = [for (final (a, b) in _faqRows) (a.text, b.text)];

  // The hidden row keeps its controllers; the form disposes them all together.
  void _removeRow(Object row) => _undo.remove(context, row,
      message: ref.read(dictProvider).isEn ? 'Removed' : 'Șters', undoLabel: ref.read(dictProvider).isEn ? 'Undo' : 'Anulează', commit: () async {});

  /// A text controller bound to one form field.
  TextEditingController _c(String name, String Function() get, void Function(String) set) {
    final c = _ctl.putIfAbsent(name, () {
      final c = TextEditingController(text: get());
      c.addListener(() { if (c.text != get()) { set(c.text); f.changed(); } });
      return c;
    });
    final value = get();
    if (c.text != value) c.value = TextEditingValue(text: value, selection: TextSelection.collapsed(offset: value.length));
    return c;
  }

  List<String> get _steps => _create ? ['pick', ..._stepsFor(f.type)] : _stepsFor(f.type);

  List<String> _missing(String key, Dict d) {
    const p = 'orgApp.publish';
    final out = <String>[];
    final isRec = f.type == 'recrutare';
    final isMeeting = f.type == 'sedinta';
    // Optional for a recruitment and a meeting (as the server says); when written, the minimum does not apply.
    final needsDescription = !isRec && !isMeeting && f.description.trim().length < _minDescription;
    if (['when', 'period', 'details'].contains(key)) {
      if (f.deadline.isEmpty) out.add(_oneDay(f) ? d.t('$p.fieldRegistration') : d.t('$p.fieldDeadline'));
      if (key == 'when' && _oneDay(f) && f.eventStart.isEmpty) out.add(d.t('$p.fieldEventDay'));
      if (key != 'period' && f.location.trim().isEmpty) out.add(d.t('$p.fieldLocation'));
      if (f.isProgram && f.type == 'autodezvoltare' && (f.eventStart.isEmpty || f.eventEnd.isEmpty)) out.add(d.t('$p.fieldProgram'));
      // A meeting's length is what the volunteers present get as hours.
      if (key == 'when' && isMeeting && !_within(f.durationHours, 1, 24)) out.add(d.t('$p.fieldMeetingDuration'));
      if (key == 'when' && _repeats && f.repeatEnd == 'date' && f.repeatUntil.isEmpty) out.add(d.t('$msCopy.until'));
      if (key == 'when' && _repeats && f.repeatEnd == 'count' && !_within(f.repeatCount, 1, 200)) out.add(d.t('$msCopy.count'));
    }
    if (['about', 'content', 'agenda'].contains(key)) {
      if (f.title.trim().length < 3) out.add(d.t('$p.fieldTitle'));
      if (needsDescription) out.add(d.t('$p.fieldDescription'));
    }
    if (key == 'departments') {
      if (f.title.trim().length < 3) out.add(d.t('$p.fieldTitle'));
      if (f.departmentIds.isEmpty) out.add(d.t('$p.fieldDepartments'));
    }
    if ((key == 'who' || key == 'entry') && !(f.type == 'petrecere' && _ticketLink) && f.roles.isEmpty) out.add(d.t('$p.fieldRoles'));
    return out;
  }

  void _next(Dict d) {
    final steps = _steps;
    final step = steps[_index.clamp(0, steps.length - 1)];
    final gaps = _missing(step, d);
    if (gaps.isNotEmpty) { toast(d.t('orgApp.publish.missing', {'fields': gaps.join(', ')}), error: true); return; }
    setState(() => _index = (_index + 1).clamp(0, steps.length - 1));
    if (_scroll.hasClients) _scroll.animateTo(0, duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
  }

  void _submit(Dict d) {
    final gaps = <String>{for (final s in _steps.where((s) => s != 'pick')) ..._missing(s, d)};
    if (gaps.isNotEmpty) { toast(d.t('orgApp.publish.missing', {'fields': gaps.join(', ')}), error: true); return; }
    _pushAgenda();
    _pushFaq();
    widget.onSubmit();
  }

  /// PaPublishFlow repeatSection: the "Se repetă" switch, and with it how often and until when.
  Widget _repeatSection(Dict d, String todayIso, bool submitting) {
    _loadSeries();
    final blocked = _repeatBlocked;
    final hint = blocked ? d.t('$msCopy.alreadyHas')
        : _inSeries && !f.repeat ? d.t('$msCopy.stopOnSave')
            : _inSeries && f.seriesScope != 'all' ? d.t('$msCopy.oneScopeHint')
                : d.t('$msCopy.repeatHint');
    void toggle(bool v) { f.repeat = v; f.changed(); }
    const frequencies = ['weekly', 'biweekly', 'monthly'];
    const ends = ['never', 'date', 'count'];
    final rule = ruleLabel(d, f.repeatFrequency, oaDay(f.deadline));
    Widget labelled(String label, Widget control, [String? hint]) => OaStack(gap: 6, children: [OaLbl(label), control, if (hint != null) Text(hint, style: PaType.hint)]);
    return OaStack(gap: 10, children: [
      Opacity(
        opacity: blocked ? .7 : 1,
        child: PaPressable(
          key: const ValueKey('repeat-switch'),
          onTap: submitting || blocked ? null : () => toggle(!f.repeat),
          child: _Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.t('$msCopy.repeat'), style: PaType.title.copyWith(color: Pa.ink)),
              Text(hint, style: PaType.hint),
            ])),
            const SizedBox(width: 12),
            PaSwitch(value: f.repeat && !blocked, label: d.t('$msCopy.repeat'), onChanged: submitting || blocked ? null : toggle),
          ])),
        ),
      ),
      ExpandableSection(open: _repeats, child: OaStack(gap: 10, children: [
        labelled(d.t('$msCopy.frequency'), PaSegmented(
          items: [for (final x in frequencies) d.t('$msCopy.$x')], index: frequencies.indexOf(f.repeatFrequency).clamp(0, 2),
          onChanged: (i) { if (submitting) return; f.repeatFrequency = frequencies[i]; f.changed(); },
        ), rule.isNotEmpty ? rule : d.t('$msCopy.pickDay')),
        labelled(d.t('$msCopy.end'), PaSegmented(
          items: [d.t('$msCopy.endNever'), d.t('$msCopy.endDate'), d.t('$msCopy.endCount')], index: ends.indexOf(f.repeatEnd).clamp(0, 2),
          onChanged: (i) { if (submitting) return; f.repeatEnd = ends[i]; f.changed(); },
        )),
        ExpandableSection(open: f.repeatEnd == 'date', child: labelled(d.t('$msCopy.until'), _DateField(value: f.repeatUntil, min: f.deadline.isNotEmpty ? oaDay(f.deadline) : todayIso, required: true,
            title: d.t('$msCopy.until'), enabled: !submitting, onChanged: (v) { f.repeatUntil = v; f.changed(); }))),
        ExpandableSection(open: f.repeatEnd == 'count', child: labelled(d.t('$msCopy.count'), _Ctl(controller: _c('repeatCount', () => f.repeatCount, (v) => f.repeatCount = v),
            keyboard: TextInputType.number, formatters: wholeNumberOnly, maxLength: 3, enabled: !submitting))),
      ])),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    const p = 'orgApp.publish';
    final steps = _steps;
    final step = steps.isEmpty ? 'pick' : steps[_index.clamp(0, steps.length - 1)];
    final isLast = _index >= steps.length - 1 && step != 'pick';
    final total = steps.length > (_create ? 5 : steps.length) ? steps.length : (_create ? 5 : steps.length);
    final type = f.type;
    final isParty = type == 'petrecere', isMeeting = type == 'sedinta', isRec = type == 'recrutare', isAnn = type == 'anunt';
    final uploading = f.bannerProgress != null || f.promoProgress != null;
    final submitting = widget.busy.value;
    List<String> typeCopy(String kind) => (d.node('$p.types.$kind') as List?)?.map((e) => '$e').toList() ?? [kind, ''];

    final sheetTitle = !_create ? d.t('$p.editTitle') : step == 'pick' ? d.t('$p.newTitle') : typeCopy(type).first;
    if (widget.title.value != sheetTitle) WidgetsBinding.instance.addPostFrameCallback((_) => widget.title.value = sheetTitle);

    final stepTitle = {
      'pick': d.t('$p.pickHead'), 'when': d.t('$p.stepWhen'), 'about': d.t('$p.stepAbout'), 'who': d.t('$p.stepWho'), 'entry': d.t('$p.stepEntry'),
      'media': d.t('$p.stepMedia'), 'period': d.t('$p.stepPeriod'), 'departments': d.t('$p.stepDepartments'), 'publish': d.t('$p.stepPublish'),
      'content': d.t('$p.stepContent'), 'details': d.t('$p.stepDetails'), 'agenda': d.t('$p.stepAgenda'), 'send': d.t('$p.stepSend'),
    };
    final deadlineLabel = isMeeting ? d.t('$p.deadlineMeeting') : isAnn ? d.t('$p.deadlineAnnouncement') : isRec ? d.t('$p.deadlineRecruitment')
        : f.isProgram ? d.t('$p.deadlineProgram') : d.t('$p.deadline');
    final audienceStudents = (f.audience ?? (type == 'recrutare' ? 'students' : 'all')) == 'students';
    final bannerUrl = f.bannerImage.isNotEmpty ? f.bannerImage : '';
    final submitLabel = submitting ? (_create ? d.t('$p.publishing') : d.t('$p.saving')) : uploading ? d.t('$p.waitUpload')
        : !_create ? d.t('$p.save') : isMeeting ? d.t('$p.sendInvites') : d.t('$p.publish');
    final todayIso = bucharestDay();

    Widget field(String label, Widget control, [String? hint, Widget? labelWidget]) => OaStack(gap: 6, children: [
          labelWidget ?? OaLbl(label), control, if (hint != null) Text(hint, style: PaType.hint),
        ]);
    Widget input(String name, String Function() value, void Function(String) set, {String? hint, int maxLength = 255, TextInputType? keyboard, bool area = false, double minHeight = 100}) =>
        _Ctl(controller: _c(name, value, set), hint: hint, maxLength: maxLength, keyboard: keyboard,
            formatters: name == 'price' ? decimalNumberOnly : keyboard == TextInputType.number ? wholeNumberOnly : null, area: area, minHeight: minHeight, enabled: !submitting);

    final oneDay = _oneDay(f);
    final deadlineField = field(deadlineLabel, _DateField(value: oaDay(f.deadline), min: _create ? todayIso : null, max: oneDay && f.eventStart.isNotEmpty ? f.eventStart : null, required: true, title: deadlineLabel,
        enabled: !submitting, onChanged: (v) { f.deadline = v; f.changed(); }), oneDay ? d.t('$p.deadlineHint') : null);
    // PaPublishFlow setEventDay: picking the day first fills the deadline with it; moving the day before the deadline pulls it along.
    final eventDayField = field(d.t('$p.eventDay'), _DateField(value: f.eventStart, min: _create ? todayIso : null, required: true, title: d.t('$p.eventDay'),
        enabled: !submitting, onChanged: (v) {
          final dl = oaDay(f.deadline);
          f.eventStart = v;
          if (dl.isEmpty || (v.isNotEmpty && dl.compareTo(v) > 0)) f.deadline = v;
          f.changed();
        }));
    final locationField = field(d.t('$p.location'), PaAddressField(
      controller: _c('location', () => f.location, (v) => f.location = v),
      title: d.t('$p.location'), city: () => f.city, allowOnline: true, enabled: !submitting,
      style: paFieldStyle, decoration: paFieldDecoration(hint: d.t('$p.locationPh'))));
    final cities = ref.watch(citiesProvider);
    final cityField = field(d.t('$p.city'), CustomSelect(
      value: f.city, options: cities.value ?? const [], onChanged: (v) { f.city = v; f.changed(); },
      placeholder: cities.isLoading ? 'Se încarcă orașele...' : d.t('$p.cityPh'),
      enabled: !submitting && !cities.isLoading && (cities.value ?? const []).isNotEmpty,
    ), d.t('$p.cityHint'));
    final titleField = field(d.t('$p.title'), input('title', () => f.title, (v) => f.title = v, hint: d.t('$p.titlePh'), maxLength: 200));
    Widget descriptionField([bool optional = false]) => field(optional ? d.t('$p.descriptionOptional') : d.t('$p.description'),
        input('description', () => f.description, (v) => f.description = v, hint: d.t('$p.descriptionPh'), maxLength: 2000, area: true),
        optional ? null : d.t('$p.descriptionCount', {'n': f.description.length}));
    final tagsField = field(d.t('$p.tags'), input('tags', () => f.tags, (v) => f.tags = v, hint: d.t('$p.tagsPh'), maxLength: 300), d.t('$p.tagsHint'));
    final audienceField = field(d.t('$p.audience'), PaSegmented(items: [d.t('$p.audienceAll'), d.t('$p.audienceStudents')], index: audienceStudents ? 1 : 0,
        onChanged: (i) { if (submitting) return; f.audience = i == 1 ? 'students' : 'all'; f.changed(); }));
    final priceField = field(d.t('$p.price'), input('price', () => f.price, (v) => f.price = v, hint: '0', keyboard: const TextInputType.numberWithOptions(decimal: true), maxLength: 9), d.t('$p.priceHint'));
    final spotsField = field(d.t('$p.spots'), input('spots', () => f.availableSpots, (v) => f.availableSpots = v, hint: d.t('$p.spotsPh'), keyboard: TextInputType.number, maxLength: 6), d.t('$p.spotsHint'));
    final externalField = field(d.t('$p.external'), input('cta', () => f.ctaUrl, (v) => f.ctaUrl = v, hint: d.t('$p.externalPh'), keyboard: TextInputType.url, maxLength: 500));

    Widget roleRow(String role, String path) {
      final copy = (d.node(path) as List?)?.map((e) => '$e').toList() ?? [role, ''];
      final on = f.roles.contains(role);
      return _PickCard(on: on, title: copy.first, sub: copy.length > 1 ? copy[1] : null, onTap: submitting ? null : () {
        f.roles = on ? (f.roles.where((r) => r != role).toList()) : [...f.roles, role];
        f.changed();
      });
    }

    Widget uploadBox(bool isBanner) {
      final current = isBanner ? (f.bannerBytes != null || bannerUrl.isNotEmpty) : (f.promoPicked || f.promoVideo.isNotEmpty);
      final progress = isBanner ? f.bannerProgress : f.promoProgress;
      final thumb = !current
          ? Container(width: 72, height: 52, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)),
              child: Center(child: PaIcon(isBanner ? 'edit' : 'eye', color: Pa.b600)))
          : isBanner
              ? ClipRRect(borderRadius: BorderRadius.circular(12), child: f.bannerBytes != null
                  ? Image.memory(f.bannerBytes!, width: 72, height: 52, fit: BoxFit.cover)
                  : Image.network(mediaUrl(bannerUrl), width: 72, height: 52, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(width: 72, height: 52, color: Pa.b50)))
              : Container(width: 72, height: 52, decoration: BoxDecoration(color: const Color(0xFF0B1633), borderRadius: BorderRadius.circular(12)),
                  child: const Center(child: PaIcon('play', size: 20, color: Colors.white)));
      return field(isBanner ? d.t('$p.banner') : d.t('$p.video'), Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        PaPressable(
          onTap: submitting ? null : () => isBanner ? oaUploadBanner(f, edit: !_create) : oaUploadVideo(f, d, edit: !_create), scale: .99,
          semanticLabel: isBanner ? d.t('$p.bannerPick') : d.t('$p.videoPick'),
          child: DashedBox(child: Row(children: [
            thumb,
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(current ? d.t('$p.change') : isBanner ? d.t('$p.bannerPick') : d.t('$p.videoPick'), style: PaType.title.copyWith(color: Pa.ink)),
              if (progress != null || isBanner) Text(progress != null ? d.t('$p.uploading', {'n': progress}) : d.t('$p.bannerHint'), style: PaType.hint),
            ])),
            if (isBanner && f.bannerImage.isNotEmpty && progress == null) ...[const SizedBox(width: 12), OaSmallIconButton('crop', label: d.t('bannerCrop.reframe'), color: Pa.ink, onTap: submitting ? null : () => oaReframeBanner(f, d))],
            if (current) ...[const SizedBox(width: 12), OaSmallIconButton('trash', label: d.t('$p.remove'), color: Pa.ink, onTap: submitting ? null : () {
              if (isBanner) { f.bannerImage = ''; f.bannerOriginal = ''; f.bannerBytes = null; } else { f.promoVideo = ''; f.promoPicked = false; }
              f.changed();
            })],
          ])),
        ),
        if (progress != null) ...[const SizedBox(height: 6), _ThinProgress(progress / 100)],
      ]));
    }

    Widget removeButton(VoidCallback onTap) => OaSmallIconButton('close', label: d.t('$p.remove'), size: 16, color: Pa.ink, onTap: submitting ? null : onTap);

    final agendaEditor = OaStack(children: [
      OaLbl(d.t('$p.agenda')),
      AnimatedReorderList<(TextEditingController, TextEditingController)>(items: _agendaRows, keyOf: (r) => r.$1, spacing: 8, itemBuilder: (_, row) => _Panel(child: Row(children: [
        // A program's agenda names a day or a span ("Ziua 1"); a one-day event's an hour, picked on the round clock.
        f.isProgram
            ? SizedBox(width: 110, child: _Ctl(controller: row.$1, hint: d.t('$p.agendaTime'), maxLength: 50, enabled: !submitting, onChanged: (_) => _pushAgenda()))
            : SizedBox(width: 120, child: OrgBTimeField(value: row.$1.text, title: d.t('$p.agendaTime'), onChanged: (v) => setState(() { row.$1.text = v; _pushAgenda(); }))),
        const SizedBox(width: 8),
        Expanded(child: _Ctl(controller: row.$2, hint: d.t('$p.agendaWhat'), maxLength: 255, enabled: !submitting, onChanged: (_) => _pushAgenda())),
        if (_agendaRows.length > 1) ...[const SizedBox(width: 8), removeButton(() => _removeRow(row))],
      ]))),
      PaButton(d.t('$p.agendaAdd'), icon: 'plus', kind: PaBtnKind.soft, block: true, onTap: submitting ? null : () => setState(() {
        _agenda.add((TextEditingController(), TextEditingController())); _pushAgenda();
      })),
    ]);
    final faqEditor = OaStack(children: [
      OaLbl(d.t('$p.faq')),
      AnimatedReorderList<(TextEditingController, TextEditingController)>(items: _faqRows, keyOf: (r) => r.$1, spacing: 8, itemBuilder: (_, row) => _Panel(child: OaStack(children: [
        Row(children: [
          Expanded(child: _Ctl(controller: row.$1, hint: d.t('$p.faqQuestion'), maxLength: 255, enabled: !submitting, onChanged: (_) => _pushFaq())),
          if (_faqRows.length > 1) ...[const SizedBox(width: 8), removeButton(() => _removeRow(row))],
        ]),
        _Ctl(controller: row.$2, hint: d.t('$p.faqAnswer'), maxLength: 1000, area: true, minHeight: 70, enabled: !submitting, onChanged: (_) => _pushFaq()),
      ]))),
      PaButton(d.t('$p.faqAdd'), icon: 'plus', kind: PaBtnKind.soft, block: true, onTap: submitting ? null : () => setState(() {
        _faq.add((TextEditingController(), TextEditingController())); _pushFaq();
      })),
    ]);
    final preview = type.isEmpty ? null : OaStack(children: [
      OaLbl(d.t('$p.preview')),
      Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(22), border: Border.all(color: Pa.b100)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          f.bannerBytes != null
              ? SizedBox(height: 110, child: Stack(fit: StackFit.expand, children: [Image.memory(f.bannerBytes!, fit: BoxFit.cover), Positioned(left: 12, top: 12, child: Align(alignment: Alignment.topLeft, child: OaFlag(typeCopy(type).first)))]))
              : AppCover(type: type, seed: f.title.isNotEmpty ? f.title : type, banner: bannerUrl.isEmpty ? null : bannerUrl, height: 110,
                  child: Positioned(left: 12, top: 12, child: OaFlag(typeCopy(type).first))),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(f.title.isNotEmpty ? f.title : '…', style: PaType.text(16, weight: FontWeight.w700, color: Pa.foreground)),
            Text([oneDay && f.eventStart.isNotEmpty ? f.eventStart : oaDay(f.deadline), f.location, f.city].where((s) => s.isNotEmpty).join(' · '), style: PaType.sub),
          ])),
        ]),
      ),
    ]);

    List<Widget> body;
    switch (step) {
      case 'pick':
        body = [OaStack(children: [
          Text(d.t('$p.pickHint'), style: PaType.sub),
          for (final kind in _types) Builder(builder: (_) {
            final copy = typeCopy(kind);
            final on = type == kind;
            return _Opt(on: on, title: copy.first, sub: copy.length > 1 ? copy[1] : '', onTap: () {
              f.pickType(kind, widget.orgBanner);
              setState(() => _index = 1);
            });
          }),
        ])];
      case 'when':
        body = [
          if (type == 'autodezvoltare') PaPressable(
            onTap: submitting ? null : () { f.isProgram = !f.isProgram; f.changed(); },
            child: _Panel(child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(d.t('$p.program'), style: PaType.title.copyWith(color: Pa.ink)),
                Text(d.t('$p.programHint'), style: PaType.hint),
              ])),
              const SizedBox(width: 12),
              PaSwitch(value: f.isProgram, onChanged: submitting ? null : (v) { f.isProgram = v; f.changed(); }),
            ])),
          ),
          ExpandableSection(open: f.isProgram && type == 'autodezvoltare', child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: field(d.t('$p.programStart'), _DateField(value: f.eventStart, title: d.t('$p.programStart'), enabled: !submitting, onChanged: (v) { f.eventStart = v; f.changed(); }))),
            const SizedBox(width: 10),
            Expanded(child: field(d.t('$p.programEnd'), _DateField(value: f.eventEnd, min: f.eventStart.isEmpty ? null : f.eventStart, title: d.t('$p.programEnd'), enabled: !submitting, onChanged: (v) { f.eventEnd = v; f.changed(); }))),
          ])),
          if (oneDay) eventDayField,
          deadlineField,
          locationField,
          if (!isMeeting) cityField,
          if (type == 'autodezvoltare') field(d.t('$p.duration'), input('duration', () => f.durationHours, (v) => f.durationHours = v, keyboard: TextInputType.number, maxLength: 4), d.t('$p.durationHint')),
          if (isMeeting) field(d.t('$p.meetingDuration'), input('meetingDuration', () => f.durationHours, (v) => f.durationHours = v, keyboard: TextInputType.number, maxLength: 2), d.t('$p.meetingDurationHint')),
          if (isMeeting) _repeatSection(d, todayIso, submitting),
          if (isMeeting) PaNote(d.t('$p.meetingNote'), tone: PaNoteTone.blue),
        ];
      case 'about':
        body = [
          titleField,
          descriptionField(),
          if (type == 'autodezvoltare') field('', Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (id, name) in oaCompetencies) Builder(builder: (_) {
              final on = f.competencies.contains(id);
              final blocked = !on && f.competencies.length >= 2;
              return PaChip(name, selected: on, onTap: submitting || blocked ? null : () {
                f.competencies = on ? f.competencies.where((x) => x != id).toList() : [...f.competencies, id];
                f.changed();
              });
            }),
          ]), d.t('$p.competenciesHint'), Text.rich(TextSpan(style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink), children: [
            TextSpan(text: '${d.t('$p.competencies')} · '),
            TextSpan(text: d.t('$p.competenciesCount', {'n': f.competencies.length}), style: const TextStyle(color: Pa.soft)),
          ]))),
          tagsField,
          if (!isParty) agendaEditor,
        ];
      case 'who':
        body = [
          audienceField,
          OaStack(children: [OaLbl(d.t('$p.roles')), roleRow('participant', '$p.roleParticipant'), roleRow('volunteer', '$p.roleVolunteer'), Text(d.t('$p.rolesHint'), style: PaType.hint)]),
          spotsField,
        ];
      case 'entry':
        body = [
          field(d.t('$p.ticketMode'), PaSegmented(items: [d.t('$p.ticketCvisor'), d.t('$p.ticketLink')], index: _ticketLink ? 1 : 0, onChanged: (i) {
            if (submitting) return;
            setState(() => _ticketLink = i == 1);
            if (i == 0) { f.ctaUrl = ''; f.changed(); }
          })),
          ExpandableSection(open: _ticketLink, child: field(d.t('$p.ticketUrl'), input('ticket', () => f.ctaUrl, (v) => f.ctaUrl = v, hint: 'https://…', keyboard: TextInputType.url, maxLength: 500), d.t('$p.ticketHint'))),
          priceField,
          audienceField,
          OaStack(children: [OaLbl(d.t('$p.roles')), roleRow('participant', '$p.roleGuest'), roleRow('volunteer', '$p.roleVolunteer'), Text(d.t('$p.rolesHint'), style: PaType.hint)]),
          spotsField,
        ];
      case 'media':
        body = [
          uploadBox(true),
          if (!isAnn) uploadBox(false),
          if (!isParty && !isAnn) externalField,
          if (!isAnn) faqEditor,
          ?preview,
          if (_create) PaNote(isAnn ? d.t('$p.announcementNote') : d.t('$p.points')),
        ];
      case 'period':
        body = [deadlineField, cityField, PaNote(d.t('$p.recruitmentStart'), tone: PaNoteTone.blue)];
      case 'departments':
        final active = widget.departments.where((x) => truthy(x['is_active'])).toList();
        body = [
          OaStack(children: [
            OaLbl(d.t('$p.departments')),
            if (active.isEmpty) PaNote(d.t('$p.noDepartments'), tone: PaNoteTone.amber)
            else for (final x in active) Builder(builder: (_) {
              final id = toInt(x['id']);
              final on = f.departmentIds.contains(id);
              return _PickCard(on: on, title: str(x['name']), onTap: submitting ? null : () {
                f.departmentIds = on ? f.departmentIds.where((y) => y != id).toList() : [...f.departmentIds, id];
                f.changed();
              });
            }),
            Text(d.t('$p.departmentsHint'), style: PaType.hint),
          ]),
          spotsField,
          titleField,
          descriptionField(true),
        ];
      case 'publish':
        body = [
          PaNote(d.t('$p.recruitmentProcess'), tone: PaNoteTone.blue),
          audienceField,
          PaNote(d.t('$p.recruitmentJoin')),
          if (_create) Text(d.t('$p.recruitmentBanner'), style: PaType.hint) else uploadBox(true),
          ?preview,
          if (_create) PaNote(d.t('$p.points')),
        ];
      case 'content':
        body = [titleField, descriptionField()];
      case 'details':
        body = [deadlineField, locationField, externalField, tagsField, agendaEditor];
      case 'agenda':
        body = [titleField, descriptionField(true), agendaEditor, PaNote(d.t('$p.meetingCv'), tone: PaNoteTone.blue)];
      case 'send':
        body = [?preview, PaNote(d.t('$p.meetingSent'))];
      default:
        body = const [];
    }

    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Flexible(child: SingleChildScrollView(
        controller: _scroll,
        child: OaStack(gap: 14, children: [
          OaStack(children: [
            PaSteps(count: total, current: _index),
            Row(children: [
              Expanded(child: OaLbl(stepTitle[step] ?? '')),
              // How many steps there are depends on the type, so the count waits for it.
              if (step != 'pick') Text(d.t('$p.step', {'n': _index + 1, 'total': steps.length}), style: PaType.hint),
            ]),
          ]),
          DirectionalSwitcher(index: _index, child: IgnorePointer(ignoring: submitting, child: OaStack(gap: 14, children: body))),
        ]),
      )),
      if (step != 'pick') Container(
        color: Colors.white,
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          if (_index > 0) ...[PaButton(d.t('$p.back'), kind: PaBtnKind.soft, onTap: submitting ? null : () => setState(() => _index = (_index - 1).clamp(0, steps.length - 1))), const SizedBox(width: 10)],
          Expanded(child: isLast
              ? PaButton(submitLabel, key: const ValueKey('submit'), size: PaBtnSize.lg, block: true, busy: false, onTap: submitting || uploading ? null : () => _submit(d))
              : PaButton(d.t('$p.next'), key: const ValueKey('next'), size: PaBtnSize.lg, block: true, onTap: () => _next(d))),
        ]),
      ),
    ]);
  }
}

/// `.ctl`: 48 tall (a textarea 100), radius 14, b100 border on #fbfdff, 15/500; focus b600.
class _Ctl extends StatelessWidget {
  const _Ctl({required this.controller, this.hint, this.maxLength = 255, this.keyboard, this.formatters, this.area = false, this.minHeight = 100, this.enabled = true, this.onChanged});
  final TextEditingController controller;
  final String? hint;
  final int maxLength;
  final TextInputType? keyboard;
  final List<TextInputFormatter>? formatters;
  final bool area, enabled;
  final double minHeight;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) {
    OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
    final field = TextField(
      controller: controller, keyboardType: area ? TextInputType.multiline : keyboard, maxLength: maxLength, buildCounter: paCounter, enabled: enabled, onChanged: onChanged, inputFormatters: formatters, textInputAction: area ? null : TextInputAction.next,
      minLines: area ? ((minHeight - 26) / 22.5).floor().clamp(1, 10) : 1, maxLines: area ? null : 1,
      style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink, height: area ? 1.5 : PaType.normalGeist),
      decoration: InputDecoration(
        hintText: hint, isDense: true, filled: true, fillColor: const Color(0xFFFBFDFF),
        hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: area ? 1.5 : PaType.normalGeist),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: b(Pa.b100), enabledBorder: b(Pa.b100), disabledBorder: b(Pa.b100), focusedBorder: b(Pa.b600, 1.5),
      ),
    );
    return area ? ConstrainedBox(constraints: BoxConstraints(minHeight: minHeight), child: field) : field;
  }
}

/// `.panel`: padding 14, radius 18, b50.
class _Panel extends StatelessWidget {
  const _Panel({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(14), decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(18)), child: child);
}

/// `.opt`: a kind to pick (padding 16, radius 18, 1.5 b100 border; chosen b600 on b50) with the chevron.
class _Opt extends StatelessWidget {
  const _Opt({required this.on, required this.title, required this.sub, required this.onTap});
  final bool on;
  final String title, sub;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Semantics(selected: on, child: PaPressable(
        onTap: onTap, scale: .99,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200), padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: on ? Pa.b50 : Colors.white, borderRadius: BorderRadius.circular(18), border: Border.all(color: on ? Pa.b600 : Pa.b100, width: cssBorder(context, 1.5))),
          child: Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: PaType.title.copyWith(color: Pa.ink)),
              const SizedBox(height: 2),
              Text(sub, style: PaType.sub),
            ])),
            const SizedBox(width: 12),
            chevron,
          ]),
        ),
      ));
}

/// `.pickrow.card`: white, radius 18, the check box; ticked rows get a 2px e500 ring instead of the shadow.
class _PickCard extends StatelessWidget {
  const _PickCard({required this.on, required this.title, this.sub, this.onTap});
  final bool on;
  final String title;
  final String? sub;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Semantics(selected: on, child: PaPressable(
        onTap: onTap, scale: .99,
        child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18),
              boxShadow: on ? const [BoxShadow(color: Pa.e500, spreadRadius: 2)] : Pa.shadow),
          child: Row(children: [
            OaPickBox(on: on),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(title, style: PaType.title.copyWith(color: Pa.ink)),
              if (sub != null) Text(sub!, style: PaType.sub),
            ])),
          ]),
        ),
      ));
}

/// `.fill.thin` without the grow animation: the upload's progress.
class _ThinProgress extends StatelessWidget {
  const _ThinProgress(this.value);
  final double value;
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(height: 8, color: Pa.b50, child: FractionallySizedBox(alignment: Alignment.centerLeft, widthFactor: value.clamp(0, 1),
            child: const DecoratedBox(decoration: BoxDecoration(gradient: Pa.fillGradient)))),
      );
}

/// app-kit DateField: the date in words ("27 octombrie 2026"), a calendar in a sheet with Today and Clear.
class _DateField extends ConsumerWidget {
  const _DateField({required this.value, required this.onChanged, required this.title, this.min, this.max, this.required = false, this.enabled = true});
  final String value, title;
  final String? min, max;
  final bool required, enabled;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final en = d.isEn;
    final parsed = DateTime.tryParse(value);
    final label = parsed == null ? '' : _monthDay(parsed, en);
    return PaPressable(
      onTap: enabled ? () async {
        final picked = await showPaSheet<String>(context, title: title, builder: (ctx) => _Calendar(value: value, min: min, max: max, clearable: !required, en: en));
        if (picked != null) onChanged(picked);
      } : null,
      scale: .99,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: const Color(0xFFFBFDFF), borderRadius: BorderRadius.circular(14), border: Border.all(color: Pa.b100)),
        child: Row(children: [
          Expanded(child: Text(label.isNotEmpty ? label : (en ? 'Pick a date' : 'Alege data'), maxLines: 1, overflow: TextOverflow.ellipsis,
              style: PaType.text(15, weight: FontWeight.w500, color: label.isNotEmpty ? Pa.ink : Pa.soft, height: PaType.normalGeist))),
          const SizedBox(width: 8),
          const PaIcon('calendar', size: 18, color: Pa.soft),
        ]),
      ),
    );
  }
}

const _monthsRo = ['ianuarie', 'februarie', 'martie', 'aprilie', 'mai', 'iunie', 'iulie', 'august', 'septembrie', 'octombrie', 'noiembrie', 'decembrie'];
const _monthsEn = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
String _monthDay(DateTime d, bool en) => '${d.day} ${(en ? _monthsEn : _monthsRo)[d.month - 1]} ${d.year}';
String _iso(int y, int m, int d) => '${y.toString().padLeft(4, '0')}-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';

class _Calendar extends StatefulWidget {
  const _Calendar({required this.value, required this.min, this.max, required this.clearable, required this.en});
  final String value;
  final String? min, max;
  final bool clearable, en;
  @override
  State<_Calendar> createState() => _CalendarState();
}

class _CalendarState extends State<_Calendar> {
  late DateTime _view;
  late final String _today;

  @override
  void initState() {
    super.initState();
    _today = bucharestDay();
    final minIso = widget.min == null ? null : oaDay(widget.min);
    final start = DateTime.tryParse(widget.value) ?? DateTime.tryParse(minIso != null && minIso.compareTo(_today) > 0 ? minIso : _today)!;
    _view = DateTime(start.year, start.month);
  }

  bool _outside(String c) => (widget.min != null && c.compareTo(oaDay(widget.min)) < 0) || (widget.max != null && c.compareTo(oaDay(widget.max)) > 0);

  @override
  Widget build(BuildContext context) {
    final en = widget.en;
    final lead = (DateTime(_view.year, _view.month, 1).weekday + 6) % 7;
    final count = DateTime(_view.year, _view.month + 1, 0).day;
    final weekdays = en ? ['M', 'T', 'W', 'T', 'F', 'S', 'S'] : ['L', 'M', 'M', 'J', 'V', 'S', 'D'];
    final cells = [...List.filled(lead, 0), for (var i = 1; i <= count; i++) i];
    final month = '${(en ? _monthsEn : _monthsRo)[_view.month - 1]} ${_view.year}';
    Widget nav(String icon, String label, int delta) => PaPressable(
          onTap: () => setState(() => _view = DateTime(_view.year, _view.month + delta)), semanticLabel: label,
          child: Container(width: 40, height: 40, decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(12)),
              child: Center(child: Transform.rotate(angle: icon == 'left' ? 3.14159 : 0, child: const PaIcon('chevron', size: 20, color: Pa.ink)))),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        nav('left', en ? 'Previous month' : 'Luna anterioară', -1),
        Expanded(child: Text(month[0].toUpperCase() + month.substring(1), textAlign: TextAlign.center, style: PaType.text(17, weight: FontWeight.w700, color: Pa.ink))),
        nav('right', en ? 'Next month' : 'Luna următoare', 1),
      ]),
      const SizedBox(height: 10),
      DirectionalSwitcher(
        index: _view.year * 12 + _view.month,
        child: GridView.count(
          crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 4, crossAxisSpacing: 4,
          children: [
            for (final w in weekdays) Center(child: Text(w, style: PaType.text(12, weight: FontWeight.w600, color: Pa.soft))),
            for (var i = 0; i < cells.length; i++) cells[i] == 0 ? const SizedBox() : Builder(builder: (ctx) {
              final c = _iso(_view.year, _view.month, cells[i]);
              final chosen = c == oaDay(widget.value);
              final disabled = _outside(c);
              return Opacity(
                opacity: disabled ? .35 : 1,
                child: PaPressable(
                  onTap: disabled ? null : () => Navigator.of(context).pop(c), scale: .92,
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: chosen ? Pa.brandGradient : null, borderRadius: BorderRadius.circular(14),
                      border: !chosen && c == _today ? Border.all(color: Pa.b200, width: 2) : null,
                    ),
                    alignment: Alignment.center,
                    child: Text('${cells[i]}', style: PaType.text(15, weight: FontWeight.w600, color: chosen ? Colors.white : disabled ? Pa.soft : Pa.ink)),
                  ),
                ),
              );
            }),
          ],
        ),
      ),
      const SizedBox(height: 14),
      Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        if (widget.clearable && widget.value.isNotEmpty) ...[
          PaButton(en ? 'Clear' : 'Șterge', kind: PaBtnKind.ghost, size: PaBtnSize.sm, onTap: () => Navigator.of(context).pop('')),
          const SizedBox(width: 8),
        ],
        PaButton(en ? 'Today' : 'Azi', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: _outside(_today) ? null : () => Navigator.of(context).pop(_today)),
      ]),
    ]);
  }
}
