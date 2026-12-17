import Darwin
import Foundation

struct VPNSnapshot {
    var isVPNActive: Bool = false
    var vpnInterface: String = ""
    var externalIP: String = "..."
    var countryCode: String = ""
    var countryName: String = ""
    var city: String = ""
    var vpnServiceName: String? = nil
    var hasConfiguredVPN: Bool = false

    var flagEmoji: String {
        guard countryCode.count == 2 else { return "🌐" }
        let base: UInt32 = 127397
        var s = ""
        for v in countryCode.uppercased().unicodeScalars {
            if let scalar = UnicodeScalar(base + v.value) {
                s.unicodeScalars.append(scalar)
            }
        }
        return s.isEmpty ? "🌐" : s
    }
}

final class VPNRadarService: ObservableObject {
    static let vpnDropAlertDefaultsKey = "pulsebar.vpnDropAlertEnabled"
    static weak var sharedInstance: VPNRadarService?

    @Published var isVPNAlertActive: Bool = false
    @Published var isVPNDropAlertEnabled: Bool = UserDefaults.standard.bool(forKey: vpnDropAlertDefaultsKey) {
        didSet {
            UserDefaults.standard.set(isVPNDropAlertEnabled, forKey: Self.vpnDropAlertDefaultsKey)
            isVPNAlertActive = isVPNDropAlertEnabled && !lastKnownVPNActive
        }
    }

    private let queue = DispatchQueue(label: "com.pulsebar.vpn", qos: .utility)
    private let lock = NSLock()
    private var lastIPFetch: Date = .distantPast
    private var lastInterfaceState: Bool? = nil
    private var lastKnownVPNActive: Bool = false
    private var cachedSnapshot = VPNSnapshot()

    init() {
        Self.sharedInstance = self
    }

    func toggleVPNDropAlert() {
        isVPNDropAlertEnabled.toggle()
    }

    func setVPNDropAlertEnabled(_ enabled: Bool) {
        isVPNDropAlertEnabled = enabled
    }

    private func updateAlertState(isVPNActive: Bool) {
        lastKnownVPNActive = isVPNActive
        isVPNAlertActive = isVPNDropAlertEnabled && !isVPNActive
    }

    func fetchSnapshot(forceRefresh: Bool = false, completion: @escaping (VPNSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let ncServices = Self.listNCServices()
            let connectedNC = ncServices.first(where: { $0.connected })
            let primaryNC = connectedNC ?? ncServices.first

            let vpnInfo = self.detectActiveVPNInterface(hasConnectedNC: connectedNC != nil)

            self.lock.lock()
            self.cachedSnapshot.isVPNActive = vpnInfo.active || (connectedNC != nil)
            self.cachedSnapshot.vpnInterface = vpnInfo.iface
            self.cachedSnapshot.vpnServiceName = primaryNC?.name
            self.cachedSnapshot.hasConfiguredVPN = !ncServices.isEmpty
            let stateChanged = self.lastInterfaceState != nil && self.lastInterfaceState != self.cachedSnapshot.isVPNActive
            self.lastInterfaceState = self.cachedSnapshot.isVPNActive
            let now = Date()
            let shouldFetchIP = forceRefresh || stateChanged || now.timeIntervalSince(self.lastIPFetch) > 20.0
            if shouldFetchIP {
                self.lastIPFetch = now
            }
            let currentSnap = self.cachedSnapshot
            self.lock.unlock()

            if shouldFetchIP {
                self.fetchExternalIPInfo { ip, cc, country, city in
                    self.lock.lock()
                    self.cachedSnapshot.externalIP = ip
                    self.cachedSnapshot.countryCode = cc
                    self.cachedSnapshot.countryName = country
                    self.cachedSnapshot.city = city
                    let updated = self.cachedSnapshot
                    self.lock.unlock()
                    DispatchQueue.main.async {
                        self.updateAlertState(isVPNActive: updated.isVPNActive)
                        completion(updated)
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.updateAlertState(isVPNActive: currentSnap.isVPNActive)
                    completion(currentSnap)
                }
            }
        }
    }

    static func togglePrimaryVPN(completion: @escaping (Bool) -> Void) {
        DispatchQueue.global(qos: .utility).async {
            let services = listNCServices()
            guard let target = services.first(where: { $0.connected }) ?? services.first else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            let action = target.connected ? "stop" : "start"
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/scutil")
            proc.arguments = ["--nc", action, target.name]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            do {
                try proc.run()
                proc.waitUntilExit()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    completion(proc.terminationStatus == 0)
                }
            } catch {
                DispatchQueue.main.async { completion(false) }
            }
        }
    }

    private func detectActiveVPNInterface(hasConnectedNC: Bool) -> (active: Bool, iface: String) {
        let routedTunnelIfaces = Self.tunnelRoutedInterfaces()

        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else {
            return (false, "")
        }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            let flags = Int32(cur.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isPtP = (flags & IFF_POINTOPOINT) != 0
            let name = String(cString: cur.pointee.ifa_name)

            let isTunnelName = name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("ipsec")
            if isUp && isRunning && isPtP && isTunnelName, let addr = cur.pointee.ifa_addr {
                let family = addr.pointee.sa_family
                if family == UInt8(AF_INET) || family == UInt8(AF_INET6) {
                    var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostBuffer, socklen_t(hostBuffer.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let ip = String(cString: hostBuffer)
                        let validIP = !ip.isEmpty && !ip.hasPrefix("169.254.") && !ip.hasPrefix("fe80:") && ip != "::1" && ip != "127.0.0.1"
                        if validIP {
                            if name.hasPrefix("ppp") || name.hasPrefix("ipsec") {
                                return (true, name)
                            }
                            if routedTunnelIfaces.contains(name) || hasConnectedNC {
                                return (true, name)
                            }
                        }
                    }
                }
            }
            ptr = cur.pointee.ifa_next
        }
        return (false, "")
    }

    private static func tunnelRoutedInterfaces() -> Set<String> {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/netstat")
        proc.arguments = ["-rn", "-f", "inet"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            guard let text = String(data: data, encoding: .utf8) else { return [] }
            var ifaces = Set<String>()
            for line in text.split(separator: "\n") {
                let cols = line.split(whereSeparator: { $0.isWhitespace })
                guard cols.count >= 4 else { continue }
                let dest = String(cols[0])
                if dest == "default" || dest == "0/1" || dest == "128.0/1" {
                    let iface = String(cols[3])
                    if iface.hasPrefix("utun") || iface.hasPrefix("ppp") || iface.hasPrefix("ipsec") {
                        ifaces.insert(iface)
                    }
                }
            }
            return ifaces
        } catch {
            return []
        }
    }

    private static func listNCServices() -> [(name: String, connected: Bool)] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/scutil")
        proc.arguments = ["--nc", "list"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            guard let text = String(data: data, encoding: .utf8) else { return [] }
            var result: [(String, Bool)] = []
            for line in text.split(separator: "\n") {
                let s = String(line)
                guard let firstQuote = s.firstIndex(of: "\""),
                      let secondQuote = s[s.index(after: firstQuote)...].firstIndex(of: "\"") else {
                    continue
                }
                let name = String(s[s.index(after: firstQuote)..<secondQuote])
                let connected = s.contains("(Connected)")
                result.append((name, connected))
            }
            return result
        } catch {
            return []
        }
    }

    private func fetchExternalIPInfo(completion: @escaping (String, String, String, String) -> Void) {
        fetchFromIPWho { [weak self] ok, ip, cc, country, city in
            if ok {
                completion(ip, cc, country, city)
                return
            }
            self?.fetchFromIPApi { ok2, ip2, cc2, country2, city2 in
                if ok2 {
                    completion(ip2, cc2, country2, city2)
                    return
                }
                self?.fetchFromIfconfigCo { ok3, ip3, cc3, country3, city3 in
                    if ok3 {
                        completion(ip3, cc3, country3, city3)
                    } else {
                        completion("offline", "", "", "")
                    }
                }
            }
        }
    }

    private func fetchFromIPWho(completion: @escaping (Bool, String, String, String, String) -> Void) {
        guard let url = URL(string: "https://ipwho.is/") else {
            completion(false, "", "", "", "")
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                (json["success"] as? Bool ?? true),
                let ip = json["ip"] as? String, !ip.isEmpty
            else {
                completion(false, "", "", "", "")
                return
            }
            completion(true, ip, json["country_code"] as? String ?? "", json["country"] as? String ?? "", json["city"] as? String ?? "")
        }.resume()
    }

    private func fetchFromIPApi(completion: @escaping (Bool, String, String, String, String) -> Void) {
        guard let url = URL(string: "https://ipapi.co/json/") else {
            completion(false, "", "", "", "")
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let ip = json["ip"] as? String, !ip.isEmpty
            else {
                completion(false, "", "", "", "")
                return
            }
            completion(true, ip, json["country_code"] as? String ?? "", json["country_name"] as? String ?? "", json["city"] as? String ?? "")
        }.resume()
    }

    private func fetchFromIfconfigCo(completion: @escaping (Bool, String, String, String, String) -> Void) {
        guard let url = URL(string: "https://ifconfig.co/json") else {
            completion(false, "", "", "", "")
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 4
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let ip = json["ip"] as? String, !ip.isEmpty
            else {
                completion(false, "", "", "", "")
                return
            }
            completion(true, ip, json["country_iso"] as? String ?? "", json["country"] as? String ?? "", json["city"] as? String ?? "")
        }.resume()
    }
}
