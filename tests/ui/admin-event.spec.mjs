import { test, expect, prepare, authenticate, open, texts, route } from './helpers.mjs';

test('admin event detail keeps the admin navigation and does not add the public header', async ({ page, context, request }) => {
  await prepare(page, request);
  await authenticate(context, 'admin');
  await open(page, '/admin/opportunities/1');
  await expect.poll(() => route(page)).toBe('/admin/opportunities/1');
  await expect.poll(async () => (await texts(page)).some(row => row.t === 'Platformă')).toBe(true);

  const labels = (await texts(page)).map(row => row.t);
  expect(labels).toContain('Acasă');
  expect(labels).toContain('Platformă');
  expect(labels.filter(label => label === 'CVISOR')).toHaveLength(1);
});
