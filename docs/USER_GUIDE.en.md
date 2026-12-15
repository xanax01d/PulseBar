# PulseBar User Guide

[← Back to README](../README.en.md) · [Modules Reference](MODULES.en.md) · [Audio & RTA Studio](RTA_AND_AUDIO.en.md) · [Architecture](ARCHITECTURE.en.md)

**Language:** <a href="USER_GUIDE.md">🇷🇺 Русский</a> | <b>🇬🇧 English</b>

---

## 1. Installation & Build

### Quick Build
```bash
git clone https://github.com/xanax01d/PulseBar.git
cd PulseBar
./scripts/build_app.sh
cp -R build/PulseBar.app /Applications/
open -a /Applications/PulseBar.app
```

### Code Signing (Persist macOS Permissions Across Rebuilds)
macOS binds granted TCC permissions (**System Audio Recording** and **Accessibility**) to the app's code signature. Rebuilding with ad-hoc signing (`codesign -s -`) changes the CDHash every time and forces macOS to ask for permissions again.

To prevent this, create a local Code Signing certificate named **`PulseBar Local Dev`**:
1. Open **Keychain Access** → menu **Keychain Access** → **Certificate Assistant** → **Create a Certificate...**
2. Name: `PulseBar Local Dev`
3. Identity Type: **Self-Signed Root**
4. Certificate Type: **Code Signing**

`./scripts/build_app.sh` automatically detects `PulseBar Local Dev` and signs the `.app` with it.

### Required Permissions
- **System Settings → Privacy & Security → Screen & System Audio Recording** — required for `VIS` / `RTA Studio` and audio-reactive `PET` / `LAVA`.
- **System Settings → Privacy & Security → Accessibility** — required for global typing reactions (`PET`) and `APP` shortcuts.

---

## 2. Touch Bar Controls & Gestures

### Navigation
- **Tap the colored mode pill on the left** (e.g. `HUD >`, `VIS >`, `APP >`) — opens/closes the 18-module drawer and the `AUTO` auto-morph toggle.
- **Tap the sub-mode button next to the pill** — cycles sub-modes:
  - `VIS`: `SPEC` → `LED` → `RTA` → `MTRX` → `WAVE` → `DUAL` → `FIRE` → `SONR` → `STAR`
  - `PET`: `CAT` → `FROG` → `DUCK` → `GHST` → `ALN`
  - `STCK`: `DUEL` → `BRWL` → `BALL`
  - `MEME`: `АВТО` → `1/60 .. 60/60`
  - `LAVA`: cycles color palettes (`MAGMA`, etc.)
- **Double-tap the clock** on the right — immediately starts the OLED screensaver. Any touch exits it.

### Interactive Zones
- **`LAVA`:** tap or swipe across the wave to trigger splashes, droplets, and Taptic feedback.
- **`STCK`:** tap anywhere on the arena to launch a shockwave that scatters nearby stickmen.
- **`PET`:** tap or pet along the track to summon the pet under your finger with Taptic purring; while typing, the pet stays at its current `walkX` position instead of snapping to center.

---

## 3. Settings (`Menu Bar → Settings…`)

1. **General:** font preset (`JetBrains Mono`, `DIN Alternate`, `SF Mono`, `SF Rounded`), color theme (`Neon`, `Matrix Green`, `Amber Terminal`, `Monochrome OLED`), default screensaver, and haptic feedback mode.
   ![General](screenshots/SETTINGS_0.png)
2. **Audio / RTA:** measurement unit, broadcast scale, and clip threshold line (see [Audio & RTA Studio](RTA_AND_AUDIO.en.md)).
   ![Audio & RTA](screenshots/SETTINGS_1.png)
3. **Weather:** forecast city and two currency exchange pairs shown next to the clock.
   ![Weather](screenshots/SETTINGS_2.png)
4. **Modules:** show/hide individual modules in the Touch Bar drawer.
   ![Modules](screenshots/SETTINGS_3.png)
5. **Servers:** server list (name, host/IP, port, SSH user) for `SRV` latency checks and quick SSH launch.
   ![Servers](screenshots/SETTINGS_4.png)

---

## 4. Troubleshooting

- **Yellow `🔊 Доступ` button appears in `VIS`:**
  Check *System Settings → Privacy & Security → Screen & System Audio Recording* for `PulseBar`. If you rebuilt without `PulseBar Local Dev`, toggle the switch off/on and relaunch `PulseBar`.
- **Pet (`PET`) ignores keyboard typing:**
  Enable `PulseBar` in *System Settings → Privacy & Security → Accessibility*.
- **Touch Bar goes dark:**
  macOS turns off the Touch Bar after ~60s of inactivity — tap the bar or press any key.
- **`esc` key disappears after an update:**
  Quit and relaunch `PulseBar` so macOS DFR re-registers the system modal Touch Bar.
