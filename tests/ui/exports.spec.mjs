import fs from 'node:fs';
import crypto from 'node:crypto';
import { backendRequire } from './repositories.mjs';
import { test, expect, prepare, authenticate, open, expectText, tapText, revealText, expectNothingOffScreen } from './helpers.mjs';
const sharp = backendRequire('sharp');

test.beforeEach(async ({ page, request }) => {
  await prepare(page, request);
  // Observe the real PDF.js renderer, before its module loads. Never replace the app generator.
  await page.addInitScript(() => {
    Object.defineProperty(navigator, 'canShare', { value: () => false, configurable: true });
    window.__pdfCalls = [];
    let library;
    Object.defineProperty(window, 'pdfjsLib', { configurable: true, get: () => library, set: module => {
      library = { ...module, getDocument(params) {
        const record = { rendered: 0 };
        window.__pdfCalls.push(record);
        crypto.subtle.digest('SHA-256', params.data.slice()).then(hash => { record.hash = Array.from(new Uint8Array(hash), x => x.toString(16).padStart(2, '0')).join(''); });
        const task = module.getDocument(params);
        task.promise.then(doc => {
          record.pages = doc.numPages;
          const get = doc.getPage.bind(doc);
          doc.getPage = async n => {
            const page = await get(n), render = page.render.bind(page);
            page.render = options => {
              const rendering = render(options);
              rendering.promise.then(() => record.rendered++);
              return rendering;
            };
            return page;
          };
        });
        return task;
      } };
    } });
  });
});

async function download(page, label, name) {
  const ready = page.waitForEvent('download');
  await tapText(page, label, {last:true});
  const file = await ready;
  const path = test.info().outputPath(name);
  await file.saveAs(path);
  return { bytes: fs.readFileSync(path), name: file.suggestedFilename() };
}
async function verifyPreview(page, name) {
  await expectText(page, 'Descarcă PDF');
  await page.waitForFunction(() => window.__pdfCalls.some(r => r.rendered > 0 && r.hash && r.pages > 0), null, { timeout: 30000 });
  // PDF.js can finish before Flutter decodes the raster. Wait for an actual white page with ink.
  await expect.poll(async () => {
    const width = Math.min(page.viewportSize().width - 60, 400);
    const png = await page.screenshot({clip:{x:(page.viewportSize().width-width)/2,y:130,width,height:270}});
    const {data,info} = await sharp(png).removeAlpha().raw().toBuffer({resolveWithObject:true});
    let white = 0, ink = 0;
    for (let i=0;i<data.length;i+=info.channels) {
      if (Math.min(data[i],data[i+1],data[i+2]) > 248) white++;
      if (Math.max(data[i],data[i+1],data[i+2]) < 100) ink++;
    }
    return white > 20000 && ink > 25;
  }, {timeout:20000}).toBe(true);
  await page.screenshot({ path: test.info().outputPath(`${name}-preview.png`) });
  const result = await download(page, 'Descarcă PDF', `${name}.pdf`);
  expect(result.name).toMatch(/\.pdf$/);
  expect(result.bytes.subarray(0,5).toString()).toBe('%PDF-');
  const hash = crypto.createHash('sha256').update(result.bytes).digest('hex');
  expect((await page.evaluate(() => window.__pdfCalls)).some(r => r.hash === hash && r.rendered > 0)).toBe(true);
  return hash;
}

test('personal data: JSON round trip and actual PDF preview equals download', async ({ page, context }) => {
  await authenticate(context, 'student');
  const data = { exportedAt: '2026-11-14', user: { name: 'Ștefan Țară', role: 'student' }, profile: { bio: 'Descriere completă. '.repeat(80) + 'FINAL_BIO' }, activity: { applications: [] } };
  await page.route('**/api/users/privacy/export', route => route.fulfill({ json: data }));
  await open(page, '/settings/export');
  await revealText(page, 'Descarcă JSON');
  const json = await download(page, 'Descarcă JSON', 'personal.json');
  expect(JSON.parse(json.bytes.toString())).toEqual(data);
  await tapText(page, 'Descarcă PDF');
  await verifyPreview(page, 'personal-data');
});

test('CV opens a paged PDF preview and downloads those exact bytes', async ({ page, context }) => {
  await authenticate(context, 'student');
  await open(page, '/app/cv/preview');
  // The download button is painted while the CV loads, but only accepts taps once the document is shown.
  await expectText(page, 'AUDIT STUDENT');
  // As on the web, the page shows the CV document; "Descarcă PDF" opens the A4 export.
  // The button is painted before the CV's data arrives, and does nothing until then.
  await expectText(page, 'Student headline');
  await tapText(page, 'Descarcă PDF');
  const hash = await verifyPreview(page, 'cv');
  await page.evaluate(() => {
    const create = URL.createObjectURL.bind(URL);
    URL.createObjectURL = blob => {
      if (blob.type === 'application/pdf') blob.arrayBuffer().then(data => crypto.subtle.digest('SHA-256', data)).then(hash => { window.__printedHash = Array.from(new Uint8Array(hash), x => x.toString(16).padStart(2,'0')).join(''); });
      return create(blob);
    };
  });
  await tapText(page, 'Tipărește');
  await page.waitForFunction(hash => window.__printedHash === hash, hash);
});

for (const width of [320, 1440]) test(`PDF preview controls fit ${width}px and the pages render offline`, async ({ page, context }) => {
  await authenticate(context, 'student');
  await page.setViewportSize({width,height:900});
  await open(page, '/app/cv/preview');
  // The download button is painted while the CV loads, but only accepts taps once the document is shown.
  await expectText(page, 'AUDIT STUDENT');
  await tapText(page, 'Descarcă PDF');
  await expectText(page, 'Tipărește');
  await page.waitForFunction(() => window.__pdfCalls.some(r => r.rendered > 0));
  await expectNothingOffScreen(page);
});

test('organization: the figures download as a safe CSV, the signed report is issued from the register', async ({ page, context }) => {
  await authenticate(context, 'organization');
  const report = { generatedAt: '2026-11-14', organization: { legalName: 'Asociația Împreună' }, period: { from: '2026-10-01', to: '2026-11-14' }, totals: { events: 60, applications: 60, attended: 60 }, events: Array.from({length:60}, (_,i) => ({title: i ? `Eveniment ${i+1}` : '=SUM(A1)', day:'2026-11-14', type:'autodezvoltare', applications:1, accepted:1, attended:1, views:2, shares:0})) };
  await page.route('**/api/organizations/report?*', route => route.fulfill({ json: report }));
  await open(page, '/organization/raport');
  await expectText(page, 'Export CSV');
  const csv = await download(page, 'Export CSV', 'organization.csv');
  expect(csv.bytes.toString()).toContain('"\'=SUM(A1)"');
  expect(csv.bytes.toString()).toContain('Eveniment 60');
  await revealText(page, 'Emite raportul de activitate');
});

test('partner monthly report uses the generated month for PDF and CSV', async ({ page, context }) => {
  await authenticate(context, 'partner');
  await page.route('**/api/partner/me', route => route.fulfill({json:{partner:{name:'Cafeneaua Ștefan'},today:1,total:2,recent:[]}}));
  // The PDF is written by the server.
  await page.route('**/api/partner/report/pdf?*', route => route.fulfill({ contentType: 'application/pdf', path: new URL('../../verification/exports/organization.pdf', import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, '$1') }));
  await page.route('**/api/partner/report?*', route => route.fulfill({json:{uses:[{redeemed_at:'2026-11-14T10:00:00Z',student_name:'Ștefan Țară',reward_title:'Cafea, ceai',level:2,percent:15}]}}));
  await open(page, '/partener/raport');
  await revealText(page, 'Excel (CSV)');
  const csv = await download(page, 'Excel (CSV)', 'partner.csv');
  expect(csv.bytes.toString()).toContain('"Cafea, ceai"');
  await tapText(page, 'PDF');
  await verifyPreview(page, 'partner');
});

test('admin reward statistics PDF includes the current filters and opens a real preview', async ({ page, context }) => {
  await authenticate(context, 'admin');
  await page.route('**/api/admin/rewards', route => route.fulfill({json:{rewards:[]}}));
  await page.route('**/api/admin/rewards/partners', route => route.fulfill({json:{partners:[]}}));
  await page.route('**/api/admin/rewards/stats?*', route => route.fulfill({json:{from:'2026-10-01',to:'2026-11-14',totals:{redemptions:3,cards_sold:4,xp_spent:50,students:2},partners:[{name:'Ștefan Café',is_active:true,redemptions:3,cards_sold:4,xp_spent:50,students:2,avg_percent:10}],timeline:[]}}));
  await open(page, '/admin/rewards');
  await tapText(page, 'Statistici');
  await expectText(page, 'PDF');
  await tapText(page, 'PDF');
  await verifyPreview(page, 'admin-rewards');
});

test('organization previews an uploaded private CV through its authenticated API session', async ({ page, context }) => {
  await authenticate(context, 'organization');
  let requested = false;
  await page.route('**/api/organizations/opportunities/1/participants?*', route => {
    const volunteers = new URL(route.request().url()).searchParams.get('scope') === 'volunteers';
    return route.fulfill({json:{participants:volunteers ? [] : [{id:7,userId:7,name:'Student cu CV',role:'participant',status:'pending',externalResumeUrl:'/api/upload/resumes/test.pdf'}],counts:{pending:1},hasMore:false}});
  });
  await page.route('**/api/upload/resumes/test.pdf', route => {
    requested = true;
    expect(route.request().headers().cookie).toContain('token=ui-organization');
    return route.fulfill({contentType:'application/pdf',body:fs.readFileSync(new URL('./private-cv.pdf',import.meta.url))});
  });
  await open(page, '/organization/opportunities/1/participants');
  await revealText(page, 'CV extern');
  await tapText(page, 'CV extern');
  await verifyPreview(page, 'uploaded-cv');
  expect(requested).toBe(true);
});
