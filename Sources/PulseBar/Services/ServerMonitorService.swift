import Foundation
import Network

struct ServerConfigEntry: Codable {
    var name: String
    var host: String
    var port: UInt16
    var sshUser: String?
}

struct ServerStatus: Identifiable {
    let id: String
    let name: String
    let host: String
    let port: UInt16
    let sshUser: String?
    var isUp: Bool
    var pingMs: Int?
}

final class ServerMonitorService {
    static let configURL: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/pulsebar/servers.json")
    }()

    private let queue = DispatchQueue(label: "com.pulsebar.servers", qos: .utility)
    private var lastCheck: Date = .distantPast
    private var cachedStatuses: [ServerStatus] = []

    init() {
        ensureDefaultConfig()
    }

    func fetchStatuses(force: Bool = false, completion: @escaping ([ServerStatus]) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            if !force && now.timeIntervalSince(self.lastCheck) < 5.0 && !self.cachedStatuses.isEmpty {
                let snap = self.cachedStatuses
                DispatchQueue.main.async { completion(snap) }
                return
            }
            self.lastCheck = now

            let entries = self.loadEntries()
            let group = DispatchGroup()
            var results = Array<ServerStatus?>(repeating: nil, count: entries.count)
            let lock = NSLock()

            for (idx, entry) in entries.enumerated() {
                group.enter()
                self.probeTCP(host: entry.host, port: entry.port) { isUp, ms in
                    lock.lock()
                    results[idx] = ServerStatus(
                        id: "\(entry.name)-\(entry.host)-\(entry.port)",
                        name: entry.name,
                        host: entry.host,
                        port: entry.port,
                        sshUser: entry.sshUser,
                        isUp: isUp,
                        pingMs: ms
                    )
                    lock.unlock()
                    group.leave()
                }
            }

            group.notify(queue: .main) {
                let final = results.compactMap { $0 }
                self.cachedStatuses = final
                completion(final)
            }
        }
    }

    private func probeTCP(host: String, port: UInt16, completion: @escaping (Bool, Int?) -> Void) {
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            completion(false, nil)
            return
        }
        let start = Date()
        let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
        var finished = false
        let lock = NSLock()

        let finish: (Bool, Int?) -> Void = { ok, ms in
            lock.lock()
            defer { lock.unlock() }
            guard !finished else { return }
            finished = true
            connection.cancel()
            completion(ok, ms)
        }

        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                let ms = max(1, Int(Date().timeIntervalSince(start) * 1000))
                finish(true, ms)
            case .failed:
                finish(false, nil)
            default:
                break
            }
        }

        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 2.0) {
            finish(false, nil)
        }
    }

    private func ensureDefaultConfig() {
        let dir = Self.configURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard !FileManager.default.fileExists(atPath: Self.configURL.path) else { return }

        let defaults = [
            ServerConfigEntry(name: "CF DNS", host: "1.1.1.1", port: 443, sshUser: nil),
            ServerConfigEntry(name: "GitHub", host: "github.com", port: 443, sshUser: nil),
            ServerConfigEntry(name: "Local", host: "127.0.0.1", port: 3000, sshUser: nil)
        ]
        if let data = try? JSONEncoder().encode(defaults) {
            try? data.write(to: Self.configURL)
        }
    }

    func loadEntries() -> [ServerConfigEntry] {
        guard
            let data = try? Data(contentsOf: Self.configURL),
            let decoded = try? JSONDecoder().decode([ServerConfigEntry].self, from: data),
            !decoded.isEmpty
        else {
            return [
                ServerConfigEntry(name: "CF DNS", host: "1.1.1.1", port: 443, sshUser: nil),
                ServerConfigEntry(name: "GitHub", host: "github.com", port: 443, sshUser: nil)
            ]
        }
        return decoded
    }

    func saveEntries(_ entries: [ServerConfigEntry]) {
        let dir = Self.configURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(entries) {
            try? data.write(to: Self.configURL)
        }
        lastCheck = .distantPast
    }
}
