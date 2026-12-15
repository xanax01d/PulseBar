import ImageIO
import SwiftUI

private enum MemeEffect {
    case flames, matrix, rain, wave, stonks, panic, stars, rays
}

private struct MemeSpec {
    let tag: String
    let gif: String
    let caption: String
    let badgeText: String
    let accent: Color
    let bg: [Color]
    let effect: MemeEffect
}

private final class MemeGifCache {
    static let shared = MemeGifCache()

    struct Sequence {
        let frames: [CGImage]
        let durations: [Double]
        let totalDuration: Double

        func frame(at time: TimeInterval) -> CGImage? {
            guard !frames.isEmpty else { return nil }
            var t = time.truncatingRemainder(dividingBy: totalDuration)
            if t < 0 { t += totalDuration }
            var acc = 0.0
            for i in 0..<frames.count {
                acc += durations[i]
                if t <= acc {
                    return frames[i]
                }
            }
            return frames.last
        }
    }

    private var cache: [String: Sequence] = [:]
    private var order: [String] = []

    func sequence(named name: String) -> Sequence? {
        if let existing = cache[name] { return existing }
        guard let url = Bundle.main.url(forResource: name, withExtension: "gif", subdirectory: "Memes")
            ?? Bundle.main.url(forResource: name, withExtension: "gif"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }

        let count = CGImageSourceGetCount(src)
        let strideStep = count > 45 ? 2 : 1
        let thumbOpts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 64,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]

        var frames: [CGImage] = []
        var durations: [Double] = []
        var total = 0.0

        var idx = 0
        while idx < count {
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, idx, thumbOpts as CFDictionary) {
                let d = Self.delay(src: src, index: idx) * Double(strideStep)
                frames.append(cg)
                durations.append(d)
                total += d
            }
            idx += strideStep
        }

        let seq = Sequence(frames: frames, durations: durations, totalDuration: max(0.1, total))
        cache[name] = seq
        order.append(name)
        if order.count > 4 {
            let evicted = order.removeFirst()
            cache.removeValue(forKey: evicted)
        }
        return seq
    }

    private static func delay(src: CGImageSource, index: Int) -> Double {
        guard let props = CGImageSourceCopyPropertiesAtIndex(src, index, nil) as? [CFString: Any],
              let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] else {
            return 0.06
        }
        let val = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
            ?? (gif[kCGImagePropertyGIFDelayTime] as? Double)
            ?? 0.06
        return val > 0.01 ? val : 0.06
    }
}

struct MemeMonitorView: View {
    let cpuPercent: Double
    let cpuTemp: Double
    let batteryPercent: Double
    let isCharging: Bool
    let wifiConnected: Bool
    @ObservedObject var pet: CyberPetService

    // 0 = АВТО, 1...60 = конкретный мем
    @State private var selectedIndex: Int = 0

    private var activeIndex: Int {
        if selectedIndex > 0 && selectedIndex <= 60 {
            return selectedIndex - 1
        }
        let now = Date.timeIntervalSinceReferenceDate
        if cpuPercent >= 70 || cpuTemp >= 80 { return 0 }      // fine
        if !wifiConnected { return 2 }                         // offline
        if !isCharging && batteryPercent > 0 && batteryPercent <= 25 { return 5 } // panic
        if (now - pet.lastKeyTapTime) < 0.75 { return 1 }      // hack
        if isCharging && batteryPercent < 99 { return 4 }      // stonks
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 5 { return 6 }                               // bonk
        return 3                                               // chill
    }

    var body: some View {
        let current = spec(at: activeIndex)
        HStack(spacing: 8) {
            Button(action: { stepMeme(delta: 1) }) {
                Text(selectedIndex == 0 ? "АВТО" : "\(selectedIndex)/60")
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundColor(.black)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(current.accent)
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)

            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                Canvas { context, size in
                    drawMemeScene(context: &context, size: size, time: t, spec: current)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: 28)
            .background(Color.black)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onEnded { value in
                        if value.translation.width < -20 {
                            stepMeme(delta: -1)
                        } else {
                            stepMeme(delta: 1)
                        }
                    }
            )
        }
    }

    private func stepMeme(delta: Int) {
        PulseFeedbackService.shared.playTap()
        let total = 61 // 0 = АВТО, 1...60 = 60 мемов
        selectedIndex = ((selectedIndex + delta) % total + total) % total
    }

    private func spec(at index: Int) -> MemeSpec {
        let tempStr = "\(Int(cpuTemp))°C · \(Int(cpuPercent))%"
        let batStr = "\(Int(batteryPercent))%"
        let tapsStr = "\(pet.totalTaps) ТЫК"

        switch index {
        case 0: return MemeSpec(tag: "ОГНЬ", gif: "meme_fine", caption: "ОХЛАДИ ТРАХАНЬЕ · ВСЁ ГОРИТ", badgeText: "🔥 \(tempStr)", accent: .orange, bg: [.red.opacity(0.42), .orange.opacity(0.28), .red.opacity(0.35)], effect: .flames)
        case 1: return MemeSpec(tag: "ВЗЛМ", gif: "meme_hack", caption: "ВЗЛОМ УГЛЕПЛАСТИКА · ВОВСЮ", badgeText: "⚡ \(tapsStr)", accent: .green, bg: [.green.opacity(0.32), .mint.opacity(0.18), .green.opacity(0.28)], effect: .matrix)
        case 2: return MemeSpec(tag: "СЕТЬ", gif: "meme_offline", caption: "ПОТРАЧЕНО · СЕТЬ ПОТЕРЯНА", badgeText: "📡 ПОТРАЧЕНО", accent: .red, bg: [.blue.opacity(0.40), .indigo.opacity(0.32), .cyan.opacity(0.25)], effect: .rain)
        case 3: return MemeSpec(tag: "ЧИЛЛ", gif: "meme_chill", caption: "ПОЛНОЕ ПОТРАЧЕНИЕ · ЧИЛЛ", badgeText: "✨ \(tempStr)", accent: .yellow, bg: [.purple.opacity(0.35), .yellow.opacity(0.22), .orange.opacity(0.28)], effect: .wave)
        case 4: return MemeSpec(tag: "СТНК", gif: "meme_stonks", caption: "СТОКСЫ ВВЕРХ · ЗАРЯД ПОШЁЛ", badgeText: "⚡ \(batStr)", accent: .mint, bg: [.green.opacity(0.38), .mint.opacity(0.24), .teal.opacity(0.34)], effect: .stonks)
        case 5: return MemeSpec(tag: "ПАНК", gif: "meme_panic", caption: "ПАНИКА · БАТАРЕЯ ПОТРАЧЕНА", badgeText: "🪫 \(batStr)", accent: .red, bg: [.red.opacity(0.46), .orange.opacity(0.26), .red.opacity(0.40)], effect: .panic)
        case 6: return MemeSpec(tag: "БОНК", gif: "meme_bonk", caption: "БОНК! ИДИ СПАТЬ УГЛЕПЛАСТИК", badgeText: "🌙 \(Int(cpuTemp))°C", accent: .pink, bg: [.pink.opacity(0.36), .purple.opacity(0.30), .orange.opacity(0.25)], effect: .stars)
        case 7: return MemeSpec(tag: "ЧАД", gif: "meme_chad", caption: "АБСОЛЮТНОЕ УВАЖЕНИЕ", badgeText: "🗿 100% ЧАД", accent: .white, bg: [.white.opacity(0.26), .gray.opacity(0.25), .purple.opacity(0.30)], effect: .rays)
        case 8: return MemeSpec(tag: "РИК", gif: "meme_rick", caption: "НИКОГДА НЕ СДАВАЙ ТРАХАНЬЕ", badgeText: "🕺 РИКРОЛЛ", accent: .orange, bg: [.orange.opacity(0.35), .pink.opacity(0.25), .purple.opacity(0.30)], effect: .wave)
        case 9: return MemeSpec(tag: "ПЕПЕ", gif: "meme_pepe", caption: "ЛЯГУШКА ТАНЦУЕТ ПЯТНИЦУ", badgeText: "🐸 ФЛЕКС", accent: .green, bg: [.green.opacity(0.36), .teal.opacity(0.28), .yellow.opacity(0.22)], effect: .stars)
        case 10: return MemeSpec(tag: "ЧАЙ", gif: "meme_frog", caption: "ПИТЬ ЧАЙ И НЕ ПАРИТЬСЯ", badgeText: "🍵 ПОХУЙ", accent: .mint, bg: [.teal.opacity(0.36), .green.opacity(0.25), .mint.opacity(0.25)], effect: .wave)
        case 11: return MemeSpec(tag: "ДОГЕ", gif: "meme_doge", caption: "ОЧЕНЬ КОД · МНОГО БАГОВ", badgeText: "🐕 ТАКОЙ ВАУ", accent: .yellow, bg: [.yellow.opacity(0.32), .orange.opacity(0.28), .brown.opacity(0.30)], effect: .stars)
        case 12: return MemeSpec(tag: "ФЕЙС", gif: "meme_facepalm", caption: "РУКАЛИЦО · ВСЁ ПОТРАЧЕНО", badgeText: "🤦 ФЕЙЛ", accent: .cyan, bg: [.blue.opacity(0.35), .purple.opacity(0.28), .cyan.opacity(0.22)], effect: .rays)
        case 13: return MemeSpec(tag: "ГДЕ?", gif: "meme_travolta", caption: "ГДЕ БАГ? Я НИЧЕГО НЕ ВИЖУ", badgeText: "🤷 ХЗ ГДЕ", accent: .orange, bg: [.purple.opacity(0.34), .orange.opacity(0.26), .red.opacity(0.22)], effect: .wave)
        case 14: return MemeSpec(tag: "ПАУК", gif: "meme_spider", caption: "КТО СЛОМАЛ ПРОД? ЭТО ОН!", badgeText: "🕷️ ВИНА ЕГО", accent: .red, bg: [.red.opacity(0.38), .blue.opacity(0.32), .red.opacity(0.30)], effect: .panic)
        case 15: return MemeSpec(tag: "МОЗГ", gif: "meme_mind", caption: "МОЗГ ВЗОРВАН НАХУЙ", badgeText: "🤯 ВЗРЫВ", accent: .yellow, bg: [.orange.opacity(0.40), .purple.opacity(0.34), .pink.opacity(0.30)], effect: .flames)
        case 16: return MemeSpec(tag: "КИНО", gif: "meme_popcorn", caption: "СМОТРЮ КАК ПАДАЕТ ПРОД", badgeText: "🍿 КАЙФ", accent: .yellow, bg: [.red.opacity(0.32), .yellow.opacity(0.25), .orange.opacity(0.30)], effect: .stars)
        case 17: return MemeSpec(tag: "ЕЛМО", gif: "meme_elmo", caption: "ГОРИТ ВСЁ ОГОНЬ СЛАВА ХАОСУ", badgeText: "🔥 АД ЗДЕСЬ", accent: .red, bg: [.red.opacity(0.45), .orange.opacity(0.35), .yellow.opacity(0.22)], effect: .flames)
        case 18: return MemeSpec(tag: "КУСТ", gif: "meme_homer", caption: "ТИХО СЪЁБЫВАЕМ В КУСТЫ", badgeText: "🌿 ИСЧЕЗ", accent: .green, bg: [.green.opacity(0.38), .teal.opacity(0.26), .green.opacity(0.30)], effect: .wave)
        case 19: return MemeSpec(tag: "ШРЕК", gif: "meme_shrek", caption: "ЭТО МОЁ БОЛОТО СЫНОК", badgeText: "👹 ШРЕК", accent: .mint, bg: [.green.opacity(0.40), .yellow.opacity(0.22), .teal.opacity(0.28)], effect: .rays)
        case 20: return MemeSpec(tag: "СУС", gif: "meme_sus", caption: "ОЧЕНЬ ПОДОЗРИТЕЛЬНЫЙ КОД", badgeText: "🤨 СЫРНО", accent: .orange, bg: [.gray.opacity(0.34), .orange.opacity(0.26), .red.opacity(0.25)], effect: .rays)
        case 21: return MemeSpec(tag: "ТОМ", gif: "meme_tom", caption: "ЧЁ ТУТ БЛЯТЬ ПРОИСХОДИТ", badgeText: "🐱 ЧТО?!", accent: .cyan, bg: [.blue.opacity(0.36), .teal.opacity(0.28), .indigo.opacity(0.30)], effect: .panic)
        case 22: return MemeSpec(tag: "СТУК", gif: "meme_catjam", caption: "КОТ СТУЧИТ ПО ТАЧБАРУ", badgeText: "🥁 БУМ-БУМ", accent: .pink, bg: [.pink.opacity(0.36), .cyan.opacity(0.26), .purple.opacity(0.30)], effect: .stonks)
        case 23: return MemeSpec(tag: "ГРОБ", gif: "meme_coffin", caption: "НЕСЁМ ПРОДАКШН ХОРОНИТЬ", badgeText: "⚰️ F В ЧАТ", accent: .white, bg: [.purple.opacity(0.38), .indigo.opacity(0.35), .black.opacity(0.40)], effect: .rays)
        case 24: return MemeSpec(tag: "ПИКА", gif: "meme_pikachu", caption: "БАГ В ПРОДЕ? ВОТ ТАК СЮРПРИЗ", badgeText: "⚡ ШОК", accent: .yellow, bg: [.yellow.opacity(0.38), .red.opacity(0.25), .orange.opacity(0.28)], effect: .stars)
        case 25: return MemeSpec(tag: "ГУБК", gif: "meme_spongebob", caption: "Я ПрОвЕрИл ЛоКаЛьНо РаБоТаЕт", badgeText: "🧽 ПЕРЕСМЕШ", accent: .yellow, bg: [.cyan.opacity(0.34), .yellow.opacity(0.28), .teal.opacity(0.26)], effect: .wave)
        case 26: return MemeSpec(tag: "СИГМ", gif: "meme_sigma", caption: "РЕЖИМ СИГМЫ · БЕЗ ПРАВКИ", badgeText: "🗿 СИГМА", accent: .white, bg: [.indigo.opacity(0.36), .gray.opacity(0.30), .purple.opacity(0.32)], effect: .rays)
        case 27: return MemeSpec(tag: "ПЛАК", gif: "meme_cry", caption: "БАНАНОВЫЙ КОТ ОПЯТЬ ПЛАЧЕТ", badgeText: "🍌 ЫЫЫЫ", accent: .cyan, bg: [.blue.opacity(0.38), .cyan.opacity(0.26), .yellow.opacity(0.20)], effect: .rain)
        case 28: return MemeSpec(tag: "НЯН", gif: "meme_nyan", caption: "РАДУЖНЫЙ ПОЛЁТ НАХУЙ", badgeText: "🌈 НЯН-КОТ", accent: .pink, bg: [.pink.opacity(0.36), .purple.opacity(0.32), .cyan.opacity(0.32)], effect: .stars)
        case 29: return MemeSpec(tag: "БОЛЬ", gif: "meme_harold", caption: "УЛЫБАЕМСЯ И ФИКСИМ ПРОД", badgeText: "😬 БОЛЬНО", accent: .orange, bg: [.brown.opacity(0.36), .orange.opacity(0.28), .gray.opacity(0.30)], effect: .wave)
        case 30: return MemeSpec(tag: "ОРУ", gif: "meme_scream", caption: "БАБА ОРЁТ НА БЕДНОГО КОТА", badgeText: "🙀 ПОМОГИТЕ", accent: .red, bg: [.red.opacity(0.36), .pink.opacity(0.26), .orange.opacity(0.28)], effect: .panic)
        case 31: return MemeSpec(tag: "УОЛТ", gif: "meme_walter", caption: "УОЛТЕР УПАЛ · СЕРВЕР ЛЁГ", badgeText: "💥 502 BAD", accent: .orange, bg: [.orange.opacity(0.38), .brown.opacity(0.32), .red.opacity(0.30)], effect: .flames)
        case 32: return MemeSpec(tag: "СОЛ", gif: "meme_saul", caption: "ЛУЧШЕ ПОЗВОНИ АДВОКАТУ", badgeText: "⚖️ СРОЧНО", accent: .yellow, bg: [.yellow.opacity(0.34), .red.opacity(0.26), .purple.opacity(0.28)], effect: .rays)
        case 33: return MemeSpec(tag: "УМ", gif: "meme_brain", caption: "ГАЛАКТИЧЕСКИЙ РАЗУМ 9000 IQ", badgeText: "🧠 МЕГАМОЗГ", accent: .cyan, bg: [.purple.opacity(0.40), .cyan.opacity(0.30), .blue.opacity(0.32)], effect: .stars)
        case 34: return MemeSpec(tag: "ААА?", gif: "meme_huh", caption: "ААА? ЧЁ ТЫ СКАЗАЛ БРАТАН", badgeText: "🐱 ААА?!", accent: .mint, bg: [.teal.opacity(0.34), .purple.opacity(0.28), .mint.opacity(0.24)], effect: .wave)
        case 35: return MemeSpec(tag: "ПЕДР", gif: "meme_pedro", caption: "ПЕДРО ПЕДРО ЕНОТ В КРУГЕ", badgeText: "🦝 КРУТИТСЯ", accent: .pink, bg: [.pink.opacity(0.38), .yellow.opacity(0.26), .cyan.opacity(0.30)], effect: .stars)
        case 36: return MemeSpec(tag: "ДРАК", gif: "meme_toothless", caption: "БЕЗЗУБИК ТАНЦУЕТ ПЕРЕД СНОМ", badgeText: "🐉 ДЕНС", accent: .mint, bg: [.purple.opacity(0.36), .mint.opacity(0.26), .blue.opacity(0.30)], effect: .wave)
        case 37: return MemeSpec(tag: "МАКС", gif: "meme_maxwell", caption: "КРУТЯЩИЙСЯ КОТ МАКСВЕЛЛ", badgeText: "🐈 ВЖИХ", accent: .white, bg: [.gray.opacity(0.34), .cyan.opacity(0.24), .purple.opacity(0.28)], effect: .rays)
        case 38: return MemeSpec(tag: "СКЕЛ", gif: "meme_skeleton", caption: "СКЕЛЕТ ДОЛБИТ ПО КЛАВЕ", badgeText: "💀 БЕЗ СНА", accent: .red, bg: [.red.opacity(0.36), .gray.opacity(0.32), .orange.opacity(0.28)], effect: .panic)
        case 39: return MemeSpec(tag: "КОСО", gif: "meme_sideeye", caption: "БОМБАСТИЧЕСКИЙ КОСОЙ ВЗГЛЯД", badgeText: "😒 ОСУЖДАЮ", accent: .yellow, bg: [.orange.opacity(0.34), .purple.opacity(0.28), .yellow.opacity(0.24)], effect: .wave)
        case 40: return MemeSpec(tag: "ШКОЛ", gif: "meme_fellowkids", caption: "ПРИВЕТ ПОЦОНЫ Я СВОЙ", badgeText: "🛹 КРИНЖ", accent: .cyan, bg: [.blue.opacity(0.34), .yellow.opacity(0.26), .red.opacity(0.26)], effect: .stars)
        case 41: return MemeSpec(tag: "ЛЕО", gif: "meme_leo", caption: "ЗА ТО ЧТО БИЛД СОБРАЛСЯ", badgeText: "🥂 ДЗЫНЬ", accent: .yellow, bg: [.yellow.opacity(0.36), .orange.opacity(0.30), .brown.opacity(0.28)], effect: .rays)
        case 42: return MemeSpec(tag: "ДРЕЙ", gif: "meme_drake", caption: "ФИКСИТЬ БАГИ НЕТ · МЕМЫ ДА", badgeText: "👉 ОДОБРЕНО", accent: .orange, bg: [.orange.opacity(0.38), .red.opacity(0.24), .yellow.opacity(0.26)], effect: .stonks)
        case 43: return MemeSpec(tag: "КЕРМ", gif: "meme_kermit_type", caption: "КЕРМИТ ПИШЕТ ПРОД НА ПРОД", badgeText: "🐸 КОД-КОД", accent: .green, bg: [.green.opacity(0.36), .cyan.opacity(0.24), .teal.opacity(0.28)], effect: .matrix)
        case 44: return MemeSpec(tag: "МАРТ", gif: "meme_monkey", caption: "ОБЕЗЬЯНА ОТВОДИТ ГЛАЗА", badgeText: "🙈 НЕ Я", accent: .orange, bg: [.brown.opacity(0.36), .orange.opacity(0.28), .yellow.opacity(0.22)], effect: .wave)
        case 45: return MemeSpec(tag: "СНУП", gif: "meme_snoop", caption: "СНУП ДОГГ НА РАССЛАБОНЕ", badgeText: "🌿 ДЫМ-ДЫМ", accent: .green, bg: [.green.opacity(0.38), .purple.opacity(0.30), .yellow.opacity(0.25)], effect: .wave)
        case 46: return MemeSpec(tag: "ГЭНД", gif: "meme_gandalf", caption: "ГЭНДАЛЬФ КАЧАЕТ ПОД САКС", badgeText: "🎷 10 ЧАСОВ", accent: .white, bg: [.cyan.opacity(0.32), .purple.opacity(0.34), .white.opacity(0.20)], effect: .stars)
        case 47: return MemeSpec(tag: "МОЗГ", gif: "meme_homer_brain", caption: "МАРТЫШКА В ГОЛОВЕ ГОМЕРА", badgeText: "🐒 ПУСТОТА", accent: .yellow, bg: [.yellow.opacity(0.36), .pink.opacity(0.26), .orange.opacity(0.26)], effect: .stars)
        case 48: return MemeSpec(tag: "СЧАС", gif: "meme_happycat", caption: "СЧАСТЛИВЫЙ КОТ СЧАСТЛИВ", badgeText: "😺 УРААА", accent: .pink, bg: [.pink.opacity(0.38), .mint.opacity(0.26), .yellow.opacity(0.28)], effect: .stonks)
        case 49: return MemeSpec(tag: "ОБИ", gif: "meme_obiwan", caption: "ПРИВЕТ ТАМ · ВЫСОКАЯ ЗЕМЛЯ", badgeText: "⚔️ СИЛА", accent: .cyan, bg: [.blue.opacity(0.38), .cyan.opacity(0.30), .indigo.opacity(0.30)], effect: .rays)
        case 50: return MemeSpec(tag: "ТАНС", gif: "meme_thanos", caption: "ЩЕЛЧОК И БАЗЫ БОЛЬШЕ НЕТ", badgeText: "🫰 ПЫЛЬ", accent: .purple, bg: [.purple.opacity(0.42), .yellow.opacity(0.26), .pink.opacity(0.30)], effect: .stars)
        case 51: return MemeSpec(tag: "ВЕЙД", gif: "meme_vader", caption: "НЕЕЕЕТ ПРОД УДАЛЁН НАХУЙ", badgeText: "🖤 ТЁМНАЯ", accent: .red, bg: [.red.opacity(0.42), .black.opacity(0.45), .red.opacity(0.30)], effect: .flames)
        case 52: return MemeSpec(tag: "СИДЖ", gif: "meme_cj", caption: "ДЕРЬМО МЫ ОПЯТЬ СЮДА ИДЁМ", badgeText: "🚲 ГРОУВ", accent: .green, bg: [.green.opacity(0.38), .orange.opacity(0.26), .teal.opacity(0.28)], effect: .rays)
        case 53: return MemeSpec(tag: "ДЕЛЙ", gif: "meme_doit", caption: "ПРОСТО СДЕЛАЙ ЭТО БЛЯТЬ", badgeText: "💪 ДЕЛАЙ!", accent: .orange, bg: [.orange.opacity(0.38), .red.opacity(0.28), .yellow.opacity(0.24)], effect: .panic)
        case 54: return MemeSpec(tag: "КЕВН", gif: "meme_kevin", caption: "СМОТРИТ В ДУШУ С ОСУЖДЕНИЕМ", badgeText: "😐 БРАТ...", accent: .cyan, bg: [.indigo.opacity(0.36), .blue.opacity(0.30), .gray.opacity(0.28)], effect: .wave)
        case 55: return MemeSpec(tag: "ОПРА", gif: "meme_oprah", caption: "ВСЕМ ПО БАГУ ЗА СЧЁТ ФИРМЫ", badgeText: "🎁 ПОДАРКИ", accent: .pink, bg: [.pink.opacity(0.36), .yellow.opacity(0.30), .purple.opacity(0.28)], effect: .stars)
        case 56: return MemeSpec(tag: "ДЖЕР", gif: "meme_jerry", caption: "ДЖЕРРИ УСТАЛ ПОСЛЕ ПЯТНИЦЫ", badgeText: "🐭 СПАТЬ", accent: .orange, bg: [.brown.opacity(0.36), .indigo.opacity(0.32), .purple.opacity(0.26)], effect: .rain)
        case 57: return MemeSpec(tag: "БЭТМ", gif: "meme_batman", caption: "ЛЕЩА ЗА ПУШ В МЕЙН БЕЗ ПР", badgeText: "🦇 ШЛЁП!", accent: .yellow, bg: [.red.opacity(0.38), .yellow.opacity(0.30), .blue.opacity(0.28)], effect: .panic)
        case 58: return MemeSpec(tag: "НАШ", gif: "meme_bugs", caption: "ЭТО НАШ КОД ТОВАРИЩ БАГ", badgeText: "🐰 НАШЕ", accent: .red, bg: [.red.opacity(0.45), .yellow.opacity(0.28), .red.opacity(0.36)], effect: .rays)
        default: return MemeSpec(tag: "ГРУС", gif: "meme_pepecry", caption: "ПЕПЕ ПЛАЧЕТ В ОДИНОЧЕСТВЕ", badgeText: "😭 ГРУСТЬ", accent: .cyan, bg: [.blue.opacity(0.40), .indigo.opacity(0.34), .cyan.opacity(0.24)], effect: .rain)
        }
    }

    private func drawMemeScene(context: inout GraphicsContext, size: CGSize, time: TimeInterval, spec s: MemeSpec) {
        let bgRect = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        let bgPath = Path(roundedRect: bgRect, cornerRadius: 6)

        context.fill(
            bgPath,
            with: .linearGradient(Gradient(colors: s.bg), startPoint: CGPoint(x: 0, y: 0), endPoint: CGPoint(x: size.width, y: size.height))
        )

        context.drawLayer { layer in
            layer.clip(to: bgPath)
            switch s.effect {
            case .flames: drawFlames(context: &layer, size: size, time: time)
            case .matrix: drawMatrixStreaks(context: &layer, size: size, time: time)
            case .rain: drawRain(context: &layer, size: size, time: time)
            case .wave: drawChillWave(context: &layer, size: size, time: time)
            case .stonks: drawStonksChart(context: &layer, size: size, time: time)
            case .panic: drawPanicPulse(context: &layer, size: size, time: time)
            case .stars: drawBonkStars(context: &layer, size: size, time: time, color: s.accent)
            case .rays: drawChadRays(context: &layer, size: size, time: time)
            }
        }
        context.stroke(bgPath, with: .color(s.accent.opacity(0.55)), lineWidth: 1.0)

        let imgH: CGFloat = min(22, size.height - 4)
        let imgW: CGFloat = imgH + 2
        let imgRect = CGRect(x: 4, y: (size.height - imgH) / 2, width: imgW, height: imgH)
        if let seq = MemeGifCache.shared.sequence(named: s.gif),
           let frame = seq.frame(at: time) {
            let clip = Path(roundedRect: imgRect, cornerRadius: 4)
            context.drawLayer { layer in
                layer.clip(to: clip)
                layer.draw(Image(decorative: frame, scale: 1.0), in: imgRect)
            }
            context.stroke(clip, with: .color(s.accent.opacity(0.9)), lineWidth: 1.2)
        }

        let txt = Text(s.caption)
            .font(.system(size: 10, weight: .black, design: .monospaced))
            .foregroundColor(.white)
        context.draw(txt, at: CGPoint(x: 34, y: size.height / 2), anchor: .leading)

        let statTxt = Text(s.badgeText)
            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            .foregroundColor(s.accent)
        context.draw(statTxt, at: CGPoint(x: size.width - 8, y: size.height / 2), anchor: .trailing)
    }

    private func drawFlames(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let flames = 38
        let fw = size.width / CGFloat(flames)
        for i in 0..<flames {
            let s = Double(i) * 1.9
            let flicker = (sin(time * 8.5 + s) * 0.5 + 0.5) * 0.6 + (cos(time * 13.0 + s * 2.1) * 0.5 + 0.5) * 0.4
            let fh = max(4, size.height * CGFloat(0.32 + 0.58 * flicker))
            let rect = CGRect(x: CGFloat(i) * fw, y: size.height - fh, width: fw + 1, height: fh)
            let col: Color = flicker > 0.65 ? .yellow : (flicker > 0.35 ? .orange : .red)
            context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(col.opacity(0.55)))
        }
    }

    private func drawMatrixStreaks(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        for i in 0..<28 {
            let speed = 130.0 + Double(i % 5) * 35.0
            let x = CGFloat((time * speed + Double(i) * 43.0).truncatingRemainder(dividingBy: Double(size.width + 40))) - 20
            let y = CGFloat((i * 7) % 22) + 3
            context.fill(Path(CGRect(x: x, y: y, width: 16, height: 2.2)), with: .color(.green.opacity(0.52)))
        }
    }

    private func drawRain(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = 36
        for i in 0..<count {
            let seed = Double(i) * 1.73
            let x = (CGFloat(i) + 0.5) / CGFloat(count) * size.width + CGFloat(sin(seed * 3.1) * 4.0)
            let y = CGFloat((time * 48.0 + seed * 11.0).truncatingRemainder(dividingBy: Double(size.height)))
            context.fill(Path(CGRect(x: x, y: y, width: 1.8, height: 6.0)), with: .color(.cyan.opacity(0.60)))
        }
    }

    private func drawChillWave(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        var wave1 = Path()
        var wave2 = Path()
        let steps = Int(size.width / 4)
        for i in 0...steps {
            let x = CGFloat(i) * 4
            let y1 = size.height / 2 + CGFloat(sin(Double(x) * 0.03 + time * 2.2)) * 6.5
            let y2 = size.height / 2 + CGFloat(cos(Double(x) * 0.025 - time * 1.7)) * 5.0
            if i == 0 {
                wave1.move(to: CGPoint(x: x, y: y1))
                wave2.move(to: CGPoint(x: x, y: y2))
            } else {
                wave1.addLine(to: CGPoint(x: x, y: y1))
                wave2.addLine(to: CGPoint(x: x, y: y2))
            }
        }
        context.stroke(wave1, with: .color(.yellow.opacity(0.45)), lineWidth: 2.2)
        context.stroke(wave2, with: .color(.pink.opacity(0.38)), lineWidth: 1.8)
    }

    private func drawStonksChart(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        var line = Path()
        let steps = 22
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let x = t * size.width
            let jitter = CGFloat(sin(Double(i) * 1.9 + time * 4.0)) * 2.5
            let y = size.height - 4 - t * (size.height - 8) + jitter
            if i == 0 { line.move(to: CGPoint(x: x, y: y)) }
            else { line.addLine(to: CGPoint(x: x, y: y)) }
        }
        context.stroke(line, with: .color(.mint.opacity(0.7)), lineWidth: 2.2)
    }

    private func drawPanicPulse(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let pulse = (sin(time * 9.0) * 0.5 + 0.5)
        let bars = 18
        let bw = size.width / CGFloat(bars)
        for i in 0..<bars {
            if (i + Int(time * 6)) % 2 == 0 {
                let r = CGRect(x: CGFloat(i) * bw, y: 0, width: bw * 0.6, height: size.height)
                context.fill(Path(r), with: .color(.red.opacity(0.18 + pulse * 0.28)))
            }
        }
    }

    private func drawBonkStars(context: inout GraphicsContext, size: CGSize, time: TimeInterval, color: Color) {
        for i in 0..<18 {
            let x = (CGFloat(i) + 0.5) / 18.0 * size.width
            let y = size.height / 2 + CGFloat(sin(time * 4.5 + Double(i) * 1.3)) * 8.0
            let r: CGFloat = 2.2 + CGFloat(abs(cos(time * 3 + Double(i)))) * 1.8
            context.fill(Path(ellipseIn: CGRect(x: x - r / 2, y: y - r / 2, width: r, height: r)), with: .color(color.opacity(0.55)))
        }
    }

    private func drawChadRays(context: inout GraphicsContext, size: CGSize, time: TimeInterval) {
        let count = 14
        for i in 0..<count {
            let x = CGFloat((time * 70 + Double(i) * 42).truncatingRemainder(dividingBy: Double(size.width + 30))) - 15
            var ray = Path()
            ray.move(to: CGPoint(x: x, y: size.height))
            ray.addLine(to: CGPoint(x: x + 16, y: 0))
            context.stroke(ray, with: .color(.white.opacity(0.28)), lineWidth: 2.5)
        }
    }
}
