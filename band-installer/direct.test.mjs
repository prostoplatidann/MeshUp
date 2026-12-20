import {build} from 'esbuild';
import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const {outputFiles} = await build({stdin:{contents:"export * from './src/device';export * from './src/core/proto';",resolveDir:process.cwd()},bundle:true,platform:'node',format:'cjs',write:false});
const mod={exports:{}};
new Function('module','require',outputFiles[0].text)(mod, createRequire(import.meta.url));
const {XiaomiDevice,encodeCommand,decodeCommand}=mod.exports;
const app={id:'ru.meshup.meshup_app',sha:new Uint8Array([5,2])};
const payload=JSON.stringify({type:'schedule',days:[{date:'2026-12-20',weekday:'Вс'}]});
let sends=0;
const link={sendCommand:async bytes=>{
  const c=decodeCommand(bytes);
  assert.equal(c.type,20);
  if(c.subtype===4) link.onCommand(encodeCommand({type:20,subtype:6,rpk:{rpkDel:app}}));
  if(c.subtype===8){
    sends++;
    assert.equal(new TextDecoder().decode(c.rpk.message.content),payload);
    const ack=(target,count)=>link.onCommand(encodeCommand({type:20,subtype:9,rpk:{message:{app:target,content:new TextEncoder().encode(JSON.stringify({type:'schedule_ack',count}))}}}));
    ack({...app,id:'other'},1);
    ack(app,2);
    if(sends===2)ack(app,1);
  }
}};
const device=new XiaomiDevice(link,new Uint8Array(16));
device.connected=true;
let writes=0;
assert.equal(await device.deliverSchedule(app,payload,()=>writes++),true);
assert.equal(writes,1);
assert.equal(sends,2);
for (const disconnectAt of [4,8]) {
  const commands=[];
  link.sendCommand=async bytes=>{
    const c=decodeCommand(bytes);
    commands.push(c.subtype);
    if(c.subtype===4) link.onCommand(encodeCommand({type:20,subtype:6,rpk:{rpkDel:app}}));
    if(c.subtype===disconnectAt) link.onClose();
  };
  device.connected=true;
  writes=0;
  await assert.rejects(device.deliverSchedule(app,payload,()=>writes++),/Disconnected/);
  assert.equal(writes,disconnectAt===8 ? 1 : 0);
  assert.equal(commands.at(-1),disconnectAt);
}
link.maxFrame=100;
await assert.rejects(device.deliverSchedule(app,payload),/size/);
await assert.rejects(device.deliverSchedule({...app,id:'other'},payload));
console.log('Direct sync: UTF-8, ACK filtering, retry, size and package checks OK');
