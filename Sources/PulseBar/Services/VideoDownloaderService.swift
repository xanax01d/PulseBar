import AppKit
import Foundation

enum DownloadFormat: String {
    case mp4 = "MP4"
    case mp3 = "MP3"
}

struct DownloadedHistoryItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let name: String
    let size: String
}

struct DownloadRadarSnapshot {
    var clipboardURL: String? = nil
    var clipboardHost: String = ""
    var mediaLabel: String? = nil
    var isDirectFile: Bool = false
    var isDownloading: Bool = false
    var progress: Double = 0
    var statusText: String = ""
    var isError: Bool = false
    var format: DownloadFormat = .mp4
    var latestFileURL: URL? = nil
    var latestFileName: String = ""
    var latestFileSize: String = ""
    var recentDownloads: [DownloadedHistoryItem] = []
}

final class VideoDownloaderService: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static weak var sharedInstance: VideoDownloaderService?

    @Published var detectedClipboardURL: String? = nil
    @Published var detectedMediaLabel: String? = nil
    @Published var activeDownloadProgress: Double? = nil
    @Published var isDownloading: Bool = false

    private static let directExtensions: Set<String> = [
        "zip", "dmg", "pkg", "pdf", "gz", "tar", "tgz", "xz", "7z", "rar",
        "mp4", "mov", "mp3", "wav", "flac", "m4a", "png", "jpg", "jpeg",
        "webp", "iso", "ipa", "apk", "csv", "json"
    ]

    private let queue = DispatchQueue(label: "com.pulsebar.downloader", qos: .utility)
    private let lock = NSLock()
    private var currentProcess: Process?
    private var currentDownloadTask: URLSessionDownloadTask?
    private var directSession: URLSession?
    private var directUpdateHandler: (() -> Void)?
    private var directTargetName: String = ""

    private var downloadingFlag = false
    private var progress: Double = 0
    private var statusText: String = ""
    private var isError = false
    private var format: DownloadFormat = .mp4
    private var downloadStartedAt: Date? = nil
    private var history: [DownloadedHistoryItem] = []
    private var lastChangeCount: Int = -1
    private var dismissedClipboardURL: String? = nil
    private var clipboardTimer: Timer?

    override init() {
        super.init()
        Self.sharedInstance = self
        DispatchQueue.main.async { [weak self] in
            self?.startClipboardMonitor()
        }
    }

    deinit {
        clipboardTimer?.invalidate()
    }

    private func startClipboardMonitor() {
        checkClipboard()
        clipboardTimer?.invalidate()
        clipboardTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkClipboard()
        }
    }

    func checkClipboard() {
        let pasteboard = NSPasteboard.general
        let currentCount = pasteboard.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        let clipStr = pasteboard.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if let match = Self.detectMediaInfo(from: clipStr) {
            if match.url != dismissedClipboardURL {
                detectedClipboardURL = match.url
                detectedMediaLabel = match.label
            }
        } else {
            dismissedClipboardURL = nil
            detectedClipboardURL = nil
            detectedMediaLabel = nil
        }
    }

    func dismissDetectedClipboardURL() {
        let current = detectedClipboardURL ?? NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let current, !current.isEmpty {
            dismissedClipboardURL = current
        }
        detectedClipboardURL = nil
        detectedMediaLabel = nil
    }

    func downloadDetectedClipboardURL(onUpdate: @escaping () -> Void = {}) {
        guard let url = detectedClipboardURL else { return }
        dismissDetectedClipboardURL()
        startDownload(url: url, onUpdate: onUpdate)
    }

    private func publishDownloadState(downloading: Bool, progress: Double?) {
        DispatchQueue.main.async {
            self.isDownloading = downloading
            self.activeDownloadProgress = downloading ? progress.map { min(1.0, max(0.0, $0)) } : nil
        }
    }

    private var ytDlpPath: String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.config/pulsebar/bin/yt-dlp",
            "/opt/homebrew/bin/yt-dlp",
            "/usr/local/bin/yt-dlp"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private var ffmpegPath: String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.config/pulsebar/bin/ffmpeg",
            "/opt/homebrew/bin/ffmpeg",
            "/usr/local/bin/ffmpeg"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func toggleFormat() {
        lock.lock()
        format = (format == .mp4) ? .mp3 : .mp4
        lock.unlock()
    }

    func fetchSnapshot(completion: @escaping (DownloadRadarSnapshot) -> Void) {
        checkClipboard()
        let clipStr = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var validURL: String? = nil
        var host = ""
        var mediaLabel: String? = nil
        var direct = false

        if clipStr != dismissedClipboardURL,
           let url = URL(string: clipStr),
           let scheme = url.scheme?.lowercased(),
           (scheme == "http" || scheme == "https"),
           let h = url.host {
            validURL = clipStr
            host = h.replacingOccurrences(of: "www.", with: "")
            mediaLabel = Self.detectMediaInfo(from: clipStr)?.label
            direct = Self.isDirectDownloadURL(url)
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            let latest = self.findLatestDownload()
            self.lock.lock()
            let snap = DownloadRadarSnapshot(
                clipboardURL: validURL,
                clipboardHost: host,
                mediaLabel: mediaLabel,
                isDirectFile: direct,
                isDownloading: self.downloadingFlag,
                progress: self.progress,
                statusText: self.statusText,
                isError: self.isError,
                format: self.format,
                latestFileURL: latest?.url,
                latestFileName: latest?.name ?? "",
                latestFileSize: latest?.size ?? "",
                recentDownloads: self.history
            )
            self.lock.unlock()
            DispatchQueue.main.async {
                completion(snap)
            }
        }
    }

    func startDownload(url: String, onUpdate: @escaping () -> Void) {
        lock.lock()
        guard !downloadingFlag else {
            lock.unlock()
            return
        }
        let chosenFormat = format
        lock.unlock()

        if let parsed = URL(string: url), Self.isDirectDownloadURL(parsed) {
            startDirectDownload(url: parsed, onUpdate: onUpdate)
            return
        }

        guard let bin = ytDlpPath else {
            lock.lock()
            statusText = "yt-dlp не найден"
            isError = true
            lock.unlock()
            publishDownloadState(downloading: false, progress: nil)
            onUpdate()
            return
        }

        lock.lock()
        downloadingFlag = true
        progress = 0
        statusText = "Старт..."
        isError = false
        downloadStartedAt = Date()
        lock.unlock()
        publishDownloadState(downloading: true, progress: 0)
        onUpdate()

        queue.async { [weak self] in
            guard let self = self else { return }
            let downloadsDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path
            let ffmpeg = self.ffmpegPath

            var args: [String] = ["--newline", "--no-playlist"]
            if chosenFormat == .mp3 {
                if let ff = ffmpeg {
                    args += ["-x", "--audio-format", "mp3", "--audio-quality", "0", "--ffmpeg-location", ff]
                } else {
                    args += ["-f", "ba"]
                }
            } else {
                if let ff = ffmpeg {
                    args += ["-f", "bv*[ext=mp4]+ba[ext=m4a]/b[ext=mp4]/best", "--merge-output-format", "mp4", "--ffmpeg-location", ff]
                } else {
                    args += ["-f", "b[ext=mp4]/best"]
                }
            }
            args += ["-o", "\(downloadsDir)/%(title).60s.%(ext)s", url]

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: bin)
            proc.arguments = args

            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            self.lock.lock()
            self.currentProcess = proc
            self.lock.unlock()

            var lastErrorLine = ""
            pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
                guard let self = self else { return }
                let data = handle.availableData
                guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
                for rawLine in chunk.split(separator: "\n", omittingEmptySubsequences: true) {
                    let line = String(rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
                    if line.contains("ERROR:") {
                        lastErrorLine = line.replacingOccurrences(of: "ERROR:", with: "").trimmingCharacters(in: .whitespaces)
                    } else if !line.isEmpty && !line.hasPrefix("[download]") {
                        lastErrorLine = line
                    }
                    if let pct = Self.parseProgress(from: line) {
                        self.lock.lock()
                        self.progress = pct
                        self.statusText = "\(Int((pct * 100).rounded()))%"
                        self.lock.unlock()
                        self.publishDownloadState(downloading: true, progress: pct)
                        DispatchQueue.main.async { onUpdate() }
                    }
                }
            }

            var launchFailed = false
            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {
                launchFailed = true
                lastErrorLine = error.localizedDescription
            }

            pipe.fileHandleForReading.readabilityHandler = nil
            self.lock.lock()
            self.currentProcess = nil
            let wasCancelled = !self.downloadingFlag
            let success = !launchFailed && proc.terminationStatus == 0 && !wasCancelled
            self.downloadingFlag = false
            self.progress = success ? 1.0 : 0.0
            if wasCancelled {
                self.statusText = "Отменено"
                self.isError = false
            } else if success {
                self.statusText = "Готово!"
                self.isError = false
            } else {
                let errText = lastErrorLine.isEmpty ? "Ошибка загрузки" : lastErrorLine
                self.statusText = errText.count > 28 ? String(errText.prefix(27)) + "…" : errText
                self.isError = true
            }
            self.lock.unlock()
            self.publishDownloadState(downloading: false, progress: nil)

            if success, let latest = self.findLatestDownload() {
                self.recordHistory(url: latest.url, name: latest.name, size: latest.size)
            }
            DispatchQueue.main.async { onUpdate() }
        }
    }

    private func startDirectDownload(url: URL, onUpdate: @escaping () -> Void) {
        lock.lock()
        downloadingFlag = true
        progress = 0
        statusText = "0%"
        isError = false
        downloadStartedAt = Date()
        directUpdateHandler = onUpdate
        let name = url.lastPathComponent.isEmpty ? "download" : url.lastPathComponent
        directTargetName = name
        lock.unlock()
        publishDownloadState(downloading: true, progress: 0)
        onUpdate()

        let config = URLSessionConfiguration.default
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        let task = session.downloadTask(with: url)
        lock.lock()
        directSession = session
        currentDownloadTask = task
        lock.unlock()
        task.resume()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let pct = min(1.0, max(0.0, Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)))
        lock.lock()
        progress = pct
        statusText = "\(Int((pct * 100).rounded()))%"
        let cb = directUpdateHandler
        lock.unlock()
        publishDownloadState(downloading: true, progress: pct)
        if let cb = cb {
            DispatchQueue.main.async { cb() }
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let downloadsDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        lock.lock()
        let baseName = directTargetName.isEmpty ? (downloadTask.response?.suggestedFilename ?? "download") : directTargetName
        lock.unlock()

        let dest = uniqueDestinationURL(in: downloadsDir, fileName: baseName)
        do {
            try FileManager.default.moveItem(at: location, to: dest)
            let attrs = try? FileManager.default.attributesOfItem(atPath: dest.path)
            let sizeBytes = (attrs?[.size] as? Int) ?? 0
            let sizeStr = Self.formatSize(sizeBytes)
            recordHistory(url: dest, name: dest.lastPathComponent, size: sizeStr)

            lock.lock()
            downloadingFlag = false
            progress = 1.0
            statusText = "Готово!"
            isError = false
            currentDownloadTask = nil
            let cb = directUpdateHandler
            directUpdateHandler = nil
            lock.unlock()
            publishDownloadState(downloading: false, progress: nil)
            session.finishTasksAndInvalidate()
            if let cb = cb { DispatchQueue.main.async { cb() } }
        } catch {
            lock.lock()
            downloadingFlag = false
            progress = 0
            statusText = "Ошибка сохранения"
            isError = true
            currentDownloadTask = nil
            let cb = directUpdateHandler
            directUpdateHandler = nil
            lock.unlock()
            publishDownloadState(downloading: false, progress: nil)
            session.finishTasksAndInvalidate()
            if let cb = cb { DispatchQueue.main.async { cb() } }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error = error else { return }
        let nsErr = error as NSError
        lock.lock()
        let wasCancelled = nsErr.code == NSURLErrorCancelled
        downloadingFlag = false
        progress = 0
        statusText = wasCancelled ? "Отменено" : String(error.localizedDescription.prefix(28))
        isError = !wasCancelled
        currentDownloadTask = nil
        let cb = directUpdateHandler
        directUpdateHandler = nil
        lock.unlock()
        publishDownloadState(downloading: false, progress: nil)
        session.finishTasksAndInvalidate()
        if let cb = cb { DispatchQueue.main.async { cb() } }
    }

    func cancelDownload() {
        lock.lock()
        let proc = currentProcess
        let task = currentDownloadTask
        let startedAt = downloadStartedAt
        currentProcess = nil
        currentDownloadTask = nil
        downloadingFlag = false
        progress = 0
        statusText = "Отменено"
        isError = false
        lock.unlock()
        publishDownloadState(downloading: false, progress: nil)

        proc?.terminate()
        task?.cancel()

        queue.async {
            Self.cleanupTempFiles(since: startedAt)
        }
    }

    func openFile(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    private func recordHistory(url: URL, name: String, size: String) {
        lock.lock()
        history.removeAll { $0.url == url }
        history.insert(DownloadedHistoryItem(id: UUID(), url: url, name: name, size: size), at: 0)
        if history.count > 5 {
            history = Array(history.prefix(5))
        }
        lock.unlock()
    }

    private static func cleanupTempFiles(since: Date?) {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let cutoff = since ?? Date().addingTimeInterval(-3600)
        for url in urls {
            let ext = url.pathExtension.lowercased()
            if ext == "part" || ext == "ytdl" {
                if let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
                   let mtime = vals.contentModificationDate,
                   mtime >= cutoff.addingTimeInterval(-2) {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }
    }

    private func uniqueDestinationURL(in dir: URL, fileName: String) -> URL {
        let fm = FileManager.default
        var candidate = dir.appendingPathComponent(fileName)
        if !fm.fileExists(atPath: candidate.path) { return candidate }
        let stem = candidate.deletingPathExtension().lastPathComponent
        let ext = candidate.pathExtension
        for idx in 1...99 {
            let nextName = ext.isEmpty ? "\(stem)-\(idx)" : "\(stem)-\(idx).\(ext)"
            candidate = dir.appendingPathComponent(nextName)
            if !fm.fileExists(atPath: candidate.path) { return candidate }
        }
        return candidate
    }

    private static func isDirectDownloadURL(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return directExtensions.contains(ext)
    }

    static func detectMediaInfo(from rawString: String) -> (url: String, label: String)? {
        let trimmed = rawString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard
            let url = URL(string: trimmed),
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            let rawHost = url.host?.lowercased()
        else {
            return nil
        }

        let host = rawHost
            .replacingOccurrences(of: #"^(www\.|m\.)"#, with: "", options: .regularExpression)

        if host == "youtube.com" || host == "youtu.be" || host == "music.youtube.com" {
            return (trimmed, "YouTube")
        }
        if host == "twitch.tv" || host == "clips.twitch.tv" {
            return (trimmed, "Twitch")
        }
        if host == "tiktok.com" || host == "vm.tiktok.com" || host == "vt.tiktok.com" {
            return (trimmed, "TikTok")
        }
        if host == "vimeo.com" || host == "player.vimeo.com" {
            return (trimmed, "Vimeo")
        }
        if (host == "instagram.com" || host == "instagr.am"),
           url.path.lowercased().contains("/reel") {
            return (trimmed, "IG Reels")
        }
        return nil
    }

    private func findLatestDownload() -> (url: URL, name: String, size: String)? {
        let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return nil
        }

        let sorted = urls.compactMap { url -> (URL, Date, Int)? in
            let ext = url.pathExtension.lowercased()
            if ext == "part" || ext == "ytdl" { return nil }
            guard let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey]),
                  vals.isDirectory != true,
                  let date = vals.contentModificationDate else { return nil }
            return (url, date, vals.fileSize ?? 0)
        }.sorted { $0.1 > $1.1 }

        guard let top = sorted.first else { return nil }
        return (top.0, top.0.lastPathComponent, Self.formatSize(top.2))
    }

    private static func formatSize(_ bytes: Int) -> String {
        let mb = Double(bytes) / 1_048_576.0
        if mb >= 1024 {
            return String(format: "%.1fG", mb / 1024.0)
        } else if mb >= 1 {
            return String(format: "%.0fM", mb)
        } else {
            return String(format: "%.0fK", Double(bytes) / 1024.0)
        }
    }

    private static func parseProgress(from text: String) -> Double? {
        guard let range = text.range(of: #"(\d{1,3}(?:\.\d+)?)%"#, options: .regularExpression) else {
            return nil
        }
        let numStr = String(text[range]).replacingOccurrences(of: "%", with: "")
        guard let val = Double(numStr) else { return nil }
        return min(1.0, max(0.0, val / 100.0))
    }
}
