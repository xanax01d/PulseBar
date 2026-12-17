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
    var subtitle: String? = nil
    var isPlayingAudio: Bool = false
}

struct MixerSnapshot {
    var channels: [MixerChannel] = []
    var isVoiceDuckingActive: Bool = false
    var isAutoPauseActive: Bool = false
}

final class AudioMixerService {
    static let didChangeNotification = Notification.Name("PulseBarAudioMixerDidChange")
    static let voiceDuckingDefaultsKey = "pulsebar.mixer.voiceDucking"
    static let autoPauseOnCallDefaultsKey = "pulsebar.mixer.autoPauseOnCall"
    static let safeVolumeGuardDefaultsKey = "pulsebar.mixer.safeVolumeGuard"
    private static let preDuckVolumesDefaultsKey = "pulsebar.mixer.preDuckVolumes"
    private static let autoPausedPlayersDefaultsKey = "pulsebar.mixer.autoPausedPlayers"
    private static let deviceVolumeProfilesDefaultsKey = "pulsebar.mixer.deviceVolumeProfiles"

    private static let queueKey = DispatchSpecificKey<Bool>()
    private let queue: DispatchQueue = {
        let q = DispatchQueue(label: "com.pulsebar.mixer", qos: .utility)
        q.setSpecific(key: queueKey, value: true)
        return q
    }()

    private let stateLock = NSLock()
    private var preMuteVolumes: [String: Double] = [:]
    private var preDuckVolumes: [String: Double] = [:]
    private var autoPausedPlayers: Set<String> = []
    private var lastKnownVolumes: [String: Double] = [:]

    private var lastAppWriteDates: [String: Date] = [:]
    private var pendingAppWorkItems: [String: DispatchWorkItem] = [:]
    private let appWriteThrottleInterval: TimeInterval = 0.08

    private var observedOutputDeviceID: AudioDeviceID = 0
    private var observedInputDeviceID: AudioDeviceID = 0
    private var systemListenerBlock: AudioObjectPropertyListenerBlock?
    private var outputDeviceListenerBlock: AudioObjectPropertyListenerBlock?
    private var inputDeviceListenerBlock: AudioObjectPropertyListenerBlock?

    var onExternalChange: (() -> Void)?

    private struct BrowserSpec {
        let bundleID: String
        let appName: String
        let shortName: String
        let isSafari: Bool
    }

    private static let supportedBrowsers: [BrowserSpec] = [
        BrowserSpec(bundleID: "com.google.Chrome", appName: "Google Chrome", shortName: "CHR", isSafari: false),
        BrowserSpec(bundleID: "com.apple.Safari", appName: "Safari", shortName: "SAF", isSafari: true),
        BrowserSpec(bundleID: "company.thebrowser.Browser", appName: "Arc", shortName: "ARC", isSafari: false),
        BrowserSpec(bundleID: "com.brave.Browser", appName: "Brave Browser", shortName: "BRV", isSafari: false),
        BrowserSpec(bundleID: "ru.yandex.desktop.yandex-browser", appName: "Yandex", shortName: "YND", isSafari: false)
    ]

    static var isSafeVolumeGuardEnabled: Bool {
        if UserDefaults.standard.object(forKey: safeVolumeGuardDefaultsKey) == nil {
            return true
        }
        return UserDefaults.standard.bool(forKey: safeVolumeGuardDefaultsKey)
    }

    init() {
        // Restore persisted pre-duck volumes / auto-paused players in case of prior crash/quit during call
        if let saved = UserDefaults.standard.dictionary(forKey: Self.preDuckVolumesDefaultsKey) as? [String: Double] {
            preDuckVolumes = saved
        }
        if let paused = UserDefaults.standard.stringArray(forKey: Self.autoPausedPlayersDefaultsKey) {
            autoPausedPlayers = Set(paused)
        }
        setupCoreAudioListeners()
    }

    deinit {
        if DispatchQueue.getSpecific(key: Self.queueKey) == true {
            teardownCoreAudioListeners()
        } else {
            queue.sync {
                teardownCoreAudioListeners()
            }
        }
    }

    func fetchSnapshot(completion: @escaping (MixerSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            var channels: [MixerChannel] = []

            let master = self.readDeviceVolume(isInput: false)
            let outputRunning = self.isDeviceRunning(isInput: false)
            channels.append(MixerChannel(
                id: "master",
                name: "SYS",
                icon: master.muted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                volume: master.volume,
                isMuted: master.muted,
                subtitle: nil,
                isPlayingAudio: outputRunning && !master.muted && master.volume > 0.01
            ))

            let mic = self.readDeviceVolume(isInput: true)
            let inputRunning = self.isDeviceRunning(isInput: true)
            channels.append(MixerChannel(
                id: "mic",
                name: "MIC",
                icon: mic.muted ? "mic.slash.fill" : "mic.fill",
                volume: mic.volume,
                isMuted: mic.muted,
                subtitle: nil,
                isPlayingAudio: inputRunning && !mic.muted
            ))

            let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
            var spotifyInfo: (vol: Double, playing: Bool)? = nil
            var appleMusicInfo: (vol: Double, playing: Bool)? = nil
            var vlcInfo: (vol: Double, muted: Bool, playing: Bool)? = nil

            if runningIDs.contains("com.spotify.client") {
                if let info = self.readSpotifyState() {
                    spotifyInfo = info
                    self.lastKnownVolumes["spotify"] = info.vol
                }
            }
            if runningIDs.contains("com.apple.Music") {
                if let info = self.readAppleMusicState() {
                    appleMusicInfo = info
                    self.lastKnownVolumes["music"] = info.vol
                }
            }
            if runningIDs.contains("org.videolan.vlc") {
                if let info = self.readVLCState() {
                    vlcInfo = info
                    self.lastKnownVolumes["vlc"] = info.vol
                }
            }

            let duckingEnabled = UserDefaults.standard.bool(forKey: Self.voiceDuckingDefaultsKey)
            let autoPauseEnabled = UserDefaults.standard.bool(forKey: Self.autoPauseOnCallDefaultsKey)
            let callActive = !mic.muted && inputRunning

            if duckingEnabled || !self.preDuckVolumes.isEmpty {
                var spVol = spotifyInfo?.vol
                var amVol = appleMusicInfo?.vol
                self.applyVoiceDuckingIfNeeded(
                    active: duckingEnabled && callActive,
                    spotifyVol: &spVol,
                    appleMusicVol: &amVol
                )
                if let v = spVol, spotifyInfo != nil { spotifyInfo?.vol = v }
                if let v = amVol, appleMusicInfo != nil { appleMusicInfo?.vol = v }
            }

            if autoPauseEnabled || !self.autoPausedPlayers.isEmpty {
                self.applyAutoPauseIfNeeded(
                    active: autoPauseEnabled && callActive,
                    spotifyPlaying: spotifyInfo?.playing ?? false,
                    appleMusicPlaying: appleMusicInfo?.playing ?? false
                )
            }

            if let sp = spotifyInfo {
                channels.append(MixerChannel(
                    id: "spotify",
                    name: "SPOTIFY",
                    icon: sp.vol <= 0.01 ? "speaker.slash.fill" : "music.note",
                    volume: sp.vol,
                    isMuted: sp.vol <= 0.01,
                    subtitle: nil,
                    isPlayingAudio: sp.playing && sp.vol > 0.01
                ))
            }

            if let am = appleMusicInfo {
                channels.append(MixerChannel(
                    id: "music",
                    name: "MUSIC",
                    icon: am.vol <= 0.01 ? "speaker.slash.fill" : "music.quarternote.3",
                    volume: am.vol,
                    isMuted: am.vol <= 0.01,
                    subtitle: nil,
                    isPlayingAudio: am.playing && am.vol > 0.01
                ))
            }

            if let vlc = vlcInfo {
                let effectiveMuted = vlc.muted || vlc.vol <= 0.01
                channels.append(MixerChannel(
                    id: "vlc",
                    name: "VLC",
                    icon: effectiveMuted ? "speaker.slash.fill" : "play.tv.fill",
                    volume: vlc.vol,
                    isMuted: effectiveMuted,
                    subtitle: nil,
                    isPlayingAudio: vlc.playing && !effectiveMuted
                ))
            }

            // Browser active-tab <audio>/<video> channels (Scream-Tab Finder)
            for browser in Self.supportedBrowsers where runningIDs.contains(browser.bundleID) {
                if let tab = self.readBrowserMediaState(browser: browser) {
                    let chID = "browser:\(browser.bundleID)"
                    let effectiveMuted = tab.muted || tab.vol <= 0.01
                    channels.append(MixerChannel(
                        id: chID,
                        name: browser.shortName,
                        icon: effectiveMuted ? "speaker.slash.fill" : "globe",
                        volume: tab.vol,
                        isMuted: effectiveMuted,
                        subtitle: tab.title,
                        isPlayingAudio: tab.playing && !effectiveMuted
                    ))
                }
            }

            let isDuckActive = duckingEnabled && callActive
            let isPauseActive = autoPauseEnabled && callActive
            DispatchQueue.main.async {
                completion(MixerSnapshot(
                    channels: channels,
                    isVoiceDuckingActive: isDuckActive,
                    isAutoPauseActive: isPauseActive
                ))
            }
        }
    }

    func setVolume(channelID: String, volume: Double) {
        let clamped = min(1.0, max(0.0, volume))
        stateLock.lock()
        if clamped > 0.01 {
            preMuteVolumes[channelID] = clamped
        }
        // User manually changed volume during a call -> do not overwrite with preDuck restore later
        if preDuckVolumes.removeValue(forKey: channelID) != nil {
            persistPreDuckVolumesLocked()
        }
        stateLock.unlock()

        queue.async { [weak self] in
            guard let self = self else { return }
            switch channelID {
            case "master":
                self.writeDeviceVolume(isInput: false, volume: clamped)
                self.saveCurrentOutputDeviceVolumeProfile(clamped)
            case "mic":
                self.writeDeviceVolume(isInput: true, volume: clamped)
            case "spotify":
                self.scheduleThrottledAppWrite(channelID: "spotify", volume: clamped) {
                    self.writeAppVolume(app: "Spotify", volume: clamped)
                }
            case "music":
                self.scheduleThrottledAppWrite(channelID: "music", volume: clamped) {
                    self.writeAppVolume(app: "Music", volume: clamped)
                }
            case "vlc":
                self.scheduleThrottledAppWrite(channelID: "vlc", volume: clamped) {
                    self.writeVLCVolume(volume: clamped)
                }
            default:
                if channelID.hasPrefix("browser:") {
                    let bundleID = String(channelID.dropFirst("browser:".count))
                    if let browser = Self.supportedBrowsers.first(where: { $0.bundleID == bundleID }) {
                        self.scheduleThrottledAppWrite(channelID: channelID, volume: clamped) {
                            self.writeBrowserMedia(browser: browser, volume: clamped, muted: clamped <= 0.01)
                        }
                    }
                }
            }
        }
    }

    func toggleMute(channelID: String, currentMuted: Bool) {
        stateLock.lock()
        if preDuckVolumes.removeValue(forKey: channelID) != nil {
            persistPreDuckVolumesLocked()
        }
        stateLock.unlock()

        queue.async { [weak self] in
            guard let self = self else { return }
            self.performToggleMute(channelID: channelID, currentMuted: currentMuted)
        }
    }

    func setAllMuted(_ muted: Bool, completion: (() -> Void)? = nil) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })

            let master = self.readDeviceVolume(isInput: false)
            if master.muted != muted {
                self.toggleDeviceMute(isInput: false, channelID: "master", currentMuted: master.muted)
            }

            let mic = self.readDeviceVolume(isInput: true)
            if mic.muted != muted {
                self.toggleDeviceMute(isInput: true, channelID: "mic", currentMuted: mic.muted)
            }

            if runningIDs.contains("com.spotify.client"), let sp = self.readSpotifyState() {
                let spMuted = sp.vol <= 0.01
                if spMuted != muted {
                    self.toggleAppMute(app: "Spotify", channelID: "spotify", currentMuted: spMuted)
                }
            }

            if runningIDs.contains("com.apple.Music"), let am = self.readAppleMusicState() {
                let amMuted = am.vol <= 0.01
                if amMuted != muted {
                    self.toggleAppMute(app: "Music", channelID: "music", currentMuted: amMuted)
                }
            }

            if runningIDs.contains("org.videolan.vlc"), let vlc = self.readVLCState() {
                let vlcMuted = vlc.muted || vlc.vol <= 0.01
                if vlcMuted != muted {
                    self.toggleVLCMute(currentMuted: vlcMuted)
                }
            }

            for browser in Self.supportedBrowsers where runningIDs.contains(browser.bundleID) {
                if let tab = self.readBrowserMediaState(browser: browser) {
                    let bMuted = tab.muted || tab.vol <= 0.01
                    if bMuted != muted {
                        self.toggleBrowserMute(browser: browser, channelID: "browser:\(browser.bundleID)", currentMuted: bMuted)
                    }
                }
            }

            self.notifyExternalChange()
            if let completion = completion {
                DispatchQueue.main.async { completion() }
            }
        }
    }

    private func performToggleMute(channelID: String, currentMuted: Bool) {
        switch channelID {
        case "master":
            toggleDeviceMute(isInput: false, channelID: channelID, currentMuted: currentMuted)
        case "mic":
            toggleDeviceMute(isInput: true, channelID: channelID, currentMuted: currentMuted)
        case "spotify":
            toggleAppMute(app: "Spotify", channelID: channelID, currentMuted: currentMuted)
        case "music":
            toggleAppMute(app: "Music", channelID: channelID, currentMuted: currentMuted)
        case "vlc":
            toggleVLCMute(currentMuted: currentMuted)
        default:
            if channelID.hasPrefix("browser:") {
                let bundleID = String(channelID.dropFirst("browser:".count))
                if let browser = Self.supportedBrowsers.first(where: { $0.bundleID == bundleID }) {
                    toggleBrowserMute(browser: browser, channelID: channelID, currentMuted: currentMuted)
                }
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
        pendingAppWorkItems[channelID]?.cancel()
        pendingAppWorkItems.removeValue(forKey: channelID)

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

    private func toggleVLCMute(currentMuted: Bool) {
        pendingAppWorkItems["vlc"]?.cancel()
        pendingAppWorkItems.removeValue(forKey: "vlc")

        let newMuted = !currentMuted
        let script = """
        tell application "VLC"
            set muted to \(newMuted ? "true" : "false")
        end tell
        """
        _ = executeAppleScript(script)
    }

    private func toggleBrowserMute(browser: BrowserSpec, channelID: String, currentMuted: Bool) {
        pendingAppWorkItems[channelID]?.cancel()
        pendingAppWorkItems.removeValue(forKey: channelID)

        if !currentMuted {
            if let current = readBrowserMediaState(browser: browser)?.vol, current > 0.01 {
                stateLock.lock()
                preMuteVolumes[channelID] = current
                stateLock.unlock()
            }
            writeBrowserMedia(browser: browser, volume: nil, muted: true)
        } else {
            stateLock.lock()
            let saved = preMuteVolumes[channelID]
            stateLock.unlock()
            let restore = (saved ?? 1.0) > 0.05 ? (saved ?? 1.0) : 1.0
            writeBrowserMedia(browser: browser, volume: restore, muted: false)
        }
    }

    private func scheduleThrottledAppWrite(channelID: String, volume: Double, action: @escaping () -> Void) {
        pendingAppWorkItems[channelID]?.cancel()
        let now = Date()
        let lastWrite = lastAppWriteDates[channelID] ?? .distantPast
        let elapsed = now.timeIntervalSince(lastWrite)

        if elapsed >= appWriteThrottleInterval {
            lastAppWriteDates[channelID] = now
            action()
        } else {
            let delay = appWriteThrottleInterval - elapsed
            let item = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                self.lastAppWriteDates[channelID] = Date()
                self.pendingAppWorkItems.removeValue(forKey: channelID)
                action()
            }
            pendingAppWorkItems[channelID] = item
            queue.asyncAfter(deadline: .now() + delay, execute: item)
        }
    }

    // MARK: - Voice Ducking & Auto-Pause on Call

    private func persistPreDuckVolumesLocked() {
        if preDuckVolumes.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.preDuckVolumesDefaultsKey)
        } else {
            UserDefaults.standard.set(preDuckVolumes, forKey: Self.preDuckVolumesDefaultsKey)
        }
    }

    private func persistAutoPausedPlayersLocked() {
        if autoPausedPlayers.isEmpty {
            UserDefaults.standard.removeObject(forKey: Self.autoPausedPlayersDefaultsKey)
        } else {
            UserDefaults.standard.set(Array(autoPausedPlayers), forKey: Self.autoPausedPlayersDefaultsKey)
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
            var changed = false
            if let sp = spotifyVol, sp > duckTarget + 0.02, preDuckVolumes["spotify"] == nil {
                preDuckVolumes["spotify"] = sp
                changed = true
                stateLock.unlock()
                writeAppVolume(app: "Spotify", volume: duckTarget)
                spotifyVol = duckTarget
                stateLock.lock()
            }
            if let am = appleMusicVol, am > duckTarget + 0.02, preDuckVolumes["music"] == nil {
                preDuckVolumes["music"] = am
                changed = true
                stateLock.unlock()
                writeAppVolume(app: "Music", volume: duckTarget)
                appleMusicVol = duckTarget
                stateLock.lock()
            }
            if changed {
                persistPreDuckVolumesLocked()
            }
            stateLock.unlock()
        } else {
            let savedSpotify = preDuckVolumes.removeValue(forKey: "spotify")
            let savedMusic = preDuckVolumes.removeValue(forKey: "music")
            if savedSpotify != nil || savedMusic != nil {
                persistPreDuckVolumesLocked()
            }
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

    private func applyAutoPauseIfNeeded(
        active: Bool,
        spotifyPlaying: Bool,
        appleMusicPlaying: Bool
    ) {
        stateLock.lock()
        if active {
            var toPause: [String] = []
            if spotifyPlaying && !autoPausedPlayers.contains("Spotify") {
                autoPausedPlayers.insert("Spotify")
                toPause.append("Spotify")
            }
            if appleMusicPlaying && !autoPausedPlayers.contains("Music") {
                autoPausedPlayers.insert("Music")
                toPause.append("Music")
            }
            if !toPause.isEmpty {
                persistAutoPausedPlayersLocked()
            }
            stateLock.unlock()

            for app in toPause {
                _ = executeAppleScript("tell application \"\(app)\" to pause")
            }
        } else {
            let toResume = Array(autoPausedPlayers)
            if !toResume.isEmpty {
                autoPausedPlayers.removeAll()
                persistAutoPausedPlayersLocked()
            }
            stateLock.unlock()

            let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
            for app in toResume {
                if app == "Spotify", runningIDs.contains("com.spotify.client") {
                    _ = executeAppleScript("tell application \"Spotify\" to play")
                } else if app == "Music", runningIDs.contains("com.apple.Music") {
                    _ = executeAppleScript("tell application \"Music\" to play")
                }
            }
        }
    }

    // MARK: - Output Volume Profiles & Safe Volume Guard

    private func handleOutputDeviceChanged(to newDeviceID: AudioDeviceID) {
        guard newDeviceID != 0 else { return }
        guard let uid = deviceUID(for: newDeviceID) else { return }

        let profiles = (UserDefaults.standard.dictionary(forKey: Self.deviceVolumeProfilesDefaultsKey) as? [String: Double]) ?? [:]
        let currentVol = readDeviceVolume(isInput: false).volume
        let isHeadphones = isHeadphoneOrBluetoothDevice(deviceID: newDeviceID)

        var targetVol = profiles[uid] ?? currentVol
        if Self.isSafeVolumeGuardEnabled && isHeadphones && targetVol > 0.75 {
            targetVol = 0.35
        }

        if abs(targetVol - currentVol) > 0.02 {
            writeDeviceVolume(isInput: false, volume: targetVol)
        }
    }

    private func saveCurrentOutputDeviceVolumeProfile(_ volume: Double) {
        let deviceID = defaultDeviceID(isInput: false)
        guard deviceID != 0, let uid = deviceUID(for: deviceID) else { return }
        var profiles = (UserDefaults.standard.dictionary(forKey: Self.deviceVolumeProfilesDefaultsKey) as? [String: Double]) ?? [:]
        profiles[uid] = volume
        UserDefaults.standard.set(profiles, forKey: Self.deviceVolumeProfilesDefaultsKey)
    }

    private func deviceUID(for deviceID: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfUID: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &cfUID) == noErr,
              let uid = cfUID?.takeRetainedValue() as String? else {
            return nil
        }
        return uid
    }

    private func isHeadphoneOrBluetoothDevice(deviceID: AudioDeviceID) -> Bool {
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var transportAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(deviceID, &transportAddr, 0, nil, &size, &transport) == noErr {
            if transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE {
                return true
            }
        }

        var nameAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceNameCFString,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfName: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        if AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, &cfName) == noErr,
           let name = (cfName?.takeRetainedValue() as String?)?.lowercased() {
            let keywords = ["headphone", "airpods", "earpods", "buds", "wh-", "wf-", "beats", "headset", "external headphones"]
            if keywords.contains(where: { name.contains($0) }) {
                return true
            }
        }
        return false
    }

    // MARK: - CoreAudio Property Listeners

    private func setupCoreAudioListeners() {
        let systemObj = AudioObjectID(kAudioObjectSystemObject)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            guard let self = self else { return }
            self.queue.async {
                self.refreshDeviceListeners(applyProfileOnSwitch: true)
                self.notifyExternalChange()
            }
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
            self?.refreshDeviceListeners(applyProfileOnSwitch: false)
        }
    }

    private func refreshDeviceListeners(applyProfileOnSwitch: Bool) {
        let outID = defaultDeviceID(isInput: false)
        if outID != observedOutputDeviceID {
            let previousID = observedOutputDeviceID
            removeDeviceListeners(deviceID: observedOutputDeviceID, isInput: false, block: outputDeviceListenerBlock)
            outputDeviceListenerBlock = nil
            observedOutputDeviceID = outID
            if outID != 0 {
                let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                    self?.notifyExternalChange()
                }
                outputDeviceListenerBlock = block
                addDeviceListeners(deviceID: outID, isInput: false, block: block)
                if applyProfileOnSwitch && previousID != 0 {
                    handleOutputDeviceChanged(to: outID)
                }
            }
        }

        let inID = defaultDeviceID(isInput: true)
        if inID != observedInputDeviceID {
            removeDeviceListeners(deviceID: observedInputDeviceID, isInput: true, block: inputDeviceListenerBlock)
            inputDeviceListenerBlock = nil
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

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr) {
            AudioObjectAddPropertyListenerBlock(deviceID, &virtualAddr, queue, block)
        }

        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: scope,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &volAddr) {
                AudioObjectAddPropertyListenerBlock(deviceID, &volAddr, queue, block)
            }
        }

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &muteAddr) {
            AudioObjectAddPropertyListenerBlock(deviceID, &muteAddr, queue, block)
        }
    }

    private func removeDeviceListeners(deviceID: AudioDeviceID, isInput: Bool, block: AudioObjectPropertyListenerBlock?) {
        guard deviceID != 0, let block = block else { return }
        let scope = isInput ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput

        // Unconditionally remove listeners (do not guard with AudioObjectHasProperty, which fails on unplugged devices)
        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(deviceID, &virtualAddr, queue, block)

        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: scope,
                mElement: element
            )
            AudioObjectRemovePropertyListenerBlock(deviceID, &volAddr, queue, block)
        }

        var muteAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: scope,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectRemovePropertyListenerBlock(deviceID, &muteAddr, queue, block)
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
            systemListenerBlock = nil
        }
        removeDeviceListeners(deviceID: observedOutputDeviceID, isInput: false, block: outputDeviceListenerBlock)
        outputDeviceListenerBlock = nil
        observedOutputDeviceID = 0

        removeDeviceListeners(deviceID: observedInputDeviceID, isInput: true, block: inputDeviceListenerBlock)
        inputDeviceListenerBlock = nil
        observedInputDeviceID = 0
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

    private func isDeviceRunning(isInput: Bool) -> Bool {
        let deviceID = defaultDeviceID(isInput: isInput)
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
                _ = executeAppleScript("set volume output volume \(pct)")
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

    // MARK: - App & Browser Media Volume / State

    private func readSpotifyState() -> (vol: Double, playing: Bool)? {
        let script = """
        tell application "Spotify"
            set v to sound volume as integer
            set p to (player state as string)
            return (v as string) & "|" & p
        end tell
        """
        guard let str = executeAppleScript(script) else { return nil }
        let parts = str.components(separatedBy: "|")
        guard parts.count >= 2, let val = Double(parts[0]) else { return nil }
        return (min(1.0, max(0.0, val / 100.0)), parts[1].lowercased() == "playing")
    }

    private func readAppleMusicState() -> (vol: Double, playing: Bool)? {
        let script = """
        tell application "Music"
            set v to sound volume as integer
            set p to (player state as string)
            return (v as string) & "|" & p
        end tell
        """
        guard let str = executeAppleScript(script) else { return nil }
        let parts = str.components(separatedBy: "|")
        guard parts.count >= 2, let val = Double(parts[0]) else { return nil }
        return (min(1.0, max(0.0, val / 100.0)), parts[1].lowercased() == "playing")
    }

    private func readVLCState() -> (vol: Double, muted: Bool, playing: Bool)? {
        let script = """
        tell application "VLC"
            set v to audio volume
            set m to muted
            set p to playing
            return (v as string) & "|" & (m as string) & "|" & (p as string)
        end tell
        """
        guard let str = executeAppleScript(script) else { return nil }
        let parts = str.components(separatedBy: "|")
        guard parts.count >= 3, let rawVol = Double(parts[0]) else { return nil }
        let vol = min(1.0, max(0.0, rawVol / 256.0))
        let muted = parts[1].lowercased() == "true"
        let playing = parts[2].lowercased() == "true"
        return (vol, muted, playing)
    }

    private func writeVLCVolume(volume: Double) {
        let intVol = Int((volume * 256.0).rounded())
        let script = """
        tell application "VLC"
            set audio volume to \(intVol)
            if \(intVol) > 0 then set muted to false
        end tell
        """
        _ = executeAppleScript(script)
    }

    private func readBrowserMediaState(browser: BrowserSpec) -> (vol: Double, muted: Bool, playing: Bool, title: String)? {
        let js = """
        (function() {
            var els = Array.prototype.slice.call(document.querySelectorAll('audio, video'));
            if (!els.length) return '';
            var active = els.find(function(e) { return !e.paused && !e.ended; }) || els[0];
            var playing = els.some(function(e) { return !e.paused && !e.ended; });
            var sep = String.fromCharCode(30);
            return active.volume + sep + (active.muted ? '1' : '0') + sep + (playing ? '1' : '0') + sep + (document.title || '');
        })();
        """
        guard let out = executeBrowserJS(browser: browser, js: js), !out.isEmpty else { return nil }
        let parts = out.components(separatedBy: "\u{001E}")
        guard parts.count >= 4 else { return nil }
        let vol = Double(parts[0]) ?? 1.0
        let muted = parts[1] == "1"
        let playing = parts[2] == "1"
        let title = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
        return (min(1.0, max(0.0, vol)), muted, playing, title)
    }

    private func writeBrowserMedia(browser: BrowserSpec, volume: Double?, muted: Bool?) {
        var stmts: [String] = []
        if let vol = volume {
            let vStr = String(format: "%.3f", min(1.0, max(0.0, vol)))
            stmts.append("e.volume = \(vStr);")
        }
        if let m = muted {
            stmts.append("e.muted = \(m ? "true" : "false");")
        }
        guard !stmts.isEmpty else { return }
        let js = "(function(){document.querySelectorAll('audio, video').forEach(function(e){\(stmts.joined(separator: " "))});})();"
        _ = executeBrowserJS(browser: browser, js: js)
    }

    private func executeBrowserJS(browser: BrowserSpec, js: String) -> String? {
        let escaped = js
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
        let script: String
        if browser.isSafari {
            script = """
            tell application "Safari"
                if (count of windows) is 0 then return ""
                return do JavaScript "\(escaped)" in current tab of front window
            end tell
            """
        } else {
            script = """
            tell application "\(browser.appName)"
                if (count of windows) is 0 then return ""
                return execute active tab of front window javascript "\(escaped)"
            end tell
            """
        }
        return executeAppleScript(script)
    }

    private func readAppVolume(app: String) -> Double? {
        let script = """
        tell application "\(app)"
            return (sound volume as integer) as string
        end tell
        """
        guard let str = executeAppleScript(script), let val = Double(str) else { return nil }
        return min(1.0, max(0.0, val / 100.0))
    }

    private func writeAppVolume(app: String, volume: Double) {
        let intVol = Int((volume * 100.0).rounded())
        let script = """
        tell application "\(app)"
            set sound volume to \(intVol)
        end tell
        """
        _ = executeAppleScript(script)
    }

    private func executeAppleScript(_ source: String) -> String? {
        var err: NSDictionary?
        guard let sc = NSAppleScript(source: source) else { return nil }
        let desc = sc.executeAndReturnError(&err)
        if let err = err, err.count > 0 { return nil }
        return desc.stringValue
    }
}
