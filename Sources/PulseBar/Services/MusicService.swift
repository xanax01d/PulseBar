import AppKit
import Foundation

enum MusicPlayerApp: String {
    case system = "System"
    case spotify = "Spotify"
    case appleMusic = "Music"
    case none = ""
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

    var hasTrack: Bool {
        !track.isEmpty
    }

    var progress: Double {
        guard duration > 0 else { return 0 }
        return min(1.0, max(0.0, position / duration))
    }
}

final class MusicService {
    private let lyricsService = LyricsService()
    private var currentLyricsKey: String = ""
    private var currentLyrics: [LyricLine] = []
    private var artworkCache: [String: NSImage] = [:]
    private var inFlightArtworks: Set<String> = []
    private let queue = DispatchQueue(label: "com.pulsebar.music", qos: .utility)

    func fetchSnapshot(completion: @escaping (MusicSnapshot) -> Void) {
        PulseMediaRemoteBridge.fetchNowPlaying { [weak self] mediaInfo in
            guard let self = self else { return }
            if let info = mediaInfo, !info.title.isEmpty {
                let trackKey = "\(info.artist.lowercased())::\(info.title.lowercased())"
                var artImage = info.artworkData.flatMap { NSImage(data: $0) }
                if artImage == nil {
                    artImage = self.artworkCache[trackKey] ?? self.resolveArtworkAsync(trackKey: trackKey, artist: info.artist, track: info.title)
                }
                var snap = MusicSnapshot(
                    activeApp: .system,
                    isPlaying: info.isPlaying,
                    track: info.title,
                    artist: info.artist,
                    position: info.elapsedTime,
                    duration: info.duration,
                    currentLyric: nil,
                    artwork: artImage
                )
                self.attachLyrics(to: &snap)
                DispatchQueue.main.async {
                    completion(snap)
                }
                return
            }

            // Fallback to Spotify / Apple Music via AppleScript
            self.queue.async {
                let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
                var snap = MusicSnapshot()
                if runningIDs.contains("com.spotify.client"), let spotifySnap = self.querySpotify() {
                    snap = spotifySnap
                } else if runningIDs.contains("com.apple.Music"), let appleSnap = self.queryAppleMusic() {
                    snap = appleSnap
                }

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
        if key != currentLyricsKey {
            currentLyricsKey = key
            currentLyrics = []
            lyricsService.lyrics(for: snap.artist, track: snap.track) { [weak self] lines in
                if self?.currentLyricsKey == key {
                    self?.currentLyrics = lines
                }
            }
        }
        snap.currentLyric = lyricsService.currentLine(in: currentLyrics, at: snap.position)
    }

    func togglePlayPause(app: MusicPlayerApp) {
        if app == .spotify || app == .appleMusic {
            runCommand(app: app, command: "playpause")
        } else {
            PulseMediaRemoteBridge.sendPlayPause()
        }
    }

    func nextTrack(app: MusicPlayerApp) {
        if app == .spotify || app == .appleMusic {
            runCommand(app: app, command: "next track")
        } else {
            PulseMediaRemoteBridge.sendNextTrack()
        }
    }

    func previousTrack(app: MusicPlayerApp) {
        if app == .spotify || app == .appleMusic {
            runCommand(app: app, command: "previous track")
        } else {
            PulseMediaRemoteBridge.sendPreviousTrack()
        }
    }

    func seek(app: MusicPlayerApp, to seconds: TimeInterval) {
        let sec = max(0, seconds)
        if app == .spotify || app == .appleMusic {
            queue.async {
                let script = """
                tell application "\(app.rawValue)"
                    set player position to \(sec)
                end tell
                """
                _ = self.runAppleScript(script)
            }
        } else {
            PulseMediaRemoteBridge.setElapsedTime(sec)
        }
    }

    private func runCommand(app: MusicPlayerApp, command: String) {
        queue.async {
            let script = """
            tell application "\(app.rawValue)"
                \(command)
            end tell
            """
            _ = self.runAppleScript(script)
        }
    }

    private func querySpotify() -> MusicSnapshot? {
        let script = """
        tell application "Spotify"
            set pState to player state as string
            if pState is "stopped" then return ""
            set tName to name of current track
            set aName to artist of current track
            set tDur to (duration of current track) / 1000.0
            set pPos to player position
            set artUrl to artwork url of current track
            return pState & "||" & tName & "||" & aName & "||" & (pPos as string) & "||" & (tDur as string) & "||" & artUrl
        end tell
        """
        guard let output = runAppleScript(script), !output.isEmpty else { return nil }
        return parseOutput(output, app: .spotify)
    }

    private func queryAppleMusic() -> MusicSnapshot? {
        let script = """
        tell application "Music"
            set pState to player state as string
            if pState is "stopped" then return ""
            set tName to name of current track
            set aName to artist of current track
            set tDur to duration of current track
            set pPos to player position
            return pState & "||" & tName & "||" & aName & "||" & (pPos as string) & "||" & (tDur as string)
        end tell
        """
        guard let output = runAppleScript(script), !output.isEmpty else { return nil }
        return parseOutput(output, app: .appleMusic)
    }

    private func parseOutput(_ raw: String, app: MusicPlayerApp) -> MusicSnapshot? {
        let parts = raw.components(separatedBy: "||")
        guard parts.count >= 5 else { return nil }
        let isPlaying = parts[0].lowercased() == "playing"
        let pos = Double(parts[3].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let artURL = parts.count >= 6 ? parts[5].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        let artImage = artURL.isEmpty ? nil : cachedArtwork(for: artURL)
        return MusicSnapshot(
            activeApp: app,
            isPlaying: isPlaying,
            track: parts[1],
            artist: parts[2],
            position: pos,
            duration: dur,
            currentLyric: nil,
            artwork: artImage
        )
    }

    private func resolveArtworkAsync(trackKey: String, artist: String, track: String) -> NSImage? {
        if let cached = artworkCache[trackKey] {
            return cached
        }
        guard !inFlightArtworks.contains(trackKey) else { return nil }
        inFlightArtworks.insert(trackKey)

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
                   let url = URL(string: urlStr),
                   let data = try? Data(contentsOf: url),
                   let img = NSImage(data: data) {
                    DispatchQueue.main.async {
                        self.artworkCache[trackKey] = img
                        self.inFlightArtworks.remove(trackKey)
                    }
                    return
                }
            }

            // Fallback to iTunes Search API for any player/browser
            var comps = URLComponents(string: "https://itunes.apple.com/search")!
            comps.queryItems = [
                URLQueryItem(name: "term", value: "\(artist) \(track)"),
                URLQueryItem(name: "entity", value: "song"),
                URLQueryItem(name: "limit", value: "1")
            ]
            if let url = comps.url {
                URLSession.shared.dataTask(with: url) { data, _, _ in
                    var loadedImg: NSImage? = nil
                    if let data = data,
                       let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let results = json["results"] as? [[String: Any]],
                       let artStr = results.first?["artworkUrl100"] as? String,
                       let artURL = URL(string: artStr),
                       let imgData = try? Data(contentsOf: artURL) {
                        loadedImg = NSImage(data: imgData)
                    }
                    DispatchQueue.main.async {
                        if let img = loadedImg {
                            self.artworkCache[trackKey] = img
                        }
                        self.inFlightArtworks.remove(trackKey)
                    }
                }.resume()
            } else {
                DispatchQueue.main.async {
                    self.inFlightArtworks.remove(trackKey)
                }
            }
        }
        return nil
    }

    private func cachedArtwork(for urlString: String) -> NSImage? {
        if let img = artworkCache[urlString] {
            return img
        }
        guard !inFlightArtworks.contains(urlString), let url = URL(string: urlString) else {
            return nil
        }
        inFlightArtworks.insert(urlString)
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            DispatchQueue.main.async {
                self?.inFlightArtworks.remove(urlString)
                if let data = data, let img = NSImage(data: data) {
                    self?.artworkCache[urlString] = img
                }
            }
        }.resume()
        return nil
    }

    private func runAppleScript(_ source: String) -> String? {
        var error: NSDictionary?
        guard let script = NSAppleScript(source: source) else { return nil }
        let descriptor = script.executeAndReturnError(&error)
        return descriptor.stringValue
    }
}
