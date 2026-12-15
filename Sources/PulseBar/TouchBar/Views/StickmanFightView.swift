import SwiftUI

enum StickmanMode: Int, CaseIterable {
    case duel = 0
    case brawl = 1
    case ball = 2

    var title: String {
        switch self {
        case .duel: return "DUEL"
        case .brawl: return "BRWL"
        case .ball: return "BALL"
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
    @Published var mode: StickmanMode = .duel

    var fighters: [StickFighter] = []
    var waves: [Shockwave] = []
    var sparks: [HitSpark] = []
    var ballX: CGFloat = 250
    var ballY: CGFloat = 14
    var ballVX: CGFloat = 140
    var ballVY: CGFloat = -70

    private var lastTick: TimeInterval = 0
    var fieldWidth: CGFloat = 500

    init() {
        setupFighters()
    }

    func cycleMode() {
        PulseFeedbackService.shared.playTap()
        let all = StickmanMode.allCases
        let idx = all.firstIndex(of: mode) ?? 0
        mode = all[(idx + 1) % all.count]
        setupFighters()
    }

    func setupFighters() {
        waves = []
        sparks = []
        switch mode {
        case .duel:
            fighters = [
                StickFighter(x: 120, y: 0, vx: 65, vy: 0, facingRight: true, color: .cyan, team: 0, phase: 0, attackTimer: 0, hitFlash: 0),
                StickFighter(x: 360, y: 0, vx: -65, vy: 0, facingRight: false, color: .pink, team: 1, phase: 1.7, attackTimer: 0, hitFlash: 0)
            ]
        case .brawl:
            fighters = [
                StickFighter(x: 70, y: 0, vx: 70, vy: 0, facingRight: true, color: .cyan, team: 0, phase: 0.2, attackTimer: 0, hitFlash: 0),
                StickFighter(x: 130, y: 0, vx: 80, vy: 0, facingRight: true, color: .mint, team: 0, phase: 1.1, attackTimer: 0, hitFlash: 0),
                StickFighter(x: 190, y: 0, vx: 60, vy: 0, facingRight: true, color: .yellow, team: 0, phase: 2.3, attackTimer: 0, hitFlash: 0),
                StickFighter(x: 310, y: 0, vx: -65, vy: 0, facingRight: false, color: .pink, team: 1, phase: 0.7, attackTimer: 0, hitFlash: 0),
                StickFighter(x: 370, y: 0, vx: -75, vy: 0, facingRight: false, color: .orange, team: 1, phase: 1.9, attackTimer: 0, hitFlash: 0),
                StickFighter(x: 430, y: 0, vx: -70, vy: 0, facingRight: false, color: .purple, team: 1, phase: 2.8, attackTimer: 0, hitFlash: 0)
            ]
        case .ball:
            fighters = [
                StickFighter(x: 120, y: 0, vx: 75, vy: 0, facingRight: true, color: .cyan, team: 0, phase: 0, attackTimer: 0, hitFlash: 0),
                StickFighter(x: 380, y: 0, vx: -75, vy: 0, facingRight: false, color: .orange, team: 1, phase: 1.5, attackTimer: 0, hitFlash: 0)
            ]
            ballX = fieldWidth / 2
            ballY = 12
            ballVX = 135
            ballVY = -60
        }
    }

    func shockwave(atX x: CGFloat) {
        waves.append(Shockwave(x: x, radius: 4, life: 1.0))
        PulseFeedbackService.shared.playSwipe()

        for i in fighters.indices {
            let dx = fighters[i].x - x
            let dist = max(8, abs(dx))
            if dist < 140 {
                let dir: CGFloat = dx >= 0 ? 1 : -1
                let power = (1.0 - dist / 140.0) * 240.0
                fighters[i].vx = dir * max(90, power)
                fighters[i].vy = 135
                fighters[i].hitFlash = 0.25
            }
        }
    }

    func step(time: TimeInterval, size: CGSize) {
        fieldWidth = size.width
        if lastTick == 0 {
            lastTick = time
            return
        }
        let dt = CGFloat(min(0.05, max(0.005, time - lastTick)))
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
                sparks.append(HitSpark(x: 10, y: ballY, life: 1.0, color: .orange))
                ballX = size.width / 2
                ballY = 8
                ballVX = 130
                ballVY = -55
            } else if ballX > size.width - 8 {
                // Goal for left team!
                sparks.append(HitSpark(x: size.width - 10, y: ballY, life: 1.0, color: .cyan))
                ballX = size.width / 2
                ballY = 8
                ballVX = -130
                ballVY = -55
            }
        }

        for i in fighters.indices {
            fighters[i].phase += Double(dt) * 10.0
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
                        // Long cannon shot across the Touch Bar
                        ballVX = kickDir * CGFloat.random(in: 210...265)
                        ballVY = -CGFloat.random(in: 70...105)
                    case .highKick:
                        // High lob arc
                        ballVX = kickDir * CGFloat.random(in: 120...165)
                        ballVY = -CGFloat.random(in: 165...205)
                    case .jumpSlam:
                        // Header / volley smash
                        fighters[i].vy = max(fighters[i].vy, 95)
                        ballVX = kickDir * CGFloat.random(in: 180...235)
                        ballVY = -CGFloat.random(in: 120...155)
                    default:
                        // Low fast pass / shot
                        ballVX = kickDir * CGFloat.random(in: 165...210)
                        ballVY = -CGFloat.random(in: 55...85)
                    }

                    // Step back briefly so the same player doesn't hog the ball
                    fighters[i].vx = -kickDir * 55
                    sparks.append(HitSpark(x: ballX, y: ballY, life: 1.0, color: .yellow))
                }
            } else {
                let myTeam = fighters[i].team
                var nearestIdx: Int?
                var minDist: CGFloat = 9999
                for j in fighters.indices where fighters[j].team != myTeam {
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

                    if abs(dx) > 20 {
                        fighters[i].vx += dir * 215 * dt
                        fighters[i].vx = min(115, max(-115, fighters[i].vx))
                        if abs(dx) < 60 && fighters[i].y == 0 && Int.random(in: 0...35) == 0 {
                            fighters[i].vy = 125
                        }
                    } else if fighters[i].attackTimer <= 0 {
                        let moves: [StickMove] = [.jab, .uppercut, .highKick, .roundhouse, .jumpSlam]
                        let chosen = moves.randomElement() ?? .jab
                        fighters[i].move = chosen
                        fighters[i].attackTimer = 0.32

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
                            switch chosen {
                            case .jab:
                                fighters[enemyIdx].vx = dir * CGFloat.random(in: 95...135)
                                fighters[enemyIdx].vy = 45
                            case .uppercut:
                                fighters[enemyIdx].vx = dir * 55
                                fighters[enemyIdx].vy = CGFloat.random(in: 145...185)
                            case .highKick:
                                fighters[enemyIdx].vx = dir * CGFloat.random(in: 130...175)
                                fighters[enemyIdx].vy = 95
                            case .roundhouse:
                                fighters[enemyIdx].vx = dir * CGFloat.random(in: 165...215)
                                fighters[enemyIdx].vy = 85
                            case .jumpSlam:
                                fighters[i].vy = 110
                                fighters[enemyIdx].vx = dir * 185
                                fighters[enemyIdx].vy = 115
                            case .block, .lowKick:
                                break
                            }
                            fighters[enemyIdx].hitFlash = 0.22
                            sparks.append(HitSpark(
                                x: (fighters[i].x + fighters[enemyIdx].x) / 2,
                                y: size.height - 11 - fighters[i].y,
                                life: 1.0,
                                color: .yellow
                            ))
                        }
                    }
                }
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
    @StateObject private var engine = StickmanEngine()

    var body: some View {
        HStack(spacing: 8) {
            Button(action: { engine.cycleMode() }) {
                Text(engine.mode.title)
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(Color.cyan)
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    engine.step(time: t, size: size)
                    drawArena(context: &context, size: size)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 28)
            .background(Color.black)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        engine.shockwave(atX: value.location.x)
                    }
            )
        }
    }

    private func drawArena(context: inout GraphicsContext, size: CGSize) {
        let floorY = size.height - 2.5
        context.fill(Path(CGRect(x: 0, y: floorY, width: size.width, height: 1.5)), with: .color(.cyan.opacity(0.3)))

        for w in engine.waves {
            let r = CGRect(x: w.x - w.radius, y: floorY - w.radius * 0.5, width: w.radius * 2, height: w.radius)
            context.stroke(Path(ellipseIn: r), with: .color(.white.opacity(Double(w.life) * 0.75)), lineWidth: 1.5)
        }

        if engine.mode == .ball {
            let b = CGRect(x: engine.ballX - 3, y: engine.ballY - 3, width: 6, height: 6)
            context.fill(Path(ellipseIn: b), with: .color(.yellow))
        }

        for f in engine.fighters {
            drawStickman(context: &context, f: f, floorY: floorY)
        }

        for s in engine.sparks {
            let r = CGFloat((1.0 - s.life) * 9.0 + 2.0)
            let rect = CGRect(x: s.x - r / 2, y: s.y - r / 2, width: r, height: r)
            context.stroke(Path(ellipseIn: rect), with: .color(s.color.opacity(Double(s.life))), lineWidth: 1.5)
        }
    }

    private func drawStickman(context: inout GraphicsContext, f: StickFighter, floorY: CGFloat) {
        let col = f.hitFlash > 0 ? Color.white : f.color
        let dir: CGFloat = f.facingRight ? 1 : -1
        let footY = floorY - f.y
        let hipY = footY - 6.5
        let isActing = f.attackTimer > 0

        let leanX: CGFloat = isActing && f.move != .block ? dir * 2.2 : 0
        let shoulderY = hipY - 5.5
        let shoulderX = f.x + leanX
        let headY = shoulderY - 3.2

        let stroke = StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)

        // Head
        let headRect = CGRect(x: shoulderX - 2.3, y: headY - 2.3, width: 4.6, height: 4.6)
        context.fill(Path(ellipseIn: headRect), with: .color(col))

        // Torso
        var torso = Path()
        torso.move(to: CGPoint(x: shoulderX, y: shoulderY))
        torso.addLine(to: CGPoint(x: f.x, y: hipY))
        context.stroke(torso, with: .color(col), style: stroke)

        // Legs (one planted support leg + kicking leg, no air splits!)
        let stride = CGFloat(sin(f.phase) * 3.8)
        var legs = Path()
        if isActing && f.move == .highKick {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 1.5, y: footY))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 7.5, y: hipY - 3.5))
        } else if isActing && f.move == .roundhouse {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 1.5, y: footY))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 8.5, y: hipY - 1.0))
        } else if isActing && f.move == .lowKick {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 2.0, y: footY))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 7.5, y: footY - 1.5))
        } else if isActing && f.move == .jumpSlam {
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x - dir * 2.5, y: footY - 2.0))
            legs.move(to: CGPoint(x: f.x, y: hipY))
            legs.addLine(to: CGPoint(x: f.x + dir * 6.0, y: footY - 1.0))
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
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 3.5, y: shoulderY + 3.0))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 8.0, y: shoulderY + 0.5))
        } else if isActing && f.move == .uppercut {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 3.0, y: shoulderY + 3.5))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 5.0, y: headY - 3.5))
        } else if isActing && f.move == .block {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 3.8, y: headY + 0.5))
            // Shield arc
            var shield = Path()
            shield.move(to: CGPoint(x: shoulderX + dir * 5.5, y: headY - 2.0))
            shield.addLine(to: CGPoint(x: shoulderX + dir * 5.5, y: hipY - 1.0))
            context.stroke(shield, with: .color(.white.opacity(0.85)), lineWidth: 1.5)
        } else if isActing && f.move == .roundhouse {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 5.5, y: shoulderY - 1.0))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 4.5, y: shoulderY + 2.5))
        } else {
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX - dir * 3.5, y: shoulderY + 3.5))
            arms.move(to: CGPoint(x: shoulderX, y: shoulderY + 1))
            arms.addLine(to: CGPoint(x: shoulderX + dir * 4.0, y: shoulderY + 3.0))
        }
        context.stroke(arms, with: .color(col), style: stroke)
    }
}
