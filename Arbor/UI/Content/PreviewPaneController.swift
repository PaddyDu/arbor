import AppKit
import Quartz

/// Explorer's preview pane (⌥P), powered by Quick Look.
final class PreviewPaneController: NSViewController {
    private struct ShownKey: Equatable {
        let urlKey: String
        let modified: Date?
        let size: Int64?
        let handlers: Bool
    }

    private var previewView: QLPreviewView?
    private let messageLabel = NSTextField(wrappingLabelWithString: String(localized: "Select a file to preview."))
    private let nameLabel = NSTextField.label("", size: 13, weight: .semibold)
    private let infoLabel = NSTextField(wrappingLabelWithString: "")
    private var shownKey: ShownKey?
    private var previewGeneration = 0
    private var previewTempDir: URL?
    private var currentExtractedDir: URL?
    /// Used instead of Quick Look when "Show preview handlers in preview pane" is off.
    private let iconView = NSImageView()

    override func loadView() {
        let root = ContentCanvasView(frame: NSRect(x: 0, y: 0, width: 300, height: 500))
        let preview = QLPreviewView(frame: .zero, style: .normal)
        preview?.translatesAutoresizingMaskIntoConstraints = false
        preview?.autostarts = true
        preview?.shouldCloseWithWindow = false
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

    private func cleanupExtractedDir() {
        if let dir = currentExtractedDir {
            try? FileManager.default.removeItem(at: dir)
            currentExtractedDir = nil
        }
    }

    private func clearPreviewItem() {
        if previewView?.previewItem != nil {
            previewView?.previewItem = nil
        }
        shownKey = nil
        cleanupExtractedDir()
    }

    func show(_ items: [FileItem]) {
        guard isViewLoaded else { return }
        if items.count == 1, let item = items.first {
            let handlers = Preferences.shared[.previewHandlers]
            let key = ShownKey(urlKey: item.url.pathKey, modified: item.modified, size: item.size, handlers: handlers)
            messageLabel.isHidden = true
            nameLabel.isHidden = false
            infoLabel.isHidden = false
            nameLabel.stringValue = item.name
            var info = [item.kind]
            if let size = item.size { info.append(Format.bytes(size)) }
            if let modified = item.modified { info.append(String(localized: "Modified \(Format.date(modified))")) }
            infoLabel.stringValue = info.joined(separator: " · ")

            if item.isArchiveEntry {
                if shownKey == key { return }
                previewGeneration += 1
                let generation = previewGeneration
                clearPreviewItem()
                shownKey = key
                previewView?.isHidden = true
                iconView.isHidden = false
                iconView.image = item.isFolder
                    ? NSWorkspace.shared.icon(for: .folder)
                    : NSWorkspace.shared.icon(for: item.contentType ?? .data)
                if handlers, !item.isFolder, let parsed = ArchiveService.parseEntryURL(item.url) {
                    let archive = parsed.archive
                    let innerPath = parsed.innerPath
                    let baseTemp = previewTempDir ?? FileManager.default.temporaryDirectory.appendingPathComponent("ArborPreviewPane-\(UUID().uuidString)", isDirectory: true)
                    previewTempDir = baseTemp
                    let genDir = baseTemp.appendingPathComponent("\(generation)", isDirectory: true)
                    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                        guard let extracted = try? ArchiveService.extractSingleEntry(archive: archive, innerPath: innerPath, to: genDir) else {
                            DispatchQueue.main.async {
                                if self == nil {
                                    try? FileManager.default.removeItem(at: baseTemp)
                                } else {
                                    try? FileManager.default.removeItem(at: genDir)
                                }
                            }
                            return
                        }
                        DispatchQueue.main.async {
                            guard let self else {
                                try? FileManager.default.removeItem(at: baseTemp)
                                return
                            }
                            guard self.previewGeneration == generation, self.shownKey == key else {
                                try? FileManager.default.removeItem(at: genDir)
                                return
                            }
                            self.cleanupExtractedDir()
                            self.currentExtractedDir = genDir
                            self.previewView?.previewItem = extracted as NSURL
                            self.previewView?.isHidden = false
                            self.iconView.isHidden = true
                        }
                    }
                }
            } else {
                previewGeneration += 1
                cleanupExtractedDir()
                previewView?.isHidden = !handlers
                iconView.isHidden = handlers
                if handlers {
                    if shownKey?.urlKey == key.urlKey && shownKey?.handlers == true {
                        if shownKey != key {
                            previewView?.refreshPreviewItem()
                            shownKey = key
                        }
                    } else {
                        previewView?.previewItem = item.url as NSURL
                        shownKey = key
                    }
                } else {
                    clearPreviewItem()
                    iconView.image = IconCache.icon(for: item.url)
                    shownKey = key
                }
            }
        } else {
            previewGeneration += 1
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
        if previewView?.previewItem != nil {
            previewView?.previewItem = nil
        }
        previewView?.close()
        if let dir = previewTempDir {
            try? FileManager.default.removeItem(at: dir)
        }
    }
}
