# Offline Smart Band installer

This separate HTML utility is adapted from [ptrinh/miband-hack](https://github.com/ptrinh/miband-hack/tree/431395268bf170df50952807087a76b58645d9d1), under AGPL-3.0-or-later. See LICENSE. Direct schedule delivery adds Xiaomi commands 20/7–9 using the [third-party app schema](https://github.com/AstralSightStudios/AstroBox-NG-Module-Pb/blob/HEAD/protos/xiaomi/wear_thirdparty_app.proto). Delivery requires schedule_ack from the selected app. Android integration and offline UI added on 2026-12-19. No cloud login or account storage. Bundled third party notices are in the HTML.

Rebuild in this directory using Node.js 26 with npm.

```
npm ci --ignore-scripts --no-audit --no-fund
node build.mjs
```

The host supplies a user-selected paired SPP port and a user-approved RPK. See ../android_overlay/BandSerialActivity.kt for the BandPort contract. The overlay copies installer.html into Android assets. The device must be paired and support SPP. The UI only offers MeshUp RPK installation. It never requests firmware changes. Hardware testing is pending.

`src/pairing/pairing-helper.ts` fills the «Получить ключ и девайс айди» button: it reads the auth key and Device ID from a user-picked zip of the Mi Fitness folder (`src/pairing/mifitness-files.ts`, the YYCache `VirtualDevice_registerList/manifest.sqlite` and its NSKeyedArchiver bplist) or from Mi Fitness text logs. The page stays offline (`blockNetworkLoads`); the file is chosen through the native picker (`onShowFileChooser`) and parsed on the device. Run `node pairing.test.mjs` after changing it.

Run `node smoke.mjs path/to/band10.rpk` to check offline startup and disconnection handling.
