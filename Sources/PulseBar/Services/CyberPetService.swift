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

    @Published var totalTaps: Int
    @Published var mood: Double
    @Published var activeLeftPaw: Bool = true
    @Published var lastKeyTapTime: TimeInterval = 0
    @Published var isPurring: Bool = false
    @Published var lastPetTime: TimeInterval = 0
    @Published var lastFeedTime: TimeInterval = 0
    @Published var feedSnackEmoji: String = "🐟"
    @Published var petNormalizedX: CGFloat = 0.5

    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var lastPurrHaptic: TimeInterval = 0
    private var lastMoodDecayTime: TimeInterval = Date.timeIntervalSinceReferenceDate
    private var purrEndWorkItem: DispatchWorkItem?
    private var moodTimer: Timer?

    init() {
        self.totalTaps = UserDefaults.standard.integer(forKey: Self.totalTapsKey)
        if let savedMood = UserDefaults.standard.object(forKey: Self.moodKey) as? Double {
            self.mood = min(100, max(0, savedMood))
        } else {
            self.mood = 80
        }
    }

    func startMonitoring() {
        guard globalKeyMonitor == nil else { return }
        globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
            DispatchQueue.main.async {
                self?.registerKeyTap()
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.registerKeyTap()
            return event
        }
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
    }

    private func decayMoodIfNeeded() {
        let now = Date.timeIntervalSinceReferenceDate
        let elapsed = now - lastMoodDecayTime
        guard elapsed >= 30 else { return }
        lastMoodDecayTime = now
        let updated = max(0, mood - 1.0)
        if updated != mood {
            mood = updated
            UserDefaults.standard.set(mood, forKey: Self.moodKey)
        }
    }

    private func registerKeyTap() {
        totalTaps += 1
        UserDefaults.standard.set(totalTaps, forKey: Self.totalTapsKey)
        activeLeftPaw.toggle()
        lastKeyTapTime = Date.timeIntervalSinceReferenceDate
    }

    func feed(atNormalizedX normalizedX: CGFloat, snack: String? = nil) {
        let now = Date.timeIntervalSinceReferenceDate
        petNormalizedX = min(0.92, max(0.08, normalizedX))
        lastFeedTime = now
        feedSnackEmoji = snack ?? (feedSnackEmoji == "🐟" ? "🍪" : "🐟")
        mood = min(100, mood + 25)
        UserDefaults.standard.set(mood, forKey: Self.moodKey)
        lastMoodDecayTime = now

        lastPetTime = now
        isPurring = true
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
                UserDefaults.standard.set(mood, forKey: Self.moodKey)
            }
        }

        purrEndWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.isPurring = false
        }
        purrEndWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    deinit {
        stopMonitoring()
    }
}
