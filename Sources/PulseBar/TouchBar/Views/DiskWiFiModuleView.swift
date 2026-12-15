import SwiftUI

struct DiskWiFiModuleView: View {
    let snapshot: StorageWiFiSnapshot
    var onEmptyTrash: () -> Void

    private var rssiColor: Color {
        if !snapshot.wifiConnected { return .red }
        if snapshot.rssiDbm >= -62 { return .green }
        if snapshot.rssiDbm >= -75 { return .yellow }
        return .orange
    }

    private var ssdColor: Color {
        if snapshot.ssdFreeGB < 15 { return .red }
        if snapshot.ssdFreeGB < 40 { return .orange }
        return .cyan
    }

    private var trashLabel: String {
        let mb = Double(snapshot.trashBytes) / 1_048_576.0
        if mb >= 1024 {
            return String(format: "%.1fG", mb / 1024.0)
        } else if mb >= 1 {
            return String(format: "%.0fM", mb)
        } else {
            return "Пусто"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            // Wi-Fi Signal & Link Rate
            HStack(spacing: 5) {
                Image(systemName: snapshot.wifiConnected ? "wifi" : "wifi.slash")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(rssiColor)
                if snapshot.wifiConnected {
                    Text("\(snapshot.rssiDbm)dBm")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(rssiColor)
                    if snapshot.transmitRateMbps > 0 {
                        Text("\(Int(snapshot.transmitRateMbps.rounded()))M")
                            .font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundColor(.white.opacity(0.65))
                    }
                } else {
                    Text("OFF")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(.red)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // SSD Free / Total
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("SSD")
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.55))
                    Text(String(format: "%.0fG free", snapshot.ssdFreeGB))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundColor(ssdColor)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.14))
                        Capsule()
                            .fill(ssdColor)
                            .frame(width: geo.size.width * CGFloat(snapshot.ssdUsedPercent / 100.0))
                    }
                }
                .frame(width: 80, height: 3)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.07))
            .cornerRadius(6)

            // Trash Quick Clean
            Button(action: onEmptyTrash) {
                HStack(spacing: 4) {
                    Image(systemName: snapshot.trashBytes > 0 ? "trash.fill" : "trash")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(snapshot.trashBytes > 0 ? .orange : .white.opacity(0.5))
                    Text(trashLabel)
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(snapshot.trashBytes > 0 ? .white : .white.opacity(0.5))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(snapshot.trashBytes > 0 ? Color.orange.opacity(0.18) : Color.white.opacity(0.06))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
            .disabled(snapshot.trashBytes == 0)
        }
    }
}
