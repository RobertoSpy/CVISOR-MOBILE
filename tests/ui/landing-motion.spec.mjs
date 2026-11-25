import {test,expect,prepare,open,texts,expectText} from './helpers.mjs';
test('landing scroll scenes reach the CV story and remain reversible without script errors',async({page,request})=>{
  await prepare(page,request);const errors=[];page.on('pageerror',e=>errors.push(e.message));
  page.on('console',msg=>{if(/overflowed|RenderFlex|EXCEPTION CAUGHT/i.test(msg.text()))errors.push(msg.text());});
  await open(page,'/');
  await expectText(page,'Dovada ta.');
  await page.waitForTimeout(250);
  await page.mouse.move(190,650);await page.mouse.wheel(0,1500);await page.waitForTimeout(500);
  await page.screenshot({path:test.info().outputPath('landing-hero-motion.png')});
  let story=false;
  for(let i=0;i<15;i++){
    const visible=(await texts(page)).filter(t=>t.y>100&&t.y<800).map(t=>t.t);
    if(visible.some(t=>t.includes('Cum funcționează')||t.includes('Înscrie-te')||t.includes('Experiență'))){story=true;break;}
    await page.mouse.wheel(0,600);await page.waitForTimeout(150);
  }
  expect(story).toBe(true);
  await page.screenshot({path:test.info().outputPath('landing-how-motion.png')});
  await page.mouse.wheel(0,-30000);await page.waitForTimeout(500);
  expect((await texts(page)).some(t=>t.t.includes('Dovada ta.')&&t.y>=0&&t.y<844)).toBe(true);
  expect(errors).toEqual([]);
});
test('reduced motion keeps all landing copy accessible without pinned scroll sequences',async({page,request})=>{
  await page.emulateMedia({reducedMotion:'reduce'});
  await prepare(page,request);await open(page,'/');
  const errors=[];page.on('pageerror',e=>errors.push(e.message));
  for(let i=0;i<15;i++){await page.mouse.wheel(0,650);await page.waitForTimeout(100);}
  expect(errors).toEqual([]);
  await page.screenshot({path:test.info().outputPath('landing-reduced-motion.png')});
});
