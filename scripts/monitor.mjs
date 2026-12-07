// A single read-only probe. No scheduler, external service, credential or message.
const target=new URL(process.argv[2]??'http://localhost:4321');
if(target.username||target.password||target.search||target.hash)throw new Error('Use somente a origem, sem credenciais ou parâmetros');
target.pathname='/saude';
const started=Date.now();
try{
 const response=await fetch(target,{signal:AbortSignal.timeout(6000),redirect:'error'});
 const body=await response.json();
 const ok=response.status===200&&body.status==='ok';
 console.log(JSON.stringify({at:new Date().toISOString(),ok,status:response.status,latency_ms:Date.now()-started}));
 process.exitCode=ok?0:1;
}catch{console.log(JSON.stringify({at:new Date().toISOString(),ok:false,error:'unavailable'}));process.exitCode=1;}
