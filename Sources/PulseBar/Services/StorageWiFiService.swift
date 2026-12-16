import AppKit
import CoreWLAN
import Darwin
import Foundation

struct ExternalVolumeInfo: Identifiable, Equatable {
    let id: String
    let name: String
    let url: URL
    let freeGB: Double
}

struct StorageWiFiSnapshot {
    var wifiConnected: Bool = false
    var rssiDbm: Int = 0
    var transmitRateMbps: Double = 0
    var wifiSSID: String? = nil
    var wifiBand: String? = nil
    var wifiChannel: Int? = nil
    var localIP: String? = nil
    var ssdFreeGB: Double = 0
    var ssdTotalGB: Double = 0
    var trashBytes: UInt64 = 0
    var externalVolumes: [ExternalVolumeInfo] = []

    var ssdUsedPercent: Double {
        guard ssdTotalGB > 0 else { return 0 }
        return min(100, max(0, ((ssdTotalGB - ssdFreeGB) / ssdTotalGB) * 100.0))
    }
}

final class StorageWiFiService {
    private let queue = DispatchQueue(label: "com.pulsebar.storagewifi", qos: .utility)

    func fetchSnapshot(completion: @escaping (StorageWiFiSnapshot) -> Void) {
        queue.async {
            var snap = StorageWiFiSnapshot()

            if let iface = CWWiFiClient.shared().interface(), iface.powerOn() {
                let rssi = iface.rssiValue()
                let rate = iface.transmitRate()
                if rssi != 0 || rate > 0 {
                    snap.wifiConnected = true
                    snap.rssiDbm = rssi
                    snap.transmitRateMbps = rate
                    snap.wifiSSID = iface.ssid() ?? Self.readSSIDFallback(interfaceName: iface.interfaceName ?? "en0")
                    if let ch = iface.wlanChannel() {
                        snap.wifiChannel = ch.channelNumber
                        switch ch.channelBand {
                        case .band2GHz: snap.wifiBand = "2.4G"
                        case .band5GHz: snap.wifiBand = "5G"
                        case .band6GHz: snap.wifiBand = "6G"
                        default: break
                        }
                    }
                }
            }
            snap.localIP = Self.readLocalIP()

            let rootURL = URL(fileURLWithPath: "/")
            if let vals = try? rootURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
                let free = Double(vals.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000.0
                let total = Double(vals.volumeTotalCapacity ?? 0) / 1_000_000_000.0
                snap.ssdFreeGB = free
                snap.ssdTotalGB = total
            }

            snap.externalVolumes = Self.listExternalVolumes()
            snap.trashBytes = Self.calculateTrashSize()

            DispatchQueue.main.async {
                completion(snap)
            }
        }
    }

    func emptyTrash(completion: @escaping () -> Void) {
        queue.async {
            let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
            if let items = try? FileManager.default.contentsOfDirectory(
                at: trashURL,
                includingPropertiesForKeys: nil,
                options: []
            ) {
                for item in items {
                    try? FileManager.default.removeItem(at: item)
                }
            }
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    static func ejectVolume(at url: URL, completion: ((Bool) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try NSWorkspace.shared.unmountAndEjectDevice(at: url)
                DispatchQueue.main.async { completion?(true) }
            } catch {
                DispatchQueue.main.async { completion?(false) }
            }
        }
    }

    private static func listExternalVolumes() -> [ExternalVolumeInfo] {
        guard let urls = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: [.volumeNameKey, .volumeAvailableCapacityForImportantUsageKey, .volumeIsInternalKey],
            options: [.skipHiddenVolumes]
        ) else {
            return []
        }

        var volumes: [ExternalVolumeInfo] = []
        for url in urls {
            let path = url.path
            guard path != "/", path.hasPrefix("/Volumes/") else { continue }
            let vals = try? url.resourceValues(forKeys: [.volumeNameKey, .volumeAvailableCapacityForImportantUsageKey])
            let name = vals?.volumeName ?? url.lastPathComponent
            let freeGB = Double(vals?.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000.0
            volumes.append(ExternalVolumeInfo(id: path, name: name, url: url, freeGB: freeGB))
        }
        return volumes
    }

    private static func calculateTrashSize() -> UInt64 {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        guard let enumerator = FileManager.default.enumerator(
            at: trashURL,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [],
            errorHandler: nil
        ) else {
            return 0
        }

        var total: UInt64 = 0
        for case let fileURL as URL in enumerator {
            if let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
               vals.isRegularFile == true,
               let size = vals.fileSize {
                total += UInt64(size)
            }
        }
        return total
    }

    private static func readLocalIP() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: current.pointee.ifa_name)
                if name.hasPrefix("en") {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    let len = socklen_t(addr.pointee.sa_len)
                    if getnameinfo(addr, len, &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        return String(cString: hostname)
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }
        return nil
    }

    private static func readSSIDFallback(interfaceName: String) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/ipconfig")
        proc.arguments = ["getsummary", interfaceName]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("SSID : ") {
                let ssid = String(trimmed.dropFirst("SSID : ".count)).trimmingCharacters(in: .whitespaces)
                return ssid.isEmpty ? nil : ssid
            }
        }
        return nil
    }
}
