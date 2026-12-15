import SwiftUI

struct PowerModuleView: View {
    let snapshot: PulseHardwareSnapshot

    private var wattsText: String {
        let w = snapshot.batteryWatts
        if abs(w) < 0.2 {
            return snapshot.externalConnected ? "AC 0W" : "0.0W"
        }
        return w > 0 ? String(format: "+%.1fW", w) : String(format: "%.1fW", w)
    }

    private var wattsColor: Color {
        if snapshot.batteryWatts > 0.5 { return .green }
        if snapshot.batteryWatts < -25 { return .red }
        return .orange
    }

    private var tempColor: Color {
        let t = snapshot.cpuTempCelsius
        if t >= 82 { return .red }
        if t >= 65 { return .orange }
        return .cyan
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

    var body: some View {
        HStack(spacing: 8) {
            // Battery %
            HStack(spacing: 4) {
                Image(systemName: snapshot.isCharging ? "battery.100.bolt" : "battery.75")
                    .font(.system(size: 11))
                    .foregroundColor(snapshot.isCharging ? .green : (snapshot.batteryPercent < 20 ? .red : .white))
                Text("\(Int(snapshot.batteryPercent.rounded()))%")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // Live Watts
            HStack(spacing: 4) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 10))
                    .foregroundColor(wattsColor)
                Text(wattsText)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(wattsColor)
                if snapshot.externalConnected && snapshot.adapterWatts > 0 {
                    Text("/\(Int(snapshot.adapterWatts))W")
                        .font(.system(size: 9, weight: .medium, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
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
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(tempColor)
                } else {
                    Text(thermalFallbackText)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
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
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.9))
                    } else {
                        Text("\(snapshot.fan1RPM) RPM")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.9))
                    }
                } else {
                    Text("FAN AUTO")
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)
        }
    }
}
