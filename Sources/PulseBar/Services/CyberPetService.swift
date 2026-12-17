import AppKit
import Foundation

enum CyberPetSkin: Int, CaseIterable {
    case cat = 0
    case frog = 1
    case duck = 2
    case ghost = 3
    case alien = 4

    var title: String {
        switch self {
        case .cat: return "CAT"
        case .frog: return "FROG"
        case .duck: return "DUCK"
        case .ghost: return "GHST"
        case .alien: return "ALN"
        }
    }
}

final class CyberPetService: ObservableObject {
    private static let totalTapsKey = "pulsebar.pet.totalTaps"
    private static let moodKey = "pulsebar.pet.mood"
    private static let lastMoodDecayKey = "pulsebar.pet.lastMoodDecayTime"

    @Published var totalTaps: Int
    @Published var mood: Double
    @Published var activeLeftPaw: Bool = true
    @Published var lastKeyTapTime: TimeInterval = 0
    @Published var lastKeyNormalizedX: CGFloat = 0.5
    @Published var lastKeySparkTime: TimeInterval = 0
    @Published var isPurring: Bool = false
    @Published var lastPetTime: TimeInterval = 0
    @Published var lastFeedTime: TimeInterval = 0
    @Published var feedSnackEmoji: String = "🐟"
    @Published var petNormalizedX: CGFloat = 0.5

    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var lastPurrHaptic: TimeInterval = 0
    private var lastMoodDecayTime: TimeInterval
    private var purrLockUntil: TimeInterval = 0
    private var purrEndWorkItem: DispatchWorkItem?
    private var pendingSaveWorkItem: DispatchWorkItem?
    private var lastDefaultsSaveTime: TimeInterval = 0
    private var moodTimer: Timer?

    init() {
        self.totalTaps = UserDefaults.standard.integer(forKey: Self.totalTapsKey)
        if let savedMood = UserDefaults.standard.object(forKey: Self.moodKey) as? Double {
            self.mood = min(100, max(0, savedMood))
        } else {
            self.mood = 80
        }
        let now = Date.timeIntervalSinceReferenceDate
        if let savedDecay = UserDefaults.standard.object(forKey: Self.lastMoodDecayKey) as? TimeInterval, savedDecay > 0 {
            self.lastMoodDecayTime = savedDecay
        } else {
            self.lastMoodDecayTime = now
            UserDefaults.standard.set(now, forKey: Self.lastMoodDecayKey)
        }
        decayMoodIfNeeded()
    }

    func startMonitoring() {
        if globalKeyMonitor == nil {
            globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let code = event.keyCode
                DispatchQueue.main.async {
                    self?.registerKeyTap(keyCode: code)
                }
            }
        }
        if localKeyMonitor == nil {
            localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.registerKeyTap(keyCode: event.keyCode)
                return event
            }
        }
        decayMoodIfNeeded()
        if moodTimer == nil {
            moodTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
                self?.decayMoodIfNeeded()
            }
        }
    }

    func stopMonitoring() {
        if let m = globalKeyMonitor {
            NSEvent.removeMonitor(m)
            globalKeyMonitor = nil
        }
        if let m = localKeyMonitor {
            NSEvent.removeMonitor(m)
            localKeyMonitor = nil
        }
        moodTimer?.invalidate()
        moodTimer = nil
        purrEndWorkItem?.cancel()
        isPurring = false
        flushDefaultsSave()
    }

    func decayMoodIfNeeded() {
        let now = Date.timeIntervalSinceReferenceDate
        let elapsed = now - lastMoodDecayTime
        guard elapsed >= 30 else { return }
        let steps = Int(elapsed / 30.0)
        lastMoodDecayTime += Double(steps) * 30.0
        let updated = max(0, mood - Double(steps))
        if updated != mood {
            mood = updated
        }
        scheduleDefaultsSave()
    }

    private func scheduleDefaultsSave(immediate: Bool = false) {
        let now = Date.timeIntervalSinceReferenceDate
        if immediate || (now - lastDefaultsSaveTime >= 2.5) {
            flushDefaultsSave()
            return
        }
        pendingSaveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.flushDefaultsSave()
        }
        pendingSaveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: item)
    }

    private func flushDefaultsSave() {
        pendingSaveWorkItem?.cancel()
        pendingSaveWorkItem = nil
        lastDefaultsSaveTime = Date.timeIntervalSinceReferenceDate
        let defaults = UserDefaults.standard
        defaults.set(totalTaps, forKey: Self.totalTapsKey)
        defaults.set(mood, forKey: Self.moodKey)
        defaults.set(lastMoodDecayTime, forKey: Self.lastMoodDecayKey)
    }

    private func registerKeyTap(keyCode: UInt16) {
        totalTaps += 1
        activeLeftPaw.toggle()
        let now = Date.timeIntervalSinceReferenceDate
        lastKeyTapTime = now
        lastKeyNormalizedX = Self.normalizedX(forKeyCode: keyCode)
        lastKeySparkTime = now
        scheduleDefaultsSave()
    }

    static func normalizedX(forKeyCode keyCode: UInt16) -> CGFloat {
        switch keyCode {
        case 53, 50, 48, 57, 56, 59, 58, 55, 18, 12, 0, 6:
            return 0.08 // Esc, `, Tab, Caps, Shift, 1, Q, A, Z
        case 19, 13, 1, 7:
            return 0.16 // 2, W, S, X
        case 20, 14, 2, 8:
            return 0.24 // 3, E, D, C
        case 21, 15, 3, 9:
            return 0.32 // 4, R, F, V
        case 23, 17, 5, 11:
            return 0.40 // 5, T, G, B
        case 22, 16, 4, 45, 49:
            return 0.48 // 6, Y, H, N, Space
        case 26, 32, 38, 46:
            return 0.56 // 7, U, J, M
        case 28, 34, 40, 43:
            return 0.64 // 8, I, K, ,
        case 25, 31, 37, 47:
            return 0.72 // 9, O, L, .
        case 29, 35, 41, 44:
            return 0.80 // 0, P, ;, /
        case 27, 24, 33, 30, 39, 42, 36, 51, 117, 60, 54, 61, 123, 124, 125, 126:
            return 0.90 // -, =, [, ], ', \, Return, Backspace, Arrows
        default:
            return 0.12 + CGFloat(keyCode % 13) / 12.0 * 0.76
        }
    }

    func boostMood(_ delta: Double) {
        let updated = min(100, max(0, mood + delta))
        if updated != mood {
            mood = updated
            scheduleDefaultsSave()
        }
    }

    func feed(atNormalizedX normalizedX: CGFloat, snack: String? = nil) {
        let now = Date.timeIntervalSinceReferenceDate
        petNormalizedX = min(0.92, max(0.08, normalizedX))
        lastFeedTime = now
        feedSnackEmoji = snack ?? (feedSnackEmoji == "🐟" ? "🍪" : "🐟")
        mood = min(100, mood + 25)
        lastMoodDecayTime = now
        scheduleDefaultsSave(immediate: true)

        lastPetTime = now
        isPurring = true
        purrLockUntil = now + 0.65
        PulseFeedbackService.shared.playPurr()

        purrEndWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.isPurring = false
        }
        purrEndWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: item)
    }

    func handlePetting(normalizedX: CGFloat) {
        let now = Date.timeIntervalSinceReferenceDate
        petNormalizedX = min(0.92, max(0.08, normalizedX))
        lastPetTime = now
        if !isPurring {
            isPurring = true
        }

        if now - lastPurrHaptic >= 0.055 {
            lastPurrHaptic = now
            PulseFeedbackService.shared.playPurr()
            let boosted = min(100, mood + 0.4)
            if boosted != mood {
                mood = boosted
                scheduleDefaultsSave()
            }
        }

        let targetEnd = max(now + 0.35, purrLockUntil)
        let delay = max(0.05, targetEnd - now)
        purrEndWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.isPurring = false
        }
        purrEndWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    deinit {
        stopMonitoring()
    }
}
