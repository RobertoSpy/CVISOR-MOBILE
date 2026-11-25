import fs from 'node:fs';
import { test, expect, prepare, authenticate, open, texts, route } from './helpers.mjs';
import { appRoutes, publicRoutes, authRoutes, concreteRoute } from '../../tool/route-catalog.mjs';

// Navigation coverage is deliberately separate from action/state and pixel-parity coverage.
const settings=appRoutes.filter(p=>p.startsWith('/settings'));
const groups=[
  ['public',null,[...publicRoutes,...authRoutes]],
  ['student','student',[...appRoutes.filter(p=>p==='/app'||p.startsWith('/app/')),...settings]],
  ['organization','organization',[...appRoutes.filter(p=>p==='/organization'||p.startsWith('/organization/')),...settings]],
  ['faculty','faculty_official',[...appRoutes.filter(p=>p==='/faculty'||p.startsWith('/faculty/')),...settings]],
  ['admin','admin',[...appRoutes.filter(p=>p==='/admin'||p.startsWith('/admin/')),...settings]],
];
for (const [name,role,paths] of groups) test(`route audit: ${name} opens every declared screen`,async({page,context,request})=>{
  test.setTimeout(240000);
  await prepare(page,request);
  if(role) await authenticate(context,role);
  const rows=[];
  let errors=[];
  page.on('pageerror',e=>errors.push(e.message));
  try {
    for(const path of paths) {
      errors=[];
      const concrete=concreteRoute(path);
      await open(page,concrete);
      await page.waitForLoadState('networkidle',{timeout:15000}).catch(()=>{});
      // Cupertino routes retain the outgoing page during their 500ms transition.
      await page.waitForTimeout(600);
      await expect.poll(async()=> (await texts(page)).length,{timeout:10000}).toBeGreaterThan(1);
      const painted=(await texts(page)).map(t=>t.t);
      const placeholder=painted.some(t=>t.includes('Ecran în lucru.'));
      const loadErrors=painted.filter(t=>/nu (?:am putut|s-au putut)|eroare la|failed to load|could not load/i.test(t));
      rows.push({declared:path,opened:concrete,resolved:await route(page),placeholder,scriptErrors:[...errors],loadErrors,firstTexts:painted.slice(0,10),scope:'initial navigation with synthetic API; actions and visual parity not established'});
    }
  } finally {
    fs.writeFileSync(test.info().outputPath(`routes-${name}.json`),JSON.stringify({role:name,rows},null,2));
  }
  expect(rows.filter(r=>r.placeholder||r.scriptErrors.length),JSON.stringify(rows.filter(r=>r.placeholder||r.scriptErrors.length))).toEqual([]);
});
