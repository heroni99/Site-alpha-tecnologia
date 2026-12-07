// Read-only release gate. Never deploys, applies migrations or prints env values.
import {readFile} from 'node:fs/promises';
import {productionConfigurationSafe} from '../src/lib/server/request-safety.ts';
const gates=JSON.parse(await readFile(new URL('../docs/release-gates.json',import.meta.url),'utf8'));
const failures=Object.entries(gates).filter(([,ok])=>ok!==true).map(([name])=>name);
for(const name of ['SUPABASE_URL','SUPABASE_PUBLISHABLE_KEY','SUPABASE_SECRET_KEY','STAFF_APP_ORIGIN'])if(!process.env[name])failures.push('missing_'+name);
if(!productionConfigurationSafe({...process.env,VERCEL_ENV:'production'}))failures.push('production_environment_unsafe');
console.log(JSON.stringify({ready:failures.length===0,pending:failures},null,2));
process.exitCode=failures.length?1:0;
