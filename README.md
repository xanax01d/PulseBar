<div align="center">

<img src="docs/assets/hero-banner.png" alt="PulseBar Banner" width="100%" />

<h1>PulseBar</h1>

<p>
  <strong>Нативная утилита для Touch Bar и Menu Bar на macOS</strong> на Swift, SwiftUI и Objective-C (<code>TouchBarBridge</code>).
</p>

<p>
  <b>🇷🇺 Русский</b> &nbsp;|&nbsp; <a href="README.en.md">🇬🇧 English</a>
</p>

<p>
  <img src="https://img.shields.io/badge/macOS-13.0%2B-000000?style=flat-square&logo=apple&logoColor=white" alt="macOS 13.0+" />
  <img src="https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift" />
  <img src="https://img.shields.io/badge/CoreAudio-Process%20Tap-00D8FF?style=flat-square" alt="CoreAudio Process Tap" />
  <img src="https://img.shields.io/badge/Touch%20Bar-18%20%D0%BC%D0%BE%D0%B4%D1%83%D0%BB%D0%B5%D0%B9-A855F7?style=flat-square" alt="18 Modules" />
</p>

</div>

Превращает Touch Bar MacBook Pro в модульную панель телеметрии, студийный RTA-анализатор спектра, пульт управления музыкой и микшером, быстрый SSH/Git-лончер и интерактивную OLED-площадку — без Electron и без виртуальных аудиодрайверов.

---

## Обзор всех режимов

![Все режимы PulseBar](docs/screenshots/ALL_MODES.png)

---

## Модули

### Система и телеметрия

#### `HUD` — Системная телеметрия в реальном времени
График загрузки CPU, потребление RAM (`использовано / всего`) и скорость сети (`↓ RX / ↑ TX`).
![HUD](docs/screenshots/HUD.png)

#### `PWR` — Питание и охлаждение (`PWR+`)
Процент батареи, телеметрия кабеля и батареи (`V / A / W`, мощность USB-C / MagSafe адаптера), температура процессора и обороты вентилятора (`RPM`).
![PWR](docs/screenshots/PWR.png)

#### `DSK` — Wi-Fi и хранилище
Уровень сигнала Wi-Fi (`dBm`) + скорость линка, свободное место на SSD и статус корзины с очисткой в один тап.
![DSK](docs/screenshots/DSK.png)

#### `SLP` — Кофеин, индикатор приватности и Screen-Share
Таймеры запрета сна (`15м`, `30м`, `60м`, `90м`), живой индикатор активности микрофона/камеры и режим **Privacy / Screen-Share (`MASK`)**, скрывающий IP в `VPN`, названия репозиториев в `GIT` и личные уведомления в `NTF`.
![SLP](docs/screenshots/SLP.png)

---

### Аудио, музыка и студийный RTA

#### `VIS` — Спектроанализатор и RTA Studio
Захват системного звука напрямую через **CoreAudio Process Tap** (без BlackHole / Soundflower):
- **Визуализаторы:** `SPEC`, `LED`, `RTA`, `MTRX`, `WAVE`, `DUAL`, `FIRE`, `SONR`, `STAR`, `FERRO` (феррожидкость), `LASER` (лазерное шоу), `HORZN` (синтвейв-горизонт), `VU` (винтажные стрелочные индикаторы), `SCOPE` (ЭЛТ-осциллограф Лиссажу) + опциональный `CRT / Glitch` оверлей (вне RTA)
- **RTA Studio:** 28 третьоктавных полос по ISO (`25 Гц – 16 кГц`), окно Блэкмана, калибровка по Парсевалю (нулевой scalloping loss) и байпас с нулевой задержкой в режиме RTA
- **Вещательные стандарты и шкалы:** `dBFS`, `LUFS`, `LKFS`, `dBu`, `dBV`, стандарты EBU R128 / EBU R68 / DIN 45406 и настраиваемая красная линия порога зашкала

![Все эффекты визуализатора](docs/screenshots/VIS_ALL.png)

<details>
<summary>Показать все 9 эффектов визуализатора по отдельности</summary>

| Пресет | Скриншот |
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

#### `MUS` — Плеер и синхронные тексты песен
Управление Spotify (включая нативный лайк), Apple Music и Яндекс Музыкой (десктоп + вкладки браузеров) с обложкой трека, ползунком перемотки, бегущей строкой текста и большим **попапом обложки + синхронной лирики** (`LYR`).
![MUS](docs/screenshots/MUS.png)

#### `MIX` — Поприложенческий аудиомикшер
Раздельные ползунки громкости и mute для системного вывода, микрофона, Spotify/Music, VLC и активных `<audio>`/`<video>` вкладок браузеров (Chrome, Safari, Arc, Brave, Yandex) с живыми **VU-точками активности**, **профилями громкости по устройству + Safe Volume Guard**, а также **Voice Ducking / Auto-Pause** на время звонков.
![MIX](docs/screenshots/MIX.png)

#### `BT` — Bluetooth и переключение вывода
Раздельный заряд `L · R · Case` (с алертом <15%) и переключение/подключение устройств в одно касание.
![BT](docs/screenshots/BT.png)

---

### Продуктивность и инструменты разработчика

#### `APP` — Контекстные шорткаты приложений
Автоматически подстраивается под активное окно (браузеры, терминалы, IDE, Finder и др.) и выводит быстрые кнопки действий.
![APP](docs/screenshots/APP.png)

#### `GIT` — Полный Git-контроллер и `Main Guard`
Показывает репозиторий, ветку, diff (`+N/-M`), напоминалку о долгом некоммите, таймлайн-скруббер коммитов (`LOG`) с попапом diff, быстрый `Commit` / `Amend`, менеджер веток и `stash`, индикатор конфликтов и **`Main Guard`** (двойное подтверждение на `Push` в `main`/`master`).
![GIT](docs/screenshots/GIT.png)

#### `DOCK` — Docker-пульт
Лента локальных контейнеров (`docker ps`) с индикатором статуса, быстрым `Restart` / `Start` / `Stop` и просмотром логов.

#### `MIDI` — CoreMIDI Ribbon Controller
Виртуальный MIDI-источник `PulseBar Ribbon` для Logic, Ableton, FL Studio и OBS: сенсорная лента для `CC74`, `ModWheel`, `Pitch Bend` и пентатоники нот.

#### `SRV` — Мониторинг серверов, SSH и `Prod Guard`
Живой пинг (`ms`) по списку серверов, запуск SSH-сессии по тапу и сквозной красный бейдж **`PROD`** при активном прод-контексте `kubectl` / `docker` / SSH.
![SRV](docs/screenshots/SRV.png)

#### `VPN` — Статус VPN и внешняя проверка
Показывает состояние туннеля и обновляет внешний статус подключения по нажатию.
![VPN](docs/screenshots/VPN.png)

#### `NTF` — Лента уведомлений
Счётчик непрочитанных уведомлений с выдвижной панелью прямо на Touch Bar.
![NTF](docs/screenshots/NTF.png)

#### `DL` — Загрузчик видео и файлов из буфера
Ловит скопированную ссылку и позволяет сразу скачать файл/медиа с Touch Bar.
![DL](docs/screenshots/DL.png)

---

### Интерактив и OLED-скринсейверы

#### `PET` — Тактильный бонго-питомец (5 скинов)
Реагирует на набор текста с клавиатуры, отстукивает в такт и мурчит через Taptic Engine. Доступно 5 скинов: `CAT`, `FROG`, `DUCK`, `GHST`, `ALN`.

![Все скины питомцев](docs/screenshots/PET_ALL.png)

<details>
<summary>Показать все 5 скинов питомцев по отдельности</summary>

| Скин | Скриншот |
| :---: | :--- |
| `CAT` | ![CAT](docs/screenshots/PET_CAT.png) |
| `FROG` | ![FROG](docs/screenshots/PET_FROG.png) |
| `DUCK` | ![DUCK](docs/screenshots/PET_DUCK.png) |
| `GHST` | ![GHST](docs/screenshots/PET_GHST.png) |
| `ALN` | ![ALN](docs/screenshots/PET_ALN.png) |

</details>

#### `MEME` — Монитор 60 мемов (8 анимированных эффектов)
Лента из 60 мемов с потраченным переводом, живыми бейджами телеметрии (температура, заряд, нажатия) и 8 фоновыми эффектами (`flames`, `matrix`, `rain`, `wave`, `stonks`, `panic`, `stars`, `rays`):

![Все эффекты мемов](docs/screenshots/MEME_ALL.png)

<details>
<summary>Показать 8 эффектов мемов по отдельности</summary>

| Эффект | Скриншот |
| :---: | :--- |
| `1 — ОГНЬ (flames)` | ![MEME 1](docs/screenshots/MEME_1.png) |
| `2 — ВЗЛМ (matrix)` | ![MEME 2](docs/screenshots/MEME_2.png) |
| `3 — СЕТЬ (rain)` | ![MEME 3](docs/screenshots/MEME_3.png) |
| `4 — ЧИЛЛ (wave)` | ![MEME 4](docs/screenshots/MEME_4.png) |
| `5 — СТНК (stonks)` | ![MEME 5](docs/screenshots/MEME_5.png) |
| `6 — ПАНК (panic)` | ![MEME 6](docs/screenshots/MEME_6.png) |
| `7 — БОНК (stars)` | ![MEME 7](docs/screenshots/MEME_7.png) |
| `8 — ЧАД (rays)` | ![MEME 8](docs/screenshots/MEME_8.png) |

</details>

#### `LAVA` — Интерактивная неоновая лава
Жидкая волновая заливка с реакцией на прикосновения и звук (`MAGMA` и другие палитры).
![LAVA](docs/screenshots/LAVA.png)

#### `STCK` — Арена стикманов (3 режима)
Интерактивная арена с ударной волной по тапу и тремя режимами:

- **DUEL** — дуэль 1 на 1 с джебами, апперкотами, вертушками, блоками и искрами:
![STCK DUEL](docs/screenshots/STCK_DUEL.png)

- **BRWL** — массовый замес команда на команду:
![STCK BRWL](docs/screenshots/STCK_BRWL.png)

- **BALL** — стикман-футбол с пасами, навесами и пушечными ударами:
![STCK BALL](docs/screenshots/STCK_BALL.png)

#### `SAND` — Неоновая песочница
Физика падающих частиц (`SAND`, `WATER`, `FIRE`, `WALL`) с рисованием пальцем и подпрыгиванием песка от нажатий клавиш клавиатуры.

#### OLED-скринсейверы (27 эффектов) + Key Spark
- **27 эффектов скринсейвера** (простой или двойной тап по часам): `Plasma Wave`, `Neon Spectrum`, `Cyber Rain`, `KITT Scanner`, `Pulse ECG`, `Aurora Borealis`, `DNA Helix`, `Cyber Fire`, `Sonar Sweep`, `Pixel Matrix`, `RTA Studio`, `Always-On Clock`, `Matrix Code`, `Auto-Shuffle` (смена каждые 60с), `Warp Drive`, `DVD Bounce`, `Fireflies` (разлетаются от пальца), `Neon Rain`, `Radar Sweep`, `Night Breath`, а также **7 культовых фракталов** (`Dragon Curve`, `Mandelbrot`, `Julia Set`, `Barnsley Fern`, `Sierpinski`, `Koch`, `Hilbert`).
- **Key Spark** — неоновые вспышки на полосе ровно над нажатой клавишей.
- **Погода и курсы:** тап по погоде раскрывает **почасовой прогноз на 12 часов**; курсы валют автоматически обновляются раз в сутки.
- **Сквозные индикаторы:** маячок тревоги `SRV!` / `VPN!` рядом с часами, автоперехват медиа-ссылок для `DL` с нижней полосой прогресса, и реакция `LAVA`/`STCK`/`MEME` на перегрев и нагрузку CPU.

![Все скринсейверы](docs/screenshots/SAVER_ALL.png)

<details>
<summary>Показать все 11 скринсейверов по отдельности</summary>

| Эффект | Скриншот |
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

## Настройки

| Общие | Звук / RTA | Погода и курсы |
| :---: | :---: | :---: |
| ![Общие](docs/screenshots/SETTINGS_0.png) | ![Звук и RTA](docs/screenshots/SETTINGS_1.png) | ![Погода](docs/screenshots/SETTINGS_2.png) |

| Модули | Серверы |
| :---: | :---: |
| ![Модули](docs/screenshots/SETTINGS_3.png) | ![Серверы](docs/screenshots/SETTINGS_4.png) |

---

## Сборка и запуск

Быстрая установка в одну команду (создаст локальный сертификат `PulseBar Local Dev`, соберёт, скопирует в `/Applications` и запустит):

```bash
git clone https://github.com/xanax01d/PulseBar.git
cd PulseBar
./scripts/install.sh
```

Либо вручную только сборка:

```bash
./scripts/build_app.sh
cp -R build/PulseBar.app /Applications/
open -a /Applications/PulseBar.app
```

### Подпись приложения (обязательно для сохранения прав macOS)
Скрипт `./scripts/build_app.sh` автоматически подписывает `.app`:
- если в **Связке ключей (Keychain Access)** есть локальный сертификат подписи кода с именем `PulseBar Local Dev` — используется он, и выданные права (аудио, Accessibility) **не слетают** при пересборках;
- если сертификата нет — используется ad-hoc подпись (`codesign --sign -`), из-за чего macOS может сбрасывать разрешения TCC после каждого перебилда (либо можно переподписать своим Apple Development сертификатом).

### Требования и разрешения
- **macOS 13.0+** (MacBook Pro с Touch Bar или Touch Bar Simulator)
- **Права в Системных настройках:**
  - *Запись звука / экрана* — для захвата системного аудио в `VIS` / `RTA Studio` (CoreAudio Process Tap)
  - *Универсальный доступ (Accessibility)* — для реакции питомца (`PET`) на набор текста и шорткатов `APP`

## Стек
- **UI и мост к Touch Bar:** `Swift`, `SwiftUI`, `AppKit`, Objective-C (`TouchBarBridge` для приватного `DFRFoundation` Control Strip)
- **DSP и аудио:** `CoreAudio` (Process Tap), `AudioToolbox`, `Accelerate` (`vDSP` DFT / FFT)
- **Система:** `IOKit`, `CoreWLAN`, `Network`

## Документация
- **[Руководство пользователя](docs/USER_GUIDE.md)** — установка, создание сертификата `PulseBar Local Dev`, права macOS, все жесты Touch Bar, настройки и Troubleshooting.
- **[Справочник всех 18 модулей и 11 скринсейверов](docs/MODULES.md)** — подробный разбор каждого режима, механик, авто-триггеров и скриншотов.
- **[Аудио, DSP и RTA Studio](docs/RTA_AND_AUDIO.md)** — CoreAudio Process Tap, 2048-point Blackman FFT, калибровка по Парсевалю, стандарты EBU R128 / EBU R68 / DIN 45406 и 9 визуализаторов.
- **[Архитектура проекта](docs/ARCHITECTURE.md)** — структура `TouchBarBridge` + Swift, `esc` pinning, `ContextEngine` и `TouchBarTouchOverlay`.

## Лицензия
Проект распространяется под [некоммерческой лицензией](LICENSE) — разрешено личное, учебное и иное некоммерческое использование. **Любое коммерческое использование, продажа или включение в платные продукты без письменного разрешения автора запрещены.**
