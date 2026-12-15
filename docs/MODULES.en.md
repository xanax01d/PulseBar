# All 18 Modules & 11 Screensavers Reference

[← Back to README](../README.en.md) · [User Guide](USER_GUIDE.en.md) · [Audio & RTA Studio](RTA_AND_AUDIO.en.md) · [Architecture](ARCHITECTURE.en.md)

**Language:** <a href="MODULES.md">🇷🇺 Русский</a> | <b>🇬🇧 English</b>

![All Modes](screenshots/ALL_MODES.png)

---

## System & Telemetry

### 1. `HUD` — Live System Telemetry
![HUD](screenshots/HUD.png)
- Displays live CPU sparkline + percentage, RAM usage (`used/total`), and network throughput (`↓ RX / ↑ TX`) via `SystemHUDService`.

### 2. `PWR` — Power, Thermals & Fans
![PWR](screenshots/PWR.png)
- Shows battery percentage, live AC/battery wattage (`W`), CPU/SoC temperature (`°C`), and fan `RPM` via `HardwareSensors.m` (IOKit + Apple SMC).
- **Auto-trigger:** when `AUTO` is enabled and `cpuTemp >= 92°C`, `ContextEngine` switches to `PWR` (releasing below `82°C`).

### 3. `DSK` — Wi-Fi & Storage
![DSK](screenshots/DSK.png)
- Shows Wi-Fi RSSI (`dBm`) + link rate, SSD free space, and Trash status/empty action via `StorageWiFiService`.

### 4. `SLP` — Caffeine & Privacy Indicator
![SLP](screenshots/SLP.png)
- Displays live mic/camera privacy status and keep-awake timer presets (`15м`, `30м`, `60м`, `90м`) via `SleepAndPrivacyService`.

---

## Audio & Music

### 5. `VIS` — Spectrum & RTA Studio
![VIS](screenshots/VIS_ALL.png)
- 9 visualizer presets (`SPEC`, `LED`, `RTA`, `MTRX`, `WAVE`, `DUAL`, `FIRE`, `SONR`, `STAR`). See [Audio & RTA Studio](RTA_AND_AUDIO.en.md) for the full math & DSP breakdown.

### 6. `MUS` — Media Player & Synced Lyrics
![MUS](screenshots/MUS.png)
- Controls Spotify, Apple Music, and Yandex Music with album artwork capsule, live synced lyrics (`LyricsService`), interactive seek slider, and playback buttons.

### 7. `MIX` — Per-App Audio Mixer
![MIX](screenshots/MIX.png)
- Independent volume sliders and mute toggles for System (`SYS`), Microphone (`MIC`), and active audio apps via `AudioMixerService`.

### 8. `BT` — Bluetooth & Audio Output Switcher
![BT](screenshots/BT.png)
- Shows connected Bluetooth device battery levels and switches active audio output in one tap (`BluetoothService`).

---

## Productivity & Dev Tools

### 9. `APP` — Context-Aware App Shortcuts
![APP](screenshots/APP.png)
- `AppActionsService` tracks the frontmost app (`NSWorkspace`), shows its name (up to 16 chars, e.g. `ANTIGRAVITY`, `FIREFOX`), and renders app-specific quick actions.

### 10. `GIT` — Git Repository Strip
![GIT](screenshots/GIT.png)
- Displays active repo name, branch, dirty count (`~N` or `CLEAN`), and quick `Pull`, `Fetch`, and `Stash` actions (`GitModuleService`).

### 11. `SRV` — Server Ping & SSH Launcher
![SRV](screenshots/SRV.png)
- Live latency pills (`ms`) for configured servers with refresh and one-tap SSH launch (`ServerMonitorService`).

### 12. `VPN` — VPN Tunnel Status
![VPN](screenshots/VPN.png)
- Displays active VPN interface status, location, external IP, and quick refresh (`VPNRadarService`).

### 13. `NTF` — Notification Feed & Drawer
![NTF](screenshots/NTF.png)
- Unread notification badges per app with an expandable Touch Bar drawer (`NotificationDrawerPanel`).

### 14. `DL` — Clipboard Media/File Downloader
![DL](screenshots/DL.png)
- Detects copied URLs and downloads media/files straight from the Touch Bar (`VideoDownloaderService`).

---

## Playground

### 15. `PET` — Tactile Bongo Pet
![PET_ALL](screenshots/PET_ALL.png)
- **5 skins:** `CAT`, `FROG`, `DUCK`, `GHST`, `ALN`.
- Reacts to global typing and audio bass, stays at its current `walkX` position when typing starts, and responds to direct `NSTouch` petting with Taptic Engine purring.

### 16. `MEME` — 60-Meme Monitor
![MEME_ALL](screenshots/MEME_ALL.png)
- Auto or manual (`1/60 .. 60/60`) cycling through 60 memes with live system badges and 8 canvas effects (`flames`, `matrix`, `rain`, `wave`, `stonks`, `panic`, `stars`, `rays`).

### 17. `LAVA` — Interactive Neon Lava
![LAVA](screenshots/LAVA.png)
- **Physics (64 nodes):** 1D damped wave spring simulation ($`k = 140.0`$, damping $`c = 3.8`$, spread `0.28`, height clamped to $`[-11, +11]`$):

```math
a_i = -140.0 h_i - 3.8 v_i, \qquad v_i \leftarrow v_i + a_i \Delta t, \qquad h_i \leftarrow h_i + v_i \Delta t
```

  Bass kicks (`bass > 0.25`) inject $`24.0 \cdot \mathrm{bass} \cdot \Delta t`$ into a node; `TouchBarTouchOverlay` taps/swipes inject $`-95.0`$ / $`-85.0`$ into node $`i`$ and neighbors $`i \pm 1`$ (`0.65` weight), spawning `LavaDrop` particles and `playPurr()`.

### 18. `STCK` — Stickman Arena (3 Modes)
- **Modes:** `DUEL` (![DUEL](screenshots/STCK_DUEL.png)), `BRWL` (![BRWL](screenshots/STCK_BRWL.png)), `BALL` (![BALL](screenshots/STCK_BALL.png)).
- **Shockwave physics:** fighter gravity $`g = 480`$ pt/s², ball gravity $`g_{\mathrm{ball}} = 290`$ pt/s². Tapping anywhere (`TouchBarTouchOverlay`) triggers a `Shockwave` up to $`140`$ pt radius:

```math
P(d) = \left(1 - \frac{d}{140}\right)\cdot 240, \qquad v_x = \mathrm{dir}\cdot \max(90, P(d)), \qquad v_y = 135
```

---

## OLED Screensavers (11 Effects)

![All Screensavers](screenshots/SAVER_ALL.png)

1. `Plasma Wave` · 2. `Neon Spectrum` · 3. `Cyber Rain` · 4. `KITT Scanner` · 5. `Pulse ECG` · 6. `Aurora Borealis` · 7. `DNA Helix` · 8. `Cyber Fire` · 9. `Sonar Sweep` · 10. `Pixel Matrix` · 11. `RTA Studio`
