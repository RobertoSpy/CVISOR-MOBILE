import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/external_links.dart';
import '../../core/theme/type.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/widgets.dart';
import 'overlay_editor.dart';
import 'reg_kit.dart';

// Issued documents, attestations, the letterhead and the templates.

String verifyPath(Object? uuid) => '/document/$uuid';

class DocumentCard extends StatelessWidget {
  const DocumentCard({super.key, required this.document, this.access, required this.onChanged});
  final Map<String, dynamic> document;

  /// The organization side; null for the volunteer's own documents.
  final RegAccess? access;
  final Future<void> Function() onChanged;
  @override
  Widget build(BuildContext context) {
    final d = document, status = str(d['status']), a = access;
    final name = '${str(d['kind'])}-${str(d['number'], '${d['id']}')}';
    final file = '/api/registry/documents/${d['id']}/file';
    Future<void> post(String action, [Object? body]) async {
      await regApi.post<dynamic>(regPath(a!.orgId, 'documents/${d['id']}/$action'), body);
      toast('Salvat.', success: true);
      await onChanged();
    }
    return RegCard(
      title: '${documentKindLabels[d['kind']] ?? ''}${d['number'] != null ? ' nr. ${d['number']}' : ''}', status: (documentStatusLabels[status] ?? status, toneOf(status)),
      reason: str(d['status_reason']),
      lines: [a == null ? str(d['org_name']) : str(d['person_name']), '${fmtDay(d['issued_on'])}${d['total_minutes'] != null ? ' · ${fmtMinutes(d['total_minutes'])}' : ''}',
        if (a != null && str(d['last_error']).isNotEmpty) 'Eroare: ${d['last_error']}',
        if (d['signed_at'] != null) 'Semnat de organizație la ${fmtDay(d['signed_at'])}. Acesta e exemplarul care se descarcă.'
        else if (a != null && status == 'ready') 'Dacă semnezi olograf sau cu ROeID: deschide PDF-ul, semnează-l și încarcă-l înapoi.'],
      actions: [
        // A replaced or revoked copy stays readable in the form it was issued.
        if (status == 'ready' || status == 'superseded' || status == 'revoked') ...[
          RegAction('Deschide', () => openPrivateFile(context, file, name), icon: 'eye'),
          RegAction('Distribuie', () => sharePrivateFile(file, name), icon: 'share'),
        ],
        if (str(d['verify_uuid']).isNotEmpty && status != 'pending' && status != 'failed') RegAction('Pagina de verificare', () async => context.push(verifyPath(d['verify_uuid'])), icon: 'shield'),
        if (a != null && a.has('documents_issue')) ...[
          if (status == 'failed' || status == 'pending') RegAction('Reia generarea', () => post('retry')),
          if (status == 'ready') RegAction(d['signed_at'] != null ? 'Înlocuiește exemplarul semnat' : 'Încarcă exemplarul semnat', () async {
            if (await pickAndUpload(regPath(a.orgId, 'documents/${d['id']}/signed-copy'), done: 'Exemplarul semnat a fost încărcat.')) await onChanged();
          }, icon: 'plus'),
          if (status == 'ready') RegAction('Revocă', () async { final r = await askReason(context, 'Revocă documentul', danger: true); if (r != null) await post('revoke', {'reason': r}); }, kind: PaBtnKind.red),
        ],
      ],
    );
  }
}

/// The purpose of an attestation, picked from the usual ones; "Altul" is written.
const attestationPurposeFields = [
  RegField('purpose_kind', 'Scopul', type: RegType.select, required: true, options: [('scholarship', 'Bursă'), ('internship', 'Internship'), ('employer', 'Angajator'), ('other', 'Altul')]),
  RegField('purpose', 'Alt scop', required: true, hint: 'Scrie pentru ce îți trebuie adeverința', visible: _isOther),
];
bool _isOther(Map<String, dynamic> v) => v['purpose_kind'] == 'other';
const _purposeText = {'scholarship': 'dosar de bursă', 'internship': 'dosar de internship', 'employer': 'angajator'};
Map<String, dynamic> withPurpose(Map<String, dynamic> v) {
  final kind = v.remove('purpose_kind');
  return {...v, 'purpose': kind == 'other' ? v['purpose'] : _purposeText[kind]};
}

class OrgDocuments extends StatefulWidget {
  const OrgDocuments({super.key, required this.access});
  final RegAccess access;
  @override
  State<OrgDocuments> createState() => _OrgDocumentsState();
}

class _OrgDocumentsState extends State<OrgDocuments> {
  String _kind = '';
  @override
  Widget build(BuildContext context) => RegCol([
        RegChips(items: [('', 'Toate'), ...optionsOf(documentKindLabels)], value: _kind, onChanged: (v) => setState(() => _kind = v)),
        RegLoad<List<Map<String, dynamic>>>(
          key: ValueKey('docs-$_kind'),
          load: () async => asList(asMap(await regApi.get(regPath(widget.access.orgId, 'documents'), {'kind': _kind.isEmpty ? null : _kind}))['documents']),
          builder: (context, rows, reload) => RegCol([
            if (rows.isEmpty) const PaEmpty(icon: 'doc', title: 'Niciun document emis'),
            for (final d in rows) DocumentCard(document: d, access: widget.access, onChanged: reload),
          ]),
        ),
      ]);
}

class MyDocuments extends StatelessWidget {
  const MyDocuments({super.key});
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get('/api/registry/me/documents'))['documents']),
        builder: (context, rows, reload) => RegCol([
          if (rows.isEmpty) const PaEmpty(icon: 'doc', title: 'Niciun document încă', text: 'Certificatele, rapoartele și adeverințele emise de organizațiile tale apar aici.'),
          for (final d in rows) DocumentCard(document: d, onChanged: reload),
        ]),
      );
}

// ── Attestations ────────────────────────────────────────────────────────────

class MyAttestations extends StatelessWidget {
  const MyAttestations({super.key, required this.organizations});
  final List<Map<String, dynamic>> organizations;
  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get('/api/registry/me/attestations'))['attestations']),
        builder: (context, rows, reload) => RegCol([
          if (organizations.isNotEmpty) RegAction('Cere o adeverință', () async {
            if (await regForm(context, title: 'Cere o adeverință', submit: 'Trimite', fields: [
              RegField('org_id', 'Organizația', type: RegType.select, required: true, options: [for (final o in organizations) ('${o['org_id']}', str(o['org_name']))], initial: organizations.length == 1 ? organizations.first['org_id'] : null),
              const RegField('type', 'Tipul', type: RegType.select, required: true, options: [('member', 'De membru'), ('volunteer', 'De voluntar')], initial: 'volunteer'),
              ...attestationPurposeFields,
              const RegField('include_hours', 'Include orele confirmate', type: RegType.toggle),
            ], onSubmit: (v) async => regApi.post<dynamic>('/api/registry/me/attestations', {...withPurpose(v), 'org_id': toInt(v['org_id'])}))) {
              toast('Cererea a fost trimisă.', success: true);
              await reload();
            }
          }, kind: PaBtnKind.blue, icon: 'plus'),
          if (rows.isEmpty) const PaEmpty(icon: 'doc', title: 'Nicio adeverință cerută'),
          for (final a in rows) RegCard(title: 'Adeverință de ${a['type'] == 'member' ? 'membru' : 'voluntar'}', status: (requestStatusLabels[a['status']] ?? '', toneOf(str(a['status']))),
              reason: str(a['reason']), lines: [str(a['org_name']), '${a['purpose']}${truthy(a['include_hours']) ? ' · cu ore' : ''}', fmtDay(a['created_at'])],
              actions: [if (a['document_id'] != null) RegAction('Deschide', () => openPrivateFile(context, '/api/registry/documents/${a['document_id']}/file', 'adeverinta-${a['id']}'), icon: 'eye')]),
        ]),
      );
}

class OrgAttestations extends StatelessWidget {
  const OrgAttestations({super.key, required this.access});
  final RegAccess access;
  Future<bool> _new(BuildContext context) async {
    final people = asList(asMap(await regApi.get(regPath(access.orgId, 'people')))['people']).where((p) => p['student_id'] != null).toList();
    if (!context.mounted) return false;
    return regForm(context, title: 'Adeverință nouă', fields: [
      RegField('student_id', 'Persoana', type: RegType.select, required: true, options: [for (final p in people) ('${p['student_id']}', str(p['full_name']))]),
      const RegField('type', 'Tipul', type: RegType.select, required: true, options: [('member', 'De membru'), ('volunteer', 'De voluntar')], initial: 'member'),
      ...attestationPurposeFields, const RegField('include_hours', 'Include orele confirmate', type: RegType.toggle),
    ], onSubmit: (v) async => regApi.post<dynamic>(regPath(access.orgId, 'attestations'), {...withPurpose(v), 'student_id': toInt(v['student_id'])}));
  }

  @override
  Widget build(BuildContext context) => RegLoad<List<Map<String, dynamic>>>(
        load: () async => asList(asMap(await regApi.get(regPath(access.orgId, 'attestations')))['attestations']),
        builder: (context, rows, reload) => RegCol([
          if (access.has('documents_issue')) RegAction('Adeverință nouă', () async { if (await _new(context)) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
          if (rows.isEmpty) const PaEmpty(icon: 'doc', title: 'Nicio cerere'),
          for (final a in rows) RegCard(title: str(a['student_name'], 'Voluntar'), status: (requestStatusLabels[a['status']] ?? '', toneOf(str(a['status']))), reason: str(a['reason']),
              lines: ['${attestationTypeLabels[a['type']] ?? ''} · ${a['purpose']}${truthy(a['include_hours']) ? ' · cu ore' : ''}', fmtDay(a['created_at'])],
              actions: [
                if (a['status'] == 'requested' && access.has('documents_issue')) ...[
                  // The key is the request's own: a second tap cannot issue it twice.
                  RegAction('Previzualizează', () => openPrivateFile(context, regPath(access.orgId, 'attestations/${a['id']}/preview'), 'previzualizare-adeverinta-${a['id']}'), icon: 'eye'),
                  RegAction('Emite', () async { await regApi.post<dynamic>(regPath(access.orgId, 'attestations/${a['id']}/issue'), {'idempotency_key': 'attestation-${a['id']}'}); toast('Adeverința a fost emisă.', success: true); await reload(); }, kind: PaBtnKind.em),
                  RegAction('Respinge', () async { final r = await askReason(context, 'Respinge cererea'); if (r != null) { await regApi.post<dynamic>(regPath(access.orgId, 'attestations/${a['id']}/reject'), {'reason': r}); await reload(); } }, kind: PaBtnKind.red),
                ],
                if (a['document_id'] != null) RegAction('Deschide', () => openPrivateFile(context, '/api/registry/documents/${a['document_id']}/file', 'adeverinta-${a['id']}'), icon: 'eye'),
              ]),
        ]),
      );
}

// ── Letterhead and templates ────────────────────────────────────────────────

class OrgLetterhead extends StatelessWidget {
  const OrgLetterhead({super.key, required this.access});
  final RegAccess access;
  String get _path => regPath(access.orgId, 'letterhead');
  Future<bool> _upload(BuildContext context) async {
    final f = await pickDocument();
    if (f == null || !context.mounted) return false;
    return regForm(context, title: 'Încarcă antetul', submit: 'Încarcă', note: f.name, fields: const [RegField('name', 'Numele antetului', required: true), RegField('make_default', 'Antet implicit al organizației', type: RegType.toggle, initial: true), RegField('all_pages', 'Aplică pe toate paginile', type: RegType.toggle)],
        onSubmit: (v) async => uploadTo(_path, f, {'name': str(v['name']), 'make_default': v['make_default'] == true ? 'true' : 'false', 'all_pages': v['all_pages'] == true ? 'true' : 'false'}));
  }

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(asMap(await regApi.get(_path))['letterhead']),
        builder: (context, l, reload) => RegCard(
          title: 'Antetul organizației', lines: ['PNG, JPG sau PDF de o pagină. Proporțiile se păstrează.', if (l.isEmpty) 'Niciun antet încărcat.' else truthy(l['all_pages']) ? 'Pe toate paginile.' : 'Pe prima pagină.'],
          actions: [
            RegAction(l.isEmpty ? 'Încarcă antetul' : 'Înlocuiește', () async { if (await _upload(context)) { toast('Antetul a fost salvat.', success: true); await reload(); } }, kind: PaBtnKind.blue, icon: 'plus'),
            if (l.isNotEmpty) ...[
              RegAction('Antetul actual', () => openPrivateFile(context, '$_path/file', 'antet'), icon: 'eye'),
              RegAction('Elimină antetul', () async { if (await confirmSheet(context, title: 'Elimini antetul?', message: 'Documentele deja emise rămân neschimbate.', confirm: 'Elimină', danger: true)) { await regApi.delete<dynamic>(_path); await reload(); } }, kind: PaBtnKind.red),
            ],
          ],
        ),
      );
}

/// The scanned signature with the stamp: the organization account sets it; documents issued by those who may sign carry it.
class OrgSignature extends StatelessWidget {
  const OrgSignature({super.key, required this.access});
  final RegAccess access;
  String get _path => regPath(access.orgId, 'signature');

  @override
  Widget build(BuildContext context) => RegLoad<Map<String, dynamic>>(
        load: () async => asMap(await regApi.get(_path)),
        builder: (context, data, reload) {
          final s = asMap(data['signature']);
          return RegCard(
            title: 'Semnătura și ștampila organizației',
            lines: [
              'O imagine PNG (de preferat cu fundal transparent) sau JPG cu semnătura reprezentantului legal și ștampila. Se aplică automat pe documentele emise de cei care pot semna în numele organizației.',
              if (s.isEmpty) 'Nu există o semnătură încărcată: documentele se semnează olograf sau cu ROeID și se încarcă înapoi.' else 'Semnătura actuală · ${fmtDay(s['updated_at'])}',
              if (!truthy(data['can_apply'])) 'Documentele emise de tine nu primesc semnătura organizației: doar cei cu permisiunea de a semna o aplică.',
            ],
            actions: [
              if (access.isOrg) RegAction(s.isEmpty ? 'Încarcă semnătura' : 'Înlocuiește semnătura', () async {
                final f = await pickImageFile();
                if (f == null) return;
                await uploadTo(_path, f);
                toast('Semnătura a fost salvată.', success: true);
                await reload();
              }, kind: PaBtnKind.blue, icon: 'plus'),
              if (s.isNotEmpty) RegAction('Semnătura actuală', () => openPrivateFile(context, '$_path/file', 'semnatura'), icon: 'eye'),
              if (access.isOrg && s.isNotEmpty) RegAction('Elimină semnătura', () async { if (await confirmSheet(context, title: 'Elimini semnătura?', message: 'Documentele deja emise rămân neschimbate.', confirm: 'Elimină', danger: true)) { await regApi.delete<dynamic>(_path); await reload(); } }, kind: PaBtnKind.red),
            ],
          );
        },
      );
}

class OrgTemplates extends StatelessWidget {
  const OrgTemplates({super.key, required this.access});
  final RegAccess access;
  String _path(Object id, [String p = '']) => regPath(access.orgId, 'templates/$id$p');

  Future<bool> _new(BuildContext context, List<Map<String, dynamic>> standards) async {
    var source = '';
    if (!await regForm(context, title: 'Model nou', submit: 'Continuă', fields: const [
      RegField('source', 'Punct de pornire', type: RegType.select, required: true, options: [('standard', 'Model standard'), ('pdf', 'PDF propriu')], initial: 'pdf'),
    ], onSubmit: (v) async => source = v['source'])) { return false; }
    final file = source == 'pdf' ? await pickFilePdf() : null;
    if (!context.mounted || source == 'pdf' && file == null) return false;
    return regForm(context, title: 'Model nou', note: file?.name, fields: [
      const RegField('name', 'Numele modelului', required: true),
      if (source == 'standard') RegField('standard_code', 'Model standard', type: RegType.select, required: true, options: [for (final s in standards) (str(s['code']), str(s['name']))])
      else ...[
        RegField('kind', 'Tipul documentului', type: RegType.select, required: true, options: optionsOf(documentKindLabels)),
        const RegField('has_letterhead', 'PDF-ul are deja antet', type: RegType.toggle, initial: true),
      ],
    ], onSubmit: (v) async {
      final kind = v['kind'] ?? standards.where((s) => s['code'] == v['standard_code']).firstOrNull?['kind'];
      final fields = {'kind': kind, 'name': v['name'], 'has_letterhead': v['has_letterhead'] == true ? 'true' : 'false', if (v['standard_code'] != null) 'standard_code': v['standard_code']};
      if (file != null) { await uploadTo(regPath(access.orgId, 'templates'), file, fields); } else { await regApi.post<dynamic>(regPath(access.orgId, 'templates'), {...fields, 'has_letterhead': false}); }
    });
  }

  @override
  Widget build(BuildContext context) => RegCol([
        OrgLetterhead(access: access),
        OrgSignature(access: access),
        RegLoad<Map<String, dynamic>>(
          load: () async => asMap(await regApi.get(regPath(access.orgId, 'templates'))),
          builder: (context, data, reload) {
            final rows = asList(data['templates']);
            return RegCol([
              RegAction('Model nou', () async { if (await _new(context, asList(data['standards']))) await reload(); }, kind: PaBtnKind.blue, icon: 'plus'),
              if (rows.isEmpty) const PaEmpty(icon: 'doc', title: 'Niciun model', text: 'Pornește de la un model standard sau încarcă tipizatul organizației ca PDF.'),
              for (final t in rows) RegCard(
                title: str(t['name']), status: (templateStatusLabels[t['status']] ?? '', toneOf(str(t['status']))),
                lines: ['${documentKindLabels[t['kind']] ?? ''} · versiunea ${t['version']}${truthy(t['is_default']) ? ' · Implicit' : ''}', '${(t['fields'] as List?)?.length ?? 0} câmpuri${truthy(t['has_letterhead']) ? ' · antet inclus' : ''}'],
                actions: [
                  if (asList(t['pages']).isNotEmpty) RegAction(t['status'] == 'draft' ? 'Editează câmpurile' : 'Vezi câmpurile', () async {
                    await Navigator.of(context, rootNavigator: true).push<void>(MaterialPageRoute(builder: (_) => OverlayEditor(access: access, templateId: toInt(t['id']))));
                    await reload();
                  }, icon: 'edit'),
                  RegAction('Previzualizare PDF', () async { final b = await regApi.postBytes(_path(t['id'], '/preview')); if (context.mounted) await openBytes(context, b, 'previzualizare'); }, icon: 'eye'),
                  if (t['status'] == 'draft') ...[
                    RegAction('Detalii', () async {
                      final variants = asList(asMap(await regApi.get(regPath(access.orgId, 'letterhead')))['versions']);
                      if (!context.mounted) return;
                      if (await regForm(context, title: 'Model', fields: [
                        RegField('name', 'Numele modelului', required: true, initial: t['name']),
                        RegField('has_letterhead', 'PDF-ul are deja antet', type: RegType.toggle, initial: t['has_letterhead']),
                        RegField('letterhead_id', 'Antet pentru acest model', type: RegType.select,
                          initial: t['letterhead_id']?.toString() ?? 'default', visible: (v) => v['has_letterhead'] != true,
                          options: [('default', 'Antetul implicit la publicare'), for (final h in variants) ('${h['id']}', str(h['name']).isEmpty ? 'Antet #${h['id']}' : str(h['name']))]),
                      ], onSubmit: (v) async => regApi.patch<dynamic>(_path(t['id']), {
                        ...v, 'letterhead_id': v['has_letterhead'] == true ? null : int.tryParse(str(v['letterhead_id'])),
                      }))) { await reload(); }
                    }),
                    RegAction('Publică', () async {
                      if (await regForm(context, title: 'Publică modelul', submit: 'Publică', note: 'O versiune publicată nu se mai modifică.', fields: const [RegField('is_default', 'Folosește implicit', type: RegType.toggle, initial: true)],
                          onSubmit: (v) async => regApi.post<dynamic>(_path(t['id'], '/publish'), v))) { await reload(); }
                    }, kind: PaBtnKind.em),
                    RegAction('Șterge', () async { if (await confirmSheet(context, title: 'Ștergi ciorna?', confirm: 'Șterge', danger: true)) { await regApi.delete<dynamic>(_path(t['id'])); await reload(); } }, kind: PaBtnKind.red),
                  ] else RegAction('Versiune nouă', () async { await regApi.post<dynamic>(_path(t['id'], '/new-version')); await reload(); }),
                ],
              ),
            ]);
          },
        ),
      ]);
}

// ── Public check ────────────────────────────────────────────────────────────

/// What anyone holding the QR sees: whether the document is genuine, with the fewest facts.
class VerifyDocumentScreen extends StatelessWidget {
  const VerifyDocumentScreen({super.key, required this.uuid});
  final String uuid;
  @override
  Widget build(BuildContext context) => SafeArea(child: ListView(padding: const EdgeInsets.all(16), children: [
        Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: RegCol([
          Row(children: [PaIconButton('back', label: 'Înapoi', onTap: () => context.canPop() ? context.pop() : context.go('/')), const SizedBox(width: 12), Expanded(child: Text('Verificare document', style: PaType.stitle))]),
          RegLoad<Map<String, dynamic>>(
            load: () async {
              try { return asMap(await regApi.get('/api/public/registry-documents/${Uri.encodeComponent(uuid)}')); } on ApiError catch (e) {
                if (e.status == 404 || e.status == 400) return const {};
                rethrow;
              }
            },
            builder: (context, d, _) {
              final status = str(d['status']);
              final (title, text, tone) = d.isEmpty ? ('Document negăsit', 'Nu există un document cu acest cod.', PaNoteTone.red)
                  : switch (status) {
                      'ready' => ('Document valid', 'Documentul a fost emis prin CVISOR de organizația de mai jos.', PaNoteTone.em),
                      'superseded' => ('Document înlocuit', 'A fost emisă o variantă mai nouă a acestui document.', PaNoteTone.amber),
                      'revoked' => ('Document revocat', 'Organizația a revocat acest document.', PaNoteTone.red),
                      _ => ('Document în curs de generare', 'Documentul se generează încă.', PaNoteTone.blue),
                    };
              Widget row(String label, Object? v) => str(v).isEmpty ? const SizedBox.shrink() : PaRow(title: str(v), sub: label, titleMaxLines: 3);
              return RegCol([
                PaNote(null, tone: tone, child: RegCol(gap: 4, [Text(title, style: PaType.h3), Text(text)])),
                if (d.isNotEmpty) PaList(children: [
                  row('Document', documentKindLabels[d['kind']] ?? d['kind']), row('Număr', d['number']), row('Data emiterii', fmtDay(d['issued_on'])), row('Persoana', d['person_name']), row('Organizația', d['org_name']),
                  if (d['period_start'] != null) row('Perioada', '${fmtDay(d['period_start'])} – ${fmtDay(d['period_end'])}'),
                  if (d['total_minutes'] != null) row('Ore confirmate', fmtMinutes(d['total_minutes'])),
                ]),
                if (str(d['replaced_by_uuid']).isNotEmpty) PaButton('Vezi documentul nou', onTap: () => context.push(verifyPath(d['replaced_by_uuid']))),
              ]);
            },
          ),
          if (Env.siteBase.isNotEmpty) PaButton('Deschide pe site', kind: PaBtnKind.soft, onTap: () => openExternal('${Env.siteBase}${verifyPath(uuid)}')),
        ]))),
      ]));
}
