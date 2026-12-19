import vm from 'node:vm';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync('installer.html','utf8');
const code=html.split('<script>')[1].split('</script>')[0];
const elements={};
const field=id=>elements[id]??={value:''};
let opened=0;
let closing=0;
const tick=()=>new Promise(resolve=>setImmediate(resolve));
const context={
  document:{getElementById:field},
  atob,btoa,TextDecoder,TextEncoder,Uint8Array,Blob,crypto:globalThis.crypto,
  setTimeout,clearTimeout,console,
  BandPort:{file:()=>readFileSync(process.argv[2]).toString('base64'),
    open(){
      opened++;
      context.bandEvent('error',opened===1
        ? 'Браслет не открыл Bluetooth Classic.'
        : 'Браслет не ответил за 20 секунд.');
    },
    close(){closing++;}
  }
};
context.window=context;
vm.runInNewContext(code,context);
assert.ok(field('status').textContent.includes('сопряжения'));
field('start').onclick();
assert.equal(opened,0);
field('pair').value='00'.repeat(16);
field('start').onclick();
await tick();
assert.equal(opened,1);
assert.equal(closing,1);
assert.equal(field('pair').value,'');
assert.ok(field('status').textContent.includes('Открытие Bluetooth Classic'));
assert.ok(field('status').textContent.includes('Браслет не открыл Bluetooth Classic.'));
assert.equal(field('start').disabled,true);
field('start').onclick();
assert.equal(opened,1);
context.bandEvent('closed','');
await tick();
assert.equal(field('inputs').hidden,false);
assert.equal(field('start').disabled,false);
assert.equal(field('start').textContent,'Повторить установку');

field('pair').value='00'.repeat(16);
field('start').onclick();
await tick();
assert.equal(opened,2);
assert.equal(closing,2);
assert.ok(field('status').textContent.includes('Браслет не ответил за 20 секунд.'));
context.bandEvent('closed','');
await tick();
assert.equal(field('start').disabled,false);
console.log('Installer page, RPK parsing and Bluetooth error handling OK');
