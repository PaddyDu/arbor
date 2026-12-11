import AppKit

/// A browser window. Each macOS tab is its own window in the same tab group, like Explorer tabs.
/// Supports optional Dual-Pane mode (`⌥⌘2`) with a second side-by-side `BrowserViewController`.
final class BrowserWindowController: NSWindowController, NSWindowDelegate {
    static let tabbingIdentifier = "ArborBrowser"
    let browser: BrowserViewController
    private(set) var secondaryBrowser: BrowserViewController?
    let splitController = NSSplitViewController()
    private(set) var secondaryItem: NSSplitViewItem?
    private var splitObserver: NSObjectProtocol?
    private var firstResponderObserver: NSKeyValueObservation?
    private var lastSecondaryCollapsed = false

    var isDualPaneVisible: Bool {
        secondaryItem != nil && secondaryItem?.isCollapsed == false
    }

    /// Returns whichever pane currently holds keyboard focus (or the primary pane by default).
    var activeBrowser: BrowserViewController {
        if let secondary = secondaryBrowser, isDualPaneVisible, let responder = window?.firstResponder {
            if responder === secondary { return secondary }
            if let view = responder as? NSView, view.isDescendant(of: secondary.view) { return secondary }
        }
        return browser
    }

    override func supplementalTarget(forAction action: Selector, sender: Any?) -> Any? {
        if activeBrowser.responds(to: action) { return activeBrowser }
        return super.supplementalTarget(forAction: action, sender: sender)
    }

    init(location: Location, select: [URL] = []) {
        browser = BrowserViewController(location: location, select: select)
        splitController.splitView.isVertical = true
        splitController.splitView.dividerStyle = .thin
        let primaryItem = NSSplitViewItem(viewController: browser)
        primaryItem.minimumThickness = 360
        splitController.addSplitViewItem(primaryItem)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = false
        window.contentViewController = splitController
        window.setContentSize(NSSize(width: 1180, height: 720))
        window.minSize = NSSize(width: 640, height: 400)
        window.tabbingMode = Preferences.shared.enableTabs ? .preferred : .disallowed
        window.tabbingIdentifier = Self.tabbingIdentifier
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.setFrameAutosaveName("ArborBrowserWindow")
        Self.clampFrameToVisibleScreen(window)
        firstResponderObserver = window.observe(\.firstResponder, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.syncDualPaneActiveState() }
        }
    }

    private static func clampFrameToVisibleScreen(_ window: NSWindow) {
        guard let visible = (window.screen ?? NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        var frame = window.frame
        let minSize = window.minSize
        let maxW = max(minSize.width, visible.width)
        let maxH = max(minSize.height, visible.height)
        let targetW = min(max(frame.width, minSize.width), maxW)
        let targetH = min(max(frame.height, minSize.height), maxH)
        var changed = abs(targetW - frame.width) > 1 || abs(targetH - frame.height) > 1
        frame.size = NSSize(width: targetW, height: targetH)
        if frame.maxX > visible.maxX {
            frame.origin.x = visible.maxX - frame.width
            changed = true
        }
        if frame.minX < visible.minX {
            frame.origin.x = visible.minX
            changed = true
        }
        if frame.maxY > visible.maxY {
            frame.origin.y = visible.maxY - frame.height
            changed = true
        }
        if frame.minY < visible.minY {
            frame.origin.y = visible.minY
            changed = true
        }
        if changed {
            window.setFrame(frame, display: false)
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        firstResponderObserver?.invalidate()
        if let splitObserver { NotificationCenter.default.removeObserver(splitObserver) }
    }

    func otherBrowser(from pane: BrowserViewController) -> BrowserViewController? {
        guard isDualPaneVisible, let secondary = secondaryBrowser else { return nil }
        return pane === browser ? secondary : browser
    }

    func syncDualPaneActiveState() {
        let dual = isDualPaneVisible
        let active = activeBrowser
        browser.setDualPaneFocus(isDualPane: dual, isActive: active === browser)
        secondaryBrowser?.setDualPaneFocus(isDualPane: dual, isActive: active === secondaryBrowser)
        active.updateWindowTitle()
        active.updateCommandStates()
    }

    func toggleDualPane() {
        if let item = secondaryItem {
            let willShow = item.isCollapsed
            lastSecondaryCollapsed = !willShow
            item.animator().isCollapsed = !willShow
            if willShow {
                secondaryBrowser?.resumeFromPause()
                secondaryBrowser?.focusContent()
                secondaryBrowser?.updateChrome()
            } else {
                secondaryBrowser?.setWatchingPaused(true)
                browser.focusContent()
                browser.updateChrome()
            }
            browser.refreshTitlebarInsets()
            secondaryBrowser?.refreshTitlebarInsets()
            syncDualPaneActiveState()
            return
        }
        let right = BrowserViewController(location: browser.location, isSecondary: true)
        secondaryBrowser = right
        let item = NSSplitViewItem(viewController: right)
        item.minimumThickness = 360
        item.canCollapse = true
        secondaryItem = item
        lastSecondaryCollapsed = false
        splitController.addSplitViewItem(item)
        if let splitObserver { NotificationCenter.default.removeObserver(splitObserver) }
        splitObserver = NotificationCenter.default.addObserver(
            forName: NSSplitView.didResizeSubviewsNotification,
            object: splitController.splitView,
            queue: .main
        ) { [weak self, weak item] _ in
            guard let self, let item else { return }
            let collapsed = item.isCollapsed
            guard collapsed != self.lastSecondaryCollapsed else { return }
            self.lastSecondaryCollapsed = collapsed
            if collapsed {
                self.secondaryBrowser?.setWatchingPaused(true)
                let responder = self.window?.firstResponder
                let inPrimary: Bool = {
                    if responder === self.browser { return true }
                    if let view = responder as? NSView, view.isDescendant(of: self.browser.view) { return true }
                    return false
                }()
                if !inPrimary {
                    self.browser.focusContent()
                }
                self.browser.updateChrome()
            } else {
                self.secondaryBrowser?.resumeFromPause()
            }
            self.browser.refreshTitlebarInsets()
            self.secondaryBrowser?.refreshTitlebarInsets()
            self.syncDualPaneActiveState()
        }
        // Hide the right pane's redundant navigation sidebar by default so both file lists have room.
        right.setNavigationPaneVisible(false, persist: false)
        if let width = window?.contentView?.bounds.width, width > 720 {
            splitController.splitView.setPosition(width / 2, ofDividerAt: 0)
        }
        browser.refreshTitlebarInsets()
        right.refreshTitlebarInsets()
        syncDualPaneActiveState()
    }

    func focusOtherPane() {
        guard isDualPaneVisible, let secondary = secondaryBrowser else { return }
        let target = activeBrowser === browser ? secondary : browser
        target.focusContent()
        target.updateChrome()
        syncDualPaneActiveState()
    }

    func applyTabbingPreference() {
        let enabled = Preferences.shared.enableTabs
        window?.tabbingMode = enabled ? .preferred : .disallowed
        if !enabled, let window, window.tabGroup?.isTabBarVisible == true, (window.tabbedWindows?.count ?? 1) <= 1 {
            window.toggleTabBar(nil)
        }
    }

    /// The "+" button in the tab bar.
    override func newWindowForTab(_ sender: Any?) {
        AppDelegate.shared.openTab(Preferences.shared.startLocation.location, from: window)
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        FileOperationService.shared.undoManager
    }

    func windowDidBecomeKey(_ notification: Notification) {
        FileClipboard.shared.checkForExternalChanges()
        browser.refreshTitlebarInsets()
        secondaryBrowser?.refreshTitlebarInsets()
        syncDualPaneActiveState()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        window?.contentView?.needsDisplay = true
        activeBrowser.view.needsDisplay = true
    }

    func windowWillClose(_ notification: Notification) {
        AppDelegate.shared.windowControllerDidClose(self)
    }
}
