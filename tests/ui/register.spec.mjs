import { backendRequire } from './repositories.mjs';
import { test, expect, prepare, authenticate, open, texts, findText, expectText, revealText, tapText } from './helpers.mjs';
const schemas = backendRequire('./src/modules/volunteer-contracts/volunteerContracts.validator.js');
const documents = backendRequire('./src/modules/registry-documents/registryDocuments.validator.js');
const clauses = 'Clauzele contractului și protecția voluntarului sunt respectate de ambele părți.';
const confirmed = {group:'Educație',activities:'Activități educaționale confirmate',results:'Un atelier livrat',minutes:750,hours_ids:[1]};
const initial = {id:7,person_id:5,student_id:1,student_name:'Ana Contract',student_email:'ana@example.test',status:'active',register_number:12,registered_at:'2026-01-01',start_date:'2026-01-01',end_date:null,activities:'Organizarea evenimentelor educaționale',schedule:'4 ore pe săptămână',rights_obligations:clauses,protection:clauses,volunteer_signed_at:'2026-01-02',certificate_list:[]};
async function setup(page,context,request,{contracts=[],failCreateOnce=false,volunteers=[{student_id:1,student_name:'Ana Contract',status:'active',org_role:'Voluntar'}]}={}) {
  await prepare(page,request);await authenticate(context,'organization');
  const state={contracts:structuredClone(contracts),writes:[]};
  // These cases cover the supported legacy register when the registry module is disabled.
  // The enabled module uses /api/registry and is exercised by registry-signature.spec.mjs.
  await page.route('**/api/registry/*/context', route => route.fulfill({
    status: 404, json: { code: 'FEATURE_COMING_SOON' },
  }));
  await page.route('**/api/volunteers/org',route=>route.fulfill({json:{volunteers}}));
  const handleContractRoute=async route=>{
    const req=route.request(),url=new URL(req.url());
    const p=url.pathname.replace(/^\/api\/registry\/\d+/,'').replace('/api/volunteer-contracts','');
    const method=req.method(),body=method==='GET'?null:req.postDataJSON();
    const send=json=>route.fulfill({json});
    if(p==='/context')return send({org_id:2,org_name:'Audit Organization',role:'Organizație',is_org:true,permissions:{},settings:{}});
    if(p==='/org/legal'||p==='/legal')return send({complete:true,legal_name:'Asociația Test',fiscal_code:'12345678'});
    if((p==='/org/register'||p==='/contracts')&&method==='GET')return send({contracts:state.contracts});
    if(p==='/contracts/suggestions'){
      if(state.failDefaults){state.failDefaults=false;return route.fulfill({status:503,json:{message:'Clauzele nu sunt disponibile temporar.'}});}
      return send({suggestions:volunteers.map(p=>({...p,full_name:p.full_name??p.student_name,draft:{rights_obligations:clauses,protection:clauses}}))});
    }
    if(p==='/people')return send({people:volunteers.map(p=>({...p,person_id:p.student_id===1?5:5+p.student_id,full_name:p.full_name??p.student_name}))});
    // The lists „De făcut” and a volunteer's file read beside the contracts: empty here.
    const empty={'/documents':{documents:[]},'/hours':{hours:[]},'/tasks':{tasks:[]},'/attestations':{attestations:[]},'/dues':{members:[]},'/evaluation-contracts':{contracts:[]},'/ledger':{total_minutes:0,lines:[],excluded:[]},'/score/entries':{entries:[]},'/contracts/volunteer/1':{address:'',phone:'',email:'',has_cnp:false}};
    if(method==='GET'&&empty[p])return send(empty[p]);
    if(p==='/next-numbers')return send({contract:13,certificate:1,attestation:1,activity_report:1,from:{}});
    if(p==='/org/defaults'||p==='/defaults'){
      return send({rights_obligations:clauses,protection:clauses});
    }
    if(p.endsWith('/certificate-preview'))return send({period_start:'2026-01-01',period_end:'2026-10-01',total_minutes:750,rows:[confirmed],lines:[{id:1}],suggested:{skills:'Comunicare',coordinator_name:'Coordonator'},missing:[]});
    if(method!=='GET')state.writes.push({p,method,body});
    if((p==='/org'||p==='/contracts')&&method==='POST'&&failCreateOnce){failCreateOnce=false;return route.fulfill({status:503,json:{message:'Salvarea nu este disponibilă temporar.'}});}
    const check = schema=>{const result=schema.safeParse(body);expect(result.success,JSON.stringify(result.error?.issues)).toBe(true);};
    if((p==='/org'||p==='/contracts')&&method==='POST'){check(schemas.createContractSchema);const c={...initial,...body,id:8,status:'draft',register_number:null,volunteer_signed_at:null};state.contracts.push(c);return send(c);}
    if(p==='/org/paper'||p==='/contracts/paper'){check(schemas.paperContractSchema);const c={...initial,...body,id:8,status:'active',source:'paper'};state.contracts.push(c);return send(c);}
    if(p==='/org/bulk'||p==='/contracts/bulk'){check(schemas.bulkContractSchema);state.contracts.push({...initial,id:8,status:'draft',register_number:null});return send({created:[8],skipped:[],sent:0});}
    const c=state.contracts.find(c=>c.id===Number(p.match(/\d+/)?.[0]));
    if(p.endsWith('/send')){c.status='awaiting_volunteer';c.register_number=13;return send(c);}
    if(p.endsWith('/terminate')){check(schemas.terminateSchema);c.status='terminated';c.terminated_at='2026-11-15';return send(c);}
    if(p.endsWith('/certificates')){check(documents.certificateSchema);return send({documents:[{id:1,kind:'certificate'},{id:2,kind:'activity_report'}]});}
    if(method==='PATCH'){check(schemas.updateContractSchema);Object.assign(c,body);return send(c);}
    if(method==='DELETE'){state.contracts=state.contracts.filter(x=>x!==c);return send({ok:true});}
    if(c)return send(c);
    return route.fulfill({status:501,json:{message:'Unmodeled register request '+method+' '+p}});
  };
  await page.route('**/api/registry/**',handleContractRoute);
  await page.route('**/api/volunteer-contracts/**',handleContractRoute);
  await open(page,'/organization/registru-voluntari?tab=contracts');
  await expectText(page,'Contract nou');
  return state;
}
async function field(page,label,value){
  const t=await revealText(page,label,{partial:true});
  await page.mouse.click(t.x+Math.min(t.w/2,60),t.y+t.h+18);
  await page.keyboard.press('ControlOrMeta+A');await page.keyboard.insertText(value);
}
async function click(page,label){await revealText(page,label);await tapText(page,label,{last:true});}
/** Writes in a field of a document's sheet, found by what it shows (its hint, or what it already says). */
async function write(page,shown,value){
  const t=await revealText(page,shown);
  await page.mouse.click(t.x+Math.min(t.w/2,40),t.y+t.h/2);
  await page.keyboard.press('ControlOrMeta+A');await page.keyboard.insertText(value);
  await page.waitForTimeout(250);
}
/** An action of the document's editor: on a phone it is in the menu of the floating button, whose text says what is left to do. */
async function option(page,label){
  // The keyboard's field first: the button closes it, and the page moves.
  await page.waitForTimeout(400);
  const button=(await texts(page)).filter(t=>/Opțiuni$|^Mai e de completat/.test(t.t)&&t.y>page.viewportSize().height-90).at(-1);
  expect(button,'the floating options button').toBeTruthy();
  await page.mouse.click(button.x+button.w/2,button.y+button.h/2);
  await page.waitForTimeout(500);
  await tapText(page,label,{last:true});
  // The next document opens from its top.
  await page.waitForTimeout(700);
}
async function next(page){await option(page,'Continuă →');}
/** A new contract, from the choice of the volunteer through its four documents, up to the last „Salvează”. */
async function writeContract(page,{activities,schedule='4 ore săptămânal'}){
  await click(page,'Alege');
  await tapText(page,'Ana Contract');
  await write(page,'Departamentul','Educație');
  await next(page);
  await write(page,'Activități (fișa de voluntariat)',activities);
  await write(page,'Program',schedule);
  await next(page);await next(page);
}
/** Rarer actions of the register are under „Mai multe”. */
async function more(page,label){await click(page,'Mai multe');await tapText(page,label);}
/** A line of the register opens the contract in its volunteer's file. */
async function openContract(page,name='Ana Contract'){await tapText(page,name,{last:true});}
async function chooseVolunteer(page,name='Ana Contract'){
  await click(page,'Alege');
  await tapText(page,name);
  await click(page,'Continuă');
}

test('register creates and edits a draft, then signs and sends it with confirmation',async({page,context,request})=>{
  const state=await setup(page,context,request);
  await tapText(page,'Contract nou');
  await writeContract(page,{activities:'Organizarea atelierelor pentru studenți'});
  await option(page,'Salvează');
  await expect.poll(()=>state.writes.filter(x=>x.p==='/contracts').length).toBe(1);
  await openContract(page);
  await click(page,'Editează');
  await next(page);
  await write(page,'Organizarea atelierelor pentru studenți','Activități actualizate pentru voluntari');
  // A draft already in the register keeps what was written at every step.
  await next(page);
  await expect.poll(()=>state.writes.filter(x=>x.method==='PATCH').length).toBe(1);
  expect(state.contracts[0].activities).toBe('Activități actualizate pentru voluntari');
  // The way back is the arrow at the left of the editor's bar; nothing is unsaved, so it leaves at once.
  const title=await findText(page,'Editează · Ana Contract');
  await page.mouse.click(title.x-32,title.y+14);
  await page.waitForTimeout(800);
  await click(page,'Trimite la semnat');
  // The number it takes in the register is confirmed first.
  await expectText(page,'Numărul documentului',{partial:true});
  await tapText(page,'Trimite la semnat',{last:true});
  await expect.poll(()=>state.contracts[0]?.status).toBe('awaiting_volunteer');
  await expectText(page,'Așteaptă voluntarul');
  await page.screenshot({path:test.info().outputPath('organization-register.png')});
});
test('register imports an existing paper contract with its number',async({page,context,request})=>{
  const state=await setup(page,context,request);
  await more(page,'Contract pe hârtie');
  await click(page,'Alege');
  await tapText(page,'Ana Contract');
  await field(page,'Numărul din registru','42');
  // The day the paper contract started is asked for: its period comes from it.
  const start=await revealText(page,'Data începerii',{partial:true,last:false});
  await page.mouse.click(start.x+60,start.y+start.h+26);
  await page.waitForTimeout(600);
  await tapText(page,'1',{last:true});
  await expect.poll(async()=>(await texts(page)).some(t=>/^01 \S+ \d{4}$/.test(t.t))).toBe(true);
  await field(page,'Activități (fișa de voluntariat)','Mentorat pentru studenți');
  await click(page,'Salvează');
  await expect.poll(()=>state.writes.find(x=>x.p==='/contracts/paper')?.body.register_number).toBe(42);
});
test('register recovers the contract sheet after loading clauses initially fails',async({page,context,request})=>{
  const state=await setup(page,context,request);
  // Fails for the press that follows: „De făcut” already read the suggestions once.
  state.failDefaults=true;
  await tapText(page,'Contract nou');
  await expectText(page,'Clauzele nu sunt disponibile temporar.');
  await tapText(page,'Încearcă din nou');
  await writeContract(page,{activities:'Activități după reîncărcarea clauzelor'});
  await option(page,'Salvează');
  await expect.poll(()=>state.contracts.length).toBe(1);
});
test('editing a draft preserves its role and department when one other volunteer is eligible',async({page,context,request})=>{
  const draft={...initial,status:'draft',register_number:null,role_name:'Coordonator proiect',department_name:'Design'};
  const state=await setup(page,context,request,{contracts:[draft],volunteers:[
    {student_id:1,student_name:'Ana Contract',status:'active',org_role:'Alt rol curent'},
    {student_id:2,student_name:'Alt Voluntar',status:'active',org_role:'Voluntar marketing',department_name:'Marketing'},
  ]});
  await openContract(page);
  await click(page,'Editează');
  await next(page);await next(page);await next(page);
  await option(page,'Salvează');
  await expect.poll(()=>state.writes.filter(x=>x.method==='PATCH').length).toBe(1);
  const saved=state.writes.find(x=>x.method==='PATCH').body;
  expect(saved.role_name).toBe('Coordonator proiect');expect(saved.department_name).toBe('Design');
});
test('register keeps draft fields after a failed save and allows retry',async({page,context,request})=>{
  const state=await setup(page,context,request,{failCreateOnce:true});
  await tapText(page,'Contract nou');
  await writeContract(page,{activities:'Activități păstrate după eroare'});
  await option(page,'Salvează');
  await expect.poll(()=>state.writes.filter(x=>x.p==='/contracts').length).toBe(1);
  await expectText(page,'Salvarea nu este disponibilă temporar.');
  await option(page,'Salvează');
  await expect.poll(()=>state.contracts.length).toBe(1);
  expect(state.contracts[0].activities).toBe('Activități păstrate după eroare');
});
test('register bulk creation submits selected volunteers and reports partial results',async({page,context,request})=>{
  const state=await setup(page,context,request);
  await more(page,'Contracte în masă');
  await tapText(page,'Ana Contract',{last:true});
  await field(page,'Activități (fișa de voluntariat)','Coordonarea atelierelor educaționale');
  await field(page,'Program','4 ore pe săptămână');
  await click(page,'Salvează');
  await expect.poll(()=>state.writes.find(x=>x.p==='/contracts/bulk')?.body.student_ids).toEqual([1]);
});
test('register issues a certificate without preview-only fields, then ends a contract',async({page,context,request})=>{
  const state=await setup(page,context,request,{contracts:[initial]});
  await openContract(page);
  await click(page,'Emite certificat');
  await revealText(page,'Total confirmat: 12,5 h');
  await next(page);
  await option(page,'Emite certificat');
  await expectText(page,'Numărul documentului',{partial:true});
  await tapText(page,'Emite certificat',{last:true});
  await expect.poll(()=>state.writes.filter(x=>x.p.endsWith('/certificates')).length).toBe(1);
  expect(state.writes.find(x=>x.p.endsWith('/certificates')).body.meetings_attended).toBeUndefined();
  expect(state.writes.find(x=>x.p.endsWith('/certificates')).body.rows).toEqual([confirmed]);
  await click(page,'Încetează');
  await click(page,'Alege');
  await tapText(page,'Acordul părților');
  await field(page,'Motivul','Încheiere conform acordului părților');
  await click(page,'Încetează');
  await expect.poll(()=>state.contracts[0].status).toBe('terminated');
});
