import SwiftUI

struct GitModuleView: View {
    @ObservedObject var service: GitModuleService
    @ObservedObject private var fontManager = PulseFontManager.shared

    var body: some View {
        let snap = service.snapshot
        HStack(spacing: 6) {
            // Repo + Branch pill (tap to switch between discovered repos)
            Button(action: {
                PulseFeedbackService.shared.playTap()
                service.cycleRepo()
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.branch")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(.orange)
                    Text(snap.repoName)
                        .font(fontManager.font(size: 9.5, bold: true))
                        .foregroundColor(.white)
                        .lineLimit(1)
                        .fixedSize()
                    Text(snap.branch)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(.cyan)
                        .lineLimit(1)
                        .fixedSize()

                    if snap.dirtyCount > 0 {
                        Text("~\(snap.dirtyCount)")
                            .font(.system(size: 9, weight: .black, design: .monospaced))
                            .foregroundColor(.yellow)
                            .fixedSize()
                    } else {
                        Text("CLEAN")
                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                            .foregroundColor(.green)
                            .fixedSize()
                    }

                    if snap.aheadCount > 0 {
                        Text("↑\(snap.aheadCount)")
                            .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                            .foregroundColor(.mint)
                            .fixedSize()
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Color.white.opacity(0.08))
                .cornerRadius(6)
            }
            .buttonStyle(.plain)

            if !snap.statusMessage.isEmpty {
                Text(snap.statusMessage)
                    .font(.system(size: 9, weight: .black, design: .monospaced))
                    .foregroundColor(snap.statusMessage == "ERR" ? .red : .green)
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(5)
            }

            if !snap.repoPath.isEmpty {
                gitActionButton("Pull", icon: "arrow.down", tint: .green) {
                    service.runGitAction(["pull", "--rebase"], label: "PULL")
                }
                gitActionButton("Fetch", icon: "arrow.clockwise", tint: .cyan) {
                    service.runGitAction(["fetch", "--all"], label: "FETCH")
                }
                if snap.dirtyCount > 0 {
                    gitActionButton("Stash", icon: "tray.and.arrow.down", tint: .orange) {
                        service.runGitAction(["stash", "push", "-u"], label: "STASH")
                    }
                }
            }
        }
    }

    private func gitActionButton(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: {
            PulseFeedbackService.shared.playTap()
            action()
        }) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
                Text(title)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded))
            }
            .foregroundColor(.black)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(tint)
            .cornerRadius(5)
        }
        .buttonStyle(.plain)
    }
}
