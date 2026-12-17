import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/api/api.dart';
import '../../core/i18n.dart';
import '../../core/ui/motion.dart';
import '../../core/session.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/shell.dart';
import '../../core/ui/widgets.dart';
import 'faculty_home.dart' show affiliationsKey;
import 'faculty_ui.dart';

// app/(faculty)/faculty/organizations: recognition requests, recognized associations and official
// partners (Fac-Organizatii).

class FacultyOrganizationsScreen extends ConsumerWidget {
  const FacultyOrganizationsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(dictProvider);
    final o = 'facultyApp.organizations';
    return PaPage(onRefresh: () async { revalidate(ref, affiliationsKey); revalidate(ref, partnershipsKey); }, children: [
      FacPageHead(back: '/faculty/profile', title: d.t('$o.title')),
      const AffiliationRequests(),
      const OfficialPartners(),
      Text(d.t('$o.footnote'), style: PaType.sub.copyWith(height: 1.5)),
    ]);
  }
}

/// Student associations that named this faculty, answered here; answered ones can be changed.
class AffiliationRequests extends ConsumerStatefulWidget {
  const AffiliationRequests({super.key});
  @override
  ConsumerState<AffiliationRequests> createState() => _AffiliationRequestsState();
}

class _AffiliationRequestsState extends ConsumerState<AffiliationRequests> {
  int? _busyId;

  Future<void> _review(Map<String, dynamic> item, String status) async {
    final d = ref.read(dictProvider);
    setState(() => _busyId = toInt(item['orgId']));
    try {
      await api.patch('/api/faculty/affiliations/${item['orgId']}', {'status': status});
      toast(status == 'approved' ? d.t('facultyAffiliations.approvedToast') : d.t('facultyAffiliations.rejectedToast'), success: true);
      ref.invalidate(swr(affiliationsKey));
      await ref.read(swr(affiliationsKey).future).catchError((_) => null);
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : d.t('facultyAffiliations.reviewFailed'), error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String a(String k) => d.t('facultyAffiliations.$k');
    String o(String k, [Map<String, Object?> v = const {}]) => d.t('facultyApp.organizations.$k', v);
    final v = ref.watch(swr(affiliationsKey));
    if (v.isLoading && !v.hasValue) return const PaSkeleton(height: 160);
    if (v.hasError && !v.hasValue) return FacLoadError(message: a('loadFailed'), onRetry: () => revalidate(ref, affiliationsKey));
    final items = asList(asMap(v.value)['affiliations']);
    final pending = items.where((i) => i['status'] == 'pending').toList();
    final approved = items.where((i) => i['status'] == 'approved').toList();
    final rejected = items.where((i) => i['status'] == 'rejected').toList();
    String since(Object? value) => value == null ? '' : dayShort(d, value);

    Widget answered(List<Map<String, dynamic>> list, String title, bool approve) => FacStack(children: [
          PaMono(title),
          FacList(children: [
            AnimatedReorderList<(int, Map<String, dynamic>)>(
              items: list.indexed.toList(),
              keyOf: (x) => '${x.$2['orgId']}',
              separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
              itemBuilder: (context, x) {
                final (i, item) = x;
                return FacRow(
                  leading: FacAv(text: facInitials(str(item['name'])), color: facTints[(i + 1) % facTints.length]),
                  title: str(item['name']), titleEllipsis: true,
                  sub: approve ? a('statusRejected') : o('since', {'date': since(item['reviewedAt'])}), subEllipsis: true,
                  trailing: PaButton(approve ? a('approve') : d.t('facultyApp.badges.withdraw'), kind: PaBtnKind.soft, size: PaBtnSize.sm,
                      onTap: _busyId == toInt(item['orgId']) ? null : () => _review(item, approve ? 'approved' : 'rejected')),
                );
              },
            ),
          ]),
        ]);

    return FacStack(gap: 16, children: [
      FacStack(children: [
        PaMono(o('pending')),
        if (pending.isEmpty) PaCard(pad: true, child: Text(a('pendingEmpty'), style: PaType.sub))
        else AnimatedReorderList<(int, Map<String, dynamic>)>(
          items: pending.indexed.toList(),
          keyOf: (x) => '${x.$2['orgId']}',
          spacing: 10,
          itemBuilder: (context, x) {
            final (i, item) = x;
            return PaCard(
              pad: true,
              child: FacStack(gap: 10, children: [
                Row(children: [
                  FacAv(text: facInitials(str(item['name'])), size: 46, fontSize: 15, color: facTints[(i + 2) % facTints.length]),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(str(item['name']), style: PaType.title),
                    Text('${o('claims', {'faculty': item['facultyName']})} · ${truthy(item['isVerified']) ? o('verified') : a('notVerifiedByCvisor')}', style: PaType.sub),
                    Text(str(item['email']), maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: PaType.hint),
                  ])),
                ]),
                if (str(item['headline']).isNotEmpty) Text(str(item['headline']), maxLines: 3, overflow: TextOverflow.ellipsis, style: PaType.sub),
                Row(children: [
                  Expanded(child: PaButton(a('approve'), kind: PaBtnKind.em, block: true, onTap: _busyId == toInt(item['orgId']) ? null : () => _review(item, 'approved'))),
                  const SizedBox(width: 8),
                  PaButton(a('reject'), kind: PaBtnKind.ghost, onTap: _busyId == toInt(item['orgId']) ? null : () => _review(item, 'rejected')),
                ]),
              ]),
            );
          },
        ),
        if (pending.isNotEmpty) Text(a('pendingHint'), style: PaType.hint),
      ]),
      if (approved.isNotEmpty) answered(approved, o('recognized'), false),
      if (rejected.isNotEmpty) answered(rejected, o('rejected'), true),
    ]);
  }
}

final partnershipsKey = key('/api/faculty/partnerships');

/// The organizations shown on the faculty's public page; added from a search of verified ones.
class OfficialPartners extends ConsumerStatefulWidget {
  const OfficialPartners({super.key});
  @override
  ConsumerState<OfficialPartners> createState() => _OfficialPartnersState();
}

class _OfficialPartnersState extends ConsumerState<OfficialPartners> {
  bool _busy = false;
  late final _undo = UndoableDelete<Object>()..addListener(() { if (mounted) setState(() {}); });

  @override
  void dispose() {
    _undo.dispose();
    super.dispose();
  }

  void _add() {
    showFacSheet(context, builder: (ctx) => _AddPartner(onBusy: (b) { if (mounted) setState(() => _busy = b); }));
  }

  void _remove(Map<String, dynamic> p) {
    final d = ref.read(dictProvider);
    String o(String k, [Map<String, Object?> v = const {}]) => d.t('facultyApp.organizations.$k', v);
    facConfirmSheet(context, title: o('removeTitle'), body: o('removeBody', {'name': p['org_name']}), cancel: d.t('common.cancel'), confirm: o('remove'), run: () async {
      // Rule 13: the row leaves at once, the request goes after the undo window.
      _undo.remove(context, p['org_id'] as Object, message: d.isEn ? 'Partner removed' : 'Partener eliminat', undoLabel: d.isEn ? 'Undo' : 'Anulează',
          onError: (e) => toast(e is ApiError && e.message.isNotEmpty ? e.message : d.t('common.loadFailed'), error: true),
          commit: () async {
            await api.delete('/api/faculty/partnerships/${p['org_id']}');
            if (!mounted) return;
            ref.invalidate(swr(partnershipsKey));
            await ref.read(swr(partnershipsKey).future).catchError((_) => null);
          });
      return true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String o(String k) => d.t('facultyApp.organizations.$k');
    final v = ref.watch(swr(partnershipsKey));
    final partners = _undo.visible(asList(asMap(v.value)['partnerships']), (p) => p['org_id'] as Object);
    final Widget body;
    if (v.hasError && !v.hasValue) {
      body = FacLoadError(message: d.t('common.loadFailed'), onRetry: () => revalidate(ref, partnershipsKey));
    } else if (!v.hasValue) {
      body = Semantics(label: d.t('common.loading'), child: const PaSkeleton(height: 80));
    } else if (partners.isEmpty) {
      body = PaCard(pad: true, child: Text(o('partnersEmpty'), style: PaType.sub));
    } else {
      body = FacList(children: [AnimatedReorderList<(int, Map<String, dynamic>)>(items: partners.indexed.toList(), keyOf: (x) => x.$2['org_id'] as Object, separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)), itemBuilder: (context, x) => Builder(builder: (context) {
        final (i, p) = x;
        return FacRow(
          leading: FacAv(text: facInitials(str(p['org_name'])), color: facTints[i % facTints.length]),
          extra: [
            PaPressable(
              onTap: () => context.push('/organizatii/${str(p['org_slug']).isNotEmpty ? p['org_slug'] : p['org_id']}'),
              child: Text(str(p['org_name']), maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: PaType.title.copyWith(color: Pa.ink)),
            ),
            Text(str(p['label']).isNotEmpty ? str(p['label']) : o('partnerLabel'), maxLines: 1, overflow: TextOverflow.ellipsis, softWrap: false, style: PaType.sub),
          ],
          trailing: FacIconBtn('close', iconSize: 16, label: o('remove'), onTap: _busy ? null : () => _remove(p)),
        );
      }))]);
    }
    return FacStack(children: [
      Row(children: [
        Expanded(child: PaMono(o('partners'))),
        const SizedBox(width: 10),
        _SoftSmall(icon: 'plus', label: o('add'), onTap: _add),
      ]),
      body,
    ]);
  }
}

/// `.btn.btn-soft.sm` with a 16px icon.
class _SoftSmall extends StatelessWidget {
  const _SoftSmall({required this.icon, required this.label, required this.onTap});
  final String icon, label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Opacity(
        opacity: onTap == null ? .55 : 1,
        child: PaPressable(
          onTap: onTap, semanticLabel: label,
          child: Container(
            height: 38, padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(color: Pa.b50, borderRadius: BorderRadius.circular(999)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              PaIcon(icon, size: 16, color: Pa.b700),
              const SizedBox(width: 8),
              Text(label, style: PaType.text(13, weight: FontWeight.w600, color: Pa.b700, height: 1)),
            ]),
          ),
        ),
      );
}

class _AddPartner extends ConsumerStatefulWidget {
  const _AddPartner({required this.onBusy});
  final ValueChanged<bool> onBusy;
  @override
  ConsumerState<_AddPartner> createState() => _AddPartnerState();
}

class _AddPartnerState extends ConsumerState<_AddPartner> {
  final _query = TextEditingController();
  final _label = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _searching = false, _searchError = false;
  int? _busy;
  Timer? _timer;
  int _req = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    _label.dispose();
    super.dispose();
  }

  void _changed(String q) {
    _timer?.cancel();
    final r = ++_req;
    setState(() { _results = []; _searchError = false; _searching = q.trim().length >= 2; });
    if (q.trim().length < 2) return;
    _timer = Timer(const Duration(milliseconds: 250), () async {
      try {
        final data = asMap(await api.get('/api/faculty/partnerships/search', {'q': q.trim()}));
        if (r == _req && mounted) setState(() => _results = asList(data['organizations']));
      } catch (_) {
        if (r == _req && mounted) setState(() => _searchError = true);
      } finally {
        if (r == _req && mounted) setState(() => _searching = false);
      }
    });
  }

  Future<void> _add(Map<String, dynamic> p) async {
    final d = ref.read(dictProvider);
    setState(() => _busy = toInt(p['org_id']));
    widget.onBusy(true);
    try {
      await api.post('/api/faculty/partnerships', {'orgUserId': p['org_id'], 'label': _label.text.trim().isEmpty ? null : _label.text.trim()});
      ref.invalidate(swr(partnershipsKey));
      await ref.read(swr(partnershipsKey).future).catchError((_) => null);
      toast(d.t('facultyApp.organizations.updated'), success: true);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      toast(e is ApiError && e.message.isNotEmpty ? e.message : d.t('common.loadFailed'), error: true);
    } finally {
      widget.onBusy(false);
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(dictProvider);
    String o(String k) => d.t('facultyApp.organizations.$k');
    final q = _query.text.trim();
    return PopScope(
      canPop: _busy == null,
      child: FacStack(gap: 14, children: [
        FacSheetHead(title: o('addTitle'), onClose: _busy != null ? () {} : null),
        FacField(label: o('search'), child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Pa.b100)),
          child: Row(children: [
            const PaIcon('search', size: 18, color: Pa.soft),
            const SizedBox(width: 8),
            Expanded(child: TextField(
              controller: _query, maxLength: 100, onChanged: _changed,
              style: PaType.text(15, weight: FontWeight.w500, color: Pa.ink, height: PaType.normalGeist),
              decoration: InputDecoration(isCollapsed: true, counterText: '', border: InputBorder.none, hintText: o('searchHint'),
                  hintStyle: PaType.text(15, weight: FontWeight.w500, color: Pa.soft, height: PaType.normalGeist)),
            )),
          ]),
        )),
        if (q.length >= 2) ...[
          FacField(label: o('label'), child: FacInput(controller: _label, maxLength: 100)),
          if (_searching) const PaSkeleton(height: 56)
          else if (_searchError) PaNote(d.t('common.loadFailed'), tone: PaNoteTone.red)
          else if (_results.isEmpty) Text(o('noResults'), style: PaType.sub)
          else FacList(flat: true, children: [
            for (final p in _results) FacRow(
              title: str(p['org_name']),
              trailing: PaButton(o('add'), size: PaBtnSize.sm, onTap: _busy != null ? null : () => _add(p)),
            ),
          ]),
        ],
      ]),
    );
  }
}
