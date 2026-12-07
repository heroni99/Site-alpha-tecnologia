import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
const base=process.env.ALPHA_RECEPTION_ORIGIN??'http://127.0.0.1:4317';
assert.equal(new URL(base).hostname,'127.0.0.1');
const email=process.env.ALPHA_RECEPTION_EMAIL;
assert.ok(email?.endsWith('@example.invalid') && process.env.ALPHA_RECEPTION_PASSWORD);
function client(){
 const jar=new Map();
 return async (path,data,extras={})=>{
  const headers={cookie:[...jar].map(([k,v])=>k+'='+v).join('; '),...extras};
  if(data) headers.origin=base;
  const r=await fetch(base+path,{headers,method:data?'POST':'GET',body:data?new URLSearchParams(data):undefined,redirect:'manual'});
  for(const value of r.headers.getSetCookie()){
   const [pair]=value.split(';');const i=pair.indexOf('=');if(pair.slice(i+1))jar.set(pair.slice(0,i),pair.slice(i+1));else jar.delete(pair.slice(0,i));
  }
  return r;
 };
}
const staff=client(), visitor=client(), codeVisitor=client();
const check=(response,status,label)=>assert.equal(response.status,status,label);
const name='Portal E2E '+email.split('@')[0]+' '+randomUUID().slice(0,8);
check(await staff('/login',{email,password:process.env.ALPHA_RECEPTION_PASSWORD}),303,'Login');
check(await staff('/painel/clientes',{name,phone:'+55 18 00000-9189'}),303,'Cliente');
const customers=await (await staff('/painel/clientes?q='+encodeURIComponent(name))).text();
const customer=customers.match(/nova\?cliente=([a-f0-9-]+)/i)?.[1];assert.ok(customer);
const opened=await staff('/painel/ordens/nova?cliente='+customer,{
 request:randomUUID(),category:'phone',brand:'Marca fictícia',model:'Modelo de teste',issue:'Tela avariada',priority:'normal',
});
check(opened,303,'OS');
const orderPath=opened.headers.get('location');
const order=orderPath.split('/').at(-1);
check(await staff(orderPath,{operation:'status',revision:'0',status:'waiting_analysis'}),303,'Aguardando análise');
check(await staff(orderPath,{operation:'status',revision:'1',status:'diagnosing'}),303,'Diagnóstico');
const quotes='/painel/ordens/orcamentos?os='+order;
check(await staff(quotes,{action:'draft'}),303,'Rascunho');
const draft=await (await staff(quotes)).text();
const draftId=draft.match(/name="selected" value="([a-f0-9-]+)/i)?.[1];
const service=draft.match(/<option[^>]*value="([a-f0-9-]+)"[^>]*>\s*Troca de tela Android\s*<\/option>/i)?.[1];
assert.ok(draftId,'draft id');assert.ok(service,'serviço Android');
check(await staff(quotes,{action:'add',selected:draftId,service,request:randomUUID(),quantity:'1',part:'200,01'}),303,'Item calculado');
check(await staff(quotes,{action:'issue',selected:draftId,terms:'Pagamento na retirada',deadline:'3 dias',warranty:'Conforme termo',valid_days:'10'}),303,'Emissão');
const admin='/painel/ordens/acompanhamento?os='+order;
const issued=await staff(admin,{operation:'issue',days:'90'});
check(issued,200,'Emissão do acesso');
const share=await issued.text();
const token=share.match(/\/acompanhar#([A-Za-z0-9_-]{43})/)?.[1];
const code=share.match(/<strong[^>]*>\s*([0-9]{8})\s*<\/strong>/)?.[1];
const number=share.match(/ALPHA-\d{4}-\d{6,}/)?.[0];
assert.ok(token,'Token emitido');assert.ok(code,'Código emitido');assert.ok(number,'Número exibido');
assert.match(share,/aria-label="QR Code do acompanhamento"/);
const forged=await client()('/acompanhar',undefined,{cookie:'alpha-tracking='+token});
assert.doesNotMatch(await forged.text(),new RegExp(number),'Cookie sem assinatura não abre a OS');
check(await visitor('/acompanhar',{action:'enter',token}),303,'Acesso por link');
check(await codeVisitor('/acompanhar',{action:'enter',number,code}),303,'Acesso por código');
const page=await (await visitor('/acompanhar')).text();
assert.match(page,new RegExp(number));
assert.match(page,/600,03/);
assert.doesNotMatch(page,/Orçamento fictício|Custos e contexto|Fonte de teste/);
check(await visitor('/acompanhar',{action:'decide',decision:'approve',quote:draftId,confirm:'on'}),303,'Aprovação remota');
check(await visitor('/acompanhar',{action:'decide',decision:'decline',quote:draftId,confirm:'on'}),409,'Segunda decisão');
check(await staff(admin,{operation:'revoke'}),303,'Revogação');
assert.doesNotMatch(await (await codeVisitor('/acompanhar')).text(),new RegExp(number));
check(await visitor('/acompanhar',{action:'enter',token}),403,'Token revogado');
check(await staff('/sair',{}),303,'Logout');
console.log('PASS: orçamento, link, QR, código, cookie autenticado, aprovação e revogação via HTTP real');
