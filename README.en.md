<div align="center">

<img src="docs/assets/hero-banner.png" alt="PulseBar Banner" width="100%" />

<h1>PulseBar</h1>

<p>
  <strong>Native macOS Touch Bar & Menu Bar utility</strong> written in Swift, SwiftUI, and Objective-C (<code>TouchBarBridge</code>).
</p>

<p>
  <a href="README.md">🇷🇺 Русский</a> &nbsp;|&nbsp; <b>🇬🇧 English</b>
</p>

<p>
  <img src="https://img.shields.io/badge/macOS-13.0%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 13.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" />
  <img src="https://img.shields.io/badge/CoreAudio-Process%20Tap-00D8FF?style=flat-square" alt="CoreAudio Process Tap" />
  <img src="https://img.shields.io/badge/Touch%20Bar-18%20Modules-A855F7?style=flat-square" alt="18 Modules" />
</p>

</div>

Turns the MacBook Pro Touch Bar into a modular telemetry deck, broadcast-grade RTA spectrum analyzer, music & mixer controller, Git/SSH launcher, and interactive OLED playground — with zero Electron overhead and real-time CoreAudio Process Tap audio capture.

---

## All Modes Overview

![PulseBar All Modes Overview](docs/screenshots/ALL_MODES.png)

---

## Modules

### System & Telemetry

#### `HUD` — Live System Telemetry
Real-time CPU sparkline, RAM usage (`used / total`), and network throughput (`↓ RX / ↑ TX`).
![HUD](docs/screenshots/HUD.png)

#### `PWR` — Power & Thermals (`PWR+`)
Battery percentage, real-time cable/battery telemetry (`V / A / W` and USB-C/MagSafe adapter wattage), CPU/SoC temperature, and fan RPM readout.
![PWR](docs/screenshots/PWR.png)

#### `DSK` — Wi-Fi & Storage
Live Wi-Fi RSSI (`dBm`) + link rate, SSD free space indicator, and quick Trash status/empty action.
![DSK](docs/screenshots/DSK.png)

#### `SLP` — Caffeine, Privacy & Screen-Share Mode
Keep-awake timer presets (`15m`, `30m`, `60m`, `90m`), live mic/camera privacy dot, and **Privacy / Screen-Share (`MASK`)** mode hiding `VPN` IPs, `GIT` repo names, and personal `NTF` alerts.
![SLP](docs/screenshots/SLP.png)

---

### Audio, Music & Broadcast RTA

#### `VIS` — Spectrum & RTA Studio
System-wide audio analyzer via **CoreAudio Process Tap** (no virtual audio driver required):
- **Visualizers:** `SPEC`, `LED`, `RTA`, `MTRX`, `WAVE`, `DUAL`, `FIRE`, `SONR`, `STAR`, `FERRO` (ferrofluid), `LASER`, `HORZN` (synthwave horizon), `VU` (vintage analog needle meters), `SCOPE` (CRT Lissajous phase vectorscope) + optional `CRT / Glitch` overlay (outside RTA)
- **RTA Studio:** 28 ISO 1/3-octave bands (`25 Hz – 16 kHz`), Blackman FFT window, Parseval zero-scalloping calibration, and zero-latency bypass in RTA mode
- **Broadcast standards & units:** `dBFS`, `LUFS`, `LKFS`, `dBu`, `dBV` with EBU R128 / EBU R68 / DIN 45406 scales and customizable clip threshold line

![Visualizer Presets](docs/screenshots/VIS_ALL.png)

<details>
<summary>Show all 9 visualizer presets individually</summary>

| Preset | Screenshot |
| :---: | :--- |
| `SPEC` | ![SPEC](docs/screenshots/VIS_SPEC.png) |
| `LED` | ![LED](docs/screenshots/VIS_LED.png) |
| `RTA` | ![RTA](docs/screenshots/VIS_RTA.png) |
| `MTRX` | ![MTRX](docs/screenshots/VIS_MTRX.png) |
| `WAVE` | ![WAVE](docs/screenshots/VIS_WAVE.png) |
| `DUAL` | ![DUAL](docs/screenshots/VIS_DUAL.png) |
| `FIRE` | ![FIRE](docs/screenshots/VIS_FIRE.png) |
| `SONR` | ![SONR](docs/screenshots/VIS_SONR.png) |
| `STAR` | ![STAR](docs/screenshots/VIS_STAR.png) |

</details>

#### `MUS` — Media & Live Lyrics
Controls for Spotify (including native Like), Apple Music, and Yandex Music (desktop + browser tabs) with album artwork capsule, track progress slider, live synced lyrics, and an expandable **Artwork + Synced Lyrics Popup** (`LYR`).
![MUS](docs/screenshots/MUS.png)

#### `MIX` — Per-App Audio Mixer
Independent volume sliders and mute toggles for System output, Microphone, Spotify/Music, VLC, and active browser `<audio>`/`<video>` tabs (Chrome, Safari, Arc, Brave, Yandex) with live **VU activity dots**, **per-device volume profiles + Safe Volume Guard**, and **Voice Ducking / Auto-Pause** on calls.
![MIX](docs/screenshots/MIX.png)

#### `BT` — Bluetooth & Output Switcher
Separate `L · R · Case` battery levels (with <15% low-battery alerts) and one-tap connect/audio output switching.
![BT](docs/screenshots/BT.png)

---

### Productivity & Dev Tools

#### `APP` — Context-Aware App Actions
Automatically morphs based on the frontmost application (browsers, terminals, IDEs, Finder, etc.) with one-tap shortcuts.
![APP](docs/screenshots/APP.png)

#### `GIT` — Full Git Controller & `Main Guard`
Shows repository, branch, live diff (`+N/-M`), stale-commit reminder, horizontal commit timeline scrubber (`LOG`) with diff popup, Quick `Commit` / `Amend`, branch & stash manager, conflict alert, and **`Main Guard`** (double-tap confirmation before pushing to `main`/`master`).
![GIT](docs/screenshots/GIT.png)

#### `DOCK` — Docker Container Strip
Live `docker ps` container strip with status indicators, one-tap `Restart` / `Start` / `Stop`, and log viewer popup.

#### `MIDI` — CoreMIDI Ribbon Controller
Virtual `PulseBar Ribbon` CoreMIDI source for Logic, Ableton, FL Studio, and OBS with `CC74`, `ModWheel`, `Pitch Bend`, and pentatonic note ribbon modes.

#### `SRV` — Server Ping, SSH & `Prod Guard`
Live latency monitoring (`ms`), one-tap SSH launch, and a persistent red **`PROD`** badge whenever `kubectl` / `docker` / SSH targets a production environment.
![SRV](docs/screenshots/SRV.png)

#### `VPN` — VPN Status & Quick Check
Displays current VPN connection state and refreshes external tunnel status on tap.
![VPN](docs/screenshots/VPN.png)

#### `NTF` — Notification Feed & Drawer
Live unread notification counter with an expandable Touch Bar notification drawer.
![NTF](docs/screenshots/NTF.png)

#### `DL` — Clipboard Video & File Downloader
Detects copied URLs and lets you grab media/files straight from the Touch Bar.
![DL](docs/screenshots/DL.png)

---

### Playground & OLED Screensavers

#### `PET` — Tactile Bongo Pet (5 Skins)
Reacts to keyboard typing with Taptic Engine feedback and 5 selectable skins: `CAT`, `FROG`, `DUCK`, `GHST`, `ALN`.

![All Pet Skins](docs/screenshots/PET_ALL.png)

<details>
<summary>Show all 5 pet skins individually</summary>

| Skin | Screenshot |
| :---: | :--- |
| `CAT` | ![CAT](docs/screenshots/PET_CAT.png) |
| `FROG` | ![FROG](docs/screenshots/PET_FROG.png) |
| `DUCK` | ![DUCK](docs/screenshots/PET_DUCK.png) |
| `GHST` | ![GHST](docs/screenshots/PET_GHST.png) |
| `ALN` | ![ALN](docs/screenshots/PET_ALN.png) |

</details>

#### `MEME` — 60-Meme Monitor (8 Animated Effects)
Rotating 60-meme strip with "wasted" localization, live telemetry badges, and 8 background canvas effects (`flames`, `matrix`, `rain`, `wave`, `stonks`, `panic`, `stars`, `rays`):

![Meme Effects](docs/screenshots/MEME_ALL.png)

<details>
<summary>Show all 8 meme effects individually</summary>

| Effect | Screenshot |
| :---: | :--- |
| `1 — flames` | ![MEME 1](docs/screenshots/MEME_1.png) |
| `2 — matrix` | ![MEME 2](docs/screenshots/MEME_2.png) |
| `3 — rain` | ![MEME 3](docs/screenshots/MEME_3.png) |
| `4 — wave` | ![MEME 4](docs/screenshots/MEME_4.png) |
| `5 — stonks` | ![MEME 5](docs/screenshots/MEME_5.png) |
| `6 — panic` | ![MEME 6](docs/screenshots/MEME_6.png) |
| `7 — stars` | ![MEME 7](docs/screenshots/MEME_7.png) |
| `8 — rays` | ![MEME 8](docs/screenshots/MEME_8.png) |

</details>

#### `LAVA` — Interactive Wave Lava
Touch-reactive fluid wave shader strip (`MAGMA` and other colorways).
![LAVA](docs/screenshots/LAVA.png)

#### `STCK` — Stickman Arena (3 Modes)
Interactive Touch Bar arena with tap shockwaves and 3 switchable modes:

- **DUEL** — 1v1 martial arts with jabs, uppercuts, roundhouse kicks, blocks, and hit sparks:
![STCK DUEL](docs/screenshots/STCK_DUEL.png)

- **BRWL** — Multi-fighter team brawl:
![STCK BRWL](docs/screenshots/STCK_BRWL.png)

- **BALL** — Stickman soccer with headers, lob arcs, and cannon shots:
![STCK BALL](docs/screenshots/STCK_BALL.png)

#### `SAND` — Neon Physics Sandbox
Real-time 2D cellular automata (`SAND`, `WATER`, `FIRE`, `WALL`) with touch spawning and keyboard subwoofer bounce.

#### OLED Screensavers (27 Effects) + Key Spark
- **27 Screensavers** (idle or double-tap the clock): `Plasma Wave`, `Neon Spectrum`, `Cyber Rain`, `KITT Scanner`, `Pulse ECG`, `Aurora Borealis`, `DNA Helix`, `Cyber Fire`, `Sonar Sweep`, `Pixel Matrix`, `RTA Studio`, `Always-On Clock`, `Matrix Code`, `Auto-Shuffle` (60s cycle), `Warp Drive`, `DVD Bounce`, `Fireflies` (touch-scatter), `Neon Rain`, `Radar Sweep`, `Night Breath`, plus **7 classic fractals** (`Dragon Curve`, `Mandelbrot`, `Julia Set`, `Barnsley Fern`, `Sierpinski`, `Koch`, `Hilbert`).
- **Key Spark**: neon sparks directly above each pressed key.
- **Weather & Rates:** tap weather to expand a **12-hour hourly forecast**; currency rates auto-refresh daily.
- **Persistent Alerts:** `SRV!` / `VPN!` status-bar beacon, auto-captured `DL` clipboard pill with bottom progress bar, and thermal/CPU-reactive `LAVA`/`STCK`/`MEME`.

![Screensaver Effects](docs/screenshots/SAVER_ALL.png)

<details>
<summary>Show all 11 screensavers individually</summary>

| Effect | Screenshot |
| :--- | :--- |
| `Plasma Wave` | ![Plasma Wave](docs/screenshots/SAVER_1.png) |
| `Neon Spectrum` | ![Neon Spectrum](docs/screenshots/SAVER_2.png) |
| `Cyber Rain` | ![Cyber Rain](docs/screenshots/SAVER_3.png) |
| `KITT Scanner` | ![KITT Scanner](docs/screenshots/SAVER_4.png) |
| `Pulse ECG` | ![Pulse ECG](docs/screenshots/SAVER_5.png) |
| `Aurora Borealis` | ![Aurora Borealis](docs/screenshots/SAVER_6.png) |
| `DNA Helix` | ![DNA Helix](docs/screenshots/SAVER_7.png) |
| `Cyber Fire` | ![Cyber Fire](docs/screenshots/SAVER_8.png) |
| `Sonar Sweep` | ![Sonar Sweep](docs/screenshots/SAVER_9.png) |
| `Pixel Matrix` | ![Pixel Matrix](docs/screenshots/SAVER_10.png) |
| `RTA Studio` | ![RTA Studio](docs/screenshots/SAVER_11.png) |

</details>

---

## Settings

| General | Audio / RTA | Weather & Rates |
| :---: | :---: | :---: |
| ![General](docs/screenshots/SETTINGS_0.png) | ![RTA](docs/screenshots/SETTINGS_1.png) | ![Weather](docs/screenshots/SETTINGS_2.png) |

| Modules | Servers |
| :---: | :---: |
| ![Modules](docs/screenshots/SETTINGS_3.png) | ![Servers](docs/screenshots/SETTINGS_4.png) |

---

## Build & Run

One-command install (auto-creates `PulseBar Local Dev` signing cert, builds, installs to `/Applications`, and launches):

```bash
git clone https://github.com/xanax01d/PulseBar.git
cd PulseBar
./scripts/install.sh
```

Or build manually:

```bash
./scripts/build_app.sh
cp -R build/PulseBar.app /Applications/
open -a /Applications/PulseBar.app
```

### Code Signing (required to persist macOS permissions)
`./scripts/build_app.sh` signs the `.app` automatically:
- if a local Code Signing certificate named `PulseBar Local Dev` exists in **Keychain Access**, it is used so granted permissions (Audio Capture, Accessibility) **persist across rebuilds**;
- otherwise it falls back to ad-hoc signing (`codesign --sign -`), which may cause macOS to reset TCC permissions on every rebuild (you can also replace it with your own Apple Development certificate).

### Requirements
- **macOS 13.0+** (MacBook Pro with Touch Bar, or Touch Bar Simulator)
- **Permissions:**
  - *Audio Capture / Screen Recording* — for `VIS` / `RTA Studio` CoreAudio Process Tap
  - *Accessibility* — for global typing reactions (`PET`) and `APP` shortcuts

## Tech Stack
- **UI & Bridge:** `Swift`, `SwiftUI`, `AppKit`, Objective-C (`TouchBarBridge` for private `DFRFoundation` Control Strip integration)
- **DSP & Audio:** `CoreAudio` (Process Tap), `AudioToolbox`, `Accelerate` (`vDSP` DFT / FFT)
- **System:** `IOKit`, `CoreWLAN`, `Network`

## Documentation
- **[User Guide](docs/USER_GUIDE.en.md)** — installation, `PulseBar Local Dev` code signing setup, Touch Bar gestures, settings, and troubleshooting.
- **[All 18 Modules & 11 Screensavers Reference](docs/MODULES.en.md)** — detailed breakdown of every module, physics formulas, triggers, and screenshots.
- **[Audio, DSP & RTA Studio](docs/RTA_AND_AUDIO.en.md)** — CoreAudio Process Tap, 2048-point Blackman FFT, Parseval calibration, EBU R128 / EBU R68 / DIN 45406 standards, and full math breakdown.
- **[Architecture](docs/ARCHITECTURE.en.md)** — `TouchBarBridge` + Swift layout, `esc` pinning, `ContextEngine`, and `TouchBarTouchOverlay`.

## License
Distributed under the [PulseBar Non-Commercial License](LICENSE) — personal, educational, and non-commercial use only. **Commercial use, resale, or inclusion in commercial products without prior written permission from the author is prohibited.**
