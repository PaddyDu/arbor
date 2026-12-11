import AppKit
import Quartz

// MARK: - Explorer keyboard map

extension BrowserViewController {
    /// Handles Explorer's keys before AppKit does. Returns true when the key was used.
    /// Called from the app-wide key monitor for the browser window that has focus.
    func handleKeyDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
        let responder = view.window?.firstResponder
        let editingText = responder is NSText
        let inSidePane = (responder as? NSView)?.isDescendant(of: sidePaneHost.view) == true
        let inContent = presenter?.containsFirstResponder == true || (location.isThisMac && !navigationPane.hasFocus && !editingText && !inSidePane)
        let code = event.keyCode
        let chars = event.charactersIgnoringModifiers?.lowercased() ?? ""
        let isASCII = chars.unicodeScalars.first?.isASCII == true

        // Keys that work everywhere, even while typing.
        switch (code, flags) {
        case (KeyCode.f3, []):
            focusSearch(nil)
            return true
        case (KeyCode.f4, []):
            focusAddressBar(nil)
            return true
        case (KeyCode.f5, []):
            refresh(nil)
            return true
        case (KeyCode.f6, []):
            (view.window?.windowController as? BrowserWindowController)?.focusOtherPane()
            return true
        default:
            break
        }
        guard !editingText, !inSidePane else { return false }

        switch (code, flags) {
        case (KeyCode.escape, []):
            guard FileClipboard.shared.isCut else { return false }
            FileClipboard.shared.cancelCut()
        case (KeyCode.f2, []):
            guard canPerform(#selector(renameSelection(_:))) else { return false }
            renameSelection(nil)
        case (_, [.option]) where chars == "d" || (!isASCII && code == KeyCode.d), (KeyCode.f4, [.option]):
            focusAddressBar(nil)
        case (KeyCode.left, [.option]):
            goBack()
        case (KeyCode.right, [.option]):
            goForward()
        case (KeyCode.up, [.option]):
            goUp()
        case (KeyCode.backspace, []):
            if Preferences.shared.backspaceGoesBack {
                goBack()
            } else {
                guard canPerform(#selector(moveToTrash(_:))) else { return false }
                moveToTrash(nil)
            }
        case (KeyCode.forwardDelete, []), (KeyCode.backspace, [.command]), (KeyCode.forwardDelete, [.command]):
            guard canPerform(#selector(moveToTrash(_:))) else { return false }
            moveToTrash(nil)
        case (KeyCode.forwardDelete, [.shift]), (KeyCode.backspace, [.command, .option]), (KeyCode.forwardDelete, [.command, .option]):
            guard canPerform(#selector(deletePermanently(_:))) else { return false }
            deletePermanently(nil)
        case (KeyCode.backspace, [.command, .shift]):
            guard canPerform(#selector(emptyTrash(_:))) else { return false }
            emptyTrash(nil)
        case (KeyCode.returnKey, []), (KeyCode.enter, []):
            if location.isThisMac, !navigationPane.hasFocus {
                thisMacController.openSelection()
            } else if inContent {
                open(selectedContentItems)
            } else if navigationPane.hasFocus {
                focusContent()
            } else {
                return false
            }
        case (KeyCode.returnKey, [.option]):
            showProperties(nil)
        case (_, [.option]) where chars == "p" || (!isASCII && code == KeyCode.p):
            togglePreviewPane(nil)
        case (_, [.option, .shift]) where chars == "p" || (!isASCII && code == KeyCode.p):
            toggleDetailsPane(nil)
        case (_, [.control, .shift]) where chars == "n" || (!isASCII && code == KeyCode.n):
            guard canPerform(#selector(newFolder(_:))) else { return false }
            newFolder(nil)
        case (KeyCode.space, []):
            if Date().timeIntervalSince(lastTypeSelect) < 1 { return false }  // part of type-to-select
            guard !selectedContentItems.isEmpty else { return false }
            quickLook(nil)
        case (KeyCode.home, []) where inContent:
            presenter?.selectEdge(last: false)
        case (KeyCode.end, []) where inContent:
            presenter?.selectEdge(last: true)
        case (KeyCode.numpadPlus, [.command]):
            zoomInLayout(nil)
        case (_, [.command]) where chars == "=" || chars == "+",
             (_, [.command, .shift]) where chars == "=" || chars == "+":
            zoomInLayout(nil)
        case (KeyCode.numpadMinus, [.command]):
            zoomOutLayout(nil)
        case (_, [.command]) where chars == "-":
            zoomOutLayout(nil)
        default:
            if flags == [.control, .shift], let index = KeyCode.digits.firstIndex(of: code) {
                setViewMode(ViewMode.allCases[index])
                return true
            }
            if inContent, flags.isSubset(of: [.shift]), let characters = event.characters, !characters.isEmpty,
               characters.unicodeScalars.allSatisfy({ CharacterSet.alphanumerics.union(.punctuationCharacters).contains($0) }) {
                // "When typing into list view: Automatically type into the Search Box".
                if Preferences.shared[.typeIntoSearchBox] {
                    addressBar.focusSearch()
                    if let editor = addressBar.searchField.currentEditor() as? NSTextView {
                        editor.selectedRange = NSRange(location: (editor.string as NSString).length, length: 0)
                        editor.insertText(characters, replacementRange: editor.selectedRange)
                    }
                    return true
                }
                lastTypeSelect = Date()
            }
            return false
        }
        return true
    }
}

// MARK: - Folder view

extension BrowserViewController: ItemPresenterDelegate {
    func presenterSelectionDidChange(_ presenter: ItemPresenter) {
        selectionDidChange()
    }

    func presenter(_ presenter: ItemPresenter, open items: [FileItem]) {
        open(items)
    }

    func presenter(_ presenter: ItemPresenter, openInNewTab items: [FileItem]) {
        open(items, inNewTab: true)
    }

    func presenter(_ presenter: ItemPresenter, menuFor items: [FileItem]) -> NSMenu? {
        itemMenu(for: items)
    }

    func presenter(_ presenter: ItemPresenter, requestRename item: FileItem) {
        guard !location.isTrash, isRemovable(item.url) else { return }
        renameBatch = []
        presenter.beginRename(item.url)
    }

    func presenter(_ presenter: ItemPresenter, rename item: FileItem, to newName: String) -> Bool {
        commitRename(of: item, to: newName)
    }

    func presenterDidCancelRename(_ presenter: ItemPresenter) {
        renameBatch = []
    }

    func presenter(_ presenter: ItemPresenter, didChangeSort sort: SortOrder) {
        setSort(sort)
    }

    func presenter(_ presenter: ItemPresenter, dropOperationFor info: NSDraggingInfo, onto folder: FileItem?) -> NSDragOperation {
        guard let destination = folder?.folderURL ?? location.folderURL, destination.isFileURL else { return [] }
        if destination.isTrashFolder {
            let urls = DragDrop.fileURLs(from: info)
            guard !urls.isEmpty, urls.allSatisfy({ isRemovable($0) && !$0.parentFolder.isAnyTrashFolder }) else { return [] }
            return .move
        }
        if destination.isDescendant(of: TrashService.shared.trashURL) { return [] }
        return DragDrop.operation(for: info, destination: destination)
    }

    func presenter(_ presenter: ItemPresenter, acceptDrop info: NSDraggingInfo, onto folder: FileItem?) -> Bool {
        guard let destination = folder?.folderURL ?? location.folderURL, destination.isFileURL else { return false }
        if destination.isTrashFolder {
            let urls = DragDrop.fileURLs(from: info).filter { isRemovable($0) && !$0.parentFolder.isAnyTrashFolder }
            guard !urls.isEmpty else { return false }
            DispatchQueue.main.async { [weak self] in
                FileOperationService.shared.trash(urls, window: self?.view.window)
            }
            return true
        }
        if destination.isDescendant(of: TrashService.shared.trashURL) { return false }
        return acceptDrop(info, into: destination)
    }

    func acceptDrop(_ info: NSDraggingInfo, into destination: URL) -> Bool {
        let archiveEntries = DragDrop.archiveEntries(from: info)
        if !archiveEntries.isEmpty {
            guard !destination.isTrashFolder else { return false }
            DispatchQueue.main.async { [weak self] in
                FileOperationService.shared.extractArchiveEntries(archiveEntries, to: destination, window: self?.view.window) { created in
                    self?.selectAfterOperation(created, in: destination)
                }
            }
            return true
        }
        let operation = DragDrop.operation(for: info, destination: destination)
        let urls = DragDrop.fileURLs(from: info)
        guard operation != [], !urls.isEmpty else { return false }
        // Defer so any conflict prompt doesn't run inside the drag session.
        DispatchQueue.main.async { [weak self] in
            FileOperationService.shared.transfer(urls, to: destination, move: operation == .move, window: self?.view.window) { created in
                self?.selectAfterOperation(created, in: destination)
            }
        }
        return true
    }
}

// MARK: - Navigation pane

extension BrowserViewController: NavigationPaneDelegate {
    func navigationPane(_ pane: NavigationPaneController, didSelect location: Location) {
        navigate(to: location)
    }

    func navigationPane(_ pane: NavigationPaneController, openInNewTab location: Location) {
        AppDelegate.shared.openTab(location, from: view.window)
    }

    func navigationPane(_ pane: NavigationPaneController, menuFor node: TreeNode) -> NSMenu? {
        treeMenu(for: node)
    }

    func navigationPane(_ pane: NavigationPaneController, dropOperationFor info: NSDraggingInfo, into folder: URL) -> NSDragOperation {
        if folder.isTrashFolder {
            let urls = DragDrop.fileURLs(from: info)
            guard !urls.isEmpty, urls.allSatisfy({ isRemovable($0) && !$0.parentFolder.isAnyTrashFolder }) else { return [] }
            return .move
        }
        if folder.isDescendant(of: TrashService.shared.trashURL) { return [] }
        return DragDrop.operation(for: info, destination: folder)
    }

    func navigationPane(_ pane: NavigationPaneController, acceptDrop info: NSDraggingInfo, into folder: URL) -> Bool {
        if folder.isTrashFolder {
            let urls = DragDrop.fileURLs(from: info).filter { isRemovable($0) && !$0.parentFolder.isAnyTrashFolder }
            guard !urls.isEmpty else { return false }
            DispatchQueue.main.async { [weak self] in
                FileOperationService.shared.trash(urls, window: self?.view.window)
            }
            return true
        }
        if folder.isDescendant(of: TrashService.shared.trashURL) { return false }
        return acceptDrop(info, into: folder)
    }
}

// MARK: - This Mac

extension BrowserViewController: ThisMacDelegate {
    func thisMac(_ controller: ThisMacViewController, open url: URL) {
        if url.isFileURL { navigate(to: .folder(url)) } else { connect(to: url, remember: false, reconnect: false) }
    }

    func thisMac(_ controller: ThisMacViewController, openInNewTab url: URL) {
        if url.isFileURL {
            AppDelegate.shared.openTab(.folder(url), from: view.window)
        } else {
            connect(to: url, remember: false, reconnect: false)
        }
    }

    func thisMac(_ controller: ThisMacViewController, menuFor url: URL?, isVolume: Bool) -> NSMenu? {
        guard let url else { return nil }
        if !url.isFileURL { return networkLocationMenu(for: url) }
        guard let item = FileItem(url: url) else { return nil }
        return itemMenu(for: [item])
    }

    func thisMacSelectionDidChange(_ controller: ThisMacViewController) {
        selectionDidChange()
    }

    func thisMacDidTypeSelect(_ controller: ThisMacViewController) {
        lastTypeSelect = Date()
    }
}

// MARK: - Address bar

extension BrowserViewController: AddressBarDelegate {
    func addressBarGoBack() { goBack() }
    func addressBarGoForward() { goForward() }
    func addressBarGoUp() { goUp() }
    func addressBarRefresh() { refresh(nil) }

    func addressBarNavigate(to location: Location) {
        navigate(to: location)
    }

    func addressBarSubmit(path: String) -> Bool {
        // Explorer-style shell commands in the address bar: type `cmd`, `terminal`, `zsh`, `bash`, or `powershell`.
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        if ["cmd", "terminal", "zsh", "bash", "powershell"].contains(trimmed.lowercased()),
           let currentFolder = location.folderURL {
            openTerminal(at: currentFolder)
            focusContent()
            return true
        }
        // \\server\share and smb://server/share connect to the server, as in Explorer.
        if trimmed.hasPrefix("\\\\") || trimmed.range(of: "^(smb|cifs|afp|nfs|webdav)://", options: [.regularExpression, .caseInsensitive]) != nil,
           let url = NetworkLocations.normalizedURL(trimmed) {
            connect(to: url, remember: false, reconnect: false)
            return true
        }
        switch PathResolver.resolve(path, relativeTo: location.folderURL) {
        case .location(let destination):
            navigate(to: destination)
            focusContent()
            return true
        case .file(let url):
            NSWorkspace.shared.open(url)
            return true
        case .web(let url):
            NSWorkspace.shared.open(url)
            return true
        case .notFound(let text):
            FileOperationService.shared.showAlert(
                message: String(localized: "Arbor can't find “\(text)”."),
                info: String(localized: "Check the spelling and try again."),
                window: view.window
            )
            return false
        }
    }

    func addressBarDidFinishEditing() {
        focusContent()
    }

    func addressBarSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            if case .search(let root, _) = location {
                if history.canGoBack { goBack() } else { navigate(to: .folder(root)) }
            }
            return
        }
        switch location {
        case .search(let root, let existing):
            if existing == trimmed { return }
            history.replaceCurrent(with: .search(root: root, query: trimmed))
            displayLocation()
        case .folder(let root):
            searchOriginFolder = root
            navigate(to: .search(root: root, query: trimmed))
        case .archive(let url, _):
            searchOriginFolder = url.parentFolder
            navigate(to: .search(root: url.parentFolder, query: trimmed))
        case .thisMac:
            searchOriginFolder = nil
            navigate(to: .search(root: FileManager.default.realHomeDirectory.normalizedFolder, query: trimmed))
        }
    }

    func addressBarHistoryMenu(back: Bool) -> NSMenu? {
        historyMenu(back: back)
    }

    func addressBarSubfolderMenu(for location: Location) -> NSMenu {
        subfolderMenu(for: location)
    }
}

// MARK: - Command bar

extension BrowserViewController: CommandBarDelegate {
    func commandBarNewMenu() -> NSMenu { newMenu() }
    func commandBarSortMenu() -> NSMenu { sortMenu() }
    func commandBarViewMenu() -> NSMenu { viewMenu() }
    func commandBarMoreMenu() -> NSMenu { moreMenu() }
    func commandBarTogglePreview() { togglePreviewPane(nil) }
    func commandBarToggleDetails() { toggleDetailsPane(nil) }
}

// MARK: - Quick Look (Space)

extension BrowserViewController: QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }

    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
        prepareQuickLookURLs(for: selectedContentItems, panel: panel)
        panel.dataSource = self
        panel.delegate = self
    }

    func prepareQuickLookURLs(for selection: [FileItem], panel: QLPreviewPanel) {
        quickLookGeneration += 1
        let generation = quickLookGeneration
        let regular = selection.filter { !$0.isArchiveEntry }.map(\.url)
        let archiveEntries = selection.filter { $0.isArchiveEntry && !$0.isFolder }
        quickLookURLs = regular
        guard !archiveEntries.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async { [weak self, weak panel] in
            var extracted: [URL] = []
            for entry in archiveEntries {
                if let parsed = ArchiveService.parseEntryURL(entry.url),
                   let temp = try? ArchiveService.extractSingleEntry(archive: parsed.archive, innerPath: parsed.innerPath) {
                    extracted.append(temp)
                }
            }
            guard !extracted.isEmpty else { return }
            DispatchQueue.main.async {
                guard let self,
                      self.quickLookGeneration == generation,
                      let panel, panel.isVisible, panel.dataSource === self else { return }
                self.quickLookURLs = regular + extracted
                panel.reloadData()
            }
        }
    }

    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {
        panel.dataSource = nil
        panel.delegate = nil
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        quickLookURLs.count
    }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        guard quickLookURLs.indices.contains(index) else { return nil }
        return quickLookURLs[index] as NSURL
    }

    /// Arrow keys in the Quick Look panel move the selection in the folder view.
    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown, let presenter else { return false }
        if [KeyCode.up, KeyCode.down, KeyCode.left, KeyCode.right].contains(event.keyCode) {
            presenter.keyView.keyDown(with: event)
            return true
        }
        return false
    }
}
