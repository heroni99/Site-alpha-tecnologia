// NFT uses node-pre-gyp only to locate binaries. Its archive CLI is not supported
// by the scoped tar 8 override and must never run in this application's build.
const assert = require('node:assert/strict');
const Module = require('node:module');
const {resolve} = require('node:path');
const original = Module._load;
Module._load = function(name, ...args) {
  assert.ok(name !== 'tar' && !/@mapbox\/node-pre-gyp\/lib\/(install|package|testpackage)/.test(name), 'Unexpected archive consumer: ' + name);
  return original.call(this, name, ...args);
};
const {nodeFileTrace} = require('@vercel/nft');
nodeFileTrace([resolve(process.argv[2])], {base:process.cwd()}).then(result => {
  assert.ok(result.fileList.size > 0);
  assert.ok(![...result.fileList].some(p => /node_modules\/tar\//.test(p)));
  console.log('PASS: NFT rastreia a função real sem carregar tar ou executar a CLI de binários');
}).catch(error => { console.error(error); process.exitCode=1; });
