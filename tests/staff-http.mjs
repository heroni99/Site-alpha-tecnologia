import assert from 'node:assert/strict';
import { pathToFileURL } from 'node:url';
import { resolve } from 'node:path';

const entry = process.argv[2];
const origin = 'https://preview.example.invalid';
const api = 'https://auth.example.invalid';
process.env.SUPABASE_URL = api;
process.env.SUPABASE_PUBLISHABLE_KEY = 'local-test-key';
process.env.SUPABASE_SECRET_KEY = 'mock-server-key';
process.env.STAFF_APP_ORIGIN = origin;
const encode = (obj) => Buffer.from(JSON.stringify(obj)).toString('base64url');
const makeToken = (aal, sub='10000000-0000-4000-8000-000000000001') => [encode({ alg: 'HS256', typ: 'JWT' }), encode({
  aal,
  sub,
  exp: Math.floor(Date.now() / 1000) + 3600,
}), 'mock-signature'].join('.');
let token = makeToken('aal2');
const factorId = '20000000-0000-4000-8000-000000000002';
const pendingId = '20000000-0000-4000-8000-000000000001';
let replaced = false;
const user = { id: '10000000-0000-4000-8000-000000000001', email: 'owner@example.invalid' };
let rateAllowed = true;
let creations=0,edits=0,canEdit=true,revision=0;
let profileFields={};
let recovered = false;
let verified = false;
const calls = [];
let menuCalls = 0;
let userCalls = 0;
let orderRevision = 0;
let expired = false;
const techId='10000000-0000-4000-8000-000000000002';
const technician=makeToken('aal1',techId);
let owner = true;
let active = true;

globalThis.fetch = async (input, init) => {
  const req = new Request(input, init);
  const url = new URL(req.url);
  if(url.origin==='https://viacep.com.br'){
    assert.equal(url.pathname,'/ws/12345678/json/');
    return Response.json({logradouro:'Rua de teste',localidade:'Cidade fictícia',uf:'SP'});
  }
  assert.equal(url.origin, api);
  calls.push(url.pathname.split('/').at(-1));
  if (url.pathname === '/auth/v1/token') {
    return Response.json({ access_token: token, refresh_token: 'mock-refresh', token_type: 'bearer', expires_in: 3600, user });
  }
  if (url.pathname === '/rest/v1/rpc/alpha_take_auth_attempt') {
    assert.equal(req.headers.get('apikey'), 'mock-server-key');
    return Response.json(rateAllowed);
  }
  if (url.pathname === '/auth/v1/recover') {
    assert.equal(url.searchParams.get('redirect_to'), origin + '/acesso/senha');
    recovered = true;
    return Response.json({});
  }
  if (url.pathname === '/auth/v1/verify') {
    const { type, token_hash } = await req.json();
    assert.equal(type, 'recovery');
    assert.equal(token_hash, 'test-token-for-recovery');
    if (verified) return Response.json({ code: 'otp_expired', msg: 'Expired token' }, { status: 403 });
    verified = true;
    return Response.json({ access_token: token, refresh_token: 'mock-refresh', token_type: 'bearer', expires_in: 3600, user });
  }
  if(url.pathname==='/rest/v1/rpc/alpha_tracking_public_view'){
    const {order_number}=await req.json();
    return Response.json(order_number==='OS-TESTE'?{number:'OS-TESTE',equipment:'Notebook de teste',received_at:'2026-12-11T13:00Z',due_on:'2026-12-16',status:'Em manutenção',photos:[],documents:[],timeline:[
      {status:'Equipamento recebido',date:'2026-12-11T13:00Z'},{status:'Em análise técnica',date:'2026-12-12T16:00Z'},{status:'Em manutenção',date:'2026-12-13T14:00Z'}
    ]}:null);
  }
  const tech=req.headers.get('authorization')==='Bearer '+technician;
  if(!tech)assert.ok(req.headers.get('authorization')==='Bearer '+token);
  switch (url.pathname) {
    case '/auth/v1/factors/' + pendingId:
      assert.equal(req.method, 'DELETE');
      replaced = true;
      return Response.json({id:pendingId});
    case '/auth/v1/factors':
      assert.equal(replaced, true);
      user.factors = [{id:factorId, factor_type:'totp', status:'unverified'}];
      return Response.json({id:factorId, type:'totp', totp:{
        secret:'MOCK-ONLY', qr_code:'<svg xmlns="http://www.w3.org/2000/svg"><path fill="#000" /></svg>'
      }});
    case '/auth/v1/user':
      userCalls++;
      if(expired)return Response.json({code:'bad_jwt',msg:'expired'},{status:401});
      if(tech)return Response.json({id:techId});
      if (req.method === 'PUT') assert.equal((await req.json()).password, 'new-test-password');
      return Response.json(user);
    case '/rest/v1/rpc/alpha_current_staff':
      return Response.json(active ? [{ display_name: tech?'Técnico fictício':'Pessoa de teste', owner:owner&&!tech }] : []);
    case '/rest/v1/rpc/alpha_owner_mfa_required':
      return Response.json(true);
    case '/rest/v1/rpc/alpha_order_overview':
      return Response.json({ open: 3, late: 1, today: 1, statuses: [{ label: 'Em manutenção', total: 3 }] });
    case '/rest/v1/rpc/alpha_can_use_crm':
      return Response.json(false);
    case '/rest/v1/rpc/alpha_business_capabilities':
      menuCalls++;
      if(tech){await new Promise(r=>setTimeout(r,10));return Response.json({stock:false,finance:false,warranty:false,reports:false})}
      return Response.json({ stock: owner, finance: owner, warranty: false, reports: owner });
    case '/rest/v1/rpc/alpha_finance_data':
      return Response.json(owner ? {can_manage:true, can_discount:true, entities:[{id:'1',name:'Loja de teste'}],
        categories:[], methods:[], invoices:[{id:'i',description:'Teste',direction:'receivable'}],
        accounts:[{id:'a',invoice_id:'i',paid:1000,amount:16500,due_on:'2020-01-01',installment:1}],
        payments:[],cash:[],costs:[],orders:[],purchases:[]} : null);
    case '/rest/v1/rpc/alpha_find_customers': {
      const {search_text}=await req.json();
      return Response.json(['Ana Teste','Bruno Exemplo','Carla Demonstração','Daniel Teste'].filter(n=>n.includes(search_text)).map((display_name,i)=>({id:'fixture-'+i,display_name,whatsapp:'551800000000'+i})));
    }
    case '/rest/v1/rpc/alpha_business_report': {
      if(!owner)return Response.json({code:'42501'},{status:403});
      const {date_from,date_to}=await req.json();
      const daily=[12000,30000,0,44000,19000,24000,39500,66000,0,29000,57000,35000,26000].map((amount,i)=>({report_day:'2026-12-'+String(i+1).padStart(2,'0'),amount})).filter(d=>d.report_day>=date_from&&d.report_day<=date_to&&d.amount);
      const billed=daily.reduce((v,r)=>v+r.amount,0);
      return Response.json({billed,gross_profit:billed*.6,direct_cost:billed*.4,average_ticket:billed/10,financial_result:billed*.5,expenses:billed*.3,received:billed*.8,
        daily,approved:billed?9:0,declined:billed?3:0,conversion:billed?75:0,opened:14,completed:8,open_now:6,warranty_returns:1,unlinked_revenue:0,
        order_profit:[],services:[],profitable_services:[],stock_alerts:[],categories:[],expense_categories:[],
        demand:[{category:'Notebook',total:8},{category:'Console',total:4},{category:'Celular',total:2}],technicians:[{technician:'Equipe teste',completed:8}]});
    }
    case '/rest/v1/rpc/alpha_search_serial':return Response.json([{id:user.id,number:'SERIE-TESTE'}]);
    case '/rest/v1/rpc/alpha_order_action':{
      const {target,operation}=await req.json();
      if(!['trash','restore','clone','contact'].includes(operation)||target!==user.id)return Response.json({code:'42501'},{status:403});
      return Response.json({customer:user.id,device:user.id,number:'TESTE-001',phone:'5518000000000',issue:'Teste de cópia',condition:'Sem avarias',accessories:'Cabo',priority:'normal',months:3});
    }
    case '/rest/v1/rpc/alpha_order_board':
      return Response.json({trash_enabled:true,statuses:[{code:'delivered',label:'Entregue'}],rows:[
        {id:user.id,revision:1,expires:'2027-01-21',number:'ALPHA-2026-000001',customer_name:'Ana Teste',equipment:'Asus Asus',status:'received',status_label:'Equipamento recebido',sort_order:1,color:'amber',due_on:'2026-12-10',overdue:true,priority:'high'},
        {id:'teste-2',number:'TESTE-02',customer_name:'Bruno Teste',equipment:'Não informada Controle PS5',status:'delivered',status_label:'Entregue',sort_order:2,color:'green',due_on:null}
      ]});
    case '/rest/v1/rpc/alpha_find_orders':
      return Response.json([{number:'ALPHA-2026-000001',equipment:'Controle PS5',customer_name:'Cliente de teste',status:'received',status_label:'Equipamento recebido',received_at:'2026-12-14T12:00Z',issue:'Analógico com desvio'}]);
    case '/rest/v1/rpc/alpha_warranty_data': {
      const day=n=>new Date(Date.parse(new Intl.DateTimeFormat('sv-SE',{timeZone:'America/Sao_Paulo'}).format(new Date()))+n*86400000).toISOString().slice(0,10);
      return Response.json({services:[],claims:[],policies:[],warranties:[60,7,-2].map((left,i)=>({
        id:'teste-'+i,order_id:user.id,number:'TESTE-0'+(i+1),customer:['Ana Teste','Lucas Teste','João Teste'][i],
        service:['Limpeza preventiva','Analógico TMR · Par','Manutenção de notebook'][i],
        starts_on:day(left-90),ends_on:day(left),terms:'Cobertura fictícia'
      }))});
    }
    case '/rest/v1/rpc/alpha_order_term': {
      const { expected, target } = await req.json();
      assert.equal(target,user.id);
      if (expected !== orderRevision) return Response.json({code:'PT409'},{status:409});
      orderRevision++;
      return new Response(null,{status:204});
    }
    case '/rest/v1/rpc/alpha_order_operations':
      return Response.json({history:[],transitions:[],technicians:[],revision:orderRevision,can_set_term:true,warranty_months:3});
    case '/rest/v1/rpc/alpha_order_device_fields':
    case '/rest/v1/rpc/alpha_diagnostic_for_order':return Response.json([]);
    case '/rest/v1/rpc/alpha_quotes_for_order':return Response.json({versions:[{version:1,state:'approved',total:24000,analysis_credit:0,items:[{description:'Troca de analógicos TMR',quantity:2,unit_material:4000,unit_total:12000}]}]});
    case '/rest/v1/rpc/alpha_analysis_for_order':return Response.json([]);
    case '/rest/v1/rpc/alpha_order_receipt':
      return Response.json({can_issue:true,identity:{phone:'(18) 90000-0000',cpf:'000.000.000-00',serial:'TESTE-12345'},document:{
        number:'MODELO-0001',customer:'Ana Silva (exemplo)',receiver:'Equipe Alpha',received_at:'2026-12-15T13:30Z',
        equipment:'Sony DualSense PS5',issue:'Analógico esquerdo com movimento involuntário.',accessories:'Cabo USB-C',condition:'Marcas leves de uso na carcaça.'
      }});
    case '/rest/v1/rpc/alpha_tracking_admin':return Response.json({number:'MODELO-0001',access:null});
    case '/rest/v1/rpc/alpha_reception_fields':return Response.json([]);
    case '/rest/v1/rpc/alpha_create_customer':
      creations++;
      return Response.json(user.id);
    case '/rest/v1/rpc/alpha_customer_profile':return Response.json({name:'Teste',whatsapp:'5518000000000',fields:profileFields,revision,can_edit:canEdit});
    case '/rest/v1/rpc/alpha_update_customer':{
      const {fields,action,expected}=await req.json();
      assert.equal(action,'edit');
      assert.equal(expected,revision);
      assert.equal(Object.keys(fields).sort().join(','),'address,cep,city,cnpj,company,cpf,email,notes,type');
      edits++;
      if(edits===1)return Response.json({code:'PT409'},{status:409});
      profileFields=fields;
      revision++;
      return new Response(null,{status:204});
    }
    case '/rest/v1/rpc/alpha_intake':{
      const {payload}=await req.json();
      assert.equal(payload.name,'Teste de entrada');
      assert.equal(payload.customer,null);
      assert.equal(payload.months,'3');
      if(payload.lines[0].kind==='Serviço'){
        assert.deepEqual(payload.lines[0],{kind:'Serviço',label:'Reparo da dobradiça',cents:31750,qty:'1',minutes:120,service_id:'hinge',estimate_revision:1,days:7});
        assert.equal(payload.service,null);
      }else assert.equal(payload.lines[0].cents,1234);
      assert.equal(payload.discount,100);
      return Response.json({id:user.id,customer:user.id});
    }
    case '/rest/v1/rpc/alpha_intake_plan':return Response.json(null);
    case '/rest/v1/rpc/alpha_reception_options':return Response.json({categories:[{code:'notebook',label:'Notebook'}],devices:[{id:user.id,brand:'Teste',model:'Modelo'}]});
    case '/rest/v1/rpc/alpha_agenda':{
      const {action,payload}=await req.json();
      const service={id:'service',label:'Limpeza preventiva',days:3,minutes:90,cents:14900,revision:1,category:'notebook'};
      if(action==='estimate'){
        assert.equal(payload.label,'Troca de analógico TMR K-Silver · Par');
        assert.equal(payload.cents,14500);
        assert.equal(payload.category,'controller');
        return Response.json({id:'fixture'});
      }
      if(action==='options')return Response.json({manage:true,assign:true,people:[{id:'tech',name:'Técnico teste',role:'technician'},{id:'sales',name:'Vendedor teste',role:'seller'}],categories:[{code:'notebook',label:'Notebook'},{code:'controller',label:'Controle'}],services:[service,{...service,id:'hinge',label:'Reparo da dobradiça',cents:24000,days:7,minutes:120}]});
      return Response.json({rows:['13','14','14','15','16','16','18','19'].map((d,i)=>({...service,service_id:service.id,id:'sample-'+i,number:'OS-'+(100+i),customer:['Ana Teste','Bruno Exemplo','Carla Teste','Diego Exemplo'][i%4],equipment:'Notebook',technician:'Técnico teste',technician_id:'tech',time:i%2?'10:00':'14:00',status:i%3?'repair':'ready',status_label:i%3?'Em manutenção':'Pronto para retirada',due_on:'2026-12-'+d})).filter(r=>!payload.target||r.id===payload.target)});
    }
    case '/rest/v1/rpc/alpha_staff_directory':
      return Response.json({ staff: [], roles: [], permissions: [] });
    case '/auth/v1/logout':
      return new Response(null, { status: 204 });
    default:
      throw Error('Unexpected service call ' + url.pathname);
  }
};

const { default: app } = await import(pathToFileURL(resolve(entry)).href);
const request = (path, options) => app.fetch(new Request(origin + path, { ...options, headers: { 'x-forwarded-for': '127.0.0.1', ...options?.headers } }));
const post = (path, body, cookie, requestOrigin = origin) => request(path, {
  method: 'POST',
  headers: { origin: requestOrigin, ...(cookie ? { cookie } : {}) },
  body: new URLSearchParams(body),
});

const login = await request('/login');
assert.equal(login.status, 200);
assert.match(login.headers.get('content-security-policy'), /frame-ancestors 'none'/);
assert.match(await login.text(), /autocomplete="current-password"/);
assert.equal(login.headers.get('cache-control'), 'private, no-store');
assert.equal(login.headers.get('referrer-policy'), 'same-origin');
assert.equal((await request('/painel')).headers.get('location'), '/login');
assert.equal((await post('/login', {}, '', 'https://other.example.invalid')).status, 403);
assert.equal((await post('/login', {}, '', 'null')).status, 403);
assert.equal((await post('/login', {})).status, 400);

rateAllowed = false;
assert.equal((await post('/login', { email: user.email, password: 'mock-password' })).status, 429);
rateAllowed = true;
const authenticated = await post('/login', { email: user.email, password: 'mock-password' });
assert.equal(authenticated.status, 303, await authenticated.clone().text());
assert.equal(authenticated.headers.get('location'), '/painel');
const cookies = authenticated.headers.getSetCookie();
assert.ok(cookies.some((value) => /secure/i.test(value) && /httponly/i.test(value)));
const cookie = cookies.map((value) => value.split(';')[0]).join('; ');
if(process.argv[3]==='--audit-loopback'){
  const {lab}=await import('../scripts/audit-panel.mjs');
  await lab(request,cookie);
  const {spawn}=await import('node:child_process');
  const child=spawn(process.execPath,['scripts/audit-browser.mjs'],{windowsHide:true,stdio:'inherit'});
  child.once('exit',code=>process.exit(code??1));
  await new Promise(()=>{});
}
const persistent = cookies.filter(value => /^alpha-staff(?:\.\d+)?=.+?;/.test(value) && /max-age=[1-9]\d*/i.test(value));
assert.ok(persistent.length > 0);
const reopened = persistent.map(value => value.split(';')[0]).join('; ');
const resume = await request('/login', {headers: {cookie: reopened}});
assert.equal(resume.status, 303);
assert.equal(resume.headers.get('location'), '/painel');
assert.equal(resume.headers.get('cache-control'), 'private, no-store');
const panel = await request('/painel', { headers: { cookie } });
assert.equal(panel.status, 200);
const timing=panel.headers.get('server-timing')??'';
for(const metric of ['auth','alpha_current_staff','alpha_business_capabilities','render','total'])
  assert.ok(timing.includes(metric+';dur='));
assert.equal(timing.split('alpha_business_capabilities;').length,2);
assert.ok(timing.split(', ').every(x=>/^[a-z_0-9]+;dur=[0-9.]+$/.test(x)));
const panelHtml = await panel.text();
const saved=token;
token=technician;
const techLogin=await post('/login',{email:'tech@example.invalid',password:'mock-password'});
token=saved;
const techCookie=techLogin.headers.getSetCookie().map(v=>v.split(';')[0]).join('; ');
assert.ok(techCookie&&techCookie!==cookie);
await Promise.all([techCookie,cookie,techCookie,cookie].map(async c=>{
  const res=await request('/painel',{headers:{cookie:c}});
  assert.equal(res.status,200);
  const html=await res.text();
  assert.ok(html.includes('Pessoa de teste')===(c===cookie));
  assert.ok(html.includes('Técnico fictício')===(c===techCookie));
  assert.ok(html.includes('href="/painel/financeiro')===(c===cookie));
}));
expired=true;
const denied=await request('/painel',{headers:{cookie}});
assert.equal(denied.status,303);
assert.ok(!denied.headers.has('server-timing'));
assert.equal(denied.headers.get('location'),'/login');
expired=false;
console.log('PASS: isolated overlapping sessions and expired JWT');
assert.match(panelHtml, /Pessoa de teste/);
assert.match(panelHtml, /Em manutenção/);
for(const label of ['Para hoje','Atrasadas','Aguardando aprovação','Aguardando peça','Prontas'])assert.ok(panelHtml.includes(label));
assert.doesNotMatch(panelHtml,/33%/);
assert.doesNotMatch(panelHtml, /Acesso rápido|shortcuts-title|admin-title|settings-grid/);
assert.match(panelHtml, /href="\/painel\/funcionarios"/);
assert.match(panelHtml, /Nova ordem de serviço/);
assert.equal((await request('/painel/funcionarios', { headers: { cookie } })).status, 200);
assert.match(panelHtml,/OS, cliente, telefone/);
for(const [aba,pattern] of Object.entries({contas:/Receber · Teste/,lancamentos:/Faturar orçamento/,caixa:/Abrir meu caixa/,pagamentos:/Nenhum pagamento/,configuracoes:/Editar entidade · Loja de teste/})){
  const page=await request('/painel/financeiro?aba='+aba,{headers:{cookie}});
  assert.equal(page.status,200);
  const html=await page.text();
  assert.match(html,pattern);
  assert.match(html,/155,00/);
  if(aba!=='configuracoes')assert.doesNotMatch(html,/Cadastrar categoria financeira/);
}
const view=async path=>(await request('/painel/'+path,{headers:{cookie}})).text();
const menuBefore=menuCalls;
const userCallsBefore=userCalls;
await view('financeiro');
assert.equal(userCalls-userCallsBefore,1,'Financeiro deve reutilizar a identidade validada na requisição');
await view('financeiro');
assert.equal(userCalls-userCallsBefore,2,'Nova requisição deve revalidar a sessão');
assert.equal(menuCalls-menuBefore,2,'Uma leitura de permissões por página, sem cache entre sessões');
const trackingLogin=await post('/acompanhar',{action:'enter',number:'OS-TESTE',code:'00000000'});
assert.equal(trackingLogin.status,303);
const trackingSession=trackingLogin.headers.getSetCookie().map(v=>v.split(';')[0]).join('; ');
const tracked=await (await request('/acompanhar',{headers:{cookie:trackingSession}})).text();
assert.match(tracked,/Em manutenção/);
assert.match(tracked,/16\/12\/2026/);
assert.doesNotMatch(tracked,/Técnico teste|Vendedor teste/);
assert.doesNotMatch(await (await request('/acompanhar')).text(),/Notebook de teste/);
const listHtml=await view('ordens');
assert.match(listHtml,/10\/12\/2026/);
assert.match(listHtml,/Vencido/);
for(const title of ['Imprimir com QR Code','Enviar pelo WhatsApp Web','Clonar OS','Apagar OS'])assert.ok(listHtml.includes(title),title);
assert.ok((await view('ordens?lixeira=1')).includes('Restaurar OS'));
assert.equal((await post('/painel/ordens',{os:user.id,revision:'1',operation:'trash'},cookie)).status,303);
assert.equal((await post('/painel/ordens?lixeira=1',{os:user.id,revision:'2',operation:'restore'},cookie)).status,303);
const clone=await view('ordens/nova?clonar='+user.id);
assert.ok(clone.includes('Teste de cópia')&&clone.includes('Cópia de TESTE-001'));
const whats=await view('ordens/whatsapp?os='+user.id);
assert.ok(whats.includes('https://web.whatsapp.com/send?phone=5518000000000'));
assert.equal((await request('/painel/ordens/whatsapp?os='+user.id)).status,303);
assert.match(listHtml,/Controle PS5/);
assert.doesNotMatch(listHtml,/Asus Asus|Não informada Controle/);
assert.match(await view('ordens?view=kanban&late=1'),/status-column/);
assert.doesNotMatch(panelHtml,/painel\/crm/);
const orderDetail=await view('ordens/'+user.id);
assert.match(orderDetail,/<h1[^>]*>ALPHA-2026-000001<\/h1>\s*<span[^>]*>Equipamento recebido<\/span>/);
assert.match(orderDetail,/name="months"[^>]*value="3"/);
const coverage=await view('garantias');
assert.match(coverage,/60 dias restantes/);
assert.match(coverage,/67%/);
assert.match(coverage,/Vence em breve/);
assert.match(coverage,/Prazo encerrado/);
assert.doesNotMatch(await view('garantias?prazo=soon'),/Ana Teste|João Teste/);
assert.match(await view('garantias?q=joao'),/João Teste/);
const sample=(await (await post('/painel/ordens/comprovante?os='+user.id,{action:'print-tracking'},cookie)).text());
assert.equal((sample.match(/class="paper"/g)??[]).length,2);
assert.equal((sample.match(/QR Code do acompanhamento/g)??[]).length,2);
const clientCopy = sample.split('data-copy="cliente"')[1]?.split('data-copy="empresa"')[0];
assert.ok(clientCopy?.includes('000.000.000-00'));
assert.ok(sample.split('data-copy="empresa"')[1]?.includes('000.000.000-00'));
assert.match(sample,/90 dias corridos/);
assert.equal(sample.split('10,00 por dia').length,3);
assert.match(sample,/240,00/);
assert.match(sample,/160,00/);
assert.match(sample,/80,00/);
assert.doesNotMatch(sample,/Ciência e concordância|Dados e arquivos pessoais/);
assert.doesNotMatch(sample,/checklist|order-terms-page/i);
const calendar=await view('agenda?data=2026-12-13');
assert.match(calendar,/Ana Teste/);
assert.match(calendar,/149,00/);
assert.match(calendar,/12h00/);
assert.match(await view('servicos'),/Limpeza preventiva/);
assert.doesNotMatch(panelHtml,/painel\/(estoque|fornecedores-fontes)/);
assert.match(panelHtml,/href="\/painel\/servicos"/);
for(const path of ['estoque','fornecedores-fontes']){
 assert.equal((await request('/painel/'+path,{headers:{cookie}})).headers.get('location'),'/painel/servicos');
}
for(const kind of ['unit','pair']){
 const service=await view('servicos?tmr='+kind);
 assert.match(service,/Troca de analógico TMR K-Silver/);
 assert.ok(service.includes('value="'+kind+'" selected'));
}
assert.equal((await post('/painel/servicos',{label:'Troca de analógico TMR K-Silver',variant:'pair',category:'controller',price:'145,00',days:1,minutes:60,revision:0},cookie)).status,303);
const draft={customer:'new',name:'Teste de entrada',phone:'5518000000000',request:user.id,category:'notebook',brand:'Teste',model:'Exemplo',issue:'Dobradiça',priority:'normal',line:'Peça teste',kind:'Peça',unit:'12,34',qty:'2',discount:'1'};
assert.equal((await post('/painel/ordens/nova',draft,cookie)).status,303);
const enhancedPost = (path, fields, source = origin) => request(path, {
  method: 'POST', headers: { cookie, origin: source, 'X-Alpha-Form': '1' }, body: new URLSearchParams(fields),
});
const savePath = '/painel/ordens/nova';
const statusPath = '/painel/ordens/'+user.id;
const progress = {revision:'0',operation:'status',months:'6'};
const beforeChange = calls.length;
const changed = await enhancedPost(statusPath,progress);
assert.equal(changed.status,200);
assert.equal(changed.headers.get('x-alpha-order'),'confirmed');
assert.match(await changed.text(), /name="revision"[^>]*value="1"/);
assert.equal(calls.slice(beforeChange).filter(name=>name==='alpha_diagnostic_for_order').length,1);
assert.equal(calls.slice(beforeChange).filter(name=>name==='alpha_business_capabilities').length,1);
const conflict = await enhancedPost(statusPath,progress);
assert.equal(conflict.status,409);
assert.match((await conflict.json()).message,/OS mudou/);
assert.equal(orderRevision,1);
const fallback = await post(statusPath,{...progress,revision:'1'},cookie);
assert.equal(fallback.status,303);
assert.equal(fallback.headers.get('location'),statusPath);
assert.equal(orderRevision,2);
const startSave = calls.length;
const confirmed = await enhancedPost(savePath, draft);
assert.equal(confirmed.status, 200);
assert.equal(confirmed.headers.get('cache-control'), 'private, no-store');
assert.deepEqual(await confirmed.json(), {location:'/painel/ordens/'+user.id});
assert.deepEqual(calls.slice(startSave), ['user','alpha_current_staff','alpha_owner_mfa_required','alpha_reception_options','alpha_reception_fields','alpha_intake']);
const secondDevice = await enhancedPost(savePath, {...draft, next:'another'});
assert.equal((await secondDevice.json()).location, savePath+'?cliente='+user.id+'&aberta='+user.id);
assert.equal((await enhancedPost(savePath, draft, 'https://other.example.invalid')).status,403);
const rejectedSave = await enhancedPost(savePath, {...draft, unit:'-3'});
assert.equal(rejectedSave.status,400);
assert.match((await rejectedSave.json()).message,/valores/);
assert.equal((await post('/painel/ordens/nova',{...draft,unit:'-3'},cookie)).status,400);
assert.equal((await request('/painel/api/cep?cep=12345678')).status,303);
assert.equal((await request('/painel/api/cep?cep=abc',{headers:{cookie}})).status,400);
assert.equal((await (await request('/painel/api/cep?cep=12345-678',{headers:{cookie}})).json()).city,'Cidade fictícia');
assert.ok((await (await post('/painel/api/busca',{term:'Ana'},cookie)).json()).items.some(i=>i.label==='Ana Teste'));
for(const doc of [{cpf:'11111111111'},{type:'company',cnpj:'11222333000182'}])
 assert.equal((await post('/painel/ordens/nova',{...draft,...doc},cookie)).status,400);
const pathCustomer='/painel/api/cliente-os';
const example={phone2:'(18) 3000-0000',type:'company',name:'Teste',phone:'18000000000',cnpj:'11222333000181',contact:'Equipe',ie:'TESTE',address:'Rua Teste',number:'12',district:'Centro',uf:'sp'};
for(const invalid of [{...example,phone2:'123'},{...example,cnpj:'11222333000182'},{...example,type:'individual',cpf:'11111111111'}])
  assert.equal((await post(pathCustomer,invalid,cookie)).status,400);
assert.equal(creations,0);
const savedId=(await (await post(pathCustomer,example,cookie)).json()).id;
assert.equal(savedId,user.id);
const retry={...example,target:savedId};
canEdit=false;
assert.equal((await post(pathCustomer,retry,cookie)).status,403);
canEdit=true;
assert.equal((await post(pathCustomer,retry,cookie)).status,409);
assert.equal((await post(pathCustomer,retry,cookie)).status,200);
assert.ok(profileFields.notes.startsWith('Telefone 2: (18) 3000-0000\n'));
assert.equal(profileFields.address,'Rua Teste, 12, Centro, SP');
assert.ok(profileFields.notes.includes('Contato: Equipe')&&profileFields.notes.includes('IE: TESTE'));
assert.equal((await post(pathCustomer,retry,cookie)).status,200);
assert.equal((await post(pathCustomer,{...retry,city:'Outra'},cookie)).status,409);
assert.equal(creations,1);
assert.equal(edits,2);
const loadCustomer={mode:'load',target:savedId};
canEdit=false;
assert.equal((await post(pathCustomer,loadCustomer,cookie)).status,403);
canEdit=true;
const loaded=await (await post(pathCustomer,loadCustomer,cookie)).json();
assert.equal(loaded.values.phone2,example.phone2);
assert.equal(loaded.values.contact,example.contact);
const update={...loaded.values,mode:'edit',target:savedId,revision:String(loaded.revision),city:'Cidade corrigida'};
assert.equal((await post(pathCustomer,update,cookie)).status,200);
assert.equal(profileFields.city,update.city);
assert.equal(profileFields.address,'Rua Teste, 12, Centro, SP');
assert.equal((await post(pathCustomer,update,cookie)).status,409);
assert.equal(creations,1);
console.log('PASS: cadastro, perfil completo, permissão, repetição e conflito');
const hinge={...draft,kind:'Serviço',line:'Dobradiça',reference:'hinge:1',qty:'1',minutes:'1',unit:'317,50',service:''};
assert.equal((await post('/painel/ordens/nova',hinge,cookie)).status,303);
for(const bad of [{reference:''},{reference:'hinge:2'},{unit:''},{unit:'-1'},{due_on:'2020-01-01'},{due_on:'2030-02-30'}]){
 assert.equal((await post('/painel/ordens/nova',{...hinge,...bad},cookie)).status,400);
}
const principal={...hinge,service:'hinge:1',manual_price:'317,50',reference:'',kind:'Peça',line:'',unit:'',minutes:'',discount:'1'};
const principalResponse=await post('/painel/ordens/nova',principal,cookie);
assert.equal(principalResponse.status,303,(await principalResponse.text()).match(/role="alert"[^>]*>([^<]+)/)?.[1]);
assert.equal((await post('/painel/ordens/nova',{...principal,manual_price:''},cookie)).status,400);
assert.equal((await post('/painel/ordens/nova',{...principal,manual_price:'-1'},cookie)).status,400);
const matches=await post('/painel/ordens/nova',{lookup:'customers',search:'Ana'},cookie);
assert.equal((await matches.json()).length,1);
const intake=await view('ordens/nova');
for(const label of ['Novo cliente','Peças e serviços adicionais','Garantia em meses','Salvar OS']) assert.ok(intake.includes(label));
assert.match(await view('ordens/nova?cliente='+user.id),/Serviço e entrega/);
const directory=await view('clientes?acao=nova-os&q=Ana');
assert.match(directory,/Ana Teste/);
assert.match(directory,/\(18\) 00000-0000/);
assert.match(directory,/ordens\/nova\?cliente=fixture-0/);
assert.doesNotMatch(directory,/Bruno Exemplo/);
assert.match(await view('clientes?q=ZZZ'),/Nenhum cliente encontrado/);
const report=await view('indicadores?de=2026-12-01&ate=2026-12-13&entidade=1');
assert.match(report,/75%/);
assert.doesNotMatch(report,/NaN%/);
assert.match(report,/37.5%/);
assert.match(report,/Faturamento por dia/);
assert.match(report,/Notebook/);
assert.match(report,/entidade=1/);
assert.match(await view('indicadores?de=2025-01-01&ate=2025-01-01'),/Sem decisões/);
owner = false;
assert.equal((await request('/painel/indicadores',{headers:{cookie}})).status,403);
assert.doesNotMatch(await (await request('/painel',{headers:{cookie}})).text(),/href="\/painel\/financeiro/);
assert.equal((await request('/painel/financeiro',{headers:{cookie}})).status,403);
assert.equal((await request('/login', { headers: { cookie } })).headers.get('location'), '/painel');
assert.equal((await request('/painel/funcionarios', { headers: { cookie } })).status, 403);
active = false;
assert.equal((await request('/login', { headers: { cookie } })).status, 200);
assert.equal((await request('/painel', { headers: { cookie } })).status, 403);
const logout = await post('/sair', {}, cookie);
assert.equal(logout.status, 303);
assert.ok(logout.headers.getSetCookie().some((value) => /max-age=0|expires=Thu, 01 Jan 1970/i.test(value)));
assert.equal((await request('/login')).status, 200);
assert.equal((await post('/acesso/recuperar', { email: user.email })).status, 200);
assert.equal(recovered, true);
const resetLink = '/acesso/senha?type=recovery&token_hash=test-token-for-recovery';
assert.equal((await request(resetLink)).status, 200);
assert.equal(verified, false);
const resetForm = {
  type: 'recovery', token_hash: 'test-token-for-recovery', password: 'new-test-password', confirm: 'new-test-password',
};
assert.equal((await post('/acesso/senha', resetForm)).headers.get('location'), '/login?senha=1');
assert.equal((await post('/acesso/senha', resetForm)).status, 400);
console.log('PASS: SSR CSP, login, cookies, owner access, revoked access, logout cross-origin POST and password recovery');

active = owner = true;
token = makeToken('aal1');
user.factors = [{id:pendingId, factor_type:'totp', status:'unverified'}];
const basic = await post('/login', {email:user.email, password:'mock-password'});
const session = basic.headers.getSetCookie().map(value => value.split(';')[0]).join('; ');
const mfa = '/acesso/mfa';
assert.equal((await request('/login', {headers:{cookie:session}})).headers.get('location'), '/painel');
assert.equal((await request(mfa)).headers.get('location'), '/login');
assert.equal((await request('/painel', {headers:{cookie:session}})).headers.get('location'), mfa);
const setup = await post(mfa, {action:'enroll'}, session);
assert.equal(setup.status, 200);
assert.equal(setup.headers.get('cache-control'), 'private, no-store');
assert.match(setup.headers.get('content-security-policy'), /img-src 'self' data:/);
assert.doesNotMatch(login.headers.get('content-security-policy'), /img-src [^;]*data:/);
const setupHtml = await setup.text();
assert.match(setupHtml, /data:image\/svg\+xml;base64,/);
assert.match(setupHtml, /<details(?![^>]*open)[^>]*>[\s\S]*MOCK-ONLY[\s\S]*<\/details>/);
assert.ok(replaced);
user.factors[0].status = 'verified';
const returning = await post(mfa, {action:'enroll'}, session);
const returningHtml = await returning.text();
assert.match(returningHtml, /one-time-code/);
assert.doesNotMatch(returningHtml, /MOCK-ONLY|data:image|value="enroll"/);
owner = false;
assert.equal((await post(mfa, {action:'enroll'}, session)).status, 403);
console.log('PASS: owner MFA setup, private QR image, pending factor replacement and verified factor preservation');
