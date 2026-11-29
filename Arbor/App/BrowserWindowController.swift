import AppKit

/// A browser window. Each macOS tab is its own window in the same tab group, like Explorer tabs.
/// Supports optional Dual-Pane mode (`⌥⌘2`) with a second side-by-side `BrowserViewController`.
final class BrowserWindowController: NSWindowController, NSWindowDelegate {
    static let tabbingIdentifier = "ArborBrowser"
    let browser: BrowserViewController
    private(set) var secondaryBrowser: BrowserViewController?
    private let splitController = NSSplitViewController()
    private var secondaryItem: NSSplitViewItem?

    var isDualPaneVisible: Bool {
        secondaryItem != nil && secondaryItem?.isCollapsed == false
    }

    /// Returns whichever pane currently holds keyboard focus (or the primary pane by default).
    var activeBrowser: BrowserViewController {
        if let secondary = secondaryBrowser, isDualPaneVisible,
           let responder = window?.firstResponder as? NSView,
           responder.isDescendant(of: secondary.view) {
            return secondary
        }
        return browser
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
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = splitController
        window.setContentSize(NSSize(width: 1180, height: 720))
        window.minSize = NSSize(width: 640, height: 400)
        window.tabbingMode = Preferences.shared.enableTabs ? .preferred : .disallowed
        window.tabbingIdentifier = Self.tabbingIdentifier
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self
        window.setFrameAutosaveName("ArborBrowserWindow")
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func toggleDualPane() {
        if let item = secondaryItem {
            let willShow = item.isCollapsed
            item.animator().isCollapsed = !willShow
            if willShow {
                secondaryBrowser?.presenter?.focusContent()
            } else {
                browser.presenter?.focusContent()
            }
            return
        }
        let right = BrowserViewController(location: browser.location)
        secondaryBrowser = right
        let item = NSSplitViewItem(viewController: right)
        item.minimumThickness = 360
        item.canCollapse = true
        secondaryItem = item
        splitController.addSplitViewItem(item)
        // Hide the right pane's redundant navigation sidebar by default so both file lists have room.
        right.setNavigationPaneVisible(false)
        if let width = window?.contentView?.bounds.width, width > 720 {
            splitController.splitView.setPosition(width / 2, ofDividerAt: 0)
        }
    }

    func focusOtherPane() {
        guard isDualPaneVisible, let secondary = secondaryBrowser else { return }
        let target = activeBrowser === browser ? secondary : browser
        target.presenter?.focusContent()
        target.updateChrome()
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
        activeBrowser.updateCommandStates()
    }

    func windowWillClose(_ notification: Notification) {
        AppDelegate.shared.windowControllerDidClose(self)
    }
}
