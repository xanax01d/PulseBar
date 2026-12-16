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
    var launchAtLogin: Bool = false
    var idleSaverTimeout: Double = 30.0
    var rtaPeakHold: Bool = true
    var preferredTerminal: String = "Terminal"
    var memeSFW: Bool = false
    var globalHotKeyEnabled: Bool = true
    var voiceDuckingEnabled: Bool = false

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
        enabledModes: [String] = [],
        launchAtLogin: Bool = false,
        idleSaverTimeout: Double = 30.0,
        rtaPeakHold: Bool = true,
        preferredTerminal: String = "Terminal",
        memeSFW: Bool = false,
        globalHotKeyEnabled: Bool = true,
        voiceDuckingEnabled: Bool = false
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
        self.launchAtLogin = launchAtLogin
        self.idleSaverTimeout = idleSaverTimeout
        self.rtaPeakHold = rtaPeakHold
        self.preferredTerminal = preferredTerminal
        self.memeSFW = memeSFW
        self.globalHotKeyEnabled = globalHotKeyEnabled
        self.voiceDuckingEnabled = voiceDuckingEnabled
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
        launchAtLogin = try c.decodeIfPresent(Bool.self, forKey: .launchAtLogin) ?? false
        idleSaverTimeout = try c.decodeIfPresent(Double.self, forKey: .idleSaverTimeout) ?? 30.0
        rtaPeakHold = try c.decodeIfPresent(Bool.self, forKey: .rtaPeakHold) ?? true
        preferredTerminal = try c.decodeIfPresent(String.self, forKey: .preferredTerminal) ?? "Terminal"
        memeSFW = try c.decodeIfPresent(Bool.self, forKey: .memeSFW) ?? false
        globalHotKeyEnabled = try c.decodeIfPresent(Bool.self, forKey: .globalHotKeyEnabled) ?? true
        voiceDuckingEnabled = try c.decodeIfPresent(Bool.self, forKey: .voiceDuckingEnabled) ?? false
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
    static let cryptoCurrencies: Set<String> = ["BTC", "ETH", "TON"]
    static let supportedCurrencies = ["BYN", "RUB", "USD", "EUR", "KZT", "UAH", "PLN", "GBP", "TRY", "CNY", "BTC", "ETH", "TON"]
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
            if !force && now.timeIntervalSince(self.lastFetch) < 180 && self.cached.hasWeather && self.cached.hasRates {
                let snap = self.cached
                DispatchQueue.main.async { completion(snap) }
                return
            }

            let settings = self.loadSettings()
            let group = DispatchGroup()
            var weatherOK = false
            var ratesOK = false

            group.enter()
            self.fetchWeatherWttr(city: settings.weatherCity) { icon, temp in
                if let icon = icon, let temp = temp {
                    self.cached.weatherIcon = icon
                    self.cached.tempText = temp
                    self.cached.hasWeather = true
                    weatherOK = true
                }
                group.leave()
            }

            group.enter()
            self.fetchHowMuchFirstInOneSecond(first: settings.pair1First, second: settings.pair1Second) { rateText in
                if let rateText = rateText {
                    self.cached.rate1Text = rateText
                    self.cached.hasRates = true
                    ratesOK = true
                }
                group.leave()
            }

            if settings.pair2First != "Нет" && settings.pair2Second != "Нет" {
                group.enter()
                self.fetchHowMuchFirstInOneSecond(first: settings.pair2First, second: settings.pair2Second) { rateText in
                    if let rateText = rateText {
                        self.cached.rate2Text = rateText
                    }
                    group.leave()
                }
            } else {
                self.cached.rate2Text = ""
            }

            group.notify(queue: self.queue) {
                if weatherOK && ratesOK {
                    self.lastFetch = Date()
                } else {
                    self.lastFetch = .distantPast
                }
                let snap = self.cached
                DispatchQueue.main.async {
                    completion(snap)
                }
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

        if f == s {
            completion(Self.formatRate(1.0, first: f, second: s))
            return
        }

        let fIsCrypto = Self.cryptoCurrencies.contains(f)
        let sIsCrypto = Self.cryptoCurrencies.contains(s)

        if fIsCrypto || sIsCrypto {
            fetchCryptoRate(first: f, second: s, completion: completion)
            return
        }

        fetchFiatRate(first: f, second: s) { val in
            guard let val = val else {
                completion(nil)
                return
            }
            completion(Self.formatRate(val, first: f, second: s))
        }
    }

    private func fetchFiatRate(first: String, second: String, completion: @escaping (Double?) -> Void) {
        guard let url = URL(string: "https://open.er-api.com/v6/latest/\(second)") else {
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
                let val = rates[first] as? Double
            else {
                completion(nil)
                return
            }
            completion(val)
        }.resume()
    }

    private func fetchCryptoRate(first: String, second: String, completion: @escaping (String?) -> Void) {
        // Compute USD price of both sides, then divide: firstInOneSecond = usdPerSecond / usdPerFirst
        let group = DispatchGroup()
        var usdPerFirst: Double?
        var usdPerSecond: Double?

        group.enter()
        fetchUSDValue(of: first) { val in
            usdPerFirst = val
            group.leave()
        }

        group.enter()
        fetchUSDValue(of: second) { val in
            usdPerSecond = val
            group.leave()
        }

        group.notify(queue: queue) {
            guard let u1 = usdPerFirst, let u2 = usdPerSecond, u1 > 0 else {
                completion(nil)
                return
            }
            let ratio = u2 / u1
            completion(Self.formatRate(ratio, first: first, second: second))
        }
    }

    private func fetchUSDValue(of code: String, completion: @escaping (Double?) -> Void) {
        let upper = code.uppercased()
        if upper == "USD" {
            completion(1.0)
            return
        }
        if Self.cryptoCurrencies.contains(upper) {
            fetchCryptoUSDPrice(symbol: upper, completion: completion)
            return
        }
        // Fiat: 1 unit in USD = 1 / (fiat per 1 USD)
        fetchFiatRate(first: upper, second: "USD") { fiatPerUSD in
            guard let fiatPerUSD = fiatPerUSD, fiatPerUSD > 0 else {
                completion(nil)
                return
            }
            completion(1.0 / fiatPerUSD)
        }
    }

    private func fetchCryptoUSDPrice(symbol: String, completion: @escaping (Double?) -> Void) {
        let coinGeckoID: String
        switch symbol.uppercased() {
        case "BTC": coinGeckoID = "bitcoin"
        case "ETH": coinGeckoID = "ethereum"
        case "TON": coinGeckoID = "the-open-network"
        default:
            completion(nil)
            return
        }

        if let url = URL(string: "https://api.coingecko.com/api/v3/simple/price?ids=\(coinGeckoID)&vs_currencies=usd") {
            var req = URLRequest(url: url)
            req.timeoutInterval = 6
            URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
                if let data = data,
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let entry = json[coinGeckoID] as? [String: Any],
                   let usd = entry["usd"] as? Double,
                   usd > 0 {
                    completion(usd)
                    return
                }
                self?.fetchBinanceUSDPrice(symbol: symbol, completion: completion)
            }.resume()
        } else {
            fetchBinanceUSDPrice(symbol: symbol, completion: completion)
        }
    }

    private func fetchBinanceUSDPrice(symbol: String, completion: @escaping (Double?) -> Void) {
        let pair = "\(symbol.uppercased())USDT"
        guard let url = URL(string: "https://api.binance.com/api/v3/ticker/price?symbol=\(pair)") else {
            completion(nil)
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let priceStr = json["price"] as? String,
                  let price = Double(priceStr),
                  price > 0 else {
                completion(nil)
                return
            }
            completion(price)
        }.resume()
    }

    private static func formatRate(_ val: Double, first: String, second: String) -> String {
        let firstSym = symbol(for: first)
        let secondSym = symbol(for: second)
        if val >= 1000 {
            return String(format: "%.0f%@/%@", val, firstSym, secondSym)
        } else if val >= 10 {
            return String(format: "%.1f%@/%@", val, firstSym, secondSym)
        } else if val >= 1 {
            return String(format: "%.2f%@/%@", val, firstSym, secondSym)
        } else {
            return String(format: "%.4f%@/%@", val, firstSym, secondSym)
        }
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
