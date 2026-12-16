import SwiftUI

enum VisualizerStyle: Int, CaseIterable {
    case mirrorSpectrum = 0
    case ledMeter = 1
    case rtaMeter = 2
    case pixelMatrix = 3
    case plasmaWave = 4
    case dualScope = 5
    case cyberFire = 6
    case sonarPulse = 7
    case cyberParticles = 8

    var title: String {
        switch self {
        case .mirrorSpectrum: return "SPEC"
        case .ledMeter: return "LED"
        case .rtaMeter: return "RTA"
        case .pixelMatrix: return "MTRX"
        case .plasmaWave: return "WAVE"
        case .dualScope: return "DUAL"
        case .cyberFire: return "FIRE"
        case .sonarPulse: return "SONR"
        case .cyberParticles: return "STAR"
        }
    }
}

enum ScreensaverEffect: String, CaseIterable, Codable {
    case plasmaWave = "Plasma Wave"
    case neonSpectrum = "Neon Spectrum"
    case cyberRain = "Cyber Rain"
    case kittScanner = "KITT Scanner"
    case pulseECG = "Pulse ECG"
    case aurora = "Aurora Borealis"
    case dnaHelix = "DNA Helix"
    case cyberFire = "Cyber Fire"
    case sonarPulse = "Sonar Sweep"
    case pixelMatrix = "Pixel Matrix"
    case rta = "RTA Studio"
}

struct NeonVisualizerCanvas: View {
    let style: VisualizerStyle
    let bands: [Float]
    var rtaBandDb: [Float] = []
    var rtaPeakHoldDb: [Float] = []
    var rtaPeakHoldEnabled: Bool = true
    var rtaUnit: RTAUnit = .dbfs
    var rtaScale: RTAScaleStandard = RTAUnit.dbfs.availableScales[0]
    var rtaClipOffsetDb: Float = -6.0
    var meterPeakDbFS: Float = -90
    var meterRmsDbFS: Float = -90
    var momentaryLUFS: Float = -90
    var clipDetected: Bool = false
    var onResetClip: (() -> Void)? = nil
    var onCycleRTAUnit: (() -> Void)? = nil
    let peakLevel: Float
    let accentColor: Color

    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared

    private var resolvedAccent: Color {
        themeManager.accent(for: accentColor)
    }

    var body: some View {
        let interval = style == .rtaMeter ? (1.0 / 45.0) : (1.0 / 30.0)
        ZStack(alignment: .trailing) {
            TimelineView(.animation(minimumInterval: interval)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    switch style {
                    case .mirrorSpectrum:
                        drawMirrorSpectrum(context: &context, size: size, time: t)
                    case .ledMeter:
                        drawLEDMeter(context: &context, size: size, time: t, useRTA: false)
                    case .rtaMeter:
                        drawRTAWithSideScale(context: &context, size: size)
                    case .pixelMatrix:
                        drawMatrix(context: &context, size: size, time: t)
                    case .plasmaWave:
                        drawPlasmaWave(context: &context, size: size, time: t)
                    case .dualScope:
                        drawDualScope(context: &context, size: size, time: t)
                    case .cyberFire:
                        drawFire(context: &context, size: size, time: t)
                    case .sonarPulse:
                        drawSonar(context: &context, size: size, time: t)
                    case .cyberParticles:
                        drawCyberParticles(context: &context, size: size, time: t)
                    }
                }
            }

            if style == .rtaMeter && (onResetClip != nil || onCycleRTAUnit != nil) {
                Color.clear
                    .frame(width: 54)
                    .contentShape(Rectangle())
                    .onTapGesture(count: 2) {
                        onCycleRTAUnit?()
                    }
                    .onTapGesture {
                        onResetClip?()
                    }
            }
        }
    }

    private func drawMirrorSpectrum(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let barCount = max(1, bands.count)
        let spacing: CGFloat = 2
        let totalSpacing = spacing * CGFloat(barCount - 1)
        let barWidth = max(2, (size.width - totalSpacing) / CGFloat(barCount))
        let midY = size.height / 2

        for i in 0..<barCount {
            let x = CGFloat(i) * (barWidth + spacing)
            let norm = Double(i) / Double(barCount)
            let liveEnergy = CGFloat(bands[i])
            let idleRipple = CGFloat(0.06 + 0.04 * abs(sin(time * 1.4 + Double(i) * 0.3)))
            let energy = peakLevel > 0.015 ? max(0.06, liveEnergy) : idleRipple
            let halfH = max(1.5, energy * (size.height * 0.46))

            let rect = CGRect(x: x, y: midY - halfH, width: barWidth, height: halfH * 2)
            let color = Color(hue: 0.48 + norm * 0.36, saturation: 0.92, brightness: 1.0)
            let path = Path(roundedRect: rect, cornerRadius: barWidth / 2)
            context.fill(path, with: .color(color.opacity(0.94)))
        }
    }

    private func drawPlasmaWave(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let bass = bands.prefix(8).reduce(0, +) / 8.0
        let mids = bands.dropFirst(8).prefix(14).reduce(0, +) / 14.0
        let highs = bands.dropFirst(22).reduce(0, +) / max(1, Float(bands.count - 22))
        let midY = size.height / 2

        let layers: [(freq: Double, phase: Double, energy: Float, color: Color, width: CGFloat)] = [
            (0.032, time * 2.8, max(0.14, bass * 1.25), .cyan, 2.0),
            (0.048, -time * 3.2 + 1.4, max(0.12, mids * 1.2), .purple, 1.8),
            (0.024, time * 2.2 + 2.8, max(0.10, highs * 1.3), .pink, 1.4)
        ]

        for layer in layers {
            var path = Path()
            let steps = Int(size.width / 3)
            let amp = (size.height * 0.42) * CGFloat(min(1.0, layer.energy))
            for i in 0...steps {
                let x = CGFloat(i) * 3
                let normX = x / max(size.width, 1)
                let envelope = sin(normX * .pi)
                let wave = sin(Double(x) * layer.freq + layer.phase)
                let y = midY + CGFloat(wave) * amp * envelope
                if i == 0 {
                    path.move(to: CGPoint(x: x, y: y))
                } else {
                    path.addLine(to: CGPoint(x: x, y: y))
                }
            }
            context.stroke(path, with: .color(layer.color.opacity(0.28)), lineWidth: layer.width + 3.0)
            context.stroke(path, with: .color(layer.color.opacity(0.95)), lineWidth: layer.width)
        }
    }

    private func drawCyberParticles(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = 34
        let boost = Double(1.0 + peakLevel * 2.2)
        for i in 0..<count {
            let seed = Double(i) * 1.6180339
            let speed = (24.0 + Double(i % 5) * 12.0) * boost
            let rawX = (time * speed + seed * 97.0).truncatingRemainder(dividingBy: Double(size.width + 20))
            let x = CGFloat(rawX) - 10
            let bandVal = bands[i % max(1, bands.count)]
            let y = CGFloat((sin(seed * 7.3 + time * 0.9) * 0.5 + 0.5)) * (size.height - 6) + 3
            let radius = CGFloat(1.3 + Double(bandVal) * 1.8)
            let color: Color = i % 3 == 0 ? .cyan : (i % 3 == 1 ? .purple : .mint)

            let tailRect = CGRect(x: x - radius * 3.5, y: y - radius / 2, width: radius * 3.5, height: radius)
            context.fill(Path(roundedRect: tailRect, cornerRadius: radius / 2), with: .color(color.opacity(0.35)))

            let dotRect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: dotRect), with: .color(color.opacity(0.95)))
        }
    }

    private func drawRTAWithSideScale(context: inout GraphicsContext, size: CGSize) {
        let readoutCapsuleW: CGFloat = 54
        let scaleAreaW: CGFloat = 34
        let chartW = max(40, size.width - readoutCapsuleW - scaleAreaW - 10)
        let padTop: CGFloat = 2.0
        let padBot: CGFloat = 7.0
        let plotH = max(10, size.height - padTop - padBot)
        let panelX = chartW + 6

        // 5 evenly spaced horizontal grid lines across the exact 0%..100% plot area
        // Labels on top (100%), middle (50%), bottom (0%) so numbers sit cleanly on their lines
        let gridSteps = 4 // 5 lines: fractions 1.0, 0.75, 0.50, 0.25, 0.0
        for idx in 0...gridSteps {
            let frac = CGFloat(gridSteps - idx) / CGFloat(gridSteps) // 1.0 (top) -> 0.0 (bottom)
            let y = padTop + (1.0 - frac) * plotH
            let isTop = (idx == 0)
            let isMajor = (idx == 0 || idx == 2 || idx == 4)

            let line = CGRect(x: 0, y: y - 0.35, width: chartW + 25, height: 0.7)
            context.fill(Path(line), with: .color(.white.opacity(isMajor ? 0.20 : 0.14)))

            if isMajor {
                let val = rtaScale.minVal + rtaScale.span * Float(frac)
                let valInt = Int(round(val))
                let lblStr = valInt > 0 ? "+\(valInt)" : "\(valInt)"
                let textY = isTop ? 3.0 : (idx == 4 ? min(padTop + plotH, y - 0.5) : y)
                let lbl = Text(lblStr)
                    .font(fontManager.font(size: 6.0, bold: true))
                    .foregroundColor(.white.opacity(0.78))
                context.draw(lbl, at: CGPoint(x: panelX + 21, y: textY), anchor: .trailing)
            }
        }

        // Compute user-configured clip/redline threshold fraction (0..1) and draw red limit line across spectrum
        let clipFrac = CGFloat(min(0.99, max(0.10, (rtaScale.span + rtaClipOffsetDb) / rtaScale.span)))
        let clipY = padTop + (1.0 - clipFrac) * plotH
        let clipLine = CGRect(x: 0, y: clipY - 0.45, width: chartW + 25, height: 0.9)
        context.fill(Path(clipLine), with: .color(.red.opacity(0.72)))
        let redTopLoc = max(0.01, 1.0 - clipFrac)
        let yellowLoc = min(0.95, redTopLoc + 0.16)
        let barGradient = Gradient(stops: [
            .init(color: .red, location: 0.0),
            .init(color: .red, location: redTopLoc),
            .init(color: .yellow, location: yellowLoc),
            .init(color: .green, location: 1.0)
        ])

        // Smooth continuous 28-band studio RTA bars (pixel-accurate height matching exact scale!)
        let cols = max(1, rtaBandDb.isEmpty ? bands.count : rtaBandDb.count)
        let gapX: CGFloat = 2.5
        let barW = max(2, (chartW - gapX * CGFloat(cols - 1)) / CGFloat(cols))

        for c in 0..<cols {
            let level: CGFloat
            if c < rtaBandDb.count {
                level = CGFloat(rtaScale.normalizedBand(rawDbFS: rtaBandDb[c]))
            } else {
                level = c < bands.count ? CGFloat(bands[c]) : 0
            }
            let x = CGFloat(c) * (barW + gapX)

            if level > 0.008 {
                let h = max(1.5, plotH * level)
                let y = padTop + plotH - h
                let barRect = CGRect(x: x, y: y, width: barW, height: h)
                context.fill(
                    Path(roundedRect: barRect, cornerRadius: 1.2),
                    with: .linearGradient(
                        barGradient,
                        startPoint: CGPoint(x: x, y: padTop),
                        endPoint: CGPoint(x: x, y: padTop + plotH)
                    )
                )

                // Crisp peak cap (red when clipping above threshold, white otherwise)
                let capRect = CGRect(x: x, y: y, width: barW, height: 1.4)
                context.fill(Path(capRect), with: .color(level >= clipFrac ? .red : .white.opacity(0.85)))
            }

            if rtaPeakHoldEnabled && c < rtaPeakHoldDb.count {
                let holdLevel = CGFloat(rtaScale.normalizedBand(rawDbFS: rtaPeakHoldDb[c]))
                if holdLevel > 0.01 {
                    let holdH = max(1.5, plotH * holdLevel)
                    let holdY = padTop + plotH - holdH
                    let holdRect = CGRect(x: x, y: holdY, width: barW, height: 1.2)
                    let holdColor: Color = holdLevel >= clipFrac ? .red : .yellow.opacity(0.92)
                    context.fill(Path(holdRect), with: .color(holdColor))
                }
            }
        }

        // Subtle frequency axis markers along bottom edge
        if cols >= 28 {
            let freqMarkers: [(Int, String)] = [(0, "31"), (6, "125"), (15, "1k"), (21, "4k"), (27, "16k")]
            for (idx, label) in freqMarkers {
                let xCenter = CGFloat(idx) * (barW + gapX) + barW * 0.5
                let anchor: UnitPoint = idx == 0 ? .leading : (idx == cols - 1 ? .trailing : .center)
                let xPos = idx == 0 ? 0 : (idx == cols - 1 ? chartW : xCenter)
                let txt = Text(label)
                    .font(fontManager.font(size: 5.5, bold: false))
                    .foregroundColor(.white.opacity(0.45))
                context.draw(txt, at: CGPoint(x: xPos, y: size.height - 2.8), anchor: anchor)
            }
        }

        // Right-side master level bar aligned 1:1 with the exact same plotH (padTop .. padTop + plotH)
        let barX = panelX + 25
        let masterW: CGFloat = 5
        let bgBar = CGRect(x: barX, y: padTop, width: masterW, height: plotH)
        context.fill(Path(roundedRect: bgBar, cornerRadius: 2), with: .color(.white.opacity(0.10)))

        let norm = CGFloat(rtaScale.normalized(unit: rtaUnit, peakDbFS: meterPeakDbFS, rmsDbFS: meterRmsDbFS, lufs: momentaryLUFS))
        let fillH = max(0, plotH * norm)
        if fillH > 0.5 {
            let fillBar = CGRect(x: barX, y: padTop + plotH - fillH, width: masterW, height: fillH)
            context.fill(
                Path(roundedRect: fillBar, cornerRadius: 2),
                with: .linearGradient(barGradient, startPoint: CGPoint(x: barX, y: padTop), endPoint: CGPoint(x: barX, y: padTop + plotH))
            )
        }

        // Numeric readout + unit inside its own clean capsule
        let capX = size.width - readoutCapsuleW
        let capRect = CGRect(x: capX, y: 1, width: readoutCapsuleW, height: size.height - 2)
        let capPath = Path(roundedRect: capRect, cornerRadius: 6)
        context.fill(capPath, with: .color(clipDetected ? .red.opacity(0.24) : .white.opacity(0.08)))
        if clipDetected {
            context.stroke(capPath, with: .color(.red.opacity(0.85)), lineWidth: 1.0)
        }

        let val = rtaScale.value(unit: rtaUnit, peakDbFS: meterPeakDbFS, rmsDbFS: meterRmsDbFS, lufs: momentaryLUFS)
        let floorDb = rtaScale.minVal + 0.5
        let valStr = val <= floorDb && (rtaUnit == .dbfs || rtaUnit == .lufs || rtaUnit == .lkfs)
            ? "-∞"
            : String(format: "%+.1f", val)
        let readout = Text(valStr)
            .font(fontManager.font(size: 9.5, bold: true))
            .foregroundColor((clipDetected || norm >= clipFrac) ? .red : .white)
        context.draw(readout, at: CGPoint(x: capRect.midX, y: 8.5), anchor: .center)

        let unitLabel = clipDetected ? "CLIP ✕" : rtaUnit.title
        let unitColor: Color = clipDetected ? .red : themeManager.accent(for: .cyan)
        let unitTxt = Text(unitLabel)
            .font(fontManager.font(size: 6.8, bold: true))
            .foregroundColor(unitColor)
        context.draw(unitTxt, at: CGPoint(x: capRect.midX, y: size.height - 6.5), anchor: .center)
    }

    private func drawLEDMeter(context: inout GraphicsContext, size: CGSize, time: TimeInterval, useRTA: Bool) {
        let source = bands
        let cols = max(1, source.count)
        let rows = useRTA ? 5 : 4
        let gapX: CGFloat = 4.0
        let gapY: CGFloat = useRTA ? 1.8 : 2.5
        let cellW = max(2, (size.width - gapX * CGFloat(cols - 1)) / CGFloat(cols))
        let cellH = max(2, (size.height - gapY * CGFloat(rows - 1)) / CGFloat(rows))

        for c in 0..<cols {
            let live = c < source.count ? Double(source[c]) : 0
            let idle = 0.12 + 0.08 * sin(time * 2.0 + Double(c) * 0.35)
            let level = useRTA ? live : (peakLevel > 0.015 ? live : idle)

            for r in 0..<rows {
                let threshold = Double(rows - r) / Double(rows)
                let lit = level >= (threshold - (useRTA ? 0.14 : 0.18))
                let color: Color = r == 0 ? .red : (r == 1 ? .yellow : .green)
                let alpha = lit ? 0.96 : 0.045
                let rect = CGRect(
                    x: CGFloat(c) * (cellW + gapX),
                    y: CGFloat(r) * (cellH + gapY),
                    width: cellW,
                    height: cellH
                )
                context.fill(Path(roundedRect: rect, cornerRadius: 1.0), with: .color(color.opacity(alpha)))
            }
        }
    }

    private func drawMatrix(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let cols = max(1, bands.count)
        let rows = 4
        let gapX: CGFloat = 4.0
        let gapY: CGFloat = 2.5
        let cellW = max(2, (size.width - gapX * CGFloat(cols - 1)) / CGFloat(cols))
        let cellH = max(2, (size.height - gapY * CGFloat(rows - 1)) / CGFloat(rows))

        for c in 0..<cols {
            let bandVal = c < bands.count ? Double(bands[c]) : 0
            for r in 0..<rows {
                let seed = Double(c * 7 + r * 13)
                let pulse = (sin(time * 2.8 + seed) * 0.5 + 0.5)
                let lit = peakLevel > 0.015
                    ? (Double(rows - r) / Double(rows)) <= (bandVal * 1.1 + 0.04)
                    : pulse > 0.62
                let alpha = lit ? (0.78 + pulse * 0.22) : 0.03
                let rect = CGRect(
                    x: CGFloat(c) * (cellW + gapX),
                    y: CGFloat(r) * (cellH + gapY),
                    width: cellW,
                    height: cellH
                )
                context.fill(Path(roundedRect: rect, cornerRadius: 1.0), with: .color(Color.green.opacity(alpha)))
            }
        }
    }

    private func drawDualScope(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = max(2, bands.count)
        let midY = size.height / 2
        let stepX = size.width / CGFloat(count - 1)

        var topPath = Path()
        var bottomPath = Path()
        topPath.move(to: CGPoint(x: 0, y: midY))
        bottomPath.move(to: CGPoint(x: 0, y: midY))

        for i in 0..<count {
            let x = CGFloat(i) * stepX
            let live = CGFloat(bands[i])
            let idle = CGFloat(0.08 + 0.05 * abs(sin(time * 2.2 + Double(i) * 0.4)))
            let amp = (peakLevel > 0.015 ? max(0.05, live) : idle) * (size.height * 0.44)
            topPath.addLine(to: CGPoint(x: x, y: midY - amp))
            bottomPath.addLine(to: CGPoint(x: x, y: midY + amp))
        }

        topPath.addLine(to: CGPoint(x: size.width, y: midY))
        bottomPath.addLine(to: CGPoint(x: size.width, y: midY))

        var fillPath = topPath
        fillPath.addPath(bottomPath)
        context.fill(fillPath, with: .color(resolvedAccent.opacity(0.22)))
        context.stroke(topPath, with: .color(.cyan.opacity(0.95)), lineWidth: 1.8)
        context.stroke(bottomPath, with: .color(.pink.opacity(0.95)), lineWidth: 1.8)
    }

    private func drawFire(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let cols = 44
        let gap: CGFloat = 1.5
        let colW = max(2, (size.width - gap * CGFloat(cols - 1)) / CGFloat(cols))
        let speed = 3.5 + Double(peakLevel) * 3.0
        for i in 0..<cols {
            let seed = Double(i) * 2.17
            let bandIdx = bands.isEmpty ? 0 : min(bands.count - 1, (i * bands.count) / cols)
            let bandVal = bands.isEmpty ? 0 : Double(bands[bandIdx])
            let flicker = (sin(time * speed + seed * 3.1) * 0.5 + 0.5) * 0.6 + (cos(time * speed * 1.7 + seed) * 0.5 + 0.5) * 0.4
            let energy = peakLevel > 0.015 ? (0.25 + bandVal * 0.95 + Double(peakLevel) * 0.25) : 0.55
            let boost = min(1.0, flicker * energy)
            let h = max(3, size.height * CGFloat(boost))
            let x = CGFloat(i) * (colW + gap)
            let rect = CGRect(x: x, y: size.height - h, width: colW, height: h)
            let color = boost > 0.7 ? Color.yellow : (boost > 0.4 ? Color.orange : Color.red)
            context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(color.opacity(0.5 + boost * 0.5)))
        }
    }

    private func drawSonar(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let midX = size.width / 2
        let midY = size.height / 2
        let waves = 5
        let speed = 0.65 + Double(peakLevel) * 0.55
        for w in 0..<waves {
            let phase = (time * speed + Double(w) / Double(waves)).truncatingRemainder(dividingBy: 1.0)
            let offset = CGFloat(phase) * (size.width / 2)
            let alpha = (1.0 - phase) * (0.55 + Double(peakLevel) * 0.45)
            let barH = max(6, (size.height - 4) * CGFloat(0.65 + Double(peakLevel) * 0.35))
            let y = (size.height - barH) / 2
            let rectL = CGRect(x: midX - offset - 2, y: y, width: 3, height: barH)
            let rectR = CGRect(x: midX + offset - 1, y: y, width: 3, height: barH)
            context.fill(Path(roundedRect: rectL, cornerRadius: 1.5), with: .color(Color.mint.opacity(alpha)))
            context.fill(Path(roundedRect: rectR, cornerRadius: 1.5), with: .color(Color.mint.opacity(alpha)))
        }
        let coreR = CGFloat(3.0 + Double(peakLevel) * 3.0)
        context.fill(Path(ellipseIn: CGRect(x: midX - coreR, y: midY - coreR, width: coreR * 2, height: coreR * 2)), with: .color(.mint))
    }
}

struct ScreensaverEffectsCanvas: View {
    let effect: ScreensaverEffect
    let bands: [Float]
    var rtaBandDb: [Float] = []
    var rtaPeakHoldDb: [Float] = []
    var meterPeakDbFS: Float = -90
    var meterRmsDbFS: Float = -90
    var momentaryLUFS: Float = -90
    var clipDetected: Bool = false
    let peakLevel: Float
    let accentColor: Color
    @AppStorage("pulsebar.rta.unit") private var unitRaw: Int = RTAUnit.dbfs.rawValue
    @AppStorage("pulsebar.rta.scaleId") private var scaleId: String = ""
    @AppStorage("pulsebar.rta.clipDb") private var clipOffsetDb: Double = -6.0
    @AppStorage("pulsebar.rta.peakHold") private var peakHoldEnabled: Bool = true

    private var rtaUnit: RTAUnit {
        RTAUnit(rawValue: unitRaw) ?? .dbfs
    }

    private var rtaScale: RTAScaleStandard {
        rtaUnit.resolveScale(id: scaleId)
    }

    var body: some View {
        switch effect {
        case .plasmaWave:
            NeonVisualizerCanvas(style: .plasmaWave, bands: bands, peakLevel: peakLevel, accentColor: accentColor)
        case .neonSpectrum:
            NeonVisualizerCanvas(style: .mirrorSpectrum, bands: bands, peakLevel: peakLevel, accentColor: accentColor)
        case .cyberRain:
            NeonVisualizerCanvas(style: .cyberParticles, bands: bands, peakLevel: peakLevel, accentColor: accentColor)
        case .rta:
            NeonVisualizerCanvas(
                style: .rtaMeter,
                bands: bands,
                rtaBandDb: rtaBandDb,
                rtaPeakHoldDb: rtaPeakHoldDb,
                rtaPeakHoldEnabled: peakHoldEnabled,
                rtaUnit: rtaUnit,
                rtaScale: rtaScale,
                rtaClipOffsetDb: Float(clipOffsetDb),
                meterPeakDbFS: meterPeakDbFS,
                meterRmsDbFS: meterRmsDbFS,
                momentaryLUFS: momentaryLUFS,
                clipDetected: clipDetected,
                peakLevel: peakLevel,
                accentColor: accentColor
            )
        case .kittScanner:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawKITT(context: &context, size: size, time: t)
                }
            }
        case .pulseECG:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawECG(context: &context, size: size, time: t)
                }
            }
        case .aurora:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawAurora(context: &context, size: size, time: t)
                }
            }
        case .dnaHelix:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawDNA(context: &context, size: size, time: t)
                }
            }
        case .cyberFire:
            NeonVisualizerCanvas(style: .cyberFire, bands: bands, peakLevel: peakLevel, accentColor: accentColor)
        case .sonarPulse:
            NeonVisualizerCanvas(style: .sonarPulse, bands: bands, peakLevel: peakLevel, accentColor: accentColor)
        case .pixelMatrix:
            NeonVisualizerCanvas(style: .pixelMatrix, bands: bands, peakLevel: peakLevel, accentColor: accentColor)
        }
    }

    private func drawKITT(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let segments = 24
        let spacing: CGFloat = 3
        let segW = max(4, (size.width - spacing * CGFloat(segments - 1)) / CGFloat(segments))
        let pos = (sin(time * 2.2) * 0.5 + 0.5) * Double(segments - 1)
        let color: Color = accentColor == .white ? .white : .red

        for i in 0..<segments {
            let dist = abs(Double(i) - pos)
            let intensity = max(0.08, 1.0 - dist / 4.2)
            let h = size.height * (0.35 + 0.45 * intensity)
            let rect = CGRect(
                x: CGFloat(i) * (segW + spacing),
                y: (size.height - h) / 2,
                width: segW,
                height: h
            )
            context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color.opacity(intensity)))
        }
    }

    private func drawECG(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let midY = size.height / 2
        let w = Double(size.width)
        let headX = (time * 135.0).truncatingRemainder(dividingBy: max(1, w))
        let step: Double = 3.0

        func ecgY(_ x: Double) -> CGFloat {
            let cycle = (x / 95.0).truncatingRemainder(dividingBy: 1.0)
            var yOffset: CGFloat = 0
            if cycle > 0.35 && cycle < 0.42 {
                yOffset = -2.5
            } else if cycle >= 0.42 && cycle < 0.46 {
                yOffset = 4.0
            } else if cycle >= 0.46 && cycle < 0.51 {
                yOffset = -11.5 - CGFloat(peakLevel * 3.5)
            } else if cycle >= 0.51 && cycle < 0.56 {
                yOffset = 7.5
            } else if cycle >= 0.62 && cycle < 0.72 {
                yOffset = -2.5
            }
            return midY + yOffset
        }

        var x = 0.0
        while x < w - step {
            let xNext = x + step
            // Distance behind headX (wrapping around width)
            let distBehind = (headX - x + w).truncatingRemainder(dividingBy: w)
            // Leave a clean dark erase gap right ahead of headX
            if distBehind < w - 24 {
                let alpha = max(0.06, 1.0 - (distBehind / (w * 0.72)))
                var seg = Path()
                seg.move(to: CGPoint(x: x, y: ecgY(x)))
                seg.addLine(to: CGPoint(x: xNext, y: ecgY(xNext)))
                context.stroke(seg, with: .color(.cyan.opacity(alpha)), lineWidth: alpha > 0.7 ? 2.2 : 1.4)
            }
            x = xNext
        }

        let headY = ecgY(headX)
        let glowRect = CGRect(x: headX - 5, y: Double(headY) - 5, width: 10, height: 10)
        context.fill(Path(ellipseIn: glowRect), with: .color(.cyan.opacity(0.35)))
        let dotRect = CGRect(x: headX - 2.5, y: Double(headY) - 2.5, width: 5, height: 5)
        context.fill(Path(ellipseIn: dotRect), with: .color(.white))
    }

    private func drawAurora(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let strips = 56
        let stripW = size.width / CGFloat(strips)
        for i in 0..<strips {
            let x = CGFloat(i) * stripW
            let nx = Double(i) / Double(strips)
            let wave1 = sin(nx * 8.0 + time * 0.9)
            let wave2 = cos(nx * 5.0 - time * 0.65)
            let intensity = max(0.08, (wave1 * 0.5 + wave2 * 0.5 + 1.0) * 0.45 + Double(peakLevel) * 0.25)
            let hue = 0.42 + 0.34 * ((sin(nx * 4.0 + time * 0.4) + 1.0) / 2.0)
            let h = size.height * CGFloat(0.4 + 0.55 * intensity)
            let rect = CGRect(x: x, y: (size.height - h) / 2, width: stripW + 1, height: h)
            context.fill(Path(rect), with: .color(Color(hue: hue, saturation: 0.85, brightness: 0.95).opacity(intensity * 0.65)))
        }
    }

    private func drawDNA(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = 30
        let spacing = size.width / CGFloat(count)
        let midY = size.height / 2
        let speed = 2.6 + Double(peakLevel) * 2.0

        for i in 0..<count {
            let x = CGFloat(i) * spacing + spacing / 2
            let angle = Double(i) * 0.45 - time * speed
            let y1 = midY + CGFloat(sin(angle)) * (size.height * 0.36)
            let y2 = midY - CGFloat(sin(angle)) * (size.height * 0.36)
            let depth1 = (cos(angle) + 1.0) / 2.0
            let depth2 = 1.0 - depth1

            var link = Path()
            link.move(to: CGPoint(x: x, y: y1))
            link.addLine(to: CGPoint(x: x, y: y2))
            context.stroke(link, with: .color(.white.opacity(0.16)), lineWidth: 1)

            let r1 = CGFloat(1.6 + depth1 * 1.6)
            let r2 = CGFloat(1.6 + depth2 * 1.6)
            context.fill(Path(ellipseIn: CGRect(x: x - r1, y: y1 - r1, width: r1 * 2, height: r1 * 2)),
                         with: .color(Color.cyan.opacity(0.35 + depth1 * 0.65)))
            context.fill(Path(ellipseIn: CGRect(x: x - r2, y: y2 - r2, width: r2 * 2, height: r2 * 2)),
                         with: .color(Color.pink.opacity(0.35 + depth2 * 0.65)))
        }
    }
}

struct VisualizerModuleView: View {
    @ObservedObject var spectrum: AudioSpectrumService
    let accentColor: Color
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @AppStorage("pulsebar.visualizer.style") private var styleRaw: Int = VisualizerStyle.mirrorSpectrum.rawValue
    @AppStorage("pulsebar.rta.unit") private var unitRaw: Int = RTAUnit.dbfs.rawValue
    @AppStorage("pulsebar.rta.scaleId") private var scaleId: String = ""
    @AppStorage("pulsebar.rta.clipDb") private var clipOffsetDb: Double = -6.0
    @AppStorage("pulsebar.rta.peakHold") private var peakHoldEnabled: Bool = true

    private var style: VisualizerStyle {
        VisualizerStyle(rawValue: styleRaw) ?? .mirrorSpectrum
    }

    private var rtaUnit: RTAUnit {
        RTAUnit(rawValue: unitRaw) ?? .dbfs
    }

    private var rtaScale: RTAScaleStandard {
        rtaUnit.resolveScale(id: scaleId)
    }

    private var resolvedAccent: Color {
        themeManager.accent(for: accentColor)
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: cycleStyle) {
                Text(style.title)
                    .font(fontManager.font(size: 9, bold: true))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(themeManager.accent(for: .pink))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            NeonVisualizerCanvas(
                style: style,
                bands: spectrum.bands,
                rtaBandDb: spectrum.rtaBandDb,
                rtaPeakHoldDb: spectrum.rtaPeakHoldDb,
                rtaPeakHoldEnabled: peakHoldEnabled,
                rtaUnit: rtaUnit,
                rtaScale: rtaScale,
                rtaClipOffsetDb: Float(clipOffsetDb),
                meterPeakDbFS: spectrum.meterPeakDbFS,
                meterRmsDbFS: spectrum.meterRmsDbFS,
                momentaryLUFS: spectrum.momentaryLUFS,
                clipDetected: spectrum.clipDetected,
                onResetClip: {
                    PulseFeedbackService.shared.playTap()
                    spectrum.resetClip()
                },
                onCycleRTAUnit: {
                    cycleRTAUnit()
                },
                peakLevel: spectrum.peakLevel,
                accentColor: resolvedAccent
            )
            .frame(maxWidth: .infinity, maxHeight: 26)
            .background(Color.black)
            .contentShape(Rectangle())
            .onTapGesture {
                cycleStyle()
            }

            if !spectrum.hasReceivedAudioBuffers {
                Button(action: openAudioPrivacySettings) {
                    Text("🔊 Доступ")
                        .font(fontManager.font(size: 9, bold: true))
                        .foregroundColor(.black)
                        .padding(.horizontal, 7)
                        .frame(height: 22)
                        .background(themeManager.accent(for: .yellow))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func cycleStyle() {
        PulseFeedbackService.shared.playTap()
        let all = VisualizerStyle.allCases
        let currentIdx = all.firstIndex(of: style) ?? 0
        styleRaw = all[(currentIdx + 1) % all.count].rawValue
    }

    private func cycleRTAUnit() {
        PulseFeedbackService.shared.playTap()
        let all = RTAUnit.allCases
        let currentIdx = all.firstIndex(of: rtaUnit) ?? 0
        unitRaw = all[(currentIdx + 1) % all.count].rawValue
    }

    private func openAudioPrivacySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
}

struct OLEDScreensaverView: View {
    let timeString: String
    let weatherIcon: String
    let tempText: String
    @ObservedObject var spectrum: AudioSpectrumService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @Binding var effect: ScreensaverEffect
    let accentColor: Color
    var onWake: () -> Void

    private var resolvedAccent: Color {
        themeManager.accent(for: accentColor)
    }

    var body: some View {
        HStack(spacing: 8) {
            ScreensaverEffectsCanvas(
                effect: effect,
                bands: spectrum.bands,
                rtaBandDb: spectrum.rtaBandDb,
                rtaPeakHoldDb: spectrum.rtaPeakHoldDb,
                meterPeakDbFS: spectrum.meterPeakDbFS,
                meterRmsDbFS: spectrum.meterRmsDbFS,
                momentaryLUFS: spectrum.momentaryLUFS,
                clipDetected: spectrum.clipDetected,
                peakLevel: spectrum.peakLevel,
                accentColor: resolvedAccent
            )
            .frame(maxWidth: .infinity, maxHeight: 28)
            .contentShape(Rectangle())
            .onTapGesture {
                onWake()
            }

            TimelineView(.animation(minimumInterval: 1.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let shiftX = CGFloat(sin(t * 0.08) * 4.0)
                let shiftY = CGFloat(cos(t * 0.05) * 2.0)

                HStack(spacing: 8) {
                    Text("\(weatherIcon) \(tempText)")
                        .font(fontManager.font(size: 10, bold: false))
                        .foregroundColor(.white.opacity(0.7))
                        .fixedSize()

                    Text(timeString)
                        .font(fontManager.font(size: 12, bold: true))
                        .monospacedDigit()
                        .foregroundColor(resolvedAccent)
                        .fixedSize()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.06))
                .cornerRadius(6)
                .offset(x: shiftX, y: shiftY)
                .onTapGesture {
                    onWake()
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: 30)
        .background(Color.black)
        .gesture(
            DragGesture(minimumDistance: 24)
                .onEnded { value in
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    let step = value.translation.width < 0 ? 1 : -1
                    cycleEffect(step: step)
                }
        )
    }

    private func cycleEffect(step: Int = 1) {
        PulseFeedbackService.shared.playTap()
        let all = ScreensaverEffect.allCases
        guard let idx = all.firstIndex(of: effect) else {
            effect = .plasmaWave
            return
        }
        let nextIdx = (idx + step + all.count) % all.count
        effect = all[nextIdx]
    }
}
