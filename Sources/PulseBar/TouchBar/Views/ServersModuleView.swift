import AppKit
import SwiftUI

struct ServersModuleView: View {
    let servers: [ServerStatus]
    var onRefresh: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(servers.prefix(6)) { srv in
                        Button(action: { handleServerTap(srv) }) {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(srv.isUp ? Color.green : Color.red)
                                    .frame(width: 6, height: 6)

                                Text(srv.name)
                                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)

                                Text(srv.isUp ? "\(srv.pingMs ?? 1)ms" : "DOWN")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundColor(srv.isUp ? pingColor(srv.pingMs ?? 1) : .red)
                                    .fixedSize()
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(srv.isUp ? Color.white.opacity(0.08) : Color.red.opacity(0.15))
                            .cornerRadius(6)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.white.opacity(0.75))
                    .frame(width: 22, height: 22)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)
        }
    }

    private func pingColor(_ ms: Int) -> Color {
        if ms <= 40 { return .green }
        if ms <= 120 { return .yellow }
        return .orange
    }

    private func handleServerTap(_ srv: ServerStatus) {
        if let user = srv.sshUser, !user.isEmpty {
            let cmd = "ssh \(user)@\(srv.host)"
            let script = """
            tell application "Terminal"
                activate
                do script "\(cmd)"
            end tell
            """
            var err: NSDictionary?
            _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
        } else if srv.port == 443 || srv.port == 80 {
            let scheme = srv.port == 443 ? "https" : "http"
            if let url = URL(string: "\(scheme)://\(srv.host)") {
                NSWorkspace.shared.open(url)
            }
        } else {
            onRefresh()
        }
    }
}
