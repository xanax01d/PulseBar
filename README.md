# PulseBar

Native macOS Touch Bar & Menu Bar utility written in Swift + Objective-C (`TouchBarBridge`).

## Features
- **HUD / PWR / DSK / SRV / VPN / BT / MIX / NTF / APP / DL / SLP**: system telemetry, server ping/SSH launcher, audio mixer, Bluetooth battery & quick output switcher, app-specific shortcuts, caffeine & privacy dot.
- **MUS**: Spotify / Apple Music / Yandex Music controls with live synced lyrics, album artwork capsule and seek slider.
- **VIS & RTA Studio**: CoreAudio Process Tap system audio spectrum analyzer (`SPEC`, `LED`, `RTA`, `MTRX`, `WAVE`, `DUAL`, `FIRE`, `SONR`, `STAR`) with 28 ISO 1/3-octave bands, Blackman FFT window, Parseval zero-scalloping calibration, and EBU R128 / EBU R68 / DIN 45406 broadcast scales (`dBFS`, `LUFS`, `LKFS`, `dBu`, `dBV`) + customizable clip threshold.
- **OLED Screensaver**: 11 animated Touch Bar screensavers including `RTA Studio`.
- **GIT / PET / MEME / LAVA / STCK**: quick Git repo status & actions, tactile Bongo Pet with Taptic Engine purring (`CAT`, `FROG`, `DUCK`, `GHST`, `ALN`), 60-meme monitor with wasted translation, interactive wave lava, and kung-fu/soccer stickmen.

## Build
```bash
./scripts/build_app.sh
```
