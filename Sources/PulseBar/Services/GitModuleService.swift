import AppKit
import Foundation

struct GitCommitSummary: Identifiable, Hashable {
    let hash: String
    let shortHash: String
    let subject: String
    let relativeDate: String
    let author: String

    var id: String { hash }
}

struct GitRepoSnapshot {
    var repoName: String = "No Repo"
    var repoPath: String = ""
    var branch: String = "-"
    var dirtyCount: Int = 0
    var diffAddedLines: Int = 0
    var diffDeletedLines: Int = 0
    var lastCommitDate: Date? = nil
    var aheadCount: Int = 0
    var behindCount: Int = 0
    var stashCount: Int = 0
    var recentBranches: [String] = []
    var statusMessage: String = ""
    var isError: Bool = false
    var isBusy: Bool = false

    var isMainBranch: Bool {
        branch == "main" || branch == "master"
    }

    var hasDiffStats: Bool {
        diffAddedLines > 0 || diffDeletedLines > 0
    }

    var hoursSinceLastCommit: Int {
        guard let lastCommitDate else { return 0 }
        return max(0, Int(Date().timeIntervalSince(lastCommitDate) / 3600))
    }

    var isUncommittedReminderDue: Bool {
        guard dirtyCount > 0, let lastCommitDate else { return false }
        return Date().timeIntervalSince(lastCommitDate) > 7200
    }
}

final class GitModuleService: ObservableObject {
    static let customRootsURL: URL = {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(".config/pulsebar/git_roots.json")
    }()

    @Published var snapshot = GitRepoSnapshot()
    @Published var recentCommits: [GitCommitSummary] = []
    @Published var hasConflicts: Bool = false
    @Published var conflictFiles: [String] = []
    @Published var localBranches: [String] = []
    @Published var stashes: [String] = []
    @Published var isMainBranchGuardActive: Bool = false

    private struct RepoMetadata {
        let commits: [GitCommitSummary]
        let conflictFiles: [String]
        let localBranches: [String]
        let stashes: [String]
    }

    private let queue = DispatchQueue(label: "com.pulsebar.git", qos: .utility)
    private var discoveredRepos: [String] = []
    private var selectedIndex: Int = 0
    private var lastScan: Date = .distantPast

    func refresh() {
        queue.async { [weak self] in
            guard let self = self else { return }
            let now = Date()
            if self.discoveredRepos.isEmpty || now.timeIntervalSince(self.lastScan) > 15 {
                self.discoveredRepos = self.scanRepos()
                self.lastScan = now
            }

            guard !self.discoveredRepos.isEmpty else {
                DispatchQueue.main.async {
                    self.snapshot = GitRepoSnapshot(repoName: "Нет Git-репо")
                    self.recentCommits = []
                    self.hasConflicts = false
                    self.conflictFiles = []
                    self.localBranches = []
                    self.stashes = []
                    self.isMainBranchGuardActive = false
                }
                return
            }

            if self.selectedIndex >= self.discoveredRepos.count {
                self.selectedIndex = 0
            }
            let path = self.discoveredRepos[self.selectedIndex]
            let prevMsg = self.snapshot.statusMessage
            let prevErr = self.snapshot.isError
            let (snap, meta) = self.readStatus(at: path, previousMsg: prevMsg, isError: prevErr)
            DispatchQueue.main.async {
                if !self.snapshot.isBusy {
                    self.apply(snapshot: snap, metadata: meta)
                }
            }
        }
    }

    func cycleRepo() {
        queue.async { [weak self] in
            guard let self = self else { return }
            if self.discoveredRepos.isEmpty {
                self.discoveredRepos = self.scanRepos()
            }
            guard !self.discoveredRepos.isEmpty else { return }
            self.selectedIndex = (self.selectedIndex + 1) % self.discoveredRepos.count
            let path = self.discoveredRepos[self.selectedIndex]
            let (snap, meta) = self.readStatus(at: path, previousMsg: "", isError: false)
            DispatchQueue.main.async {
                self.apply(snapshot: snap, metadata: meta)
            }
        }
    }

    func cycleBranch() {
        let path = snapshot.repoPath
        let current = snapshot.branch
        let branches = snapshot.recentBranches.filter { $0 != current }
        guard !path.isEmpty, !snapshot.isBusy, let nextBranch = branches.first else { return }
        runGitAction(["checkout", nextBranch], label: "BR \(nextBranch)")
    }

    func runGitAction(_ args: [String], label: String) {
        let path = snapshot.repoPath
        guard !path.isEmpty, !snapshot.isBusy else { return }

        DispatchQueue.main.async {
            self.snapshot.isBusy = true
            self.snapshot.isError = false
            self.snapshot.statusMessage = label + "..."
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            let res = self.execGit(args, in: path)
            self.finishGitAction(res: res, label: label, path: path)
        }
    }

    func commitAll(message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        let path = snapshot.repoPath
        guard !trimmed.isEmpty, !path.isEmpty, !snapshot.isBusy else { return }

        DispatchQueue.main.async {
            self.snapshot.isBusy = true
            self.snapshot.isError = false
            self.snapshot.statusMessage = "COMMIT..."
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            let addRes = self.execGit(["add", "-A"], in: path)
            if addRes.exitCode != 0 {
                self.finishGitAction(res: addRes, label: "ADD", path: path)
                return
            }
            let commitRes = self.execGit(["commit", "-m", trimmed], in: path)
            self.finishGitAction(res: commitRes, label: "COMMIT", path: path)
        }
    }

    func amendCommit(message: String? = nil) {
        let trimmed = message?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            runGitAction(["commit", "--amend", "--no-edit"], label: "AMEND")
        } else {
            runGitAction(["commit", "--amend", "-m", trimmed], label: "AMEND")
        }
    }

    func createBranch(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        runGitAction(["checkout", "-b", trimmed], label: "NEW \(trimmed)")
    }

    func checkoutBranch(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != snapshot.branch else { return }
        runGitAction(["checkout", trimmed], label: "BR \(trimmed)")
    }

    func mergeBranch(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != snapshot.branch else { return }
        runGitAction(["merge", trimmed], label: "MERGE \(trimmed)")
    }

    func applyStash(ref: String) {
        let target = Self.extractStashRef(from: ref)
        runGitAction(["stash", "apply", target], label: "APPLY")
    }

    func popStash(ref: String) {
        let target = Self.extractStashRef(from: ref)
        runGitAction(["stash", "pop", target], label: "POP")
    }

    func dropStash(ref: String) {
        let target = Self.extractStashRef(from: ref)
        runGitAction(["stash", "drop", target], label: "DROP")
    }

    func fetchCommitDetails(hash: String, completion: @escaping (String) -> Void) {
        let path = snapshot.repoPath
        guard !path.isEmpty, !hash.isEmpty else {
            DispatchQueue.main.async { completion("No repository selected.") }
            return
        }
        queue.async { [weak self] in
            guard let self = self else { return }
            let res = self.execGit(["show", "--stat", "--patch", "--color=never", hash], in: path)
            let raw = res.exitCode == 0 ? res.stdout : (res.stderr.isEmpty ? res.stdout : res.stderr)
            let lines = raw.components(separatedBy: .newlines)
            let maxLines = 280
            let output: String
            if lines.count > maxLines {
                output = lines.prefix(maxLines).joined(separator: "\n") + "\n\n... (truncated \(lines.count - maxLines) more lines)"
            } else {
                output = raw
            }
            DispatchQueue.main.async {
                completion(output.isEmpty ? "No diff output." : output)
            }
        }
    }

    func openRepoInIDEOrTerminal() {
        let path = snapshot.repoPath
        guard !path.isEmpty else { return }

        let idePaths = [
            "/Applications/Cursor.app",
            "/Applications/Visual Studio Code.app",
            "/Applications/Windsurf.app",
            "/Applications/Zed.app"
        ]
        for appPath in idePaths where FileManager.default.fileExists(atPath: appPath) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            proc.arguments = ["-a", appPath, path]
            if (try? proc.run()) != nil {
                return
            }
        }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        proc.arguments = ["-a", "Terminal", path]
        try? proc.run()
    }

    private func finishGitAction(res: (exitCode: Int32, stdout: String, stderr: String), label: String, path: String) {
        let isErr = res.exitCode != 0
        let msg: String
        if isErr {
            msg = Self.conciseError(from: res.stderr.isEmpty ? res.stdout : res.stderr)
        } else {
            msg = "\(label) OK"
        }
        var (snap, meta) = self.readStatus(at: path, previousMsg: msg, isError: isErr)
        snap.isBusy = false
        DispatchQueue.main.async {
            self.apply(snapshot: snap, metadata: meta)
        }
        let clearDelay: TimeInterval = isErr ? 4.5 : 2.8
        DispatchQueue.main.asyncAfter(deadline: .now() + clearDelay) {
            if self.snapshot.statusMessage == msg {
                self.snapshot.statusMessage = ""
                self.snapshot.isError = false
            }
        }
    }

    private func apply(snapshot snap: GitRepoSnapshot, metadata: RepoMetadata) {
        self.snapshot = snap
        self.recentCommits = metadata.commits
        self.conflictFiles = metadata.conflictFiles
        self.hasConflicts = !metadata.conflictFiles.isEmpty
        self.localBranches = metadata.localBranches
        self.stashes = metadata.stashes
        self.isMainBranchGuardActive = snap.isMainBranch
    }

    private static func extractStashRef(from line: String) -> String {
        if let colonIdx = line.firstIndex(of: ":") {
            return String(line[..<colonIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return line.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func loadCustomRoots() -> [String] {
        guard
            let data = try? Data(contentsOf: Self.customRootsURL),
            let paths = try? JSONDecoder().decode([String].self, from: data)
        else {
            return []
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return paths.map { raw in
            if raw.hasPrefix("~/") {
                return home + String(raw.dropFirst(1))
            }
            return raw
        }
    }

    private func scanRepos() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let defaultRoots = [
            "\(home)/Documents/projects",
            "\(home)/Projects",
            "\(home)/Developer",
            "\(home)/Documents"
        ]
        let allRoots = loadCustomRoots() + defaultRoots
        var found: [(path: String, mtime: Date)] = []
        var seenPaths = Set<String>()
        let fm = FileManager.default

        func checkRepo(at dirPath: String) {
            let normalized = (dirPath as NSString).standardizingPath
            guard !seenPaths.contains(normalized) else { return }
            let gitPath = "\(normalized)/.git"
            guard fm.fileExists(atPath: gitPath) else { return }

            var mtime = Date.distantPast
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: gitPath, isDirectory: &isDir) {
                if isDir.boolValue {
                    let attrs = try? fm.attributesOfItem(atPath: "\(gitPath)/index")
                    mtime = (attrs?[.modificationDate] as? Date) ?? .distantPast
                } else if let content = try? String(contentsOfFile: gitPath, encoding: .utf8),
                          let line = content.split(separator: "\n").first,
                          line.hasPrefix("gitdir:") {
                    let target = line.replacingOccurrences(of: "gitdir:", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
                    let resolved = target.hasPrefix("/") ? target : "\(normalized)/\(target)"
                    let attrs = try? fm.attributesOfItem(atPath: "\(resolved)/index")
                    mtime = (attrs?[.modificationDate] as? Date) ?? .distantPast
                }
            }
            if mtime == .distantPast {
                let attrs = try? fm.attributesOfItem(atPath: normalized)
                mtime = (attrs?[.modificationDate] as? Date) ?? .distantPast
            }

            seenPaths.insert(normalized)
            found.append((normalized, mtime))
        }

        for root in allRoots {
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: root, isDirectory: &isDir), isDir.boolValue else { continue }
            checkRepo(at: root)

            guard let level1 = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for item1 in level1 where !item1.hasPrefix(".") {
                let path1 = "\(root)/\(item1)"
                var d1: ObjCBool = false
                guard fm.fileExists(atPath: path1, isDirectory: &d1), d1.boolValue else { continue }
                checkRepo(at: path1)

                // Depth 2 nested discovery
                if !fm.fileExists(atPath: "\(path1)/.git"),
                   let level2 = try? fm.contentsOfDirectory(atPath: path1) {
                    for item2 in level2 where !item2.hasPrefix(".") {
                        let path2 = "\(path1)/\(item2)"
                        var d2: ObjCBool = false
                        if fm.fileExists(atPath: path2, isDirectory: &d2), d2.boolValue {
                            checkRepo(at: path2)
                        }
                    }
                }
            }
        }
        return found.sorted(by: { $0.mtime > $1.mtime }).map { $0.path }
    }

    private func readStatus(at path: String, previousMsg: String, isError: Bool) -> (GitRepoSnapshot, RepoMetadata) {
        let name = URL(fileURLWithPath: path).lastPathComponent
        let branchRes = execGit(["rev-parse", "--abbrev-ref", "HEAD"], in: path)
        let branch = branchRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines)

        let statusRes = execGit(["status", "--porcelain"], in: path)
        let lines = statusRes.stdout.split(separator: "\n", omittingEmptySubsequences: true)

        let diffStats = readDiffStats(in: path)

        var lastCommitDate: Date? = nil
        let logRes = execGit(["log", "-1", "--format=%ct"], in: path)
        if logRes.exitCode == 0 {
            let trimmed = logRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            if let ts = TimeInterval(trimmed) {
                lastCommitDate = Date(timeIntervalSince1970: ts)
            }
        }

        var ahead = 0
        var behind = 0
        let revRes = execGit(["rev-list", "--left-right", "--count", "@{u}...HEAD"], in: path)
        if revRes.exitCode == 0 {
            let parts = revRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines).split(whereSeparator: { $0.isWhitespace })
            if parts.count == 2 {
                behind = Int(parts[0]) ?? 0
                ahead = Int(parts[1]) ?? 0
            }
        }

        let stashRes = execGit(["stash", "list"], in: path)
        let stashLines = stashRes.stdout
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }

        let branchesRes = execGit(["for-each-ref", "--sort=-committerdate", "--format=%(refname:short)", "refs/heads/"], in: path)
        let allBranches = branchesRes.stdout
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
        let recentBranches = Array(allBranches.prefix(6))

        let commitsRes = execGit(["log", "-n", "20", "--format=%H|%h|%s|%ar|%an"], in: path)
        let recentCommits: [GitCommitSummary] = commitsRes.exitCode == 0
            ? Self.parseCommits(commitsRes.stdout)
            : []

        let conflictsRes = execGit(["diff", "--name-only", "--diff-filter=U"], in: path)
        let conflictFiles = conflictsRes.exitCode == 0
            ? conflictsRes.stdout
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            : []

        let snap = GitRepoSnapshot(
            repoName: name,
            repoPath: path,
            branch: branch.isEmpty ? "HEAD" : branch,
            dirtyCount: lines.count,
            diffAddedLines: diffStats.added,
            diffDeletedLines: diffStats.deleted,
            lastCommitDate: lastCommitDate,
            aheadCount: ahead,
            behindCount: behind,
            stashCount: stashLines.count,
            recentBranches: recentBranches,
            statusMessage: previousMsg,
            isError: isError,
            isBusy: false
        )

        let meta = RepoMetadata(
            commits: recentCommits,
            conflictFiles: conflictFiles,
            localBranches: allBranches,
            stashes: stashLines
        )

        return (snap, meta)
    }

    private static func parseCommits(_ output: String) -> [GitCommitSummary] {
        output
            .split(separator: "\n", omittingEmptySubsequences: true)
            .compactMap { rawLine in
                let parts = String(rawLine).components(separatedBy: "|")
                guard parts.count >= 5 else { return nil }
                let hash = parts[0]
                let shortHash = parts[1]
                let author = parts.last ?? ""
                let relativeDate = parts[parts.count - 2]
                let subject = parts[2..<(parts.count - 2)].joined(separator: "|")
                return GitCommitSummary(
                    hash: hash,
                    shortHash: shortHash,
                    subject: subject,
                    relativeDate: relativeDate,
                    author: author
                )
            }
    }

    private func readDiffStats(in path: String) -> (added: Int, deleted: Int) {
        let headDiff = execGit(["diff", "HEAD", "--shortstat"], in: path)
        if headDiff.exitCode == 0 {
            return Self.parseShortStat(headDiff.stdout)
        }
        let unstaged = Self.parseShortStat(execGit(["diff", "--shortstat"], in: path).stdout)
        let staged = Self.parseShortStat(execGit(["diff", "--cached", "--shortstat"], in: path).stdout)
        return (unstaged.added + staged.added, unstaged.deleted + staged.deleted)
    }

    private static func parseShortStat(_ output: String) -> (added: Int, deleted: Int) {
        func extractCount(pattern: String) -> Int {
            guard let range = output.range(of: pattern, options: .regularExpression) else { return 0 }
            let digits = output[range].prefix { $0.isNumber }
            return Int(digits) ?? 0
        }
        return (
            extractCount(pattern: #"\d+(?=\s+insertion)"#),
            extractCount(pattern: #"\d+(?=\s+deletion)"#)
        )
    }

    private func execGit(_ args: [String], in dir: String) -> (exitCode: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        proc.arguments = args
        proc.currentDirectoryURL = URL(fileURLWithPath: dir)
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
            var errData = Data()
            let group = DispatchGroup()
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                group.leave()
            }
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.wait()
            proc.waitUntilExit()

            let outStr = String(data: outData, encoding: .utf8) ?? ""
            let errStr = String(data: errData, encoding: .utf8) ?? ""
            return (proc.terminationStatus, outStr, errStr)
        } catch {
            return (1, "", error.localizedDescription)
        }
    }

    private static func conciseError(from text: String) -> String {
        let lines = text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let preferred = lines.first(where: { $0.lowercased().hasPrefix("fatal:") || $0.lowercased().hasPrefix("error:") }) ?? lines.first ?? "ERR"
        let cleaned = preferred
            .replacingOccurrences(of: "fatal: ", with: "")
            .replacingOccurrences(of: "error: ", with: "")
        return cleaned.count > 26 ? String(cleaned.prefix(25)) + "…" : cleaned
    }
}
