import AppKit
import SwiftUI

struct VPNModuleView: View {
    let snapshot: VPNSnapshot
    var onRefresh: () -> Void

    @State private var copied = false

    var body: some View {
        HStack(spacing: 6) {
            // VPN Tunnel Status
            HStack(spacing: 4) {
                Image(systemName: snapshot.isVPNActive ? "lock.shield.fill" : "shield.slash")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(snapshot.isVPNActive ? .green : .orange)
                Text(snapshot.isVPNActive ? "VPN" : "DIRECT")
                    .font(.system(size: 10, weight: .heavy, design: .monospaced))
                    .foregroundColor(snapshot.isVPNActive ? .green : .orange)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background((snapshot.isVPNActive ? Color.green : Color.orange).opacity(0.15))
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke((snapshot.isVPNActive ? Color.green : Color.orange).opacity(0.4), lineWidth: 1)
            )
            .cornerRadius(6)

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
            Button(action: onRefresh) {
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

    private func copyIP() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(snapshot.externalIP, forType: .string)
        copied = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            copied = false
        }
    }
}
