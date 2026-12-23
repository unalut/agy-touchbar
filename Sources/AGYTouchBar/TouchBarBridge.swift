import AppKit
import Foundation
import ObjectiveC.runtime

final class TouchBarBridge {
    static let shared = TouchBarBridge()

    private typealias SetShowsCloseBoxFn = @convention(c) (Bool) -> Void
    private typealias SetControlStripPresenceFn = @convention(c) (CFString, Bool) -> Void

    private typealias AddTrayItemIMP = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void
    private typealias RemoveTrayItemIMP = @convention(c) (AnyClass, Selector, NSTouchBarItem) -> Void
    private typealias PresentWithPlacementIMP = @convention(c) (AnyClass, Selector, NSTouchBar, Int64, NSTouchBarItem.Identifier) -> Void
    private typealias PresentLegacyIMP = @convention(c) (AnyClass, Selector, NSTouchBar, NSTouchBarItem.Identifier) -> Void
    private typealias MinimizeIMP = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void
    private typealias DismissIMP = @convention(c) (AnyClass, Selector, NSTouchBar) -> Void

    private var dfrHandle: UnsafeMutableRawPointer?
    private var setShowsCloseBoxFn: SetShowsCloseBoxFn?
    private var setControlStripPresenceFn: SetControlStripPresenceFn?

    private var addTrayItemSel: Selector?
    private var addTrayItemIMP: AddTrayItemIMP?

    private var removeTrayItemSel: Selector?
    private var removeTrayItemIMP: RemoveTrayItemIMP?

    private var presentWithPlacementSel: Selector?
    private var presentWithPlacementIMP: PresentWithPlacementIMP?

    private var presentLegacySel: Selector?
    private var presentLegacyIMP: PresentLegacyIMP?

    private var minimizeSel: Selector?
    private var minimizeIMP: MinimizeIMP?

    private var dismissSel: Selector?
    private var dismissIMP: DismissIMP?

    var isAvailable: Bool {
        return addTrayItemIMP != nil && (presentWithPlacementIMP != nil || presentLegacyIMP != nil)
    }

    private init() {
        loadDFR()
        resolveSelectors()
    }

    private func loadDFR() {
        let path = "/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation"
        guard let handle = dlopen(path, RTLD_NOW) else {
            let err = dlerror().map { String(cString: $0) } ?? "unknown error"
            Logger.log("TouchBarBridge: dlopen failed for \(path): \(err)")
            return
        }
        dfrHandle = handle
        Logger.log("TouchBarBridge: dlopen succeeded for DFRFoundation")

        if let sym = dlsym(handle, "DFRSystemModalShowsCloseBoxWhenFrontMost") {
            setShowsCloseBoxFn = unsafeBitCast(sym, to: SetShowsCloseBoxFn.self)
            Logger.log("TouchBarBridge: resolved DFRSystemModalShowsCloseBoxWhenFrontMost")
        } else {
            Logger.log("TouchBarBridge: missing DFRSystemModalShowsCloseBoxWhenFrontMost")
        }

        if let sym = dlsym(handle, "DFRElementSetControlStripPresenceForIdentifier") {
            setControlStripPresenceFn = unsafeBitCast(sym, to: SetControlStripPresenceFn.self)
            Logger.log("TouchBarBridge: resolved DFRElementSetControlStripPresenceForIdentifier")
        } else {
            Logger.log("TouchBarBridge: missing DFRElementSetControlStripPresenceForIdentifier")
        }
    }

    private func resolveSelectors() {
        let itemCls: AnyClass = NSTouchBarItem.self
        let barCls: AnyClass = NSTouchBar.self

        let addSel = NSSelectorFromString("addSystemTrayItem:")
        if let m = class_getClassMethod(itemCls, addSel) {
            addTrayItemSel = addSel
            addTrayItemIMP = unsafeBitCast(method_getImplementation(m), to: AddTrayItemIMP.self)
            Logger.log("TouchBarBridge: resolved NSTouchBarItem.addSystemTrayItem:")
        } else {
            Logger.log("TouchBarBridge: missing NSTouchBarItem.addSystemTrayItem:")
        }

        let remSel = NSSelectorFromString("removeSystemTrayItem:")
        if let m = class_getClassMethod(itemCls, remSel) {
            removeTrayItemSel = remSel
            removeTrayItemIMP = unsafeBitCast(method_getImplementation(m), to: RemoveTrayItemIMP.self)
            Logger.log("TouchBarBridge: resolved NSTouchBarItem.removeSystemTrayItem:")
        } else {
            Logger.log("TouchBarBridge: missing NSTouchBarItem.removeSystemTrayItem:")
        }

        let pPlacementSel = NSSelectorFromString("presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        if let m = class_getClassMethod(barCls, pPlacementSel) {
            presentWithPlacementSel = pPlacementSel
            presentWithPlacementIMP = unsafeBitCast(method_getImplementation(m), to: PresentWithPlacementIMP.self)
            Logger.log("TouchBarBridge: resolved NSTouchBar.presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        } else {
            Logger.log("TouchBarBridge: missing NSTouchBar.presentSystemModalTouchBar:placement:systemTrayItemIdentifier:")
        }

        let pLegacySel = NSSelectorFromString("presentSystemModalTouchBar:systemTrayItemIdentifier:")
        if let m = class_getClassMethod(barCls, pLegacySel) {
            presentLegacySel = pLegacySel
            presentLegacyIMP = unsafeBitCast(method_getImplementation(m), to: PresentLegacyIMP.self)
            Logger.log("TouchBarBridge: resolved NSTouchBar.presentSystemModalTouchBar:systemTrayItemIdentifier:")
        } else {
            Logger.log("TouchBarBridge: missing NSTouchBar.presentSystemModalTouchBar:systemTrayItemIdentifier:")
        }

        let minSel = NSSelectorFromString("minimizeSystemModalTouchBar:")
        if let m = class_getClassMethod(barCls, minSel) {
            minimizeSel = minSel
            minimizeIMP = unsafeBitCast(method_getImplementation(m), to: MinimizeIMP.self)
            Logger.log("TouchBarBridge: resolved NSTouchBar.minimizeSystemModalTouchBar:")
        } else {
            Logger.log("TouchBarBridge: missing NSTouchBar.minimizeSystemModalTouchBar:")
        }

        let disSel = NSSelectorFromString("dismissSystemModalTouchBar:")
        if let m = class_getClassMethod(barCls, disSel) {
            dismissSel = disSel
            dismissIMP = unsafeBitCast(method_getImplementation(m), to: DismissIMP.self)
            Logger.log("TouchBarBridge: resolved NSTouchBar.dismissSystemModalTouchBar:")
        } else {
            Logger.log("TouchBarBridge: missing NSTouchBar.dismissSystemModalTouchBar:")
        }
    }

    func setSystemModalShowsCloseBox(_ shows: Bool) {
        setShowsCloseBoxFn?(shows)
    }

    func setControlStripPresence(_ present: Bool, for identifier: NSTouchBarItem.Identifier) {
        setControlStripPresenceFn?(identifier.rawValue as CFString, present)
    }

    func addSystemTrayItem(_ item: NSTouchBarItem) -> Bool {
        guard let sel = addTrayItemSel, let imp = addTrayItemIMP else {
            Logger.log("TouchBarBridge: addSystemTrayItem unavailable")
            return false
        }
        imp(NSTouchBarItem.self, sel, item)
        Logger.log("TouchBarBridge: added system tray item \(item.identifier.rawValue)")
        return true
    }

    func removeSystemTrayItem(_ item: NSTouchBarItem) {
        guard let sel = removeTrayItemSel, let imp = removeTrayItemIMP else { return }
        imp(NSTouchBarItem.self, sel, item)
        Logger.log("TouchBarBridge: removed system tray item \(item.identifier.rawValue)")
    }

    func presentSystemModalTouchBar(_ touchBar: NSTouchBar, placement: Int64 = 0, systemTrayItemIdentifier identifier: NSTouchBarItem.Identifier) -> Bool {
        if let sel = presentWithPlacementSel, let imp = presentWithPlacementIMP {
            imp(NSTouchBar.self, sel, touchBar, placement, identifier)
            Logger.log("TouchBarBridge: presented modal TouchBar (placement=\(placement))")
            return true
        }
        if let sel = presentLegacySel, let imp = presentLegacyIMP {
            imp(NSTouchBar.self, sel, touchBar, identifier)
            Logger.log("TouchBarBridge: presented modal TouchBar (legacy)")
            return true
        }
        Logger.log("TouchBarBridge: presentSystemModalTouchBar unavailable")
        return false
    }

    func minimizeSystemModalTouchBar(_ touchBar: NSTouchBar) {
        guard let sel = minimizeSel, let imp = minimizeIMP else { return }
        imp(NSTouchBar.self, sel, touchBar)
        Logger.log("TouchBarBridge: minimized modal TouchBar")
    }

    func dismissSystemModalTouchBar(_ touchBar: NSTouchBar) {
        guard let sel = dismissSel, let imp = dismissIMP else { return }
        imp(NSTouchBar.self, sel, touchBar)
        Logger.log("TouchBarBridge: dismissed modal TouchBar")
    }
}
