import Foundation

struct PulseBarSettings: Codable {
    var weatherCity: String = ""
    var pair1First: String = "BYN"
    var pair1Second: String = "USD"
    var pair2First: String = "BYN"
    var pair2Second: String = "EUR"
    var fontPreset: String = PulseFontPreset.jetbrains.rawValue
    var themePreset: String = PulseThemePreset.neon.rawValue
    var screensaverEffect: String = ScreensaverEffect.plasmaWave.rawValue
    var feedbackMode: String = PulseFeedbackMode.hapticOnly.rawValue
    var enabledModes: [String] = []

    init(
        weatherCity: String = "",
        pair1First: String = "BYN",
        pair1Second: String = "USD",
        pair2First: String = "BYN",
        pair2Second: String = "EUR",
        fontPreset: String = PulseFontPreset.jetbrains.rawValue,
        themePreset: String = PulseThemePreset.neon.rawValue,
        screensaverEffect: String = ScreensaverEffect.plasmaWave.rawValue,
        feedbackMode: String = PulseFeedbackMode.hapticOnly.rawValue,
        enabledModes: [String] = []
    ) {
        self.weatherCity = weatherCity
        self.pair1First = pair1First
        self.pair1Second = pair1Second
        self.pair2First = pair2First
        self.pair2Second = pair2Second
        self.fontPreset = fontPreset
        self.themePreset = themePreset
        self.screensaverEffect = screensaverEffect
        self.feedbackMode = feedbackMode
        self.enabledModes = enabledModes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weatherCity = try c.decodeIfPresent(String.self, forKey: .weatherCity) ?? ""
        pair1First = try c.decodeIfPresent(String.self, forKey: .pair1First) ?? "BYN"
        pair1Second = try c.decodeIfPresent(String.self, forKey: .pair1Second) ?? "USD"
        pair2First = try c.decodeIfPresent(String.self, forKey: .pair2First) ?? "BYN"
        pair2Second = try c.decodeIfPresent(String.self, forKey: .pair2Second) ?? "EUR"
        fontPreset = try c.decodeIfPresent(String.self, forKey: .fontPreset) ?? PulseFontPreset.jetbrains.rawValue
        themePreset = try c.decodeIfPresent(String.self, forKey: .themePreset) ?? PulseThemePreset.neon.rawValue
        screensaverEffect = try c.decodeIfPresent(String.self, forKey: .screensaverEffect) ?? ScreensaverEffect.plasmaWave.rawValue
        feedbackMode = try c.decodeIfPresent(String.self, forKey: .feedbackMode) ?? PulseFeedbackMode.hapticOnly.rawValue
        enabledModes = try c.decodeIfPresent([String].self, forKey: .enabledModes) ?? []
    }
}

struct WeatherFinanceSnapshot {
    var weatherIcon: String = "☁️"
    var tempText: String = "--°"
    var rate1Text: String = "--"
    var rate2Text: String = ""
    var hasWeather: Bool = false
    var hasRates: Bool = false

    var combinedRatesText: String {
        if rate2Text.isEmpty {
            return rate1Text
        }
        return "\(rate1Text) · \(rate2Text)"
    }
}

final class WeatherFinanceService {
    static let supportedCurrencies = ["BYN", "RUB", "USD", "EUR", "KZT", "UAH", "PLN", "GBP", "TRY", "CNY"]
    static let optionalCurrencies = ["Нет"] + supportedCurrencies

    static let settingsURL: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/pulsebar/settings.json")
    }()

    private let queue = DispatchQueue(label: "com.pulsebar.weatherfinance", qos: .utility)
    private var lastFetch: Date = .distantPast
    private var cached = WeatherFinanceSnapshot()

    init() {
        ensureDefaultSettings()
    }

    func loadSettings() -> PulseBarSettings {
        guard
            let data = try? Data(contentsOf: Self.settingsURL),
            let decoded = try? JSONDecoder().decode(PulseBarSettings.self, from: data)
        else {
            return PulseBarSettings()
        }
        return decoded
    }

    func saveSettings(_ settings: PulseBarSettings) {
        let dir = Self.settingsURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var clean = settings
        clean.weatherCity = settings.weatherCity.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.pair1First.isEmpty { clean.pair1First = "BYN" }
        if clean.pair1Second.isEmpty { clean.pair1Second = "USD" }
        if clean.pair2First.isEmpty { clean.pair2First = "Нет" }
        if clean.pair2Second.isEmpty { clean.pair2Second = "EUR" }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        if let data = try? encoder.encode(clean) {
            try? data.write(to: Self.settingsURL)
        }
        lastFetch = .distantPast
    }

    func fetchIfNeeded(force: Bool = false, completion: @escaping (WeatherFinanceSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            if !force && now.timeIntervalSince(self.lastFetch) < 180 && (self.cached.hasWeather || self.cached.hasRates) {
                let snap = self.cached
                DispatchQueue.main.async { completion(snap) }
                return
            }
            self.lastFetch = now

            let settings = self.loadSettings()
            let group = DispatchGroup()

            group.enter()
            self.fetchWeatherWttr(city: settings.weatherCity) { icon, temp in
                if let icon = icon, let temp = temp {
                    self.cached.weatherIcon = icon
                    self.cached.tempText = temp
                    self.cached.hasWeather = true
                }
                group.leave()
            }

            group.enter()
            self.fetchHowMuchFirstInOneSecond(first: settings.pair1First, second: settings.pair1Second) { rateText in
                if let rateText = rateText {
                    self.cached.rate1Text = rateText
                    self.cached.hasRates = true
                }
                group.leave()
            }

            if settings.pair2First != "Нет" && settings.pair2Second != "Нет" {
                group.enter()
                self.fetchHowMuchFirstInOneSecond(first: settings.pair2First, second: settings.pair2Second) { rateText in
                    self.cached.rate2Text = rateText ?? ""
                    group.leave()
                }
            } else {
                self.cached.rate2Text = ""
            }

            group.notify(queue: .main) {
                completion(self.cached)
            }
        }
    }

    private func ensureDefaultSettings() {
        let dir = Self.settingsURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard !FileManager.default.fileExists(atPath: Self.settingsURL.path) else { return }
        saveSettings(PulseBarSettings())
    }

    private func fetchWeatherWttr(city: String, completion: @escaping (String?, String?) -> Void) {
        let cleanCity = city.trimmingCharacters(in: .whitespacesAndNewlines)
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "wttr.in"
        comps.path = cleanCity.isEmpty ? "/" : "/\(cleanCity)"
        comps.queryItems = [URLQueryItem(name: "format", value: "%c|%t")]

        guard let url = comps.url else {
            completion(nil, nil)
            return
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 10
        req.setValue("curl/8.0", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard
                let data = data,
                let raw = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
                raw.contains("|")
            else {
                completion(nil, nil)
                return
            }
            let parts = raw.components(separatedBy: "|")
            guard parts.count >= 2 else {
                completion(nil, nil)
                return
            }
            let icon = parts[0].trimmingCharacters(in: .whitespaces)
            let temp = parts[1].trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "+", with: "")
            completion(icon.isEmpty ? "🌡" : icon, temp)
        }.resume()
    }

    /// Returns how many units of `first` currency equal 1 unit of `second` currency (e.g. 1 USD = 3.03 BYN -> "3.03Br/$")
    private func fetchHowMuchFirstInOneSecond(first: String, second: String, completion: @escaping (String?) -> Void) {
        let f = first.uppercased()
        let s = second.uppercased()
        guard let url = URL(string: "https://open.er-api.com/v6/latest/\(s)") else {
            completion(nil)
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6

        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let rates = json["rates"] as? [String: Any],
                let val = rates[f] as? Double
            else {
                completion(nil)
                return
            }
            let firstSym = Self.symbol(for: f)
            let secondSym = Self.symbol(for: s)
            if val < 10 {
                completion(String(format: "%.2f%@/%@", val, firstSym, secondSym))
            } else {
                completion(String(format: "%.1f%@/%@", val, firstSym, secondSym))
            }
        }.resume()
    }

    private static func symbol(for code: String) -> String {
        switch code.uppercased() {
        case "USD": return "$"
        case "RUB": return "₽"
        case "BYN": return "Br"
        case "EUR": return "€"
        case "GBP": return "£"
        case "KZT": return "₸"
        case "UAH": return "₴"
        case "PLN": return "zł"
        case "TRY": return "₺"
        case "CNY": return "¥"
        default: return code.uppercased()
        }
    }
}
