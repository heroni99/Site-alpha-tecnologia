import assert from 'node:assert/strict';
import {createClient} from '@supabase/supabase-js';
import {readFile,writeFile} from 'node:fs/promises';
import {join} from 'node:path';import {tmpdir} from 'node:os';
import {issueTrackingCredentials,trackingDigest} from '../src/lib/server/tracking.ts';
const path=join(tmpdir(),'alpha-business-homologacao.json');const fixture=JSON.parse(await readFile(path,'utf8'));
assert.match(fixture.email,/^business-.*@example\.invalid$/);assert.equal(new URL(process.env.SUPABASE_URL).hostname,'zkgxlxxhqayfuikmwxwl.supabase.co');
const origin='http://localhost:4321';const jar=new Map();
async function request(path,body){const response=await fetch(origin+path,{method:body?'POST':'GET',body:body?new URLSearchParams(body):undefined,headers:{cookie:[...jar].map(([k,v])=>k+'='+v).join('; '),...(body?{origin}:{})},redirect:'manual'});for(const c of response.headers.getSetCookie()){const pair=c.split(';')[0],i=pair.indexOf('=');if(pair.slice(i+1))jar.set(pair.slice(0,i),pair.slice(i+1));else jar.delete(pair.slice(0,i));}return response;}
const decode=s=>s.replaceAll('&quot;','"').replaceAll('&#34;','"').replaceAll('&#39;',"'").replaceAll('&amp;','&');
async function submit(url,command,values={},target=null){
 const html=await (await request(url)).text();let found;
 for(const part of html.split('<form').slice(1)){const key=part.match(/name="form" value="([^"]*)"/),nonce=part.match(/name="request_id" value="([^"]*)"/);if(!key||!nonce)continue;const k=decode(key[1]);if(!k.startsWith(command+':'))continue;const hidden=JSON.parse(k.slice(command.length+1));if(target&&hidden.id!==target)continue;found={form:k,request_id:nonce[1],...values};break;}
 assert.ok(found,'Formulário '+command);const response=await request(url,found);assert.equal(response.status,303,'POST '+command);return response;
}
const save=()=>writeFile(path,JSON.stringify(fixture));
const contact=await request('/contato?utm_source=fixture&utm_campaign='+fixture.tag);assert.equal(contact.status,200);
const html=await contact.text();const fields={};for(const [,key,value] of html.matchAll(/type="hidden" name="([^"]*)" value="([^"]*)"/g))fields[key]=decode(value);
Object.assign(fields,{name:'Lead HTTP fictício '+fixture.tag,phone:'55180000004444',message:'Solicitação fictícia '+fixture.tag,contact_consent:'yes',analytics:'yes',website:''});
fixture.lead_request_id=fields.request_id;await save();
assert.equal((await request('/contato',fields)).status,303,'formulário público');assert.equal((await request('/contato',fields)).status,303,'repetição idempotente');
assert.equal((await request('/contato',{...fields,signature:'0'.repeat(64)})).status,400,'assinatura inválida');
assert.equal((await fetch(origin+'/contato',{method:'POST',body:new URLSearchParams(fields),headers:{origin:'https://example.invalid'}})).status,403,'CSRF público');
assert.equal((await request('/integracoes/whatsapp')).status,503,'webhook desligado');
assert.equal((await request('/painel/crm')).status,303,'CRM exige login');
assert.equal((await request('/login',{email:fixture.email,password:fixture.password})).status,303,'login');
const client=createClient(process.env.SUPABASE_URL,process.env.SUPABASE_PUBLISHABLE_KEY,{auth:{persistSession:false,autoRefreshToken:false}});
const auth=await client.auth.signInWithPassword(fixture);assert.ifError(auth.error);
let response=await client.rpc('alpha_crm_data',{target:null,search_text:fixture.tag,before_date:null});assert.ifError(response.error);const lead=response.data.cases.find(c=>c.name==='Lead HTTP fictício '+fixture.tag);assert.ok(lead);fixture.lead_case_id=lead.id;await save();
assert.equal(lead.attribution.utm_source,'fixture');assert.equal(lead.attribution.utm_campaign,fixture.tag);
let url='/painel/crm?atendimento='+lead.id;
await submit(url,'note',{note:'Observação HTTP fictícia'},lead.id);
await submit(url,'queue',{code:'followup'},lead.id);
async function data(target){const r=await client.rpc('alpha_crm_data',{target,search_text:'',before_date:null});assert.ifError(r.error);return r.data;}
let crm=await data(lead.id);let queued=crm.messages[0];await submit(url,'simulate',{},queued.id);assert.equal((await data(lead.id)).messages.find(m=>m.id===queued.id).state,'blocked');
await submit(url,'consent',{purpose:'marketing',state:'granted',evidence:'Consentimento fictício HTTP'},lead.id);await submit(url,'simulate',{},queued.id);assert.equal((await data(lead.id)).messages.find(m=>m.id===queued.id).state,'simulated');
await submit(url,'incoming',{note:'SAIR'},lead.id);await submit(url,'queue',{code:'aftersale'},lead.id);crm=await data(lead.id);queued=crm.messages.find(m=>m.code==='aftersale');await submit(url,'simulate',{},queued.id);assert.equal((await data(lead.id)).messages.find(m=>m.id===queued.id).state,'blocked');
response=await client.rpc('alpha_create_customer',{customer_name:'Cliente CRM fictício '+fixture.tag,phone:'55180000006666'});assert.ifError(response.error);fixture.customer_id=response.data;await save();
response=await client.rpc('alpha_receive_order',{request_id:crypto.randomUUID(),customer:fixture.customer_id,existing_device:null,device_category:'notebook',device_brand:'Teste',device_model:'Modelo fictício',device_serial:'',issue:'Teste do portal CRM',accessories:'',condition_notes:'',priority:'normal',due_on:null});assert.ifError(response.error);fixture.order_id=response.data;await save();
const credentials=issueTrackingCredentials();response=await client.rpc('alpha_tracking_admin',{target:fixture.order_id,operation:'issue',token_hash:trackingDigest('token',credentials.token),code_hash:trackingDigest('code','unused|'+credentials.code),days:90,allow_receipt:false});assert.ifError(response.error);
assert.equal((await request('/acompanhar',{action:'enter',token:credentials.token})).status,303,'acesso individual do portal');
fixture.portal_request_id=crypto.randomUUID();await save();assert.equal((await request('/acompanhar',{action:'support',request_id:fixture.portal_request_id,message:'Pedido fictício pelo portal '+fixture.tag})).status,303,'portal para CRM');
response=await client.rpc('alpha_crm_data',{target:null,search_text:'Cliente CRM fictício '+fixture.tag,before_date:null});assert.ifError(response.error);const portalCase=response.data.cases.find(c=>c.order_id===fixture.order_id);assert.ok(portalCase);assert.ok((await data(portalCase.id)).events.some(e=>e.kind==='portal_request'));
for(const path of ['/','/servicos','/painel/site-conteudo','/painel/assistente','/painel/revisao-precos','/painel/crm?repescagem=1'])assert.equal((await request(path)).status,200,path);
await client.auth.signOut();await request('/sair',{});
console.log(JSON.stringify({pass:'HTTP real: lead/UTM/deduplicação/CSRF, login, CRM, notas, consentimento, opt-out, simulação sem envio, token do portal e solicitação vinculada, catálogo e assistente',user_id:fixture.id,lead_request_id:fixture.lead_request_id,customer_id:fixture.customer_id,order_id:fixture.order_id,portal_request_id:fixture.portal_request_id}));
