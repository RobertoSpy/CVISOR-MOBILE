import { backendRequire } from './repositories.mjs';
import { test, expect, prepare, authenticate, open, expectText, revealText, tapText, findText } from './helpers.mjs';
const schemas = backendRequire('./src/modules/volunteer-contracts/volunteerContracts.validator.js');
const clauses = 'Clauzele contractului și protecția voluntarului sunt respectate de ambele părți.';
const initial = {id:7,student_id:1,student_name:'Ana Contract',student_email:'ana@example.test',status:'active',register_number:12,registered_at:'2026-01-01',start_date:'2026-01-01',end_date:null,activities:'Organizarea evenimentelor educaționale',schedule:'4 ore pe săptămână',rights_obligations:clauses,protection:clauses,volunteer_signed_at:'2026-01-02',certificate_list:[]};
async function setup(page,context,request,{contracts=[],failCreateOnce=false,failDefaultsOnce=false,volunteers=[{student_id:1,student_name:'Ana Contract',status:'active',org_role:'Voluntar'}]}={}) {
  await prepare(page,request);await authenticate(context,'organization');
  const state={contracts:structuredClone(contracts),writes:[]};
  // These cases cover the supported legacy register when the registry module is disabled.
  // The enabled module uses /api/registry and is exercised by registry-signature.spec.mjs.
  await page.route('**/api/registry/*/context', route => route.fulfill({
    status: 404, json: { code: 'FEATURE_COMING_SOON' },
  }));
  await page.route('**/api/volunteers/org',route=>route.fulfill({json:{volunteers}}));
  await page.route('**/api/volunteer-contracts/**',async route=>{
    const req=route.request(),url=new URL(req.url()),p=url.pathname.replace('/api/volunteer-contracts','');
    const method=req.method(),body=method==='GET'?null:req.postDataJSON();
    const send=json=>route.fulfill({json});
    if(p==='/org/legal')return send({complete:true,legal_name:'Asociația Test',fiscal_code:'12345678'});
    if(p==='/org/register')return send({contracts:state.contracts});
    if(p==='/org/defaults'){
      if(failDefaultsOnce){failDefaultsOnce=false;return route.fulfill({status:503,json:{message:'Clauzele nu sunt disponibile temporar.'}});}
      return send({rights_obligations:clauses,protection:clauses});
    }
    if(p.endsWith('/certificate-preview'))return send({period_start:'2026-01-01',period_end:'2026-10-01',hours:12,activities:'Activități educaționale confirmate',responsibilities:'Organizare',skills:'Comunicare',coordinator_name:'Coordonator',meetings_attended:2});
    if(method!=='GET')state.writes.push({p,method,body});
    if(p==='/org'&&method==='POST'&&failCreateOnce){failCreateOnce=false;return route.fulfill({status:503,json:{message:'Salvarea nu este disponibilă temporar.'}});}
    const check = schema=>{const result=schema.safeParse(body);expect(result.success,JSON.stringify(result.error?.issues)).toBe(true);};
    if(p==='/org'&&method==='POST'){check(schemas.createContractSchema);const c={...initial,...body,id:8,status:'draft',register_number:null,volunteer_signed_at:null};state.contracts.push(c);return send(c);}
    if(p==='/org/paper'){check(schemas.paperContractSchema);const c={...initial,...body,id:8,status:'active',source:'paper'};state.contracts.push(c);return send(c);}
    if(p==='/org/bulk'){check(schemas.bulkContractSchema);state.contracts.push({...initial,id:8,status:'draft',register_number:null});return send({created:[8],skipped:[],sent:0});}
    const c=state.contracts.find(c=>c.id===Number(p.match(/\d+/)?.[0]));
    if(p.endsWith('/send')){c.status='awaiting_volunteer';c.register_number=13;return send(c);}
    if(p.endsWith('/terminate')){check(schemas.terminateSchema);c.status='terminated';c.terminated_at='2026-11-15';return send(c);}
    if(p.endsWith('/certificates')){check(schemas.certificateSchema);return send({...body,id:1,number:1,contract_id:c.id,issued_at:'2026-11-15',verify_uuid:'12345678-abcd-1234-5678-123456789abc',org_identity:{legal_name:'Asociația Test'},volunteer_name:'Ana Contract'});}
    if(method==='PATCH'){check(schemas.updateContractSchema);Object.assign(c,body);return send(c);}
    if(method==='DELETE'){state.contracts=state.contracts.filter(x=>x!==c);return send({ok:true});}
    if(c)return send(c);
    return route.fulfill({status:501,json:{message:'Unmodeled register request '+method+' '+p}});
  });
  await open(page,'/organization/registru-voluntari');
  await expectText(page,'Contract nou');
  return state;
}
async function field(page,label,value){
  await revealText(page,label,{partial:false});
  const t=await findText(page,label);
  await page.mouse.click(t.x+Math.min(t.w/2,60),t.y+t.h/2+4);
  await page.keyboard.press('ControlOrMeta+A');await page.keyboard.type(value);
}
async function click(page,label){await revealText(page,label);await tapText(page,label);}

test('register creates and edits a draft, then signs and sends it with confirmation',async({page,context,request})=>{
  const state=await setup(page,context,request);
  await tapText(page,'Contract nou');
  await field(page,'Activitățile convenite','Organizarea atelierelor pentru studenți');
  await field(page,'Timpul activității','4 ore săptămânal');
  await click(page,'Salvează ciorna');
  await expect.poll(()=>state.writes.filter(x=>x.p==='/org').length).toBe(1);
  await click(page,'Editează');
  await field(page,'Activitățile convenite','Activități actualizate pentru voluntari');
  await click(page,'Salvează ciorna');
  await expect.poll(()=>state.writes.filter(x=>x.method==='PATCH').length).toBe(1);
  await click(page,'Semnează și trimite');await tapText(page,'Confirmă');
  await expect.poll(()=>state.contracts[0]?.status).toBe('awaiting_volunteer');
  await expectText(page,'Așteaptă semnătura voluntarului');
  await page.screenshot({path:test.info().outputPath('organization-register.png')});
});
test('register imports an existing paper contract with its number',async({page,context,request})=>{
  const state=await setup(page,context,request);
  await tapText(page,'Importă de pe hârtie');
  await field(page,'Număr în registru','42');
  await field(page,'Activitățile convenite','Mentorat pentru studenți');
  await click(page,'Înregistrează contractul');
  await expect.poll(()=>state.writes.find(x=>x.p==='/org/paper')?.body.register_number).toBe(42);
});
test('register recovers the draft form after loading clauses initially fails',async({page,context,request})=>{
  const state=await setup(page,context,request,{failDefaultsOnce:true});
  await tapText(page,'Contract nou');
  await expectText(page,'Clauzele nu sunt disponibile temporar.');
  await tapText(page,'Reîncearcă');
  await field(page,'Activitățile convenite','Activități după reîncărcarea clauzelor');
  await field(page,'Timpul activității','4 ore săptămânal');
  await click(page,'Salvează ciorna');
  await expect.poll(()=>state.contracts.length).toBe(1);
});
test('editing a draft preserves its role and department when one other volunteer is eligible',async({page,context,request})=>{
  const draft={...initial,status:'draft',register_number:null,role_name:'Coordonator proiect',department_name:'Design'};
  const state=await setup(page,context,request,{contracts:[draft],volunteers:[
    {student_id:1,student_name:'Ana Contract',status:'active',org_role:'Alt rol curent'},
    {student_id:2,student_name:'Alt Voluntar',status:'active',org_role:'Voluntar marketing',department_name:'Marketing'},
  ]});
  await click(page,'Editează');await click(page,'Salvează ciorna');
  await expect.poll(()=>state.writes.filter(x=>x.method==='PATCH').length).toBe(1);
  const saved=state.writes.find(x=>x.method==='PATCH').body;
  expect(saved.role_name).toBe('Coordonator proiect');expect(saved.department_name).toBe('Design');
});
test('register keeps draft fields after a failed save and allows retry',async({page,context,request})=>{
  const state=await setup(page,context,request,{failCreateOnce:true});
  await tapText(page,'Contract nou');
  await field(page,'Activitățile convenite','Activități păstrate după eroare');
  await field(page,'Timpul activității','4 ore săptămânal');
  await click(page,'Salvează ciorna');
  await expect.poll(()=>state.writes.filter(x=>x.p==='/org').length).toBe(1);
  await click(page,'Salvează ciorna');
  await expect.poll(()=>state.contracts.length).toBe(1);
  expect(state.contracts[0].activities).toBe('Activități păstrate după eroare');
});
test('register bulk creation submits selected volunteers and reports partial results',async({page,context,request})=>{
  const state=await setup(page,context,request);
  await tapText(page,'Mai mulți voluntari');
  await field(page,'Activitățile convenite','Coordonarea atelierelor educaționale');
  await field(page,'Timpul activității','4 ore pe săptămână');
  await click(page,'Creează ciorne');
  await expect.poll(()=>state.writes.find(x=>x.p==='/org/bulk')?.body.student_ids).toEqual([1]);
});
test('register issues a certificate without preview-only fields, then ends a contract',async({page,context,request})=>{
  const state=await setup(page,context,request,{contracts:[initial]});
  await click(page,'Certificat de voluntariat');
  await field(page,'Ore de voluntariat','12,5');
  await click(page,'Eliberează certificatul');
  await expect.poll(()=>state.writes.filter(x=>x.p.endsWith('/certificates')).length).toBe(1);
  expect(state.writes.find(x=>x.p.endsWith('/certificates')).body.meetings_attended).toBeUndefined();
  expect(state.writes.find(x=>x.p.endsWith('/certificates')).body.hours).toBe(12.5);
  await expectText(page,'Descarcă PDF');
  await page.mouse.click(28,28);
  await expectText(page,'Registru');
  await click(page,'Încetează');await click(page,'Încetează contractul');
  await expect.poll(()=>state.contracts[0].status).toBe('terminated');
});
