// Copies the web app's dictionaries into the Flutter assets, so both apps show the same words.
// Run after changing frontend/src/shared/dictionaries or frontend/src/features/student/copy:
//   node tool/sync-i18n.mjs
//   node tool/sync-i18n.mjs --check
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { isDeepStrictEqual, parseArgs } from 'node:util';

const mobile = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const web = path.resolve(process.env.CVISOR_ROOT || path.join(mobile, '..', 'CVisor'), 'frontend', 'src');
const { values } = parseArgs({ options: { check: { type: 'boolean' } } });
const pairs = [
  ['shared/dictionaries/ro.json', 'ro.json'],
  ['shared/dictionaries/en.json', 'en.json'],
  ['features/student/copy/ro.json', 'student_ro.json'],
  ['features/student/copy/en.json', 'student_en.json'],
];
for (const [from, to] of pairs) {
  const source = path.join(web, from);
  const asset = path.join(mobile, 'assets', 'i18n', to);
  if (values.check) {
    const sourceCopy = JSON.parse(fs.readFileSync(source, 'utf8'));
    const assetCopy = JSON.parse(fs.readFileSync(asset, 'utf8'));
    if (!isDeepStrictEqual(sourceCopy, assetCopy)) {
      console.error(`assets/i18n/${to} differs from ${from}. Run node tool/sync-i18n.mjs against this CVisor revision.`);
      process.exitCode = 1;
    }
    continue;
  }
  fs.copyFileSync(source, asset);
  console.log(`${from} -> assets/i18n/${to}`);
}
