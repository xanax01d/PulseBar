import SwiftUI

struct MidiRibbonView: View {
    @ObservedObject var midi: MidiRibbonService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    init(midi: MidiRibbonService = .shared) {
        self.midi = midi
    }

    private var accent: Color {
        themeManager.accent(for: midi.mode.accentColor)
    }

    var body: some View {
        HStack(spacing: 6) {
            Button(action: {
                PulseFeedbackService.shared.playTap()
                midi.cycleMode()
            }) {
                Text(midi.mode.title)
                    .font(fontManager.font(size: 9, bold: true))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(accent)
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            Button(action: {
                PulseFeedbackService.shared.playTap()
                midi.cycleChannel()
            }) {
                Text("CH\(midi.channel)")
                    .font(fontManager.font(size: 9, bold: true))
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(Color.white.opacity(0.14))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            GeometryReader { geo in
                ZStack(alignment: .trailing) {
                    Canvas { context, size in
                        drawRibbon(context: &context, size: size)
                    }

                    Text(midi.lastSentLabel)
                        .font(fontManager.font(size: 9, bold: true))
                        .foregroundColor(.white.opacity(0.92))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.black.opacity(0.65))
                        .cornerRadius(4)
                        .padding(.trailing, 5)
                        .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity, maxHeight: 26)
                .background(Color.black)
                .cornerRadius(5)
                .overlay(
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(accent.opacity(midi.isTouching ? 0.75 : 0.35), lineWidth: 1)
                )
                .contentShape(Rectangle())
                .overlay(
                    TouchBarTouchOverlay(
                        onTouchDown: { x in
                            let norm = min(1.0, max(0.0, x / max(1, geo.size.width)))
                            PulseFeedbackService.shared.playTap()
                            midi.touchChanged(normalizedX: norm)
                        },
                        onTouchMove: { x in
                            let norm = min(1.0, max(0.0, x / max(1, geo.size.width)))
                            midi.touchChanged(normalizedX: norm)
                        },
                        onCancelTouch: {
                            midi.touchEnded()
                        }
                    )
                )
            }
            .frame(maxWidth: .infinity, maxHeight: 26)
        }
        .frame(height: 30)
        .onDisappear {
            midi.touchEnded()
        }
    }

    private func drawRibbon(context: inout GraphicsContext, size: CGSize) {
        let w = size.width
        let h = size.height
        let pos = min(1.0, max(0.0, midi.normalizedPosition))
        let cursorX = pos * w

        // Scale / graduation ticks
        let tickCount: Int
        switch midi.mode {
        case .notes: tickCount = 11
        case .pitchBend: tickCount = 8
        case .ccFilter, .ccMod: tickCount = 16
        }

        for i in 1..<tickCount {
            let tx = CGFloat(i) / CGFloat(tickCount) * w
            let isCenter = (midi.mode == .pitchBend && i == tickCount / 2)
            let tickH: CGFloat = isCenter ? h * 0.65 : (midi.mode == .notes ? h * 0.55 : h * 0.32)
            let tickRect = CGRect(x: tx - 0.5, y: (h - tickH) / 2, width: 1, height: tickH)
            context.fill(
                Path(tickRect),
                with: .color(Color.white.opacity(isCenter ? 0.45 : 0.16))
            )
        }

        // Active neon ribbon fill
        let fillRect: CGRect
        if midi.mode == .pitchBend {
            let midX = w * 0.5
            let leftX = min(midX, cursorX)
            let spanW = abs(cursorX - midX)
            fillRect = CGRect(x: leftX, y: 2, width: spanW, height: h - 4)
        } else {
            fillRect = CGRect(x: 0, y: 2, width: cursorX, height: h - 4)
        }
        context.fill(
            Path(fillRect),
            with: .color(accent.opacity(midi.isTouching ? 0.32 : 0.18))
        )

        // Glowing fader cursor
        let glowWidth: CGFloat = midi.isTouching ? 10 : 7
        let glowRect = CGRect(x: cursorX - glowWidth / 2, y: 1, width: glowWidth, height: h - 2)
        context.fill(
            Path(roundedRect: glowRect, cornerRadius: 3),
            with: .color(accent.opacity(midi.isTouching ? 0.45 : 0.25))
        )

        let coreRect = CGRect(x: cursorX - 1.5, y: 1, width: 3, height: h - 2)
        context.fill(
            Path(roundedRect: coreRect, cornerRadius: 1.5),
            with: .color(midi.isTouching ? .white : accent)
        )
    }
}
