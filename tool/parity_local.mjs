// Compare the first viewport on the same React and Flutter route, at 320, 360 or 390 px.
// node tool/parity_local.mjs [role ...]   (roles: auth public student organization faculty admin)
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const mobile = fileURLToPath(new URL('../', import.meta.url));
const repo = path.resolve(process.env.CVISOR_ROOT || path.join(mobile, '..', 'CVisor'));
const { chromium } = createRequire(path.join(mobile, 'tests/ui/package.json'))('@playwright/test');
const sharp = createRequire(path.join(repo, 'backend/package.json'))('sharp');
const W = Number(process.env.VIEWPORT_WIDTH || 390);
if (![320, 360, 390].includes(W)) throw new Error('VIEWPORT_WIDTH must be 320, 360 or 390');
const out = path.resolve(process.env.PARITY_OUT || path.join(mobile, 'verification', 'parity-pilot', String(W)));
const REACT = 'http://localhost:3000', FLUTTER = process.env.FLUTTER || 'http://localhost:8095';
const STARTED = Date.now();
const H = 844, PIXEL_TOL = 16, PAD = 2;
const fixtureAccounts = process.env.PARITY_FIXTURE === 'true';
const acct = fixtureAccounts
  ? { student: 'student', organization: 'organization', faculty: 'faculty_official', admin: 'admin', partner: 'partner' }
  : { student: 'student', organization: 'organizatie', faculty: 'facultate', admin: 'admin', partner: 'partener' };

const R = {
  auth: ['/login', '/register', '/register/cont', '/register/verify', '/forgot-password'],
  public: ['/', '/about', '/contact', '/cookies', '/gdpr', '/termeni', '/studies', '/evenimente', '/evenimente/iasi', '/voluntariat/iasi', '/parteneri', '/partener', '/universitati',
    '/universitati/student.uaic.ro', '/oportunitati/7', '/organizatii/8', '/cv/andrei-popescu', '/faculty-public/uaic-facultatea-de-informatica',
    '/verify/0372825e-b45f-4578-aaff-3a8c82ed96a2', '/document/00000000-0000-4000-8000-000000000000', '/certificat-voluntariat/0372825e-b45f-4578-aaff-3a8c82ed96a2'],
  student: ['/app', '/app/applications', '/app/checkin', '/app/contracte', '/app/credits', '/app/credits/castiga', '/app/credits/cum', '/app/cv', '/app/cv/preview', '/app/discovery', '/app/invite',
    '/app/notifications', '/app/opportunities', '/app/opportunities/1', '/app/organizations', '/app/organizations/8', '/app/parcurs', '/app/partners/1', '/app/profile', '/app/rewards',
    '/app/sedinte', '/app/validate/1/test', '/app/contracte?s=profile', '/app/contracte?s=documents', '/app/contracte?s=activity', '/app/contracte?s=dues', '/app/echipa'],
  organization: ['/organization', '/organization/applications', '/organization/distinctii', '/organization/explore', '/organization/explore/1', '/organization/notifications', '/organization/opportunities',
    '/organization/opportunities/1', '/organization/opportunities/1/confirmare', '/organization/opportunities/1/participants', '/organization/profile', '/organization/profile/edit',
    '/organization/raport', '/organization/registru-voluntari', '/organization/sezon', '/organization/students', '/organization/students/12',
    ...['people', 'contracts', 'documents', 'tasks', 'meetings', 'evaluations', 'score', 'dues', 'audit', 'excel', 'settings', 'letterhead', 'templates', 'delegations'].map(t => '/organization/registru-voluntari?tab=' + t),
    '/organization/registru-voluntari?student=12', '/organization/invitations'],
  faculty: ['/faculty', '/faculty/badges', '/faculty/leaderboard', '/faculty/notifications', '/faculty/organizations', '/faculty/posts', '/faculty/posts/6', '/faculty/posts/6/confirmare', '/faculty/profile'],
  partner: ['/partener', '/partener/scaneaza', '/partener/statistici', '/partener/raport', '/partener/cont', '/partener/cont/oferta'],
  admin: ['/admin', '/admin/create', '/admin/leadership', '/admin/leadership/1', '/admin/opportunities', '/admin/opportunities/1', '/admin/platform', '/admin/profile', '/admin/publish', '/admin/reports', '/admin/rewards',
    '/admin/universities', '/admin/users', '/admin/users/12', '/admin/users/12/profile'],
};
const settings = ['/settings', '/settings/change-password', '/settings/cookies', '/settings/export', '/settings/sessions', '/settings/terms'];
for (const r of ['student', 'organization', 'faculty', 'admin']) R[r] = [...R[r], ...settings];

const reactPath = p => p.replace('/faculty-public/', '/faculty/');
const slug = (role, p) => role + '_' + (p === '/' ? 'home' : p.replace(/[^a-z0-9]+/gi, '_').replace(/^_|_$/g, ''));

// `next dev` restarts itself near its memory threshold (~11 s without a listener): a refused connection or a 502/503
// in that window is waited out, up to a minute, instead of ending the whole run.
const pause = (ms) => new Promise((r) => setTimeout(r, ms));
const restarting = (e) => /ECONNREFUSED|ECONNRESET|socket hang up/.test(String(e?.message ?? e));

async function login(ctx, origin, role) {
  for (let attempt = 0; ; attempt++) {
    try {
      const res = await ctx.request.post(origin + '/api/auth/login', { data: { email: acct[role] + '@cvisor.test', password: 'CvisorTest1!' }, headers: { origin: REACT } });
      if (res.ok()) return;
      if (![502, 503].includes(res.status()) || attempt >= 12) throw new Error(`login ${role} @ ${origin}: ${res.status()}`);
    } catch (e) {
      if (!restarting(e) || attempt >= 12) throw e;
    }
    await pause(5000);
  }
}

async function gotoReact(page, url) {
  for (let attempt = 0; ; attempt++) {
    try {
      const response = await page.goto(url, { waitUntil: 'load', timeout: 120000 });
      if (response?.ok() || ![502, 503].includes(response?.status()) || attempt >= 12) return response;
    } catch (e) {
      if (!restarting(e) || attempt >= 12) throw e;
    }
    await pause(5000);
  }
}

async function reactTexts(page) {
  return page.evaluate(([W, H]) => {
    const rects = [];
    const visible = el => {
      for (let e = el; e && e !== document.body; e = e.parentElement) {
        const s = getComputedStyle(e);
        if (s.display === 'none' || s.visibility === 'hidden' || +s.opacity === 0) return false;
        if (s.clip === 'rect(0px, 0px, 0px, 0px)' || s.clipPath === 'inset(50%)') return false;
      }
      return true;
    };
    const canvas = document.createElement('canvas').getContext('2d');
    const headingIds = new Map(), measuredCrumbs = new Set();
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    for (let n; (n = walker.nextNode());) {
      let t = n.textContent.replace(/\s+/g, ' ').trim();
      if (!t || !n.parentElement || /^(SCRIPT|STYLE|NOSCRIPT)$/.test(n.parentElement.tagName) || !visible(n.parentElement)) continue;
      const range = document.createRange(); range.selectNodeContents(n);
      // Flutter reports the line box (line-height), the DOM range reports the glyph box: convert to line boxes.
      const style = getComputedStyle(n.parentElement);
      if (style.textTransform === 'uppercase') t = t.toLocaleUpperCase('ro');
      if (style.textTransform === 'lowercase') t = t.toLocaleLowerCase('ro');
      const lh = parseFloat(style.lineHeight);
      const rs = [...range.getClientRects()].filter(r => r.width > 0 && r.height > 0)
        .map(r => isFinite(lh) ? { left: r.left, right: r.right, top: r.top + (r.height - lh) / 2, bottom: r.top + (r.height - lh) / 2 + lh, width: r.width, height: lh } : r);
      if (!rs.length) continue;
      const x = Math.min(...rs.map(r => r.left)), y = Math.min(...rs.map(r => r.top)), x2 = Math.max(...rs.map(r => r.right)), y2 = Math.max(...rs.map(r => r.bottom));
      if (y2 < 0 || y > H || x2 < 0 || x > W) continue;
      // The block a text node belongs to: React splits one sentence into several text nodes ({name} · {count},
      // <b>+408</b> câștigate) where Flutter paints one paragraph. alignHeadings joins them only when Flutter has
      // exactly the joined sentence at about the same place.
      const blockOf = el => { for (let e = el; e && e !== document.body; e = e.parentElement) { const d = getComputedStyle(e).display; if (d !== 'inline' && d !== 'contents') return e; } return null; };
      const heading = n.parentElement.closest('h1,h2,h3,h4,h5,h6,.paper-story p.mono')
        || (location.pathname === '/app/checkin' ? n.parentElement.closest('p.rowx') : null)
        || blockOf(n.parentElement);
      if (heading && !headingIds.has(heading)) headingIds.set(heading, headingIds.size + 1);
      rects.push({ t, x, y, w: x2 - x, h: y2 - y, heading: headingIds.get(heading), paragraphText: heading?.innerText.trim().replace(/\s+/g,' ') });
      // The public breadcrumb paints its separator with CSS. It has no DOM text node.
      const crumb = n.parentElement.closest('.crumbs li + li');
      if (crumb && !measuredCrumbs.has(crumb)) {
        measuredCrumbs.add(crumb);
        const before = getComputedStyle(crumb, '::before'), firstLine = rs[0];
        if (before.content === '"/"' && before.visibility === 'visible' && before.display !== 'none') {
          canvas.font = [before.fontWeight, before.fontSize, before.fontFamily].join(' ');
          const w = canvas.measureText('/').width + (parseFloat(before.letterSpacing) || 0);
          const left = firstLine.left - (parseFloat(before.marginRight) || 0) - w;
          if (left + w > 0 && left < W) rects.push({ t: '/', x: left, y: firstLine.top, w, h: firstLine.height });
        }
      }
    }
    // Closed native selects paint the selected value without exposing a DOM text range.
    for (const el of document.querySelectorAll('select:not([multiple])')) {
      if (el.size > 1 || !visible(el)) continue;
      const option = el.selectedOptions[0], r = el.getBoundingClientRect();
      if (!option || !r.width || !r.height || r.bottom < 0 || r.top > H || r.right < 0 || r.left > W) continue;
      const style = getComputedStyle(el);
      canvas.font = [style.fontWeight, style.fontSize, style.fontFamily].join(' ');
      const t = option.label.trim(), metrics = canvas.measureText(t);
      const h = parseFloat(style.lineHeight) || metrics.fontBoundingBoxAscent + metrics.fontBoundingBoxDescent;
      const x = r.left + parseFloat(style.borderLeftWidth) + parseFloat(style.paddingLeft);
      const w = Math.min(metrics.width, r.right - x - parseFloat(style.paddingRight));
      if (w > 0) rects.push({ t, nativeValue: true, x, y: r.top + (r.height - h) / 2, w, h });
    }
    for (const el of document.querySelectorAll('input,textarea')) {
      if (!el.matches(':placeholder-shown') || !el.placeholder || !visible(el)) continue;
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height || r.bottom < 0 || r.top > H || r.right < 0 || r.left > W) continue;
      const box = getComputedStyle(el), style = getComputedStyle(el, '::placeholder');
      canvas.font = [style.fontWeight, style.fontSize, style.fontFamily].join(' ');
      const h = parseFloat(style.lineHeight) || parseFloat(style.fontSize);
      const x = r.left + parseFloat(box.borderLeftWidth) + parseFloat(box.paddingLeft);
      const y = el.tagName === 'TEXTAREA' ? r.top + parseFloat(box.borderTopWidth) + parseFloat(box.paddingTop) : r.top + (r.height - h) / 2;
      const available = r.right - parseFloat(box.borderRightWidth) - parseFloat(box.paddingRight) - x;
      if (available > 0) rects.push({ t: el.placeholder, placeholder: true, x, y, w: Math.min(available, canvas.measureText(el.placeholder).width), h });
    }
    return rects;
  }, [W, H]);
}

function maskOf(rects) {
  const m = new Uint8Array(W * H);
  for (const r of rects) {
    const x0 = Math.max(0, Math.floor(r.x - PAD)), y0 = Math.max(0, Math.floor(r.y - PAD)), x1 = Math.min(W, Math.ceil(r.x + r.w + PAD)), y1 = Math.min(H, Math.ceil(r.y + r.h + PAD));
    if (x1 <= x0 || y1 <= y0) continue;
    for (let y = y0; y < y1; y++) m.fill(1, y * W + x0, y * W + x1);
  }
  return m;
}

async function shot(page, file) { if (process.env.RM) await page.evaluate(() => { for (const el of document.querySelectorAll('.marq.strip')) { const c = el.querySelectorAll('[data-strip-copy]'); if (c.length > 1) el.scrollLeft = c[1].offsetLeft - c[0].offsetLeft; } }).catch(() => {}); const buf = await page.screenshot({ clip: { x: 0, y: 0, width: W, height: H } }); fs.writeFileSync(file, buf); return buf; }
const raw = async buf => (await sharp(buf).removeAlpha().raw().toBuffer({ resolveWithObject: true })).data;

// Chromium's native input has no DOM range for its placeholder. On a flat input background
// compare the first painted glyph row in both screenshots, falling back to layout on other backgrounds.
function placeholderTop(rgb, box, width) {
  const x = Math.floor(box.x), y = Math.floor(box.y) - 2;
  const right = Math.min(W, Math.ceil(box.x + width)), bottom = Math.min(H, Math.ceil(box.y + box.h) + 2);
  if (x < 3 || y < 1 || right <= x || bottom <= y) return null;
  const ref = ((y * W) + x - 3) * 3;
  const contrast = (px, py) => {
    const k = (py * W + px) * 3;
    return Math.max(...[0, 1, 2].map(c => Math.abs(rgb[k + c] - rgb[ref + c])));
  };
  for (let py = y; py < bottom; py++) if (contrast(x - 3, py) > 8) return null;
  for (let py = y; py < bottom; py++) {
    let count = 0;
    for (let px = x; px < right; px++) if (contrast(px, py) > 32 && ++count >= 2) return py;
  }
  return null;
}

// A colored span can split a React heading while Flutter paints one RichText paragraph.
function alignHeadings(rects, flutter) {
  const combine = new Map();
  for (const id of new Set(rects.map(r => r.heading).filter(Boolean))) {
    const parts = rects.filter(r => r.heading === id);
    if (parts.length < 2) continue;
    const t = parts[0].paragraphText || parts.map(r => r.t).join(' ');
    const x = Math.min(...parts.map(r => r.x)), y = Math.min(...parts.map(r => r.y));
    const same = (u, v) => String(u).normalize('NFC').replace(/[\u200B\uFFFC]/g, '').replace(/\s+/g, ' ').trim() === String(v).normalize('NFC').replace(/\s+/g, ' ').trim();
    if (flutter.some(r => same(r.t, t) && Math.abs(r.y - y) < 20)) {
      combine.set(id, { t, x, y, w: Math.max(...parts.map(r => r.x + r.w)) - x, h: Math.max(...parts.map(r => r.y + r.h)) - y });
    }
  }
  return [...rects.filter(r => !combine.has(r.heading)), ...combine.values()];
}

// Inline spans split one React line into several DOM texts ("15" + "%", "Nivel" + "0" + "·" …) where Flutter paints the
// same words as one paragraph. Adjacent fragments on one line whose letters join into a Flutter text are compared as it.
function joinLineFragments(rects, flutter) {
  const norm = s => String(s).normalize('NFC').replace(/[\u200B\uFFFC]/g, '').replace(/\s+/g, ' ').trim();
  const bare = s => norm(s).replace(/\s+/g, '');
  const present = new Set(rects.map(r => norm(r.t)));
  const used = new Set(), joined = [];
  for (const f of flutter) {
    const target = bare(f.t);
    if (!target || present.has(norm(f.t))) continue;
    const mid = f.y + f.h / 2;
    const line = rects.filter(r => r.t && !used.has(r) && Math.abs(r.y + r.h / 2 - mid) < Math.max(6, f.h / 2) && r.x >= f.x - 12 && r.x < f.x + f.w + 4)
      .sort((p, q) => p.x - q.x);
    found: for (let i = 0; i < line.length; i++) {
      let acc = '';
      for (let j = i; j < line.length; j++) {
        if (j > i && line[j].x - (line[j - 1].x + line[j - 1].w) > 12) break;
        acc += bare(line[j].t);
        if (!target.startsWith(acc)) break;
        if (acc === target && j > i) {
          const parts = line.slice(i, j + 1);
          for (const q of parts) used.add(q);
          const x = parts[0].x, y = Math.min(...parts.map(q => q.y));
          joined.push({ t: f.t, x, y, w: Math.max(...parts.map(q => q.x + q.w)) - x, h: Math.max(...parts.map(q => q.y + q.h)) - y });
          break found;
        }
      }
    }
  }
  return [...rects.filter(r => !used.has(r)), ...joined];
}

function textDelta(a, b, reactImage, flutterImage) {
  // Flutter puts zero-width spaces between letters to break a long address anywhere (CSS break-all): same text.
  const norm = s => s.normalize('NFC').replace(/[\u200B\uFFFC]/g, '').replace(/\s+/g, ' ').trim();
  const pool = b.filter(x => x.t).map(x => ({ ...x, n: norm(x.t), used: false }));
  let matched = 0, unmatchedReact = 0, worst = 0, worstDy = 0; const bad = [], badDy = [], rOnly = [];
  for (const x of a.filter(x => x.t)) {
    const n = norm(x.t); let best = null;
    for (const c of pool) if (!c.used && c.n === n && (!best || Math.abs(c.y - x.y) + Math.abs(c.x - x.x) < Math.abs(best.y - x.y) + Math.abs(best.x - x.x))) best = c;
    if (!best) { unmatchedReact++; rOnly.push({ t: x.t.slice(0, 80), x: Math.round(x.x), y: Math.round(x.y) }); continue; }
    best.used = true; matched++;
    if (process.env.DUMP) console.log(`  ${x.t.slice(0,34).padEnd(34)} R(${x.x.toFixed(1)},${x.y.toFixed(1)} h${x.h.toFixed(1)})  dx ${(best.x-x.x).toFixed(1).padStart(6)} dy ${(best.y-x.y).toFixed(1).padStart(6)} dh ${(best.h-x.h).toFixed(1)}`);
    let deltaY = best.y - x.y;
    if (x.placeholder || x.nativeValue) {
      const visibleWidth = Math.min(x.w, best.w);
      const reactTop = placeholderTop(reactImage, x, visibleWidth), flutterTop = placeholderTop(flutterImage, best, visibleWidth);
      if (reactTop !== null && flutterTop !== null) deltaY = flutterTop - reactTop;
    }
    const d = Math.max(Math.abs(best.x - x.x), Math.abs(deltaY)); worst = Math.max(worst, d);
    const dy = Math.abs(deltaY); worstDy = Math.max(worstDy, dy); if (dy > 2) badDy.push({ t: x.t.slice(0, 40), dx: +(best.x - x.x).toFixed(1), dy: +deltaY.toFixed(1), y: Math.round(x.y) });
    if (d > 2) bad.push({ t: x.t.slice(0, 40), dx: +(best.x - x.x).toFixed(1), dy: +deltaY.toFixed(1) });
  }
  return { reactTexts: a.filter(x => x.t).length, flutterTexts: pool.length, matched, unmatchedReact, unmatchedFlutter: pool.filter(c => !c.used).length, worstShift: +worst.toFixed(1), over2px: bad.length, over2dy: badDy.length, worstDy: +worstDy.toFixed(1), samples: badDy.slice(0, 14), rOnly: rOnly.slice(0, 50), fOnly: pool.filter(c => !c.used).slice(0, 50).map(c => ({ t: c.t.slice(0, 80), x: Math.round(c.x), y: Math.round(c.y) })) };
}

async function openReact(page, p) {
  // The web banner is a first-visit prompt Flutter does not have; settle it so both screens are in the same state.
  await page.addInitScript(() => { try { localStorage.setItem('cookie_consent', 'necessary'); localStorage.setItem('cookie_preferences', JSON.stringify({ necessary: true, analytics: false, marketing: false })); } catch {} });
  const response = await gotoReact(page, REACT + reactPath(p));
  // A record that is gone (an archived event, an unknown document) is a screen too: both apps show "not found".
  if (!response?.ok() && response?.status() !== 404) throw new Error('React navigation returned HTTP ' + response?.status());
  await page.addStyleTag({ content: 'nextjs-portal{display:none!important}' });
  await page.waitForLoadState('networkidle', { timeout: 15000 }).catch(() => {});
  await page.waitForTimeout(2500);
  // One-time "Nivel Nou" modal (consumed server-side by whichever app opens first): dismiss it.
  const cont = page.locator('dialog[open], [role=dialog]').getByRole('button', { name: 'Continuă', exact: true });
  if (await cont.count()) { await cont.first().click().catch(() => {}); await page.mouse.move(1, 1); await page.waitForTimeout(1500); }
  return page;
}
async function openFlutter(page, p) {
  await page.addInitScript(() => { try { localStorage.setItem('flutter.cvisor_lang', 'ro'); } catch {} });
  const response = await page.goto(FLUTTER + '/#' + p, { waitUntil: 'load', timeout: 60000 });
  if (!response?.ok()) throw new Error('Flutter navigation returned HTTP ' + response?.status());
  await page.waitForFunction(() => typeof window.cvisorTexts === 'function', null, { timeout: 45000 });
  let last = '', same = 0;
  for (let n = 0; n < 40 && same < 5; n++) { await page.waitForTimeout(500); const now = await page.evaluate(() => window.cvisorTexts()); same = now === last ? same + 1 : 0; last = now; }
  return page;
}

// Hold slide three through both screenshot and text collection, using the carousel's own pause gesture.
async function holdCreditSlide(page, flutter) {
  const onThird = isFlutter => isFlutter
    ? JSON.parse(window.cvisorTexts()).some(t => t.t.endsWith("3/5"))
    : document.querySelector('.paper-story .num')?.textContent === '3/5';
  await page.waitForFunction(onThird, flutter, { timeout: 20000 });
  await page.mouse.move(10, 85);
  await page.mouse.down();
  if (!await page.evaluate(onThird, flutter)) throw new Error('Credit story advanced before it was paused');
}

const roles = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(R);
const only = process.env.ONLY ? process.env.ONLY.split(',') : null;
fs.mkdirSync(out + '/' + (process.env.SHOTS||'shots'), { recursive: true });
const browser = await chromium.launch({ headless: true });
const results = [];
try {
  for (const role of roles) {
    const mk = () => browser.newContext({ viewport: { width: W, height: H }, deviceScaleFactor: 1, locale: 'ro-RO', timezoneId: 'Europe/Bucharest', ...(process.env.RM ? { reducedMotion: 'reduce' } : {}) });
    const rc = await mk(), fc = await mk();
    if (acct[role]) { await login(rc, REACT, role); await login(fc, FLUTTER, role); }
    const todo = R[role].filter(p => !only || only.includes(p));
    let done = 0; const tick = () => fs.writeFileSync(`${out}/${process.env.RES || 'parity-results'}.${role}.progress.json`, JSON.stringify({ role, done, total: todo.length, started: STARTED, now: Date.now() }));
    tick();
    const sinks = [rc, fc].map(c => { const s = { api: [], errors: [] };
      const api = u => { const x = new URL(u); return x.pathname.startsWith('/api/') ? x : null; };
      c.on('response', async r => { const u = api(r.url()); if (!u) return; const e = { m: r.request().method(), p: u.pathname + u.search, s: r.status() }; s.api.push(e); if (e.s >= 400) e.body = (await r.text().catch(() => '')).slice(0, 200); });
      c.on('requestfailed', r => { const u = api(r.url()); if (u) s.api.push({ m: r.method(), p: u.pathname + u.search, s: 0, body: r.failure()?.errorText }); });
      c.on('console', m => { if (m.type() === 'error' || /exception|unhandled|overflowed/i.test(m.text())) s.errors.push(m.text().slice(0, 240)); });
      c.on('weberror', e => s.errors.push('pageerror ' + String(e.error()).slice(0, 240)));
      return s; });
    for (const p of todo) {
      for (const s of sinks) { s.api.length = 0; s.errors.length = 0; }
      const id = slug(role, p), row = { role, route: p, id };
      let rp, fp;
      try {
        rp = await rc.newPage();
        fp = await fc.newPage();
        if (p === '/app/checkin') {
          // Confirm both real API calls succeed, then paint the same synthetic payload. Real passes rotate per request.
          const payload = '12.1924992000.' + 'ParityExample0'.repeat(4).slice(0,43);
          const now = new Date();
          await Promise.all([rp,fp].map(page => page.clock.setFixedTime(now)));
          for (const page of [rp,fp]) await page.route('**/api/cv/checkin-pass', async route => {
            const response = await route.fetch();
            if (!response.ok()) return route.fulfill({response});
            const data = await response.json();
            return route.fulfill({response, json:{...data, token:payload, expires_at:new Date(+now + data.ttl_seconds*1000).toISOString()}});
          });
        }
        await openReact(rp, p);
        if (p === '/app/credits/cum') await holdCreditSlide(rp, false);
        await openFlutter(fp, p);
        if (p === '/app/credits/cum') await holdCreditSlide(fp, true);
        row.reactUrl = new URL(rp.url()).pathname + new URL(rp.url()).search;
        const rb = await shot(rp, `${out}/${process.env.SHOTS||'shots'}/${id}.react.png`);
        const fb = await shot(fp, `${out}/${process.env.SHOTS||'shots'}/${id}.flutter.png`);
        const [ra, fa] = [await raw(rb), await raw(fb)];
        const rt = await reactTexts(rp);
        const ft = JSON.parse(await fp.evaluate(() => window.cvisorTexts())).filter(r => r.w > 0 && r.h > 0 && r.x < W && r.y < H && r.x + r.w > 0 && r.y + r.h > 0);
        const mask = maskOf([...rt, ...ft]);
        let diff = 0, diffOut = 0, outside = 0; const heat = Buffer.alloc(W * H * 3);
        for (let i = 0; i < W * H; i++) {
          const d = Math.max(Math.abs(ra[i * 3] - fa[i * 3]), Math.abs(ra[i * 3 + 1] - fa[i * 3 + 1]), Math.abs(ra[i * 3 + 2] - fa[i * 3 + 2]));
          const bad = d > PIXEL_TOL; if (!mask[i]) outside++;
          if (bad) { diff++; if (!mask[i]) diffOut++; }
          heat[i * 3] = bad ? (mask[i] ? 255 : 255) : ra[i * 3] >> 1 | 0x40; heat[i * 3 + 1] = bad ? (mask[i] ? 160 : 0) : ra[i * 3 + 1] >> 1 | 0x40; heat[i * 3 + 2] = bad ? 0 : ra[i * 3 + 2] >> 1 | 0x40;
        }
        const outsideTextPct = outside ? 100 * diffOut / outside : 0;
        Object.assign(row, { totalPct: +(100 * diff / (W * H)).toFixed(2), outsideTextPct: +outsideTextPct.toFixed(2), maskedPct: +(100 * (1 - outside / (W * H))).toFixed(1), text: textDelta(joinLineFragments(alignHeadings(rt, ft), ft), ft, ra, fa) });
        const pageWidth = page => page.evaluate(() => document.documentElement.scrollWidth);
        const [reactWidth, flutterWidth] = await Promise.all([pageWidth(rp), pageWidth(fp)]);
        row.pageWidth = { react: reactWidth, flutter: flutterWidth };
        row.visualPass = reactWidth <= W && flutterWidth <= W && outsideTextPct <= 1.5 &&
          row.text.over2px === 0 && row.text.unmatchedReact === 0 && row.text.unmatchedFlutter === 0;
        if (!row.visualPass) await sharp(heat, { raw: { width: W, height: H, channels: 3 } }).png().toFile(`${out}/${process.env.SHOTS||'shots'}/${id}.diff.png`);
      } catch (e) { row.error = String(e.message).split('\n')[0]; }
      finally {
        const network = sink => ({ api: [...sink.api], errors: [...sink.errors] });
        row.net = { react: network(sinks[0]), flutter: network(sinks[1]) };
        row.networkPass = sinks.every(sink => !sink.errors.length && sink.api.every(call => call.s >= 200 && call.s < 400));
        await rp?.close();
        await fp?.close();
      }
      results.push(row); done++; tick();
      console.log(role.padEnd(12), p.padEnd(48), row.error ? 'ERR ' + row.error : `out ${String(row.outsideTextPct).padStart(5)}%  tot ${String(row.totalPct).padStart(5)}%  txt ${row.text.matched}/${row.text.reactTexts} max x/y ${row.text.worstShift}px  >2px:${row.text.over2px}  visual:${row.visualPass} network:${row.networkPass}`);
      fs.writeFileSync(`${out}/${process.env.RES||'parity-results'}.${process.argv[2] || 'all'}.json`, JSON.stringify(results, null, 1));
    }
    await rc.close(); await fc.close();
  }
} finally { await browser.close(); }
if (!results.length || results.some(row => !row.visualPass || !row.networkPass)) process.exitCode = 1;

