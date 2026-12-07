import type {APIRoute} from 'astro';
import {staffAdmin} from '../lib/server/staff-admin';
import {productionConfigurationSafe} from '../lib/server/request-safety';
export const prerender=false;
let cached:{at:number;ok:boolean}|undefined;
let pending:Promise<boolean>|undefined;
async function check(){
 if(!productionConfigurationSafe(process.env))return false;
 if(cached && Date.now()-cached.at<30000)return cached.ok;
 if(!pending)pending=(async()=>{
  const client=staffAdmin();
  if(!client)return false;
  const {data,error}=await client.rpc('alpha_health_check').abortSignal(AbortSignal.timeout(4000));
  return !error&&data===true;
 })().catch(()=>false).then(ok=>{cached={at:Date.now(),ok};return ok;}).finally(()=>{pending=undefined;});
 return pending;
}
export const GET:APIRoute=async()=>{
 const ok=await check();
 return Response.json({status:ok?'ok':'unavailable'},{status:ok?200:503,headers:{'Cache-Control':'no-store','X-Robots-Tag':'noindex, nofollow'}});
};
export const HEAD:APIRoute=async()=>{const r=await GET({} as Parameters<APIRoute>[0]);return new Response(null,{status:r.status,headers:r.headers});};
