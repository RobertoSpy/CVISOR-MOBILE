// Copied from CVisor by tool/sync-ui-mock.mjs: change it there, not here.
// Isolated UI contract fixture. No database, credentials or production providers are used.
// Each Playwright worker has its own state (a lane), so the suite can run in parallel: browser
// requests carry the x-ui-lane header and server-side requests carry it in the session cookie
// (token=ui-<role>.<lane>). Requests with neither, such as server-rendered public pages, use the
// "public" lane.
import http from 'node:http';
import { createRequire } from 'node:module';
import { freshRegistry, registryRoute } from './registry-fixture.mjs';
const require = createRequire(import.meta.url);
const fixtureOrigin = new URL(process.env.CVISOR_FIXTURE_URL || 'http://127.0.0.1:4311');
const { calculateStudentCompletion, calculateOrgCompletion } = require('../../../backend/src/shared/utils/profileUtils.js');
const avatar = 'data:image/svg+xml,%3Csvg xmlns="http://www.w3.org/2000/svg" width="64" height="64"%3E%3Crect width="64" height="64" fill="%230284c7"/%3E%3C/svg%3E';
function fresh() {
  return { registry: freshRegistry(), exportFails: false, applicationsFail: false, delayParty: false, writes: [], exportCalls: 0, failPaths: [], applications: [], memberships: [],
    dictionary: [{ id: 'test-university', name: 'Test University', faculties: [{ id: 'test-faculty', name: 'Test Faculty' }] }],
    verification: { valid: true, type: 'cv', full_name: 'Audit Student', slug: 'audit-student', total_events: 3, total_points: 100, generated_at: '2026-01-01T00:00:00Z' },
    student: { user_id: 1, name: 'Audit Student', full_name: 'Audit Student', headline: 'Student headline', bio: 'Student biography', location: 'Iași', avatarDataUrl: avatar, avatarUrl: avatar,
      social: {}, education: [], experience: [], opportunityRefs: [], skills: [], languages: [{ id: 'lang-en', language: 'Engleză', level: 'B2' }], videoUrl: '', faculty_id: null, university_domain: '', nameLastUpdatedAt: null },
    organization: { user_id: 2, name: 'Audit Organization', full_name: 'Audit Organization', headline: 'Organization headline', bio: 'Organization biography', location: 'Iași', avatarUrl: avatar, social: {}, keyPeople: [], contactPersons: [], media: [] },
  };
}
const lanes = new Map();
function laneOf(req) {
  const header = req.headers['x-ui-lane'];
  if (typeof header === 'string' && /^[\w-]+$/.test(header)) return header;
  return (req.headers.cookie ?? '').match(/(?:^|;\s*)token=ui-[a-z_]+\.([\w-]+)/)?.[1] ?? 'public';
}
function laneState(lane) {
  if (!lanes.has(lane)) lanes.set(lane, fresh());
  return lanes.get(lane);
}
const roles = new Set(['student', 'organization', 'admin', 'faculty_official', 'partner']);
function profile(state, role) {
  const p = role === 'organization' ? state.organization : state.student;
  return { ...p, role, completionPercentage: role === 'organization' ? calculateOrgCompletion(p) : calculateStudentCompletion(p) };
}
function user(state, role) { return { id: role === 'organization' ? 2 : 1, role, full_name: profile(state, role).name, email: `${role}@example.test`, is_verified: true, orgIsVerified: true, completionPercentage: profile(state, role).completionPercentage }; }

http.createServer(async (req, res) => {
  const url = new URL(req.url, fixtureOrigin);
  const send = (data, status = 200, headers = {}) => { res.writeHead(status, { 'Content-Type': 'application/json', ...headers }); res.end(JSON.stringify(data)); };
  let body = '';
  for await (const chunk of req) body += chunk;
  let data = {};
  const multipart = (req.headers['content-type'] ?? '').startsWith('multipart/form-data');
  try { if (body && !multipart) data = JSON.parse(body); } catch { return send({ message: 'Invalid fixture request' }, 400); }
  const role = (req.headers.cookie ?? '').match(/(?:^|;\s*)token=ui-([a-z_]+)/)?.[1];
  const lane = laneOf(req);
  if (url.pathname === '/health') return send({ ok: true });
  if (url.pathname === '/__reset') { lanes.set(lane, fresh()); return send({ ok: true }); }
  const state = laneState(lane);
  if (url.pathname === '/__control') { Object.assign(state, data); return send({ ok: true }); }
  if (url.pathname === '/__state') return send(state);
  // The profile as the API sends it, with the completion score the backend computes.
  if (url.pathname.startsWith('/__profile/')) return send(profile(state, url.pathname.slice('/__profile/'.length)));
  if (state.failPaths.includes(url.pathname)) return send({ message: 'Simulated unavailable service' }, 503);
  if (req.method === 'GET') {
    if (url.pathname === '/api/opportunities/cities' || url.pathname === '/api/organizations/public') return send([]);
    if (url.pathname === '/api/opportunities') return send({ items: [], total: 0 });
  }
  if (url.pathname === '/api/volunteer-contracts/status') {
    if (!roles.has(role)) return send({ message: 'Unauthenticated' }, 401);
    // The registry is open to every organization (older apps still ask).
    return send({ launched: true, registry_available: true });
  }
  if (await registryRoute({ req, res, url, data, role, state, send })) return;
  if (url.pathname.startsWith('/api/cv/verify/')) return state.verification ? send(state.verification) : send({ message: 'Not found' }, 404);
  if (url.pathname === '/api/auth/login') {
    const nextRole = data.email?.split('@')[0];
    if (!roles.has(nextRole)) return send({ message: 'Invalid credentials' }, 401);
    return send({ user: user(state, nextRole) }, 200, { 'Set-Cookie': `token=ui-${nextRole}.${lane}; Path=/; HttpOnly; SameSite=Lax` });
  }
  if (url.pathname === '/api/auth/logout') return send({ ok: true }, 200, { 'Set-Cookie': 'token=; Path=/; Max-Age=0; HttpOnly; SameSite=Lax' });
  if (url.pathname === '/api/auth/session') return send({ user: roles.has(role) ? user(state, role) : null });
  if (url.pathname === '/api/auth/me') return roles.has(role) ? send(user(state, role)) : send({ message: 'Unauthenticated' }, 401);
  if (url.pathname === '/api/auth/refresh') return send({ ok: roles.has(role) }, roles.has(role) ? 200 : 401);
  if (url.pathname === '/api/users/me') {
    if (req.method === 'PUT') {
      state.writes.push(data);
      if (data.name !== state.student.name) state.student.nameLastUpdatedAt = new Date().toISOString();
      Object.assign(state.student, data);
      return send({ ok: true, nameLastUpdatedAt: state.student.nameLastUpdatedAt });
    }
    return send(profile(state, role));
  }
  if (/^\/api\/organizations\/users\/(me|profile)$/.test(url.pathname)) {
    if (req.method === 'POST') { Object.assign(state.organization, data); state.writes.push(data); return send({ ok: true }); }
    return send(profile(state, 'organization'));
  }
  if (url.pathname === '/api/users/privacy/export') {
    state.exportCalls++;
    return state.exportFails ? send({ message: 'Simulated failure' }, 503) : send({ user: user(state, role), profile: profile(state, role), activity: { applications: [], followedOrganizations: [] }, security: { sessions: [] } });
  }
  if (url.pathname === '/api/university/dictionary') return send({ dictionary: state.dictionary });
  if (url.pathname === '/api/admin/users') return send({ users: [{ id: 1, name: 'Audit Student', email: 'student@example.test', role: 'student', is_verified: true }], total: 1 });
  if (url.pathname === '/api/admin/users/1/profile') {
    await new Promise(resolve => setTimeout(resolve, 300));
    return send({ role: 'student', profileData: profile(state, 'student') });
  }
  if (url.pathname === '/api/organizations/opportunities/1') return send({ id: 1, title: 'Audit Workshop', type: 'autodezvoltare' });
  // The opportunity page every role shares (the admin opens it from the admin shell too).
  if (['/api/opportunities/1', '/api/students/opportunities/1', '/api/organizations/opportunities/1', '/api/faculty/opportunities/1'].includes(url.pathname)) {
    return send({ id: 1, title: 'Audit Workshop', type: 'autodezvoltare', description: 'Fixture opportunity', status: 'active', organization_id: 2, organization_name: 'Audit Organization', deadline: '2099-12-31', event_start_date: '2099-12-31', price: 0, location: 'Iași', city: 'Iași', competencies: [], tags: [] });
  }
  if (url.pathname === '/api/organizations/opportunities/1/funnel') {
    return send({ views: { total: 0, organic: 0, notification: 0 }, shares: 0, applied: 0 });
  }
  if (['/api/admin/rewards', '/api/admin/rewards/partners', '/api/admin/universities', '/api/admin/universities/catalog'].includes(url.pathname) && req.method === 'GET') return send([]);
  if (url.pathname === '/api/admin/stats/dashboard') return send({
    stats: { totalStudents: 1, totalOrganizations: 1, opportunitiesToday: 0, loginsToday: 1 },
    recentOpportunities: [], recentUsers: [], chartData: [], previous: {}, season: null,
    signals: { openReports: 0, pendingOrganizations: 0 },
  });
  if (url.pathname === '/api/admin/stats/leadership') return send({ students: [], organizations: [] });
  // A closed season waiting for the admin's approval, without a championship.
  if (/^\/api\/admin\/season-review\/\d+$/.test(url.pathname) && req.method === 'GET') return send({
    season: { id: 1, name: 'Sezonul de toamnă', start_date: '2026-09-01', end_date: '2026-11-30', closed: true, has_championship: false, championship_min_level: 2, students_published: false, orgs_published: false },
    students: [{ user_id: 1, name: 'Audit Student', score: 88, rank_position: 1 }], organizations: [{ user_id: 2, name: 'Audit Organization', score: 74, rank_position: 1 }],
    championship: null, rules: { platform_weight: 30, place_points: [100, 80, 60], participation: 20 },
  });
  // The organization's awards: the choices it has and none given yet.
  if (url.pathname === '/api/org-awards/org/options') return send({ balance: 120, recipient_points: 5, newcomer_months: 6, kinds: [], members: [], events: [] });
  if (url.pathname === '/api/org-awards/org' && req.method === 'GET') return send({ awards: [] });
  if (url.pathname === '/api/organizations/users/all') return send([{ id: 2, name: 'Audit Organization' }]);
  if (url.pathname === '/api/students/opportunities') {
    const type = url.searchParams.get('type') ?? 'anunt';
    if (type === 'petrecere' && state.delayParty) await new Promise(resolve => setTimeout(resolve, 1800));
    return send({ items: [{ id: type === 'petrecere' ? 1 : 2, title: type === 'petrecere' ? 'Old party result' : 'Current announcement result', type, description: 'Fixture opportunity', status: 'active', organization_id: 2, orgName: 'Audit Organization', deadline: '2099-12-31', date: '2099-12-31', price: 0, location: 'Iași', competencies: [], tags: [] }], total: 1 });
  }
  if (url.pathname === '/api/students/opportunities/today') return send([]);
  if (url.pathname === '/api/rewards') return send({ verified: true, level: 1, xp_balance: 0, rewards: [] });
  if (url.pathname === '/api/students/points/history') return send({ balance: 0, earned: 0, spent: 0, reconciled: true, page: 1, page_size: 8, total: 0, entries: [], rules: [], level_costs: [] });
  // One CV document for both the owner's preview and the public page, as the backend builds them with the same code.
  if (url.pathname === '/api/cv/me/preview' || url.pathname === '/api/cv/public/audit-cv') {
    const p = state.student;
    return send({
      cv: { id: 1, user_id: 1, public_slug: 'audit-cv', slug: 'audit-cv', visibility: 'public', public_uuid: '0a1b2c3d-0000-4000-8000-000000000001', full_name: p.name, headline: p.headline, summary: p.bio, avatar_url: avatar, updated_at: '2026-01-01T00:00:00Z' },
      entries: [{ id: 1, title: 'Workshop de leadership', event_title: 'Workshop de leadership', opportunity_id: 42, validation_level: 'org_confirmed', role: 'volunteer', event_date: '2026-03-02', organization_name: 'Audit Organization', learnings: 'Am coordonat un grup de zece voluntari.', duration_hours: 6, tags: ['leadership'], is_featured: true }],
      volunteer_badges: [],
      memberships: [{ id: 1, org_name: 'Audit Organization', org_role: 'Coordonator', status: 'active', start_date_formatted: 'oct. 2024', learnings: 'Coordonez echipa de voluntari.', confirmed: { total_minutes: 7200, results: [{ title: 'Afiș pentru gală', result: 'Afiș A3' }], certificates: [{ number: 7, verify_uuid: '0a1b2c3d-0000-4000-8000-000000000003', total_minutes: 7200 }] }, role_history: [{ org_role: 'Coordonator', department_name: null, started_on: '2025-10-01', ended_on: null }, { org_role: 'Voluntar', department_name: null, started_on: '2024-10-01', ended_on: '2025-09-30' }] }],
      honors: [{ verify_uuid: '0a1b2c3d-0000-4000-8000-000000000002', name: 'Șef de promoție', description: 'Cea mai bună medie din an.', awarded_by: 'Test Faculty', awarded_at: '2026-06-30' }],
      metrics: { hours_volunteered: 6, total_events: 1 }, metrics_narrative: '',
      profile: { name: p.name, headline: p.headline, bio: p.bio, location: p.location, avatarUrl: avatar, email: 'student@example.test', social: { instagram: 'https://instagram.com/audit' },
        education: [{ id: 'e1', school: 'Test University', faculty: 'Test Faculty', degree: 'bachelor', start: '2023-10-01', end: '', is_ongoing: true }],
        experience: [{ id: 'x1', role: 'Intern', company: 'Audit SRL', start: '2025-07-01', end: '2025-09-01', details: 'Practică de vară.' }],
        languages: [{ id: 'l1', language: 'Engleză', level: 'B2' }], verified_skills: ['Lucru în echipă'] },
    });
  }
  if (url.pathname === '/api/cv/me') return send({ cv: { full_name: state.student.name, slug: 'audit-student', visibility: 'private' }, entries: [], metrics: {}, profile: profile(state, 'student'), memberships: [], honors: [] });
  if (url.pathname === '/api/organizations/reach') return send({ totals: { views: 0, shares: 0, applications: 0 }, daily: [], topOpportunities: [] });
  if (url.pathname === '/api/cities')return send({ cities: [{ id: 'iasi', name: 'Iași' }, { id: 'cluj-napoca', name: 'Cluj-Napoca' }] });
  if (url.pathname === '/api/volunteers/me') return send({ memberships: state.memberships });
  const invitation = url.pathname.match(/^\/api\/volunteers\/invitations\/(\d+)\/(accept|decline)$/);
  if (invitation && req.method === 'POST') {
    const orgId = Number(invitation[1]);
    const membership = state.memberships.find(m => m.org_id === orgId && m.status === 'invited');
    if (!membership) return send({ message: 'Invitația nu mai este valabilă.' }, 404);
    if (invitation[2] === 'accept') membership.status = 'active';
    else state.memberships = state.memberships.filter(m => m !== membership);
    return send(invitation[2] === 'accept' ? { accepted: true } : { declined: true });
  }
  if (url.pathname === '/api/applications') {
    if (state.applicationsFail) return send({ message: 'Simulated failure' }, 503);
    // The applications page reads a page at a time, by group, with the count of each group; the home reads the list.
    if (!url.searchParams.has('page')) return send(state.applications);
    const groupOf = a => (a.status === 'accepted' ? 'accepted' : a.status === 'interview' ? 'interview' : a.status === 'pending' ? 'pending' : 'closed');
    const counts = { pending: 0, accepted: 0, interview: 0, closed: 0 };
    for (const a of state.applications) counts[groupOf(a)] += 1;
    const group = url.searchParams.get('group');
    const items = group ? state.applications.filter(a => groupOf(a) === group) : state.applications;
    const focus = url.searchParams.get('focus');
    return send({ items, total: items.length, counts, focus: focus ? state.applications.find(a => String(a.id) === focus) ?? null : null });
  }
  if (url.pathname === '/api/faculty/posts') return send({ posts: [] });
  if (url.pathname === '/api/faculty/opportunities') return send([]);
  if (url.pathname.includes('departments')) return send({ departments: [] });
  if (url.pathname.includes('notifications')) return send({ notifications: [], unreadCount: 0, items: [] });
  if (url.pathname.includes('sessions')) return send({ sessions: [] });
  if (url.pathname.includes('cookie')) return send({ necessary: true, analytics: false, marketing: false });
  if (url.pathname.includes('leaderboard')) return send({ students: [], organizations: [], leaderboard: [], entries: [] });
  return send({ ok: true, items: [], total: 0, badges: [], points: 0, participants: [], stats: {} });
}).listen(Number(fixtureOrigin.port || 80), '127.0.0.1', () => console.log('UI fixture listening on ' + fixtureOrigin.origin));
