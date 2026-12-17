import AppKit
import CoreAudio
import CoreMediaIO
import Foundation
import IOKit.pwr_mgt

enum SleepTimerAction: String, CaseIterable {
    case sleep = "Сон"
    case display = "Экран"
    case lock = "Лок"
}

struct PrivacySnapshot {
    var micActive: Bool = false
    var cameraActive: Bool = false

    var anyActive: Bool {
        micActive || cameraActive
    }
}

final class SleepAndPrivacyService: ObservableObject {
    static let privacyModeDefaultsKey = "pulsebar.privacyScreenShareMode"
    static let privacyModeDidChangeNotification = Notification.Name("pulsebar.privacyModeDidChange")

    static var isPrivacyScreenShareEnabled: Bool {
        UserDefaults.standard.bool(forKey: privacyModeDefaultsKey)
    }

    @Published var privacy = PrivacySnapshot()
    @Published var sleepTargetDate: Date? = nil
    @Published var remainingSeconds: Int = 0
    @Published var isCaffeinated: Bool = false
    @Published var selectedAction: SleepTimerAction = .sleep
    @Published var isMicMuted: Bool = false
    @Published var isPrivacyMode: Bool = UserDefaults.standard.bool(forKey: privacyModeDefaultsKey) {
        didSet {
            guard oldValue != isPrivacyMode else { return }
            UserDefaults.standard.set(isPrivacyMode, forKey: Self.privacyModeDefaultsKey)
            NotificationCenter.default.post(
                name: Self.privacyModeDidChangeNotification,
                object: nil,
                userInfo: ["isPrivacyMode": isPrivacyMode]
            )
        }
    }

    private let queue = DispatchQueue(label: "com.pulsebar.sleepprivacy", qos: .utility)
    private var assertionID: IOPMAssertionID = 0
    private var savedInputVolume: Float32 = 1.0

    deinit {
        if isCaffeinated {
            IOPMAssertionRelease(assertionID)
        }
    }

    func togglePrivacyMode() {
        isPrivacyMode.toggle()
    }

    func setPrivacyMode(_ enabled: Bool) {
        isPrivacyMode = enabled
    }

    func toggleCaffeinate() {
        if isCaffeinated {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            isCaffeinated = false
        } else {
            var newID: IOPMAssertionID = 0
            let reason = "PulseBar Keep-Awake" as CFString
            let err = IOPMAssertionCreateWithName(
                kIOPMAssertionTypeNoDisplaySleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                reason,
                &newID
            )
            if err == kIOReturnSuccess {
                assertionID = newID
                isCaffeinated = true
            }
        }
    }

    func cycleTimerAction() {
        let all = SleepTimerAction.allCases
        if let idx = all.firstIndex(of: selectedAction) {
            selectedAction = all[(idx + 1) % all.count]
        }
    }

    func startSleepTimer(minutes: Int) {
        sleepTargetDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        remainingSeconds = minutes * 60
    }

    func addMinutes(_ minutes: Int) {
        if let target = sleepTargetDate {
            let newTarget = target.addingTimeInterval(TimeInterval(minutes * 60))
            sleepTargetDate = newTarget
            remainingSeconds = max(0, Int(ceil(newTarget.timeIntervalSinceNow)))
        } else {
            startSleepTimer(minutes: minutes)
        }
    }

    func cancelSleepTimer() {
        sleepTargetDate = nil
        remainingSeconds = 0
    }

    func toggleMicMute() {
        guard let devID = Self.defaultInputDeviceID() else { return }

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var isSettable: DarwinBoolean = false
        if AudioObjectHasProperty(devID, &muteAddr),
           AudioObjectIsPropertySettable(devID, &muteAddr, &isSettable) == noErr,
           isSettable.boolValue {
            var muted: UInt32 = isMicMuted ? 0 : 1
            let size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectSetPropertyData(devID, &muteAddr, 0, nil, size, &muted) == noErr {
                isMicMuted = (muted != 0)
                return
            }
        }

        // Fallback: scalar volume 0 <-> previous
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var volSettable: DarwinBoolean = false
        if AudioObjectHasProperty(devID, &volAddr),
           AudioObjectIsPropertySettable(devID, &volAddr, &volSettable) == noErr,
           volSettable.boolValue {
            var currentVol: Float32 = 1.0
            var size = UInt32(MemoryLayout<Float32>.size)
            AudioObjectGetPropertyData(devID, &volAddr, 0, nil, &size, &currentVol)
            if isMicMuted {
                var restore = savedInputVolume > 0.05 ? savedInputVolume : 1.0
                if AudioObjectSetPropertyData(devID, &volAddr, 0, nil, size, &restore) == noErr {
                    isMicMuted = false
                }
            } else {
                if currentVol > 0.01 { savedInputVolume = currentVol }
                var zero: Float32 = 0.0
                if AudioObjectSetPropertyData(devID, &volAddr, 0, nil, size, &zero) == noErr {
                    isMicMuted = true
                }
            }
        }
    }

    func tick() {
        if let target = sleepTargetDate {
            let left = Int(ceil(target.timeIntervalSinceNow))
            if left <= 0 {
                let action = selectedAction
                sleepTargetDate = nil
                remainingSeconds = 0
                triggerTimerAction(action)
            } else {
                remainingSeconds = left
            }
        }

        queue.async { [weak self] in
            let mic = Self.isAnyInputDeviceRunning()
            let cam = Self.isAnyCameraRunning()
            let muted = Self.readDefaultInputMuted()
            DispatchQueue.main.async {
                self?.privacy = PrivacySnapshot(micActive: mic, cameraActive: cam)
                if let muted = muted {
                    self?.isMicMuted = muted
                }
            }
        }
    }

    func formattedRemaining() -> String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private func triggerTimerAction(_ action: SleepTimerAction) {
        DispatchQueue.global(qos: .userInitiated).async {
            switch action {
            case .sleep:
                Self.runCommand("/usr/bin/pmset", args: ["sleepnow"])
            case .display:
                Self.runCommand("/usr/bin/pmset", args: ["displaysleepnow"])
            case .lock:
                let cgSession = "/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession"
                if FileManager.default.isExecutableFile(atPath: cgSession) {
                    Self.runCommand(cgSession, args: ["-suspend"])
                } else {
                    let script = """
                    tell application "System Events" to keystroke "q" using {control down, command down}
                    """
                    var err: NSDictionary?
                    _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
                }
            }
        }
    }

    private static func runCommand(_ path: String, args: [String]) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = args
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        try? proc.run()
        proc.waitUntilExit()
    }

    private static func defaultInputDeviceID() -> AudioDeviceID? {
        var devID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &devID) == noErr,
              devID != 0 else {
            return nil
        }
        return devID
    }

    private static func readDefaultInputMuted() -> Bool? {
        guard let devID = defaultInputDeviceID() else { return nil }
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(devID, &muteAddr) {
            var muted: UInt32 = 0
            var size = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(devID, &muteAddr, 0, nil, &size, &muted) == noErr {
                return muted != 0
            }
        }
        var volAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(devID, &volAddr) {
            var vol: Float32 = 1.0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(devID, &volAddr, 0, nil, &size, &vol) == noErr {
                return vol <= 0.01
            }
        }
        return nil
    }

    private static func isAnyInputDeviceRunning() -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size) == noErr else {
            return false
        }
        let count = Int(size) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &ids) == noErr else {
            return false
        }

        for id in ids {
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            if AudioObjectGetPropertyDataSize(id, &streamAddr, 0, nil, &streamSize) != noErr || streamSize == 0 {
                continue
            }

            // Ignore our own aggregate tap if any
            var nameAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceNameCFString,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var cfName: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            if AudioObjectGetPropertyData(id, &nameAddr, 0, nil, &nameSize, &cfName) == noErr,
               let name = cfName?.takeRetainedValue() as String?,
               name.contains("PulseBar") {
                continue
            }

            var running: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.size)
            var runAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectGetPropertyData(id, &runAddr, 0, nil, &runSize, &running) == noErr, running != 0 {
                return true
            }
        }
        return false
    }

    private static func isAnyCameraRunning() -> Bool {
        var addr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, &size) == noErr, size > 0 else {
            return false
        }
        let count = Int(size) / MemoryLayout<CMIODeviceID>.size
        var ids = [CMIODeviceID](repeating: 0, count: count)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &addr, 0, nil, size, &used, &ids) == noErr else {
            return false
        }

        for id in ids {
            var run: UInt32 = 0
            var runUsed: UInt32 = 0
            var runAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            if CMIOObjectGetPropertyData(id, &runAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &runUsed, &run) == noErr, run != 0 {
                return true
            }
        }
        return false
    }
}
