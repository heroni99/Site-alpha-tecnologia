import assert from 'node:assert/strict';
import {readFile,readdir} from 'node:fs/promises';
import {createHash} from 'node:crypto';
const manifest=JSON.parse(await readFile(new URL('../docs/migrations-manifest.json',import.meta.url),'utf8'));
const directory=new URL('../supabase/migrations/',import.meta.url);
const files=(await readdir(directory)).filter(f=>f.endsWith('.sql')).sort();
assert.deepEqual(files,manifest.map(m=>m.file),'Migration added/removed without updating reviewed manifest');
for(const m of manifest){
 const sql=(await readFile(new URL(m.file,directory),'utf8')).replace(/^\uFEFF/,'').replaceAll('\r\n','\n');
 assert.equal(createHash('sha256').update(sql).digest('hex'),m.sha256,'Migration changed: '+m.file);
 assert.match(m.remote_version??m.production_version,/^\d{14}$/);
}
console.log('PASS: '+files.length+' migrations íntegras · '+manifest.filter(m=>m.remote_version===null).length+' sem registro na homologação');
