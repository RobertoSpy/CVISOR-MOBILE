import { test as base, expect } from '@playwright/test';

export { expect };
export const fixture = process.env.CVISOR_FIXTURE_URL || 'http://127.0.0.1:4311';

/** Phone sizes the web app's UI tests use too (student-home-header.spec.mjs). */
export const PHONES = [
  { name: 'iPhone SE (1st gen)', width: 320, height: 568 },
  { name: 'Galaxy S8', width: 360, height: 740 },
  { name: 'iPhone SE', width: 375, height: 667 },
  { name: 'iPhone 14', width: 390, height: 844 },
  { name: 'Pixel 7', width: 412, height: 915 },
  { name: 'iPhone 14 Pro Max', width: 430, height: 932 },
];

/** Every request of a test carries its worker's lane of simulated data (see fixture-server.mjs). */
export const test = base.extend({
  extraHTTPHeaders: async ({ extraHTTPHeaders }, provide, testInfo) => {
    await provide({ ...extraHTTPHeaders, 'x-ui-lane': `w${testInfo.parallelIndex}` });
  },
});
export const lane = () => `w${test.info().parallelIndex}`;

/** Signs the browser in as a role, the way the fixture expects (token=ui-<role>.<lane>). */
export async function authenticate(context, role) {
  await context.addCookies([{ name: 'token', value: `ui-${role}.${lane()}`, domain: '127.0.0.1', path: '/', httpOnly: true, sameSite: 'Lax' }]);
}

/** Romanian, and no request may leave the machine. */
export async function prepare(page, request) {
  await request.post(fixture + '/__reset');
  await page.addInitScript(() => { try { localStorage.setItem('flutter.cvisor_lang', 'ro'); } catch {} });
  await page.route('**/*', route => ['127.0.0.1', 'localhost'].includes(new URL(route.request().url()).hostname) ? route.continue() : route.abort());
}

/** Opens a route of the app (hash routing) and waits for its first frame. */
export async function open(page, path) {
  await page.goto('/#' + path);
  await page.waitForFunction(() => typeof window.cvisorTexts === 'function', null, { timeout: 30_000 });
}

/** Every painted paragraph: its text and rectangle (window.cvisorTexts of the verify build). */
export async function texts(page) {
  return JSON.parse(await page.evaluate(() => window.cvisorTexts()));
}

/** The first painted paragraph equal to (or, with `partial`, containing) the text, once it is on screen. */
export async function findText(page, text, { partial = false, timeout = 20_000, last = false } = {}) {
  const deadline = Date.now() + timeout;
  for (;;) {
    const hits = (await texts(page)).filter(t => (partial ? t.t.includes(text) : t.t === text) && t.y < page.viewportSize().height && t.y + t.h > 0);
    const hit = last ? hits.at(-1) : hits[0];
    if (hit) return hit;
    if (Date.now() > deadline) throw new Error(`"${text}" is not on screen. On screen: ${(await texts(page)).map(t => t.t).slice(0, 40).join(' | ')}`);
    await page.waitForTimeout(250);
  }
}

export async function expectText(page, text, opts) { await findText(page, text, opts); }

/** Scroll the Flutter surface (including a bottom sheet) until a painted label is reachable. */
export async function revealText(page, text, { partial = false, last = true } = {}) {
  let before = null;
  for (let attempt = 0; attempt < 14; attempt++) {
    const all = await texts(page);
    const matches = all.filter(t => partial ? t.t.includes(text) : t.t === text);
    const t = last ? matches.at(-1) : matches[0];
    const { width, height } = page.viewportSize();
    if (t && t.y >= 76 && t.y + t.h < height - 20) {
      // The floating tab bar covers the last 90px of a signed-in page: scroll the text out from under it. A text that
      // does not move (a pinned action, a tab) is where it will stay.
      const covered = t.y + t.h > height - 90 && all.some(x => x.t === 'Acasă' && x.y > height - 60);
      if (!covered || (before !== null && Math.abs(t.y - before) < 1)) return t;
      before = t.y;
      await page.mouse.move(width / 2, height / 2);
      await page.mouse.wheel(0, 200);
      await page.waitForTimeout(250);
      continue;
    }
    // Flutter web's nested modal-sheet scroll view does not consistently react to
    // synthetic wheel events. Drag the sheet content when the target is clipped.
    const stuck = t && before !== null && Math.abs(t.y - before) < 1;
    before = t ? t.y : null;
    if (stuck && (t.y < 76 || t.y + t.h >= height - 20)) {
      const x = Math.min(width - 24, Math.max(24, t.x + t.w / 2));
      const y = t.y < 76 ? Math.round(height * 0.38) : Math.round(height * 0.68);
      const delta = t.y < 76 ? 180 : -180;
      await page.mouse.move(x, y);
      await page.mouse.down();
      await page.mouse.move(x, y + delta, { steps: 6 });
      await page.mouse.up();
      await page.waitForTimeout(250);
      continue;
    }
    await page.mouse.move(width / 2, height / 2);
    await page.mouse.wheel(0, t ? Math.max(-450, Math.min(450, t.y - height / 3)) : 350);
    await page.waitForTimeout(200);
  }
  throw new Error(`Could not scroll to "${text}". Candidates: ${JSON.stringify((await texts(page)).filter(t => t.t.includes(text)))}`);
}

/** Taps the middle of a painted text. */
export async function tapText(page, text, opts) {
  const t = await findText(page, text, opts);
  await page.mouse.click(t.x + t.w / 2, t.y + t.h / 2);
  await page.waitForTimeout(600);
}

/** Types into the field whose label is shown above it (taps a little below the label). */
export async function typeInto(page, label, value, { below = 34 } = {}) {
  // Wait for the entry/sheet animation to settle before choosing a canvas hit target.
  // A stale label rectangle can otherwise send email keystrokes to the next field under CPU load.
  await page.evaluate(() => { delete window.__cvisorStableField; });
  await page.waitForFunction(label => {
    if (typeof window.cvisorTexts !== 'function') return false;
    const t = JSON.parse(window.cvisorTexts()).find(t => t.t === label && t.y >= 0 && t.y < innerHeight);
    if (!t) return false;
    const previous = window.__cvisorStableField;
    if (!previous || Math.abs(previous.x-t.x)>.3 || Math.abs(previous.y-t.y)>.3) {
      window.__cvisorStableField = {x:t.x,y:t.y,since:performance.now()};
      return false;
    }
    return performance.now()-previous.since >= 200;
  }, label, {polling:'raf'});
  const t = await findText(page, label);
  await page.mouse.click(t.x + 40, t.y + t.h + below);
  await page.keyboard.type(value, { delay: 10 });
}

/** No painted text reaches past the screen's edges (the phone layout fits). */
export async function expectNothingOffScreen(page) {
  const width = page.viewportSize().width;
  const off = (await texts(page)).filter(t => t.y < page.viewportSize().height && (t.x < -0.5 || t.x + t.w > width + 0.5));
  expect(off.map(t => `"${t.t}" at ${Math.round(t.x)}..${Math.round(t.x + t.w)}`), 'text outside the screen').toEqual([]);
}

/** The route the app shows (hash routing). */
export const route = async (page) => decodeURIComponent(new URL(page.url()).hash.slice(1));

/** Taps a control that has no painted text (an icon button) by its accessible name: turns on Flutter's
 *  semantics tree, then clicks the button with that name. */
export async function tapLabel(page, label) {
  // The placeholder sits off screen; Flutter enables semantics on its pointer events.
  await page.evaluate(() => {
    const el = document.querySelector('flt-semantics-placeholder');
    if (el) for (const t of ['pointerdown', 'pointerup', 'click']) el.dispatchEvent(new PointerEvent(t, { bubbles: true }));
  });
  const node = page.getByRole('button', { name: label, exact: true }).first();
  await node.waitFor({ state: 'attached', timeout: 20_000 });
  await node.evaluate(el => el.click());
  await page.waitForTimeout(600);
}

/** A control with no painted text (the profile tab is the account's photo or initials) is on screen
 *  under its accessible name: turns on Flutter's semantics tree and waits for the button with that name. */
export async function expectLabel(page, label) {
  await page.evaluate(() => {
    const el = document.querySelector('flt-semantics-placeholder');
    if (el) for (const t of ['pointerdown', 'pointerup', 'click']) el.dispatchEvent(new PointerEvent(t, { bubbles: true }));
  });
  await page.getByRole('button', { name: label, exact: true }).first().waitFor({ state: 'attached', timeout: 20_000 });
}
