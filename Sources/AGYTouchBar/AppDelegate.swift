import AppKit
import Foundation

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let quotaService = QuotaService()
    private let workspaceWatcher = WorkspaceWatcher()
    private var touchBarController: AGYTouchBarController!

    func applicationDidFinishLaunching(_ notification: Notification) {
        Logger.reset()
        Logger.log("AppDelegate: applicationDidFinishLaunching")

        NSApp.setActivationPolicy(.accessory)

        touchBarController = AGYTouchBarController(
            quotaService: quotaService,
            workspaceWatcher: workspaceWatcher
        )

        quotaService.onUpdate = { [weak self] snapshot in
            self?.handleQuotaUpdate(snapshot)
        }

        workspaceWatcher.onChange = { [weak self] state, didTransitionToIdle in
            self?.touchBarController.updateWorkspaceUI(state)
            if didTransitionToIdle {
                self?.quotaService.scheduleDebouncedRefresh(delay: 2.0)
            }
        }

        touchBarController.start()
        workspaceWatcher.start()
        quotaService.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        Logger.log("AppDelegate: applicationWillTerminate")
        quotaService.stop()
        workspaceWatcher.stop()
        touchBarController.stop()
    }

    private func handleQuotaUpdate(_ snapshot: QuotaSnapshot) {
        touchBarController.updateQuotaUI(snapshot)
    }
}
