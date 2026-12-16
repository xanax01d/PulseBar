import AppKit
import AudioToolbox
import Foundation

enum PulseFeedbackMode: String, CaseIterable, Codable {
    case hapticOnly = "Только Haptic"
    case both = "Haptic + звук"
    case soundOnly = "Только звук"
    case off = "Выкл"
}

final class PulseFeedbackService {
    static let shared = PulseFeedbackService()

    var mode: PulseFeedbackMode = .hapticOnly
    private var tapSoundID: SystemSoundID = 0
    private var swipeSoundID: SystemSoundID = 0

    private init() {
        let tinkURL = URL(fileURLWithPath: "/System/Library/Sounds/Tink.aiff") as CFURL
        AudioServicesCreateSystemSoundID(tinkURL, &tapSoundID)

        let popURL = URL(fileURLWithPath: "/System/Library/Sounds/Pop.aiff") as CFURL
        AudioServicesCreateSystemSoundID(popURL, &swipeSoundID)
    }

    deinit {
        if tapSoundID != 0 { AudioServicesDisposeSystemSoundID(tapSoundID) }
        if swipeSoundID != 0 { AudioServicesDisposeSystemSoundID(swipeSoundID) }
    }

    func playTap() {
        guard mode != .off else { return }
        if mode == .both || mode == .hapticOnly {
            PulseHapticBridge.actuateTap()
        }
        if (mode == .both || mode == .soundOnly) && tapSoundID != 0 {
            AudioServicesPlaySystemSound(tapSoundID)
        }
    }

    func playSwipe() {
        guard mode != .off else { return }
        if mode == .both || mode == .hapticOnly {
            PulseHapticBridge.actuateSwipe()
        }
        if (mode == .both || mode == .soundOnly) && swipeSoundID != 0 {
            AudioServicesPlaySystemSound(swipeSoundID)
        }
    }

    func playPurr() {
        guard mode != .off else { return }
        if mode == .both || mode == .hapticOnly {
            PulseHapticBridge.actuatePurr()
        }
        if mode == .soundOnly && tapSoundID != 0 {
            AudioServicesPlaySystemSound(tapSoundID)
        }
    }
}
