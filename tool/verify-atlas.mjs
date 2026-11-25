import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';
import { sourceFingerprint } from './source-fingerprint.mjs';
const { chromium } = createRequire(new URL('../tests/ui/package.json',import.meta.url))('@playwright/test');
const origin = 'http://127.0.0.1:8091';
const status = await (await fetch(origin+'/status.json')).json();
if (!status.checksMatchCurrentSource || status.sourceFingerprint !== sourceFingerprint()) throw new Error('Stale atlas checks.');
const module = await fetch(origin+'/flutter/pdfjs/pdf.min.mjs');
if (!module.ok || !module.headers.get('content-type').includes('javascript')) throw new Error('Bad local PDF.js MIME type.');
await module.arrayBuffer();
const browser = await chromium.launch({headless:true});
try {
  const page = await browser.newPage({viewport:{width:1280,height:900}});
  const errors=[]; page.on('pageerror',e=>errors.push(e.message));
  await page.goto(origin+'/status.html');
  await page.frameLocator('#preview').locator('flutter-view').waitFor({timeout:30000});
  await page.waitForTimeout(1000);
  await page.screenshot({path:fileURLToPath(new URL('../verification/atlas-preview.png',import.meta.url))});
  if(errors.length) throw new Error(errors.join('\n'));
  const target=new URL('../verification/checks.json',import.meta.url);
  const data=JSON.parse(fs.readFileSync(target,'utf8'));
  data.atlas={localUrl:origin+'/status.html',http:200,flutterIframeLoaded:true,scriptErrors:0,pdfJsMimeVerified:true,remoteClaudeUpdated:false,checkedAt:new Date().toISOString()};
  fs.writeFileSync(target,JSON.stringify(data,null,2));
  console.log(JSON.stringify(data.atlas));
} finally { await browser.close(); }
