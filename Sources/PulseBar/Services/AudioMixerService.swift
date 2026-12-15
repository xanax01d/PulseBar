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
}

final class AudioMixerService {
    private let queue = DispatchQueue(label: "com.pulsebar.mixer", qos: .utility)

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
            if runningIDs.contains("com.spotify.client") {
                let spVol = self.readAppVolume(app: "Spotify") ?? 0.7
                channels.append(MixerChannel(
                    id: "spotify",
                    name: "SPOTIFY",
                    icon: "music.note",
                    volume: spVol,
                    isMuted: spVol <= 0.01
                ))
            }

            if runningIDs.contains("com.apple.Music") {
                let amVol = self.readAppVolume(app: "Music") ?? 0.7
                channels.append(MixerChannel(
                    id: "music",
                    name: "MUSIC",
                    icon: "music.quarternote.3",
                    volume: amVol,
                    isMuted: amVol <= 0.01
                ))
            }

            DispatchQueue.main.async {
                completion(MixerSnapshot(channels: channels))
            }
        }
    }

    func setVolume(channelID: String, volume: Double) {
        let clamped = min(1.0, max(0.0, volume))
        queue.async { [weak self] in
            switch channelID {
            case "master":
                self?.writeDeviceVolume(isInput: false, volume: clamped)
            case "mic":
                self?.writeDeviceVolume(isInput: true, volume: clamped)
            case "spotify":
                self?.writeAppVolume(app: "Spotify", volume: clamped)
            case "music":
                self?.writeAppVolume(app: "Music", volume: clamped)
            default:
                break
            }
        }
    }

    func toggleMute(channelID: String, currentMuted: Bool) {
        queue.async { [weak self] in
            switch channelID {
            case "master":
                self?.writeDeviceMute(isInput: false, muted: !currentMuted)
            case "mic":
                self?.writeDeviceMute(isInput: true, muted: !currentMuted)
            case "spotify":
                self?.writeAppVolume(app: "Spotify", volume: currentMuted ? 0.7 : 0.0)
            case "music":
                self?.writeAppVolume(app: "Music", volume: currentMuted ? 0.7 : 0.0)
            default:
                break
            }
        }
    }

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
