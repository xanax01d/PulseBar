import AppKit
import Foundation

struct DownloadRadarSnapshot {
    var clipboardURL: String? = nil
    var clipboardHost: String = ""
    var isDownloading: Bool = false
    var progress: Double = 0
    var statusText: String = ""
    var latestFileURL: URL? = nil
    var latestFileName: String = ""
    var latestFileSize: String = ""
}

final class VideoDownloaderService {
    private let queue = DispatchQueue(label: "com.pulsebar.downloader", qos: .utility)
    private var currentProcess: Process?
    private var isDownloading = false
    private var progress: Double = 0
    private var statusText: String = ""

    private var ytDlpPath: String? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "\(home)/.config/pulsebar/bin/yt-dlp",
            "/opt/homebrew/bin/yt-dlp",
            "/usr/local/bin/yt-dlp"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    func fetchSnapshot(completion: @escaping (DownloadRadarSnapshot) -> Void) {
        let clipStr = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var validURL: String? = nil
        var host = ""

        if let url = URL(string: clipStr),
           let scheme = url.scheme?.lowercased(),
           (scheme == "http" || scheme == "https"),
           let h = url.host {
            validURL = clipStr
            host = h.replacingOccurrences(of: "www.", with: "")
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            let latest = self.findLatestDownload()
            let snap = DownloadRadarSnapshot(
                clipboardURL: validURL,
                clipboardHost: host,
                isDownloading: self.isDownloading,
                progress: self.progress,
                statusText: self.statusText,
                latestFileURL: latest?.url,
                latestFileName: latest?.name ?? "",
                latestFileSize: latest?.size ?? ""
            )
            DispatchQueue.main.async {
                completion(snap)
            }
        }
    }

    func startDownload(url: String, onUpdate: @escaping () -> Void) {
        guard !isDownloading else { return }
        guard let bin = ytDlpPath else {
            statusText = "yt-dlp не найден"
            onUpdate()
            return
        }

        isDownloading = true
        progress = 0
        statusText = "Старт..."
        onUpdate()

        queue.async { [weak self] in
            guard let self = self else { return }
            let downloadsDir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads").path

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: bin)
            proc.arguments = [
                "--newline",
                "--no-playlist",
                "-f", "b[ext=mp4]/best",
                "-o", "\(downloadsDir)/%(title).60s.%(ext)s",
                url
            ]

            let pipe = Pipe()
            proc.standardOutput = pipe
            proc.standardError = pipe
            self.currentProcess = proc

            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty, let line = String(data: data, encoding: .utf8) else { return }
                if let pct = Self.parseProgress(from: line) {
                    self.progress = pct
                    self.statusText = "\(Int((pct * 100).rounded()))%"
                    DispatchQueue.main.async { onUpdate() }
                }
            }

            do {
                try proc.run()
                proc.waitUntilExit()
            } catch {
                self.statusText = "Ошибка запуска"
            }

            pipe.fileHandleForReading.readabilityHandler = nil
            self.currentProcess = nil
            let success = proc.terminationStatus == 0
            self.isDownloading = false
            self.progress = success ? 1.0 : 0.0
            self.statusText = success ? "Готово!" : "Ошибка"
            DispatchQueue.main.async { onUpdate() }
        }
    }

    func cancelDownload() {
        currentProcess?.terminate()
        currentProcess = nil
        isDownloading = false
        progress = 0
        statusText = "Отменено"
    }

    func openFile(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func revealInFinder(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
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
            guard let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isDirectoryKey]),
                  vals.isDirectory != true,
                  let date = vals.contentModificationDate else { return nil }
            return (url, date, vals.fileSize ?? 0)
        }.sorted { $0.1 > $1.1 }

        guard let top = sorted.first else { return nil }
        let mb = Double(top.2) / 1_048_576.0
        let sizeStr = mb >= 1024
            ? String(format: "%.1fG", mb / 1024.0)
            : (mb >= 1 ? String(format: "%.0fM", mb) : String(format: "%.0fK", Double(top.2) / 1024.0))
        return (top.0, top.0.lastPathComponent, sizeStr)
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
