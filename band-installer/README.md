# Offline Smart Band installer

This separate HTML utility is adapted from [ptrinh/miband-hack](https://github.com/ptrinh/miband-hack/tree/431395268bf170df50952807087a76b58645d9d1), under AGPL-3.0-or-later. See LICENSE. The upstream protocol modules are unmodified. Android integration and offline UI added on 2026-12-19. No cloud login or account storage. Bundled third party notices are in the HTML.

Rebuild in this directory using Node.js 26 with npm.

```
npm ci --ignore-scripts --no-audit --no-fund
node build.mjs
```

The host supplies a user-selected paired SPP port and a user-approved RPK. See ../android_overlay/BandSerialActivity.kt for the BandPort contract. The overlay copies installer.html into Android assets. The device must be paired and support SPP. The UI only offers MeshUp RPK installation. It never requests firmware changes. Hardware testing is pending.

Run `node smoke.mjs path/to/band10.rpk` to check offline startup and disconnection handling.
