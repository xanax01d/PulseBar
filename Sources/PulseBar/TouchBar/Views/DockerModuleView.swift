import AppKit
import SwiftUI

struct DockerModuleView: View {
    @ObservedObject var service: DockerMonitorService
    @ObservedObject private var fontManager = PulseFontManager.shared

    var body: some View {
        HStack(spacing: 5) {
            if !service.dockerAvailable {
                HStack(spacing: 4) {
                    Image(systemName: "shippingbox")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.gray)
                    Text(service.statusMessage.isEmpty ? "Docker offline" : service.statusMessage)
                        .font(fontManager.font(size: 9.5, bold: true))
                        .foregroundColor(.white.opacity(0.7))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Color.white.opacity(0.08))
                .cornerRadius(6)
            } else if service.containers.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "shippingbox")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.cyan)
                    Text("No containers")
                        .font(fontManager.font(size: 9.5, bold: true))
                        .foregroundColor(.white.opacity(0.75))
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Color.white.opacity(0.08))
                .cornerRadius(6)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(service.containers) { container in
                            let isSelected = (service.selectedContainer?.id == container.id)
                            Button(action: {
                                PulseFeedbackService.shared.playTap()
                                service.selectContainer(container.id)
                            }) {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(container.isRunning ? Color.green : Color.red.opacity(0.8))
                                        .frame(width: 6, height: 6)
                                    Text(container.name)
                                        .font(fontManager.font(size: 9.5, bold: isSelected))
                                        .foregroundColor(.white)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                                .padding(.horizontal, 7)
                                .frame(height: 23)
                                .background(isSelected ? Color.cyan.opacity(0.24) : Color.white.opacity(0.08))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .stroke(isSelected ? Color.cyan.opacity(0.8) : Color.clear, lineWidth: 1)
                                )
                                .cornerRadius(6)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxWidth: 260)

                if service.isBusy {
                    ProgressView()
                        .scaleEffect(0.55)
                        .frame(width: 16, height: 16)
                }

                if !service.statusMessage.isEmpty {
                    Text(service.statusMessage)
                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                        .foregroundColor(.cyan)
                        .lineLimit(1)
                        .padding(.horizontal, 5)
                        .frame(height: 22)
                        .background(Color.white.opacity(0.08))
                        .cornerRadius(5)
                }

                if let selected = service.selectedContainer {
                    dockerActionButton(
                        "Restart",
                        icon: "arrow.triangle.2.circlepath",
                        tint: .orange,
                        disabled: service.isBusy
                    ) {
                        service.restartSelected()
                    }

                    dockerActionButton(
                        selected.isRunning ? "Stop" : "Start",
                        icon: selected.isRunning ? "stop.fill" : "play.fill",
                        tint: selected.isRunning ? .red : .green,
                        disabled: service.isBusy
                    ) {
                        service.toggleStopStartSelected()
                    }

                    dockerActionButton(
                        "Logs",
                        icon: "doc.text.magnifyingglass",
                        tint: .cyan,
                        disabled: false
                    ) {
                        DockerLogsPanelController.shared.show(container: selected, service: service)
                    }
                }
            }

            Button(action: {
                PulseFeedbackService.shared.playTap()
                service.refresh()
            }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)
        }
        .frame(height: 30)
        .onAppear {
            if service.containers.isEmpty {
                service.refresh()
            }
        }
    }

    private func dockerActionButton(_ title: String, icon: String, tint: Color, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: {
            PulseFeedbackService.shared.playTap()
            action()
        }) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 8.5, weight: .bold))
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
            }
            .foregroundColor(.black)
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(tint.opacity(disabled ? 0.45 : 1.0))
            .cornerRadius(5)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

// MARK: - Docker Logs NSPanel Viewer

final class DockerLogsPanelController {
    static let shared = DockerLogsPanelController()
    private var panel: NSPanel?
    private var localKeyMonitor: Any?

    func show(container: DockerContainerInfo, service: DockerMonitorService) {
        if panel == nil {
            let p = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 580, height: 380),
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

        guard let panel else { return }

        let view = DockerLogsPopupView(container: container, service: service) { [weak self] in
            self?.hide()
        }
        panel.contentView = NSHostingView(rootView: view)

        if let screen = NSScreen.main {
            let frame = screen.visibleFrame
            let x = frame.midX - 290
            let y = frame.minY + 18
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }

        panel.orderFrontRegardless()
        installEscMonitor()
    }

    func hide() {
        panel?.orderOut(nil)
        if let m = localKeyMonitor {
            NSEvent.removeMonitor(m)
            localKeyMonitor = nil
        }
    }

    private func installEscMonitor() {
        if localKeyMonitor != nil { return }
        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            if ev.keyCode == 53 {
                self?.hide()
                return nil
            }
            return ev
        }
    }
}

private struct DockerLogsPopupView: View {
    let container: DockerContainerInfo
    @ObservedObject var service: DockerMonitorService
    let onClose: () -> Void

    @State private var logsText: String = "Loading logs..."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle()
                    .fill(container.isRunning ? Color.green : Color.red)
                    .frame(width: 8, height: 8)

                Text(container.name)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)

                Text(container.image)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundColor(.cyan.opacity(0.85))
                    .lineLimit(1)

                Spacer()

                Button(action: reloadLogs) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.white.opacity(0.8))
                }
                .buttonStyle(.plain)

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
            }

            Text("\(container.state) • \(container.status)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.6))

            Divider().background(Color.white.opacity(0.15))

            ScrollView {
                Text(logsText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(.white.opacity(0.9))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(8)
            }
            .background(Color.black.opacity(0.5))
            .cornerRadius(8)
        }
        .padding(14)
        .frame(width: 580, height: 380)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor(calibratedWhite: 0.11, alpha: 0.96)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
        .onAppear(perform: reloadLogs)
    }

    private func reloadLogs() {
        service.fetchLogsForSelected { text in
            self.logsText = text
        }
    }
}
