import AppKit
import Foundation

enum MusicPlayerApp: String {
    case system = "System"
    case spotify = "Spotify"
    case appleMusic = "Music"
    case yandexMusic = "Yandex Music"
    case none = ""

    var isScriptableLibrary: Bool {
        self == .spotify || self == .appleMusic
    }

    var supportsLike: Bool {
        self == .spotify || self == .appleMusic || self == .yandexMusic
    }

    var supportsShuffleRepeat: Bool {
        self == .spotify || self == .appleMusic
    }
}

enum MusicPreferredPlayer: String, CaseIterable {
    case auto = "auto"
    case spotify = "spotify"
    case appleMusic = "music"
    case yandexMusic = "yandex"

    var label: String {
        switch self {
        case .auto: return "AUTO"
        case .spotify: return "SPT"
        case .appleMusic: return "MUS"
        case .yandexMusic: return "YM"
        }
    }

    var next: MusicPreferredPlayer {
        switch self {
        case .auto: return .spotify
        case .spotify: return .appleMusic
        case .appleMusic: return .yandexMusic
        case .yandexMusic: return .auto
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
    var lyricLines: [LyricLine] = []
    var artwork: NSImage? = nil
    var isLiked: Bool = false
    var isShuffled: Bool = false
    var repeatMode: MusicRepeatMode = .off
    var hasMultiplePlayers: Bool = false
    var sourceBundleID: String? = nil
    var isYandexBrowserTab: Bool = false

    var hasTrack: Bool {
        !track.isEmpty
    }

    var supportsLike: Bool {
        hasTrack && activeApp.supportsLike
    }

    var supportsShuffleRepeat: Bool {
        hasTrack && activeApp.supportsShuffleRepeat
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1.0, max(0.0, position / duration))
    }
}

final class MusicService {
    static let preferredPlayerDefaultsKey = "pulsebar.music.preferredPlayer"
    static let didChangeNotification = Notification.Name("PulseBarMusicDidChange")

    private static let recordSeparator = "\u{001E}"
    private static let appleScriptQueueKey = DispatchSpecificKey<Bool>()
    private static let appleScriptQueue: DispatchQueue = {
        let q = DispatchQueue(label: "com.pulsebar.music.applescript", qos: .userInitiated)
        q.setSpecific(key: appleScriptQueueKey, value: true)
        return q
    }()

    private static let browserBundleIDs: [(bundleID: String, appName: String, isSafari: Bool)] = [
        ("com.google.Chrome", "Google Chrome", false),
        ("com.apple.Safari", "Safari", true),
        ("company.thebrowser.Browser", "Arc", false),
        ("com.brave.Browser", "Brave Browser", false),
        ("ru.yandex.desktop.yandex-browser", "Yandex", false)
    ]

    private static let yandexHostPattern = "music.yandex."

    // Optimistic like state cache for Spotify (since AppleScript `starred` was removed) and Yandex Music
    private static let optimisticLock = NSLock()
    private static var optimisticLikeCache: [String: Bool] = [:]

    let lyricsService = LyricsService()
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
            notifyDidChange()
        }
    }

    private static func notifyDidChange() {
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: didChangeNotification, object: nil)
        }
    }

    func fetchSnapshot(completion: @escaping (MusicSnapshot) -> Void) {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        let hasSpotify = runningIDs.contains("com.spotify.client")
        let hasAppleMusic = runningIDs.contains("com.apple.Music")
        let hasYandexDesktop = runningIDs.contains("ru.yandex.desktop.music")
        let activePlayersCount = (hasSpotify ? 1 : 0) + (hasAppleMusic ? 1 : 0) + (hasYandexDesktop ? 1 : 0)
        let hasMultiple = activePlayersCount >= 2
        let preferred = Self.preferredPlayer

        // Pinned to Spotify: never fall back to another player under the SPT badge
        if preferred == .spotify {
            guard hasSpotify else {
                DispatchQueue.main.async {
                    completion(MusicSnapshot(activeApp: .spotify, hasMultiplePlayers: hasMultiple))
                }
                return
            }
            queue.async { [weak self] in
                guard let self = self else { return }
                var snap = self.querySpotify() ?? MusicSnapshot(activeApp: .spotify)
                snap.hasMultiplePlayers = hasMultiple
                snap.sourceBundleID = "com.spotify.client"
                if snap.hasTrack {
                    self.attachLyrics(to: &snap)
                }
                DispatchQueue.main.async { completion(snap) }
            }
            return
        }

        // Pinned to Apple Music: never fall back to another player under the MUS badge
        if preferred == .appleMusic {
            guard hasAppleMusic else {
                DispatchQueue.main.async {
                    completion(MusicSnapshot(activeApp: .appleMusic, hasMultiplePlayers: hasMultiple))
                }
                return
            }
            queue.async { [weak self] in
                guard let self = self else { return }
                var snap = self.queryAppleMusic(fallbackArtworkData: nil) ?? MusicSnapshot(activeApp: .appleMusic)
                snap.hasMultiplePlayers = hasMultiple
                snap.sourceBundleID = "com.apple.Music"
                if snap.hasTrack {
                    self.attachLyrics(to: &snap)
                }
                DispatchQueue.main.async { completion(snap) }
            }
            return
        }

        // Pinned to Yandex Music: check desktop app via MediaRemote or Yandex Music browser tab
        if preferred == .yandexMusic {
            PulseMediaRemoteBridge.fetchNowPlaying { [weak self] mediaInfo in
                guard let self = self else { return }
                self.queue.async {
                    if let info = mediaInfo,
                       !info.title.isEmpty,
                       info.bundleIdentifier == "ru.yandex.desktop.music" {
                        var snap = self.snapshotFromMediaRemote(info, app: .yandexMusic, hasMultiple: hasMultiple)
                        self.attachLyrics(to: &snap)
                        DispatchQueue.main.async { completion(snap) }
                        return
                    }
                    if var tabSnap = self.queryYandexBrowserTab(runningIDs: runningIDs) {
                        tabSnap.hasMultiplePlayers = hasMultiple
                        self.attachLyrics(to: &tabSnap)
                        DispatchQueue.main.async { completion(tabSnap) }
                        return
                    }
                    DispatchQueue.main.async {
                        completion(MusicSnapshot(activeApp: .yandexMusic, hasMultiplePlayers: hasMultiple))
                    }
                }
            }
            return
        }

        // AUTO mode
        fetchMediaRemoteOrFallback(
            runningIDs: runningIDs,
            hasSpotify: hasSpotify,
            hasAppleMusic: hasAppleMusic,
            hasMultiple: hasMultiple,
            completion: completion
        )
    }

    private func fetchMediaRemoteOrFallback(
        runningIDs: Set<String>,
        hasSpotify: Bool,
        hasAppleMusic: Bool,
        hasMultiple: Bool,
        completion: @escaping (MusicSnapshot) -> Void
    ) {
        PulseMediaRemoteBridge.fetchNowPlaying { [weak self] mediaInfo in
            guard let self = self else { return }
            self.queue.async {
                if let info = mediaInfo, !info.title.isEmpty {
                    let bundleID = info.bundleIdentifier ?? ""

                    if bundleID == "com.spotify.client", hasSpotify, var spSnap = self.querySpotify() {
                        spSnap.hasMultiplePlayers = hasMultiple
                        spSnap.sourceBundleID = bundleID
                        if spSnap.artwork == nil, let data = info.artworkData, let img = NSImage(data: data) {
                            spSnap.artwork = img
                        }
                        self.attachLyrics(to: &spSnap)
                        DispatchQueue.main.async { completion(spSnap) }
                        return
                    }

                    if bundleID == "com.apple.Music", hasAppleMusic,
                       var amSnap = self.queryAppleMusic(fallbackArtworkData: info.artworkData) {
                        amSnap.hasMultiplePlayers = hasMultiple
                        amSnap.sourceBundleID = bundleID
                        self.attachLyrics(to: &amSnap)
                        DispatchQueue.main.async { completion(amSnap) }
                        return
                    }

                    if bundleID == "ru.yandex.desktop.music" {
                        var ymSnap = self.snapshotFromMediaRemote(info, app: .yandexMusic, hasMultiple: hasMultiple)
                        self.attachLyrics(to: &ymSnap)
                        DispatchQueue.main.async { completion(ymSnap) }
                        return
                    }

                    if let browser = Self.browserBundleIDs.first(where: { $0.bundleID == bundleID }),
                       var ymTabSnap = self.queryYandexBrowserTab(for: browser, fallbackMediaInfo: info) {
                        ymTabSnap.hasMultiplePlayers = hasMultiple
                        self.attachLyrics(to: &ymTabSnap)
                        DispatchQueue.main.async { completion(ymTabSnap) }
                        return
                    }

                    // Generic MediaRemote source (e.g. YouTube, SoundCloud, VLC, IINA)
                    var sysSnap = self.snapshotFromMediaRemote(info, app: .system, hasMultiple: hasMultiple)
                    self.attachLyrics(to: &sysSnap)
                    DispatchQueue.main.async { completion(sysSnap) }
                    return
                }

                // Fallback when MediaRemote returns nil: check running players, preferring actively playing
                var candidates: [MusicSnapshot] = []
                if hasSpotify, let sp = self.querySpotify() {
                    candidates.append(sp)
                }
                if hasAppleMusic, let am = self.queryAppleMusic(fallbackArtworkData: nil) {
                    candidates.append(am)
                }
                if let ym = self.queryYandexBrowserTab(runningIDs: runningIDs) {
                    candidates.append(ym)
                }

                var chosen = candidates.first(where: { $0.isPlaying }) ?? candidates.first ?? MusicSnapshot()
                chosen.hasMultiplePlayers = hasMultiple
                if chosen.hasTrack {
                    self.attachLyrics(to: &chosen)
                }
                DispatchQueue.main.async { completion(chosen) }
            }
        }
    }

    private func snapshotFromMediaRemote(
        _ info: PulseMediaInfo,
        app: MusicPlayerApp,
        hasMultiple: Bool
    ) -> MusicSnapshot {
        let trackKey = Self.trackCacheKey(artist: info.artist, track: info.title)
        var artImage = info.artworkData.flatMap { NSImage(data: $0) }
        if artImage == nil {
            artImage = getCachedArtwork(for: trackKey)
                ?? resolveArtworkAsync(trackKey: trackKey, artist: info.artist, track: info.title)
        }
        let liked = Self.optimisticLikeState(for: trackKey) ?? false
        return MusicSnapshot(
            activeApp: app,
            isPlaying: info.isPlaying,
            track: info.title,
            artist: info.artist,
            position: info.elapsedTime,
            duration: info.duration,
            currentLyric: nil,
            lyricLines: [],
            artwork: artImage,
            isLiked: liked,
            isShuffled: false,
            repeatMode: .off,
            hasMultiplePlayers: hasMultiple,
            sourceBundleID: info.bundleIdentifier
        )
    }

    private func attachLyrics(to snap: inout MusicSnapshot) {
        let key = "\(snap.artist)::\(snap.track)"
        lyricsLock.lock()
        let needsFetch = (key != currentLyricsKey)
        if needsFetch {
            currentLyricsKey = key
            currentLyrics = lyricsService.cachedLyrics(for: snap.artist, track: snap.track) ?? []
        }
        let linesSnapshot = currentLyrics
        lyricsLock.unlock()

        if needsFetch && linesSnapshot.isEmpty {
            lyricsService.lyrics(for: snap.artist, track: snap.track) { [weak self] lines in
                guard let self = self else { return }
                self.lyricsLock.lock()
                if self.currentLyricsKey == key {
                    self.currentLyrics = lines
                }
                self.lyricsLock.unlock()
                if !lines.isEmpty {
                    Self.notifyDidChange()
                }
            }
        }
        snap.lyricLines = linesSnapshot
        snap.currentLyric = lyricsService.currentLine(in: linesSnapshot, at: snap.position)
    }

    // MARK: - Transport & Library Actions

    func togglePlayPause(app: MusicPlayerApp) {
        if app.isScriptableLibrary {
            Self.runCommand(app: app, command: "playpause")
        } else if app == .yandexMusic {
            Self.controlYandexMusic(action: "playpause")
        } else {
            PulseMediaRemoteBridge.sendPlayPause()
        }
    }

    func nextTrack(app: MusicPlayerApp) {
        if app.isScriptableLibrary {
            Self.runCommand(app: app, command: "next track")
        } else if app == .yandexMusic {
            Self.controlYandexMusic(action: "next")
        } else {
            PulseMediaRemoteBridge.sendNextTrack()
        }
    }

    func previousTrack(app: MusicPlayerApp) {
        if app.isScriptableLibrary {
            Self.runCommand(app: app, command: "previous track")
        } else if app == .yandexMusic {
            Self.controlYandexMusic(action: "prev")
        } else {
            PulseMediaRemoteBridge.sendPreviousTrack()
        }
    }

    func seek(app: MusicPlayerApp, to seconds: TimeInterval) {
        let sec = max(0, seconds)
        if app.isScriptableLibrary {
            Self.appleScriptQueue.async {
                let script = """
                tell application "\(app.rawValue)"
                    set player position to \(sec)
                end tell
                """
                _ = Self.executeAppleScriptSync(script)
            }
        } else {
            PulseMediaRemoteBridge.setElapsedTime(sec)
        }
    }

    func toggleLike(app: MusicPlayerApp, track: String = "", artist: String = "") {
        Self.toggleLike(app: app, track: track, artist: artist)
    }

    func toggleShuffle(app: MusicPlayerApp) {
        Self.toggleShuffle(app: app)
    }

    func toggleRepeat(app: MusicPlayerApp) {
        Self.toggleRepeat(app: app)
    }

    static func toggleLike(app: MusicPlayerApp, track: String = "", artist: String = "") {
        if app == .yandexMusic {
            appleScriptQueue.async {
                if !track.isEmpty {
                    let key = trackCacheKey(artist: artist, track: track)
                    let current = optimisticLikeState(for: key) ?? false
                    setOptimisticLikeState(!current, for: key)
                }
                _ = runYandexBrowserJS("""
                (function() {
                    var btn = document.querySelector('[data-test-id="LIKE_BUTTON"], .d-like, button[aria-label*="Нравится"], button[aria-label*="Like"]');
                    if (btn) { btn.click(); return "1"; }
                    return "";
                })();
                """)
                notifyDidChange()
            }
            return
        }

        guard let target = resolveScriptablePlayer(from: app) else { return }
        appleScriptQueue.async {
            switch target {
            case .spotify:
                // Optimistically toggle cached like state for current track
                if let info = executeAppleScriptSync("""
                set sep to character id 30
                tell application "Spotify"
                    if player state is stopped then return ""
                    return (name of current track) & sep & (artist of current track)
                end tell
                """), !info.isEmpty {
                    let parts = info.components(separatedBy: recordSeparator)
                    if parts.count >= 2 {
                        let key = trackCacheKey(artist: parts[1], track: parts[0])
                        let current = optimisticLikeState(for: key) ?? false
                        setOptimisticLikeState(!current, for: key)
                    }
                }
                // `set starred of current track` was removed from Spotify AppleScript.
                // Try clicking Track -> Save/Remove Liked Songs menu item first; fallback to Option+Shift+B (key code 11).
                let script = """
                tell application "System Events"
                    if not (exists process "Spotify") then return "not_running"
                    tell process "Spotify"
                        try
                            set trackMenu to menu 1 of menu bar item "Track" of menu bar 1
                            if exists menu item "Save to Your Liked Songs" of trackMenu then
                                click menu item "Save to Your Liked Songs" of trackMenu
                                return "menu_saved"
                            else if exists menu item "Remove from Your Liked Songs" of trackMenu then
                                click menu item "Remove from Your Liked Songs" of trackMenu
                                return "menu_removed"
                            end if
                        end try
                        try
                            key code 11 using {option down, shift down}
                            return "shortcut"
                        on error errMsg
                            return "error:" & errMsg
                        end try
                    end tell
                end tell
                """
                _ = executeAppleScriptSync(script)
            case .appleMusic:
                let script = """
                tell application "Music"
                    try
                        set loved of current track to not (loved of current track)
                    end try
                end tell
                """
                _ = executeAppleScriptSync(script)
            default:
                return
            }
            notifyDidChange()
        }
    }

    static func toggleShuffle(app: MusicPlayerApp) {
        guard let target = resolveScriptablePlayer(from: app) else { return }
        appleScriptQueue.async {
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
            _ = executeAppleScriptSync(script)
            notifyDidChange()
        }
    }

    static func toggleRepeat(app: MusicPlayerApp) {
        guard let target = resolveScriptablePlayer(from: app) else { return }
        appleScriptQueue.async {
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
            _ = executeAppleScriptSync(script)
            notifyDidChange()
        }
    }

    private static func resolveScriptablePlayer(from app: MusicPlayerApp) -> MusicPlayerApp? {
        if app == .spotify || app == .appleMusic {
            return app
        }
        // Do not hijack non-scriptable players (e.g. .system browser tabs or .yandexMusic)
        if app == .system || app == .yandexMusic {
            return nil
        }
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        switch preferredPlayer {
        case .spotify where runningIDs.contains("com.spotify.client"):
            return .spotify
        case .appleMusic where runningIDs.contains("com.apple.Music"):
            return .appleMusic
        default:
            return nil
        }
    }

    private static func runCommand(app: MusicPlayerApp, command: String) {
        appleScriptQueue.async {
            let script = """
            tell application "\(app.rawValue)"
                \(command)
            end tell
            """
            _ = executeAppleScriptSync(script)
            notifyDidChange()
        }
    }

    // MARK: - Yandex Music Support

    private static func controlYandexMusic(action: String) {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        if runningIDs.contains("ru.yandex.desktop.music") {
            switch action {
            case "playpause": PulseMediaRemoteBridge.sendPlayPause()
            case "next": PulseMediaRemoteBridge.sendNextTrack()
            case "prev": PulseMediaRemoteBridge.sendPreviousTrack()
            default: break
            }
            notifyDidChange()
            return
        }

        appleScriptQueue.async {
            let js: String
            switch action {
            case "playpause":
                js = """
                (function() {
                    var btn = document.querySelector('[data-test-id="PLAY_BUTTON"], [data-test-id="PAUSE_BUTTON"], .player-controls__btn_play');
                    if (btn) { btn.click(); return "1"; }
                    var a = document.querySelector('audio, video');
                    if (a) { if (a.paused) a.play(); else a.pause(); return "1"; }
                    return "";
                })();
                """
            case "next":
                js = """
                (function() {
                    var btn = document.querySelector('[data-test-id="NEXT_TRACK_BUTTON"], .player-controls__btn_next');
                    if (btn) { btn.click(); return "1"; }
                    return "";
                })();
                """
            case "prev":
                js = """
                (function() {
                    var btn = document.querySelector('[data-test-id="PREVIOUS_TRACK_BUTTON"], .player-controls__btn_prev');
                    if (btn) { btn.click(); return "1"; }
                    return "";
                })();
                """
            default:
                return
            }
            let handled = runYandexBrowserJS(js)
            if handled == nil {
                switch action {
                case "playpause": PulseMediaRemoteBridge.sendPlayPause()
                case "next": PulseMediaRemoteBridge.sendNextTrack()
                case "prev": PulseMediaRemoteBridge.sendPreviousTrack()
                default: break
                }
            }
            notifyDidChange()
        }
    }

    private func queryYandexBrowserTab(runningIDs: Set<String>) -> MusicSnapshot? {
        for browser in Self.browserBundleIDs where runningIDs.contains(browser.bundleID) {
            if let snap = queryYandexBrowserTab(for: browser, fallbackMediaInfo: nil) {
                return snap
            }
        }
        return nil
    }

    private func queryYandexBrowserTab(
        for browser: (bundleID: String, appName: String, isSafari: Bool),
        fallbackMediaInfo: PulseMediaInfo?
    ) -> MusicSnapshot? {
        let js = """
        (function() {
            if (location.hostname.indexOf("music.yandex") === -1) return "";
            var sep = String.fromCharCode(30);
            var titleEl = document.querySelector('[data-test-id="TRACK_TITLE"], .track__title, .player-controls__track-container a');
            var artistEl = document.querySelector('[data-test-id="SEPARATED_ARTISTS_LIST"], .track__artists, .player-controls__track-container .d-artists');
            var title = titleEl ? titleEl.innerText.trim() : "";
            var artist = artistEl ? artistEl.innerText.trim() : "";
            if (!title && navigator.mediaSession && navigator.mediaSession.metadata) {
                title = navigator.mediaSession.metadata.title || "";
                artist = navigator.mediaSession.metadata.artist || "";
            }
            if (!title) return "";
            var playing = document.querySelector('[data-test-id="PAUSE_BUTTON"], .player-controls__btn_pause') !== null;
            var likedBtn = document.querySelector('[data-test-id="LIKE_BUTTON"], .d-like');
            var liked = likedBtn ? (likedBtn.getAttribute("aria-pressed") === "true" || likedBtn.classList.contains("d-like_on")) : false;
            var audio = document.querySelector("audio");
            var pos = audio ? (audio.currentTime || 0) : 0;
            var dur = audio ? (audio.duration || 0) : 0;
            if (!isFinite(dur)) dur = 0;
            if (audio && !audio.paused) playing = true;
            return (playing ? "1" : "0") + sep + title + sep + artist + sep + pos + sep + dur + sep + (liked ? "1" : "0");
        })();
        """
        guard let output = Self.runBrowserJS(appName: browser.appName, isSafari: browser.isSafari, js: js),
              !output.isEmpty else {
            return nil
        }

        let parts = output.components(separatedBy: Self.recordSeparator)
        guard parts.count >= 3 else { return nil }
        let isPlaying = parts[0] == "1"
        let title = parts[1].isEmpty ? (fallbackMediaInfo?.title ?? "") : parts[1]
        let artist = parts[2].isEmpty ? (fallbackMediaInfo?.artist ?? "") : parts[2]
        guard !title.isEmpty else { return nil }

        let pos = (parts.count >= 4 ? Double(parts[3]) : nil) ?? fallbackMediaInfo?.elapsedTime ?? 0
        let dur = (parts.count >= 5 ? Double(parts[4]) : nil) ?? fallbackMediaInfo?.duration ?? 0
        let liked = parts.count >= 6 ? (parts[5] == "1") : false

        let trackKey = Self.trackCacheKey(artist: artist, track: title)
        var artImage = fallbackMediaInfo?.artworkData.flatMap { NSImage(data: $0) }
        if artImage == nil {
            artImage = getCachedArtwork(for: trackKey)
                ?? resolveArtworkAsync(trackKey: trackKey, artist: artist, track: title)
        }

        return MusicSnapshot(
            activeApp: .yandexMusic,
            isPlaying: isPlaying,
            track: title,
            artist: artist,
            position: pos,
            duration: dur,
            currentLyric: nil,
            lyricLines: [],
            artwork: artImage,
            isLiked: liked,
            isShuffled: false,
            repeatMode: .off,
            hasMultiplePlayers: false,
            sourceBundleID: browser.bundleID,
            isYandexBrowserTab: true
        )
    }

    @discardableResult
    private static func runYandexBrowserJS(_ js: String) -> String? {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        for browser in browserBundleIDs where runningIDs.contains(browser.bundleID) {
            if let url = activeTabURL(appName: browser.appName, isSafari: browser.isSafari),
               url.contains(yandexHostPattern) {
                return runBrowserJS(appName: browser.appName, isSafari: browser.isSafari, js: js)
            }
        }
        return nil
    }

    private static func activeTabURL(appName: String, isSafari: Bool) -> String? {
        let script: String
        if isSafari {
            script = """
            tell application "Safari"
                if (count of windows) is 0 then return ""
                return URL of current tab of front window
            end tell
            """
        } else {
            script = """
            tell application "\(appName)"
                if (count of windows) is 0 then return ""
                return URL of active tab of front window
            end tell
            """
        }
        return executeAppleScriptSync(script)
    }

    private static func runBrowserJS(appName: String, isSafari: Bool, js: String) -> String? {
        let escaped = js
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
        let script: String
        if isSafari {
            script = """
            tell application "Safari"
                if (count of windows) is 0 then return ""
                set u to URL of current tab of front window
                if u does not contain "music.yandex." then return ""
                return do JavaScript "\(escaped)" in current tab of front window
            end tell
            """
        } else {
            script = """
            tell application "\(appName)"
                if (count of windows) is 0 then return ""
                set u to URL of active tab of front window
                if u does not contain "music.yandex." then return ""
                return execute active tab of front window javascript "\(escaped)"
            end tell
            """
        }
        return executeAppleScriptSync(script)
    }

    // MARK: - Spotify & Apple Music Queries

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
        return parseOutput(output, app: .spotify, fallbackArtworkData: nil)
    }

    private func queryAppleMusic(fallbackArtworkData: Data?) -> MusicSnapshot? {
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
        return parseOutput(output, app: .appleMusic, fallbackArtworkData: fallbackArtworkData)
    }

    private func parseOutput(_ raw: String, app: MusicPlayerApp, fallbackArtworkData: Data?) -> MusicSnapshot? {
        let parts = raw.components(separatedBy: Self.recordSeparator)
        guard parts.count >= 5 else { return nil }
        let isPlaying = parts[0].lowercased() == "playing"
        let trackName = parts[1]
        let artistName = parts[2]
        let pos = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let artURL = parts.count >= 6 ? parts[5].trimmingCharacters(in: .whitespacesAndNewlines) : ""

        let trackKey = Self.trackCacheKey(artist: artistName, track: trackName)
        var artImage: NSImage? = nil
        if !artURL.isEmpty {
            artImage = cachedArtwork(for: artURL)
        }
        if artImage == nil, let data = fallbackArtworkData, let img = NSImage(data: data) {
            artImage = img
            storeArtwork(img, for: trackKey)
        }
        if artImage == nil, app == .appleMusic {
            artImage = getCachedArtwork(for: trackKey)
                ?? resolveArtworkAsync(trackKey: trackKey, artist: artistName, track: trackName)
        }

        let scriptLiked = parts.count >= 7 ? (parts[6].trimmingCharacters(in: .whitespacesAndNewlines) == "1") : false
        let isLiked: Bool
        if app == .spotify, let cachedLike = Self.optimisticLikeState(for: trackKey) {
            isLiked = cachedLike
        } else {
            isLiked = scriptLiked
        }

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
            track: trackName,
            artist: artistName,
            position: pos,
            duration: dur,
            currentLyric: nil,
            lyricLines: [],
            artwork: artImage,
            isLiked: isLiked,
            isShuffled: isShuffled,
            repeatMode: repeatMode
        )
    }

    // MARK: - Optimistic Like Cache

    private static func trackCacheKey(artist: String, track: String) -> String {
        "\(artist.lowercased())::\(track.lowercased())"
    }

    private static func optimisticLikeState(for trackKey: String) -> Bool? {
        optimisticLock.lock()
        defer { optimisticLock.unlock() }
        return optimisticLikeCache[trackKey]
    }

    private static func setOptimisticLikeState(_ liked: Bool, for trackKey: String) {
        optimisticLock.lock()
        if optimisticLikeCache.count > 50 {
            optimisticLikeCache.removeAll()
        }
        optimisticLikeCache[trackKey] = liked
        optimisticLock.unlock()
    }

    // MARK: - Artwork Cache & Resolution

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
        Self.notifyDidChange()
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
                set sep to character id 30
                tell application "Spotify"
                    if player state is stopped then return ""
                    return (name of current track) & sep & (artist of current track) & sep & (artwork url of current track)
                end tell
                """
                if let output = self.runAppleScript(script), !output.isEmpty {
                    let parts = output.components(separatedBy: Self.recordSeparator)
                    if parts.count >= 3 {
                        let spTrack = parts[0].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let spArtist = parts[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let urlStr = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
                        let targetTrack = track.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let targetArtist = artist.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

                        let trackMatches = !targetTrack.isEmpty && (spTrack == targetTrack || spTrack.contains(targetTrack) || targetTrack.contains(spTrack))
                        let artistMatches = targetArtist.isEmpty || spArtist == targetArtist || spArtist.contains(targetArtist) || targetArtist.contains(spArtist)

                        if trackMatches && artistMatches, !urlStr.isEmpty, let url = URL(string: urlStr) {
                            self.downloadArtworkImage(from: url, cacheKey: trackKey) { success in
                                if !success {
                                    self.fetchITunesArtwork(trackKey: trackKey, artist: artist, track: track)
                                }
                            }
                            return
                        }
                    }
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
                  let artStr = results.first?["artworkUrl100"] as? String else {
                self.clearInFlightArtwork(trackKey)
                return
            }

            // Request higher resolution cover art (600x600) for the large lyrics popup
            let hiResStr = artStr.replacingOccurrences(of: "100x100bb", with: "600x600bb")
            guard let artURL = URL(string: hiResStr) ?? URL(string: artStr) else {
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

    // MARK: - Serialized NSAppleScript Execution

    private func runAppleScript(_ source: String) -> String? {
        Self.executeAppleScriptSync(source)
    }

    private static func executeAppleScriptSync(_ source: String) -> String? {
        let block = { () -> String? in
            var error: NSDictionary?
            guard let script = NSAppleScript(source: source) else { return nil }
            let descriptor = script.executeAndReturnError(&error)
            if let err = error, err.count > 0 {
                return nil
            }
            return descriptor.stringValue
        }

        if DispatchQueue.getSpecific(key: appleScriptQueueKey) == true {
            return block()
        } else {
            return appleScriptQueue.sync(execute: block)
        }
    }
}
