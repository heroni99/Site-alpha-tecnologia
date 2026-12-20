import type {APIRoute} from 'astro';
import {staffAdmin} from '../lib/server/staff-admin';
import {productionConfigurationSafe} from '../lib/server/request-safety';
export const prerender=false;
let cached:{at:number;ok:boolean}|undefined;
let pending:Promise<boolean>|undefined;
async function check(headers: Headers){
 headers.set('X-Alpha-Cache','bypass');
 if(!productionConfigurationSafe(process.env))return false;
 if(cached && Date.now()-cached.at<30000){
  headers.set('X-Alpha-Cache','hit');
  return cached.ok;
 }
 headers.set('X-Alpha-Cache',pending?'shared':'miss');
 if(!pending)pending=(async()=>{
  const client=staffAdmin();
  if(!client)return false;
  const start=performance.now();
  const {data,error}=await client.rpc('alpha_health_check').abortSignal(AbortSignal.timeout(4000));
  headers.set('Server-Timing','rpc;dur='+(performance.now()-start).toFixed(1));
  return !error&&data===true;
 })().catch(()=>false).then(ok=>{cached={at:Date.now(),ok};return ok;}).finally(()=>{pending=undefined;});
 return pending;
}
export const GET:APIRoute=async()=>{
 const headers=new Headers({'Cache-Control':'no-store','X-Robots-Tag':'noindex, nofollow'});
 const ok=await check(headers);
 return Response.json({status:ok?'ok':'unavailable'},{status:ok?200:503,headers});
};
export const HEAD:APIRoute=async()=>{const r=await GET({} as Parameters<APIRoute>[0]);return new Response(null,{status:r.status,headers:r.headers});};
