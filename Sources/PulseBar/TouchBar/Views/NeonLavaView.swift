import Darwin
import SwiftUI

final class PlaygroundThermalMonitor {
    static let shared = PlaygroundThermalMonitor()

    private var lastSampleTime: TimeInterval = 0
    private var prevTicks: (user: UInt64, sys: UInt64, idle: UInt64, nice: UInt64)?
    private var cached: (cpuPercent: Double, cpuTemp: Double, isOverheated: Bool) = (0, 0, false)

    private init() {}

    func currentState() -> (cpuPercent: Double, cpuTemp: Double, isOverheated: Bool) {
        let now = Date.timeIntervalSinceReferenceDate
        if lastSampleTime > 0 && (now - lastSampleTime) < 2.5 {
            return cached
        }
        lastSampleTime = now
        let cpu = readCPUUsage()
        let temp = PulseHardwareSensors.readSnapshot().cpuTempCelsius
        let hot = cpu > 85.0 || temp > 88.0
        cached = (cpu, temp, hot)
        return cached
    }

    private func readCPUUsage() -> Double {
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0
        var numCPUs: natural_t = 0
        let err = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numCpuInfo)
        guard err == KERN_SUCCESS, let info = cpuInfo else { return cached.cpuPercent }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(numCpuInfo) * vm_size_t(MemoryLayout<integer_t>.stride))
        }

        var user: UInt64 = 0, sys: UInt64 = 0, idle: UInt64 = 0, nice: UInt64 = 0
        for i in 0..<Int(numCPUs) {
            let base = Int(CPU_STATE_MAX) * i
            user += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_USER)]))
            sys += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_SYSTEM)]))
            idle += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_IDLE)]))
            nice += UInt64(bitPattern: Int64(info[base + Int(CPU_STATE_NICE)]))
        }

        defer { prevTicks = (user, sys, idle, nice) }
        guard let prev = prevTicks else { return cached.cpuPercent }
        let du = user >= prev.user ? user - prev.user : 0
        let ds = sys >= prev.sys ? sys - prev.sys : 0
        let di = idle >= prev.idle ? idle - prev.idle : 0
        let dn = nice >= prev.nice ? nice - prev.nice : 0
        let total = du + ds + di + dn
        guard total > 0 else { return cached.cpuPercent }
        return min(100, max(0, Double(du + ds + dn) / Double(total) * 100.0))
    }
}

enum LavaPalette: Int, CaseIterable {
    case magma = 0
    case neon = 1
    case toxic = 2
    case plasma = 3
    case cyber = 4
    case ice = 5
    case gold = 6

    var title: String {
        switch self {
        case .magma: return "MAGMA"
        case .neon: return "NEON"
        case .toxic: return "TOXIC"
        case .plasma: return "PLSMA"
        case .cyber: return "CYBER"
        case .ice: return "ICE"
        case .gold: return "GOLD"
        }
    }

    var topColor: Color {
        switch self {
        case .magma: return .yellow
        case .neon: return .cyan
        case .toxic: return .mint
        case .plasma: return .pink
        case .cyber: return .cyan
        case .ice: return .white
        case .gold: return .yellow
        }
    }

    var baseColor: Color {
        switch self {
        case .magma: return .red
        case .neon: return .pink
        case .toxic: return .green
        case .plasma: return .purple
        case .cyber: return Color(red: 0.55, green: 0.05, blue: 0.95)
        case .ice: return .blue
        case .gold: return Color(red: 0.85, green: 0.45, blue: 0.05)
        }
    }
}

struct LavaDrop {
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var radius: CGFloat
    var life: CGFloat
    var isHighSpark: Bool = false
}

struct LavaBlob {
    var xRatio: CGFloat
    var yRatio: CGFloat
    var vxRatio: CGFloat
    var vyRatio: CGFloat
    var radius: CGFloat
    var phase: Double
}

final class LavaSimulation: ObservableObject {
    private let nodeCount = 64
    var heights: [CGFloat]
    private var velocities: [CGFloat]
    var drops: [LavaDrop] = []
    var blobs: [LavaBlob] = []
    private var lastTick: TimeInterval = 0
    private var lastHaptic: TimeInterval = 0
    var fieldWidth: CGFloat = 0

    init() {
        heights = Array(repeating: 0, count: 64)
        velocities = Array(repeating: 0, count: 64)
        blobs = (0..<7).map { i in
            LavaBlob(
                xRatio: CGFloat(i + 1) / 8.0,
                yRatio: CGFloat.random(in: 0.25...0.78),
                vxRatio: CGFloat.random(in: -0.05...0.05),
                vyRatio: CGFloat.random(in: -0.18...0.18),
                radius: CGFloat.random(in: 6.0...11.0),
                phase: Double(i) * 1.1
            )
        }
    }

    func splash(atX x: CGFloat, strength: CGFloat) {
        let w = max(1, fieldWidth)
        let norm = min(1.0, max(0.0, x / w))
        let idx = min(nodeCount - 1, max(0, Int(norm * CGFloat(nodeCount - 1))))

        velocities[idx] += strength
        if idx > 0 { velocities[idx - 1] += strength * 0.65 }
        if idx + 1 < nodeCount { velocities[idx + 1] += strength * 0.65 }

        // Spawn droplets
        for _ in 0..<2 {
            drops.append(LavaDrop(
                x: x + CGFloat.random(in: -4...4),
                y: 14,
                vx: CGFloat.random(in: -45...45),
                vy: CGFloat.random(in: -65 ... -28),
                radius: CGFloat.random(in: 1.3...2.4),
                life: 1.0
            ))
        }

        let now = Date.timeIntervalSinceReferenceDate
        if now - lastHaptic >= 0.075 {
            lastHaptic = now
            PulseFeedbackService.shared.playPurr()
        }
    }

    func step(time: TimeInterval, bassEnergy: Float, highEnergy: Float, size: CGSize, metaballs: Bool, isOverheated: Bool = false) {
        fieldWidth = size.width
        if lastTick == 0 {
            lastTick = time
            return
        }
        let dt = CGFloat(min(0.05, max(0.005, time - lastTick)))
        lastTick = time

        // Bass kick smoothly agitates multiple points across actual width
        if bassEnergy > 0.22 {
            let energy = CGFloat(bassEnergy)
            for k in 0..<3 {
                let center = Int((sin(time * 3.1 + Double(k) * 2.1) * 0.5 + 0.5) * Double(nodeCount - 1))
                for offset in -2...2 {
                    let idx = center + offset
                    if idx >= 0 && idx < nodeCount {
                        let falloff = 1.0 - CGFloat(abs(offset)) * 0.25
                        velocities[idx] += energy * 22.0 * falloff * dt
                    }
                }
            }
        }

        // High frequencies (or thermal overheat) spawn rising neon sparks/bubbles across actual size.width
        let effectiveHigh = isOverheated ? max(highEnergy, 0.45) : highEnergy
        if effectiveHigh > 0.16 && size.width > 10 && drops.count < 44 {
            let spawnCount = effectiveHigh > 0.35 ? 2 : 1
            for _ in 0..<spawnCount {
                drops.append(LavaDrop(
                    x: CGFloat.random(in: 6...(size.width - 6)),
                    y: size.height - 4,
                    vx: CGFloat.random(in: -18...18),
                    vy: -CGFloat.random(in: 24...52) * CGFloat(0.7 + effectiveHigh),
                    radius: CGFloat.random(in: 1.0...2.0),
                    life: 1.0,
                    isHighSpark: true
                ))
            }
        }

        // Update metaballs if active
        if metaballs {
            let thermalBoost: CGFloat = isOverheated ? 1.85 : 1.0
            let boost = (1.0 + CGFloat(min(1.5, bassEnergy * 2.2))) * thermalBoost
            for i in blobs.indices {
                blobs[i].phase += Double(dt) * (isOverheated ? 3.8 : 2.2)
                blobs[i].xRatio += blobs[i].vxRatio * dt * boost
                blobs[i].yRatio += blobs[i].vyRatio * dt * boost + CGFloat(sin(blobs[i].phase)) * 0.04 * dt
                if blobs[i].xRatio < 0.05 { blobs[i].xRatio = 0.05; blobs[i].vxRatio = abs(blobs[i].vxRatio) }
                if blobs[i].xRatio > 0.95 { blobs[i].xRatio = 0.95; blobs[i].vxRatio = -abs(blobs[i].vxRatio) }
                if blobs[i].yRatio < 0.18 { blobs[i].yRatio = 0.18; blobs[i].vyRatio = abs(blobs[i].vyRatio) }
                if blobs[i].yRatio > 0.85 { blobs[i].yRatio = 0.85; blobs[i].vyRatio = -abs(blobs[i].vyRatio) }
            }
        }

        // 1D wave spring physics
        let tension: CGFloat = 140.0
        let damping: CGFloat = 3.8
        let spread: CGFloat = 0.28

        for i in 0..<nodeCount {
            let accel = -tension * heights[i] - damping * velocities[i]
            velocities[i] += accel * dt
            heights[i] += velocities[i] * dt
            heights[i] = min(11.0, max(-11.0, heights[i]))
        }

        var leftDeltas = [CGFloat](repeating: 0, count: nodeCount)
        var rightDeltas = [CGFloat](repeating: 0, count: nodeCount)
        for _ in 0..<2 {
            for i in 0..<nodeCount {
                if i > 0 {
                    leftDeltas[i] = spread * (heights[i] - heights[i - 1])
                    velocities[i - 1] += leftDeltas[i]
                }
                if i + 1 < nodeCount {
                    rightDeltas[i] = spread * (heights[i] - heights[i + 1])
                    velocities[i + 1] += rightDeltas[i]
                }
            }
            for i in 0..<nodeCount {
                if i > 0 { heights[i - 1] += leftDeltas[i] * 0.2 }
                if i + 1 < nodeCount { heights[i + 1] += rightDeltas[i] * 0.2 }
            }
        }

        // Update droplets & high-freq sparks
        for i in drops.indices {
            if drops[i].isHighSpark {
                drops[i].vy -= 18 * dt // float upward
                drops[i].vx += CGFloat(sin(time * 9.0 + Double(i))) * 15 * dt
                drops[i].life -= dt * 1.4
            } else {
                drops[i].vy += 220 * dt
                drops[i].life -= dt * 1.8
            }
            drops[i].x += drops[i].vx * dt
            drops[i].y += drops[i].vy * dt
        }
        drops.removeAll { $0.life <= 0 || $0.y > size.height + 4 || $0.y < -4 }
    }
}

struct NeonLavaView: View {
    @ObservedObject var spectrum: AudioSpectrumService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @StateObject private var sim = LavaSimulation()
    @AppStorage("pulsebar.lava.palette") private var paletteRaw: Int = LavaPalette.magma.rawValue
    @AppStorage("pulsebar.lava.metaballs") private var metaballsMode: Bool = false

    private var palette: LavaPalette {
        LavaPalette(rawValue: paletteRaw) ?? .magma
    }

    var body: some View {
        let activePalette = palette
        HStack(spacing: 6) {
            Button(action: cyclePalette) {
                Text(activePalette.title)
                    .font(fontManager.font(size: 9, bold: true))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(activePalette.topColor)
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            Button(action: {
                PulseFeedbackService.shared.playTap()
                metaballsMode.toggle()
            }) {
                Text(metaballsMode ? "BLOB" : "WAVE")
                    .font(fontManager.font(size: 8.5, bold: true))
                    .foregroundColor(metaballsMode ? .black : activePalette.topColor)
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(metaballsMode ? activePalette.topColor : activePalette.topColor.opacity(0.16))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let bass = spectrum.bands.prefix(6).reduce(0, +) / 6.0
                let highs = spectrum.bands.suffix(8).reduce(0, +) / 8.0
                let thermal = PlaygroundThermalMonitor.shared.currentState()
                Canvas { context, size in
                    sim.step(time: t, bassEnergy: bass, highEnergy: highs, size: size, metaballs: metaballsMode, isOverheated: thermal.isOverheated)
                    drawLava(context: &context, size: size, time: t, bass: bass, highs: highs, palette: activePalette, isOverheated: thermal.isOverheated)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 28)
            .background(Color.black)
            .contentShape(Rectangle())
            .overlay(
                TouchBarTouchOverlay(
                    onTouchDown: { x in sim.splash(atX: x, strength: -95.0) },
                    onTouchMove: { x in sim.splash(atX: x, strength: -85.0) }
                )
            )
        }
    }

    private func cyclePalette() {
        PulseFeedbackService.shared.playTap()
        let all = LavaPalette.allCases
        let idx = all.firstIndex(of: palette) ?? 0
        paletteRaw = all[(idx + 1) % all.count].rawValue
    }

    private func drawLava(context: inout GraphicsContext, size: CGSize, time: TimeInterval, bass: Float, highs: Float, palette: LavaPalette, isOverheated: Bool = false) {
        let topCol: Color = isOverheated ? .white : palette.topColor
        let baseCol: Color = isOverheated ? Color(red: 0.95, green: 0.12, blue: 0.08) : palette.baseColor

        if metaballsMode {
            let glow = 0.65 + Double(min(1.0, bass)) * 0.35
            for blob in sim.blobs {
                let cx = blob.xRatio * size.width
                let cy = blob.yRatio * size.height
                let pulse = 1.0 + CGFloat(sin(blob.phase) * 0.16) + CGFloat(min(0.6, bass * 0.8))
                let r = blob.radius * pulse
                let outer = CGRect(x: cx - r, y: cy - r * 0.72, width: r * 2, height: r * 1.44)
                let inner = CGRect(x: cx - r * 0.55, y: cy - r * 0.38, width: r * 1.1, height: r * 0.76)
                context.fill(Path(ellipseIn: outer), with: .color(baseCol.opacity(0.45 * glow)))
                context.fill(Path(ellipseIn: inner), with: .color(topCol.opacity(0.8 * glow)))
            }
        }

        let baseLevel = size.height * (metaballsMode ? 0.68 : 0.52) - CGFloat(min(1.0, bass)) * 2.5
        let count = sim.heights.count
        let stepX = size.width / CGFloat(count - 1)

        var fillPath = Path()
        var crestPath = Path()
        fillPath.move(to: CGPoint(x: 0, y: size.height))

        for i in 0..<count {
            let x = CGFloat(i) * stepX
            let ambient = CGFloat(sin(time * (isOverheated ? 4.2 : 2.4) + Double(i) * 0.25)) * (isOverheated ? 1.9 : 1.4)
            let y = min(size.height - 2, max(3, baseLevel + sim.heights[i] + ambient))
            let pt = CGPoint(x: x, y: y)
            fillPath.addLine(to: pt)
            if i == 0 { crestPath.move(to: pt) }
            else { crestPath.addLine(to: pt) }
        }

        fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
        fillPath.closeSubpath()

        let grad = Gradient(colors: [topCol.opacity(0.88), baseCol.opacity(0.92)])
        context.fill(fillPath, with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: 4), endPoint: CGPoint(x: 0, y: size.height)))
        context.stroke(crestPath, with: .color(.white.opacity(0.75 + Double(min(0.25, highs)))), lineWidth: 1.5)

        // Splash droplets & high-frequency sparks
        for drop in sim.drops {
            let r = CGRect(x: drop.x - drop.radius, y: drop.y - drop.radius, width: drop.radius * 2, height: drop.radius * 2)
            let col = drop.isHighSpark ? Color.white : topCol
            context.fill(Path(ellipseIn: r), with: .color(col.opacity(Double(drop.life))))
        }
    }
}
