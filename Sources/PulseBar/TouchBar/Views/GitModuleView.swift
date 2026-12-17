import AppKit
import SwiftUI

struct GitModuleView: View {
    @ObservedObject var service: GitModuleService
    @ObservedObject private var fontManager = PulseFontManager.shared
    @AppStorage(SleepAndPrivacyService.privacyModeDefaultsKey) private var isPrivacyMode: Bool = false

    @State private var showTimeline: Bool = false
    @State private var confirmMainPush: Bool = false
    @State private var mainPushResetWork: DispatchWorkItem? = nil

    var body: some View {
        let snap = service.snapshot
        HStack(spacing: 5) {
            // Repo + Branch pill
            HStack(spacing: 5) {
                Button(action: {
                    PulseFeedbackService.shared.playTap()
                    resetMainPushConfirmation()
                    service.cycleRepo()
                }) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.triangle.branch")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(snap.isMainBranch ? .red : .orange)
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
                    resetMainPushConfirmation()
                    service.cycleBranch()
                }) {
                    HStack(spacing: 3) {
                        if snap.isMainBranch {
                            Text("MAIN!")
                                .font(.system(size: 8, weight: .black, design: .monospaced))
                                .foregroundColor(.white)
                                .padding(.horizontal, 3)
                                .padding(.vertical, 0.5)
                                .background(Color.red)
                                .cornerRadius(3)
                        }
                        Text(snap.branch)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundColor(snap.isMainBranch ? .orange : .cyan)
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(snap.isMainBranch ? Color.red.opacity(0.24) : Color.cyan.opacity(0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(snap.isMainBranch ? Color.red.opacity(0.7) : Color.clear, lineWidth: 1)
                    )
                    .cornerRadius(4)
                    .lineLimit(1)
                    .fixedSize()
                }
                .buttonStyle(.plain)

                if service.hasConflicts {
                    Button(action: {
                        PulseFeedbackService.shared.playTap()
                        GitBranchStashPanelController.shared.toggle(service: service)
                    }) {
                        Text("CONFLICT")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .foregroundColor(.white)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.red)
                            .cornerRadius(4)
                            .fixedSize()
                    }
                    .buttonStyle(.plain)
                }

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
                if showTimeline {
                    timelineStrip
                } else {
                    actionButtons(snap: snap)
                }

                // LOG timeline scrubber toggle
                gitBadgeButton("LOG", tint: showTimeline ? .purple : .white.opacity(0.18), textColor: showTimeline ? .white : .white.opacity(0.9)) {
                    showTimeline.toggle()
                }
            }
        }
    }

    @ViewBuilder
    private func actionButtons(snap: GitRepoSnapshot) -> some View {
        gitActionButton("Pull", icon: "arrow.down", tint: .green, disabled: snap.isBusy) {
            service.runGitAction(["pull", "--rebase"], label: "PULL")
        }

        if snap.aheadCount > 0 {
            if snap.isMainBranch && confirmMainPush {
                gitBadgeButton("CONFIRM?", tint: .red, textColor: .white) {
                    resetMainPushConfirmation()
                    service.runGitAction(["push"], label: "PUSH")
                }
            } else {
                gitActionButton("Push", icon: "arrow.up", tint: snap.isMainBranch ? .orange : .mint, disabled: snap.isBusy) {
                    if snap.isMainBranch {
                        armMainPushConfirmation()
                    } else {
                        service.runGitAction(["push"], label: "PUSH")
                    }
                }
            }
        }

        if snap.dirtyCount > 0 {
            gitActionButton("CMT", icon: "checkmark.circle", tint: .yellow, disabled: snap.isBusy) {
                GitCommitPanelController.shared.toggle(service: service)
            }
        } else {
            gitBadgeButton("Amend", tint: .white.opacity(0.16), textColor: .yellow) {
                GitCommitPanelController.shared.toggle(service: service)
            }
        }

        gitBadgeButton("BR", tint: .cyan.opacity(0.24), textColor: .cyan) {
            GitBranchStashPanelController.shared.toggle(service: service)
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

    private var timelineStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                if service.recentCommits.isEmpty {
                    Text("No commits")
                        .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                        .padding(.horizontal, 6)
                } else {
                    ForEach(service.recentCommits) { commit in
                        Button(action: {
                            PulseFeedbackService.shared.playTap()
                            GitDetailsPanelController.shared.show(commit: commit, service: service)
                        }) {
                            HStack(spacing: 4) {
                                Text(commit.shortHash)
                                    .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                    .foregroundColor(.purple)
                                Text(isPrivacyMode ? "••••" : commit.subject)
                                    .font(.system(size: 8.5, weight: .medium, design: .rounded))
                                    .foregroundColor(.white.opacity(0.9))
                                    .lineLimit(1)
                                    .frame(maxWidth: 95, alignment: .leading)
                            }
                            .padding(.horizontal, 6)
                            .frame(height: 22)
                            .background(Color.white.opacity(0.1))
                            .cornerRadius(5)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: 280)
        .frame(height: 24)
    }

    private func armMainPushConfirmation() {
        mainPushResetWork?.cancel()
        confirmMainPush = true
        let work = DispatchWorkItem {
            confirmMainPush = false
        }
        mainPushResetWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: work)
    }

    private func resetMainPushConfirmation() {
        mainPushResetWork?.cancel()
        mainPushResetWork = nil
        confirmMainPush = false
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

    private func gitBadgeButton(_ title: String, tint: Color, textColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: {
            PulseFeedbackService.shared.playTap()
            action()
        }) {
            Text(title)
                .font(.system(size: 9, weight: .black, design: .monospaced))
                .foregroundColor(textColor)
                .padding(.horizontal, 6)
                .frame(height: 22)
                .background(tint)
                .cornerRadius(5)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Focusable NSPanel Helper

private final class FocusableGitPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private func makeFloatingGitPanel(width: CGFloat, height: CGFloat) -> FocusableGitPanel {
    let p = FocusableGitPanel(
        contentRect: NSRect(x: 0, y: 0, width: width, height: height),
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
    return p
}

private func positionPanelBottomCenter(_ panel: NSPanel, width: CGFloat) {
    if let screen = NSScreen.main {
        let frame = screen.visibleFrame
        let x = frame.midX - width / 2
        let y = frame.minY + 18
        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

// MARK: - Commit Details & Diff Panel

final class GitDetailsPanelController {
    static let shared = GitDetailsPanelController()
    private var panel: FocusableGitPanel?
    private var localKeyMonitor: Any?

    func show(commit: GitCommitSummary, service: GitModuleService) {
        if panel == nil {
            panel = makeFloatingGitPanel(width: 560, height: 380)
        }
        guard let panel else { return }

        let view = GitCommitDetailsPopupView(commit: commit, service: service) { [weak self] in
            self?.hide()
        }
        panel.contentView = NSHostingView(rootView: view)
        positionPanelBottomCenter(panel, width: 560)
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

private struct GitCommitDetailsPopupView: View {
    let commit: GitCommitSummary
    @ObservedObject var service: GitModuleService
    let onClose: () -> Void

    @State private var diffText: String = "Loading diff..."

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(commit.shortHash)
                    .font(.system(size: 12, weight: .black, design: .monospaced))
                    .foregroundColor(.purple)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.purple.opacity(0.2))
                    .cornerRadius(4)

                Text(commit.subject)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .lineLimit(1)

                Spacer()

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundColor(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
            }

            Text("\(commit.author) • \(commit.relativeDate) • \(commit.hash)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundColor(.white.opacity(0.6))
                .lineLimit(1)

            Divider().background(Color.white.opacity(0.15))

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(diffText.components(separatedBy: .newlines).enumerated()), id: \.offset) { _, line in
                        Text(line.isEmpty ? " " : line)
                            .font(.system(size: 10.5, weight: lineWeight(line), design: .monospaced))
                            .foregroundColor(lineColor(line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(8)
            }
            .background(Color.black.opacity(0.45))
            .cornerRadius(8)
        }
        .padding(14)
        .frame(width: 560, height: 380)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor(calibratedWhite: 0.11, alpha: 0.96)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.14), lineWidth: 1)
                )
        )
        .onAppear {
            service.fetchCommitDetails(hash: commit.hash) { text in
                self.diffText = text
            }
        }
    }

    private func lineColor(_ line: String) -> Color {
        if line.hasPrefix("+") && !line.hasPrefix("+++") { return .green }
        if line.hasPrefix("-") && !line.hasPrefix("---") { return .red }
        if line.hasPrefix("@@") { return .cyan }
        if line.hasPrefix("diff --git") || line.hasPrefix("commit ") { return .yellow }
        return .white.opacity(0.85)
    }

    private func lineWeight(_ line: String) -> Font.Weight {
        if line.hasPrefix("diff --git") || line.hasPrefix("@@") { return .bold }
        return .regular
    }
}

// MARK: - Quick Commit / Amend Panel

final class GitCommitPanelController {
    static let shared = GitCommitPanelController()
    private var panel: FocusableGitPanel?

    func toggle(service: GitModuleService) {
        if let p = panel, p.isVisible {
            hide()
            return
        }
        show(service: service)
    }

    func show(service: GitModuleService) {
        if panel == nil {
            panel = makeFloatingGitPanel(width: 440, height: 185)
        }
        guard let panel else { return }

        let view = GitCommitPopupView(service: service) { [weak self] in
            self?.hide()
        }
        panel.contentView = NSHostingView(rootView: view)
        positionPanelBottomCenter(panel, width: 440)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }
}

private struct GitCommitPopupView: View {
    @ObservedObject var service: GitModuleService
    let onClose: () -> Void

    @State private var message: String = ""
    private let prefixes = ["feat: ", "fix: ", "chore: ", "refactor: "]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Quick Commit — \(service.snapshot.repoName) (\(service.snapshot.branch))")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 6) {
                ForEach(prefixes, id: \.self) { prefix in
                    Button(action: {
                        if !message.hasPrefix(prefix) {
                            message = prefix + message
                        }
                    }) {
                        Text(prefix.trimmingCharacters(in: .whitespaces))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(.cyan)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Color.cyan.opacity(0.16))
                            .cornerRadius(5)
                    }
                    .buttonStyle(.plain)
                }
            }

            TextField("Commit message...", text: $message)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
                .onSubmit {
                    guard !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                    service.commitAll(message: message)
                    onClose()
                }

            HStack {
                Button("Amend (--no-edit)") {
                    service.amendCommit(message: message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : message)
                    onClose()
                }
                .buttonStyle(.bordered)

                Spacer()

                Button("Cancel") {
                    onClose()
                }
                .buttonStyle(.bordered)

                Button("Commit All") {
                    service.commitAll(message: message)
                    onClose()
                }
                .buttonStyle(.borderedProminent)
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || service.snapshot.dirtyCount == 0)
            }
        }
        .padding(14)
        .frame(width: 440, height: 185)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor(calibratedWhite: 0.12, alpha: 0.96)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
        )
    }
}

// MARK: - Branch & Stash Manager Panel

final class GitBranchStashPanelController {
    static let shared = GitBranchStashPanelController()
    private var panel: FocusableGitPanel?

    func toggle(service: GitModuleService) {
        if let p = panel, p.isVisible {
            hide()
            return
        }
        show(service: service)
    }

    func show(service: GitModuleService) {
        if panel == nil {
            panel = makeFloatingGitPanel(width: 480, height: 340)
        }
        guard let panel else { return }

        let view = GitBranchStashPopupView(service: service) { [weak self] in
            self?.hide()
        }
        panel.contentView = NSHostingView(rootView: view)
        positionPanelBottomCenter(panel, width: 480)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }
}

private struct GitBranchStashPopupView: View {
    @ObservedObject var service: GitModuleService
    let onClose: () -> Void

    @State private var newBranchName: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Branches & Stashes — \(service.snapshot.repoName)")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Button(action: {
                    service.openRepoInIDEOrTerminal()
                    onClose()
                }) {
                    Label("Open IDE/Term", systemImage: "arrow.up.forward.app")
                        .font(.system(size: 10, weight: .bold))
                }
                .buttonStyle(.bordered)

                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.white.opacity(0.6))
                }
                .buttonStyle(.plain)
            }

            if service.hasConflicts {
                HStack {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.red)
                    Text("Merge conflicts (\(service.conflictFiles.count) files): \(service.conflictFiles.prefix(3).joined(separator: ", "))")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.red)
                        .lineLimit(1)
                    Spacer()
                    Button("Resolve in IDE") {
                        service.openRepoInIDEOrTerminal()
                        onClose()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.red)
                }
                .padding(8)
                .background(Color.red.opacity(0.15))
                .cornerRadius(7)
            }

            // Create branch
            HStack(spacing: 6) {
                TextField("New branch name...", text: $newBranchName)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5))
                Button("Create") {
                    service.createBranch(newBranchName)
                    newBranchName = ""
                }
                .buttonStyle(.borderedProminent)
                .disabled(newBranchName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            HStack(alignment: .top, spacing: 10) {
                // Local branches
                VStack(alignment: .leading, spacing: 4) {
                    Text("LOCAL BRANCHES (\(service.localBranches.count))")
                        .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(service.localBranches, id: \.self) { br in
                                let isCurrent = br == service.snapshot.branch
                                HStack(spacing: 4) {
                                    Text(br)
                                        .font(.system(size: 10.5, weight: isCurrent ? .bold : .regular, design: .monospaced))
                                        .foregroundColor(isCurrent ? .cyan : .white)
                                        .lineLimit(1)
                                    Spacer()
                                    if !isCurrent {
                                        Button("Checkout") {
                                            service.checkoutBranch(br)
                                        }
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .buttonStyle(.bordered)
                                        Button("Merge") {
                                            service.mergeBranch(br)
                                        }
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .buttonStyle(.bordered)
                                    } else {
                                        Text("HEAD")
                                            .font(.system(size: 8.5, weight: .black, design: .monospaced))
                                            .foregroundColor(.cyan)
                                    }
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 4)
                                .background(Color.white.opacity(isCurrent ? 0.12 : 0.05))
                                .cornerRadius(5)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)

                // Stashes
                VStack(alignment: .leading, spacing: 4) {
                    Text("STASHES (\(service.stashes.count))")
                        .font(.system(size: 9.5, weight: .black, design: .monospaced))
                        .foregroundColor(.white.opacity(0.6))
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            if service.stashes.isEmpty {
                                Text("No stashes")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(.white.opacity(0.45))
                                    .padding(6)
                            } else {
                                ForEach(service.stashes, id: \.self) { stashLine in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(stashLine)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundColor(.white.opacity(0.9))
                                            .lineLimit(2)
                                        HStack(spacing: 4) {
                                            Button("Apply") {
                                                service.applyStash(ref: stashLine)
                                            }
                                            Button("Pop") {
                                                service.popStash(ref: stashLine)
                                            }
                                            Button("Drop") {
                                                service.dropStash(ref: stashLine)
                                            }
                                        }
                                        .font(.system(size: 9, weight: .semibold))
                                        .buttonStyle(.bordered)
                                    }
                                    .padding(6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.white.opacity(0.05))
                                    .cornerRadius(5)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(14)
        .frame(width: 480, height: 340)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor(calibratedWhite: 0.12, alpha: 0.96)))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.15), lineWidth: 1)
                )
        )
    }
}
