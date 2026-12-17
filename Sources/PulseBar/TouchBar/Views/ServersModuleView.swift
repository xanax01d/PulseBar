import AppKit
import SwiftUI

struct ServersModuleView: View {
    let servers: [ServerStatus]
    var onRefresh: () -> Void
    var prodContextLabel: String? = nil

    @State private var copiedServerID: String? = nil

    var body: some View {
        HStack(spacing: 6) {
            if let prodLabel = prodContextLabel, !prodLabel.isEmpty {
                HStack(spacing: 3) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .font(.system(size: 8.5, weight: .bold))
                    Text(prodLabel)
                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                }
                .foregroundColor(.white)
                .padding(.horizontal, 6)
                .frame(height: 22)
                .background(Color.red)
                .cornerRadius(5)
                .fixedSize()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(servers) { srv in
                        HStack(spacing: 5) {
                            Circle()
                                .fill(srv.isUp ? Color.green : Color.red)
                                .frame(width: 6, height: 6)

                            Text(srv.name)
                                .font(.system(size: 10, weight: .semibold, design: .rounded))
                                .foregroundColor(.white)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            if copiedServerID == srv.id {
                                Text("COPIED")
                                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                    .foregroundColor(.cyan)
                                    .fixedSize()
                            } else {
                                Text(srv.isUp ? "\(srv.pingMs ?? 1)ms" : "DOWN")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .monospacedDigit()
                                    .foregroundColor(srv.isUp ? pingColor(srv.pingMs ?? 1) : .red)
                                    .fixedSize()

                                if let code = srv.httpStatus {
                                    Text("\(code)")
                                        .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                        .foregroundColor(httpStatusColor(code))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(httpStatusColor(code).opacity(0.16))
                                        .cornerRadius(4)
                                        .fixedSize()
                                }
                            }
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(srv.isUp ? Color.white.opacity(0.08) : Color.red.opacity(0.15))
                        .cornerRadius(6)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            PulseFeedbackService.shared.playTap()
                            if NSEvent.modifierFlags.contains(.option) {
                                copyHost(srv)
                            } else {
                                handleServerTap(srv)
                            }
                        }
                        .onLongPressGesture(minimumDuration: 0.45) {
                            PulseFeedbackService.shared.playTap()
                            copyHost(srv)
                        }
                    }
                }
            }

            Button(action: {
                PulseFeedbackService.shared.playTap()
                onRefresh()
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
    }

    private func pingColor(_ ms: Int) -> Color {
        if ms <= 40 { return .green }
        if ms <= 120 { return .yellow }
        return .orange
    }

    private func httpStatusColor(_ code: Int) -> Color {
        if (200...399).contains(code) { return .green }
        if (400...499).contains(code) { return .yellow }
        return .red
    }

    private func copyHost(_ srv: ServerStatus) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(srv.host, forType: .string)
        copiedServerID = srv.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
            if copiedServerID == srv.id {
                copiedServerID = nil
            }
        }
    }

    private func handleServerTap(_ srv: ServerStatus) {
        if let user = srv.sshUser, !user.isEmpty {
            launchSSH(user: user, host: srv.host, port: srv.port)
        } else if [80, 443, 8080, 8443].contains(srv.port) {
            let scheme = (srv.port == 443 || srv.port == 8443) ? "https" : "http"
            let portSuffix = (srv.port == 80 || srv.port == 443) ? "" : ":\(srv.port)"
            if let url = URL(string: "\(scheme)://\(srv.host)\(portSuffix)") {
                NSWorkspace.shared.open(url)
            }
        } else {
            onRefresh()
        }
    }

    private func launchSSH(user: String, host: String, port: UInt16) {
        let safeUser = sanitizeShellToken(user)
        let safeHost = sanitizeShellToken(host)
        guard !safeUser.isEmpty, !safeHost.isEmpty else { return }

        let target = "\(safeUser)@\(safeHost)"
        let sshArgs = port != 22 ? ["ssh", "-p", "\(port)", target] : ["ssh", target]
        let shellCmd = sshArgs.map { shellQuote($0) }.joined(separator: " ")

        let preferred = (UserDefaults.standard.string(forKey: "pulsebar.preferredTerminal") ?? "Terminal").lowercased()

        if preferred.contains("ghostty") {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            proc.arguments = ["-na", "Ghostty", "--args", "-e"] + sshArgs
            try? proc.run()
            return
        }

        if preferred.contains("warp") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(shellCmd, forType: .string)
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            proc.arguments = ["-a", "Warp"]
            try? proc.run()
            return
        }

        let escapedForAppleScript = shellCmd
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let script: String
        if preferred.contains("iterm") {
            script = """
            tell application "iTerm"
                activate
                if (count of windows) = 0 then
                    create window with default profile
                end if
                tell current session of current window
                    write text "\(escapedForAppleScript)"
                end tell
            end tell
            """
        } else {
            script = """
            tell application "Terminal"
                activate
                do script "\(escapedForAppleScript)"
            end tell
            """
        }
        var err: NSDictionary?
        _ = NSAppleScript(source: script)?.executeAndReturnError(&err)
    }

    private func sanitizeShellToken(_ value: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: ".-_"))
        return String(value.unicodeScalars.filter { allowed.contains($0) })
    }

    private func shellQuote(_ arg: String) -> String {
        "'" + arg.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
