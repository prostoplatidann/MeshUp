import vm from 'node:vm';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
const html=readFileSync('installer.html','utf8');
const code=html.split('<script>')[1].split('</script>')[0];
const fixture=readFileSync(process.argv[2]).toString('base64');
const tick=()=>new Promise(resolve=>setImmediate(resolve));
const pair='00'.repeat(16);

function harness(openEvents, schedule='', initialSaved) {
  const elements={};
  const field=id=>elements[id]??={value:''};
  const calls={opened:0,closing:0,reused:0};
  const timers=new Map();
  let saved=initialSaved;
  let finished=0, saves=0;
  let ready=false;
  let now=0;
  let nextTimer=0;

  const context={
    document:{getElementById:field},
    atob,btoa,TextDecoder,TextEncoder,Uint8Array,Blob,crypto:globalThis.crypto,
    setTimeout(run,delay) {
      const id=++nextTimer;
      timers.set(id,{run,at:now+delay});
      return id;
    },
    clearTimeout(id) { timers.delete(id); },
    console,
    BandPort:{
      schedule:()=>schedule,
      autoFinished(){ finished++; },
      hasPackage:()=>true,
      hasSaved:()=>!!saved,
      load:()=>JSON.stringify(saved),
      save(pair,device){ saves++; saved={pair,device}; return true; },
      forget(){ saved=undefined; return true; },
      file:()=>fixture,
      open(){
        const [type,data]=openEvents[calls.opened++];
        ready=type==='open';
        context.bandEvent(type,data);
      },
      reuse(){
        calls.reused++;
        return ready;
      },
      write(){ /* The bridge never returns any device data. */ },
      close(){
        ready=false;
        calls.closing++;
      }
    }
  };
  context.window=context;
  vm.runInNewContext(code,context);

  async function advance(ms) {
    const target=now+ms;
    for (;;) {
      const next=[...timers].filter(([,timer])=>timer.at<=target)
        .sort((a,b)=>a[1].at-b[1].at)[0];
      if (!next) break;
      const [id,timer]=next;
      now=timer.at;
      timers.delete(id);
      timer.run();
      await tick();
    }
    now=target;
  }

  function event(type,data='') {
    if (type==='error') ready=false;
    context.bandEvent(type,data);
  }

  return {field,calls,event,advance,saved:()=>saved,auto:context.meshupAutoSync,finished:()=>finished,saves:()=>saves};
}

const {field,calls,event,saved}=harness([
  ['error','Браслет не открыл Bluetooth Classic.'],
  ['error','Браслет не ответил за 20 секунд.'],
]);
assert.ok(field('status').textContent.includes('сопряжения'));
field('start').onclick();
assert.equal(calls.opened,0);
field('pair').value=pair;
field('start').onclick();
await tick();
assert.equal(calls.opened,1);
assert.equal(calls.closing,1);
assert.equal(field('pair').value,'');
assert.ok(field('status').textContent.includes('Открытие Bluetooth Classic'));
assert.ok(field('status').textContent.includes('Браслет не открыл Bluetooth Classic.'));
assert.equal(field('start').disabled,true);
field('start').onclick();
assert.equal(calls.opened,1);
event('closed');
await tick();
assert.equal(field('inputs').hidden,false);
assert.equal(field('start').disabled,false);
assert.equal(saved(),undefined);

field('pair').value=pair;
field('device').value='local-test-device';
field('remember').checked=true;
field('start').onclick();
await tick();
assert.equal(calls.opened,2);
assert.equal(calls.closing,2);
assert.ok(field('status').textContent.includes('Браслет не ответил за 20 секунд.'));
event('closed');
await tick();
assert.equal(field('start').disabled,false);
assert.deepEqual(saved(),{pair,device:'local-test-device'});

field('load').onclick();
assert.equal(field('device').value,'local-test-device');
assert.equal(field('remember').checked,false);
field('forget').onclick();
assert.equal(saved(),undefined);
assert.equal(field('pair').value,'');
assert.equal(field('device').value,'');

field('remove').onclick();
assert.equal(field('confirm').hidden,false);
assert.equal(calls.opened,2);
field('cancel').onclick();
assert.equal(field('confirm').hidden,true);
field('delete').onclick();
assert.equal(calls.opened,2);

const reuse=harness([['open','']]);
reuse.field('probe').onclick();
await tick();
assert.equal(reuse.calls.opened,1);
assert.equal(reuse.calls.closing,0);
assert.ok(reuse.field('status').textContent.includes('Bluetooth Classic открылся'));
assert.equal(reuse.field('start').disabled,false);
reuse.field('pair').value=pair;
reuse.field('start').onclick();
await tick();
assert.equal(reuse.calls.reused,1);
assert.equal(reuse.calls.opened,1);
assert.equal(reuse.calls.closing,0);
assert.equal(reuse.field('start').disabled,true);
reuse.event('error','Синтетический обрыв после повторного использования порта.');
await tick();
assert.equal(reuse.calls.closing,1);
reuse.event('closed');
await tick();
assert.equal(reuse.field('start').disabled,false);

const idle=harness([['open','']]);
idle.field('probe').onclick();
await tick();
await idle.advance(19999);
assert.equal(idle.calls.closing,0);
await idle.advance(1);
assert.equal(idle.calls.closing,1);
idle.event('closed');
await tick();
assert.equal(idle.field('probe').disabled,false);

const stale=harness([['open',''],['open','']]);
stale.field('probe').onclick();
await tick();
stale.event('error','Браслет закрыл соединение в режиме ожидания.');
await tick();
assert.equal(stale.calls.closing,1);
stale.field('probe').onclick();
assert.equal(stale.calls.opened,1);
stale.event('closed');
await tick();
stale.field('probe').onclick();
await tick();
assert.equal(stale.calls.opened,2);
assert.equal(stale.calls.reused,0);

const retry=harness([
  ['retryable','Временный отказ подключения.'],
  ['retryable','Временный отказ подключения.'],
  ['open',''],
]);
retry.field('probe').onclick();
await tick();
assert.equal(retry.calls.opened,1);
assert.equal(retry.calls.closing,1);
await retry.advance(2500);
assert.equal(retry.calls.opened,1);
retry.event('closed');
await tick();
await retry.advance(649);
assert.equal(retry.calls.opened,1);
await retry.advance(1);
assert.equal(retry.calls.opened,2);
assert.equal(retry.calls.closing,2);
retry.event('closed');
await tick();
await retry.advance(1299);
assert.equal(retry.calls.opened,2);
await retry.advance(1);
assert.equal(retry.calls.opened,3);
assert.equal(retry.field('probe').disabled,false);
assert.ok(retry.field('status').textContent.includes('Bluetooth Classic открылся'));

console.log('Installer RPK, Bluetooth probe reuse, timeout, retries and credentials OK');

const schedule=JSON.stringify({days:[{weekday:'Вс',date:'2026-12-20',lessons:[]}]});
for (const missing of [undefined, {pair:123}, {pair:'bad',device:''}]) {
  const bg=harness([],schedule,missing);
  await bg.auto();
  assert.equal(bg.finished(),1);
  assert.equal(bg.calls.opened,0);
  assert.equal(bg.saves(),0);
}
const bg=harness([['error','Недоступно']],schedule,{pair,device:''});
assert.equal(bg.calls.opened,0);
assert.equal(bg.finished(),0);
bg.field('remember').checked=true;
const done=bg.auto();
await tick();
assert.equal(bg.calls.opened,1);
assert.equal(bg.finished(),0);
bg.event('closed');
await done;
assert.equal(bg.finished(),1);
assert.equal(bg.saves(),0);
assert.match(html,/id="pairing" class="secondary" data-module="pairing-helper"/);
assert.match(html,/id="pairing-file" type="file" multiple hidden/);
assert.match(html,/id="pairing-device"/);
assert.match(html,/id="transfer-note"/);
console.log('Explicit background sync, no writes, completion and pairing placeholder OK');
