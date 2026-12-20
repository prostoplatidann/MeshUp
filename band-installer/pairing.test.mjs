import {build} from 'esbuild';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {createRequire} from 'node:module';
const {outputFiles} = await build({stdin:{contents:"export * from './src/pairing/pairing-helper';",resolveDir:process.cwd()},bundle:true,platform:'node',format:'cjs',write:false});
const mod={exports:{}};
new Function('module','require',outputFiles[0].text)(mod, createRequire(import.meta.url));
const {keysFromLogText, keysFromPickedFiles, keysFromTextFiles, pickBestKey, describeKey} = mod.exports;

// A Mi Fitness device block, as it appears in its JSON/log output (values are synthetic).
const did = '2184716927';
const key = '30e664dda0ed00e24e8c40b7e911c446';
const log = JSON.stringify({deviceInfo:{device:{did, model:'miwear.watch.o66gl', name:'Xiaomi Smart Band 10',
  detail:{encryptKey:key, phoneId:'f367f'}}}}, null, 1);

const fromLog = keysFromLogText(log, 'XiaomiFit.main.log.bak.1');
assert.equal(fromLog.length, 1);
assert.deepEqual(
  {key:fromLog[0].key, did:fromLog[0].did, phoneId:fromLog[0].phoneId, model:fromLog[0].model, source:fromLog[0].source},
  {key, did, phoneId:'f367f', model:'miwear.watch.o66gl', source:'log'});
assert.equal(pickBestKey(fromLog).key, key);
assert.match(describeKey(fromLog[0]), /Band 10/);

// Synthetic Mi Fitness folder zip and a lone manifest.sqlite (upstream fixtures, no real data).
const zip = new Uint8Array(readFileSync(new URL('./test/fixtures/mifitness-folder.zip', import.meta.url)));
const fromZip = keysFromPickedFiles([{name:'mifitness-folder.zip', bytes:zip}]);
assert.deepEqual(fromZip.map((k) => [k.did, k.key, k.source]), [
  ['1001', '00112233445566778899aabbccddeeff', 'archive'],
  ['1002', 'ffeeddccbbaa99887766554433221100', 'archive'],
]);

const plain = new Uint8Array(readFileSync(new URL('./test/fixtures/mifitness-manifest.sqlite', import.meta.url)));
const fromLoose = keysFromPickedFiles([{name:'manifest.sqlite', bytes:plain}]);
assert.deepEqual(fromLoose.map((k) => [k.did, k.source]), [['1001', 'folder']]);

// Mixed picks keep both sources and never throw on garbage.
const mixed = keysFromPickedFiles([
  {name:'manifest.sqlite', bytes:plain},
  {name:'note.json', bytes:new TextEncoder().encode(log)},
]);
assert.equal(mixed.length, 2);
// Mi Fitness rotates logs as `.log.bak.N`; the file is matched by content, not extension.
const rotated = keysFromPickedFiles([{name:'XiaomiFit.main.log.bak.1', bytes:new TextEncoder().encode(log)}]);
assert.deepEqual(rotated.map((k) => [k.did, k.key, k.source]), [[did, key, 'log']]);
const arbitrary = keysFromPickedFiles([{name:'weird.bin', bytes:new TextEncoder().encode(log)}]);
assert.equal(arbitrary.length, 1);
// The Shizuku path sends text windows; the same parser must read them.
const snippets = keysFromTextFiles([{name:'XiaomiFit.main.log.bak.1', text: log}]);
assert.deepEqual(snippets.map((k) => [k.did, k.key, k.source]), [[did, key, 'log']]);
assert.deepEqual(keysFromPickedFiles([{name:'x.bin', bytes:new Uint8Array([1,2,3])}]), []);
assert.deepEqual(keysFromLogText('nothing here'), []);

console.log('Pairing helper: log, zip, loose database, dedupe and garbage OK');