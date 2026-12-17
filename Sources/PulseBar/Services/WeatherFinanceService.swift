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
    var keySparkEnabled: Bool = false
    var dayNightPetEnabled: Bool = true
    var autoPauseOnCallEnabled: Bool = false
    var safeVolumeGuardEnabled: Bool = false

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
        voiceDuckingEnabled: Bool = false,
        keySparkEnabled: Bool = false,
        dayNightPetEnabled: Bool = true,
        autoPauseOnCallEnabled: Bool = false,
        safeVolumeGuardEnabled: Bool = false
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
        self.keySparkEnabled = keySparkEnabled
        self.dayNightPetEnabled = dayNightPetEnabled
        self.autoPauseOnCallEnabled = autoPauseOnCallEnabled
        self.safeVolumeGuardEnabled = safeVolumeGuardEnabled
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
        keySparkEnabled = try c.decodeIfPresent(Bool.self, forKey: .keySparkEnabled) ?? false
        dayNightPetEnabled = try c.decodeIfPresent(Bool.self, forKey: .dayNightPetEnabled) ?? true
        autoPauseOnCallEnabled = try c.decodeIfPresent(Bool.self, forKey: .autoPauseOnCallEnabled) ?? false
        safeVolumeGuardEnabled = try c.decodeIfPresent(Bool.self, forKey: .safeVolumeGuardEnabled) ?? false
    }
}

struct HourlyWeatherPoint: Identifiable, Equatable {
    var id: String { hourLabel }
    let hourLabel: String
    let tempC: Int
    let icon: String
    let condition: String
    let precipChance: Int
    let windKmh: Int

    var tempText: String { "\(tempC)°" }
}

struct WeatherFinanceSnapshot {
    var weatherIcon: String = "☁️"
    var tempText: String = "--°"
    var rate1Text: String = "--"
    var rate2Text: String = ""
    var hasWeather: Bool = false
    var hasRates: Bool = false
    var hourlyForecast: [HourlyWeatherPoint] = []

    var combinedRatesText: String {
        if rate2Text.isEmpty {
            return rate1Text
        }
        return "\(rate1Text) · \(rate2Text)"
    }
}

final class WeatherFinanceService: ObservableObject {
    static let cryptoCurrencies: Set<String> = ["BTC", "ETH", "TON"]
    static let supportedCurrencies = ["BYN", "RUB", "USD", "EUR", "KZT", "UAH", "PLN", "GBP", "TRY", "CNY", "BTC", "ETH", "TON"]
    static let optionalCurrencies = ["Нет"] + supportedCurrencies

    private static let lastCurrencyFetchKey = "pulsebar.lastCurrencyFetchDate"

    static let settingsURL: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/pulsebar/settings.json")
    }()

    @Published var hourlyForecast: [HourlyWeatherPoint] = []

    private let queue = DispatchQueue(label: "com.pulsebar.weatherfinance", qos: .utility)
    private var lastFetch: Date = .distantPast
    private var lastCurrencyFetchDate: Date = UserDefaults.standard.object(forKey: WeatherFinanceService.lastCurrencyFetchKey) as? Date ?? .distantPast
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
        lastCurrencyFetchDate = .distantPast
        UserDefaults.standard.removeObject(forKey: Self.lastCurrencyFetchKey)
    }

    func fetchIfNeeded(force: Bool = false, completion: @escaping (WeatherFinanceSnapshot) -> Void) {
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            let needRates = self.shouldRefreshRates(now: now, force: force)
            let needWeather = force || now.timeIntervalSince(self.lastFetch) >= 180 || !self.cached.hasWeather

            if !needWeather && !needRates {
                let snap = self.cached
                DispatchQueue.main.async {
                    self.hourlyForecast = snap.hourlyForecast
                    completion(snap)
                }
                return
            }

            let settings = self.loadSettings()
            let group = DispatchGroup()
            var weatherOK = !needWeather
            var ratesOK = !needRates

            if needWeather {
                group.enter()
                self.fetchWeatherWithFallback(city: settings.weatherCity) { result in
                    if let result = result {
                        self.cached.weatherIcon = result.icon
                        self.cached.tempText = result.tempText
                        self.cached.hourlyForecast = result.hourly
                        self.cached.hasWeather = true
                        weatherOK = true
                    }
                    group.leave()
                }
            }

            if needRates {
                var rate1OK = false
                group.enter()
                self.fetchHowMuchFirstInOneSecond(first: settings.pair1First, second: settings.pair1Second) { rateText in
                    if let rateText = rateText {
                        self.cached.rate1Text = rateText
                        self.cached.hasRates = true
                        rate1OK = true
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
                    if rate1OK {
                        ratesOK = true
                        let fetchTime = Date()
                        self.lastCurrencyFetchDate = fetchTime
                        UserDefaults.standard.set(fetchTime, forKey: Self.lastCurrencyFetchKey)
                    }
                }
            }

            group.notify(queue: self.queue) {
                if weatherOK {
                    self.lastFetch = Date()
                } else {
                    self.lastFetch = .distantPast
                }
                if !ratesOK && !self.cached.hasRates {
                    self.lastCurrencyFetchDate = .distantPast
                }
                let snap = self.cached
                DispatchQueue.main.async {
                    self.hourlyForecast = snap.hourlyForecast
                    completion(snap)
                }
            }
        }
    }

    private func shouldRefreshRates(now: Date, force: Bool) -> Bool {
        if force || !cached.hasRates { return true }
        if !Calendar.current.isDate(lastCurrencyFetchDate, inSameDayAs: now) { return true }
        if now.timeIntervalSince(lastCurrencyFetchDate) >= 86_400 { return true }
        return false
    }

    private func ensureDefaultSettings() {
        let dir = Self.settingsURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        guard !FileManager.default.fileExists(atPath: Self.settingsURL.path) else { return }
        saveSettings(PulseBarSettings())
    }

    // MARK: - Weather (wttr.in j1 + Open-Meteo fallback)

    private struct WeatherResult {
        let icon: String
        let tempText: String
        let hourly: [HourlyWeatherPoint]
    }

    private func fetchWeatherWithFallback(city: String, completion: @escaping (WeatherResult?) -> Void) {
        fetchWeatherWttrJSON(city: city) { [weak self] result in
            if let result = result {
                completion(result)
                return
            }
            self?.fetchWeatherOpenMeteo(city: city, completion: completion)
        }
    }

    private func fetchWeatherWttrJSON(city: String, completion: @escaping (WeatherResult?) -> Void) {
        let cleanCity = city.trimmingCharacters(in: .whitespacesAndNewlines)
        var comps = URLComponents()
        comps.scheme = "https"
        comps.host = "wttr.in"
        comps.path = cleanCity.isEmpty ? "/" : "/\(cleanCity)"
        comps.queryItems = [URLQueryItem(name: "format", value: "j1")]

        guard let url = comps.url else {
            completion(nil)
            return
        }

        var req = URLRequest(url: url)
        req.timeoutInterval = 8
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: req) { data, response, _ in
            guard
                let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let currentArr = json["current_condition"] as? [[String: Any]],
                let current = currentArr.first,
                let tempStr = current["temp_C"] as? String,
                let tempInt = Int(tempStr)
            else {
                completion(nil)
                return
            }

            let code = Int((current["weatherCode"] as? String) ?? "") ?? 113
            let currentIcon = Self.iconForWttrCode(code)

            var slots: [(hourOffset: Double, tempC: Double, icon: String, cond: String, precip: Int, wind: Int)] = []
            let now = Date()
            let cal = Calendar.current
            let currentHour = cal.component(.hour, from: now)

            if let days = json["weather"] as? [[String: Any]] {
                for (dayIdx, day) in days.prefix(2).enumerated() {
                    guard let hourlyArr = day["hourly"] as? [[String: Any]] else { continue }
                    for slot in hourlyArr {
                        let timeVal = Int((slot["time"] as? String) ?? "") ?? 0
                        let slotHour = timeVal / 100
                        let offset = Double(dayIdx * 24 + slotHour - currentHour)
                        guard offset >= -2.5 && offset <= 16.0 else { continue }
                        let tC = Double((slot["tempC"] as? String) ?? "") ?? Double(tempInt)
                        let sCode = Int((slot["weatherCode"] as? String) ?? "") ?? code
                        let descArr = slot["weatherDesc"] as? [[String: Any]]
                        let cond = (descArr?.first?["value"] as? String) ?? ""
                        let precip = Int((slot["chanceofrain"] as? String) ?? "") ?? 0
                        let wind = Int((slot["windspeedKmph"] as? String) ?? "") ?? 0
                        slots.append((offset, tC, Self.iconForWttrCode(sCode), cond, precip, wind))
                    }
                }
            }

            var hourlyPoints: [HourlyWeatherPoint] = []
            if !slots.isEmpty {
                let df = DateFormatter()
                df.dateFormat = "HH:00"
                for h in 1...12 {
                    let targetOffset = Double(h)
                    let targetDate = cal.date(byAdding: .hour, value: h, to: now) ?? now.addingTimeInterval(Double(h) * 3600)
                    let label = df.string(from: targetDate)

                    let nearest = slots.min(by: { abs($0.hourOffset - targetOffset) < abs($1.hourOffset - targetOffset) })!
                    let interpTemp: Int
                    if let before = slots.last(where: { $0.hourOffset <= targetOffset }),
                       let after = slots.first(where: { $0.hourOffset >= targetOffset }),
                       after.hourOffset > before.hourOffset {
                        let frac = (targetOffset - before.hourOffset) / (after.hourOffset - before.hourOffset)
                        interpTemp = Int((before.tempC + (after.tempC - before.tempC) * frac).rounded())
                    } else {
                        interpTemp = Int(nearest.tempC.rounded())
                    }

                    hourlyPoints.append(HourlyWeatherPoint(
                        hourLabel: label,
                        tempC: interpTemp,
                        icon: nearest.icon,
                        condition: nearest.cond,
                        precipChance: nearest.precip,
                        windKmh: nearest.wind
                    ))
                }
            }

            completion(WeatherResult(icon: currentIcon, tempText: "\(tempInt)°C", hourly: hourlyPoints))
        }.resume()
    }

    private func fetchWeatherOpenMeteo(city: String, completion: @escaping (WeatherResult?) -> Void) {
        resolveCoordinates(city: city) { coords in
            guard let (lat, lon) = coords else {
                completion(nil)
                return
            }
            let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,weather_code&hourly=temperature_2m,weather_code,precipitation_probability,wind_speed_10m&forecast_hours=13&timezone=auto"
            guard let url = URL(string: urlStr) else {
                completion(nil)
                return
            }

            var req = URLRequest(url: url)
            req.timeoutInterval = 8

            URLSession.shared.dataTask(with: req) { data, _, _ in
                guard
                    let data = data,
                    let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                    let current = json["current"] as? [String: Any],
                    let curTemp = current["temperature_2m"] as? Double
                else {
                    completion(nil)
                    return
                }

                let curCode = current["weather_code"] as? Int ?? 0
                let (curIcon, _) = Self.wmoInfo(for: curCode)

                var points: [HourlyWeatherPoint] = []
                if let hourly = json["hourly"] as? [String: Any],
                   let times = hourly["time"] as? [String],
                   let temps = hourly["temperature_2m"] as? [Double],
                   let codes = hourly["weather_code"] as? [Int] {
                    let precips = hourly["precipitation_probability"] as? [Int] ?? []
                    let winds = hourly["wind_speed_10m"] as? [Double] ?? []

                    // Skip index 0 (current hour) and take next 12 hours
                    let startIdx = times.count > 1 ? 1 : 0
                    for i in startIdx..<min(times.count, startIdx + 12) {
                        guard i < temps.count, i < codes.count else { break }
                        let timeStr = times[i]
                        let hourLabel = timeStr.split(separator: "T").last.map { String($0.prefix(5)) } ?? timeStr
                        let (icon, cond) = Self.wmoInfo(for: codes[i])
                        let precip = i < precips.count ? precips[i] : 0
                        let wind = i < winds.count ? Int(winds[i].rounded()) : 0
                        points.append(HourlyWeatherPoint(
                            hourLabel: hourLabel,
                            tempC: Int(temps[i].rounded()),
                            icon: icon,
                            condition: cond,
                            precipChance: precip,
                            windKmh: wind
                        ))
                    }
                }

                completion(WeatherResult(
                    icon: curIcon,
                    tempText: "\(Int(curTemp.rounded()))°C",
                    hourly: points
                ))
            }.resume()
        }
    }

    private func resolveCoordinates(city: String, completion: @escaping ((Double, Double)?) -> Void) {
        let cleanCity = city.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanCity.isEmpty {
            guard let url = URL(string: "https://get.geojs.io/v1/ip/geo.json") else {
                completion(nil)
                return
            }
            var req = URLRequest(url: url)
            req.timeoutInterval = 6
            URLSession.shared.dataTask(with: req) { data, _, _ in
                guard
                    let data = data,
                    let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                    let latStr = json["latitude"] as? String,
                    let lonStr = json["longitude"] as? String,
                    let lat = Double(latStr),
                    let lon = Double(lonStr)
                else {
                    completion(nil)
                    return
                }
                completion((lat, lon))
            }.resume()
            return
        }

        var comps = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")
        comps?.queryItems = [
            URLQueryItem(name: "name", value: cleanCity),
            URLQueryItem(name: "count", value: "1"),
            URLQueryItem(name: "language", value: "en"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let url = comps?.url else {
            completion(nil)
            return
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 6
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let results = json["results"] as? [[String: Any]],
                let first = results.first,
                let lat = first["latitude"] as? Double,
                let lon = first["longitude"] as? Double
            else {
                completion(nil)
                return
            }
            completion((lat, lon))
        }.resume()
    }

    private static func iconForWttrCode(_ code: Int) -> String {
        switch code {
        case 113: return "☀️"
        case 116: return "⛅️"
        case 119, 122: return "☁️"
        case 143, 248, 260: return "🌫"
        case 176, 263, 266, 293, 296, 299, 302, 305, 308, 353, 356, 359: return "🌧"
        case 200, 386, 389, 392, 395: return "⛈"
        case 179, 182, 185, 227, 230, 281, 284, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377: return "❄️"
        default: return "🌤"
        }
    }

    private static func wmoInfo(for code: Int) -> (String, String) {
        switch code {
        case 0: return ("☀️", "Clear")
        case 1, 2: return ("⛅️", "Partly cloudy")
        case 3: return ("☁️", "Overcast")
        case 45, 48: return ("🌫", "Fog")
        case 51, 53, 55, 56, 57: return ("🌦", "Drizzle")
        case 61, 63, 65, 66, 67, 80, 81, 82: return ("🌧", "Rain")
        case 71, 73, 75, 77, 85, 86: return ("❄️", "Snow")
        case 95, 96, 99: return ("⛈", "Thunder")
        default: return ("🌤", "Cloudy")
        }
    }

    // MARK: - Currency Rates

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
