import SwiftUI

struct BluetoothModuleView: View {
    let snapshot: BluetoothSnapshot
    var onCycleOutput: () -> Void
    @ObservedObject private var fontManager = PulseFontManager.shared

    private var defaultOutputName: String {
        snapshot.audioOutputs.first(where: { $0.isDefault })?.name ?? "Audio Out"
    }

    var body: some View {
        HStack(spacing: 6) {
            if snapshot.devices.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "dot.radiowaves.left.and.right")
                        .font(.system(size: 10))
                        .foregroundColor(.blue)
                    Text("Нет BT устройств")
                        .font(fontManager.font(size: 9.5, bold: false))
                        .foregroundColor(.white.opacity(0.6))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.white.opacity(0.07))
                .cornerRadius(6)
            } else {
                ForEach(snapshot.devices.prefix(2)) { dev in
                    HStack(spacing: 5) {
                        Image(systemName: dev.kind.icon)
                            .font(.system(size: 10))
                            .foregroundColor(.cyan)

                        Text(dev.name)
                            .font(fontManager.font(size: 9.5, bold: true))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)

                        Text(batteryLabel(for: dev))
                            .font(fontManager.font(size: 9, bold: true))
                            .monospacedDigit()
                            .foregroundColor(batteryColor(for: dev))
                            .fixedSize()
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.07))
                    .cornerRadius(6)
                }
            }

            // Quick Audio Output Switcher
            Button(action: onCycleOutput) {
                HStack(spacing: 4) {
                    Image(systemName: "hifispeaker.2.fill")
                        .font(.system(size: 10))
                        .foregroundColor(.blue)
                    Text(defaultOutputName)
                        .font(fontManager.font(size: 9.5, bold: true))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.blue.opacity(0.2))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.blue.opacity(0.5), lineWidth: 1)
                )
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
        }
    }

    private func batteryLabel(for dev: BluetoothDeviceInfo) -> String {
        if let l = dev.leftBattery, let r = dev.rightBattery {
            if let c = dev.caseBattery {
                return "L\(l) R\(r) C\(c)"
            }
            return "L\(l)% R\(r)%"
        }
        if let m = dev.mainBattery {
            return "\(m)%"
        }
        return "ON"
    }

    private func batteryColor(for dev: BluetoothDeviceInfo) -> Color {
        let minVal = [dev.leftBattery, dev.rightBattery, dev.mainBattery].compactMap { $0 }.min() ?? 100
        if minVal <= 20 { return .red }
        if minVal <= 40 { return .orange }
        return .green
    }
}
