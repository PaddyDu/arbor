import AppKit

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

/// A flat toolbar button that highlights on hover, like Explorer's command bar.
final class HoverButton: NSButton {
    convenience init(symbol: String, title: String? = nil, toolTip: String, target: AnyObject?, action: Selector?) {
        self.init(frame: .zero)
        self.image = NSImage.symbol(symbol, size: 14)
        self.title = title ?? ""
        self.imagePosition = title == nil ? .imageOnly : .imageLeading
        self.imageHugsTitle = true
        self.bezelStyle = .recessed
        self.showsBorderOnlyWhileMouseInside = true
        self.setButtonType(.momentaryPushIn)
        self.toolTip = toolTip
        self.target = target
        self.action = action
        self.font = .systemFont(ofSize: 12.5)
        self.translatesAutoresizingMaskIntoConstraints = false
        if title == nil {
            widthAnchor.constraint(greaterThanOrEqualToConstant: 30).isActive = true
        }
        heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    func popUp(_ menu: NSMenu) {
        let y = isFlipped ? bounds.maxY + 4 : -4
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: self)
    }
}

/// Shared visual geometry tokens so every control, selection pill, and thumbnail uses a unified corner radius.
enum ArborMetrics {
    static let selectionCornerRadius: CGFloat = 6
    static let thumbnailCornerRadius: CGFloat = 6
    static let barHeight: CGFloat = 28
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
        select(index: 0, notify: false)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func select(index: Int, notify: Bool = false) {
        guard buttons.indices.contains(index) else { return }
        selectedIndex = index
        for (i, btn) in buttons.enumerated() {
            btn.isSelectedSegment = (i == index)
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

/// Shared drag-and-drop rules: same drive moves, other drive copies; ⌥ forces copy, ⌘ forces move.
enum DragDrop {
    static func fileURLs(from info: NSDraggingInfo) -> [URL] {
        info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }

    static func operation(for info: NSDraggingInfo, destination: URL) -> NSDragOperation {
        let urls = fileURLs(from: info)
        guard !urls.isEmpty else { return [] }
        for url in urls where url.isSameItem(as: destination) || destination.isDescendant(of: url) {
            return []
        }
        let mask = info.draggingSourceOperationMask
        let allInPlace = urls.allSatisfy { $0.parentFolder.isSameItem(as: destination) }
        if mask == .copy { return .copy }
        if allInPlace { return [] }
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
