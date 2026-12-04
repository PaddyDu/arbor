import AppKit
import Quartz

/// Explorer's preview pane (⌥P), powered by Quick Look.
final class PreviewPaneController: NSViewController {
    private var previewView: QLPreviewView?
    private let messageLabel = NSTextField(wrappingLabelWithString: String(localized: "Select a file to preview."))
    private let nameLabel = NSTextField.label("", size: 13, weight: .semibold)
    private let infoLabel = NSTextField(wrappingLabelWithString: "")
    private var shownURL: URL?
    private var previewGeneration = 0
    /// Used instead of Quick Look when "Show preview handlers in preview pane" is off.
    private let iconView = NSImageView()

    override func loadView() {
        let root = ContentCanvasView(frame: NSRect(x: 0, y: 0, width: 300, height: 500))
        let preview = QLPreviewView(frame: .zero, style: .normal)
        preview?.translatesAutoresizingMaskIntoConstraints = false
        preview?.autostarts = true
        previewView = preview
        messageLabel.font = .systemFont(ofSize: 13)
        messageLabel.textColor = .secondaryLabelColor
        messageLabel.alignment = .center
        messageLabel.translatesAutoresizingMaskIntoConstraints = false
        messageLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameLabel.alignment = .center
        nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        infoLabel.font = .systemFont(ofSize: 11)
        infoLabel.textColor = .secondaryLabelColor
        infoLabel.alignment = .center
        infoLabel.maximumNumberOfLines = 3
        infoLabel.translatesAutoresizingMaskIntoConstraints = false
        infoLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        if let preview { root.addSubview(preview) }
        iconView.imageScaling = .scaleProportionallyUpOrDown
        iconView.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(iconView)
        [messageLabel, nameLabel, infoLabel].forEach(root.addSubview)
        let hairline = HairlineView(orientation: .vertical)
        root.addSubview(hairline)
        var constraints = [
            hairline.topAnchor.constraint(equalTo: root.topAnchor),
            hairline.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            hairline.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            iconView.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: root.centerYAnchor, constant: -30),
            iconView.widthAnchor.constraint(equalToConstant: 128),
            iconView.heightAnchor.constraint(equalToConstant: 128),
            messageLabel.centerXAnchor.constraint(equalTo: root.centerXAnchor),
            messageLabel.centerYAnchor.constraint(equalTo: root.centerYAnchor),
            messageLabel.widthAnchor.constraint(lessThanOrEqualTo: root.widthAnchor, constant: -24),
            nameLabel.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 12),
            nameLabel.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -12),
            infoLabel.leadingAnchor.constraint(equalTo: nameLabel.leadingAnchor),
            infoLabel.trailingAnchor.constraint(equalTo: nameLabel.trailingAnchor),
            infoLabel.topAnchor.constraint(equalTo: nameLabel.bottomAnchor, constant: 4),
            infoLabel.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -12),
        ]
        if let preview {
            constraints += [
                preview.topAnchor.constraint(equalTo: root.topAnchor, constant: 8),
                preview.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 8),
                preview.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -8),
                preview.bottomAnchor.constraint(equalTo: nameLabel.topAnchor, constant: -10),
            ]
        }
        NSLayoutConstraint.activate(constraints)
        view = root
        show([])
    }

    private func clearPreviewItem() {
        if previewView?.previewItem != nil {
            previewView?.previewItem = nil
        }
        shownURL = nil
    }

    func show(_ items: [FileItem]) {
        guard isViewLoaded else { return }
        previewGeneration += 1
        let generation = previewGeneration
        if items.count == 1, let item = items.first {
            let handlers = Preferences.shared[.previewHandlers]
            messageLabel.isHidden = true
            nameLabel.isHidden = false
            infoLabel.isHidden = false
            if item.isArchiveEntry {
                clearPreviewItem()
                previewView?.isHidden = true
                iconView.isHidden = false
                iconView.image = item.isFolder
                    ? NSWorkspace.shared.icon(for: .folder)
                    : NSWorkspace.shared.icon(for: item.contentType ?? .data)
                if handlers, !item.isFolder, let parsed = ArchiveService.parseEntryURL(item.url) {
                    let archive = parsed.archive
                    let innerPath = parsed.innerPath
                    let entryURL = item.url
                    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                        guard let extracted = try? ArchiveService.extractSingleEntry(archive: archive, innerPath: innerPath) else { return }
                        DispatchQueue.main.async {
                            guard let self, self.previewGeneration == generation else { return }
                            self.previewView?.previewItem = extracted as NSURL
                            self.shownURL = entryURL
                            self.previewView?.isHidden = false
                            self.iconView.isHidden = true
                        }
                    }
                }
            } else {
                previewView?.isHidden = !handlers
                iconView.isHidden = handlers
                if handlers {
                    if shownURL?.isSameItem(as: item.url) != true {
                        previewView?.previewItem = item.url as NSURL
                        shownURL = item.url
                    }
                } else {
                    clearPreviewItem()
                    iconView.image = IconCache.icon(for: item.url)
                }
            }
            nameLabel.stringValue = item.name
            var info = [item.kind]
            if let size = item.size { info.append(Format.bytes(size)) }
            if let modified = item.modified { info.append(String(localized: "Modified \(Format.date(modified))")) }
            infoLabel.stringValue = info.joined(separator: " · ")
        } else {
            clearPreviewItem()
            previewView?.isHidden = true
            iconView.isHidden = true
            nameLabel.isHidden = true
            infoLabel.isHidden = true
            messageLabel.isHidden = false
            messageLabel.stringValue = items.isEmpty ? String(localized: "Select a file to preview.") : String(localized: "\(items.count) items selected")
        }
    }

    deinit {
        previewView?.close()
    }
}
