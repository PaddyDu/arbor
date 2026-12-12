import AppKit
import Quartz

/// One Explorer tab: address bar, command bar, navigation pane, folder view, preview pane, status bar.
///
/// It owns the tab's state (location, history, items, view settings) and is the single place
/// where commands from menus, the command bar, context menus and the keyboard are carried out.
final class BrowserViewController: NSViewController {
    // MARK: State
    var history: NavigationHistory
    var location: Location { history.current }
    private(set) var rawItems: [FileItem] = []
    private(set) var items: [FileItem] = []
    var viewSettings: FolderViewSettings
    private var loadGeneration = 0
    private var loadTask: Task<Void, Never>?
    private var searchTask: Task<Void, Never>?
    private var isWatchingPaused = false
    private var needsPreferencesRefreshOnResume = false
    private(set) var isBusy = false { didSet { statusBar.setBusy(isBusy) } }
    private var pendingSelection: Set<URL> = []
    private var pendingSelectionDeadline = Date.distantPast
    var pendingRename: URL?
    var renameBatch: [FileItem] = []
    var isStartingBatchRename = false
    var isCommittingLocalRename = false
    var lastTypeSelect = Date.distantPast
    var quickLookURLs: [URL] = []
    var quickLookGeneration = 0
    var sharePicker: NSSharingServicePicker?
    var searchOriginFolder: URL?

    enum SidePaneMode { case none, preview, details }

    // MARK: Views
    let menuBar = InWindowMenuBarView()
    let addressBar = AddressBarView()
    let commandBar = CommandBarView()
    let contextBanner = ContextBannerBarView()
    let statusBar = StatusBarView()
    let navigationPane = NavigationPaneController()
    let contentHost = ContentHostViewController()
    let sidePaneHost = ContentHostViewController()
    let previewPane = PreviewPaneController()
    let detailsPane = DetailsPaneController()
    private(set) var sidePaneMode: SidePaneMode = .none
    private let splitController = NSSplitViewController()
    private let mainColumnController = NSViewController()
    private let contentSplitController = NSSplitViewController()
    private(set) var navigationSplitItem: NSSplitViewItem!
    private(set) var previewSplitItem: NSSplitViewItem!
    lazy var detailsController: DetailsViewController = {
        let controller = DetailsViewController()
        controller.delegate = self
        return controller
    }()
    lazy var iconsController: IconGridViewController = {
        let controller = IconGridViewController()
        controller.delegate = self
        return controller
    }()
    lazy var thisMacController: ThisMacViewController = {
        let controller = ThisMacViewController()
        controller.delegate = self
        return controller
    }()
    private(set) var presenter: ItemPresenter?
    private let watcher = DirectoryWatcher()
    private let topChromeContainer = ChromeBarBackgroundView()
    private let menuBarSeparator = HairlineView(orientation: .horizontal)
    private var menuBarHeight: NSLayoutConstraint!
    private let chromeBottomSeparator = HairlineView(orientation: .horizontal)
    private let contextBannerSeparator = HairlineView(orientation: .horizontal)
    private var contextBannerHeight: NSLayoutConstraint!
    private let statusSeparator = HairlineView(orientation: .horizontal)
    private var statusBarHeight: NSLayoutConstraint!
    private var mainTopConstraint: NSLayoutConstraint!
    private var observers: [NSObjectProtocol] = []
    private var safeAreaObserver: NSKeyValueObservation?
    private var didApplyInitialSplit = false
    private let isSecondary: Bool

    init(location: Location, select: [URL] = [], isSecondary: Bool = false) {
        let start = location.normalized
        self.isSecondary = isSecondary
        history = NavigationHistory(start: start)
        viewSettings = FolderViewStore.shared.settings(for: start)
        super.init(nibName: nil, bundle: nil)
        setPendingSelection(Set(select))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit {
        safeAreaObserver?.invalidate()
        observers.forEach(NotificationCenter.default.removeObserver)
        loadTask?.cancel()
        searchTask?.cancel()
    }

    // MARK: Layout

    override func loadView() {
        let root = WindowBackgroundView(frame: NSRect(x: 0, y: 0, width: 1180, height: 720))
        root.layerContentsRedrawPolicy = .onSetNeedsDisplay

        addChild(splitController)
        let split = splitController.splitView
        split.isVertical = true
        split.dividerStyle = .thin
        if !isSecondary { split.autosaveName = "ArborMainSplit" }
        splitController.view.wantsLayer = true
        splitController.view.layerContentsRedrawPolicy = .onSetNeedsDisplay

        navigationSplitItem = NSSplitViewItem(viewController: navigationPane)
        navigationSplitItem.minimumThickness = 160
        navigationSplitItem.maximumThickness = 460
        navigationSplitItem.canCollapse = true
        navigationSplitItem.holdingPriority = NSLayoutConstraint.Priority(260)
        navigationSplitItem.isCollapsed = !Preferences.shared.showNavigationPane

        // Right column: unified chrome bar + (content / side-pane) split + status bar.
        let mainView = ContentCanvasView(frame: NSRect(x: 0, y: 0, width: 940, height: 720))
        mainColumnController.view = mainView
        mainColumnController.addChild(contentSplitController)

        let contentSplit = contentSplitController.splitView
        contentSplit.isVertical = true
        contentSplit.dividerStyle = .thin
        contentSplitController.view.wantsLayer = true
        contentSplitController.view.layerContentsRedrawPolicy = .onSetNeedsDisplay

        let contentItem = NSSplitViewItem(viewController: contentHost)
        contentItem.minimumThickness = 320

        previewSplitItem = NSSplitViewItem(viewController: sidePaneHost)
        previewSplitItem.minimumThickness = 220
        previewSplitItem.canCollapse = true
        previewSplitItem.holdingPriority = NSLayoutConstraint.Priority(259)
        if Preferences.shared.showPreviewPane {
            sidePaneMode = .preview
            sidePaneHost.show(previewPane)
            previewSplitItem.isCollapsed = false
        } else if Preferences.shared.showDetailsPane {
            sidePaneMode = .details
            sidePaneHost.show(detailsPane)
            previewSplitItem.isCollapsed = false
        } else {
            sidePaneMode = .none
            previewSplitItem.isCollapsed = true
        }
        detailsPane.onOpenProperties = { [weak self] in self?.showProperties(nil) }
        contentSplitController.splitViewItems = [contentItem, previewSplitItem]

        let mainColumnItem = NSSplitViewItem(viewController: mainColumnController)
        mainColumnItem.minimumThickness = 360
        splitController.splitViewItems = [navigationSplitItem, mainColumnItem]

        topChromeContainer.translatesAutoresizingMaskIntoConstraints = false
        for bar in [addressBar, commandBar] {
            bar.translatesAutoresizingMaskIntoConstraints = false
            topChromeContainer.addSubview(bar)
        }
        NSLayoutConstraint.activate([
            addressBar.topAnchor.constraint(equalTo: topChromeContainer.topAnchor),
            addressBar.leadingAnchor.constraint(equalTo: topChromeContainer.leadingAnchor),
            addressBar.trailingAnchor.constraint(equalTo: topChromeContainer.trailingAnchor),
            addressBar.heightAnchor.constraint(equalToConstant: 46),

            commandBar.topAnchor.constraint(equalTo: addressBar.bottomAnchor),
            commandBar.leadingAnchor.constraint(equalTo: topChromeContainer.leadingAnchor),
            commandBar.trailingAnchor.constraint(equalTo: topChromeContainer.trailingAnchor),
            commandBar.heightAnchor.constraint(equalToConstant: 34),
            commandBar.bottomAnchor.constraint(equalTo: topChromeContainer.bottomAnchor),
        ])

        let contentSplitView = contentSplitController.view
        for subview in [menuBar, menuBarSeparator, topChromeContainer, chromeBottomSeparator, contextBanner, contextBannerSeparator, contentSplitView, statusSeparator, statusBar] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            mainView.addSubview(subview)
        }
        menuBarHeight = menuBar.heightAnchor.constraint(equalToConstant: 0)
        mainTopConstraint = menuBar.topAnchor.constraint(equalTo: mainView.topAnchor)
        contextBannerHeight = contextBanner.heightAnchor.constraint(equalToConstant: 0)
        contextBanner.isHidden = true
        contextBannerSeparator.isHidden = true
        statusBarHeight = statusBar.heightAnchor.constraint(equalToConstant: 26)
        NSLayoutConstraint.activate([
            mainTopConstraint,
            menuBar.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            menuBar.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),
            menuBarHeight,

            menuBarSeparator.topAnchor.constraint(equalTo: menuBar.bottomAnchor),
            menuBarSeparator.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            menuBarSeparator.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),

            topChromeContainer.topAnchor.constraint(equalTo: menuBarSeparator.bottomAnchor),
            topChromeContainer.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            topChromeContainer.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),

            chromeBottomSeparator.topAnchor.constraint(equalTo: topChromeContainer.bottomAnchor),
            chromeBottomSeparator.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            chromeBottomSeparator.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),

            contextBanner.topAnchor.constraint(equalTo: chromeBottomSeparator.bottomAnchor),
            contextBanner.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            contextBanner.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),
            contextBannerHeight,

            contextBannerSeparator.topAnchor.constraint(equalTo: contextBanner.bottomAnchor),
            contextBannerSeparator.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            contextBannerSeparator.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),

            contentSplitView.topAnchor.constraint(equalTo: contextBannerSeparator.bottomAnchor),
            contentSplitView.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            contentSplitView.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),
            contentSplitView.bottomAnchor.constraint(equalTo: statusSeparator.topAnchor),

            statusSeparator.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            statusSeparator.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),
            statusSeparator.bottomAnchor.constraint(equalTo: statusBar.topAnchor),

            statusBar.leadingAnchor.constraint(equalTo: mainView.leadingAnchor),
            statusBar.trailingAnchor.constraint(equalTo: mainView.trailingAnchor),
            statusBar.bottomAnchor.constraint(equalTo: mainView.bottomAnchor),
            statusBarHeight,
        ])

        let outerSplitView = splitController.view
        outerSplitView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(outerSplitView)
        NSLayoutConstraint.activate([
            outerSplitView.topAnchor.constraint(equalTo: root.topAnchor),
            outerSplitView.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            outerSplitView.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            outerSplitView.bottomAnchor.constraint(equalTo: root.bottomAnchor),
        ])
        view = root
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        addressBar.delegate = self
        commandBar.delegate = self
        navigationPane.delegate = self
        menuBar.onWillOpenMenu = { [weak self] in
            guard let self else { return }
            if let responder = self.view.window?.firstResponder as? NSView, responder.isDescendant(of: self.view) {
                return
            }
            self.focusContent()
        }
        statusBar.onViewModeSelected = { [weak self] mode in self?.setViewMode(mode) }
        contextBanner.onSelectSearchRoot = { [weak self] newRoot in
            guard let self, case .search(_, let query) = self.location else { return }
            let target = Location.search(root: newRoot.normalizedFolder, query: query)
            guard target != self.location else { return }
            self.history.replaceCurrent(with: target)
            self.displayLocation()
        }
        contextBanner.onReplaceSearchFilter = { [weak self] category, replacement in
            guard let self, case .search(let root, let query) = self.location else { return }
            let updated = ParsedSearchQuery.replacingFilter(in: query, category: category, replacementToken: replacement)
            if updated.isEmpty {
                let fallback = self.searchOriginFolder.map(Location.folder) ?? .folder(root)
                self.navigate(to: fallback)
            } else {
                self.history.replaceCurrent(with: .search(root: root, query: updated))
                self.addressBar.searchField.stringValue = updated
                self.displayLocation()
            }
        }
        contextBanner.onClearSearchFilters = { [weak self] in
            guard let self, case .search(let root, let query) = self.location else { return }
            let cleared = ParsedSearchQuery.clearingAllFilters(in: query)
            if cleared.isEmpty {
                let fallback = self.searchOriginFolder.map(Location.folder) ?? .folder(root)
                self.navigate(to: fallback)
            } else {
                self.history.replaceCurrent(with: .search(root: root, query: cleared))
                self.addressBar.searchField.stringValue = cleared
                self.displayLocation()
            }
        }
        contextBanner.onPutBack = { [weak self] in self?.putBackSelection(nil) }
        contextBanner.onEmptyTrash = { [weak self] in self?.emptyTrash(nil) }
        applyMenuBarVisibility()
        applyStatusBarVisibility()
        watcher.onChange = { [weak self] in self?.reload() }

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .arborPreferencesChanged, object: nil, queue: .main) { [weak self] _ in
            self?.preferencesChanged()
        })
        observers.append(center.addObserver(forName: .arborFoldersChanged, object: nil, queue: .main) { [weak self] note in
            guard let self, !self.isWatchingPaused else { return }
            let folders = note.userInfo?["folders"] as? [URL] ?? []
            switch self.location {
            case .folder(let current):
                if folders.contains(where: { $0.isSameItem(as: current) || (current.isTrashFolder && $0.isAnyTrashFolder) }) {
                    self.reload()
                }
            case .search(let root, _):
                guard !self.isCommittingLocalRename else { return }
                let folderKeys = Set(folders.map(\.pathKey))
                let relevant = folders.contains(where: { $0.isSameItem(as: root) || $0.isDescendant(of: root) })
                    || self.rawItems.contains(where: { folderKeys.contains($0.url.parentFolder.pathKey) })
                guard relevant else { return }
                self.rawItems = self.rawItems.compactMap { item in
                    if item.isArchiveEntry {
                        var st = stat()
                        return ArchiveService.parseEntryURL(item.url).flatMap { lstat($0.archive.path, &st) == 0 ? item : nil }
                    }
                    var st = stat()
                    guard lstat(item.url.path, &st) == 0 else { return nil }
                    if folderKeys.contains(item.url.parentFolder.pathKey) {
                        return FileItem(url: item.url) ?? item
                    }
                    return item
                }
                self.applyItems()
            default:
                break
            }
        })
        observers.append(center.addObserver(forName: .arborClipboardChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.presenter?.updateDecorations(self.presentationContext())
            self.updateCommandStates()
        })
        observers.append(center.addObserver(forName: .arborVolumesChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            if self.location.isThisMac { self.thisMacController.reload() }
            if let folder = self.location.scopeURL, !FileManager.default.fileExists(atPath: folder.path) {
                self.history.replaceCurrent(with: .thisMac)
                self.displayLocation()
            }
        })
        observers.append(center.addObserver(forName: .arborRecentsChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.location.isThisMac else { return }
            self.thisMacController.reload()
        })
        observers.append(center.addObserver(forName: .arborTrashChanged, object: nil, queue: .main) { [weak self] _ in
            self?.updateContextBanner()
        })
        observers.append(center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, !self.isWatchingPaused else { return }
            if self.location.isTrash || self.contentHost.hasActions {
                self.reload()
            }
        })
        observers.append(center.addObserver(forName: NSSplitView.didResizeSubviewsNotification, object: splitController.splitView, queue: .main) { [weak self] _ in
            self?.refreshTitlebarInsets()
        })
        observers.append(center.addObserver(forName: NSSplitView.didResizeSubviewsNotification, object: contentSplitController.splitView, queue: .main) { [weak self] _ in
            guard let self else { return }
            let previous = self.sidePaneMode
            if self.previewSplitItem.isCollapsed, previous != .none {
                self.sidePaneMode = .none
                Preferences.shared.showPreviewPane = false
                Preferences.shared.showDetailsPane = false
                if previous == .preview { self.previewPane.show([]) }
                if previous == .details { self.detailsPane.cancelPendingWork() }
            } else if !self.previewSplitItem.isCollapsed, previous == .none {
                let restored: SidePaneMode = self.sidePaneHost.current === self.detailsPane ? .details : .preview
                if self.sidePaneHost.current == nil {
                    self.sidePaneHost.show(restored == .details ? self.detailsPane : self.previewPane)
                }
                self.sidePaneMode = restored
                Preferences.shared.showPreviewPane = restored == .preview
                Preferences.shared.showDetailsPane = restored == .details
                let count = self.location.isThisMac ? self.thisMacController.itemCount : self.items.count
                self.updateSidePane(selection: self.selectedContentItems, totalCount: count)
            }
            self.updateCommandStates()
        })
        safeAreaObserver = view.observe(\.safeAreaInsets, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshTitlebarInsets() }
        }

        displayLocation()
    }

    override func viewWillAppear() {
        super.viewWillAppear()
        updateWindowTitle()
        refreshTitlebarInsets()
    }

    override func viewDidLayout() {
        super.viewDidLayout()
        refreshTitlebarInsets()
    }

    override func viewDidAppear() {
        super.viewDidAppear()
        refreshTitlebarInsets()
        guard !didApplyInitialSplit else { return }
        didApplyInitialSplit = true
        if !isSecondary && UserDefaults.standard.object(forKey: "NSSplitView Subview Frames ArborMainSplit") == nil {
            splitController.splitView.setPosition(230, ofDividerAt: 0)
        }
        presenter?.focusContent()
    }

    func refreshTitlebarInsets() {
        guard isViewLoaded else { return }
        let topSafe = view.safeAreaInsets.top
        let hasTabBar = (view.window?.tabGroup?.isTabBarVisible == true) || ((view.window?.tabGroup?.windows.count ?? 1) > 1) || topSafe > 42
        let isFullScreen = view.window?.styleMask.contains(.fullScreen) == true
        navigationPane.setTopContentInset(hasTabBar ? topSafe + 6 : max(topSafe + 10, 44))
        mainTopConstraint.constant = hasTabBar ? topSafe : 0
        let needsTrafficLightClearance = !isSecondary && navigationSplitItem.isCollapsed && !hasTabBar && !isFullScreen
        let menuBarVisible = Preferences.shared[.showMenuBar]
        menuBar.setLeadingInset(needsTrafficLightClearance && menuBarVisible ? 78 : 8)
        addressBar.setLeadingInset(needsTrafficLightClearance && !menuBarVisible ? 78 : 12)
    }

    // MARK: Navigation

    /// Go somewhere new (adds to Back history). Opening a file or package opens it via NSWorkspace unless `enterPackage` is true.
    func navigate(to target: Location, select: Set<URL> = [], enterPackage: Bool = false) {
        let destination = target.normalized
        if case .folder(let url) = destination {
            var isDirectory: ObjCBool = false
            guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
                FileOperationService.shared.showAlert(
                    message: String(localized: "Arbor can't find “\(url.path)”."),
                    info: String(localized: "Check the spelling and try again."),
                    window: view.window
                )
                return
            }
            let isPackage = (try? url.resourceValues(forKeys: [.isPackageKey]))?.isPackage ?? false
            let alreadyInsidePackage = location.scopeURL?.isDescendant(of: url) == true
            if !isDirectory.boolValue || (isPackage && !enterPackage && !alreadyInsidePackage) {
                NSWorkspace.shared.open(url)
                return
            }
        }
        guard destination != location else {
            if !select.isEmpty { presenter?.select(select, scroll: true) } else { reload() }
            return
        }
        history.visit(destination)
        setPendingSelection(select)
        displayLocation()
    }

    func goBack(steps: Int = 1) {
        let from = location
        guard history.goBack(steps: steps) != nil else { return }
        setPendingSelection(childSelection(from: from, to: location))
        displayLocation()
    }

    func goForward(steps: Int = 1) {
        let from = location
        guard history.goForward(steps: steps) != nil else { return }
        setPendingSelection(childSelection(from: from, to: location))
        displayLocation()
    }

    func goUp() {
        guard let parent = parentLocation(of: location) else { return }
        let from = location
        navigate(to: parent, select: childSelection(from: from, to: parent))
    }

    func parentLocation(of location: Location) -> Location? {
        switch location {
        case .thisMac: return nil
        case .search(let root, _): return .folder(root)
        case .folder(let url): return url.isVolumeRoot ? .thisMac : .folder(url.parentFolder)
        case .archive(let url, let innerPath):
            let normalized = ArchiveService.normalizeInnerPath(innerPath)
            if normalized.isEmpty { return .folder(url.parentFolder) }
            let parts = normalized.split(separator: "/").dropLast()
            return .archive(url: url, innerPath: parts.joined(separator: "/"))
        }
    }

    /// Going up or back selects the folder you came from, like Explorer.
    private func childSelection(from: Location, to: Location) -> Set<URL> {
        guard let fromURL = from.scopeURL else { return [] }
        guard let toURL = to.folderURL else {
            return to.isThisMac ? Set(VolumeService.volume(containing: fromURL, in: VolumeService.mountedVolumes()).map { [$0.url] } ?? []) : []
        }
        guard fromURL.isDescendant(of: toURL), let first = fromURL.folderChain(below: toURL).first else { return [] }
        return [first]
    }

    func setPendingSelection(_ urls: Set<URL>) {
        pendingSelection = urls
        pendingSelectionDeadline = Date().addingTimeInterval(3)
    }

    /// Shows the current location: picks the view, starts loading or searching, updates the chrome.
    func displayLocation() {
        loadTask?.cancel()
        searchTask?.cancel()
        loadGeneration += 1
        renameBatch = []
        isBusy = false
        rawItems = []
        items = []
        viewSettings = FolderViewStore.shared.settings(for: location)
        navigationPane.reveal(location)
        let hadContentFocus = presenter?.containsFirstResponder == true
            || (view.window?.firstResponder as? NSView)?.isDescendant(of: contentHost.view) == true

        switch location {
        case .thisMac:
            watcher.watch(nil)
            presenter = nil
            contentHost.show(thisMacController)
            contentHost.setMessage(nil)
            thisMacController.reload()
            if let selected = pendingSelection.first { thisMacController.select(selected) }
            pendingSelection = []
            if hadContentFocus || view.window?.firstResponder === view.window {
                thisMacController.focusContent()
            }
        case .folder(let url):
            // Start watching only after DirectoryLoader.load succeeds so TCC-protected folders
            // (Desktop, Documents, Downloads) prompt cleanly on the background load thread.
            watcher.watch(nil)
            if Preferences.shared[.showFrequentFolders] { RecentItems.shared.recordFolderVisit(url) }
            installPresenter()
            presenter?.show(items: [], context: presentationContext(), scrollToTop: true)
            reload(scrollToTop: true)
        case .search(let root, let query):
            watcher.watch(nil)
            installPresenter()
            startSearch(root: root, query: query)
        case .archive:
            watcher.watch(nil)
            installPresenter()
            presenter?.show(items: [], context: presentationContext(), scrollToTop: true)
            reload(scrollToTop: true)
        }
        updateChrome()
        selectionDidChange()
    }

    func updateChrome() {
        addressBar.display(
            location: location,
            canGoBack: history.canGoBack,
            canGoForward: history.canGoForward,
            canGoUp: parentLocation(of: location) != nil
        )
        statusBar.viewMode = viewSettings.viewMode
        updateContextBanner()
        updateCommandStates()
        updateWindowTitle()
    }

    func updateContextBanner() {
        guard isViewLoaded else { return }
        switch location {
        case .search(let root, let query):
            contextBanner.isHidden = false
            contextBannerSeparator.isHidden = false
            contextBannerHeight.constant = 32
            contextBanner.showSearch(root: root, anchorFolder: searchOriginFolder, query: query)
        case .folder(let url) where url.isTrashFolder:
            contextBanner.isHidden = false
            contextBannerSeparator.isHidden = false
            contextBannerHeight.constant = 32
            contextBanner.showTrash(
                canPutBack: canPerform(#selector(putBackSelection(_:))),
                canEmpty: canPerform(#selector(emptyTrash(_:)))
            )
        default:
            contextBanner.isHidden = true
            contextBannerSeparator.isHidden = true
            contextBannerHeight.constant = 0
        }
    }

    func setDualPaneFocus(isDualPane: Bool, isActive: Bool) {
        guard isViewLoaded else { return }
        topChromeContainer.alphaValue = (isDualPane && !isActive) ? 0.66 : 1.0
        addressBar.addressBox.showsDualPaneFocus = isDualPane && isActive
    }

    func updateWindowTitle() {
        if let controller = view.window?.windowController as? BrowserWindowController,
           controller.activeBrowser !== self {
            return
        }
        // "Display the full path in the title bar" (the tab keeps the short name, as in Explorer).
        var title = location.title
        if Preferences.shared[.fullPathInTitleBar], case .folder(let url) = location { title = url.pathKey }
        view.window?.title = title
        view.window?.tab.title = location.title
    }

    /// "Always show menus": optional in-window menu bar directly under the title bar (off by default).
    private func applyMenuBarVisibility() {
        let visible = Preferences.shared[.showMenuBar]
        menuBar.isHidden = !visible
        menuBarSeparator.isHidden = !visible
        menuBarHeight.constant = visible ? 28 : 0
        refreshTitlebarInsets()
    }

    /// "Show status bar".
    private func applyStatusBarVisibility() {
        let visible = Preferences.shared[.showStatusBar]
        statusBar.isHidden = !visible
        statusSeparator.isHidden = !visible
        statusBarHeight.constant = visible ? 26 : 0
    }

    /// Swaps between the Details table and the icon grid as the view mode requires.
    func installPresenter() {
        let mode = viewSettings.viewMode
        let target: ItemPresenter = mode == .details ? detailsController : iconsController
        if mode != .details { iconsController.setMode(mode) }
        let previous = presenter
        let window = view.window
        let hadFocus = previous?.containsFirstResponder == true || window?.firstResponder == nil || window?.firstResponder === window
        presenter = target
        contentHost.show(target)
        if previous !== target {
            let selection = Set(previous?.selectedItems.map(\.url) ?? [])
            target.show(items: items, context: presentationContext(), scrollToTop: true)
            if !selection.isEmpty { target.select(selection, scroll: true) }
            // The old view just left the window; hand keyboard focus to the new one.
            if hadFocus || window?.firstResponder == nil || window?.firstResponder === window { target.focusContent() }
        }
    }

    func presentationContext() -> PresentationContext {
        PresentationContext(
            showExtensions: Preferences.shared.showExtensions,
            cutPaths: FileClipboard.shared.cutPaths,
            isSearch: location.isSearch,
            isTrash: location.isTrash,
            viewMode: viewSettings.viewMode,
            sort: viewSettings.sort,
            groupBy: viewSettings.groupBy,
            display: .current
        )
    }

    // MARK: Loading

    func reload(scrollToTop: Bool = false, archivePassword: String? = nil) {
        switch location {
        case .thisMac:
            thisMacController.reload()
        case .search(let root, let query):
            startSearch(root: root, query: query)
        case .folder(let url):
            loadGeneration += 1
            let generation = loadGeneration
            loadTask?.cancel()
            let showHidden = Preferences.shared.showHidden
            let busyTimer = DispatchWorkItem { [weak self] in
                if self?.loadGeneration == generation { self?.isBusy = true }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: busyTimer)
            loadTask = Task { [weak self] in
                let result: Result<[FileItem], Error>
                do {
                    result = .success(try await DirectoryLoader.load(url, showHidden: showHidden))
                } catch {
                    result = .failure(error)
                }
                busyTimer.cancel()
                guard let self, generation == self.loadGeneration else { return }
                self.isBusy = false
                switch result {
                case .success(let loaded):
                    if !self.isWatchingPaused { self.watcher.watch(url) }
                    self.rawItems = loaded
                    self.contentHost.setMessage(nil)
                    self.applyItems(scrollToTop: scrollToTop)
                case .failure(let error):
                    self.handleLoadFailure(url, error: error)
                }
            }
        case .archive(let url, let innerPath):
            loadGeneration += 1
            let generation = loadGeneration
            loadTask?.cancel()
            isBusy = true
            loadTask = Task { [weak self] in
                let result: Result<[FileItem], Error>
                do {
                    result = .success(try await ArchiveService.listItems(in: url, at: innerPath, password: archivePassword))
                } catch {
                    result = .failure(error)
                }
                guard let self, generation == self.loadGeneration else { return }
                self.isBusy = false
                switch result {
                case .success(let loaded):
                    self.rawItems = loaded
                    self.contentHost.setMessage(nil)
                    self.applyItems(scrollToTop: scrollToTop)
                case .failure:
                    if archivePassword == nil,
                       ArchiveService.cachedPassword(for: url) == nil,
                       ArchiveFormat.detect(for: url) == .sevenZip,
                       ArchiveService.sevenZipExecutablePath() != nil,
                       let entered = FileOperationService.shared.promptArchivePassword(for: url.lastPathComponent) {
                        self.reload(scrollToTop: scrollToTop, archivePassword: entered)
                        return
                    }
                    self.rawItems = []
                    self.contentHost.setMessage(String(localized: "Arbor couldn't read this archive."))
                    self.applyItems()
                }
            }
        }
    }

    private func handleLoadFailure(_ url: URL, error: Error) {
        if !FileManager.default.fileExists(atPath: url.path) {
            // The folder disappeared (deleted, renamed, drive ejected): go to the nearest folder that exists.
            var candidate = url.parentFolder
            while !FileManager.default.fileExists(atPath: candidate.path), candidate.pathKey != "/" {
                candidate = candidate.parentFolder
            }
            history.replaceCurrent(with: .folder(candidate))
            displayLocation()
            return
        }
        rawItems = []
        applyItems()
        if TrashService.isPermissionError(error) {
            if Edition.isAppStore {
                contentHost.setMessage(
                    String(localized: "Arbor doesn't have access to this folder yet.\n\nChoose Arbor › Grant Disk Access… and select your startup disk."),
                    actions: [
                        (String(localized: "Grant Disk Access…"), { [weak self] in
                            if SandboxAccess.requestAccess() { self?.reload() }
                        }),
                    ]
                )
            } else if url.isTrashFolder {
                contentHost.setMessage(
                    String(localized: "Arbor needs permission to view the Trash.\n\nAllow Arbor to control Finder in System Settings › Privacy & Security › Automation, or grant Full Disk Access."),
                    actions: [
                        (String(localized: "Open Automation Settings…"), {
                            TrashService.openPrivacySettings(pane: "Privacy_Automation")
                        }),
                        (String(localized: "Full Disk Access…"), {
                            TrashService.openPrivacySettings(pane: "Privacy_AllFiles")
                        }),
                    ]
                )
            } else {
                contentHost.setMessage(
                    String(localized: "You don't currently have permission to access this folder.\n\nTo open it, give Arbor access in System Settings › Privacy & Security › Files and Folders (or Full Disk Access)."),
                    actions: [
                        (String(localized: "Open Privacy Settings…"), {
                            TrashService.openPrivacySettings(pane: "Privacy_FilesAndFolders")
                        }),
                        (String(localized: "Full Disk Access…"), {
                            TrashService.openPrivacySettings(pane: "Privacy_AllFiles")
                        }),
                    ]
                )
            }
        } else {
            contentHost.setMessage(error.localizedDescription)
        }
    }

    private func startSearch(root: URL, query: String) {
        searchTask?.cancel()
        loadGeneration += 1
        let generation = loadGeneration
        rawItems = []
        isBusy = true
        applyItems(scrollToTop: true)
        let stream = SearchService.search(root: root, query: query, options: .current)
        searchTask = Task { [weak self] in
            for await batch in stream {
                guard let self, generation == self.loadGeneration, !Task.isCancelled else { return }
                self.rawItems += batch
                self.applyItems()
            }
            guard let self, generation == self.loadGeneration, !Task.isCancelled else { return }
            self.isBusy = false
            self.applyItems()
        }
    }

    /// Sorts the loaded items and hands them to the current view.
    func applyItems(scrollToTop: Bool = false) {
        items = rawItems.sorted(by: viewSettings.sort, foldersOnTop: Preferences.shared[.keepFoldersOnTop])
        presenter?.show(items: items, context: presentationContext(), scrollToTop: scrollToTop)
        applyPendingSelection()

        switch location {
        case .search:
            contentHost.setMessage(items.isEmpty ? (isBusy ? String(localized: "Searching…") : String(localized: "No items match your search.")) : nil)
        case .folder:
            if items.isEmpty {
                if contentHost.message == nil { contentHost.setMessage(String(localized: "This folder is empty.")) }
            } else {
                contentHost.setMessage(nil)
            }
        case .archive:
            if items.isEmpty {
                if contentHost.message == nil { contentHost.setMessage(String(localized: "This archive is empty.")) }
            } else {
                contentHost.setMessage(nil)
            }
        case .thisMac:
            break
        }
        selectionDidChange()
    }

    private func applyPendingSelection() {
        if !pendingSelection.isEmpty {
            if Date() > pendingSelectionDeadline {
                pendingSelection = []
            } else {
                let present = Set(items.map(\.url.pathKey))
                let matched = pendingSelection.filter { present.contains($0.pathKey) }
                if !matched.isEmpty {
                    presenter?.select(Set(matched), scroll: true)
                    pendingSelection = []
                }
            }
        }
        if let rename = pendingRename, items.contains(where: { $0.url.isSameItem(as: rename) }) {
            pendingRename = nil
            DispatchQueue.main.async { [weak self] in self?.presenter?.beginRename(rename) }
        }
    }

    /// After a paste, drop or create, select the new items once they appear.
    func selectAfterOperation(_ urls: [URL], in folder: URL, rename: URL? = nil) {
        guard let current = location.folderURL, current.isSameItem(as: folder) else { return }
        setPendingSelection(Set(urls))
        pendingRename = rename
        reload()
    }

    /// Reflects a rename in the list right away, so a quick F2 never edits a stale name.
    func applyLocalRenames(_ pairs: [(from: URL, to: URL)]) {
        var changed = false
        for pair in pairs {
            guard let index = rawItems.firstIndex(where: { $0.url.isSameItem(as: pair.from) }),
                  let renamed = FileItem(url: pair.to) else { continue }
            rawItems[index] = renamed
            changed = true
        }
        guard changed else { return }
        setPendingSelection(Set(pairs.map(\.to)))
        applyItems()
    }

    // MARK: Selection

    var selectedContentItems: [FileItem] {
        if location.isThisMac { return thisMacController.selectedItem.map { [$0] } ?? [] }
        return presenter?.selectedItems ?? []
    }

    func selectionDidChange() {
        if !isStartingBatchRename && presenter?.isRenaming != true {
            renameBatch = []
        }
        let selection = selectedContentItems
        let files = selection.filter { !$0.isFolder }
        let size: Int64? = files.isEmpty ? nil : files.reduce(0) { $0 + ($1.size ?? 0) }
        let count = location.isThisMac ? thisMacController.itemCount : items.count
        statusBar.update(itemCount: count, selectedCount: selection.count, selectedSize: size)
        updateContextBanner()
        updateCommandStates()
        updateSidePane(selection: selection, totalCount: count)
        if QLPreviewPanel.sharedPreviewPanelExists(), let panel = QLPreviewPanel.shared(), panel.isVisible, panel.dataSource === self {
            prepareQuickLookURLs(for: selection, panel: panel)
            panel.reloadData()
        }
    }

    private func updateSidePane(selection: [FileItem], totalCount: Int) {
        guard !previewSplitItem.isCollapsed else { return }
        switch sidePaneMode {
        case .preview:
            previewPane.show(selection)
        case .details:
            detailsPane.show(selection, location: location, totalCount: totalCount)
        case .none:
            break
        }
    }

    func updateCommandStates() {
        var state = CommandState()
        state.canCreateNew = location.folderURL != nil && !location.isTrash
        state.previewVisible = !previewSplitItem.isCollapsed && sidePaneMode == .preview
        state.detailsVisible = !previewSplitItem.isCollapsed && sidePaneMode == .details
        commandBar.update(state)
    }

    // MARK: View settings

    func setViewMode(_ mode: ViewMode) {
        viewSettings.viewMode = mode
        FolderViewStore.shared.save(viewSettings, for: location)
        statusBar.viewMode = mode
        guard !location.isThisMac else { return }
        installPresenter()
        presenter?.show(items: items, context: presentationContext(), scrollToTop: false)
    }

    func setGroupBy(_ key: GroupKey) {
        viewSettings.groupBy = key
        FolderViewStore.shared.save(viewSettings, for: location)
        applyItems()
    }

    func setSort(_ sort: SortOrder) {
        viewSettings.sort = sort
        FolderViewStore.shared.save(viewSettings, for: location)
        applyItems()
    }

    private func preferencesChanged() {
        IconCache.invalidate()
        applyMenuBarVisibility()
        applyStatusBarVisibility()
        guard !isWatchingPaused else {
            needsPreferencesRefreshOnResume = true
            return
        }
        needsPreferencesRefreshOnResume = false
        viewSettings = FolderViewStore.shared.settings(for: location)
        if !location.isThisMac { installPresenter() }
        updateChrome()
        let count = location.isThisMac ? thisMacController.itemCount : items.count
        updateSidePane(selection: selectedContentItems, totalCount: count)
        reload()
    }

    func resumeFromPause() {
        setWatchingPaused(false)
        if needsPreferencesRefreshOnResume {
            needsPreferencesRefreshOnResume = false
            viewSettings = FolderViewStore.shared.settings(for: location)
            if !location.isThisMac { installPresenter() }
            let count = location.isThisMac ? thisMacController.itemCount : items.count
            updateSidePane(selection: selectedContentItems, totalCount: count)
        }
        reload()
        updateChrome()
    }

    // MARK: Panes

    func focusContent() {
        if location.isThisMac {
            thisMacController.focusContent()
        } else {
            presenter?.focusContent()
        }
    }

    func setWatchingPaused(_ paused: Bool) {
        isWatchingPaused = paused
        if paused {
            loadTask?.cancel()
            searchTask?.cancel()
            watcher.watch(nil)
        } else if case .folder(let url) = location {
            watcher.watch(url)
        } else if location.isTrash {
            watcher.watch(TrashService.shared.trashURL)
        }
    }

    func setNavigationPaneVisible(_ visible: Bool, persist: Bool = true) {
        navigationSplitItem.animator().isCollapsed = !visible
        if persist { Preferences.shared.showNavigationPane = visible }
        refreshTitlebarInsets()
    }

    func setSidePane(_ mode: SidePaneMode) {
        let previous = sidePaneMode
        sidePaneMode = mode
        if previous == .preview && mode != .preview { previewPane.show([]) }
        if previous == .details && mode != .details { detailsPane.cancelPendingWork() }
        switch mode {
        case .none:
            previewSplitItem.animator().isCollapsed = true
            Preferences.shared.showPreviewPane = false
            Preferences.shared.showDetailsPane = false
        case .preview:
            sidePaneHost.show(previewPane)
            previewSplitItem.animator().isCollapsed = false
            Preferences.shared.showPreviewPane = true
            Preferences.shared.showDetailsPane = false
            previewPane.show(selectedContentItems)
        case .details:
            sidePaneHost.show(detailsPane)
            previewSplitItem.animator().isCollapsed = false
            Preferences.shared.showPreviewPane = false
            Preferences.shared.showDetailsPane = true
            let count = location.isThisMac ? thisMacController.itemCount : items.count
            detailsPane.show(selectedContentItems, location: location, totalCount: count)
        }
        updateCommandStates()
    }
}
