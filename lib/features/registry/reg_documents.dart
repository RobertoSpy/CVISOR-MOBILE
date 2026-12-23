import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/api/api.dart';
import '../../core/files.dart';
import '../../core/theme/tokens.dart';
import '../../core/theme/type.dart';
import '../../core/ui/custom_select.dart';
import '../../core/ui/motion.dart';
import '../../core/ui/overlays.dart';
import '../../core/ui/pa_icon.dart';
import '../../core/ui/widgets.dart';
import 'reg_kit.dart';
import 'reg_nav.dart';
import 'reg_report.dart';
import 'reg_text_sheet.dart';
import 'sheet/document_sheet.dart';
import 'sheet/sheet_editors.dart' show ActivityReport, openCertificateSheet;
import 'signature_pad.dart';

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
    final awaitingSignature = status == 'awaiting_signature';
    final canSign = status == 'ready' || awaitingSignature;
    final hasFile = canSign || status == 'superseded' || status == 'revoked';
    final canRead = hasFile && (a != null || d['manual_signature'] != true || d['signed_at'] != null);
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
        else if (a != null && canSign) 'Dacă semnezi olograf sau cu ROeID: deschide PDF-ul, semnează-l și încarcă-l înapoi.'],
      actions: [
        // A replaced or revoked copy stays readable in the form it was issued.
        if (canRead) ...[
          RegAction('Deschide', () => openPrivateFile(context, file, name), icon: 'eye'),
          RegAction('Distribuie', () => sharePrivateFile(file, name), icon: 'share'),
        ],
        if (str(d['verify_uuid']).isNotEmpty && status != 'pending' && status != 'failed') RegAction('Pagina de verificare', () async => context.push(verifyPath(d['verify_uuid'])), icon: 'shield'),
        if (a != null && a.has('documents_issue')) ...[
          if (status == 'failed' || status == 'pending') RegAction('Reia generarea', () => post('retry')),
          if (canSign) RegAction(d['signed_at'] != null ? 'Înlocuiește exemplarul semnat' : 'Încarcă exemplarul semnat', () async {
            if (await pickAndUpload(regPath(a.orgId, 'documents/${d['id']}/signed-copy'), done: 'Exemplarul semnat a fost încărcat.')) await onChanged();
          }, icon: 'plus'),
          // DocumentsPanels.tsx:30: a certificate issued (or failed) is corrected by issuing a replacement for it.
          if (d['kind'] == 'certificate' && d['contract_id'] != null && (canSign || status == 'failed')) RegAction('Rectifică certificatul și raportul', () async {
            if (await openCertificateSheet(context, a, {'id': d['contract_id']}, replaces: toInt(d['id']))) await onChanged();
          }),
          if (canSign) RegAction('Revocă', () async { final r = await askReason(context, 'Revocă documentul', danger: true, max: 500); if (r != null) await post('revoke', {'reason': r}); }, kind: PaBtnKind.red),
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
  const OrgDocuments({super.key, required this.access, this.onOpen, this.openNewReport = false});
  final RegAccess access;
  /// Opens a document in its volunteer's file.
  final void Function(int personId, int documentId)? onOpen;
  /// `?new=org-report`: opens the organization activity report composer right away.
  final bool openNewReport;
  @override
  State<OrgDocuments> createState() => _OrgDocumentsState();
}

class _OrgDocumentsState extends State<OrgDocuments> {
  String _kind = '';
  int _refresh = 0;

  @override
  void initState() {
    super.initState();
    if (widget.openNewReport && widget.access.has('documents_issue')) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openReport());
    }
  }

  Future<void> _openReport() async {
    if (!mounted) return;
    if (await openOrgReportSheet(context, widget.access) && mounted) {
      setState(() => _refresh++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canIssue = widget.access.has('documents_issue');
    return RegCol(gap: 14, [
      RegHead('Documente emise', actions: [
        if (canIssue) RegAction('Raport de activitate', _openReport, kind: PaBtnKind.blue, icon: 'plus', iconSize: 16),
      ]),
      Text('Tot ce s-a emis, pentru control și export. Un document nou îl emiți din dosarul voluntarului (Documente → Document nou); un rând de aici te duce acolo.', style: PaType.hint.copyWith(height: 1.4)),
      RegFilter('Tipul documentului', field: true, controlWidth: 200, value: _kind, options: [('', 'Toate'), ...optionsOf(documentKindLabels)], onChanged: (v) => setState(() => _kind = v)),
      RegLoad<List<Map<String, dynamic>>>(
        key: ValueKey('docs-$_refresh'),
        reloadKey: _kind,
        load: () async => asList(asMap(await regApi.get(regPath(widget.access.orgId, 'documents'), {'kind': _kind.isEmpty ? null : _kind}))['documents']),
        builder: (context, rows, reload) => rows.isEmpty ? PaCard(pad: true, child: Text('Nimic aici încă.', style: PaType.sub)) : PaCard(child: AnimatedReorderList<Map<String, dynamic>>(
          items: rows,
          keyOf: (d) => toInt(d['id']),
          separator: const Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Divider(height: 1, thickness: 1, color: Pa.line)),
          itemBuilder: (_, d) => RegRow(
            number: '${d['number'] ?? '—'}', numberSub: fmtDay(d['issued_on']), title: documentKindLabels[d['kind']] ?? str(d['kind']),
            sub: d['total_minutes'] == null ? '' : fmtMinutes(d['total_minutes']),
            period: str(d['person_name'], d['kind'] == 'org_report' ? 'Toată organizația' : ''),
            states: [PaStatus(documentStatusLabels[d['status']] ?? str(d['status']), tone: toneOf(str(d['status'])))],
            onTap: () {
              if (d['kind'] != 'org_report' && widget.onOpen != null && d['person_id'] != null) {
                widget.onOpen!(toInt(d['person_id']), toInt(d['id']));
              } else {
                showPaSheet<void>(context, title: documentKindLabels[d['kind']] ?? 'Document', builder: (_) => DocumentCard(document: d, access: widget.access, onChanged: reload));
              }
            },
          ),
        )),
      ),
    ]);
  }
}

// ── Attestations ────────────────────────────────────────────────────────────

/// A volunteer asks one of their organizations for an attestation. True when sent.
Future<bool> requestAttestation(BuildContext context, List<Map<String, dynamic>> organizations) async {
  final sent = await regForm(context, title: 'Cere o adeverință', done: null, submit: 'Trimite', fields: [
    RegField('org_id', 'Organizația', type: RegType.select, required: true, options: [for (final o in organizations) ('${o['org_id']}', str(o['org_name']))], initial: organizations.firstOrNull?['org_id']),
    const RegField('type', 'Tipul', type: RegType.select, required: true, options: [('member', 'De membru'), ('volunteer', 'De voluntar')], initial: 'volunteer'),
    ...attestationPurposeFields,
    const RegField('include_hours', 'Include orele confirmate', type: RegType.toggle),
  ], onSubmit: (v) async => regApi.post<dynamic>('/api/registry/me/attestations', {...withPurpose(v), 'org_id': toInt(v['org_id'])}));
  if (sent) toast('Cererea a fost trimisă.', success: true);
  return sent;
}

// ── Letterhead and templates ────────────────────────────────────────────────

class OrgLetterhead extends StatefulWidget {
  const OrgLetterhead({super.key, required this.access});
  final RegAccess access;
  @override
  State<OrgLetterhead> createState() => _OrgLetterheadState();
}

class _OrgLetterheadState extends State<OrgLetterhead> {
  bool _allPages = false, _makeDefault = true;
  final _name = TextEditingController();
  String get _path => regPath(widget.access.orgId, 'letterhead');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<bool> _upload() async {
    final f = await pickFile(extensions: const ['pdf', 'png', 'jpg', 'jpeg', 'docx']);
    if (f == null) return false;
    final typed = _name.text.trim(), name = typed.isEmpty ? f.name : typed;
    await uploadTo(_path, f, {'name': name.length > 120 ? name.substring(0, 120) : name, 'make_default': '$_makeDefault', 'all_pages': '$_allPages'});
    _name.clear();
    return true;
  }

  @override
  Widget build(BuildContext context) => RegCol(gap: 14, [
        const RegHead('Antetul organizației'),
        RegLoad<Map<String, dynamic>>(
          load: () async => asMap(asMap(await regApi.get(_path))['letterhead']),
          builder: (context, l, reload) => PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 14, [
            Text('Hârtia cu antet a organizației: o pagină A4 goală, cu antetul sus și, dacă aveți, logo-urile partenerilor sau datele de contact jos. Cel mai bine o încărcați ca PDF de o pagină; merge și o imagine PNG/JPG de mărimea paginii sau documentul Word (.docx) al organizației. Se pune în spatele textului, exact ca pe hârtie. O imagine mică (doar logo-ul) se pune în banda de sus.', style: PaType.sub.copyWith(height: 1.4)),
            if (l.isEmpty) Text('Nu există un antet implicit.', style: PaType.sub.copyWith(height: 1.4)) else ...[
              Text('Antetul actual${truthy(l['all_pages']) ? ' · Aplică pe toate paginile' : ''}', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
              if (str(l['mime_type']).startsWith('image/')) Align(alignment: Alignment.centerLeft, child: _PrivateImage(key: ValueKey('letterhead-${l['id']}'), path: '$_path/file', maxWidth: 240, maxHeight: 340))
              else Align(alignment: Alignment.centerLeft, child: RegAction('Descarcă', () => openPrivateFile(context, '$_path/file', 'antet'))),
            ],
            RegCheck('Aplică pe toate paginile (altfel doar pe prima)', value: l.isNotEmpty ? truthy(l['all_pages']) : _allPages, minHeight: 44, onChanged: (v) async {
              if (l.isEmpty) {
                setState(() => _allPages = v);
                return;
              }
              try {
                await regApi.patch<dynamic>(_path, {'all_pages': v});
                toast('Salvat.', success: true);
                await reload();
              } catch (e) {
                toast(regError(e), error: true);
              }
            }),
            PaTextField(label: 'Denumirea antetului', controller: _name, maxLength: 120),
            RegCheck('Folosește ca antet implicit al organizației', value: _makeDefault, onChanged: (v) => setState(() => _makeDefault = v)),
            RegActions([
              RegAction('Încarcă antetul', () async { if (await _upload()) { toast('Antetul a fost salvat.', success: true); await reload(); } }),
              if (l.isNotEmpty) RegAction('Elimină antetul', () async { if (await confirmSheet(context, title: 'Elimini antetul?', message: 'Documentele deja emise rămân neschimbate.', confirm: 'Elimină', danger: true)) { await regApi.delete<dynamic>(_path); await reload(); } }, kind: PaBtnKind.red),
            ]),
          ])),
        ),
      ]);
}

/// A file only the session may read, shown as the picture it is.
class _PrivateImage extends StatefulWidget {
  const _PrivateImage({super.key, required this.path, required this.maxWidth, required this.maxHeight});
  final String path;
  final double maxWidth, maxHeight;
  @override
  State<_PrivateImage> createState() => _PrivateImageState();
}

class _PrivateImageState extends State<_PrivateImage> {
  late final Future<Uint8List> _bytes = regApi.bytes(widget.path).then(Uint8List.fromList);
  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: _bytes,
        builder: (context, s) => s.hasData
            ? ConstrainedBox(
                constraints: BoxConstraints(maxWidth: widget.maxWidth, maxHeight: widget.maxHeight),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.memory(s.data!, fit: BoxFit.contain, errorBuilder: (_, _, _) => Text('Imaginea nu a putut fi afișată.', style: PaType.sub))))
            : s.hasError ? Text('Imaginea nu a putut fi citită.', style: PaType.sub) : const SizedBox(height: 48),
      );
}

/// The scanned signature with the stamp: the organization account sets it; documents issued by those who may sign carry it.
class OrgSignature extends StatelessWidget {
  const OrgSignature({super.key, required this.access});
  final RegAccess access;
  String get _path => regPath(access.orgId, 'signature');

  @override
  Widget build(BuildContext context) => RegCol(gap: 14, [
        const RegHead('Semnătura și ștampila organizației'),
        RegLoad<Map<String, dynamic>>(
          load: () async => asMap(await regApi.get(_path)),
          builder: (context, data, reload) {
            final s = asMap(data['signature']);
            return PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 14, [
              Text('O imagine PNG (de preferat cu fundal transparent) sau JPG cu semnătura reprezentantului legal și ștampila. Se aplică automat pe adeverințe, certificate, contracte și acte adiționale emise de cei care pot semna în numele organizației.', style: PaType.sub.copyWith(height: 1.4)),
              if (s.isEmpty) Text('Nu există o semnătură încărcată: documentele se semnează olograf sau cu ROeID și se încarcă înapoi.', style: PaType.sub.copyWith(height: 1.4)) else ...[
                Text('Semnătura actuală · ${fmtDay(s['updated_at'])}', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink, height: 1.5)),
                Align(alignment: Alignment.centerLeft, child: _PrivateImage(key: ValueKey('signature-${s['updated_at']}'), path: '$_path/file', maxWidth: 260, maxHeight: 120)),
              ],
              if (!truthy(data['can_apply'])) const PaNote('Documentele emise de tine nu primesc semnătura organizației: doar cei cu permisiunea de a semna o aplică.', tone: PaNoteTone.amber),
              if (access.isOrg) RegActions([
                RegAction(s.isEmpty ? 'Încarcă semnătura' : 'Înlocuiește semnătura', () async {
                  final f = await pickImageFile();
                  if (f == null) return;
                  await uploadTo(_path, f);
                  toast('Semnătura a fost salvată.', success: true);
                  await reload();
                }),
                if (s.isNotEmpty) RegAction('Elimină semnătura', () async { if (await confirmSheet(context, title: 'Elimini semnătura?', message: 'Documentele deja emise rămân neschimbate.', confirm: 'Elimină', danger: true)) { await regApi.delete<dynamic>(_path); await reload(); } }, kind: PaBtnKind.red),
              ]),
            ]));
          },
        ),
      ]);
}

/// SignatoriesPanel (DocumentsPanels.tsx): signatures drawn once on the organization's device by
/// legal_rep, secretary, and coordinator; applied automatically on issued documents under their name.
class OrgSignatories extends StatelessWidget {
  const OrgSignatories({super.key, required this.access});
  final RegAccess access;
  String _path([String suffix = '']) => regPath(access.orgId, suffix.isEmpty ? 'signatories' : 'signatories/$suffix');

  static const _roleLabels = {
    'legal_rep': 'Reprezentantul legal (Președinte)',
    'secretary': 'Secretar General',
    'coordinator': 'Coordonatorul voluntarilor',
  };
  static const _noNameLabels = {
    'legal_rep': 'Completează reprezentantul legal în Date',
    'secretary': 'Nimeni nu are rolul Secretar General în echipă',
    'coordinator': 'Completează coordonatorul voluntarilor în Date',
  };

  Future<bool> _draw(BuildContext context, Map<String, dynamic> p) async {
    final pad = SignaturePadController();
    final name = str(p['name']);
    final role = str(p['role']);
    return await showPaSheet<bool>(
          context,
          title: 'Semnătura: $name',
          builder: (ctx) => _DrawSignatorySheet(
            pad: pad,
            label: _roleLabels[role] ?? role,
            hint: '$name semnează aici, cu degetul sau cu stylusul, exact ca pe hârtie.',
            onSave: (png) async {
              await regApi.put<dynamic>(_path(role), {'signature_png': png});
              toast('Semnătura a fost salvată.', success: true);
              if (ctx.mounted) Navigator.of(ctx).pop(true);
            },
          ),
        ) ==
        true;
  }

  @override
  Widget build(BuildContext context) => RegCol(gap: 14, [
        const RegHead('Semnăturile din documente'),
        RegLoad<Map<String, dynamic>>(
          load: () async => asMap(await regApi.get(_path())),
          builder: (context, data, reload) {
            final canDraw = truthy(data['can_draw']);
            final signatories = asList(data['signatories']);
            return PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 14, [
              Text(
                'Fiecare persoană care semnează își desenează semnătura o singură dată, aici, pe telefonul sau laptopul organizației. Semnătura se pune apoi singură pe contracte, fișe, certificate și rapoarte, doar sub numele ei.',
                style: PaType.sub.copyWith(height: 1.4),
              ),
              for (final p in signatories) () {
                final role = str(p['role']);
                final name = str(p['name']);
                final drawn = p['drawn'] is Map ? asMap(p['drawn']) : null;
                final applies = truthy(p['applies']);
                return RegCol(gap: 6, [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_roleLabels[role] ?? role, style: PaType.text(13, weight: FontWeight.w600, color: Pa.muted)),
                      Text(name.isNotEmpty ? name : (_noNameLabels[role] ?? '—'), style: PaType.title.copyWith(color: Pa.ink)),
                    ])),
                    if (drawn != null && applies) ...[
                      const SizedBox(width: 8),
                      const PaTag('Se pune pe documente', kind: PaTagKind.ok),
                    ],
                  ]),
                  if (drawn != null) ...[
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _PrivateImage(
                        key: ValueKey('signatory-$role-${drawn['drawn_at']}'),
                        path: _path('$role/file'),
                        maxWidth: 220,
                        maxHeight: 80,
                      ),
                    ),
                    Text('Desenată pe ${fmtDay(drawn['drawn_at'])}', style: PaType.hint),
                    if (!applies)
                      PaNote(
                        'Desenată pentru ${str(drawn['signer_name'])}. Numele din Date s-a schimbat, așa că nu se mai pune pe documente: persoana nouă își desenează semnătura.',
                        tone: PaNoteTone.amber,
                      ),
                  ],
                  if (canDraw)
                    RegActions([
                      RegAction(
                        drawn != null ? 'Desenează din nou' : 'Desenează semnătura',
                        name.isEmpty ? null : () async { if (await _draw(context, p)) await reload(); },
                        kind: PaBtnKind.blue,
                      ),
                      if (drawn != null)
                        RegAction('Șterge semnătura', () async {
                          if (await confirmSheet(
                            context,
                            title: 'Șterge semnătura',
                            message: 'Documentele emise de acum înainte nu o vor mai avea. Cele emise deja rămân cum sunt.',
                            confirm: 'Șterge semnătura',
                            danger: true,
                          )) {
                            await regApi.delete<dynamic>(_path(role));
                            await reload();
                          }
                        }, kind: PaBtnKind.red),
                    ]),
                ]);
              }(),
              if (!canDraw) const PaNote('Semnăturile le desenează doar contul organizației.', tone: PaNoteTone.amber),
            ]));
          },
        ),
      ]);
}

class _DrawSignatorySheet extends StatefulWidget {
  const _DrawSignatorySheet({required this.pad, required this.label, required this.hint, required this.onSave});
  final SignaturePadController pad;
  final String label, hint;
  final Future<void> Function(String png) onSave;
  @override
  State<_DrawSignatorySheet> createState() => _DrawSignatorySheetState();
}

class _DrawSignatorySheetState extends State<_DrawSignatorySheet> {
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_busy) return;
    final checked = await widget.pad.validate();
    if (!checked.ok) {
      if (mounted) setState(() => _error = checked.problem != null ? signatureMessages[checked.problem!] : 'Desenează semnătura înainte să salvezi.');
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      await widget.onSave(checked.png!);
    } catch (e) {
      if (mounted) setState(() { _error = regError(e); _busy = false; });
    }
  }

  @override
  Widget build(BuildContext context) => RegCol(gap: 12, [
        Text(widget.hint, style: PaType.sub),
        SignaturePad(controller: widget.pad, label: widget.label),
        if (_error != null) PaNote(_error, tone: PaNoteTone.red),
        PaButton('Salvează semnătura', block: true, busy: _busy, onTap: _busy ? null : _save),
      ]);
}

/// TemplatesPanel (TemplatesPanel.tsx): pick a document, preview PDF, edit custom default blocks
/// (`texts/:key`) and customize the form's articles (`forms/:kind/text`) via TextSheetEditor.
class OrgTemplates extends StatefulWidget {
  const OrgTemplates({super.key, required this.access});
  final RegAccess access;
  @override
  State<OrgTemplates> createState() => _OrgTemplatesState();
}

class _TemplateDocSpec {
  const _TemplateDocSpec({required this.id, required this.label, required this.kind, this.texts = const [], this.formKind, this.formPart});
  final String id, label, kind;
  final List<String> texts;
  final String? formKind;
  final int? formPart;
}

class _OrgTemplatesState extends State<OrgTemplates> {
  static const _docs = [
    _TemplateDocSpec(id: 'contract', label: 'Contract', kind: 'contract', formKind: 'contract'),
    _TemplateDocSpec(id: 'annex1', label: 'Anexa 1 · Fișa de voluntariat', kind: 'volunteer_sheet', texts: ['rights_obligations'], formKind: 'volunteer_sheet', formPart: 0),
    _TemplateDocSpec(id: 'annex2', label: 'Anexa 2 · Fișa de protecție', kind: 'protection_sheet', texts: ['protection'], formKind: 'volunteer_sheet', formPart: 1),
    _TemplateDocSpec(id: 'annex3', label: 'Anexa 3 · GDPR', kind: 'protection_sheet', formKind: 'volunteer_sheet', formPart: 2),
    _TemplateDocSpec(id: 'certificate', label: 'Certificat', kind: 'certificate', formKind: 'certificate'),
    _TemplateDocSpec(id: 'report', label: 'Raport de activitate', kind: 'activity_report', texts: ['skills', 'evaluation']),
    _TemplateDocSpec(id: 'amendment', label: 'Act adițional', kind: 'amendment'),
    _TemplateDocSpec(id: 'attestation', label: 'Adeverință', kind: 'attestation'),
  ];
  static const _textKeyLabels = {
    'rights_obligations': 'Drepturi și obligații (fișa de voluntariat)',
    'protection': 'Protecție și siguranță (fișa de protecție)',
    'skills': 'Aptitudini dobândite (raport și certificat)',
    'evaluation': 'Evaluarea voluntarului (raport)',
  };

  String _docId = 'contract';
  final Map<String, TextEditingController> _textCtrls = {};
  final Map<String, String> _textDirty = {};
  final Map<String, List<Map<String, dynamic>>> _formDrafts = {};
  int _refresh = 0;

  _TemplateDocSpec get _doc => _docs.firstWhere((d) => d.id == _docId, orElse: () => _docs.first);

  @override
  void dispose() {
    for (final c in _textCtrls.values) { c.dispose(); }
    super.dispose();
  }

  TextEditingController _ctrlFor(String key, String fallback) {
    final existing = _textCtrls[key];
    if (existing != null) return existing;
    final ctrl = TextEditingController(text: _textDirty[key] ?? fallback);
    _textCtrls[key] = ctrl;
    return ctrl;
  }

  /// Where each document's sheet comes from (a key of `loadSheets`, the part of the volunteer form).
  static const _sheetOf = <String, (String, int?)>{
    'contract': ('contract', null), 'annex1': ('fisa', 0), 'annex2': ('fisa', 1), 'annex3': ('fisa', 2),
    'certificate': ('certificat', null), 'report': ('raport', null), 'amendment': ('amendment', null),
  };
  /// The sheet's blocks that are the organization's text (React ON_SHEET).
  static const _onSheet = {'contract_rights': 'rights_obligations', 'contract_protection': 'protection'};

  Future<({Map<String, dynamic> templates, Map<String, dynamic> texts, Map<String, dynamic>? form, Map<String, dynamic> legal, Map<String, SheetTemplate> sheets})> _load(_TemplateDocSpec doc) async {
    final sheets = await loadSheets();
    final res = await Future.wait<dynamic>([
      regApi.get(regPath(widget.access.orgId, 'templates')),
      regApi.get(regPath(widget.access.orgId, 'texts')),
      if (doc.formKind != null) regApi.get(regPath(widget.access.orgId, 'forms/${doc.formKind}/text')).catchError((Object _) => null),
    ]);
    final legal = widget.access.isOrg
        ? asMap(await regApi.get('/api/volunteer-contracts/org/legal').catchError((Object _) => null))
        : const <String, dynamic>{};
    return (
      legal: legal,
      sheets: sheets,
      templates: asMap(res[0]),
      texts: asMap(res[1]),
      form: res.length > 2 && res[2] != null ? asMap(res[2]) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    final formKind = doc.formKind;
    return RegLoad<({Map<String, dynamic> templates, Map<String, dynamic> texts, Map<String, dynamic>? form, Map<String, dynamic> legal, Map<String, SheetTemplate> sheets})>(
      key: ValueKey('tpl-${doc.id}-$_refresh'),
      load: () => _load(doc),
      builder: (context, data, reload) {
        final canEdit = truthy(data.texts['can_edit']);
        final ownTexts = {for (final x in asList(data.texts['texts'])) str(x['key']): x};
        final changedTexts = [
          for (final k in doc.texts)
            if (_textDirty.containsKey(k) && _textDirty[k] != str(ownTexts[k]?['body'])) k,
        ];
        final form = data.form;
        final ownForm = form?['own'] is Map ? asMap(form!['own']) : null;
        final ownBlocks = ownForm != null ? asList(asMap(ownForm['body'])['blocks']) : null;
        final standardBlocks = form != null ? asList(asMap(form['standard'])['blocks']) : const <Map<String, dynamic>>[];
        final formFields = form != null ? asList(form['fields']) : const <Map<String, dynamic>>[];
        final blocks = formKind != null ? (_formDrafts[formKind] ?? ownBlocks) : null;
        final hasFormDraft = formKind != null && _formDrafts.containsKey(formKind);
        final sheetRef = _sheetOf[doc.id];
        final sheet = sheetRef == null ? null : sheetRef.$2 == null ? data.sheets[sheetRef.$1] : data.sheets[sheetRef.$1]?.parts[sheetRef.$2!];
        String textOf(String key) => _textDirty[key] ?? str(ownTexts[key]?['body']);
        final legal = data.legal, orgSettings = widget.access.settings;
        final sheetValues = <String, String>{
          'org_name': str(legal['legal_name']), 'org_office': str(legal['registered_office']), 'org_fiscal_code': str(legal['fiscal_code']),
          'legal_rep_name': str(legal['legal_rep_name']), 'legal_rep_title': str(legal['legal_rep_title']),
          'org_signing_label': str(legal['name'] ?? legal['legal_name']),
          'coordinator_name': str(legal['volunteer_coordinator']), 'coordinator_title': str(legal['volunteer_coordinator_title'] ?? 'Coordonator'),
          'org_iban': str(orgSettings['iban']), 'org_bank': str(orgSettings['bank_name']), 'org_email': str(orgSettings['contact_email']),
          'contract_rights': textOf('rights_obligations'), 'contract_protection': textOf('protection'),
        };
        const fromLegal = {'org_name', 'org_office', 'org_fiscal_code', 'legal_rep_name', 'legal_rep_title', 'org_signing_label', 'coordinator_name', 'coordinator_title'};
        const fromSettings = {'org_iban', 'org_bank', 'org_email'};
        SlotDef slotFor(String key) {
          final text = _onSheet[key];
          if (text != null && canEdit) {
            final max = ownTexts[text]?['max'];
            return SlotDef(_textKeyLabels[text] ?? text, edit: 'rich', required: true, maxLength: max == null ? null : toInt(max));
          }
          return SlotDef(key, source: fromLegal.contains(key)
              ? 'Datele legale ale organizației (Date → Organizația)'
              : fromSettings.contains(key) ? 'Setările registrului' : 'Se completează pe fiecare document');
        }

        Future<void> seePdf() async {
          if (formKind != null && blocks != null) {
            final bytes = await regApi.postBytes(regPath(widget.access.orgId, 'forms/$formKind/text/preview'), {'blocks': blocks});
            if (context.mounted) await openBytes(context, bytes, doc.label);
            return;
          }
          final templates = asList(data.templates['templates']);
          final standards = asList(data.templates['standards']);
          final inUse = templates.where((t) => t['kind'] == doc.kind && truthy(t['is_default']) && t['status'] != 'draft').firstOrNull;
          final std = standards.where((s) => s['kind'] == doc.kind).firstOrNull;
          if (inUse != null) {
            final bytes = await regApi.postBytes(regPath(widget.access.orgId, 'templates/${inUse['id']}/preview'));
            if (context.mounted) await openBytes(context, bytes, doc.label);
          } else if (std != null) {
            final bytes = await regApi.bytes(regPath(widget.access.orgId, 'templates/standard/${std['code']}/preview'));
            if (context.mounted) await openBytes(context, bytes, doc.label);
          } else {
            toast('Nimic aici încă.', error: true);
          }
        }

        Future<void> saveTexts() async {
          for (final k in changedTexts) {
            await regApi.put<dynamic>(regPath(widget.access.orgId, 'texts/$k'), {'body': (_textDirty[k] ?? '').trim()});
          }
          for (final k in changedTexts) {
            _textDirty.remove(k);
            _textCtrls.remove(k)?.dispose();
          }
          toast('Salvat. Documentele noi pornesc de la acest text.', success: true);
          if (mounted) setState(() => _refresh++);
        }

        Future<void> resetText(String k) async {
          if (!await confirmSheet(
            context,
            title: 'Revino la textul CVISOR',
            message: 'Documentele noi vor porni de la textul CVISOR. Cele emise nu se schimbă.',
            confirm: 'Revino la textul CVISOR',
          )) {
            return;
          }
          await regApi.delete<dynamic>(regPath(widget.access.orgId, 'texts/$k'));
          _textDirty.remove(k);
          _textCtrls.remove(k)?.dispose();
          if (mounted) setState(() => _refresh++);
        }

        Future<void> saveFormText() async {
          if (formKind == null || !_formDrafts.containsKey(formKind)) return;
          await regApi.put<dynamic>(regPath(widget.access.orgId, 'forms/$formKind/text'), {'blocks': _formDrafts[formKind]});
          _formDrafts.remove(formKind);
          toast('Textul a fost salvat. Documentele noi se emit pe el.', success: true);
          if (mounted) setState(() => _refresh++);
        }

        Future<void> resetFormText() async {
          if (formKind == null) return;
          if (!await confirmSheet(
            context,
            title: 'Revino la textul CVISOR',
            message: 'Documentele noi se vor emite pe textul CVISOR. Cele emise rămân cum au fost semnate, iar versiunile voastre se păstrează.',
            confirm: 'Revino la textul CVISOR',
          )) {
            return;
          }
          await regApi.delete<dynamic>(regPath(widget.access.orgId, 'forms/$formKind/text'));
          _formDrafts.remove(formKind);
          if (mounted) setState(() => _refresh++);
        }

        return RegCol(gap: 14, [
          PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 12, [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('Documentul', style: PaType.text(14, weight: FontWeight.w600, color: Pa.ink)),
              const SizedBox(height: 6),
              CustomSelect(
                value: _docId,
                placeholder: 'Documentul',
                field: true,
                options: [for (final d in _docs) (d.id, d.label)],
                onChanged: (v) => setState(() => _docId = v),
              ),
            ]),
            RegActions([
              RegAction('Vezi PDF-ul', seePdf),
              if (canEdit && changedTexts.isNotEmpty) RegAction('Salvează', saveTexts, kind: PaBtnKind.blue),
              if (canEdit && form != null && blocks == null && formKind != null)
                PaButton(
                  'Modifică textul documentului',
                  icon: 'edit',
                  kind: PaBtnKind.soft,
                  size: PaBtnSize.sm,
                  onTap: () => setState(() => _formDrafts[formKind] = [for (final b in standardBlocks) Map<String, dynamic>.from(b)]),
                ),
              if (hasFormDraft)
                PaButton('Renunță la modificări', kind: PaBtnKind.soft, size: PaBtnSize.sm, onTap: () => setState(() => _formDrafts.remove(formKind))),
              if (canEdit && ownForm != null && !hasFormDraft)
                RegAction('Revino la textul CVISOR', resetFormText),
              if (hasFormDraft)
                RegAction('Salvează textul', saveFormText, kind: PaBtnKind.blue),
            ]),
            if (form != null) ...[
              Text.rich(TextSpan(style: PaType.hint, children: [
                TextSpan(
                  text: ownForm != null
                      ? 'Se emite pe textul vostru · versiunea ${ownForm['version']}${str(ownForm['created_by_name']).isNotEmpty ? ' · modificat de ${ownForm['created_by_name']}, ${fmtDay(ownForm['created_at'])}' : ''}'
                      : 'Se emite pe textul CVISOR, cu articolele formularului standard.',
                ),
                if (hasFormDraft) TextSpan(text: ' · Modificări nesalvate', style: PaType.text(12, weight: FontWeight.w700, color: Pa.b700, height: 1.4)),
              ])),
              if (blocks != null)
                Text(
                  'Textul vostru e al organizației: răspundeți de conținutul lui și de clauzele cerute de lege (Legea 78/2014). CVISOR doar îl pune în pagină, cu antetul vostru, și îl emite.',
                  style: PaType.hint,
                ),
            ] else
              Text(
                doc.texts.isNotEmpty && canEdit
                    ? 'Textele de mai jos pornesc din valorile organizației. Le schimbați o dată și apar în toate documentele noi.'
                    : 'Pe acest document nu aveți texte de scris: se completează singur din datele voastre (Date → Organizația) și pe fiecare document.',
                style: PaType.hint,
              ),
          ])),
          if (doc.texts.isNotEmpty)
            PaCard(pad: true, textColor: Pa.ink, child: RegCol(gap: 14, [
              for (final k in doc.texts) () {
                final x = ownTexts[k];
                final custom = truthy(x?['custom']);
                final ctrl = _ctrlFor(k, str(x?['body']));
                return RegCol(gap: 6, [
                  Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text(_textKeyLabels[k] ?? k, style: PaType.title.copyWith(color: Pa.ink)),
                    PaStatus(custom ? 'Textul vostru' : 'Textul CVISOR', tone: custom ? PaStTone.isNew : PaStTone.off),
                  ]),
                  if (custom && str(x?['updated_by_name']).isNotEmpty && x?['updated_at'] != null)
                    Text('Modificat de ${x!['updated_by_name']}, ${fmtDay(x['updated_at'])}', style: PaType.hint),
                  // A text with its line on the paper is written there, on the sheet below.
                  if (canEdit && !_onSheet.containsValue(k))
                    PaTextField(
                      label: 'Textul vostru',
                      controller: ctrl,
                      maxLines: 5,
                      maxLength: x?['max'] == null ? 5000 : toInt(x!['max']),
                      onChanged: (v) => setState(() => _textDirty[k] = v),
                    ),
                  if (x != null && x['min'] != null && x['max'] != null)
                    Text('Între ${x['min']} și ${x['max']} de caractere.', style: PaType.hint),
                  if (custom && canEdit)
                    Align(alignment: Alignment.centerLeft, child: RegAction('Revino la textul CVISOR', () => resetText(k))),
                ]);
              }(),
            ])),
          if (blocks != null && form != null && formKind != null)
            TextSheetEditor(
              blocks: blocks,
              part: doc.formPart,
              fields: formFields,
              editable: canEdit,
              onChange: (next) => setState(() => _formDrafts[formKind] = next),
            )
          else if (sheet != null)
            DocumentSheet(
              key: ValueKey('tpl-sheet-${doc.id}'),
              template: sheet,
              slots: {for (final key in sheet.slots) key: slotFor(key)},
              values: sheetValues,
              label: doc.label,
              onChanged: canEdit && doc.texts.any(_onSheet.containsValue)
                  ? (key, value) {
                      final text = _onSheet[key];
                      if (text != null) setState(() => _textDirty[text] = value);
                    }
                  : null,
              after: doc.id == 'report'
                  ? ActivityReport(
                      grid: sheet.paper.first.table!, rows: const [], total: 0,
                      skills: textOf('skills').isEmpty ? 'Necompletat: se propune din activități' : textOf('skills'),
                      evaluation: textOf('evaluation'), values: sheetValues)
                  : null,
            )
          else if (doc.id == 'attestation')
            PaCard(pad: true, child: Text('Adeverința se scrie la emitere, după scopul ei. Apăsați „Vezi PDF-ul” ca să vedeți cum arată.', style: PaType.sub)),
        ]);
      },
    );
  }
}

// ── Public check ────────────────────────────────────────────────────────────

/// What anyone holding the QR sees: whether the document is genuine, with the fewest facts.
/// React `BackLink`: a secondary pill with the arrow in a 24px white circle (RiArrowLeftLine, blue-600).
class _BackLink extends StatelessWidget {
  const _BackLink({required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => PaPressable(
        onTap: onTap,
        scale: .97,
        semanticLabel: 'Înapoi',
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999), border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1))]),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 24, height: 24, decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle, border: Border.all(color: const Color(0xFFF1F5F9)),
                    boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 2, offset: Offset(0, 1))]),
                child: const Center(child: PaIcon('arrowLeft', size: 14, color: Pa.b600, strokeWidth: 2))),
            const SizedBox(width: 8),
            Text('Înapoi', style: PaType.text(14, weight: FontWeight.w600, color: const Color(0xFF0F172A), height: 20 / 14)),
          ]),
        ),
      );
}

class VerifyDocumentScreen extends StatelessWidget {
  const VerifyDocumentScreen({super.key, required this.uuid});
  final String uuid;
  // document/[uuid]/page.tsx: on slate-50, centred, at most 448px wide: back, the card in the state's colour, the details.
  @override
  Widget build(BuildContext context) => Material(color: const Color(0xFFF8FAFC), child: SafeArea(child: LayoutBuilder(builder: (context, box) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
        child: ConstrainedBox(constraints: BoxConstraints(minHeight: box.maxHeight - 128), child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 448),
          child: RegLoad<Map<String, dynamic>>(
            load: () async {
              try { return asMap(await regApi.get('/api/public/registry-documents/${Uri.encodeComponent(uuid)}')); } on ApiError catch (e) {
                if (e.status == 404 || e.status == 400) return const {};
                rethrow;
              }
            },
            builder: (context, d, _) {
              final status = str(d['status']);
              final (title, text, tone) = d.isEmpty ? ('Document negăsit', 'Nu există un document cu acest cod.', const Color(0xFF1E293B))
                  : switch (status) {
                      'revoked' => ('Document revocat', 'Organizația a revocat acest document.', const Color(0xFFB91C1C)),
                      'superseded' => ('Document înlocuit', 'A fost emisă o variantă mai nouă a acestui document.', const Color(0xFFB45309)),
                      'awaiting_signature' => ('Așteaptă semnătura', 'Documentul se generează încă.', const Color(0xFFB45309)),
                      'ready' => ('Document valid', 'Documentul a fost emis prin CVISOR de organizația de mai jos.', const Color(0xFF047857)),
                      _ => ('Document în curs de generare', 'Documentul se generează încă.', const Color(0xFF334155)),
                    };
              final rows = d.isEmpty ? const <(String, String)>[] : <(String, String)>[
                ('Document', documentKindLabels[d['kind']] ?? str(d['kind'])),
                if (d['number'] != null) ('Număr', '${d['number']}'),
                ('Data emiterii', fmtDay(d['issued_on'])),
                ('Organizația', str(d['org_name'])),
                if (str(d['person_name']).isNotEmpty) ('Persoana', str(d['person_name'])),
                if (d['period_start'] != null && d['period_end'] != null) ('Perioada', '${fmtDay(d['period_start'])} – ${fmtDay(d['period_end'])}'),
                if (toInt(d['total_minutes']) > 0) ('Ore confirmate', fmtMinutes(d['total_minutes'])),
              ];
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                // BackLink preferHistory: back where the check was opened from; from a scanned QR, to the site.
                Align(alignment: Alignment.centerLeft, child: _BackLink(onTap: () => context.canPop() ? context.pop() : context.go('/'))),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(color: tone, borderRadius: BorderRadius.circular(24), boxShadow: const [
                    BoxShadow(color: Color(0x1A000000), blurRadius: 25, spreadRadius: -5, offset: Offset(0, 20)),
                    BoxShadow(color: Color(0x1A000000), blurRadius: 10, spreadRadius: -6, offset: Offset(0, 8)),
                  ]),
                  child: Column(children: [
                    // `ui-heading`: text-3xl, font-black, leading-tight.
                    Text(title, textAlign: TextAlign.center, style: PaType.text(30, weight: FontWeight.w900, height: 1.25, color: Colors.white, tracking: -.75)),
                    const SizedBox(height: 8),
                    Text(text, textAlign: TextAlign.center, style: PaType.text(14, color: Colors.white, height: 20 / 14)),
                  ]),
                ),
                if (rows.isNotEmpty) ...[
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24), border: Border.all(color: const Color(0xFFE2E8F0)),
                        boxShadow: const [BoxShadow(color: Color(0x0A0F172A), blurRadius: 2, offset: Offset(0, 1)), BoxShadow(color: Color(0x470F172A), blurRadius: 24, spreadRadius: -20, offset: Offset(0, 8))]),
                    child: Column(children: [
                      for (final (i, (label, value)) in rows.indexed) ...[
                        if (i > 0) const SizedBox(height: 12),
                        Row(children: [
                          Text(label.toUpperCase(), style: PaType.text(12, weight: FontWeight.w600, color: const Color(0xFF475569), height: 16 / 12, tracking: .025)),
                          const SizedBox(width: 16),
                          Expanded(child: Text(value, textAlign: TextAlign.right, style: PaType.text(14, weight: FontWeight.w700, color: const Color(0xFF0F172A), height: 20 / 14))),
                        ]),
                      ],
                    ]),
                  ),
                ],
                if (str(d['replaced_by_uuid']).isNotEmpty) ...[
                  const SizedBox(height: 24),
                  PaButton('Vezi documentul nou', size: PaBtnSize.ui, block: true, onTap: () => context.push('/document/${d['replaced_by_uuid']}')),
                ],
              ]);
            },
          ),
        ))),
      ))));
}
