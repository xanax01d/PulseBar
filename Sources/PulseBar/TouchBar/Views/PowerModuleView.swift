import SwiftUI

private struct BatteryExtraDetails {
    var cycleCount: Int = 0
    var healthPercent: Int = 100
    var timeRemainingMinutes: Int? = nil
    var voltageV: Double = 0
    var amperageA: Double = 0
    var adapterVoltageV: Double = 0
    var adapterAmperageA: Double = 0
    var adapterWatts: Double = 0
}

private final class PowerDetailsCache: ObservableObject {
    static let shared = PowerDetailsCache()

    @Published var details = BatteryExtraDetails()
    @Published var lowPowerEnabled: Bool = ProcessInfo.processInfo.isLowPowerModeEnabled

    private let queue = DispatchQueue(label: "com.pulsebar.powerdetails", qos: .utility)
    private var lastFetch: Date = .distantPast

    func refreshIfNeeded(force: Bool = false) {
        let now = Date()
        let lpm = ProcessInfo.processInfo.isLowPowerModeEnabled
        if lpm != lowPowerEnabled {
            DispatchQueue.main.async { self.lowPowerEnabled = lpm }
        }
        guard force || now.timeIntervalSince(lastFetch) > 10 else { return }
        lastFetch = now

        queue.async { [weak self] in
            let parsed = Self.readSmartBattery()
            let pmsetLPM = Self.readLowPowerMode()
            DispatchQueue.main.async {
                self?.details = parsed
                if let pmsetLPM = pmsetLPM {
                    self?.lowPowerEnabled = pmsetLPM
                }
            }
        }
    }

    func toggleLowPowerMode() {
        let target = lowPowerEnabled ? 0 : 1
        queue.async { [weak self] in
            let direct = Process()
            direct.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
            direct.arguments = ["-a", "lowpowermode", "\(target)"]
            direct.standardOutput = FileHandle.nullDevice
            direct.standardError = FileHandle.nullDevice
            try? direct.run()
            direct.waitUntilExit()

            if direct.terminationStatus != 0 {
                let osa = Process()
                osa.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                osa.arguments = ["-e", "do shell script \"pmset -a lowpowermode \(target)\" with administrator privileges"]
                osa.standardOutput = FileHandle.nullDevice
                osa.standardError = FileHandle.nullDevice
                try? osa.run()
                osa.waitUntilExit()
            }

            let updated = Self.readLowPowerMode() ?? (target == 1)
            DispatchQueue.main.async {
                self?.lowPowerEnabled = updated
            }
        }
    }

    private static func readLowPowerMode() -> Bool? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/pmset")
        proc.arguments = ["-g"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        guard let text = String(data: data, encoding: .utf8) else { return nil }
        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("lowpowermode") {
                let parts = trimmed.split(whereSeparator: { $0.isWhitespace })
                if let last = parts.last, let val = Int(last) {
                    return val != 0
                }
            }
        }
        return nil
    }

    private static func readSmartBattery() -> BatteryExtraDetails {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/ioreg")
        proc.arguments = ["-rn", "AppleSmartBattery"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        guard (try? proc.run()) != nil else { return BatteryExtraDetails() }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard let text = String(data: data, encoding: .utf8) else { return BatteryExtraDetails() }

        var info = BatteryExtraDetails()
        var designCap: Int = 0
        var maxCap: Int = 0
        var rawMaxCap: Int = 0

        for line in text.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if let val = extractInt(trimmed, key: "\"CycleCount\" =") {
                info.cycleCount = val
            } else if let val = extractInt(trimmed, key: "\"DesignCapacity\" =") {
                designCap = val
            } else if let val = extractInt(trimmed, key: "\"AppleRawMaxCapacity\" =") {
                rawMaxCap = val
            } else if let val = extractInt(trimmed, key: "\"MaxCapacity\" =") {
                maxCap = val
            } else if let val = extractInt(trimmed, key: "\"TimeRemaining\" =") {
                if val > 0 && val < 6000 {
                    info.timeRemainingMinutes = val
                }
            } else if trimmed.contains("\"Voltage\" ="), let mv = extractSignedInt(trimmed, key: "\"Voltage\" =") {
                info.voltageV = Double(mv) / 1000.0
            } else if trimmed.contains("\"InstantAmperage\" ="), let ma = extractSignedInt(trimmed, key: "\"InstantAmperage\" =") {
                info.amperageA = Double(ma) / 1000.0
            } else if info.amperageA == 0 && trimmed.contains("\"Amperage\" ="), let ma = extractSignedInt(trimmed, key: "\"Amperage\" =") {
                info.amperageA = Double(ma) / 1000.0
            } else if trimmed.contains("\"AdapterDetails\"") {
                if let w = extractInlineInt(trimmed, key: "\"Watts\"=") {
                    info.adapterWatts = Double(w)
                }
                if let mv = extractInlineInt(trimmed, key: "\"AdapterVoltage\"=") {
                    info.adapterVoltageV = Double(mv) / 1000.0
                }
                if let ma = extractInlineInt(trimmed, key: "\"Current\"=") {
                    info.adapterAmperageA = Double(ma) / 1000.0
                }
            }
        }

        if designCap > 0 && rawMaxCap > 0 {
            info.healthPercent = min(100, max(1, Int((Double(rawMaxCap) / Double(designCap)) * 100.0)))
        } else if maxCap > 0 && maxCap <= 100 {
            info.healthPercent = maxCap
        }
        return info
    }

    private static func extractInt(_ line: String, key: String) -> Int? {
        guard line.contains(key), let eqIdx = line.lastIndex(of: "=") else { return nil }
        let raw = line[line.index(after: eqIdx)...].trimmingCharacters(in: .whitespaces)
        return Int(raw)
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

struct PowerModuleView: View {
    let snapshot: PulseHardwareSnapshot
    @State private var showDetails: Bool = false
    @ObservedObject private var cache = PowerDetailsCache.shared
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private var batteryIcon: String {
        if snapshot.isCharging || (snapshot.externalConnected && snapshot.batteryWatts > 0.2) {
            return "battery.100.bolt"
        }
        let p = snapshot.batteryPercent
        if p >= 88 { return "battery.100" }
        if p >= 63 { return "battery.75" }
        if p >= 38 { return "battery.50" }
        if p >= 13 { return "battery.25" }
        return "battery.0"
    }

    private var wattsText: String {
        let w = snapshot.batteryWatts
        if abs(w) < 0.2 {
            return snapshot.externalConnected ? "AC 0W" : "0.0W"
        }
        return w > 0 ? String(format: "+%.1fW", w) : String(format: "%.1fW", w)
    }

    private var wattsColor: Color {
        if snapshot.batteryWatts > 0.5 { return themeManager.accent(for: .green) }
        if snapshot.batteryWatts < -25 { return .red }
        return themeManager.accent(for: .orange)
    }

    private var tempColor: Color {
        let t = snapshot.cpuTempCelsius
        if t >= 82 { return .red }
        if t >= 65 { return .orange }
        return themeManager.accent(for: .cyan)
    }

    private var thermalFallbackText: String {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: return "COOL"
        case .fair: return "WARM"
        case .serious: return "HOT"
        case .critical: return "CRIT"
        @unknown default: return "OK"
        }
    }

    private var timeRemainingText: String {
        guard let mins = cache.details.timeRemainingMinutes else {
            return snapshot.externalConnected ? "AC" : "--:--"
        }
        return String(format: "%dч%02dм", mins / 60, mins % 60)
    }

    private var telemetryDetailsText: String {
        var parts: [String] = []
        if cache.details.voltageV > 0 {
            parts.append(String(format: "%.2fV", cache.details.voltageV))
        }
        if abs(cache.details.amperageA) >= 0.01 {
            parts.append(String(format: "%+.2fA", cache.details.amperageA))
        }
        parts.append(wattsText)
        if snapshot.externalConnected {
            if cache.details.adapterVoltageV > 0 && cache.details.adapterAmperageA > 0 {
                let w = cache.details.adapterWatts > 0 ? cache.details.adapterWatts : snapshot.adapterWatts
                parts.append(String(format: "USB %.0fV/%.1fA %.0fW", cache.details.adapterVoltageV, cache.details.adapterAmperageA, w))
            } else if snapshot.adapterWatts > 0 || cache.details.adapterWatts > 0 {
                let w = snapshot.adapterWatts > 0 ? snapshot.adapterWatts : cache.details.adapterWatts
                parts.append("AC \(Int(w))W")
            }
        }
        parts.append(timeRemainingText)
        parts.append("\(cache.details.healthPercent)%")
        parts.append("\(cache.details.cycleCount)c")
        if snapshot.fan1RPM >= 0 {
            parts.append("\(snapshot.fan1RPM)rpm")
        }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 8) {
            // Battery % (tap to toggle PWR+ details)
            Button(action: {
                showDetails.toggle()
                cache.refreshIfNeeded(force: showDetails)
            }) {
                HStack(spacing: 4) {
                    Image(systemName: batteryIcon)
                        .font(.system(size: 11))
                        .foregroundColor(snapshot.isCharging ? themeManager.accent(for: .green) : (snapshot.batteryPercent < 20 ? .red : .white))
                    Text("\(Int(snapshot.batteryPercent.rounded()))%")
                        .font(fontManager.font(size: 11, bold: true))
                        .monospacedDigit()
                        .foregroundColor(.white)
                    if showDetails {
                        Text("· \(telemetryDetailsText)")
                            .font(fontManager.font(size: 9.5, bold: false))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.8))
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(showDetails ? 0.14 : 0.07))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            // Low Power Mode Pill
            Button(action: { cache.toggleLowPowerMode() }) {
                HStack(spacing: 3) {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 9.5))
                        .foregroundColor(cache.lowPowerEnabled ? .black : .yellow)
                    Text("LPM")
                        .font(fontManager.font(size: 9.5, bold: true))
                        .foregroundColor(cache.lowPowerEnabled ? .black : .white.opacity(0.85))
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 5)
                .background(cache.lowPowerEnabled ? Color.yellow : Color.white.opacity(0.07))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            if !showDetails {
                // Live Watts
                HStack(spacing: 4) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 10))
                        .foregroundColor(wattsColor)
                    Text(wattsText)
                        .font(fontManager.font(size: 11, bold: true))
                        .monospacedDigit()
                        .foregroundColor(wattsColor)
                    if snapshot.externalConnected && snapshot.adapterWatts > 0 {
                        Text("/\(Int(snapshot.adapterWatts))W")
                            .font(fontManager.font(size: 9, bold: false))
                            .foregroundColor(.white.opacity(0.5))
                    }
                    if cache.details.voltageV > 0 {
                        Text(String(format: "· %.1fV %+.1fA", cache.details.voltageV, cache.details.amperageA))
                            .font(fontManager.font(size: 9.5, bold: false))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.78))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(wattsColor.opacity(0.14))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(wattsColor.opacity(0.4), lineWidth: 1)
                )
                .cornerRadius(6)

                // CPU Temperature
                HStack(spacing: 4) {
                    Image(systemName: "thermometer.medium")
                        .font(.system(size: 11))
                        .foregroundColor(tempColor)
                    if snapshot.cpuTempCelsius > 0 {
                        Text("\(Int(snapshot.cpuTempCelsius.rounded()))°C")
                            .font(fontManager.font(size: 11, bold: true))
                            .monospacedDigit()
                            .foregroundColor(tempColor)
                    } else {
                        Text(thermalFallbackText)
                            .font(fontManager.font(size: 10, bold: true))
                            .foregroundColor(tempColor)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)

                // Fans RPM
                HStack(spacing: 4) {
                    Image(systemName: "fanblades.fill")
                        .font(.system(size: 10))
                        .foregroundColor(snapshot.fan1RPM > 2500 ? .orange : .white.opacity(0.7))
                    if snapshot.fan1RPM >= 0 {
                        if snapshot.fan2RPM >= 0 {
                            Text("\(snapshot.fan1RPM)/\(snapshot.fan2RPM)")
                                .font(fontManager.font(size: 10, bold: true))
                                .monospacedDigit()
                                .foregroundColor(.white.opacity(0.9))
                        } else {
                            Text("\(snapshot.fan1RPM) RPM")
                                .font(fontManager.font(size: 10, bold: true))
                                .monospacedDigit()
                                .foregroundColor(.white.opacity(0.9))
                        }
                    } else {
                        Text("FAN AUTO")
                            .font(fontManager.font(size: 9, bold: true))
                            .foregroundColor(.white.opacity(0.6))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            }
        }
        .onAppear {
            cache.refreshIfNeeded()
        }
    }
}
