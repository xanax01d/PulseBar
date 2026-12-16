import AppKit
import ApplicationServices
import SwiftUI

final class NotificationDrawerController {
    private var panel: NSPanel?
    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?

    var isVisible: Bool {
        panel?.isVisible ?? false
    }

    deinit {
        removeMonitors()
    }

    func toggle(
        state: TouchBarState,
        onClear: @escaping () -> Void,
        onTest: @escaping () -> Void,
        onActivateApp: @escaping (String) -> Void
    ) {
        if let p = panel, p.isVisible {
            hide()
            return
        }
        show(state: state, onClear: onClear, onTest: onTest, onActivateApp: onActivateApp)
    }

    func show(
        state: TouchBarState,
        onClear: @escaping () -> Void,
        onTest: @escaping () -> Void,
        onActivateApp: @escaping (String) -> Void
    ) {
        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 420, height: 340),
                styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            p.titleVisibility = .hidden
            p.titlebarAppearsTransparent = true
            p.isFloatingPanel = true
            p.level = .floating
            p.backgroundColor = .clear
            p.isOpaque = false
            p.hasShadow = true
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            panel = p
        }

        guard let panel = panel else { return }

        let view = NotificationDrawerView(
            state: state,
            onClear: onClear,
            onTest: onTest,
            onDismiss: { id in
                state.capturedNotifications.removeAll { $0.id == id }
                NotificationFeedService.sharedInstance?.dismissNotification(id: id)
            },
            onActivateApp: { [weak self] bundleID in
                onActivateApp(bundleID)
                self?.hide()
            },
            onClose: { [weak self] in
                self?.hide()
            }
        )

        let hosting = NSHostingView(rootView: view)
        panel.contentView = hosting

        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            let x = frame.midX - 210
            let y = frame.minY + 18
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        panel.orderFrontRegardless()
        installMonitors()
    }

    func hide() {
        removeMonitors()
        panel?.orderOut(nil)
    }

    private func installMonitors() {
        removeMonitors()
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, let p = self.panel, p.isVisible else { return }
            if !p.frame.contains(NSEvent.mouseLocation) {
                DispatchQueue.main.async {
                    self.hide()
                }
            }
        }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, let self = self, self.isVisible {
                self.hide()
                return nil
            }
            return event
        }
    }

    private func removeMonitors() {
        if let m = globalClickMonitor {
            NSEvent.removeMonitor(m)
            globalClickMonitor = nil
        }
        if let m = localKeyMonitor {
            NSEvent.removeMonitor(m)
            localKeyMonitor = nil
        }
    }
}

struct NotificationDrawerView: View {
    @ObservedObject var state: TouchBarState
    var onClear: () -> Void
    var onTest: () -> Void
    var onDismiss: ((UUID) -> Void)? = nil
    var onActivateApp: (String) -> Void
    var onClose: () -> Void

    private let timeFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm"
        return df
    }()

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "bell.badge.fill")
                        .foregroundColor(.red)
                    Text("Уведомления")
                        .font(.system(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                }

                Spacer()

                Button("Тест", action: onTest)
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.75))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.white.opacity(0.1))
                    .cornerRadius(5)

                if !state.capturedNotifications.isEmpty {
                    Button("Очистить", action: onClear)
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.white.opacity(0.75))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(5)
                }

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.white.opacity(0.75))
                        .frame(width: 22, height: 22)
                        .background(Color.white.opacity(0.1))
                        .cornerRadius(5)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.white.opacity(0.05))

            Divider().background(Color.white.opacity(0.12))

            if !AXIsProcessTrusted() {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundColor(.yellow)
                    Text("Нет доступа Accessibility для чтения баннеров")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.white.opacity(0.85))
                    Spacer()
                    Button("Открыть настройки") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.yellow)
                    .cornerRadius(5)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Color.yellow.opacity(0.14))
                Divider().background(Color.white.opacity(0.1))
            }

            // Unread Badges strip
            if !state.notificationBadges.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(state.notificationBadges) { badge in
                            Button(action: { onActivateApp(badge.bundleID) }) {
                                HStack(spacing: 5) {
                                    if let icon = badge.icon {
                                        Image(nsImage: icon)
                                            .resizable()
                                            .frame(width: 14, height: 14)
                                            .cornerRadius(3)
                                    }
                                    Text(badge.appName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text(badge.badgeText)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Color.red)
                                        .clipShape(Capsule())
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(0.08))
                                .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                Divider().background(Color.white.opacity(0.1))
            }

            // Captured Notifications List
            if state.capturedNotifications.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "tray")
                        .font(.system(size: 26))
                        .foregroundColor(.white.opacity(0.35))
                    Text("Новых баннеров пока нет")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white.opacity(0.75))
                    Text("Как только прилетит уведомление macOS, оно появится здесь с текстом (нужен доступ Accessibility).")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(state.capturedNotifications) { item in
                            HStack(alignment: .top, spacing: 10) {
                                Button(action: {
                                    if let bid = item.bundleID {
                                        onActivateApp(bid)
                                    }
                                }) {
                                    HStack(alignment: .top, spacing: 10) {
                                        if let icon = item.icon {
                                            Image(nsImage: icon)
                                                .resizable()
                                                .frame(width: 26, height: 26)
                                                .cornerRadius(6)
                                        } else {
                                            Image(systemName: "bell.fill")
                                                .font(.system(size: 14))
                                                .foregroundColor(.red)
                                                .frame(width: 26, height: 26)
                                                .background(Color.red.opacity(0.18))
                                                .cornerRadius(6)
                                        }

                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack {
                                                Text(item.appName)
                                                    .font(.system(size: 11, weight: .bold))
                                                    .foregroundColor(.white.opacity(0.65))
                                                Spacer()
                                                Text(timeFormatter.string(from: item.timestamp))
                                                    .font(.system(size: 10, design: .monospaced))
                                                    .foregroundColor(.white.opacity(0.45))
                                            }
                                            if !item.title.isEmpty {
                                                Text(item.title)
                                                    .font(.system(size: 12, weight: .semibold))
                                                    .foregroundColor(.white)
                                                    .multilineTextAlignment(.leading)
                                            }
                                            if !item.body.isEmpty {
                                                Text(item.body)
                                                    .font(.system(size: 11))
                                                    .foregroundColor(.white.opacity(0.8))
                                                    .lineLimit(3)
                                                    .multilineTextAlignment(.leading)
                                            }
                                        }
                                    }
                                }
                                .buttonStyle(.plain)

                                Button(action: {
                                    if let onDismiss = onDismiss {
                                        onDismiss(item.id)
                                    } else {
                                        state.capturedNotifications.removeAll { $0.id == item.id }
                                        NotificationFeedService.sharedInstance?.dismissNotification(id: item.id)
                                    }
                                }) {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.white.opacity(0.45))
                                        .frame(width: 18, height: 18)
                                        .background(Color.white.opacity(0.08))
                                        .cornerRadius(4)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(10)
                            .background(Color.white.opacity(0.07))
                            .cornerRadius(8)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .frame(width: 420, height: 340)
        .background(
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
                .overlay(Color.black.opacity(0.45))
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Color.white.opacity(0.18), lineWidth: 1)
        )
    }
}

struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = blendingMode
        v.state = .active
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
    }
}
