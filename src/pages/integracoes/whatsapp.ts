import type {APIRoute} from 'astro';
import {staffAdmin} from '../../lib/server/staff-admin';
import {verifyWebhook,verifyChallenge,readLimitedBody,parseWhatsAppTestPayload} from '../../lib/server/communications';
export const prerender=false;
const setting=(key:string)=>process.env[key]??import.meta.env[key];
const enabled=()=>setting('WHATSAPP_TEST_WEBHOOK_ENABLED')==='true';
export const GET:APIRoute=async({url})=>{
 if(!enabled())return new Response('Integração desabilitada.',{status:503});
 if(url.searchParams.get('hub.mode')!=='subscribe'||!verifyChallenge(url.searchParams.get('hub.verify_token'),setting('WHATSAPP_VERIFY_TOKEN')??''))return new Response('Não autorizado.',{status:403});
 const challenge=url.searchParams.get('hub.challenge');return challenge&&/^\d{1,100}$/.test(challenge)?new Response(challenge,{headers:{'Cache-Control':'no-store'}}):new Response('Inválido.',{status:400});
};
export const POST:APIRoute=async({request})=>{
 if(!enabled())return new Response('Integração desabilitada.',{status:503});
 const admin=staffAdmin();const phone=setting('WHATSAPP_TEST_PHONE_NUMBER_ID');if(!admin||!phone)return new Response('Integração indisponível.',{status:503});
 try{
  const raw=await readLimitedBody(request);if(!verifyWebhook(raw,request.headers.get('x-hub-signature-256'),setting('WHATSAPP_APP_SECRET')??''))return new Response('Não autorizado.',{status:403});
  for(const event of parseWhatsAppTestPayload(JSON.parse(raw),phone)){const r=await admin.rpc('alpha_ingest_whatsapp_test',event);if(r.error)return new Response('Tente novamente.',{status:503});}
  return Response.json({received:true,mode:'test_only'},{headers:{'Cache-Control':'no-store'}});
 }catch{return new Response('Evento inválido.',{status:400});}
};
