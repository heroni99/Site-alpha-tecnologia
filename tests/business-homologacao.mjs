import assert from 'node:assert/strict';
import {createClient} from '@supabase/supabase-js';
import {randomUUID} from 'node:crypto';
import {readFile,writeFile,unlink} from 'node:fs/promises';
import {join} from 'node:path';
import {tmpdir} from 'node:os';
const origin='http://localhost:4321';
assert.equal(new URL(process.env.SUPABASE_URL).hostname,'zkgxlxxhqayfuikmwxwl.supabase.co');
const admin=createClient(process.env.SUPABASE_URL,process.env.SUPABASE_SECRET_KEY,{auth:{persistSession:false,autoRefreshToken:false}});
const path=join(tmpdir(),'alpha-business-homologacao.json');const mode=process.argv[2];
if(mode==='prepare'){
 const tag=randomUUID().slice(0,8);const email='business-'+tag+'@example.invalid';const password=randomUUID()+randomUUID();
 const {data,error}=await admin.auth.admin.createUser({email,password,email_confirm:true});assert.ifError(error);
 await writeFile(path,JSON.stringify({id:data.user.id,email,password,tag}),{flag:'wx'});
 console.log(JSON.stringify({user_id:data.user.id,fixture_file:path}));
}else if(mode==='cleanup-auth'){
 const fixture=JSON.parse(await readFile(path,'utf8'));assert.match(fixture.email,/^business-.*@example\.invalid$/);
 const {error}=await admin.auth.admin.deleteUser(fixture.id);assert.ifError(error);await unlink(path);console.log('PASS: conta descartável e arquivo de credenciais removidos');
}else if(mode==='test'){
 const fixture=JSON.parse(await readFile(path,'utf8'));const client=createClient(process.env.SUPABASE_URL,process.env.SUPABASE_PUBLISHABLE_KEY,{auth:{persistSession:false}});
 const auth=await client.auth.signInWithPassword(fixture);assert.ifError(auth.error);
 const jar=new Map();
 async function request(url,body){const response=await fetch(origin+url,{method:body?'POST':'GET',body:body?new URLSearchParams(body):undefined,headers:{cookie:[...jar].map(([k,v])=>k+'='+v).join('; '),...(body?{origin}:{})},redirect:'manual'});for(const c of response.headers.getSetCookie()){const pair=c.split(';')[0];const i=pair.indexOf('=');if(pair.slice(i+1))jar.set(pair.slice(0,i),pair.slice(i+1));else jar.delete(pair.slice(0,i));}return response;}
 const login=await request('/login',{email:fixture.email,password:fixture.password});assert.equal(login.status,303);
 const decode=s=>s.replaceAll('&quot;','"').replaceAll('&#34;','"').replaceAll('&#39;',"'").replaceAll('&amp;','&');
 async function submit(url,command,values={},target=null){
  const html=await (await request(url)).text();let found;
  for(const part of html.split('<form').slice(1)){
   const key=part.match(/name="form" value="([^"]*)"/);const nonce=part.match(/name="request_id" value="([^"]*)"/);
   if(!key||!nonce)continue;const k=decode(key[1]);if(!k.startsWith(command+':'))continue;
   const hidden=JSON.parse(k.slice(command.length+1));if(target&&hidden.id!==target&&hidden.return_of!==target)continue;found={form:k,request_id:nonce[1],...values};break;
  }
  assert.ok(found,'Formulário '+command);const response=await request(url,found);assert.equal(response.status,303,'POST '+command+' '+(await response.text()).slice(0,100));return response;
 }
 async function inventory(){const r=await client.rpc('alpha_inventory_data');assert.ifError(r.error);return r.data;}
 async function finance(){const r=await client.rpc('alpha_finance_data');assert.ifError(r.error);return r.data;}
 await submit('/painel/estoque','item',{sku:'HTTP-'+fixture.tag,name:'Item fictício '+fixture.tag,kind:'product',destination:'resale',category:'Teste',compatibility:'Modelo fictício',minimum:'2'});
 let stock=await inventory();const item=stock.items.find(i=>i.sku==='HTTP-'+fixture.tag);assert.ok(item);
 await submit('/painel/estoque','supplier',{name:'Fornecedor fictício '+fixture.tag,contact:'',notes:'Teste descartável',source_url:''});
 await submit('/painel/estoque','receipt',{item_id:item.id,quantity:'10',unit_cost:'10',freight:'1',other_cost:'0',reason:'Entrada HTTP fictícia'});
 await submit('/painel/estoque','issue',{item_id:item.id,order_id:'',quantity:'3',reason:'Baixa HTTP fictícia'});
 stock=await inventory();const movement=stock.movements.find(m=>m.item_id===item.id&&m.kind==='issue');
 const html=await (await request('/painel/estoque')).text();assert.ok(html.includes('Devolver consumo'));
 // Select the return by its immutable consumption reference (only this fixture has an issue).
 await submit('/painel/estoque','return',{quantity:'2',reason:'Devolução HTTP fictícia'},movement.id);
 assert.equal((await inventory()).items.find(i=>i.id===item.id).on_hand,9);assert.ok(movement);
 await submit('/painel/financeiro','entity',{name:'Entidade fictícia '+fixture.tag,document:''});
 await submit('/painel/financeiro','category',{name:'Receita fictícia '+fixture.tag,kind:'revenue'});
 let fin=await finance();const entity=fin.entities.find(e=>e.name==='Entidade fictícia '+fixture.tag);const category=fin.categories.find(e=>e.name==='Receita fictícia '+fixture.tag);
 await submit('/painel/financeiro','cash_open',{entity_id:entity.id,opening:'100'});
 await submit('/painel/financeiro','invoice',{entity_id:entity.id,activity:'resale',direction:'receivable',category_id:category.id,description:'Título HTTP fictício '+fixture.tag,issued_on:'2026-12-07',due_on:'2026-12-07',installments:'1',amount:'100'});
 fin=await finance();const invoice=fin.invoices.find(i=>i.description==='Título HTTP fictício '+fixture.tag);const account=fin.accounts.find(a=>a.invoice_id===invoice.id);const cash=fin.cash.find(c=>c.entity_id===entity.id);
 await submit('/painel/financeiro','settle',{amount:'40',discount:'5',method:'cash',fee:'0',cash_id:cash.id,paid_on:'2026-12-07',reason:'Pagamento HTTP fictício'},account.id);
 fin=await finance();assert.equal(fin.accounts.find(a=>a.id===account.id).paid,4500);const payment=fin.payments.find(p=>p.account_id===account.id);
 let report=await client.rpc('alpha_business_report',{date_from:'2026-12-01',date_to:'2026-12-31',entity:entity.id});assert.ifError(report.error);assert.equal(report.data.received,4000);assert.equal(report.data.financial_result,4000);assert.equal(report.data.receivable,5500);
 await submit('/painel/financeiro','reverse',{paid_on:'2026-12-07',reason:'Estorno HTTP fictício'},payment.id);
 await submit('/painel/financeiro','cash_close',{closing_count:'100',reason:'Conferência HTTP fictícia'},cash.id);
 for(const url of ['/painel','/painel/garantias','/painel/indicadores','/painel/revisao-precos','/painel/auditoria-gestao','/painel/fornecedores-fontes?fonte=NEO-2015207466&q=iphone'])assert.equal((await request(url)).status,200,url);
 const foreign=await fetch(origin+'/painel/estoque',{method:'POST',headers:{origin:'https://example.invalid'},body:new URLSearchParams({})});assert.equal(foreign.status,403);
 await client.auth.signOut();await request('/sair',{});
 console.log(JSON.stringify({pass:'HTTP real: login, estoque, fornecedor, consumo/devolução, caixa, título, pagamento, desconto, estorno, relatórios, páginas e CSRF',user_id:fixture.id,item_id:item.id,entity_id:entity.id,category_id:category.id}));
}
