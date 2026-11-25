import fs from 'node:fs';
import { createRequire } from 'node:module';
import { fileURLToPath } from 'node:url';
const require = createRequire(new URL('../tests/ui/package.json', import.meta.url));
const { chromium } = require('@playwright/test');
const origin = 'http://127.0.0.1:8092';
for (const [path,status,type] of [['/health',200,null],['/mobile',308,null],['/mobile/',200,'text/html'],['/mobile/app/profile',200,'text/html'],['/mobile/main.dart.js',200,'javascript'],['/mobile/pdfjs/pdf.min.mjs',200,'javascript'],['/mobile/pdfjs/pdf.worker.min.mjs',200,'javascript'],['/mobile/missing-worker.mjs',404,null]]) {
  const response = await fetch(origin + path, {redirect:'manual'});
  if (response.status !== status || type && !response.headers.get('content-type')?.includes(type)) throw new Error(`Bad production static response: ${path} ${response.status} ${response.headers.get('content-type')}`);
  if (path === '/mobile' && response.headers.get('location') !== '/mobile/') throw new Error('Flutter redirect must keep the public HTTPS origin');
  if (path === '/mobile/') {
    if (!(await response.text()).includes('<base href="/mobile/">')) throw new Error('Wrong production base href');
    if (!response.headers.get('content-security-policy')?.includes("'wasm-unsafe-eval'")) throw new Error('Missing Flutter WASM CSP');
  } else { await response.arrayBuffer(); }
}
const browser = await chromium.launch({headless:true});
try {
  const page = await browser.newPage({viewport:{width:390,height:844}});
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  await page.route('**/*', route => new URL(route.request().url()).hostname === '127.0.0.1' ? route.continue() : route.abort());
  await page.goto(origin + '/mobile/#/');
  await page.waitForSelector('flutter-view', {timeout:30000});
  await page.waitForTimeout(2000);
  if (await page.evaluate(() => typeof window.cvisorTexts !== 'undefined')) throw new Error('VERIFY hook leaked into production');
  await page.screenshot({path:fileURLToPath(new URL('../verification/production-web.png',import.meta.url))});
  if (errors.length) throw new Error(errors.join('\n'));
  fs.writeFileSync(new URL('../verification/production-web.json',import.meta.url),JSON.stringify({checkedAt:new Date().toISOString(),basePath:'/mobile/',mimeTypes:true,spa:true,verifyHook:false,scriptErrors:errors,api:'same-origin; unauthenticated landing smoke only'},null,2));
  console.log('Production /mobile/ headers, assets, PDF.js MIME and Flutter first frame verified; no VERIFY hook.');
} finally { await browser.close(); }
