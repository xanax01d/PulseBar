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

final class NotificationFeedService {
    private let queue = DispatchQueue(label: "com.pulsebar.notifications", qos: .utility)
    private var captured: [CapturedNotification] = []
    private var seenKeys: Set<String> = []

    func getCapturedNotifications() -> [CapturedNotification] {
        captured
    }

    func clearCaptured() {
        captured.removeAll()
        seenKeys.removeAll()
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
        captured.insert(item, at: 0)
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

                if !self.seenKeys.contains(dedupeKey) {
                    self.seenKeys.insert(dedupeKey)
                    let matchingApp = NSWorkspace.shared.runningApplications.first {
                        ($0.localizedName ?? "").lowercased() == appName.lowercased()
                    }
                    newItems.append(
                        CapturedNotification(
                            id: UUID(),
                            appName: appName,
                            title: title,
                            body: body,
                            timestamp: Date(),
                            bundleID: matchingApp?.bundleIdentifier,
                            icon: matchingApp?.icon
                        )
                    )
                }
            }

            if !newItems.isEmpty {
                DispatchQueue.main.async {
                    self.captured.insert(contentsOf: newItems, at: 0)
                    if self.captured.count > 30 {
                        self.captured = Array(self.captured.prefix(30))
                    }
                }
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
            let group = DispatchGroup()
            let lock = NSLock()
            var badges: [AppBadgeNotification] = []

            for app in regularApps {
                guard let bundleID = app.bundleIdentifier else { continue }
                let pid = app.processIdentifier
                let name = app.localizedName ?? bundleID
                let icon = app.icon

                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    defer { group.leave() }
                    guard let label = Self.queryStatusLabel(pid: pid), !label.isEmpty, label != "0" else {
                        return
                    }
                    let item = AppBadgeNotification(
                        id: bundleID,
                        appName: name,
                        bundleID: bundleID,
                        badgeText: label,
                        icon: icon
                    )
                    lock.lock()
                    badges.append(item)
                    lock.unlock()
                }
            }

            group.notify(queue: .main) {
                let sorted = badges.sorted {
                    (Int($0.badgeText) ?? 0) > (Int($1.badgeText) ?? 0)
                }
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

    private static func queryStatusLabel(pid: pid_t) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/lsappinfo")
        proc.arguments = ["info", "-only", "StatusLabel", "-pid", "\(pid)"]

        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice

        do {
            try proc.run()
        } catch {
            return nil
        }

        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()

        guard let output = String(data: data, encoding: .utf8) else { return nil }
        return extractQuotedValue(in: output, key: "\"label\"=\"")
    }

    private static func extractQuotedValue(in text: String, key: String) -> String? {
        guard let range = text.range(of: key) else { return nil }
        let tail = text[range.upperBound...]
        guard let end = tail.firstIndex(of: "\"") else { return nil }
        return String(tail[..<end])
    }
}
