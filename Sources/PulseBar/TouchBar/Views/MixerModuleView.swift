import AppKit
import SwiftUI

final class PulseSliderCell: NSSliderCell {
    var fillColor: NSColor = .systemPurple

    override func drawBar(inside rect: NSRect, flipped: Bool) {
        let barHeight: CGFloat = 4
        let barRect = NSRect(
            x: rect.minX,
            y: rect.midY - barHeight / 2,
            width: rect.width,
            height: barHeight
        )
        let bgPath = NSBezierPath(roundedRect: barRect, xRadius: 2, yRadius: 2)
        NSColor.white.withAlphaComponent(0.18).setFill()
        bgPath.fill()

        let range = maxValue - minValue
        let pct = range > 0 ? CGFloat((doubleValue - minValue) / range) : 0
        let fillRect = NSRect(
            x: barRect.minX,
            y: barRect.minY,
            width: max(0, barRect.width * min(1, max(0, pct))),
            height: barHeight
        )
        let fillPath = NSBezierPath(roundedRect: fillRect, xRadius: 2, yRadius: 2)
        fillColor.setFill()
        fillPath.fill()
    }

    override func drawKnob(_ knobRect: NSRect) {
        let size: CGFloat = 10
        let circleRect = NSRect(
            x: knobRect.midX - size / 2,
            y: knobRect.midY - size / 2,
            width: size,
            height: size
        )
        let path = NSBezierPath(ovalIn: circleRect)
        NSColor.white.setFill()
        path.fill()
    }

    override func knobRect(flipped: Bool) -> NSRect {
        let track = barRect(flipped: flipped)
        let range = maxValue - minValue
        let pct = range > 0 ? CGFloat((doubleValue - minValue) / range) : 0
        let x = track.minX + (track.width - 10) * min(1, max(0, pct))
        return NSRect(x: x, y: track.midY - 7, width: 10, height: 14)
    }
}

struct TouchBarSlider: NSViewRepresentable {
    var value: Double
    var tintColor: NSColor
    var onChanged: (Double) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onChanged: onChanged)
    }

    func makeNSView(context: Context) -> NSSlider {
        let slider = NSSlider(frame: .zero)
        let cell = PulseSliderCell()
        cell.fillColor = tintColor
        slider.cell = cell
        slider.minValue = 0
        slider.maxValue = 1
        slider.doubleValue = value
        slider.target = context.coordinator
        slider.action = #selector(Coordinator.valueChanged(_:))
        slider.isContinuous = true
        return slider
    }

    func updateNSView(_ nsView: NSSlider, context: Context) {
        context.coordinator.onChanged = onChanged
        if let cell = nsView.cell as? PulseSliderCell {
            cell.fillColor = tintColor
        }
        if abs(nsView.doubleValue - value) > 0.0005 {
            nsView.doubleValue = value
        }
        nsView.needsDisplay = true
    }

    final class Coordinator: NSObject {
        var onChanged: (Double) -> Void
        private var lastHapticValue: Double = -1

        init(onChanged: @escaping (Double) -> Void) {
            self.onChanged = onChanged
        }

        @objc func valueChanged(_ sender: NSSlider) {
            let val = sender.doubleValue
            if lastHapticValue < 0 || abs(val - lastHapticValue) >= 0.06 || val <= 0.005 || val >= 0.995 {
                if abs(val - lastHapticValue) >= 0.02 || lastHapticValue < 0 {
                    lastHapticValue = val
                    PulseFeedbackService.shared.playTap()
                }
            }
            onChanged(val)
        }
    }
}

struct MixerModuleView: View {
    let snapshot: MixerSnapshot
    var onSetVolume: (String, Double) -> Void
    var onToggleMute: (String, Bool) -> Void

    @State private var localOverrides: [String: Double] = [:]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(snapshot.channels.prefix(4)) { ch in
                let activeVol = localOverrides[ch.id] ?? ch.volume
                let (accent, nsAccent) = colors(for: ch)

                HStack(spacing: 5) {
                    Button(action: { onToggleMute(ch.id, ch.isMuted) }) {
                        Image(systemName: ch.icon)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(accent)
                            .frame(width: 14, height: 20)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 3) {
                            Text(ch.name)
                                .font(.system(size: 8, weight: .heavy, design: .monospaced))
                                .foregroundColor(accent)
                            Text(ch.isMuted ? "MUTE" : "\(Int((activeVol * 100).rounded()))%")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .monospacedDigit()
                                .foregroundColor(.white.opacity(0.85))
                        }
                        .fixedSize(horizontal: true, vertical: false)

                        TouchBarSlider(
                            value: ch.isMuted ? 0 : activeVol,
                            tintColor: nsAccent
                        ) { newVal in
                            localOverrides[ch.id] = newVal
                            onSetVolume(ch.id, newVal)
                        }
                        .frame(width: 68, height: 12)
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(ch.isMuted ? Color.red.opacity(0.14) : accent.opacity(0.12))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(accent.opacity(0.35), lineWidth: 1)
                )
                .cornerRadius(6)
            }
        }
    }

    private func colors(for channel: MixerChannel) -> (Color, NSColor) {
        if channel.isMuted {
            return (.red, .systemRed)
        }
        switch channel.id {
        case "master":
            return (.cyan, .systemCyan)
        case "mic":
            return (.pink, .systemPink)
        case "spotify":
            return (.green, .systemGreen)
        case "music":
            return (.red, .systemRed)
        default:
            return (.purple, .systemPurple)
        }
    }
}
