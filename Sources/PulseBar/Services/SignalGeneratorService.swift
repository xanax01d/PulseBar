import AVFoundation
import Foundation
import os.lock

enum SignalWaveform: String, CaseIterable, Identifiable {
    case sine = "Синус"
    case pink = "Розовый шум"
    case white = "Белый шум"

    var id: String { rawValue }
}

private struct SignalRenderParams {
    var waveform: SignalWaveform
    var frequencyHz: Double
    var gain: Float
}

final class SignalGeneratorService: ObservableObject {
    @Published var isRunning: Bool = false

    private var _waveform: SignalWaveform = .sine
    var waveform: SignalWaveform {
        get { _waveform }
        set {
            guard newValue != _waveform else { return }
            objectWillChange.send()
            _waveform = newValue
            updateRenderParams { $0.waveform = newValue }
        }
    }

    private var _frequencyHz: Double = 1000.0
    var frequencyHz: Double {
        get { _frequencyHz }
        set {
            let clamped = min(16000.0, max(20.0, newValue))
            guard clamped != _frequencyHz else { return }
            objectWillChange.send()
            _frequencyHz = clamped
            updateRenderParams { $0.frequencyHz = clamped }
        }
    }

    private var _levelDbFS: Double = -18.0
    var levelDbFS: Double {
        get { _levelDbFS }
        set {
            let clamped = min(0.0, max(-60.0, newValue))
            guard clamped != _levelDbFS else { return }
            objectWillChange.send()
            _levelDbFS = clamped
            let gain = Float(pow(10.0, clamped / 20.0))
            updateRenderParams { $0.gain = gain }
        }
    }

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private var configChangeObserver: NSObjectProtocol?

    // Synchronized parameter snapshot shared between main thread and audio render thread
    private let paramsLock: UnsafeMutablePointer<os_unfair_lock_s>
    private var renderParams = SignalRenderParams(
        waveform: .sine,
        frequencyHz: 1000.0,
        gain: Float(pow(10.0, -18.0 / 20.0))
    )

    // Audio render thread-only DSP state
    private var phase: Double = 0.0
    private var b0: Double = 0.0
    private var b1: Double = 0.0
    private var b2: Double = 0.0
    private var b3: Double = 0.0
    private var b4: Double = 0.0
    private var b5: Double = 0.0
    private var b6: Double = 0.0
    private var rngState: UInt64 = 0x9E37_79B9_7F4A_7C15

    init() {
        paramsLock = UnsafeMutablePointer<os_unfair_lock_s>.allocate(capacity: 1)
        paramsLock.initialize(to: os_unfair_lock_s())
    }

    deinit {
        stop()
        paramsLock.deinitialize(count: 1)
        paramsLock.deallocate()
    }

    func toggle() {
        if isRunning {
            stop()
        } else {
            start()
        }
    }

    func start() {
        guard !isRunning else { return }
        startEngineGraph()
    }

    private func startEngineGraph() {
        teardownEngineOnly()

        let audioEngine = AVAudioEngine()
        let outputFormat = audioEngine.outputNode.outputFormat(forBus: 0)
        let sampleRate = outputFormat.sampleRate > 8000 ? outputFormat.sampleRate : 48000.0
        guard let renderFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            isRunning = false
            return
        }

        phase = 0.0
        b0 = 0; b1 = 0; b2 = 0; b3 = 0; b4 = 0; b5 = 0; b6 = 0

        let clampedFreq = min(16000.0, max(20.0, _frequencyHz))
        let clampedDb = min(0.0, max(-60.0, _levelDbFS))
        let gain = Float(pow(10.0, clampedDb / 20.0))
        updateRenderParams { params in
            params.waveform = _waveform
            params.frequencyHz = clampedFreq
            params.gain = gain
        }

        let twoPi = 2.0 * Double.pi
        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let params = self.readRenderParams()
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let frames = Int(frameCount)
            let phaseInc = twoPi * params.frequencyHz / sampleRate

            for frame in 0..<frames {
                let sample: Float
                switch params.waveform {
                case .sine:
                    sample = Float(sin(self.phase)) * params.gain
                    self.phase += phaseInc
                    if self.phase >= twoPi {
                        self.phase -= twoPi
                    }
                case .white:
                    let white = self.nextUniformNoise()
                    sample = Float(white) * params.gain
                case .pink:
                    let white = self.nextUniformNoise()
                    self.b0 = 0.99886 * self.b0 + white * 0.0555179
                    self.b1 = 0.99332 * self.b1 + white * 0.0750759
                    self.b2 = 0.96900 * self.b2 + white * 0.1538520
                    self.b3 = 0.86650 * self.b3 + white * 0.3104856
                    self.b4 = 0.55000 * self.b4 + white * 0.5329522
                    self.b5 = -0.7616 * self.b5 - white * 0.0168980
                    let pink = (self.b0 + self.b1 + self.b2 + self.b3 + self.b4 + self.b5 + self.b6 + white * 0.5362) * 0.11
                    self.b6 = white * 0.115926
                    sample = Float(min(1.0, max(-1.0, pink))) * params.gain
                }

                for buf in abl {
                    guard let ptr = buf.mData?.assumingMemoryBound(to: Float.self) else { continue }
                    ptr[frame] = sample
                }
            }
            return noErr
        }

        audioEngine.attach(node)
        audioEngine.connect(node, to: audioEngine.mainMixerNode, format: renderFormat)

        configChangeObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: audioEngine,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, self.isRunning else { return }
            self.startEngineGraph()
        }

        do {
            try audioEngine.start()
            engine = audioEngine
            sourceNode = node
            isRunning = true
        } catch {
            teardownEngineOnly()
            isRunning = false
        }
    }

    func stop() {
        teardownEngineOnly()
        isRunning = false
    }

    private func teardownEngineOnly() {
        if let obs = configChangeObserver {
            NotificationCenter.default.removeObserver(obs)
            configChangeObserver = nil
        }
        engine?.stop()
        if let node = sourceNode {
            engine?.detach(node)
        }
        engine = nil
        sourceNode = nil
    }

    private func updateRenderParams(_ mutate: (inout SignalRenderParams) -> Void) {
        os_unfair_lock_lock(paramsLock)
        mutate(&renderParams)
        os_unfair_lock_unlock(paramsLock)
    }

    @inline(__always)
    private func readRenderParams() -> SignalRenderParams {
        os_unfair_lock_lock(paramsLock)
        let copy = renderParams
        os_unfair_lock_unlock(paramsLock)
        return copy
    }

    @inline(__always)
    private func nextUniformNoise() -> Double {
        var x = rngState
        x ^= x >> 12
        x ^= x << 25
        x ^= x >> 27
        rngState = x
        let u = Double((x &* 0x2545_F491_4F6C_DD1D) >> 11) * (1.0 / Double(1 << 53))
        return u * 2.0 - 1.0
    }
}
