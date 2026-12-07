import {execFileSync} from 'node:child_process';
import {readFile,readdir} from 'node:fs/promises';
import {join} from 'node:path';
const files=execFileSync('git',['ls-files','--cached','--others','--exclude-standard','-z'],{encoding:'utf8'}).split('\0').filter(Boolean);
async function collect(directory){for(const file of await readdir(directory,{withFileTypes:true})){const path=join(directory,file.name);if(file.isDirectory())await collect(path);else files.push(path);}}
await collect('.vercel/output/static');
const secret=process.env.SUPABASE_SECRET_KEY;
const exposed=[];
for(const file of files){
 const data=await readFile(file);
 if((secret&&data.includes(Buffer.from(secret)))||/sb_secret_[A-Za-z0-9_-]{20,}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----/.test(data.toString('utf8')))exposed.push(file);
}
const example=await readFile('.env.example','utf8');
const exampleSafe=example.split(/\r?\n/).every(line=>!line||line.startsWith('#')||/^[A-Z_]+=$/.test(line));
let ignored=false;try{ignored=execFileSync('git',['check-ignore','.env.local'],{encoding:'utf8'}).trim()==='.env.local';}catch{}
console.log(JSON.stringify({secret_configured:Boolean(secret),secret_exposures:exposed.length,paths:exposed,env_ignored:ignored,example_empty:exampleSafe}));
process.exitCode=exposed.length||!ignored||!exampleSafe?1:0;
