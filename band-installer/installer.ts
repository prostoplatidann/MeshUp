// SPDX-License-Identifier: AGPL-3.0-or-later
// Independent offline RPK installer. No browser storage, cloud account or network.
import { XiaomiDevice, STORAGE_RESERVE } from './src/device';
import { StreamLink } from './src/protocol/stream-link';
import { parseAuthKey } from './src/core/auth';
import { parseFile } from './src/core/files';

declare const BandPort: { file():string; open():void; write(data:string):void; close():void };
const field = (name:string) => document.getElementById(name) as HTMLInputElement;
const status = (text:string) => { field('status').textContent = text; };
const decode = (s:string) => Uint8Array.from(atob(s), c => c.charCodeAt(0));
const port = {
  label: 'Bluetooth Classic',
  onData: (_bytes:Uint8Array) => {},
  onClose: () => {},
  async close() { BandPort.close(); },
  write(data:Uint8Array) {
    return waitFor('written',()=>BandPort.write(btoa(String.fromCharCode(...data))));
  }
};
let pending: {event:string, resolve:()=>void, reject:()=>void}|undefined;
function waitFor(event:string,start:()=>void) {
  return new Promise<void>((resolve,reject)=>{
    const timer=setTimeout(()=>{pending=undefined;reject();},25000);
    pending={event,resolve:()=>{clearTimeout(timer);resolve();},reject:()=>{clearTimeout(timer);reject();}};
    start();
  });
}
let disconnected=false;
Object.assign(window,{bandEvent(type:string,data:string) {
  if(type==='data'){ port.onData(decode(data)); return; }
  if(type==='error'||type==='close'){
    disconnected=true;
    pending?.reject();
    pending=undefined;
    port.onClose();
  } else if(pending?.event===type){
    const done=pending;
    pending=undefined;
    done.resolve();
  }
}});
const button=field('start');
const bar=field('progress');
async function install(){
  if(button.disabled)return;
  let key;
  try { key=parseAuthKey(field('pair').value); }
  catch { status('Проверь формат ключа сопряжения.');return; }
  const id=field('device').value.trim();
  field('pair').value='';
  field('device').value='';
  field('inputs').hidden=true;
  button.disabled=true;
  let device:XiaomiDevice|undefined;
  let failure='Не удалось открыть пакет. Скачай его заново.';
  try {
    const file=parseFile(decode(BandPort.file()));
    if(file.kind!=='rpk'||file.id!=='ru.meshup.meshup_app')throw Error();
    status('Подключение по Bluetooth…');
    failure='Не удалось открыть Bluetooth Classic. Проверь сопряжение и закрой другие подключения к браслету.';
    await waitFor('open',()=>BandPort.open());
    device=new XiaomiDevice(new StreamLink(port,'detect'),key,id);
    status('Подтверди подключение на браслете, если он попросит.');
    failure='Не удалось подключиться. Проверь данные сопряжения и доступность браслета.';
    await device.connect();
    status('Проверяем свободное место…');
    failure='Браслет не сообщил объём свободного места. Установка остановлена.';
    await device.refreshStorage(8000);
    const storage=device.info.storage;
    if(!storage?.total || !Number.isFinite(storage.used))throw Error();
    if(storage.total-storage.used-file.bytes.length < storage.total*STORAGE_RESERVE){
      status('Мало свободного места. После установки должно остаться не менее 20 %.');return;
    }
    if(device.info.battery!=null && device.info.battery<20){
      status('Заряди браслет хотя бы до 20 % и попробуй снова.');return;
    }
    failure='Установка не подтверждена. Проверь список приложений на браслете и совместимость версии.';
    bar.hidden=false;
    await device.install(file,(percent)=>{
      bar.value=String(percent);
      status(percent===100?'Проверяем результат на браслете…':'Установка МЭШапа '+file.version+' · '+percent+' %');
    });
    status(device.apps.some(app=>app.id===file.id)
      ? 'МЭШап есть в списке приложений браслета. Проверь версию на браслете и вернись к расписанию.'
      : 'Передача завершена. Проверь результат на браслете.');
  } catch {
    status(disconnected?'Соединение прервано. Проверь браслет и открой установщик заново.':failure);
  } finally {
    key.fill(0);
    button.hidden=true;
    await device?.disconnect().catch(()=>{});
    if(!device)BandPort.close();
  }
}
button.onclick=()=>void install();
status('Для установки понадобится ключ сопряжения твоего браслета. Он используется только для этого подключения.');
