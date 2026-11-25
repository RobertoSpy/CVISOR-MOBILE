// Live visual parity check: the React site against the Flutter web build, same account, 390x844, top of each page.
//
//   1. docker compose up -d postgres redis_cache redis_security rabbitmq backend worker ; seed the test accounts (npm --prefix backend run db:seed:test)
//   2. the site:   cd frontend && PORT=3000 API_URL=http://127.0.0.1:5000 NEXT_PUBLIC_API_URL=http://127.0.0.1:5000 npm run dev
//   3. the app:    cd mobile && flutter build web --release --no-web-resources-cdn --dart-define=VERIFY=true && API=http://127.0.0.1:5000 node tool/serve.mjs 8090
//   4. node mobile/tool/verify-parity.mjs [role ...]        roles: auth public student organization faculty admin
//
// Env: REACT (default http://localhost:3000), FLUTTER (default http://localhost:8090), ONLY=/route,/route to limit routes
// (use MSYS_NO_PATHCONV=1 in Git Bash), OUT=<dir> for screenshots and diff images (default: the OS temp directory).
//
// Method (the agreed one): both pages are captured at the same moment with the same account. A pixel differs when any
// channel differs by more than 16/255. The headline number is the share of differing pixels OUTSIDE the text boxes of
// both pages (text rasterisation differs between Chrome and Flutter's engine); the total is reported too. Text positions
// are compared separately: React text is converted to line boxes, Flutter's come from window.cvisorTexts().
// Limits: only the first screen of each page; one-shot states (the web cookie banner and the "Nivel Nou" modal) are
// settled first; time-driven screens (stories, animations) can differ by timing alone.
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const repo = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..');
const { chromium } = createRequire(path.join(repo, 'mobile/tests/ui/package.json'))('@playwright/test');
const sharp = createRequire(path.join(repo, 'backend/package.json'))('sharp');
const out = process.env.OUT || path.join(os.tmpdir(), 'cvisor-parity');
const verification = path.join(repo, 'mobile/verification');
const REACT = 'http://localhost:3000', FLUTTER = process.env.FLUTTER || 'http://localhost:8090';
const W = 390, H = 844, PIXEL_TOL = 16, PAD = 2;
const acct = { student: 'student', organization: 'organizatie', faculty: 'facultate', admin: 'admin' };

const R = {
  auth: ['/login', '/register', '/register/cont', '/register/verify', '/forgot-password'],
  public: ['/', '/about', '/contact', '/cookies', '/gdpr', '/termeni', '/studies', '/evenimente', '/evenimente/iasi', '/voluntariat/iasi', '/parteneri', '/partener', '/universitati',
    '/universitati/student.uaic.ro', '/oportunitati/8', '/organizatii/9', '/cv/andrei-popescu', '/faculty-public/uaic-facultatea-de-informatica',
    '/verify/0372825e-b45f-4578-aaff-3a8c82ed96a2', '/certificat-voluntariat/0372825e-b45f-4578-aaff-3a8c82ed96a2'],
  student: ['/app', '/app/applications', '/app/checkin', '/app/contracte', '/app/credits', '/app/credits/cum', '/app/cv', '/app/cv/preview', '/app/discovery', '/app/invite',
    '/app/notifications', '/app/opportunities', '/app/opportunities/8', '/app/organizations', '/app/organizations/9', '/app/parcurs', '/app/partners/1', '/app/profile', '/app/rewards',
    '/app/sedinte', '/app/validate/9/76480711'],
  organization: ['/organization', '/organization/applications', '/organization/explore', '/organization/explore/14', '/organization/notifications', '/organization/opportunities',
    '/organization/opportunities/8', '/organization/opportunities/8/confirmare', '/organization/opportunities/8/participants', '/organization/profile', '/organization/profile/edit',
    '/organization/raport', '/organization/registru-voluntari', '/organization/sezon', '/organization/students', '/organization/students/13'],
  faculty: ['/faculty', '/faculty/badges', '/faculty/leaderboard', '/faculty/notifications', '/faculty/organizations', '/faculty/posts', '/faculty/posts/19', '/faculty/posts/19/confirmare', '/faculty/profile'],
  admin: ['/admin', '/admin/create', '/admin/leadership', '/admin/opportunities', '/admin/platform', '/admin/profile', '/admin/publish', '/admin/reports', '/admin/rewards',
    '/admin/universities', '/admin/users', '/admin/users/13', '/admin/users/13/profile'],
};
const settings = ['/settings', '/settings/change-password', '/settings/cookies', '/settings/export', '/settings/sessions', '/settings/terms'];
for (const r of ['student', 'organization', 'faculty', 'admin']) R[r] = [...R[r], ...settings];

const reactPath = p => p.replace('/faculty-public/', '/faculty/');
const slug = (role, p) => role + '_' + (p === '/' ? 'home' : p.replace(/[^a-z0-9]+/gi, '_').replace(/^_|_$/g, ''));

async function login(ctx, origin, role) {
  const res = await ctx.request.post(origin + '/api/auth/login', { data: { email: acct[role] + '@cvisor.test', password: 'CvisorTest1!' }, headers: { origin: REACT } });
  if (!res.ok()) throw new Error(`login ${role} @ ${origin}: ${res.status()}`);
}

async function reactTexts(page) {
  return page.evaluate(([W, H]) => {
    const rects = [];
    const visible = el => { for (let e = el; e && e !== document.body; e = e.parentElement) { const s = getComputedStyle(e); if (s.display === 'none' || s.visibility === 'hidden' || +s.opacity === 0) return false; } return true; };
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n; (n = walker.nextNode());) {
      const t = n.textContent.replace(/\s+/g, ' ').trim();
      if (!t || !n.parentElement || /^(SCRIPT|STYLE|NOSCRIPT)$/.test(n.parentElement.tagName) || !visible(n.parentElement)) continue;
      const range = document.createRange(); range.selectNodeContents(n);
      // Flutter reports the line box (line-height), the DOM range reports the glyph box: convert to line boxes.
      const lh = parseFloat(getComputedStyle(n.parentElement).lineHeight);
      const rs = [...range.getClientRects()].filter(r => r.width > 0 && r.height > 0)
        .map(r => isFinite(lh) ? { left: r.left, right: r.right, top: r.top + (r.height - lh) / 2, bottom: r.top + (r.height - lh) / 2 + lh, width: r.width, height: lh } : r);
      if (!rs.length) continue;
      const x = Math.min(...rs.map(r => r.left)), y = Math.min(...rs.map(r => r.top)), x2 = Math.max(...rs.map(r => r.right)), y2 = Math.max(...rs.map(r => r.bottom));
      if (y2 < 0 || y > H || x2 < 0 || x > W) continue;
      rects.push({ t, x, y, w: x2 - x, h: y2 - y });
    }
    for (const el of document.querySelectorAll('input,textarea,select')) { const r = el.getBoundingClientRect(); if (r.width && r.height && visible(el)) rects.push({ t: '', x: r.left, y: r.top, w: r.width, h: r.height, field: true }); }
    return rects;
  }, [W, H]);
}

function maskOf(rects) {
  const m = new Uint8Array(W * H);
  for (const r of rects) {
    const x0 = Math.max(0, Math.floor(r.x - PAD)), y0 = Math.max(0, Math.floor(r.y - PAD)), x1 = Math.min(W, Math.ceil(r.x + r.w + PAD)), y1 = Math.min(H, Math.ceil(r.y + r.h + PAD));
    for (let y = y0; y < y1; y++) m.fill(1, y * W + x0, y * W + x1);
  }
  return m;
}

async function shot(page, file) { const buf = await page.screenshot({ clip: { x: 0, y: 0, width: W, height: H } }); fs.writeFileSync(file, buf); return buf; }
const raw = async buf => (await sharp(buf).removeAlpha().raw().toBuffer({ resolveWithObject: true })).data;

function textDelta(a, b) {
  const norm = s => s.replace(/\s+/g, ' ').trim().toLowerCase();
  const pool = b.filter(x => x.t).map(x => ({ ...x, n: norm(x.t), used: false }));
  let matched = 0, unmatchedReact = 0, worst = 0; const bad = [];
  for (const x of a.filter(x => x.t)) {
    const n = norm(x.t); let best = null;
    for (const c of pool) if (!c.used && c.n === n && (!best || Math.abs(c.y - x.y) + Math.abs(c.x - x.x) < Math.abs(best.y - x.y) + Math.abs(best.x - x.x))) best = c;
    if (!best) { unmatchedReact++; continue; }
    best.used = true; matched++;
    const d = Math.max(Math.abs(best.x - x.x), Math.abs(best.y - x.y)); worst = Math.max(worst, d);
    if (d > 2) bad.push({ t: x.t.slice(0, 40), dx: +(best.x - x.x).toFixed(1), dy: +(best.y - x.y).toFixed(1) });
  }
  return { reactTexts: a.filter(x => x.t).length, flutterTexts: pool.length, matched, unmatchedReact, unmatchedFlutter: pool.filter(c => !c.used).length, worstShift: +worst.toFixed(1), over2px: bad.length, samples: bad.slice(0, 4) };
}

async function openReact(ctx, p) {
  const page = await ctx.newPage();
  // The web banner is a first-visit prompt Flutter does not have; settle it so both screens are in the same state.
  await page.addInitScript(() => { try { localStorage.setItem('cookie_consent', 'necessary'); localStorage.setItem('cookie_preferences', JSON.stringify({ necessary: true, analytics: false, marketing: false })); } catch {} });
  await page.goto(REACT + reactPath(p), { waitUntil: 'load', timeout: 120000 });
  await page.addStyleTag({ content: 'nextjs-portal{display:none!important}' });
  await page.waitForTimeout(2500);
  // One-time "Nivel Nou" modal (consumed server-side by whichever app opens first): dismiss it.
  const cont = page.getByRole('button', { name: 'Continuă', exact: true });
  if (await cont.count()) { await cont.first().click().catch(() => {}); await page.waitForTimeout(1500); }
  return page;
}
async function openFlutter(ctx, p) {
  const page = await ctx.newPage();
  await page.addInitScript(() => { try { localStorage.setItem('flutter.cvisor_lang', 'ro'); } catch {} });
  await page.goto(FLUTTER + '/#' + p, { waitUntil: 'load', timeout: 60000 });
  await page.waitForFunction(() => typeof window.cvisorTexts === 'function', null, { timeout: 45000 });
  await page.waitForTimeout(3000);
  return page;
}

const roles = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(R);
const only = process.env.ONLY ? process.env.ONLY.split(',') : null;
fs.mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ headless: true });
const results = [];
try {
  for (const role of roles) {
    const mk = () => browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: 1, locale: 'ro-RO', timezoneId: 'Europe/Bucharest' });
    const rc = await mk(), fc = await mk();
    if (acct[role]) { await login(rc, REACT, role); await login(fc, FLUTTER, role); }
    for (const p of R[role]) {
      if (only && !only.includes(p)) continue;
      const id = slug(role, p), row = { role, route: p, id };
      let rp, fp;
      try {
        [rp, fp] = [await openReact(rc, p), await openFlutter(fc, p)];
        row.reactUrl = new URL(rp.url()).pathname + new URL(rp.url()).search;
        const [rb, fb] = [await shot(rp, `${out}/${id}.react.png`), await shot(fp, `${out}/${id}.flutter.png`)];
        const [ra, fa] = [await raw(rb), await raw(fb)];
        const rt = await reactTexts(rp), ft = JSON.parse(await fp.evaluate(() => window.cvisorTexts()));
        const mask = maskOf([...rt, ...ft]);
        let diff = 0, diffOut = 0, outside = 0; const heat = Buffer.alloc(W * H * 3);
        for (let i = 0; i < W * H; i++) {
          const d = Math.max(Math.abs(ra[i * 3] - fa[i * 3]), Math.abs(ra[i * 3 + 1] - fa[i * 3 + 1]), Math.abs(ra[i * 3 + 2] - fa[i * 3 + 2]));
          const bad = d > PIXEL_TOL; if (!mask[i]) outside++;
          if (bad) { diff++; if (!mask[i]) diffOut++; }
          heat[i * 3] = bad ? (mask[i] ? 255 : 255) : ra[i * 3] >> 1 | 0x40; heat[i * 3 + 1] = bad ? (mask[i] ? 160 : 0) : ra[i * 3 + 1] >> 1 | 0x40; heat[i * 3 + 2] = bad ? 0 : ra[i * 3 + 2] >> 1 | 0x40;
        }
        Object.assign(row, { totalPct: +(100 * diff / (W * H)).toFixed(2), outsideTextPct: +(100 * diffOut / (W * H)).toFixed(2), maskedPct: +(100 * (1 - outside / (W * H))).toFixed(1), text: textDelta(rt, ft) });
        if (row.outsideTextPct > 1.5 || row.text.over2px || row.text.unmatchedReact) await sharp(heat, { raw: { width: W, height: H, channels: 3 } }).png().toFile(`${out}/${id}.diff.png`);
      } catch (e) { row.error = String(e.message).split('\n')[0]; }
      finally { await rp?.close(); await fp?.close(); }
      results.push(row);
      console.log(role.padEnd(12), p.padEnd(48), row.error ? 'ERR ' + row.error : `out ${String(row.outsideTextPct).padStart(5)}%  tot ${String(row.totalPct).padStart(5)}%  txt ${row.text.matched}/${row.text.reactTexts} worst ${row.text.worstShift}px  >2px:${row.text.over2px}`);
      fs.writeFileSync(path.join(verification, 'parity.json'), JSON.stringify({ measuredAt: new Date().toISOString(), viewport: [W, H], pixelTolerance: PIXEL_TOL, rows: results }, null, 1));
    }
    await rc.close(); await fc.close();
  }
} finally { await browser.close(); }
