import CoreWLAN
import Foundation

struct StorageWiFiSnapshot {
    var wifiConnected: Bool = false
    var rssiDbm: Int = 0
    var transmitRateMbps: Double = 0
    var ssdFreeGB: Double = 0
    var ssdTotalGB: Double = 0
    var trashBytes: UInt64 = 0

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
                }
            }

            let rootURL = URL(fileURLWithPath: "/")
            if let vals = try? rootURL.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
                let free = Double(vals.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000.0
                let total = Double(vals.volumeTotalCapacity ?? 0) / 1_000_000_000.0
                snap.ssdFreeGB = free
                snap.ssdTotalGB = total
            }

            snap.trashBytes = Self.calculateTrashSize()

            DispatchQueue.main.async {
                completion(snap)
            }
        }
    }

    func emptyTrash(completion: @escaping () -> Void) {
        queue.async {
            let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
            if let items = try? FileManager.default.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) {
                for item in items {
                    try? FileManager.default.removeItem(at: item)
                }
            }
            DispatchQueue.main.async {
                completion()
            }
        }
    }

    private static func calculateTrashSize() -> UInt64 {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        guard let enumerator = FileManager.default.enumerator(
            at: trashURL,
            includingPropertiesForKeys: [.fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles],
            errorHandler: nil
        ) else {
            return 0
        }

        var total: UInt64 = 0
        var count = 0
        for case let fileURL as URL in enumerator {
            count += 1
            if count > 1500 { break }
            if let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
               vals.isRegularFile == true,
               let size = vals.fileSize {
                total += UInt64(size)
            }
        }
        return total
    }
}
