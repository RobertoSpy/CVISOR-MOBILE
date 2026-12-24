import { test, authenticate, prepare, open, expectText, revealText, tapText } from './helpers.mjs';

// The organization's scanned signature and the identity carried over from the previous contract, on a phone.

test.beforeEach(async ({ page, request }) => { await prepare(page, request); });

test('the volunteer signs with the details of the previous contract filled in', async ({ page, context }, info) => {
  await authenticate(context, 'student');
  await open(page, '/app/contracte');
  await revealText(page, 'Citește și semnează');
  await tapText(page, 'Citește și semnează');
  // Read first, then opened to correct.
  await revealText(page, 'Iași, Str. Exemplu 1');
  await tapText(page, 'Le corectez eu');
  await revealText(page, 'Am completat datele din contractul tău anterior.', { partial: true });
  await revealText(page, 'Iași, Str. Exemplu 1');
  await page.screenshot({ path: info.outputPath('sign-prefilled.png') });
});

test('the organization sees where to upload its signature and stamp', async ({ page, context }, info) => {
  await authenticate(context, 'organization');
  // The link of a notification or of the site opens the tab directly.
  await open(page, '/organization/registru-voluntari?tab=letterhead');
  await revealText(page, 'Semnătura și ștampila organizației');
  await revealText(page, 'Încarcă semnătura');
  await page.screenshot({ path: info.outputPath('signature-card.png') });
});

test('the volunteer picks the attestation purpose from a list', async ({ page, context }, info) => {
  await authenticate(context, 'student');
  await open(page, '/app/contracte?tab=attestations');
  await revealText(page, 'Cere o adeverință');
  await tapText(page, 'Cere o adeverință');
  await revealText(page, 'Scopul', { partial: true });
  await tapText(page, 'Scopul', { partial: true, last: true });
  await page.screenshot({ path: info.outputPath('attestation-purpose.png') });
});

test('the organization sees how to upload the copy it signed by hand', async ({ page, context }, info) => {
  await authenticate(context, 'organization');
  // The archive is read only: a line opens the document in its volunteer's file, where it is signed.
  await open(page, '/organization/registru-voluntari?tab=documents');
  await revealText(page, 'Ana Voluntar');
  await tapText(page, 'Ana Voluntar');
  await revealText(page, 'Încarcă exemplarul semnat');
  await expectText(page, 'Dacă semnezi olograf sau cu ROeID', { partial: true });
  await page.screenshot({ path: info.outputPath('signed-copy.png') });
});

test('the public CV shows the confirmed hours, a result and the certificate', async ({ page }, info) => {
  await open(page, '/cv/audit-cv');
  await revealText(page, '120 de ore confirmate de organizație');
  await revealText(page, 'Certificat de voluntariat · 120 de ore · confirmat de Audit Organization');
  await expectText(page, 'confirmat de coordonator', { partial: true });
  await page.screenshot({ path: info.outputPath('cv-confirmed.png') });
});

test('the organization previews an attestation before issuing it', async ({ page, context }) => {
  await authenticate(context, 'organization');
  // What waits for the organization is in „De făcut”.
  await open(page, '/organization/registru-voluntari');
  await revealText(page, 'Previzualizează');
  await expectText(page, 'Emite');
});
