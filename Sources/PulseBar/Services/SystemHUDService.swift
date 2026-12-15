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
}

final class SystemHUDService {
    private var prevCPUTicks: (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64)?
    private var prevNetBytes: (rx: UInt64, tx: UInt64, time: Date)?
    private var history: [Double] = Array(repeating: 0, count: 24)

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

        var totalRx: UInt64 = 0
        var totalTx: UInt64 = 0

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && !isLoopback, let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK) {
                let name = String(cString: current.pointee.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("utun") == false && name.hasPrefix("pdp_ip") {
                    if let data = current.pointee.ifa_data?.assumingMemoryBound(to: if_data.self) {
                        totalRx += UInt64(data.pointee.ifi_ibytes)
                        totalTx += UInt64(data.pointee.ifi_obytes)
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }

        let now = Date()
        defer {
            prevNetBytes = (totalRx, totalTx, now)
        }

        guard let prev = prevNetBytes else { return (0, 0) }
        let dt = now.timeIntervalSince(prev.time)
        guard dt > 0.05 else { return (0, 0) }

        let dRx = totalRx >= prev.rx ? Double(totalRx - prev.rx) / dt : 0
        let dTx = totalTx >= prev.tx ? Double(totalTx - prev.tx) / dt : 0
        return (dRx, dTx)
    }
}
