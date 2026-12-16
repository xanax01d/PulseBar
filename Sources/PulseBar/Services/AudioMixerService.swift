import AppKit
import AudioToolbox
import CoreAudio
import Foundation

struct MixerChannel: Identifiable {
    let id: String
    let name: String
    let icon: String
    var volume: Double // 0.0 ... 1.0
    var isMuted: Bool
}

struct MixerSnapshot {
    var channels: [MixerChannel] = []
    var isVoiceDuckingActive: Bool = false
}

final class AudioMixerService {
    static let didChangeNotification = Notification.Name("PulseBarAudioMixerDidChange")
    static let voiceDuckingDefaultsKey = "pulsebar.mixer.voiceDucking"

    private let queue = DispatchQueue(label: "com.pulsebar.mixer", qos: .utility)
    private let stateLock = NSLock()
    private var preMuteVolumes: [String: Double] = [:]
    private var preDuckVolumes: [String: Double] = [:]

    private var lastAppWriteDates: [String: Date] = [:]
    private var pendingAppWorkItems: [String: DispatchWorkItem] = [:]
    private let appWriteThrottleInterval: TimeInterval = 0.08

    private var observedOutputDeviceID: AudioDeviceID = 0
    private var observedInputDeviceID: AudioDeviceID = 0
    private var systemListenerBlock: AudioObjectPropertyListenerBlock?
    private var outputDeviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var inputDeviceListenerBlock: AudioObjectPropertyListenerBlock?

    var onExternalChange: (() -> Void)?

    init() {
        setupCoreAudioListeners()
    }

    deinit {
        teardownCoreAudioListeners()
    }

    func fetchSnapshot(completion: @escaping (MixerSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            var channels: [MixerChannel] = []

            let master = self.readDeviceVolume(isInput: false)
            channels.append(MixerChannel(
                id: "master",
                name: "SYS",
                icon: master.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                volume: master.volume,
                isMuted: master.muted
            ))

            let mic = self.readDeviceVolume(isInput: true)
            channels.append(MixerChannel(
                id: "mic",
                name: "MIC",
                icon: mic.muted ? "mic.slash.fill" : "mic.fill",
                volume: mic.volume,
                isMuted: mic.muted
            ))

            let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
            var spotifyVol: Double? = nil
            var appleMusicVol: Double? = nil

            if runningIDs.contains("com.spotify.client") {
                spotifyVol = self.readAppVolume(app: "Spotify") ?? 0.7
            }
            if runningIDs.contains("com.apple.Music") {
                appleMusicVol = self.readAppVolume(app: "Music") ?? 0.7
            }

            let duckingEnabled = UserDefaults.standard.bool(forKey: Self.voiceDuckingDefaultsKey)
            let micActive = duckingEnabled && !mic.muted && self.isInputDeviceRunning()
            self.applyVoiceDuckingIfNeeded(
                active: micActive,
                spotifyVol: &spotifyVol,
                appleMusicVol: &appleMusicVol
            )

            if let spVol = spotifyVol {
                channels.append(MixerChannel(
                    id: "spotify",
                    name: "SPOTIFY",
                    icon: spVol <= 0.01 ? "speaker.slash.fill" : "music.note",
                    volume: spVol,
                    isMuted: spVol <= 0.01
                ))
            }

            if let amVol = appleMusicVol {
                channels.append(MixerChannel(
                    id: "music",
                    name: "MUSIC",
                    icon: amVol <= 0.01 ? "speaker.slash.fill" : "music.quarternote.3",
                    volume: amVol,
                    isMuted: amVol <= 0.01
                ))
            }

            DispatchQueue.main.async {
                completion(MixerSnapshot(channels: channels, isVoiceDuckingActive: micActive))
            }
        }
    }

    func setVolume(channelID: String, volume: Double) {
        let clamped = min(1.0, max(0.0, volume))
        if clamped > 0.01 {
            stateLock.lock()
            preMuteVolumes[channelID] = clamped
            stateLock.unlock()
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            switch channelID {
            case "master":
                self.writeDeviceVolume(isInput: false, volume: clamped)
            case "mic":
                self.writeDeviceVolume(isInput: true, volume: clamped)
            case "spotify":
                self.scheduleThrottledAppWrite(channelID: "spotify", app: "Spotify", volume: clamped)
            case "music":
                self.scheduleThrottledAppWrite(channelID: "music", app: "Music", volume: clamped)
            default:
                break
            }
        }
    }

    func toggleMute(channelID: String, currentMuted: Bool) {
        queue.async { [weak self] in
            guard let self = self else { return }
            switch channelID {
            case "master":
                self.toggleDeviceMute(isInput: false, channelID: channelID, currentMuted: currentMuted)
            case "mic":
                self.toggleDeviceMute(isInput: true, channelID: channelID, currentMuted: currentMuted)
            case "spotify":
                self.toggleAppMute(app: "Spotify", channelID: channelID, currentMuted: currentMuted)
            case "music":
                self.toggleAppMute(app: "Music", channelID: channelID, currentMuted: currentMuted)
            default:
                break
            }
        }
    }

    private func toggleDeviceMute(isInput: Bool, channelID: String, currentMuted: Bool) {
        if !currentMuted {
            let current = readDeviceVolume(isInput: isInput).volume
            if current > 0.01 {
                stateLock.lock()
                preMuteVolumes[channelID] = current
                stateLock.unlock()
            }
            writeDeviceMute(isInput: isInput, muted: true)
        } else {
            writeDeviceMute(isInput: isInput, muted: false)
            let current = readDeviceVolume(isInput: isInput).volume
            if current <= 0.01 {
                stateLock.lock()
                let saved = preMuteVolumes[channelID]
                stateLock.unlock()
                let restore = (saved ?? 0.7) > 0.05 ? (saved ?? 0.7) : 0.7
                writeDeviceVolume(isInput: isInput, volume: restore)
            }
        }
    }

    private func toggleAppMute(app: String, channelID: String, currentMuted: Bool) {
        if !currentMuted {
            if let current = readAppVolume(app: app), current > 0.01 {
                stateLock.lock()
                preMuteVolumes[channelID] = current
                stateLock.unlock()
            }
            writeAppVolume(app: app, volume: 0.0)
        } else {
            stateLock.lock()
            let saved = preMuteVolumes[channelID]
            stateLock.unlock()
            let restore = (saved ?? 0.7) > 0.05 ? (saved ?? 0.7) : 0.7
            writeAppVolume(app: app, volume: restore)
        }
    }

    private func scheduleThrottledAppWrite(channelID: String, app: String, volume: Double) {
        pendingAppWorkItems[channelID]?.cancel()
        let now = Date()
        let lastWrite = lastAppWriteDates[channelID] ?? .distantPast
        let elapsed = now.timeIntervalSince(lastWrite)

        if elapsed >= appWriteThrottleInterval {
            lastAppWriteDates[channelID] = now
            writeAppVolume(app: app, volume: volume)
        } else {
            let delay = appWriteThrottleInterval - elapsed
            let item = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.lastAppWriteDates[channelID] = Date()
                self.writeAppVolume(app: app, volume: volume)
            }
            pendingAppWorkItems[channelID] = item
            queue.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    private func applyVoiceDuckingIfNeeded(
        active: Bool,
        spotifyVol: inout Double?,
        appleMusicVol: inout Double?
    ) {
        let duckTarget = 0.20
        stateLock.lock()
        if active {
            if let sp = spotifyVol, sp > duckTarget + 0.02, preDuckVolumes["spotify"] == nil {
                preDuckVolumes["spotify"] = sp
                stateLock.unlock()
                writeAppVolume(app: "Spotify", volume: duckTarget)
                spotifyVol = duckTarget
                stateLock.lock()
            }
            if let am = appleMusicVol, am > duckTarget + 0.02, preDuckVolumes["music"] == nil {
                preDuckVolumes["music"] = am
                stateLock.unlock()
                writeAppVolume(app: "Music", volume: duckTarget)
                appleMusicVol = duckTarget
                stateLock.lock()
            }
            stateLock.unlock()
        } else {
            let savedSpotify = preDuckVolumes.removeValue(forKey: "spotify")
            let savedMusic = preDuckVolumes.removeValue(forKey: "music")
            stateLock.unlock()

            if let restoreSp = savedSpotify, spotifyVol != nil {
                writeAppVolume(app: "Spotify", volume: restoreSp)
                spotifyVol = restoreSp
            }
            if let restoreAm = savedMusic, appleMusicVol != nil {
                writeAppVolume(app: "Music", volume: restoreAm)
                appleMusicVol = restoreAm
            }
        }
    }

    // MARK: - CoreAudio Property Listeners

    private func setupCoreAudioListeners() {
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self = self else { return }
            self.queue.async {
                self.refreshDeviceListeners()
            }
            self.notifyExternalChange()
        }
        systemListenerBlock = block

        for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
            var addr = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            AudioObjectAddPropertyListenerBlock(systemObj, &addr, queue, block)
        }

        queue.async { [weak self] in
            self?.refreshDeviceListeners()
        }
    }

    private func refreshDeviceListeners() {
        let outID = defaultDeviceID(isInput: false)
        if outID != observedOutputDeviceID {
            removeDeviceListeners(deviceID: observedOutputDeviceID, isInput: false, block: outputDeviceListenerBlock)
            observedOutputDeviceID = outID
            if outID != 0 {
                let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                    self?.notifyExternalChange()
                }
                outputDeviceListenerBlock = block
                addDeviceListeners(deviceID: outID, isInput: false, block: block)
            }
        }

        let inID = defaultDeviceID(isInput: true)
        if inID != observedInputDeviceID {
            removeDeviceListeners(deviceID: observedInputDeviceID, isInput: true, block: inputDeviceListenerBlock)
            observedInputDeviceID = inID
            if inID != 0 {
                let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                    self?.notifyExternalChange()
                }
                inputDeviceListenerBlock = block
                addDeviceListeners(deviceID: inID, isInput: true, block: block)
            }
        }
    }

    private func addDeviceListeners(deviceID: AudioDeviceID, isInput: Bool, block: @escaping AudioObjectPropertyListenerBlock) {
        let scope = isInput ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput
        let selectors: [AudioObjectPropertySelector] = [
            kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            kAudioDevicePropertyVolumeScalar,
            kAudioDevicePropertyMute
        ]
        for selector in selectors {
            var addr = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: scope,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectHasProperty(deviceID, &addr) {
                AudioObjectAddPropertyListenerBlock(deviceID, &addr, queue, block)
            }
        }
    }

    private func removeDeviceListeners(deviceID: AudioDeviceID, isInput: Bool, block: AudioObjectPropertyListenerBlock?) {
        guard deviceID != 0, let block = block else { return }
        let scope = isInput ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput
        let selectors: [AudioObjectPropertySelector] = [
            kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            kAudioDevicePropertyVolumeScalar,
            kAudioDevicePropertyMute
        ]
        for selector in selectors {
            var addr = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: scope,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectHasProperty(deviceID, &addr) {
                AudioObjectRemovePropertyListenerBlock(deviceID, &addr, queue, block)
            }
        }
    }

    private func teardownCoreAudioListeners() {
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        if let block = systemListenerBlock {
            for selector in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
                var addr = AudioObjectPropertyAddress(
                    mSelector: selector,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                AudioObjectRemovePropertyListenerBlock(systemObj, &addr, queue, block)
            }
        }
        removeDeviceListeners(deviceID: observedOutputDeviceID, isInput: false, block: outputDeviceListenerBlock)
        removeDeviceListeners(deviceID: observedInputDeviceID, isInput: true, block: inputDeviceListenerBlock)
    }

    private func notifyExternalChange() {
        DispatchQueue.main.async { [weak self] in
            NotificationCenter.default.post(name: Self.didChangeNotification, object: nil)
            self?.onExternalChange?()
        }
    }

    // MARK: - CoreAudio Read / Write

    private func defaultDeviceID(isInput: Bool) -> AudioDeviceID {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: isInput ? kAudioHardwarePropertyDefaultInputDevice : kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID)
        return deviceID
    }

    private func isInputDeviceRunning() -> Bool {
        let deviceID = defaultDeviceID(isInput: true)
        guard deviceID != 0 else { return false }
        var isRunning: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectHasProperty(deviceID, &addr) else { return false }
        AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &isRunning)
        return isRunning != 0
    }

    private func readDeviceVolume(isInput: Bool) -> (volume: Double, muted: Bool) {
        let deviceID = defaultDeviceID(isInput: isInput)
        guard deviceID != 0 else { return (0.5, false) }
        let scope = isInput ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput

        var vol: Float32 = 0.5
        var volSize = UInt32(MemoryLayout<Float32>.size)

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr),
           AudioObjectGetPropertyData(deviceID, &virtualAddr, 0, nil, &volSize, &vol) == noErr {
            // got virtual main volume
        } else {
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: scope,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &vol) != noErr {
                volAddr.mElement = 1
                AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &volSize, &vol)
            }
        }

        var muted: UInt32 = 0
        var muteSize = UInt32(MemoryLayout<UInt32>.size)
        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &muteSize, &muted)

        return (Double(vol), muted != 0)
    }

    private func writeDeviceVolume(isInput: Bool, volume: Double) {
        let deviceID = defaultDeviceID(isInput: isInput)
        guard deviceID != 0 else { return }
        let scope = isInput ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput

        var vol = Float32(volume)
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr) {
            AudioObjectSetPropertyData(deviceID, &virtualAddr, 0, nil, size, &vol)
        } else {
            var setSuccess = false
            for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
                var addr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: scope,
                    mElement: element
                )
                if AudioObjectHasProperty(deviceID, &addr) {
                    if AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &vol) == noErr {
                        setSuccess = true
                    }
                }
            }
            if !setSuccess && !isInput {
                let pct = Int((volume * 100.0).rounded())
                var err: NSDictionary?
                _ = NSAppleScript(source: "set volume output volume \(pct)")?.executeAndReturnError(&err)
            }
        }

        if volume > 0.01 {
            writeDeviceMute(isInput: isInput, muted: false)
        }
    }

    private func writeDeviceMute(isInput: Bool, muted: Bool) {
        let deviceID = defaultDeviceID(isInput: isInput)
        guard deviceID != 0 else { return }
        let scope = isInput ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput

        var val: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &addr) {
            AudioObjectSetPropertyData(deviceID, &addr, 0, nil, size, &val)
        }
    }

    private func readAppVolume(app: String) -> Double? {
        let script = """
        tell application "\(app)"
            return (sound volume as integer) as string
        end tell
        """
        var err: NSDictionary?
        guard let sc = NSAppleScript(source: script) else { return nil }
        let desc = sc.executeAndReturnError(&err)
        if let err = err, err.count > 0 { return nil }
        if let str = desc.stringValue, let val = Double(str) {
            return min(1.0, max(0.0, val / 100.0))
        }
        return min(1.0, max(0.0, Double(desc.int32Value) / 100.0))
    }

    private func writeAppVolume(app: String, volume: Double) {
        let intVol = Int((volume * 100.0).rounded())
        let script = """
        tell application "\(app)"
            set sound volume to \(intVol)
        end tell
        """
        var err: NSDictionary?
        _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
    }
}
