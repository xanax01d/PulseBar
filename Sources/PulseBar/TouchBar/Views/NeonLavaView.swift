import SwiftUI

enum LavaPalette: Int, CaseIterable {
    case magma = 0
    case neon = 1
    case toxic = 2
    case plasma = 3

    var title: String {
        switch self {
        case .magma: return "MAGMA"
        case .neon: return "NEON"
        case .toxic: return "TOXIC"
        case .plasma: return "PLSMA"
        }
    }

    var topColor: Color {
        switch self {
        case .magma: return .yellow
        case .neon: return .cyan
        case .toxic: return .mint
        case .plasma: return .pink
        }
    }

    var baseColor: Color {
        switch self {
        case .magma: return .red
        case .neon: return .pink
        case .toxic: return .green
        case .plasma: return .purple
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
}

final class LavaSimulation: ObservableObject {
    @Published var palette: LavaPalette = .magma

    private let nodeCount = 64
    var heights: [CGFloat]
    private var velocities: [CGFloat]
    var drops: [LavaDrop] = []
    private var lastTick: TimeInterval = 0
    private var lastHaptic: TimeInterval = 0
    var fieldWidth: CGFloat = 500

    init() {
        heights = Array(repeating: 0, count: 64)
        velocities = Array(repeating: 0, count: 64)
    }

    func cyclePalette() {
        PulseFeedbackService.shared.playTap()
        let all = LavaPalette.allCases
        let idx = all.firstIndex(of: palette) ?? 0
        palette = all[(idx + 1) % all.count]
    }

    func splash(atX x: CGFloat, strength: CGFloat) {
        let norm = min(1.0, max(0.0, x / max(1, fieldWidth)))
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

    func step(time: TimeInterval, bassEnergy: Float, size: CGSize) {
        fieldWidth = size.width
        if lastTick == 0 {
            lastTick = time
            return
        }
        let dt = CGFloat(min(0.05, max(0.005, time - lastTick)))
        lastTick = time

        // Bass kick gently agitates waves
        if bassEnergy > 0.25 {
            let randomIdx = Int(time * 23.0) % nodeCount
            velocities[randomIdx] += CGFloat(bassEnergy) * 24.0 * dt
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

        // Update droplets
        for i in drops.indices {
            drops[i].vy += 220 * dt
            drops[i].x += drops[i].vx * dt
            drops[i].y += drops[i].vy * dt
            drops[i].life -= dt * 1.8
        }
        drops.removeAll { $0.life <= 0 || $0.y > size.height + 4 }
    }
}

struct NeonLavaView: View {
    @ObservedObject var spectrum: AudioSpectrumService
    @StateObject private var sim = LavaSimulation()

    var body: some View {
        HStack(spacing: 8) {
            Button(action: { sim.cyclePalette() }) {
                Text(sim.palette.title)
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(sim.palette.topColor)
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let bass = spectrum.bands.prefix(6).reduce(0, +) / 6.0
                Canvas { context, size in
                    sim.step(time: t, bassEnergy: bass, size: size)
                    drawLava(context: &context, size: size, time: t, bass: bass)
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

    private func drawLava(context: inout GraphicsContext, size: CGSize, time: TimeInterval, bass: Float) {
        let baseLevel = size.height * 0.52 - CGFloat(min(1.0, bass)) * 2.5
        let count = sim.heights.count
        let stepX = size.width / CGFloat(count - 1)

        var fillPath = Path()
        var crestPath = Path()
        fillPath.move(to: CGPoint(x: 0, y: size.height))

        for i in 0..<count {
            let x = CGFloat(i) * stepX
            let ambient = CGFloat(sin(time * 2.4 + Double(i) * 0.25)) * 1.4
            let y = min(size.height - 2, max(3, baseLevel + sim.heights[i] + ambient))
            let pt = CGPoint(x: x, y: y)
            fillPath.addLine(to: pt)
            if i == 0 { crestPath.move(to: pt) }
            else { crestPath.addLine(to: pt) }
        }

        fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
        fillPath.closeSubpath()

        let grad = Gradient(colors: [sim.palette.topColor.opacity(0.85), sim.palette.baseColor.opacity(0.9)])
        context.fill(fillPath, with: .linearGradient(grad, startPoint: CGPoint(x: 0, y: 4), endPoint: CGPoint(x: 0, y: size.height)))
        context.stroke(crestPath, with: .color(.white.opacity(0.75)), lineWidth: 1.5)

        // Splash droplets
        for drop in sim.drops {
            let r = CGRect(x: drop.x - drop.radius, y: drop.y - drop.radius, width: drop.radius * 2, height: drop.radius * 2)
            context.fill(Path(ellipseIn: r), with: .color(sim.palette.topColor.opacity(Double(drop.life))))
        }
    }
}
