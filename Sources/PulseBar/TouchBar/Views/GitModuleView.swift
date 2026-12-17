import SwiftUI

struct GitModuleView: View {
    @ObservedObject var service: GitModuleService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @AppStorage(SleepAndPrivacyService.privacyModeDefaultsKey) private var isPrivacyMode: Bool = false

    var body: some View {
        let snap = service.snapshot
        HStack(spacing: 5) {
            // Repo + Branch pill
            HStack(spacing: 5) {
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    service.cycleRepo()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.orange)
                        Text(isPrivacyMode ? "••••••" : snap.repoName)
                            .font(fontManager.font(size: 9.5, bold: true))
                            .foregroundColor(.white)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
                .buttonStyle(.plain)

                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    service.cycleBranch()
                }) {
                    Text(snap.branch)
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundColor(.cyan)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.cyan.opacity(0.14))
                        .cornerRadius(4)
                        .lineLimit(1)
                        .fixedSize()
                }
                .buttonStyle(.plain)

                if snap.dirtyCount > 0 {
                    Text("~\(snap.dirtyCount)")
                        .font(.system(size: 9, weight: .black, design: .monospaced))
                        .foregroundColor(.yellow)
                        .fixedSize()

                    if snap.hasDiffStats {
                        HStack(spacing: 1) {
                            Text("+\(snap.diffAddedLines)")
                                .foregroundColor(.green)
                            Text("/")
                                .foregroundColor(.white.opacity(0.45))
                            Text("-\(snap.diffDeletedLines)")
                                .foregroundColor(.red)
                        }
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .fixedSize()
                    }

                    if snap.isUncommittedReminderDue {
                        HStack(spacing: 2) {
                            Image(systemName: "clock.badge.exclamationmark")
                                .font(.system(size: 8, weight: .bold))
                            Text("\(max(2, snap.hoursSinceLastCommit))h+")
                                .font(.system(size: 8, weight: .black, design: .monospaced))
                        }
                        .foregroundColor(.orange)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.orange.opacity(0.2))
                        .cornerRadius(4)
                        .fixedSize()
                    }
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

                if snap.behindCount > 0 {
                    Text("↓\(snap.behindCount)")
                        .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.orange)
                        .fixedSize()
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 24)
            .background(Color.white.opacity(0.08))
            .cornerRadius(6)

            if snap.isBusy {
                ProgressView()
                    .scaleEffect(0.55)
                    .frame(width: 16, height: 16)
            }

            if !snap.statusMessage.isEmpty {
                Text(snap.statusMessage)
                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                    .foregroundColor(snap.isError ? .red : .green)
                    .lineLimit(1)
                    .padding(.horizontal, 6)
                    .frame(height: 22)
                    .background(Color.white.opacity(0.08))
                    .cornerRadius(5)
            }

            if !snap.repoPath.isEmpty {
                gitActionButton("Pull", icon: "arrow.down", tint: .green, disabled: snap.isBusy) {
                    service.runGitAction(["pull", "--rebase"], label: "PULL")
                }
                if snap.aheadCount > 0 {
                    gitActionButton("Push", icon: "arrow.up", tint: .mint, disabled: snap.isBusy) {
                        service.runGitAction(["push"], label: "PUSH")
                    }
                }
                gitActionButton("Fetch", icon: "arrow.clockwise", tint: .cyan, disabled: snap.isBusy) {
                    service.runGitAction(["fetch", "--all"], label: "FETCH")
                }
                if snap.dirtyCount > 0 {
                    gitActionButton("Stash", icon: "tray.and.arrow.down", tint: .orange, disabled: snap.isBusy) {
                        service.runGitAction(["stash", "push", "-u"], label: "STASH")
                    }
                }
                if snap.stashCount > 0 {
                    gitActionButton("Pop", icon: "tray.and.arrow.up", tint: .yellow, disabled: snap.isBusy) {
                        service.runGitAction(["stash", "pop"], label: "POP")
                    }
                }
            }
        }
    }

    private func gitActionButton(_ title: String, icon: String, tint: Color, disabled: Bool, action: @escaping () -> Void) -> some View {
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
            .padding(.horizontal, 7)
            .frame(height: 22)
            .background(tint.opacity(disabled ? 0.45 : 1.0))
            .cornerRadius(5)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}
