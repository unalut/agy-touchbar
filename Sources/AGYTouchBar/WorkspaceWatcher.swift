import AppKit
import Foundation

struct AgentState: Equatable {
    var workspacePath: String
    var workspaceName: String
    var agentStatus: String
    var modelName: String
    var updatedAt: TimeInterval

    static let defaultFallback = AgentState(
        workspacePath: NSHomeDirectory(),
        workspaceName: "AGY",
        agentStatus: "idle",
        modelName: "",
        updatedAt: 0
    )

    var isRunning: Bool {
        return agentStatus == "running"
    }
}

private struct RawAgentState: Decodable {
    let workspace: String?
    let workspaceName: String?
    let modelName: String?
    let status: String?
    let updatedAt: Double?
}

final class WorkspaceWatcher {
    var onChange: ((AgentState, _ didTransitionToIdle: Bool) -> Void)?
    private(set) var state: AgentState = .defaultFallback

    private let configDirURL: URL
    private let stateURL: URL
    private var dirFD: CInt = -1
    private var dispatchSource: DispatchSourceFileSystemObject?
    private var fallbackTimer: Timer?
    private var lastMTime: Date?

    init() {
        let home = NSHomeDirectory()
        configDirURL = URL(fileURLWithPath: "\(home)/.config/agy-touchbar", isDirectory: true)
        stateURL = configDirURL.appendingPathComponent("state.json")
    }

    func start() {
        try? FileManager.default.createDirectory(at: configDirURL, withIntermediateDirectories: true)
        reloadState(notifyInitial: true)
        startDirectoryMonitor()
        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.checkMTimeAndReload()
        }
    }

    func stop() {
        dispatchSource?.cancel()
        dispatchSource = nil
        if dirFD >= 0 {
            close(dirFD)
            dirFD = -1
        }
        fallbackTimer?.invalidate()
        fallbackTimer = nil
    }

    private func startDirectoryMonitor() {
        let fd = open(configDirURL.path, O_EVTONLY)
        guard fd >= 0 else {
            Logger.log("WorkspaceWatcher: could not open \(configDirURL.path) for monitoring")
            return
        }
        dirFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .extend, .attrib],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.reloadState(notifyInitial: false)
        }
        source.setCancelHandler { [weak self] in
            if let self, self.dirFD >= 0 {
                close(self.dirFD)
                self.dirFD = -1
            }
        }
        source.resume()
        dispatchSource = source
    }

    private func checkMTimeAndReload() {
        let attrs = try? FileManager.default.attributesOfItem(atPath: stateURL.path)
        let mtime = attrs?[.modificationDate] as? Date
        if mtime != lastMTime {
            reloadState(notifyInitial: false)
        }
    }

    private func reloadState(notifyInitial: Bool) {
        let attrs = try? FileManager.default.attributesOfItem(atPath: stateURL.path)
        lastMTime = attrs?[.modificationDate] as? Date

        guard let data = try? Data(contentsOf: stateURL),
              let raw = try? JSONDecoder().decode(RawAgentState.self, from: data) else {
            if notifyInitial {
                onChange?(state, false)
            }
            return
        }

        let wsPath = (raw.workspace?.isEmpty == false ? raw.workspace! : state.workspacePath)
        let wsName: String
        if let name = raw.workspaceName, !name.isEmpty {
            wsName = name
        } else {
            wsName = URL(fileURLWithPath: wsPath).lastPathComponent
        }

        let newState = AgentState(
            workspacePath: wsPath,
            workspaceName: wsName,
            agentStatus: raw.status ?? "idle",
            modelName: raw.modelName ?? "",
            updatedAt: raw.updatedAt ?? 0
        )

        let transitionedToIdle = state.isRunning && !newState.isRunning
        if notifyInitial || newState != state {
            state = newState
            Logger.log("WorkspaceWatcher: state updated (workspace=\(newState.workspaceName), status=\(newState.agentStatus))")
            onChange?(newState, transitionedToIdle)
        }
    }

    func openInFinder() {
        let path = state.workspacePath
        guard !path.isEmpty else { return }
        Logger.log("WorkspaceWatcher: opening Finder at \(path)")
        let url = URL(fileURLWithPath: path, isDirectory: true)
        NSWorkspace.shared.open(url)
    }

    func openInTerminal() {
        let path = state.workspacePath
        guard !path.isEmpty else { return }
        Logger.log("WorkspaceWatcher: opening Terminal at \(path)")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        proc.arguments = ["-a", "Terminal", path]
        try? proc.run()
    }
}
