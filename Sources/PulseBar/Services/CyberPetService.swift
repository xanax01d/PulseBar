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
    @Published var totalTaps: Int = 0
    @Published var activeLeftPaw: Bool = true
    @Published var lastKeyTapTime: TimeInterval = 0
    @Published var isPurring: Bool = false
    @Published var lastPetTime: TimeInterval = 0
    @Published var petNormalizedX: CGFloat = 0.5
    var walkX: CGFloat = 0.5
    var walkDir: CGFloat = 1.0
    var lastWalkTime: TimeInterval = 0

    private var globalKeyMonitor: Any?
    private var localKeyMonitor: Any?
    private var lastPurrHaptic: TimeInterval = 0
    private var purrEndWorkItem: DispatchWorkItem?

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
        purrEndWorkItem?.cancel()
        isPurring = false
    }

    private func registerKeyTap() {
        totalTaps += 1
        activeLeftPaw.toggle()
        lastKeyTapTime = Date.timeIntervalSinceReferenceDate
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
