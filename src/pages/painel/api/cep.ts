import type {APIRoute} from 'astro';
export const prerender=false;
export const GET:APIRoute=async({locals,url})=>{
 const reply=(data:unknown,status=200)=>Response.json(data,{status,headers:{'Cache-Control':'private, no-store'}});
 if(!locals.staff)return reply({},401);
 const cep=url.searchParams.get('cep')??'';
 if(!/^[0-9]{8}$/.test(cep))return reply({},400);
 try{
  const res=await fetch('https://viacep.com.br/ws/'+cep+'/json/',{signal:AbortSignal.timeout(3000),redirect:'error'});
  if(!res.ok)return reply({},503);
  const data=await res.json();
  if(data.erro)return reply({},404);
  return reply({address:[data.logradouro,data.bairro].filter(Boolean).join(' - '),city:[data.localidade,data.uf].filter(Boolean).join('/')});
 }catch{return reply({},503)}
};