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

    private var cpuColor: Color {
        if snapshot.cpuUsagePercent >= 80 { return .red }
        if snapshot.cpuUsagePercent >= 50 { return .orange }
        return .cyan
    }

    var body: some View {
        HStack(spacing: 10) {
            // CPU + Sparkline
            HStack(spacing: 6) {
                SparklineView(values: snapshot.cpuHistory, color: cpuColor)
                    .frame(width: 58, height: 18)

                VStack(alignment: .leading, spacing: 0) {
                    Text("CPU")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                    Text("\(Int(snapshot.cpuUsagePercent.rounded()))%")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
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
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.5))
                    Text(String(format: "%.1f/%.0fG", snapshot.ramUsedGB, snapshot.ramTotalGB))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(.white)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(snapshot.ramPercent > 85 ? Color.red : Color.green)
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
                        .foregroundColor(.green)
                    Text(formatSpeed(snapshot.netDownBytesPerSec))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(.white.opacity(0.9))
                }
                HStack(spacing: 3) {
                    Text("↑")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundColor(.purple)
                    Text(formatSpeed(snapshot.netUpBytesPerSec))
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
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

    private func formatSpeed(_ bytesPerSec: Double) -> String {
        if bytesPerSec >= 1_048_576 {
            return String(format: "%.1fM", bytesPerSec / 1_048_576.0)
        } else if bytesPerSec >= 1024 {
            return String(format: "%.0fK", bytesPerSec / 1024.0)
        } else {
            return String(format: "%.0fB", bytesPerSec)
        }
    }
}
