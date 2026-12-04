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

    private var urls: [URL]
    var nameField: NSTextField?
    private var originalName: String = ""
    private var tabControl: ArborTabControl?
    let tabView = NSTabView()
    private let sizeLabel = NSTextField.label(String(localized: "Calculating…"))
    private let diskSizeLabel = NSTextField.label(String(localized: "Calculating…"))
    private let containsLabel = NSTextField.label(String(localized: "Calculating…"))
    let sha256Field = NSTextField.label("—", size: 11, color: .secondaryLabelColor)
    let md5Field = NSTextField.label("—", size: 11, color: .secondaryLabelColor)
    private let hashButton = NSButton(title: String(localized: "Calculate Checksums"), target: nil, action: nil)
    let copyShaButton = NSButton(title: String(localized: "Copy"), target: nil, action: nil)
    let copyMd5Button = NSButton(title: String(localized: "Copy"), target: nil, action: nil)
    var lockedCheckbox: NSButton?
    var hiddenCheckbox: NSButton?
    private var permCheckboxes: [(bit: Int, button: NSButton)] = []
    private let octalLabel = NSTextField.label("", size: 12, color: .secondaryLabelColor)
    private let cancelFlag = CancellationFlag()

    init(urls: [URL]) {
        self.urls = urls
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 440),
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

        tabView.tabViewType = .noTabsNoBorder
        tabView.translatesAutoresizingMaskIntoConstraints = false

        var tabTitles = [String(localized: "General")]
        let generalItem = NSTabViewItem(identifier: "general")
        generalItem.label = String(localized: "General")
        generalItem.view = buildGeneralTab(items: items, folders: folders, files: files, title: title)
        tabView.addTabViewItem(generalItem)

        if let single, let item = items.first {
            tabTitles.append(String(localized: "Details"))
            let detailsItem = NSTabViewItem(identifier: "details")
            detailsItem.label = String(localized: "Details")
            detailsItem.view = buildDetailsTab(url: single, item: item)
            tabView.addTabViewItem(detailsItem)

            tabTitles.append(String(localized: "Permissions"))
            let permItem = NSTabViewItem(identifier: "permissions")
            permItem.label = String(localized: "Permissions")
            permItem.view = buildPermissionsTab(url: single)
            tabView.addTabViewItem(permItem)
        }

        let control = ArborTabControl(titles: tabTitles)
        control.onSelect = { [weak self] index in
            self?.tabView.selectTabViewItem(at: index)
        }
        tabControl = control

        let card = NSBox()
        card.boxType = .custom
        card.cornerRadius = 10
        card.borderWidth = 0.75
        card.borderColor = NSColor(name: nil) { appearance in
            var resolved = NSColor.separatorColor
            appearance.performAsCurrentDrawingAppearance {
                resolved = NSColor.separatorColor.withAlphaComponent(0.45)
            }
            return resolved
        }
        card.fillColor = .clear
        card.contentViewMargins = .zero
        card.translatesAutoresizingMaskIntoConstraints = false
        card.contentView?.addSubview(tabView)
        if let cardContent = card.contentView {
            NSLayoutConstraint.activate([
                tabView.topAnchor.constraint(equalTo: cardContent.topAnchor),
                tabView.leadingAnchor.constraint(equalTo: cardContent.leadingAnchor),
                tabView.trailingAnchor.constraint(equalTo: cardContent.trailingAnchor),
                tabView.bottomAnchor.constraint(equalTo: cardContent.bottomAnchor),
            ])
        }

        let ok = NSButton(title: String(localized: "OK"), target: self, action: #selector(okPressed))
        ok.keyEquivalent = "\r"
        let cancel = NSButton(title: String(localized: "Cancel"), target: self, action: #selector(closeWindow))
        cancel.keyEquivalent = "\u{1b}"
        ok.widthAnchor.constraint(greaterThanOrEqualToConstant: 78).isActive = true
        cancel.widthAnchor.constraint(greaterThanOrEqualToConstant: 78).isActive = true
        let buttons = NSStackView(views: [cancel, ok])
        buttons.spacing = 8
        buttons.translatesAutoresizingMaskIntoConstraints = false

        let content = WindowBackgroundView()
        content.addSubview(control)
        content.addSubview(card)
        content.addSubview(buttons)
        NSLayoutConstraint.activate([
            control.topAnchor.constraint(equalTo: content.topAnchor, constant: 12),
            control.centerXAnchor.constraint(equalTo: content.centerXAnchor),
            card.topAnchor.constraint(equalTo: control.bottomAnchor, constant: 8),
            card.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
            card.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
            card.heightAnchor.constraint(greaterThanOrEqualToConstant: 340),
            buttons.topAnchor.constraint(equalTo: card.bottomAnchor, constant: 10),
            buttons.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -16),
            buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -14),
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
        icon.widthAnchor.constraint(equalToConstant: 42).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 42).isActive = true

        // Full-width Explorer-style filename input field (editable for single renameable items).
        let canRename = single.map {
            !$0.isVolumeRoot
                && !$0.isTrashFolder
                && !$0.parentFolder.isAnyTrashFolder
                && $0.pathKey != fm.realHomeDirectory.pathKey
        } ?? false
        originalName = single?.lastPathComponent ?? title
        let name = NSTextField()
        name.stringValue = originalName
        name.isBezeled = true
        name.bezelStyle = .squareBezel
        name.drawsBackground = true
        name.isEditable = canRename
        name.isSelectable = true
        name.usesSingleLineMode = true
        name.cell?.isScrollable = true
        name.cell?.wraps = false
        name.font = .systemFont(ofSize: 13)
        name.translatesAutoresizingMaskIntoConstraints = false
        name.setContentHuggingPriority(.defaultLow, for: .horizontal)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        nameField = name

        let header = NSStackView(views: [icon, name])
        header.orientation = .horizontal
        header.alignment = .centerY
        header.spacing = 14
        header.translatesAutoresizingMaskIntoConstraints = false

        func makeDivider() -> NSView {
            let line = NSBox()
            line.boxType = .separator
            line.translatesAutoresizingMaskIntoConstraints = false
            return line
        }

        func makeGrid(_ pairs: [(String, NSView)]) -> NSGridView {
            let rows: [[NSView]] = pairs.map { label, value in
                let caption = NSTextField.label(label + ":", color: .secondaryLabelColor)
                caption.alignment = .right
                return [caption, value]
            }
            let grid = NSGridView(views: rows)
            grid.column(at: 0).xPlacement = .trailing
            grid.column(at: 0).width = 100
            grid.rowSpacing = 6
            grid.columnSpacing = 10
            grid.setContentHuggingPriority(.required, for: .vertical)
            grid.translatesAutoresizingMaskIntoConstraints = false
            return grid
        }

        func textValue(_ text: String) -> NSTextField {
            let value = NSTextField.label(text)
            value.isSelectable = true
            value.lineBreakMode = .byTruncatingMiddle
            value.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            return value
        }

        for label in [sizeLabel, diskSizeLabel, containsLabel] {
            label.lineBreakMode = .byTruncatingMiddle
            label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        }

        var typePairs: [(String, NSView)] = []
        if let single, let item = items.first {
            typePairs.append((String(localized: "Type of file"), textValue(item.isFolder ? String(localized: "File folder") : "\(item.kind)\(item.fileExtension.isEmpty ? "" : " (.\(item.fileExtension))")")))
            if !item.isFolder, let app = NSWorkspace.shared.urlForApplication(toOpen: single) {
                typePairs.append((String(localized: "Opens with"), textValue(fm.displayName(atPath: app.path))))
            }
        } else {
            typePairs.append((String(localized: "Type"), textValue(files > 0 && folders > 0 ? String(localized: "Multiple types") : (folders > 0 ? String(localized: "All of type File folder") : String(localized: "Multiple files")))))
        }

        let parents = Set(urls.map { $0.parentFolder.path })
        let rawLocation = parents.count == 1 ? parents.first! : String(localized: "Various folders")
        #if DEBUG
        let shownLocation = parents.count == 1 ? DemoRedactor.redactPath(rawLocation) : rawLocation
        #else
        let shownLocation = rawLocation
        #endif
        var storagePairs: [(String, NSView)] = [
            (String(localized: "Location"), textValue(shownLocation)),
            (String(localized: "Size"), sizeLabel),
            (String(localized: "Size on disk"), diskSizeLabel),
        ]
        if folders > 0 { storagePairs.append((String(localized: "Contains"), containsLabel)) }

        var datePairs: [(String, NSView)] = []
        if let single {
            let values = try? single.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey, .contentAccessDateKey])
            datePairs = [
                (String(localized: "Created"), textValue(Format.longDate(values?.creationDate))),
                (String(localized: "Modified"), textValue(Format.longDate(values?.contentModificationDate))),
                (String(localized: "Accessed"), textValue(Format.longDate(values?.contentAccessDate))),
            ]
        }

        let locked = NSButton(checkboxWithTitle: String(localized: "Read-only (Locked)"), target: self, action: #selector(toggleLocked(_:)))
        let hidden = NSButton(checkboxWithTitle: String(localized: "Hidden"), target: self, action: #selector(toggleHidden(_:)))
        lockedCheckbox = locked
        hiddenCheckbox = hidden
        locked.allowsMixedState = true
        hidden.allowsMixedState = true
        refreshAttributeCheckboxes()
        let attributes = NSStackView(views: [locked, hidden])
        attributes.orientation = .horizontal
        attributes.spacing = 16
        var attrPairs: [(String, NSView)] = [(String(localized: "Attributes"), attributes)]
        if single != nil, let item = items.first, !item.tags.isEmpty {
            let tagRow = NSStackView()
            tagRow.orientation = .horizontal
            tagRow.alignment = .centerY
            tagRow.spacing = 6
            if let dots = FinderTags.dotsImage(for: item.tags, diameter: 8, maxCount: 5) {
                let dotsView = NSImageView(image: dots)
                dotsView.imageScaling = .scaleNone
                tagRow.addArrangedSubview(dotsView)
            }
            tagRow.addArrangedSubview(textValue(item.tags.map(\.displayName).joined(separator: ", ")))
            attrPairs.append((String(localized: "Tags"), tagRow))
        }

        var sections: [NSView] = [header, makeDivider(), makeGrid(typePairs), makeDivider(), makeGrid(storagePairs)]
        if !datePairs.isEmpty {
            sections.append(makeDivider())
            sections.append(makeGrid(datePairs))
        }
        sections.append(makeDivider())
        sections.append(makeGrid(attrPairs))

        let stack = NSStackView(views: sections)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 10
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 18, bottom: 14, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false
        for section in sections where section === header || section is NSBox || section is NSGridView {
            section.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true
        }

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 432, height: 360))
        container.autoresizingMask = [.width, .height]
        container.addSubview(stack)
        let bottom = stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            bottom,
        ])
        return container
    }

    // MARK: Details Tab (EXIF / Media Metadata + SHA-256 / MD5 Checksums)

    private func buildDetailsTab(url: URL, item: FileItem) -> NSView {
        func makeCaptionBodyRow(_ label: String, _ value: String) -> [NSView] {
            let caption = NSTextField.label(label + ":", color: .secondaryLabelColor)
            caption.alignment = .right
            let body = NSTextField.label(value)
            body.isSelectable = true
            body.lineBreakMode = .byTruncatingMiddle
            body.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            return [caption, body]
        }

        func makeMetadataGrid(_ rows: [[NSView]]) -> NSGridView {
            let grid = NSGridView(views: rows)
            grid.column(at: 0).xPlacement = .trailing
            grid.column(at: 0).width = 110
            grid.rowSpacing = 6
            grid.columnSpacing = 10
            grid.translatesAutoresizingMaskIntoConstraints = false
            return grid
        }

        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
        stack.translatesAutoresizingMaskIntoConstraints = false

        let metadataSection = NSStackView()
        metadataSection.orientation = .vertical
        metadataSection.alignment = .leading
        metadataSection.spacing = 6
        metadataSection.translatesAutoresizingMaskIntoConstraints = false

        if let typeID = item.contentType?.identifier {
            let typeGrid = makeMetadataGrid([makeCaptionBodyRow(String(localized: "Content Type"), typeID)])
            metadataSection.addArrangedSubview(typeGrid)
            typeGrid.widthAnchor.constraint(equalTo: metadataSection.widthAnchor).isActive = true
        }
        if !item.isFolder {
            let asyncContainer = NSStackView()
            asyncContainer.orientation = .vertical
            asyncContainer.alignment = .leading
            asyncContainer.translatesAutoresizingMaskIntoConstraints = false
            asyncContainer.isHidden = true
            metadataSection.addArrangedSubview(asyncContainer)
            asyncContainer.widthAnchor.constraint(equalTo: metadataSection.widthAnchor).isActive = true

            let flag = cancelFlag
            DispatchQueue.global(qos: .userInitiated).async { [weak asyncContainer] in
                guard !flag.isCancelled else { return }
                let pairs = Self.readDetailsMetadata(for: url)
                guard !flag.isCancelled, !pairs.isEmpty else { return }
                DispatchQueue.main.async {
                    guard !flag.isCancelled, let asyncContainer else { return }
                    let rows = pairs.map { makeCaptionBodyRow($0.0, $0.1) }
                    let asyncGrid = makeMetadataGrid(rows)
                    asyncContainer.addArrangedSubview(asyncGrid)
                    asyncGrid.widthAnchor.constraint(equalTo: asyncContainer.widthAnchor).isActive = true
                    asyncContainer.isHidden = false
                }
            }
        }
        if !metadataSection.arrangedSubviews.isEmpty {
            stack.addArrangedSubview(metadataSection)
            metadataSection.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true
        }

        if !item.isFolder {
            let sep = NSBox()
            sep.boxType = .separator
            stack.addArrangedSubview(sep)
            sep.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true

            let hashTitle = NSTextField.label(String(localized: "Checksums"), size: 12, weight: .semibold)
            stack.addArrangedSubview(hashTitle)

            sha256Field.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
            sha256Field.isSelectable = true
            sha256Field.lineBreakMode = .byTruncatingMiddle
            sha256Field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            sha256Field.setContentHuggingPriority(.defaultLow, for: .horizontal)
            md5Field.font = .monospacedSystemFont(ofSize: 10.5, weight: .regular)
            md5Field.isSelectable = true
            md5Field.lineBreakMode = .byTruncatingMiddle
            md5Field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            md5Field.setContentHuggingPriority(.defaultLow, for: .horizontal)

            copyShaButton.controlSize = .small
            copyShaButton.bezelStyle = .rounded
            copyShaButton.target = self
            copyShaButton.action = #selector(copySha256)
            copyShaButton.isEnabled = false
            copyShaButton.setContentCompressionResistancePriority(.required, for: .horizontal)
            copyShaButton.setContentHuggingPriority(.required, for: .horizontal)

            copyMd5Button.controlSize = .small
            copyMd5Button.bezelStyle = .rounded
            copyMd5Button.target = self
            copyMd5Button.action = #selector(copyMd5)
            copyMd5Button.isEnabled = false
            copyMd5Button.setContentCompressionResistancePriority(.required, for: .horizontal)
            copyMd5Button.setContentHuggingPriority(.required, for: .horizontal)

            let shaCaption = NSTextField.label("SHA-256:", size: 11, color: .secondaryLabelColor)
            shaCaption.setContentCompressionResistancePriority(.required, for: .horizontal)
            shaCaption.setContentHuggingPriority(.required, for: .horizontal)
            let md5Caption = NSTextField.label("MD5:", size: 11, color: .secondaryLabelColor)
            md5Caption.setContentCompressionResistancePriority(.required, for: .horizontal)
            md5Caption.setContentHuggingPriority(.required, for: .horizontal)

            let shaRow = NSStackView(views: [shaCaption, sha256Field, copyShaButton])
            shaRow.spacing = 6
            let md5Row = NSStackView(views: [md5Caption, md5Field, copyMd5Button])
            md5Row.spacing = 6
            stack.addArrangedSubview(shaRow)
            stack.addArrangedSubview(md5Row)
            shaRow.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true
            md5Row.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -36).isActive = true

            hashButton.bezelStyle = .rounded
            hashButton.controlSize = .small
            hashButton.target = self
            hashButton.action = #selector(calculateChecksums)
            stack.addArrangedSubview(hashButton)
        }

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 432, height: 360))
        container.autoresizingMask = [.width, .height]
        container.addSubview(stack)
        let bottom = stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            bottom,
        ])
        return container
    }

    private static func readDetailsMetadata(for url: URL) -> [(String, String)] {
        var pairs: [(String, String)] = []
        if let source = CGImageSourceCreateWithURL(url as CFURL, nil),
           let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] {
            if let w = props[kCGImagePropertyPixelWidth] as? Int,
               let h = props[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 {
                pairs.append((String(localized: "Dimensions"), "\(w) × \(h) px"))
            }
            if let colorModel = props[kCGImagePropertyColorModel] as? String {
                pairs.append((String(localized: "Color model"), colorModel))
            }
            if let dpi = props[kCGImagePropertyDPIWidth] as? Double, dpi > 0 {
                pairs.append((String(localized: "Resolution"), "\(Int(dpi.rounded())) DPI"))
            }
            if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
                let make = tiff[kCGImagePropertyTIFFMake] as? String
                let model = tiff[kCGImagePropertyTIFFModel] as? String
                let camera = [make, model].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ")
                if !camera.isEmpty { pairs.append((String(localized: "Camera"), camera)) }
            }
            if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
                if let fNumber = exif[kCGImagePropertyExifFNumber] as? Double {
                    pairs.append((String(localized: "Aperture"), String(format: "f/%.1f", fNumber)))
                }
                if let focal = exif[kCGImagePropertyExifFocalLength] as? Double {
                    pairs.append((String(localized: "Focal length"), String(format: "%.0f mm", focal)))
                }
                if let iso = (exif[kCGImagePropertyExifISOSpeedRatings] as? [Int])?.first {
                    pairs.append(("ISO", "\(iso)"))
                }
            }
        } else if let mdItem = MDItemCreateWithURL(kCFAllocatorDefault, url as CFURL) {
            if let w = MDItemCopyAttribute(mdItem, kMDItemPixelWidth) as? Int,
               let h = MDItemCopyAttribute(mdItem, kMDItemPixelHeight) as? Int, w > 0, h > 0 {
                pairs.append((String(localized: "Dimensions"), "\(w) × \(h) px"))
            }
            if let duration = MDItemCopyAttribute(mdItem, kMDItemDurationSeconds) as? Double, duration > 0 {
                let total = Int(duration.rounded())
                let text = total >= 3600
                    ? String(format: "%d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
                    : String(format: "%02d:%02d", total / 60, total % 60)
                pairs.append((String(localized: "Duration"), text))
            }
            if let pages = MDItemCopyAttribute(mdItem, kMDItemNumberOfPages) as? Int, pages > 0 {
                pairs.append((String(localized: "Pages"), "\(pages)"))
            }
        }
        return pairs
    }

    @objc private func calculateChecksums() {
        guard let url = single else { return }
        hashButton.isEnabled = false
        copyShaButton.isEnabled = false
        copyMd5Button.isEnabled = false
        sha256Field.stringValue = String(localized: "Calculating…")
        md5Field.stringValue = String(localized: "Calculating…")
        let flag = cancelFlag
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let handle: FileHandle
            do {
                handle = try FileHandle(forReadingFrom: url)
            } catch {
                DispatchQueue.main.async {
                    guard !flag.isCancelled, let self else { return }
                    self.sha256Field.stringValue = String(localized: "Unavailable")
                    self.md5Field.stringValue = String(localized: "Unavailable")
                    self.hashButton.isEnabled = true
                    FileOperationService.shared.present(error, window: self.window)
                }
                return
            }
            defer { try? handle.close() }
            var sha = SHA256()
            var md5 = Insecure.MD5()
            while !flag.isCancelled {
                do {
                    guard let chunk = try handle.read(upToCount: 1024 * 1024), !chunk.isEmpty else { break }
                    sha.update(data: chunk)
                    md5.update(data: chunk)
                } catch {
                    DispatchQueue.main.async {
                        guard !flag.isCancelled, let self else { return }
                        self.sha256Field.stringValue = String(localized: "Unavailable")
                        self.md5Field.stringValue = String(localized: "Unavailable")
                        self.copyShaButton.isEnabled = false
                        self.copyMd5Button.isEnabled = false
                        self.hashButton.isEnabled = true
                        FileOperationService.shared.present(error, window: self.window)
                    }
                    return
                }
            }
            guard !flag.isCancelled else { return }
            let shaHex = sha.finalize().map { String(format: "%02x", $0) }.joined()
            let md5Hex = md5.finalize().map { String(format: "%02x", $0) }.joined()
            DispatchQueue.main.async {
                guard !flag.isCancelled, let self else { return }
                self.sha256Field.stringValue = shaHex
                self.md5Field.stringValue = md5Hex
                self.copyShaButton.isEnabled = true
                self.copyMd5Button.isEnabled = true
                self.hashButton.isEnabled = true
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

        let container = NSView(frame: NSRect(x: 0, y: 0, width: 432, height: 360))
        container.autoresizingMask = [.width, .height]
        container.addSubview(stack)
        let bottom = stack.bottomAnchor.constraint(lessThanOrEqualTo: container.bottomAnchor)
        bottom.priority = .defaultHigh
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            bottom,
        ])
        return container
    }

    private func updateOctalLabel(mode: Int) {
        octalLabel.stringValue = String(localized: "POSIX mode: \(String(format: "%04o", mode & 0o7777))")
    }

    @objc private func permissionChanged() {
        guard let url = single else { return }
        var rwxMode = 0
        for (bit, button) in permCheckboxes where button.state == .on {
            rwxMode |= bit
        }
        let currentMode = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) ?? 0)
        let newMode = (currentMode & ~0o777) | rwxMode
        do {
            try FileManager.default.setAttributes([.posixPermissions: newMode], ofItemAtPath: url.path)
            updateOctalLabel(mode: newMode)
        } catch {
            let actualMode = ((try? FileManager.default.attributesOfItem(atPath: url.path)[.posixPermissions] as? Int) ?? currentMode)
            for (bit, button) in permCheckboxes {
                button.state = (actualMode & bit) != 0 ? .on : .off
            }
            updateOctalLabel(mode: actualMode)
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
                if flag.isCancelled { return }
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
                        DispatchQueue.main.async {
                            guard !flag.isCancelled, let self else { return }
                            self.showSize(snapshot, done: false)
                        }
                    }
                }
            }
            guard !flag.isCancelled else { return }
            let snapshot = (bytes, allocated, fileCount, folderCount)
            DispatchQueue.main.async {
                guard !flag.isCancelled, let self else { return }
                self.showSize(snapshot, done: true)
            }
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

    private func refreshAttributeCheckboxes() {
        let flags = urls.compactMap { try? $0.resourceValues(forKeys: [.isUserImmutableKey, .isHiddenKey]) }
        lockedCheckbox?.state = state(flags.map { $0.isUserImmutable ?? false })
        hiddenCheckbox?.state = state(flags.map { $0.isHidden ?? false })
    }

    private func apply(_ change: (inout URLResourceValues) -> Void) {
        var failed = false
        for var url in urls {
            var values = URLResourceValues()
            change(&values)
            do {
                try url.setResourceValues(values)
            } catch {
                failed = true
                FileOperationService.shared.present(error, window: window)
                break
            }
        }
        if failed {
            refreshAttributeCheckboxes()
        }
        let folders = Array(Set(urls.map { $0.parentFolder.pathKey })).map { URL(fileURLWithPath: $0, isDirectory: true) }
        NotificationCenter.default.post(name: .arborFoldersChanged, object: nil, userInfo: ["folders": folders])
    }

    @objc private func okPressed() {
        if let single, let field = nameField, field.isEditable {
            let typed = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !typed.isEmpty && typed != originalName {
                guard let renamed = FileOperationService.shared.rename(single, to: typed, window: window) else {
                    return
                }
                urls = [renamed]
                originalName = renamed.lastPathComponent
            }
        }
        window?.close()
    }

    @objc private func closeWindow() {
        window?.close()
    }

    func windowWillClose(_ notification: Notification) {
        cancelFlag.cancel()
        PropertiesWindowController.open.removeAll { $0 === self }
    }
}
