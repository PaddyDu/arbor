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
    var previewVisible = false
    var detailsVisible = false
}

protocol CommandBarDelegate: AnyObject {
    func commandBarSortMenu() -> NSMenu
    func commandBarViewMenu() -> NSMenu
    func commandBarMoreMenu() -> NSMenu
    func commandBarTogglePreview()
    func commandBarToggleDetails()
}

/// Streamlined command bar: Sort ▾ View ▾ ⋯ | Preview Details.
final class CommandBarView: NSView {
    weak var delegate: CommandBarDelegate?

    override var mouseDownCanMoveWindow: Bool { true }

    private lazy var sortButton = HoverButton(symbol: "arrow.up.arrow.down", title: String(localized: "Sort") + " ▾", toolTip: String(localized: "Sort items"), target: self, action: #selector(sortPressed(_:)), height: 26)
    private lazy var viewButton = HoverButton(symbol: "square.grid.2x2", title: String(localized: "View") + " ▾", toolTip: String(localized: "Change the layout"), target: self, action: #selector(viewPressed(_:)), height: 26)
    private lazy var moreButton = HoverButton(symbol: "ellipsis", toolTip: String(localized: "See more"), target: self, action: #selector(morePressed(_:)), height: 26)
    private lazy var previewButton = HoverButton(symbol: "sidebar.right", title: String(localized: "Preview"), toolTip: String(localized: "Preview pane (⌥P)"), target: self, action: #selector(previewPressed), height: 24)
    private lazy var detailsButton = HoverButton(symbol: "info.circle", title: String(localized: "Details"), toolTip: String(localized: "Details pane (⌥⇧P)"), target: self, action: #selector(detailsPressed), height: 24)
    private let panePill = GlassCapsuleContainer()

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        let left = NSStackView(views: [
            sortButton, viewButton, separator(), moreButton,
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
        previewButton.state = state.previewVisible ? .on : .off
        detailsButton.state = state.detailsVisible ? .on : .off
    }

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
