import AVFoundation
import Foundation

enum SignalWaveform: String, CaseIterable, Identifiable {
    case sine = "Синус"
    case pink = "Розовый шум"
    case white = "Белый шум"

    var id: String { rawValue }
}

final class SignalGeneratorService: ObservableObject {
    @Published var isRunning: Bool = false
    @Published var waveform: SignalWaveform = .sine {
        didSet { activeWaveform = waveform }
    }
    @Published var frequencyHz: Double = 1000.0 {
        didSet {
            let clamped = min(16000.0, max(20.0, frequencyHz))
            if clamped != frequencyHz {
                frequencyHz = clamped
            }
            activeFrequencyHz = clamped
        }
    }
    @Published var levelDbFS: Double = -18.0 {
        didSet {
            let clamped = min(0.0, max(-60.0, levelDbFS))
            if clamped != levelDbFS {
                levelDbFS = clamped
            }
            activeGain = Float(pow(10.0, clamped / 20.0))
        }
    }

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?

    // Real-time audio thread state (lock-free atomic-friendly scalar copies)
    private var activeWaveform: SignalWaveform = .sine
    private var activeFrequencyHz: Double = 1000.0
    private var activeGain: Float = Float(pow(10.0, -18.0 / 20.0))
    private var phase: Double = 0.0

    // Paul Kellet pink noise filter state
    private var b0: Double = 0.0
    private var b1: Double = 0.0
    private var b2: Double = 0.0
    private var b3: Double = 0.0
    private var b4: Double = 0.0
    private var b5: Double = 0.0
    private var b6: Double = 0.0

    // Fast lock-free xorshift64* PRNG state for audio render thread
    private var rngState: UInt64 = 0x9E37_79B9_7F4A_7C15

    deinit {
        stop()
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

        let audioEngine = AVAudioEngine()
        let outputFormat = audioEngine.outputNode.outputFormat(forBus: 0)
        let sampleRate = outputFormat.sampleRate > 8000 ? outputFormat.sampleRate : 48000.0
        guard let renderFormat = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2) else {
            return
        }

        phase = 0.0
        b0 = 0; b1 = 0; b2 = 0; b3 = 0; b4 = 0; b5 = 0; b6 = 0
        activeWaveform = waveform
        activeFrequencyHz = min(16000.0, max(20.0, frequencyHz))
        activeGain = Float(pow(10.0, min(0.0, max(-60.0, levelDbFS)) / 20.0))

        let twoPi = 2.0 * Double.pi
        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let frames = Int(frameCount)
            let currentWaveform = self.activeWaveform
            let freq = self.activeFrequencyHz
            let gain = self.activeGain
            let phaseInc = twoPi * freq / sampleRate

            for frame in 0..<frames {
                let sample: Float
                switch currentWaveform {
                case .sine:
                    sample = Float(sin(self.phase)) * gain
                    self.phase += phaseInc
                    if self.phase >= twoPi {
                        self.phase -= twoPi
                    }
                case .white:
                    let white = self.nextUniformNoise()
                    sample = Float(white) * gain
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
                    sample = Float(min(1.0, max(-1.0, pink))) * gain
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

        do {
            try audioEngine.start()
            engine = audioEngine
            sourceNode = node
            isRunning = true
        } catch {
            audioEngine.stop()
            engine = nil
            sourceNode = nil
            isRunning = false
        }
    }

    func stop() {
        engine?.stop()
        if let node = sourceNode {
            engine?.detach(node)
        }
        engine = nil
        sourceNode = nil
        isRunning = false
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
