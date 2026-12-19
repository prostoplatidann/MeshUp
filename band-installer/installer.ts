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
function createPort() {
  let pending: { event:string; finish:(error?:Error)=>void }|undefined;
  let closing:Promise<void>|undefined;
  let error = '';

  function waitFor(event:string,start:()=>void) {
    return new Promise<void>((resolve,reject)=>{
      const finish = (failure?:Error) => {
        clearTimeout(timer);
        pending = undefined;
        if (failure) reject(failure);
        else resolve();
      };
      const timer = setTimeout(()=>finish(new Error('Bluetooth timeout')), 25000);
      pending = {event, finish};
      try { start(); }
      catch { finish(new Error('Bluetooth bridge error')); }
    });
  }

  return {
    label: 'Bluetooth Classic',
    get error() { return error; },
    onData: (_bytes:Uint8Array) => {},
    onClose: () => {},
    open() { return waitFor('open',()=>BandPort.open()); },
    close() {
      if (closing) return closing;
      pending?.finish(new Error('Bluetooth port closed'));
      closing = waitFor('closed',()=>BandPort.close());
      return closing;
    },
    write(data:Uint8Array) {
      if (closing || error || pending) return Promise.reject(new Error('Bluetooth port unavailable'));
      return waitFor('written',()=>BandPort.write(btoa(String.fromCharCode(...data))));
    },
    event(type:string, data:string) {
      if (pending?.event === type) {
        pending.finish();
      } else if (!closing && type === 'data') {
        this.onData(decode(data));
      } else if (!closing && !error && type === 'error') {
        error = data || 'Пропала связь с браслетом.';
        pending?.finish(new Error('Bluetooth connection lost'));
        this.onClose();
      }
    },
  };
}
let activePort:ReturnType<typeof createPort>|undefined;
Object.assign(window,{bandEvent(type:string,data:string) {
  activePort?.event(type,data);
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
  bar.hidden=true;
  bar.value='0';
  let device:XiaomiDevice|undefined;
  let port:ReturnType<typeof createPort>|undefined;
  let succeeded=false;
  let phase='Подготовка пакета';
  let failure='Не удалось открыть пакет. Скачай его заново.';
  try {
    const file=parseFile(decode(BandPort.file()));
    if(file.kind!=='rpk'||file.id!=='ru.meshup.meshup_app')throw Error();
    phase='Открытие Bluetooth Classic';
    status('Подключение по Bluetooth…');
    failure='Не удалось открыть Bluetooth Classic. Проверь сопряжение и закрой другие подключения к браслету.';
    port=activePort=createPort();
    await port.open();
    device=new XiaomiDevice(new StreamLink(port,'detect'),key,id);
    phase='Подключение к браслету';
    status('Подтверди подключение на браслете, если он попросит.');
    failure='Не удалось подключиться. Проверь данные сопряжения и доступность браслета.';
    await device.connect();
    phase='Проверка свободного места';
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
    phase='Передача RPK';
    failure='Установка не подтверждена. Проверь список приложений на браслете и совместимость версии.';
    bar.hidden=false;
    await device.install(file,(percent)=>{
      bar.value=String(percent);
      status(percent===100?'Проверяем результат на браслете…':'Установка МЭШапа '+file.version+' · '+percent+' %');
    });
    succeeded=true;
    status(device.apps.some(app=>app.id===file.id)
      ? 'МЭШап есть в списке приложений браслета. Проверь версию на браслете и вернись к расписанию.'
      : 'Передача завершена. Проверь результат на браслете.');
  } catch {
    status(port?.error ? `${phase}. ${port.error}` : failure);
  } finally {
    key.fill(0);
    try {
      if (device) await device.disconnect();
      else if (port) await port.close();
      if (succeeded) button.hidden=true;
      else {
        field('inputs').hidden=false;
        button.textContent='Повторить установку';
        button.disabled=false;
      }
    } catch {
      status(`${field('status').textContent} Для новой попытки заново открой установщик.`);
    } finally {
      activePort=undefined;
    }
  }
}
button.onclick=()=>void install();
status('Для установки понадобится ключ сопряжения твоего браслета. Он используется только для этого подключения.');
