<p align="center">
  <img src="Assets/AppIcon.png" width="128" alt="App icon">
</p>

<h1 align="center">WalkingPad for Mac</h1>

<p align="center">
  A native macOS menu bar app to control <b>Superun / PitPat</b> walking pads over Bluetooth.<br>
  No phone, no PitPat app – start, pause, stop and change speed right from your Mac.
</p>

---

## Features

- Lives in the menu bar and shows the current speed while you walk
- Start / pause / stop, speed slider, ± buttons and presets (2–6 km/h or 1–3.5 mph)
- Live stats: time, distance, steps, calories
- Keyboard shortcuts in the popover: **Space** start/pause · **S** stop · **↑ / ↓** speed
- Finds the treadmill automatically and reconnects on launch
- km/h or mph – automatic (mph for US/UK region settings) or chosen in the ⚙︎ menu
- Settings (⚙︎) menu: language, units, log window with all sent/received packets, disconnect, forget device
- About window with version, author and credits
- German and English UI – follows your macOS language (German for de-DE/AT/CH, English everywhere else), switchable in the ⚙︎ menu

## Supported treadmills

| Model | Advertised name | Protocol | Status |
|---|---|---|---|
| Superun BA10-B | `PitPat-T01` | PitPat `FBA0` | ✅ Tested (1.5–6 km/h) |
| Superun BA06-B1 | `PitPat-T01` | PitPat `FBA0` | Should work (same protocol) |
| Other PitPat treadmills | `PITPAT-T01` | PitPat `FFFF` | Implemented, untested |
| Treadmills with Bluetooth FTMS | various | FTMS `0x1826` | Implemented, untested |

If your treadmill works (or doesn't), please open an issue and attach the log (menu → *Log* → *Copy*).

## Install

Requirements: macOS 14 or later, Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/el-drifto/superun-walkingpad-mac.git
cd superun-walkingpad-mac
./build.sh
open build/WalkingPad.app
```

1. Allow Bluetooth access when macOS asks.
2. Turn on the treadmill and **close the PitPat app on your phone** – the treadmill only accepts one Bluetooth connection at a time.
3. The app connects automatically. Click the 🚶 icon in the menu bar.

To keep it: move `build/WalkingPad.app` to `/Applications` and add it under *System Settings → General → Login Items*.

## Protocol (PitPat `FBA0`)

Service `FBA0`, write characteristic `FBA1`, notify characteristic `FBA2`.

**Command** (23 bytes):

```
6A 17 00 00 00 00 SS SS MM 00 50 00 CC UU UU UU UU UU UU UU UU XX 43
```

- `SS SS` – speed, uint16 big-endian, km/h × 1000
- `MM` – `05` when speed ≠ 0, else `01`
- `CC` – command: `04` start / set speed, `02` pause, `00` stop
- `UU…` – 8-byte user ID
- `XX` – XOR of bytes 1–20

**Status** (53 bytes, `66 35 …`, about once per second). Offsets:

| Offset | Field |
|---|---|
| 3 | current speed, uint16 BE (km/h × 1000) |
| 5 | target speed, uint16 BE |
| 7 | distance, uint32 BE (m) |
| 14 | steps, uint32 BE |
| 18 | calories, uint16 BE |
| 20 | duration, uint32 BE (ms) |
| 26 | flags: bit 7 = mph, bits 3–4 = state (`08` running, `10` paused, `18` countdown, `00` stopped) |
| 27 | max speed, uint16 BE |

## Project layout

```
Sources/App.swift              SwiftUI menu bar UI
Sources/TreadmillManager.swift CoreBluetooth connection, state, logging
Sources/Protocols.swift        PitPat FBA0 / FFFF and FTMS packet encoding & parsing
Sources/L10n.swift             German / English texts and system language detection
Sources/Units.swift            km/h ↔ mph display conversion
Resources/*.lproj              Localized Bluetooth permission prompt
Assets/make_icon.swift         Generates the app icon
build.sh                       Builds the .app bundle without Xcode
```

Logs are written to `~/Library/Logs/WalkingPadController.log`.

## Author

**Benjamin Szturmaj** – [benjamin@szturmaj.de](mailto:benjamin@szturmaj.de) · [www.szturmaj.de](https://www.szturmaj.de)

## Credits

The protocol is based on the reverse-engineering work of
[peteh/pacekeeper](https://github.com/peteh/pacekeeper) (Superun BA06-B1, ESP32 → Home Assistant) and
[hdxsfbr/walkingpad](https://github.com/hdxsfbr/walkingpad) (PitPat-T01, Python/Android).

## Disclaimer

Unofficial project, not affiliated with Superun, PitPat or KingSmith. A treadmill is a moving machine – use at your own risk and keep the physical stop button within reach.

## License

Copyright © 2026 Benjamin Szturmaj. Licensed under [GPL-3.0](LICENSE).
