# PulseBar Architecture

[← Back to README](../README.en.md) · [User Guide](USER_GUIDE.en.md) · [Modules Reference](MODULES.en.md) · [Audio & RTA Studio](RTA_AND_AUDIO.en.md)

**Language:** <a href="ARCHITECTURE.md">🇷🇺 Русский</a> | <b>🇬🇧 English</b>

PulseBar separates an **Objective-C system/private-API bridge (`TouchBarBridge`)** from the **Swift/SwiftUI/AppKit application layer (`PulseBar`)** that renders the 18 Touch Bar modules, DSP audio spectrum, and system telemetry.

---

## 1. Project Structure

```text
Sources/
├── TouchBarBridge/                  # Objective-C bridge to macOS system & private APIs
│   ├── TouchBarBridge.m             # DFRFoundation: system modal Touch Bar + Control Strip tray
│   ├── SystemAudioTapBridge.m       # CoreAudio Process Tap (system audio capture)
│   ├── MediaRemoteBridge.m          # MediaRemote integration for active media players
│   ├── HardwareSensors.m            # IOKit / SMC thermal, power, and fan RPM sensors
│   ├── HapticActuatorBridge.m       # Taptic Engine trackpad haptic feedback
│   └── include/                     # Headers exposed via Swift bridging header
└── PulseBar/                        # Main Swift + SwiftUI + AppKit application
    ├── main.swift
    ├── AppDelegate.swift            # Menu Bar (NSStatusItem) & SettingsWindowView
    ├── TouchBar/
    │   ├── PulseTouchBarController.swift  # Modal Touch Bar lifecycle, esc key, screensaver
    │   └── Views/                   # 18 module views + TouchBarTouchOverlay + NotificationDrawerPanel
    └── Services/                    # Telemetry, DSP, context engine, and settings services
```

---

## 2. Touch Bar Integration (`TouchBarBridge` + `PulseTouchBarController`)

### System Modal Touch Bar & `esc` Pinning
- Runs as an `.accessory` app (Menu Bar + Touch Bar only, no Dock icon).
- `PulseTouchBarController` registers a Control Strip tray button via `PulseTouchBarBridge.addSystemTrayItem(_:identifier:)` and presents a full-width system modal `NSTouchBar` (`modalTouchBar`).
- The `esc` key is bound via `modalTouchBar.escapeKeyReplacementItemIdentifier = escItemIdentifier` with `.required` horizontal `ContentHuggingPriority` and `ContentCompressionResistancePriority`, and is explicitly re-asserted before every `presentModal()` call so macOS DFR never drops it across window switches.

### Touch Handling (`PulseTouchHostingView` + `TouchBarTouchOverlay`)
- On real MacBook Pro hardware, finger touches arrive as `NSTouch` (`touchesBegan` / `touchesMoved`), not mouse `DragGesture` events.
- The root `PulseTouchHostingView` intercepts global gestures and screensaver wakeups (`onAnyTouch`).
- Interactive `Canvas` modules (`NeonLavaView`, `StickmanFightView`, `CyberPetModuleView`) embed `TouchBarTouchOverlay` (`NSViewRepresentable` with `allowedTouchTypes = [.direct]`), capturing both hardware `NSTouch` events and `mouseDown`/`mouseDragged` inside Touch Bar Simulator.

---

## 3. Context Engine (`ContextEngine`)

`ContextEngine` monitors the frontmost app (`NSWorkspace`) and `cpuTemp`:
- **Auto-morphing (`autoMorphEnabled == true`):**
  - Music players (`Spotify`, `Apple Music`, `Yandex Music`) → `MUS`
  - Call / conferencing apps (`Discord`, `Zoom`, `FaceTime`, `Teams`, `Meet`) → `MIX`
  - Heavy games/renderers (`Steam`, `Blender`, `OBS`, `DaVinci`, `Xcode`, etc.) or high CPU temperature (`cpuTemp >= 92°C`) → `PWR`
  - Browsers, terminals, IDEs, Finder, Telegram, Slack → `APP`
- Selecting a mode manually sets `manualOverride = true` until the next frontmost app change.

---

## 4. Audio & RTA Studio (`AudioSpectrumService` + `RTAMeterStandards`)

- **Audio capture:** `PulseSystemAudioTap` (`SystemAudioTapBridge.m`) creates a **CoreAudio Process Tap** without third-party virtual audio drivers.
- **Spectral analysis (`Accelerate` / `vDSP`):** `2048`-sample Blackman FFT mapped to **28 ISO 1/3-octave bands** (`25 Hz – 16 kHz`) with Parseval energy normalization (zero scalloping loss).
- **Standards (`RTAMeterStandards.swift`):** `dBFS`, `LUFS`, `LKFS`, `dBu`, `dBV` across `EBU R128`, `EBU R68`, and `DIN 45406` scales.

---

## 5. Screensavers & Resource Efficiency

- After 30 seconds of idle time (or a double-tap on the clock), `PulseTouchBarController` activates `isIdleSaverActive = true` and renders one of 11 OLED screensavers.
- **CoreAudio Process Tap runs only** when an audio-reactive mode (`VIS`, `PET`, `LAVA`, or an active screensaver) is displayed; otherwise it stops (`audioSpectrum.stop()`).
- Global keyboard monitoring (`cyberPetService.startMonitoring()`) runs only in `PET` and `MEME` modes.
