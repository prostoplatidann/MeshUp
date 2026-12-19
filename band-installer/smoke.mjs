import vm from 'node:vm';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync('installer.html','utf8');
const code=html.split('<script>')[1].split('</script>')[0];
const elements={};
const field=id=>elements[id]??={value:''};
let opened=0;
let closing=0;
let saved;
const tick=()=>new Promise(resolve=>setImmediate(resolve));
const context={
  document:{getElementById:field},
  atob,btoa,TextDecoder,TextEncoder,Uint8Array,Blob,crypto:globalThis.crypto,
  setTimeout,clearTimeout,console,
  BandPort:{
    hasPackage:()=>true,
    hasSaved:()=>!!saved,
    load:()=>JSON.stringify(saved),
    save(pair,device){ saved={pair,device}; return true; },
    forget(){ saved=undefined; return true; },
    file:()=>readFileSync(process.argv[2]).toString('base64'),
    open(){
      opened++;
      if(opened===3){
        context.bandEvent('open','');
        return;
      }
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
assert.equal(saved,undefined);

field('pair').value='00'.repeat(16);
field('device').value='local-test-device';
field('remember').checked=true;
field('start').onclick();
await tick();
assert.equal(opened,2);
assert.equal(closing,2);
assert.ok(field('status').textContent.includes('Браслет не ответил за 20 секунд.'));
context.bandEvent('closed','');
await tick();
assert.equal(field('start').disabled,false);
assert.deepEqual(saved,{pair:'00'.repeat(16),device:'local-test-device'});

field('load').onclick();
assert.equal(field('device').value,'local-test-device');
assert.equal(field('remember').checked,false);
field('forget').onclick();
assert.equal(saved,undefined);
assert.equal(field('pair').value,'');
assert.equal(field('device').value,'');

field('probe').onclick();
await tick();
assert.equal(opened,3);
assert.ok(field('status').textContent.includes('Bluetooth Classic открылся'));
context.bandEvent('closed','');
await tick();
field('remove').onclick();
assert.equal(field('confirm').hidden,false);
assert.equal(opened,3);
field('cancel').onclick();
assert.equal(field('confirm').hidden,true);
field('delete').onclick();
assert.equal(opened,3);
console.log('Installer RPK, Bluetooth probe, credentials and removal confirmation OK');
