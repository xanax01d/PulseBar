import Darwin
import Foundation

struct VPNSnapshot {
    var isVPNActive: Bool = false
    var vpnInterface: String = ""
    var externalIP: String = "..."
    var countryCode: String = ""
    var countryName: String = ""
    var city: String = ""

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

final class VPNRadarService {
    private let queue = DispatchQueue(label: "com.pulsebar.vpn", qos: .utility)
    private var lastIPFetch: Date = .distantPast
    private var lastInterfaceState: Bool? = nil
    private var cachedSnapshot = VPNSnapshot()

    func fetchSnapshot(forceRefresh: Bool = false, completion: @escaping (VPNSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let vpnInfo = self.detectActiveVPNInterface()
            self.cachedSnapshot.isVPNActive = vpnInfo.active
            self.cachedSnapshot.vpnInterface = vpnInfo.iface

            let stateChanged = self.lastInterfaceState != nil && self.lastInterfaceState != vpnInfo.active
            self.lastInterfaceState = vpnInfo.active

            let now = Date()
            if forceRefresh || stateChanged || now.timeIntervalSince(self.lastIPFetch) > 20.0 {
                self.lastIPFetch = now
                self.fetchExternalIPInfo { ip, cc, country, city in
                    self.cachedSnapshot.externalIP = ip
                    self.cachedSnapshot.countryCode = cc
                    self.cachedSnapshot.countryName = country
                    self.cachedSnapshot.city = city
                    DispatchQueue.main.async {
                        completion(self.cachedSnapshot)
                    }
                }
            } else {
                let snap = self.cachedSnapshot
                DispatchQueue.main.async {
                    completion(snap)
                }
            }
        }
    }

    private func detectActiveVPNInterface() -> (active: Bool, iface: String) {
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

            if isUp && isRunning && isPtP && (name.hasPrefix("utun") || name.hasPrefix("ppp") || name.hasPrefix("ipsec")) {
                if let addr = cur.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                    var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostBuffer, socklen_t(hostBuffer.count), nil, 0, NI_NUMERICHOST) == 0 {
                        let ip = String(cString: hostBuffer)
                        if !ip.hasPrefix("169.254.") && !ip.isEmpty {
                            return (true, name)
                        }
                    }
                }
            }
            ptr = cur.pointee.ifa_next
        }
        return (false, "")
    }

    private func fetchExternalIPInfo(completion: @escaping (String, String, String, String) -> Void) {
        guard let url = URL(string: "https://ipwho.is/") else {
            completion("offline", "", "", "")
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 5

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let ip = json["ip"] as? String
            else {
                completion("offline", "", "", "")
                return
            }
            let cc = json["country_code"] as? String ?? ""
            let country = json["country"] as? String ?? ""
            let city = json["city"] as? String ?? ""
            completion(ip, cc, country, city)
        }.resume()
    }
}
