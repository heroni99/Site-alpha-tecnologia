import {createHmac,timingSafeEqual} from 'node:crypto';
export type PublicCatalog={content:{catalog_title:string;contact_intro:string;analysis_notice:string;privacy_notice:string;revision:number};services:{id:string;title:string;description:string;conditions:string;price:number|null}[]};
export type AssistantContext={human_control:boolean;settings:{assistant_enabled:boolean;week_open:string;week_close:string;sat_open:string;sat_close:string;closed_message:string;handoff_message:string};catalog:PublicCatalog;analysis:{category:string|null;complexity:string;amount:number;credit:number;days:number}[]};
export function verifyWebhook(raw:string,signature:string|null,secret:string){
 if(!secret||!signature||!/^sha256=[a-f0-9]{64}$/.test(signature))return false;
 return timingSafeEqual(Buffer.from(signature.slice(7),'hex'),createHmac('sha256',secret).update(raw).digest());
}
export function verifyChallenge(received:string|null,expected:string){
 if(!received||!expected)return false;const a=Buffer.from(received),b=Buffer.from(expected);return a.length===b.length&&timingSafeEqual(a,b);
}
export async function readLimitedBody(request:Request,max=65536){
 if(Number(request.headers.get('content-length'))>max)throw new Error('Limite excedido');
 const reader=request.body?.getReader();if(!reader)return '';const chunks:Uint8Array[]=[];let size=0;
 try{while(true){const {done,value}=await reader.read();if(done)break;size+=value.byteLength;if(size>max)throw new Error('Limite excedido');chunks.push(value);}}finally{await reader.cancel();}
 return Buffer.concat(chunks).toString('utf8');
}
export type TestProviderEvent={event_id:string;identity:string;direction:string;message:string;provider_status:string};
export function parseWhatsAppTestPayload(input:unknown,testPhone:string):TestProviderEvent[]{
 const data=input as {object?:string;entry?:{changes?:{value?:{metadata?:{phone_number_id?:string};messages?:{id?:string;from?:string;from_user_id?:string;type?:string;text?:{body?:string}}[];statuses?:{id?:string;recipient_id?:string;recipient_user_id?:string;status?:string;timestamp?:string}[]}}[]}[]};
 if(!testPhone||data?.object!=='whatsapp_business_account'||!Array.isArray(data.entry))throw new Error('Evento inválido');
 const result:TestProviderEvent[]=[];
 for(const entry of data.entry)for(const change of entry.changes??[]){
  const v=change.value;if(v?.metadata?.phone_number_id!==testPhone)throw new Error('Número fora da sandbox');
  for(const m of v.messages??[]){if(!m.id||!(m.from_user_id||m.from))throw new Error('Identidade ausente');result.push({event_id:m.id,identity:m.from_user_id??m.from!,direction:'inbound',message:m.type==='text'?String(m.text?.body??'').slice(0,4000):'[Conteúdo não textual: revisão humana necessária]',provider_status:'received_test'});}
  for(const s of v.statuses??[]){if(!s.id||!s.status||!(s.recipient_user_id||s.recipient_id))throw new Error('Status inválido');result.push({event_id:`${s.id}:${s.status}:${s.timestamp??''}`,identity:s.recipient_user_id??s.recipient_id!,direction:'status',message:'',provider_status:s.status.slice(0,50)});}
 }
 if(result.length>100)throw new Error('Muitos eventos');return result;
}
// Pure payload builder. There is intentionally no network transport or live sender in this block.
export function cloudTemplatePreview(input:{to:string;name:string;metaApproved:boolean;optedIn:boolean;parameters:string[]}){
 if(!input.metaApproved||!input.optedIn||!/^\d{10,15}$/.test(input.to)||!/^[a-z0-9_]{1,512}$/.test(input.name))throw new Error('Template/consentimento inválido');
 return {messaging_product:'whatsapp',to:input.to,type:'template',template:{name:input.name,language:{code:'pt_BR'},components:[{type:'body',parameters:input.parameters.map(text=>({type:'text',text}))}]}};
}
export function assistantPreview(context:AssistantContext,question:string,serviceId:string,now=new Date()){
 const settings=context.settings;
 if(!settings.assistant_enabled||context.human_control)return {handoff:true,reason:'Controle humano ou assistente desativado',text:settings.handoff_message};
 const parts=new Intl.DateTimeFormat('en-US',{timeZone:'America/Sao_Paulo',weekday:'short',hour:'2-digit',minute:'2-digit',hourCycle:'h23'}).formatToParts(now);
 const part=(type:string)=>parts.find(p=>p.type===type)?.value??'';const day=part('weekday');const minutes=Number(part('hour'))*60+Number(part('minute'));
 const time=(value:string)=>Number(value.slice(0,2))*60+Number(value.slice(3,5));
 const open=day!=='Sun'&&minutes>=time(day==='Sat'?settings.sat_open:settings.week_open)&&minutes<time(day==='Sat'?settings.sat_close:settings.week_close);
 if(!open)return {handoff:true,reason:'Fora do horário comercial',text:settings.closed_message};
 const normalized=question.normalize('NFD').replace(/\p{Diacritic}/gu,'').toLowerCase();
 if(/garantia|prazo|estoque|disponib|reclam|humano|pessoa/.test(normalized))return {handoff:true,reason:'Condição depende de confirmação humana',text:settings.handoff_message};
 const service=context.catalog.services.find(s=>s.id===serviceId);
 if(service&&/preco|valor|quanto|servico/.test(normalized))return {handoff:false,reason:'Somente publicação comercial vigente',text:`${service.title}: ${service.price===null?'valor definido após diagnóstico e orçamento':new Intl.NumberFormat('pt-BR',{style:'currency',currency:'BRL'}).format(service.price/100)}. ${service.conditions} Podemos orientar a visita à loja ou combinar a retirada com a equipe.`};
 if(/analis|diagnostic/.test(normalized))return {handoff:true,reason:'Taxa depende da categoria e autorização',text:context.catalog.content.analysis_notice+' Confirme com a equipe a taxa, o prazo e o abatimento aplicáveis antes de autorizar. Podemos combinar a entrega presencial ou a retirada.'};
 return {handoff:true,reason:'Informação não confirmada nos dados aprovados',text:settings.handoff_message};
}
