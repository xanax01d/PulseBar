import AppKit
import SwiftUI

struct VPNModuleView: View {
    let snapshot: VPNSnapshot
    var onRefresh: () -> Void
    var onToggleVPN: (() -> Void)? = nil

    @State private var copied = false
    @State private var isToggling = false

    var body: some View {
        HStack(spacing: 6) {
            // VPN Tunnel Status (tap to toggle if configured macOS VPN exists)
            Button(action: handleVPNToggle) {
                HStack(spacing: 4) {
                    Image(systemName: snapshot.isVPNActive ? "lock.shield.fill" : "shield.slash")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(snapshot.isVPNActive ? .green : .orange)
                    Text(statusLabel)
                        .font(.system(size: 10, weight: .heavy, design: .monospaced))
                        .foregroundColor(snapshot.isVPNActive ? .green : .orange)
                        .lineLimit(1)
                        .fixedSize()
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background((snapshot.isVPNActive ? Color.green : Color.orange).opacity(0.15))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke((snapshot.isVPNActive ? Color.green : Color.orange).opacity(0.4), lineWidth: 1)
                )
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            // Country Flag + Location
            if !snapshot.countryCode.isEmpty {
                HStack(spacing: 4) {
                    Text(snapshot.flagEmoji)
                        .font(.system(size: 12))
                    Text(snapshot.city.isEmpty ? snapshot.countryName : snapshot.city)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundColor(.white.opacity(0.9))
                        .lineLimit(1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            }

            // External IP (tap to copy)
            Button(action: copyIP) {
                Text(copied ? "COPIED!" : snapshot.externalIP)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundColor(copied ? .green : .cyan)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)

            // Refresh button
            Button(action: {
                PulseFeedbackService.shared.playTap()
                onRefresh()
            }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)
        }
    }

    private var statusLabel: String {
        if isToggling { return "VPN..." }
        if snapshot.isVPNActive {
            return snapshot.vpnInterface.isEmpty ? "VPN" : "VPN·\(snapshot.vpnInterface)"
        }
        return "DIRECT"
    }

    private func handleVPNToggle() {
        PulseFeedbackService.shared.playTap()
        if let custom = onToggleVPN {
            custom()
            return
        }
        guard snapshot.hasConfiguredVPN, !isToggling else {
            onRefresh()
            return
        }
        isToggling = true
        VPNRadarService.togglePrimaryVPN { _ in
            isToggling = false
            onRefresh()
        }
    }

    private func copyIP() {
        let ip = snapshot.externalIP
        guard !ip.isEmpty, ip != "...", ip != "offline" else { return }
        PulseFeedbackService.shared.playTap()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ip, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            copied = false
        }
    }
}
