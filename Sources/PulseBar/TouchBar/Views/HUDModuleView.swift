import AppKit
import SwiftUI

struct SparklineView: View {
    let values: [Double]
    let color: Color

    var body: some View {
        GeometryReader { geo in
            let maxVal = max(values.max() ?? 100, 20)
            let count = max(values.count - 1, 1)
            let stepX = geo.size.width / CGFloat(count)

            ZStack {
                Path { path in
                    for (idx, val) in values.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let normalized = min(max(val / maxVal, 0), 1)
                        let y = geo.size.height * (1 - CGFloat(normalized))
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: geo.size.height))
                            path.addLine(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                    path.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height))
                    path.closeSubpath()
                }
                .fill(
                    LinearGradient(
                        colors: [color.opacity(0.35), color.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )

                Path { path in
                    for (idx, val) in values.enumerated() {
                        let x = CGFloat(idx) * stepX
                        let normalized = min(max(val / maxVal, 0), 1)
                        let y = geo.size.height * (1 - CGFloat(normalized))
                        if idx == 0 {
                            path.move(to: CGPoint(x: x, y: y))
                        } else {
                            path.addLine(to: CGPoint(x: x, y: y))
                        }
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

struct HUDModuleView: View {
    let snapshot: SystemHUDSnapshot
    @State private var showExtendedMode: Bool = false
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private var cpuColor: Color {
        if snapshot.cpuUsagePercent >= 80 { return .red }
        if snapshot.cpuUsagePercent >= 50 { return .orange }
        return themeManager.accent(for: .cyan)
    }

    var body: some View {
        Group {
            if showExtendedMode {
                extendedBody
            } else {
                standardBody
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            openActivityMonitor()
        }
        .onTapGesture(count: 1) {
            showExtendedMode.toggle()
        }
    }

    private var standardBody: some View {
        HStack(spacing: 10) {
            // CPU + Sparkline
            HStack(spacing: 6) {
                SparklineView(values: snapshot.cpuHistory, color: cpuColor)
                    .frame(width: 58, height: 18)

                VStack(alignment: .leading, spacing: 0) {
                    Text("CPU")
                        .font(fontManager.font(size: 8, bold: true))
                        .foregroundColor(.white.opacity(0.5))
                    Text("\(Int(snapshot.cpuUsagePercent.rounded()))%")
                        .font(fontManager.font(size: 11, bold: true))
                        .monospacedDigit()
                        .foregroundColor(cpuColor)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // RAM
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("RAM")
                        .font(fontManager.font(size: 8, bold: true))
                        .foregroundColor(.white.opacity(0.5))
                    Text(String(format: "%.1f/%.0fG", snapshot.ramUsedGB, snapshot.ramTotalGB))
                        .font(fontManager.font(size: 10, bold: true))
                        .monospacedDigit()
                        .foregroundColor(.white)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(snapshot.ramPercent > 85 ? Color.red : themeManager.accent(for: .green))
                            .frame(width: geo.size.width * CGFloat(min(max(snapshot.ramPercent / 100.0, 0), 1)))
                    }
                }
                .frame(width: 74, height: 3)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // Network speed
            HStack(spacing: 8) {
                HStack(spacing: 3) {
                    Text("↓")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundColor(themeManager.accent(for: .green))
                    Text(formatSpeed(snapshot.netDownBytesPerSec))
                        .font(fontManager.font(size: 10, bold: false))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.9))
                }
                HStack(spacing: 3) {
                    Text("↑")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundColor(themeManager.accent(for: .purple))
                    Text(formatSpeed(snapshot.netUpBytesPerSec))
                        .font(fontManager.font(size: 10, bold: false))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.9))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)
        }
    }

    private var extendedBody: some View {
        HStack(spacing: 8) {
            // Top-1 CPU Process
            HStack(spacing: 5) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 10))
                    .foregroundColor(cpuColor)
                Text(snapshot.topProcessName.isEmpty ? "idle" : snapshot.topProcessName)
                    .font(fontManager.font(size: 10, bold: true))
                    .foregroundColor(.white)
                    .lineLimit(1)
                    .frame(maxWidth: 96, alignment: .leading)
                Text(String(format: "%.0f%%", snapshot.topProcessCPU))
                    .font(fontManager.font(size: 10, bold: true))
                    .monospacedDigit()
                    .foregroundColor(cpuColor)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // Load Average
            HStack(spacing: 4) {
                Text("LOAD")
                    .font(fontManager.font(size: 8, bold: true))
                    .foregroundColor(.white.opacity(0.5))
                Text(String(format: "%.2f %.2f %.2f", snapshot.loadAvg1, snapshot.loadAvg5, snapshot.loadAvg15))
                    .font(fontManager.font(size: 10, bold: true))
                    .monospacedDigit()
                    .foregroundColor(themeManager.accent(for: .cyan))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // Swap usage
            HStack(spacing: 4) {
                Text("SWAP")
                    .font(fontManager.font(size: 8, bold: true))
                    .foregroundColor(.white.opacity(0.5))
                Text(String(format: "%.1f/%.1fG", snapshot.swapUsedGB, snapshot.swapTotalGB))
                    .font(fontManager.font(size: 10, bold: true))
                    .monospacedDigit()
                    .foregroundColor(snapshot.swapUsedGB > 2.0 ? .orange : .white.opacity(0.9))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // PWR+ (Voltage / Amperage / Watts / Fan RPM)
            if snapshot.batteryVoltageV > 0 || snapshot.fan1RPM >= 0 {
                HStack(spacing: 4) {
                    Text("PWR+")
                        .font(fontManager.font(size: 8, bold: true))
                        .foregroundColor(.white.opacity(0.5))
                    if snapshot.batteryVoltageV > 0 {
                        Text(String(format: "%.1fV %+.1fA %.0fW", snapshot.batteryVoltageV, snapshot.batteryAmperageA, snapshot.batteryWatts))
                            .font(fontManager.font(size: 9.5, bold: true))
                            .monospacedDigit()
                            .foregroundColor(snapshot.batteryWatts > 0.5 ? themeManager.accent(for: .green) : themeManager.accent(for: .orange))
                    }
                    if snapshot.fan1RPM >= 0 {
                        Text("· \(snapshot.fan1RPM)rpm")
                            .font(fontManager.font(size: 9, bold: false))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.75))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            }
        }
    }

    private func openActivityMonitor() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func formatSpeed(_ bytesPerSec: Double) -> String {
        if bytesPerSec >= 1_073_741_824 {
            return String(format: "%.1fG/s", bytesPerSec / 1_073_741_824.0)
        } else if bytesPerSec >= 1_048_576 {
            return String(format: "%.1fM/s", bytesPerSec / 1_048_576.0)
        } else if bytesPerSec >= 1024 {
            return String(format: "%.0fK/s", bytesPerSec / 1024.0)
        } else {
            return String(format: "%.0fB/s", bytesPerSec)
        }
    }
}
