import AppKit
import UniformTypeIdentifiers

extension NSImage {
    /// A 16 pt copy for menus (never resize a shared cached image in place).
    var menuSized: NSImage {
        let copy = (self.copy() as? NSImage) ?? self
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    static func symbol(_ name: String, size: CGFloat? = nil, weight: NSFont.Weight = .regular) -> NSImage? {
        let image = NSImage(systemSymbolName: name, accessibilityDescription: nil)
        guard let size else { return image }
        return image?.withSymbolConfiguration(.init(pointSize: size, weight: weight))
    }
}

extension NSTextField {
    static func label(_ text: String = "", size: CGFloat = NSFont.systemFontSize, weight: NSFont.Weight = .regular, color: NSColor = .labelColor) -> NSTextField {
        let field = NSTextField(labelWithString: text)
        field.font = .systemFont(ofSize: size, weight: weight)
        field.textColor = color
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        return field
    }
}

/// A view that paints the active appearance's window background (keeps Light/Dark mode crisp).
final class WindowBackgroundView: NSView {
    override var wantsUpdateLayer: Bool { true }
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
    }
}

/// A label that lets clicks fall through to whatever is underneath.
final class PassthroughLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

/// Shared visual geometry tokens so every control, selection pill, and thumbnail uses a unified Finder-inspired rhythm.
enum ArborMetrics {
    static let selectionCornerRadius: CGFloat = 7
    static let sidebarSelectionCornerRadius: CGFloat = 9
    static let thumbnailCornerRadius: CGFloat = 7
    static let barHeight: CGFloat = 30
}

/// Appearance-aware surface, glass capsule, hairline, and sidebar selection tokens.
enum ArborTheme {
    static func isDark(_ appearance: NSAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    static func contentCanvasColor(for appearance: NSAppearance) -> NSColor {
        isDark(appearance) ? NSColor(calibratedWhite: 0.118, alpha: 1) : .controlBackgroundColor
    }

    static func chromeSurfaceColor(for appearance: NSAppearance) -> NSColor {
        isDark(appearance) ? NSColor(calibratedWhite: 0.135, alpha: 1) : NSColor(calibratedWhite: 0.975, alpha: 1)
    }

    static func glassFill(for appearance: NSAppearance, hovered: Bool, active: Bool) -> NSColor {
        if isDark(appearance) {
            return NSColor(white: 1, alpha: active ? 0.16 : hovered ? 0.12 : 0.065)
        }
        return NSColor(white: 0, alpha: active ? 0.10 : hovered ? 0.075 : 0.042)
    }

    static func glassBorder(for appearance: NSAppearance, focused: Bool) -> NSColor {
        if focused { return NSColor.controlAccentColor.withAlphaComponent(0.85) }
        return isDark(appearance) ? NSColor(white: 1, alpha: 0.11) : NSColor(white: 0, alpha: 0.09)
    }

    static func hairlineColor(for appearance: NSAppearance) -> NSColor {
        isDark(appearance) ? NSColor(white: 1, alpha: 0.09) : NSColor(white: 0, alpha: 0.08)
    }

    static func sidebarSelectionFill(for appearance: NSAppearance, emphasized: Bool) -> NSColor {
        if isDark(appearance) {
            return NSColor(white: 1, alpha: emphasized ? 0.13 : 0.075)
        }
        return NSColor(white: 0, alpha: emphasized ? 0.085 : 0.045)
    }

    static func sidebarHoverFill(for appearance: NSAppearance) -> NSColor {
        isDark(appearance) ? NSColor(white: 1, alpha: 0.055) : NSColor(white: 0, alpha: 0.038)
    }
}

/// 1pt theme-aware divider line that adapts smoothly to Light & Dark Mode.
final class HairlineView: NSView {
    enum Orientation { case horizontal, vertical }
    override var wantsUpdateLayer: Bool { true }

    init(orientation: Orientation = .horizontal) {
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        translatesAutoresizingMaskIntoConstraints = false
        switch orientation {
        case .horizontal:
            heightAnchor.constraint(equalToConstant: 1).isActive = true
        case .vertical:
            widthAnchor.constraint(equalToConstant: 1).isActive = true
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = ArborTheme.hairlineColor(for: effectiveAppearance).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// Top window chrome surface allowing window drag from empty space.
final class ChromeBarBackgroundView: NSView {
    override var wantsUpdateLayer: Bool { true }
    override var mouseDownCanMoveWindow: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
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
}

/// Main file canvas background (#1E1E1E in Dark Mode, crisp white in Light Mode).
final class ContentCanvasView: NSView {
    override var wantsUpdateLayer: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = ArborTheme.contentCanvasColor(for: effectiveAppearance).cgColor
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// Frosted glass capsule container for joined toolbar pills and the search field.
final class GlassCapsuleContainer: NSView {
    var cornerRadiusOverride: CGFloat? { didSet { needsDisplay = true } }
    var isFocused = false { didSet { if oldValue != isFocused { needsDisplay = true } } }
    var onClick: (() -> Void)?

    override var wantsUpdateLayer: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func mouseDown(with event: NSEvent) {
        if let onClick {
            onClick()
        } else {
            super.mouseDown(with: event)
        }
    }

    override func layout() {
        super.layout()
        needsDisplay = true
    }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.cornerRadius = cornerRadiusOverride ?? (bounds.height / 2)
            layer?.cornerCurve = .continuous
            layer?.masksToBounds = true
            layer?.backgroundColor = ArborTheme.glassFill(for: effectiveAppearance, hovered: false, active: false).cgColor
            layer?.borderColor = ArborTheme.glassBorder(for: effectiveAppearance, focused: isFocused).cgColor
            layer?.borderWidth = isFocused ? 1.5 : 0.75
        }
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// A flat Finder-inspired toolbar button with translucent hover and active pill states.
final class HoverButton: NSButton {
    enum PillStyle { case subtle, accent, segmented }

    var pillStyle: PillStyle = .subtle { didSet { needsDisplay = true } }
    private var isHovered = false { didSet { if oldValue != isHovered { needsDisplay = true } } }
    private var isPressed = false { didSet { if oldValue != isPressed { needsDisplay = true } } }
    private var hoverArea: NSTrackingArea?

    override var wantsUpdateLayer: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override var state: NSControl.StateValue {
        didSet { needsDisplay = true }
    }

    override var isEnabled: Bool {
        didSet { needsDisplay = true }
    }

    convenience init(
        symbol: String,
        title: String? = nil,
        toolTip: String,
        target: AnyObject?,
        action: Selector?,
        pillStyle: PillStyle = .subtle,
        height: CGFloat = 28
    ) {
        self.init(frame: .zero)
        self.pillStyle = pillStyle
        self.image = symbol.isEmpty ? nil : NSImage.symbol(symbol, size: 13.5, weight: .medium)
        self.title = title ?? ""
        if self.image == nil {
            self.imagePosition = .noImage
        } else {
            self.imagePosition = title == nil ? .imageOnly : .imageLeading
        }
        self.imageHugsTitle = true
        self.isBordered = false
        self.bezelStyle = .regularSquare
        self.setButtonType(.momentaryChange)
        self.wantsLayer = true
        self.layerContentsRedrawPolicy = .onSetNeedsDisplay
        self.toolTip = toolTip
        self.setAccessibilityLabel(title ?? Self.cleanAccessibilityLabel(from: toolTip))
        self.setAccessibilityHelp(toolTip)
        self.target = target
        self.action = action
        self.font = .systemFont(ofSize: 12.5, weight: pillStyle == .accent ? .medium : .regular)
        self.translatesAutoresizingMaskIntoConstraints = false
        if title == nil {
            widthAnchor.constraint(greaterThanOrEqualToConstant: height).isActive = true
        }
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    private static func cleanAccessibilityLabel(from toolTip: String) -> String {
        if let paren = toolTip.range(of: " (", options: .backwards), toolTip.hasSuffix(")") {
            let trimmed = String(toolTip[..<paren.lowerBound]).trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty { return trimmed }
        }
        return toolTip
    }

    override var intrinsicContentSize: NSSize {
        var size = super.intrinsicContentSize
        if !title.isEmpty {
            size.width += 14
        } else if size.width != NSView.noIntrinsicMetric {
            size.width = max(size.width + 8, 28)
        }
        return size
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        isHovered = true
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        isHovered = false
        isPressed = false
    }

    override func mouseDown(with event: NSEvent) {
        guard isEnabled else { return }
        isPressed = true
        super.mouseDown(with: event)
        isPressed = false
        refreshHoverFromPointer()
    }

    override func rightMouseDown(with event: NSEvent) {
        super.rightMouseDown(with: event)
        refreshHoverFromPointer()
    }

    private func refreshHoverFromPointer() {
        guard let window else {
            isHovered = false
            return
        }
        let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
        isHovered = bounds.contains(point)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func updateLayer() {
        alphaValue = isEnabled ? 1.0 : 0.38
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = ArborTheme.isDark(effectiveAppearance)
            switch pillStyle {
            case .accent:
                layer?.cornerRadius = bounds.height / 2
                layer?.cornerCurve = .continuous
                layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(isPressed ? 0.28 : isHovered ? 0.21 : 0.14).cgColor
                layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.38 : 0.26).cgColor
                layer?.borderWidth = 0.75
            case .segmented:
                layer?.cornerRadius = max(4, (bounds.height - 4) / 2)
                layer?.cornerCurve = .continuous
                layer?.borderWidth = 0
                layer?.borderColor = nil
                if isEnabled && (isHovered || isPressed) {
                    layer?.backgroundColor = ArborTheme.glassFill(for: effectiveAppearance, hovered: isHovered, active: isPressed).cgColor
                } else {
                    layer?.backgroundColor = NSColor.clear.cgColor
                }
            case .subtle:
                layer?.cornerRadius = 7
                layer?.cornerCurve = .continuous
                if state == .on {
                    layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.22 : 0.14).cgColor
                    layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(isDark ? 0.34 : 0.24).cgColor
                    layer?.borderWidth = 0.75
                } else if isEnabled && (isHovered || isPressed) {
                    layer?.backgroundColor = ArborTheme.glassFill(for: effectiveAppearance, hovered: isHovered, active: isPressed).cgColor
                    layer?.borderColor = nil
                    layer?.borderWidth = 0
                } else {
                    layer?.backgroundColor = NSColor.clear.cgColor
                    layer?.borderColor = nil
                    layer?.borderWidth = 0
                }
            }
        }
    }

    func popUp(_ menu: NSMenu) {
        let y = isFlipped ? bounds.maxY + 4 : -4
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: self)
        refreshHoverFromPointer()
    }
}

/// Crisp native AppKit tab strip that renders cleanly across macOS 14–26 (Light & Dark Mode)
/// without macOS 26 Liquid Glass black-bar artifacts on NSTabView/NSSegmentedControl.
final class ArborTabControl: NSView {
    var onSelect: ((Int) -> Void)?
    private(set) var selectedIndex: Int = 0
    private var titles: [String] = []
    private var buttons: [TabSegmentButton] = []
    private let stack = NSStackView()

    init(titles: [String]) {
        self.titles = titles
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        wantsLayer = true
        stack.orientation = .horizontal
        stack.distribution = .fillEqually
        stack.spacing = 2
        stack.edgeInsets = NSEdgeInsets(top: 2, left: 2, bottom: 2, right: 2)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(equalToConstant: 28),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor),
            stack.topAnchor.constraint(equalTo: topAnchor),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
        for (index, title) in titles.enumerated() {
            let btn = TabSegmentButton(title: title, tag: index, target: self, action: #selector(segmentClicked(_:)))
            buttons.append(btn)
            stack.addArrangedSubview(btn)
        }
        setAccessibilityElement(true)
        setAccessibilityRole(.tabGroup)
        select(index: 0, notify: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func select(index: Int, notify: Bool = false) {
        guard buttons.indices.contains(index) else { return }
        selectedIndex = index
        for (i, btn) in buttons.enumerated() {
            btn.isSelectedSegment = (i == index)
            btn.setAccessibilityValue(i == index)
        }
        if notify { onSelect?(index) }
    }

    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            layer?.cornerRadius = 8
            layer?.cornerCurve = .continuous
            layer?.backgroundColor = (isDark ? NSColor(white: 1, alpha: 0.08) : NSColor(white: 0, alpha: 0.06)).cgColor
            layer?.borderColor = (isDark ? NSColor(white: 1, alpha: 0.12) : NSColor(white: 0, alpha: 0.08)).cgColor
            layer?.borderWidth = 0.75
        }
    }

    @objc private func segmentClicked(_ sender: NSButton) {
        select(index: sender.tag, notify: true)
    }

    private final class TabSegmentButton: NSButton {
        var isSelectedSegment = false { didSet { updateAppearance() } }
        private var isHovered = false { didSet { updateAppearance() } }
        private var hoverArea: NSTrackingArea?

        init(title: String, tag: Int, target: AnyObject, action: Selector) {
            super.init(frame: .zero)
            self.title = title
            self.tag = tag
            self.target = target
            self.action = action
            isBordered = false
            setButtonType(.momentaryChange)
            setAccessibilityRole(.radioButton)
            setAccessibilityLabel(title)
            wantsLayer = true
            font = .systemFont(ofSize: 12.5, weight: .medium)
            translatesAutoresizingMaskIntoConstraints = false
            widthAnchor.constraint(greaterThanOrEqualToConstant: 82).isActive = true
            heightAnchor.constraint(equalToConstant: 24).isActive = true
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            if let hoverArea { removeTrackingArea(hoverArea) }
            let area = NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self)
            addTrackingArea(area)
            hoverArea = area
        }

        override func mouseEntered(with event: NSEvent) { isHovered = true }
        override func mouseExited(with event: NSEvent) { isHovered = false }

        override func viewDidChangeEffectiveAppearance() {
            super.viewDidChangeEffectiveAppearance()
            updateAppearance()
        }

        private func updateAppearance() {
            effectiveAppearance.performAsCurrentDrawingAppearance {
                let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                layer?.cornerRadius = 6
                layer?.cornerCurve = .continuous
                if isSelectedSegment {
                    layer?.backgroundColor = (isDark ? NSColor(white: 0.28, alpha: 1) : NSColor.white).cgColor
                    layer?.borderColor = (isDark ? NSColor(white: 1, alpha: 0.14) : NSColor(white: 0, alpha: 0.10)).cgColor
                    layer?.borderWidth = 0.75
                    contentTintColor = .labelColor
                    attributedTitle = NSAttributedString(string: title, attributes: [
                        .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold),
                        .foregroundColor: NSColor.labelColor,
                    ])
                } else {
                    layer?.backgroundColor = isHovered ? (isDark ? NSColor(white: 1, alpha: 0.05) : NSColor(white: 0, alpha: 0.04)).cgColor : NSColor.clear.cgColor
                    layer?.borderColor = NSColor.clear.cgColor
                    layer?.borderWidth = 0
                    attributedTitle = NSAttributedString(string: title, attributes: [
                        .font: NSFont.systemFont(ofSize: 12.5, weight: .regular),
                        .foregroundColor: NSColor.secondaryLabelColor,
                    ])
                }
            }
        }
    }
}

/// Explorer's 16 pt key codes we route by hand.
enum KeyCode {
    static let returnKey: UInt16 = 36
    static let enter: UInt16 = 76
    static let backspace: UInt16 = 51
    static let forwardDelete: UInt16 = 117
    static let space: UInt16 = 49
    static let escape: UInt16 = 53
    static let left: UInt16 = 123
    static let right: UInt16 = 124
    static let down: UInt16 = 125
    static let up: UInt16 = 126
    static let home: UInt16 = 115
    static let end: UInt16 = 119
    static let f2: UInt16 = 120
    static let f3: UInt16 = 99
    static let f4: UInt16 = 118
    static let f5: UInt16 = 96
    static let f6: UInt16 = 97
    static let d: UInt16 = 2
    static let x: UInt16 = 7
    static let c: UInt16 = 8
    static let v: UInt16 = 9
    static let n: UInt16 = 45
    static let p: UInt16 = 35
    static let equal: UInt16 = 24
    static let minus: UInt16 = 27
    static let numpadPlus: UInt16 = 69
    static let numpadMinus: UInt16 = 78
    /// Number row 1…8.
    static let digits: [UInt16] = [18, 19, 20, 21, 23, 22, 26, 28]
}

func functionKey(_ code: Int) -> String {
    String(Character(UnicodeScalar(UInt16(code))!))
}

/// File promise provider enabling drag-out extraction from browsed `.zip`/`.7z`/`.tar` archives to Arbor or Finder.
final class ArchiveDragPromiseProvider: NSFilePromiseProvider {
    let entryURLString: String
    private let strongDelegate: ArchivePromiseDelegate

    init(fileType: String, delegate: ArchivePromiseDelegate, entryURL: URL) {
        self.entryURLString = entryURL.absoluteString
        self.strongDelegate = delegate
        super.init()
        self.fileType = fileType
        self.delegate = delegate
    }

    override func writableTypes(for pasteboard: NSPasteboard) -> [NSPasteboard.PasteboardType] {
        super.writableTypes(for: pasteboard) + [DragDrop.archiveEntryPasteboardType]
    }

    override func pasteboardPropertyList(forType type: NSPasteboard.PasteboardType) -> Any? {
        if type == DragDrop.archiveEntryPasteboardType {
            return entryURLString
        }
        return super.pasteboardPropertyList(forType: type)
    }

    static func make(for item: FileItem) -> NSPasteboardWriting? {
        guard item.isArchiveEntry, let parsed = ArchiveService.parseEntryURL(item.url) else { return nil }
        let uti = (item.isFolder ? UTType.folder : (item.contentType ?? .data)).identifier
        let handler = ArchivePromiseDelegate(archive: parsed.archive, innerPath: parsed.innerPath, isDirectory: parsed.isDirectory)
        return ArchiveDragPromiseProvider(fileType: uti, delegate: handler, entryURL: item.url)
    }
}

final class ArchivePromiseDelegate: NSObject, NSFilePromiseProviderDelegate {
    private static let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "io.github.iebb.arbor.archive-promises"
        q.maxConcurrentOperationCount = 2
        q.qualityOfService = .userInitiated
        return q
    }()

    let archive: URL
    let innerPath: String
    let isDirectory: Bool

    init(archive: URL, innerPath: String, isDirectory: Bool) {
        self.archive = archive
        self.innerPath = innerPath
        self.isDirectory = isDirectory
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        let name = (innerPath as NSString).lastPathComponent
        return name.isEmpty ? "Extracted" : name
    }

    func operationQueue(for filePromiseProvider: NSFilePromiseProvider) -> OperationQueue {
        Self.queue
    }

    func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void) {
        let fm = FileManager()
        let tempDir = fm.temporaryDirectory.appendingPathComponent("arbor-promise-\(UUID().uuidString)", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }
        do {
            let extracted = try ArchiveService.extractSingleEntry(
                archive: archive,
                innerPath: innerPath,
                to: tempDir,
                isDirectory: isDirectory
            )
            if fm.fileExists(atPath: url.path) {
                try fm.removeItem(at: url)
            }
            try fm.moveItem(at: extracted, to: url)
            completionHandler(nil)
        } catch {
            completionHandler(error)
        }
    }
}

/// Shared drag-and-drop rules: same drive moves, other drive copies; ⌥ forces copy, ⌘ forces move.
enum DragDrop {
    static let archiveEntryPasteboardType = NSPasteboard.PasteboardType("io.github.iebb.arbor.archive-entry")

    static func archiveEntries(from info: NSDraggingInfo) -> [(archive: URL, innerPath: String, isDirectory: Bool)] {
        guard let items = info.draggingPasteboard.pasteboardItems else { return [] }
        return items.compactMap { item in
            guard let raw = item.string(forType: archiveEntryPasteboardType),
                  let url = URL(string: raw) else { return nil }
            return ArchiveService.parseEntryURL(url)
        }
    }

    static func fileURLs(from info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    static func operation(for info: NSDraggingInfo, destination: URL) -> NSDragOperation {
        if !archiveEntries(from: info).isEmpty {
            return destination.isTrashFolder ? [] : .copy
        }
        let urls = fileURLs(from: info)
        guard !urls.isEmpty else { return [] }
        let resolvedDest = destination.resolvingSymlinksInPath()
        for url in urls {
            let resolvedURL = url.resolvingSymlinksInPath()
            if resolvedURL.isSameItem(as: resolvedDest) || resolvedDest.isDescendant(of: resolvedURL) {
                return []
            }
        }
        let mask = info.draggingSourceOperationMask
        let allInPlace = urls.allSatisfy { $0.parentFolder.resolvingSymlinksInPath().isSameItem(as: resolvedDest) }
        let home = FileManager.default.realHomeDirectory
        let allRemovable = urls.allSatisfy { !$0.isVolumeRoot && !$0.isTrashFolder && !$0.isSameItem(as: home) }
        if mask == .copy { return .copy }
        if allInPlace { return [] }
        if !allRemovable {
            return mask.contains(.copy) ? .copy : []
        }
        if mask == .generic { return .move }
        if sameVolume(urls, destination), mask.contains(.move) || mask.contains(.generic) { return .move }
        if mask.contains(.copy) { return .copy }
        return mask.contains(.move) ? .move : []
    }

    private static func sameVolume(_ urls: [URL], _ b: URL) -> Bool {
        guard let y = (try? b.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject else { return false }
        return urls.allSatisfy { url in
            guard let x = (try? url.resourceValues(forKeys: [.volumeIdentifierKey]))?.volumeIdentifier as? NSObject else { return false }
            return x.isEqual(y)
        }
    }
}
