// Somente GET, uma rodada após Published. Não usa sessão nem grava no sistema.
const origin='https://site-alpha-tecnologia.netlify.app';
let failed=false;
for(const path of ['/','/acompanhar','/login','/saude','/painel']){
 const begin=performance.now();
 try{
  const r=await fetch(origin+path,{redirect:'manual',signal:AbortSignal.timeout(20000)});
  const location=r.headers.get('location');
  const ok=path==='/painel'?[302,303,307,308].includes(r.status)&&new URL(location,origin).pathname==='/login':r.status===200;
  const healthy=path!=='/saude'||(await r.json()).status==='ok';
  console.log(JSON.stringify({utc:new Date().toISOString(),path,status:r.status,ms:Math.round(performance.now()-begin),redirect:location?new URL(location,origin).pathname:null,passed:ok&&healthy}));
  failed ||= !ok||!healthy;
 }catch{failed=true;console.log(JSON.stringify({path,passed:false,error:'Falha de conexão ou resposta inválida'}));}
}
process.exitCode=failed?1:0;
