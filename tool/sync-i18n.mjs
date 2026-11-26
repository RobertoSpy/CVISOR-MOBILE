// Copies the web app's dictionaries into the Flutter assets, so both apps show the same words.
// Run after changing frontend/src/shared/dictionaries or frontend/src/features/student/copy:
//   node tool/sync-i18n.mjs        (flutter test fails while the copies differ)
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const mobile = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const web = path.join(mobile, '..', 'CVisor', 'frontend', 'src');
const pairs = [
  ['shared/dictionaries/ro.json', 'ro.json'],
  ['shared/dictionaries/en.json', 'en.json'],
  ['features/student/copy/ro.json', 'student_ro.json'],
  ['features/student/copy/en.json', 'student_en.json'],
];
for (const [from, to] of pairs) {
  fs.copyFileSync(path.join(web, from), path.join(mobile, 'assets', 'i18n', to));
  console.log(`${from} -> assets/i18n/${to}`);
}
