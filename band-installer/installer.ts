// SPDX-License-Identifier: AGPL-3.0-or-later
// Independent offline RPK installer. No browser storage, cloud account or network.
import { XiaomiDevice, STORAGE_RESERVE } from './src/device';
import { StreamLink } from './src/protocol/stream-link';
import { parseAuthKey } from './src/core/auth';
import { parseFile } from './src/core/files';
import { type PairingCandidate, describeKey, keysFromPickedFiles, keysFromTextFiles, pickBestKey, sourceLabel } from './src/pairing/pairing-helper';

declare const BandPort: {
  autoFinished(): void;
  schedule(): string;
  syncEvent(event:string): void;
  hasPackage(): boolean;
  hasSaved(): boolean;
  load(): string;
  save(pair: string, device: string): boolean;
  forget(): boolean;
  file(): string;
  open(): void;
  reuse(): boolean;
  write(data: string): void;
  close(): void;
  shizukuState?(): string;
  shizukuRequest?(): void;
  readMiFitness?(): void;
};
const packageId = 'ru.meshup.meshup_app';
const field = (name:string) => document.getElementById(name) as HTMLInputElement;
const status = (text:string) => { field('status').textContent = text; };
const decode = (s:string) => Uint8Array.from(atob(s), c => c.charCodeAt(0));
function createPort() {
  let pending: { event:string; finish:(error?:Error)=>void }|undefined;
  let closing:Promise<void>|undefined;
  let error = '';
  let retryable = false;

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
    get retryable() { return retryable; },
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
      } else if (!closing && !error && (type === 'error' || type === 'retryable')) {
        error = data || 'Пропала связь с браслетом.';
        retryable = type === 'retryable';
        pending?.finish(new Error('Bluetooth connection lost'));
        this.onClose();
      }
    },
  };
}
type Port = ReturnType<typeof createPort>;
let activePort: Port|undefined;
let preparedPort: Port|undefined;
let probeTimer: ReturnType<typeof setTimeout>|undefined;
Object.assign(window,{bandEvent(type:string,data:string) {
  activePort?.event(type,data);
}});
const bar = field('progress');
const operationButtons = ['start','sync','probe','inspect','remove','load','forget'];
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

function takeProbe() {
  const port = preparedPort;
  if (port) port.onClose = () => {};
  preparedPort = undefined;
  clearTimeout(probeTimer);
  probeTimer = undefined;
  return port;
}

async function closeProbe(port: Port, message: string) {
  if (preparedPort !== port) return;
  takeProbe();
  setBusy(true);
  try {
    await port.close();
    status(message);
    setBusy(false);
  } catch {
    status('Закрытие Bluetooth не подтвердилось. Заново открой установщик.');
  } finally {
    activePort = undefined;
  }
}

function keepProbe(port: Port) {
  preparedPort = port;
  port.onClose = () => void closeProbe(port, 'Браслет закрыл проверочное соединение. Повтори проверку или начни установку.');
  probeTimer = setTimeout(
    () => void closeProbe(port, 'Проверочное соединение закрыто. При установке МЭШап подключится заново.'),
    20000,
  );
}

async function run(action: 'sync'|'probe'|'install'|'inspect'|'remove') {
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
  let port: Port|undefined;
  let keptProbe = false;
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
    port = takeProbe();
    if (port && (port.error || !BandPort.reuse())) {
      await port.close();
      activePort = port = undefined;
    }
    if (!port) {
      for (let attempt = 0;; attempt++) {
        port = activePort = createPort();
        try {
          await port.open();
          break;
        } catch (error) {
          if (!port.retryable || attempt === 2) throw error;
          await port.close();
          activePort = port = undefined;
          status(`Android не открыл Bluetooth Classic. Повторяем подключение (${attempt + 2} из 3)…`);
          await new Promise(resolve => setTimeout(resolve, 650 * (attempt + 1)));
        }
      }
    }
    if (!key) {
      keepProbe(port);
      keptProbe = true;
      status('Bluetooth Classic открылся. В ближайшие 20 секунд можно использовать это соединение для установки или проверки приложения.');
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
      } else if (action === 'sync') {
        if (matches.length !== 1 || !matches[0].sha?.length) {
          status('Не удалось однозначно определить МЭШап на браслете.');
          return;
        }
        phase = 'Отправка расписания';
        status('Открой МЭШап на браслете. Ждём подтверждения…');
        let written = false;
        const unconfirmed = () => {
          BandPort.syncEvent('unconfirmed');
          status('Пакет отправлен, но подтверждения нет. Проверь расписание на браслете.');
        };
        BandPort.syncEvent('send');
        try {
          const ok = await device.deliverSchedule(matches[0], BandPort.schedule(), () => {
            written = true;
            BandPort.syncEvent('written');
          });
          if (ok) {
            BandPort.syncEvent('ack');
            status('МЭШап на браслете подтвердил приём расписания.');
          } else {
            BandPort.syncEvent('timeout');
            unconfirmed();
          }
        } catch (e) {
          if (written) {
            unconfirmed();
          } else {
            BandPort.syncEvent('error');
            status(e instanceof Error && e.message === 'size'
              ? 'Расписание не помещается в один пакет Bluetooth.'
              : 'Не удалось завершить отправку расписания. ' + (port.error || 'Проверь Bluetooth и попробуй снова.'));
          }
        }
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
    if (keptProbe) {
      setBusy(false);
    } else {
      try {
        if (device) await device.disconnect();
        else if (port) await port.close();
        field('inputs').hidden=false;
        refreshSaved();
        setBusy(false);
      } catch {
        status(`${field('status').textContent} Для новой попытки заново открой установщик.`);
      } finally {
        if (!preparedPort) activePort=undefined;
      }
    }
  }
}
const syncing = !!BandPort.schedule();
field('sync').hidden = !syncing;
field('sync').onclick = () => void run('sync');
if (syncing) {
  const schedule = JSON.parse(BandPort.schedule());
  const days: {weekday:string;date:string;lessons:{homework?:string}[]}[] = schedule.days;
  const homeworkCount = days.reduce((sum,d) => sum + d.lessons.filter(l => l.homework?.trim()).length, 0);
  const total = days.reduce((count, day) => count + day.lessons.length, 0);
  field('summary').textContent = (schedule.homeworkPartial ? 'Не все задания удалось проверить. Часть ДЗ может отсутствовать. ' : '') + 'Всего занятий: ' + total + ', с ДЗ: ' + homeworkCount + '. По дням: ' + days.map(day =>
    day.weekday + ' ' + day.date.slice(8) + '.' + day.date.slice(5,7) + ' — ' + day.lessons.length).join(' · ');
  field('summary').hidden = false;
  field('heading').textContent = 'Расписание на браслет';
  field('remove').hidden = true;
}
field('start').onclick = () => void run('install');
field('probe').onclick = () => void run('probe');
field('inspect').onclick = () => void run('inspect');
field('remove').onclick = () => { if (!busy) setConfirmation(true); };
field('cancel').onclick = () => setConfirmation(false);
field('delete').onclick = () => { if (confirmRemoval) void run('remove'); };
function loadSaved(): boolean {
  try {
    const values: unknown = JSON.parse(BandPort.load());
    if (typeof values !== 'object' || values === null ||
        !('pair' in values) || typeof values.pair !== 'string' ||
        !('device' in values) || typeof values.device !== 'string') throw Error();
    field('pair').value = values.pair;
    field('device').value = values.device;
    field('remember').checked = false;
    field('credential-status').textContent = 'Сохранённые данные подставлены.';
    return true;
  } catch {
    field('credential-status').textContent = 'Не удалось прочитать данные. Введи их вручную.';
    return false;
  }
}
field('load').onclick = () => { loadSaved(); };
Object.assign(window, {
  async meshupAutoSync() {
    try {
      if (!syncing || busy || !BandPort.hasSaved() || !loadSaved()) return;
      await run('sync');
    } finally {
      BandPort.autoFinished();
    }
  }
});
field('forget').onclick = () => {
  clearInputs();
  field('credential-status').textContent = BandPort.forget()
    ? 'Сохранённые данные удалены.'
    : 'Не удалось полностью очистить сохранённые данные.';
  refreshSaved();
};
field('start').hidden = !BandPort.hasPackage();
refreshSaved();

// ---------------------------- pairing helper (offline) ----------------------------
// Reads the auth key and Device ID from Mi Fitness data: a user-picked copy (zip/logs)
// or, through Shizuku, straight from the phone's Mi Fitness folder. Nothing leaves the device.
const pairingButton = document.getElementById('pairing') as HTMLButtonElement|null;
const pairingFile = document.getElementById('pairing-file') as HTMLInputElement|null;
const pairingList = document.getElementById('pairing-list') as HTMLElement|null;
const pairingDevice = document.getElementById('pairing-device') as HTMLButtonElement|null;

function usePairing(candidate: PairingCandidate) {
  field('pair').value = candidate.key;
  field('device').value = candidate.did ?? '';
  field('credential-status').textContent =
    'Нашёл ' + describeKey(candidate) + ' ' + sourceLabel(candidate) + '. Проверь и нажми «Установить МЭШап».';
}

function showPairing(found: PairingCandidate[]) {
  if (!pairingList) return;
  pairingList.replaceChildren();
  pairingList.hidden = true;
  if (!found.length) {
    field('credential-status').textContent =
      'В этих данных нет ключа сопряжения. Нужен архив папки Mi Fitness (Zip) или её журнал с encryptKey, did и phoneId.';
    return;
  }
  if (found.length === 1) {
    usePairing(found[0]);
    return;
  }
  const best = pickBestKey(found);
  if (best) usePairing(best);
  field('credential-status').textContent =
    'Нашёл ' + found.length + ' записей. Подставлена вероятная — при необходимости выбери другую:';
  pairingList.hidden = false;
  for (const candidate of found) {
    const button = document.createElement('button');
    button.className = 'secondary';
    button.textContent = describeKey(candidate) + ' · ' + sourceLabel(candidate);
    button.onclick = () => { usePairing(candidate); pairingList!.hidden = true; };
    pairingList.appendChild(button);
  }
}

async function readPairingFiles(list: FileList): Promise<{name:string;bytes:Uint8Array}[]> {
  const out: {name:string;bytes:Uint8Array}[] = [];
  for (const file of Array.from(list)) {
    if (file.size > 32 * 1024 * 1024) continue;
    out.push({name:file.name || 'file',bytes:new Uint8Array(await file.arrayBuffer())});
  }
  return out;
}

async function onPairingPicked() {
  const input = pairingFile;
  if (!input?.files?.length) return;
  const files = await readPairingFiles(input.files);
  input.value = '';
  showPairing(keysFromPickedFiles(files));
}

function readFromDevice() {
  if (typeof BandPort.readMiFitness !== 'function') return;
  field('credential-status').textContent = 'Читаю данные Mi Fitness через Shizuku…';
  BandPort.readMiFitness();
}

if (pairingButton && pairingFile && typeof pairingButton.addEventListener === 'function') {
  pairingButton.addEventListener('click', () => { pairingFile.value = ''; pairingFile.click(); });
  if (typeof pairingFile.addEventListener === 'function') {
    pairingFile.addEventListener('change', () => { void onPairingPicked(); });
  }
}

if (pairingDevice && typeof pairingDevice.addEventListener === 'function') {
  pairingDevice.addEventListener('click', () => {
    if (typeof BandPort.shizukuState !== 'function') {
      field('credential-status').textContent = 'Чтение через Shizuku доступно только в приложении на Android.';
      return;
    }
    const state = BandPort.shizukuState();
    if (state === 'unavailable') {
      field('credential-status').textContent =
        'Shizuku не запущен. Запусти Shizuku (через ADB или беспроводную отладку) и повтори.';
      return;
    }
    if (state === 'denied') {
      BandPort.shizukuRequest?.();
      field('credential-status').textContent = 'Подтверди запрос доступа для МЭШап в Shizuku.';
      return;
    }
    readFromDevice();
  });
}

Object.assign(window, {
  bandKeyFiles(payload: string) {
    let data: unknown;
    try { data = JSON.parse(payload); } catch { return; }
    if (!data || typeof data !== 'object') return;
    const error = (data as {error?: unknown}).error;
    if (typeof error === 'string') {
      field('credential-status').textContent = error === 'no_access'
        ? 'Нет доступа Shizuku. Разреши его в Shizuku и повтори.'
        : 'В данных Mi Fitness на телефоне не нашёл ключ сопряжения.';
      return;
    }
    const raw = (data as {files?: unknown}).files;
    const items = Array.isArray(raw) ? raw.map((f) => ({
      name: String((f as {name?: unknown})?.name ?? 'Mi Fitness'),
      text: String((f as {text?: unknown})?.text ?? ''),
    })) : [];
    showPairing(keysFromTextFiles(items));
  },
  bandShizuku(state: string) {
    if (state === 'granted') readFromDevice();
    else if (state === 'denied') field('credential-status').textContent = 'Доступ Shizuku не выдан.';
  },
});

status(syncing ? 'Выбери сохранённые данные или введи ключ. Расписание и ДЗ за 7 дней будут отправлены на выбранный браслет.' : 'Bluetooth можно проверить без ключа. Для установки и управления понадобятся данные сопряжения.');
