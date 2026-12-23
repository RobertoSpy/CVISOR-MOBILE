import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/shell.dart' show scrollPageToTop;
import 'admin_users.dart' show AkPager;
import 'ak_kit.dart';

// features/admin/opportunities/components/PublishFor.tsx: the organization an admin posts for, and what it has already.

String _d10(Object? v) => v == null ? '' : '$v'.split('T').first;

/// The day an event happens: its own, or the last sign-up day of one saved without it.
String adminEventDay(Map<String, dynamic> o) {
  final own = _d10(o['event_start_date']);
  if (own.isNotEmpty) return own;
  final oneDay = !truthy(o['is_program']) && (o['type'] == 'autodezvoltare' || o['type'] == 'petrecere');
  return oneDay ? _d10(o['deadline']) : '';
}

/// The organization's active events on [day], so the admin does not post the same one twice.
List<Map<String, dynamic>> sameDayEvents(List<Map<String, dynamic>> events, String day) => day.isEmpty
    ? const []
    : [for (final o in events) if (o['status'] == 'active' && adminEventDay(o) == day) o];

/// First step of posting from the admin: for which organization.
class AdminOrganizationPicker extends StatefulWidget {
  const AdminOrganizationPicker({super.key});
  @override
  State<AdminOrganizationPicker> createState() => _AdminOrganizationPickerState();
}

class _AdminOrganizationPickerState extends State<AdminOrganizationPicker> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _orgs = [];
  bool _loading = true;
  String _error = '', _query = '';
  int _page = 1, _totalPages = 1, _total = 0, _size = 25, _request = 0;

  @override
  void initState() {
    super.initState();
    _load(1);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(int page) async {
    final id = ++_request;
    setState(() {
      _loading = true;
      _error = '';
    });
    try {
      final r = asMap(await api.get('/api/admin/users', {
        'page': page, 'limit': _size, 'role': 'organization', if (_query.isNotEmpty) 'search': _query,
      }));
      if (id != _request || !mounted) return;
      final pagination = asMap(r['pagination']);
      setState(() {
        _orgs = asList(r['users']);
        _total = toInt(pagination['total'], _orgs.length);
        _totalPages = toInt(pagination['totalPages'], 1).clamp(1, 1 << 30);
        _page = page;
      });
    } catch (e) {
      if (id == _request && mounted) setState(() => _error = errMsg(e, 'Nu am putut încărca organizațiile.'));
    } finally {
      if (id == _request && mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      if (v.trim() == _query) return;
      _query = v.trim();
      _load(1);
    });
  }

  @override
  Widget build(BuildContext context) => AkPage(onRefresh: () => _load(1), children: [
        const AkHead(size: 30, title: 'Publică pentru o organizație', lead: 'Alege organizația', back: AkBack(href: '/admin/create', label: 'Înapoi')),
        AkSearch(controller: _search, hint: 'Nume sau email', onChanged: _onSearch),
        if (_error.isNotEmpty)
          AkLoadFailed(message: _error, onRetry: () => _load(_page))
        else if (_orgs.isEmpty && _loading)
          const AkSkeletons(count: 5, height: 58)
        else if (_orgs.isEmpty)
          AkEmpty(_query.isNotEmpty ? 'Nicio organizație nu se potrivește căutării.' : 'Nicio organizație încă.')
        else
          AkList(children: [
            AnimatedReorderList<Map<String, dynamic>>(items: _orgs, keyOf: (o) => '${o['id']}', separator: const AkSep(), itemBuilder: (context, o) {
              final verified = truthy(o['org_verified']);
              return AkRow(
                // An unverified organization cannot publish: its row opens the account, where it is verified.
                onTap: () => context.push(verified ? '/admin/publish?org=${o['id']}' : '/admin/users/${o['id']}'),
                leading: AkAvatar(name: str(o['full_name']), url: str(o['avatar_url']), color: Pa.e700),
                title: str(o['full_name']),
                bold: true,
                clipTitle: true,
                sub: verified ? str(o['email']) : 'Neverificată: deschide fișa ca s-o verifici',
                clipSub: true,
                chevron: verified,
                trailing: verified ? null : const AkTag('Neverificată', kind: AkTagKind.am),
              );
            }),
          ]),
        if (_error.isEmpty && _orgs.isNotEmpty)
          AkPager(
            page: _page, totalPages: _totalPages, total: _total, size: _size, enabled: !_loading,
            onPage: (n) { scrollPageToTop(); _load(n); },
            onSize: (size) { setState(() => _size = size); _load(1); },
          ),
      ]);
}

/// The chosen organization and what it already has published.
class AdminOrganizationSummary extends StatefulWidget {
  const AdminOrganizationSummary({super.key, required this.name, required this.avatarUrl, required this.events, required this.total, required this.failed, required this.onRetry});
  final String name, avatarUrl;
  final List<Map<String, dynamic>>? events;
  final int total;
  final bool failed;
  final VoidCallback onRetry;
  @override
  State<AdminOrganizationSummary> createState() => _AdminOrganizationSummaryState();
}

class _AdminOrganizationSummaryState extends State<AdminOrganizationSummary> {
  static const _short = 3;
  bool _all = false;

  Widget _row(BuildContext context, Map<String, dynamic> o) {
    final day = adminEventDay(o).isNotEmpty ? adminEventDay(o) : _d10(o['deadline']);
    final type = switch (o['type']) {
      'petrecere' => 'Petrecere', 'autodezvoltare' => 'Autodezvoltare', 'recrutare' => 'Recrutare', 'sedinta' => 'Ședință', _ => 'Anunț',
    };
    final active = o['status'] == 'active';
    return AkRow(
      onTap: () => context.push('/admin/opportunities/${o['id']}'),
      title: str(o['title']),
      clipTitle: true,
      sub: [type, if (day.isNotEmpty) roDate(day, 'd MMM yyyy')].join(' · '),
      clipSub: true,
      trailing: AkTag(active ? 'Activ' : 'Încheiat', kind: active ? AkTagKind.ok : AkTagKind.brand),
    );
  }

  @override
  Widget build(BuildContext context) {
    final events = widget.events;
    return Gap(gap: 10, children: [
      Row(children: [
        AkAvatar(name: widget.name, url: widget.avatarUrl, color: Pa.e700),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.name, style: akLbl),
          Text('Apare cu numele și sigla ei', style: akHint),
        ])),
        const SizedBox(width: 8),
        AkButton('Schimbă', small: true, kind: AkBtnKind.soft, onTap: () => context.go('/admin/publish')),
      ]),
      if (widget.failed)
        AkLoadFailed(message: 'Nu am putut încărca evenimentele ei.', onRetry: widget.onRetry)
      else if (events == null)
        const AkSkeletons(count: 2, height: 52)
      else if (events.isEmpty)
        const AkNote(icon: 'CalendarEventLine', text: 'Nu are nimic publicat acum.')
      else ...[
        AnimatedNumberText('Ce are deja publicat · ${widget.total}', style: akLbl),
        AkList(flat: true, children: [for (final o in events.take(_short)) _row(context, o)]),
        if (events.length > _short) ...[
          ExpandableSection(open: _all, child: AkList(flat: true, children: [for (final o in events.skip(_short)) _row(context, o)])),
          Align(
            alignment: Alignment.centerLeft,
            child: AkButton(_all ? 'Mai puține' : 'Vezi toate', small: true, kind: AkBtnKind.ghost, onTap: () => setState(() => _all = !_all)),
          ),
        ],
      ],
    ]);
  }
}
