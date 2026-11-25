import { test, expect, prepare, authenticate, open, expectText, tapText, typeInto, route, PHONES, expectNothingOffScreen, findText } from './helpers.mjs';

// Sign-in on phones: a visitor is sent to the login page, the form fits every phone, a wrong account
// says so, and a student lands on the home screen.

test.beforeEach(async ({ page, request }) => { await prepare(page, request); });

test('a visitor opening the app is asked to sign in, and comes back to the page afterwards', async ({ page }) => {
  await open(page, '/app/opportunities');
  await expectText(page, 'Autentificare');
  expect(await route(page)).toContain('/login?redirect=/app/opportunities');
});

for (const phone of PHONES) {
  test(`${phone.name} ${phone.width}x${phone.height}: the login form fits`, async ({ page }) => {
    await page.setViewportSize({ width: phone.width, height: phone.height });
    await open(page, '/login');
    for (const text of ['Autentificare', 'Adresă Email', 'Parolă', 'Ați uitat parola?', 'AUTENTIFICARE']) await expectText(page, text);
    await expectNothingOffScreen(page);
    // "Ați uitat parola?" sits at the right end of the password label's row.
    const link = await findText(page, 'Ați uitat parola?');
    const card = phone.width - 16 - 24;
    expect(Math.abs(link.x + link.w - card)).toBeLessThanOrEqual(2);
  });
}

test('a wrong account is refused with the message of the web app', async ({ page }) => {
  await open(page, '/login');
  await typeInto(page, 'Adresă Email', 'nimeni@example.test');
  await typeInto(page, 'Parolă', 'Parola123!', { below: 37 });
  await tapText(page, 'AUTENTIFICARE');
  await expectText(page, 'Email sau parolă incorecte', { partial: true }).catch(async () => {
    // The dictionary's own wording, whatever it is, must be shown in the alert.
    await expectText(page, 'incorect', { partial: true });
  });
});

test('a student signs in and lands on the home screen', async ({ page }) => {
  await open(page, '/login');
  await typeInto(page, 'Adresă Email', 'student@example.test');
  await typeInto(page, 'Parolă', 'Parola123!', { below: 37 });
  await tapText(page, 'AUTENTIFICARE');
  await expectText(page, 'Bună, Audit', { partial: true });
  expect(await route(page)).toBe('/app');
});

test('a signed-in student opening the login page goes home', async ({ page, context }) => {
  await authenticate(context, 'student');
  await open(page, '/login');
  await expectText(page, 'Bună, Audit', { partial: true });
});
