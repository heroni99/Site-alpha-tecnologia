import assert from 'node:assert/strict';
import {parseSupplierCsv,readSupplierSheet,supplierSources} from '../src/lib/server/supplier-sheets.ts';
assert.deepEqual(parseSupplierCsv('a,"b,c",d\r\n"a""b","linha\n2",\r\n'),[['a','b,c','d'],['a"b','linha\n2','']]);
assert.throws(()=>parseSupplierCsv('"incompleto'));
assert.throws(()=>parseSupplierCsv('<!doctype html>'));
assert.throws(()=>parseSupplierCsv('a'.repeat(2000001)));
await assert.rejects(readSupplierSheet('https://localhost/admin'));
if(process.env.ALPHA_LIVE_SHEETS==='1')for(const supplier of ['NEO','iNNOVA']){
 const source=supplierSources.find(s=>s.supplier===supplier);
 const result=await readSupplierSheet(source.key);assert.ok(result.rows.length>10);assert.equal(result.source.id,source.id);
 console.log('PASS: leitura pública somente CSV de '+supplier+' ('+result.rows.length+' linhas)');
}
console.log('PASS: CSV com aspas, vírgulas e quebras, rejeição HTML, limites e bloqueio de URL arbitrária');
