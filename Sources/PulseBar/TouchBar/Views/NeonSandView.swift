import SwiftUI

enum SandMaterial: UInt8, CaseIterable {
    case sand = 1
    case water = 2
    case fire = 3
    case wall = 4

    var title: String {
        switch self {
        case .sand: return "SAND"
        case .water: return "WATR"
        case .fire: return "FIRE"
        case .wall: return "WALL"
        }
    }

    var pillColor: Color {
        switch self {
        case .sand: return Color(red: 1.0, green: 0.76, blue: 0.18)
        case .water: return .cyan
        case .fire: return Color(red: 1.0, green: 0.34, blue: 0.12)
        case .wall: return Color(white: 0.82)
        }
    }
}

final class NeonSandSimulation: ObservableObject {
    let width = 180
    let height = 16

    var cells: [UInt8]
    var meta: [UInt8]
    var lastObservedKeyTapTime: TimeInterval = 0
    var lastBounceNormalizedX: CGFloat = 0.5
    private var frameCounter: Int = 0
    private var lastTick: TimeInterval = 0

    init() {
        let count = 180 * 16
        self.cells = [UInt8](repeating: 0, count: count)
        self.meta = [UInt8](repeating: 0, count: count)
        seedInitialDunes()
    }

    func clear() {
        for i in 0..<cells.count {
            cells[i] = 0
            meta[i] = 0
        }
    }

    private func seedInitialDunes() {
        for x in 20..<65 {
            let h = 2 + Int((sin(Double(x) * 0.14) * 0.5 + 0.5) * 4.0)
            for dy in 0..<h {
                let y = height - 1 - dy
                setCell(x: x, y: y, type: SandMaterial.sand.rawValue, variant: UInt8.random(in: 0...3))
            }
        }
        for x in 105..<150 {
            let h = 2 + Int((cos(Double(x) * 0.16) * 0.5 + 0.5) * 3.0)
            for dy in 0..<h {
                let y = height - 1 - dy
                setCell(x: x, y: y, type: SandMaterial.water.rawValue, variant: UInt8.random(in: 0...3))
            }
        }
    }

    @inline(__always)
    private func idx(_ x: Int, _ y: Int) -> Int {
        y * width + x
    }

    @inline(__always)
    private func setCell(x: Int, y: Int, type: UInt8, variant: UInt8) {
        guard x >= 0 && x < width && y >= 0 && y < height else { return }
        let i = idx(x, y)
        cells[i] = type
        meta[i] = variant
    }

    @inline(__always)
    private func swapCells(_ a: Int, _ b: Int) {
        cells.swapAt(a, b)
        meta.swapAt(a, b)
    }

    func spawn(normalizedX: CGFloat, material: SandMaterial) {
        let cx = max(0, min(width - 1, Int(normalizedX * CGFloat(width - 1))))

        switch material {
        case .sand:
            for dx in -2...2 {
                let x = cx + dx
                let y = Int.random(in: 1...3)
                if x >= 0 && x < width && cells[idx(x, y)] == 0 {
                    setCell(x: x, y: y, type: material.rawValue, variant: UInt8.random(in: 0...3))
                }
            }
        case .water:
            for dx in -2...2 {
                let x = cx + dx
                let y = Int.random(in: 1...3)
                if x >= 0 && x < width && cells[idx(x, y)] == 0 {
                    setCell(x: x, y: y, type: material.rawValue, variant: UInt8.random(in: 0...3))
                }
            }
        case .fire:
            for dx in -2...2 {
                let x = cx + dx
                let y = Int.random(in: (height - 4)...(height - 1))
                if x >= 0 && x < width && cells[idx(x, y)] != SandMaterial.wall.rawValue {
                    setCell(x: x, y: y, type: material.rawValue, variant: UInt8.random(in: 10...16))
                }
            }
        case .wall:
            for dx in -1...1 {
                for dy in -1...1 {
                    let x = cx + dx
                    let y = (height / 2) + dy
                    setCell(x: x, y: y, type: material.rawValue, variant: UInt8.random(in: 0...2))
                }
            }
        }
    }

    /// Injects an upward subwoofer scatter bounce near the pressed key's normalized X position.
    func subwooferBounce(normalizedX: CGFloat) {
        lastBounceNormalizedX = normalizedX
        let cx = max(0, min(width - 1, Int(normalizedX * CGFloat(width - 1))))
        let radius = 11

        let xMin = max(0, cx - radius)
        let xMax = min(width - 1, cx + radius)

        // Lift particles from top to bottom so lifted cells don't immediately collide with each other
        for y in 2..<height {
            for x in xMin...xMax {
                let i = idx(x, y)
                let t = cells[i]
                guard t == SandMaterial.sand.rawValue || t == SandMaterial.water.rawValue else { continue }
                let dist = abs(x - cx)
                let lift = max(1, 4 - (dist / 3))
                let targetY = max(0, y - Int.random(in: 1...lift))
                let targetX = max(0, min(width - 1, x + Int.random(in: -2...2)))
                let ti = idx(targetX, targetY)
                if cells[ti] == 0 {
                    swapCells(i, ti)
                }
            }
        }

        // Subtle subwoofer spark at the floor
        for dx in -2...2 {
            let sx = cx + dx
            if sx >= 0 && sx < width && cells[idx(sx, height - 1)] == 0 && Int.random(in: 0...2) == 0 {
                setCell(x: sx, y: height - 1, type: SandMaterial.fire.rawValue, variant: UInt8.random(in: 5...9))
            }
        }
    }

    func step(now: TimeInterval) {
        if lastTick > 0 && (now - lastTick) < (1.0 / 34.0) {
            return
        }
        lastTick = now
        frameCounter &+= 1
        let leftToRight = (frameCounter % 2 == 0)

        // 1. Falling pass (sand & water): bottom-to-top
        for y in stride(from: height - 2, through: 0, by: -1) {
            for stepX in 0..<width {
                let x = leftToRight ? stepX : (width - 1 - stepX)
                let i = idx(x, y)
                let type = cells[i]

                if type == SandMaterial.sand.rawValue {
                    let below = idx(x, y + 1)
                    if cells[below] == 0 || cells[below] == SandMaterial.water.rawValue {
                        swapCells(i, below)
                    } else {
                        let dirFirst = ((x + frameCounter) & 1) == 0 ? -1 : 1
                        let nx1 = x + dirFirst
                        let nx2 = x - dirFirst
                        if nx1 >= 0 && nx1 < width && (cells[idx(nx1, y + 1)] == 0 || cells[idx(nx1, y + 1)] == SandMaterial.water.rawValue) {
                            swapCells(i, idx(nx1, y + 1))
                        } else if nx2 >= 0 && nx2 < width && (cells[idx(nx2, y + 1)] == 0 || cells[idx(nx2, y + 1)] == SandMaterial.water.rawValue) {
                            swapCells(i, idx(nx2, y + 1))
                        }
                    }
                } else if type == SandMaterial.water.rawValue {
                    let below = idx(x, y + 1)
                    if cells[below] == 0 {
                        swapCells(i, below)
                    } else {
                        let dirFirst = ((x + frameCounter) & 1) == 0 ? -1 : 1
                        let nx1 = x + dirFirst
                        let nx2 = x - dirFirst
                        if nx1 >= 0 && nx1 < width && cells[idx(nx1, y + 1)] == 0 {
                            swapCells(i, idx(nx1, y + 1))
                        } else if nx2 >= 0 && nx2 < width && cells[idx(nx2, y + 1)] == 0 {
                            swapCells(i, idx(nx2, y + 1))
                        } else if nx1 >= 0 && nx1 < width && cells[idx(nx1, y)] == 0 {
                            swapCells(i, idx(nx1, y))
                        } else if nx2 >= 0 && nx2 < width && cells[idx(nx2, y)] == 0 {
                            swapCells(i, idx(nx2, y))
                        }
                    }
                }
            }
        }

        // Bottom-row water lateral flow
        let bottomY = height - 1
        for stepX in 0..<width {
            let x = leftToRight ? stepX : (width - 1 - stepX)
            let i = idx(x, bottomY)
            if cells[i] == SandMaterial.water.rawValue {
                let dir = ((x + frameCounter) & 1) == 0 ? -1 : 1
                let nx = x + dir
                if nx >= 0 && nx < width && cells[idx(nx, bottomY)] == 0 {
                    swapCells(i, idx(nx, bottomY))
                }
            }
        }

        // 2. Rising pass (fire): top-to-bottom
        for y in 0..<height {
            for stepX in 0..<width {
                let x = leftToRight ? stepX : (width - 1 - stepX)
                let i = idx(x, y)
                if cells[i] == SandMaterial.fire.rawValue {
                    if meta[i] <= 1 {
                        cells[i] = 0
                        meta[i] = 0
                        continue
                    }
                    meta[i] &-= 1
                    if y > 0 {
                        let drift = Int.random(in: -1...1)
                        let tx = max(0, min(width - 1, x + drift))
                        let ti = idx(tx, y - 1)
                        if cells[ti] == 0 {
                            swapCells(i, ti)
                        } else if cells[ti] == SandMaterial.water.rawValue {
                            // Water extinguishes fire
                            cells[i] = 0
                            meta[i] = 0
                        }
                    }
                }
            }
        }
    }
}

struct NeonSandView: View {
    @ObservedObject var pet: CyberPetService
    @StateObject private var sim = NeonSandSimulation()
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @State private var selectedMaterial: SandMaterial = .sand

    var body: some View {
        HStack(spacing: 4) {
            ForEach(SandMaterial.allCases, id: \.rawValue) { mat in
                let isSelected = (selectedMaterial == mat)
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    selectedMaterial = mat
                }) {
                    Text(mat.title)
                        .font(fontManager.font(size: 8, bold: true))
                        .foregroundColor(isSelected ? .black : mat.pillColor)
                        .padding(.horizontal, 5)
                        .frame(height: 22)
                        .background(isSelected ? themeManager.accent(for: mat.pillColor) : Color.white.opacity(0.10))
                        .cornerRadius(4)
                }
                .buttonStyle(.plain)
            }

            Button(action: {
                PulseFeedbackService.shared.playTap()
                sim.clear()
            }) {
                Text("CLR")
                    .font(fontManager.font(size: 8, bold: true))
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.horizontal, 5)
                    .frame(height: 22)
                    .background(Color.white.opacity(0.10))
                    .cornerRadius(4)
            }
            .buttonStyle(.plain)

            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    Canvas { context, size in
                        if pet.lastKeyTapTime != sim.lastObservedKeyTapTime {
                            sim.lastObservedKeyTapTime = pet.lastKeyTapTime
                            sim.subwooferBounce(normalizedX: pet.lastKeyNormalizedX)
                        }
                        sim.step(now: t)
                        drawGrid(context: &context, size: size, time: t)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: 26)
                .background(Color.black)
                .cornerRadius(4)
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(themeManager.accent(for: selectedMaterial.pillColor).opacity(0.35), lineWidth: 1)
                )
                .contentShape(Rectangle())
                .overlay(
                    TouchBarTouchOverlay(
                        onTouchDown: { x in
                            let norm = min(1.0, max(0.0, x / max(1, geo.size.width)))
                            sim.spawn(normalizedX: norm, material: selectedMaterial)
                        },
                        onTouchMove: { x in
                            let norm = min(1.0, max(0.0, x / max(1, geo.size.width)))
                            sim.spawn(normalizedX: norm, material: selectedMaterial)
                        }
                    )
                )
            }
            .frame(maxWidth: .infinity, maxHeight: 26)
        }
        .frame(height: 30)
    }

    private func drawGrid(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let cellW = size.width / CGFloat(sim.width)
        let cellH = size.height / CGFloat(sim.height)

        for y in 0..<sim.height {
            let rowOffset = y * sim.width
            let py = CGFloat(y) * cellH
            for x in 0..<sim.width {
                let i = rowOffset + x
                let type = sim.cells[i]
                guard type != 0 else { continue }

                let variant = sim.meta[i]
                let color: Color
                switch type {
                case SandMaterial.sand.rawValue:
                    let shade = 0.82 + Double(variant) * 0.05
                    color = Color(red: 1.0, green: 0.72 * shade, blue: 0.14)
                case SandMaterial.water.rawValue:
                    let shade = 0.75 + Double(variant) * 0.08
                    color = Color(red: 0.1, green: 0.82 * shade, blue: 1.0)
                case SandMaterial.fire.rawValue:
                    let life = min(1.0, Double(variant) / 14.0)
                    color = life > 0.65
                        ? Color(red: 1.0, green: 0.85, blue: 0.25)
                        : Color(red: 1.0, green: 0.30 * life + 0.12, blue: 0.06).opacity(max(0.25, life))
                case SandMaterial.wall.rawValue:
                    let w = 0.65 + Double(variant) * 0.12
                    color = Color(white: w)
                default:
                    continue
                }

                let rect = CGRect(
                    x: CGFloat(x) * cellW,
                    y: py,
                    width: max(1.0, cellW + 0.35),
                    height: max(1.0, cellH + 0.35)
                )
                context.fill(Path(rect), with: .color(color))
            }
        }

        // Subwoofer shockwave pulse on recent key tap
        let tapAge = time - pet.lastKeyTapTime
        if tapAge >= 0 && tapAge < 0.16 {
            let alpha = (1.0 - tapAge / 0.16) * 0.55
            let cx = sim.lastBounceNormalizedX * size.width
            let pulseW: CGFloat = 26 + CGFloat(tapAge * 140)
            let pulseRect = CGRect(x: cx - pulseW / 2, y: size.height - 2.5, width: pulseW, height: 2.5)
            context.fill(
                Path(roundedRect: pulseRect, cornerRadius: 1.25),
                with: .color(themeManager.accent(for: .cyan).opacity(alpha))
            )
        }
    }
}
