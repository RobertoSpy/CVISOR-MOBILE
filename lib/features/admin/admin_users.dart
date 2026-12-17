import '../../core/ui/motion.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/shell.dart';
import '../../core/api/api.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/widgets.dart' show CssText, PaPressable;
import '../../core/ui/overlays.dart';
import 'admin_home.dart' show refreshSignals;
import '../common/image_lightbox.dart' show BannerZoom, zoomablePhoto;
import '../common/profile_previews.dart';
import 'admin_sheets.dart';
import 'ak_kit.dart';
import 'personal_account_status.dart';

// app/(admin)/admin/users, users/[id] and users/[id]/profile.

const _filters = [
  ('all', 'Toți'),
  ('student', 'Utilizatori'),
  ('verified_student', 'Studenți'),
  ('organization', 'Organizații'),
  ('faculty_official', 'Facultăți'),
  ('partner', 'Parteneri'),
  ('admin', 'Admini'),
  ('pending', 'De verificat'),
];

const _tints = {
  'student': Pa.b600,
  'organization': Pa.e700,
  'faculty_official': Pa.b800,
  'admin': Pa.b900,
  'partner': Pa.e700,
};

/// The status tag of a row: what matters about this account at a glance.
(String, AkTagKind) _status(Map<String, dynamic> u) => switch (u['role']) {
  'student' => personalAccountStatus(u),
  'organization' =>
    u['org_type'] == 'platform'
        ? ('Cont oficial', AkTagKind.ok)
        : truthy(u['org_verified'])
        ? ('Verificată', AkTagKind.ok)
        : ('Neverificată', AkTagKind.am),
  'faculty_official' => truthy(u['faculty_verified']) ? ('Facultate verificată', AkTagKind.ok) : ('Neverificată', AkTagKind.am),
  'partner' => ('Partener', AkTagKind.ok),
  'admin' => ('Admin', AkTagKind.brand),
  _ => (str(u['role']), AkTagKind.brand),
};

// ── /admin/users ──────────────────────────────────────────────────────────────

/// useAdminUsers: search by name or email (after 300 ms), one filter, newest first, one page at a time with a chosen size.
class AdminUsersScreen extends ConsumerStatefulWidget {
  const AdminUsersScreen({super.key, this.filter});
  final String? filter;
  @override
  ConsumerState<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends ConsumerState<AdminUsersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  List<Map<String, dynamic>> _users = [];
  Map<String, dynamic>? _counts;
  bool _loading = true;
  String _error = '', _query = '';
  late String _filter = _filters.any((f) => f.$1 == widget.filter)
      ? widget.filter!
      : 'all';
  int _page = 1, _totalPages = 1, _total = 0, _size = 25, _request = 0;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    _load(1);
  }

  @override
  void didUpdateWidget(AdminUsersScreen old) {
    super.didUpdateWidget(old);
    if (widget.filter != old.filter &&
        _filters.any((f) => f.$1 == widget.filter)) {
      _filter = widget.filter!;
      _load(1);
    }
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
      final params = <String, Object?>{'page': page, 'limit': _size};
      if (_filter == 'pending') {
        params['pending'] = 'true';
      } else if (_filter == 'student' || _filter == 'verified_student') {
        params['role'] = 'student';
        params['verifiedStudent'] = '${_filter == 'verified_student'}';
      } else if (_filter != 'all') {
        params['role'] = _filter;
      }
      if (_query.isNotEmpty) params['search'] = _query;
      final r = asMap(await api.get('/api/admin/users', params));
      if (id != _request || !mounted) return;
      // useAdminUsers.ts:47-49: a page that no longer exists (fewer accounts now) shows the last one.
      final pages = toInt(asMap(r['pagination'])['totalPages'], 1).clamp(1, 1 << 30);
      if (page > pages && page > 1) {
        _load(pages);
        return;
      }
      final rawUsers = asList(r['users']);
      final wantVerified = _filter == 'verified_student';
      final filteredUsers = (_filter == 'student' || _filter == 'verified_student')
          ? rawUsers.where((u) => str(u['role']) == 'student' && truthy(u['is_verified_student']) == wantVerified).toList()
          : rawUsers;
      setState(() {
        _users = filteredUsers;
        _total = filteredUsers.length != rawUsers.length
            ? filteredUsers.length
            : toInt(asMap(r['pagination'])['total'], rawUsers.length);
        _counts = r['counts'] is Map ? asMap(r['counts']) : null;
        _totalPages = toInt(
          asMap(r['pagination'])['totalPages'],
          1,
        ).clamp(1, 1 << 30);
        _page = page;
      });
    } catch (e) {
      if (id == _request && mounted) {
        setState(() => _error = errMsg(e, 'Nu am putut încărca utilizatorii.'));
      }
    } finally {
      if (id == _request && mounted) setState(() => _loading = false);
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final q = v.trim();
      if (q == _query) return;
      _query = q;
      _load(1);
    });
  }

  String _label((String, String) f) {
    final n = _counts?[f.$1];
    return (f.$1 == 'all' || f.$1 == 'pending') && n != null
        ? '${f.$2} · ${roNum(toInt(n))}'
        : f.$2;
  }

  @override
  Widget build(BuildContext context) {
    return AkPage(
      onRefresh: () => _load(1),
      children: [
        AkHead(
          title: 'Utilizatori',
          trailing: AkRound(
            'AddLine',
            primary: true,
            label: 'Cont nou',
            onTap: () => context.go('/admin/create'),
          ),
        ),
        AkSearch(
          controller: _search,
          hint: 'Nume sau email',
          onChanged: _onSearch,
        ),
        AkSlidingChips<String>(
          value: _filter,
          options: [for (final f in _filters) (f.$1, _label(f))],
          onChanged: (v) {
            setState(() => _filter = v);
            _load(1);
          },
        ),
        if (_filter == 'pending' && toInt(_counts?['pending']) > 0)
          Text(
            'Așteaptă verificarea: ${toInt(_counts?['pending_student'])} utilizatori · ${toInt(_counts?['pending_organization'])} organizații · ${toInt(_counts?['pending_faculty_official'])} facultăți',
            style: akHint,
          ),
        if (_error.isNotEmpty)
          AkLoadFailed(message: _error, onRetry: () => _load(_page)) // useAdminUsers.ts:94 reload() = load(page)
        else if (_users.isEmpty && _loading)
          const AkSkeletons(count: 5, height: 58)
        else if (_users.isEmpty)
          AkEmpty(
            _search.text.isNotEmpty
                ? 'Niciun cont nu se potrivește căutării.'
                : _filter == 'pending'
                ? 'Nicio verificare în așteptare.'
                : 'Niciun cont aici încă.',
          )
        else
          AkList(
            children: [
              AnimatedReorderList<Map<String, dynamic>>(items: _users, keyOf: (u) => '${u['id']}', separator: const AkSep(), itemBuilder: (context, u) {
                  final tag = _status(u);
                  return AkRow(
                    onTap: () => context.push('/admin/users/${u['id']}'),
                    leading: AkAvatar(
                      name: str(u['full_name']),
                      url: str(u['avatar_url']),
                      color: _tints[u['role']] ?? Pa.b600,
                    ),
                    title: str(u['full_name']),
                    bold: true,
                    clipTitle: true,
                    sub: str(u['email']),
                    clipSub: true,
                    trailing: AkTag(tag.$1, kind: tag.$2),
                  );
                }),
            ],
          ),
        if (_error.isEmpty && _users.isNotEmpty)
          AkPager(
            page: _page, totalPages: _totalPages, total: _total, size: _size, enabled: !_loading,
            onPage: (n) { scrollPageToTop(); _load(n); },
            onSize: (size) { setState(() => _size = size); _load(1); },
          ),
      ],
    );
  }
}

// ── /admin/users/:id ──────────────────────────────────────────────────────────

const _roleLabel = {
  'student': 'Utilizator',
  'organization': 'Organizație',
  'faculty_official': 'Facultate',
  'admin': 'Administrator',
  'partner': 'Partener',
};

/// One account: who it is, its verification switches, its profile and opportunities, a warning, deleting it.
class AdminUserScreen extends ConsumerStatefulWidget {
  const AdminUserScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<AdminUserScreen> createState() => _AdminUserScreenState();
}

class _AdminUserScreenState extends ConsumerState<AdminUserScreen> {
  Map<String, dynamic>? _user;
  String _error = '';
  bool _busy = false;
  bool _officialPageLoaded = false;
  int? _officialPageId;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = asMap(await api.get('/api/admin/users/${widget.id}/profile'));
      if (mounted) setState(() => _user = r);
      api.get('/api/admin/official-page').then((res) {
        if (!mounted) return;
        final org = asMap(res)['org'];
        setState(() {
          _officialPageLoaded = true;
          _officialPageId = org is Map ? toInt(asMap(org)['id']) : null;
        });
      }).catchError((_) {});
    } catch (e) {
      if (mounted) {
        setState(() => _error = errMsg(e, 'Nu am putut încărca contul.'));
      }
    }
  }

  Future<void> _setOfficialPage(bool on) async {
    setState(() => _busy = true);
    try {
      final r = asMap(await api.put('/api/admin/official-page', {'org_id': on ? toInt(_user!['id']) : null}));
      final org = r['org'];
      if (mounted) setState(() => _officialPageId = org is Map ? toInt(asMap(org)['id']) : null);
      final movedMap = r['moved'] is Map ? asMap(r['moved']) : null;
      final events = toInt(movedMap?['events']);
      final volunteers = toInt(movedMap?['volunteers']);
      final moved = events > 0 || volunteers > 0
          ? ' Au trecut la ea $events evenimente și $volunteers voluntari de pe conturile de admin.'
          : '';
      toast(
        on ? 'E pagina oficială CVISOR.$moved' : 'Nu mai e pagina oficială CVISOR.',
        success: true,
        duration: Duration(milliseconds: moved.isNotEmpty ? 7000 : 4000),
      );
    } catch (e) {
      toast(errMsg(e, 'Nu am putut schimba pagina CVISOR.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _askOfficialPage(bool on, String name) => showAkSheet(
        context,
        builder: (ctx) => AkSheet(
          title: on ? 'Faci din ea pagina CVISOR?' : 'Oprești pagina CVISOR?',
          footer: [
            AkButton('Renunță', kind: AkBtnKind.ghost, onTap: () => Navigator.of(ctx).pop()),
            AkButton(
              on ? 'Da, fă-o pagina CVISOR' : 'Da, oprește',
              kind: on ? AkBtnKind.primary : AkBtnKind.danger,
              enabled: !_busy,
              onTap: () {
                Navigator.of(ctx).pop();
                _setOfficialPage(on);
              },
            ),
          ],
          children: [
            Text(
              on
                  ? '„$name” devine pagina CVISOR: apare mereu la organizații, „Profil” din admin îi editează pagina, iar evenimentele CVISOR se postează din contul ei. Ce au postat adminii până acum (evenimentele, liniile de CV confirmate și voluntarii recrutărilor vechi) trece la ea.${_officialPageId != null ? ' Înlocuiește asociația care e acum pagina CVISOR.' : ''}'
                  : 'Asociația rămâne o organizație obișnuită, cu tot ce are. „Profil” din admin nu mai are ce edita până alegi altă asociație.',
              style: akSub,
            ),
          ],
        ),
      );

  Widget get _head => AkHead(
    title: 'Utilizator',
    size: 30,
    back: const AkBack(href: '/admin/users', label: 'Înapoi la utilizatori'),
  );

  Future<void> _setOrgVerified(bool v) async {
    setState(() => _busy = true);
    try {
      await api.patch('/api/admin/users/${_user!['id']}/verification', {
        'isVerified': v,
      });
      if (mounted &&
          _user!['role'] == 'organization' &&
          _user!['profileData'] is Map) {
        setState(
          () => _user = {
            ..._user!,
            'profileData': {...asMap(_user!['profileData']), 'is_verified': v},
          },
        );
      }
      toast(
        v ? 'Organizația poate publica.' : 'Verificarea a fost retrasă.',
        success: true,
      );
      refreshSignals(ref);
    } catch (e) {
      toast(errMsg(e, 'Nu am putut schimba verificarea.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setStudentVerified(bool v) async {
    setState(() => _busy = true);
    try {
      await api.patch('/api/admin/users/${_user!['id']}/student-verification', {
        'isVerified': v,
      });
      if (mounted) {
        setState(() => _user = {..._user!, 'is_verified_student': v});
      }
      toast(
        v
            ? 'Studentul a fost verificat.'
            : 'Verificarea studentului a fost revocată.',
        success: true,
      );
    } catch (e) {
      toast(errMsg(e, 'Nu am putut schimba verificarea.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _setFacultyVerified(bool v) async {
    setState(() => _busy = true);
    try {
      await api.patch('/api/admin/users/${_user!['id']}/faculty-verification', {'isVerified': v});
      if (mounted) {
        setState(() => _user = {..._user!, 'profileData': {...asMap(_user!['profileData']), 'is_verified': v}});
      }
      toast(v ? 'Facultatea a fost verificată.' : 'Verificarea facultății a fost retrasă.', success: true);
      refreshSignals(ref);
    } catch (e) {
      toast(errMsg(e, 'Nu am putut schimba verificarea.'), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user == null) {
      return AkPage(
        children: [
          _head,
          _error.isNotEmpty
              ? AkLoadFailed(message: _error, onRetry: _load)
              : const AkSkeletons(count: 3, height: 90),
        ],
      );
    }
    final role = str(user['role']);
    final pd = user['profileData'] is Map ? asMap(user['profileData']) : null;
    final org = role == 'organization' ? pd : null;
    final isOfficial = org?['org_type'] == 'platform';
    final name = str(org?['name']).isNotEmpty
        ? str(org!['name'])
        : str(user['full_name']);
    // A student's profile carries the photo as avatarUrl; an organization's and a faculty's as avatar_url (React users/[id]/page.tsx).
    final avatar = str(pd?['avatar_url']).isNotEmpty ? str(pd?['avatar_url']) : str(pd?['avatarUrl']);
    final banner = str(pd?['banner_url']).isNotEmpty ? str(pd?['banner_url']) : str(pd?['bannerUrl']);
    final opportunities = asList(org?['opportunities']);
    final fullProfileHref = pd == null
        ? null
        : role == 'organization'
        ? '/admin/users/${user['id']}/profile'
        : role == 'faculty_official'
        ? '/faculty-public/${user['id']}'
        : null;

    void openProfile() {
      if (fullProfileHref != null) {
        context.push(fullProfileHref);
        return;
      }
      showAkSheet(
        context,
        wide: true,
        builder: (_) => AkSheet(
          title: 'Profilul complet',
          children: [
            if (role == 'student' && pd != null)
              StudentProfilePreview(profile: pd)
            else
              const AkEmpty('Profilul nu a fost completat încă.', card: false),
          ],
        ),
      );
    }

    void openOpportunities() => showAkSheet(
      context,
      builder: (ctx) => AkSheet(
        title: 'Oportunitățile lor',
        children: [
          if (opportunities.isEmpty)
            const AkEmpty('Nicio oportunitate publicată.', card: false)
          else
            AkList(
              flat: true,
              children: [
                for (final o in opportunities)
                  AkRow(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      showParticipants(
                        context,
                        oppId: toInt(o['id']),
                        title: str(o['title']),
                      );
                    },
                    title: str(o['title']),
                    clipTitle: true,
                    sub: o['status'] == 'archived'
                        ? 'Arhivată'
                        : o['status'] == 'expired'
                        ? 'Expirată'
                        : 'Activă',
                    trailing: const AkTag(
                      'Participanți',
                      kind: AkTagKind.plain,
                      icon: 'TeamLine',
                    ),
                  ),
              ],
            ),
        ],
      ),
    );

    final facultyVerified = truthy(pd?['is_verified']);
    final verified = role == 'student'
        ? truthy(user['is_verified_student'])
        : role == 'organization'
        ? isOfficial || truthy(org?['is_verified'])
        : role == 'faculty_official'
        ? facultyVerified
        : true;
    final personal = role == 'student' ? personalAccountStatus(user) : null;
    final roleLabel = isOfficial ? 'Cont oficial' : personal?.$1 ?? _roleLabel[role] ?? role;
    final facts = <(String, String)>[
      ('Rol', roleLabel),
      ('Email confirmat', truthy(user['is_verified']) ? 'Da' : 'Nu'),
      if (str(user['university_domain']).isNotEmpty) ('Domeniu universitar', str(user['university_domain'])),
      if (str(pd?['faculty_name']).isNotEmpty) ('Facultate', str(pd?['faculty_name'])),
      if (role == 'student' || role == 'organization') ('Credite', toInt(pd?['points']).toString()),
      ('Cont creat', timeAgo(user['created_at'])),
      if (str(user['updated_at']).isNotEmpty) ('Ultima modificare', timeAgo(user['updated_at'])),
    ];
    final manage = role != 'admin' && !isOfficial;
    final isOfficialPage = _officialPageId != null && _officialPageId == toInt(user['id']);

    final left = <Widget>[
      if (manage)
        AkSec(kicker: 'Verificare', children: [
          AkList(children: [
            if (role == 'organization')
              AkSwitchRow(icon: 'ShieldCheckLine', title: 'Organizație verificată', sub: 'Doar organizațiile verificate pot publica',
                  value: truthy(org?['is_verified']), enabled: !_busy, onChanged: _setOrgVerified),
            if (role == 'student')
              AkSwitchRow(icon: 'CheckLine', tone: AkTone.em, title: 'Student verificat', sub: 'Pentru cine nu are email instituțional',
                  value: truthy(user['is_verified_student']), enabled: !_busy, onChanged: _setStudentVerified),
            if (role == 'faculty_official')
              AkSwitchRow(icon: 'ShieldCheckLine', title: 'Facultate verificată', sub: 'Contul vorbește în numele facultății',
                  value: facultyVerified, enabled: !_busy, onChanged: _setFacultyVerified),
          ]),
        ]),
      if (role == 'organization' && _officialPageLoaded)
        AkSec(kicker: 'Pagina CVISOR', children: [
          AkList(children: [
            AkSwitchRow(
              icon: 'VerifiedBadgeLine',
              title: 'Pagina oficială CVISOR',
              sub: isOfficialPage
                  ? 'E fața oficială CVISOR: postează evenimentele CVISOR'
                  : _officialPageId != null
                      ? 'Altă organizație e acum pagina CVISOR'
                      : 'Fă din ea fața oficială CVISOR',
              value: isOfficialPage,
              enabled: !_busy,
              onChanged: (v) => _askOfficialPage(v, name),
            ),
          ]),
        ]),
      AkSec(kicker: 'Detalii', children: [
        AkList(children: [
          for (final (k, v) in facts)
            AkRow(body: Row(children: [
              Text(k, style: PaType.text(13, color: Pa.muted, height: 1.5)), // .ak-row .s: 13px / 19.5px
              const SizedBox(width: 12),
              Expanded(child: CssText(v, textAlign: TextAlign.right, style: PaType.text(15, weight: FontWeight.w600, color: Pa.ink, height: 1.5))), // .t: 15px / 22.5px
            ])),
        ]),
      ]),
    ];
    final right = <Widget>[
      if (role != 'admin')
        AkSec(kicker: 'Profil și activitate', children: [
          AkList(children: [
            AkRow(onTap: openProfile, leading: const AkIco('EyeLine'), title: 'Profilul complet', sub: 'Cum îl văd ceilalți', chevron: true),
            if (role == 'organization')
              AkRow(onTap: openOpportunities, leading: const AkIco('Compass3Line'), title: 'Oportunitățile lor',
                  sub: opportunities.length == 1 ? '1 publicată' : '${opportunities.length} publicate', chevron: true),
          ]),
        ]),
      if (manage && role == 'student')
        AkSec(kicker: 'Credite', children: [
          AkList(children: [
            AkRow(onTap: () => showGiftCreditsSheet(context, id: user['id'], name: name, onGiven: _load),
                leading: const AkIco('GiftLine', tone: AkTone.em), title: 'Dă credite cadou', sub: 'Cu un motiv pe care utilizatorul îl vede', chevron: true),
          ]),
        ]),
      if (manage)
        AkSec(kicker: 'Acțiuni', children: [
          AkList(children: [
            AkRow(
              onTap: () => showWarnSheet(context, id: user['id'], name: name),
              leading: const AkIco('ErrorWarningLine', tone: AkTone.am),
              title: 'Trimite un avertisment oficial',
              sub: 'Cu motiv; îl primește în aplicație și pe email',
            ),
            AkRow(
              danger: true,
              onTap: () => showDeleteUserSheet(
                context,
                id: user['id'],
                name: name,
                email: str(user['email']),
                roleLabel: roleLabel,
                onDeleted: () {
                  refreshSignals(ref);
                  if (mounted) context.go('/admin/users');
                },
              ),
              leading: const AkIco('DeleteBin6Line', tone: AkTone.red),
              title: 'Șterge contul',
              sub: 'Ireversibil; utilizatorul primește email',
            ),
          ]),
        ]),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 768;

    return AkPage(
      onRefresh: _load,
      children: [
        _head,
        AkCard(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (banner.isNotEmpty)
                SizedBox(
                  height: 120,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        mediaUrl(banner),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                      BannerZoom(src: banner, title: name, bottom: 10),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    zoomablePhoto(
                      context,
                      src: avatar,
                      alt: name,
                      child: AkAvatar(name: name, url: avatar, large: true, color: role == 'organization' ? Pa.e700 : Pa.b600),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CssText(name, style: akDisp(28, height: .95)),
                          const SizedBox(height: 6),
                          CssText(str(user['email']), style: akSub),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 6, children: [
                            AkTag(roleLabel, kind: isOfficial ? AkTagKind.ok : personal?.$2 ?? AkTagKind.brand),
                            if (manage && role != 'student' && role != 'partner') AkTag(verified ? 'Verificat' : 'Neverificat', kind: verified ? AkTagKind.ok : AkTagKind.am),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (wide)
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: Gap(children: left)),
            const SizedBox(width: 16),
            Expanded(child: Gap(children: right)),
          ])
        else
          Gap(children: [...left, ...right]),
      ],
    );
  }
}

// ── /admin/users/:id/profile ──────────────────────────────────────────────────

/// An organization's whole profile for the admin, also before it is verified and has a public page.
class AdminOrganizationProfileScreen extends ConsumerStatefulWidget {
  const AdminOrganizationProfileScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<AdminOrganizationProfileScreen> createState() =>
      _AdminOrganizationProfileScreenState();
}

class _AdminOrganizationProfileScreenState
    extends ConsumerState<AdminOrganizationProfileScreen> {
  Map<String, dynamic>? _user;
  String _error = '';

  @override
  void initState() {
    super.initState();
    Future.microtask(() => refreshSignals(ref));
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = '');
    try {
      final r = asMap(await api.get('/api/admin/users/${widget.id}/profile'));
      if (mounted) setState(() => _user = r);
    } catch (e) {
      if (mounted) {
        setState(() => _error = errMsg(e, 'Nu am putut încărca profilul.'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final back = AkHead(
      title: 'Profil',
      back: AkBack(
        href: '/admin/users/${widget.id}',
        label: 'Înapoi la utilizator',
      ),
    );
    final user = _user;
    if (user == null) {
      return AkPage(
        children: _error.isNotEmpty
            ? [back, AkLoadFailed(message: _error, onRetry: _load)]
            : [const AkSkeletons(count: 3, height: 160)],
      );
    }
    if (user['role'] != 'organization' || user['profileData'] is! Map) {
      return AkPage(
        children: [
          back,
          const AkEmpty('Profilul nu a fost completat încă.', card: false),
        ],
      );
    }
    final pd = asMap(user['profileData']);
    return OrganizationProfilePreview(
      onOpenOpportunity: (id) => openPreviewById(context, id),
      profile: pd,
      opportunities: asList(pd['opportunities']),
      backHref: '/admin/users/${widget.id}',
      backLabel: 'Înapoi la utilizator',
      onRefresh: _load,
    );
  }
}

/// The pages of a list: which rows are on screen, the page numbers (first, last and those around the current
/// one) and how many rows a page shows, as on the web.
class AkPager extends StatelessWidget {
  const AkPager({super.key, required this.page, required this.totalPages, required this.total, required this.size, required this.onPage, required this.onSize, this.enabled = true});
  final int page, totalPages, total, size;
  final ValueChanged<int> onPage;
  final ValueChanged<int> onSize;
  final bool enabled;
  static const sizes = [10, 25, 50, 100];

  static List<int?> items(int page, int totalPages) {
    final wanted = {1, totalPages, page - 1, page, page + 1}.where((n) => n >= 1 && n <= totalPages).toList()..sort();
    final out = <int?>[];
    for (var i = 0; i < wanted.length; i++) {
      if (i > 0 && wanted[i] - wanted[i - 1] > 1) out.add(null);
      out.add(wanted[i]);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final from = total == 0 ? 0 : (page - 1) * size + 1, to = (page * size).clamp(0, total);
    Widget cell(String text, {int? to, bool current = false, String? label}) => Semantics(
          button: to != null, selected: current, label: label ?? text,
          child: PaPressable(
            onTap: to == null || !enabled ? null : () => onPage(to), scale: .96,
            child: Container(
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                gradient: current ? Ak.grad : null, color: current ? null : Colors.white, borderRadius: BorderRadius.circular(12),
                border: current ? null : Border.all(color: Pa.b100),
              ),
              child: Center(widthFactor: 1, heightFactor: 1, child: Opacity(opacity: to == null && !current ? .45 : 1,
                  child: ExcludeSemantics(child: Text(text, style: PaType.text(14, weight: FontWeight.w600, color: current ? Colors.white : Pa.b800))))),
            ),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AnimatedNumberText(total == 0 ? 'Niciun cont' : '${roNum(from)}–${roNum(to)} din ${roNum(total)}', style: akHint, textAlign: TextAlign.center),
        if (totalPages > 1) ...[
          const SizedBox(height: 10),
          Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
            cell('‹', to: page > 1 ? page - 1 : null, label: 'Pagina anterioară'),
            for (final n in items(page, totalPages))
              n == null ? const SizedBox(width: 20, height: 40, child: Center(child: Text('…'))) : cell('$n', to: n == page ? null : n, current: n == page, label: 'Pagina $n'),
            cell('›', to: page < totalPages ? page + 1 : null, label: 'Pagina următoare'),
          ]),
        ],
        const SizedBox(height: 10),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('Pe pagină', style: akHint),
          const SizedBox(width: 8),
          SizedBox(width: 110, child: AkSelect(
            title: 'Conturi pe pagină', value: '$size', enabled: enabled,
            options: [for (final n in sizes) ('$n', '$n', false)],
            onChanged: (v) => onSize(int.parse(v)),
          )),
        ]),
      ]),
    );
  }
}
