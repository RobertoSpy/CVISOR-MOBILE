// Refresh the local Claude atlas without deleting captures or touching the remote Claude artifact.
// node mobile/tool/update-atlas.mjs [path/to/atlas4]
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import { sourceFingerprint } from './source-fingerprint.mjs';

const repo = fileURLToPath(new URL('../../', import.meta.url));
const output = path.join(repo, '.atlas-publish');
const indexFile = path.join(output, 'index.html');
let html = fs.readFileSync(indexFile, 'utf8');
const start = html.indexOf('const D=') + 8;
let end = start, depth = 0, quoted = false, escaped = false;
for (; end < html.length; end++) {
  const c = html[end];
  if (quoted) { if (escaped) escaped = false; else if (c === '\\') escaped = true; else if (c === '"') quoted = false; }
  else if (c === '"') quoted = true;
  else if (c === '{' || c === '[') depth++;
  else if (c === '}' || c === ']') { depth--; if (depth === 0) { end++; break; } }
}
if (start < 8 || depth !== 0) throw new Error('Unrecognized atlas data boundary; index was not changed.');
let data;
try { data = JSON.parse(html.slice(start, end)); } catch { throw new Error('Invalid atlas JSON; index was not changed.'); }
const now = new Date().toISOString();
const escape = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
function write(relative, value) { fs.mkdirSync(path.dirname(path.join(output, relative)), { recursive: true }); fs.writeFileSync(path.join(output, relative), value); }
let refreshed = 0;
const snapshotRoot = process.argv[2] && path.resolve(process.argv[2]);
if (snapshotRoot) {
  const sharp = createRequire(path.join(repo, 'backend/package.json'))('sharp');
  const assets = new Map();
  for (const file of fs.readdirSync(path.join(snapshotRoot, 'assets'))) {
    const content = fs.readFileSync(path.join(snapshotRoot, 'assets', file));
    assets.set(file, crypto.createHash('md5').update(content).digest('hex').slice(0, 14) + path.extname(file));
  }
  const rename = text => text.replace(/[a-f0-9]{14}\.[a-z0-9]+/g, name => assets.get(name) || name);
  for (const [file, name] of assets) {
    const source = path.join(snapshotRoot, 'assets', file);
    write('assets/' + name, file.endsWith('.css') ? rename(fs.readFileSync(source, 'utf8')) : fs.readFileSync(source));
  }
  const parts = path.join(snapshotRoot, 'parts');
  const records = new Map();
  const files = fs.readdirSync(parts).filter(f => f.endsWith('.json')).sort((a, b) => fs.statSync(path.join(parts, a)).mtimeMs - fs.statSync(path.join(parts, b)).mtimeMs);
  for (const file of files) for (const row of JSON.parse(fs.readFileSync(path.join(parts, file), 'utf8'))) if (!row.error) records.set(row.name, row);
  const redact = value => String(value || '').replace(/([?#&](?:k|token|access_token|scan_key)=)[^&#]+/gi, '$1[redacted]');
  for (const r of records.values()) {
    if (!/^[\w-]+$/.test(r.name)) continue;
    const source = path.join(snapshotRoot, 'pages', r.name + '.html');
    const image = path.join(snapshotRoot, 'ref', r.name + '.png');
    if (!fs.existsSync(source) || !fs.existsSync(image)) continue;
    let page = rename(fs.readFileSync(source, 'utf8'));
    const scripts = ['atlas-site.js', 'atlas-frame.js'].map(name => path.join(path.dirname(snapshotRoot), name));
    const bridge = scripts.filter(p => fs.existsSync(p)).map(p => '<script>' + fs.readFileSync(p, 'utf8').replace(/<\/script/gi, '<\\/script') + '</script>').join('');
    page = page.replace(/<\/body>/i, () => bridge + '</body>');
    write(`pages/${r.name}.html`, page);
    await sharp(image).resize({ width: 260 }).jpeg({ quality: 72 }).toFile(path.join(output, 'thumbs', r.name + '.jpg'));
    const record = { g: r.group, acc: r.acc, route: redact(r.route), fin: redact(r.finalUrl), label: r.label, name: r.name, alias: !!r.alias,
      api: r.api || [], rm: r.removed || [], h: r.h || [], seg: r.seg || [], segActive: r.segActive ?? -1, segIndex: r.segIndex ?? null,
      tab: r.tabbar || [], tabOn: r.tabActive || '', top: r.top, height: r.height, variantOf: r.variantOf || null, state: !!r.state,
      base: r.base || null, trigger: r.trigger || null, verify: null, capturedAt: fs.statSync(source).mtime.toISOString() };
    const at = data.screens.findIndex(s => s.name === r.name);
    if (at >= 0) data.screens[at] = record; else data.screens.push(record);
    refreshed++;
  }
}
const routesSource = fs.readFileSync(path.join(repo, 'mobile/lib/features/routes.dart'), 'utf8');
const routes = [...routesSource.matchAll(/const (appPaths|publicPaths) = \[([\s\S]*?)\];/g)].flatMap(m => [...m[2].matchAll(/'([^']+)'/g)].map(x => ({ path: x[1], group: m[1] === 'appPaths' ? x[1].split('/')[1] : 'public' })));
routes.unshift({ path: '/', group: 'public' });
const evidencePath = path.join(repo, 'mobile/verification/checks.json');
const evidence = fs.existsSync(evidencePath) ? JSON.parse(fs.readFileSync(evidencePath, 'utf8')) : {};
const resultsPath = path.join(repo, 'mobile/tests/ui/test-results/results.json');
const ui = fs.existsSync(resultsPath) ? JSON.parse(fs.readFileSync(resultsPath, 'utf8')) : null;
const currentFingerprint = sourceFingerprint();
const screenshots = [
  ['landing.png', 'landing', '/', 'Pagina principală', 'vizitator'],
  ['faculty-public.png', 'faculty', '/faculty-public/test-faculty', 'Profil facultate · public', 'vizitator'],
  ['official-save-error.png', 'official_error', '/admin/profile', 'Profil oficial · eroare la salvare', 'adm'],
  ['profile-crop.png', 'profile_crop', '/app/profile', 'Profil student · decupare fotografie', 'stu'],
  ['personal-data-preview.png', 'export_data', '/settings/export', 'Export date personale · PDF', 'stu'],
  ['cv-preview.png', 'export_cv', '/app/cv/preview', 'CV · preview PDF', 'stu'],
  ['organization-preview.png', 'export_organization', '/organization/raport', 'Raport organizație · PDF', 'org'],
  ['partner-preview.png', 'export_partner', '/partener', 'Raport partener · PDF', 'vizitator'],
  ['admin-rewards-preview.png', 'export_rewards', '/admin/rewards', 'Raport recompense · PDF', 'adm'],
  ['uploaded-cv-preview.png', 'export_uploaded_cv', '/organization/opportunities/1/participants', 'CV privat · preview autentificat', 'org'],
  ['organization-register.png', 'organization_register', '/organization/registru-voluntari', 'Registru · contract trimis', 'org'],
  ['google-signin.png', 'google_signin', '/register', 'Autentificare Google', 'vizitator'],
  ['landing-hero-motion.png', 'landing_hero_motion', '/', 'Landing · tunel și vizor', 'vizitator'],
  ['landing-how-motion.png', 'landing_how_motion', '/', 'Landing · eveniment în CV', 'vizitator'],
  ['landing-reduced-motion.png', 'landing_reduced_motion', '/', 'Landing · mișcare redusă', 'vizitator'],
];
// Playwright directory hashes change when a test name changes: identify the known screenshot by name.
function findScreenshot(name, dir = path.dirname(resultsPath)) {
  if (!fs.existsSync(dir)) return null;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    if (entry.name.startsWith('.')) continue;
    const file = path.join(dir, entry.name);
    if (entry.isDirectory()) { const found = findScreenshot(name, file); if (found) return found; }
    else if (entry.name === name) return file;
  }
  return null;
}
let currentScreenshots = 0;
data.screens = data.screens.filter(s => s.g !== 'flutter_current');
for (const [relative, id, route, label, acc] of screenshots) {
  const file = findScreenshot(path.basename(relative));
  if (!file) continue;
  const name = 'current_flutter_' + id;
  const capturedAt = fs.statSync(file).mtime.toISOString();
  write(`assets/${name}.png`, fs.readFileSync(file));
  const sharp = createRequire(path.join(repo, 'backend/package.json'))('sharp');
  await sharp(file).resize({ width: 260 }).jpeg({ quality: 72 }).toFile(path.join(output, 'thumbs', name + '.jpg'));
  write(`pages/${name}.html`, `<!doctype html><html lang="ro"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${escape(label)}</title><style>body{margin:0;background:#f3f6fb;color:#132a63;font:13px/1.5 system-ui}img{display:block;width:390px;max-width:100%;height:auto}p{padding:12px;margin:0;background:white}</style><body><img src="../assets/${name}.png" alt="${escape(label)}"><p>Flutter · ${escape(capturedAt)}<br>Captură dintr-un test UI cu API simulat. Verifică fluxul testat; nu este o măsurătoare de paritate vizuală cu React.</p></body></html>`);
  const record = { g: 'flutter_current', acc, route, fin: route, label, name, alias: false, api: [], rm: [], h: [], seg: [], segActive: -1, segIndex: null, tab: [], tabOn: '', top: 0, height: 980, variantOf: null, state: false, base: null, trigger: null, verify: null, capturedAt };
  const at = data.screens.findIndex(s => s.name === name);
  if (at >= 0) data.screens[at] = record; else data.screens.push(record);
  currentScreenshots++;
}
if (currentScreenshots && !data.groups.some(g => g.id === 'flutter_current')) data.groups.push({ id: 'flutter_current', l: 'Flutter · curent', d: 'Capturi din testele UI curente, cu API simulat. Nu sunt măsurători de paritate cu React.' });
if (!currentScreenshots) data.groups = data.groups.filter(g => g.id !== 'flutter_current');
const status = {
  updatedAt: now, routes, checks: evidence, ui: ui?.stats ?? null, sourceFingerprint: currentFingerprint,
  checksMatchCurrentSource: evidence.sourceFingerprint === currentFingerprint, currentScreenshots,
  boundaries: ['Paritatea vizuală sub 1,5% nu este demonstrată pentru toate ecranele.', 'Animațiile de scroll ale landingului mai trebuie completate.', 'Capturile React au data lor de captură; nu sunt un server React live.', 'Camera, uploadurile reale și distribuirea fișierelor necesită verificare pe dispozitiv. Notificările push native nu sunt implementate.', 'iOS nu a fost compilat sau testat pe acest calculator Windows. APK-ul verificat este un build debug.', 'Editorul Claude nu este accesibil în această sesiune. Acesta este atlasul local actualizat.'],
};
if (evidence.mobileAudit) {
  status.mobileAudit = evidence.mobileAudit;
  status.boundaries = evidence.mobileAudit.findings.map(f => f.issue);
  status.boundaries.push('Capturile React au data lor de captură. Editorul artefactului Claude nu este accesibil; acesta este atlasul local.');
}
if (evidence.sourceFingerprint && !status.checksMatchCurrentSource) status.boundaries.unshift('Sursele s-au schimbat după verificările salvate. Rerulează verificările înainte de a considera rezultatele curente.');
status.boundaries.push('Identitățile Google Play/Apple nu sunt încă create. Asocierile site–aplicație și semnarea sunt pregătite prin variabile; activarea și verificarea pe dispozitiv urmează după completarea lor. Politica CORS pentru CDN este pregătită, fără modificarea bucketului de producție.');
data.notes = (data.notes || []).filter(note => !note.startsWith('Actualizare Flutter:'));
data.notes.unshift(`Actualizare Flutter: ${now}. Vezi „Stare implementare” pentru verificările curente și limitele cunoscute. Capturile și diferențele Flutter mai vechi sunt istorice și nu validează buildul curent.`);
data.built = new Date().toLocaleString('ro-RO', { timeZone: 'Europe/Bucharest' });
const flutter = data.groups.find(g => g.id === 'flutter');
if (flutter) flutter.d = 'Comparații istorice Flutter/React. Starea buildului curent este în „Stare implementare”; paritatea integrală nu este încă validată.';
html = html.slice(0, start) + JSON.stringify(data).replace(/<\/script/gi, '<\\/script') + html.slice(end);
if (!html.includes('id="implementation-status"')) html = html.replace('</body>', '<a id="implementation-status" href="status.html" style="position:fixed;right:14px;bottom:14px;z-index:99999;background:#132a63;color:white;padding:12px 16px;border-radius:14px;font:600 13px system-ui;text-decoration:none">Stare implementare ↗</a></body>');
fs.writeFileSync(indexFile, html);
write('status.json', JSON.stringify(status, null, 2));
function checkRow(label, value, complete) {
  return `<div style="margin:16px 0"><div style="display:flex;justify-content:space-between;gap:16px"><b>${escape(label)}</b><span style="color:${complete ? '#047857' : '#92400e'}">${escape(value)}</span></div><div style="height:5px;border-radius:99px;background:#e2e8f0;margin-top:8px"><div style="height:5px;border-radius:99px;background:#10b981;width:${complete ? 100 : 0}%"></div></div></div>`;
}
const fresh = status.checksMatchCurrentSource;
const checksMarkup = `<section><h2>Verificări curente</h2>${evidence.mobileAudit ? `<p style="color:#92400e"><b>Implementarea mobile nu este încă finalizată integral.</b> Auditul a găsit ${evidence.mobileAudit.reactRoutes} rute React mapate și ${evidence.mobileAudit.navigationVisits} navigări cu API simulat. Aceste verificări nu certifică toate acțiunile sau paritatea vizuală.</p>` : ''}${fresh ? '<p>Rezultatele corespund surselor curente.</p>' : '<p style="color:#92400e">Sursele curente necesită verificări actualizate.</p>'}
  ${checkRow('Analiză Dart', fresh && evidence.analyze?.exitCode === 0 ? 'Fără probleme' : 'De actualizat', fresh && evidence.analyze?.exitCode === 0)}
  ${checkRow('Teste Flutter', fresh && evidence.flutterTests?.exitCode === 0 ? `${evidence.flutterTests.passed}/${evidence.flutterTests.passed} trecute` : 'De actualizat', fresh && evidence.flutterTests?.exitCode === 0)}
  ${checkRow('Teste UI · API simulat', status.ui ? `${status.ui.expected} trecute · ${status.ui.unexpected} eșuate · ${status.ui.skipped} omise` : 'Nerulate', fresh && !!status.ui && status.ui.unexpected === 0 && status.ui.skipped === 0)}
  ${checkRow('Build web', fresh && evidence.web?.exitCode === 0 ? 'Compilat' : 'De actualizat', fresh && evidence.web?.exitCode === 0)}
  ${checkRow('Build Android debug', fresh && evidence.android?.exitCode === 0 ? 'APK generat' : 'De actualizat', fresh && evidence.android?.exitCode === 0)}
  ${checkRow('iOS · macOS CI', evidence.ios?.sourceMatchesCurrent && evidence.ios.conclusion === 'success' ? 'Build, pornire și test nativ trecute în simulator' : 'De actualizat', evidence.ios?.sourceMatchesCurrent && evidence.ios.conclusion === 'success')}
  ${checkRow('Google · credențiale server', evidence.googleCredentials?.credentialsAccepted ? 'Pereche ID/secret acceptată de Google · cont real netestat' : 'De verificat', !!evidence.googleCredentials?.credentialsAccepted)}
  ${checkRow('Google și contracte · teste backend', evidence.mobileAudit?.backendTests ? `${evidence.mobileAudit.backendTests} teste trecute` : 'De actualizat', fresh && !!evidence.mobileAudit?.backendTests)}
  ${checkRow('Build Flutter web · configurație producție', evidence.production?.localWebBuild ? 'Compilat pentru /mobile/ · fără VERIFY' : 'De actualizat', fresh && !!evidence.production?.localWebBuild)}
  ${checkRow('Mostre PDF / QR', evidence.exports ? `${evidence.exports.pdfSamples.length} PDF-uri validate · ${evidence.exports.qrDecoded.length} QR-uri decodate` : 'De actualizat', fresh && !!evidence.exports)}
  ${checkRow('Producție web · Docker / Nginx', evidence.production?.currentSourceVerified ? 'Imagine actuală · smoke local trecut · fără publicare' : 'Verificare anterioară · vezi timestampul din raport', fresh && evidence.production?.currentSourceVerified === true)}
  ${evidence.ios?.url ? `<p><a href="${escape(evidence.ios.url)}">Vezi rularea iOS pe GitHub Actions</a></p>` : ''}
  <p>${routes.length} rute de conținut în manifest · ${currentScreenshots} capturi Flutter curente. Aceste numere nu reprezintă acoperirea tuturor stărilor UI sau paritatea vizuală.</p>
  ${evidence.mobileAudit?.implemented ? `<h3>Implementat în această revizie</h3><ul>${evidence.mobileAudit.implemented.map(x=>'<li>'+escape(x)+'</li>').join('')}</ul>` : ''}
  <details><summary>Detalii tehnice și amprenta surselor</summary><pre style="white-space:pre-wrap;overflow-wrap:anywhere">${escape(JSON.stringify({ checks: evidence, ui: status.ui }, null, 2))}</pre></details></section>`;
write('status.html', `<!doctype html><html lang="ro"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>CVISOR · Stare Flutter</title><style>body{margin:0;background:#f3f6fb;color:#132a63;font:16px/1.6 system-ui}main{max-width:1050px;margin:auto;padding:28px 20px}a{color:#1d4ed8}h1{font-size:36px;line-height:1.1}section{background:white;border-radius:20px;padding:22px;margin:20px 0}table{border-collapse:collapse;width:100%}td,th{text-align:left;border-bottom:1px solid #dde8ff;padding:10px;overflow-wrap:anywhere}code{font-size:13px}iframe{width:390px;max-width:100%;height:844px;border:1px solid #c4d9ff;border-radius:22px;background:white}</style><main><a href="index.html">← Atlas React</a><h1>Flutter · starea verificată</h1><p>Actualizat: ${escape(now)}. ${routes.length} rute de conținut în manifest, inclusiv redirecturi. Înregistrarea rutelor nu dovedește finalizarea tuturor stărilor și acțiunilor.</p>${checksMarkup}<section><h2>Componente comune</h2><p>Shell și navigare pe rol; formulare și liste de profil; previzualizări; pagină publică; document CV; upload media; API și sesiune. Datele și contractele rămân în adaptoarele rolurilor.</p></section><section><h2>De verificat în continuare</h2><ul>${status.boundaries.map(x => '<li>' + escape(x) + '</li>').join('')}</ul></section><section><h2>Buildul Flutter actual</h2><p>Alege ruta. Autentificarea folosește backendul configurat al serverului local.</p><select id="route">${routes.map(r => `<option value="${escape(r.path.replace(/:id/g, '1').replace(/:slug/g, 'test').replace(/:uuid/g, 'test').replace(/:oras/g, 'iasi').replace(/:domain/g, 'test-university').replace(/:ref/g, 'test-faculty').replace(/:oppId/g, '1').replace(/:code/g, 'test'))}">${escape(r.path)}</option>`).join('')}</select><p><a id="direct" href="/flutter/#/" target="_blank">Deschide separat ↗</a></p><iframe title="Flutter curent" src="/flutter/#/" id="preview"></iframe></section><section><h2>Manifest rute</h2><table><tr><th>Grup</th><th>Rută</th></tr>${routes.map(r => `<tr><td>${escape(r.group)}</td><td><code>${escape(r.path)}</code></td></tr>`).join('')}</table></section><script>document.querySelector('#route').onchange=e=>{let url='/flutter/#'+e.target.value;document.querySelector('#preview').src=url;document.querySelector('#direct').href=url};</script></main></html>`);
console.log(JSON.stringify({ updatedAt: now, refreshedReactCaptures: refreshed, currentScreenshots, totalScreens: data.screens.length, contentRoutes: routes.length, checksMatchCurrentSource: status.checksMatchCurrentSource, ui: status.ui, output }));
