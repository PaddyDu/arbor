import AppKit
import CoreServices
import CryptoKit
import ImageIO

/// Explorer's multi-tab Properties dialog (⌘I / ⌥Return): General, Details (EXIF + SHA-256/MD5), and Permissions.
final class PropertiesWindowController: NSWindowController, NSWindowDelegate {
    private static var open: [PropertiesWindowController] = []

    @discardableResult
    static func show(for urls: [URL]) -> PropertiesWindowController {
        let controller = PropertiesWindowController(urls: urls)
        open.append(controller)
        controller.showWindow(nil)
        controller.window?.makeKeyAndOrderFront(nil)
        return controller
    }

    private let urls: [URL]
    private let sizeLabel = NSTextField.label(String(localized: "Calculating…"))
    private let diskSizeLabel = NSTextField.label(String(localized: "Calculating…"))
    private let containsLabel = NSTextField.label(String(localized: "Calculating…"))
    private let sha256Field = NSTextField.label("—", size: 11, color: .secondaryLabelColor)
    private let md5Field = NSTextField.label("—", size: 11, color: .secondaryLabelColor)
    private let hashButton = NSButton(title: String(localized: "Calculate Checksums"), target: nil, action: nil)
    private let copyShaButton = NSButton(title: String(localized: "Copy"), target: nil, action: nil)
    private let copyMd5Button = NSButton(title: String(localized: "Copy"), target: nil, action: nil)
    private var permCheckboxes: [(bit: Int, button: NSButton)] = []
    private let octalLabel = NSTextField.label("", size: 12, color: .secondaryLabelColor)
    private let cancelFlag = CancellationFlag()

    private init(urls: [URL]) {
        self.urls = urls
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 500),
            styleMask: [.titled, .closable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.isFloatingPanel = false
        panel.hidesOnDeactivate = false
        super.init(window: panel)
        panel.delegate = self
        build()
        panel.center()
        calculateSize()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var single: URL? { urls.count == 1 ? urls[0] : nil }

    private func build() {
        guard let window else { return }
        let items = urls.compactMap(FileItem.init(url:))
        let folders = items.filter(\.isFolder).count
        let files = items.count - folders

        let title: String
        if let single {
            title = Location.displayName(of: single)
        } else {
            title = String(localized: "\(files) Files, \(folders) Folders")
        }
        window.title = String(localized: "\(title) Properties")

        let tabView = NSTabView()
        tabView.translatesAutoresizingMaskIntoConstraints = false

        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = String(localized: "General")
        generalItem.view = buildGeneralTab(items: items, folders: folders, files: files, title: title)
        tabView.addTabViewItem(generalItem)

        if let single, let item = items.first {
            let detailsItem = NSTabViewItem(identifier: "details")
            detailsItem.label = String(localized: "Details")
            detailsItem.view = buildDetailsTab(url: single, item: item)
            tabView.addTabViewItem(detailsItem)

            let permItem = NSTabViewItem(identifier: "permissions")
            permItem.label = String(localized: "Permissions")
            permItem.view = buildPermissionsTab(url: single)
            tabView.addTabViewItem(permItem)
        }

        let ok = NSButton(title: String(localized: "OK"), target: self, action: #selector(closeWindow))
        ok.keyEquivalent = "\r"
        ok.translatesAutoresizingMaskIntoConstraints = false

        let content = WindowBackgroundView()
        content.addSubview(tabView)
        content.addSubview(ok)
        NSLayoutConstraint.activate([
            tabView.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            tabView.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            tabView.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            ok.topAnchor.constraint(equalTo: tabView.bottomAnchor, constant: 12),
            ok.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            ok.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
            content.widthAnchor.constraint(equalToConstant: 460),
        ])
        window.contentView = content
    }

    // MARK: General Tab

    private func buildGeneralTab(items: [FileItem], folders: Int, files: Int, title: String) -> NSView {
        let fm = FileManager.default
        let icon = NSImageView(image: single.map { IconCache.icon(for: $0) } ?? (NSImage(named: NSImage.multipleDocumentsName) ?? NSImage()))
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        icon.widthAnchor.constraint(equalToConstant: 48).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 48).isActive = true
        let name = NSTextField(string: single?.lastPathComponent ?? title)
        name.isEditable = false
        name.isSelectable = true
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        let header = NSStackView(views: [icon, name])
        header.spacing = 14

        var rows: [[NSView]] = []
        func row(_ label: String, _ value: NSView) {
            let caption = NSTextField.label(label + ":", color: .secondaryLabelColor)
            caption.alignment = .right
            rows.append([caption, value])
        }
        func row(_ label: String, _ text: String) {
            let value = NSTextField.label(text)
            value.isSelectable = true
            value.lineBreakMode = .byTruncatingMiddle
            row(label, value)
        }

        if let single, let item = items.first {
            row(String(localized: "Type of file"), item.isFolder ? String(localized: "File folder") : "\(item.kind)\(item.fileExtension.isEmpty ? "" : " (.\(item.fileExtension))")")
            if !item.isFolder, let app = NSWorkspace.shared.urlForApplication(toOpen: single) {
                row(String(localized: "Opens with"), fm.displayName(atPath: app.path))
            }
        } else {
            row(String(localized: "Type"), files > 0 && folders > 0 ? String(localized: "Multiple types") : (folders > 0 ? String(localized: "All of type File folder") : String(localized: "Multiple files")))
        }
        let parents = Set(urls.map { $0.parentFolder.path })
        let rawLocation = parents.count == 1 ? parents.first! : String(localized: "Various folders")
        #if DEBUG
        let shownLocation = parents.count == 1 ? DemoRedactor.redactPath(rawLocation) : rawLocation
        #else
        let shownLocation = rawLocation
        #endif
        row(String(localized: "Location"), shownLocation)
        rows.append([NSView(), NSView()])
        row(String(localized: "Size"), sizeLabel)
        row(String(localized: "Size on disk"), diskSizeLabel)
        if folders > 0 { row(String(localized: "Contains"), containsLabel) }

        if let single {
            let values = try? single.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .contentAccessDateKey])
            rows.append([NSView(), NSView()])
            row(String(localized: "Created"), Format.longDate(values?.creationDate))
            row(String(localized: "Modified"), Format.longDate(values?.contentModificationDate))
            row(String(localized: "Accessed"), Format.longDate(values?.contentAccessDate))
        }

        rows.append([NSView(), NSView()])
        let locked = NSButton(checkboxWithTitle: String(localized: "Read-only (Locked)"), target: self, action: #selector(toggleLocked(_:)))
        let hidden = NSButton(checkboxWithTitle: String(localized: "Hidden"), target: self, action: #selector(toggleHidden(_:)))
        let flags = urls.compactMap { try? $0.resourceValues(forKeys: [.isUserImmutableKey, .isHiddenKey]) }
        locked.state = state(flags.map { $0.isUserImmutable ?? false })
        hidden.state = state(flags.map { $0.isHidden ?? false })
        locked.allowsMixedState = true
        hidden.allowsMixedState = true
        let attributes = NSStackView(views: [locked, hidden])
        attributes.orientation = .vertical
        attributes.alignment = .leading
        row(String(localized: "Attributes"), attributes)

        let grid = NSGridView(views: rows)
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = 100
        grid.rowSpacing = 7
        grid.columnSpacing = 10
        for index in 0..<grid.numberOfRows where (rows[index].first?.className == NSView.className()) {
            grid.row(at: index).height = 4
        }

        let separator = NSBox()
        separator.boxType = .separator
        let stack = NSStackView(views: [header, separator, grid])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false
        separator.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true

        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor),
        ])
        return container
    }

    // MARK: Details Tab (EXIF / Media Metadata + SHA-256 / MD5 Checksums)

    private func buildDetailsTab(url: URL, item: FileItem) -> NSView {
        var rows: [[NSView]] = []
        func addRow(_ label: String, _ value: String) {
            let caption = NSTextField.label(label + ":", color: .secondaryLabelColor)
            caption.alignment = .right
            let body = NSTextField.label(value)
            body.isSelectable = true
            body.lineBreakMode = .byTruncatingMiddle
            rows.append([caption, body])
        }

        if let typeID = item.contentType?.identifier {
            addRow(String(localized: "Content Type"), typeID)
        }
        if !item.isFolder {
            if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
               let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
                if let w = props[kCGImagePropertyPixelWidth] as? Int,
                   let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 {
                    addRow(String(localized: "Dimensions"), "\(w) × \(h) px")
                }
                if let colorModel = props[kCGImagePropertyColorModel] as? String {
                    addRow(String(localized: "Color model"), colorModel)
                }
                if let dpi = props[kCGImagePropertyDPIWidth] as? Double, dpi > 0 {
                    addRow(String(localized: "Resolution"), "\(Int(dpi.rounded())) DPI")
                }
                if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                    let make = tiff[kCGImagePropertyTIFFMake] as? String
                    let model = tiff[kCGImagePropertyTIFFModel] as? String
                    let camera = [make, model].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
                    if !camera.isEmpty { addRow(String(localized: "Camera"), camera) }
                }
                if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                    if let fNumber = exif[kCGImagePropertyExifFNumber] as? Double {
                        addRow(String(localized: "Aperture"), String(format: "f/%.1f", fNumber))
                    }
                    if let focal = exif[kCGImagePropertyExifFocalLength] as? Double {
                        addRow(String(localized: "Focal length"), String(format: "%.0f mm", focal))
                    }
                    if let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first {
                        addRow("ISO", "\(iso)")
                    }
                }
            } else if let mdItem = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) {
                if let w = MDItemCopyAttribute(mdItem, kMDItemPixelWidth) as? Int,
                   let h = MDItemCopyAttribute(mdItem, kMDItemPixelHeight) as? Int, w > 0, h > 0 {
                    addRow(String(localized: "Dimensions"), "\(w) × \(h) px")
                }
                if let duration = MDItemCopyAttribute(mdItem, kMDItemDurationSeconds) as? Double, duration > 0 {
                    let total = Int(duration.rounded())
                    let text = total >= 3600
                        ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
                        : String(format: "%02d:%02d", total / 60, total % 60)
                    addRow(String(localized: "Duration"), text)
                }
                if let pages = MDItemCopyAttribute(mdItem, kMDItemNumberOfPages) as? Int, pages > 0 {
                    addRow(String(localized: "Pages"), "\(pages)")
                }
            }
        }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 16, bottom: 14, right: 16)
        stack.translatesAutoresizingMaskIntoConstraints = false

        if !rows.isEmpty {
            let grid = NSGridView(views: rows)
            grid.column(at: 0).xPlacement = .trailing
            grid.column(at: 0).width = 110
            grid.rowSpacing = 6
            grid.columnSpacing = 10
            stack.addArrangedSubview(grid)
        }

        if !item.isFolder {
            let sep = NSBox()
            sep.boxType = .separator
            stack.addArrangedSubview(sep)
            sep.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true

            let hashTitle = NSTextField.label(String(localized: "Checksums"), size: 12, weight: .semibold)
            stack.addArrangedSubview(hashTitle)

            sha256Field.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
            sha256Field.isSelectable = true
            sha256Field.lineBreakMode = .byTruncatingMiddle
            md5Field.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
            md5Field.isSelectable = true
            md5Field.lineBreakMode = .byTruncatingMiddle

            copyShaButton.controlSize = .small
            copyShaButton.bezelStyle = .rounded
            copyShaButton.target = self
            copyShaButton.action = #selector(copySha256)
            copyShaButton.isEnabled = false

            copyMd5Button.controlSize = .small
            copyMd5Button.bezelStyle = .rounded
            copyMd5Button.target = self
            copyMd5Button.action = #selector(copyMd5)
            copyMd5Button.isEnabled = false

            let shaRow = NSStackView(views: [NSTextField.label("SHA-256:", size: 11, color: .secondaryLabelColor), sha256Field, copyShaButton])
            shaRow.spacing = 6
            let md5Row = NSStackView(views: [NSTextField.label("MD5:", size: 11, color: .secondaryLabelColor), md5Field, copyMd5Button])
            md5Row.spacing = 6
            stack.addArrangedSubview(shaRow)
            stack.addArrangedSubview(md5Row)
            shaRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true
            md5Row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -32).isActive = true

            hashButton.bezelStyle = .rounded
            hashButton.controlSize = .small
            hashButton.target = self
            hashButton.action = #selector(calculateChecksums)
            stack.addArrangedSubview(hashButton)
        }

        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor),
        ])
        return container
    }

    @objc private func calculateChecksums() {
        guard let url = single else { return }
        hashButton.isEnabled = false
        sha256Field.stringValue = String(localized: "Calculating…")
        md5Field.stringValue = String(localized: "Calculating…")
        let flag = cancelFlag
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let handle = try? FileHandle(forReadingFrom: url) else {
                DispatchQueue.main.async {
                    self?.sha256Field.stringValue = String(localized: "Unavailable")
                    self?.md5Field.stringValue = String(localized: "Unavailable")
                    self?.hashButton.isEnabled = true
                }
                return
            }
            defer { try? handle.close() }
            var sha = SHA256()
            var md5 = Insecure.MD5()
            while !flag.isCancelled {
                let chunk = try? handle.read(upToCount: 1024 * 1024)
                guard let chunk, !chunk.isEmpty else { break }
                sha.update(data: chunk)
                md5.update(data: chunk)
            }
            guard !flag.isCancelled else { return }
            let shaHex = sha.finalize().map { String(format: "%02x", $0) }.joined()
            let md5Hex = md5.finalize().map { String(format: "%02x", $0) }.joined()
            DispatchQueue.main.async {
                self?.sha256Field.stringValue = shaHex
                self?.md5Field.stringValue = md5Hex
                self?.copyShaButton.isEnabled = true
                self?.copyMd5Button.isEnabled = true
                self?.hashButton.isEnabled = true
            }
        }
    }

    @objc private func copySha256() { FileClipboard.shared.copyText(sha256Field.stringValue) }
    @objc private func copyMd5() { FileClipboard.shared.copyText(md5Field.stringValue) }

    // MARK: Permissions Tab

    private func buildPermissionsTab(url: URL) -> NSView {
        let attrs = (try? FileManager.default.attributesOfItem(atPath: url.path)) ?? [:]
        let mode = (attrs[.posixPermissions] as? Int) ?? 0o644
        let owner = (attrs[.ownerAccountName] as? String) ?? "—"
        let group = (attrs[.groupOwnerAccountName] as? String) ?? "—"

        let infoLabel = NSTextField.label(String(localized: "Owner: \(owner)   Group: \(group)"), size: 12, color: .secondaryLabelColor)

        permCheckboxes = []
        let specs: [(String, Int, Int, Int)] = [
            (String(localized: "Owner"), 0o400, 0o200, 0o100),
            (String(localized: "Group"), 0o040, 0o020, 0o010),
            (String(localized: "Everyone"), 0o004, 0o002, 0o001),
        ]
        var rows: [[NSView]] = [[
            NSView(),
            NSTextField.label(String(localized: "Read"), size: 11, weight: .medium, color: .secondaryLabelColor),
            NSTextField.label(String(localized: "Write"), size: 11, weight: .medium, color: .secondaryLabelColor),
            NSTextField.label(String(localized: "Execute"), size: 11, weight: .medium, color: .secondaryLabelColor),
        ]]
        for (title, rBit, wBit, xBit) in specs {
            let label = NSTextField.label(title + ":", color: .secondaryLabelColor)
            label.alignment = .right
            func box(_ bit: Int) -> NSButton {
                let b = NSButton(checkboxWithTitle: "", target: self, action: #selector(permissionChanged))
                b.state = (mode & bit) != 0 ? .on : .off
                permCheckboxes.append((bit, b))
                return b
            }
            rows.append([label, box(rBit), box(wBit), box(xBit)])
        }

        let grid = NSGridView(views: rows)
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 0).width = 90
        grid.rowSpacing = 8
        grid.columnSpacing = 18

        octalLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
        updateOctalLabel(mode: mode)

        let stack = NSStackView(views: [infoLabel, grid, octalLabel])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let container = NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor),
        ])
        return container
    }

    private func updateOctalLabel(mode: Int) {
        octalLabel.stringValue = String(localized: "POSIX mode: \(String(format: "%04o", mode & 0o777))")
    }

    @objc private func permissionChanged() {
        guard let url = single else { return }
        var mode = 0
        for (bit, button) in permCheckboxes where button.state == .on {
            mode |= bit
        }
        do {
            try FileManager.default.setAttributes([.posixPermissions: mode], ofItemAtPath: url.path)
            updateOctalLabel(mode: mode)
        } catch {
            FileOperationService.shared.present(error, window: window)
        }
    }

    // MARK: Size & Attributes

    private func state(_ values: [Bool]) -> NSControl.StateValue {
        if values.allSatisfy({ $0 }) { return .on }
        if values.allSatisfy({ !$0 }) { return .off }
        return .mixed
    }

    /// Walks folders in the background, updating the size as it goes (like Explorer's ticking counter).
    private func calculateSize() {
        let urls = self.urls
        let flag = cancelFlag
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var bytes: Int64 = 0
            var allocated: Int64 = 0
            var fileCount = 0
            var folderCount = 0
            var lastUpdate = Date()
            let keys: Set<URLResourceKey> = [.isDirectoryKey, .fileSizeKey, .totalFileAllocatedSizeKey, .isSymbolicLinkKey]

            func add(_ url: URL) {
                guard let values = try? url.resourceValues(forKeys: keys) else { return }
                if values.isDirectory == true, values.isSymbolicLink != true {
                    folderCount += 1
                } else {
                    fileCount += 1
                    bytes += Int64(values.fileSize ?? 0)
                    allocated += Int64(values.totalFileAllocatedSize ?? values.fileSize ?? 0)
                }
            }

            for url in urls {
                let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
                if !isFolder {
                    add(url)
                    continue
                }
                let enumerator = FileManager().enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true })
                while let child = enumerator?.nextObject() as? URL {
                    if flag.isCancelled { return }
                    add(child)
                    if Date().timeIntervalSince(lastUpdate) > 0.2 {
                        lastUpdate = Date()
                        let snapshot = (bytes, allocated, fileCount, folderCount)
                        DispatchQueue.main.async { self?.showSize(snapshot, done: false) }
                    }
                }
            }
            let snapshot = (bytes, allocated, fileCount, folderCount)
            DispatchQueue.main.async { self?.showSize(snapshot, done: true) }
        }
    }

    private func showSize(_ value: (Int64, Int64, Int, Int), done: Bool) {
        sizeLabel.stringValue = Format.bytesWithExact(value.0) + (done ? "" : "…")
        diskSizeLabel.stringValue = Format.bytesWithExact(value.1) + (done ? "" : "…")
        containsLabel.stringValue = String(localized: "\(Format.number(Int64(value.2))) Files, \(Format.number(Int64(value.3))) Folders")
    }

    @objc private func toggleLocked(_ sender: NSButton) {
        let on = sender.state != .off
        sender.state = on ? .on : .off
        apply { values in values.isUserImmutable = on }
    }

    @objc private func toggleHidden(_ sender: NSButton) {
        let on = sender.state != .off
        sender.state = on ? .on : .off
        apply { values in values.isHidden = on }
    }

    private func apply(_ change: (inout URLResourceValues) -> Void) {
        for var url in urls {
            var values = URLResourceValues()
            change(&values)
            do {
                try url.setResourceValues(values)
            } catch {
                FileOperationService.shared.present(error, window: window)
                break
            }
        }
        let folders = Array(Set(urls.map { $0.parentFolder.pathKey })).map { URL(fileURLWithPath: $0, isDirectory: true) }
        NotificationCenter.default.post(name: .arborFoldersChanged, object: nil, userInfo: ["folders": folders])
    }

    @objc private func closeWindow() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        cancelFlag.cancel()
        PropertiesWindowController.open.removeAll { $0 === self }
    }
}
