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
    var httpStatus: Int? = nil
}

final class ServerMonitorService: ObservableObject {
    static let configURL: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/pulsebar/servers.json")
    }()

    @Published var hasDownServer: Bool = false
    @Published var downServerSummary: String? = nil
    @Published var isProdGuardActive: Bool = false
    @Published var prodContextLabel: String? = nil

    private let queue = DispatchQueue(label: "com.pulsebar.servers", qos: .utility)
    private let prodGuardQueue = DispatchQueue(label: "com.pulsebar.prodguard", qos: .utility)
    private let cacheLock = NSLock()
    private var lastCheck: Date = .distantPast
    private var cachedStatuses: [ServerStatus] = []

    init() {
        ensureDefaultConfig()
    }

    func fetchStatuses(force: Bool = false, completion: @escaping ([ServerStatus]) -> Void) {
        checkProdGuard()
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()

            self.cacheLock.lock()
            let cached = self.cachedStatuses
            let recent = !force && now.timeIntervalSince(self.lastCheck) < 5.0 && !cached.isEmpty
            if !recent {
                self.lastCheck = now
            }
            self.cacheLock.unlock()

            if recent {
                DispatchQueue.main.async { completion(cached) }
                return
            }

            let entries = self.loadEntries()
            let group = DispatchGroup()
            var results = Array<ServerStatus?>(repeating: nil, count: entries.count)
            let lock = NSLock()

            for (idx, entry) in entries.enumerated() {
                group.enter()
                self.probeTCP(host: entry.host, port: entry.port) { isUp, ms in
                    let isWebPort = [80, 443, 8080, 8443].contains(entry.port)
                    if isUp && isWebPort {
                        self.probeHTTPStatus(host: entry.host, port: entry.port) { code in
                            lock.lock()
                            results[idx] = ServerStatus(
                                id: "\(entry.name)-\(entry.host)-\(entry.port)",
                                name: entry.name,
                                host: entry.host,
                                port: entry.port,
                                sshUser: entry.sshUser,
                                isUp: isUp,
                                pingMs: ms,
                                httpStatus: code
                            )
                            lock.unlock()
                            group.leave()
                        }
                    } else {
                        lock.lock()
                        results[idx] = ServerStatus(
                            id: "\(entry.name)-\(entry.host)-\(entry.port)",
                            name: entry.name,
                            host: entry.host,
                            port: entry.port,
                            sshUser: entry.sshUser,
                            isUp: isUp,
                            pingMs: ms,
                            httpStatus: nil
                        )
                        lock.unlock()
                        group.leave()
                    }
                }
            }

            group.notify(queue: .main) {
                let final = results.compactMap { $0 }
                self.cacheLock.lock()
                self.cachedStatuses = final
                self.cacheLock.unlock()

                let downServers = final.filter { !$0.isUp }
                self.hasDownServer = !downServers.isEmpty
                self.downServerSummary = downServers.isEmpty ? nil : downServers.map { $0.name }.joined(separator: ", ")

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

    private func probeHTTPStatus(host: String, port: UInt16, completion: @escaping (Int?) -> Void) {
        let scheme = (port == 443 || port == 8443) ? "https" : "http"
        let portSuffix = (port == 80 || port == 443) ? "" : ":\(port)"
        guard let url = URL(string: "\(scheme)://\(host)\(portSuffix)/") else {
            completion(nil)
            return
        }
        var req = URLRequest(url: url)
        req.httpMethod = "HEAD"
        req.timeoutInterval = 2.0

        URLSession.shared.dataTask(with: req) { _, response, _ in
            if let http = response as? HTTPURLResponse {
                completion(http.statusCode)
            } else {
                completion(nil)
            }
        }.resume()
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
        cacheLock.lock()
        lastCheck = .distantPast
        cacheLock.unlock()
    }

    func checkProdGuard() {
        prodGuardQueue.async { [weak self] in
            guard let self = self else { return }
            var detectedLabel: String? = nil

            if let kubectl = Self.firstExecutable(in: [
                "/opt/homebrew/bin/kubectl",
                "/usr/local/bin/kubectl",
                "/usr/bin/kubectl"
            ]) {
                let ctx = Self.runShortCommand(executable: kubectl, args: ["config", "current-context"], timeout: 1.5)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if Self.matchesProdToken(ctx, includeLive: true) {
                    detectedLabel = "PROD: k8s"
                }
            }

            if detectedLabel == nil,
               let docker = Self.firstExecutable(in: [
                   "/opt/homebrew/bin/docker",
                   "/usr/local/bin/docker",
                   "/Applications/Docker.app/Contents/Resources/bin/docker",
                   "/usr/bin/docker"
               ]) {
                let ctx = Self.runShortCommand(executable: docker, args: ["context", "show"], timeout: 1.5)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if Self.matchesProdToken(ctx, includeLive: false) {
                    detectedLabel = "PROD: docker"
                }
            }

            if detectedLabel == nil {
                let psOutput = Self.runShortCommand(executable: "/bin/ps", args: ["-eo", "args"], timeout: 1.5)
                let entries = self.loadEntries()
                let prodServerTokens = entries
                    .filter { Self.matchesProdToken($0.name, includeLive: false) || Self.matchesProdToken($0.host, includeLive: false) }
                    .map { $0.host.lowercased() }

                let hasProdSSH = psOutput
                    .split(separator: "\n", omittingEmptySubsequences: true)
                    .contains { rawLine in
                        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        guard line.hasPrefix("ssh ") || line.contains("/ssh ") else { return false }
                        if Self.matchesProdToken(line, includeLive: false) {
                            return true
                        }
                        return prodServerTokens.contains { !($0.isEmpty) && line.contains($0) }
                    }

                if hasProdSSH {
                    detectedLabel = "PROD: ssh"
                }
            }

            DispatchQueue.main.async {
                self.isProdGuardActive = (detectedLabel != nil)
                self.prodContextLabel = detectedLabel
            }
        }
    }

    private static func firstExecutable(in paths: [String]) -> String? {
        paths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static func matchesProdToken(_ text: String, includeLive: Bool) -> Bool {
        let lower = text.lowercased()
        guard !lower.isEmpty else { return false }
        let pattern = includeLive
            ? #"(^|[^a-z0-9])(prod|prd|production|live)([^a-z0-9]|$)"#
            : #"(^|[^a-z0-9])(prod|prd|production)([^a-z0-9]|$)"#
        return lower.range(of: pattern, options: .regularExpression) != nil
    }

    private static func runShortCommand(executable: String, args: [String], timeout: TimeInterval) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = Pipe()

        do {
            try proc.run()
        } catch {
            return ""
        }

        let sem = DispatchSemaphore(value: 0)
        var outData = Data()
        DispatchQueue.global(qos: .utility).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            sem.signal()
        }

        if sem.wait(timeout: .now() + timeout) == .timedOut {
            if proc.isRunning {
                proc.terminate()
            }
            return ""
        }

        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { return "" }
        return String(data: outData, encoding: .utf8) ?? ""
    }
}
