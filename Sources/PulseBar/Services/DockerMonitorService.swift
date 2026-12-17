import Foundation

struct DockerContainerInfo: Identifiable, Hashable {
    let id: String
    let name: String
    let image: String
    let state: String
    let status: String
    var isRunning: Bool
}

final class DockerMonitorService: ObservableObject {
    @Published var containers: [DockerContainerInfo] = []
    @Published var selectedID: String? = nil
    @Published var dockerAvailable: Bool = true
    @Published var statusMessage: String = ""
    @Published var isBusy: Bool = false

    private let queue = DispatchQueue(label: "com.pulsebar.docker", qos: .utility)

    private static let dockerSearchPaths = [
        "/opt/homebrew/bin/docker",
        "/usr/local/bin/docker",
        "/Applications/Docker.app/Contents/Resources/bin/docker"
    ]

    var selectedContainer: DockerContainerInfo? {
        if let selectedID, let match = containers.first(where: { $0.id == selectedID }) {
            return match
        }
        return containers.first
    }

    func refresh() {
        queue.async { [weak self] in
            guard let self = self else { return }
            guard let dockerBin = self.resolveDockerBinary() else {
                DispatchQueue.main.async {
                    self.dockerAvailable = false
                    self.containers = []
                    self.selectedID = nil
                    self.statusMessage = "Docker not found"
                }
                return
            }

            let res = self.execDocker(
                binary: dockerBin,
                args: ["ps", "-a", "--format", "{{.ID}}|{{.Names}}|{{.Image}}|{{.State}}|{{.Status}}"],
                timeout: 4.0
            )

            if res.exitCode != 0 {
                let errText = res.stderr.isEmpty ? res.stdout : res.stderr
                let lower = errText.lowercased()
                let isDaemonDown = lower.contains("daemon") || lower.contains("connect")
                DispatchQueue.main.async {
                    self.dockerAvailable = !isDaemonDown ? true : false
                    self.containers = []
                    self.selectedID = nil
                    self.statusMessage = isDaemonDown ? "Daemon offline" : Self.conciseError(errText)
                }
                return
            }

            let parsed = Self.parseContainers(res.stdout)
            DispatchQueue.main.async {
                self.dockerAvailable = true
                self.containers = parsed
                if let current = self.selectedID, parsed.contains(where: { $0.id == current }) {
                    // keep selection
                } else {
                    self.selectedID = parsed.first?.id
                }
                if !self.isBusy && (self.statusMessage == "Docker not found" || self.statusMessage == "Daemon offline") {
                    self.statusMessage = ""
                }
            }
        }
    }

    func selectContainer(_ id: String) {
        DispatchQueue.main.async {
            if self.containers.contains(where: { $0.id == id }) {
                self.selectedID = id
            }
        }
    }

    func cycleContainer() {
        guard !containers.isEmpty else { return }
        if let current = selectedID,
           let idx = containers.firstIndex(where: { $0.id == current }) {
            let nextIdx = (idx + 1) % containers.count
            selectedID = containers[nextIdx].id
        } else {
            selectedID = containers.first?.id
        }
    }

    func restartSelected() {
        guard let target = selectedContainer, !isBusy else { return }
        runContainerAction(args: ["restart", target.id], label: "RESTART \(target.name)")
    }

    func toggleStopStartSelected() {
        guard let target = selectedContainer, !isBusy else { return }
        if target.isRunning {
            runContainerAction(args: ["stop", target.id], label: "STOP \(target.name)")
        } else {
            runContainerAction(args: ["start", target.id], label: "START \(target.name)")
        }
    }

    func fetchLogsForSelected(completion: @escaping (String) -> Void) {
        guard let target = selectedContainer else {
            DispatchQueue.main.async { completion("No container selected.") }
            return
        }
        queue.async { [weak self] in
            guard let self = self else { return }
            guard let dockerBin = self.resolveDockerBinary() else {
                DispatchQueue.main.async { completion("Docker binary not found.") }
                return
            }
            let res = self.execDocker(binary: dockerBin, args: ["logs", "--tail", "150", target.id], timeout: 5.0)
            let combined = [res.stdout, res.stderr]
                .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .joined(separator: "\n")
            DispatchQueue.main.async {
                completion(combined.isEmpty ? "No logs available for \(target.name)." : combined)
            }
        }
    }

    private func runContainerAction(args: [String], label: String) {
        DispatchQueue.main.async {
            self.isBusy = true
            self.statusMessage = "\(label)..."
        }

        queue.async { [weak self] in
            guard let self = self else { return }
            guard let dockerBin = self.resolveDockerBinary() else {
                DispatchQueue.main.async {
                    self.isBusy = false
                    self.dockerAvailable = false
                    self.statusMessage = "Docker not found"
                }
                return
            }

            let res = self.execDocker(binary: dockerBin, args: args, timeout: 15.0)
            let msg = res.exitCode == 0
                ? "\(label) OK"
                : Self.conciseError(res.stderr.isEmpty ? res.stdout : res.stderr)

            let listRes = self.execDocker(
                binary: dockerBin,
                args: ["ps", "-a", "--format", "{{.ID}}|{{.Names}}|{{.Image}}|{{.State}}|{{.Status}}"],
                timeout: 4.0
            )
            let parsed = listRes.exitCode == 0 ? Self.parseContainers(listRes.stdout) : self.containers

            DispatchQueue.main.async {
                self.isBusy = false
                self.containers = parsed
                if let current = self.selectedID, parsed.contains(where: { $0.id == current }) {
                    // keep selection
                } else {
                    self.selectedID = parsed.first?.id
                }
                self.statusMessage = msg
            }

            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                if self.statusMessage == msg {
                    self.statusMessage = ""
                }
            }
        }
    }

    private func resolveDockerBinary() -> String? {
        Self.dockerSearchPaths.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    private static func parseContainers(_ output: String) -> [DockerContainerInfo] {
        output
            .split(separator: "\n", omittingEmptySubsequences: true)
            .compactMap { line in
                let parts = String(line).components(separatedBy: "|")
                guard parts.count >= 5 else { return nil }
                let id = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
                let name = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
                let image = parts[2].trimmingCharacters(in: .whitespacesAndNewlines)
                let state = parts[3].trimmingCharacters(in: .whitespacesAndNewlines)
                let status = parts[4...].joined(separator: "|").trimmingCharacters(in: .whitespacesAndNewlines)
                let isRunning = state.lowercased() == "running"
                return DockerContainerInfo(
                    id: id,
                    name: name,
                    image: image,
                    state: state,
                    status: status,
                    isRunning: isRunning
                )
            }
    }

    private func execDocker(binary: String, args: [String], timeout: TimeInterval) -> (exitCode: Int32, stdout: String, stderr: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: binary)
        proc.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        do {
            try proc.run()
        } catch {
            return (1, "", error.localizedDescription)
        }

        let group = DispatchGroup()
        var outData = Data()
        var errData = Data()

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        group.enter()
        DispatchQueue.global(qos: .utility).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }

        if group.wait(timeout: .now() + timeout) == .timedOut {
            if proc.isRunning {
                proc.terminate()
            }
            return (124, "", "Timeout")
        }

        proc.waitUntilExit()
        let outStr = String(data: outData, encoding: .utf8) ?? ""
        let errStr = String(data: errData, encoding: .utf8) ?? ""
        return (proc.terminationStatus, outStr, errStr)
    }

    private static func conciseError(_ text: String) -> String {
        let first = text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) } ?? "Docker ERR"
        return first.count > 26 ? String(first.prefix(25)) + "…" : first
    }
}
