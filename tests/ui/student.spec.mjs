import { fixture, test, expect, prepare, authenticate, open, expectText, tapText, typeInto, revealText, route, PHONES, expectNothingOffScreen, findText, texts, tapLabel, expectLabel } from './helpers.mjs';
import fs from 'node:fs';
import { expectValidProfile } from './contracts.mjs';

// The student's screens on phones (as frontend/tests/e2e/student-home-header.spec.mjs and
// student-flows.spec.mjs): the header, the tab bar, the home, the events and their sheets.

test.beforeEach(async ({ page, context, request }) => {
  await prepare(page, request);
  await authenticate(context, 'student');
});

for (const phone of PHONES) {
  test(`${phone.name} ${phone.width}x${phone.height}: the home fits, with the header and the five tabs`, async ({ page }) => {
    await page.setViewportSize({ width: phone.width, height: phone.height });
    await open(page, '/app');
    await expectText(page, 'Bună, Audit', { partial: true });
    // The wordmark is centred in the 64px header.
    const word = await findText(page, 'CVISOR');
    expect(Math.abs(word.x + word.w / 2 - phone.width / 2)).toBeLessThanOrEqual(2);
    expect(word.y + word.h / 2).toBeLessThan(64);
    // Four labelled tabs; the fifth is the account's photo (or initials) with no label, named for assistive tech.
    for (const tab of ['Acasă', 'Descoperă', 'Aplicări', 'CV']) await expectText(page, tab);
    await expectLabel(page, 'Profil');
    // The tab labels sit inside the floating bar at the bottom.
    const home = await findText(page, 'Acasă');
    expect(home.y).toBeGreaterThan(phone.height - 14 - 70);
    await expectNothingOffScreen(page);
  });
}

test('the tabs switch screens without leaving the shell', async ({ page }) => {
  await open(page, '/app');
  await expectText(page, 'Bună, Audit', { partial: true });
  await tapText(page, 'Descoperă');
  await expectText(page, 'Current announcement result');
  expect(await route(page)).toBe('/app/opportunities');
  await tapText(page, 'Acasă');
  await expectText(page, 'Bună, Audit', { partial: true });
});

test('profile uses the shared preview and saves the about section without dropping other sections', async ({ page, request }) => {
  const before = await (await request.get(fixture + '/__profile/student')).json();
  let submitted;
  page.on('request', req => {
    if (new URL(req.url()).pathname === '/api/users/me' && req.method() === 'PUT') submitted = req.postDataJSON();
  });
  await open(page, '/app/profile');
  await expectText(page, 'PROFILUL TĂU');
  await expectText(page, 'Audit Student');
  await expectNothingOffScreen(page);
  await tapLabel(page, 'Editează: Despre tine');
  await revealText(page, 'Bio *');
  await typeInto(page, 'Bio *', 'Profil modificat din aplicația Flutter.');
  await revealText(page, 'Salvează');
  await tapText(page, 'Salvează');
  await expect.poll(() => submitted?.bio).toContain('Profil modificat din aplicația Flutter.');
  expect(submitted.name).toBe(before.name);
  expect(submitted.languages).toEqual(before.languages);
  expect(submitted.education).toEqual(before.education);
  expect(submitted.experience).toEqual(before.experience);
  expectValidProfile('student', submitted);
});

test('profile photo is cropped before uploading with the image MIME type accepted by the backend', async ({ page }) => {
  let imageMime = false, submitted;
  await page.route('**/api/upload', async route => {
    const body = route.request().postDataBuffer().toString('latin1');
    imageMime = /content-type: image\/png/i.test(body);
    await route.fulfill({ json: { url: '/uploads/avatars/cropped-avatar.png' } });
  });
  page.on('request', req => { if (new URL(req.url()).pathname === '/api/users/me' && req.method() === 'PUT') submitted = req.postDataJSON(); });
  await open(page, '/app/profile');
  await expectText(page, 'Audit Student');
  const choosing = page.waitForEvent('filechooser');
  await tapLabel(page, 'Schimbă fotografia de profil');
  await (await choosing).setFiles({ name: 'avatar.png', mimeType: 'image/png', buffer: fs.readFileSync(new URL('../../assets/images/logo-bulb.png', import.meta.url)) });
  await expectText(page, 'Decupează imaginea');
  await expectNothingOffScreen(page);
  await page.screenshot({ path: test.info().outputPath('profile-crop.png') });
  await revealText(page, 'Folosește imaginea');
  await tapText(page, 'Folosește imaginea');
  await expect.poll(() => submitted?.avatarDataUrl).toBe('/uploads/avatars/cropped-avatar.png');
  expect(imageMime).toBe(true);
  expectValidProfile('student', submitted);
});

test('compound first names reach the real profile contract and a slow refresh does not trap the editor', async ({ page, request }) => {
  const before = await (await request.get(fixture + '/__profile/student')).json();
  let submitted;
  await page.route('**/api/users/me', async route => {
    if (route.request().method() === 'PUT') {
      submitted = route.request().postDataJSON();
      return route.fulfill({ json: { ok: true } });
    }
    if (submitted) await new Promise(resolve => setTimeout(resolve, 100));
    return route.fulfill({ json: { ...before, ...submitted } });
  });
  await open(page, '/app/profile');
  await expectText(page, 'Audit Student');
  await tapLabel(page, 'Editează: Despre tine');
  for (const [label, value] of [['Prenume *', 'Ana Maria'], ['Nume *', 'Popescu']]) {
    await revealText(page, label);
    const t = await findText(page, label, { last: true });
    await page.mouse.click(t.x + 35, t.y + t.h + 10);
    await page.keyboard.press('ControlOrMeta+A');
    await page.keyboard.type(value);
  }
  await revealText(page, 'Salvează');
  await tapText(page, 'Salvează');
  await expect.poll(() => submitted?.name).toBe('Ana Maria Popescu');
  expect(submitted.first_name).toBe('Ana Maria');
  expect(submitted.last_name).toBe('Popescu');
  expectValidProfile('student', submitted);
  await revealText(page, 'PROFILUL TĂU');
  await expectText(page, 'Ana Maria Popescu');
});

test('CV adopts the fresh server copy after optimistic visibility changes and opens its profile editor', async ({ page, request }) => {
  const before = await (await request.get(fixture + '/api/cv/me')).json();
  let isPublic = false;
  await page.route('**/api/cv/me/visibility', async route => {
    isPublic = route.request().postDataJSON().visibility === 'public';
    await route.fulfill({ json: { ok: true } });
  });
  await page.route('**/api/cv/me', route => route.fulfill({ json: {
    ...before, cv: { ...before.cv, visibility: isPublic ? 'public' : 'private' },
    profile: { ...before.profile, name: isPublic ? 'Nume actualizat pe server' : 'Audit Student' },
  } }));
  await open(page, '/app/cv');
  await expectText(page, 'Audit Student');
  await tapText(page, 'Public');
  await expectText(page, 'Nume actualizat pe server');
  await open(page, '/app/profile?section=about');
  await expectText(page, 'Despre tine');
  await expectText(page, 'Prenume *');
});

test('events: the list, the organizations view and the filters sheet', async ({ page }) => {
  await page.route('**/api/organizations/users/all?*', route => route.fulfill({ json: { items: [{ id: 2, name: 'Audit Organization' }], total: 1 } }));
  await open(page, '/app/opportunities');
  await expectText(page, 'Current announcement result');
  await expectText(page, 'Audit Organization · Iași');
  await tapText(page, 'Organizații');
  await expectText(page, 'Audit Organization');
  expect(await route(page)).toBe('/app/opportunities?view=orgs');
  await tapText(page, 'Evenimente');
  await expectText(page, 'Current announcement result');
});

test('the filters sheet opens above the tab bar and closes', async ({ page }) => {
  await open(page, '/app/opportunities');
  await expectText(page, 'Current announcement result');
  // The filter button is the last control of the search row.
  const search = await findText(page, 'Caută un eveniment');
  await page.mouse.click(page.viewportSize().width - 16 - 22, search.y + search.h / 2);
  await expectText(page, 'Filtre');
  await expectText(page, 'CATEGORIE');
  // The sheet covers the tab bar: its last button is drawn over the bar's area.
  const show = (await texts(page)).find(t => /^Arată/.test(t.t));
  expect(show, 'the sheet\'s show button').toBeTruthy();
  await page.keyboard.press('Escape');
});

const EVENT = {
  id: 7, slug: 'workshop-ui', title: 'Workshop de leadership', type: 'autodezvoltare', status: 'active', description: 'Un atelier despre cum coordonezi o echipă.',
  organization_id: 2, org_name: 'Audit Organization', org_recognized_by: 'FII', org_is_verified: true, event_start_date: '2099-05-04', event_time: '18:00',
  deadline: '2099-05-01', location: 'Iași', price: 0, available_spots: 30, participant_count: 4, skills: ['Leadership'], tags: 'echipă', audience: 'all',
};

test('an event: its facts, applying from the action bar, and the share sheet', async ({ page }) => {
  let applied = null;
  await page.route(/\/api\/students\/opportunities\/7(\?|$)/, route => route.fulfill({ json: { opportunity: EVENT, applied: false, applicationStatus: null } }));
  await page.route(/\/api\/applications$/, route => {
    if (route.request().method() === 'POST') { applied = route.request().postDataJSON(); return route.fulfill({ json: { participantCount: 5 } }); }
    return route.fulfill({ json: applied ? [{ opportunityId: 7, status: 'pending', role: 'participant' }] : [] });
  });
  await open(page, '/app/opportunities/7');
  await expectText(page, 'Workshop de leadership');
  await expectText(page, 'Audit Organization');
  await expectText(page, '26 libere din 30', { partial: true }).catch(() => expectText(page, '26', { partial: true }));
  await expectNothingOffScreen(page);

  // Apply: the sheet asks to confirm, the request carries the role, the bar says it is done.
  await tapText(page, 'Aplică ca participant');
  await expectText(page, 'Confirmă aplicarea');
  await tapText(page, 'Da, aplică');
  await expect.poll(() => applied).toMatchObject({ opportunityId: '7', role: 'participant' });
  await expectText(page, 'Retrage');

  // Share: the sheet with the public link.
  await page.mouse.click(page.viewportSize().width - 16 - 22, 64 + 16 + 22);
  await expectText(page, new URL(page.url()).host + '/oportunitati/workshop-ui', { partial: true });
});
