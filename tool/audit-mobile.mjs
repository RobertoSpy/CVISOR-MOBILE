// Reconcile current local evidence without re-dating older production/store checks.
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { routeCatalog, appRoutes, publicRoutes, authRoutes } from './route-catalog.mjs';
import { sourceFingerprint } from './source-fingerprint.mjs';

const root = fileURLToPath(new URL('../', import.meta.url));
const read = p => fs.readFileSync(path.join(root, p), 'utf8');
const json = p => JSON.parse(read(p));
const sha = p => crypto.createHash('sha256').update(fs.readFileSync(path.join(root, p))).digest('hex');
const modified = p => fs.statSync(path.join(root, p)).mtime.toISOString();
const now = new Date().toISOString();
const optionalJson = p => fs.existsSync(path.join(root,p)) ? json(p) : null;
const iosRequest = optionalJson('verification/ios-ci-request.json');
const iosResult = optionalJson('verification/ios-ci.json');
const ios = iosResult && {...iosResult,sourceMatchesCurrent:!!iosRequest && iosRequest.files.every(f=>{
  const file=path.join(root,'..',f.file);
  return fs.existsSync(file) && crypto.createHash('sha256').update(fs.readFileSync(file)).digest('hex')===f.sha256;
})};
const googleRuntime = optionalJson('verification/google-runtime.json');
const googleCredentials = optionalJson('verification/google-credentials.json');
const googleProduction = optionalJson('verification/google-production.json');
const currentRun = json('verification/current-run.json');
if (!currentRun.complete || currentRun.sourceFingerprint !== sourceFingerprint() || currentRun.steps.some(s=>s.exitCode!==0)) throw new Error('Current source checks/builds have not completed.');
const routes = routeCatalog();
const ui = json('tests/ui/test-results/results.json');
const passed = Number(/\+(\d+): All tests passed!/.exec(read('verification/flutter-tests.log'))?.[1]);
if (!passed || !read('verification/analyze-current.log').includes('No issues found!')) throw new Error('Current Dart checks are missing.');
if (ui.stats.unexpected || ui.stats.skipped || ui.stats.flaky || ui.errors.length) throw new Error('UI suite did not fully pass.');
const reports = [];
function walk(dir) {
  for (const item of fs.readdirSync(dir, {withFileTypes:true})) {
    const file = path.join(dir,item.name);
    if (item.isDirectory()) walk(file);
    else if (/^routes-.*\.json$/.test(item.name)) reports.push(JSON.parse(fs.readFileSync(file,'utf8')));
  }
}
walk(path.join(root,'tests/ui/test-results'));
const settings = appRoutes.filter(p => p.startsWith('/settings'));
const expectedVisits = publicRoutes.length + authRoutes.length + appRoutes.length - settings.length + 4 * settings.length;
const rows = reports.flatMap(group => group.rows.map(row => ({role:group.role,...row})));
if (reports.length !== 5 || rows.length !== expectedVisits) throw new Error('Incomplete role route audit.');
// Each alias also redirects in its corresponding React page.tsx.
const redirects = {
  '/voluntariat':'/evenimente',
  '/app/rewards':'/app/credits',
  '/app/organizations':'/app/opportunities?view=orgs',
  '/organization/applications':'/organization/opportunities',
  '/organization/explore':'/organization/opportunities?view=explore',
  '/organization/profile/edit':'/organization/profile',
};
const unexpectedDestinations = rows.filter(row => (row.resolved || '/') !== (redirects[row.opened] || row.opened));
if (rows.some(r => r.placeholder || r.scriptErrors.length) || unexpectedDestinations.length) throw new Error('Route navigation errors: '+JSON.stringify(unexpectedDestinations));
const pdf = json('verification/exports/inspection.json');
const qr = json('verification/exports/qr-inspection.json');
if (pdf.length < 12 || qr.length !== 3) throw new Error('Export inspection incomplete.');
for (const [log, marker] of [['web-build-current.log','Built build'],['android-build-current.log','Built build']]) {
  if (!read('verification/'+log).includes(marker)) throw new Error('Current build log missing: '+log);
}
const findings = [
  {id:'native-push',status:'missing',issue:'Notificările push native nu sunt implementate; comutatorul este dezactivat.',source:'mobile/lib/features/settings/settings_home.dart:125'},
  {id:'google-live-oauth',status:googleCredentials?.credentialsAccepted ? 'server-credentials-validated-awaiting-account-and-platforms' : 'awaiting-oauth-configuration-and-device-verification',issue:googleCredentials?.credentialsAccepted ? 'Perechea client ID/secret a fost verificată direct la Google cu un cod invalid și un secret greșit de control. Backendul local pornește OAuth și refuză tokenurile native invalide. Producția nu expune încă providerul nativ și necesită deployul backendului actual. Loginul cu un cont real și clienții OAuth Android/iOS rămân de verificat.' : 'Google Sign-In este integrat. Loginul cu un cont real și clienții OAuth Android/iOS rămân de verificat.',source:'mobile/PRODUCTION.md'},
  {id:'visual-parity',status:'unverified',issue:'Nu există o comparație curentă pentru fiecare pagină, rol și stare care să demonstreze diferență vizuală sub 1,5%. Capturile din atlas nu dovedesc acest prag.'},
  {id:'native-hardware-ios',status:ios?.sourceMatchesCurrent && ios.conclusion==='success' ? 'simulator-passed-physical-hardware-unverified' : 'unverified',issue:ios?.sourceMatchesCurrent && ios.conclusion==='success' ? 'iOS a trecut pe macOS CI: build, pornire în simulator, Keychain, API public real și navigare login. Camera, uploadurile, partajarea, imprimanta și dispozitivele fizice rămân neverificate.' : 'Camera, uploadurile, partajarea, imprimanta și dispozitivele fizice rămân neverificate.'},
  {id:'store-identities',status:'awaiting-user-planned-external-setup',issue:'Configurațiile și variabilele sunt pregătite. Semnarea release, certificatele, Apple Team ID și activarea App Links/Universal Links așteaptă viitoarele identități de magazin, conform deciziei utilizatorului.',source:'mobile/PRODUCTION.md'},
  {id:'production-infrastructure',status:'prepared-not-deployed',issue:'Deployul real și politica CORS a bucketului CDN nu au fost aplicate. Verificarea locală Docker/Nginx din checks.json are propriul timestamp; acest audit nu o redatează.',source:'mobile/PRODUCTION.md'},
];
const evidence = json('verification/checks.json');
const backendPassed = Number(/Tests:\s+(\d+) passed/.exec(read('verification/backend-feature-tests.log'))?.[1]);
if (!backendPassed) throw new Error('Backend feature checks missing.');
const implemented = [
  'Observatorul UI exclude paginile păstrate în afara ecranului și elementele complet transparente; auditul rutelor așteaptă terminarea tranziției Cupertino înaintea capturării destinației.',
  'Reverificare registru: reîncărcarea formularului după o eroare funcționează; editarea păstrează rolul și departamentul ciornei; orele cu virgulă sunt trimise numeric (12,5 devine 12.5). Trei scenarii UI au reprodus problemele înaintea remedierii.',
  'Google Sign-In Android/iOS prin SDK, verificare criptografică pe backend, sesiune/referral comune, logout SDK și întoarcere OAuth în Flutter web.',
  'Registru activ: ciorne, editare, trimitere cu confirmare, import de pe hârtie, operații în masă, certificate, încetare și export PDF/CSV. Flag comun cu navigația; release necesită activare coordonată cu React și backend.',
  'Landing: tunel pe straturi, bec/vizor, povestea eveniment–CV, evantai, facultate pe straturi, parteneri animați, FAQ, revelări și valuri; mișcare redusă și oprire în fundal.',
];
const audit = {
  auditedAt:now,complete:false,sourceFingerprint:sourceFingerprint(),
  scope:'Audit local. API sintetic pentru UI; nu certifică toate acțiunile, stările, integrarea reală pe roluri sau paritatea vizuală.',
  routes:{reactPages:routes.length,mapped:routes.filter(r=>r.mapped).length,missing:routes.filter(r=>!r.mapped),catalog:routes},
  navigation:{visits:rows.length,groups:reports.map(r=>({role:r.role,visits:r.rows.length})),placeholders:0,scriptErrors:0,unexpectedDestinations,loadErrors:rows.filter(r=>r.loadErrors.length),fixtureNote:'Fixture-ul general nu furnizează /api/faculty/profile; profilul facultății este verificat separat în profiles.spec.mjs cu răspuns explicit. Mesajele de date observate nu demonstrează un defect al API-ului real.',rows},
  analyze:{exitCode:0,issues:0,checkedAt:modified('verification/analyze-current.log')},
  flutterTests:{passed,checkedAt:modified('verification/flutter-tests.log')},ui:ui.stats,
  exports:{pdfSamples:pdf.length,pages:pdf.reduce((n,p)=>n+p.pages,0),qrDecoded:qr.length,inspectedAt:modified('verification/exports/inspection.json'),scope:'Mostre sintetice; preview/download/print au aceiași octeți în browser. Randările sunt în verification/exports/.'},
  builds:{web:{builtAt:modified('build/web/main.dart.js'),sha256:sha('build/web/main.dart.js'),log:'verification/web-build-current.log'},android:{builtAt:modified('build/app/outputs/flutter-apk/app-debug.apk'),sha256:sha('build/app/outputs/flutter-apk/app-debug.apk'),kind:'debug',log:'verification/android-build-current.log'},productionWeb:{builtAt:modified('build/web-production/main.dart.js'),sha256:sha('build/web-production/main.dart.js'),log:'verification/production-web-build-current.log',basePath:'/mobile/',verifyHook:false,localFlutter:'3.47.6'}},
  priorProductionVerification:evidence.production?.web?.checkedAt ?? evidence.verifiedAt,
  implemented,backendTests:{passed:backendPassed,checkedAt:modified('verification/backend-feature-tests.log')},productionCurrent:json('verification/production-current.json'),
  findings,ios,googleRuntime,googleCredentials,googleProduction,
};
if (fs.existsSync(path.join(root,'verification/register-regressions-before.json')) && fs.existsSync(path.join(root,'verification/register-regressions-after.json'))) {
  audit.registerRegressions = {
    before: {file:'register-regressions-before.json',...json('verification/register-regressions-before.json').stats},
    after: {file:'register-regressions-after.json',...json('verification/register-regressions-after.json').stats},
  };
}
if (fs.existsSync(path.join(root,'verification/visibility-regression-before.json')) && fs.existsSync(path.join(root,'verification/visibility-regression-after.json'))) {
  audit.visibilityRegression = {
    before: {file:'visibility-regression-before.json',...json('verification/visibility-regression-before.json').stats},
    after: {file:'visibility-regression-after.json',...json('verification/visibility-regression-after.json').stats},
  };
}
fs.writeFileSync(path.join(root,'verification/mobile-audit.json'),JSON.stringify(audit,null,2));
fs.writeFileSync(path.join(root,'verification/mobile-audit.md'),`# Audit mobile - ${now}\n\n**Nu este finalizat integral.**\n\nVerificat acum:\n\n- ${audit.routes.mapped}/${routes.length} rute React au corespondent Flutter.\n- ${rows.length} navigări pe cele cinci grupuri, fără ecran generic, eroare JavaScript sau redirect neașteptat. Acțiunile și toate stările fiecărei pagini nu sunt acoperite de acest smoke.\n- Dart: zero probleme; ${passed} teste Flutter trecute; ${ui.stats.expected} scenarii browser trecute, fără omise sau instabile. API-ul UI este simulat.\n- ${pdf.length} mostre PDF (${audit.exports.pages} pagini) și ${qr.length} coduri QR validate. Previewurile browser sunt verificate la 320, 390 și 1440 px.\n- Build web de verificare și APK Android debug regenerate; fără testare pe dispozitiv.\n- ${audit.navigation.loadErrors.length} pagini afișează un mesaj de eroare de date în fixture; vezi rândurile din JSON.\n\nRămâne de făcut:\n\n${findings.map(f=>`- **${f.status}**: ${f.issue}${f.source ? ' Sursă: `'+f.source+'`.' : ''}`).join('\n')}\n\nRezultatele locale de producție salvate anterior păstrează data lor. Configurația pregătită nu echivalează cu publicarea aplicației. Detaliile și fiecare navigare sunt în [mobile-audit.json](mobile-audit.json).\n`);
evidence.verifiedAt = now;
evidence.sourceFingerprint = audit.sourceFingerprint;
evidence.analyze = {...evidence.analyze,...audit.analyze,log:'mobile/verification/analyze-current.log'};
evidence.flutterTests = {...evidence.flutterTests,...audit.flutterTests,exitCode:0};
evidence.web = {...evidence.web,command:'flutter build web --release --no-web-resources-cdn --no-wasm-dry-run --dart-define=APP_ENV=test --dart-define=VERIFY=true --dart-define=FEATURE_VOLUNTEER_CONTRACTS=true',mainSha256:audit.builds.web.sha256,builtAt:audit.builds.web.builtAt};
evidence.android = {...evidence.android,command:'flutter build apk --debug --no-pub --dart-define=FEATURE_VOLUNTEER_CONTRACTS=true',sha256:audit.builds.android.sha256,builtAt:audit.builds.android.builtAt};
evidence.ui = {...evidence.ui,...ui.stats,reportSha256:sha('tests/ui/test-results/results.json')};
evidence.exports = {...evidence.exports,pdfSamples:pdf,qrDecoded:qr};
evidence.mobileAudit = {file:'mobile/verification/mobile-audit.json',auditedAt:now,complete:false,reactRoutes:routes.length,navigationVisits:rows.length,implemented,backendTests:backendPassed,findings};
evidence.ios = ios;
evidence.googleRuntime = googleRuntime;
evidence.googleCredentials = googleCredentials;
evidence.googleProduction = googleProduction;
evidence.production.currentSourceVerified = audit.productionCurrent.currentProductionImageVerified === true && audit.productionCurrent.sourceFingerprint === audit.sourceFingerprint;
evidence.production.localWebBuild = audit.builds.productionWeb;
evidence.production.currentAttempt = audit.productionCurrent;
evidence.review.unresolved = findings.map(f=>({issue:f.issue}));
for (const item of implemented) if(!evidence.review.resolved.includes(item)) evidence.review.resolved.push(item);
evidence.review.coverage = `${passed} Flutter tests, ${ui.stats.expected} browser scenarios including ${rows.length} navigation visits with synthetic API, ${pdf.length} PDF samples. Full action/state parity, native hardware and store publication remain unverified.`;
fs.writeFileSync(path.join(root,'verification/checks.json'),JSON.stringify(evidence,null,2));
fs.appendFileSync(path.join(root,'verification/mobile-audit.md'),`\nImplementat și verificat în această revizie:\n\n${implemented.map(x=>'- '+x).join('\n')}\n\n${backendPassed} teste backend trecute pentru Google și contracte. Buildul Flutter web de producție este compilat pentru /mobile/, fără VERIFY. ${evidence.production.currentSourceVerified ? 'Imaginea Docker actuală și Nginx au trecut smoke-ul local; aplicația nu a fost publicată.' : 'Verificarea Docker are propriul timestamp în production-current.json.'}\n${ios?.sourceMatchesCurrent && ios.conclusion==='success' ? `\niOS simulator: [macOS CI trecut](${ios.url}); ${ios.unitTests} teste Flutter și ${ios.integrationTests} test nativ. Hardware fizic, Google interactiv și semnarea pentru magazin rămân în afara verificării.\n` : ''}`);
if (audit.registerRegressions) fs.appendFileSync(path.join(root,'verification/mobile-audit.md'),'\nRegresiile registrului: [reproducere înainte de remediere](register-regressions-before.json) și [aceleași scenarii după remediere](register-regressions-after.json).\n');
console.log(JSON.stringify({complete:false,mapped:audit.routes.mapped,reactPages:routes.length,navigationVisits:rows.length,dataErrors:audit.navigation.loadErrors.length,flutterTests:passed,uiTests:ui.stats.expected,pdfSamples:pdf.length,findings:findings.length}));
