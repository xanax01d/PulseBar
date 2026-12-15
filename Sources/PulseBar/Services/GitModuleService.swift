import Foundation

struct GitRepoSnapshot {
    var repoName: String = "No Repo"
    var repoPath: String = ""
    var branch: String = "-"
    var dirtyCount: Int = 0
    var aheadCount: Int = 0
    var statusMessage: String = ""
    var isBusy: Bool = false
}

final class GitModuleService: ObservableObject {
    @Published var snapshot = GitRepoSnapshot()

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
                }
                return
            }

            if self.selectedIndex >= self.discoveredRepos.count {
                self.selectedIndex = 0
            }
            let path = self.discoveredRepos[self.selectedIndex]
            let snap = self.readStatus(at: path, previousMsg: self.snapshot.statusMessage)
            DispatchQueue.main.async {
                self.snapshot = snap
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
            let snap = self.readStatus(at: path, previousMsg: "")
            DispatchQueue.main.async {
                self.snapshot = snap
            }
        }
    }

    func runGitAction(_ args: [String], label: String) {
        let path = snapshot.repoPath
        guard !path.isEmpty, !snapshot.isBusy else { return }

        DispatchQueue.main.async {
            self.snapshot.isBusy = true
            self.snapshot.statusMessage = label + "..."
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            let res = self.execGit(args, in: path)
            let msg = res.exitCode == 0 ? "\(label) OK" : "ERR"
            var snap = self.readStatus(at: path, previousMsg: msg)
            snap.isBusy = false
            DispatchQueue.main.async {
                self.snapshot = snap
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
                if self.snapshot.statusMessage == msg {
                    self.snapshot.statusMessage = ""
                }
            }
        }
    }

    private func scanRepos() -> [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let roots = [
            "\(home)/Documents/projects",
            "\(home)/Projects",
            "\(home)/Developer",
            "\(home)/Documents"
        ]
        var found: [(path: String, mtime: Date)] = []
        let fm = FileManager.default

        for root in roots {
            guard let items = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for item in items {
                let full = "\(root)/\(item)"
                let gitDir = "\(full)/.git"
                if fm.fileExists(atPath: gitDir) {
                    let attrs = try? fm.attributesOfItem(atPath: "\(gitDir)/index")
                    let mtime = (attrs?[.modificationDate] as? Date) ?? .distantPast
                    if !found.contains(where: { $0.path == full }) {
                        found.append((full, mtime))
                    }
                }
            }
        }
        return found.sorted(by: { $0.mtime > $1.mtime }).map { $0.path }
    }

    private func readStatus(at path: String, previousMsg: String) -> GitRepoSnapshot {
        let name = URL(fileURLWithPath: path).lastPathComponent
        let branchRes = execGit(["rev-parse", "--abbrev-ref", "HEAD"], in: path)
        let branch = branchRes.output.trimmingCharacters(in: .whitespacesAndNewlines)

        let statusRes = execGit(["status", "--porcelain"], in: path)
        let lines = statusRes.output.split(separator: "\n", omittingEmptySubsequences: true)

        var ahead = 0
        let revRes = execGit(["rev-list", "--count", "@{u}..HEAD"], in: path)
        if revRes.exitCode == 0 {
            ahead = Int(revRes.output.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        }

        return GitRepoSnapshot(
            repoName: name,
            repoPath: path,
            branch: branch.isEmpty ? "HEAD" : branch,
            dirtyCount: lines.count,
            aheadCount: ahead,
            statusMessage: previousMsg,
            isBusy: false
        )
    }

    private func execGit(_ args: [String], in dir: String) -> (exitCode: Int32, output: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        proc.arguments = args
        proc.currentDirectoryURL = URL(fileURLWithPath: dir)
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        do {
            try proc.run()
            proc.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let str = String(data: data, encoding: .utf8) ?? ""
            return (proc.terminationStatus, str)
        } catch {
            return (1, "")
        }
    }
}
