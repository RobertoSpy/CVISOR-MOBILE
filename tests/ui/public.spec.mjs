import { test, expect, prepare, open, expectText, tapText, revealText, findText, expectNothingOffScreen, fixture, texts } from './helpers.mjs';

test.beforeEach(async ({ page, request }) => prepare(page, request));

test('English website links keep their locale when opened in Flutter', async ({ page }) => {
  await open(page, '/en/about?from=website');
  await expect.poll(() => page.evaluate(() => {
    const value = localStorage.getItem('flutter.cvisor_lang');
    try { return JSON.parse(value); } catch { return value; }
  })).toBe('en');
  await expectText(page, 'The student ecosystem.');
  expect(new URL(page.url()).hash).toContain('/about?from=website');
});

test('the landing page remains public and opens the events feed', async ({ page }) => {
  await open(page, '/');
  await expectText(page, 'Dovada ta.');
  await expectNothingOffScreen(page);
  await page.screenshot({ path: test.info().outputPath('landing.png') });
  await tapText(page, 'Vezi evenimente');
  await expectText(page, 'Toate evenimentele');
});

// The title is laid out as on the web (LegalDocument): the heading, then its last word in the brand gradient.
for (const [path, titles] of [['/termeni', ['Termeni și Condiții']], ['/gdpr', ['Politica de Confidențialitate', 'GDPR']], ['/cookies', ['Politica de', 'Cookies']]]) {
  test(`guest reads ${path} without signing in`, async ({ page }) => {
    await open(page, path);
    for (const title of titles) await expectText(page, title, { partial: true });
    await expectNothingOffScreen(page);
  });
}

test('a visitor submits the contact form and sees the confirmation', async ({ page }) => {
  let submitted;
  await page.route('**/api/contact', route => { submitted = route.request().postDataJSON(); return route.fulfill({ json: { ok: true } }); });
  await open(page, '/contact');
  for (const [label, value] of [['Nume', 'Vizitator Test'], ['Email', 'visitor@example.test'], ['Mesaj', 'Mesaj sintetic pentru verificarea formularului.']]) {
    await revealText(page, label);
    const t = await findText(page, label);
    await page.mouse.click(t.x + 30, t.y + t.h + 8);
    await page.keyboard.type(value);
  }
  await revealText(page, 'Trimite Mesajul');
  await tapText(page, 'Trimite Mesajul');
  await expect.poll(() => submitted?.email).toBe('visitor@example.test');
  expect(submitted.message).toContain('Mesaj sintetic');
  await revealText(page, 'Mesaj trimis cu succes!');
});

test('credential shows the server verdict and does not mark an invalid code as valid', async ({ page, request }) => {
  await open(page, '/verify/valid');
  await expectText(page, 'CV autentic');
  await expectText(page, 'Audit Student');
  await request.post(fixture + '/__control', { data: { verification: null } });
  await open(page, '/verify/invalid');
  await expectText(page, 'CV negăsit');
});

test('a public CV uses the same document as the student preview', async ({ page }) => {
  await page.route('**/api/cv/public/test', route => route.fulfill({ json: {
    cv: { full_name: 'Public Test', visibility: 'public', slug: 'test' },
    profile: { name: 'Public Test', bio: 'Profil public pentru verificare.' },
    entries: [], memberships: [], honors: [], metrics: {},
  } }));
  await open(page, '/cv/test');
  await expectText(page, 'PUBLIC TEST');
  await expectNothingOffScreen(page);
});

test('event URLs retain city filters, normalize page numbers and display Reacts 21-card category page', async ({ page }) => {
  const requests = [];
  await page.route('**/api/cities/iasi', route => route.fulfill({ json: { slug: 'iasi', name: 'Iași' } }));
  await page.route('**/api/opportunities/cities', route => route.fulfill({ json: [{ slug: 'iasi', city: 'Iași' }] }));
  await page.route('**/api/opportunities?*', route => {
    requests.push(new URL(route.request().url()).searchParams);
    return route.fulfill({ json: { items: Array.from({ length: 22 }, (_, i) => ({ id: i + 1, title: `Local event ${i + 1}`, type: 'autodezvoltare', status: 'active', deadline: '2099-12-31', location: 'Iași' })) } });
  });
  await open(page, '/evenimente?oras=iasi&categorie=development&pagina=999&cand=invalid&q=test');
  await expect.poll(() => requests.some(p => p.get('city') === 'Iași' && p.get('city_strict') === 'true' && p.get('page') === '20' && p.get('limit') === '22' && p.get('q') === 'test' && !p.has('window'))).toBe(true);
  await expect.poll(async () => (await texts(page)).filter(t => /^Local event \d+$/.test(t.t)).length).toBe(21);
  await page.evaluate(() => { location.hash = '/evenimente?oras=iasi&categorie=development&q=alt'; });
  await expect.poll(async () => (await texts(page)).some(t => t.t === 'alt')).toBe(true);
});
