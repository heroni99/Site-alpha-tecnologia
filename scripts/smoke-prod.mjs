const baseline=process.argv.includes('--baseline');
let ok=true;
for(const path of ['/','/acompanhar','/login','/saude','/painel']){
 const res=await fetch('https://site-alpha-tecnologia.netlify.app'+path,{redirect:'manual',signal:AbortSignal.timeout(20000)});
 const h=res.headers;
 const timing=h.get('server-timing')||'';
 const instance=h.get('x-alpha-instance');
 const cache=h.get('x-alpha-cache');
 let valid=path==='/painel'?[302,303,307].includes(res.status)&&new URL(h.get('location'),res.url).href==='https://site-alpha-tecnologia.netlify.app/login':res.status===200;
 if(path==='/saude'){
  valid&&=(await res.json()).status==='ok';
  if(!baseline)valid&&=['hit','miss','shared'].includes(cache)&&['cold','warm'].includes(instance)&&timing.includes('init;dur=');
 }else valid&&=!timing;
 console.log(path,res.status,valid?'PASS':'FAIL',cache??'-',instance??'-');
 ok&&=valid;
}
if(!ok)process.exitCode=1;
