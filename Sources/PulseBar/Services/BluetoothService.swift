import CoreAudio
import Foundation

struct BluetoothDeviceInfo: Identifiable {
    let id: String
    let name: String
    let kind: DeviceKind
    let mainBattery: Int?
    let leftBattery: Int?
    let rightBattery: Int?
    let caseBattery: Int?

    enum DeviceKind {
        case headphones
        case mouse
        case keyboard
        case other

        var icon: String {
            switch self {
            case .headphones: return "airpodspro"
            case .mouse: return "computermouse.fill"
            case .keyboard: return "keyboard.fill"
            case .other: return "dot.radiowaves.left.and.right"
            }
        }
    }
}

struct AudioOutputDevice: Identifiable, Equatable {
    let id: AudioDeviceID
    let name: String
    let isDefault: Bool
}

struct BluetoothSnapshot {
    var devices: [BluetoothDeviceInfo] = []
    var audioOutputs: [AudioOutputDevice] = []
}

final class BluetoothService {
    private let queue = DispatchQueue(label: "com.pulsebar.bluetooth", qos: .utility)
    private var cachedDevices: [BluetoothDeviceInfo] = []
    private var lastBTScan: Date = .distantPast

    func fetchSnapshot(forceBTScan: Bool = false, completion: @escaping (BluetoothSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            if forceBTScan || now.timeIntervalSince(self.lastBTScan) > 6.0 {
                self.cachedDevices = self.scanBluetoothDevices()
                self.lastBTScan = now
            }
            let outputs = self.listAudioOutputs()
            let snap = BluetoothSnapshot(devices: self.cachedDevices, audioOutputs: outputs)
            DispatchQueue.main.async {
                completion(snap)
            }
        }
    }

    func cycleAudioOutput(devices: [AudioOutputDevice]) {
        guard devices.count > 1 else { return }
        let idx = devices.firstIndex(where: { $0.isDefault }) ?? 0
        let next = devices[(idx + 1) % devices.count]
        setDefaultOutputDevice(next.id)
    }

    func setDefaultOutputDevice(_ deviceID: AudioDeviceID) {
        var id = deviceID
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &id
        )
    }

    private func scanBluetoothDevices() -> [BluetoothDeviceInfo] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        proc.arguments = ["SPBluetoothDataType", "-json"]

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return []
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let entries = root["SPBluetoothDataType"] as? [[String: Any]]
        else {
            return []
        }

        var result: [BluetoothDeviceInfo] = []
        for entry in entries {
            guard let connected = entry["device_connected"] as? [[String: Any]] else { continue }
            for item in connected {
                for (name, rawValue) in item {
                    guard let info = rawValue as? [String: Any] else { continue }
                    let minorType = (info["device_minorType"] as? String ?? "").lowercased()
                    let kind: BluetoothDeviceInfo.DeviceKind
                    if minorType.contains("headphone") || minorType.contains("headset") || name.lowercased().contains("airpods") {
                        kind = .headphones
                    } else if minorType.contains("mouse") || minorType.contains("trackpad") {
                        kind = .mouse
                    } else if minorType.contains("keyboard") {
                        kind = .keyboard
                    } else {
                        kind = .other
                    }

                    result.append(
                        BluetoothDeviceInfo(
                            id: name,
                            name: name,
                            kind: kind,
                            mainBattery: parsePercent(info["device_batteryLevelMain"]),
                            leftBattery: parsePercent(info["device_batteryLevelLeft"]),
                            rightBattery: parsePercent(info["device_batteryLevelRight"]),
                            caseBattery: parsePercent(info["device_batteryLevelCase"])
                        )
                    )
                }
            }
        }
        return result
    }

    private func parsePercent(_ value: Any?) -> Int? {
        guard let str = value as? String else { return nil }
        let digits = str.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
        return Int(digits)
    }

    private func listAudioOutputs() -> [AudioOutputDevice] {
        var defaultID = AudioDeviceID(0)
        var defSize = UInt32(MemoryLayout<AudioDeviceID>.size)
        var defAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defAddr, 0, nil, &defSize, &defaultID)

        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize) == noErr else {
            return []
        }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize, &deviceIDs) == noErr else {
            return []
        }

        var outputs: [AudioOutputDevice] = []
        for id in deviceIDs {
            // Check if device has output streams
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            if AudioObjectGetPropertyDataSize(id, &streamAddr, 0, nil, &streamSize) != noErr || streamSize == 0 {
                continue
            }

            var nameAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyDeviceNameCFString,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var cfName: Unmanaged<CFString>?
            var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(id, &nameAddr, 0, nil, &nameSize, &cfName) == noErr,
                  let name = cfName?.takeRetainedValue() as String? else {
                continue
            }

            outputs.append(AudioOutputDevice(id: id, name: name, isDefault: id == defaultID))
        }
        return outputs
    }
}
