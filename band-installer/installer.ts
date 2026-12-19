// SPDX-License-Identifier: AGPL-3.0-or-later
// Independent offline RPK installer. No browser storage, cloud account or network.
import { XiaomiDevice, STORAGE_RESERVE } from './src/device';
import { StreamLink } from './src/protocol/stream-link';
import { parseAuthKey } from './src/core/auth';
import { parseFile } from './src/core/files';

declare const BandPort: {
  hasPackage(): boolean;
  hasSaved(): boolean;
  load(): string;
  save(pair: string, device: string): boolean;
  forget(): boolean;
  file(): string;
  open(): void;
  write(data: string): void;
  close(): void;
};
const packageId = 'ru.meshup.meshup_app';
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
const bar = field('progress');
const operationButtons = ['start','probe','inspect','remove','load','forget'];
let busy = false;
let confirmRemoval = false;

function setBusy(value: boolean) {
  busy = value;
  for (const id of operationButtons) field(id).disabled = value;
}

function clearInputs() {
  field('pair').value = '';
  field('device').value = '';
  field('remember').checked = false;
}

function refreshSaved() {
  field('saved').hidden = !BandPort.hasSaved();
}

function getRpk() {
  const file = parseFile(decode(BandPort.file()));
  if (file.kind !== 'rpk' || file.id !== packageId) throw Error();
  return file;
}

function setConfirmation(value: boolean) {
  confirmRemoval = value;
  field('confirm').hidden = !value;
}

async function run(action: 'probe'|'install'|'inspect'|'remove') {
  if (busy) return;
  setConfirmation(false);
  let key: Uint8Array|undefined;
  let id = '';
  if (action !== 'probe') {
    try { key = parseAuthKey(field('pair').value); }
    catch {
      status('Введи действующий ключ сопряжения выбранного браслета или используй сохранённые данные.');
      return;
    }
    id = field('device').value.trim();
  }
  setBusy(true);
  const notice = field('credential-status');
  bar.hidden=true;
  bar.value='0';
  let device:XiaomiDevice|undefined;
  let port:ReturnType<typeof createPort>|undefined;
  let phase='Подготовка пакета';
  let failure='Не удалось открыть пакет. Скачай его заново.';
  try {
    if (key) {
      if (field('remember').checked) {
        const hex = Array.from(key, byte => byte.toString(16).padStart(2, '0')).join('');
        let saved = false;
        try { saved = BandPort.save(hex, id); } catch { /* Continue without saving. */ }
        notice.textContent = saved
          ? 'Данные сохранены в защищённом хранилище Android.'
          : 'Не удалось сохранить данные. Эта попытка продолжится.';
      }
      clearInputs();
      field('inputs').hidden = true;
    }
    const file = action === 'install' ? getRpk() : null;
    phase='Открытие Bluetooth Classic';
    status('Подключение по Bluetooth…');
    failure='Не удалось открыть Bluetooth Classic. Проверь сопряжение и закрой другие подключения к браслету.';
    port=activePort=createPort();
    await port.open();
    if (!key) {
      status('Bluetooth Classic открылся. Теперь можно проверить установленное приложение или установить обновление.');
      return;
    }
    device=new XiaomiDevice(new StreamLink(port,'detect'),key,id);
    phase='Подключение к браслету';
    status('Подтверди подключение на браслете, если он попросит.');
    failure='Не удалось подключиться. Проверь данные сопряжения и доступность браслета.';
    await device.connect();
    if (!file) {
      phase = 'Проверка приложений на браслете';
      failure = 'Браслет не подтвердил список приложений.';
      await device.refreshApps();
      const matches = device.apps.filter(app => app.id === packageId);
      if (matches.length === 0) {
        status('МЭШап отсутствует в списке приложений браслета.');
      } else if (action === 'inspect') {
        status('МЭШап установлен. Браслет не сообщает сертификат установленной версии.');
      } else if (matches.length === 1) {
        phase = 'Удаление МЭШапа';
        failure = 'Удаление не подтверждено. Проверь список приложений на браслете.';
        await device.deleteApp(matches[0]);
        status(device.apps.some(app => app.id === packageId)
          ? failure
          : 'МЭШап удалён с браслета.');
      } else {
        status('Найдено несколько записей МЭШапа. Удаление остановлено.');
      }
      return;
    }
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
    status(device.apps.some(app=>app.id===file.id)
      ? 'МЭШап есть в списке приложений браслета. Проверь версию на браслете и вернись к расписанию.'
      : 'Передача завершена. Проверь результат на браслете.');
  } catch {
    status(port?.error ? `${phase}. ${port.error}` : failure);
  } finally {
    key?.fill(0);
    try {
      if (device) await device.disconnect();
      else if (port) await port.close();
      field('inputs').hidden=false;
      refreshSaved();
      setBusy(false);
    } catch {
      status(`${field('status').textContent} Для новой попытки заново открой установщик.`);
    } finally {
      activePort=undefined;
    }
  }
}
field('start').onclick = () => void run('install');
field('probe').onclick = () => void run('probe');
field('inspect').onclick = () => void run('inspect');
field('remove').onclick = () => { if (!busy) setConfirmation(true); };
field('cancel').onclick = () => setConfirmation(false);
field('delete').onclick = () => { if (confirmRemoval) void run('remove'); };
field('load').onclick = () => {
  try {
    const values: unknown = JSON.parse(BandPort.load());
    if (typeof values !== 'object' || values === null ||
        !('pair' in values) || typeof values.pair !== 'string' ||
        !('device' in values) || typeof values.device !== 'string') throw Error();
    field('pair').value = values.pair;
    field('device').value = values.device;
    field('remember').checked = false;
    field('credential-status').textContent = 'Сохранённые данные подставлены.';
  } catch {
    field('credential-status').textContent = 'Не удалось прочитать данные. Введи их вручную.';
  }
};
field('forget').onclick = () => {
  clearInputs();
  field('credential-status').textContent = BandPort.forget()
    ? 'Сохранённые данные удалены.'
    : 'Не удалось полностью очистить сохранённые данные.';
  refreshSaved();
};
field('start').hidden = !BandPort.hasPackage();
refreshSaved();
status('Сначала проверь Bluetooth без ключа. Для установки и управления понадобятся данные сопряжения.');
