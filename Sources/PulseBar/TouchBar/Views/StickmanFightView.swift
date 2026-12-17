import SwiftUI

enum StickmanMode: Int, CaseIterable {
    case duel = 0
    case brawl = 1
    case ball = 2
    case boss = 3

    var title: String {
        switch self {
        case .duel: return "DUEL"
        case .brawl: return "BRWL"
        case .ball: return "BALL"
        case .boss: return "BOSS"
        }
    }
}

enum StickMove: Int, CaseIterable {
    case jab = 0
    case uppercut = 1
    case highKick = 2
    case roundhouse = 3
    case jumpSlam = 4
    case block = 5
    case lowKick = 6
}

struct StickFighter {
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var facingRight: Bool
    var color: Color
    var team: Int
    var phase: Double
    var attackTimer: CGFloat
    var hitFlash: CGFloat
    var move: StickMove = .jab
    var hp: CGFloat = 100
    var maxHp: CGFloat = 100
    var isBoss: Bool = false
    var respawnTimer: CGFloat = 0
    var buffTimer: CGFloat = 0
    var spawnRatio: CGFloat = 0.5
}

struct Shockwave {
    var x: CGFloat
    var radius: CGFloat
    var life: CGFloat
}

struct HitSpark {
    var x: CGFloat
    var y: CGFloat
    var life: CGFloat
    var color: Color
}

final class StickmanEngine: ObservableObject {
    @Published var mode: StickmanMode

    var fighters: [StickFighter] = []
    var waves: [Shockwave] = []
    var sparks: [HitSpark] = []
    var ballX: CGFloat = 250
    var ballY: CGFloat = 14
    var ballVX: CGFloat = 140
    var ballVY: CGFloat = -70

    var leftKOs: Int = 0
    var rightKOs: Int = 0
    var leftScore: Int = 0
    var rightScore: Int = 0
    var bossKills: Int = 0

    private var lastTick: TimeInterval = 0
    private var hasInitializedWidth: Bool = false
    private var lastDragX: CGFloat?
    private var lastDragTime: TimeInterval = 0
    var fieldWidth: CGFloat = 0

    init(initialMode: StickmanMode = .duel) {
        self.mode = initialMode
        setupFighters(width: 500)
    }

    func setMode(_ newMode: StickmanMode) {
        guard mode != newMode else { return }
        mode = newMode
        setupFighters(width: max(120, fieldWidth))
    }

    func setupFighters(width: CGFloat? = nil) {
        let w = max(120, width ?? (fieldWidth > 0 ? fieldWidth : 500))
        waves = []
        sparks = []
        leftKOs = 0
        rightKOs = 0
        leftScore = 0
        rightScore = 0
        bossKills = 0

        switch mode {
        case .duel:
            fighters = [
                StickFighter(x: w * 0.24, y: 0, vx: 65, vy: 0, facingRight: true, color: .cyan, team: 0, phase: 0, attackTimer: 0, hitFlash: 0, hp: 100, maxHp: 100, spawnRatio: 0.24),
                StickFighter(x: w * 0.76, y: 0, vx: -65, vy: 0, facingRight: false, color: .pink, team: 1, phase: 1.7, attackTimer: 0, hitFlash: 0, hp: 100, maxHp: 100, spawnRatio: 0.76)
            ]
        case .brawl:
            fighters = [
                StickFighter(x: w * 0.14, y: 0, vx: 70, vy: 0, facingRight: true, color: .cyan, team: 0, phase: 0.2, attackTimer: 0, hitFlash: 0, hp: 90, maxHp: 90, spawnRatio: 0.14),
                StickFighter(x: w * 0.26, y: 0, vx: 80, vy: 0, facingRight: true, color: .mint, team: 0, phase: 1.1, attackTimer: 0, hitFlash: 0, hp: 90, maxHp: 90, spawnRatio: 0.26),
                StickFighter(x: w * 0.38, y: 0, vx: 60, vy: 0, facingRight: true, color: .yellow, team: 0, phase: 2.3, attackTimer: 0, hitFlash: 0, hp: 90, maxHp: 90, spawnRatio: 0.38),
                StickFighter(x: w * 0.62, y: 0, vx: -65, vy: 0, facingRight: false, color: .pink, team: 1, phase: 0.7, attackTimer: 0, hitFlash: 0, hp: 90, maxHp: 90, spawnRatio: 0.62),
                StickFighter(x: w * 0.74, y: 0, vx: -75, vy: 0, facingRight: false, color: .orange, team: 1, phase: 1.9, attackTimer: 0, hitFlash: 0, hp: 90, maxHp: 90, spawnRatio: 0.74),
                StickFighter(x: w * 0.86, y: 0, vx: -70, vy: 0, facingRight: false, color: .purple, team: 1, phase: 2.8, attackTimer: 0, hitFlash: 0, hp: 90, maxHp: 90, spawnRatio: 0.86)
            ]
        case .ball:
            resetBallPlayers(width: w)
            ballX = w / 2
            ballY = 12
            ballVX = 135
            ballVY = -60
        case .boss:
            fighters = [
                StickFighter(x: w * 0.14, y: 0, vx: 70, vy: 0, facingRight: true, color: .cyan, team: 0, phase: 0.2, attackTimer: 0, hitFlash: 0, hp: 100, maxHp: 100, spawnRatio: 0.14),
                StickFighter(x: w * 0.26, y: 0, vx: 75, vy: 0, facingRight: true, color: .mint, team: 0, phase: 1.2, attackTimer: 0, hitFlash: 0, hp: 100, maxHp: 100, spawnRatio: 0.26),
                StickFighter(x: w * 0.38, y: 0, vx: 65, vy: 0, facingRight: true, color: .yellow, team: 0, phase: 2.1, attackTimer: 0, hitFlash: 0, hp: 100, maxHp: 100, spawnRatio: 0.38),
                StickFighter(x: w * 0.80, y: 0, vx: -50, vy: 0, facingRight: false, color: .purple, team: 1, phase: 0.6, attackTimer: 0, hitFlash: 0, hp: 260, maxHp: 260, isBoss: true, spawnRatio: 0.80)
            ]
        }
    }

    private func resetBallPlayers(width: CGFloat) {
        fighters = [
            StickFighter(x: width * 0.24, y: 0, vx: 75, vy: 0, facingRight: true, color: .cyan, team: 0, phase: 0, attackTimer: 0, hitFlash: 0, spawnRatio: 0.24),
            StickFighter(x: width * 0.76, y: 0, vx: -75, vy: 0, facingRight: false, color: .orange, team: 1, phase: 1.5, attackTimer: 0, hitFlash: 0, spawnRatio: 0.76)
        ]
    }

    func shockwave(atX x: CGFloat) {
        lastDragX = x
        lastDragTime = Date.timeIntervalSinceReferenceDate
        waves.append(Shockwave(x: x, radius: 4, life: 1.0))
        PulseFeedbackService.shared.playSwipe()

        for i in fighters.indices where fighters[i].respawnTimer <= 0 {
            if mode == .boss && fighters[i].team == 0 {
                // Heal and buff allied stickmen
                fighters[i].hp = min(fighters[i].maxHp, fighters[i].hp + 20)
                fighters[i].buffTimer = 2.2
                sparks.append(HitSpark(x: fighters[i].x, y: 12, life: 0.9, color: .mint))
                continue
            }

            let dx = fighters[i].x - x
            let dist = max(8, abs(dx))
            if dist < 140 {
                let dir: CGFloat = dx >= 0 ? 1 : -1
                let power = (1.0 - dist / 140.0) * (fighters[i].isBoss ? 140.0 : 240.0)
                fighters[i].vx = dir * max(fighters[i].isBoss ? 55 : 90, power)
                fighters[i].vy = fighters[i].isBoss ? 85 : 135
                fighters[i].hitFlash = 0.25
                if mode == .boss && fighters[i].isBoss {
                    applyDamage(to: i, amount: 18, attackerTeam: 0, fieldWidth: max(120, fieldWidth))
                }
            }
        }
    }

    func handleDrag(atX x: CGFloat) {
        let now = Date.timeIntervalSinceReferenceDate
        let dt = now - lastDragTime
        let prevX = lastDragX ?? x
        lastDragX = x
        lastDragTime = now
        guard dt > 0.002 && dt < 0.25 else { return }

        let dragVX = min(320, max(-320, (x - prevX) / CGFloat(dt)))
        if abs(dragVX) < 20 { return }

        if mode == .ball {
            if abs(x - ballX) < 34 {
                ballVX = min(280, max(-280, dragVX))
                ballVY = -95
                sparks.append(HitSpark(x: ballX, y: ballY, life: 0.85, color: .white))
            }
        } else {
            for i in fighters.indices where fighters[i].respawnTimer <= 0 {
                if abs(fighters[i].x - x) < 36 {
                    let scale: CGFloat = fighters[i].isBoss ? 0.35 : 0.75
                    fighters[i].vx = min(220, max(-220, dragVX * scale))
                }
            }
        }
    }

    private func applyDamage(to idx: Int, amount: CGFloat, attackerTeam: Int, fieldWidth: CGFloat) {
        guard fighters.indices.contains(idx), fighters[idx].respawnTimer <= 0 else { return }
        fighters[idx].hp = max(0, fighters[idx].hp - amount)
        fighters[idx].hitFlash = 0.22

        if fighters[idx].hp <= 0 {
            sparks.append(HitSpark(x: fighters[idx].x, y: 14, life: 1.2, color: fighters[idx].color))
            if mode == .boss {
                if fighters[idx].isBoss {
                    bossKills += 1
                    fighters[idx].respawnTimer = 1.6
                } else {
                    rightKOs += 1
                    fighters[idx].respawnTimer = 1.5
                }
            } else {
                if attackerTeam == 0 { leftKOs += 1 }
                else { rightKOs += 1 }
                fighters[idx].respawnTimer = 1.2
            }
            fighters[idx].x = max(16, min(fieldWidth - 16, fighters[idx].spawnRatio * fieldWidth))
        }
    }

    func step(time: TimeInterval, size: CGSize, isOverheated: Bool = false) {
        if !hasInitializedWidth && size.width > 10 {
            hasInitializedWidth = true
            fieldWidth = size.width
            setupFighters(width: size.width)
        } else {
            fieldWidth = size.width
        }

        if lastTick == 0 {
            lastTick = time
            return
        }
        let rawDt = CGFloat(min(0.05, max(0.005, time - lastTick)))
        let dt = isOverheated ? rawDt * 1.55 : rawDt
        lastTick = time

        for i in waves.indices {
            waves[i].radius += 260 * dt
            waves[i].life -= dt * 2.4
        }
        waves.removeAll { $0.life <= 0 }

        for i in sparks.indices {
            sparks[i].life -= dt * 3.5
        }
        sparks.removeAll { $0.life <= 0 }

        if mode == .ball {
            ballVY += 290 * dt
            ballX += ballVX * dt
            ballY += ballVY * dt
            if ballY > size.height - 5 {
                ballY = size.height - 5
                ballVY = -abs(ballVY) * 0.82
            } else if ballY < 4 {
                ballY = 4
                ballVY = abs(ballVY) * 0.85
            }
            if ballX < 8 {
                // Goal for right team!
                rightScore += 1
                sparks.append(HitSpark(x: 10, y: ballY, life: 1.0, color: .orange))
                PulseFeedbackService.shared.playTap()
                resetBallPlayers(width: size.width)
                ballX = size.width / 2
                ballY = 8
                ballVX = 130
                ballVY = -55
            } else if ballX > size.width - 8 {
                // Goal for left team!
                leftScore += 1
                sparks.append(HitSpark(x: size.width - 10, y: ballY, life: 1.0, color: .cyan))
                PulseFeedbackService.shared.playTap()
                resetBallPlayers(width: size.width)
                ballX = size.width / 2
                ballY = 8
                ballVX = -130
                ballVY = -55
            }
        }

        for i in fighters.indices {
            if fighters[i].respawnTimer > 0 {
                fighters[i].respawnTimer -= dt
                if fighters[i].respawnTimer <= 0 {
                    fighters[i].respawnTimer = 0
                    fighters[i].hp = fighters[i].maxHp
                    fighters[i].vx = 0
                    fighters[i].vy = 0
                    fighters[i].y = 0
                    fighters[i].hitFlash = 0.25
                    fighters[i].x = max(16, min(size.width - 16, fighters[i].spawnRatio * size.width))
                }
                continue
            }

            if fighters[i].buffTimer > 0 { fighters[i].buffTimer -= dt }
            fighters[i].phase += Double(dt) * (fighters[i].buffTimer > 0 ? 13.5 : 10.0)
            fighters[i].vy -= 480 * dt
            fighters[i].y += fighters[i].vy * dt
            if fighters[i].y < 0 {
                fighters[i].y = 0
                fighters[i].vy = 0
            }

            if fighters[i].attackTimer > 0 { fighters[i].attackTimer -= dt }
            if fighters[i].hitFlash > 0 { fighters[i].hitFlash -= dt }

            if mode == .ball {
                let desiredDir: CGFloat = ballX > fighters[i].x ? 1 : -1
                if fighters[i].attackTimer <= 0 {
                    fighters[i].vx += desiredDir * 235 * dt
                    fighters[i].vx = min(135, max(-135, fighters[i].vx))
                    fighters[i].facingRight = fighters[i].vx >= 0
                }

                // Jump for high ball!
                let ballHeightFromFloor = (size.height - 2.5) - ballY
                if abs(fighters[i].x - ballX) < 30 && ballHeightFromFloor > 11 && fighters[i].y == 0 && fighters[i].attackTimer <= 0 {
                    fighters[i].vy = 135
                }

                let fighterTopY = (size.height - 2.5) - fighters[i].y
                if fighters[i].attackTimer <= 0 && abs(fighters[i].x - ballX) < 17 && abs(ballY - (fighterTopY - 8)) < 11 {
                    let kickMoves: [StickMove] = [.roundhouse, .highKick, .jumpSlam, .lowKick]
                    let kick = kickMoves.randomElement() ?? .roundhouse
                    fighters[i].move = kick
                    fighters[i].attackTimer = 0.42
                    let kickDir: CGFloat = fighters[i].team == 0 ? 1 : -1
                    fighters[i].facingRight = kickDir > 0

                    switch kick {
                    case .roundhouse:
                        ballVX = kickDir * CGFloat.random(in: 210...265)
                        ballVY = -CGFloat.random(in: 70...105)
                    case .highKick:
                        ballVX = kickDir * CGFloat.random(in: 120...165)
                        ballVY = -CGFloat.random(in: 165...205)
                    case .jumpSlam:
                        fighters[i].vy = max(fighters[i].vy, 95)
                        ballVX = kickDir * CGFloat.random(in: 180...235)
                        ballVY = -CGFloat.random(in: 120...155)
                    default:
                        ballVX = kickDir * CGFloat.random(in: 165...210)
                        ballVY = -CGFloat.random(in: 55...85)
                    }

                    fighters[i].vx = -kickDir * 55
                    sparks.append(HitSpark(x: ballX, y: ballY, life: 1.0, color: .yellow))
                }
            } else {
                let myTeam = fighters[i].team
                var nearestIdx: Int?
                var minDist: CGFloat = 9999
                for j in fighters.indices where fighters[j].team != myTeam && fighters[j].respawnTimer <= 0 {
                    let d = abs(fighters[j].x - fighters[i].x)
                    if d < minDist {
                        minDist = d
                        nearestIdx = j
                    }
                }

                if let enemyIdx = nearestIdx {
                    let dx = fighters[enemyIdx].x - fighters[i].x
                    let dir: CGFloat = dx >= 0 ? 1 : -1
                    fighters[i].facingRight = dir > 0
                    let reach: CGFloat = (fighters[i].isBoss || fighters[enemyIdx].isBoss) ? 25 : 20
                    let maxMoveSpeed: CGFloat = fighters[i].isBoss ? 80 : (fighters[i].buffTimer > 0 ? 145 : 115)

                    if abs(dx) > reach {
                        fighters[i].vx += dir * 215 * dt
                        fighters[i].vx = min(maxMoveSpeed, max(-maxMoveSpeed, fighters[i].vx))
                        if abs(dx) < 60 && fighters[i].y == 0 && Int.random(in: 0...35) == 0 {
                            fighters[i].vy = 125
                        }
                    } else if fighters[i].attackTimer <= 0 {
                        let moves: [StickMove] = [.jab, .uppercut, .highKick, .roundhouse, .jumpSlam, .lowKick]
                        let chosen = moves.randomElement() ?? .jab
                        fighters[i].move = chosen
                        fighters[i].attackTimer = fighters[i].isBoss ? 0.42 : 0.32

                        // 25% chance enemy blocks instead of flying!
                        if Int.random(in: 0...3) == 0 {
                            fighters[enemyIdx].move = .block
                            fighters[enemyIdx].attackTimer = 0.30
                            fighters[enemyIdx].vx = dir * 45
                            sparks.append(HitSpark(
                                x: (fighters[i].x + fighters[enemyIdx].x) / 2,
                                y: size.height - 11 - fighters[i].y,
                                life: 1.0,
                                color: .cyan
                            ))
                        } else {
                            let dmgMultiplier: CGFloat = fighters[i].isBoss ? 1.65 : (fighters[i].buffTimer > 0 ? 1.45 : 1.0)
                            let kbScale: CGFloat = fighters[enemyIdx].isBoss ? 0.45 : 1.0
                            var baseDmg: CGFloat = 10

                            switch chosen {
                            case .jab:
                                baseDmg = 9
                                fighters[enemyIdx].vx = dir * CGFloat.random(in: 95...135) * kbScale
                                fighters[enemyIdx].vy = 45 * kbScale
                            case .uppercut:
                                baseDmg = 14
                                fighters[enemyIdx].vx = dir * 55 * kbScale
                                fighters[enemyIdx].vy = CGFloat.random(in: 145...185) * kbScale
                            case .highKick:
                                baseDmg = 13
                                fighters[enemyIdx].vx = dir * CGFloat.random(in: 130...175) * kbScale
                                fighters[enemyIdx].vy = 95 * kbScale
                            case .roundhouse:
                                baseDmg = 16
                                fighters[enemyIdx].vx = dir * CGFloat.random(in: 165...215) * kbScale
                                fighters[enemyIdx].vy = 85 * kbScale
                            case .jumpSlam:
                                baseDmg = 18
                                fighters[i].vy = 110
                                fighters[enemyIdx].vx = dir * 185 * kbScale
                                fighters[enemyIdx].vy = 115 * kbScale
                            case .lowKick:
                                baseDmg = 11
                                fighters[enemyIdx].vx = dir * CGFloat.random(in: 120...155) * kbScale
                                fighters[enemyIdx].vy = 60 * kbScale
                            case .block:
                                baseDmg = 0
                            }
                            applyDamage(to: enemyIdx, amount: baseDmg * dmgMultiplier, attackerTeam: myTeam, fieldWidth: size.width)
                            sparks.append(HitSpark(
                                x: (fighters[i].x + fighters[enemyIdx].x) / 2,
                                y: size.height - 11 - fighters[i].y,
                                life: 1.0,
                                color: fighters[i].isBoss ? .red : .yellow
                            ))
                        }
                    }
                }
            }

            if isOverheated && abs(fighters[i].vx) > 45 && Int.random(in: 0...4) == 0 && sparks.count < 28 {
                sparks.append(HitSpark(
                    x: fighters[i].x - (fighters[i].facingRight ? 4 : -4),
                    y: size.height - 8 - fighters[i].y,
                    life: 0.65,
                    color: Int.random(in: 0...1) == 0 ? .orange : .red
                ))
            }

            fighters[i].x += fighters[i].vx * dt
            if abs(fighters[i].vx) > 115 {
                fighters[i].vx *= pow(0.15, dt)
            }

            if fighters[i].x < 14 {
                fighters[i].x = 14
                fighters[i].vx = abs(fighters[i].vx)
            } else if fighters[i].x > size.width - 14 {
                fighters[i].x = size.width - 14
                fighters[i].vx = -abs(fighters[i].vx)
            }
        }
    }
}

struct StickmanFightView: View {
    @ObservedObject private var fontManager = PulseFontManager.shared
    @ObservedObject private var themeManager = PulseThemeManager.shared
    @AppStorage("pulsebar.stickman.mode") private var modeRaw: Int = StickmanMode.duel.rawValue
    @StateObject private var engine = StickmanEngine()

    private var savedMode: StickmanMode {
        StickmanMode(rawValue: modeRaw) ?? .duel
    }

    var body: some View {
        let accent = themeManager.accent(for: savedMode == .boss ? .purple : .cyan)
        HStack(spacing: 8) {
            Button(action: cycleMode) {
                Text(savedMode.title)
                    .font(fontManager.font(size: 9, bold: true))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(accent)
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let thermal = PlaygroundThermalMonitor.shared.currentState()
                Canvas { context, size in
                    if engine.mode != savedMode {
                        engine.setMode(savedMode)
                    }
                    engine.step(time: t, size: size, isOverheated: thermal.isOverheated)
                    drawArena(context: &context, size: size, accent: accent, isOverheated: thermal.isOverheated)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 28)
            .background(Color.black)
            .contentShape(Rectangle())
            .overlay(
                TouchBarTouchOverlay(
                    onTouchDown: { x in engine.shockwave(atX: x) },
                    onTouchMove: { x in engine.handleDrag(atX: x) }
                )
            )
        }
        .onAppear {
            engine.setMode(savedMode)
        }
    }

    private func cycleMode() {
        PulseFeedbackService.shared.playTap()
        let all = StickmanMode.allCases
        let idx = all.firstIndex(of: savedMode) ?? 0
        let next = all[(idx + 1) % all.count]
        modeRaw = next.rawValue
        engine.setMode(next)
    }

    private func drawArena(context: inout GraphicsContext, size: CGSize, accent: Color, isOverheated: Bool = false) {
        let floorY = size.height - 2.5
        context.fill(Path(CGRect(x: 0, y: floorY, width: size.width, height: 1.5)), with: .color((isOverheated ? Color.orange : accent).opacity(0.35)))

        for w in engine.waves {
            let r = CGRect(x: w.x - w.radius, y: floorY - w.radius * 0.5, width: w.radius * 2, height: w.radius)
            context.stroke(Path(ellipseIn: r), with: .color(.white.opacity(Double(w.life) * 0.75)), lineWidth: 1.5)
        }

        if engine.mode == .ball {
            let b = CGRect(x: engine.ballX - 3, y: engine.ballY - 3, width: 6, height: 6)
            context.fill(Path(ellipseIn: b), with: .color(.yellow))
        }

        for f in engine.fighters where f.respawnTimer <= 0 {
            if isOverheated {
                let dir: CGFloat = f.facingRight ? 1 : -1
                for trailIdx in 1...2 {
                    let tx = f.x - dir * CGFloat(trailIdx) * 4.5
                    let ty = floorY - f.y - 9.0
                    let r = CGRect(x: tx - 2.5, y: ty - 3.5, width: 5, height: 7)
                    let trailCol: Color = trailIdx == 1 ? .orange : .red
                    context.fill(Path(ellipseIn: r), with: .color(trailCol.opacity(0.38 / Double(trailIdx))))
                }
            }
            drawStickman(context: &context, f: f, floorY: floorY)
        }

        for s in engine.sparks {
            let r = CGFloat((1.0 - s.life) * 9.0 + 2.0)
            let rect = CGRect(x: s.x - r / 2, y: s.y - r / 2, width: r, height: r)
            context.stroke(Path(ellipseIn: rect), with: .color(s.color.opacity(Double(s.life))), lineWidth: 1.5)
        }

        // HUD overlay: Score in BALL, KO counter in DUEL/BRWL/BOSS
        let hudText: String
        switch engine.mode {
        case .ball:
            hudText = "\(engine.leftScore) : \(engine.rightScore)"
        case .boss:
            hudText = "BOSS KO \(engine.bossKills)"
        case .duel, .brawl:
            hudText = "KO \(engine.leftKOs):\(engine.rightKOs)"
        }
        let hud = Text(hudText)
            .font(fontManager.font(size: 8.5, bold: true))
            .foregroundColor(.white.opacity(0.75))
        context.draw(hud, at: CGPoint(x: size.width / 2, y: 5.5))
    }

    private func drawStickman(context: inout GraphicsContext, f: StickFighter, floorY: CGFloat) {
        let col = f.hitFlash > 0 ? Color.white : (f.buffTimer > 0 ? Color.mint : f.color)
        let dir: CGFloat = f.facingRight ? 1 : -1
        let scale: CGFloat = f.isBoss ? 1.42 : 1.0
        let footY = floorY - f.y
        let hipY = footY - 6.5 * scale
        let isActing = f.attackTimer > 0

        let leanX: CGFloat = isActing && f.move != .block ? dir * 2.2 * scale : 0
        let shoulderY = hipY - 5.5 * scale
        let shoulderX = f.x + leanX
        let headY = shoulderY - 3.2 * scale

        let stroke = StrokeStyle(lineWidth: f.isBoss ? 2.2 : 1.6, lineCap: .round, lineJoin: .round)

        // Head
        let headR: CGFloat = 2.3 * scale
        let headRect = CGRect(x: shoulderX - headR, y: headY - headR, width: headR * 2, height: headR * 2)
        context.fill(Path(ellipseIn: headRect), with: .color(col))

        // HP bar in combat modes
        if engine.mode != .ball {
            let barW: CGFloat = f.isBoss ? 22 : 12
            let barH: CGFloat = f.isBoss ? 2.5 : 2.0
            let hpRatio = max(0, min(1, f.hp / max(1, f.maxHp)))
            let barY = max(1, headY - headR - 4.0)
            let bgRect = CGRect(x: shoulderX - barW / 2, y: barY, width: barW, height: barH)
            let fgRect = CGRect(x: shoulderX - barW / 2, y: barY, width: barW * hpRatio, height: barH)
            let hpCol: Color = hpRatio > 0.55 ? .green : (hpRatio > 0.25 ? .yellow : .red)
            context.fill(Path(bgRect), with: .color(.white.opacity(0.22)))
            context.fill(Path(fgRect), with: .color(hpCol))
        }

        // Torso
        var torso = Path()
        torso.move(to: CGPoint(x: shoulderX, y: shoulderY))
        torso.addLine(to: CGPoint(x: f.x, y: hipY))
        context.stroke(torso, with: .color(col), style: stroke)

        // Legs (one planted support leg + kicking leg, no air splits!)
        let stride = CGFloat(sin(f.phase) * 3.8) * scale
        var legs = Path()
        if isActing && f.move == .highKick {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 1.5 * scale, y: footY))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 7.5 * scale, y: hipY - 3.5 * scale))
        } else if isActing && f.move == .roundhouse {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 1.5 * scale, y: footY))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 8.5 * scale, y: hipY - 1.0 * scale))
        } else if isActing && f.move == .lowKick {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 2.0 * scale, y: footY))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 7.5 * scale, y: footY - 1.5 * scale))
        } else if isActing && f.move == .jumpSlam {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 2.5 * scale, y: footY - 2.0 * scale))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 6.0 * scale, y: footY - 1.0 * scale))
        } else {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - stride, y: footY))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + stride, y: footY))
        }
        context.stroke(legs, with: .color(col), style: stroke)

        // Arms
        var arms = Path()
        if isActing && f.move == .jab {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 3.5 * scale, y: shoulderY + 3.0 * scale))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 8.0 * scale, y: shoulderY + 0.5 * scale))
        } else if isActing && f.move == .uppercut {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 3.0 * scale, y: shoulderY + 3.5 * scale))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 5.0 * scale, y: headY - 3.5 * scale))
        } else if isActing && f.move == .block {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 3.8 * scale, y: headY + 0.5 * scale))
            var shield = Path()
            shield.move(to: CGPoint(x: shoulderX + dir * 5.5 * scale, y: headY - 2.0 * scale))
            shield.addLine(to: CGPoint(x: shoulderX + dir * 5.5 * scale, y: hipY - 1.0 * scale))
            context.stroke(shield, with: .color(.white.opacity(0.85)), lineWidth: 1.5)
        } else if isActing && f.move == .roundhouse {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 5.5 * scale, y: shoulderY - 1.0 * scale))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 4.5 * scale, y: shoulderY + 2.5 * scale))
        } else {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 3.5 * scale, y: shoulderY + 3.5 * scale))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1 * scale))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 4.0 * scale, y: shoulderY + 3.0 * scale))
        }
        context.stroke(arms, with: .color(col), style: stroke)
    }
}
