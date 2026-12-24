// Copied from CVisor by tool/sync-ui-mock.mjs: change it there, not here.
// The simulated volunteer registry (API contract of /api/registry), one state per lane.
import { PDFDocument, degrees } from 'pdf-lib';

const everywhere = { everywhere: true, departments: [], opportunities: [] };
const inPr = { everywhere: false, departments: [7], opportunities: [] };
const settings = { scoring_enabled: true, dues_enabled: true, collect_cnp: false, in_app_signature: true };
const packetHash = 'a'.repeat(64);

export function freshRegistry() {
  const hours = (id, extra) => ({ id, org_id: 2, org_name: 'Audit Organization', person_id: 5, person_name: 'Ana Voluntar', source: 'request', opportunity_id: null, task_id: null, department_id: 7, department_name: 'PR', project: null,
    worked_on: '2026-11-20', starts_at: '2026-11-20T08:00:00Z', ends_at: '2026-11-20T11:00:00Z', title: 'Stand la târg', description: null, result: 'Pliante împărțite', evidence_link: null, has_evidence_file: false, declared_minutes: 180, approved_minutes: null,
    status: 'pending', decision_reason: null, decided_at: null, decided_by_name: null, counted_in_id: null, corrects_id: null, decisions: [], can_decide: true, ...extra });
  return {
    launched: true, writes: [],
    hours: [hours(1, {}), hours(2, { title: 'Prezență la târg', source: 'event', status: 'approved', approved_minutes: 120, can_decide: false })],
    task: { id: 3, org_id: 2, department_id: 7, department_name: 'PR', opportunity_id: null, title: 'Afiș pentru conferință', description: 'Format A3', status: 'in_progress', created_by: 2, assignee_id: 1, assignee_name: 'Audit Student', due_on: '2026-12-01', estimated_minutes: 120, result: null, result_link: null, has_result_file: false, decision_reason: null, submitted_at: null, on_cv: false, created_at: '2026-11-01T00:00:00Z', can_manage: false },
    contract: { id: 4, org_id: 2, student_id: 1, person_id: 5, status: 'awaiting_org', register_number: 12, registered_at: '2026-11-01', activities: 'Organizare', schedule: '4 h', start_date: '2026-11-01', end_date: '2027-10-31', rights_obligations: 'x', requirements: null, protection: 'x', coordinator_name: 'Dan', department_name: 'PR', role_name: 'Voluntar', org_signed_at: null, org_identity: null, volunteer_signed_at: '2026-11-02', volunteer_identity: null, terminated_at: null, termination_type: null, termination_reason: null, certificate_requested_at: null, created_at: '2026-11-01', student_name: 'Ana Voluntar', student_email: 'ana@example.test', org_name: 'Audit Organization', source: 'cvisor', volunteer_sign_method: 'external_upload', org_countersigned_at: null, return_reason: null, has_signed_copy: true, amendments: [] },
    template: { id: 9, kind: 'certificate', name: 'Certificat propriu', version: 1, status: 'draft', standard_code: null, pages: [{ width: 500, height: 400, rotation: 90 }, { width: 400, height: 500, rotation: 0 }], fields: [], has_letterhead: true, is_default: false, published_at: null },
  };
}

/** Page 1 is stored 400 x 500 and turned by 90 degrees (seen 500 x 400); page 2 is cropped to 400 x 500. */
async function basePdf() {
  const pdf = await PDFDocument.create();
  const first = pdf.addPage([400, 500]);
  first.setRotation(degrees(90));
  first.drawText('Pagina rotita', { x: 40, y: 60, size: 14 });
  const second = pdf.addPage([500, 600]);
  second.setCropBox(50, 60, 400, 500);
  second.drawText('Pagina decupata', { x: 70, y: 500, size: 14 });
  return Buffer.from(await pdf.save());
}

/** Answers a registry request; returns false when the path is not the registry's. */
export async function registryRoute({ req, res, url, data, role, state, send }) {
  if (url.pathname === '/api/public/volunteer-certificates/legacy-registry-test') {
    return send({ document_uuid: '0a1b2c3d-0000-4000-8000-000000000009' }), true;
  }
  if (url.pathname.startsWith('/api/public/registry-documents/')) {
    const uuid = url.pathname.split('/').pop();
    if (!uuid.startsWith('0a1b')) return send({ message: 'Not found' }, 404), true;
    return send({ kind: 'certificate', number: 7, issued_on: '2026-11-21', status: uuid.endsWith('9') ? 'revoked' : 'ready', org_name: 'Audit Organization', person_name: 'Ana Voluntar', period_start: '2026-11-01', period_end: '2026-11-21', total_minutes: 150 }), true;
  }
  const match = url.pathname.match(/^\/api\/registry\/(me|contracts|documents|\d+)\/(.+)$/);
  if (!match) return false;
  const [, scope, path] = match;
  const r = state.registry;
  if (req.method !== 'GET') r.writes.push({ method: req.method, path: url.pathname, data });
  const done = value => { send(value); return true; };
  if (scope === 'me') {
    if (path === 'organizations') return done({ organizations: !r.launched ? [] : [
      { org_id: 2, org_name: 'Audit Organization', avatar_url: null, role: 'Coordonator Departament', department_id: 7, department_name: 'PR', permissions: { hours_approve: inPr, tasks_manage: inPr }, settings },
      { org_id: 8, org_name: 'Altă asociație', avatar_url: null, role: 'Voluntar', department_id: null, department_name: null, permissions: {}, settings: { ...settings, dues_enabled: false } },
    ] });
    if (path === 'contracts') return done({ contracts: [{ ...r.contract, status: 'awaiting_volunteer', volunteer_sign_method: null }] });
    if (path === 'documents') return done({ documents: [{ id: 6, org_id: 2, org_name: 'Audit Organization', kind: 'certificate', number: 7, status: 'ready', total_minutes: 150, issued_on: '2026-11-21', verify_uuid: '0a1b2c3d-0000-4000-8000-000000000003', contract_id: 4, person_name: 'Ana Voluntar', status_reason: null, replaced_by_id: null, last_error: null }] });
    if (path === 'attestations') return done({ attestations: [] });
    if (path === 'identity') return done({ identity: { legal_name: 'Ana Maria Voluntar', birth_date: '2003-04-05', address: 'Iași, Str. Exemplu 1', id_document: 'CI', id_series: 'IS', id_number: '123456', phone: null } });
    if (path === 'contracts/4/prepare-identity') return done({ packet_sha256: packetHash, paper_only: false });
    return done({ id: 1 });
  }
  if (scope === 'contracts' && path === '4/signing-packet' && url.searchParams.get('packet_sha256') === packetHash) {
    res.writeHead(200, { 'Content-Type': 'application/pdf' });
    res.end(await basePdf());
    return true;
  }
  if (!r.launched) return send({ message: 'În curs de lansare', code: 'FEATURE_COMING_SOON' }, 403), true;
  if (path === 'context') return done({ org_id: 2, acted_as: 'organization', is_org: role === 'organization', department_id: null, department_name: null, permissions: { registry_view: everywhere }, settings: { ...settings, iban: null, bank_name: null, contact_email: null, contract_months: 12 } });
  if (path === 'hours') return done({ hours: url.searchParams.get('scope') === 'queue' ? r.hours.filter(h => h.status === 'pending') : r.hours, totals: { approved_minutes: 120, pending_minutes: 180 } });
  const hour = path.match(/^hours\/(\d+)(\/decision)?$/);
  if (hour) {
    const row = r.hours.find(h => h.id === Number(hour[1]));
    if (hour[2]) Object.assign(row, { status: data.decision === 'approve' ? 'approved' : data.decision, approved_minutes: data.approved_minutes ?? null, decision_reason: data.reason ?? null });
    return done(hour[2] ? row : { hours: row, same_interval: r.hours.filter(h => h !== row) });
  }
  if (path === 'tasks') return done({ tasks: [r.task] });
  if (/^tasks\/\d+$/.test(path)) return done({ task: r.task, comments: [] });
  if (/^tasks\/\d+\/actions$/.test(path)) { if (data.action === 'submit') Object.assign(r.task, { status: 'submitted', result: data.result }); return done(r.task); }
  if (path === 'people') {
    const person = { person_id: 5, student_id: 1, full_name: 'Ana Voluntar', role: 'Voluntar', department_id: 7, department_name: 'PR', approved_minutes: 150, contract: { id: 4, status: 'active', register_number: 12 } };
    const params = url.searchParams;
    const visible = params.get('unlinked') !== 'true' && (!params.has('person_id') || Number(params.get('person_id')) === person.person_id)
      && person.full_name.toLowerCase().includes((params.get('q') || '').toLowerCase());
    return done({ people: visible ? [person] : [] });
  }
  if (path === 'contracts') return done({ contracts: [r.contract] });
  if (path === 'role-sheets') return done({ sheets: [] });
  if (path === 'evaluation-contracts') return done({ contracts: [] });
  if (path === 'contracts/suggestions') return done({ suggestions: [] });
  if (path === 'contracts/4/countersign') { r.contract.status = 'active'; return done(r.contract); }
  if (path === 'templates') return done({ templates: [r.template], standards: [{ code: 'certificate-standard', kind: 'certificate', name: 'Standard' }] });
  if (path === 'letterhead') return done({ letterhead: null });
  if (path === 'signature' && req.method === 'POST') { r.signature = { updated_at: '2026-11-26T10:00:00Z' }; return done({ signature: r.signature, can_apply: true }); }
  if (path === 'signature' && req.method === 'DELETE') { r.signature = null; return done({ signature: null, can_apply: true }); }
  if (path === 'signature') return done({ signature: r.signature ?? null, can_apply: role === 'organization' });
  if (path === 'signature/file') { res.writeHead(200, { 'Content-Type': 'image/png' }); res.end(Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==', 'base64')); return true; }
  if (/^contracts\/4\/amendments$/.test(path)) return done({ id: 20 });
  if (path === 'attestations') return done({ attestations: [{ id: 41, org_id: 2, student_id: 1, student_name: 'Ana Voluntar', type: 'volunteer', purpose: 'dosar de bursă', include_hours: true, status: 'requested', reason: null, document_id: null, created_at: '2026-11-26' }] });
  if (path === 'attestations/41/preview') { res.writeHead(200, { 'Content-Type': 'application/pdf' }); res.end(Buffer.from('%PDF-1.4')); return true; }
  if (path === 'documents') return done({ documents: [{ id: 31, org_id: 2, person_id: 5, org_name: 'Audit Organization', kind: 'attestation', number: 3, status: 'ready', total_minutes: null, issued_on: '2026-11-25', verify_uuid: '0a1b2c3d-0000-4000-8000-000000000031', contract_id: null, person_name: 'Ana Voluntar', status_reason: null, replaced_by_id: null, last_error: null, signed_at: r.signedCopy ? '2026-11-26T09:00:00Z' : null }] });
  if (path === 'documents/31/signed-copy') { r.signedCopy = true; return done({ id: 31 }); }
  if (path === 'delegations') return done({ delegations: [] });
  if (path === 'audit') return done({ entries: [{ id: 1, actor_name: 'Dan', acted_as: 'Coordonator Departament', action: 'hours.decide', resource_type: 'hours', resource_id: 1, reason: null, created_at: '2026-11-20' }] });
  if (path === 'imports' && req.method === 'POST') {
    r.importFile = { id: 30, file_name: 'members.xlsx', status: 'preview' };
    return done({ import: r.importFile, fields: { person_contract: ['number', 'full_name', 'start_date'] }, sheets: [
      { name: 'Membership', rows: 3, header_row: 1, suggested_entity: null, suggested_mapping: {}, columns: [{ index: 1, label: 'ID' }, { index: 2, label: 'Member' }, { index: 3, label: 'Start' }] },
    ] });
  }
  if (path === 'imports') return done({ imports: r.importFile ? [r.importFile] : [] });
  if (path === 'imports/30/mapping') return done({});
  if (path === 'imports/30/rows/9/match') { r.importMatched = data.create_new; return done({}); }
  if (path === 'imports/30/commit') { r.importFile.status = 'committed'; return done({}); }
  if (path === 'registry-invitations') return done({ ready: [], without_email: [], already_invited: [] });
  if (path === 'signatories') return done({ can_draw: true, signatories: [] });
  // The forms on CVISOR's text: the organization has written none of its own yet.
  if (path === 'texts') return done({ texts: [], can_edit: role === 'organization' });
  { const form = /^forms\/([a-z_]+)\/text$/.exec(path); if (form) return done({ kind: form[1], standard: { blocks: [] }, fields: [], own: null }); }
  if (path === 'imports/30') return done({ import: r.importFile, fields: { person_contract: ['number', 'full_name', 'start_date'] },
    match_targets: { persons: [], contracts: [] }, counts: { needs_match: r.importMatched ? 0 : 1, new: r.importMatched ? 1 : 0 }, reconciliation: [],
    // The paged preview: the summary, the decision the contract row waits for, and the rows asked for.
    summary: { by_entity: [{ entity: 'person_contract', rows: 1, counts: { new: r.importMatched ? 1 : 0, identical: 0, modified: 0, needs_match: r.importMatched ? 0 : 1, error: 0, skipped: 0 } }],
      decisions: r.importMatched ? [] : [{ id: 9, sheet: 'Membership', row: 3, entity: 'person_contract', label: 'Ana', number: null, message: null, suggestion: null, dependents: {}, dependents_total: 0 }],
      issues: [], notes: [] },
    rows_total: 1,
    rows: [{ id: 9, sheet: 'Membership', row: 3, entity: 'person_contract', outcome: r.importMatched ? 'new' : 'needs_match', message: null, label: 'Ana', details: [{ field: 'email', value: 'ana@example.test' }] }] });
  if (path === 'import-mappings') return done({ mappings: [] });
  if (path === 'meetings') return done({ meetings: [] });
  if (path === 'dues') return done({ plan: null, members: [], collected_bani: 0 });
  if (path === 'dues/me') return done({ plan: { id: 1, name: 'Cotizație', amount_bani: 3000, period: 'semester', due_day: 15, payment_link: null, cash_allowed: true, full_members_only: false, starts_on: '2026-10-01' }, status: 'overdue', period_start: '2026-10-01', period_end: '2027-02-28', amount_bani: 3000, iban: 'RO49AAAA1B31007593840000', beneficiary: 'Audit Organization', payment_details: 'Cotizație Ana', payment_link: null, cash_allowed: true, payments: [] });
  if (path === 'score/me') return done({ semester: '2026-2027-1', previous: null, measure: 'points', levels: [101, 251, 401], level: 'inactive', next: { level: 'low', at: 101, missing: 26 }, minimum: { at: 101, missing: 26 }, hours: 2.5, points: 75, person_id: 5, full_name: 'Ana', total: 75, by_category: { PA: 75 }, penalties: 0, eligibility: { automatic: [{ code: 'min_points', label: 'Punctaj minim', ok: false, value: 75, needed: 250 }], status: 'not_eligible' }, decision: null, entries: [] });
  if (path === 'score/summary') return done({ people: [] });
  if (path === 'score/rulesets') return done({ rulesets: [] });
  if (path === 'score/reviews') return done({ reviews: [] });
  return done({ id: 1 });
}
