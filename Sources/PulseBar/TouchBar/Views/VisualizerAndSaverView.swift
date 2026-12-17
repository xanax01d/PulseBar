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
    case ferrofluid = 9
    case laserShow = 10
    case synthHorizon = 11
    case vintageVU = 12
    case lissajousScope = 13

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
        case .ferrofluid: return "FERRO"
        case .laserShow: return "LASER"
        case .synthHorizon: return "HORZN"
        case .vintageVU: return "VU"
        case .lissajousScope: return "SCOPE"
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
    case alwaysOnClock = "Always-On Clock"
    case matrixCode = "Matrix Code"
    case autoShuffle = "Auto-Shuffle"
    case warpDrive = "Warp Drive"
    case dvdBounce = "DVD Bounce"
    case firefly = "Fireflies"
    case neonRain = "Neon Rain"
    case radarSweep = "Radar Sweep"
    case nightBreath = "Night Breath"
    case fractalDragon = "Fractal: Dragon Curve"
    case fractalMandelbrot = "Fractal: Mandelbrot"
    case fractalJulia = "Fractal: Julia Set"
    case fractalFern = "Fractal: Barnsley Fern"
    case fractalSierpinski = "Fractal: Sierpinski"
    case fractalKoch = "Fractal: Koch"
    case fractalHilbert = "Fractal: Hilbert"
}

private final class VUMeterBallistics: ObservableObject {
    var leftNeedle: Double = 0
    var rightNeedle: Double = 0
    var peakHoldUntil: TimeInterval = 0
    private var lastTick: TimeInterval = 0

    func step(now: TimeInterval, targetL: Float, targetR: Float, clip: Bool) {
        let dt = lastTick == 0 ? 0.033 : min(0.08, max(0.005, now - lastTick))
        lastTick = now

        let tL = Double(min(1.0, max(0.0, targetL)))
        let tR = Double(min(1.0, max(0.0, targetR)))
        let attackRate = min(1.0, dt * 18.0)
        let releaseRate = min(1.0, dt * 5.5)

        leftNeedle += (tL - leftNeedle) * (tL > leftNeedle ? attackRate : releaseRate)
        rightNeedle += (tR - rightNeedle) * (tR > rightNeedle ? attackRate : releaseRate)

        if clip || tL > 0.88 || tR > 0.88 {
            peakHoldUntil = now + 0.65
        }
    }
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
    var leftLevel: Float = 0
    var rightLevel: Float = 0
    var crtEnabled: Bool = false
    let accentColor: Color

    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @StateObject private var vuBallistics = VUMeterBallistics()

    private var resolvedAccent: Color {
        themeManager.accent(for: accentColor)
    }

    private func themedColor(_ defaultColor: Color) -> Color {
        themeManager.currentTheme == .neon ? defaultColor : themeManager.accent(for: defaultColor)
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
                    case .ferrofluid:
                        drawFerrofluid(context: &context, size: size, time: t)
                    case .laserShow:
                        drawLaserShow(context: &context, size: size, time: t)
                    case .synthHorizon:
                        drawSynthHorizon(context: &context, size: size, time: t)
                    case .vintageVU:
                        let effL = leftLevel > 0.005 ? leftLevel : peakLevel
                        let effR = rightLevel > 0.005 ? rightLevel : peakLevel
                        vuBallistics.step(now: t, targetL: effL, targetR: effR, clip: clipDetected)
                        drawVintageVU(context: &context, size: size, time: t)
                    case .lissajousScope:
                        drawLissajousScope(context: &context, size: size, time: t)
                    }

                    if crtEnabled && style != .rtaMeter {
                        drawCRTPostEffect(context: &context, size: size, time: t)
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
            let baseColor = Color(hue: 0.48 + norm * 0.36, saturation: 0.92, brightness: 1.0)
            let color = themedColor(baseColor)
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
            (0.032, time * 2.8, max(0.14, bass * 1.25), themedColor(.cyan), 2.0),
            (0.048, -time * 3.2 + 1.4, max(0.12, mids * 1.2), themedColor(.purple), 1.8),
            (0.024, time * 2.2 + 2.8, max(0.10, highs * 1.3), themedColor(.pink), 1.4)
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
            let color: Color = themedColor(i % 3 == 0 ? .cyan : (i % 3 == 1 ? .purple : .mint))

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
                context.fill(Path(roundedRect: rect, cornerRadius: 1.0), with: .color(themedColor(.green).opacity(alpha)))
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
        context.stroke(topPath, with: .color(themedColor(.cyan).opacity(0.95)), lineWidth: 1.8)
        context.stroke(bottomPath, with: .color(themedColor(.pink).opacity(0.95)), lineWidth: 1.8)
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
            let sonarCol = themedColor(.mint)
            context.fill(Path(roundedRect: rectL, cornerRadius: 1.5), with: .color(sonarCol.opacity(alpha)))
            context.fill(Path(roundedRect: rectR, cornerRadius: 1.5), with: .color(sonarCol.opacity(alpha)))
        }
        let coreR = CGFloat(3.0 + Double(peakLevel) * 3.0)
        context.fill(Path(ellipseIn: CGRect(x: midX - coreR, y: midY - coreR, width: coreR * 2, height: coreR * 2)), with: .color(themedColor(.mint)))
    }

    private func drawFerrofluid(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let spikeCount = max(18, min(32, bands.count))
        let stepX = size.width / CGFloat(spikeCount)
        let bass = bands.prefix(6).reduce(0, +) / 6.0

        var ferroPath = Path()
        ferroPath.move(to: CGPoint(x: 0, y: size.height))

        for i in 0..<spikeCount {
            let xLeft = CGFloat(i) * stepX
            let xMid = xLeft + stepX * 0.5
            let xRight = xLeft + stepX
            let bandVal = i < bands.count ? Double(bands[i]) : 0
            let idle = 0.14 + 0.08 * sin(time * 3.2 + Double(i) * 0.7)
            let energy = peakLevel > 0.015 ? max(0.08, bandVal * 1.15) : idle
            let spikeH = max(3.0, CGFloat(energy) * (size.height - 2.5))
            let tipY = max(2.0, size.height - spikeH)
            let valleyY = size.height - max(1.5, CGFloat(bass) * 3.5)

            ferroPath.addQuadCurve(
                to: CGPoint(x: xMid, y: tipY),
                control: CGPoint(x: xLeft + stepX * 0.25, y: valleyY)
            )
            ferroPath.addQuadCurve(
                to: CGPoint(x: xRight, y: valleyY),
                control: CGPoint(x: xLeft + stepX * 0.75, y: valleyY)
            )
        }
        ferroPath.addLine(to: CGPoint(x: size.width, y: size.height))
        ferroPath.closeSubpath()

        let grad = Gradient(colors: [
            themedColor(.white).opacity(0.95),
            resolvedAccent.opacity(0.85),
            Color(white: 0.08)
        ])
        context.fill(ferroPath, with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: 2), endPoint: CGPoint(x: 0, y: size.height)))
        context.stroke(ferroPath, with: .color(resolvedAccent.opacity(0.9)), lineWidth: 1.1)
    }

    private func drawLaserShow(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let bass = Double(bands.prefix(6).reduce(0, +) / 6.0)
        let mids = Double(bands.dropFirst(8).prefix(10).reduce(0, +) / 10.0)
        let highs = Double(bands.suffix(8).reduce(0, +) / 8.0)
        let beams: [(originX: CGFloat, freq: Double, energy: Double, color: Color)] = [
            (0, 1.9, max(0.2, bass), themedColor(.cyan)),
            (size.width, -2.3, max(0.2, mids), themedColor(.pink)),
            (size.width * 0.25, 3.1, max(0.18, highs), themedColor(.mint)),
            (size.width * 0.75, -2.7, max(0.18, Double(peakLevel)), themedColor(.purple))
        ]

        for (idx, b) in beams.enumerated() {
            let sweep = sin(time * b.freq + Double(idx) * 1.1)
            let targetX = size.width * CGFloat(0.5 + 0.48 * sweep)
            let originY: CGFloat = idx % 2 == 0 ? size.height : 0
            let targetY: CGFloat = idx % 2 == 0 ? 0 : size.height
            var path = Path()
            path.move(to: CGPoint(x: b.originX, y: originY))
            path.addLine(to: CGPoint(x: targetX, y: targetY))
            let alpha = min(1.0, 0.38 + b.energy * 0.75)
            context.stroke(path, with: .color(b.color.opacity(alpha * 0.35)), lineWidth: 4.5)
            context.stroke(path, with: .color(b.color.opacity(alpha)), lineWidth: 1.4)
        }
    }

    private func drawSynthHorizon(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let horizonY = size.height * 0.56
        let bass = Double(bands.prefix(6).reduce(0, +) / 6.0)
        let sunR = min(size.height * 0.46, 10.0 + CGFloat(bass) * 4.5)
        let sunCenter = CGPoint(x: size.width * 0.5, y: horizonY - sunR * 0.25)
        let sunRect = CGRect(x: sunCenter.x - sunR, y: sunCenter.y - sunR, width: sunR * 2, height: sunR * 2)
        let sunGrad = Gradient(colors: [themedColor(.yellow), themedColor(.pink)])
        context.fill(Path(ellipseIn: sunRect), with: .linearGradient(sunGrad, startPoint: CGPoint(x: 0, y: sunRect.minY), endPoint: CGPoint(x: 0, y: sunRect.maxY)))

        // Horizontal sun scan cutouts
        for s in 0..<3 {
            let cutY = horizonY - CGFloat(s + 1) * 2.6
            context.fill(Path(CGRect(x: sunCenter.x - sunR, y: cutY, width: sunR * 2, height: 0.9)), with: .color(.black))
        }

        // Skyline silhouette driven by bands
        let cols = 28
        let colW = size.width / CGFloat(cols)
        for i in 0..<cols {
            let bVal = i < bands.count ? Double(bands[i]) : 0
            let h = max(2.0, CGFloat(0.15 + bVal * 0.85) * (horizonY - 2))
            let rect = CGRect(x: CGFloat(i) * colW, y: horizonY - h, width: colW - 0.5, height: h)
            context.fill(Path(rect), with: .color(themedColor(.purple).opacity(0.45)))
        }

        // Perspective grid below horizon
        let gridCol = themedColor(.cyan)
        var grid = Path()
        grid.move(to: CGPoint(x: 0, y: horizonY))
        grid.addLine(to: CGPoint(x: size.width, y: horizonY))
        let vLines = 12
        for i in 0...vLines {
            let t = CGFloat(i) / CGFloat(vLines) - 0.5
            let topX = size.width * 0.5 + t * size.width * 0.35
            let botX = size.width * 0.5 + t * size.width * 1.45
            grid.move(to: CGPoint(x: topX, y: horizonY))
            grid.addLine(to: CGPoint(x: botX, y: size.height))
        }
        let scroll = (time * 1.4).truncatingRemainder(dividingBy: 1.0)
        for r in 0..<3 {
            let frac = pow((Double(r) + scroll) / 3.0, 1.5)
            let y = horizonY + CGFloat(frac) * (size.height - horizonY)
            grid.move(to: CGPoint(x: 0, y: y))
            grid.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(grid, with: .color(gridCol.opacity(0.65)), lineWidth: 0.9)
    }

    private func drawVintageVU(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let gap: CGFloat = 6
        let meterW = max(40, (size.width - gap) / 2)
        let meterH = size.height - 2
        let amber = themedColor(Color(red: 1.0, green: 0.72, blue: 0.24))
        let peakLit = time < vuBallistics.peakHoldUntil

        let channels: [(label: String, value: Double, x: CGFloat)] = [
            ("L", vuBallistics.leftNeedle, 0),
            ("R", vuBallistics.rightNeedle, meterW + gap)
        ]

        for ch in channels {
            let rect = CGRect(x: ch.x, y: 1, width: meterW, height: meterH)
            let bgPath = Path(roundedRect: rect, cornerRadius: 4)
            context.fill(bgPath, with: .color(amber.opacity(0.14)))
            context.stroke(bgPath, with: .color(amber.opacity(0.55)), lineWidth: 1.0)

            let pivot = CGPoint(x: rect.midX, y: rect.maxY + 4)
            let radius = meterH + 1.5
            let startDeg = -132.0
            let endDeg = -48.0

            // Scale arc
            var arc = Path()
            arc.addArc(center: pivot, radius: radius - 2, startAngle: .degrees(startDeg), endAngle: .degrees(endDeg), clockwise: false)
            context.stroke(arc, with: .color(amber.opacity(0.45)), lineWidth: 1.0)

            // Red zone arc (+0..+3 dB)
            var redArc = Path()
            redArc.addArc(center: pivot, radius: radius - 2, startAngle: .degrees(-68), endAngle: .degrees(endDeg), clockwise: false)
            context.stroke(redArc, with: .color(.red.opacity(0.85)), lineWidth: 1.4)

            // Needle
            let clamped = min(1.0, max(0.0, ch.value))
            let deg = startDeg + clamped * (endDeg - startDeg)
            let rad = deg * .pi / 180.0
            let tip = CGPoint(x: pivot.x + CGFloat(cos(rad)) * radius, y: pivot.y + CGFloat(sin(rad)) * radius)
            var needle = Path()
            needle.move(to: CGPoint(x: pivot.x, y: rect.maxY))
            needle.addLine(to: tip)
            context.stroke(needle, with: .color(clamped > 0.8 ? .red : .white), lineWidth: 1.4)

            // Channel label
            let lbl = Text(ch.label)
                .font(fontManager.font(size: 7.5, bold: true))
                .foregroundColor(amber)
            context.draw(lbl, at: CGPoint(x: rect.minX + 8, y: rect.midY), anchor: .center)

            // PEAK LED
            let ledRect = CGRect(x: rect.maxX - 11, y: rect.minY + 4, width: 5, height: 5)
            context.fill(Path(ellipseIn: ledRect), with: .color(peakLit ? .red : .red.opacity(0.18)))
        }
    }

    private func drawLissajousScope(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let midX = size.width / 2
        let midY = size.height / 2
        let phosphorGreen = themedColor(Color(red: 0.16, green: 1.0, blue: 0.48))
        let phosphorCyan = themedColor(.cyan)

        let bass = Double(bands.prefix(6).reduce(0, +) / 6.0)
        let mids = Double(bands.dropFirst(8).prefix(10).reduce(0, +) / 10.0)
        let highs = Double(bands.suffix(8).reduce(0, +) / 8.0)
        let effL = Double(leftLevel > 0.004 ? leftLevel : peakLevel)
        let effR = Double(rightLevel > 0.004 ? rightLevel : peakLevel)
        let ampL = max(0.16, min(1.0, effL * 1.15 + bass * 0.35))
        let ampR = max(0.16, min(1.0, effR * 1.15 + mids * 0.35))

        // 1. Subtle CRT horizontal graticule & tick marks across full width
        var grid = Path()
        grid.move(to: CGPoint(x: 0, y: midY))
        grid.addLine(to: CGPoint(x: size.width, y: midY))
        let stepX = size.width / 16.0
        for i in 1..<16 {
            let x = CGFloat(i) * stepX
            grid.move(to: CGPoint(x: x, y: midY - 2))
            grid.addLine(to: CGPoint(x: x, y: midY + 2))
        }
        context.stroke(grid, with: .color(phosphorGreen.opacity(0.16)), lineWidth: 0.7)

        // 2. Dual-trace CRT L/R Oscilloscope waveforms on left & right flanks
        let scopeRadius = max(10.0, size.height * 0.46)
        let centerGap = scopeRadius + 10.0
        let leftEnd = max(16.0, midX - centerGap)
        let rightStart = min(size.width - 16.0, midX + centerGap)

        func drawFlankWave(xStart: CGFloat, xEnd: CGFloat, isRight: Bool) {
            guard xEnd > xStart + 8 else { return }
            let steps = 48
            var path = Path()
            let amp = isRight ? ampR : ampL
            for s in 0...steps {
                let frac = Double(s) / Double(steps)
                let x = xStart + CGFloat(frac) * (xEnd - xStart)
                let bIdx = min(max(0, Int(frac * Double(max(1, bands.count - 1)))), max(0, bands.count - 1))
                let bandEnv = bands.isEmpty ? 0.3 : Double(bands[bIdx])
                let phase = frac * 14.0 + time * (isRight ? -7.5 : 7.5)
                let yNorm = sin(phase) * (0.35 + 0.65 * bandEnv) * amp
                    + 0.25 * cos(phase * 2.3 + highs * 3.0) * amp
                let y = midY - CGFloat(yNorm) * (size.height * 0.40)
                if s == 0 { path.move(to: CGPoint(x: x, y: y)) }
                else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
            let col = isRight ? phosphorCyan : phosphorGreen
            context.stroke(path, with: .color(col.opacity(0.24)), lineWidth: 2.8)
            context.stroke(path, with: .color(col.opacity(0.90)), lineWidth: 1.1)
        }

        drawFlankWave(xStart: 4, xEnd: leftEnd, isRight: false)
        drawFlankWave(xStart: rightStart, xEnd: size.width - 4, isRight: true)

        // 3. True 1:1 Circular CRT Lissajous Vectorscope in the center
        let circleRect = CGRect(
            x: midX - scopeRadius,
            y: midY - scopeRadius,
            width: scopeRadius * 2,
            height: scopeRadius * 2
        )
        context.stroke(Path(ellipseIn: circleRect), with: .color(phosphorGreen.opacity(0.26)), lineWidth: 0.8)

        var axes = Path()
        axes.move(to: CGPoint(x: midX - scopeRadius, y: midY))
        axes.addLine(to: CGPoint(x: midX + scopeRadius, y: midY))
        axes.move(to: CGPoint(x: midX, y: midY - scopeRadius))
        axes.addLine(to: CGPoint(x: midX, y: midY + scopeRadius))
        let d = scopeRadius * 0.7071
        axes.move(to: CGPoint(x: midX - d, y: midY - d))
        axes.addLine(to: CGPoint(x: midX + d, y: midY + d))
        axes.move(to: CGPoint(x: midX - d, y: midY + d))
        axes.addLine(to: CGPoint(x: midX + d, y: midY - d))
        context.stroke(axes, with: .color(phosphorGreen.opacity(0.20)), lineWidth: 0.6)

        let xyScale = scopeRadius * 0.88
        let samples = 72
        for trail in (0..<3).reversed() {
            let decay = pow(0.52, Double(trail))
            let tTrail = time - Double(trail) * 0.03
            var path = Path()
            for i in 0...samples {
                let u = Double(i) / Double(samples) * .pi * 2.0
                let bandVal = Double(bands[i % max(1, bands.count)])
                let lSig = sin(u * 2.0 + tTrail * 5.2) * ampL
                    + 0.32 * sin(u * 5.0 - tTrail * 3.1 + highs * 2.0) * (0.3 + bandVal)
                let rSig = cos(u * 3.0 + tTrail * 4.4 + 0.55) * ampR
                    + 0.32 * cos(u * 7.0 + tTrail * 2.6 + bass * 2.5) * (0.3 + bandVal)
                let side = max(-1.0, min(1.0, (lSig - rSig) * 0.7071))
                let mid = max(-1.0, min(1.0, (lSig + rSig) * 0.7071))
                let px = midX + CGFloat(side) * xyScale
                let py = midY - CGFloat(mid) * xyScale
                if i == 0 { path.move(to: CGPoint(x: px, y: py)) }
                else { path.addLine(to: CGPoint(x: px, y: py)) }
            }
            let beamColor = trail == 0 ? phosphorGreen : phosphorCyan
            context.stroke(path, with: .color(beamColor.opacity(0.25 * decay)), lineWidth: 3.0)
            context.stroke(path, with: .color(beamColor.opacity(0.95 * decay)), lineWidth: trail == 0 ? 1.25 : 0.9)
        }
    }

    private func drawCRTPostEffect(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        // Horizontal CRT scanlines
        var y: CGFloat = 1
        while y < size.height {
            context.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.7)), with: .color(.black.opacity(0.38)))
            y += 2.5
        }
        // Subtle bass-driven glitch bar
        let bass = bands.prefix(6).reduce(0, +) / 6.0
        if bass > 0.52 {
            let glitchY = CGFloat((sin(time * 37.0) * 0.5 + 0.5)) * (size.height - 3)
            let glitchRect = CGRect(x: 0, y: glitchY, width: size.width, height: 1.8)
            context.fill(Path(glitchRect), with: .color(.white.opacity(0.22)))
        }
    }
}

private final class DVDSaverState: ObservableObject {
    var x: CGFloat = 120
    var y: CGFloat = 14
    var vx: CGFloat = 58
    var vy: CGFloat = 16
    var colorIndex: Int = 0
    var cornerFlashTime: TimeInterval = 0
    private var lastTick: TimeInterval = 0

    func step(now: TimeInterval, size: CGSize, boxW: CGFloat, boxH: CGFloat) {
        let dt = lastTick == 0 ? 0.033 : min(0.08, max(0.005, now - lastTick))
        lastTick = now
        x += vx * CGFloat(dt)
        y += vy * CGFloat(dt)

        var hitX = false
        var hitY = false
        let halfW = boxW / 2
        let halfH = boxH / 2
        if x <= halfW {
            x = halfW; vx = abs(vx); hitX = true
        } else if x >= size.width - halfW {
            x = max(halfW, size.width - halfW); vx = -abs(vx); hitX = true
        }
        if y <= halfH {
            y = halfH; vy = abs(vy); hitY = true
        } else if y >= size.height - halfH {
            y = max(halfH, size.height - halfH); vy = -abs(vy); hitY = true
        }

        if hitX || hitY {
            colorIndex = (colorIndex + 1) % 6
            if hitX && hitY {
                cornerFlashTime = now
            }
        }
    }
}

private final class FireflySaverState: ObservableObject {
    struct Bug {
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
        var phase: Double
    }
    var bugs: [Bug] = []
    private var lastTick: TimeInterval = 0

    func step(now: TimeInterval, size: CGSize, touchX: CGFloat?) {
        if bugs.isEmpty && size.width > 20 {
            bugs = (0..<18).map { i in
                Bug(
                    x: CGFloat.random(in: 8...(size.width - 8)),
                    y: CGFloat.random(in: 4...(size.height - 4)),
                    vx: CGFloat.random(in: -14...14),
                    vy: CGFloat.random(in: -6...6),
                    phase: Double(i) * 0.9
                )
            }
        }
        let dt = lastTick == 0 ? 0.033 : min(0.08, max(0.005, now - lastTick))
        lastTick = now

        for i in bugs.indices {
            if let tx = touchX {
                let dx = bugs[i].x - tx
                if abs(dx) < 55 {
                    let push: CGFloat = (dx >= 0 ? 1 : -1) * (55 - abs(dx)) * 3.5
                    bugs[i].vx += push * CGFloat(dt)
                }
            }
            bugs[i].vx += CGFloat(sin(now * 1.9 + bugs[i].phase)) * 8.0 * CGFloat(dt)
            bugs[i].vy += CGFloat(cos(now * 2.3 + bugs[i].phase)) * 5.0 * CGFloat(dt)
            bugs[i].vx = min(85, max(-85, bugs[i].vx * 0.985))
            bugs[i].vy = min(22, max(-22, bugs[i].vy * 0.985))
            bugs[i].x += bugs[i].vx * CGFloat(dt)
            bugs[i].y += bugs[i].vy * CGFloat(dt)

            if bugs[i].x < 4 { bugs[i].x = 4; bugs[i].vx = abs(bugs[i].vx) }
            if bugs[i].x > size.width - 4 { bugs[i].x = size.width - 4; bugs[i].vx = -abs(bugs[i].vx) }
            if bugs[i].y < 3 { bugs[i].y = 3; bugs[i].vy = abs(bugs[i].vy) }
            if bugs[i].y > size.height - 3 { bugs[i].y = size.height - 3; bugs[i].vy = -abs(bugs[i].vy) }
        }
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
    var leftLevel: Float = 0
    var rightLevel: Float = 0
    var timeString: String = ""
    var weatherIcon: String = ""
    var tempText: String = ""
    var touchNormalizedX: CGFloat? = nil
    let accentColor: Color
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @StateObject private var dvdState = DVDSaverState()
    @StateObject private var fireflyState = FireflySaverState()
    @StateObject private var fractalCache = FractalBitmapCache()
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

    private func themedColor(_ defaultColor: Color) -> Color {
        themeManager.currentTheme == .neon ? defaultColor : themeManager.accent(for: defaultColor)
    }

    private var resolvedEffect: ScreensaverEffect {
        guard effect == .autoShuffle else { return effect }
        let pool: [ScreensaverEffect] = [
            .plasmaWave, .neonSpectrum, .matrixCode, .warpDrive, .aurora,
            .dnaHelix, .firefly, .neonRain, .radarSweep, .dvdBounce, .kittScanner, .pulseECG,
            .fractalDragon, .fractalMandelbrot, .fractalJulia, .fractalFern,
            .fractalSierpinski, .fractalKoch, .fractalHilbert
        ]
        let slot = Int(Date.timeIntervalSinceReferenceDate / 60.0) % pool.count
        return pool[slot]
    }

    var body: some View {
        switch resolvedEffect {
        case .plasmaWave:
            NeonVisualizerCanvas(style: .plasmaWave, bands: bands, peakLevel: peakLevel, leftLevel: leftLevel, rightLevel: rightLevel, accentColor: accentColor)
        case .neonSpectrum:
            NeonVisualizerCanvas(style: .mirrorSpectrum, bands: bands, peakLevel: peakLevel, leftLevel: leftLevel, rightLevel: rightLevel, accentColor: accentColor)
        case .cyberRain:
            NeonVisualizerCanvas(style: .cyberParticles, bands: bands, peakLevel: peakLevel, leftLevel: leftLevel, rightLevel: rightLevel, accentColor: accentColor)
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
        case .alwaysOnClock:
            TimelineView(.animation(minimumInterval: 1.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawAlwaysOnClock(context: &context, size: size, time: t)
                }
            }
        case .matrixCode:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawMatrixCode(context: &context, size: size, time: t)
                }
            }
        case .autoShuffle:
            EmptyView()
        case .warpDrive:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawWarpDrive(context: &context, size: size, time: t)
                }
            }
        case .dvdBounce:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawDVDBounce(context: &context, size: size, time: t)
                }
            }
        case .firefly:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    let tx = touchNormalizedX.map { $0 * size.width }
                    fireflyState.step(now: t, size: size, touchX: tx)
                    drawFireflies(context: &context, size: size, time: t)
                }
            }
        case .neonRain:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawNeonRain(context: &context, size: size, time: t)
                }
            }
        case .radarSweep:
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawRadarSweep(context: &context, size: size, time: t)
                }
            }
        case .nightBreath:
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawNightBreath(context: &context, size: size, time: t)
                }
            }
        case .fractalDragon:
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawFractalDragon(context: &context, size: size, time: t)
                }
            }
        case .fractalMandelbrot:
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawFractalMandelbrot(context: &context, size: size, time: t)
                }
            }
        case .fractalJulia:
            TimelineView(.animation(minimumInterval: 1.0 / 15.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawFractalJulia(context: &context, size: size, time: t)
                }
            }
        case .fractalFern:
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawFractalFern(context: &context, size: size, time: t)
                }
            }
        case .fractalSierpinski:
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawFractalSierpinski(context: &context, size: size, time: t)
                }
            }
        case .fractalKoch:
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawFractalKoch(context: &context, size: size, time: t)
                }
            }
        case .fractalHilbert:
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawFractalHilbert(context: &context, size: size, time: t)
                }
            }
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
                context.stroke(seg, with: .color(themedColor(.cyan).opacity(alpha)), lineWidth: alpha > 0.7 ? 2.2 : 1.4)
            }
            x = xNext
        }

        let headY = ecgY(headX)
        let glowRect = CGRect(x: headX - 5, y: Double(headY) - 5, width: 10, height: 10)
        context.fill(Path(ellipseIn: glowRect), with: .color(themedColor(.cyan).opacity(0.35)))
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
                         with: .color(themedColor(.cyan).opacity(0.35 + depth1 * 0.65)))
            context.fill(Path(ellipseIn: CGRect(x: x - r2, y: y2 - r2, width: r2 * 2, height: r2 * 2)),
                         with: .color(themedColor(.pink).opacity(0.35 + depth2 * 0.65)))
        }
    }

    private func drawAlwaysOnClock(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let shiftX = CGFloat(sin(time * 0.08) * 6.0)
        let shiftY = CGFloat(cos(time * 0.05) * 2.0)
        let center = CGPoint(x: size.width / 2 + shiftX, y: size.height / 2 + shiftY)
        let timeStr = timeString.isEmpty ? "--:--:--" : timeString
        let display = weatherIcon.isEmpty && tempText.isEmpty
            ? timeStr
            : "\(weatherIcon) \(tempText)   \(timeStr)"
        let txt = Text(display)
            .font(fontManager.font(size: 14, bold: true))
            .monospacedDigit()
            .foregroundColor(themeManager.accent(for: accentColor))
        context.draw(txt, at: center, anchor: .center)
    }

    private func drawMatrixCode(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let glyphs = ["0", "1", "ｱ", "ｶ", "ｻ", "ﾀ", "ﾅ", "ﾊ", "A", "F", "9", "7"]
        let bass = Double(bands.prefix(6).reduce(0, +) / 6.0)
        let cols = 38
        let colW = size.width / CGFloat(cols)
        let colColor = themedColor(.green)
        let speedBoost = 1.0 + bass * 1.4
        for i in 0..<cols {
            let speed = (14.0 + Double(i % 5) * 4.5) * speedBoost
            let headY = CGFloat((time * speed + Double(i) * 7.3).truncatingRemainder(dividingBy: Double(size.height + 16))) - 8
            let x = CGFloat(i) * colW + colW * 0.5
            for k in 0..<3 {
                let y = headY - CGFloat(k) * 7.5
                if y < -4 || y > size.height + 4 { continue }
                let gIdx = (i + k + Int(time * 6)) % glyphs.count
                let alpha = k == 0 ? 0.95 : (k == 1 ? 0.55 : 0.25)
                let txt = Text(glyphs[gIdx])
                    .font(fontManager.font(size: 7.5, bold: k == 0))
                    .foregroundColor(k == 0 ? .white.opacity(alpha) : colColor.opacity(alpha))
                context.draw(txt, at: CGPoint(x: x, y: y), anchor: .center)
            }
        }
    }

    private func drawWarpDrive(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let midX = size.width / 2
        let midY = size.height / 2
        let starColor = themedColor(.cyan)
        let speed = 0.85 + Double(peakLevel) * 1.65
        let count = 42
        for i in 0..<count {
            let seed = Double(i) * 2.39996
            let angle = seed * 3.7
            let phase = (time * speed + Double(i) / Double(count)).truncatingRemainder(dividingBy: 1.0)
            let dist = CGFloat(phase * phase) * (size.width * 0.52)
            let prevDist = max(0, dist - CGFloat(phase) * 14.0)
            let dx = CGFloat(cos(angle))
            let dy = CGFloat(sin(angle)) * 0.28
            let p1 = CGPoint(x: midX + dx * prevDist, y: midY + dy * prevDist)
            let p2 = CGPoint(x: midX + dx * dist, y: midY + dy * dist)
            var streak = Path()
            streak.move(to: p1)
            streak.addLine(to: p2)
            context.stroke(streak, with: .color(starColor.opacity(0.25 + phase * 0.75)), lineWidth: 1.0 + CGFloat(phase) * 0.9)
        }
    }

    private func drawDVDBounce(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let boxW: CGFloat = 58
        let boxH: CGFloat = 14
        dvdState.step(now: time, size: size, boxW: boxW, boxH: boxH)
        let palette: [Color] = [.cyan, .pink, .mint, .yellow, .orange, .purple]
        let baseCol = themedColor(palette[dvdState.colorIndex % palette.count])
        let isCornerFlash = (time - dvdState.cornerFlashTime) < 0.35
        let rect = CGRect(x: dvdState.x - boxW / 2, y: dvdState.y - boxH / 2, width: boxW, height: boxH)
        let path = Path(roundedRect: rect, cornerRadius: 4)
        context.fill(path, with: .color(isCornerFlash ? .white : baseCol.opacity(0.24)))
        context.stroke(path, with: .color(isCornerFlash ? .white : baseCol), lineWidth: 1.2)
        let lbl = Text("PulseBar")
            .font(fontManager.font(size: 8.5, bold: true))
            .foregroundColor(isCornerFlash ? .black : baseCol)
        context.draw(lbl, at: CGPoint(x: dvdState.x, y: dvdState.y), anchor: .center)
    }

    private func drawFireflies(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let warm = themedColor(Color(red: 1.0, green: 0.85, blue: 0.32))
        for b in fireflyState.bugs {
            let pulse = 0.35 + 0.65 * (sin(time * 3.4 + b.phase) * 0.5 + 0.5)
            let glowR: CGFloat = 4.5
            context.fill(
                Path(ellipseIn: CGRect(x: b.x - glowR, y: b.y - glowR, width: glowR * 2, height: glowR * 2)),
                with: .color(warm.opacity(pulse * 0.28))
            )
            let coreR: CGFloat = 1.6
            context.fill(
                Path(ellipseIn: CGRect(x: b.x - coreR, y: b.y - coreR, width: coreR * 2, height: coreR * 2)),
                with: .color(.white.opacity(pulse))
            )
        }
    }

    private func drawNeonRain(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let dropColor = themedColor(.cyan)
        let count = 32
        for i in 0..<count {
            let seed = Double(i) * 1.91
            let speed = 38.0 + Double(i % 4) * 10.0
            let cycle = (time * speed + seed * 17.0).truncatingRemainder(dividingBy: Double(size.height + 14))
            let x = (CGFloat(i) + 0.5) / CGFloat(count) * size.width - CGFloat(cycle) * 0.22
            let y = CGFloat(cycle)
            if y < size.height - 2 {
                var drop = Path()
                drop.move(to: CGPoint(x: x, y: y))
                drop.addLine(to: CGPoint(x: x - 2.0, y: y + 5.5))
                context.stroke(drop, with: .color(dropColor.opacity(0.72)), lineWidth: 1.1)
            } else {
                let rippleAge = (cycle - Double(size.height - 2)) / 16.0
                let r = CGFloat(max(0.1, rippleAge)) * 10.0
                let rippleRect = CGRect(x: x - r, y: size.height - 3.5, width: r * 2, height: 3.0)
                context.stroke(Path(ellipseIn: rippleRect), with: .color(dropColor.opacity(max(0, 1.0 - rippleAge))), lineWidth: 0.9)
            }
        }
    }

    private func drawRadarSweep(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let radarCol = themedColor(.green)
        let beamX = CGFloat((time * 0.28).truncatingRemainder(dividingBy: 1.0)) * size.width
        let beamRect = CGRect(x: beamX - 18, y: 0, width: 20, height: size.height)
        let grad = Gradient(colors: [.clear, radarCol.opacity(0.45), radarCol.opacity(0.9)])
        context.fill(Path(beamRect), with: .linearGradient(grad, startPoint: CGPoint(x: beamRect.minX, y: 0), endPoint: CGPoint(x: beamRect.maxX, y: 0)))

        // Blips that light up when beam passes
        for i in 0..<7 {
            let bx = CGFloat((Double(i) * 0.13 + 0.08).truncatingRemainder(dividingBy: 0.92)) * size.width
            let by = CGFloat(5 + (i * 7) % max(8, Int(size.height - 10)))
            let dist = (beamX - bx + size.width).truncatingRemainder(dividingBy: size.width)
            let fade = max(0.08, 1.0 - Double(dist / (size.width * 0.55)))
            let r: CGFloat = 2.2
            context.fill(Path(ellipseIn: CGRect(x: bx - r, y: by - r, width: r * 2, height: r * 2)), with: .color(radarCol.opacity(fade)))
        }
    }

    private func drawNightBreath(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let breath = (sin(time * 0.9) * 0.5 + 0.5)
        let col = themedColor(accentColor)
        let span = size.width * CGFloat(0.28 + 0.52 * breath)
        let x = (size.width - span) / 2
        let y = size.height / 2 - 1.0
        context.fill(
            Path(roundedRect: CGRect(x: x, y: y, width: span, height: 2.0), cornerRadius: 1.0),
            with: .color(col.opacity(0.22 + 0.55 * breath))
        )
    }

    // MARK: - Famous Fractals

    private func drawFractalDragon(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let tileW = max(24, (size.height - 2) * 1.45)
        let count = max(1, Int(floor(size.width / tileW)))
        let stepW = size.width / CGFloat(count)
        let order = 8

        // Continuous drawing progress across all tiles (resets every 12s)
        let cycle = (time * 0.14).truncatingRemainder(dividingBy: 1.0)
        let grad = Gradient(colors: [themedColor(.cyan), themedColor(.purple), themedColor(.pink)])

        for tIdx in 0..<count {
            let phase = (Double(tIdx) / Double(max(1, count)))
            let unfold = 0.5 + 0.5 * sin(time * 0.7 + phase * 3.14)
            let foldAngle = CGFloat(.pi / 2.0 * (0.35 + 0.65 * unfold))

            var points: [CGPoint] = [CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 0)]
            for _ in 0..<order {
                var next: [CGPoint] = [points[0]]
                next.reserveCapacity(points.count * 2)
                let cosA = cos(foldAngle)
                let sinA = sin(foldAngle)
                for i in 0..<(points.count - 1) {
                    let a = points[i]
                    let b = points[i + 1]
                    let dx = b.x - a.x
                    let dy = b.y - a.y
                    let sign: CGFloat = (i % 2 == 0) ? 1.0 : -1.0
                    let mid = CGPoint(
                        x: a.x + (dx * 0.5 - sign * dy * 0.5 * sinA),
                        y: a.y + (dy * 0.5 + sign * dx * 0.5 * cosA)
                    )
                    next.append(mid)
                    next.append(b)
                }
                points = next
            }

            let box = CGRect(x: CGFloat(tIdx) * stepW + 2, y: 2, width: stepW - 4, height: size.height - 4)
            let fullPath = aspectFitPath(points: points, in: box)

            let tileStart = Double(tIdx) / Double(count)
            let tileSpan = 1.0 / Double(count)
            let localProg = max(0.0, min(1.0, (cycle - tileStart) / tileSpan))

            if localProg > 0 {
                let drawn = fullPath.trimmedPath(from: 0, to: CGFloat(localProg))
                let c = themedColor(tIdx % 2 == 0 ? .cyan : .pink)
                context.stroke(drawn, with: .color(c.opacity(0.9)), lineWidth: 1.15)
                if localProg < 1.0, let tip = drawn.currentPoint {
                    context.fill(
                        Path(ellipseIn: CGRect(x: tip.x - 2, y: tip.y - 2, width: 4, height: 4)),
                        with: .color(.white)
                    )
                }
            }
            // Faint ghost outline of remaining path
            let _ = grad
        }
    }

    private func drawFractalMandelbrot(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        if let cgImg = fractalCache.mandelbrotFrame(time: time, aspect: Double(size.width / max(1, size.height))) {
            context.draw(Image(decorative: cgImg, scale: 1.0), in: CGRect(origin: .zero, size: size))
        }
    }

    private func drawFractalJulia(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let bass = Double(bands.prefix(6).reduce(0, +) / 6.0)
        if let cgImg = fractalCache.juliaFrame(time: time, bass: bass, aspect: Double(size.width / max(1, size.height))) {
            context.draw(Image(decorative: cgImg, scale: 1.0), in: CGRect(origin: .zero, size: size))
        }
    }

    private func drawFractalFern(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let points = fractalCache.barnsleyFernPoints
        let tileW = max(36, (size.height - 2) * 1.65)
        let count = max(1, Int(floor(size.width / tileW)))
        let stepW = size.width / CGFloat(count)
        let growProg = (time * 0.22).truncatingRemainder(dividingBy: 1.0)
        let maxPts = max(10, Int(Double(points.count) * (0.15 + 0.85 * growProg)))

        let col = themedColor(.mint)
        let tipCol = themedColor(.cyan)

        for tIdx in 0..<count {
            let boxX = CGFloat(tIdx) * stepW + 3
            let boxW = stepW - 6
            let sway = sin(time * 1.4 + Double(tIdx) * 0.7) * 0.08 + Double(peakLevel) * 0.10
            for idx in 0..<maxPts {
                let pt = points[idx]
                // Tilt fern at ~45 deg inside each proportional tile so fronds never squish
                let normH = CGFloat(pt.y / 10.2)
                let normSide = CGFloat((pt.x + 2.5) / 5.3)
                let bend = CGFloat(sway) * normH * normH
                let px = boxX + normH * boxW
                let py = max(1, min(size.height - 2, (normSide + bend) * (size.height - 3) + 1))
                let c = (idx % 5 == 0) ? tipCol : col
                context.fill(Path(CGRect(x: px, y: py, width: 1.3, height: 1.3)), with: .color(c.opacity(0.88)))
            }
        }
    }

    private func drawFractalSierpinski(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let h = max(10, size.height - 4)
        let tileW = h * 1.155 // Equilateral triangle aspect ratio
        let tileCount = max(1, Int(floor(size.width / tileW)))
        let stepW = size.width / CGFloat(tileCount)
        let cycle = (time * 0.16).truncatingRemainder(dividingBy: 1.0)

        func addSierpinski(path: inout Path, p1: CGPoint, p2: CGPoint, p3: CGPoint, depth: Int) {
            if depth == 0 {
                path.move(to: p1)
                path.addLine(to: p2)
                path.addLine(to: p3)
                path.closeSubpath()
                return
            }
            let m12 = CGPoint(x: (p1.x + p2.x) * 0.5, y: (p1.y + p2.y) * 0.5)
            let m23 = CGPoint(x: (p2.x + p3.x) * 0.5, y: (p2.y + p3.y) * 0.5)
            let m31 = CGPoint(x: (p3.x + p1.x) * 0.5, y: (p3.y + p1.y) * 0.5)
            addSierpinski(path: &path, p1: p1, p2: m12, p3: m31, depth: depth - 1)
            addSierpinski(path: &path, p1: m12, p2: p2, p3: m23, depth: depth - 1)
            addSierpinski(path: &path, p1: m31, p2: m23, p3: p3, depth: depth - 1)
        }

        for i in 0..<tileCount {
            let x0 = CGFloat(i) * stepW + 2
            let x1 = x0 + tileW - 4
            let xm = (x0 + x1) * 0.5
            var path = Path()
            addSierpinski(
                path: &path,
                p1: CGPoint(x: xm, y: 2),
                p2: CGPoint(x: x0, y: 2 + h),
                p3: CGPoint(x: x1, y: 2 + h),
                depth: 3
            )
            let tileStart = Double(i) / Double(tileCount)
            let localProg = max(0.0, min(1.0, (cycle - tileStart) * Double(tileCount)))
            if localProg > 0 {
                let drawn = path.trimmedPath(from: 0, to: CGFloat(localProg))
                let col = themedColor(i % 2 == 0 ? .pink : .cyan)
                context.stroke(drawn, with: .color(col.opacity(0.88)), lineWidth: 0.9)
            }
        }
    }

    private func drawFractalKoch(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let depth = 4
        let tileCount = max(4, Int(floor(size.width / max(45, size.height * 2.8))))
        let segW = size.width / CGFloat(tileCount)
        let baseY = size.height * 0.85
        let amp = CGFloat(0.75 + 0.25 * sin(time * 1.1) + Double(peakLevel) * 0.20)

        var pts: [CGPoint] = (0...tileCount).map { CGPoint(x: CGFloat($0) * segW, y: baseY) }

        for _ in 0..<depth {
            var next: [CGPoint] = [pts[0]]
            next.reserveCapacity(pts.count * 4)
            for i in 0..<(pts.count - 1) {
                let a = pts[i]
                let b = pts[i + 1]
                let dx = b.x - a.x
                let dy = b.y - a.y
                let p1 = CGPoint(x: a.x + dx / 3.0, y: a.y + dy / 3.0)
                let p3 = CGPoint(x: a.x + 2.0 * dx / 3.0, y: a.y + 2.0 * dy / 3.0)
                let p2 = CGPoint(
                    x: (a.x + b.x) * 0.5 + (dy * 0.288675 * amp),
                    y: (a.y + b.y) * 0.5 - (dx * 0.288675 * amp)
                )
                next.append(p1)
                next.append(p2)
                next.append(p3)
                next.append(b)
            }
            pts = next
        }

        var path = Path()
        for (idx, pt) in pts.enumerated() {
            let clampedY = max(2, min(size.height - 2, pt.y))
            let p = CGPoint(x: pt.x, y: clampedY)
            if idx == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        let prog = CGFloat((time * 0.22).truncatingRemainder(dividingBy: 1.0))
        let drawn = path.trimmedPath(from: 0, to: max(0.02, prog))
        let c1 = themedColor(.cyan)
        let c2 = themedColor(.white)
        context.stroke(drawn, with: .color(c1.opacity(0.35)), lineWidth: 2.8)
        context.stroke(drawn, with: .color(c2.opacity(0.95)), lineWidth: 1.1)
        if let tip = drawn.currentPoint {
            context.fill(Path(ellipseIn: CGRect(x: tip.x - 2.5, y: tip.y - 2.5, width: 5, height: 5)), with: .color(.white))
        }
    }

    private func drawFractalHilbert(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let side = max(12, size.height - 4)
        let blocks = max(1, Int(floor((size.width - 4) / (side + 4))))
        let stepW = size.width / CGFloat(blocks)
        let order = 3
        let n = 1 << order
        let totalPerBlock = n * n

        func hilbertXY(index: Int, order: Int) -> (Int, Int) {
            var x = 0
            var y = 0
            var t = index
            var s = 1
            while s < (1 << order) {
                let rx = 1 & (t / 2)
                let ry = 1 & (t ^ rx)
                if ry == 0 {
                    if rx == 1 {
                        x = s - 1 - x
                        y = s - 1 - y
                    }
                    let tmp = x
                    x = y
                    y = tmp
                }
                x += s * rx
                y += s * ry
                t /= 4
                s *= 2
            }
            return (x, y)
        }

        var fullPath = Path()
        for b in 0..<blocks {
            let xOff = CGFloat(b) * stepW + (stepW - side) * 0.5
            for i in 0..<totalPerBlock {
                let (hx, hy) = hilbertXY(index: i, order: order)
                let px = xOff + (CGFloat(hx) / CGFloat(n - 1)) * side
                let py = 2 + (CGFloat(hy) / CGFloat(n - 1)) * side
                let pt = CGPoint(x: px, y: py)
                if b == 0 && i == 0 {
                    fullPath.move(to: pt)
                } else {
                    fullPath.addLine(to: pt)
                }
            }
        }

        let prog = CGFloat((time * 0.14).truncatingRemainder(dividingBy: 1.0))
        let drawn = fullPath.trimmedPath(from: 0, to: max(0.01, prog))

        let hueShift = (time * 0.12).truncatingRemainder(dividingBy: 1.0)
        let grad = Gradient(colors: [
            themedColor(Color(hue: hueShift, saturation: 0.9, brightness: 1.0)),
            themedColor(Color(hue: (hueShift + 0.35).truncatingRemainder(dividingBy: 1.0), saturation: 0.9, brightness: 1.0))
        ])
        let shading = GraphicsContext.Shading.linearGradient(
            grad,
            startPoint: .zero,
            endPoint: CGPoint(x: size.width, y: 0)
        )
        context.stroke(drawn, with: shading, lineWidth: 1.15)
        if let tip = drawn.currentPoint {
            context.fill(Path(ellipseIn: CGRect(x: tip.x - 2.2, y: tip.y - 2.2, width: 4.4, height: 4.4)), with: .color(.white))
        }
    }

    private func aspectFitPath(points: [CGPoint], in rect: CGRect) -> Path {
        guard let first = points.first else { return Path() }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for p in points {
            if p.x < minX { minX = p.x }
            if p.x > maxX { maxX = p.x }
            if p.y < minY { minY = p.y }
            if p.y > maxY { maxY = p.y }
        }
        let spanX = max(0.0001, maxX - minX)
        let spanY = max(0.0001, maxY - minY)
        let scale = min(rect.width / spanX, rect.height / spanY)
        let drawW = spanX * scale
        let drawH = spanY * scale
        let offX = rect.minX + (rect.width - drawW) * 0.5
        let offY = rect.minY + (rect.height - drawH) * 0.5

        var path = Path()
        for (i, p) in points.enumerated() {
            let nx = offX + (p.x - minX) * scale
            let ny = offY + (p.y - minY) * scale
            let pt = CGPoint(x: nx, y: ny)
            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
        }
        return path
    }
}

private final class FractalBitmapCache: ObservableObject {
    let width = 360
    let height = 20

    private var mandelbrotEscape: [Float]?
    private var mandelbrotImage: CGImage?
    private var lastMandelbrotTime: TimeInterval = 0

    private var juliaImage: CGImage?
    private var lastJuliaTime: TimeInterval = 0

    lazy var barnsleyFernPoints: [CGPoint] = {
        var pts: [CGPoint] = []
        pts.reserveCapacity(520)
        var x = 0.0
        var y = 0.0
        var seed: UInt64 = 0x5DEECE66D
        for i in 0..<560 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let r = Double((seed >> 33) & 0xFFFF) / 65535.0
            let nx: Double
            let ny: Double
            if r < 0.01 {
                nx = 0.0
                ny = 0.16 * y
            } else if r < 0.86 {
                nx = 0.85 * x + 0.04 * y
                ny = -0.04 * x + 0.85 * y + 1.6
            } else if r < 0.93 {
                nx = 0.20 * x - 0.26 * y
                ny = 0.23 * x + 0.22 * y + 1.6
            } else {
                nx = -0.15 * x + 0.28 * y
                ny = 0.26 * x + 0.24 * y + 0.44
            }
            x = nx
            y = ny
            if i >= 20 {
                pts.append(CGPoint(x: x, y: y))
            }
        }
        return pts
    }()

    func mandelbrotFrame(time: TimeInterval, aspect: Double) -> CGImage? {
        if mandelbrotImage != nil && (time - lastMandelbrotTime) < (1.0 / 15.0) {
            return mandelbrotImage
        }
        lastMandelbrotTime = time

        if mandelbrotEscape == nil {
            var esc = [Float](repeating: 0, count: width * height)
            // Seahorse Valley with true aspect ratio (no squishing)
            let centerX = -0.743643887037151
            let centerY = 0.13182590420533
            let scaleY = 0.008
            let scaleX = scaleY * max(1.0, aspect)
            let maxIter = 46

            for py in 0..<height {
                let y0 = centerY + (Double(py) / Double(height - 1) - 0.5) * scaleY
                for px in 0..<width {
                    let x0 = centerX + (Double(px) / Double(width - 1) - 0.5) * scaleX
                    var x = 0.0
                    var y = 0.0
                    var iter = 0
                    while x * x + y * y <= 4.0 && iter < maxIter {
                        let xtemp = x * x - y * y + x0
                        y = 2.0 * x * y + y0
                        x = xtemp
                        iter += 1
                    }
                    let val: Float = (iter == maxIter) ? -1.0 : Float(iter) / Float(maxIter)
                    esc[py * width + px] = val
                }
            }
            mandelbrotEscape = esc
        }

        guard let esc = mandelbrotEscape else { return nil }
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        let shift = time * 0.35

        for i in 0..<(width * height) {
            let v = esc[i]
            let off = i * 4
            if v < 0 {
                bytes[off] = 4
                bytes[off + 1] = 4
                bytes[off + 2] = 10
            } else {
                let (r, g, b) = neonPalette(t: Double(v) * 2.2 + shift)
                bytes[off] = r
                bytes[off + 1] = g
                bytes[off + 2] = b
            }
        }
        mandelbrotImage = makeCGImage(bytes: bytes)
        return mandelbrotImage
    }

    func juliaFrame(time: TimeInterval, bass: Double, aspect: Double) -> CGImage? {
        if juliaImage != nil && (time - lastJuliaTime) < (1.0 / 15.0) {
            return juliaImage
        }
        lastJuliaTime = time

        let angle = time * 0.45
        let cr = -0.72 + 0.11 * cos(angle)
        let ci = 0.27015 + 0.11 * sin(angle) + bass * 0.04
        let maxIter = 26
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        let shift = time * 0.25
        let spanY = 0.45
        let spanX = spanY * max(1.0, aspect)

        for py in 0..<height {
            let zy0 = (Double(py) / Double(height - 1) - 0.5) * spanY
            for px in 0..<width {
                var zx = (Double(px) / Double(width - 1) - 0.5) * spanX
                var zy = zy0
                var iter = 0
                while zx * zx + zy * zy <= 4.0 && iter < maxIter {
                    let xtemp = zx * zx - zy * zy + cr
                    zy = 2.0 * zx * zy + ci
                    zx = xtemp
                    iter += 1
                }
                let off = (py * width + px) * 4
                if iter == maxIter {
                    bytes[off] = 6
                    bytes[off + 1] = 4
                    bytes[off + 2] = 14
                } else {
                    let t = Double(iter) / Double(maxIter)
                    let (r, g, b) = neonPalette(t: t * 1.8 + shift)
                    bytes[off] = r
                    bytes[off + 1] = g
                    bytes[off + 2] = b
                }
            }
        }
        juliaImage = makeCGImage(bytes: bytes)
        return juliaImage
    }

    private func neonPalette(t: Double) -> (UInt8, UInt8, UInt8) {
        let p = t * 6.2831853
        let r = UInt8(max(0, min(255, Int((0.5 + 0.5 * sin(p)) * 255))))
        let g = UInt8(max(0, min(255, Int((0.5 + 0.5 * sin(p + 2.094)) * 255))))
        let b = UInt8(max(0, min(255, Int((0.5 + 0.5 * sin(p + 4.188)) * 255))))
        return (r, g, b)
    }

    private func makeCGImage(bytes: [UInt8]) -> CGImage? {
        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }
}

struct VisualizerModuleView: View {
    @ObservedObject var spectrum: AudioSpectrumService
    let accentColor: Color
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @AppStorage("pulsebar.visualizer.style") private var styleRaw: Int = VisualizerStyle.mirrorSpectrum.rawValue
    @AppStorage("pulsebar.visualizer.crt") private var crtEnabled: Bool = false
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
        HStack(spacing: 6) {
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

            if style != .rtaMeter {
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    crtEnabled.toggle()
                }) {
                    Text("CRT")
                        .font(fontManager.font(size: 8, bold: true))
                        .foregroundColor(crtEnabled ? .black : .white.opacity(0.7))
                        .padding(.horizontal, 5)
                        .frame(height: 22)
                        .background(crtEnabled ? themeManager.accent(for: .cyan) : Color.white.opacity(0.12))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }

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
                leftLevel: spectrum.leftLevel,
                rightLevel: spectrum.rightLevel,
                crtEnabled: crtEnabled,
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

    @State private var touchNormalizedX: CGFloat? = nil

    private var resolvedAccent: Color {
        themeManager.accent(for: accentColor)
    }

    var body: some View {
        HStack(spacing: 10) {
            GeometryReader { geo in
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
                    leftLevel: spectrum.leftLevel,
                    rightLevel: spectrum.rightLevel,
                    timeString: timeString,
                    weatherIcon: weatherIcon,
                    tempText: tempText,
                    touchNormalizedX: touchNormalizedX,
                    accentColor: resolvedAccent
                )
                .frame(maxWidth: .infinity, maxHeight: 28)
                .contentShape(Rectangle())
                .overlay(
                    TouchBarTouchOverlay(
                        onTouchDown: { x in
                            touchNormalizedX = min(1.0, max(0.0, x / max(1, geo.size.width)))
                        },
                        onTouchMove: { x in
                            touchNormalizedX = min(1.0, max(0.0, x / max(1, geo.size.width)))
                        },
                        onCancelTouch: {
                            touchNormalizedX = nil
                        }
                    )
                    .allowsHitTesting(effect == .firefly)
                )
            }
            .frame(maxWidth: .infinity, maxHeight: 28)
            .clipped()
            .onTapGesture(count: 2) {
                if !spectrum.isCapturing {
                    spectrum.start()
                }
                onWake()
            }
            .onTapGesture {
                onWake()
            }

            if effect != .alwaysOnClock {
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
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.06))
                    .cornerRadius(6)
                    .offset(x: shiftX, y: shiftY)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .onTapGesture(count: 2) {
                        if !spectrum.isCapturing {
                            spectrum.start()
                        }
                        onWake()
                    }
                    .onTapGesture {
                        onWake()
                    }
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
            persistEffect(.plasmaWave)
            return
        }
        let nextIdx = (idx + step + all.count) % all.count
        let next = all[nextIdx]
        effect = next
        persistEffect(next)
    }

    private func persistEffect(_ newEffect: ScreensaverEffect) {
        UserDefaults.standard.set(newEffect.rawValue, forKey: "pulsebar.screensaver.effect")
        DispatchQueue.global(qos: .utility).async {
            let store = WeatherFinanceService()
            var settings = store.loadSettings()
            settings.screensaverEffect = newEffect.rawValue
            store.saveSettings(settings)
        }
    }
}

struct KeySparkOverlayView: View {
    @ObservedObject var pet: CyberPetService
    var accentColor: Color = .cyan
    @ObservedObject private var themeManager = PulseThemeManager.shared

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let age = t - pet.lastKeySparkTime
            Canvas { context, size in
                guard pet.lastKeySparkTime > 0, age >= 0, age < 0.32 else { return }
                let progress = age / 0.32
                let alpha = 1.0 - progress
                let x = max(8, min(size.width - 8, pet.lastKeyNormalizedX * size.width))
                let col = themeManager.accent(for: accentColor)
                let spread = CGFloat(6.0 + progress * 22.0)

                // Bottom edge spark glow
                let glowRect = CGRect(x: x - spread, y: size.height - 3.0, width: spread * 2, height: 3.0)
                context.fill(
                    Path(roundedRect: glowRect, cornerRadius: 1.5),
                    with: .color(col.opacity(alpha * 0.75))
                )

                // Rising spark particles
                for i in -1...1 {
                    let px = x + CGFloat(i) * CGFloat(3.0 + progress * 9.0)
                    let py = size.height - 2.0 - CGFloat(progress) * (i == 0 ? 11.0 : 7.5)
                    let r: CGFloat = i == 0 ? 2.0 : 1.3
                    context.fill(
                        Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                        with: .color(.white.opacity(alpha * 0.9))
                    )
                }
            }
        }
        .allowsHitTesting(false)
    }
}
