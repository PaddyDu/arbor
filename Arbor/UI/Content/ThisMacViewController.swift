import AppKit

protocol ThisMacDelegate: AnyObject {
    func thisMac(_ controller: ThisMacViewController, open url: URL)
    func thisMac(_ controller: ThisMacViewController, openInNewTab url: URL)
    func thisMac(_ controller: ThisMacViewController, menuFor url: URL?, isVolume: Bool) -> NSMenu?
    func thisMacSelectionDidChange(_ controller: ThisMacViewController)
    func thisMacDidTypeSelect(_ controller: ThisMacViewController)
}

/// Explorer's "This PC": user folders plus "Devices and drives" with free-space bars.
final class ThisMacViewController: NSViewController {
    weak var delegate: ThisMacDelegate?
    private let stack = NSStackView()
    private(set) var tiles: [TileView] = []
    private var documentView: ThisMacDocumentView?
    private(set) var selectedURL: URL?
    private let pointToSelect = PointToSelect()
    private var typedPrefix = ""
    private var lastTypedAt = Date.distantPast

    var itemCount: Int { tiles.count }

    var selectedItem: FileItem? { selectedURL.flatMap(FileItem.init(url:)) }

    override func loadView() {
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 12, left: 14, bottom: 18, right: 14)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let document = ThisMacDocumentView()
        document.translatesAutoresizingMaskIntoConstraints = false
        document.addSubview(stack)
        document.onBackgroundClick = { [weak self] in
            self?.focusContent()
            self?.select(nil)
        }
        document.onKeyDown = { [weak self] event in
            self?.handleKeyDown(event) ?? false
        }
        documentView = document

        let scroll = ExplorerScrollView(frame: NSRect(x: 0, y: 0, width: 700, height: 500))
        scroll.documentView = document
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = ArborTheme.contentCanvasColor(for: scroll.effectiveAppearance)
        NSLayoutConstraint.activate([
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.trailingAnchor.constraint(equalTo: scroll.contentView.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            stack.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            stack.topAnchor.constraint(equalTo: document.topAnchor),
            stack.bottomAnchor.constraint(equalTo: document.bottomAnchor),
        ])
        view = scroll
    }

    func reload() {
        _ = view
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        tiles = []

        let fm = FileManager.default
        let folderDirs: [FileManager.SearchPathDirectory] = [.desktopDirectory, .documentDirectory, .downloadsDirectory, .musicDirectory, .picturesDirectory, .moviesDirectory]
        var folders = folderDirs.compactMap { fm.userFolderURL($0)?.normalizedFolder }
        folders.insert(fm.realHomeDirectory.normalizedFolder, at: 0)
        if let apps = fm.urls(for: .applicationDirectory, in: .localDomainMask).first { folders.append(apps.normalizedFolder) }
        let folderTiles = folders.filter { fm.fileExists(atPath: $0.path) }.map { url in
            TileView(url: url, title: Location.displayName(of: url), subtitle: nil, volume: nil)
        }
        addSection(String(localized: "Folders (\(folderTiles.count))"), tiles: folderTiles, tileSize: NSSize(width: Self.columnWidth, height: 58))

        let volumes = VolumeService.visibleVolumes()
        func driveTile(_ volume: VolumeInfo) -> TileView {
            TileView(
                url: volume.url,
                title: volume.name,
                subtitle: String(localized: "\(Format.bytes(volume.availableCapacity)) free of \(Format.bytes(volume.totalCapacity))"),
                volume: volume
            )
        }
        let driveTiles = volumes.filter { !$0.isNetwork }.map(driveTile)
        addSection(String(localized: "Devices and drives (\(driveTiles.count))"), tiles: driveTiles, tileSize: NSSize(width: Self.columnWidth, height: 68))

        // Explorer's "Network locations": connected network volumes, plus mapped servers that aren't connected yet.
        var networkTiles = volumes.filter(\.isNetwork).map(driveTile)
        for location in NetworkLocations.saved {
            guard let url = location.url, NetworkLocations.mountedURL(for: url) == nil else { continue }
            networkTiles.append(TileView(url: url, title: location.displayName, subtitle: String(localized: "Disconnected"), volume: nil, icon: NSImage(named: NSImage.networkName)))
        }
        if !networkTiles.isEmpty {
            addSection(String(localized: "Network locations (\(networkTiles.count))"), tiles: networkTiles, tileSize: NSSize(width: Self.columnWidth, height: 68))
        }

        let favorites = Preferences.shared.favoriteFiles
        if !favorites.isEmpty {
            let favTiles = favorites.map { url in
                TileView(url: url, title: Location.displayName(of: url), subtitle: nil, volume: nil)
            }
            addSection(String(localized: "Starred (\(favTiles.count))"), tiles: favTiles, tileSize: NSSize(width: Self.columnWidth, height: 58))
        }

        if let selectedURL, !tiles.contains(where: { Self.same($0.url, selectedURL) }) {
            self.selectedURL = nil
            delegate?.thisMacSelectionDidChange(self)
        }
        for tile in tiles { tile.isSelected = selectedURL.map { Self.same(tile.url, $0) } ?? false }
    }

    /// Both sections share one column width so folders and drives line up in the same columns.
    static let columnWidth: CGFloat = 236

    private func addSection(_ title: String, tiles sectionTiles: [TileView], tileSize: NSSize) {
        // Indent the header so it starts where the tile icons start.
        let header = NSTextField.label(title, size: 13, weight: .semibold, color: .secondaryLabelColor)
        let headerRow = NSView()
        headerRow.translatesAutoresizingMaskIntoConstraints = false
        headerRow.addSubview(header)
        NSLayoutConstraint.activate([
            header.leadingAnchor.constraint(equalTo: headerRow.leadingAnchor, constant: TileView.iconInset),
            header.trailingAnchor.constraint(lessThanOrEqualTo: headerRow.trailingAnchor),
            header.topAnchor.constraint(equalTo: headerRow.topAnchor, constant: 6),
            header.bottomAnchor.constraint(equalTo: headerRow.bottomAnchor),
        ])
        stack.addArrangedSubview(headerRow)
        let flow = FlowView()
        flow.tileSize = tileSize
        for tile in sectionTiles {
            tile.onClick = { [weak self, weak tile] event in
                guard let self, let tile else { return }
                self.focusContent()
                self.select(tile.url)
                let singleClick = Preferences.shared[.singleClickToOpen]
                let plain = event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty
                if (singleClick && plain && event.clickCount == 1) || (!singleClick && event.clickCount == 2) {
                    self.delegate?.thisMac(self, open: tile.url)
                }
            }
            tile.onMiddleClick = { [weak self, weak tile] in
                guard let self, let tile else { return }
                self.delegate?.thisMac(self, openInNewTab: tile.url)
            }
            tile.onActivate = { [weak self, weak tile] in
                guard let self, let tile else { return }
                self.focusContent()
                self.select(tile.url)
                self.delegate?.thisMac(self, open: tile.url)
            }
            tile.onHoverChange = { [weak self, weak tile] hovered in
                guard let self, let tile else { return }
                guard hovered, Preferences.shared[.singleClickToOpen] else {
                    self.pointToSelect.cancel()
                    return
                }
                self.pointToSelect.schedule { [weak self, weak tile] in
                    guard let self, let tile, tile.isMouseHovered else { return }
                    self.select(tile.url)
                }
            }
            tile.menuProvider = { [weak self, weak tile] in
                guard let self, let tile else { return nil }
                self.focusContent()
                self.select(tile.url)
                return self.delegate?.thisMac(self, menuFor: tile.url, isVolume: tile.volume != nil)
            }
            tile.frame = NSRect(origin: .zero, size: tileSize)
            flow.addSubview(tile)
        }
        stack.addArrangedSubview(flow)
        flow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -28).isActive = true
        stack.setCustomSpacing(14, after: flow)
        tiles += sectionTiles
    }

    /// File URLs compare by path; server URLs (smb://…) by address.
    static func same(_ a: URL, _ b: URL) -> Bool {
        a.isFileURL && b.isFileURL ? a.isSameItem(as: b) : a.absoluteString == b.absoluteString
    }

    func select(_ url: URL?, scroll: Bool = false) {
        selectedURL = url
        for tile in tiles {
            let match = url.map { Self.same(tile.url, $0) } ?? false
            tile.isSelected = match
            if scroll, match, let documentView {
                let rect = tile.convert(tile.bounds, to: documentView)
                documentView.scrollToVisible(rect.insetBy(dx: 0, dy: -8))
            }
        }
        delegate?.thisMacSelectionDidChange(self)
    }

    func focusContent() {
        _ = view
        if let documentView {
            view.window?.makeFirstResponder(documentView)
        }
    }

    func openSelection() {
        guard let selectedURL else { return }
        delegate?.thisMac(self, open: selectedURL)
    }

    func handleKeyDown(_ event: NSEvent) -> Bool {
        guard !tiles.isEmpty else { return false }
        let flags = event.modifierFlags.intersection([.command, .option, .control])
        guard flags.isEmpty else { return false }

        switch event.keyCode {
        case KeyCode.home:
            select(tiles.first?.url, scroll: true)
            return true
        case KeyCode.end:
            select(tiles.last?.url, scroll: true)
            return true
        case KeyCode.left, KeyCode.right, KeyCode.up, KeyCode.down:
            guard let currentIndex = selectedURL.flatMap({ cur in tiles.firstIndex { Self.same($0.url, cur) } }) else {
                select(tiles.first?.url, scroll: true)
                return true
            }
            if event.keyCode == KeyCode.left {
                select(tiles[max(0, currentIndex - 1)].url, scroll: true)
                return true
            }
            if event.keyCode == KeyCode.right {
                select(tiles[min(tiles.count - 1, currentIndex + 1)].url, scroll: true)
                return true
            }
            guard let doc = documentView else { return false }
            doc.layoutSubtreeIfNeeded()
            let rects = tiles.map { $0.convert($0.bounds, to: doc) }
            let curRect = rects[currentIndex]
            if event.keyCode == KeyCode.down {
                let below = rects.enumerated().filter { $0.element.midY > curRect.maxY - 4 }
                if let nearestY = below.map(\.element.minY).min() {
                    let rowBand = below.filter { $0.element.minY <= nearestY + 20 }
                    if let best = rowBand.min(by: { abs($0.element.midX - curRect.midX) < abs($1.element.midX - curRect.midX) }) {
                        select(tiles[best.offset].url, scroll: true)
                    }
                }
            } else {
                let above = rects.enumerated().filter { $0.element.midY < curRect.minY + 4 }
                if let nearestY = above.map(\.element.maxY).max() {
                    let rowBand = above.filter { $0.element.maxY >= nearestY - 20 }
                    if let best = rowBand.min(by: { abs($0.element.midX - curRect.midX) < abs($1.element.midX - curRect.midX) }) {
                        select(tiles[best.offset].url, scroll: true)
                    }
                }
            }
            return true
        default:
            if Date().timeIntervalSince(lastTypedAt) > 1 { typedPrefix = "" }
            if let characters = event.characters, let scalar = characters.unicodeScalars.first,
               CharacterSet.alphanumerics.union(.punctuationCharacters).contains(scalar) || (scalar == " " && !typedPrefix.isEmpty) {
                typedPrefix += characters
                lastTypedAt = Date()
                let lower = typedPrefix.lowercased()
                if let match = tiles.first(where: { $0.titleText.lowercased().hasPrefix(lower) }) {
                    select(match.url, scroll: true)
                    delegate?.thisMacDidTypeSelect(self)
                }
                return true
            }
            return false
        }
    }
}

private final class ThisMacDocumentView: FlippedView {
    var onKeyDown: ((NSEvent) -> Bool)?
    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if onKeyDown?(event) != true {
            super.keyDown(with: event)
        }
    }
}

class FlippedView: NSView {
    var onBackgroundClick: (() -> Void)?
    override var isFlipped: Bool { true }
    override func mouseDown(with event: NSEvent) { onBackgroundClick?() }
}

/// Lays out fixed-size tiles left to right, wrapping into rows.
final class FlowView: NSView {
    var tileSize = NSSize(width: 230, height: 58)
    var spacing: CGFloat = 8
    private lazy var heightConstraint: NSLayoutConstraint = {
        let constraint = heightAnchor.constraint(equalToConstant: tileSize.height)
        constraint.isActive = true
        return constraint
    }()

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        var x: CGFloat = 0
        var y: CGFloat = 0
        for view in subviews {
            if x > 0, x + tileSize.width > bounds.width {
                x = 0
                y += tileSize.height + spacing
            }
            view.frame = NSRect(origin: NSPoint(x: x, y: y), size: tileSize)
            x += tileSize.width + spacing
        }
        let height = subviews.isEmpty ? 0 : y + tileSize.height
        if heightConstraint.constant != height { heightConstraint.constant = height }
        super.layout()
    }
}

/// A folder or drive tile on the This Mac page.
final class TileView: NSView {
    static let iconInset: CGFloat = 10
    static let iconSize: CGFloat = 48
    let url: URL
    let titleText: String
    private let subtitleText: String?
    let volume: VolumeInfo?
    private let titleLabel: NSTextField
    var onClick: ((NSEvent) -> Void)?
    var onMiddleClick: (() -> Void)?
    var onActivate: (() -> Void)?
    var onHoverChange: ((Bool) -> Void)?
    var menuProvider: (() -> NSMenu?)?
    var isSelected = false { didSet { needsDisplay = true } }
    private var isHovered = false {
        didSet {
            guard oldValue != isHovered else { return }
            updateTitleStyle()
            needsDisplay = true
            onHoverChange?(isHovered)
        }
    }
    var isMouseHovered: Bool { isHovered }
    private var hoverArea: NSTrackingArea?

    init(url: URL, title: String, subtitle: String?, volume: VolumeInfo?, icon customIcon: NSImage? = nil) {
        self.url = url
        self.titleText = title
        self.subtitleText = subtitle
        self.volume = volume
        self.titleLabel = NSTextField.label(title, size: 13)
        let initialSize = NSSize(
            width: ThisMacViewController.columnWidth,
            height: (volume != nil || subtitle != nil) ? 68 : 58
        )
        super.init(frame: NSRect(origin: .zero, size: initialSize))
        let icon = NSImageView(image: customIcon ?? IconCache.icon(for: url))
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        addSubview(icon)
        addSubview(titleLabel)
        var constraints = [
            icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: Self.iconInset),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: Self.iconSize),
            icon.heightAnchor.constraint(equalToConstant: Self.iconSize),
            titleLabel.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 12),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
        ]
        if volume != nil || subtitle != nil {
            let bar = CapacityBar(fraction: volume?.usedFraction ?? 0)
            bar.isHidden = volume == nil  // a disconnected server has no capacity to show
            let detail = NSTextField.label(subtitle ?? "", size: 11, color: .secondaryLabelColor)
            addSubview(bar)
            addSubview(detail)
            constraints += [
                titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 11),
                bar.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                bar.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -16),
                bar.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 5),
                bar.heightAnchor.constraint(equalToConstant: 12),
                detail.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
                detail.topAnchor.constraint(equalTo: bar.bottomAnchor, constant: 3),
                detail.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8),
            ]
        } else {
            constraints.append(titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor))
        }
        NSLayoutConstraint.activate(constraints)
        updateTitleStyle()
        if Preferences.shared[.popUpDescriptions] { toolTip = url.isFileURL ? url.path : url.absoluteString }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func updateTitleStyle() {
        let underline = DisplayOptions.current.underlines(hovered: isHovered)
        titleLabel.attributedStringValue = itemTitle(titleText, underline: underline, font: .systemFont(ofSize: 13))
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .button }
    override func accessibilityLabel() -> String? {
        if let subtitleText, !subtitleText.isEmpty {
            return "\(titleText), \(subtitleText)"
        }
        return titleText
    }
    override func accessibilityPerformPress() -> Bool {
        onActivate?()
        return true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }
    override func mouseDown(with event: NSEvent) { onClick?(event) }
    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 {
            onMiddleClick?()
            return
        }
        super.otherMouseUp(with: event)
    }
    override func menu(for event: NSEvent) -> NSMenu? { menuProvider?() }

    override func draw(_ dirtyRect: NSRect) {
        guard isSelected || isHovered else { return }
        let r: CGFloat = 10
        let color = isSelected
            ? NSColor.controlAccentColor.withAlphaComponent(0.20)
            : ArborTheme.sidebarHoverFill(for: effectiveAppearance)
        color.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r).fill()
        if isSelected {
            NSColor.controlAccentColor.withAlphaComponent(0.48).setStroke()
            let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: r, yRadius: r)
            border.lineWidth = 1
            border.stroke()
        }
    }
}

/// The used-space bar under each drive (turns red when nearly full, like Explorer).
final class CapacityBar: NSView {
    private let fraction: Double

    init(fraction: Double) {
        self.fraction = min(max(fraction, 0), 1)
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .levelIndicator }
    override func accessibilityValue() -> Any? { Int((fraction * 100).rounded()) }

    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.height / 2
        let track = NSBezierPath(roundedRect: bounds, xRadius: r, yRadius: r)
        NSColor.quaternaryLabelColor.setFill()
        track.fill()
        let fillWidth = max(fraction > 0 ? 4 : 0, bounds.width * fraction)
        let fillRect = NSRect(x: 0, y: 0, width: min(bounds.width, fillWidth), height: bounds.height)
        NSGraphicsContext.saveGraphicsState()
        track.addClip()
        (fraction > 0.9 ? NSColor.systemRed : NSColor.controlAccentColor).setFill()
        NSBezierPath(roundedRect: fillRect, xRadius: r, yRadius: r).fill()
        NSGraphicsContext.restoreGraphicsState()
        NSColor.separatorColor.withAlphaComponent(0.45).setStroke()
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: r, yRadius: r)
        border.lineWidth = 0.75
        border.stroke()
    }
}
