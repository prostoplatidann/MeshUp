import vm from 'node:vm';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync('installer.html','utf8');
const code=html.split('<script>')[1].split('</script>')[0];
const elements={};
const field=id=>elements[id]??={value:''};
let opened=0;
const context={
  document:{getElementById:field},
  atob,btoa,TextDecoder,TextEncoder,Uint8Array,Blob,crypto:globalThis.crypto,
  setTimeout,clearTimeout,console,
  BandPort:{file:()=>readFileSync(process.argv[2]).toString('base64'),
    open(){opened++;context.bandEvent('error','unavailable');}, close(){}}
};
context.window=context;
vm.runInNewContext(code,context);
assert.ok(field('status').textContent.includes('сопряжения'));
field('start').onclick();
assert.equal(opened,0);
field('pair').value='00'.repeat(16);
field('start').onclick();
await new Promise(resolve=>setTimeout(resolve,30));
assert.equal(opened,1);
assert.equal(field('pair').value,'');
assert.ok(field('status').textContent.includes('прервано'));
console.log('Installer page, RPK parsing and Bluetooth error handling OK');
