import AppKit
import Foundation

private extension NSTouchBarItem.Identifier {
    static let tray = NSTouchBarItem.Identifier("de.sumaberlin.agy.tray")
    static let gemini5h = NSTouchBarItem.Identifier("de.sumaberlin.agy.gemini5h")
    static let geminiWeekly = NSTouchBarItem.Identifier("de.sumaberlin.agy.geminiWeekly")
    static let workspace = NSTouchBarItem.Identifier("de.sumaberlin.agy.workspace")
    static let finder = NSTouchBarItem.Identifier("de.sumaberlin.agy.finder")
    static let terminal = NSTouchBarItem.Identifier("de.sumaberlin.agy.terminal")
}

private extension NSTouchBar.CustomizationIdentifier {
    static let mainBar = NSTouchBar.CustomizationIdentifier("de.sumaberlin.agy.bar")
}

final class AGYTouchBarController: NSObject, NSTouchBarDelegate {
    private static let antigravityBundleID = "com.google.antigravity"

    private let bridge = TouchBarBridge.shared
    private let quotaService: QuotaService
    private let workspaceWatcher: WorkspaceWatcher

    private let trayItem: NSCustomTouchBarItem
    private let trayButton: NSButton

    private let modalBar: NSTouchBar

    private let gemini5hButton: NSButton
    private let geminiWeeklyButton: NSButton
    private let workspaceButton: NSButton
    private let finderButton: NSButton
    private let terminalButton: NSButton

    private var isPresented = false
    private var countdownTimer: Timer?
    private var activationObserver: NSObjectProtocol?

    var autoShowInAntigravity: Bool = true {
        didSet {
            if autoShowInAntigravity {
                alwaysShow = false
            }
            syncPresentationForCurrentApp()
        }
    }

    var alwaysShow: Bool = false {
        didSet {
            if alwaysShow {
                autoShowInAntigravity = false
                presentBar()
            } else {
                syncPresentationForCurrentApp()
            }
        }
    }

    var onModeChanged: (() -> Void)?

    init(quotaService: QuotaService, workspaceWatcher: WorkspaceWatcher) {
        self.quotaService = quotaService
        self.workspaceWatcher = workspaceWatcher

        self.trayItem = NSCustomTouchBarItem(identifier: .tray)
        self.trayButton = NSButton(title: "✦ --%", target: nil, action: nil)

        self.modalBar = NSTouchBar()
        self.gemini5hButton = NSButton(title: "5h --%", target: nil, action: nil)
        self.geminiWeeklyButton = NSButton(title: "Wk --%", target: nil, action: nil)
        self.workspaceButton = NSButton(title: "● touchBar", target: nil, action: nil)
        self.finderButton = NSButton(title: "Finder", target: nil, action: nil)
        self.terminalButton = NSButton(title: "Term", target: nil, action: nil)

        super.init()

        configureTrayButton()
        configureBarButtons()

        modalBar.delegate = self
        modalBar.customizationIdentifier = .mainBar
        modalBar.defaultItemIdentifiers = [
            .gemini5h,
            .geminiWeekly,
            .workspace,
            .finder,
            .terminal
        ]
    }

    func start() {
        bridge.setSystemModalShowsCloseBox(true)
        let added = bridge.addSystemTrayItem(trayItem)
        bridge.setControlStripPresence(true, for: .tray)

        if !added {
            Logger.log("AGYTouchBarController: failed to add system tray item")
        }

        updateQuotaUI(quotaService.latestSnapshot)
        updateWorkspaceUI(workspaceWatcher.state)

        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self else { return }
            let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            let bundleID = app?.bundleIdentifier ?? ""
            self.handleAppActivated(bundleID: bundleID)
        }

        countdownTimer = Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.updateQuotaUI(self.quotaService.latestSnapshot)
        }

        syncPresentationForCurrentApp()
    }

    func stop() {
        countdownTimer?.invalidate()
        countdownTimer = nil
        if let observer = activationObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            activationObserver = nil
        }
        dismissBar()
        bridge.setControlStripPresence(false, for: .tray)
        bridge.removeSystemTrayItem(trayItem)
    }

    func toggleBar() {
        if isPresented {
            minimizeBar()
        } else {
            presentBar()
            quotaService.refreshIfStale(minAge: 300)
        }
    }

    func presentBar() {
        let ok = bridge.presentSystemModalTouchBar(
            modalBar,
            placement: 0,
            systemTrayItemIdentifier: .tray
        )
        if ok {
            isPresented = true
        }
    }

    func minimizeBar() {
        bridge.minimizeSystemModalTouchBar(modalBar)
        isPresented = false
    }

    func dismissBar() {
        bridge.dismissSystemModalTouchBar(modalBar)
        isPresented = false
    }

    private func syncPresentationForCurrentApp() {
        if alwaysShow {
            presentBar()
            return
        }
        guard autoShowInAntigravity else { return }
        let frontBundle = NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? ""
        if frontBundle == Self.antigravityBundleID {
            presentBar()
            quotaService.refreshIfStale(minAge: 300)
        } else if isPresented {
            minimizeBar()
        }
    }

    private func handleAppActivated(bundleID: String) {
        if alwaysShow {
            if !isPresented { presentBar() }
            if bundleID == Self.antigravityBundleID {
                quotaService.refreshIfStale(minAge: 300)
            }
            return
        }
        guard autoShowInAntigravity else { return }
        if bundleID == Self.antigravityBundleID {
            presentBar()
            quotaService.refreshIfStale(minAge: 300)
        } else if isPresented {
            minimizeBar()
        }
    }

    // MARK: - NSTouchBarDelegate
    func touchBar(_ touchBar: NSTouchBar, makeItemForIdentifier identifier: NSTouchBarItem.Identifier) -> NSTouchBarItem? {
        let item = NSCustomTouchBarItem(identifier: identifier)
        switch identifier {
        case .gemini5h:
            item.view = gemini5hButton
        case .geminiWeekly:
            item.view = geminiWeeklyButton
        case .workspace:
            item.view = workspaceButton
        case .finder:
            item.view = finderButton
        case .terminal:
            item.view = terminalButton
        default:
            return nil
        }
        return item
    }

    // MARK: - UI Configuration
    private func configureTrayButton() {
        trayButton.target = self
        trayButton.action = #selector(trayTapped)
        trayButton.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        trayButton.bezelColor = NSColor(calibratedWhite: 0.16, alpha: 1.0)
        trayButton.setContentHuggingPriority(.required, for: .horizontal)
        trayItem.view = trayButton
    }

    private func configureBarButtons() {
        for btn in [gemini5hButton, geminiWeeklyButton] {
            btn.target = self
            btn.action = #selector(refreshQuotaTapped)
            btn.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
            btn.bezelColor = NSColor(calibratedWhite: 0.20, alpha: 1.0)
            btn.setContentHuggingPriority(.required, for: .horizontal)
        }

        workspaceButton.target = self
        workspaceButton.action = #selector(workspaceTapped)
        workspaceButton.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        workspaceButton.bezelColor = NSColor(calibratedWhite: 0.14, alpha: 1.0)
        workspaceButton.setContentHuggingPriority(.defaultHigh, for: .horizontal)

        finderButton.target = self
        finderButton.action = #selector(finderTapped)
        finderButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        finderButton.bezelColor = NSColor(calibratedRed: 0.16, green: 0.36, blue: 0.62, alpha: 1.0)
        finderButton.imagePosition = .imageLeading
        if let img = NSImage(systemSymbolName: "folder.fill", accessibilityDescription: "Finder") {
            finderButton.image = img
        }

        terminalButton.target = self
        terminalButton.action = #selector(terminalTapped)
        terminalButton.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        terminalButton.bezelColor = NSColor(calibratedWhite: 0.24, alpha: 1.0)
        terminalButton.imagePosition = .imageLeading
        if let img = NSImage(systemSymbolName: "terminal.fill", accessibilityDescription: "Terminal") {
            terminalButton.image = img
        }
    }

    // MARK: - Live Updates
    func updateQuotaUI(_ snapshot: QuotaSnapshot) {
        if let b5 = snapshot.gemini5h {
            let pct = b5.remainingPercent
            let cd = QuotaSnapshot.formatCountdown(until: b5.resetTime)
            let label = cd.isEmpty ? "5h \(pct)%" : "5h \(pct)% · \(cd)"
            gemini5hButton.title = label
            gemini5hButton.bezelColor = pillColor(forPercent: pct)

            trayButton.attributedTitle = NSAttributedString(
                string: "✦ \(pct)%",
                attributes: [
                    .foregroundColor: textColor(forPercent: pct),
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
                ]
            )
            trayButton.bezelColor = trayColor(forPercent: pct)
        } else {
            gemini5hButton.title = snapshot.errorMessage != nil ? "5h err" : "5h --%"
            gemini5hButton.bezelColor = NSColor(calibratedWhite: 0.22, alpha: 1.0)
            trayButton.title = "✦ --%"
            trayButton.bezelColor = NSColor(calibratedWhite: 0.18, alpha: 1.0)
        }

        if let bw = snapshot.geminiWeekly {
            let pct = bw.remainingPercent
            let cd = QuotaSnapshot.formatCountdown(until: bw.resetTime)
            let label = cd.isEmpty ? "Wk \(pct)%" : "Wk \(pct)% · \(cd)"
            geminiWeeklyButton.title = label
            geminiWeeklyButton.bezelColor = pillColor(forPercent: pct)
        } else {
            geminiWeeklyButton.title = snapshot.errorMessage != nil ? "Wk err" : "Wk --%"
            geminiWeeklyButton.bezelColor = NSColor(calibratedWhite: 0.22, alpha: 1.0)
        }
    }

    func updateWorkspaceUI(_ state: AgentState) {
        let name = truncate(state.workspaceName.isEmpty ? "AGY" : state.workspaceName, maxLength: 14)
        let dotColor: NSColor = state.isRunning
            ? NSColor(calibratedRed: 0.35, green: 0.68, blue: 1.0, alpha: 1.0)
            : NSColor(calibratedRed: 0.30, green: 0.85, blue: 0.45, alpha: 1.0)

        let title = NSMutableAttributedString(
            string: "● ",
            attributes: [
                .foregroundColor: dotColor,
                .font: NSFont.systemFont(ofSize: 10, weight: .bold)
            ]
        )
        title.append(NSAttributedString(
            string: name,
            attributes: [
                .foregroundColor: NSColor.white,
                .font: NSFont.systemFont(ofSize: 12, weight: .medium)
            ]
        ))
        workspaceButton.attributedTitle = title
    }

    private func truncate(_ text: String, maxLength: Int) -> String {
        guard text.count > maxLength else { return text }
        let idx = text.index(text.startIndex, offsetBy: maxLength - 1)
        return String(text[..<idx]) + "…"
    }

    private func pillColor(forPercent pct: Int) -> NSColor {
        if pct >= 50 {
            return NSColor(calibratedRed: 0.12, green: 0.42, blue: 0.22, alpha: 1.0)
        } else if pct >= 20 {
            return NSColor(calibratedRed: 0.52, green: 0.34, blue: 0.08, alpha: 1.0)
        } else {
            return NSColor(calibratedRed: 0.55, green: 0.14, blue: 0.14, alpha: 1.0)
        }
    }

    private func trayColor(forPercent pct: Int) -> NSColor {
        if pct >= 50 {
            return NSColor(calibratedRed: 0.09, green: 0.26, blue: 0.15, alpha: 1.0)
        } else if pct >= 20 {
            return NSColor(calibratedRed: 0.32, green: 0.22, blue: 0.06, alpha: 1.0)
        } else {
            return NSColor(calibratedRed: 0.38, green: 0.10, blue: 0.10, alpha: 1.0)
        }
    }

    private func textColor(forPercent pct: Int) -> NSColor {
        if pct >= 50 {
            return NSColor(calibratedRed: 0.58, green: 0.96, blue: 0.68, alpha: 1.0)
        } else if pct >= 20 {
            return NSColor(calibratedRed: 1.0, green: 0.80, blue: 0.40, alpha: 1.0)
        } else {
            return NSColor(calibratedRed: 1.0, green: 0.50, blue: 0.48, alpha: 1.0)
        }
    }

    // MARK: - Actions
    @objc private func trayTapped() {
        toggleBar()
    }

    @objc private func refreshQuotaTapped() {
        gemini5hButton.title = "5h …"
        geminiWeeklyButton.title = "Wk …"
        quotaService.refreshNow()
    }

    @objc private func workspaceTapped() {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: Self.antigravityBundleID).first {
            app.activate(options: [.activateIgnoringOtherApps])
        } else {
            workspaceWatcher.openInFinder()
        }
    }

    @objc private func finderTapped() {
        workspaceWatcher.openInFinder()
    }

    @objc private func terminalTapped() {
        workspaceWatcher.openInTerminal()
    }
}
