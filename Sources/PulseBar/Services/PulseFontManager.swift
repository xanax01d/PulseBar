import CoreText
import Foundation
import SwiftUI

enum PulseFontPreset: String, CaseIterable, Codable {
    case jetbrains = "JetBrains Mono"
    case din = "DIN Alternate"
    case sfMono = "SF Mono"
    case sfRounded = "SF Rounded"
}

final class PulseFontManager: ObservableObject {
    static let shared = PulseFontManager()

    @Published var currentPreset: PulseFontPreset = .jetbrains

    private init() {
        registerBundledFonts()
    }

    func registerBundledFonts() {
        guard let fontsDir = Bundle.main.resourceURL?.appendingPathComponent("Fonts"),
              let files = try? FileManager.default.contentsOfDirectory(at: fontsDir, includingPropertiesForKeys: nil) else {
            return
        }
        for url in files where url.pathExtension.lowercased() == "ttf" {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    func font(size: CGFloat, bold: Bool = false) -> Font {
        switch currentPreset {
        case .jetbrains:
            let name = bold ? "JetBrainsMono-Bold" : "JetBrainsMono-Medium"
            return .custom(name, size: size)
        case .din:
            return .custom("DINAlternate-Bold", size: size)
        case .sfMono:
            return .system(size: size, weight: bold ? .bold : .medium, design: .monospaced)
        case .sfRounded:
            return .system(size: size, weight: bold ? .bold : .semibold, design: .rounded)
        }
    }
}
