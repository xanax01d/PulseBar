import Foundation
import SwiftUI

enum PulseThemePreset: String, CaseIterable, Codable {
    case neon = "Neon"
    case matrix = "Matrix Green"
    case amber = "Amber Terminal"
    case monochrome = "Monochrome OLED"
}

final class PulseThemeManager: ObservableObject {
    static let shared = PulseThemeManager()

    @Published var currentTheme: PulseThemePreset = .neon
    @Published var enabledModes: Set<String> = Set(PulseMode.allCases.map { $0.rawValue })

    private init() {}

    func apply(themeRaw: String, enabledList: [String]) {
        if let preset = PulseThemePreset(rawValue: themeRaw) {
            currentTheme = preset
        }
        if !enabledList.isEmpty {
            enabledModes = Set(enabledList)
        }
    }

    func accent(for modeAccent: Color) -> Color {
        switch currentTheme {
        case .neon:
            return modeAccent
        case .matrix:
            return .green
        case .amber:
            return .orange
        case .monochrome:
            return .white
        }
    }

    var visibleModes: [PulseMode] {
        let filtered = PulseMode.allCases.filter { enabledModes.contains($0.rawValue) }
        return filtered.isEmpty ? [.hud] : filtered
    }
}
