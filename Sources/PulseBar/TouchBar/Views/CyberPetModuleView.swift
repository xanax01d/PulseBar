import ImageIO
import SwiftUI

private final class AlienDanceSprite {
    static let shared = AlienDanceSprite()

    struct Frame {
        let image: CGImage
        let duration: Double
    }

    let frames: [Frame]
    let totalDuration: Double
    private var accumulatedPhase: Double = 0
    private var lastFrameTime: TimeInterval = 0

    private init() {
        guard let url = Bundle.main.url(forResource: "alien_dance", withExtension: "gif"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            self.frames = []
            self.totalDuration = 1.0
            return
        }

        let count = CGImageSourceGetCount(src)
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 48,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        var loaded: [Frame] = []
        var total = 0.0

        for i in 0..<count {
            guard let cgImg = CGImageSourceCreateThumbnailAtIndex(src, i, thumbOpts as CFDictionary)
                ?? CGImageSourceCreateImageAtIndex(src, i, nil) else { continue }
            let delay = Self.frameDuration(src: src, index: i)
            let keyed = Self.keyOutOuterBackground(cgImg) ?? cgImg
            loaded.append(Frame(image: keyed, duration: delay))
            total += delay
        }

        self.frames = loaded
        self.totalDuration = max(0.1, total)
    }

    func frame(at time: TimeInterval, speedMultiplier: Double) -> CGImage? {
        guard !frames.isEmpty else { return nil }
        if lastFrameTime == 0 {
            lastFrameTime = time
        } else {
            let dt = min(0.1, max(0.0, time - lastFrameTime))
            lastFrameTime = time
            accumulatedPhase = (accumulatedPhase + dt * speedMultiplier).truncatingRemainder(dividingBy: totalDuration)
        }
        var acc = 0.0
        for f in frames {
            acc += f.duration
            if accumulatedPhase <= acc {
                return f.image
            }
        }
        return frames.last?.image
    }

    private static func frameDuration(src: CGImageSource, index: Int) -> Double {
        guard let props = CGImageSourceCopyPropertiesAtIndex(src, index, nil) as? [CFString: Any],
              let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] else {
            return 0.06
        }
        let val = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif[kCGImagePropertyGIFDelayTime] as? Double)
            ?? 0.06
        return val > 0.01 ? val : 0.06
    }

    private static func keyOutOuterBackground(_ image: CGImage) -> CGImage? {
        let w = image.width
        let h = image.height
        guard w > 4, h > 4 else { return nil }

        let bytesPerPixel = 4
        let bytesPerRow = w * bytesPerPixel
        var pixels = [UInt8](repeating: 0, count: h * bytesPerRow)
        guard let ctx = CGContext(
            data: &pixels,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))

        var visited = [Bool](repeating: false, count: w * h)
        var queue = [Int]()
        queue.reserveCapacity(w * 4)

        func tryEnqueue(_ x: Int, _ y: Int) {
            let idx = y * w + x
            if visited[idx] { return }
            let off = idx * 4
            let r = Int(pixels[off])
            let g = Int(pixels[off + 1])
            let b = Int(pixels[off + 2])
            // Stop flood-fill on alien's green body so interior eyes/highlights stay intact,
            // while removing any flashing disco background colors (dark, blue, purple, red, etc.)
            let isAlienGreen = (g > r + 14) && (g > b + 14) && (g > 55)
            if !isAlienGreen {
                visited[idx] = true
                queue.append(idx)
            }
        }

        for x in 0..<w {
            tryEnqueue(x, 0)
            tryEnqueue(x, h - 1)
        }
        for y in 0..<h {
            tryEnqueue(0, y)
            tryEnqueue(w - 1, y)
        }

        var head = 0
        while head < queue.count {
            let idx = queue[head]
            head += 1
            let off = idx * 4
            pixels[off] = 0
            pixels[off + 1] = 0
            pixels[off + 2] = 0
            pixels[off + 3] = 0

            let x = idx % w
            let y = idx / w
            if x > 0 { tryEnqueue(x - 1, y) }
            if x + 1 < w { tryEnqueue(x + 1, y) }
            if y > 0 { tryEnqueue(x, y - 1) }
            if y + 1 < h { tryEnqueue(x, y + 1) }
        }

        // Refine 1px edge halo where opaque pixels border keyed-out background
        for y in 0..<h {
            for x in 0..<w {
                let idx = y * w + x
                if visited[idx] { continue }
                let touchesTransparent =
                    (x > 0 && visited[idx - 1]) ||
                    (x + 1 < w && visited[idx + 1]) ||
                    (y > 0 && visited[idx - w]) ||
                    (y + 1 < h && visited[idx + w])
                if touchesTransparent {
                    let off = idx * 4
                    let r = Int(pixels[off])
                    let g = Int(pixels[off + 1])
                    let b = Int(pixels[off + 2])
                    if g <= r + 26 || g <= b + 26 {
                        pixels[off] = UInt8(r / 2)
                        pixels[off + 1] = UInt8(g / 2)
                        pixels[off + 2] = UInt8(b / 2)
                        pixels[off + 3] = UInt8(Int(pixels[off + 3]) / 2)
                    }
                }
            }
        }

        return ctx.makeImage()
    }
}

private final class PetWalkState {
    var walkX: CGFloat = 0.5
    var walkDir: CGFloat = 1.0
    var lastWalkTime: TimeInterval = 0

    func step(now: TimeInterval, isPurring: Bool, isTyping: Bool, isDancing: Bool, petNormalizedX: CGFloat) -> (normX: CGFloat, facingRight: Bool) {
        let dt = lastWalkTime == 0 ? 0 : min(0.1, max(0.0, now - lastWalkTime))
        lastWalkTime = now

        if isPurring {
            let norm = min(0.9, max(0.1, petNormalizedX))
            walkX = norm
            let facingRight = norm >= 0.5
            walkDir = facingRight ? 1.0 : -1.0
            return (norm, facingRight)
        } else if isTyping || isDancing {
            return (walkX, walkDir > 0)
        } else {
            walkX += walkDir * CGFloat(dt) * 0.06
            if walkX >= 0.90 {
                walkX = 0.90
                walkDir = -1.0
            } else if walkX <= 0.10 {
                walkX = 0.10
                walkDir = 1.0
            }
            return (walkX, walkDir > 0)
        }
    }
}

private final class SnackGameState: ObservableObject {
    struct FallingSnack {
        var xRatio: CGFloat
        var y: CGFloat
        var speed: CGFloat
        var emoji: String
    }

    var snacks: [FallingSnack] = []
    @Published var score: Int = 0
    var targetNormX: CGFloat = 0.5
    var currentNormX: CGFloat = 0.5
    var facingRight: Bool = true
    var lastStepTime: TimeInterval = 0
    var lastSpawnTime: TimeInterval = 0
    var catchFlashTime: TimeInterval = 0

    func reset(now: TimeInterval) {
        snacks.removeAll()
        score = 0
        lastStepTime = now
        lastSpawnTime = now
    }

    func step(now: TimeInterval, size: CGSize, onCatch: () -> Void) {
        let dt = lastStepTime == 0 ? 0.016 : min(0.08, max(0.001, now - lastStepTime))
        lastStepTime = now

        // Smoothly run toward finger X
        let dx = targetNormX - currentNormX
        if abs(dx) > 0.005 {
            facingRight = dx > 0
            let maxStep = CGFloat(dt) * 1.45
            if abs(dx) <= maxStep {
                currentNormX = targetNormX
            } else {
                currentNormX += (dx > 0 ? 1 : -1) * maxStep
            }
        }
        currentNormX = min(0.92, max(0.08, currentNormX))

        // Spawn falling snacks
        if now - lastSpawnTime >= 1.05 && snacks.count < 6 {
            lastSpawnTime = now
            let emojis = ["🐟", "🍪", "🍓", "🧀"]
            snacks.append(FallingSnack(
                xRatio: CGFloat.random(in: 0.08...0.92),
                y: 2.0,
                speed: CGFloat.random(in: 13.5...21.0),
                emoji: emojis.randomElement() ?? "🐟"
            ))
        }

        let petX = max(18, min(size.width - 18, currentNormX * size.width))
        var caught = 0
        var remaining: [FallingSnack] = []
        for var s in snacks {
            s.y += s.speed * CGFloat(dt)
            let sx = s.xRatio * size.width
            if s.y >= size.height - 13.5 && abs(sx - petX) < 16.0 {
                caught += 1
                catchFlashTime = now
                continue
            }
            if s.y <= size.height + 4 {
                remaining.append(s)
            }
        }
        snacks = remaining
        if caught > 0 {
            score += caught
            onCatch()
        }
    }
}

struct CyberPetModuleView: View {
    @ObservedObject var pet: CyberPetService
    @ObservedObject var spectrum: AudioSpectrumService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @AppStorage("pulsebar.pet.skin") private var skinRaw: Int = CyberPetSkin.cat.rawValue
    @AppStorage("pulsebar.pet.autoSkin") private var autoSkinEnabled: Bool = false
    @State private var snackGameActive: Bool = false
    @StateObject private var snackGame = SnackGameState()
    @State private var walkState = PetWalkState()
    @State private var lastTapTime: TimeInterval = 0
    @State private var lastTapX: CGFloat = 0

    private var savedSkin: CyberPetSkin {
        CyberPetSkin(rawValue: skinRaw) ?? .cat
    }

    private var isDaytime: Bool {
        let hour = Calendar.current.component(.hour, from: Date())
        return hour >= 7 && hour < 21
    }

    private var skin: CyberPetSkin {
        guard autoSkinEnabled else { return savedSkin }
        if isDaytime {
            return (savedSkin == .cat || savedSkin == .duck) ? savedSkin : .cat
        } else {
            return (savedSkin == .ghost || savedSkin == .alien) ? savedSkin : .ghost
        }
    }

    var body: some View {
        let badgeAccent = themeManager.accent(for: skinBadgeColor)
        HStack(spacing: 6) {
            Button(action: cycleSkin) {
                VStack(spacing: 1) {
                    HStack(spacing: 4) {
                        Text(skin.title)
                            .font(fontManager.font(size: 9, bold: true))
                            .foregroundColor(.black)
                        Text("\(pet.totalTaps)")
                            .font(fontManager.font(size: 8.5, bold: true))
                            .foregroundColor(.black.opacity(0.75))
                    }
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.black.opacity(0.25))
                        Capsule()
                            .fill(moodBarColor)
                            .frame(width: max(2, 40 * CGFloat(pet.mood / 100.0)))
                    }
                    .frame(width: 40, height: 2.5)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .frame(height: 22)
                .background(badgeAccent)
                .cornerRadius(5)
            }
            .buttonStyle(.plain)

            Button(action: {
                PulseFeedbackService.shared.playTap()
                autoSkinEnabled.toggle()
            }) {
                Text(autoSkinEnabled ? (isDaytime ? "☀︎" : "☾") : "AUTO")
                    .font(fontManager.font(size: 8, bold: true))
                    .foregroundColor(autoSkinEnabled ? .black : .white.opacity(0.75))
                    .padding(.horizontal, 5)
                    .frame(height: 22)
                    .background(autoSkinEnabled ? badgeAccent.opacity(0.9) : Color.white.opacity(0.12))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            Button(action: {
                PulseFeedbackService.shared.playTap()
                snackGameActive.toggle()
                if snackGameActive {
                    snackGame.reset(now: Date.timeIntervalSinceReferenceDate)
                }
            }) {
                Text(snackGameActive ? "🐟\(snackGame.score)" : "🐟")
                    .font(fontManager.font(size: 8.5, bold: true))
                    .foregroundColor(snackGameActive ? .black : .white.opacity(0.8))
                    .padding(.horizontal, 5)
                    .frame(height: 22)
                    .background(snackGameActive ? themeManager.accent(for: .yellow) : Color.white.opacity(0.12))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            GeometryReader { geo in
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    let isTyping = (t - pet.lastKeyTapTime) < 0.28
                    let bass = spectrum.bands.prefix(6).reduce(0, +) / 6.0
                    let isDancing = spectrum.peakLevel > 0.025 && !isTyping && !snackGameActive
                    let isPurring = !snackGameActive && (pet.isPurring || (t - pet.lastPetTime) < 0.35)
                    let walk: (normX: CGFloat, facingRight: Bool) = snackGameActive
                        ? (snackGame.currentNormX, snackGame.facingRight)
                        : walkState.step(
                            now: t,
                            isPurring: isPurring,
                            isTyping: isTyping,
                            isDancing: isDancing,
                            petNormalizedX: pet.petNormalizedX
                        )
                    Canvas { context, size in
                        if snackGameActive {
                            snackGame.step(now: t, size: size) {
                                PulseFeedbackService.shared.playTap()
                                pet.boostMood(1.5)
                            }
                        }
                        drawScene(
                            context: &context,
                            size: size,
                            time: t,
                            normX: walk.normX,
                            facingRight: walk.facingRight,
                            isTyping: isTyping,
                            isDancing: isDancing,
                            isPurring: isPurring,
                            bass: bass,
                            accent: badgeAccent
                        )
                        if snackGameActive {
                            for snack in snackGame.snacks {
                                let sx = snack.xRatio * size.width
                                let txt = Text(snack.emoji).font(.system(size: 9))
                                context.draw(txt, at: CGPoint(x: sx, y: snack.y))
                            }
                            if t - snackGame.catchFlashTime < 0.45 {
                                let petX = max(18, min(size.width - 18, walk.normX * size.width))
                                let plus = Text("+1")
                                    .font(fontManager.font(size: 8.5, bold: true))
                                    .foregroundColor(.yellow)
                                context.draw(plus, at: CGPoint(x: petX, y: 6))
                            }
                        }
                    }
                }
                .background(Color.black)
                .contentShape(Rectangle())
                .overlay(
                    TouchBarTouchOverlay(
                        onTouchDown: { x in
                            let w = max(1, geo.size.width)
                            let norm = min(0.92, max(0.08, x / w))
                            if snackGameActive {
                                snackGame.targetNormX = norm
                                return
                            }
                            let now = Date.timeIntervalSinceReferenceDate
                            if now - lastTapTime < 0.35 && abs(x - lastTapX) < 36 {
                                lastTapTime = 0
                                let snack = (skin == .cat || skin == .duck) ? "🐟" : "🍪"
                                pet.feed(atNormalizedX: norm, snack: snack)
                            } else {
                                lastTapTime = now
                                lastTapX = x
                                pet.handlePetting(normalizedX: norm)
                            }
                        },
                        onTouchMove: { x in
                            let w = max(1, geo.size.width)
                            let norm = min(0.92, max(0.08, x / w))
                            if snackGameActive {
                                snackGame.targetNormX = norm
                                return
                            }
                            pet.handlePetting(normalizedX: norm)
                        },
                        onCancelTouch: {
                            lastTapTime = 0
                        }
                    )
                )
            }
            .frame(maxWidth: .infinity, maxHeight: 28)
        }
    }

    private var moodBarColor: Color {
        if pet.mood >= 60 { return .black.opacity(0.75) }
        if pet.mood >= 25 { return .orange }
        return .red
    }

    private var skinBadgeColor: Color {
        switch skin {
        case .cat: return .mint
        case .frog: return .green
        case .duck: return .yellow
        case .ghost: return .cyan
        case .alien: return .purple
        }
    }

    private func cycleSkin() {
        PulseFeedbackService.shared.playTap()
        if autoSkinEnabled {
            if isDaytime {
                skinRaw = (skin == .cat ? CyberPetSkin.duck : CyberPetSkin.cat).rawValue
            } else {
                skinRaw = (skin == .ghost ? CyberPetSkin.alien : CyberPetSkin.ghost).rawValue
            }
            return
        }
        let all = CyberPetSkin.allCases
        let idx = all.firstIndex(of: skin) ?? 0
        skinRaw = all[(idx + 1) % all.count].rawValue
    }

    private func drawScene(
        context: inout GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        normX: CGFloat,
        facingRight: Bool,
        isTyping: Bool,
        isDancing: Bool,
        isPurring: Bool,
        bass: Float,
        accent: Color
    ) {
        let floorAlpha = 0.22 + Double(min(1.0, bass)) * 0.55
        let floorColor = accent
        let floorRect = CGRect(x: 0, y: size.height - 2, width: size.width, height: 1.5)
        context.fill(Path(floorRect), with: .color(floorColor.opacity(floorAlpha)))

        let catX = max(18, min(size.width - 18, normX * size.width))
        let bounceY: CGFloat
        if skin == .alien {
            bounceY = isPurring ? CGFloat(sin(time * 18.0) * 0.6) : (isDancing ? -CGFloat(min(1.0, bass)) * 1.2 : 0)
        } else if isDancing {
            bounceY = -CGFloat(min(1.0, bass * 1.1)) * 2.2 - CGFloat(abs(sin(time * 7.5)) * 0.8)
        } else if isPurring {
            bounceY = CGFloat(sin(time * 18.0) * 0.5)
        } else if skin == .ghost {
            bounceY = -2.2 + CGFloat(sin(time * 4.5) * 1.3)
        } else if !isTyping {
            bounceY = -CGFloat(abs(sin(time * 5.0)) * 0.9)
        } else {
            bounceY = 0
        }

        let baseY = size.height - 3 + bounceY
        let lookOffset: CGFloat = (isTyping || isPurring) ? 0 : (facingRight ? 1.4 : -1.4)
        let isBlinking = Int(time * 2.2) % 9 == 0 && !isPurring

        switch skin {
        case .cat:
            drawCat(context: &context, x: catX, baseY: baseY, look: lookOffset, facingRight: facingRight, time: time, isTyping: isTyping, isPurring: isPurring, isDancing: isDancing, isBlinking: isBlinking, floorColor: floorColor)
        case .frog:
            drawFrog(context: &context, x: catX, baseY: baseY, look: lookOffset, time: time, isTyping: isTyping, isPurring: isPurring, isBlinking: isBlinking, floorColor: floorColor)
        case .duck:
            drawDuck(context: &context, x: catX, baseY: baseY, look: lookOffset, facingRight: facingRight, time: time, isTyping: isTyping, isPurring: isPurring, isBlinking: isBlinking)
        case .ghost:
            drawGhost(context: &context, x: catX, baseY: baseY, look: lookOffset, time: time, isTyping: isTyping, isPurring: isPurring, isBlinking: isBlinking)
        case .alien:
            drawAlien(context: &context, x: catX, baseY: baseY, facingRight: facingRight, time: time, isTyping: isTyping, isPurring: isPurring, isDancing: isDancing)
        }

        // Typing sparks for all skins
        if isTyping {
            let leftSlam = pet.activeLeftPaw
            let hitX = leftSlam ? (catX - 8.2) : (catX + 8.2)
            let spark = CGRect(x: hitX - 3.5, y: size.height - 3.5, width: 7, height: 2.5)
            context.fill(Path(ellipseIn: spark), with: .color(floorColor.opacity(0.9)))
        }

        // Floating snack on double-tap feed
        let feedAge = time - pet.lastFeedTime
        if pet.lastFeedTime > 0 && feedAge >= 0 && feedAge < 1.15 {
            let progress = feedAge / 1.15
            let fx = catX + CGFloat(sin(feedAge * 8.0) * 3.0)
            let fy = baseY - 8 - CGFloat(progress) * 14
            let snackText = Text(pet.feedSnackEmoji)
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(1.0 - progress))
            context.draw(snackText, at: CGPoint(x: fx, y: fy))
        }

        // Floating hearts / notes
        if isPurring {
            for h in 0..<3 {
                let phase = (time * 1.4 + Double(h) * 0.33).truncatingRemainder(dividingBy: 1.0)
                let hx = catX + CGFloat(h == 0 ? -18 : (h == 1 ? 18 : -24)) + CGFloat(sin(time * 5 + Double(h)) * 2.5)
                let hy = baseY - 6 - CGFloat(phase) * 12
                let heart = Text("♥").font(fontManager.font(size: 8, bold: true)).foregroundColor(.pink.opacity(1.0 - phase))
                context.draw(heart, at: CGPoint(x: hx, y: hy))
            }
        } else if isDancing {
            for n in 0..<2 {
                let phase = (time * 1.1 + Double(n) * 0.5).truncatingRemainder(dividingBy: 1.0)
                let nx = catX + CGFloat(n == 0 ? -17 : 17)
                let ny = baseY - 6 - CGFloat(phase) * 11
                let note = Text(n == 0 ? "♪" : "♫").font(fontManager.font(size: 8, bold: true)).foregroundColor(floorColor.opacity(1.0 - phase))
                context.draw(note, at: CGPoint(x: nx, y: ny))
            }
        }
    }

    private func drawEyes(context: inout GraphicsContext, cx: CGFloat, cy: CGFloat, sep: CGFloat, color: Color, isPurring: Bool, isBlinking: Bool) {
        if isPurring {
            for sx in [-sep, sep] {
                var arc = Path()
                arc.move(to: CGPoint(x: cx + sx - 1.8, y: cy + 0.6))
                arc.addQuadCurve(to: CGPoint(x: cx + sx + 1.8, y: cy + 0.6), control: CGPoint(x: cx + sx, y: cy - 2.0))
                context.stroke(arc, with: .color(color), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        } else if isBlinking {
            for sx in [-sep, sep] {
                context.fill(Path(CGRect(x: cx + sx - 1.5, y: cy, width: 3.0, height: 1.1)), with: .color(color))
            }
        } else {
            for sx in [-sep, sep] {
                context.fill(Path(ellipseIn: CGRect(x: cx + sx - 1.3, y: cy - 1.3, width: 2.6, height: 2.6)), with: .color(color))
            }
        }
    }

    private func drawPaws(context: inout GraphicsContext, x: CGFloat, baseY: CGFloat, color: Color, isTyping: Bool) {
        let leftSlam = isTyping && pet.activeLeftPaw
        let rightSlam = isTyping && !pet.activeLeftPaw
        let lPaw = CGRect(x: x - 10.5, y: leftSlam ? (baseY - 2.8) : (baseY - 6.5), width: 4.5, height: 3.5)
        let rPaw = CGRect(x: x + 6.0, y: rightSlam ? (baseY - 2.8) : (baseY - 6.5), width: 4.5, height: 3.5)
        context.fill(Path(roundedRect: lPaw, cornerRadius: 1.75), with: .color(color))
        context.fill(Path(roundedRect: rPaw, cornerRadius: 1.75), with: .color(color))
    }

    private func drawCat(context: inout GraphicsContext, x: CGFloat, baseY: CGFloat, look: CGFloat, facingRight: Bool, time: TimeInterval, isTyping: Bool, isPurring: Bool, isDancing: Bool, isBlinking: Bool, floorColor: Color) {
        let tailDir: CGFloat = facingRight ? -1 : 1
        let tailWag = CGFloat(sin(time * (isPurring ? 14.0 : (isDancing ? 10.0 : 4.2))) * 3.5)
        var tail = Path()
        tail.move(to: CGPoint(x: x + tailDir * 9, y: baseY - 4))
        tail.addQuadCurve(to: CGPoint(x: x + tailDir * 16, y: baseY - 10 + tailWag), control: CGPoint(x: x + tailDir * 14, y: baseY - 2))
        context.stroke(tail, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))

        let bodyRect = CGRect(x: x - 10, y: baseY - 12.5, width: 20, height: 12.5)
        context.fill(Path(roundedRect: bodyRect, cornerRadius: 6), with: .color(.white))

        let earTopY = baseY - 17.5
        let earBaseY = baseY - 11
        for sx in [-1.0, 1.0] as [CGFloat] {
            var ear = Path()
            ear.move(to: CGPoint(x: x + sx * 8, y: earBaseY))
            ear.addLine(to: CGPoint(x: x + sx * 5.8, y: earTopY))
            ear.addLine(to: CGPoint(x: x + sx * 2.2, y: earBaseY - 0.8))
            ear.closeSubpath()
            context.fill(ear, with: .color(.white))

            var inner = Path()
            inner.move(to: CGPoint(x: x + sx * 6.8, y: earBaseY - 0.4))
            inner.addLine(to: CGPoint(x: x + sx * 5.7, y: earTopY + 1.8))
            inner.addLine(to: CGPoint(x: x + sx * 3.6, y: earBaseY - 0.4))
            inner.closeSubpath()
            context.fill(inner, with: .color(.pink.opacity(0.85)))
        }

        drawEyes(context: &context, cx: x + look, cy: baseY - 8.5, sep: 4.0, color: .black, isPurring: isPurring, isBlinking: isBlinking)
        context.fill(Path(ellipseIn: CGRect(x: x + look - 1.1, y: baseY - 7.0, width: 2.2, height: 1.4)), with: .color(.pink))
        drawPaws(context: &context, x: x, baseY: baseY, color: .white, isTyping: isTyping)
    }

    private func drawFrog(context: inout GraphicsContext, x: CGFloat, baseY: CGFloat, look: CGFloat, time: TimeInterval, isTyping: Bool, isPurring: Bool, isBlinking: Bool, floorColor: Color) {
        let frogGreen = Color(red: 0.25, green: 0.86, blue: 0.36)
        let bellyGreen = Color(red: 0.68, green: 0.96, blue: 0.56)

        // Wide frog head/body
        let bodyRect = CGRect(x: x - 11.5, y: baseY - 11.5, width: 23, height: 11.5)
        context.fill(Path(roundedRect: bodyRect, cornerRadius: 5.5), with: .color(frogGreen))
        let bellyRect = CGRect(x: x - 7.5, y: baseY - 5.5, width: 15, height: 5.0)
        context.fill(Path(roundedRect: bellyRect, cornerRadius: 2.5), with: .color(bellyGreen))

        // Big bulging eyes on top
        for sx in [-5.5, 5.5] as [CGFloat] {
            let bump = CGRect(x: x + sx - 3.6, y: baseY - 16.5, width: 7.2, height: 7.2)
            context.fill(Path(ellipseIn: bump), with: .color(frogGreen))
            let sclera = CGRect(x: x + sx - 2.4, y: baseY - 15.3, width: 4.8, height: 4.8)
            context.fill(Path(ellipseIn: sclera), with: .color(.white))
        }
        drawEyes(context: &context, cx: x + look, cy: baseY - 12.9, sep: 5.5, color: .black, isPurring: isPurring, isBlinking: isBlinking)

        // Wide smug smile
        var smile = Path()
        smile.move(to: CGPoint(x: x + look - 5.5, y: baseY - 7.5))
        smile.addQuadCurve(to: CGPoint(x: x + look + 5.5, y: baseY - 7.5), control: CGPoint(x: x + look, y: baseY - 5.5))
        context.stroke(smile, with: .color(.black.opacity(0.8)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))

        drawPaws(context: &context, x: x, baseY: baseY, color: frogGreen, isTyping: isTyping)
    }

    private func drawDuck(context: inout GraphicsContext, x: CGFloat, baseY: CGFloat, look: CGFloat, facingRight: Bool, time: TimeInterval, isTyping: Bool, isPurring: Bool, isBlinking: Bool) {
        let duckYellow = Color(red: 1.0, green: 0.85, blue: 0.16)
        let bodyRect = CGRect(x: x - 9.5, y: baseY - 13.5, width: 19, height: 13.5)
        context.fill(Path(roundedRect: bodyRect, cornerRadius: 6.5), with: .color(duckYellow))

        // Little tuft on top
        var tuft = Path()
        tuft.move(to: CGPoint(x: x - 1, y: baseY - 13.5))
        tuft.addQuadCurve(to: CGPoint(x: x + 3, y: baseY - 17.5), control: CGPoint(x: x - 2, y: baseY - 17))
        context.stroke(tuft, with: .color(duckYellow), style: StrokeStyle(lineWidth: 2.0, lineCap: .round))

        drawEyes(context: &context, cx: x + look, cy: baseY - 9.5, sep: 3.8, color: .black, isPurring: isPurring, isBlinking: isBlinking)

        // Orange beak
        let beak = CGRect(x: x + look - 3.2, y: baseY - 7.8, width: 6.4, height: 3.2)
        context.fill(Path(roundedRect: beak, cornerRadius: 1.5), with: .color(.orange))

        // Flapping wings instead of paws
        let leftFlap = isTyping && pet.activeLeftPaw
        let rightFlap = isTyping && !pet.activeLeftPaw
        let lWing = CGRect(x: x - 12.0, y: leftFlap ? (baseY - 4.0) : (baseY - 8.0), width: 4.0, height: 5.0)
        let rWing = CGRect(x: x + 8.0, y: rightFlap ? (baseY - 4.0) : (baseY - 8.0), width: 4.0, height: 5.0)
        context.fill(Path(roundedRect: lWing, cornerRadius: 2), with: .color(.orange.opacity(0.9)))
        context.fill(Path(roundedRect: rWing, cornerRadius: 2), with: .color(.orange.opacity(0.9)))
    }

    private func drawGhost(context: inout GraphicsContext, x: CGFloat, baseY: CGFloat, look: CGFloat, time: TimeInterval, isTyping: Bool, isPurring: Bool, isBlinking: Bool) {
        let glow: Color = isPurring ? .mint : (isTyping ? .pink : .cyan)
        let bY = max(17.5, baseY)
        var ghost = Path()
        ghost.move(to: CGPoint(x: x - 7.5, y: bY - 2.5))
        ghost.addLine(to: CGPoint(x: x - 7.5, y: bY - 9.0))
        ghost.addArc(center: CGPoint(x: x, y: bY - 9.0), radius: 7.5, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        ghost.addLine(to: CGPoint(x: x + 7.5, y: bY - 2.5))
        // Wavy bottom
        let waveShift = CGFloat(sin(time * (isTyping ? 16.0 : 8.0)) * (isTyping ? 1.4 : 1.0))
        ghost.addLine(to: CGPoint(x: x + 3.8, y: bY - 4.5 + waveShift))
        ghost.addLine(to: CGPoint(x: x, y: bY - 2.0 - waveShift))
        ghost.addLine(to: CGPoint(x: x - 3.8, y: bY - 4.5 + waveShift))
        ghost.closeSubpath()

        context.fill(ghost, with: .color(glow.opacity(isPurring ? 0.42 : 0.28)))
        context.stroke(ghost, with: .color(glow), lineWidth: isTyping ? 1.8 : 1.5)

        if isTyping {
            let leftSlam = pet.activeLeftPaw
            let lHand = CGRect(x: x - 11.0, y: leftSlam ? (bY - 3.0) : (bY - 7.0), width: 3.5, height: 3.5)
            let rHand = CGRect(x: x + 7.5, y: !leftSlam ? (bY - 3.0) : (bY - 7.0), width: 3.5, height: 3.5)
            context.fill(Path(ellipseIn: lHand), with: .color(glow.opacity(0.85)))
            context.fill(Path(ellipseIn: rHand), with: .color(glow.opacity(0.85)))
        }

        drawEyes(context: &context, cx: x + look, cy: bY - 9.5, sep: 3.4, color: .white, isPurring: isPurring, isBlinking: isBlinking)
    }

    private func drawAlien(context: inout GraphicsContext, x: CGFloat, baseY: CGFloat, facingRight: Bool, time: TimeInterval, isTyping: Bool, isPurring: Bool, isDancing: Bool) {
        let speed = isTyping ? 1.85 : (isDancing ? 1.45 : (isPurring ? 1.25 : 1.0))
        guard let cgFrame = AlienDanceSprite.shared.frame(at: time, speedMultiplier: speed) else {
            return
        }
        let imgH: CGFloat = 21
        let imgW: CGFloat = 18.5
        let topY = max(1.5, baseY - imgH)
        let rect = CGRect(x: x - imgW / 2, y: topY, width: imgW, height: imgH)

        let swiftUIImage = Image(decorative: cgFrame, scale: 1.0)
        if !facingRight {
            var flipped = context
            flipped.translateBy(x: x, y: 0)
            flipped.scaleBy(x: -1, y: 1)
            flipped.translateBy(x: -x, y: 0)
            flipped.draw(swiftUIImage, in: rect)
        } else {
            context.draw(swiftUIImage, in: rect)
        }
    }
}
