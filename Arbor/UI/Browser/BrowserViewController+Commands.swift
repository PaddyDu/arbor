import AppKit
import Quartz

/// Every command a user can run, whether from the menu bar, command bar, a context menu or a shortcut.
/// Context-menu items carry their target URLs in `representedObject` as `[URL]`.
extension BrowserViewController: NSMenuItemValidation {
    // MARK: Targets

    /// The items a command acts on: the context-menu target, the tree's folder when the tree has focus,
    /// or the selection in the folder view.
    func targetURLs(_ sender: Any?) -> [URL] {
        if let item = sender as? NSMenuItem, let urls = item.representedObject as? [URL] { return urls }
        if navigationPane.hasFocus {
            guard let node = navigationPane.selectedNode, node.kind != .thisMac, let url = node.url else { return [] }
            return [url]
        }
        return selectedContentItems.map(\.url)
    }

    func targetItems(_ sender: Any?) -> [FileItem] {
        let urls = targetURLs(sender)
        return urls.compactMap { url in
            if url.scheme == ArchiveService.entryScheme {
                return items.first { $0.url == url }
            }
            return FileItem(url: url)
        }
    }

    /// Where Paste puts things: a folder you right-clicked, the tree's folder when it has focus, or the current folder.
    func pasteDestination(_ sender: Any?) -> URL? {
        if let item = sender as? NSMenuItem, let urls = item.representedObject as? [URL] {
            guard urls.count == 1, let folder = FileItem(url: urls[0])?.folderURL else { return nil }
            return folder
        }
        if navigationPane.hasFocus, let url = navigationPane.selectedURL { return url }
        return location.folderURL
    }

    func isRemovable(_ url: URL) -> Bool {
        url.scheme != ArchiveService.entryScheme
            && !url.isVolumeRoot
            && !url.isTrashFolder
            && url.pathKey != FileManager.default.realHomeDirectory.pathKey
    }

    var otherDualPaneBrowser: BrowserViewController? {
        (view.window?.windowController as? BrowserWindowController)?.otherBrowser(from: self)
    }

    var otherPaneDestinationFolder: URL? {
        guard let dest = otherDualPaneBrowser?.location.folderURL, !dest.isTrashFolder else { return nil }
        return dest
    }

    private func hasRealFiles(_ urls: [URL]) -> Bool {
        !urls.isEmpty && !urls.contains(where: { $0.scheme == ArchiveService.entryScheme })
    }

    private func hasOnlyArchiveEntries(_ urls: [URL]) -> Bool {
        !urls.isEmpty && urls.allSatisfy { $0.scheme == ArchiveService.entryScheme }
    }

    // MARK: Validation

    func canPerform(_ action: Selector?, sender: Any? = nil) -> Bool {
        guard let action else { return false }
        let targets = targetURLs(sender)
        switch action {
        case #selector(openSelection(_:)):
            return !targets.isEmpty
        case #selector(copy(_:)):
            return hasRealFiles(targets) || hasOnlyArchiveEntries(targets)
        case #selector(copyAsPath(_:)), #selector(showInFinder(_:)), #selector(openFileLocation(_:)):
            return hasRealFiles(targets)
        case #selector(openFileLocationInNewTab(_:)):
            return Preferences.shared.enableTabs && hasRealFiles(targets)
        case #selector(showPackageContents(_:)):
            return hasRealFiles(targets) && targets.allSatisfy { FileItem.packageDirectoryURL(for: $0) != nil }
        case #selector(showPackageContentsInNewTab(_:)):
            return Preferences.shared.enableTabs && hasRealFiles(targets) && targets.allSatisfy { FileItem.packageDirectoryURL(for: $0) != nil }
        case #selector(copyToOtherPane(_:)):
            return otherPaneDestinationFolder != nil && (hasRealFiles(targets) || hasOnlyArchiveEntries(targets))
        case #selector(moveToOtherPane(_:)):
            return otherPaneDestinationFolder != nil && !targets.isEmpty && targets.allSatisfy(isRemovable)
        case #selector(cut(_:)):
            return !targets.isEmpty && targets.allSatisfy(isRemovable)
        case #selector(moveToTrash(_:)), #selector(deletePermanently(_:)):
            if (sender as? NSMenuItem)?.representedObject == nil, navigationPane.hasFocus { return false }
            return !targets.isEmpty && targets.allSatisfy(isRemovable)
        case #selector(duplicate(_:)):
            return !navigationPane.hasFocus && !location.isTrash && location.folderURL != nil && !targets.isEmpty && targets.allSatisfy(isRemovable)
        case #selector(paste(_:)):
            guard let dest = pasteDestination(sender), !dest.isTrashFolder else { return false }
            return FileClipboard.shared.hasFiles
        case #selector(pasteAlias(_:)):
            guard let dest = pasteDestination(sender), !dest.isTrashFolder else { return false }
            return FileClipboard.shared.hasFiles && !FileClipboard.shared.isCut
        case #selector(renameSelection(_:)):
            return !navigationPane.hasFocus && !location.isTrash && presenter != nil && !(presenter?.isRenaming ?? false) && !(presenter?.selectedItems.isEmpty ?? true)
                && (presenter?.selectedItems.allSatisfy { isRemovable($0.url) } ?? false)
        case #selector(newFolder(_:)), #selector(newTextDocument(_:)), #selector(newFromTemplate(_:)):
            return location.folderURL != nil && !location.isTrash
        case #selector(emptyTrash(_:)):
            return TrashService.shared.canEmpty
        case #selector(putBackSelection(_:)):
            return hasRealFiles(targets) && targets.allSatisfy { $0.parentFolder.isAnyTrashFolder }
        case #selector(toggleFinderTag(_:)), #selector(editFinderTags(_:)), #selector(clearFinderTags(_:)):
            return true
        case #selector(openTemplatesFolder(_:)):
            return true
        case #selector(compressToZip(_:)), #selector(compressWithFormat(_:)), #selector(addToArchive(_:)):
            let real = (sender as? NSMenuItem)?.representedObject as? ([URL], ArchiveFormat)
            let urls = real?.0 ?? targets
            return hasRealFiles(urls) && Set(urls.map { $0.parentFolder.pathKey }).count == 1 && urls.allSatisfy(isRemovable)
        case #selector(extractAll(_:)), #selector(extractHere(_:)), #selector(extractToFolder(_:)):
            return targets.count == 1 && FileItem(url: targets[0])?.isSupportedArchive == true
        case #selector(extractArchiveEntry(_:)):
            return hasOnlyArchiveEntries(targets)
        case #selector(createAlias(_:)):
            return location.folderURL != nil && hasRealFiles(targets)
        case #selector(sendToDesktop(_:)):
            return hasRealFiles(targets)
        case #selector(sendToVolume(_:)):
            return true
        case #selector(rotateImageRight(_:)), #selector(rotateImageLeft(_:)):
            return hasRealFiles(targets) && targets.allSatisfy { FileItem(url: $0)?.isImageFile == true }
        case #selector(setDesktopWallpaper(_:)):
            return targets.count == 1 && targets[0].scheme != ArchiveService.entryScheme && FileItem(url: targets[0])?.isImageFile == true
        case #selector(toggleFavorite(_:)):
            return hasRealFiles(targets)
        case #selector(zoomInLayout(_:)), #selector(zoomOutLayout(_:)):
            return !location.isThisMac
        case #selector(openInNewTab(_:)):
            return Preferences.shared.enableTabs && hasRealFiles(targets) && targets.allSatisfy { FileItem(url: $0)?.isFolder == true }
        case #selector(openInNewWindow(_:)), #selector(togglePin(_:)):
            return hasRealFiles(targets) && targets.allSatisfy { FileItem(url: $0)?.isFolder == true }
        case #selector(removeFromQuickAccess(_:)):
            return hasRealFiles(targets)
        case #selector(openInTerminal(_:)):
            return terminalFolder(sender) != nil
        case #selector(showProperties(_:)):
            return hasRealFiles(targets) || location.scopeURL != nil
        case #selector(ejectVolume(_:)):
            return targets.count == 1 && targets[0].isVolumeRoot && targets[0].pathKey != "/"
        case #selector(goBackAction(_:)):
            return history.canGoBack
        case #selector(goForwardAction(_:)):
            return history.canGoForward
        case #selector(goUpAction(_:)):
            return parentLocation(of: location) != nil
        case #selector(selectAllItemsAction(_:)), #selector(selectNone(_:)), #selector(invertSelection(_:)):
            return presenter != nil && !items.isEmpty
        case #selector(focusSearch(_:)):
            return true
        case #selector(quickLook(_:)):
            return !selectedContentItems.isEmpty
        default:
            return true
        }
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        if menuItem.representedObject == nil, view.window?.firstResponder is NSText, let action = menuItem.action {
            let textConflictingActions: Set<Selector> = [
                #selector(moveToTrash(_:)),
                #selector(deletePermanently(_:)),
                #selector(emptyTrash(_:)),
                #selector(openSelection(_:)),
                #selector(goUpAction(_:)),
                #selector(goBackAction(_:)),
                #selector(goForwardAction(_:)),
                #selector(duplicate(_:)),
                #selector(renameSelection(_:)),
                #selector(quickLook(_:)),
                #selector(selectAllItemsAction(_:)),
                #selector(selectNone(_:)),
                #selector(invertSelection(_:)),
            ]
            if textConflictingActions.contains(action) { return false }
        }
        switch menuItem.action {
        case #selector(setViewModeFromMenu(_:)):
            menuItem.state = ViewMode.allCases.indices.contains(menuItem.tag) && ViewMode.allCases[menuItem.tag] == viewSettings.viewMode ? .on : .off
            return !location.isThisMac
        case #selector(sortByFromMenu(_:)):
            menuItem.state = SortKey.allCases.indices.contains(menuItem.tag) && SortKey.allCases[menuItem.tag] == viewSettings.sort.key ? .on : .off
            return !location.isThisMac
        case #selector(groupByFromMenu(_:)):
            menuItem.state = GroupKey.allCases.indices.contains(menuItem.tag) && GroupKey.allCases[menuItem.tag] == viewSettings.groupBy ? .on : .off
            return !location.isThisMac
        case #selector(setSortAscending(_:)):
            menuItem.state = viewSettings.sort.ascending ? .on : .off
            return !location.isThisMac
        case #selector(setSortDescending(_:)):
            menuItem.state = viewSettings.sort.ascending ? .off : .on
            return !location.isThisMac
        case #selector(toggleNavigationPane(_:)):
            menuItem.state = navigationSplitItem.isCollapsed ? .off : .on
            return true
        case #selector(togglePreviewPane(_:)):
            menuItem.state = (!previewSplitItem.isCollapsed && sidePaneMode == .preview) ? .on : .off
            return true
        case #selector(toggleDetailsPane(_:)):
            menuItem.state = (!previewSplitItem.isCollapsed && sidePaneMode == .details) ? .on : .off
            return true
        case #selector(toggleFileExtensions(_:)):
            menuItem.state = Preferences.shared.showExtensions ? .on : .off
            return true
        case #selector(toggleHiddenItems(_:)):
            menuItem.state = Preferences.shared.showHidden ? .on : .off
            return true
        case #selector(toggleOption(_:)):
            guard let raw = menuItem.representedObject as? String, let option = FolderOption(rawValue: raw) else { return false }
            menuItem.state = Preferences.shared[option] ? .on : .off
            return true
        case #selector(togglePin(_:)):
            let urls = targetURLs(menuItem)
            menuItem.title = !urls.isEmpty && urls.allSatisfy(Preferences.shared.isPinned)
                ? String(localized: "Unpin from Favorites")
                : String(localized: "Pin to Favorites")
            return canPerform(menuItem.action, sender: menuItem)
        case #selector(toggleFavorite(_:)):
            let urls = targetURLs(menuItem)
            menuItem.title = !urls.isEmpty && urls.allSatisfy(Preferences.shared.isFavorite)
                ? String(localized: "Remove from Starred")
                : String(localized: "Add to Starred")
            return canPerform(menuItem.action, sender: menuItem)
        default:
            return canPerform(menuItem.action, sender: menuItem)
        }
    }

    // MARK: Open

    func open(_ items: [FileItem], inNewTab: Bool = false) {
        // Browsing inside a virtual archive folder
        if !items.isEmpty, items.allSatisfy(\.isArchiveEntry) {
            let parsed = items.compactMap { ArchiveService.parseEntryURL($0.url) }
            let folders = parsed.filter(\.isDirectory)
            let files = parsed.filter { !$0.isDirectory }
            if !files.isEmpty {
                openArchiveFiles(files)
            }
            if folders.count == 1 && files.isEmpty && !inNewTab {
                let target = Location.archive(url: folders[0].archive, innerPath: folders[0].innerPath)
                navigate(to: target)
            } else {
                for entry in folders {
                    let target = Location.archive(url: entry.archive, innerPath: entry.innerPath)
                    AppDelegate.shared.openTab(target, from: view.window)
                }
            }
            return
        }

        // Opening a supported archive (.zip, .tar, .tar.gz, .tar.bz2, .tar.xz) browses inside it as a folder.
        if items.count == 1, items[0].isSupportedArchive {
            let target = Location.archive(url: items[0].url, innerPath: "")
            if inNewTab {
                AppDelegate.shared.openTab(target, from: view.window)
            } else {
                navigate(to: target)
            }
            return
        }

        let folders = items.compactMap(\.folderURL)
        let files = items.filter { !$0.isFolder }.map(\.url)
        for file in files {
            NSWorkspace.shared.open(file)
            if Preferences.shared[.showRecentFiles] { RecentItems.shared.recordFileOpen(file) }
        }
        if !inNewTab, Preferences.shared[.openFoldersInNewWindow] {
            // "Open each folder in its own window".
            for folder in folders { AppDelegate.shared.openWindow(.folder(folder)) }
        } else if inNewTab || folders.count > 1 {
            for folder in folders { AppDelegate.shared.openTab(.folder(folder), from: view.window) }
        } else if let folder = folders.first {
            navigate(to: .folder(folder))
        }
    }

    private func openArchiveFiles(_ files: [(archive: URL, innerPath: String, isDirectory: Bool)], password: String? = nil) {
        guard let first = files.first else { return }
        Task.detached(priority: .userInitiated) { [weak self] in
            var extracted: [URL] = []
            var failed = false
            for entry in files {
                if let url = try? ArchiveService.extractSingleEntry(archive: entry.archive, innerPath: entry.innerPath, password: password) {
                    extracted.append(url)
                } else {
                    failed = true
                }
            }
            let extractedURLs = extracted
            let hadFailure = failed
            await MainActor.run { [weak self] in
                for url in extractedURLs { _ = NSWorkspace.shared.open(url) }
                guard hadFailure, extractedURLs.isEmpty, password == nil else { return }
                let format = ArchiveFormat.detect(for: first.archive)
                if ArchiveService.cachedPassword(for: first.archive) == nil,
                   format == .zip || (format == .sevenZip && ArchiveService.sevenZipExecutablePath() != nil),
                   let entered = FileOperationService.shared.promptArchivePassword(for: first.archive.lastPathComponent) {
                    self?.openArchiveFiles(files, password: entered)
                }
            }
        }
    }

    @objc func openSelection(_ sender: Any?) {
        open(targetItems(sender))
    }

    @objc func openInNewTab(_ sender: Any?) {
        for folder in targetItems(sender).compactMap(\.folderURL) {
            AppDelegate.shared.openTab(.folder(folder), from: view.window)
        }
    }

    @objc func openInNewWindow(_ sender: Any?) {
        for folder in targetItems(sender).compactMap(\.folderURL) {
            AppDelegate.shared.openWindow(.folder(folder))
        }
    }

    @objc func openFileLocation(_ sender: Any?) {
        let urls = targetURLs(sender).filter { $0.scheme != ArchiveService.entryScheme }
        guard let first = urls.first else { return }
        let parent = first.parentFolder
        let matching = Set(urls.filter { $0.parentFolder.isSameItem(as: parent) })
        navigate(to: .folder(parent), select: matching)
    }

    @objc func openFileLocationInNewTab(_ sender: Any?) {
        let urls = targetURLs(sender).filter { $0.scheme != ArchiveService.entryScheme }
        guard let first = urls.first else { return }
        let parent = first.parentFolder
        let matching = urls.filter { $0.parentFolder.isSameItem(as: parent) }
        AppDelegate.shared.openTab(.folder(parent), select: matching, from: view.window)
    }

    @objc func showPackageContents(_ sender: Any?) {
        let packages = targetURLs(sender).compactMap(FileItem.packageDirectoryURL)
        guard let first = packages.first else { return }
        if packages.count == 1 {
            navigate(to: .folder(first), enterPackage: true)
        } else {
            for pkg in packages {
                AppDelegate.shared.openTab(.folder(pkg), from: view.window)
            }
        }
    }

    @objc func showPackageContentsInNewTab(_ sender: Any?) {
        for pkg in targetURLs(sender).compactMap(FileItem.packageDirectoryURL) {
            AppDelegate.shared.openTab(.folder(pkg), from: view.window)
        }
    }

    @objc func copyToOtherPane(_ sender: Any?) {
        guard let other = otherDualPaneBrowser, let destination = otherPaneDestinationFolder else { return }
        let urls = targetURLs(sender)
        guard !urls.isEmpty else { return }
        if hasOnlyArchiveEntries(urls) {
            let entries = urls.compactMap(ArchiveService.parseEntryURL)
            FileOperationService.shared.extractArchiveEntries(entries, to: destination, window: view.window) { [weak other] created in
                other?.selectAfterOperation(created, in: destination)
            }
            return
        }
        FileOperationService.shared.transfer(urls, to: destination, move: false, window: view.window) { [weak other] created in
            other?.selectAfterOperation(created, in: destination)
        }
    }

    @objc func moveToOtherPane(_ sender: Any?) {
        guard let other = otherDualPaneBrowser, let destination = otherPaneDestinationFolder else { return }
        let urls = targetURLs(sender).filter(isRemovable)
        guard !urls.isEmpty else { return }
        selectNeighbor(afterRemoving: urls)
        FileOperationService.shared.transfer(urls, to: destination, move: true, window: view.window) { [weak other] created in
            other?.selectAfterOperation(created, in: destination)
        }
    }

    @objc func openWithApplication(_ sender: NSMenuItem) {
        guard let info = sender.representedObject as? [URL], let app = info.first else { return }
        NSWorkspace.shared.open(Array(info.dropFirst()), withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    @objc func openWithOtherApplication(_ sender: NSMenuItem) {
        guard let urls = sender.representedObject as? [URL], !urls.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.prompt = String(localized: "Open")
        panel.message = String(localized: "Choose an app to open “\(urls[0].lastPathComponent)”")
        guard panel.runModal() == .OK, let app = panel.url else { return }
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Clipboard

    @objc func copy(_ sender: Any?) {
        let urls = targetURLs(sender)
        if hasOnlyArchiveEntries(urls) {
            FileClipboard.shared.writeArchiveEntries(urls.compactMap(ArchiveService.parseEntryURL))
            return
        }
        FileClipboard.shared.write(urls, cut: false)
    }

    @objc func cut(_ sender: Any?) {
        FileClipboard.shared.write(targetURLs(sender), cut: true)
    }

    @objc func paste(_ sender: Any?) {
        guard let destination = pasteDestination(sender) else { return }
        if FileClipboard.shared.hasArchiveEntries {
            let entries = FileClipboard.shared.archiveEntries
            guard !entries.isEmpty else { return }
            FileOperationService.shared.extractArchiveEntries(entries, to: destination, window: view.window) { [weak self] created in
                self?.selectAfterOperation(created, in: destination)
            }
            return
        }
        let urls = FileClipboard.shared.fileURLs
        guard !urls.isEmpty else { return }
        let isCut = FileClipboard.shared.isCut
        FileOperationService.shared.transfer(urls, to: destination, move: isCut, window: view.window) { [weak self] created in
            if isCut, !created.isEmpty { FileClipboard.shared.clearAfterMove() }
            self?.selectAfterOperation(created, in: destination)
        }
    }

    /// Explorer's "Paste shortcut": creates Finder-compatible aliases for copied clipboard items.
    @objc func pasteAlias(_ sender: Any?) {
        guard let destination = pasteDestination(sender), !FileClipboard.shared.isCut else { return }
        let urls = FileClipboard.shared.fileURLs
        guard !urls.isEmpty else { return }
        let created = urls.compactMap { FileOperationService.shared.createAlias(for: $0, in: destination, window: view.window) }
        if !created.isEmpty { selectAfterOperation(created, in: destination) }
    }

    @objc func duplicate(_ sender: Any?) {
        guard !navigationPane.hasFocus, !location.isTrash, let folder = location.folderURL else { return }
        FileOperationService.shared.transfer(targetURLs(sender), to: folder, move: false, window: view.window) { [weak self] created in
            self?.selectAfterOperation(created, in: folder)
        }
    }

    /// Explorer's "Copy as path": each path in quotes, one per line.
    @objc func copyAsPath(_ sender: Any?) {
        let urls = targetURLs(sender)
        guard !urls.isEmpty else { return }
        FileClipboard.shared.copyText(urls.map { "\"\($0.path)\"" }.joined(separator: "\n"))
    }

    // MARK: Rename

    @objc func renameSelection(_ sender: Any?) {
        guard canPerform(#selector(renameSelection(_:))),
              let presenter, let first = presenter.selectedItems.first else { return }
        isStartingBatchRename = true
        defer { isStartingBatchRename = false }
        renameBatch = presenter.selectedItems.count > 1 ? presenter.selectedItems : []
        presenter.beginRename(first.url)
    }

    /// Commits an inline rename (single or Explorer-style batch).
    func commitRename(of item: FileItem, to typedName: String) -> Bool {
        let showExtensions = Preferences.shared.showExtensions
        var newName = typedName.trimmingCharacters(in: .whitespacesAndNewlines)
        if item.hidesExtension(showExtensions: showExtensions) {
            newName = NameGenerator.join(newName, item.fileExtension)
        }

        let batch = renameBatch
        renameBatch = []
        isCommittingLocalRename = true
        defer { isCommittingLocalRename = false }
        if batch.count > 1, batch.contains(item) {
            let base = NameGenerator.split(newName, isFolder: item.isFolder).base
            let renamed = FileOperationService.shared.batchRename(batch.map(\.url), base: base, window: view.window)
            applyLocalRenames(renamed)
            return !renamed.isEmpty
        }

        // Explorer warns only when the extension was visible (and so editable) and actually changed.
        if !item.isFolder, !item.hidesExtension(showExtensions: showExtensions) {
            let oldExtension = item.fileExtension.lowercased()
            let newExtension = NameGenerator.split(newName, isFolder: false).ext?.lowercased() ?? ""
            if oldExtension != newExtension, !confirmExtensionChange() {
                return false
            }
        }

        guard let renamed = FileOperationService.shared.rename(item.url, to: newName, window: view.window) else { return false }
        applyLocalRenames([(from: item.url, to: renamed)])
        return true
    }

    private func confirmExtensionChange() -> Bool {
        let alert = NSAlert()
        alert.messageText = String(localized: "Rename")
        alert.informativeText = String(localized: "If you change a file name extension, the file might become unusable.\n\nAre you sure you want to change it?")
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "Yes"))
        alert.addButton(withTitle: String(localized: "No"))
        return alert.runModal() == .alertFirstButtonReturn
    }

    // MARK: Delete

    @objc func moveToTrash(_ sender: Any?) {
        if (sender as? NSMenuItem)?.representedObject == nil, navigationPane.hasFocus { return }
        let urls = targetURLs(sender).filter { isRemovable($0) }
        guard !urls.isEmpty else { return }
        if location.isTrash || urls.allSatisfy({ $0.parentFolder.isAnyTrashFolder }) {
            deletePermanently(sender)
            return
        }
        selectNeighbor(afterRemoving: urls)
        FileOperationService.shared.trash(urls, window: view.window)
    }

    @objc func deletePermanently(_ sender: Any?) {
        if (sender as? NSMenuItem)?.representedObject == nil, navigationPane.hasFocus { return }
        let urls = targetURLs(sender).filter { isRemovable($0) }
        guard !urls.isEmpty else { return }
        selectNeighbor(afterRemoving: urls)
        FileOperationService.shared.deletePermanently(urls, window: view.window)
    }

    /// After deleting, Explorer selects the next item so you can keep going with the keyboard.
    private func selectNeighbor(afterRemoving urls: [URL]) {
        let removed = Set(urls.map(\.pathKey))
        guard let lastIndex = items.lastIndex(where: { removed.contains($0.url.pathKey) }) else { return }
        let after = items[(lastIndex + 1)...].first { !removed.contains($0.url.pathKey) }
        let before = items[..<lastIndex].last { !removed.contains($0.url.pathKey) }
        if let next = after ?? before { setPendingSelection([next.url]) }
    }

    // MARK: New

    @objc func newFolder(_ sender: Any?) {
        guard let folder = location.folderURL, !location.isTrash,
              let created = FileOperationService.shared.newFolder(in: folder, window: view.window) else { return }
        presenter?.focusContent()
        selectAfterOperation([created], in: folder, rename: created)
    }

    @objc func newTextDocument(_ sender: Any?) {
        guard let folder = location.folderURL, !location.isTrash,
              let created = FileOperationService.shared.newTextDocument(in: folder, window: view.window) else { return }
        presenter?.focusContent()
        selectAfterOperation([created], in: folder, rename: created)
    }

    @objc func newFromTemplate(_ sender: NSMenuItem) {
        guard let folder = location.folderURL, !location.isTrash,
              let template = sender.representedObject as? NewItemTemplate,
              let created = FileOperationService.shared.newFile(from: template, in: folder, window: view.window) else { return }
        presenter?.focusContent()
        selectAfterOperation([created], in: folder, rename: created)
    }

    @objc func openTemplatesFolder(_ sender: Any?) {
        let folder = NewItemTemplates.templatesFolderURL
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        navigate(to: .folder(folder))
    }

    // MARK: Archives (ZIP / TAR)

    @objc func compressToZip(_ sender: Any?) {
        let urls = targetURLs(sender)
        guard let folder = urls.first?.parentFolder else { return }
        FileOperationService.shared.compress(urls, format: .zip, window: view.window) { [weak self] archive in
            guard let archive else { return }
            self?.selectAfterOperation([archive], in: folder, rename: archive)
        }
    }

    @objc func addToArchive(_ sender: Any?) {
        let urls = targetURLs(sender)
        guard !urls.isEmpty, let options = CompressWindowController.run(for: urls) else { return }
        let destFolder = options.destinationFolder
        FileOperationService.shared.compress(urls, options: options, window: view.window) { [weak self] archive in
            guard let archive else { return }
            self?.selectAfterOperation([archive], in: destFolder)
        }
    }

    @objc func compressWithFormat(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? ([URL], ArchiveFormat),
              let folder = payload.0.first?.parentFolder else { return }
        FileOperationService.shared.compress(payload.0, format: payload.1, window: view.window) { [weak self] archive in
            guard let archive else { return }
            self?.selectAfterOperation([archive], in: folder, rename: archive)
        }
    }

    @objc func extractAll(_ sender: Any?) {
        guard let archive = targetURLs(sender).first else { return }
        FileOperationService.shared.extract(archive, to: nil, createSubfolder: true, window: view.window) { [weak self] folder in
            guard let folder else { return }
            self?.selectAfterOperation([folder], in: archive.parentFolder)
        }
    }

    @objc func extractHere(_ sender: Any?) {
        guard let archive = targetURLs(sender).first else { return }
        FileOperationService.shared.extract(archive, to: archive.parentFolder, createSubfolder: false, window: view.window) { [weak self] _ in
            self?.reload()
        }
    }

    @objc func extractToFolder(_ sender: Any?) {
        guard let archive = targetURLs(sender).first else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = archive.parentFolder
        panel.prompt = String(localized: "Extract")
        panel.message = String(localized: "Choose a destination folder for “\(archive.lastPathComponent)”")
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        FileOperationService.shared.extract(archive, to: dest, createSubfolder: true, window: view.window) { [weak self] folder in
            guard let folder else { return }
            self?.selectAfterOperation([folder], in: dest)
        }
    }

    @objc func extractArchiveEntry(_ sender: Any?) {
        let entries = targetURLs(sender).compactMap(ArchiveService.parseEntryURL)
        guard let first = entries.first else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.directoryURL = first.archive.parentFolder
        panel.prompt = String(localized: "Extract")
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        FileOperationService.shared.extractArchiveEntries(entries, to: dest, window: view.window) { [weak self] created in
            self?.selectAfterOperation(created, in: dest)
        }
    }

    // MARK: Aliases, Send to, Image Actions, Favorites, Zoom

    @objc func createAlias(_ sender: Any?) {
        guard let folder = location.folderURL else { return }
        let created = targetURLs(sender).compactMap { FileOperationService.shared.createAlias(for: $0, in: folder, window: view.window) }
        if !created.isEmpty { selectAfterOperation(created, in: folder) }
    }

    @objc func sendToDesktop(_ sender: Any?) {
        guard let desktop = FileManager.default.userFolderURL(.desktopDirectory) else { return }
        for url in targetURLs(sender) {
            _ = FileOperationService.shared.createAlias(for: url, in: desktop, window: view.window)
        }
    }

    @objc func sendToVolume(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? ([URL], URL) else { return }
        FileOperationService.shared.transfer(payload.0, to: payload.1, move: false, window: view.window)
    }

    @objc func rotateImageRight(_ sender: Any?) { rotateImages(targetURLs(sender), degrees: 90) }
    @objc func rotateImageLeft(_ sender: Any?) { rotateImages(targetURLs(sender), degrees: 270) }

    private func rotateImages(_ urls: [URL], degrees: Int) {
        guard !urls.isEmpty else { return }
        Task.detached(priority: .userInitiated) { [weak self] in
            var failures: [String] = []
            for url in urls {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
                process.arguments = ["-r", "\(degrees)", url.path]
                process.standardInput = FileHandle.nullDevice
                process.standardOutput = FileHandle.nullDevice
                let errPipe = Pipe()
                process.standardError = errPipe
                do {
                    try process.run()
                    process.waitUntilExit()
                    if process.terminationStatus != 0 {
                        let data = errPipe.fileHandleForReading.readDataToEndOfFile()
                        let detail = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
                        failures.append(detail.flatMap { $0.isEmpty ? nil : "\(url.lastPathComponent): \($0)" } ?? url.lastPathComponent)
                    }
                } catch {
                    failures.append("\(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            let folders = Array(Set(urls.map { $0.parentFolder.pathKey })).map { URL(fileURLWithPath: $0, isDirectory: true) }
            let failedMessages = failures
            await MainActor.run { [weak self] in
                IconCache.invalidate()
                ThumbnailProvider.shared.invalidate(urls: urls)
                NotificationCenter.default.post(name: .arborFoldersChanged, object: nil, userInfo: ["folders": folders])
                if !failedMessages.isEmpty {
                    FileOperationService.shared.showAlert(
                        message: String(localized: "Couldn't rotate image."),
                        info: failedMessages.joined(separator: "\n"),
                        window: self?.view.window
                    )
                }
            }
        }
    }

    @objc func setDesktopWallpaper(_ sender: Any?) {
        guard let url = targetURLs(sender).first, let screen = view.window?.screen ?? NSScreen.main else { return }
        do {
            try NSWorkspace.shared.setDesktopImageURL(url, for: screen, options: [:])
        } catch {
            FileOperationService.shared.present(error, window: view.window)
        }
    }

    @objc func toggleFavorite(_ sender: Any?) {
        let urls = targetURLs(sender)
        guard !urls.isEmpty else { return }
        if urls.allSatisfy(Preferences.shared.isFavorite) {
            urls.forEach(Preferences.shared.toggleFavorite)
        } else {
            for url in urls where !Preferences.shared.isFavorite(url) {
                Preferences.shared.toggleFavorite(url)
            }
        }
    }

    private static let zoomOrder: [ViewMode] = [.details, .list, .smallIcons, .mediumIcons, .largeIcons, .extraLargeIcons]

    @objc func zoomInLayout(_ sender: Any?) {
        guard !location.isThisMac else { return }
        let idx = Self.zoomOrder.firstIndex(of: viewSettings.viewMode) ?? 0
        if idx + 1 < Self.zoomOrder.count { setViewMode(Self.zoomOrder[idx + 1]) }
    }

    @objc func zoomOutLayout(_ sender: Any?) {
        guard !location.isThisMac else { return }
        let idx = Self.zoomOrder.firstIndex(of: viewSettings.viewMode) ?? 0
        if idx > 0 { setViewMode(Self.zoomOrder[idx - 1]) }
    }

    // MARK: Elsewhere

    private func terminalFolder(_ sender: Any?) -> URL? {
        let targets = targetItems(sender)
        if targets.count == 1, let folder = targets[0].folderURL { return folder }
        if let item = sender as? NSMenuItem, item.representedObject != nil { return nil }
        return location.folderURL
    }

    func openTerminal(at folder: URL) {
        guard let terminal = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Terminal") else { return }
        NSWorkspace.shared.open([folder], withApplicationAt: terminal, configuration: NSWorkspace.OpenConfiguration())
    }

    @objc func openInTerminal(_ sender: Any?) {
        guard let folder = terminalFolder(sender) else { return }
        openTerminal(at: folder)
    }

    @objc func showInFinder(_ sender: Any?) {
        let urls = targetURLs(sender)
        NSWorkspace.shared.activateFileViewerSelecting(urls.isEmpty ? [location.scopeURL].compactMap { $0 } : urls)
    }

    @objc func showProperties(_ sender: Any?) {
        var urls = targetURLs(sender).filter { $0.scheme != ArchiveService.entryScheme }
        if urls.isEmpty {
            if case .archive(let archiveURL, _) = location {
                urls = [archiveURL]
            } else if let folder = location.scopeURL {
                urls = [folder]
            }
        }
        guard !urls.isEmpty else { return }
        PropertiesWindowController.show(for: urls)
    }

    @objc func togglePin(_ sender: Any?) {
        let folders = targetItems(sender).compactMap(\.folderURL)
        guard !folders.isEmpty else { return }
        if folders.allSatisfy(Preferences.shared.isPinned) {
            folders.forEach(Preferences.shared.unpin)
        } else {
            folders.forEach(Preferences.shared.pin)
        }
    }

    @objc func removeFromQuickAccess(_ sender: Any?) {
        targetURLs(sender).forEach(RecentItems.shared.forgetFolder)
    }

    @objc func ejectVolume(_ sender: Any?) {
        guard let volume = targetURLs(sender).first else { return }
        do {
            try NSWorkspace.shared.unmountAndEjectDevice(at: volume)
            VolumeService.invalidateCache()
            NotificationCenter.default.post(name: .arborVolumesChanged, object: nil)
        } catch {
            FileOperationService.shared.present(error, window: view.window)
        }
    }

    // MARK: Network

    /// Finder's ⌘K: connect once and open the share.
    @objc func connectToServer(_ sender: Any?) {
        guard let answer = ConnectToServerDialog.run(mapping: false) else { return }
        connect(to: answer.url, remember: answer.remember, reconnect: answer.reconnect)
    }

    /// Explorer's "Map network drive": connect and keep the server on This Mac.
    @objc func mapNetworkDrive(_ sender: Any?) {
        guard let answer = ConnectToServerDialog.run(mapping: true) else { return }
        connect(to: answer.url, remember: answer.remember, reconnect: answer.reconnect)
    }

    func connect(to url: URL, remember: Bool, reconnect: Bool) {
        guard NetworkLocations.isMountable(url) else {
            NSWorkspace.shared.open(url)
            return
        }
        if remember { NetworkLocations.save(NetworkLocation(address: url.absoluteString, reconnectAtLaunch: reconnect)) }
        statusBar.setBusy(true)
        NetworkLocations.connect(url) { [weak self] result in
            guard let self else { return }
            self.statusBar.setBusy(false)
            switch result {
            case .success(let mountPoint):
                self.navigate(to: .folder(mountPoint))
            case .failure(let error as CocoaError) where error.code == .userCancelled:
                break
            case .failure(let error):
                FileOperationService.shared.present(error, window: self.view.window)
            }
        }
    }

    @objc func forgetNetworkLocation(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        NetworkLocations.forget(url.absoluteString)
    }

    @objc func connectNetworkLocation(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        connect(to: url, remember: false, reconnect: false)
    }

    // MARK: Selection

    @objc func selectAllItemsAction(_ sender: Any?) {
        presenter?.selectAllItems()
    }

    @objc func selectNone(_ sender: Any?) {
        presenter?.selectNoItems()
    }

    @objc func invertSelection(_ sender: Any?) {
        presenter?.invertSelection()
    }

    // MARK: Navigation commands

    @objc func goBackAction(_ sender: Any?) { goBack() }
    @objc func goForwardAction(_ sender: Any?) { goForward() }
    @objc func goUpAction(_ sender: Any?) { goUp() }
    @objc func goToThisMac(_ sender: Any?) { navigate(to: .thisMac) }

    /// Go menu items carry the destination folder URL in `representedObject`.
    @objc func goToFolder(_ sender: NSMenuItem) {
        if let url = sender.representedObject as? URL { navigate(to: .folder(url)) }
    }

    @objc func goBackInHistory(_ sender: NSMenuItem) { goBack(steps: sender.tag) }
    @objc func goForwardInHistory(_ sender: NSMenuItem) { goForward(steps: sender.tag) }

    @objc func refresh(_ sender: Any?) {
        IconCache.invalidate()
        ThumbnailProvider.shared.invalidateAll()
        reload()
        navigationPane.refreshAllLoaded()
    }

    @objc func focusAddressBar(_ sender: Any?) {
        addressBar.beginEditing()
    }

    @objc func focusSearch(_ sender: Any?) {
        addressBar.focusSearch()
    }

    // MARK: View commands

    @objc func setViewModeFromMenu(_ sender: NSMenuItem) {
        guard ViewMode.allCases.indices.contains(sender.tag) else { return }
        setViewMode(ViewMode.allCases[sender.tag])
    }

    @objc func sortByFromMenu(_ sender: NSMenuItem) {
        guard SortKey.allCases.indices.contains(sender.tag) else { return }
        let key = SortKey.allCases[sender.tag]
        var sort = viewSettings.sort
        if sort.key == key { sort.ascending.toggle() } else { sort = SortOrder(key: key, ascending: key == .name || key == .type) }
        setSort(sort)
    }

    @objc func groupByFromMenu(_ sender: NSMenuItem) {
        guard GroupKey.allCases.indices.contains(sender.tag) else { return }
        setGroupBy(GroupKey.allCases[sender.tag])
    }

    @objc func setSortAscending(_ sender: Any?) {
        setSort(SortOrder(key: viewSettings.sort.key, ascending: true))
    }

    @objc func setSortDescending(_ sender: Any?) {
        setSort(SortOrder(key: viewSettings.sort.key, ascending: false))
    }

    @objc func toggleNavigationPane(_ sender: Any?) {
        setNavigationPaneVisible(navigationSplitItem.isCollapsed)
    }

    @objc func togglePreviewPane(_ sender: Any?) {
        let isShowing = !previewSplitItem.isCollapsed && sidePaneMode == .preview
        setSidePane(isShowing ? .none : .preview)
    }

    @objc func toggleDetailsPane(_ sender: Any?) {
        let isShowing = !previewSplitItem.isCollapsed && sidePaneMode == .details
        setSidePane(isShowing ? .none : .details)
    }

    @objc func toggleFileExtensions(_ sender: Any?) {
        Preferences.shared.showExtensions.toggle()
    }

    @objc func toggleHiddenItems(_ sender: Any?) {
        Preferences.shared.showHidden.toggle()
    }

    /// View › Show items that flip one setting (`representedObject` is the option's raw value).
    @objc func toggleOption(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let option = FolderOption(rawValue: raw) else { return }
        Preferences.shared.toggle(option)
    }

    // MARK: Quick Look

    @objc func quickLook(_ sender: Any?) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if QLPreviewPanel.sharedPreviewPanelExists(), panel.isVisible {
            panel.orderOut(nil)
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: Trash & Finder Tags

    @objc func goToTrash(_ sender: Any?) {
        navigate(to: .trash)
    }

    @objc func emptyTrash(_ sender: Any?) {
        TrashService.shared.emptyTrash(window: view.window)
    }

    @objc func putBackSelection(_ sender: Any?) {
        let urls = targetURLs(sender).filter { $0.parentFolder.isAnyTrashFolder }
        guard !urls.isEmpty else { return }
        selectNeighbor(afterRemoving: urls)
        TrashService.shared.putBack(urls, window: view.window)
    }

    @objc func toggleFinderTag(_ sender: NSMenuItem) {
        guard let payload = sender.representedObject as? ([URL], FinderTag) else { return }
        FinderTags.toggle(payload.1, on: payload.0, window: view.window)
    }

    @objc func editFinderTags(_ sender: NSMenuItem) {
        let urls = targetURLs(sender)
        guard hasRealFiles(urls) else { return }
        let existing = urls.count == 1 ? FinderTags.tags(for: urls[0]) : []
        let alert = NSAlert()
        alert.messageText = String(localized: "Edit Tags")
        alert.informativeText = String(localized: "Enter tag names separated by commas (e.g. Work, Red, Finance):")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = existing.map(\.name).joined(separator: ", ")
        field.placeholderString = String(localized: "Work, Important, Red")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let parsed = field.stringValue
            .split(separator: ",")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { name -> FinderTag in
                if let match = existing.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
                    return match
                }
                return FinderTag(name: name)
            }
        FinderTags.applyTags(parsed, to: urls, window: view.window)
    }

    @objc func clearFinderTags(_ sender: NSMenuItem) {
        let urls = targetURLs(sender)
        guard hasRealFiles(urls) else { return }
        FinderTags.clearTags(on: urls, window: view.window)
    }

    // MARK: Share

    func share(_ urls: [URL], from view: NSView) {
        guard !urls.isEmpty else { return }
        let picker = NSSharingServicePicker(items: urls)
        sharePicker = picker
        picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
    }
}
