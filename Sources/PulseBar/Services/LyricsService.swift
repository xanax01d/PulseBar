import Foundation

struct LyricLine: Identifiable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

final class LyricsService {
    private var cache: [String: [LyricLine]] = [:]
    private var inFlightKeys: Set<String> = []

    func lyrics(for artist: String, track: String, completion: @escaping ([LyricLine]) -> Void) {
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTrack = track.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanArtist.isEmpty, !cleanTrack.isEmpty else {
            completion([])
            return
        }

        let key = "\(cleanArtist.lowercased())::\(cleanTrack.lowercased())"
        if let cached = cache[key] {
            completion(cached)
            return
        }
        guard !inFlightKeys.contains(key) else { return }
        inFlightKeys.insert(key)

        var components = URLComponents(string: "https://lrclib.net/api/get")!
        components.queryItems = [
            URLQueryItem(name: "artist_name", value: cleanArtist),
            URLQueryItem(name: "track_name", value: cleanTrack)
        ]

        guard let url = components.url else {
            inFlightKeys.remove(key)
            completion([])
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 6

        URLSession.shared.dataTask(with: request) { [weak self] data, _, _ in
            DispatchQueue.main.async {
                self?.inFlightKeys.remove(key)
                guard
                    let data = data,
                    let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                    let synced = json["syncedLyrics"] as? String
                else {
                    self?.cache[key] = []
                    completion([])
                    return
                }

                let parsed = Self.parseLRC(synced)
                self?.cache[key] = parsed
                completion(parsed)
            }
        }.resume()
    }

    func currentLine(in lines: [LyricLine], at position: TimeInterval) -> String? {
        guard !lines.isEmpty else { return nil }
        var latest: String?
        for line in lines {
            if line.time <= position + 0.35 {
                if !line.text.isEmpty {
                    latest = line.text
                }
            } else {
                break
            }
        }
        return latest
    }

    private static func parseLRC(_ lrc: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let pattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\](.*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        for rawLine in lrc.components(separatedBy: .newlines) {
            let nsLine = rawLine as NSString
            let range = NSRange(location: 0, length: nsLine.length)
            guard let match = regex.firstMatch(in: rawLine, range: range) else { continue }

            let minStr = nsLine.substring(with: match.range(at: 1))
            let secStr = nsLine.substring(with: match.range(at: 2))
            let msRange = match.range(at: 3)
            let msStr = msRange.location != NSNotFound ? nsLine.substring(with: msRange) : "0"
            let text = nsLine.substring(with: match.range(at: 4)).trimmingCharacters(in: .whitespacesAndNewlines)

            let minutes = Double(minStr) ?? 0
            let seconds = Double(secStr) ?? 0
            let millisDivisor = pow(10.0, Double(msStr.count))
            let millis = millisDivisor > 0 ? (Double(msStr) ?? 0) / millisDivisor : 0

            result.append(LyricLine(time: minutes * 60 + seconds + millis, text: text))
        }
        return result.sorted { $0.time < $1.time }
    }
}
