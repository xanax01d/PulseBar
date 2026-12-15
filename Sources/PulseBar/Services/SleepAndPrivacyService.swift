import AppKit
import CoreAudio
import CoreMediaIO
import Foundation

struct PrivacySnapshot {
    var micActive: Bool = false
    var cameraActive: Bool = false

    var anyActive: Bool {
        micActive || cameraActive
    }
}

final class SleepAndPrivacyService: ObservableObject {
    @Published var privacy = PrivacySnapshot()
    @Published var sleepTargetDate: Date? = nil
    @Published var remainingSeconds: Int = 0

    private let queue = DispatchQueue(label: "com.pulsebar.sleepprivacy", qos: .utility)

    func startSleepTimer(minutes: Int) {
        sleepTargetDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        remainingSeconds = minutes * 60
    }

    func cancelSleepTimer() {
        sleepTargetDate = nil
        remainingSeconds = 0
    }

    func tick() {
        if let target = sleepTargetDate {
            let left = Int(ceil(target.timeIntervalSinceNow))
            if left <= 0 {
                sleepTargetDate = nil
                remainingSeconds = 0
                triggerSystemSleep()
            } else {
                remainingSeconds = left
            }
        }

        queue.async { [weak self] in
            let mic = Self.isAnyInputDeviceRunning()
            let cam = Self.isAnyCameraRunning()
            DispatchQueue.main.async {
                self?.privacy = PrivacySnapshot(micActive: mic, cameraActive: cam)
            }
        }
    }

    func formattedRemaining() -> String {
        let mins = remainingSeconds / 60
        let secs = remainingSeconds % 60
        return String(format: "%02d:%02d", mins, secs)
    }

    private func triggerSystemSleep() {
        DispatchQueue.global(qos: .userInitiated).async {
            let script = """
            tell application "Finder" to sleep
            """
            var err: NSDictionary?
            _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
        }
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
