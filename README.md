<p align="center">
  <img src="Assets/AppIcon.png" width="128" alt="App icon">
</p>

<h1 align="center">WalkingPad for Mac</h1>

<p align="center">
  A native macOS menu bar app to control <b>Superun / PitPat</b> walking pads over Bluetooth.<br>
  No phone, no PitPat app – start, pause, stop and change speed right from your Mac.
</p>

<p align="center">
  <a href="https://github.com/el-drifto/superun-walkingpad-mac/releases/latest/download/WalkingPad.dmg"><b>⬇️ Download WalkingPad.dmg</b></a>
  &nbsp;·&nbsp;
  <a href="INSTALL.md">📖 Installation guide (English / Deutsch)</a>
</p>

<p align="center"><sub>Free · macOS 14+ · Apple Silicon & Intel · No GitHub account needed</sub></p>

---

## Features

- Lives in the menu bar and shows the current speed while you walk
- Start / pause / stop, speed slider, ± buttons and presets (2–6 km/h or 1–3.5 mph)
- Three slots for your own favorite speeds (keys **1 / 2 / 3**, right-click to save or clear)
- Live stats: time, distance, steps, calories
- Keyboard shortcuts in the popover: **Space** start/pause · **S** stop · **↑ / ↓** speed · **1 / 2 / 3** favorites
- Finds the treadmill automatically and reconnects on launch
- km/h or mph – automatic (mph for US/UK region settings) or chosen in the ⚙︎ menu
- Settings (⚙︎) menu: language, units, open at login, log window with all sent/received packets, disconnect, forget device
- About window with version, author and credits
- VoiceOver support: labelled controls, spoken values with units, and announcements for countdown, start, pause, stop and reached speed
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

1. Download **[WalkingPad.dmg](https://github.com/el-drifto/superun-walkingpad-mac/releases/latest/download/WalkingPad.dmg)** and drag the app into *Applications*.
2. On first launch macOS blocks the app once, because it is not from the App Store. Go to *System Settings → Privacy & Security* and click **Open Anyway**.
3. Allow Bluetooth, turn on the treadmill and **close the PitPat app on your phone**. Click the 🚶 icon in the menu bar.

Step-by-step guide with troubleshooting: **[INSTALL.md](INSTALL.md)** (English / Deutsch).

### Build from source

Requires the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/el-drifto/superun-walkingpad-mac.git
cd superun-walkingpad-mac
./build.sh            # -> build/WalkingPad.app (universal)
./release.sh 1.0.0    # -> build/WalkingPad.dmg
```

Builds are signed with the maintainer's own certificate when it is in the keychain (so macOS keeps the Bluetooth permission across updates); otherwise they are signed ad-hoc. Use `SIGN_IDENTITY="Your Identity" ./build.sh` to sign with your own.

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
Sources/Accessibility.swift    VoiceOver texts and announcements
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
