import AppKit

/// Optional Windows Explorer–style menu bar displayed directly under the window title bar (off by default).
final class InWindowMenuBarView: NSView {
    private let stack = NSStackView()
    private var entries: [(title: String, build: () -> NSMenu)] = []
    private var stackLeading: NSLayoutConstraint!
    var onWillOpenMenu: (() -> Void)?

    override var wantsUpdateLayer: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        entries = MainMenu.inWindowMenus()
        stack.orientation = .horizontal
        stack.spacing = 2
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.setClippingResistancePriority(.defaultLow, for: .horizontal)
        for (index, entry) in entries.enumerated() {
            let button = HoverButton(symbol: "", title: entry.title, toolTip: entry.title, target: self, action: #selector(menuButtonClicked(_:)))
            button.image = nil
            button.imagePosition = .noImage
            button.font = .systemFont(ofSize: 12.5)
            button.tag = index
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            stack.addArrangedSubview(button)
        }
        addSubview(stack)
        stackLeading = stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8)
        let trailing = stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8)
        trailing.priority = NSLayoutConstraint.Priority(490)
        NSLayoutConstraint.activate([
            stackLeading,
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailing,
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setLeadingInset(_ inset: CGFloat) {
        guard stackLeading != nil, abs(stackLeading.constant - inset) > 0.5 else { return }
        stackLeading.constant = inset
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = ArborTheme.chromeSurfaceColor(for: effectiveAppearance).cgColor
        }
    }

    @objc private func menuButtonClicked(_ sender: HoverButton) {
        guard entries.indices.contains(sender.tag) else { return }
        onWillOpenMenu?()
        let menu = entries[sender.tag].build()
        menu.autoenablesItems = true
        sender.popUp(menu)
    }
}

/// The things the command bar needs to know to enable its buttons.
struct CommandState {
    var canCreateNew = false
    var previewVisible = false
    var detailsVisible = false
}

protocol CommandBarDelegate: AnyObject {
    func commandBarNewMenu() -> NSMenu
    func commandBarSortMenu() -> NSMenu
    func commandBarViewMenu() -> NSMenu
    func commandBarMoreMenu() -> NSMenu
    func commandBarTogglePreview()
    func commandBarToggleDetails()
}

/// Streamlined command bar: + New ▾ | Sort ▾ View ▾ ⋯ | Preview Details.
final class CommandBarView: NSView {
    weak var delegate: CommandBarDelegate?

    override var mouseDownCanMoveWindow: Bool { true }

    private(set) lazy var newButton = HoverButton(symbol: "plus.circle.fill", title: String(localized: "New") + " ▾", toolTip: String(localized: "Create a new folder or document"), target: self, action: #selector(newPressed(_:)), pillStyle: .accent, height: 26)
    private lazy var sortButton = HoverButton(symbol: "arrow.up.arrow.down", title: String(localized: "Sort") + " ▾", toolTip: String(localized: "Sort items"), target: self, action: #selector(sortPressed(_:)), height: 26)
    private lazy var viewButton = HoverButton(symbol: "square.grid.2x2", title: String(localized: "View") + " ▾", toolTip: String(localized: "Change the layout"), target: self, action: #selector(viewPressed(_:)), height: 26)
    private lazy var moreButton = HoverButton(symbol: "ellipsis", toolTip: String(localized: "See more"), target: self, action: #selector(morePressed(_:)), height: 26)
    private lazy var previewButton = HoverButton(symbol: "sidebar.right", title: String(localized: "Preview"), toolTip: String(localized: "Preview pane (⌥P)"), target: self, action: #selector(previewPressed), height: 24)
    private lazy var detailsButton = HoverButton(symbol: "info.circle", title: String(localized: "Details"), toolTip: String(localized: "Details pane (⌥⇧P)"), target: self, action: #selector(detailsPressed), height: 24)
    private let panePill = GlassCapsuleContainer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let left = NSStackView(views: [
            newButton, separator(), sortButton, viewButton, separator(), moreButton,
        ])
        left.orientation = .horizontal
        left.spacing = 3
        left.translatesAutoresizingMaskIntoConstraints = false
        left.setClippingResistancePriority(.defaultLow, for: .horizontal)
        left.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        previewButton.setButtonType(.pushOnPushOff)
        detailsButton.setButtonType(.pushOnPushOff)
        let right = NSStackView(views: [previewButton, detailsButton])
        right.orientation = .horizontal
        right.spacing = 2
        right.translatesAutoresizingMaskIntoConstraints = false
        right.setClippingResistancePriority(.defaultLow, for: .horizontal)
        right.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for item in left.arrangedSubviews + right.arrangedSubviews {
            item.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }
        panePill.cornerRadiusOverride = 8
        panePill.translatesAutoresizingMaskIntoConstraints = false
        panePill.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        panePill.addSubview(right)
        addSubview(left)
        addSubview(panePill)
        let gap = panePill.leadingAnchor.constraint(greaterThanOrEqualTo: left.trailingAnchor, constant: 8)
        gap.priority = NSLayoutConstraint.Priority(490)
        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            left.centerYAnchor.constraint(equalTo: centerYAnchor),
            panePill.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            panePill.centerYAnchor.constraint(equalTo: centerYAnchor),
            panePill.heightAnchor.constraint(equalToConstant: 28),
            right.leadingAnchor.constraint(equalTo: panePill.leadingAnchor, constant: 2),
            right.trailingAnchor.constraint(equalTo: panePill.trailingAnchor, constant: -2),
            right.centerYAnchor.constraint(equalTo: panePill.centerYAnchor),
            gap,
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func separator() -> NSView {
        let hairline = HairlineView(orientation: .vertical)
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(hairline)
        NSLayoutConstraint.activate([
            wrapper.widthAnchor.constraint(equalToConstant: 9),
            wrapper.heightAnchor.constraint(equalToConstant: 26),
            hairline.heightAnchor.constraint(equalToConstant: 14),
            hairline.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            hairline.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
        ])
        return wrapper
    }

    func update(_ state: CommandState) {
        newButton.isEnabled = state.canCreateNew
        previewButton.state = state.previewVisible ? .on : .off
        detailsButton.state = state.detailsVisible ? .on : .off
    }

    @objc private func newPressed(_ sender: HoverButton) { if let menu = delegate?.commandBarNewMenu() { sender.popUp(menu) } }
    @objc private func sortPressed(_ sender: HoverButton) { if let menu = delegate?.commandBarSortMenu() { sender.popUp(menu) } }
    @objc private func viewPressed(_ sender: HoverButton) { if let menu = delegate?.commandBarViewMenu() { sender.popUp(menu) } }
    @objc private func morePressed(_ sender: HoverButton) { if let menu = delegate?.commandBarMoreMenu() { sender.popUp(menu) } }
    @objc private func previewPressed() { delegate?.commandBarTogglePreview() }
    @objc private func detailsPressed() { delegate?.commandBarToggleDetails() }
}

/// Bottom status bar: "24 items | 3 items selected 1.20 MB" and the Details / Large icons toggles.
final class StatusBarView: NSView {
    var onViewModeSelected: ((ViewMode) -> Void)?
    private(set) var label = NSTextField.label("", size: 11.5, color: .secondaryLabelColor)
    private(set) var spinner = NSProgressIndicator()
    private(set) lazy var detailsButton = HoverButton(symbol: "list.bullet.rectangle", toolTip: String(localized: "Details (⌃⇧6)"), target: self, action: #selector(detailsPressed), height: 22)
    private lazy var iconsButton = HoverButton(symbol: "square.grid.2x2", toolTip: String(localized: "Large icons (⌃⇧2)"), target: self, action: #selector(iconsPressed), height: 22)

    override var wantsUpdateLayer: Bool { true }

    var viewMode: ViewMode = .details {
        didSet {
            detailsButton.state = viewMode == .details ? .on : .off
            iconsButton.state = viewMode == .largeIcons ? .on : .off
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        label.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.translatesAutoresizingMaskIntoConstraints = false
        for button in [detailsButton, iconsButton] {
            button.setButtonType(.pushOnPushOff)
            button.image = button.image?.withSymbolConfiguration(.init(pointSize: 11, weight: .regular))
        }
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        [label, spinner, detailsButton, iconsButton].forEach(addSubview)
        let spinnerTrailing = spinner.trailingAnchor.constraint(lessThanOrEqualTo: detailsButton.leadingAnchor, constant: -8)
        spinnerTrailing.priority = NSLayoutConstraint.Priority(490)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            spinner.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 8),
            spinner.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconsButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            iconsButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            detailsButton.trailingAnchor.constraint(equalTo: iconsButton.leadingAnchor, constant: -2),
            detailsButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            spinnerTrailing,
        ])
    }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = ArborTheme.contentCanvasColor(for: effectiveAppearance).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(itemCount: Int, selectedCount: Int, selectedSize: Int64?) {
        var text = Format.items(itemCount)
        if selectedCount > 0 {
            text += "   |   " + (selectedCount == 1 ? String(localized: "1 item selected") : String(localized: "\(selectedCount) items selected"))
            if let selectedSize { text += "  \(Format.bytes(selectedSize))" }
        }
        label.stringValue = text
    }

    func setBusy(_ busy: Bool) {
        busy ? spinner.startAnimation(nil) : spinner.stopAnimation(nil)
    }

    @objc private func detailsPressed() { onViewModeSelected?(.details); viewMode = .details }
    @objc private func iconsPressed() { onViewModeSelected?(.largeIcons); viewMode = .largeIcons }
}

/// Contextual strip shown only for Search Results (scope + filter pills) or Trash (Put Back / Empty Trash).
final class ContextBannerBarView: NSView {
    var onSelectSearchRoot: ((URL) -> Void)?
    var onReplaceSearchFilter: ((String, String?) -> Void)?
    var onClearSearchFilters: (() -> Void)?
    var onPutBack: (() -> Void)?
    var onEmptyTrash: (() -> Void)?

    private let leftStack = NSStackView()
    private let rightStack = NSStackView()
    private var currentSearchRoot: URL?
    private var anchorSearchFolder: URL?
    private var currentQuery: String = ""

    override var wantsUpdateLayer: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay

        for stack in [leftStack, rightStack] {
            stack.orientation = .horizontal
            stack.alignment = .centerY
            stack.spacing = 4
            stack.translatesAutoresizingMaskIntoConstraints = false
            stack.setClippingResistancePriority(.defaultLow, for: .horizontal)
            stack.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            addSubview(stack)
        }

        let gap = rightStack.leadingAnchor.constraint(greaterThanOrEqualTo: leftStack.trailingAnchor, constant: 8)
        gap.priority = NSLayoutConstraint.Priority(490)
        let rightTrail = rightStack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12)
        rightTrail.priority = NSLayoutConstraint.Priority(490)

        NSLayoutConstraint.activate([
            leftStack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            leftStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            rightStack.centerYAnchor.constraint(equalTo: centerYAnchor),
            rightTrail,
            gap,
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = ArborTheme.chromeSurfaceColor(for: effectiveAppearance).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    private func clearStacks() {
        for stack in [leftStack, rightStack] {
            for sub in stack.arrangedSubviews {
                stack.removeArrangedSubview(sub)
                sub.removeFromSuperview()
            }
        }
    }

    private func dividerView() -> NSView {
        let hairline = HairlineView(orientation: .vertical)
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(hairline)
        NSLayoutConstraint.activate([
            wrapper.widthAnchor.constraint(equalToConstant: 8),
            wrapper.heightAnchor.constraint(equalToConstant: 24),
            hairline.heightAnchor.constraint(equalToConstant: 14),
            hairline.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            hairline.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
        ])
        return wrapper
    }

    func showSearch(root: URL, anchorFolder: URL?, query: String) {
        currentSearchRoot = root
        let home = FileManager.default.realHomeDirectory
        if let anchorFolder, !anchorFolder.isSameItem(as: home), anchorFolder.pathKey != "/" {
            anchorSearchFolder = anchorFolder
        } else if !root.isSameItem(as: home), root.pathKey != "/" {
            anchorSearchFolder = root
        } else {
            anchorSearchFolder = nil
        }
        currentQuery = query
        clearStacks()

        let homeURL = FileManager.default.realHomeDirectory.normalizedFolder
        let allMacURL = URL(fileURLWithPath: "/", isDirectory: true)

        let scopeLabel = NSTextField.label(String(localized: "Search:"), size: 11.5, weight: .medium, color: .secondaryLabelColor)
        scopeLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(scopeLabel)

        if let folder = anchorSearchFolder {
            let folderBtn = HoverButton(symbol: "folder", title: Location.displayName(of: folder), toolTip: folder.path, target: self, action: #selector(selectAnchorScope), height: 24)
            folderBtn.setButtonType(.pushOnPushOff)
            folderBtn.state = root.isSameItem(as: folder) ? .on : .off
            folderBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            leftStack.addArrangedSubview(folderBtn)
        }

        let homeBtn = HoverButton(symbol: "house", title: String(localized: "Home"), toolTip: homeURL.path, target: self, action: #selector(selectHomeScope), height: 24)
        homeBtn.setButtonType(.pushOnPushOff)
        homeBtn.state = root.isSameItem(as: homeURL) ? .on : .off
        homeBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(homeBtn)

        let macBtn = HoverButton(symbol: "laptopcomputer", title: String(localized: "This Mac"), toolTip: String(localized: "This Mac"), target: self, action: #selector(selectAllMacScope), height: 24)
        macBtn.setButtonType(.pushOnPushOff)
        macBtn.state = root.pathKey == allMacURL.pathKey ? .on : .off
        macBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(macBtn)

        leftStack.addArrangedSubview(dividerView())

        let parsed = ParsedSearchQuery.parse(query)
        let kindTitle = parsed.kind.map { "\(String(localized: "Kind")): \(Self.title(for: $0)) ▾" } ?? (String(localized: "Kind") + " ▾")
        let kindBtn = HoverButton(symbol: "doc", title: kindTitle, toolTip: String(localized: "Filter by kind"), target: self, action: #selector(kindPressed(_:)), height: 24)
        kindBtn.setButtonType(.pushOnPushOff)
        kindBtn.state = parsed.kind != nil ? .on : .off
        kindBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(kindBtn)

        let dateTitle = parsed.modified.map { "\(String(localized: "Date")): \(Self.title(for: $0)) ▾" } ?? (String(localized: "Date") + " ▾")
        let dateBtn = HoverButton(symbol: "calendar", title: dateTitle, toolTip: String(localized: "Filter by date modified"), target: self, action: #selector(datePressed(_:)), height: 24)
        dateBtn.setButtonType(.pushOnPushOff)
        dateBtn.state = parsed.modified != nil ? .on : .off
        dateBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(dateBtn)

        let hasSize = parsed.minSize != nil || parsed.maxSize != nil
        let sizeBtn = HoverButton(symbol: "internaldrive", title: String(localized: "Size") + " ▾", toolTip: String(localized: "Filter by file size"), target: self, action: #selector(sizePressed(_:)), height: 24)
        sizeBtn.setButtonType(.pushOnPushOff)
        sizeBtn.state = hasSize ? .on : .off
        sizeBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(sizeBtn)

        let tagTitle = parsed.tags.first.map { "\(String(localized: "Tag")): \($0) ▾" } ?? (String(localized: "Tag") + " ▾")
        let tagBtn = HoverButton(symbol: "tag", title: tagTitle, toolTip: String(localized: "Filter by Finder tag"), target: self, action: #selector(tagPressed(_:)), height: 24)
        tagBtn.setButtonType(.pushOnPushOff)
        tagBtn.state = !parsed.tags.isEmpty ? .on : .off
        tagBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(tagBtn)

        if parsed.hasFilters {
            let clearBtn = HoverButton(symbol: "xmark.circle", title: String(localized: "Clear Filters"), toolTip: String(localized: "Clear search filters"), target: self, action: #selector(clearFiltersPressed), height: 24)
            clearBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            rightStack.addArrangedSubview(clearBtn)
        }
    }

    func showTrash(canPutBack: Bool, canEmpty: Bool) {
        clearStacks()
        let icon = NSImageView(image: NSImage.symbol("trash", size: 13, weight: .medium) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        let label = NSTextField.label(String(localized: "Items in the Trash"), size: 12, weight: .medium, color: .secondaryLabelColor)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        leftStack.addArrangedSubview(icon)
        leftStack.addArrangedSubview(label)

        let putBackBtn = HoverButton(symbol: "arrow.uturn.backward.circle", title: String(localized: "Put Back"), toolTip: String(localized: "Restore selected items to their original location"), target: self, action: #selector(putBackPressed), height: 24)
        putBackBtn.isEnabled = canPutBack
        putBackBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        let emptyBtn = HoverButton(symbol: "trash.slash", title: String(localized: "Empty Trash…"), toolTip: String(localized: "Permanently erase all items in the Trash"), target: self, action: #selector(emptyTrashPressed), pillStyle: .accent, height: 24)
        emptyBtn.isEnabled = canEmpty
        emptyBtn.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        rightStack.addArrangedSubview(putBackBtn)
        rightStack.addArrangedSubview(emptyBtn)
    }

    private static func title(for kind: ParsedSearchQuery.KindFilter) -> String {
        switch kind {
        case .folder: return String(localized: "Folder")
        case .image: return String(localized: "Image")
        case .video: return String(localized: "Video")
        case .audio: return String(localized: "Audio")
        case .document: return String(localized: "Document")
        case .pdf: return "PDF"
        case .archive: return String(localized: "Archive")
        }
    }

    private static func title(for modified: ParsedSearchQuery.ModifiedFilter) -> String {
        switch modified {
        case .today: return String(localized: "Today")
        case .week: return String(localized: "Past week")
        case .month: return String(localized: "Past month")
        }
    }

    @objc private func selectAnchorScope() {
        if let folder = anchorSearchFolder { onSelectSearchRoot?(folder) }
    }

    @objc private func selectHomeScope() {
        onSelectSearchRoot?(FileManager.default.realHomeDirectory.normalizedFolder)
    }

    @objc private func selectAllMacScope() {
        onSelectSearchRoot?(URL(fileURLWithPath: "/", isDirectory: true))
    }

    @objc private func clearFiltersPressed() {
        onClearSearchFilters?()
    }

    @objc private func putBackPressed() { onPutBack?() }
    @objc private func emptyTrashPressed() { onEmptyTrash?() }

    @objc private func kindPressed(_ sender: HoverButton) {
        let parsed = ParsedSearchQuery.parse(currentQuery)
        let menu = NSMenu()
        let anyItem = NSMenuItem(title: String(localized: "Any kind"), action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
        anyItem.target = self
        anyItem.representedObject = ("kind", nil as String?)
        anyItem.state = parsed.kind == nil ? .on : .off
        menu.addItem(anyItem)
        menu.addItem(.separator())
        let kinds: [ParsedSearchQuery.KindFilter] = [.folder, .image, .video, .audio, .document, .pdf, .archive]
        for k in kinds {
            let item = NSMenuItem(title: Self.title(for: k), action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = ("kind", "kind:\(k.rawValue)" as String?)
            item.state = parsed.kind == k ? .on : .off
            menu.addItem(item)
        }
        sender.popUp(menu)
    }

    @objc private func datePressed(_ sender: HoverButton) {
        let parsed = ParsedSearchQuery.parse(currentQuery)
        let menu = NSMenu()
        let anyItem = NSMenuItem(title: String(localized: "Any time"), action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
        anyItem.target = self
        anyItem.representedObject = ("modified", nil as String?)
        anyItem.state = parsed.modified == nil ? .on : .off
        menu.addItem(anyItem)
        menu.addItem(.separator())
        for m in [ParsedSearchQuery.ModifiedFilter.today, .week, .month] {
            let item = NSMenuItem(title: Self.title(for: m), action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = ("modified", "modified:\(m.rawValue)" as String?)
            item.state = parsed.modified == m ? .on : .off
            menu.addItem(item)
        }
        sender.popUp(menu)
    }

    @objc private func sizePressed(_ sender: HoverButton) {
        let parsed = ParsedSearchQuery.parse(currentQuery)
        let menu = NSMenu()
        let anyItem = NSMenuItem(title: String(localized: "Any size"), action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
        anyItem.target = self
        anyItem.representedObject = ("size", nil as String?)
        anyItem.state = (parsed.minSize == nil && parsed.maxSize == nil) ? .on : .off
        menu.addItem(anyItem)
        menu.addItem(.separator())
        let presets: [(String, String, Bool)] = [
            (String(localized: "Tiny (< 100 KB)"), "size:<100KB", parsed.maxSize == 100_000),
            (String(localized: "Medium (> 1 MB)"), "size:>1MB", parsed.minSize == 1_000_000),
            (String(localized: "Large (> 10 MB)"), "size:>10MB", parsed.minSize == 10_000_000),
            (String(localized: "Huge (> 100 MB)"), "size:>100MB", parsed.minSize == 100_000_000),
        ]
        for (title, token, active) in presets {
            let item = NSMenuItem(title: title, action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = ("size", token as String?)
            item.state = active ? .on : .off
            menu.addItem(item)
        }
        sender.popUp(menu)
    }

    @objc private func tagPressed(_ sender: HoverButton) {
        let parsed = ParsedSearchQuery.parse(currentQuery)
        let menu = NSMenu()
        let anyItem = NSMenuItem(title: String(localized: "Any tag"), action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
        anyItem.target = self
        anyItem.representedObject = ("tag", nil as String?)
        anyItem.state = parsed.tags.isEmpty ? .on : .off
        menu.addItem(anyItem)
        menu.addItem(.separator())
        for color in FinderTagColor.palette {
            let item = NSMenuItem(title: color.localizedName, action: #selector(applyFilterMenuItem(_:)), keyEquivalent: "")
            item.target = self
            item.image = FinderTags.dotImage(for: color, diameter: 10)
            item.representedObject = ("tag", "tag:\(color.canonicalName)" as String?)
            item.state = parsed.tags.contains { $0.caseInsensitiveCompare(color.canonicalName) == .orderedSame } ? .on : .off
            menu.addItem(item)
        }
        sender.popUp(menu)
    }

    @objc private func applyFilterMenuItem(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? (String, String?) else { return }
        onReplaceSearchFilter?(payload.0, payload.1)
    }
}
