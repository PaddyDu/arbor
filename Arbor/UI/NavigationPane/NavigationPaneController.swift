import AppKit

protocol NavigationPaneDelegate: AnyObject {
    func navigationPane(_ pane: NavigationPaneController, didSelect location: Location)
    func navigationPane(_ pane: NavigationPaneController, openInNewTab location: Location)
    func navigationPane(_ pane: NavigationPaneController, menuFor node: TreeNode) -> NSMenu?
    func navigationPane(_ pane: NavigationPaneController, dropOperationFor info: NSDraggingInfo, into folder: URL) -> NSDragOperation
    func navigationPane(_ pane: NavigationPaneController, acceptDrop info: NSDraggingInfo, into folder: URL) -> Bool
}

/// One row of the navigation tree. Children load lazily the first time a row is expanded.
final class TreeNode {
    enum Kind { case sectionHeader, home, iCloud, pinned, frequent, thisMac, volume, folder, trash, separator }

    let kind: Kind
    let url: URL?
    let title: String
    weak var parent: TreeNode?
    var children: [TreeNode]?
    var isLoading = false
    var pendingCompletions: [() -> Void] = []

    init(kind: Kind, url: URL?, title: String, parent: TreeNode? = nil) {
        self.kind = kind
        self.url = url
        self.title = title
        self.parent = parent
    }

    var isExpandable: Bool {
        guard kind != .separator && kind != .sectionHeader && kind != .trash else { return false }
        return children.map { !$0.isEmpty } ?? true
    }

    var location: Location? {
        switch kind {
        case .separator, .sectionHeader: return nil
        case .thisMac: return .thisMac
        case .trash: return .trash
        default: return url.map { .folder($0) }
        }
    }

    var sidebarIcon: (image: NSImage?, tint: NSColor?) {
        let fm = FileManager.default
        let symbolWeight: NSFont.Weight = .medium
        switch kind {
        case .separator, .sectionHeader:
            return (nil, nil)
        case .home:
            return (NSImage.symbol("house", size: 15, weight: symbolWeight), .controlAccentColor)
        case .iCloud:
            return (NSImage.symbol("icloud", size: 15, weight: symbolWeight), .controlAccentColor)
        case .pinned, .frequent:
            let name = Self.favoriteSymbolName(for: url, fileManager: fm)
            return (NSImage.symbol(name, size: 15, weight: symbolWeight), .controlAccentColor)
        case .thisMac:
            return (NSImage.symbol("laptopcomputer", size: 15, weight: symbolWeight), .secondaryLabelColor)
        case .volume:
            let isRoot = url?.pathKey == "/"
            return (NSImage.symbol(isRoot ? "internaldrive" : "externaldrive", size: 15, weight: symbolWeight), .secondaryLabelColor)
        case .trash:
            let name = TrashService.shared.isEmpty ? "trash" : "trash.fill"
            return (NSImage.symbol(name, size: 15, weight: symbolWeight), .secondaryLabelColor)
        case .folder:
            return (NSImage.symbol("folder", size: 14.5, weight: symbolWeight), .secondaryLabelColor)
        }
    }

    private static func favoriteSymbolName(for url: URL?, fileManager: FileManager) -> String {
        guard let url else { return "folder" }
        let key = url.pathKey
        if key == fileManager.userFolderURL(.desktopDirectory)?.pathKey { return "menubar.dock.rectangle" }
        if key == fileManager.userFolderURL(.documentDirectory)?.pathKey { return "doc.text" }
        if key == fileManager.userFolderURL(.downloadsDirectory)?.pathKey { return "arrow.down.circle" }
        if key == fileManager.userFolderURL(.musicDirectory)?.pathKey { return "music.note" }
        if key == fileManager.userFolderURL(.picturesDirectory)?.pathKey { return "photo" }
        if key == fileManager.userFolderURL(.moviesDirectory)?.pathKey { return "film" }
        if let apps = fileManager.urls(for: .applicationDirectory, in: .localDomainMask).first, key == apps.pathKey {
            return "square.grid.2x2"
        }
        return "folder"
    }
}

/// Explorer's navigation pane with Finder's full-height frosted glass look:
/// section headers, crisp SF Symbols, spacious pills, and expandable folder tree.
final class NavigationPaneController: NSViewController, NSOutlineViewDataSource, NSOutlineViewDelegate {
    private static let pinnedDragType = NSPasteboard.PasteboardType("io.github.iebb.arbor.sidebar-pinned")
    weak var delegate: NavigationPaneDelegate?
    let outlineView = NavigationOutlineView()
    private weak var scrollView: NSScrollView?
    private var topScrollInset: CGFloat = 44
    private var roots: [TreeNode] = []
    private var suppressSelectionEvents = false
    private var revealGeneration = 0
    private var observers: [NSObjectProtocol] = []
    private var lastRevealed: Location?
    private var rootsSignature = ""
    private var isAdjustingColumnWidth = false

    /// What the top level depends on; when it changes the roots are rebuilt.
    private var currentRootsSignature: String {
        let prefs = Preferences.shared
        let frequent = prefs[.showFrequentFolders] ? RecentItems.shared.frequentFolders().map(\.pathKey) : []
        return "\(prefs[.showThisMac])|\(prefs[.compactView])|\(frequent.joined(separator: ":"))"
    }

    var hasFocus: Bool { view.window?.firstResponder === outlineView }

    var selectedNode: TreeNode? {
        let row = outlineView.selectedRow
        return row >= 0 ? outlineView.item(atRow: row) as? TreeNode : nil
    }

    var selectedURL: URL? { selectedNode?.url }

    override func loadView() {
        let sidebar = NSVisualEffectView(frame: NSRect(x: 0, y: 0, width: 230, height: 500))
        sidebar.material = .sidebar
        sidebar.blendingMode = .behindWindow
        sidebar.state = .followsWindowActiveState

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("tree"))
        column.resizingMask = .autoresizingMask
        outlineView.addTableColumn(column)
        outlineView.outlineTableColumn = column
        outlineView.headerView = nil
        outlineView.style = .inset
        outlineView.selectionHighlightStyle = .regular
        outlineView.backgroundColor = .clear
        outlineView.rowSizeStyle = .custom
        outlineView.indentationPerLevel = 12
        outlineView.intercellSpacing = NSSize(width: 0, height: 1)
        outlineView.autoresizesOutlineColumn = false
        outlineView.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        column.minWidth = 120
        outlineView.dataSource = self
        outlineView.delegate = self
        outlineView.registerForDraggedTypes([Self.pinnedDragType, .fileURL, DragDrop.archiveEntryPasteboardType])
        outlineView.setDraggingSourceOperationMask([.copy, .move, .generic, .link], forLocal: false)
        outlineView.setDraggingSourceOperationMask([.copy, .move, .generic, .link], forLocal: true)
        outlineView.menuProvider = { [weak self] node in
            guard let self, let node else { return nil }
            return self.delegate?.navigationPane(self, menuFor: node)
        }
        outlineView.onMiddleClick = { [weak self] node in
            guard let self, let location = node?.location else { return }
            self.delegate?.navigationPane(self, openInNewTab: location)
        }

        let scroll = NSScrollView(frame: sidebar.bounds)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = outlineView
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.automaticallyAdjustsContentInsets = false
        scroll.contentInsets = NSEdgeInsets(top: topScrollInset, left: 0, bottom: 10, right: 0)
        scroll.contentView.postsFrameChangedNotifications = true
        scrollView = scroll

        let hairline = HairlineView(orientation: .vertical)

        sidebar.addSubview(scroll)
        sidebar.addSubview(hairline)
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: sidebar.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: sidebar.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),

            hairline.topAnchor.constraint(equalTo: sidebar.topAnchor),
            hairline.bottomAnchor.constraint(equalTo: sidebar.bottomAnchor),
            hairline.trailingAnchor.constraint(equalTo: sidebar.trailingAnchor),
        ])
        view = sidebar
    }

    func setTopContentInset(_ inset: CGFloat) {
        let clamped = max(8, inset)
        guard abs(topScrollInset - clamped) > 0.5 else { return }
        let oldInset = topScrollInset
        topScrollInset = clamped
        guard let scroll = scrollView else { return }
        let wasAtTop = abs(scroll.contentView.bounds.origin.y + oldInset) < 4
        scroll.contentInsets = NSEdgeInsets(top: clamped, left: 0, bottom: 10, right: 0)
        if wasAtTop {
            scroll.contentView.scroll(to: NSPoint(x: 0, y: -clamped))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        buildRoots()
        adjustColumnWidth()
        let center = NotificationCenter.default
        if let clipView = scrollView?.contentView {
            observers.append(center.addObserver(forName: NSView.frameDidChangeNotification, object: clipView, queue: .main) { [weak self] _ in
                self?.adjustColumnWidth()
            })
        }
        observers.append(center.addObserver(forName: .arborPinsChanged, object: nil, queue: .main) { [weak self] _ in
            self?.buildRoots()
        })
        observers.append(center.addObserver(forName: .arborFoldersChanged, object: nil, queue: .main) { [weak self] note in
            let folders = note.userInfo?["folders"] as? [URL] ?? []
            self?.refresh(folders: folders)
        })
        observers.append(center.addObserver(forName: .arborPreferencesChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            if self.currentRootsSignature != self.rootsSignature { self.buildRoots() } else { self.refreshAllLoaded() }
        })
        observers.append(center.addObserver(forName: .arborRecentsChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self, self.currentRootsSignature != self.rootsSignature else { return }
            self.buildRoots()
        })
        observers.append(center.addObserver(forName: .arborVolumesChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self, let thisMac = self.roots.first(where: { $0.kind == .thisMac }) else { return }
            self.reloadChildren(of: thisMac)
        })
        observers.append(center.addObserver(forName: .arborTrashChanged, object: nil, queue: .main) { [weak self] _ in
            guard let self, let trashNode = self.roots.first(where: { $0.kind == .trash }) else { return }
            self.outlineView.reloadItem(trashNode)
        })
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// Keep the single column fitted inside the `.inset` outline viewport so selection pills and icons don't clip.
    private func adjustColumnWidth() {
        guard !isAdjustingColumnWidth, scrollView != nil else { return }
        isAdjustingColumnWidth = true
        defer { isAdjustingColumnWidth = false }
        outlineView.sizeLastColumnToFit()
    }

    // MARK: Building

    private func buildRoots() {
        let fm = FileManager.default
        var nodes: [TreeNode] = []
        var seenPaths = Set<String>()
        nodes.append(TreeNode(kind: .sectionHeader, url: nil, title: String(localized: "Favorites")))
        let home = fm.realHomeDirectory.normalizedFolder
        seenPaths.insert(home.pathKey)
        nodes.append(TreeNode(kind: .home, url: home, title: String(localized: "Home")))
        let iCloud = home.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true).normalizedFolder
        if fm.fileExists(atPath: iCloud.path), seenPaths.insert(iCloud.pathKey).inserted {
            nodes.append(TreeNode(kind: .iCloud, url: iCloud, title: String(localized: "iCloud Drive")))
        }
        for pin in Preferences.shared.pinnedFolders where fm.fileExists(atPath: pin.path) {
            let normalized = pin.normalizedFolder
            guard seenPaths.insert(normalized.pathKey).inserted else { continue }
            nodes.append(TreeNode(kind: .pinned, url: normalized, title: Location.displayName(of: normalized)))
        }
        // "Show frequently used folders": kept in a separate Recent section when opted in.
        if Preferences.shared[.showFrequentFolders] {
            var frequentNodes: [TreeNode] = []
            for folder in RecentItems.shared.frequentFolders() {
                let normalized = folder.normalizedFolder
                guard seenPaths.insert(normalized.pathKey).inserted else { continue }
                frequentNodes.append(TreeNode(kind: .frequent, url: normalized, title: Location.displayName(of: normalized)))
            }
            if !frequentNodes.isEmpty {
                nodes.append(TreeNode(kind: .sectionHeader, url: nil, title: String(localized: "Recent")))
                nodes.append(contentsOf: frequentNodes)
            }
        }
        nodes.append(TreeNode(kind: .sectionHeader, url: nil, title: String(localized: "Locations")))
        var thisMac: TreeNode?
        if Preferences.shared[.showThisMac] {
            let node = TreeNode(kind: .thisMac, url: nil, title: String(localized: "This Mac"))
            nodes.append(node)
            thisMac = node
        }
        nodes.append(TreeNode(kind: .trash, url: fm.userTrashURL, title: String(localized: "Trash")))
        roots = nodes
        rootsSignature = currentRootsSignature
        outlineView.reloadData()
        if let thisMac { outlineView.expandItem(thisMac) }
        if let lastRevealed { reveal(lastRevealed) }
    }

    // MARK: Loading

    private func ensureChildren(of node: TreeNode, completion: @escaping () -> Void) {
        if node.children != nil, !node.isLoading { return completion() }
        node.pendingCompletions.append(completion)
        guard !node.isLoading else { return }
        node.isLoading = true
        loadChildren(of: node) { [weak self] children in
            self?.finishLoading(node, children: children)
        }
    }

    private func finishLoading(_ node: TreeNode, children: [TreeNode]) {
        node.children = merge(existing: node.children, with: children, parent: node)
        node.isLoading = false
        outlineView.reloadItem(node, reloadChildren: true)
        let completions = node.pendingCompletions
        node.pendingCompletions = []
        completions.forEach { $0() }
    }

    private func loadChildren(of node: TreeNode, completion: @escaping ([TreeNode]) -> Void) {
        switch node.kind {
        case .separator, .trash:
            completion([])
        case .thisMac:
            DispatchQueue.global(qos: .userInitiated).async {
                let volumeItems = VolumeService.visibleVolumes().map { ($0.url, $0.name) }
                DispatchQueue.main.async {
                    completion(volumeItems.map { TreeNode(kind: .volume, url: $0.0, title: $0.1, parent: node) })
                }
            }
        default:
            guard let url = node.url else { return completion([]) }
            let showHidden = Preferences.shared.showHidden
            Task { @MainActor in
                let folders = await DirectoryLoader.subfolders(of: url, showHidden: showHidden)
                completion(folders.map { TreeNode(kind: .folder, url: $0.folderURL ?? $0.url, title: $0.name, parent: node) })
            }
        }
    }

    /// Keeps existing node objects so expansion state survives a refresh.
    private func merge(existing: [TreeNode]?, with fresh: [TreeNode], parent: TreeNode) -> [TreeNode] {
        guard let existing else { return fresh }
        var byPath: [String: TreeNode] = [:]
        for node in existing { if let key = node.url?.pathKey { byPath[key] = node } }
        return fresh.map { node in
            if let key = node.url?.pathKey, let old = byPath[key], old.title == node.title { return old }
            return node
        }
    }

    private func reloadChildren(of node: TreeNode) {
        guard node.children != nil, !node.isLoading else { return }
        node.isLoading = true
        loadChildren(of: node) { [weak self] children in
            self?.finishLoading(node, children: children)
        }
    }

    private func allLoadedNodes() -> [TreeNode] {
        var result: [TreeNode] = []
        func walk(_ nodes: [TreeNode]) {
            for node in nodes {
                result.append(node)
                if let children = node.children { walk(children) }
            }
        }
        walk(roots)
        return result
    }

    func refresh(folders: [URL]) {
        let keys = Set(folders.map(\.pathKey))
        for node in allLoadedNodes() where node.children != nil {
            if let key = node.url?.pathKey, keys.contains(key) { reloadChildren(of: node) }
        }
    }

    func refreshAllLoaded() {
        for node in allLoadedNodes() where node.children != nil { reloadChildren(of: node) }
    }

    // MARK: Reveal the current folder

    func reveal(_ location: Location) {
        lastRevealed = location
        revealGeneration += 1
        let generation = revealGeneration
        guard let target = location.scopeURL else {
            if let thisMac = roots.first(where: { $0.kind == .thisMac }) { select(thisMac) } else { selectNothing() }
            return
        }
        if let direct = roots.first(where: { $0.url?.isSameItem(as: target) == true }) {
            select(direct)
            return
        }
        guard Preferences.shared.expandToOpenFolder else {
            selectNothing()
            return
        }
        #if DEBUG
        if DemoRedactor.enabled {
            selectNothing()
            return
        }
        #endif
        // Prefer showing the folder under iCloud Drive or Home; otherwise under This Mac › drive.
        if let anchor = roots
            .filter({ ($0.kind == .home || $0.kind == .iCloud) && $0.url.map(target.isDescendant(of:)) == true })
            .max(by: { ($0.url?.pathKey.count ?? 0) < ($1.url?.pathKey.count ?? 0) }),
           let anchorURL = anchor.url {
            expand(anchor, chain: ArraySlice(target.folderChain(below: anchorURL)), generation: generation)
        } else if roots.first(where: { $0.kind == .thisMac }) == nil {
            selectNothing()
        } else if let thisMac = roots.first(where: { $0.kind == .thisMac }) {
            ensureChildren(of: thisMac) { [weak self] in
                guard let self, generation == self.revealGeneration else { return }
                self.outlineView.expandItem(thisMac)
                let volumes = thisMac.children ?? []
                guard let volume = volumes
                    .filter({ $0.url.map { target.isSameItem(as: $0) || target.isDescendant(of: $0) } == true })
                    .max(by: { ($0.url?.pathKey.count ?? 0) < ($1.url?.pathKey.count ?? 0) }),
                    let volumeURL = volume.url else {
                    self.select(thisMac)
                    return
                }
                self.expand(volume, chain: ArraySlice(target.folderChain(below: volumeURL)), generation: generation)
            }
        }
    }

    private func expand(_ node: TreeNode, chain: ArraySlice<URL>, generation: Int) {
        guard generation == revealGeneration else { return }
        guard let next = chain.first else { return select(node) }
        ensureChildren(of: node) { [weak self] in
            guard let self, generation == self.revealGeneration else { return }
            self.outlineView.expandItem(node)
            if let child = node.children?.first(where: { $0.url?.isSameItem(as: next) == true }) {
                self.expand(child, chain: chain.dropFirst(), generation: generation)
            } else {
                self.select(node)  // e.g. a hidden folder that isn't in the tree
            }
        }
    }

    private func select(_ node: TreeNode) {
        let row = outlineView.row(forItem: node)
        guard row >= 0 else { return }
        suppressSelectionEvents = true
        outlineView.selectRowIndexes([row], byExtendingSelection: false)
        outlineView.scrollRowToVisible(row)
        suppressSelectionEvents = false
    }

    private func selectNothing() {
        suppressSelectionEvents = true
        outlineView.deselectAll(nil)
        suppressSelectionEvents = false
    }

    // MARK: Data source

    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        guard let node = item as? TreeNode else { return roots.count }
        if let children = node.children { return children.count }
        DispatchQueue.main.async { [weak self] in self?.ensureChildren(of: node) {} }
        return 0
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        guard let node = item as? TreeNode else { return roots[index] }
        return node.children?[index] ?? roots[0]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? TreeNode)?.isExpandable ?? false
    }

    // MARK: Delegate

    func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
        guard let node = item as? TreeNode else { return nil }
        if node.kind == .separator {
            let line = HairlineView(orientation: .horizontal)
            return line
        }
        if node.kind == .sectionHeader {
            let identifier = NSUserInterfaceItemIdentifier("SectionHeaderCell")
            let header = outlineView.makeView(withIdentifier: identifier, owner: self) as? SectionHeaderCellView
                ?? SectionHeaderCellView(identifier: identifier)
            header.configure(title: node.title)
            return header
        }
        let identifier = NSUserInterfaceItemIdentifier("TreeCell")
        let cell = outlineView.makeView(withIdentifier: identifier, owner: self) as? TreeCellView ?? TreeCellView(identifier: identifier)
        let sidebarIcon = node.sidebarIcon
        cell.configure(title: node.title, icon: sidebarIcon.image, tint: sidebarIcon.tint, pinned: node.kind == .pinned)
        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, heightOfRowByItem item: Any) -> CGFloat {
        guard let node = item as? TreeNode else { return 28 }
        let compact = Preferences.shared[.compactView]
        switch node.kind {
        case .separator: return 9
        case .sectionHeader:
            let isFirst = roots.first === node
            return compact ? (isFirst ? 18 : 24) : (isFirst ? 22 : 28)
        default:
            return compact ? 22 : 28
        }
    }

    func outlineView(_ outlineView: NSOutlineView, rowViewForItem item: Any) -> NSTableRowView? {
        NavigationRowView()
    }

    func outlineView(_ outlineView: NSOutlineView, shouldSelectItem item: Any) -> Bool {
        guard let node = item as? TreeNode else { return false }
        return node.kind != .separator && node.kind != .sectionHeader
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        guard !suppressSelectionEvents, let node = selectedNode, let location = node.location else { return }
        lastRevealed = location
        delegate?.navigationPane(self, didSelect: location)
    }

    // MARK: Drag and drop

    /// Root-index range `[start, end)` of `.pinned` items inside the Favorites section.
    private var pinnedRootIndexRange: Range<Int> {
        let fixedEnd = (roots.lastIndex { $0.kind == .home || $0.kind == .iCloud } ?? 0) + 1
        let sectionEnd = roots[fixedEnd...].firstIndex { $0.kind == .sectionHeader } ?? roots.count
        return fixedEnd..<sectionEnd
    }

    func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
        guard let node = item as? TreeNode, [.folder, .pinned, .frequent].contains(node.kind), let url = node.url else { return nil }
        if node.kind == .pinned {
            let pbItem = NSPasteboardItem()
            pbItem.setString(url.absoluteString, forType: .fileURL)
            pbItem.setString(url.pathKey, forType: Self.pinnedDragType)
            return pbItem
        }
        return url as NSURL
    }

    func outlineView(_ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo, proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
        let isPinnedReorder = info.draggingPasteboard.availableType(from: [Self.pinnedDragType]) != nil

        // Dropping between rows in the Favorites section pins or reorders folders instead of moving files on disk.
        if isPinnedReorder || (item == nil && index >= 0) {
            let pinRange = pinnedRootIndexRange
            if isPinnedReorder {
                let targetRootIndex = item == nil
                    ? min(max(index, pinRange.lowerBound), pinRange.upperBound)
                    : (roots.firstIndex { $0 === (item as? TreeNode) }.map { min(max($0, pinRange.lowerBound), pinRange.upperBound) } ?? pinRange.upperBound)
                outlineView.setDropItem(nil, dropChildIndex: targetRootIndex)
                return .move
            }
            if index <= pinRange.upperBound {
                let urls = DragDrop.fileURLs(from: info)
                let allFolders = !urls.isEmpty && urls.allSatisfy { FileItem(url: $0)?.isFolder == true }
                if allFolders {
                    let clamped = min(max(index, pinRange.lowerBound), pinRange.upperBound)
                    outlineView.setDropItem(nil, dropChildIndex: clamped)
                    return .link
                }
            }
        }

        guard let node = item as? TreeNode, let url = node.url, node.kind != .separator, node.kind != .sectionHeader else { return [] }
        outlineView.setDropItem(node, dropChildIndex: NSOutlineViewDropOnItemIndex)
        return delegate?.navigationPane(self, dropOperationFor: info, into: url) ?? []
    }

    func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo, item: Any?, childIndex index: Int) -> Bool {
        if let pinnedPath = info.draggingPasteboard.string(forType: Self.pinnedDragType) {
            let pinRange = pinnedRootIndexRange
            let pinIndex = max(0, min(index - pinRange.lowerBound, Preferences.shared.pinnedFolders.count))
            Preferences.shared.insertPinned(URL(fileURLWithPath: pinnedPath, isDirectory: true), at: pinIndex)
            return true
        }
        if item == nil, index >= 0 {
            let pinRange = pinnedRootIndexRange
            let urls = DragDrop.fileURLs(from: info).compactMap { FileItem(url: $0)?.folderURL }
            guard !urls.isEmpty else { return false }
            var insertAt = max(0, min(index - pinRange.lowerBound, Preferences.shared.pinnedFolders.count))
            for folder in urls {
                Preferences.shared.insertPinned(folder, at: insertAt)
                insertAt += 1
            }
            return true
        }
        guard let node = item as? TreeNode, let url = node.url else { return false }
        return delegate?.navigationPane(self, acceptDrop: info, into: url) ?? false
    }
}

final class NavigationOutlineView: NSOutlineView {
    var menuProvider: ((TreeNode?) -> NSMenu?)?
    var onMiddleClick: ((TreeNode?) -> Void)?
    private weak var hoveredRowView: NavigationRowView?
    private var hoverArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    private func clearHover() {
        hoveredRowView?.isHovered = false
        hoveredRowView = nil
    }

    private func setHoveredRow(_ next: Int) {
        let nextView: NavigationRowView?
        if next >= 0, next < numberOfRows,
           let node = item(atRow: next) as? TreeNode,
           node.kind != .separator && node.kind != .sectionHeader {
            nextView = rowView(atRow: next, makeIfNecessary: false) as? NavigationRowView
        } else {
            nextView = nil
        }
        guard nextView !== hoveredRowView else { return }
        clearHover()
        hoveredRowView = nextView
        hoveredRowView?.isHovered = true
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let row = self.row(at: convert(event.locationInWindow, from: nil))
        setHoveredRow(row)
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        clearHover()
    }

    override func reloadData() {
        clearHover()
        super.reloadData()
    }

    override func expandItem(_ item: Any?, expandChildren: Bool) {
        clearHover()
        super.expandItem(item, expandChildren: expandChildren)
    }

    override func collapseItem(_ item: Any?, collapseChildren: Bool) {
        clearHover()
        super.collapseItem(item, collapseChildren: collapseChildren)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        clearHover()
        let point = convert(event.locationInWindow, from: nil)
        let row = row(at: point)
        return menuProvider?(row >= 0 ? item(atRow: row) as? TreeNode : nil)
    }

    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 {
            let row = row(at: convert(event.locationInWindow, from: nil))
            onMiddleClick?(row >= 0 ? item(atRow: row) as? TreeNode : nil)
            return
        }
        super.otherMouseUp(with: event)
    }
}

private final class SectionHeaderCellView: NSTableCellView {
    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        let headerColor = NSColor(name: nil) { appearance in
            var resolved = NSColor.secondaryLabelColor
            appearance.performAsCurrentDrawingAppearance {
                resolved = NSColor.secondaryLabelColor.withAlphaComponent(0.78)
            }
            return resolved
        }
        let label = NSTextField.label("", size: 11, weight: .semibold, color: headerColor)
        addSubview(label)
        textField = label
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            label.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -6),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -3),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String) {
        textField?.stringValue = title
    }
}

final class TreeCellView: NSTableCellView {
    private let pinView = NSImageView()

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        let icon = NSImageView()
        icon.imageScaling = .scaleProportionallyDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        let label = NSTextField.label("", size: 13)
        pinView.image = NSImage.symbol("pin.fill", size: 9)
        pinView.contentTintColor = .tertiaryLabelColor
        pinView.translatesAutoresizingMaskIntoConstraints = false
        [icon, label, pinView].forEach(addSubview)
        imageView = icon
        textField = label
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            label.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 7),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            pinView.leadingAnchor.constraint(greaterThanOrEqualTo: label.trailingAnchor, constant: 4),
            pinView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            pinView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func configure(title: String, icon: NSImage?, tint: NSColor?, pinned: Bool) {
        textField?.stringValue = title
        imageView?.image = icon
        imageView?.contentTintColor = tint
        pinView.isHidden = !pinned
    }
}

/// Draws a clean rounded Finder translucent glass selection and hover pill in the navigation pane.
private final class NavigationRowView: NSTableRowView {
    override var interiorBackgroundStyle: NSView.BackgroundStyle { .normal }
    var isHovered = false { didSet { if oldValue != isHovered { needsDisplay = true } } }

    override func drawBackground(in dirtyRect: NSRect) {
        guard isHovered && !isSelected && selectionHighlightStyle != .none else { return }
        let rect = bounds.insetBy(dx: 10, dy: 1.5)
        ArborTheme.sidebarHoverFill(for: effectiveAppearance).setFill()
        let r = ArborMetrics.sidebarSelectionCornerRadius
        NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
    }

    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none else { return }
        let rect = bounds.insetBy(dx: 10, dy: 1.5)
        let r = ArborMetrics.sidebarSelectionCornerRadius
        ArborTheme.sidebarSelectionFill(for: effectiveAppearance, emphasized: isEmphasized).setFill()
        NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
        if ArborTheme.isDark(effectiveAppearance) && isEmphasized {
            NSColor(white: 1, alpha: 0.14).setStroke()
            let rim = NSBezierPath(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), xRadius: r, yRadius: r)
            rim.lineWidth = 0.5
            rim.stroke()
        }
    }
}
