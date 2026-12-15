# Архитектура PulseBar

[← Назад к README](../README.md) · [Руководство пользователя](USER_GUIDE.md)

**Язык:** <b>🇷🇺 Русский</b> | <a href="ARCHITECTURE.en.md">🇬🇧 English</a>

PulseBar построен на разделении **Objective-C моста (`TouchBarBridge`)** к системным/приватным API macOS и **SwiftUI/AppKit слоя (`PulseBar`)**, который управляет модулями Touch Bar, обработкой звука и телеметрией.

---

## 1. Структура проекта

```text
Sources/
├── TouchBarBridge/                  # Objective-C мост к системным и приватным API
│   ├── TouchBarBridge.m             # DFRFoundation: system modal Touch Bar + Control Strip tray
│   ├── SystemAudioTapBridge.m       # CoreAudio Process Tap (захват системного звука)
│   ├── MediaRemoteBridge.m          # Интеграция с MediaRemote / плеерами
│   ├── HardwareSensors.m            # IOKit / SMC датчики температуры, питания и кулеров
│   ├── HapticActuatorBridge.m       # Taptic Engine (тактильный отклик трекпада)
│   └── include/                     # Заголовки, импортируемые через bridging header
└── PulseBar/                        # Основное приложение (Swift + SwiftUI + AppKit)
    ├── main.swift
    ├── AppDelegate.swift            # Menu Bar (NSStatusItem), окно настроек SettingsWindowView
    ├── TouchBar/
    │   ├── PulseTouchBarController.swift  # Жизненный цикл modal Touch Bar, esc, скринсейвер
    │   └── Views/                   # 18 модулей + TouchBarTouchOverlay + NotificationDrawerPanel
    └── Services/                    # Фоновые сервисы телеметрии, DSP, контекста и настроек
```

---

## 2. Интеграция с Touch Bar (`TouchBarBridge` + `PulseTouchBarController`)

### System Modal Touch Bar и `esc`
- Приложение запускается как `.accessory` (только Menu Bar + Touch Bar, без иконки в Dock).
- `PulseTouchBarController` регистрирует кнопку в системном Control Strip через `PulseTouchBarBridge.addSystemTrayItem(_:identifier:)` и разворачивает системный модальный `NSTouchBar` (`modalTouchBar`).
- Кнопка `esc` закреплена через `modalTouchBar.escapeKeyReplacementItemIdentifier = escItemIdentifier` с обязательными приоритетами `ContentHuggingPriority = .required` и `ContentCompressionResistancePriority = .required`, а также принудительно подтверждается перед каждым `presentModal()`, чтобы DFR не сбрасывал её при переключении окон.

### Обработка касаний (`PulseTouchHostingView` + `TouchBarTouchOverlay`)
- На реальном Touch Bar касания пальцем приходят как `NSTouch` (`touchesBegan` / `touchesMoved`), а не как мышиные события `DragGesture`.
- Корневой `PulseTouchHostingView` обрабатывает глобальные жесты и пробуждение от скринсейвера (`onAnyTouch`).
- Для интерактивных `Canvas`-модулей (`NeonLavaView`, `StickmanFightView`, `CyberPetModuleView`) используется `TouchBarTouchOverlay` (`NSViewRepresentable` с `allowedTouchTypes = [.direct]`), который одновременно ловит `NSTouch` на реальном железе и `mouseDown`/`mouseDragged` в Touch Bar Simulator.

---

## 3. Контекстный движок (`ContextEngine`)

`ContextEngine` отслеживает активное приложение (`NSWorkspace`) и телеметрию (`cpuTemp`):
- **Авто-морфинг (при `autoMorphEnabled == true`):**
  - Музыкальные приложения (`Spotify`, `Apple Music`, `Яндекс Музыка`) → `MUS`
  - Звонки (`Discord`, `Zoom`, `FaceTime`, `Teams`, `Meet`) → `MIX`
  - Тяжёлые игры и рендер (`Steam`, `Blender`, `OBS`, `DaVinci`, `Xcode` и т.д.) или перегрев (`cpuTemp >= 92°C`) → `PWR`
  - Браузеры, терминалы, IDE, Finder, Telegram, Slack → `APP`
- Ручной выбор режима выставляет `manualOverride = true` до следующего переключения активного окна.

---

## 4. Аудио и RTA Studio (`AudioSpectrumService` + `RTAMeterStandards`)

- **Захват аудио:** `PulseSystemAudioTap` (`SystemAudioTapBridge.m`) создаёт **CoreAudio Process Tap** без установки сторонних виртуальных аудиодрайверов.
- **Спектральный анализ (`Accelerate` / `vDSP`):**
  - `fftSize = 2048` сэмплов с окном Блэкмана (`windowSqSum` нормировка).
  - Разбиение на **28 третьоктавных полос по ISO** (`25 Гц – 16 кГц`).
  - Калибровка энергии каждой полосы по теореме Парсеваля (`sqrt(4.0 * bandPowerSum / (fftSize * windowSqSum))`), исключающая scalloping loss на чистых тонах (например, синус `1 кГц`).
- **Стандарты и шкалы (`RTAMeterStandards.swift`):**
  - Единицы измерения: `dBFS`, `LUFS`, `LKFS`, `dBu`, `dBV`.
  - Вещательные шкалы: EBU R128 (`-23 LUFS`, `-1 dBTP`), EBU R68 (`+18 dBu = 0 dBFS`), DIN 45406 (`+15 dBu = 0 dBFS`).
  - В режиме `RTA` используется быстрый отклик (45 Гц обновление, мгновенная атака и PPM-релиз) и настраиваемая красная линия порога зашкала.

---

## 5. Скринсейверы и экономия ресурсов

- Через 30 секунд бездействия (или по двойному тапу на часы) `PulseTouchBarController` включает `isIdleSaverActive = true` и отображает один из 11 OLED-скринсейверов.
- **Захват аудио (`audioSpectrum.start()`) включается только тогда**, когда активен аудиозависимый режим (`VIS`, `PET`, `LAVA` или активный скринсейвер). В остальных режимах тап останавливается (`audioSpectrum.stop()`), чтобы не тратить CPU.
- Мониторинг глобального нажатия клавиш (`cyberPetService.startMonitoring()`) активен только в режимах `PET` и `MEME`.
