import {test,expect,prepare,open,tapText,expectText,authenticate,revealText} from './helpers.mjs';
test('Google web OAuth keeps the Flutter route and the invitation edited in signup',async({page,request,context})=>{
  await prepare(page,request);
  await page.route('**/api/auth/providers',route=>route.fulfill({json:{google:true,googleNative:true,googleServerClientId:'public-client.apps.googleusercontent.com'}}));
  await page.route('**/api/referrals/check?*',route=>route.fulfill({json:{valid:true}}));
  let start;
  await page.route('**/api/auth/oauth/google?*',async route=>{
    start=new URL(route.request().url());
    await authenticate(context,'student');
    await route.fulfill({status:302,headers:{location:'/#/app'}});
  });
  await open(page,'/register/cont?ref=INVITE42&redirect=%2Fapp%2Fcv');
  await revealText(page,'INVITE42');
  const value=await page.evaluate(()=>JSON.parse(window.cvisorTexts()).find(t=>t.t==='INVITE42'));
  await page.mouse.click(value.x+30,value.y+value.h/2);
  await page.keyboard.press('ControlOrMeta+A');await page.keyboard.type('EDITED42');
  await revealText(page,'Continuă cu Google');
  await page.screenshot({path:test.info().outputPath('google-signin.png')});
  await tapText(page,'Continuă cu Google');
  await expect.poll(()=>start?.searchParams.get('ref')).toBe('EDITED42');
  expect(start.searchParams.get('intent')).toBe('signup');
  expect(start.searchParams.get('redirect')).toBe('/#/app/cv');
  await page.waitForFunction(()=>typeof window.cvisorTexts==='function');
  await expectText(page,'CVISOR');
});
test('Google button stays hidden when the provider is not configured',async({page,request})=>{
  await prepare(page,request);
  await page.route('**/api/auth/providers',route=>route.fulfill({json:{google:false,googleNative:false,googleServerClientId:null}}));
  await open(page,'/login');
  const paragraphs=await page.evaluate(()=>JSON.parse(window.cvisorTexts()).map(t=>t.t));
  expect(paragraphs).not.toContain('Continuă cu Google');
});
