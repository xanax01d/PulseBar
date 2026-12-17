import Foundation
import SwiftUI

struct LyricLine: Identifiable, Equatable {
    let id = UUID()
    let time: TimeInterval
    let text: String
}

final class LyricsService {
    @AppStorage("pulsebar.lyrics.offset") var syncOffset: Double = 0.35

    private let lock = NSLock()
    private var cache: [String: [LyricLine]] = [:]
    private var cacheOrder: [String] = []
    private var inFlightKeys: Set<String> = []
    private let maxCacheCount = 100

    func lyrics(for artist: String, track: String, completion: @escaping ([LyricLine]) -> Void) {
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTrack = Self.cleanTrackTitle(track)
        guard !cleanArtist.isEmpty, !cleanTrack.isEmpty else {
            DispatchQueue.main.async { completion([]) }
            return
        }

        let key = "\(cleanArtist.lowercased())::\(cleanTrack.lowercased())"

        lock.lock()
        if let cached = cache[key] {
            if let idx = cacheOrder.firstIndex(of: key) {
                cacheOrder.remove(at: idx)
                cacheOrder.append(key)
            }
            lock.unlock()
            DispatchQueue.main.async { completion(cached) }
            return
        }
        guard !inFlightKeys.contains(key) else {
            lock.unlock()
            return
        }
        inFlightKeys.insert(key)
        lock.unlock()

        fetchFromGet(artist: cleanArtist, track: cleanTrack, key: key, completion: completion)
    }

    private func fetchFromGet(artist: String, track: String, key: String, completion: @escaping ([LyricLine]) -> Void) {
        var components = URLComponents(string: "https://lrclib.net/api/get")!
        components.queryItems = [
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "track_name", value: track)
        ]

        guard let url = components.url else {
            finishFetch(key: key, lines: [], shouldCache: false, completion: completion)
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 6

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }

            if error != nil {
                self.finishFetch(key: key, lines: [], shouldCache: false, completion: completion)
                return
            }

            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            if statusCode == 404 {
                self.fetchFromSearch(artist: artist, track: track, key: key, completion: completion)
                return
            }

            guard (200...299).contains(statusCode), let data = data else {
                self.finishFetch(key: key, lines: [], shouldCache: false, completion: completion)
                return
            }

            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let lines = self.extractLyrics(from: json)
                if !lines.isEmpty {
                    self.finishFetch(key: key, lines: lines, shouldCache: true, completion: completion)
                    return
                }
            }

            self.fetchFromSearch(artist: artist, track: track, key: key, completion: completion)
        }.resume()
    }

    private func fetchFromSearch(artist: String, track: String, key: String, completion: @escaping ([LyricLine]) -> Void) {
        var components = URLComponents(string: "https://lrclib.net/api/search")!
        components.queryItems = [
            URLQueryItem(name: "artist_name", value: artist),
            URLQueryItem(name: "track_name", value: track)
        ]

        guard let url = components.url else {
            finishFetch(key: key, lines: [], shouldCache: false, completion: completion)
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 6

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }

            if error != nil {
                self.finishFetch(key: key, lines: [], shouldCache: false, completion: completion)
                return
            }

            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard (200...299).contains(statusCode), let data = data else {
                self.finishFetch(key: key, lines: [], shouldCache: false, completion: completion)
                return
            }

            if let results = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                for item in results {
                    let lines = self.extractLyrics(from: item)
                    if !lines.isEmpty {
                        self.finishFetch(key: key, lines: lines, shouldCache: true, completion: completion)
                        return
                    }
                }
                self.finishFetch(key: key, lines: [], shouldCache: true, completion: completion)
                return
            }

            self.finishFetch(key: key, lines: [], shouldCache: false, completion: completion)
        }.resume()
    }

    private func extractLyrics(from json: [String: Any]) -> [LyricLine] {
        if let synced = json["syncedLyrics"] as? String,
           !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let parsed = Self.parseLRC(synced)
            if !parsed.isEmpty {
                return parsed
            }
        }

        if let plain = json["plainLyrics"] as? String,
           !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let lines = plain
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return lines.enumerated().map { idx, text in
                LyricLine(time: Double(idx) * 4.0, text: text)
            }
        }

        return []
    }

    private func finishFetch(key: String, lines: [LyricLine], shouldCache: Bool, completion: @escaping ([LyricLine]) -> Void) {
        lock.lock()
        inFlightKeys.remove(key)
        if shouldCache {
            cache[key] = lines
            if let idx = cacheOrder.firstIndex(of: key) {
                cacheOrder.remove(at: idx)
            }
            cacheOrder.append(key)
            while cacheOrder.count > maxCacheCount {
                let oldest = cacheOrder.removeFirst()
                cache.removeValue(forKey: oldest)
            }
        }
        lock.unlock()

        DispatchQueue.main.async {
            completion(lines)
        }
    }

    func currentLine(in lines: [LyricLine], at position: TimeInterval) -> String? {
        guard let idx = currentLineIndex(in: lines, at: position) else { return nil }
        return lines[idx].text
    }

    func currentLineIndex(in lines: [LyricLine], at position: TimeInterval) -> Int? {
        guard !lines.isEmpty else { return nil }
        var latestIndex: Int?
        let targetTime = position + syncOffset
        for (idx, line) in lines.enumerated() {
            if line.time <= targetTime {
                if !line.text.isEmpty {
                    latestIndex = idx
                }
            } else {
                break
            }
        }
        return latestIndex
    }

    func cachedLyrics(for artist: String, track: String) -> [LyricLine]? {
        let cleanArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTrack = Self.cleanTrackTitle(track)
        guard !cleanArtist.isEmpty, !cleanTrack.isEmpty else { return nil }
        let key = "\(cleanArtist.lowercased())::\(cleanTrack.lowercased())"
        lock.lock()
        defer { lock.unlock() }
        return cache[key]
    }

    private static func cleanTrackTitle(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let patterns = [
            #"\s*[\(\[]\s*(?:feat\.?|ft\.?|featuring)\b[^\)\]]*[\)\]]"#,
            #"\s*[\(\[]\s*official\b[^\)\]]*[\)\]]"#,
            #"\s*[\(\[]\s*remaster(?:ed)?[^\)\]]*[\)\]]"#,
            #"\s*[-–—]\s*(?:remaster(?:ed)?(?:\s+\d{4})?|mono|stereo|live|radio edit|single version|album version).*$"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(location: 0, length: (cleaned as NSString).length)
                cleaned = regex.stringByReplacingMatches(in: cleaned, options: [], range: range, withTemplate: "")
            }
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseLRC(_ lrc: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let tagPattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]"#
        let karaokePattern = #"<(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?>"#
        guard let tagRegex = try? NSRegularExpression(pattern: tagPattern),
              let karaokeRegex = try? NSRegularExpression(pattern: karaokePattern) else {
            return []
        }

        for rawLine in lrc.components(separatedBy: .newlines) {
            let nsLine = rawLine as NSString
            let fullRange = NSRange(location: 0, length: nsLine.length)
            let matches = tagRegex.matches(in: rawLine, range: fullRange)
            guard !matches.isEmpty else { continue }

            var timestamps: [TimeInterval] = []
            for match in matches {
                let minStr = nsLine.substring(with: match.range(at: 1))
                let secStr = nsLine.substring(with: match.range(at: 2))
                let msRange = match.range(at: 3)
                let msStr = msRange.location != NSNotFound ? nsLine.substring(with: msRange) : "0"

                let minutes = Double(minStr) ?? 0
                let seconds = Double(secStr) ?? 0
                let millisDivisor = pow(10.0, Double(msStr.count))
                let millis = millisDivisor > 0 ? (Double(msStr) ?? 0) / millisDivisor : 0
                timestamps.append(minutes * 60 + seconds + millis)
            }

            let textWithoutTags = tagRegex.stringByReplacingMatches(in: rawLine, options: [], range: fullRange, withTemplate: "")
            let textRange = NSRange(location: 0, length: (textWithoutTags as NSString).length)
            let textWithoutKaraoke = karaokeRegex.stringByReplacingMatches(in: textWithoutTags, options: [], range: textRange, withTemplate: "")
            let cleanText = textWithoutKaraoke
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)

            for time in timestamps {
                result.append(LyricLine(time: time, text: cleanText))
            }
        }
        return result.sorted { $0.time < $1.time }
    }
}
