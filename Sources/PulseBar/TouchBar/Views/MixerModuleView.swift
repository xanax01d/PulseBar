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
    var onEditingChanged: ((Bool) -> Void)? = nil
    var onChanged: (Double) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onChanged: onChanged, onEditingChanged: onEditingChanged)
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
        context.coordinator.onEditingChanged = onEditingChanged
        if let cell = nsView.cell as? PulseSliderCell {
            cell.fillColor = tintColor
        }
        if !context.coordinator.isEditing && abs(nsView.doubleValue - value) > 0.0005 {
            nsView.doubleValue = value
        }
        nsView.needsDisplay = true
    }

    final class Coordinator: NSObject {
        var onChanged: (Double) -> Void
        var onEditingChanged: ((Bool) -> Void)?
        var isEditing: Bool = false
        private var lastHapticValue: Double = -1
        private var endEditingWorkItem: DispatchWorkItem?

        init(onChanged: @escaping (Double) -> Void, onEditingChanged: ((Bool) -> Void)?) {
            self.onChanged = onChanged
            self.onEditingChanged = onEditingChanged
        }

        @objc func valueChanged(_ sender: NSSlider) {
            if !isEditing {
                isEditing = true
                onEditingChanged?(true)
            }

            let val = sender.doubleValue
            if lastHapticValue < 0 || abs(val - lastHapticValue) >= 0.06 || val <= 0.005 || val >= 0.995 {
                if abs(val - lastHapticValue) >= 0.02 || lastHapticValue < 0 {
                    lastHapticValue = val
                    PulseFeedbackService.shared.playTap()
                }
            }
            onChanged(val)

            endEditingWorkItem?.cancel()
            if NSApp.currentEvent?.type == .leftMouseUp {
                isEditing = false
                onEditingChanged?(false)
            } else {
                let item = DispatchWorkItem { [weak self] in
                    guard let self = self else { return }
                    self.isEditing = false
                    self.onEditingChanged?(false)
                }
                endEditingWorkItem = item
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.48, execute: item)
            }
        }
    }
}

struct MixerModuleView: View {
    let snapshot: MixerSnapshot
    var onSetVolume: (String, Double) -> Void
    var onToggleMute: (String, Bool) -> Void
    var onSetAllMuted: ((Bool) -> Void)? = nil

    @State private var localOverrides: [String: Double] = [:]
    @State private var draggingChannels: Set<String> = []
    @State private var cooldownUntil: [String: Date] = [:]
    @State private var selectedChannelID: String = "master"

    @AppStorage(AudioMixerService.voiceDuckingDefaultsKey) private var voiceDuckingEnabled: Bool = false
    @AppStorage(AudioMixerService.autoPauseOnCallDefaultsKey) private var autoPauseOnCallEnabled: Bool = false
    @AppStorage(AudioMixerService.safeVolumeGuardDefaultsKey) private var safeVolumeGuardEnabled: Bool = true
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private var allMuted: Bool {
        !snapshot.channels.isEmpty && snapshot.channels.allSatisfy { $0.isMuted }
    }

    private var targetPresetChannelID: String {
        if snapshot.channels.contains(where: { $0.id == selectedChannelID }) {
            return selectedChannelID
        }
        return snapshot.channels.first?.id ?? "master"
    }

    var body: some View {
        HStack(spacing: 5) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(snapshot.channels) { ch in
                        let hasOverride = (localOverrides[ch.id] != nil)
                        let activeVol = localOverrides[ch.id] ?? ch.volume
                        let sliderVal = hasOverride ? activeVol : (ch.isMuted ? 0 : activeVol)
                        let (accent, nsAccent) = colors(for: ch, hasOverride: hasOverride)
                        let isSelected = (ch.id == targetPresetChannelID)
                        let isScreamingTab = (ch.subtitle != nil && ch.isPlayingAudio)

                        HStack(spacing: 5) {
                            Button(action: {
                                PulseFeedbackService.shared.playTap()
                                localOverrides.removeValue(forKey: ch.id)
                                onToggleMute(ch.id, ch.isMuted)
                            }) {
                                Image(systemName: ch.icon)
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundColor(isScreamingTab ? .orange : accent)
                                    .frame(width: 14, height: 20)
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 1) {
                                HStack(spacing: 3) {
                                    Circle()
                                        .fill(ch.isPlayingAudio ? (isScreamingTab ? Color.orange : Color.green) : Color.white.opacity(0.22))
                                        .frame(width: 4.5, height: 4.5)

                                    Text(ch.name)
                                        .font(fontManager.font(size: 8, bold: true))
                                        .foregroundColor(isScreamingTab ? .orange : accent)

                                    if let sub = ch.subtitle, !sub.isEmpty {
                                        Text(sub)
                                            .font(fontManager.font(size: 7.5, bold: ch.isPlayingAudio))
                                            .foregroundColor(ch.isPlayingAudio ? .orange : .white.opacity(0.55))
                                            .lineLimit(1)
                                            .frame(maxWidth: 48, alignment: .leading)
                                    }

                                    Text((!hasOverride && ch.isMuted) ? "MUTE" : "\(Int((activeVol * 100).rounded()))%")
                                        .font(fontManager.font(size: 8, bold: true))
                                        .monospacedDigit()
                                        .foregroundColor(.white.opacity(0.85))
                                }
                                .fixedSize(horizontal: true, vertical: false)
                                .onTapGesture {
                                    PulseFeedbackService.shared.playTap()
                                    selectedChannelID = ch.id
                                }

                                TouchBarSlider(
                                    value: sliderVal,
                                    tintColor: nsAccent,
                                    onEditingChanged: { editing in
                                        if editing {
                                            draggingChannels.insert(ch.id)
                                            selectedChannelID = ch.id
                                        } else {
                                            draggingChannels.remove(ch.id)
                                            let until = Date().addingTimeInterval(0.35)
                                            cooldownUntil[ch.id] = until
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
                                                if !draggingChannels.contains(ch.id),
                                                   Date() >= (cooldownUntil[ch.id] ?? .distantPast) {
                                                    localOverrides.removeValue(forKey: ch.id)
                                                }
                                            }
                                        }
                                    }
                                ) { newVal in
                                    localOverrides[ch.id] = newVal
                                    onSetVolume(ch.id, newVal)
                                }
                                .frame(width: ch.subtitle != nil ? 82 : 64, height: 12)
                            }
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            (!hasOverride && ch.isMuted)
                                ? Color.red.opacity(0.14)
                                : (isScreamingTab ? Color.orange.opacity(0.18) : accent.opacity(isSelected ? 0.18 : 0.10))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke((isScreamingTab ? Color.orange : accent).opacity(isSelected ? 0.65 : 0.30), lineWidth: 1)
                        )
                        .cornerRadius(6)
                    }
                }
            }
            .onChange(of: snapshot.channels.map { "\($0.id):\($0.volume):\($0.isMuted)" }) { _ in
                let now = Date()
                for ch in snapshot.channels {
                    if !draggingChannels.contains(ch.id) && now >= (cooldownUntil[ch.id] ?? .distantPast) {
                        localOverrides.removeValue(forKey: ch.id)
                    }
                }
            }

            // Quick presets + Mute All + Voice Ducking + Auto-Pause + Safe Guard
            HStack(spacing: 3) {
                ForEach([15, 50, 100], id: \.self) { pct in
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        let target = targetPresetChannelID
                        let vol = Double(pct) / 100.0
                        localOverrides[target] = vol
                        cooldownUntil[target] = Date().addingTimeInterval(0.35)
                        onSetVolume(target, vol)
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.36) {
                            if !draggingChannels.contains(target),
                               Date() >= (cooldownUntil[target] ?? .distantPast) {
                                localOverrides.removeValue(forKey: target)
                            }
                        }
                    }) {
                        Text("\(pct)%")
                            .font(fontManager.font(size: 8, bold: true))
                            .monospacedDigit()
                            .foregroundColor(.white.opacity(0.9))
                            .padding(.horizontal, 5)
                            .frame(height: 24)
                            .background(Color.white.opacity(0.10))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    let shouldMute = !allMuted
                    if let onSetAllMuted = onSetAllMuted {
                        onSetAllMuted(shouldMute)
                    } else {
                        for ch in snapshot.channels where ch.isMuted != shouldMute {
                            onToggleMute(ch.id, ch.isMuted)
                        }
                    }
                }) {
                    Image(systemName: allMuted ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(allMuted ? .red : .white.opacity(0.9))
                        .frame(width: 24, height: 24)
                        .background(allMuted ? Color.red.opacity(0.22) : Color.white.opacity(0.10))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    voiceDuckingEnabled.toggle()
                }) {
                    HStack(spacing: 2) {
                        Image(systemName: "waveform.and.mic")
                            .font(.system(size: 9, weight: .bold))
                        Text("DUCK")
                            .font(fontManager.font(size: 8, bold: true))
                    }
                    .foregroundColor(voiceDuckingEnabled ? .black : .white.opacity(0.8))
                    .padding(.horizontal, 5)
                    .frame(height: 24)
                    .background(voiceDuckingEnabled ? themeManager.accent(for: .orange) : Color.white.opacity(0.10))
                    .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    autoPauseOnCallEnabled.toggle()
                }) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(autoPauseOnCallEnabled ? .black : .white.opacity(0.75))
                        .frame(width: 22, height: 24)
                        .background(autoPauseOnCallEnabled ? themeManager.accent(for: .cyan) : Color.white.opacity(0.10))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    safeVolumeGuardEnabled.toggle()
                }) {
                    Image(systemName: "ear.trianglebadge.exclamationmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(safeVolumeGuardEnabled ? .black : .white.opacity(0.75))
                        .frame(width: 22, height: 24)
                        .background(safeVolumeGuardEnabled ? themeManager.accent(for: .green) : Color.white.opacity(0.10))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func colors(for channel: MixerChannel, hasOverride: Bool) -> (Color, NSColor) {
        if channel.isMuted && !hasOverride {
            return (.red, .systemRed)
        }
        let base: Color
        let nsBase: NSColor
        switch channel.id {
        case "master":
            base = themeManager.accent(for: .cyan)
            nsBase = themeManager.currentTheme == .neon ? .systemCyan : nsColor(for: base)
        case "mic":
            base = themeManager.accent(for: .pink)
            nsBase = themeManager.currentTheme == .neon ? .systemPink : nsColor(for: base)
        case "spotify":
            base = themeManager.accent(for: .green)
            nsBase = themeManager.currentTheme == .neon ? .systemGreen : nsColor(for: base)
        case "music":
            base = themeManager.accent(for: .red)
            nsBase = themeManager.currentTheme == .neon ? .systemRed : nsColor(for: base)
        case "vlc":
            base = themeManager.accent(for: .orange)
            nsBase = themeManager.currentTheme == .neon ? .systemOrange : nsColor(for: base)
        default:
            base = themeManager.accent(for: .purple)
            nsBase = themeManager.currentTheme == .neon ? .systemPurple : nsColor(for: base)
        }
        return (base, nsBase)
    }

    private func nsColor(for color: Color) -> NSColor {
        switch themeManager.currentTheme {
        case .matrix: return .systemGreen
        case .amber: return .systemOrange
        case .monochrome: return .white
        case .neon: return .systemPurple
        }
    }
}
