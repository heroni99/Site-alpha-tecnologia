import {execFileSync} from 'node:child_process';
import {readdir} from 'node:fs/promises';
import {join} from 'node:path';
async function find(directory){for(const f of await readdir(directory,{withFileTypes:true})){const path=join(directory,f.name);if(f.isDirectory()){const found=await find(path);if(found)return found;}else if(f.name==='entry.mjs')return path;}}
const entry=await find('.vercel/output/functions');
if(!entry)throw new Error('Execute o build antes da verificação');
for(const args of [['scripts/check-migrations.mjs'],['--experimental-strip-types','tests/communications.mjs'],['--experimental-strip-types','tests/request-safety.mjs'],['tests/build-dependencies.cjs',entry],['tests/staff-http.mjs',entry]])execFileSync(process.execPath,args,{stdio:'inherit'});
