import AppKit
import SwiftUI

enum PulseMode: String, CaseIterable, Identifiable {
    case hud = "HUD"
    case power = "PWR"
    case music = "MUS"
    case bluetooth = "BT"
    case mixer = "MIX"
    case vpn = "VPN"
    case servers = "SRV"
    case notifications = "NTF"
    case apps = "APP"
    case disk = "DSK"
    case downloads = "DL"
    case visualizer = "VIS"
    case pet = "PET"
    case git = "GIT"
    case meme = "MEME"
    case lava = "LAVA"
    case stick = "STCK"
    case sleep = "SLP"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .hud: return "cpu"
        case .power: return "bolt.fill"
        case .music: return "music.note"
        case .bluetooth: return "airpodspro"
        case .mixer: return "slider.horizontal.3"
        case .vpn: return "lock.shield"
        case .servers: return "server.rack"
        case .notifications: return "bell.badge"
        case .apps: return "square.grid.2x2"
        case .disk: return "internaldrive"
        case .downloads: return "arrow.down.circle"
        case .visualizer: return "waveform"
        case .pet: return "pawprint.fill"
        case .git: return "arrow.triangle.branch"
        case .meme: return "face.smiling.fill"
        case .lava: return "drop.fill"
        case .stick: return "figure.walk"
        case .sleep: return "moon.zzz"
        }
    }

    var accent: Color {
        switch self {
        case .hud: return .cyan
        case .power: return .orange
        case .music: return .green
        case .bluetooth: return .blue
        case .mixer: return .purple
        case .vpn: return .mint
        case .servers: return .teal
        case .notifications: return .red
        case .apps: return .yellow
        case .disk: return .indigo
        case .downloads: return .green
        case .visualizer: return .pink
        case .pet: return .mint
        case .git: return .orange
        case .meme: return .yellow
        case .lava: return .pink
        case .stick: return .cyan
        case .sleep: return .indigo
        }
    }
}

final class ContextEngine: ObservableObject {
    @Published var currentMode: PulseMode = {
        if let raw = UserDefaults.standard.string(forKey: "pulsebar.lastMode"),
           let saved = PulseMode(rawValue: raw) {
            return saved
        }
        return .hud
    }()
    @Published var autoMorphEnabled: Bool = {
        if UserDefaults.standard.object(forKey: "pulsebar.autoMorph") == nil { return true }
        return UserDefaults.standard.bool(forKey: "pulsebar.autoMorph")
    }() {
        didSet {
            UserDefaults.standard.set(autoMorphEnabled, forKey: "pulsebar.autoMorph")
        }
    }
    @Published var activeAppName: String = "macOS"
    @Published var activeBundleID: String = ""

    private var manualOverride: Bool = false
    private var thermalTriggered: Bool = false

    private let powerHeavyKeywords = [
        "steam", "dota", "cs2", "minecraft", "blender", "obs",
        "premiere", "finalcut", "davinci", "logic", "activitymonitor",
        "parallels", "vmware", "utm"
    ]

    private let musicKeywords = ["spotify", "com.apple.music", "yandex.music", "yandex music", "яндекс музыка"]

    private let mixerCallKeywords = [
        "discord", "zoom", "facetime", "teams", "meet"
    ]

    private let appExtensionKeywords = [
        "chrome", "safari", "arc", "firefox", "brave", "yandex",
        "terminal", "iterm", "warp", "kitty", "alacritty",
        "xcode", "vscode", "cursor", "antigravity", "zed", "jetbrains",
        "finder", "telegram", "slack"
    ]

    func handleFrontAppChanged(name: String, bundleID: String) {
        activeAppName = name
        activeBundleID = bundleID
        guard autoMorphEnabled else { return }

        let target = "\(name.lowercased()) \(bundleID.lowercased())"
        if musicKeywords.contains(where: { target.contains($0) }) {
            manualOverride = false
            switchMode(to: .music)
        } else if mixerCallKeywords.contains(where: { target.contains($0) }) {
            manualOverride = false
            switchMode(to: .mixer)
        } else if powerHeavyKeywords.contains(where: { target.contains($0) }) {
            manualOverride = false
            switchMode(to: .power)
        } else if appExtensionKeywords.contains(where: { target.contains($0) }) {
            manualOverride = false
            switchMode(to: .apps)
        }
    }

    func evaluateTelemetry(cpuTemp: Double, watts: Double, fanRPM: Int) {
        guard autoMorphEnabled, !manualOverride else { return }
        let thermalHot = cpuTemp >= 92.0 || fanRPM >= 4800 || watts <= -38.0
        if thermalHot && !thermalTriggered {
            thermalTriggered = true
            switchMode(to: .power)
        } else if (cpuTemp <= 0 || cpuTemp < 82.0) && fanRPM < 3800 && watts > -28.0 {
            thermalTriggered = false
        }
    }

    func selectManualMode(_ mode: PulseMode) {
        manualOverride = true
        switchMode(to: mode)
    }

    func cycleMode(forward: Bool) {
        manualOverride = true
        let all = PulseThemeManager.shared.visibleModes
        guard let idx = all.firstIndex(of: currentMode) else {
            if let first = all.first { switchMode(to: first) }
            return
        }
        let nextIdx = forward
            ? (idx + 1) % all.count
            : (idx - 1 + all.count) % all.count
        switchMode(to: all[nextIdx])
    }

    private func switchMode(to mode: PulseMode) {
        guard currentMode != mode else { return }
        currentMode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: "pulsebar.lastMode")
    }
}
