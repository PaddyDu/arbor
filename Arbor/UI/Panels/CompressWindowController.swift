import AppKit

/// 7-Zip–styled "Add to Archive" dialog: format, compression level, method, dictionary size,
/// split volumes, solid archive, metadata filtering, delete-after-compression, and password encryption.
final class CompressWindowController: NSWindowController, NSWindowDelegate {
    private let sources: [URL]
    private var destinationFolder: URL
    private let has7zCLI = ArchiveService.sevenZipExecutablePath() != nil

    private let archiveField = NSTextField()
    private let browseButton = NSButton(title: "…", target: nil, action: nil)
    private let formatPopup = NSPopUpButton()
    private let levelPopup = NSPopUpButton()
    private let methodPopup = NSPopUpButton()
    private let dictPopup = NSPopUpButton()
    private let splitCombo = NSComboBox()

    private let solidCheck = NSButton(checkboxWithTitle: String(localized: "Create solid archive"), target: nil, action: nil)
    private let metadataCheck = NSButton(checkboxWithTitle: String(localized: "Exclude macOS metadata (.DS_Store)"), target: nil, action: nil)
    private let deleteCheck = NSButton(checkboxWithTitle: String(localized: "Delete files after compression"), target: nil, action: nil)

    private let passwordSecure = NSSecureTextField()
    private let passwordPlain = NSTextField()
    private let confirmSecure = NSSecureTextField()
    private let confirmPlain = NSTextField()
    private let showPasswordCheck = NSButton(checkboxWithTitle: String(localized: "Show password"), target: nil, action: nil)
    let encryptNamesCheck = NSButton(checkboxWithTitle: String(localized: "Encrypt file names"), target: nil, action: nil)
    let engineNote: NSTextField = {
        let label = NSTextField(wrappingLabelWithString: "")
        label.font = .systemFont(ofSize: 11)
        label.textColor = .secondaryLabelColor
        label.maximumNumberOfLines = 0
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }()

    private var availableMethods: [CompressionMethod] = []
    private var result: ArchiveCompressionOptions?

    private static let dictChoices: [(title: String, arg: String)] = [
        (String(localized: "Default"), ""),
        ("16 MB", "16m"),
        ("32 MB", "32m"),
        ("64 MB", "64m"),
        ("128 MB", "128m"),
        ("256 MB", "256m"),
    ]

    private static let splitChoices: [(title: String, arg: String)] = [
        (String(localized: "None"), ""),
        ("10M", "10m"),
        ("100M", "100m"),
        ("700M - CD", "700m"),
        ("1G", "1g"),
        ("4G - FAT32", "4g"),
    ]

    static func run(for sources: [URL], defaultFormat: ArchiveFormat = .sevenZip) -> ArchiveCompressionOptions? {
        guard !sources.isEmpty else { return nil }
        let controller = CompressWindowController(sources: sources, defaultFormat: defaultFormat)
        NSApp.runModal(for: controller.window!)
        controller.window?.orderOut(nil)
        return controller.result
    }

    init(sources: [URL], defaultFormat: ArchiveFormat = .sevenZip) {
        self.sources = sources
        self.destinationFolder = sources[0].parentFolder
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 420),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = String(localized: "Add to Archive")
        panel.isReleasedWhenClosed = false
        super.init(window: panel)
        panel.delegate = self
        build(defaultFormat: defaultFormat)
        panel.center()
    }

    func windowWillClose(_ notification: Notification) {
        if NSApp.modalWindow === window {
            NSApp.stopModal()
        }
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private func build(defaultFormat: ArchiveFormat) {
        guard let window else { return }

        let first = sources[0]
        let isFolder = (try? first.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        let baseName = sources.count == 1
            ? NameGenerator.split(first.lastPathComponent, isFolder: isFolder).base
            : destinationFolder.lastPathComponent
        let initialName = NameGenerator.uniqueName(base: baseName.isEmpty ? "Archive" : baseName, ext: defaultFormat.fileExtension) {
            FileManager.default.fileExists(atPath: destinationFolder.appendingPathComponent($0).path)
        }

        archiveField.stringValue = initialName
        archiveField.font = .systemFont(ofSize: 13)
        browseButton.bezelStyle = .rounded
        browseButton.target = self
        browseButton.action = #selector(browseDestination)
        browseButton.widthAnchor.constraint(equalToConstant: 34).isActive = true

        let archiveHeader = NSTextField.label(String(localized: "Archive:"), size: 12, weight: .medium, color: .secondaryLabelColor)
        let archiveRow = NSStackView(views: [archiveField, browseButton])
        archiveRow.spacing = 6
        let archiveSection = NSStackView(views: [archiveHeader, archiveRow])
        archiveSection.orientation = .vertical
        archiveSection.alignment = .leading
        archiveSection.spacing = 4

        // Format / Level / Method / Dictionary / Split (Left column)
        for fmt in ArchiveFormat.allCases { formatPopup.addItem(withTitle: fmt.shortName) }
        if let idx = ArchiveFormat.allCases.firstIndex(of: defaultFormat) { formatPopup.selectItem(at: idx) }
        formatPopup.target = self
        formatPopup.action = #selector(formatChanged)

        for lvl in CompressionLevel.allCases { levelPopup.addItem(withTitle: lvl.title) }
        if let idx = CompressionLevel.allCases.firstIndex(of: .normal) { levelPopup.selectItem(at: idx) }
        levelPopup.target = self
        levelPopup.action = #selector(refreshControls)

        methodPopup.target = self
        methodPopup.action = #selector(refreshControls)

        for d in Self.dictChoices { dictPopup.addItem(withTitle: d.title) }

        splitCombo.isEditable = true
        splitCombo.completes = false
        for s in Self.splitChoices { splitCombo.addItem(withObjectValue: s.title) }
        splitCombo.selectItem(at: 0)

        func row(_ caption: String, _ control: NSView) -> [NSView] {
            let lbl = NSTextField.label(caption, size: 12, color: .secondaryLabelColor)
            lbl.alignment = .right
            return [lbl, control]
        }

        let leftGrid = NSGridView(views: [
            row(String(localized: "Archive format:"), formatPopup),
            row(String(localized: "Compression level:"), levelPopup),
            row(String(localized: "Compression method:"), methodPopup),
            row(String(localized: "Dictionary size:"), dictPopup),
            row(String(localized: "Split to volumes:"), splitCombo),
        ])
        leftGrid.column(at: 0).xPlacement = .trailing
        leftGrid.column(at: 0).width = 128
        leftGrid.column(at: 1).width = 166
        leftGrid.rowSpacing = 10
        leftGrid.columnSpacing = 10

        // Options Box (Right top)
        solidCheck.state = .on
        metadataCheck.state = .on
        deleteCheck.state = .off
        let optionsBox = makeBox(title: String(localized: "Options"), views: [solidCheck, metadataCheck, deleteCheck])

        // Encryption Box (Right bottom)
        passwordPlain.isHidden = true
        confirmPlain.isHidden = true
        let pwStack = NSView()
        pwStack.translatesAutoresizingMaskIntoConstraints = false
        let cfStack = NSView()
        cfStack.translatesAutoresizingMaskIntoConstraints = false
        for (container, sec, plain) in [(pwStack, passwordSecure, passwordPlain), (cfStack, confirmSecure, confirmPlain)] {
            sec.translatesAutoresizingMaskIntoConstraints = false
            plain.translatesAutoresizingMaskIntoConstraints = false
            container.addSubview(sec)
            container.addSubview(plain)
            NSLayoutConstraint.activate([
                container.heightAnchor.constraint(equalToConstant: 22),
                sec.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                sec.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                sec.topAnchor.constraint(equalTo: container.topAnchor),
                sec.bottomAnchor.constraint(equalTo: container.bottomAnchor),
                plain.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                plain.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                plain.topAnchor.constraint(equalTo: container.topAnchor),
                plain.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }
        showPasswordCheck.target = self
        showPasswordCheck.action = #selector(toggleShowPassword)

        let encBox = makeBox(title: String(localized: "Encryption"), views: [
            NSTextField.label(String(localized: "Enter password:"), size: 11.5, color: .secondaryLabelColor),
            pwStack,
            NSTextField.label(String(localized: "Reenter password:"), size: 11.5, color: .secondaryLabelColor),
            cfStack,
            showPasswordCheck,
            encryptNamesCheck,
            engineNote,
        ])

        let rightCol = NSStackView(views: [optionsBox, encBox])
        rightCol.orientation = .vertical
        rightCol.alignment = .leading
        rightCol.spacing = 12
        optionsBox.widthAnchor.constraint(equalTo: rightCol.widthAnchor).isActive = true
        encBox.widthAnchor.constraint(equalTo: rightCol.widthAnchor).isActive = true

        let columns = NSStackView(views: [leftGrid, rightCol])
        columns.orientation = .horizontal
        columns.alignment = .top
        columns.spacing = 18

        // Footer
        let summary = NSTextField.label(String(localized: "Compressing \(Format.items(sources.count))"), size: 12, color: .secondaryLabelColor)
        let cancel = NSButton(title: String(localized: "Cancel"), target: self, action: #selector(cancelPressed))
        cancel.keyEquivalent = "\u{1b}"
        let ok = NSButton(title: String(localized: "OK"), target: self, action: #selector(okPressed))
        ok.keyEquivalent = "\r"
        cancel.widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true
        ok.widthAnchor.constraint(greaterThanOrEqualToConstant: 80).isActive = true

        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let footer = NSStackView(views: [summary, spacer, cancel, ok])
        footer.orientation = .horizontal
        footer.alignment = .centerY
        footer.spacing = 8

        let rootStack = NSStackView(views: [archiveSection, columns, footer])
        rootStack.orientation = .vertical
        rootStack.alignment = .leading
        rootStack.spacing = 16
        rootStack.edgeInsets = NSEdgeInsets(top: 18, left: 20, bottom: 16, right: 20)
        rootStack.translatesAutoresizingMaskIntoConstraints = false

        let content = WindowBackgroundView()
        content.addSubview(rootStack)
        NSLayoutConstraint.activate([
            rootStack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            rootStack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            rootStack.topAnchor.constraint(equalTo: content.topAnchor),
            rootStack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            archiveSection.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -40),
            archiveRow.widthAnchor.constraint(equalTo: archiveSection.widthAnchor),
            columns.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -40),
            rightCol.widthAnchor.constraint(equalToConstant: 264),
            footer.widthAnchor.constraint(equalTo: rootStack.widthAnchor, constant: -40),
            content.widthAnchor.constraint(equalToConstant: 626),
        ])
        window.contentView = content
        populateMethods()
        refreshControls()
    }

    private func makeBox(title: String, views: [NSView]) -> NSBox {
        let box = NSBox()
        box.title = title
        box.titleFont = .systemFont(ofSize: 12, weight: .medium)
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 8, right: 10)
        stack.translatesAutoresizingMaskIntoConstraints = false
        let container = box.contentView ?? NSView()
        container.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            stack.topAnchor.constraint(equalTo: container.topAnchor),
            stack.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        for v in views where !(v is NSButton) && (!(v is NSTextField && (v as! NSTextField).isEditable == false) || (v as? NSTextField)?.maximumNumberOfLines == 0) {
            v.widthAnchor.constraint(equalTo: stack.widthAnchor, constant: -20).isActive = true
        }
        return box
    }

    private var selectedFormat: ArchiveFormat {
        ArchiveFormat.allCases[max(0, formatPopup.indexOfSelectedItem)]
    }

    private var selectedLevel: CompressionLevel {
        CompressionLevel.allCases[max(0, levelPopup.indexOfSelectedItem)]
    }

    private var selectedMethod: CompressionMethod {
        guard availableMethods.indices.contains(methodPopup.indexOfSelectedItem) else { return .deflate }
        return availableMethods[methodPopup.indexOfSelectedItem]
    }

    private func populateMethods() {
        availableMethods = CompressionMethod.supported(for: selectedFormat, has7zCLI: has7zCLI)
        methodPopup.removeAllItems()
        for m in availableMethods { methodPopup.addItem(withTitle: m.rawValue) }
        methodPopup.selectItem(at: 0)
    }

    @objc private func formatChanged() {
        let fmt = selectedFormat
        let current = archiveField.stringValue.trimmingCharacters(in: .whitespaces)
        let dummyURL = URL(fileURLWithPath: current.isEmpty ? "Archive" : current)
        let base = ArchiveFormat.strippedBaseName(for: dummyURL)
        archiveField.stringValue = "\(base.isEmpty ? "Archive" : base).\(fmt.fileExtension)"
        populateMethods()
        refreshControls()
    }

    @objc private func refreshControls() {
        let fmt = selectedFormat
        let isStore = selectedLevel == .store || fmt == .tar
        levelPopup.isEnabled = fmt != .tar
        methodPopup.isEnabled = !isStore && availableMethods.count > 1
        dictPopup.isEnabled = fmt == .sevenZip && !isStore && has7zCLI
        solidCheck.isEnabled = fmt == .sevenZip && !isStore && has7zCLI
        splitCombo.isEnabled = fmt == .zip || (fmt == .sevenZip && has7zCLI)

        let supportsPassword = fmt == .zip || (fmt == .sevenZip && has7zCLI)
        passwordSecure.isEnabled = supportsPassword
        passwordPlain.isEnabled = supportsPassword
        confirmSecure.isEnabled = supportsPassword
        confirmPlain.isEnabled = supportsPassword
        showPasswordCheck.isEnabled = supportsPassword
        encryptNamesCheck.isEnabled = fmt == .sevenZip && has7zCLI

        if fmt == .sevenZip {
            engineNote.stringValue = has7zCLI
                ? String(localized: "Engine: 7-Zip CLI (AES-256 supported)")
                : String(localized: "Engine: Built-in macOS 7z (install p7zip for passwords)")
        } else if fmt == .zip {
            engineNote.stringValue = String(localized: "Engine: Native ZIP")
        } else {
            engineNote.stringValue = String(localized: "TAR formats do not support encryption")
        }
    }

    @objc private func toggleShowPassword() {
        let show = showPasswordCheck.state == .on
        if show {
            passwordPlain.stringValue = passwordSecure.stringValue
            confirmPlain.stringValue = confirmSecure.stringValue
        } else {
            passwordSecure.stringValue = passwordPlain.stringValue
            confirmSecure.stringValue = confirmPlain.stringValue
        }
        passwordSecure.isHidden = show
        confirmSecure.isHidden = show
        passwordPlain.isHidden = !show
        confirmPlain.isHidden = !show
    }

    @objc private func browseDestination() {
        let panel = NSSavePanel()
        panel.directoryURL = destinationFolder
        panel.nameFieldStringValue = archiveField.stringValue
        guard panel.runModal() == .OK, let url = panel.url else { return }
        destinationFolder = url.deletingLastPathComponent()
        archiveField.stringValue = url.lastPathComponent
        if let detected = ArchiveFormat.detect(for: url),
           let idx = ArchiveFormat.allCases.firstIndex(of: detected) {
            formatPopup.selectItem(at: idx)
            populateMethods()
            refreshControls()
        }
    }

    @objc private func okPressed() {
        let name = archiveField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if let invalidMessage = NameGenerator.validate(name) {
            let alert = NSAlert()
            alert.messageText = String(localized: "Invalid archive name.")
            alert.informativeText = invalidMessage
            alert.runModal()
            return
        }

        let destinationURL = destinationFolder.appendingPathComponent(name)
        var st = stat()
        if lstat(destinationURL.path, &st) == 0 {
            let alert = NSAlert()
            alert.messageText = String(localized: "“\(name)” already exists.")
            alert.informativeText = String(localized: "Do you want to replace it?")
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Replace"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }

        let pw: String
        if passwordSecure.isEnabled {
            let rawPw = showPasswordCheck.state == .on ? passwordPlain.stringValue : passwordSecure.stringValue
            let cf = showPasswordCheck.state == .on ? confirmPlain.stringValue : confirmSecure.stringValue
            if rawPw != cf {
                let alert = NSAlert()
                alert.messageText = String(localized: "Passwords do not match.")
                alert.informativeText = String(localized: "Please enter the same password in both fields.")
                alert.runModal()
                return
            }
            pw = rawPw
        } else {
            pw = ""
        }

        let dictArg = (dictPopup.isEnabled && Self.dictChoices.indices.contains(dictPopup.indexOfSelectedItem))
            ? Self.dictChoices[dictPopup.indexOfSelectedItem].arg
            : ""

        let splitArg: String
        if splitCombo.isEnabled {
            let rawSplit = splitCombo.stringValue.trimmingCharacters(in: .whitespaces)
            if let preset = Self.splitChoices.first(where: { $0.title == rawSplit }) {
                splitArg = preset.arg
            } else {
                splitArg = rawSplit.lowercased()
            }
            if !splitArg.isEmpty && !ArchiveService.isValidVolumeSize(splitArg) {
                let alert = NSAlert()
                alert.messageText = String(localized: "Invalid split volume size.")
                alert.informativeText = String(localized: "Use a number followed by b, k, m, g, or t (for example 100m).")
                alert.runModal()
                return
            }
        } else {
            splitArg = ""
        }

        result = ArchiveCompressionOptions(
            archiveName: name,
            destinationFolder: destinationFolder,
            format: selectedFormat,
            level: selectedLevel,
            method: selectedMethod,
            dictionarySize: dictArg,
            solidArchive: solidCheck.isEnabled && solidCheck.state == .on,
            splitVolumeSize: splitArg,
            password: pw,
            encryptFileNames: encryptNamesCheck.isEnabled && encryptNamesCheck.state == .on && !pw.isEmpty,
            deleteAfterCompression: deleteCheck.state == .on,
            excludeMacMetadata: metadataCheck.state == .on
        )
        NSApp.stopModal()
    }

    @objc private func cancelPressed() {
        result = nil
        NSApp.stopModal()
    }
}
