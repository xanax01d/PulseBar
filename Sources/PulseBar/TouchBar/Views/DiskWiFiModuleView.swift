import AppKit
import SwiftUI

struct DiskWiFiModuleView: View {
    let snapshot: StorageWiFiSnapshot
    var onEmptyTrash: () -> Void

    @State private var confirmTrash: Bool = false
    @State private var confirmToken: UUID = UUID()
    @State private var wifiViewMode: Int = 0 // 0: dBm/rate, 1: SSID + band/ch, 2: IP copied
    @State private var ejectedPaths: Set<String> = []
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private var rssiColor: Color {
        if !snapshot.wifiConnected { return .red }
        if snapshot.rssiDbm >= -62 { return themeManager.accent(for: .green) }
        if snapshot.rssiDbm >= -75 { return .yellow }
        return .orange
    }

    private var ssdColor: Color {
        if snapshot.ssdFreeGB < 15 { return .red }
        if snapshot.ssdFreeGB < 40 { return .orange }
        return themeManager.accent(for: .cyan)
    }

    private var trashLabel: String {
        if confirmTrash {
            return "Точно?"
        }
        let mb = Double(snapshot.trashBytes) / 1_048_576.0
        if mb >= 1024 {
            return String(format: "%.1fG", mb / 1024.0)
        } else if mb >= 1 {
            return String(format: "%.0fM", mb)
        } else {
            return "Пусто"
        }
    }

    private var visibleVolumes: [ExternalVolumeInfo] {
        snapshot.externalVolumes.filter { !ejectedPaths.contains($0.id) }
    }

    var body: some View {
        HStack(spacing: 8) {
            // Wi-Fi Signal & Link Rate / SSID / Copy IP
            Button(action: handleWiFiTap) {
                HStack(spacing: 5) {
                    Image(systemName: snapshot.wifiConnected ? "wifi" : "wifi.slash")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(rssiColor)
                    if snapshot.wifiConnected {
                        if wifiViewMode == 2, let ip = snapshot.localIP {
                            Text("IP: \(ip)")
                                .font(fontManager.font(size: 9.5, bold: true))
                                .monospacedDigit()
                                .foregroundColor(themeManager.accent(for: .cyan))
                        } else if wifiViewMode == 1 {
                            let ssid = snapshot.wifiSSID ?? "Wi-Fi"
                            let band = snapshot.wifiBand ?? ""
                            let ch = snapshot.wifiChannel.map { "ch\($0)" } ?? ""
                            let extra = [band, ch].filter { !$0.isEmpty }.joined(separator: " ")
                            Text(extra.isEmpty ? ssid : "\(ssid) · \(extra)")
                                .font(fontManager.font(size: 9.5, bold: true))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .frame(maxWidth: 130, alignment: .leading)
                        } else {
                            Text("\(snapshot.rssiDbm)dBm")
                                .font(fontManager.font(size: 10, bold: true))
                                .monospacedDigit()
                                .foregroundColor(rssiColor)
                            if snapshot.transmitRateMbps > 0 {
                                Text("\(Int(snapshot.transmitRateMbps.rounded()))M")
                                    .font(fontManager.font(size: 9, bold: false))
                                    .foregroundColor(.white.opacity(0.65))
                            }
                        }
                    } else {
                        Text("OFF")
                            .font(fontManager.font(size: 10, bold: true))
                            .foregroundColor(.red)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            // SSD Free / Total
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text("SSD")
                        .font(fontManager.font(size: 8, bold: true))
                        .foregroundColor(.white.opacity(0.55))
                    Text(String(format: "%.0fG free", snapshot.ssdFreeGB))
                        .font(fontManager.font(size: 10, bold: true))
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

            // Mounted External Volumes
            ForEach(visibleVolumes.prefix(2)) { vol in
                Button(action: {
                    ejectedPaths.insert(vol.id)
                    StorageWiFiService.ejectVolume(at: vol.url) { ok in
                        if !ok {
                            ejectedPaths.remove(vol.id)
                        }
                    }
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "externaldrive.fill")
                            .font(.system(size: 9.5))
                            .foregroundColor(themeManager.accent(for: .cyan))
                        Text(vol.name)
                            .font(fontManager.font(size: 9.5, bold: true))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .frame(maxWidth: 68, alignment: .leading)
                        Image(systemName: "eject.fill")
                            .font(.system(size: 8.5))
                            .foregroundColor(.white.opacity(0.75))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.07))
                    .cornerRadius(6)
                }
                .buttonStyle(.plain)
            }

            // Safe Trash Quick Clean
            Button(action: handleTrashTap) {
                HStack(spacing: 4) {
                    Image(systemName: confirmTrash ? "exclamationmark.triangle.fill" : (snapshot.trashBytes > 0 ? "trash.fill" : "trash"))
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(confirmTrash ? .red : (snapshot.trashBytes > 0 ? .orange : .white.opacity(0.5)))
                    Text(trashLabel)
                        .font(fontManager.font(size: 10, bold: true))
                        .foregroundColor(confirmTrash ? .white : (snapshot.trashBytes > 0 ? .white : .white.opacity(0.5)))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(confirmTrash ? Color.red.opacity(0.45) : (snapshot.trashBytes > 0 ? Color.orange.opacity(0.18) : Color.white.opacity(0.06)))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
            .disabled(snapshot.trashBytes == 0 && !confirmTrash)
        }
    }

    private func handleWiFiTap() {
        guard snapshot.wifiConnected else { return }
        if wifiViewMode == 0 {
            wifiViewMode = 1
        } else if wifiViewMode == 1 {
            if let ip = snapshot.localIP {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(ip, forType: .string)
                wifiViewMode = 2
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                    if wifiViewMode == 2 {
                        wifiViewMode = 0
                    }
                }
            } else {
                wifiViewMode = 0
            }
        } else {
            wifiViewMode = 0
        }
    }

    private func handleTrashTap() {
        if confirmTrash {
            confirmTrash = false
            onEmptyTrash()
        } else {
            confirmTrash = true
            let token = UUID()
            confirmToken = token
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                if confirmToken == token {
                    confirmTrash = false
                }
            }
        }
    }
}
