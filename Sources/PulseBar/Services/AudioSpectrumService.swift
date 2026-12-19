import Accelerate
import Foundation

final class AudioSpectrumService: ObservableObject {
    // 28 standard ISO 1/3-octave center frequencies (31.5 Hz -> 16 kHz)
    static let isoCenters: [Float] = [
        31.5, 40, 50, 63, 80, 100, 125, 160, 200, 250, 315, 400, 500, 630,
        800, 1000, 1250, 1600, 2000, 2500, 3150, 4000, 5000, 6300, 8000, 10000, 12500, 16000
    ]

    @Published var bands: [Float] = Array(repeating: 0, count: 28)
    @Published var rtaBandDb: [Float] = Array(repeating: -90, count: 28)
    @Published var rtaPeakHoldDb: [Float] = Array(repeating: -90, count: 28)
    @Published var peakLevel: Float = 0
    @Published var leftLevel: Float = 0
    @Published var rightLevel: Float = 0
    @Published var meterPeakDbFS: Float = -60.0
    @Published var meterRmsDbFS: Float = -60.0
    @Published var momentaryLUFS: Float = -60.0
    @Published var shortTermLUFS: Float = -60.0
    @Published var clipDetected: Bool = false
    @Published var isCapturing: Bool = false
    @Published var hasReceivedAudioBuffers: Bool = false

    private let bandCount = 28
    private var systemTap: PulseSystemAudioTap?
    private var activeSampleRate: Float = 48000.0

    private let fftSize = 2048
    private let hopSize = 256
    private lazy var fftSetup: vDSP_DFT_Setup? = vDSP_DFT_zop_CreateSetup(
        nil,
        vDSP_Length(fftSize),
        vDSP_DFT_Direction.FORWARD
    )
    private var window: [Float]
    private var windowSqSum: Float = 1.0
    private var coherentGainHalf: Float = 1.0

    // Preallocated scratch buffers to avoid per-hop heap allocations
    private var fftInputScratch: [Float]
    private var fftRealIn: [Float]
    private var fftImagIn: [Float]
    private var fftRealOut: [Float]
    private var fftImagOut: [Float]
    private var fftMagnitudes: [Float]
    private var scratchBands: [Float]
    private var scratchRTADb: [Float]
    private var scratchPeakHoldDb: [Float]

    private var smoothedBands: [Float]
    private var smoothedRTADb: [Float]
    private var peakHoldDb: [Float]
    private var peakHoldTimestamps: [TimeInterval]
    private var lastPeakHoldUpdateTime: TimeInterval = 0

    // Circular buffer for LUFS energy (up to 3s short-term at up to 96 kHz -> max ~1125 hops)
    private var lufsEnergyRing: [Float] = []
    private var lufsRingHead: Int = 0
    private var lufsRingCount: Int = 0
    private let lufsRingCapacity: Int = 1200

    private var smoothedPeakDb: Float = -60.0
    private var smoothedRmsDb: Float = -60.0
    private var smoothedLeftLevel: Float = 0
    private var smoothedRightLevel: Float = 0
    private var latestLeftRms: Float = 0
    private var latestRightRms: Float = 0
    private var latestStereoPeak: Float = 0
    private var hasLatchedClip: Bool = false
    private var lastClipTimestamp: TimeInterval = 0

    private let bufferLock = NSLock()
    private var sampleBuffer: [Float] = []
    private var decayTimer: Timer?
    private var lastAudioTime: TimeInterval = 0

    init() {
        let n = 2048
        window = [Float](repeating: 0, count: n)
        vDSP_blkman_window(&window, vDSP_Length(n), 0)
        var wSum: Float = 0
        vDSP_sve(window, 1, &wSum, vDSP_Length(n))
        coherentGainHalf = max(1.0, wSum * 0.5)
        var wSq: Float = 0
        vDSP_svesq(window, 1, &wSq, vDSP_Length(n))
        windowSqSum = max(1.0, wSq)

        fftInputScratch = [Float](repeating: 0, count: n)
        fftRealIn = [Float](repeating: 0, count: n)
        fftImagIn = [Float](repeating: 0, count: n)
        fftRealOut = [Float](repeating: 0, count: n)
        fftImagOut = [Float](repeating: 0, count: n)
        fftMagnitudes = [Float](repeating: 0, count: n / 2)

        scratchBands = [Float](repeating: 0, count: 28)
        scratchRTADb = [Float](repeating: -90, count: 28)
        scratchPeakHoldDb = [Float](repeating: -90, count: 28)

        smoothedBands = [Float](repeating: 0, count: 28)
        smoothedRTADb = [Float](repeating: -90, count: 28)
        peakHoldDb = [Float](repeating: -90, count: 28)
        peakHoldTimestamps = [TimeInterval](repeating: 0, count: 28)
        lufsEnergyRing = [Float](repeating: 0, count: lufsRingCapacity)
        sampleBuffer.reserveCapacity(4096)
    }

    deinit {
        stop()
        if let setup = fftSetup {
            vDSP_DFT_DestroySetup(setup)
        }
    }

    func start() {
        guard !isCapturing else { return }
        bufferLock.lock()
        sampleBuffer.removeAll(keepingCapacity: true)
        latestLeftRms = 0
        latestRightRms = 0
        latestStereoPeak = 0
        lastAudioTime = Date.timeIntervalSinceReferenceDate
        bufferLock.unlock()

        let tap = PulseSystemAudioTap()
        let ok = tap.start { [weak self] ptr, frameCount, channels in
            self?.appendSamples(ptr, frameCount: Int(frameCount), stride: Int(channels))
        }
        if ok {
            let sr = Float(tap.sampleRate)
            activeSampleRate = sr > 8000 ? sr : 48000.0
            systemTap = tap
            isCapturing = true
            DispatchQueue.main.async { [weak self] in
                self?.hasReceivedAudioBuffers = true
                self?.startDecayTimer()
            }
        }
    }

    func stop() {
        decayTimer?.invalidate()
        decayTimer = nil
        systemTap?.stop()
        systemTap = nil
        isCapturing = false
        bufferLock.lock()
        sampleBuffer.removeAll(keepingCapacity: true)
        bufferLock.unlock()
    }

    func resetClip() {
        bufferLock.lock()
        hasLatchedClip = false
        bufferLock.unlock()
        if Thread.isMainThread {
            clipDetected = false
        } else {
            DispatchQueue.main.async { [weak self] in
                self?.clipDetected = false
            }
        }
    }

    private func startDecayTimer() {
        decayTimer?.invalidate()
        let t = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            self?.handleDecayTick()
        }
        RunLoop.main.add(t, forMode: .common)
        decayTimer = t
    }

    private func handleDecayTick() {
        guard isCapturing else { return }
        let now = Date.timeIntervalSinceReferenceDate
        bufferLock.lock()
        let lastTime = lastAudioTime
        bufferLock.unlock()
        guard now - lastTime > 0.12 else { return }

        let hasPeakHold = peakHoldDb.contains { $0 > -89.5 }
        guard peakLevel > 0.001 || leftLevel > 0.001 || rightLevel > 0.001 || meterPeakDbFS > -59.5 || momentaryLUFS > -59.5 || shortTermLUFS > -59.5 || hasPeakHold || clipDetected else {
            return
        }

        bufferLock.lock()
        if hasLatchedClip && (now - lastClipTimestamp) > 3.0 {
            hasLatchedClip = false
        }
        let nextClip = hasLatchedClip
        bufferLock.unlock()
        if clipDetected != nextClip {
            clipDetected = nextClip
        }

        var maxVal: Float = 0
        for i in 0..<bandCount {
            smoothedBands[i] *= 0.65
            if smoothedBands[i] < 0.002 { smoothedBands[i] = 0 }
            smoothedRTADb[i] = max(-90.0, smoothedRTADb[i] - 4.5)
            if now - peakHoldTimestamps[i] > 1.8 {
                peakHoldDb[i] = max(-90.0, peakHoldDb[i] - 0.7)
            }
            if smoothedBands[i] > maxVal { maxVal = smoothedBands[i] }
        }
        lufsRingCount = 0
        lufsRingHead = 0
        smoothedPeakDb = max(-90.0, smoothedPeakDb - 4.5)
        smoothedRmsDb = max(-90.0, smoothedRmsDb - 4.5)
        smoothedLeftLevel = smoothedLeftLevel < 0.005 ? 0 : smoothedLeftLevel * 0.72
        smoothedRightLevel = smoothedRightLevel < 0.005 ? 0 : smoothedRightLevel * 0.72
        let nextMomentaryLufs = max(-90.0, momentaryLUFS - 4.5)
        let nextShortTermLufs = max(-90.0, shortTermLUFS - 2.0)

        bands = smoothedBands
        rtaBandDb = smoothedRTADb
        rtaPeakHoldDb = peakHoldDb
        peakLevel = maxVal
        leftLevel = smoothedLeftLevel
        rightLevel = smoothedRightLevel
        meterPeakDbFS = smoothedPeakDb
        meterRmsDbFS = smoothedRmsDb
        momentaryLUFS = nextMomentaryLufs
        shortTermLUFS = nextShortTermLufs
    }

    private func appendSamples(_ ptr: UnsafePointer<Float>, frameCount: Int, stride: Int) {
        guard frameCount > 0, stride > 0 else { return }
        let now = Date.timeIntervalSinceReferenceDate

        var lSqSum: Float = 0
        var rSqSum: Float = 0
        var stereoPeak: Float = 0

        bufferLock.lock()
        lastAudioTime = now
        if stride >= 2 {
            for i in 0..<frameCount {
                let base = i * stride
                let l = ptr[base]
                let r = ptr[base + 1]
                lSqSum += l * l
                rSqSum += r * r
                let absMax = max(abs(l), abs(r))
                if absMax > stereoPeak { stereoPeak = absMax }
                sampleBuffer.append((l + r) * 0.5)
            }
        } else {
            for i in 0..<frameCount {
                let s = ptr[i * stride]
                lSqSum += s * s
                let absS = abs(s)
                if absS > stereoPeak { stereoPeak = absS }
                sampleBuffer.append(s)
            }
            rSqSum = lSqSum
        }

        let invCount = 1.0 / Float(frameCount)
        latestLeftRms = sqrtf(lSqSum * invCount)
        latestRightRms = sqrtf(rSqSum * invCount)
        latestStereoPeak = max(latestStereoPeak, stereoPeak)

        while sampleBuffer.count >= fftSize {
            for i in 0..<fftSize {
                fftInputScratch[i] = sampleBuffer[i]
            }
            sampleBuffer.removeFirst(hopSize)
            let lRms = latestLeftRms
            let rRms = latestRightRms
            let sPeak = latestStereoPeak
            latestStereoPeak = 0
            bufferLock.unlock()

            computeFFT(now: now, leftRms: lRms, rightRms: rRms, stereoPeak: sPeak)

            bufferLock.lock()
        }
        bufferLock.unlock()
    }

    private func computeFFT(now: TimeInterval, leftRms: Float, rightRms: Float, stereoPeak: Float) {
        guard let setup = fftSetup else { return }

        // True digital peak & RMS (0 dB gain), accounting for stereo peak when channels >= 2
        var monoPeak: Float = 0
        vDSP_maxmgv(fftInputScratch, 1, &monoPeak, vDSP_Length(fftSize))
        let samplePeak = max(monoPeak, stereoPeak)
        let rawPeakDb = 20.0 * log10f(max(1e-4, samplePeak))

        var rmsVal: Float = 0
        vDSP_rmsqv(fftInputScratch, 1, &rmsVal, vDSP_Length(fftSize))
        let rawRmsDb = 20.0 * log10f(max(1e-4, rmsVal))

        let didClip = rawPeakDb >= -0.1
        bufferLock.lock()
        if didClip {
            lastClipTimestamp = now
            hasLatchedClip = true
        } else if hasLatchedClip && (now - lastClipTimestamp) > 3.0 {
            hasLatchedClip = false
        }
        bufferLock.unlock()

        // Apply Blackman window into preallocated fftRealIn
        vDSP_vmul(fftInputScratch, 1, window, 1, &fftRealIn, 1, vDSP_Length(fftSize))
        vDSP_DFT_Execute(setup, &fftRealIn, &fftImagIn, &fftRealOut, &fftImagOut)

        let nyquistBin = fftSize / 2
        fftRealOut.withUnsafeMutableBufferPointer { rBuf in
            fftImagOut.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                vDSP_zvmags(&split, 1, &fftMagnitudes, 1, vDSP_Length(nyquistBin))
            }
        }

        let binHz = activeSampleRate / Float(fftSize)
        let thirdOctaveFactor: Float = powf(2.0, 1.0 / 6.0) // ~1.12246

        let peakHoldEnabled = UserDefaults.standard.object(forKey: "pulsebar.rta.peakHold") as? Bool ?? true
        let dt = lastPeakHoldUpdateTime > 0 ? min(0.25, max(0.0, now - lastPeakHoldUpdateTime)) : 0.0
        lastPeakHoldUpdateTime = now

        var maxVal: Float = 0
        var kWeightedMeanSquare: Float = 0

        for b in 0..<bandCount {
            let fc = Self.isoCenters[b]
            let fLow = fc / thirdOctaveFactor
            let fHigh = fc * thirdOctaveFactor

            let lo = max(1, min(nyquistBin - 2, Int(floorf(fLow / binHz))))
            let hi = max(lo + 1, min(nyquistBin - 1, Int(ceilf(fHigh / binHz))))

            var bandPowerSum: Float = 0
            for k in lo..<hi {
                bandPowerSum += fftMagnitudes[k]
            }

            // Exact Parseval band peak amplitude (eliminates inter-bin scalloping loss on 1kHz, etc.)
            let amp = sqrtf(4.0 * bandPowerSum / (Float(fftSize) * windowSqSum))
            let db = max(-90.0, min(0.0, 20.0 * log10f(max(1e-6, amp))))

            // 1) Unity-gain (0 dB) studio RTA raw dBFS with instant attack & PPM release
            let smoothDb = db > smoothedRTADb[b]
                ? db
                : max(-90.0, smoothedRTADb[b] * 0.72 + db * 0.28)
            smoothedRTADb[b] = smoothDb
            scratchRTADb[b] = smoothDb

            // Peak hold with ~1.8s hold time then smooth decay
            if peakHoldEnabled {
                if smoothDb >= peakHoldDb[b] {
                    peakHoldDb[b] = smoothDb
                    peakHoldTimestamps[b] = now
                } else if now - peakHoldTimestamps[b] > 1.8 {
                    peakHoldDb[b] = max(smoothDb, peakHoldDb[b] - Float(dt * 14.0))
                }
                scratchPeakHoldDb[b] = peakHoldDb[b]
            } else {
                peakHoldDb[b] = -90.0
                scratchPeakHoldDb[b] = -90.0
            }

            // K-weighting approximation per ISO band for LUFS
            let kGainDb: Float = fc < 80 ? -3.0 : (fc >= 1500 ? 4.0 : 0.0)
            let kLinear = powf(10.0, kGainDb / 10.0)
            let bandRmsSq = (bandPowerSum / (coherentGainHalf * coherentGainHalf)) * 0.5
            kWeightedMeanSquare += bandRmsSq * kLinear

            // 2) Musical 1/f tilt + lively boost with smooth ballistics for visual effects
            let tiltDb = Float(b) * 0.48
            let musicNorm = min(1.0, max(0.0, (db + tiltDb + 58.0) / 48.0))
            let smoothMusic = musicNorm > smoothedBands[b]
                ? smoothedBands[b] * 0.14 + musicNorm * 0.86
                : smoothedBands[b] * 0.66 + musicNorm * 0.34
            smoothedBands[b] = smoothMusic
            scratchBands[b] = smoothMusic

            if smoothMusic > maxVal { maxVal = smoothMusic }
        }

        // LUFS circular ring: ~400ms momentary (~75 hops at 256/48k) and ~3s short-term (~563 hops)
        let hopDuration = Double(hopSize) / Double(max(8000, activeSampleRate))
        let momentaryHops = min(lufsRingCapacity, max(1, Int(round(0.4 / hopDuration))))
        let shortTermHops = min(lufsRingCapacity, max(1, Int(round(3.0 / hopDuration))))

        lufsEnergyRing[lufsRingHead] = kWeightedMeanSquare
        lufsRingHead = (lufsRingHead + 1) % lufsRingCapacity
        if lufsRingCount < lufsRingCapacity {
            lufsRingCount += 1
        }

        let mCount = min(lufsRingCount, momentaryHops)
        let sCount = min(lufsRingCount, shortTermHops)
        var mSum: Float = 0
        var sSum: Float = 0
        for offset in 0..<sCount {
            let idx = (lufsRingHead - 1 - offset + lufsRingCapacity) % lufsRingCapacity
            let e = lufsEnergyRing[idx]
            sSum += e
            if offset < mCount {
                mSum += e
            }
        }
        let momentaryLufsVal = max(-90.0, min(0.0, -0.691 + 10.0 * log10f(max(1e-7, mSum / Float(max(1, mCount))))))
        let shortTermLufsVal = max(-90.0, min(0.0, -0.691 + 10.0 * log10f(max(1e-7, sSum / Float(max(1, sCount))))))

        smoothedPeakDb = rawPeakDb > smoothedPeakDb
            ? rawPeakDb
            : max(-90.0, smoothedPeakDb * 0.82 + rawPeakDb * 0.18)
        smoothedRmsDb = rawRmsDb > smoothedRmsDb
            ? smoothedRmsDb * 0.25 + rawRmsDb * 0.75
            : max(-90.0, smoothedRmsDb * 0.85 + rawRmsDb * 0.15)

        let rawLeftNorm = min(1.0, max(0.0, (20.0 * log10f(max(1e-4, leftRms)) + 60.0) / 60.0))
        let rawRightNorm = min(1.0, max(0.0, (20.0 * log10f(max(1e-4, rightRms)) + 60.0) / 60.0))
        smoothedLeftLevel = rawLeftNorm > smoothedLeftLevel
            ? smoothedLeftLevel * 0.2 + rawLeftNorm * 0.8
            : smoothedLeftLevel * 0.82 + rawLeftNorm * 0.18
        smoothedRightLevel = rawRightNorm > smoothedRightLevel
            ? smoothedRightLevel * 0.2 + rawRightNorm * 0.8
            : smoothedRightLevel * 0.82 + rawRightNorm * 0.18

        let outBands = scratchBands
        let outRTADb = scratchRTADb
        let outPeakHoldDb = scratchPeakHoldDb
        let outPeakDb = smoothedPeakDb
        let outRmsDb = smoothedRmsDb
        let outLeft = smoothedLeftLevel
        let outRight = smoothedRightLevel
        bufferLock.lock()
        let outClip = hasLatchedClip
        bufferLock.unlock()

        DispatchQueue.main.async {
            self.hasReceivedAudioBuffers = true
            self.bands = outBands
            self.rtaBandDb = outRTADb
            self.rtaPeakHoldDb = outPeakHoldDb
            self.peakLevel = maxVal
            self.leftLevel = outLeft
            self.rightLevel = outRight
            self.meterPeakDbFS = outPeakDb
            self.meterRmsDbFS = outRmsDb
            self.momentaryLUFS = momentaryLufsVal
            self.shortTermLUFS = shortTermLufsVal
            self.clipDetected = outClip
        }
    }
}
