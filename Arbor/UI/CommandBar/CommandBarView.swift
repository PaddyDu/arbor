import AppKit

/// Optional Windows Explorer–style menu bar displayed directly under the window title bar (off by default).
final class InWindowMenuBarView: NSView {
    private let stack = NSStackView()
    private var entries: [(title: String, build: () -> NSMenu)] = []

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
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
        let trailing = stack.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -8)
        trailing.priority = NSLayoutConstraint.Priority(490)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            trailing,
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func menuButtonClicked(_ sender: HoverButton) {
        guard entries.indices.contains(sender.tag) else { return }
        let menu = entries[sender.tag].build()
        menu.autoenablesItems = true
        sender.popUp(menu)
    }
}

/// The things the command bar needs to know to enable its buttons.
struct CommandState {
    var canCreate = false
    var canCut = false
    var canCopy = false
    var canPaste = false
    var canRename = false
    var canShare = false
    var canDelete = false
    var previewVisible = false
    var detailsVisible = false
}

protocol CommandBarDelegate: AnyObject {
    func commandBarNewMenu() -> NSMenu
    func commandBarSortMenu() -> NSMenu
    func commandBarViewMenu() -> NSMenu
    func commandBarMoreMenu() -> NSMenu
    func commandBarCut()
    func commandBarCopy()
    func commandBarPaste()
    func commandBarRename()
    func commandBarShare(from button: NSButton)
    func commandBarDelete()
    func commandBarTogglePreview()
    func commandBarToggleDetails()
}

/// Explorer's command bar: New ▾ | Cut Copy Paste Rename Share Delete | Sort ▾ View ▾ ⋯ … Preview.
final class CommandBarView: NSView {
    weak var delegate: CommandBarDelegate?

    private lazy var newButton = HoverButton(symbol: "plus.circle.fill", title: String(localized: "New") + " ▾", toolTip: String(localized: "Create a new item"), target: self, action: #selector(newPressed(_:)))
    private lazy var cutButton = HoverButton(symbol: "scissors", toolTip: String(localized: "Cut (⌘X)"), target: self, action: #selector(cutPressed))
    private lazy var copyButton = HoverButton(symbol: "doc.on.doc", toolTip: String(localized: "Copy (⌘C)"), target: self, action: #selector(copyPressed))
    private lazy var pasteButton = HoverButton(symbol: "doc.on.clipboard", toolTip: String(localized: "Paste (⌘V)"), target: self, action: #selector(pastePressed))
    private lazy var renameButton = HoverButton(symbol: "character.cursor.ibeam", toolTip: String(localized: "Rename (F2)"), target: self, action: #selector(renamePressed))
    private lazy var shareButton = HoverButton(symbol: "square.and.arrow.up", toolTip: String(localized: "Share"), target: self, action: #selector(sharePressed(_:)))
    private lazy var deleteButton = HoverButton(symbol: "trash", toolTip: String(localized: "Delete (Del or ⌘⌫)"), target: self, action: #selector(deletePressed))
    private lazy var sortButton = HoverButton(symbol: "arrow.up.arrow.down", title: String(localized: "Sort") + " ▾", toolTip: String(localized: "Sort items"), target: self, action: #selector(sortPressed(_:)))
    private lazy var viewButton = HoverButton(symbol: "square.grid.2x2", title: String(localized: "View") + " ▾", toolTip: String(localized: "Change the layout"), target: self, action: #selector(viewPressed(_:)))
    private lazy var moreButton = HoverButton(symbol: "ellipsis", toolTip: String(localized: "See more"), target: self, action: #selector(morePressed(_:)))
    private lazy var previewButton = HoverButton(symbol: "sidebar.right", title: String(localized: "Preview"), toolTip: String(localized: "Preview pane (⌥P)"), target: self, action: #selector(previewPressed))
    private lazy var detailsButton = HoverButton(symbol: "info.circle", title: String(localized: "Details"), toolTip: String(localized: "Details pane (⌥⇧P)"), target: self, action: #selector(detailsPressed))

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        newButton.contentTintColor = .controlAccentColor
        let left = NSStackView(views: [
            newButton, separator(),
            cutButton, copyButton, pasteButton, renameButton, shareButton, deleteButton, separator(),
            sortButton, viewButton, separator(),
            moreButton,
        ])
        left.orientation = .horizontal
        left.spacing = 2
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
        addSubview(left)
        addSubview(right)
        let gap = right.leadingAnchor.constraint(greaterThanOrEqualTo: left.trailingAnchor, constant: 8)
        gap.priority = NSLayoutConstraint.Priority(490)
        NSLayoutConstraint.activate([
            left.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            left.centerYAnchor.constraint(equalTo: centerYAnchor),
            right.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            right.centerYAnchor.constraint(equalTo: centerYAnchor),
            gap,
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func separator() -> NSView {
        let box = NSBox()
        box.boxType = .separator
        box.translatesAutoresizingMaskIntoConstraints = false
        box.widthAnchor.constraint(equalToConstant: 1).isActive = true
        box.heightAnchor.constraint(equalToConstant: 20).isActive = true
        let wrapper = NSView()
        wrapper.translatesAutoresizingMaskIntoConstraints = false
        wrapper.addSubview(box)
        NSLayoutConstraint.activate([
            wrapper.widthAnchor.constraint(equalToConstant: 11),
            wrapper.heightAnchor.constraint(equalToConstant: 28),
            box.centerXAnchor.constraint(equalTo: wrapper.centerXAnchor),
            box.centerYAnchor.constraint(equalTo: wrapper.centerYAnchor),
        ])
        return wrapper
    }

    func update(_ state: CommandState) {
        newButton.isEnabled = state.canCreate
        cutButton.isEnabled = state.canCut
        copyButton.isEnabled = state.canCopy
        pasteButton.isEnabled = state.canPaste
        renameButton.isEnabled = state.canRename
        shareButton.isEnabled = state.canShare
        deleteButton.isEnabled = state.canDelete
        previewButton.state = state.previewVisible ? .on : .off
        detailsButton.state = state.detailsVisible ? .on : .off
    }

    @objc private func newPressed(_ sender: HoverButton) { if let menu = delegate?.commandBarNewMenu() { sender.popUp(menu) } }
    @objc private func sortPressed(_ sender: HoverButton) { if let menu = delegate?.commandBarSortMenu() { sender.popUp(menu) } }
    @objc private func viewPressed(_ sender: HoverButton) { if let menu = delegate?.commandBarViewMenu() { sender.popUp(menu) } }
    @objc private func morePressed(_ sender: HoverButton) { if let menu = delegate?.commandBarMoreMenu() { sender.popUp(menu) } }
    @objc private func cutPressed() { delegate?.commandBarCut() }
    @objc private func copyPressed() { delegate?.commandBarCopy() }
    @objc private func pastePressed() { delegate?.commandBarPaste() }
    @objc private func renamePressed() { delegate?.commandBarRename() }
    @objc private func sharePressed(_ sender: NSButton) { delegate?.commandBarShare(from: sender) }
    @objc private func deletePressed() { delegate?.commandBarDelete() }
    @objc private func previewPressed() { delegate?.commandBarTogglePreview() }
    @objc private func detailsPressed() { delegate?.commandBarToggleDetails() }
}

/// Bottom status bar: "24 items | 3 items selected 1.20 MB" and the Details / Large icons toggles.
final class StatusBarView: NSView {
    var onViewModeSelected: ((ViewMode) -> Void)?
    private(set) var label = NSTextField.label("", size: 11.5, color: .secondaryLabelColor)
    private(set) var spinner = NSProgressIndicator()
    private(set) lazy var detailsButton = HoverButton(symbol: "list.bullet.rectangle", toolTip: String(localized: "Details (⌃⇧6)"), target: self, action: #selector(detailsPressed))
    private lazy var iconsButton = HoverButton(symbol: "square.grid.2x2", toolTip: String(localized: "Large icons (⌃⇧2)"), target: self, action: #selector(iconsPressed))

    var viewMode: ViewMode = .details {
        didSet {
            detailsButton.state = viewMode == .details ? .on : .off
            iconsButton.state = viewMode == .largeIcons ? .on : .off
        }
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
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
