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
    @Published var peakLevel: Float = 0
    @Published var meterPeakDbFS: Float = -60.0
    @Published var meterRmsDbFS: Float = -60.0
    @Published var momentaryLUFS: Float = -60.0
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
    private var smoothedBands: [Float]
    private var smoothedRTADb: [Float]
    private var lufsEnergyRing: [Float] = []
    private var smoothedPeakDb: Float = -60.0
    private var smoothedRmsDb: Float = -60.0
    private var sampleBuffer: [Float] = []
    private var decayTimer: Timer?
    private var lastAudioTime: TimeInterval = 0

    init() {
        window = [Float](repeating: 0, count: 2048)
        vDSP_blkman_window(&window, vDSP_Length(2048), 0)
        var wSum: Float = 0
        vDSP_sve(window, 1, &wSum, vDSP_Length(2048))
        coherentGainHalf = max(1.0, wSum * 0.5)
        var wSq: Float = 0
        vDSP_svesq(window, 1, &wSq, vDSP_Length(2048))
        windowSqSum = max(1.0, wSq)
        smoothedBands = Array(repeating: 0, count: 28)
        smoothedRTADb = Array(repeating: -90, count: 28)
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
        sampleBuffer.removeAll(keepingCapacity: true)
        let tap = PulseSystemAudioTap()
        let ok = tap.start { [weak self] ptr, frameCount, channels in
            self?.appendSamples(ptr, frameCount: Int(frameCount), stride: Int(channels))
        }
        if ok {
            let sr = Float(tap.sampleRate)
            activeSampleRate = sr > 8000 ? sr : 48000.0
            systemTap = tap
            isCapturing = true
            lastAudioTime = Date.timeIntervalSinceReferenceDate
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
        guard now - lastAudioTime > 0.12 else { return }
        guard peakLevel > 0.001 || meterPeakDbFS > -59.5 || momentaryLUFS > -59.5 else { return }

        var maxVal: Float = 0
        for i in 0..<bandCount {
            smoothedBands[i] *= 0.65
            if smoothedBands[i] < 0.002 { smoothedBands[i] = 0 }
            smoothedRTADb[i] = max(-90.0, smoothedRTADb[i] - 4.5)
            if smoothedBands[i] > maxVal { maxVal = smoothedBands[i] }
        }
        lufsEnergyRing.removeAll(keepingCapacity: true)
        smoothedPeakDb = max(-90.0, smoothedPeakDb - 4.5)
        smoothedRmsDb = max(-90.0, smoothedRmsDb - 4.5)
        let nextLufs = max(-90.0, momentaryLUFS - 4.5)

        bands = smoothedBands
        rtaBandDb = smoothedRTADb
        peakLevel = maxVal
        meterPeakDbFS = smoothedPeakDb
        meterRmsDbFS = smoothedRmsDb
        momentaryLUFS = nextLufs
    }

    private func appendSamples(_ ptr: UnsafePointer<Float>, frameCount: Int, stride: Int) {
        guard frameCount > 0 else { return }
        lastAudioTime = Date.timeIntervalSinceReferenceDate
        for i in 0..<frameCount {
            sampleBuffer.append(ptr[i * stride])
        }
        while sampleBuffer.count >= fftSize {
            let chunk = Array(sampleBuffer.prefix(fftSize))
            sampleBuffer.removeFirst(hopSize)
            computeFFT(chunk)
        }
    }

    private func computeFFT(_ samples: [Float]) {
        guard let setup = fftSetup else { return }

        // True digital peak & RMS (0 dB gain)
        var samplePeak: Float = 0
        vDSP_maxmgv(samples, 1, &samplePeak, vDSP_Length(fftSize))
        let rawPeakDb = 20.0 * log10f(max(1e-4, samplePeak))

        var rmsVal: Float = 0
        vDSP_rmsqv(samples, 1, &rmsVal, vDSP_Length(fftSize))
        let rawRmsDb = 20.0 * log10f(max(1e-4, rmsVal))

        // Apply Blackman window directly (avoid per-window mean subtraction which creates bin-1 leakage on non-integer sine periods)
        var realIn = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(samples, 1, window, 1, &realIn, 1, vDSP_Length(fftSize))

        var imagIn = [Float](repeating: 0, count: fftSize)
        var realOut = [Float](repeating: 0, count: fftSize)
        var imagOut = [Float](repeating: 0, count: fftSize)

        vDSP_DFT_Execute(setup, &realIn, &imagIn, &realOut, &imagOut)

        let nyquistBin = fftSize / 2
        var magnitudes = [Float](repeating: 0, count: nyquistBin)
        realOut.withUnsafeMutableBufferPointer { rBuf in
            imagOut.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(nyquistBin))
            }
        }

        let binHz = activeSampleRate / Float(fftSize)
        let thirdOctaveFactor: Float = powf(2.0, 1.0 / 6.0) // ~1.12246

        var newBands = [Float](repeating: 0, count: bandCount)
        var newRTADb = [Float](repeating: -90, count: bandCount)
        var maxVal: Float = 0
        var kWeightedMeanSquare: Float = 0

        for b in 0..<bandCount {
            let fc = Self.isoCenters[b]
            let fLow = fc / thirdOctaveFactor
            let fHigh = fc * thirdOctaveFactor

            let lo = max(1, min(nyquistBin - 2, Int(floorf(fLow / binHz))))
            let hi = max(lo + 1, min(nyquistBin - 1, Int(ceilf(fHigh / binHz))))

            var peakMag: Float = 0
            var bandPowerSum: Float = 0
            for k in lo..<hi {
                let p = magnitudes[k]
                bandPowerSum += p
                let mag = sqrtf(p)
                if mag > peakMag { peakMag = mag }
            }

            // Exact Parseval band peak amplitude (eliminates inter-bin scalloping loss on 1kHz, etc.)
            let amp = sqrtf(4.0 * bandPowerSum / (Float(fftSize) * windowSqSum))
            let db = max(-90.0, min(0.0, 20.0 * log10f(max(1e-6, amp))))

            // 1) Unity-gain (0 dB) studio RTA raw dBFS with instant attack & PPM release
            let smoothDb = db > smoothedRTADb[b]
                ? db
                : max(-90.0, smoothedRTADb[b] * 0.72 + db * 0.28)
            smoothedRTADb[b] = smoothDb
            newRTADb[b] = smoothDb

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
            newBands[b] = smoothMusic

            if smoothMusic > maxVal { maxVal = smoothMusic }
        }

        // Momentary LUFS over ~400 ms (approx 36 hops at 512/48k)
        lufsEnergyRing.append(kWeightedMeanSquare)
        if lufsEnergyRing.count > 36 {
            lufsEnergyRing.removeFirst()
        }
        let avgEnergy = lufsEnergyRing.reduce(0, +) / Float(max(1, lufsEnergyRing.count))
        let lufsVal = max(-90.0, min(0.0, -0.691 + 10.0 * log10f(max(1e-7, avgEnergy))))

        smoothedPeakDb = rawPeakDb > smoothedPeakDb
            ? rawPeakDb
            : max(-90.0, smoothedPeakDb * 0.82 + rawPeakDb * 0.18)
        smoothedRmsDb = rawRmsDb > smoothedRmsDb
            ? smoothedRmsDb * 0.25 + rawRmsDb * 0.75
            : max(-90.0, smoothedRmsDb * 0.85 + rawRmsDb * 0.15)

        let outPeakDb = smoothedPeakDb
        let outRmsDb = smoothedRmsDb

        DispatchQueue.main.async {
            self.hasReceivedAudioBuffers = true
            self.bands = newBands
            self.rtaBandDb = newRTADb
            self.peakLevel = maxVal
            self.meterPeakDbFS = outPeakDb
            self.meterRmsDbFS = outRmsDb
            self.momentaryLUFS = lufsVal
        }
    }
}
