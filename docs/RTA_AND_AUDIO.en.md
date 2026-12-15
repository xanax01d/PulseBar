# Audio, DSP & RTA Studio — Full Mathematical Breakdown

[← Back to README](../README.en.md) · [Modules Reference](MODULES.en.md) · [User Guide](USER_GUIDE.en.md) · [Architecture](ARCHITECTURE.en.md)

**Language:** <a href="RTA_AND_AUDIO.md">🇷🇺 Русский</a> | <b>🇬🇧 English</b>

![RTA Studio](screenshots/VIS_RTA.png)

---

## 0. Deep-Dive Beginner's Guide: What Is Sound, Why 48 kHz, Decibels, Signals & RTA

New to audio and DSP? This section explains everything from first principles — from air molecules to the exact equations driving your Touch Bar.

---

### 0.1. What is sound physically?

Sound is a **mechanical pressure wave** traveling through air from a source (speaker cone, vocal cords, guitar string) to your eardrum at the speed of sound $`c \approx 343`$ m/s (at $`20^\circ\mathrm{C}`$).

At any time $`t`$, air pressure is:

```math
p(t) = p_{\mathrm{atm}} + \Delta p(t)
```

where $`p_{\mathrm{atm}}`$ is ambient atmospheric pressure and $`\Delta p(t)`$ is the tiny oscillation (compression and rarefaction). A microphone converts $`\Delta p(t)`$ into voltage $`u(t)`$, and an ADC converts it into numbers.

Every simple wave has **3 core properties** plus **wavelength**:
- **Frequency ($`f`$, Hz):** cycles per second ($`T = 1/f`$ is the period). Higher $`f`$ = higher pitch.
- **Amplitude ($`A`$):** maximum excursion — how loud the wave is.
- **Phase ($`\varphi`$):** time/cycle offset ($`0 \dots 2\pi`$ radians).
- **Wavelength ($`\lambda`$):** physical length of one cycle in air:

```math
\lambda = \frac{c}{f}
```

> A $`30`$ Hz sub-bass wave is $`\lambda = 343/30 \approx 11.4`$ meters long, while a $`16 000`$ Hz cymbal shimmer is only $`\lambda = 343/16000 \approx 2.1`$ centimeters!

---

### 0.2. How sound becomes digital — and why `48 kHz`?

A continuous wave $`\Delta p(t)`$ must be sampled at uniform time intervals $`T_s`$ (**sampling**):

```math
x[n] = x(n \cdot T_s), \qquad T_s = \frac{1}{f_s}, \qquad x[n] \in [-1.0, +1.0]
```

PulseBar (via macOS CoreAudio) runs at $`f_s = 48 000`$ Hz (**48,000 snapshots per second**, $`T_s \approx 20.83`$ µs).

#### Nyquist–Shannon Sampling Theorem
To reconstruct a sine wave of frequency $`f`$ uniquely, you need **at least 2 samples per cycle**:

```math
f_{\mathrm{Nyquist}} = \frac{f_s}{2}
```

At $`f_s = 48 000`$ Hz, $`f_{\mathrm{Nyquist}} = 24 000`$ Hz. Any frequency above $`f_{\mathrm{Nyquist}}`$ folds back as **aliasing** (false lower frequencies, like car wheels spinning backward in movies):

```math
f_{\mathrm{alias}} = \left| f - k \cdot f_s \right| \qquad (k \in \mathbb{Z})
```

#### Why `48 kHz` instead of `40 kHz` (if humans only hear up to `20 kHz`)?
1. **Filter transition band:** No real anti-aliasing filter is a brick wall right at $`20 000`$ Hz; it needs room to roll off cleanly between $`20 000`$ Hz and $`22 050`$ Hz (`44.1 kHz` CD) or $`24 000`$ Hz (`48 kHz` broadcast/macOS).
2. **Exact integer division with video frame rates:** $`48 000`$ divides evenly by `24`, `25`, `30`, `48`, `50`, and `60` fps (`2000`, `1920`, `1600`, `1000`, `960`, `800` samples per frame), preventing A/V drift.

#### Bit Depth & Dynamic Range
Each sample is quantized to $`B`$ bits (CoreAudio uses `32-bit float`; files use `16-bit` or `24-bit`). Theoretical signal-to-quantization-noise ratio:

```math
\mathrm{SNR}_{\max} \approx 6.02 \cdot B + 1.76\ \text{dB}
```

(`16-bit` $`\approx 98.1`$ dB, `24-bit` $`\approx 146.2`$ dB, `32-bit float` has virtually unlimited headroom).

---

### 0.3. Frequencies & Why 28 ISO 1/3-Octave Bars

Human pitch perception is **logarithmic** (Weber–Fechner law): `100 Hz → 200 Hz` sounds like the exact same musical interval (**one octave**) as `1000 Hz → 2000 Hz`. PulseBar divides `25 Hz – 16 kHz` into **28 equal 1/3-octave ISO bands**:

```math
f_{c,b+1} = f_{c,b} \cdot 2^{1/3} \approx 1.2599 \cdot f_{c,b}, \qquad \mathrm{BW}_b = f_c \left(2^{1/6} - 2^{-1/6}\right) \approx 0.2316 \cdot f_c
```

---

### 0.4. Decibels (`dBFS`), `Peak`, `RMS`, `LUFS`, and `dBu`/`dBV`

```math
L_{\mathrm{dBFS}} = 20 \log_{10}(A), \qquad A = 10^{L_{\mathrm{dBFS}} / 20}
```

| Level | Amplitude $`A`$ | Power $`A^2`$ | Meaning |
| :---: | :---: | :---: | :--- |
| **`0 dBFS`** | `1.000` | `100%` | Digital ceiling (`±1.0`), clipping above |
| **`-3 dBFS`** | `0.708` | `50%` | Half power / RMS of a `0 dBFS` sine wave |
| **`-6 dBFS`** | `0.501` | `25%` | Half amplitude |
| **`-9 dBFS`** | `0.355` | `12.6%` | Common broadcast headroom threshold |
| **`-18 dBFS`** | `0.126` | `1.58%` | EBU R68 `0 dBu` reference tone |
| **`-20 dBFS`** | `0.100` | `1.0%` | 1/10th amplitude |

- **Peak:** instantaneous max $`|x[n]|`$.
- **RMS:** average energy; **Crest Factor** $`\mathrm{CF}_{\mathrm{dB}} = \mathrm{Peak}_{\mathrm{dBFS}} - \mathrm{RMS}_{\mathrm{dBFS}}`$ (`0 dB` square, `3.01 dB` sine, `6–9 dB` pop, `15–20 dB` orchestra).
- **LUFS / LKFS:** K-weighted loudness matching human hearing (`-23 LUFS` EBU R128 broadcast, `-14 LUFS` streaming).
- **`dBu` / `dBV`:** analog voltage equivalents (`0 dBu` $`\approx 0.7746`$ V RMS, `0 dBV` $`= 1.0`$ V RMS, fixed $`-2.22`$ dB offset).

---

### 0.5. Signals & How They Look on the RTA (With Formulas)

1. **Pure `1 kHz` sine wave (`-9 dBFS`):**

```math
x(t) = A \sin(2\pi f_0 t), \qquad A = 10^{-9/20} \approx 0.3548, \qquad \mathrm{RMS}_{\mathrm{dBFS}} \approx -12.01\ \text{dBFS}
```

   Only the `1k` bar lights up at `-9.0`, matching the right-hand peak readout (`-9.0 dBFS`).

2. **White Noise:** constant power per Hz, $`S_{xx}(f) = N_0 \Rightarrow`$ band power grows with $`\mathrm{BW}_b \propto f_c`$:

```math
P_b^{\mathrm{white}} = \int_{f_{\mathrm{low}}}^{f_{\mathrm{high}}} N_0 df = N_0 \cdot \mathrm{BW}_b \propto f_c \quad \Longrightarrow \quad +3.01\ \text{dB/octave}
```

   Slopes **upward left-to-right** on a 1/3-octave RTA.

3. **Pink Noise:** $`S_{xx}(f) = C / f`$ ($`-3.01`$ dB/octave) $`\Rightarrow`$ constant power in every 1/3-octave band:

```math
P_b^{\mathrm{pink}} = \int_{f_{\mathrm{low}}}^{f_{\mathrm{high}}} \frac{C}{f} df = C \ln\left(\frac{f_{\mathrm{high}}}{f_{\mathrm{low}}}\right) = C \ln\left(2^{1/3}\right) = \mathrm{const}
```

   Draws a **flat horizontal line** on the RTA — used to calibrate speakers and rooms.

4. **Brown / Red Noise:** $`S_{xx}(f) = C / f^2`$ $`\Rightarrow`$ slopes **downward** at $`-3.01`$ dB/octave on a 1/3-octave RTA.

5. **Square / Saw Waves & Music:** Fourier harmonic decomposition + total power conservation:

```math
x(t) = \sum_{m=1}^{\infty} A_m \sin(2\pi m f_0 t + \varphi_m), \qquad P_{\mathrm{total}} = \sum_{b=0}^{27} P_b
```

   For a square wave, odd harmonics $`3f_0, 5f_0, 7f_0 \dots`$ appear with $`A_m = \frac{4A}{\pi m}`$; for music, energy spreads across $`15\text{–}20`$ bands simultaneously (see Section 5).

#### Why is `1 kHz` the universal test tone?
1. **$`0`$ dB reference point for weighting curves:** in **K-weighting** (LUFS/LKFS), **A-weighting**, and **C-weighting**, $`f_0 = 1000`$ Hz is defined as the exact $`0.0`$ dB anchor ($`G(1\ \text{kHz}) = 0.0`$ dB) with zero attenuation or boost.
2. **ISO 1/3-octave anchor:** all 28 ISO bands are derived symmetrically from $`1000`$ Hz:

```math
f_{c,b} = 1000 \cdot 2^{(b - 16)/3}
```
3. **Logarithmic sweet spot & flat analog response:** $`10^3 = 1000`$ Hz sits near the geometric center of human hearing ($`\sqrt{20 \cdot 20000} \approx 632`$ Hz), well away from low-end roll-offs (`20–80 Hz`) and high-end cable/filter attenuation (`15–20 kHz`).
4. **Clean FFT & DSP behavior:** at $`f_s = 48\,000`$ Hz and $`N = 2048`$, a $`1`$ kHz wave completes $`\approx 42.67`$ cycles per window — far from both DC (`0 Hz`) and Nyquist (`24 kHz`).
5. **Easy on the ears:** $`\lambda \approx 34.3`$ cm avoids room standing-wave resonances while remaining comfortable to hear during calibration.

---

## 1. System Audio Capture (`CoreAudio Process Tap`)

PulseBar captures system audio natively via **CoreAudio Process Tap** (`SystemAudioTapBridge.m` → `PulseSystemAudioTap`):
- No virtual audio drivers (BlackHole, Soundflower) needed.
- On start, `AudioSpectrumService.start()` initializes the tap at sample rate $`f_s`$ (default $`48 000`$ Hz) and immediately sets `hasReceivedAudioBuffers = true` when `ok == true`.
- Capture runs **only** in `VIS`, `PET`, `LAVA`, and active screensaver modes; otherwise `audioSpectrum.stop()` halts it.

---

## 2. Time Domain: True Peak & RMS

For each block of $`N = 2048`$ samples $`x[0 \dots N-1]`$ using `Accelerate` (`vDSP`):

### True Digital Peak ($`0`$ dB gain)

```math
P_{\mathrm{peak}} = \max_{0 \le n < N} |x[n]|
```

```math
\mathrm{Peak}_{\mathrm{dBFS}} = 20 \log_{10}\left(\max\left(10^{-4}, P_{\mathrm{peak}}\right)\right)
```

### Broadband RMS

```math
x_{\mathrm{RMS}} = \sqrt{\frac{1}{N} \sum_{n=0}^{N-1} x[n]^2}
```

```math
\mathrm{RMS}_{\mathrm{dBFS}} = 20 \log_{10}\left(\max\left(10^{-4}, x_{\mathrm{RMS}}\right)\right)
```

### Peak & RMS Ballistics

```math
\mathrm{Peak}_{\mathrm{out}}[t] = \begin{cases} \mathrm{Peak}_{\mathrm{raw}}[t], & \mathrm{Peak}_{\mathrm{raw}}[t] > \mathrm{Peak}_{\mathrm{out}}[t-1] \\ \max\left(-90, 0.82 \cdot \mathrm{Peak}_{\mathrm{out}}[t-1] + 0.18 \cdot \mathrm{Peak}_{\mathrm{raw}}[t]\right), & \text{otherwise} \end{cases}
```

```math
\mathrm{RMS}_{\mathrm{out}}[t] = \begin{cases} 0.25 \cdot \mathrm{RMS}_{\mathrm{out}}[t-1] + 0.75 \cdot \mathrm{RMS}_{\mathrm{raw}}[t], & \text{attack} \\ \max\left(-90, 0.85 \cdot \mathrm{RMS}_{\mathrm{out}}[t-1] + 0.15 \cdot \mathrm{RMS}_{\mathrm{raw}}[t]\right), & \text{release} \end{cases}
```

---

## 3. Frequency Domain: Blackman FFT & 28 ISO 1/3-Octave Bands

### Windowing & DFT

A **Blackman window** $`w[n]`$ is applied directly (avoiding per-window mean subtraction that leaks into bin 1 on non-integer sine periods):

```math
X[k] = \sum_{n=0}^{N-1} x[n] w[n] e^{-i\frac{2\pi k n}{N}}, \qquad |X[k]|^2 = \mathrm{Re}(X[k])^2 + \mathrm{Im}(X[k])^2
```

with $`k \in [0, N/2 - 1]`$ ($`1024`$ bins up to Nyquist) and bin spacing:

```math
\Delta f = \frac{f_s}{N} \approx \frac{48000}{2048} = 23.4375\ \text{Hz}
```

### 28 ISO 1/3-Octave Band Edges

For each band $`b \in [0, 27]`$ with center frequency $`f_c`$ ($`25`$ Hz to $`16`$ kHz):

```math
f_{\mathrm{low}} = f_c \cdot 2^{-1/6} \approx \frac{f_c}{1.12246}, \qquad f_{\mathrm{high}} = f_c \cdot 2^{1/6} \approx f_c \cdot 1.12246
```

```math
k_{\mathrm{lo}} = \max\left(1, \left\lfloor \frac{f_{\mathrm{low}}}{\Delta f} \right\rfloor\right), \qquad k_{\mathrm{hi}} = \min\left(\frac{N}{2}-1, \left\lceil \frac{f_{\mathrm{high}}}{\Delta f} \right\rceil\right)
```

### Parseval Calibration (Zero Scalloping Loss)

```math
S_b = \sum_{k=k_{\mathrm{lo}}}^{k_{\mathrm{hi}}-1} |X[k]|^2, \qquad W_2 = \sum_{n=0}^{N-1} w[n]^2
```

```math
A_b = \sqrt{\frac{4 S_b}{N W_2}}, \qquad L_b = \mathrm{clamp}\left(20\log_{10}\left(\max\left(10^{-6}, A_b\right)\right), -90, 0\right)
```

> Summing band bin power with Parseval window normalization ensures a pure $`1`$ kHz sine at $`-9.0`$ dBFS reads exactly $`-9.0`$ dBFS with zero inter-bin scalloping loss.

---

## 4. RTA Studio & Musical Visualizer Ballistics

### Studio `RTA` Mode (45 FPS)

```math
L_{\mathrm{RTA}}[b, t] = \begin{cases} L_b[t], & L_b[t] > L_{\mathrm{RTA}}[b, t-1] \\ \max\left(-90, 0.72 \cdot L_{\mathrm{RTA}}[b, t-1] + 0.28 \cdot L_b[t]\right), & \text{otherwise} \end{cases}
```

### Musical Modes (`SPEC`, `LED`, `MTRX`, `WAVE`, `DUAL`, `FIRE`, `SONR`, `STAR`, 30 FPS)

```math
u_b = \mathrm{clamp}\left(\frac{L_b + 0.48 b + 58.0}{48.0}, 0, 1\right)
```

```math
B[b, t] = \begin{cases} 0.14 \cdot B[b, t-1] + 0.86 \cdot u_b, & u_b > B[b, t-1] \\ 0.66 \cdot B[b, t-1] + 0.34 \cdot u_b, & \text{otherwise} \end{cases}
```

### Silence Decay (`handleDecayTick`, 20 Hz)
After $`> 0.12`$ s without new buffers: $`B[b] \leftarrow 0.65 \cdot B[b]`$, $`L_{\mathrm{RTA}}[b] \leftarrow \max(-90, L_{\mathrm{RTA}}[b] - 4.5)`$, and broadband meters decay by $`-3.5`$ dB/tick.

---

## 5. LUFS / LKFS & Broadcast Standards (`RTAMeterStandards.swift`)

### Momentary LUFS / LKFS (400 ms)

```math
G_K(f_c) = \begin{cases} -3.0\ \text{dB}, & f_c < 80\ \text{Hz} \\ +4.0\ \text{dB}, & f_c \ge 1500\ \text{Hz} \\ 0.0\ \text{dB}, & 80 \le f_c < 1500\ \text{Hz} \end{cases}
```

Averaged over $`M = 36`$ hops ($`\approx 400`$ ms at `512/48k`):

```math
\mathrm{LUFS}_M = \mathrm{clamp}\left(-0.691 + 10\log_{10}\left(\max\left(10^{-7}, \frac{1}{M}\sum_{j=1}^{M} E_K[j]\right)\right), -90, 0\right)
```

### Analog Reference Conversion (`dBu`, `dBV`)

```math
L_{\mathrm{dBu}} = \mathrm{RMS}_{\mathrm{dBFS}} + \Delta_{\mathrm{dBu}}, \qquad L_{\mathrm{dBV}} = \mathrm{RMS}_{\mathrm{dBFS}} + (\Delta_{\mathrm{dBu}} - 2.22)
```

![RTA Settings](screenshots/SETTINGS_1.png)

| Unit | Value Formula | Available Scales | Offset $`\Delta`$ |
| :--- | :--- | :--- | :---: |
| `dBFS` | $`\mathrm{Peak}_{\mathrm{dBFS}}`$ | `EBU Broadcast` (`-60..0`)<br>`EBU Tech 3341` (`-50..0`)<br>`EBU Ref -18` (`-36..0`) | $`0`$ |
| `LUFS` | $`\mathrm{LUFS}_M`$ | `EBU R128 +9` (`-41..-14`)<br>`EBU R128 +18` (`-59..-5`) | $`0`$ |
| `LKFS` | $`\mathrm{LUFS}_M`$ | `ITU-R BS.1770 +9` (`-41..-14`)<br>`ITU-R BS.1770 +18` (`-59..-5`) | $`0`$ |
| `dBu` | $`\mathrm{RMS}_{\mathrm{dBFS}} + \Delta`$ | `EBU R68` (`-42..+18`)<br>`DIN 45406` (`-45..+15`) | $`+18.0`$<br>$`+15.0`$ |
| `dBV` | $`\mathrm{RMS}_{\mathrm{dBFS}} + \Delta`$ | `EBU R68` (`-44..+16`)<br>`DIN 45406` (`-47..+13`) | $`+15.78`$<br>$`+12.78`$ |

### Why is the right-hand readout higher than individual RTA bars on music?
The left 28 bars show energy **per narrow 1/3-octave band** $`L_b`$, whereas the right-hand readout shows the **broadband level across the full mix**. On a single $`1`$ kHz sine wave, all energy sits in one band ($`S_b = S_{\mathrm{total}}`$), so both match. On music, power is spread across $`K \approx 15\text{–}20`$ bands simultaneously, making each individual bar ~$`10\log_{10}(K) \approx 12\text{–}13`$ dB lower than the total sum.
