import AppKit
import ApplicationServices
import Foundation

struct AppBadgeNotification: Identifiable {
    let id: String
    let appName: String
    let bundleID: String
    let badgeText: String
    let icon: NSImage?
}

struct CapturedNotification: Identifiable, Equatable {
    let id: UUID
    let appName: String
    let title: String
    let body: String
    let timestamp: Date
    let bundleID: String?
    let icon: NSImage?

    static func == (lhs: CapturedNotification, rhs: CapturedNotification) -> Bool {
        lhs.id == rhs.id
    }
}

private struct StoredNotification: Codable {
    let id: UUID
    let appName: String
    let title: String
    let body: String
    let timestamp: Date
    let bundleID: String?
}

final class NotificationFeedService {
    static weak var sharedInstance: NotificationFeedService?

    static let storageURL: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/pulsebar/notifications.json")
    }()

    private static let maxStored = 50
    private static let repeatCooldown: TimeInterval = 60.0

    private let queue = DispatchQueue(label: "com.pulsebar.notifications", qos: .utility)
    private let lock = NSLock()
    private var captured: [CapturedNotification] = []
    private var seenKeys: [String: Date] = [:]

    init() {
        Self.sharedInstance = self
        loadPersistedNotifications()
    }

    func getCapturedNotifications() -> [CapturedNotification] {
        lock.lock()
        defer { lock.unlock() }
        return captured
    }

    func clearCaptured() {
        lock.lock()
        captured.removeAll()
        seenKeys.removeAll()
        lock.unlock()
        savePersistedNotifications()
    }

    func dismissNotification(id: UUID) {
        lock.lock()
        captured.removeAll { $0.id == id }
        lock.unlock()
        savePersistedNotifications()
    }

    func addTestNotification() {
        let item = CapturedNotification(
            id: UUID(),
            appName: "PulseBar",
            title: "Уведомления подключены",
            body: "Входящие баннеры macOS будут автоматически попадать сюда с текстом и временем.",
            timestamp: Date(),
            bundleID: Bundle.main.bundleIdentifier,
            icon: NSImage(systemSymbolName: "waveform.path.ecg", accessibilityDescription: nil)
        )
        lock.lock()
        captured.insert(item, at: 0)
        if captured.count > Self.maxStored {
            captured = Array(captured.prefix(Self.maxStored))
        }
        lock.unlock()
        savePersistedNotifications()
    }

    func pollBannersIfTrusted() {
        guard AXIsProcessTrusted() else { return }
        guard let ncApp = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.notificationcenterui").first else {
            return
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            let axApp = AXUIElementCreateApplication(ncApp.processIdentifier)
            var windowsRef: CFTypeRef?
            let err = AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &windowsRef)
            guard err == .success, let windows = windowsRef as? [AXUIElement] else { return }

            let now = Date()
            var newItems: [CapturedNotification] = []

            for win in windows {
                var texts: [String] = []
                self.collectTexts(from: win, into: &texts, depth: 0)
                let cleaned = texts
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty && $0 != "Notification Center" && $0 != "Центр уведомлений" }

                guard cleaned.count >= 2 else { continue }
                let appName = cleaned[0]
                let title = cleaned.count >= 2 ? cleaned[1] : ""
                let body = cleaned.count >= 3 ? cleaned[2...].joined(separator: " ") : ""
                let dedupeKey = "\(appName)::\(title)::\(body)"

                self.lock.lock()
                let lastSeen = self.seenKeys[dedupeKey]
                let shouldCapture = lastSeen == nil || now.timeIntervalSince(lastSeen!) >= Self.repeatCooldown
                if shouldCapture {
                    self.seenKeys[dedupeKey] = now
                }
                self.lock.unlock()

                if shouldCapture {
                    let matchingApp = NSWorkspace.shared.runningApplications.first {
                        ($0.localizedName ?? "").lowercased() == appName.lowercased()
                    }
                    newItems.append(
                        CapturedNotification(
                            id: UUID(),
                            appName: appName,
                            title: title,
                            body: body,
                            timestamp: now,
                            bundleID: matchingApp?.bundleIdentifier,
                            icon: matchingApp?.icon
                        )
                    )
                }
            }

            // Prune stale dedupe keys older than 120s
            self.lock.lock()
            self.seenKeys = self.seenKeys.filter { now.timeIntervalSince($0.value) < 120.0 }
            if !newItems.isEmpty {
                self.captured.insert(contentsOf: newItems, at: 0)
                if self.captured.count > Self.maxStored {
                    self.captured = Array(self.captured.prefix(Self.maxStored))
                }
            }
            self.lock.unlock()

            if !newItems.isEmpty {
                self.savePersistedNotifications()
            }
        }
    }

    private func collectTexts(from element: AXUIElement, into result: inout [String], depth: Int) {
        if depth > 10 { return }

        for attr in [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute] {
            var valRef: CFTypeRef?
            if AXUIElementCopyAttributeValue(element, attr as CFString, &valRef) == .success,
               let str = valRef as? String, !str.isEmpty {
                if !result.contains(str) {
                    result.append(str)
                }
            }
        }

        var childrenRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &childrenRef) == .success,
           let children = childrenRef as? [AXUIElement] {
            for child in children {
                collectTexts(from: child, into: &result, depth: depth + 1)
            }
        }
    }

    func fetchBadges(completion: @escaping ([AppBadgeNotification]) -> Void) {
        let regularApps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && $0.bundleIdentifier != nil
        }

        queue.async {
            let labelByPID = Self.queryAllStatusLabels()
            var badges: [AppBadgeNotification] = []

            for app in regularApps {
                guard let bundleID = app.bundleIdentifier else { continue }
                let pid = app.processIdentifier
                guard let label = labelByPID[pid], !label.isEmpty, label != "0" else {
                    continue
                }
                badges.append(
                    AppBadgeNotification(
                        id: bundleID,
                        appName: app.localizedName ?? bundleID,
                        bundleID: bundleID,
                        badgeText: label,
                        icon: app.icon
                    )
                )
            }

            let sorted = badges.sorted {
                (Int($0.badgeText) ?? 0) > (Int($1.badgeText) ?? 0)
            }
            DispatchQueue.main.async {
                completion(sorted)
            }
        }
    }

    func activateApp(bundleID: String) {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleID }) else {
            return
        }
        app.activate(options: [.activateIgnoringOtherApps])
    }

    private static func queryAllStatusLabels() -> [pid_t: String] {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        proc.arguments = ["list"]

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return [:]
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard let output = String(data: data, encoding: .utf8) else { return [:] }

        var result: [pid_t: String] = [:]
        var currentPID: pid_t? = nil

        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty { continue }

            // New app entry header usually starts with "<idx>) "
            if let parenIdx = line.firstIndex(of: ")"),
               line[..<parenIdx].allSatisfy({ $0.isNumber }) {
                currentPID = nil
            }

            if let pidRange = line.range(of: "pid = ") {
                let tail = line[pidRange.upperBound...]
                let digits = tail.prefix { $0.isNumber }
                if let pid = pid_t(digits) {
                    currentPID = pid
                }
            }

            if let pid = currentPID,
               line.contains("StatusLabel"),
               let label = extractQuotedValue(in: line, key: "\"label\"=\"") {
                if !label.isEmpty {
                    result[pid] = label
                }
            }
        }
        return result
    }

    private static func extractQuotedValue(in text: String, key: String) -> String? {
        guard let range = text.range(of: key) else { return nil }
        let tail = text[range.upperBound...]
        guard let end = tail.firstIndex(of: "\"") else { return nil }
        return String(tail[..<end])
    }

    private func loadPersistedNotifications() {
        guard
            let data = try? Data(contentsOf: Self.storageURL),
            let decoded = try? JSONDecoder().decode([StoredNotification].self, from: data)
        else {
            return
        }
        let restored = decoded.prefix(Self.maxStored).map { item -> CapturedNotification in
            let icon = Self.resolveIcon(bundleID: item.bundleID, appName: item.appName)
            return CapturedNotification(
                id: item.id,
                appName: item.appName,
                title: item.title,
                body: item.body,
                timestamp: item.timestamp,
                bundleID: item.bundleID,
                icon: icon
            )
        }
        lock.lock()
        captured = restored
        lock.unlock()
    }

    private func savePersistedNotifications() {
        lock.lock()
        let snapshot = captured.prefix(Self.maxStored).map {
            StoredNotification(
                id: $0.id,
                appName: $0.appName,
                title: $0.title,
                body: $0.body,
                timestamp: $0.timestamp,
                bundleID: $0.bundleID
            )
        }
        lock.unlock()

        let dir = Self.storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: Self.storageURL)
        }
    }

    private static func resolveIcon(bundleID: String?, appName: String) -> NSImage? {
        if let bid = bundleID {
            if let running = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bid }),
               let icon = running.icon {
                return icon
            }
            if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                return NSWorkspace.shared.icon(forFile: appURL.path)
            }
        }
        if let running = NSWorkspace.shared.runningApplications.first(where: { ($0.localizedName ?? "").lowercased() == appName.lowercased() }) {
            return running.icon
        }
        return nil
    }
}
