// Copies the web app's document sheets (the HTML made from the organization's DOCX forms, and the font that sets them)
// into the Flutter assets, so a document is filled on the same text in both apps. Run after changing
// frontend/src/features/registry/sheet:
//   node tool/sync-sheets.mjs        (flutter test fails while the copies differ)
import fs from 'node:fs';
import path from 'node:path';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';

const mobile = path.join(path.dirname(fileURLToPath(import.meta.url)), '..');
const web = path.resolve(process.env.CVISOR_ROOT || path.join(mobile, '..', 'CVisor'), 'frontend');
const sheet = path.join(web, 'src', 'features', 'registry', 'sheet');
const ts = createRequire(path.join(web, 'package.json'))('typescript');

/** Runs a TypeScript module of constants; a relative import is another module of the same folder. */
function load(file, source = fs.readFileSync(file, 'utf8')) {
  const js = ts.transpileModule(source, { compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2022 } }).outputText;
  const module = { exports: {} };
  const need = name => load(path.join(path.dirname(file), name + '.ts'));
  new Function('exports', 'module', 'require', js)(module.exports, module, need);
  return module.exports;
}

const templates = {};
for (const name of ['contract', 'fisa', 'certificat', 'raport', 'amendment']) {
  const t = load(path.join(sheet, 'templates', name + '.ts'));
  templates[name] = { page: t.page, html: t.html, letterhead: t.letterhead ?? null, paperId: t.paperId };
}
// The attestation has no form of its own: its sheet is written in its editor.
const editor = fs.readFileSync(path.join(sheet, 'AttestationSheetEditor.tsx'), 'utf8').replace(/\r\n/g, '\n');
const from = editor.indexOf('const template: SheetTemplate = {');
const to = editor.indexOf('\n};\n', from);
if (from < 0 || to < 0) throw new Error('The attestation template is not where it was.');
const { template } = load(path.join(sheet, 'x.ts'), 'export ' + editor.slice(from, to + 3).replace(': SheetTemplate', ''));
templates.attestation = template;

const out = path.join(mobile, 'assets', 'sheets');
fs.mkdirSync(out, { recursive: true });
const paper = fs.readFileSync(path.join(sheet, 'paper.json'));
fs.writeFileSync(path.join(out, 'paper.json'), paper);
for (const pages of Object.values(JSON.parse(paper))) {
  for (const page of pages) {
    for (const image of [page.image, page.image.replace('.png', '@2x.png')]) {
      fs.copyFileSync(path.join(web, 'public/sheets', image), path.join(out, image));
    }
  }
}
fs.writeFileSync(path.join(out, 'templates.json'), JSON.stringify(templates, null, 1) + '\n');
console.log(`features/registry/sheet -> assets/sheets/templates.json (${Object.keys(templates).join(', ')})`);

const fonts = path.join(mobile, 'assets', 'fonts', 'sheet');
fs.mkdirSync(fonts, { recursive: true });
for (const file of ['Carlito-Regular.ttf', 'Carlito-Bold.ttf', 'Carlito-LICENSE.txt']) {
  fs.copyFileSync(path.join(web, 'public', 'fonts', file), path.join(fonts, file));
  console.log(`public/fonts/${file} -> assets/fonts/sheet/${file}`);
}
