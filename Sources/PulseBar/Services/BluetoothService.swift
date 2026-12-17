import CoreAudio
import Foundation
import IOBluetooth

struct BluetoothDeviceInfo: Identifiable {
    let id: String
    let name: String
    let address: String?
    let isConnected: Bool
    let kind: DeviceKind
    let mainBattery: Int?
    let leftBattery: Int?
    let rightBattery: Int?
    let caseBattery: Int?

    var lowestBattery: Int? {
        [mainBattery, leftBattery, rightBattery, caseBattery].compactMap { $0 }.min()
    }

    var hasLowBattery: Bool {
        guard isConnected, let minVal = lowestBattery else { return false }
        return minVal < 15
    }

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
    static let didChangeNotification = Notification.Name("PulseBarBluetoothDidChange")
    private static let virtualAudioKeywords = [
        "pulsebar", "blackhole", "soundflower", "background music", "microsoft teams audio"
    ]

    private let queue = DispatchQueue(label: "com.pulsebar.bluetooth", qos: .utility)
    private var cachedProfilerInfo: [String: (main: Int?, left: Int?, right: Int?, caseBat: Int?, kind: BluetoothDeviceInfo.DeviceKind)] = [:]
    private var lastBTScan: Date = .distantPast

    func fetchSnapshot(forceBTScan: Bool = false, completion: @escaping (BluetoothSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            if forceBTScan || now.timeIntervalSince(self.lastBTScan) > 10.0 {
                var merged = self.scanBluetoothProfilerBattery()
                let ioregInfo = self.scanIORegBattery()
                for (key, val) in ioregInfo {
                    if let existing = merged[key] {
                        merged[key] = (
                            main: existing.main ?? val.main,
                            left: existing.left ?? val.left,
                            right: existing.right ?? val.right,
                            caseBat: existing.caseBat ?? val.caseBat,
                            kind: existing.kind
                        )
                    } else {
                        merged[key] = val
                    }
                }
                self.cachedProfilerInfo = merged
                self.lastBTScan = now
            }
            let devices = self.buildPairedDevicesList()
            let outputs = self.listAudioOutputs()
            let snap = BluetoothSnapshot(devices: devices, audioOutputs: outputs)
            DispatchQueue.main.async {
                completion(snap)
            }
        }
    }

    static func toggleDeviceConnection(address: String, completion: (() -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            let normTarget = address.lowercased().replacingOccurrences(of: "-", with: ":")
            if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
                if let dev = paired.first(where: {
                    ($0.addressString ?? "").lowercased().replacingOccurrences(of: "-", with: ":") == normTarget
                }) {
                    if dev.isConnected() {
                        _ = dev.closeConnection()
                    } else {
                        _ = dev.openConnection()
                    }
                }
            }
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: didChangeNotification, object: nil)
                completion?()
            }
        }
    }

    func cycleAudioOutput(devices: [AudioOutputDevice]) {
        let physical = devices.filter { !Self.isVirtualAudioDevice($0.name) }
        let list = physical.isEmpty ? devices : physical
        guard list.count > 1 else { return }
        let idx = list.firstIndex(where: { $0.isDefault }) ?? 0
        let next = list[(idx + 1) % list.count]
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

        var sysAddress = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &sysAddress,
            0,
            nil,
            UInt32(MemoryLayout<AudioDeviceID>.size),
            &id
        )
    }

    private func buildPairedDevicesList() -> [BluetoothDeviceInfo] {
        guard let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] else {
            return []
        }

        var list: [BluetoothDeviceInfo] = []
        for dev in paired {
            let name = dev.name ?? dev.addressString ?? "Bluetooth"
            let addr = dev.addressString
            let normAddr = (addr ?? "").lowercased().replacingOccurrences(of: "-", with: ":")
            let connected = dev.isConnected()

            let prof = cachedProfilerInfo[normAddr] ?? cachedProfilerInfo[name.lowercased()]
            let kind = prof?.kind ?? inferKind(name: name, device: dev)

            list.append(
                BluetoothDeviceInfo(
                    id: addr ?? name,
                    name: name,
                    address: addr,
                    isConnected: connected,
                    kind: kind,
                    mainBattery: connected ? prof?.main : nil,
                    leftBattery: connected ? prof?.left : nil,
                    rightBattery: connected ? prof?.right : nil,
                    caseBattery: connected ? prof?.caseBat : nil
                )
            )
        }

        return list.sorted { lhs, rhs in
            if lhs.isConnected != rhs.isConnected {
                return lhs.isConnected && !rhs.isConnected
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private func inferKind(name: String, device: IOBluetoothDevice) -> BluetoothDeviceInfo.DeviceKind {
        let lower = name.lowercased()
        if lower.contains("airpods") || lower.contains("buds") || lower.contains("head") || lower.contains("wh-") || lower.contains("wf-") || device.deviceClassMajor == UInt32(kBluetoothDeviceClassMajorAudio) {
            return .headphones
        }
        if lower.contains("mouse") || lower.contains("trackpad") {
            return .mouse
        }
        if lower.contains("keyboard") {
            return .keyboard
        }
        return .other
    }

    private func scanBluetoothProfilerBattery() -> [String: (main: Int?, left: Int?, right: Int?, caseBat: Int?, kind: BluetoothDeviceInfo.DeviceKind)] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        proc.arguments = ["SPBluetoothDataType", "-json"]

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return [:]
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let entries = root["SPBluetoothDataType"] as? [[String: Any]]
        else {
            return [:]
        }

        var result: [String: (main: Int?, left: Int?, right: Int?, caseBat: Int?, kind: BluetoothDeviceInfo.DeviceKind)] = [:]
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

                    let tuple = (
                        main: parsePercent(info["device_batteryLevelMain"]),
                        left: parsePercent(info["device_batteryLevelLeft"]),
                        right: parsePercent(info["device_batteryLevelRight"]),
                        caseBat: parsePercent(info["device_batteryLevelCase"]),
                        kind: kind
                    )
                    if let addr = (info["device_address"] as? String)?.lowercased().replacingOccurrences(of: "-", with: ":") {
                        result[addr] = tuple
                    }
                    result[name.lowercased()] = tuple
                }
            }
        }
        return result
    }

    private func parsePercent(_ value: Any?) -> Int? {
        if let num = value as? Int {
            return num
        }
        guard let str = value as? String else { return nil }
        let digits = str.replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
        return Int(digits)
    }

    private func scanIORegBattery() -> [String: (main: Int?, left: Int?, right: Int?, caseBat: Int?, kind: BluetoothDeviceInfo.DeviceKind)] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        proc.arguments = ["-r", "-k", "BatteryPercent", "-a"]

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return [:]
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [[String: Any]] else {
            return [:]
        }

        var result: [String: (main: Int?, left: Int?, right: Int?, caseBat: Int?, kind: BluetoothDeviceInfo.DeviceKind)] = [:]
        for item in plist {
            guard let name = (item["Product"] as? String) ?? (item["DeviceName"] as? String) else { continue }
            let main = item["BatteryPercent"] as? Int
            let left = item["BatteryPercentLeft"] as? Int
            let right = item["BatteryPercentRight"] as? Int
            let caseBat = item["BatteryPercentCase"] as? Int
            guard main != nil || left != nil || right != nil || caseBat != nil else { continue }

            let lower = name.lowercased()
            let kind: BluetoothDeviceInfo.DeviceKind
            if lower.contains("airpods") || lower.contains("buds") || lower.contains("head") {
                kind = .headphones
            } else if lower.contains("mouse") || lower.contains("trackpad") {
                kind = .mouse
            } else if lower.contains("keyboard") {
                kind = .keyboard
            } else {
                kind = .other
            }

            let tuple = (main: main, left: left, right: right, caseBat: caseBat, kind: kind)
            if let addr = (item["DeviceAddress"] as? String)?.lowercased().replacingOccurrences(of: "-", with: ":") {
                result[addr] = tuple
            }
            result[lower] = tuple
        }
        return result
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

            if Self.isVirtualAudioDevice(name) {
                continue
            }

            outputs.append(AudioOutputDevice(id: id, name: name, isDefault: id == defaultID))
        }
        return outputs
    }

    private static func isVirtualAudioDevice(_ name: String) -> Bool {
        let lower = name.lowercased()
        return virtualAudioKeywords.contains(where: { lower.contains($0) })
    }
}
