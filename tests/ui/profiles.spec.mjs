import { test, expect, prepare, authenticate, open, revealText, tapText, expectText, expectNothingOffScreen, texts } from './helpers.mjs';
import { expectValidProfile } from './contracts.mjs';

test.beforeEach(async ({ page, request }) => prepare(page, request));

test('verification ignores the settings page retained underneath change password',async({page,context})=>{
  await authenticate(context,'student');
  await open(page,'/settings');
  await expectText(page,'Sesiuni active');
  await tapText(page,'Schimbă parola');
  await expectText(page,'Parola curentă',{partial:true});
  await expect.poll(async()=>(await texts(page)).filter(t=>t.t==='Sesiuni active').length).toBe(0);
});

test('faculty owner and guest share the public preview without exposing owner controls to guests', async ({ page, context }) => {
  const profile = { user_id: 3, slug: 'test-faculty', name: 'Facultatea Test', university_name: 'Universitatea Test', short_name: 'FT', bio: 'Misiunea facultății pentru studenți.', social: {} };
  await page.route('**/api/faculty/profile', route => route.fulfill({ json: { profile } }));
  await page.route('**/api/faculty/test-faculty/public', route => route.fulfill({ json: { profile, partnerships: [], recognized: [], recentPosts: [], hallOfFame: [] } }));
  await authenticate(context, 'faculty_official');
  await open(page, '/faculty/profile');
  await expectText(page, 'Facultatea Test');
  await expectNothingOffScreen(page);
  await context.clearCookies();
  await open(page, '/faculty-public/test-faculty');
  // A line only the public page has: the owner's page (which also names the faculty) has slid away by then.
  await expectText(page, 'Topul este momentan gol.');
  // The public page's h1 holds the name and the short name in one line, as on the web.
  await expectText(page, 'Facultatea Test (FT)');
  await expectNothingOffScreen(page);
  await page.screenshot({ path: test.info().outputPath('faculty-public.png') });
});

const organization = {
  user_id: 2, name: 'Audit Organization', bio: 'Descriere existentă', history: 'Istoria organizației', volunteer_offer: 'Mentorat',
  avatar_url: '/uploads/avatars/logo.png', banner_url: '/uploads/banners/banner.png', founded_year: 2012,
  social: { LinkedIn: 'https://linkedin.com/company/test' }, contact_persons: [{ id: 'c1', name: 'Contact', email: 'contact@example.test' }],
  faq: [{ question: 'Cum aplic?', answer: 'Din aplicație.' }], faculty_id: null, university_domain: '', keyPeople: [],
};

test('organization opens a section from its URL and saves through POST preserving other sections', async ({ page, context }) => {
  await authenticate(context, 'organization');
  let submitted;
  await page.route('**/api/organizations/users/profile', async route => {
    if (route.request().method() === 'POST') { submitted = route.request().postDataJSON(); await route.fulfill({ json: { ok: true } }); }
    else await route.fulfill({ json: organization });
  });
  await open(page, '/organization/profile?edit=about');
  await expectText(page, 'Despre și istorie');
  await revealText(page, 'Salvează');
  await tapText(page, 'Salvează');
  await expect.poll(() => submitted?.name).toBe(organization.name);
  expect(submitted.avatarUrl).toBe(organization.avatar_url);
  expect(submitted.contactPersons[0].email).toBe('contact@example.test');
  expect(submitted.social.LinkedIn).toBe(organization.social.LinkedIn);
  expect(submitted.volunteerOffer).toBe('Mentorat');
  expect(submitted.user_id).toBeUndefined();
  expectValidProfile('organization', submitted);
});

test('official profile uses the common editors and retains the form when saving fails', async ({ page, context }) => {
  await authenticate(context, 'admin');
  let submitted;
  await page.route('**/api/admin/profile', route => {
    if (route.request().method() === 'PUT') {
      submitted = route.request().postDataJSON();
      return route.fulfill({ status: 422, json: { message: 'Salvare refuzată pentru verificare' } });
    }
    return route.fulfill({ json: { profile: { ...organization, name: 'CVISOR', org_type: 'student_association', is_verified: true, officialOrg: { id: 2, name: 'CVISOR' } } } });
  });
  await open(page, '/admin/profile');
  // admin/profile opens on the account's card and its "Profilul public" sections, as on the web.
  await expectText(page, 'Profilul public');
  await expectNothingOffScreen(page);
  await revealText(page, 'Identitate');
  await tapText(page, 'Identitate');
  await revealText(page, 'Salvează');
  await tapText(page, 'Salvează');
  await expect.poll(() => submitted?.org_type).toBe('student_association');
  expectValidProfile('admin', submitted);
  await revealText(page, 'Salvare refuzată pentru verificare');
  await expectText(page, 'Salvează');
  await page.screenshot({ path: test.info().outputPath('official-save-error.png') });
});
