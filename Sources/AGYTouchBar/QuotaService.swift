import AppKit
import Foundation

struct QuotaBucket {
    let id: String
    let name: String
    let window: String
    let remainingFraction: Double
    let resetTime: Date?
    let description: String?

    var remainingPercent: Int {
        return max(0, min(100, Int((remainingFraction * 100.0).rounded())))
    }
}

struct QuotaGroup {
    let name: String
    let buckets: [QuotaBucket]
}

struct QuotaSnapshot {
    let groups: [QuotaGroup]
    let gemini5h: QuotaBucket?
    let geminiWeekly: QuotaBucket?
    let fetchedAt: Date
    let errorMessage: String?

    static func empty(error: String? = nil) -> QuotaSnapshot {
        QuotaSnapshot(groups: [], gemini5h: nil, geminiWeekly: nil, fetchedAt: Date(), errorMessage: error)
    }

    static func formatCountdown(until date: Date?, now: Date = Date()) -> String {
        guard let date else { return "" }
        let seconds = Int(date.timeIntervalSince(now))
        if seconds <= 0 { return "now" }

        let days = seconds / 86_400
        let hours = (seconds % 86_400) / 3_600
        let minutes = (seconds % 3_600) / 60

        if days > 0 {
            return hours > 0 ? "\(days)d\(hours)h" : "\(days)d"
        }
        if hours > 0 {
            return minutes > 0 ? "\(hours)h\(minutes)m" : "\(hours)h"
        }
        return "\(max(1, minutes))m"
    }

    static func formatAbsoluteLocal(_ date: Date?) -> String {
        guard let date else { return "—" }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }
}

// MARK: - Raw JSON Schema for `agy usage --json`
private struct RawUsageResponse: Decodable {
    let status: String?
    let command: RawCommand?
}

private struct RawCommand: Decodable {
    let name: String?
    let data: RawUsageData?
}

private struct RawUsageData: Decodable {
    let groups: [RawQuotaGroup]?
}

private struct RawQuotaGroup: Decodable {
    let name: String?
    let buckets: [RawQuotaBucket]?
}

private struct RawQuotaBucket: Decodable {
    let id: String?
    let name: String?
    let description: String?
    let window: String?
    let remaining_fraction: Double?
    let reset_time: String?
}

final class QuotaService {
    var onUpdate: ((QuotaSnapshot) -> Void)?
    private(set) var latestSnapshot: QuotaSnapshot = .empty()
    private(set) var isFetching: Bool = false

    private static let antigravityBundleID = "com.google.antigravity"
    private let agyPath: String
    private let queue = DispatchQueue(label: "de.sumaberlin.AGYTouchBar.quota", qos: .utility)
    private var lastFetchAttemptAt: Date?
    private var pendingDebounceWork: DispatchWorkItem?

    private static let isoWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoStandard: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static func resolveAgyPath() -> String {
        let candidates = [
            "\(NSHomeDirectory())/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy"
        ]
        for path in candidates {
            if FileManager.default.isExecutableFile(atPath: path) {
                return path
            }
        }
        return candidates[0]
    }

    init(agyPath: String? = nil) {
        self.agyPath = agyPath ?? Self.resolveAgyPath()
    }

    func start() {
        let isAntigravityRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: Self.antigravityBundleID).isEmpty
        if isAntigravityRunning {
            refreshNow()
        } else {
            Logger.log("QuotaService: Antigravity not running at launch; waiting for activation/event")
        }
    }

    func stop() {
        pendingDebounceWork?.cancel()
        pendingDebounceWork = nil
    }

    func refreshIfStale(minAge: TimeInterval = 300) {
        queue.async { [weak self] in
            guard let self else { return }
            if let last = self.lastFetchAttemptAt, Date().timeIntervalSince(last) < minAge {
                return
            }
            self.performRefreshOnQueue()
        }
    }

    func scheduleDebouncedRefresh(delay: TimeInterval = 2.0) {
        pendingDebounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.refreshNow()
        }
        pendingDebounceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func refreshNow() {
        queue.async { [weak self] in
            self?.performRefreshOnQueue()
        }
    }

    private func performRefreshOnQueue() {
        if isFetching {
            Logger.log("QuotaService: skip refresh (already fetching)")
            return
        }
        isFetching = true
        lastFetchAttemptAt = Date()
        defer { isFetching = false }

        let result = runAgyUsage()
        DispatchQueue.main.async {
            self.latestSnapshot = result
            self.onUpdate?(result)
        }
    }

    private func runAgyUsage() -> QuotaSnapshot {
        let executableURL = URL(fileURLWithPath: agyPath)
        guard FileManager.default.isExecutableFile(atPath: agyPath) else {
            Logger.log("QuotaService: agy binary not found at \(agyPath)")
            return .empty(error: "agy not found")
        }

        let process = Process()
        process.executableURL = executableURL
        process.arguments = ["usage", "--json"]

        var env = ProcessInfo.processInfo.environment
        let home = NSHomeDirectory()
        env["HOME"] = home
        let basePath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        env["PATH"] = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:\(basePath)"
        process.environment = env

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in
            semaphore.signal()
        }

        do {
            try process.run()
        } catch {
            Logger.log("QuotaService: failed to run agy usage: \(error.localizedDescription)")
            return .empty(error: error.localizedDescription)
        }

        let waitResult = semaphore.wait(timeout: .now() + 20)
        if waitResult == .timedOut {
            process.terminate()
            Logger.log("QuotaService: agy usage timed out after 20s")
            return preservingPrevious(error: "timeout")
        }

        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()

        guard process.terminationStatus == 0 else {
            let errText = String(data: stderrData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "exit \(process.terminationStatus)"
            Logger.log("QuotaService: agy usage failed (\(process.terminationStatus)): \(errText)")
            return preservingPrevious(error: errText.isEmpty ? "exit \(process.terminationStatus)" : errText)
        }

        guard let snapshot = parseJSON(stdoutData) else {
            let preview = String(data: stdoutData.prefix(240), encoding: .utf8) ?? "<binary>"
            Logger.log("QuotaService: failed to decode JSON: \(preview)")
            return preservingPrevious(error: "parse error")
        }

        let g5 = snapshot.gemini5h.map { "\($0.remainingPercent)%" } ?? "n/a"
        let gw = snapshot.geminiWeekly.map { "\($0.remainingPercent)%" } ?? "n/a"
        Logger.log("QuotaService: fetched OK (Gemini 5h=\(g5), Weekly=\(gw), groups=\(snapshot.groups.count))")
        return snapshot
    }

    private func preservingPrevious(error: String) -> QuotaSnapshot {
        if latestSnapshot.gemini5h != nil || latestSnapshot.geminiWeekly != nil {
            return QuotaSnapshot(
                groups: latestSnapshot.groups,
                gemini5h: latestSnapshot.gemini5h,
                geminiWeekly: latestSnapshot.geminiWeekly,
                fetchedAt: latestSnapshot.fetchedAt,
                errorMessage: error
            )
        }
        return .empty(error: error)
    }

    private func parseJSON(_ data: Data) -> QuotaSnapshot? {
        guard let decoded = try? JSONDecoder().decode(RawUsageResponse.self, from: data),
              let rawGroups = decoded.command?.data?.groups else {
            return nil
        }

        var groups: [QuotaGroup] = []
        var gemini5h: QuotaBucket?
        var geminiWeekly: QuotaBucket?

        for rg in rawGroups {
            let groupName = rg.name ?? "Unknown"
            let buckets: [QuotaBucket] = (rg.buckets ?? []).compactMap { rb in
                guard let fraction = rb.remaining_fraction else { return nil }
                let id = rb.id ?? ""
                let window = rb.window ?? ""
                let reset = parseDate(rb.reset_time)
                return QuotaBucket(
                    id: id,
                    name: rb.name ?? window,
                    window: window,
                    remainingFraction: fraction,
                    resetTime: reset,
                    description: rb.description
                )
            }
            groups.append(QuotaGroup(name: groupName, buckets: buckets))

            let isGeminiGroup = groupName.lowercased().contains("gemini")
            for b in buckets {
                if b.id == "gemini-5h" || (isGeminiGroup && b.window == "5h" && gemini5h == nil) {
                    gemini5h = b
                }
                if b.id == "gemini-weekly" || (isGeminiGroup && b.window == "weekly" && geminiWeekly == nil) {
                    geminiWeekly = b
                }
            }
        }

        return QuotaSnapshot(
            groups: groups,
            gemini5h: gemini5h,
            geminiWeekly: geminiWeekly,
            fetchedAt: Date(),
            errorMessage: nil
        )
    }

    private func parseDate(_ raw: String?) -> Date? {
        guard let raw, !raw.isEmpty else { return nil }
        if let d = Self.isoWithFractional.date(from: raw) { return d }
        return Self.isoStandard.date(from: raw)
    }
}
