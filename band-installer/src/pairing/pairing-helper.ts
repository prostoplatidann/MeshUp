// SPDX-License-Identifier: AGPL-3.0-or-later
// Pairing helper: finds the band auth key and Device ID in a copy of Mi Fitness data.
//
// Input is what the user picks by hand: a zip of the Mi Fitness folder (iPhone/iPad
// Files → Mi Fitness → Compress) or the Mi Fitness text logs. Nothing leaves the phone,
// no cloud login and no storage. Pure functions so the same code is unit-tested in Node.

import { keysFromFiles, keysFromZip } from './mifitness-files';

export interface PickedFile {
  name: string;
  bytes: Uint8Array;
}

export interface PairingCandidate {
  name: string;
  model?: string;
  mac?: string;
  did?: string;
  key: string;
  phoneId?: string;
  entry?: string;
  source: 'archive' | 'folder' | 'log';
}

const HEX32 = /^[0-9a-f]{32}$/;

/** Mi Fitness keeps rotated logs slightly above 8 MiB, so allow a wide read. */
const MAX_TEXT_BYTES = 32 * 1024 * 1024;

function cleanKey(value: string): string | undefined {
  const key = value.trim().toLowerCase().replace(/^0x/, '');
  return HEX32.test(key) ? key : undefined;
}

function isZip(b: Uint8Array): boolean {
  return b.length >= 4 && b[0] === 0x50 && b[1] === 0x4b &&
    (b[2] === 3 || b[2] === 5 || b[2] === 7) && (b[3] === 4 || b[3] === 6 || b[3] === 8);
}

function basename(path: string): string {
  return path.replace(/\\/g, '/').split('/').pop() ?? path;
}

function stringField(window: string, names: string[]): string | undefined {
  for (const name of names) {
    const re = new RegExp('"' + name + '"\\s*:\\s*"([^"]{1,160})"');
    const m = re.exec(window);
    const value = m?.[1]?.trim();
    if (value && value !== 'null') return value;
  }
  return undefined;
}

function numberField(window: string, names: string[]): string | undefined {
  for (const name of names) {
    const re = new RegExp('"' + name + '"\\s*:\\s*"?([0-9]{1,20})"?');
    const m = re.exec(window);
    if (m?.[1]) return m[1];
  }
  return undefined;
}

/**
 * Keys found in Mi Fitness text output (`XiaomiFit*.log`, `deviceinfo*.json`).
 * Mi Fitness prints a device block with `encryptKey` next to `did`, `model`, `phoneId`.
 */
export function keysFromLogText(text: string, fileName = 'log'): PairingCandidate[] {
  const out: PairingCandidate[] = [];
  const seen = new Set<string>();
  const keyRe = /"(?:encryptKey|encrypt_key|authKey|auth_key)"\s*:\s*"((?:0x)?[0-9a-fA-F]{32})"/g;
  for (const match of text.matchAll(keyRe)) {
    const key = cleanKey(match[1]);
    if (!key) continue;
    const at = match.index ?? 0;
    // The device block lives within a few hundred bytes of its key; a wide window also
    // covers pretty-printed JSON where `did`/`phoneId` come before `encryptKey`.
    const window = text.slice(Math.max(0, at - 1500), Math.min(text.length, at + 1500));
    const did = numberField(window, ['did', 'deviceId', 'identifier']);
    const model = stringField(window, ['model']);
    const name = stringField(window, ['name', 'deviceName']);
    const mac = stringField(window, ['mac', 'randomMac', 'macAddress']);
    const phoneId = stringField(window, ['phoneId', 'phone_id', 'virtualAppID']);
    const id = `${did ?? mac ?? ''}:${key}`;
    if (seen.has(id)) continue;
    seen.add(id);
    out.push({ name: name ?? fileName, model, mac, did, key, phoneId, source: 'log' });
  }
  return out;
}

/** Everything that can be read from the files the user picked, archives first. */
export function keysFromPickedFiles(files: PickedFile[]): PairingCandidate[] {
  const out: PairingCandidate[] = [];
  const loose: Record<string, Uint8Array> = {};

  for (const file of files) {
    if (!isZip(file.bytes)) {
      loose[file.name.replace(/\\/g, '/')] = file.bytes;
      continue;
    }
    try {
      for (const k of keysFromZip(file.bytes)) out.push({ ...k, source: 'archive' });
    } catch {
      // A damaged or password-protected archive must not break the other files.
    }
  }

  if (Object.keys(loose).length) {
    try {
      for (const k of keysFromFiles(loose)) out.push({ ...k, source: 'folder' });
    } catch {
      // Not a Mi Fitness database: fall through to the text logs below.
    }
  }

  for (const file of files) {
    if (isZip(file.bytes)) continue;
    // Mi Fitness rotates its logs as `XiaomiFit.main.log.bak.1`, so match the content
    // rather than the extension; a binary file simply will not decode to these markers.
    if (file.bytes.length > MAX_TEXT_BYTES) continue;
    try {
      const text = new TextDecoder().decode(file.bytes);
      if (!text.includes('encryptKey') && !text.includes('encrypt_key') &&
          !text.includes('authKey') && !text.includes('auth_key')) continue;
      for (const k of keysFromLogText(text, basename(file.name))) out.push(k);
    } catch {
      // Binary file: ignore.
    }
  }

  return dedupe(out);
}

function dedupe(candidates: PairingCandidate[]): PairingCandidate[] {
  const seen = new Set<string>();
  return candidates.filter((c) => {
    const id = `${c.did ?? c.mac ?? c.name}:${c.key}`;
    if (seen.has(id)) return false;
    seen.add(id);
    return true;
  });
}

/** Text windows read from Mi Fitness logs, e.g. through Shizuku. */
export interface TextSnippet {
  name: string;
  text: string;
}

export function keysFromTextFiles(items: TextSnippet[]): PairingCandidate[] {
  const out: PairingCandidate[] = [];
  for (const item of items) {
    try {
      for (const k of keysFromLogText(item.text, item.name || 'Mi Fitness')) out.push(k);
    } catch {
      // A broken snippet must not hide the other files.
    }
  }
  return dedupe(out);
}

/** The Band 10 entry if present, otherwise the first key. */
export function pickBestKey(
  candidates: PairingCandidate[],
  preferredModel = 'miwear.watch.o66gl',
): PairingCandidate | undefined {
  return candidates.find((c) => c.model === preferredModel) ??
    candidates.find((c) => /band\s*10/i.test(c.name)) ??
    candidates[0];
}

export function describeKey(candidate: PairingCandidate): string {
  return [
    candidate.name || 'Браслет',
    candidate.model,
    candidate.did ? `Device ID ${candidate.did}` : '',
    `ключ …${candidate.key.slice(-4)}`,
  ].filter(Boolean).join(' · ');
}

export function sourceLabel(candidate: PairingCandidate): string {
  return candidate.source === 'log' ? 'из журнала Mi Fitness' : 'из данных Mi Fitness';
}