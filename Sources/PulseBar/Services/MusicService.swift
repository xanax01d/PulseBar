import AppKit
import Foundation

enum MusicPlayerApp: String {
    case system = "System"
    case spotify = "Spotify"
    case appleMusic = "Music"
    case none = ""
}

enum MusicPreferredPlayer: String, CaseIterable {
    case auto = "auto"
    case spotify = "spotify"
    case appleMusic = "music"

    var label: String {
        switch self {
        case .auto: return "AUTO"
        case .spotify: return "SPT"
        case .appleMusic: return "MUS"
        }
    }

    var next: MusicPreferredPlayer {
        switch self {
        case .auto: return .spotify
        case .spotify: return .appleMusic
        case .appleMusic: return .auto
        }
    }
}

enum MusicRepeatMode: String {
    case off
    case all
    case one
}

struct MusicSnapshot {
    var activeApp: MusicPlayerApp = .none
    var isPlaying: Bool = false
    var track: String = ""
    var artist: String = ""
    var position: TimeInterval = 0
    var duration: TimeInterval = 0
    var currentLyric: String? = nil
    var artwork: NSImage? = nil
    var isLiked: Bool = false
    var isShuffled: Bool = false
    var repeatMode: MusicRepeatMode = .off
    var hasMultiplePlayers: Bool = false

    var hasTrack: Bool {
        !track.isEmpty
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1.0, max(0.0, position / duration))
    }
}

final class MusicService {
    static let preferredPlayerDefaultsKey = "pulsebar.music.preferredPlayer"
    private static let recordSeparator = "\u{001E}"
    private static let commandQueue = DispatchQueue(label: "com.pulsebar.music.commands", qos: .userInitiated)

    private let lyricsService = LyricsService()
    private let lyricsLock = NSLock()
    private var currentLyricsKey: String = ""
    private var currentLyrics: [LyricLine] = []

    private let cacheLock = NSLock()
    private var artworkCache: [String: NSImage] = [:]
    private var artworkCacheOrder: [String] = []
    private var inFlightArtworks: Set<String> = []
    private let maxArtworkCacheCount = 60

    private let queue = DispatchQueue(label: "com.pulsebar.music", qos: .utility)

    static var preferredPlayer: MusicPreferredPlayer {
        get {
            let raw = UserDefaults.standard.string(forKey: preferredPlayerDefaultsKey) ?? MusicPreferredPlayer.auto.rawValue
            return MusicPreferredPlayer(rawValue: raw) ?? .auto
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: preferredPlayerDefaultsKey)
        }
    }

    func fetchSnapshot(completion: @escaping (MusicSnapshot) -> Void) {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        let hasSpotify = runningIDs.contains("com.spotify.client")
        let hasAppleMusic = runningIDs.contains("com.apple.Music")
        let hasMultiple = hasSpotify && hasAppleMusic
        let preferred = Self.preferredPlayer

        // If user explicitly pinned Spotify or Apple Music and it's running, query it directly first
        if preferred == .spotify, hasSpotify {
            queue.async { [weak self] in
                guard let self = self else { return }
                if var spotifySnap = self.querySpotify() {
                    spotifySnap.hasMultiplePlayers = hasMultiple
                    self.attachLyrics(to: &spotifySnap)
                    DispatchQueue.main.async { completion(spotifySnap) }
                    return
                }
                self.fetchMediaRemoteOrFallback(hasSpotify: hasSpotify, hasAppleMusic: hasAppleMusic, hasMultiple: hasMultiple, completion: completion)
            }
            return
        }

        if preferred == .appleMusic, hasAppleMusic {
            queue.async { [weak self] in
                guard let self = self else { return }
                if var appleSnap = self.queryAppleMusic() {
                    appleSnap.hasMultiplePlayers = hasMultiple
                    self.attachLyrics(to: &appleSnap)
                    DispatchQueue.main.async { completion(appleSnap) }
                    return
                }
                self.fetchMediaRemoteOrFallback(hasSpotify: hasSpotify, hasAppleMusic: hasAppleMusic, hasMultiple: hasMultiple, completion: completion)
            }
            return
        }

        fetchMediaRemoteOrFallback(hasSpotify: hasSpotify, hasAppleMusic: hasAppleMusic, hasMultiple: hasMultiple, completion: completion)
    }

    private func fetchMediaRemoteOrFallback(
        hasSpotify: Bool,
        hasAppleMusic: Bool,
        hasMultiple: Bool,
        completion: @escaping (MusicSnapshot) -> Void
    ) {
        PulseMediaRemoteBridge.fetchNowPlaying { [weak self] mediaInfo in
            guard let self = self else { return }
            if let info = mediaInfo, !info.title.isEmpty {
                let trackKey = "\(info.artist.lowercased())::\(info.title.lowercased())"
                var artImage = info.artworkData.flatMap { NSImage(data: $0) }
                if artImage == nil {
                    artImage = self.getCachedArtwork(for: trackKey) ?? self.resolveArtworkAsync(trackKey: trackKey, artist: info.artist, track: info.title)
                }
                var snap = MusicSnapshot(
                    activeApp: .system,
                    isPlaying: info.isPlaying,
                    track: info.title,
                    artist: info.artist,
                    position: info.elapsedTime,
                    duration: info.duration,
                    currentLyric: nil,
                    artwork: artImage,
                    hasMultiplePlayers: hasMultiple
                )
                self.attachLyrics(to: &snap)
                DispatchQueue.main.async {
                    completion(snap)
                }
                return
            }

            // Fallback to Spotify / Apple Music via AppleScript
            self.queue.async {
                var snap = MusicSnapshot(hasMultiplePlayers: hasMultiple)
                if hasSpotify, let spotifySnap = self.querySpotify() {
                    snap = spotifySnap
                } else if hasAppleMusic, let appleSnap = self.queryAppleMusic() {
                    snap = appleSnap
                }
                snap.hasMultiplePlayers = hasMultiple

                if snap.hasTrack {
                    self.attachLyrics(to: &snap)
                }

                DispatchQueue.main.async {
                    completion(snap)
                }
            }
        }
    }

    private func attachLyrics(to snap: inout MusicSnapshot) {
        let key = "\(snap.artist)::\(snap.track)"
        lyricsLock.lock()
        let needsFetch = (key != currentLyricsKey)
        if needsFetch {
            currentLyricsKey = key
            currentLyrics = []
        }
        let linesSnapshot = currentLyrics
        lyricsLock.unlock()

        if needsFetch {
            lyricsService.lyrics(for: snap.artist, track: snap.track) { [weak self] lines in
                guard let self = self else { return }
                self.lyricsLock.lock()
                if self.currentLyricsKey == key {
                    self.currentLyrics = lines
                }
                self.lyricsLock.unlock()
            }
        }
        snap.currentLyric = lyricsService.currentLine(in: linesSnapshot, at: snap.position)
    }

    func togglePlayPause(app: MusicPlayerApp) {
        if app == .spotify || app == .appleMusic {
            Self.runCommand(app: app, command: "playpause")
        } else {
            PulseMediaRemoteBridge.sendPlayPause()
        }
    }

    func nextTrack(app: MusicPlayerApp) {
        if app == .spotify || app == .appleMusic {
            Self.runCommand(app: app, command: "next track")
        } else {
            PulseMediaRemoteBridge.sendNextTrack()
        }
    }

    func previousTrack(app: MusicPlayerApp) {
        if app == .spotify || app == .appleMusic {
            Self.runCommand(app: app, command: "previous track")
        } else {
            PulseMediaRemoteBridge.sendPreviousTrack()
        }
    }

    func seek(app: MusicPlayerApp, to seconds: TimeInterval) {
        let sec = max(0, seconds)
        if app == .spotify || app == .appleMusic {
            Self.commandQueue.async {
                let script = """
                tell application "\(app.rawValue)"
                    set player position to \(sec)
                end tell
                """
                _ = Self.executeAppleScript(script)
            }
        } else {
            PulseMediaRemoteBridge.setElapsedTime(sec)
        }
    }

    func toggleLike(app: MusicPlayerApp) {
        Self.toggleLike(app: app)
    }

    func toggleShuffle(app: MusicPlayerApp) {
        Self.toggleShuffle(app: app)
    }

    func toggleRepeat(app: MusicPlayerApp) {
        Self.toggleRepeat(app: app)
    }

    static func toggleLike(app: MusicPlayerApp) {
        guard let target = resolveScriptablePlayer(from: app) else { return }
        commandQueue.async {
            let script: String
            switch target {
            case .spotify:
                script = """
                tell application "Spotify"
                    set starred of current track to not (starred of current track)
                end tell
                """
            case .appleMusic:
                script = """
                tell application "Music"
                    set loved of current track to not (loved of current track)
                end tell
                """
            default:
                return
            }
            _ = executeAppleScript(script)
        }
    }

    static func toggleShuffle(app: MusicPlayerApp) {
        guard let target = resolveScriptablePlayer(from: app) else { return }
        commandQueue.async {
            let script: String
            switch target {
            case .spotify:
                script = """
                tell application "Spotify"
                    set shuffling to not shuffling
                end tell
                """
            case .appleMusic:
                script = """
                tell application "Music"
                    set shuffle enabled to not shuffle enabled
                end tell
                """
            default:
                return
            }
            _ = executeAppleScript(script)
        }
    }

    static func toggleRepeat(app: MusicPlayerApp) {
        guard let target = resolveScriptablePlayer(from: app) else { return }
        commandQueue.async {
            let script: String
            switch target {
            case .spotify:
                script = """
                tell application "Spotify"
                    set repeating to not repeating
                end tell
                """
            case .appleMusic:
                script = """
                tell application "Music"
                    if song repeat is off then
                        set song repeat to all
                    else if song repeat is all then
                        set song repeat to one
                    else
                        set song repeat to off
                    end if
                end tell
                """
            default:
                return
            }
            _ = executeAppleScript(script)
        }
    }

    private static func resolveScriptablePlayer(from app: MusicPlayerApp) -> MusicPlayerApp? {
        if app == .spotify || app == .appleMusic {
            return app
        }
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        switch preferredPlayer {
        case .spotify where runningIDs.contains("com.spotify.client"):
            return .spotify
        case .appleMusic where runningIDs.contains("com.apple.Music"):
            return .appleMusic
        default:
            if runningIDs.contains("com.spotify.client") { return .spotify }
            if runningIDs.contains("com.apple.Music") { return .appleMusic }
            return nil
        }
    }

    private static func runCommand(app: MusicPlayerApp, command: String) {
        commandQueue.async {
            let script = """
            tell application "\(app.rawValue)"
                \(command)
            end tell
            """
            _ = executeAppleScript(script)
        }
    }

    private func querySpotify() -> MusicSnapshot? {
        let script = """
        set sep to character id 30
        tell application "Spotify"
            set pState to player state as string
            if pState is "stopped" then return ""
            set tName to name of current track
            set aName to artist of current track
            set tDur to (duration of current track) / 1000.0
            set pPos to player position
            set artUrl to artwork url of current track
            set isShuf to "0"
            set isRep to "off"
            set isStar to "0"
            try
                if shuffling then set isShuf to "1"
            end try
            try
                if repeating then set isRep to "all"
            end try
            try
                if starred of current track then set isStar to "1"
            end try
            return pState & sep & tName & sep & aName & sep & (pPos as string) & sep & (tDur as string) & sep & artUrl & sep & isStar & sep & isShuf & sep & isRep
        end tell
        """
        guard let output = runAppleScript(script), !output.isEmpty else { return nil }
        return parseOutput(output, app: .spotify)
    }

    private func queryAppleMusic() -> MusicSnapshot? {
        let script = """
        set sep to character id 30
        tell application "Music"
            set pState to player state as string
            if pState is "stopped" then return ""
            set tName to name of current track
            set aName to artist of current track
            set tDur to duration of current track
            set pPos to player position
            set isShuf to "0"
            set isRep to "off"
            set isLoved to "0"
            try
                if shuffle enabled then set isShuf to "1"
            end try
            try
                set isRep to (song repeat as string)
            end try
            try
                if loved of current track then set isLoved to "1"
            end try
            return pState & sep & tName & sep & aName & sep & (pPos as string) & sep & (tDur as string) & sep & "" & sep & isLoved & sep & isShuf & sep & isRep
        end tell
        """
        guard let output = runAppleScript(script), !output.isEmpty else { return nil }
        return parseOutput(output, app: .appleMusic)
    }

    private func parseOutput(_ raw: String, app: MusicPlayerApp) -> MusicSnapshot? {
        let parts = raw.components(separatedBy: Self.recordSeparator)
        guard parts.count >= 5 else { return nil }
        let isPlaying = parts[0].lowercased() == "playing"
        let pos = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let artURL = parts.count >= 6 ? parts[5].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let artImage = artURL.isEmpty ? nil : cachedArtwork(for: artURL)
        let isLiked = parts.count >= 7 ? (parts[6].trimmingCharacters(in: .whitespacesAndNewlines) == "1") : false
        let isShuffled = parts.count >= 8 ? (parts[7].trimmingCharacters(in: .whitespacesAndNewlines) == "1") : false
        let repeatRaw = parts.count >= 9 ? parts[8].trimmingCharacters(in: .whitespacesAndNewlines).lowercased() : "off"
        let repeatMode: MusicRepeatMode
        if repeatRaw.contains("one") {
            repeatMode = .one
        } else if repeatRaw.contains("all") {
            repeatMode = .all
        } else {
            repeatMode = .off
        }

        return MusicSnapshot(
            activeApp: app,
            isPlaying: isPlaying,
            track: parts[1],
            artist: parts[2],
            position: pos,
            duration: dur,
            currentLyric: nil,
            artwork: artImage,
            isLiked: isLiked,
            isShuffled: isShuffled,
            repeatMode: repeatMode
        )
    }

    private func getCachedArtwork(for key: String) -> NSImage? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        guard let img = artworkCache[key] else { return nil }
        if let idx = artworkCacheOrder.firstIndex(of: key) {
            artworkCacheOrder.remove(at: idx)
            artworkCacheOrder.append(key)
        }
        return img
    }

    private func storeArtwork(_ image: NSImage, for key: String) {
        cacheLock.lock()
        artworkCache[key] = image
        if let idx = artworkCacheOrder.firstIndex(of: key) {
            artworkCacheOrder.remove(at: idx)
        }
        artworkCacheOrder.append(key)
        while artworkCacheOrder.count > maxArtworkCacheCount {
            let oldest = artworkCacheOrder.removeFirst()
            artworkCache.removeValue(forKey: oldest)
        }
        inFlightArtworks.remove(key)
        cacheLock.unlock()
    }

    private func clearInFlightArtwork(_ key: String) {
        cacheLock.lock()
        inFlightArtworks.remove(key)
        cacheLock.unlock()
    }

    private func resolveArtworkAsync(trackKey: String, artist: String, track: String) -> NSImage? {
        if let cached = getCachedArtwork(for: trackKey) {
            return cached
        }

        cacheLock.lock()
        guard !inFlightArtworks.contains(trackKey) else {
            cacheLock.unlock()
            return nil
        }
        inFlightArtworks.insert(trackKey)
        cacheLock.unlock()

        queue.async { [weak self] in
            guard let self = self else { return }
            let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
            if runningIDs.contains("com.spotify.client") {
                let script = """
                tell application "Spotify"
                    return artwork url of current track
                end tell
                """
                if let urlStr = self.runAppleScript(script)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !urlStr.isEmpty,
                   let url = URL(string: urlStr) {
                    self.downloadArtworkImage(from: url, cacheKey: trackKey) { success in
                        if !success {
                            self.fetchITunesArtwork(trackKey: trackKey, artist: artist, track: track)
                        }
                    }
                    return
                }
            }

            self.fetchITunesArtwork(trackKey: trackKey, artist: artist, track: track)
        }
        return nil
    }

    private func fetchITunesArtwork(trackKey: String, artist: String, track: String) {
        var comps = URLComponents(string: "https://itunes.apple.com/search")!
        comps.queryItems = [
            URLQueryItem(name: "term", value: "\(artist) \(track)"),
            URLQueryItem(name: "entity", value: "song"),
            URLQueryItem(name: "limit", value: "1")
        ]
        guard let url = comps.url else {
            clearInFlightArtwork(trackKey)
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self else { return }
            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = json["results"] as? [[String: Any]],
                  let artStr = results.first?["artworkUrl100"] as? String,
                  let artURL = URL(string: artStr) else {
                self.clearInFlightArtwork(trackKey)
                return
            }

            self.downloadArtworkImage(from: artURL, cacheKey: trackKey) { success in
                if !success {
                    self.clearInFlightArtwork(trackKey)
                }
            }
        }.resume()
    }

    private func downloadArtworkImage(from url: URL, cacheKey: String, completion: @escaping (Bool) -> Void) {
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self else {
                completion(false)
                return
            }
            if let data = data, let img = NSImage(data: data) {
                self.storeArtwork(img, for: cacheKey)
                completion(true)
            } else {
                completion(false)
            }
        }.resume()
    }

    private func cachedArtwork(for urlString: String) -> NSImage? {
        if let img = getCachedArtwork(for: urlString) {
            return img
        }
        guard let url = URL(string: urlString) else {
            return nil
        }

        cacheLock.lock()
        guard !inFlightArtworks.contains(urlString) else {
            cacheLock.unlock()
            return nil
        }
        inFlightArtworks.insert(urlString)
        cacheLock.unlock()

        downloadArtworkImage(from: url, cacheKey: urlString) { [weak self] success in
            if !success {
                self?.clearInFlightArtwork(urlString)
            }
        }
        return nil
    }

    private func runAppleScript(_ source: String) -> String? {
        Self.executeAppleScript(source)
    }

    private static func executeAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let descriptor = script.executeAndReturnError(&error)
        return descriptor.stringValue
    }
}
