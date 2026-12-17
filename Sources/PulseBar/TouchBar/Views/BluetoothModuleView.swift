import SwiftUI

struct BluetoothModuleView: View {
    let snapshot: BluetoothSnapshot
    var onCycleOutput: () -> Void
    var onRefresh: (() -> Void)? = nil
    @State private var pendingAddresses: Set<String> = []
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private var defaultOutputName: String {
        snapshot.audioOutputs.first(where: { $0.isDefault })?.name ?? "Audio Out"
    }

    var body: some View {
        HStack(spacing: 6) {
            if snapshot.devices.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 10))
                        .foregroundColor(themeManager.accent(for: .blue))
                    Text("Нет BT устройств")
                        .font(fontManager.font(size: 9.5, bold: false))
                        .foregroundColor(.white.opacity(0.6))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(snapshot.devices) { dev in
                            let isPending = dev.address.map { pendingAddresses.contains($0) } ?? false
                            Button(action: {
                                guard let addr = dev.address else { return }
                                PulseFeedbackService.shared.playTap()
                                pendingAddresses.insert(addr)
                                BluetoothService.toggleDeviceConnection(address: addr) {
                                    onRefresh?()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                                        pendingAddresses.remove(addr)
                                        onRefresh?()
                                    }
                                }
                            }) {
                                HStack(spacing: 5) {
                                    Image(systemName: dev.kind.icon)
                                        .font(.system(size: 10))
                                        .foregroundColor(dev.isConnected ? (dev.hasLowBattery ? .orange : themeManager.accent(for: .cyan)) : .white.opacity(0.4))

                                    Text(dev.name)
                                        .font(fontManager.font(size: 9.5, bold: dev.isConnected))
                                        .foregroundColor(dev.isConnected ? .white : .white.opacity(0.55))
                                        .lineLimit(1)
                                        .frame(maxWidth: 104, alignment: .leading)

                                    if dev.hasLowBattery {
                                        Image(systemName: "exclamationmark.triangle.fill")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundColor((dev.lowestBattery ?? 100) < 10 ? .red : .orange)
                                    }

                                    Text(isPending ? "..." : batteryLabel(for: dev))
                                        .font(fontManager.font(size: 9, bold: true))
                                        .monospacedDigit()
                                        .foregroundColor(dev.isConnected ? batteryColor(for: dev) : .white.opacity(0.4))
                                        .fixedSize()
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .background(
                                    dev.hasLowBattery
                                        ? Color.red.opacity(0.16)
                                        : (dev.isConnected ? Color.white.opacity(0.11) : Color.white.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(
                                            dev.hasLowBattery
                                                ? Color.orange.opacity(0.75)
                                                : (dev.isConnected ? themeManager.accent(for: .cyan).opacity(0.35) : Color.clear),
                                            lineWidth: 1
                                        )
                                )
                                .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Quick Audio Output Switcher
            Button(action: onCycleOutput) {
                HStack(spacing: 4) {
                    Image(systemName: "hifispeaker.2.fill")
                        .font(.system(size: 10))
                        .foregroundColor(themeManager.accent(for: .blue))
                    Text(defaultOutputName)
                        .font(fontManager.font(size: 9.5, bold: true))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .frame(maxWidth: 110, alignment: .leading)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(themeManager.accent(for: .blue).opacity(0.2))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(themeManager.accent(for: .blue).opacity(0.5), lineWidth: 1)
                )
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
    }

    private func batteryLabel(for dev: BluetoothDeviceInfo) -> String {
        guard dev.isConnected else { return "OFF" }
        var parts: [String] = []
        if let l = dev.leftBattery { parts.append("L\(l)") }
        if let r = dev.rightBattery { parts.append("R\(r)") }
        if let c = dev.caseBattery { parts.append("C\(c)") }
        if !parts.isEmpty {
            return parts.joined(separator: "·")
        }
        if let m = dev.mainBattery {
            return "\(m)%"
        }
        return "ON"
    }

    private func batteryColor(for dev: BluetoothDeviceInfo) -> Color {
        let minVal = dev.lowestBattery ?? 100
        if minVal < 15 { return .red }
        if minVal <= 30 { return .orange }
        return .green
    }
}
