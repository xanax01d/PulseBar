import Foundation
import Darwin

struct SystemHUDSnapshot {
    var cpuUsagePercent: Double = 0
    var cpuHistory: [Double] = Array(repeating: 0, count: 24)
    var ramUsedGB: Double = 0
    var ramTotalGB: Double = 0
    var ramPercent: Double = 0
    var netDownBytesPerSec: Double = 0
    var netUpBytesPerSec: Double = 0
    var loadAvg1: Double = 0
    var loadAvg5: Double = 0
    var loadAvg15: Double = 0
    var swapUsedGB: Double = 0
    var swapTotalGB: Double = 0
    var topProcessName: String = ""
    var topProcessCPU: Double = 0
    var batteryVoltageV: Double = 0
    var batteryAmperageA: Double = 0
    var batteryWatts: Double = 0
    var adapterWatts: Double = 0
    var externalConnected: Bool = false
    var fan1RPM: Int = -1
    var fan2RPM: Int = -1
    var cpuTempCelsius: Double = 0
}

final class SystemHUDService {
    private var prevCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var prevIfBytes: [String: (rx: UInt32, tx: UInt32)] = [:]
    private var prevNetTime: Date?
    private var history: [Double] = Array(repeating: 0, count: 24)
    private var lastTopProcTime: Date = .distantPast
    private var cachedTopProc: (name: String, cpu: Double) = ("", 0)
    private var lastPowerSampleTime: Date = .distantPast
    private var cachedPowerTelemetry: (voltageV: Double, amperageA: Double, watts: Double, adapterWatts: Double, external: Bool, fan1: Int, fan2: Int, cpuTemp: Double) = (0, 0, 0, 0, false, -1, -1, 0)

    func sample() -> SystemHUDSnapshot {
        var snap = SystemHUDSnapshot()
        snap.cpuUsagePercent = readCPUUsage()
        history.append(snap.cpuUsagePercent)
        if history.count > 24 {
            history.removeFirst(history.count - 24)
        }
        snap.cpuHistory = history

        let ram = readRAMUsage()
        snap.ramUsedGB = ram.usedGB
        snap.ramTotalGB = ram.totalGB
        snap.ramPercent = ram.totalGB > 0 ? (ram.usedGB / ram.totalGB) * 100.0 : 0

        let net = readNetworkSpeed()
        snap.netDownBytesPerSec = net.down
        snap.netUpBytesPerSec = net.up

        let load = readLoadAverage()
        snap.loadAvg1 = load.0
        snap.loadAvg5 = load.1
        snap.loadAvg15 = load.2

        let swap = readSwapUsage()
        snap.swapUsedGB = swap.usedGB
        snap.swapTotalGB = swap.totalGB

        let topProc = readTopProcessCached()
        snap.topProcessName = topProc.name
        snap.topProcessCPU = topProc.cpu

        let pwr = readPowerTelemetryCached()
        snap.batteryVoltageV = pwr.voltageV
        snap.batteryAmperageA = pwr.amperageA
        snap.batteryWatts = pwr.watts
        snap.adapterWatts = pwr.adapterWatts
        snap.externalConnected = pwr.external
        snap.fan1RPM = pwr.fan1
        snap.fan2RPM = pwr.fan2
        snap.cpuTempCelsius = pwr.cpuTemp

        return snap
    }

    private func readCPUUsage() -> Double {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let err = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )
        guard err == KERN_SUCCESS, let info = cpuInfo else { return 0 }

        defer {
            let size = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var user: UInt64 = 0
        var system: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0

        for i in 0..<Int(numCPUs) {
            let base = Int(CPU_STATE_MAX) * i
            user += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            system += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            idle += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            nice += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }

        defer {
            prevCPUTicks = (user, system, idle, nice)
        }

        guard let prev = prevCPUTicks else { return 0 }
        let dUser = user >= prev.user ? user - prev.user : 0
        let dSys = system >= prev.system ? system - prev.system : 0
        let dIdle = idle >= prev.idle ? idle - prev.idle : 0
        let dNice = nice >= prev.nice ? nice - prev.nice : 0

        let total = dUser + dSys + dIdle + dNice
        guard total > 0 else { return 0 }
        let active = dUser + dSys + dNice
        return min(100.0, max(0.0, (Double(active) / Double(total)) * 100.0))
    }

    private func readRAMUsage() -> (usedGB: Double, totalGB: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        let totalGB = totalBytes / 1_073_741_824.0

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return (0, totalGB)
        }

        let pageSize = Double(vm_kernel_page_size)
        let active = Double(stats.active_count) * pageSize
        let wired = Double(stats.wire_count) * pageSize
        let compressed = Double(stats.compressor_page_count) * pageSize
        let usedGB = (active + wired + compressed) / 1_073_741_824.0
        return (usedGB, totalGB)
    }

    private func readNetworkSpeed() -> (down: Double, up: Double) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else {
            return (0, 0)
        }
        defer { freeifaddrs(ifaddr) }

        var currentIfBytes: [String: (rx: UInt32, tx: UInt32)] = [:]

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && !isLoopback, let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK) {
                let name = String(cString: current.pointee.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("utun") || name.hasPrefix("pdp_ip") {
                    if let data = current.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                        let rx = data.pointee.ifi_ibytes
                        let tx = data.pointee.ifi_obytes
                        if let existing = currentIfBytes[name] {
                            currentIfBytes[name] = (existing.rx &+ rx, existing.tx &+ tx)
                        } else {
                            currentIfBytes[name] = (rx, tx)
                        }
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }

        let now = Date()
        defer {
            prevIfBytes = currentIfBytes
            prevNetTime = now
        }

        guard let prevTime = prevNetTime else { return (0, 0) }
        let dt = now.timeIntervalSince(prevTime)
        guard dt > 0.05 else { return (0, 0) }

        var deltaRx: UInt64 = 0
        var deltaTx: UInt64 = 0
        for (name, cur) in currentIfBytes {
            guard let prev = prevIfBytes[name] else { continue }
            deltaRx += Self.safeUInt32Delta(current: cur.rx, previous: prev.rx)
            deltaTx += Self.safeUInt32Delta(current: cur.tx, previous: prev.tx)
        }

        return (Double(deltaRx) / dt, Double(deltaTx) / dt)
    }

    private static func safeUInt32Delta(current: UInt32, previous: UInt32) -> UInt64 {
        if current >= previous {
            return UInt64(current - previous)
        }
        return UInt64(UInt32.max - previous) + UInt64(current) + 1
    }

    private func readLoadAverage() -> (Double, Double, Double) {
        var loads = [Double](repeating: 0, count: 3)
        let count = getloadavg(&loads, 3)
        guard count == 3 else { return (0, 0, 0) }
        return (loads[0], loads[1], loads[2])
    }

    private func readSwapUsage() -> (usedGB: Double, totalGB: Double) {
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        guard sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 else {
            return (0, 0)
        }
        let used = Double(swap.xsu_used) / 1_073_741_824.0
        let total = Double(swap.xsu_total) / 1_073_741_824.0
        return (used, total)
    }

    private func readTopProcessCached() -> (name: String, cpu: Double) {
        let now = Date()
        if now.timeIntervalSince(lastTopProcTime) < 3.0 {
            return cachedTopProc
        }
        lastTopProcTime = now

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/ps")
        proc.arguments = ["-Aceo", "pcpu=,comm=", "-r"]

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return cachedTopProc
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard let output = String(data: data, encoding: .utf8) else {
            return cachedTopProc
        }

        for rawLine in output.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
            guard parts.count == 2, let cpu = Double(parts[0]) else { continue }
            let rawName = String(parts[1]).trimmingCharacters(in: .whitespaces)
            let name = (rawName as NSString).lastPathComponent
            cachedTopProc = (name, cpu)
            return cachedTopProc
        }
        return cachedTopProc
    }

    private func readPowerTelemetryCached() -> (voltageV: Double, amperageA: Double, watts: Double, adapterWatts: Double, external: Bool, fan1: Int, fan2: Int, cpuTemp: Double) {
        let now = Date()
        if now.timeIntervalSince(lastPowerSampleTime) < 5.0 {
            return cachedPowerTelemetry
        }
        lastPowerSampleTime = now

        let hw = PulseHardwareSensors.readSnapshot()
        var voltageV: Double = 0
        var amperageA: Double = 0
        var adapterWatts = hw.adapterWatts

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        proc.arguments = ["-rn", "AppleSmartBattery"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        if (try? proc.run()) != nil {
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            if let text = String(data: data, encoding: .utf8) {
                for line in text.components(separatedBy: .newlines) {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if trimmed.contains("\"Voltage\" ="), let mv = Self.extractSignedInt(trimmed, key: "\"Voltage\" =") {
                        voltageV = Double(mv) / 1000.0
                    } else if trimmed.contains("\"InstantAmperage\" ="), let ma = Self.extractSignedInt(trimmed, key: "\"InstantAmperage\" =") {
                        amperageA = Double(ma) / 1000.0
                    } else if amperageA == 0 && trimmed.contains("\"Amperage\" ="), let ma = Self.extractSignedInt(trimmed, key: "\"Amperage\" =") {
                        amperageA = Double(ma) / 1000.0
                    } else if adapterWatts <= 0 && trimmed.contains("\"AdapterDetails\""),
                              let w = Self.extractInlineInt(trimmed, key: "\"Watts\"=") {
                        adapterWatts = Double(w)
                    }
                }
            }
        }

        let computedWatts = abs(hw.batteryWatts) > 0.05 ? hw.batteryWatts : (voltageV * amperageA)
        cachedPowerTelemetry = (
            voltageV,
            amperageA,
            computedWatts,
            adapterWatts,
            hw.externalConnected,
            Int(hw.fan1RPM),
            Int(hw.fan2RPM),
            hw.cpuTempCelsius
        )
        return cachedPowerTelemetry
    }

    private static func extractSignedInt(_ line: String, key: String) -> Int? {
        guard line.contains(key), let eqIdx = line.lastIndex(of: "=") else { return nil }
        let raw = line[line.index(after: eqIdx)...].trimmingCharacters(in: .whitespaces)
        if let signed = Int(raw) { return signed }
        if let unsigned = UInt64(raw) {
            return Int(truncatingIfNeeded: Int64(bitPattern: unsigned))
        }
        return nil
    }

    private static func extractInlineInt(_ line: String, key: String) -> Int? {
        guard let range = line.range(of: key) else { return nil }
        let tail = line[range.upperBound...]
        let digits = tail.prefix { $0.isNumber || $0 == "-" }
        return Int(digits)
    }
}
