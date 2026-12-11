import AppKit
import QuartzCore

protocol AddressBarDelegate: AnyObject {
    func addressBarGoBack()
    func addressBarGoForward()
    func addressBarGoUp()
    func addressBarRefresh()
    func addressBarNavigate(to location: Location)
    /// Returns false to keep the address in edit mode (e.g. the path wasn't found).
    func addressBarSubmit(path: String) -> Bool
    func addressBarSearch(_ query: String)
    func addressBarDidFinishEditing()
    func addressBarHistoryMenu(back: Bool) -> NSMenu?
    func addressBarSubfolderMenu(for location: Location) -> NSMenu
}

/// One clickable step in the breadcrumb trail.
struct BreadcrumbSegment {
    let title: String
    let location: Location
}

enum Breadcrumbs {
    static func segments(for location: Location) -> [BreadcrumbSegment] {
        switch location {
        case .thisMac:
            return [BreadcrumbSegment(title: String(localized: "This Mac"), location: .thisMac)]
        case .folder(let url):
            return folderSegments(url)
        case .search(let root, _):
            return folderSegments(root) + [BreadcrumbSegment(title: String(localized: "Search Results in \(Location.displayName(of: root))"), location: location)]
        case .archive(let url, let innerPath):
            var segs = folderSegments(url.parentFolder)
            segs.append(BreadcrumbSegment(title: url.lastPathComponent, location: .archive(url: url, innerPath: "")))
            var running = ""
            for part in innerPath.split(separator: "/").map(String.init) where !part.isEmpty {
                running = running.isEmpty ? part : "\(running)/\(part)"
                segs.append(BreadcrumbSegment(title: part, location: .archive(url: url, innerPath: running)))
            }
            return segs
        }
    }

    private static func folderSegments(_ url: URL) -> [BreadcrumbSegment] {
        var result = [BreadcrumbSegment(title: String(localized: "This Mac"), location: .thisMac)]
        let volumes = VolumeService.mountedVolumes()
        let volumeURL = VolumeService.volume(containing: url, in: volumes)?.url ?? URL(fileURLWithPath: "/", isDirectory: true)
        result.append(BreadcrumbSegment(title: Location.displayName(of: volumeURL), location: .folder(volumeURL)))
        #if DEBUG
        if DemoRedactor.enabled, let demoRoot = DemoRedactor.demoRoot,
           url.isSameItem(as: demoRoot) || url.isDescendant(of: demoRoot) {
            result.append(BreadcrumbSegment(title: FileManager.default.displayName(atPath: "/Users"), location: .folder(volumeURL)))
            result.append(BreadcrumbSegment(title: "Alex", location: .home))
            result.append(BreadcrumbSegment(title: demoRoot.lastPathComponent, location: .folder(demoRoot)))
            for folder in url.folderChain(below: demoRoot) {
                result.append(BreadcrumbSegment(title: Location.displayName(of: folder), location: .folder(folder)))
            }
            return result
        }
        #endif
        for folder in url.folderChain(below: volumeURL) {
            result.append(BreadcrumbSegment(title: Location.displayName(of: folder), location: .folder(folder)))
        }
        return result
    }

    static func icon(for location: Location) -> NSImage? {
        switch location {
        case .thisMac: return NSImage(named: NSImage.computerName)
        case .folder(let url): return IconCache.icon(for: url)
        case .search: return NSImage.symbol("magnifyingglass", size: 13)
        case .archive: return NSImage.symbol("doc.zipper", size: 13)
        }
    }
}

/// Explorer's address row rewritten with Finder's joined `< | >` glass capsule,
/// glass path/breadcrumb pill, and glass capsule search field.
final class FocusableSearchField: NSSearchField {
    var onFocusChange: ((Bool) -> Void)?

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { onFocusChange?(true) }
        return accepted
    }
}

final class AddressBarView: NSView, NSTextFieldDelegate, NSSearchFieldDelegate {
    weak var delegate: AddressBarDelegate?

    let backButton = HoverButton(symbol: "chevron.left", toolTip: String(localized: "Back (⌥←)"), target: nil, action: nil, pillStyle: .segmented, height: 26)
    let forwardButton = HoverButton(symbol: "chevron.right", toolTip: String(localized: "Forward (⌥→)"), target: nil, action: nil, pillStyle: .segmented, height: 26)
    let upButton = HoverButton(symbol: "arrow.up", toolTip: String(localized: "Up to parent folder (⌥↑)"), target: nil, action: nil, height: 28)
    let refreshButton = HoverButton(symbol: "arrow.clockwise", toolTip: String(localized: "Refresh (F5)"), target: nil, action: nil, height: 28)
    private let navCapsule = GlassCapsuleContainer()
    private let searchCapsule = GlassCapsuleContainer()
    private var navCapsuleLeading: NSLayoutConstraint!
    let addressBox = AddressBoxView()
    let breadcrumbs = BreadcrumbView()
    let pathField = NSTextField()
    let searchField = FocusableSearchField()

    private var location: Location = .thisMac
    private var cancelRequested = false
    private var lastTypedLength = 0
    private var autocompleteGeneration = 0

    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setUp()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setLeadingInset(_ inset: CGFloat) {
        guard navCapsuleLeading != nil, abs(navCapsuleLeading.constant - inset) > 0.5 else { return }
        navCapsuleLeading.constant = inset
    }

    private func setUp() {
        for (button, action) in [(backButton, #selector(back)), (forwardButton, #selector(forward)), (upButton, #selector(up)), (refreshButton, #selector(refresh))] {
            button.target = self
            button.action = action
        }

        navCapsule.translatesAutoresizingMaskIntoConstraints = false
        let navDivider = HairlineView(orientation: .vertical)
        navCapsule.addSubview(backButton)
        navCapsule.addSubview(navDivider)
        navCapsule.addSubview(forwardButton)

        addressBox.translatesAutoresizingMaskIntoConstraints = false
        addressBox.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addressBox.setContentHuggingPriority(.defaultLow, for: .horizontal)
        addressBox.onClick = { [weak self] in self?.beginEditing() }

        breadcrumbs.translatesAutoresizingMaskIntoConstraints = false
        breadcrumbs.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        breadcrumbs.onNavigate = { [weak self] location in self?.delegate?.addressBarNavigate(to: location) }
        breadcrumbs.menuProvider = { [weak self] location in self?.delegate?.addressBarSubfolderMenu(for: location) ?? NSMenu() }
        breadcrumbs.onClickEmpty = { [weak self] in self?.beginEditing() }

        pathField.translatesAutoresizingMaskIntoConstraints = false
        pathField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        pathField.isBordered = false
        pathField.drawsBackground = false
        pathField.focusRingType = .none
        pathField.font = .systemFont(ofSize: 13)
        pathField.usesSingleLineMode = true
        pathField.cell?.isScrollable = true
        pathField.cell?.wraps = false
        pathField.lineBreakMode = .byClipping
        pathField.delegate = self
        pathField.isHidden = true

        addressBox.addSubview(breadcrumbs)
        addressBox.addSubview(pathField)

        searchCapsule.translatesAutoresizingMaskIntoConstraints = false
        searchCapsule.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        searchCapsule.onClick = { [weak self] in
            guard let self, self.searchField.isEnabled else { return }
            self.focusSearch()
        }

        searchField.translatesAutoresizingMaskIntoConstraints = false
        searchField.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        searchField.isBezeled = false
        searchField.drawsBackground = false
        searchField.focusRingType = .none
        searchField.placeholderString = String(localized: "Search")
        searchField.sendsSearchStringImmediately = false
        searchField.sendsWholeSearchString = false
        searchField.target = self
        searchField.action = #selector(searchChanged)
        searchField.delegate = self
        searchField.controlSize = .regular
        searchField.font = .systemFont(ofSize: 12.5)
        searchField.cell?.isScrollable = true
        searchField.onFocusChange = { [weak self] focused in
            self?.searchCapsule.isFocused = focused
        }
        searchCapsule.addSubview(searchField)

        [navCapsule, upButton, refreshButton, addressBox, searchCapsule].forEach(addSubview)

        let addressMinWidth = addressBox.widthAnchor.constraint(greaterThanOrEqualToConstant: 120)
        addressMinWidth.priority = NSLayoutConstraint.Priority(490)
        let searchPreferredWidth = searchCapsule.widthAnchor.constraint(equalTo: widthAnchor, multiplier: 0.22)
        searchPreferredWidth.priority = NSLayoutConstraint.Priority(250)
        let searchMinWidth = searchCapsule.widthAnchor.constraint(greaterThanOrEqualToConstant: 140)
        searchMinWidth.priority = NSLayoutConstraint.Priority(490)
        let searchMaxWidth = searchCapsule.widthAnchor.constraint(lessThanOrEqualToConstant: 300)
        searchMaxWidth.priority = NSLayoutConstraint.Priority(490)

        navCapsuleLeading = navCapsule.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12)

        NSLayoutConstraint.activate([
            navCapsuleLeading,
            navCapsule.centerYAnchor.constraint(equalTo: centerYAnchor),
            navCapsule.heightAnchor.constraint(equalToConstant: ArborMetrics.barHeight),

            backButton.leadingAnchor.constraint(equalTo: navCapsule.leadingAnchor, constant: 2),
            backButton.centerYAnchor.constraint(equalTo: navCapsule.centerYAnchor),
            backButton.widthAnchor.constraint(equalToConstant: 30),

            navDivider.leadingAnchor.constraint(equalTo: backButton.trailingAnchor, constant: 1),
            navDivider.centerYAnchor.constraint(equalTo: navCapsule.centerYAnchor),
            navDivider.heightAnchor.constraint(equalToConstant: 14),

            forwardButton.leadingAnchor.constraint(equalTo: navDivider.trailingAnchor, constant: 1),
            forwardButton.centerYAnchor.constraint(equalTo: navCapsule.centerYAnchor),
            forwardButton.widthAnchor.constraint(equalToConstant: 30),
            forwardButton.trailingAnchor.constraint(equalTo: navCapsule.trailingAnchor, constant: -2),

            upButton.leadingAnchor.constraint(equalTo: navCapsule.trailingAnchor, constant: 6),
            upButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            refreshButton.leadingAnchor.constraint(equalTo: upButton.trailingAnchor, constant: 2),
            refreshButton.centerYAnchor.constraint(equalTo: centerYAnchor),

            addressBox.leadingAnchor.constraint(equalTo: refreshButton.trailingAnchor, constant: 8),
            addressBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            addressBox.heightAnchor.constraint(equalToConstant: ArborMetrics.barHeight),
            addressMinWidth,

            breadcrumbs.leadingAnchor.constraint(equalTo: addressBox.leadingAnchor, constant: 6),
            breadcrumbs.trailingAnchor.constraint(equalTo: addressBox.trailingAnchor, constant: -6),
            breadcrumbs.topAnchor.constraint(equalTo: addressBox.topAnchor),
            breadcrumbs.bottomAnchor.constraint(equalTo: addressBox.bottomAnchor),

            pathField.leadingAnchor.constraint(equalTo: addressBox.leadingAnchor, constant: 12),
            pathField.trailingAnchor.constraint(equalTo: addressBox.trailingAnchor, constant: -12),
            pathField.centerYAnchor.constraint(equalTo: addressBox.centerYAnchor),

            searchCapsule.leadingAnchor.constraint(equalTo: addressBox.trailingAnchor, constant: 8),
            searchCapsule.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            searchCapsule.centerYAnchor.constraint(equalTo: centerYAnchor),
            searchCapsule.heightAnchor.constraint(equalToConstant: ArborMetrics.barHeight),
            searchPreferredWidth,
            searchMinWidth,
            searchMaxWidth,

            searchField.leadingAnchor.constraint(equalTo: searchCapsule.leadingAnchor, constant: 8),
            searchField.trailingAnchor.constraint(equalTo: searchCapsule.trailingAnchor, constant: -8),
            searchField.centerYAnchor.constraint(equalTo: searchCapsule.centerYAnchor),
        ])
    }

    func display(location: Location, canGoBack: Bool, canGoForward: Bool, canGoUp: Bool) {
        self.location = location
        backButton.isEnabled = canGoBack
        forwardButton.isEnabled = canGoForward
        upButton.isEnabled = canGoUp
        backButton.menu = delegate?.addressBarHistoryMenu(back: true)
        forwardButton.menu = delegate?.addressBarHistoryMenu(back: false)
        breadcrumbs.set(Breadcrumbs.segments(for: location), icon: Breadcrumbs.icon(for: location))
        let scope = location.scopeURL.map { Location.displayName(of: $0) } ?? String(localized: "This Mac")
        searchField.placeholderString = String(localized: "Search \(scope)")
        if case .search(_, let query) = location {
            let isEditingSearch = searchField.currentEditor() != nil && window?.firstResponder === searchField.currentEditor()
            if !isEditingSearch && searchField.stringValue.trimmingCharacters(in: .whitespaces) != query {
                searchField.stringValue = query
            }
        } else {
            searchField.stringValue = ""
            if let editor = searchField.currentEditor(), window?.firstResponder === editor {
                if let delegate {
                    delegate.addressBarDidFinishEditing()
                } else {
                    window?.makeFirstResponder(nil)
                }
            }
        }
        searchField.isEnabled = true
        if isEditingPath { endEditing() }
    }

    // MARK: Path editing

    var isEditingPath: Bool { !pathField.isHidden }

    func beginEditing(initialText: String? = nil) {
        autocompleteGeneration += 1
        pathField.stringValue = initialText ?? location.editablePath
        lastTypedLength = (pathField.stringValue as NSString).length
        pathField.isHidden = false
        breadcrumbs.isHidden = true
        addressBox.isEditing = true
        window?.makeFirstResponder(pathField)
        pathField.currentEditor()?.selectAll(nil)
    }

    private func endEditing() {
        autocompleteGeneration += 1
        pathField.isHidden = true
        breadcrumbs.isHidden = false
        addressBox.isEditing = false
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        if control === pathField, selector == #selector(NSResponder.cancelOperation(_:)) {
            cancelRequested = true
            window?.makeFirstResponder(nil)
            return true
        }
        return false
    }

    func controlTextDidBeginEditing(_ notification: Notification) {
        if (notification.object as? NSTextField) === searchField {
            searchCapsule.isFocused = true
        }
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        if (notification.object as? NSTextField) === searchField {
            searchCapsule.isFocused = false
            return
        }
        guard (notification.object as? NSTextField) === pathField else { return }
        let movement = notification.userInfo?["NSTextMovement"] as? Int ?? 0
        let cancelled = cancelRequested
        cancelRequested = false
        if !cancelled, movement == NSTextMovement.return.rawValue {
            let text = pathField.stringValue
            endEditing()
            if delegate?.addressBarSubmit(path: text) == false {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.beginEditing(initialText: text)
                }
            }
            return
        }
        endEditing()
        if cancelled { delegate?.addressBarDidFinishEditing() }
    }

    /// Inline autocomplete of folder names as you type a path.
    func controlTextDidChange(_ notification: Notification) {
        guard (notification.object as? NSTextField) === pathField,
              let editor = pathField.currentEditor() as? NSTextView else { return }
        autocompleteGeneration += 1
        let generation = autocompleteGeneration
        let text = editor.string
        let length = (text as NSString).length
        defer { lastTypedLength = length }
        guard length > lastTypedLength, editor.selectedRange().location == length else { return }

        let homePath = FileManager.default.realHomeDirectory.path
        let expanded: String
        if text == "~" {
            expanded = homePath
        } else if text.hasPrefix("~/") {
            expanded = homePath + String(text.dropFirst(1))
        } else {
            expanded = text
        }
        guard let slash = expanded.lastIndex(of: "/") else { return }
        let directory = String(expanded[...slash])
        let prefix = String(expanded[expanded.index(after: slash)...])
        guard !prefix.isEmpty else { return }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let fm = FileManager()
            let names = ((try? fm.contentsOfDirectory(atPath: directory)) ?? [])
                .filter { !$0.hasPrefix(".") || prefix.hasPrefix(".") }
                .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            var foundRemainder: String?
            for name in names {
                guard let range = name.range(of: prefix, options: [.caseInsensitive, .anchored]) else { continue }
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: directory + name, isDirectory: &isDir), isDir.boolValue {
                    foundRemainder = String(name[range.upperBound...])
                    break
                }
            }
            guard let remainder = foundRemainder, !remainder.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self,
                      self.autocompleteGeneration == generation,
                      self.isEditingPath,
                      let editor = self.pathField.currentEditor() as? NSTextView,
                      editor.string == text,
                      editor.selectedRange() == NSRange(location: length, length: 0) else { return }
                editor.replaceCharacters(in: NSRange(location: length, length: 0), with: remainder)
                editor.setSelectedRange(NSRange(location: length, length: (remainder as NSString).length))
            }
        }
    }

    // MARK: Buttons and search

    @objc private func back() { delegate?.addressBarGoBack() }
    @objc private func forward() { delegate?.addressBarGoForward() }
    @objc private func up() { delegate?.addressBarGoUp() }
    @objc private func refresh() { delegate?.addressBarRefresh() }

    @objc private func searchChanged() {
        delegate?.addressBarSearch(searchField.stringValue)
    }

    func focusSearch() {
        window?.makeFirstResponder(searchField)
    }
}

/// The rounded glass address box. Clicking empty space in it switches to typing.
final class AddressBoxView: NSView {
    var onClick: (() -> Void)?
    var isEditing = false { didSet { needsDisplay = true } }
    var showsDualPaneFocus = false { didSet { if oldValue != showsDualPaneFocus { needsDisplay = true } } }

    override var wantsUpdateLayer: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.cornerRadius = ArborMetrics.barHeight / 2
        layer?.cornerCurve = .continuous
        layer?.borderWidth = 0.75
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.cornerRadius = bounds.height / 2
            layer?.cornerCurve = .continuous
            layer?.masksToBounds = true
            layer?.backgroundColor = ArborTheme.glassFill(for: effectiveAppearance, hovered: false, active: isEditing).cgColor
            if isEditing {
                layer?.borderColor = ArborTheme.glassBorder(for: effectiveAppearance, focused: true).cgColor
                layer?.borderWidth = 1.5
            } else if showsDualPaneFocus {
                layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.55).cgColor
                layer?.borderWidth = 1.25
            } else {
                layer?.borderColor = ArborTheme.glassBorder(for: effectiveAppearance, focused: false).cgColor
                layer?.borderWidth = 0.75
            }
        }
        CATransaction.commit()
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }
}

/// Breadcrumb trail: "This Mac › Macintosh HD › Users › you", each with a › menu of subfolders.
/// When space runs out, the leading segments collapse into a « menu, like Explorer.
final class BreadcrumbView: NSView {
    var onNavigate: ((Location) -> Void)?
    var menuProvider: ((Location) -> NSMenu)?
    var onClickEmpty: (() -> Void)?

    private var segments: [BreadcrumbSegment] = []
    private var segmentButtons: [NSButton] = []
    private var chevronButtons: [NSButton] = []
    private let iconView = NSImageView()
    private let overflowButton = NSButton()

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        iconView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(iconView)
        overflowButton.image = NSImage.symbol("chevron.left.2", size: 9, weight: .semibold)
        overflowButton.bezelStyle = .recessed
        overflowButton.showsBorderOnlyWhileMouseInside = true
        overflowButton.target = self
        overflowButton.action = #selector(showOverflow(_:))
        overflowButton.toolTip = String(localized: "Previous locations")
        overflowButton.setAccessibilityLabel(String(localized: "Previous locations"))
        addSubview(overflowButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func set(_ newSegments: [BreadcrumbSegment], icon: NSImage?) {
        segmentButtons.forEach { $0.removeFromSuperview() }
        chevronButtons.forEach { $0.removeFromSuperview() }
        segments = newSegments
        iconView.image = icon
        segmentButtons = newSegments.enumerated().map { index, segment in
            let button = NSButton(title: segment.title, target: self, action: #selector(segmentClicked(_:)))
            button.bezelStyle = .recessed
            button.showsBorderOnlyWhileMouseInside = true
            let isLast = index == newSegments.count - 1
            button.font = .systemFont(ofSize: isLast ? 13 : 12.5, weight: isLast ? .semibold : .regular)
            button.contentTintColor = isLast ? .labelColor : .secondaryLabelColor
            button.tag = index
            button.lineBreakMode = .byTruncatingMiddle
            button.setAccessibilityLabel(segment.title)
            addSubview(button)
            return button
        }
        chevronButtons = newSegments.enumerated().map { index, segment in
            let button = NSButton(image: NSImage.symbol("chevron.right", size: 8.5, weight: .semibold) ?? NSImage(), target: self, action: #selector(chevronClicked(_:)))
            button.bezelStyle = .recessed
            button.showsBorderOnlyWhileMouseInside = true
            button.contentTintColor = .tertiaryLabelColor
            button.tag = index
            button.toolTip = String(localized: "Show folders")
            button.setAccessibilityLabel(String(localized: "Show folders in \(segment.title)"))
            addSubview(button)
            return button
        }
        needsLayout = true
    }

    override func layout() {
        super.layout()
        let height = bounds.height
        let buttonHeight: CGFloat = 22
        let y = (height - buttonHeight) / 2
        iconView.frame = NSRect(x: 6, y: (height - 16) / 2, width: 16, height: 16)
        var x: CGFloat = 26

        let widths = segmentButtons.map { min($0.fittingSize.width, 260) }
        let chevronWidth: CGFloat = 16
        let overflowWidth: CGFloat = 24
        let available = max(0, bounds.width - x - 4)
        var first = 0
        func total(from start: Int) -> CGFloat {
            (start..<segments.count).reduce(0) { $0 + widths[$1] + chevronWidth }
        }
        while first < segments.count - 1, total(from: first) + (first > 0 ? overflowWidth : 0) > available {
            first += 1
        }

        overflowButton.isHidden = first == 0
        if first > 0 {
            overflowButton.frame = NSRect(x: x, y: y, width: overflowWidth - 2, height: buttonHeight)
            x += overflowWidth
        }
        for index in segments.indices {
            let visible = index >= first
            segmentButtons[index].isHidden = !visible
            chevronButtons[index].isHidden = !visible
            guard visible else { continue }
            let remaining = max(0, bounds.width - x - chevronWidth - 4)
            let width = min(widths[index], remaining)
            segmentButtons[index].frame = NSRect(x: x, y: y, width: width, height: buttonHeight)
            x += width
            chevronButtons[index].frame = NSRect(x: x, y: y, width: chevronWidth, height: buttonHeight)
            x += chevronWidth
        }
        overflowButton.tag = first
    }

    override func mouseDown(with event: NSEvent) {
        onClickEmpty?()
    }

    @objc private func segmentClicked(_ sender: NSButton) {
        guard segments.indices.contains(sender.tag) else { return }
        onNavigate?(segments[sender.tag].location)
    }

    @objc private func chevronClicked(_ sender: NSButton) {
        guard segments.indices.contains(sender.tag), let menu = menuProvider?(segments[sender.tag].location) else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    @objc private func showOverflow(_ sender: NSButton) {
        let menu = NSMenu()
        for index in (0..<sender.tag).reversed() {
            let segment = segments[index]
            let item = NSMenuItem(title: segment.title, action: #selector(overflowItemChosen(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index
            item.image = Breadcrumbs.icon(for: segment.location)?.menuSized
            menu.addItem(item)
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY + 4), in: sender)
    }

    @objc private func overflowItemChosen(_ sender: NSMenuItem) {
        guard segments.indices.contains(sender.tag) else { return }
        onNavigate?(segments[sender.tag].location)
    }
}
