import AppKit

/// Context menus and the command bar's drop-down menus.
extension BrowserViewController {
    private func menuItem(_ title: String, _ action: Selector, symbol: String? = nil, key: String = "", modifiers: NSEvent.ModifierFlags = [.command], urls: [URL]? = nil) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.keyEquivalentModifierMask = modifiers
        item.target = self
        if let urls { item.representedObject = urls }
        if let symbol { item.image = NSImage.symbol(symbol) }
        return item
    }

    // MARK: Item context menu

    func itemMenu(for items: [FileItem]) -> NSMenu {
        guard !items.isEmpty else { return backgroundMenu() }
        let urls = items.map(\.url)
        let menu = NSMenu()
        let single = items.count == 1 ? items[0] : nil

        // Virtual entries inside a browsed archive
        if items.allSatisfy(\.isArchiveEntry) {
            let open = menuItem(String(localized: "Open"), #selector(openSelection(_:)), urls: urls)
            open.attributedTitle = NSAttributedString(string: open.title, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
            menu.addItem(open)
            let extractTitle = items.count == 1 ? String(localized: "Extract…") : String(localized: "Extract Selected…")
            menu.addItem(menuItem(extractTitle, #selector(extractArchiveEntry(_:)), symbol: "archivebox", urls: urls))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Copy"), #selector(copy(_:)), symbol: "doc.on.doc", key: "c", urls: urls))
            if otherPaneDestinationFolder != nil {
                menu.addItem(menuItem(String(localized: "Copy to other pane"), #selector(copyToOtherPane(_:)), symbol: "rectangle.split.2x1", urls: urls))
            }
            return menu
        }

        // Items inside the Trash / Recycle Bin
        if location.isTrash || urls.allSatisfy({ $0.parentFolder.isAnyTrashFolder }) {
            let putBack = menuItem(String(localized: "Put Back"), #selector(putBackSelection(_:)), symbol: "arrow.uturn.backward.circle", urls: urls)
            putBack.attributedTitle = NSAttributedString(string: putBack.title, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
            menu.addItem(putBack)
            menu.addItem(menuItem(String(localized: "Delete Immediately…"), #selector(deletePermanently(_:)), symbol: "trash.slash", urls: urls))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Copy"), #selector(copy(_:)), symbol: "doc.on.doc", key: "c", urls: urls))
            menu.addItem(menuItem(String(localized: "Copy as path"), #selector(copyAsPath(_:)), symbol: "link", key: "c", modifiers: [.command, .option], urls: urls))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", key: "i", urls: urls))
            return menu
        }

        let allFolders = items.allSatisfy(\.isFolder)
        let allFiles = items.allSatisfy { !$0.isFolder }
        let allImages = items.allSatisfy(\.isImageFile)

        let open = menuItem(String(localized: "Open"), #selector(openSelection(_:)), urls: urls)
        open.attributedTitle = NSAttributedString(string: open.title, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
        menu.addItem(open)
        if location.isSearch {
            menu.addItem(menuItem(String(localized: "Open file location"), #selector(openFileLocation(_:)), symbol: "folder", urls: urls))
            if Preferences.shared.enableTabs {
                menu.addItem(menuItem(String(localized: "Open file location in new tab"), #selector(openFileLocationInNewTab(_:)), symbol: "plus.square.on.square", urls: urls))
            }
        }
        if allFolders {
            if Preferences.shared.enableTabs {
                menu.addItem(menuItem(String(localized: "Open in new tab"), #selector(openInNewTab(_:)), symbol: "plus.square.on.square", urls: urls))
            }
            menu.addItem(menuItem(String(localized: "Open in new window"), #selector(openInNewWindow(_:)), symbol: "macwindow.badge.plus", urls: urls))
        }
        if allFiles { menu.addItem(openWithItem(for: urls)) }
        let allPackages = !urls.isEmpty && urls.allSatisfy { FileItem.packageDirectoryURL(for: $0) != nil }
        if allPackages {
            menu.addItem(menuItem(String(localized: "Show Package Contents"), #selector(showPackageContents(_:)), symbol: "shippingbox", urls: urls))
            if Preferences.shared.enableTabs {
                menu.addItem(menuItem(String(localized: "Show Package Contents in New Tab"), #selector(showPackageContentsInNewTab(_:)), symbol: "plus.square.on.square", urls: urls))
            }
        }
        if let single, single.isSupportedArchive {
            menu.addItem(menuItem(String(localized: "Extract All…"), #selector(extractAll(_:)), symbol: "archivebox", urls: urls))
            menu.addItem(menuItem(String(localized: "Extract Here"), #selector(extractHere(_:)), symbol: "tray.and.arrow.down", urls: urls))
            menu.addItem(menuItem(String(localized: "Extract to…"), #selector(extractToFolder(_:)), symbol: "folder.badge.plus", urls: urls))
        }
        if allImages {
            menu.addItem(imageActionsMenuItem(for: urls, isSingle: single != nil))
        }
        menu.addItem(.separator())

        menu.addItem(menuItem(String(localized: "Cut"), #selector(cut(_:)), symbol: "scissors", key: "x", urls: urls))
        menu.addItem(menuItem(String(localized: "Copy"), #selector(copy(_:)), symbol: "doc.on.doc", key: "c", urls: urls))
        if let single, single.isFolder {
            menu.addItem(menuItem(String(localized: "Paste"), #selector(paste(_:)), symbol: "doc.on.clipboard", key: "v", urls: urls))
        }
        menu.addItem(menuItem(String(localized: "Copy as path"), #selector(copyAsPath(_:)), symbol: "link", key: "c", modifiers: [.command, .option], urls: urls))
        if otherPaneDestinationFolder != nil {
            menu.addItem(menuItem(String(localized: "Copy to other pane"), #selector(copyToOtherPane(_:)), symbol: "rectangle.split.2x1", urls: urls))
            menu.addItem(menuItem(String(localized: "Move to other pane"), #selector(moveToOtherPane(_:)), symbol: "arrow.right.square", urls: urls))
        }
        menu.addItem(.separator())

        let picker = NSSharingServicePicker(items: urls)
        sharePicker = picker
        menu.addItem(picker.standardShareMenuItem)
        menu.addItem(compressMenuItem(for: urls))
        menu.addItem(sendToMenuItem(for: urls))
        if allFolders {
            menu.addItem(menuItem(String(localized: "Pin to Favorites"), #selector(togglePin(_:)), symbol: "pin", urls: urls))
        }
        menu.addItem(menuItem(String(localized: "Add to Starred"), #selector(toggleFavorite(_:)), symbol: "star", urls: urls))
        menu.addItem(tagsMenuItem(for: items))
        if let single, single.isFolder {
            menu.addItem(menuItem(String(localized: "Open in Terminal"), #selector(openInTerminal(_:)), symbol: "terminal", urls: urls))
        }
        menu.addItem(menuItem(String(localized: "Show in Finder"), #selector(showInFinder(_:)), symbol: "macwindow", urls: urls))
        if let single, single.url.isVolumeRoot, single.url.pathKey != "/" {
            menu.addItem(menuItem(String(localized: "Eject"), #selector(ejectVolume(_:)), symbol: "eject", urls: urls))
        }
        menu.addItem(.separator())

        if items.count >= 1, location.folderURL != nil || location.isSearch {
            let rename = menuItem(String(localized: "Rename"), #selector(renameSelection(_:)), symbol: "character.cursor.ibeam", key: functionKey(NSF2FunctionKey), modifiers: [])
            menu.addItem(rename)
        }
        menu.addItem(menuItem(String(localized: "Delete"), #selector(moveToTrash(_:)), symbol: "trash", key: "\u{8}", urls: urls))
        menu.addItem(.separator())
        menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", key: "i", urls: urls))
        return menu
    }

    private func imageActionsMenuItem(for urls: [URL], isSingle: Bool) -> NSMenuItem {
        let item = NSMenuItem(title: String(localized: "Image"), action: nil, keyEquivalent: "")
        item.image = NSImage.symbol("photo")
        let submenu = NSMenu()
        submenu.addItem(menuItem(String(localized: "Rotate right"), #selector(rotateImageRight(_:)), symbol: "rotate.right", urls: urls))
        submenu.addItem(menuItem(String(localized: "Rotate left"), #selector(rotateImageLeft(_:)), symbol: "rotate.left", urls: urls))
        if isSingle {
            submenu.addItem(.separator())
            submenu.addItem(menuItem(String(localized: "Set as desktop background"), #selector(setDesktopWallpaper(_:)), symbol: "photo.on.rectangle", urls: urls))
        }
        item.submenu = submenu
        return item
    }

    private func tagsMenuItem(for items: [FileItem]) -> NSMenuItem {
        let urls = items.map(\.url)
        let menuItem = NSMenuItem(title: String(localized: "Tags"), action: nil, keyEquivalent: "")
        menuItem.image = NSImage.symbol("tag")
        let submenu = NSMenu()
        let perItemTags = items.map(\.tags)

        func state(for tagName: String) -> NSControl.StateValue {
            let matches = perItemTags.map { list in list.contains { $0.name.caseInsensitiveCompare(tagName) == .orderedSame } }
            if matches.allSatisfy({ $0 }) { return .on }
            if matches.contains(true) { return .mixed }
            return .off
        }

        for color in FinderTagColor.palette {
            let tag = FinderTag(name: color.canonicalName, color: color)
            let entry = NSMenuItem(title: color.localizedName, action: #selector(toggleFinderTag(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = (urls, tag)
            entry.image = FinderTags.dotImage(for: color, diameter: 10)
            entry.state = state(for: color.canonicalName)
            submenu.addItem(entry)
        }

        // Show any custom non-standard tags already assigned to the selected item(s).
        let standardNames = Set(FinderTagColor.palette.map { $0.canonicalName.lowercased() })
        var seenCustom = Set<String>()
        var customTags: [FinderTag] = []
        for list in perItemTags {
            for tag in list where !standardNames.contains(tag.name.lowercased()) {
                if seenCustom.insert(tag.name.lowercased()).inserted {
                    customTags.append(tag)
                }
            }
        }
        if !customTags.isEmpty {
            submenu.addItem(.separator())
            for tag in customTags {
                let entry = NSMenuItem(title: tag.displayName, action: #selector(toggleFinderTag(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = (urls, tag)
                entry.image = FinderTags.dotImage(for: tag.color, diameter: 10)
                entry.state = state(for: tag.name)
                submenu.addItem(entry)
            }
        }

        submenu.addItem(.separator())
        submenu.addItem(self.menuItem(String(localized: "Edit Tags…"), #selector(editFinderTags(_:)), symbol: "pencil", urls: urls))
        if perItemTags.contains(where: { !$0.isEmpty }) {
            submenu.addItem(self.menuItem(String(localized: "Remove All Tags"), #selector(clearFinderTags(_:)), symbol: "tag.slash", urls: urls))
        }
        menuItem.submenu = submenu
        return menuItem
    }

    private func compressMenuItem(for urls: [URL]) -> NSMenuItem {
        let item = NSMenuItem(title: String(localized: "Compress to"), action: nil, keyEquivalent: "")
        item.image = NSImage.symbol("doc.zipper")
        let submenu = NSMenu()
        let advanced = menuItem(String(localized: "Add to archive…"), #selector(addToArchive(_:)), symbol: "slider.horizontal.3", urls: urls)
        advanced.attributedTitle = NSAttributedString(string: advanced.title, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
        submenu.addItem(advanced)
        submenu.addItem(.separator())
        for format in ArchiveFormat.allCases {
            let entry = NSMenuItem(title: format.title, action: #selector(compressWithFormat(_:)), keyEquivalent: "")
            entry.target = self
            entry.representedObject = (urls, format)
            entry.image = NSImage.symbol("doc.zipper")
            submenu.addItem(entry)
        }
        item.submenu = submenu
        return item
    }

    private func sendToMenuItem(for urls: [URL]) -> NSMenuItem {
        let item = NSMenuItem(title: String(localized: "Send to"), action: nil, keyEquivalent: "")
        item.image = NSImage.symbol("paperplane")
        let submenu = NSMenu()
        if location.folderURL != nil {
            submenu.addItem(menuItem(String(localized: "Create alias here"), #selector(createAlias(_:)), symbol: "arrowshape.turn.up.right", urls: urls))
        }
        submenu.addItem(menuItem(String(localized: "Desktop (create alias)"), #selector(sendToDesktop(_:)), symbol: "menubar.dock.rectangle", urls: urls))
        let external = VolumeService.visibleVolumes().filter { !$0.isRoot && $0.url.pathKey != "/" }
        if !external.isEmpty {
            submenu.addItem(.separator())
            for vol in external {
                let entry = NSMenuItem(title: vol.name, action: #selector(sendToVolume(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = (urls, vol.url)
                entry.image = IconCache.icon(for: vol.url).menuSized
                submenu.addItem(entry)
            }
        }
        item.submenu = submenu
        return item
    }

    private func openWithItem(for urls: [URL]) -> NSMenuItem {
        let item = NSMenuItem(title: String(localized: "Open with"), action: nil, keyEquivalent: "")
        item.image = NSImage.symbol("square.grid.3x3.square")
        let submenu = NSMenu()
        if let first = urls.first {
            let defaultApp = NSWorkspace.shared.urlForApplication(toOpen: first)
            var apps = NSWorkspace.shared.urlsForApplications(toOpen: first)
            if let defaultApp {
                apps.removeAll { $0.isSameItem(as: defaultApp) }
                apps.insert(defaultApp, at: 0)
            }
            for (index, app) in apps.prefix(16).enumerated() {
                var title = FileManager.default.displayName(atPath: app.path)
                if index == 0, defaultApp != nil { title += " (default)" }
                let entry = NSMenuItem(title: title, action: #selector(openWithApplication(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = [app] + urls
                entry.image = NSWorkspace.shared.icon(forFile: app.path).menuSized
                submenu.addItem(entry)
                if index == 0, defaultApp != nil, apps.count > 1 { submenu.addItem(.separator()) }
            }
        }
        submenu.addItem(.separator())
        let other = NSMenuItem(title: String(localized: "Choose another app…"), action: #selector(openWithOtherApplication(_:)), keyEquivalent: "")
        other.target = self
        other.representedObject = urls
        submenu.addItem(other)
        item.submenu = submenu
        return item
    }

    // MARK: Background context menu

    func backgroundMenu() -> NSMenu {
        let menu = NSMenu()
        let viewItem = NSMenuItem(title: String(localized: "View"), action: nil, keyEquivalent: "")
        viewItem.image = NSImage.symbol("square.grid.2x2")
        viewItem.submenu = viewMenu()
        menu.addItem(viewItem)
        let sortItem = NSMenuItem(title: String(localized: "Sort by"), action: nil, keyEquivalent: "")
        sortItem.image = NSImage.symbol("arrow.up.arrow.down")
        sortItem.submenu = sortMenu()
        menu.addItem(sortItem)
        let groupItem = NSMenuItem(title: String(localized: "Group by"), action: nil, keyEquivalent: "")
        groupItem.image = NSImage.symbol("rectangle.3.group")
        groupItem.submenu = groupByMenu()
        menu.addItem(groupItem)
        menu.addItem(menuItem(String(localized: "Refresh"), #selector(refresh(_:)), symbol: "arrow.clockwise", key: functionKey(NSF5FunctionKey), modifiers: []))
        menu.addItem(.separator())

        if case .archive(let archiveURL, _) = location {
            let urls = [archiveURL]
            menu.addItem(menuItem(String(localized: "Extract All…"), #selector(extractAll(_:)), symbol: "archivebox", urls: urls))
            menu.addItem(menuItem(String(localized: "Extract Here"), #selector(extractHere(_:)), symbol: "tray.and.arrow.down", urls: urls))
            menu.addItem(menuItem(String(localized: "Extract to…"), #selector(extractToFolder(_:)), symbol: "folder.badge.plus", urls: urls))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Show in Finder"), #selector(showInFinder(_:)), symbol: "macwindow", urls: urls))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", key: "i", urls: urls))
            return menu
        }

        if location.isTrash {
            menu.addItem(menuItem(String(localized: "Empty Trash…"), #selector(emptyTrash(_:)), symbol: "trash.slash"))
            menu.addItem(.separator())
            if let folder = location.folderURL {
                menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", key: "i", urls: [folder]))
            }
            return menu
        }

        menu.addItem(menuItem(String(localized: "Paste"), #selector(paste(_:)), symbol: "doc.on.clipboard", key: "v"))
        menu.addItem(menuItem(String(localized: "Paste alias"), #selector(pasteAlias(_:)), symbol: "arrowshape.turn.up.right"))
        let undoManager = FileOperationService.shared.undoManager
        if undoManager.canUndo {
            let undo = NSMenuItem(title: undoManager.undoMenuItemTitle, action: Selector(("undo:")), keyEquivalent: "z")
            undo.image = NSImage.symbol("arrow.uturn.backward")
            menu.addItem(undo)
        }
        menu.addItem(.separator())

        if location.folderURL != nil {
            let newItem = NSMenuItem(title: String(localized: "New"), action: nil, keyEquivalent: "")
            newItem.image = NSImage.symbol("plus.circle")
            newItem.submenu = newMenu()
            menu.addItem(newItem)
            menu.addItem(.separator())
        }

        if let folder = location.folderURL {
            menu.addItem(menuItem(String(localized: "Open in Terminal"), #selector(openInTerminal(_:)), symbol: "terminal"))
            menu.addItem(menuItem(String(localized: "Show in Finder"), #selector(showInFinder(_:)), symbol: "macwindow", urls: [folder]))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", key: "i", urls: [folder]))
        }
        return menu
    }

    // MARK: Drop-down menus (also used by the command bar)

    func newMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(menuItem(String(localized: "Folder"), #selector(newFolder(_:)), symbol: "folder.badge.plus", key: "n", modifiers: [.command, .shift]))
        menu.addItem(.separator())
        let templates = NewItemTemplates.availableTemplates()
        var addedUserSeparator = false
        for template in templates {
            if case .userFile = template.source, !addedUserSeparator {
                menu.addItem(.separator())
                addedUserSeparator = true
            }
            let key = template.id == "txt" ? "n" : ""
            let item = NSMenuItem(title: template.title, action: #selector(newFromTemplate(_:)), keyEquivalent: key)
            item.keyEquivalentModifierMask = template.id == "txt" ? [.command, .option] : []
            item.target = self
            item.representedObject = template
            item.image = NewItemTemplates.icon(for: template)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(menuItem(String(localized: "Open Templates Folder…"), #selector(openTemplatesFolder(_:)), symbol: "folder.badge.gearshape"))
        return menu
    }

    func viewMenu() -> NSMenu {
        let menu = NSMenu()
        for (index, mode) in ViewMode.allCases.enumerated() {
            let item = menuItem(mode.title, #selector(setViewModeFromMenu(_:)), symbol: mode.symbolName, key: "\(mode.shortcutNumber)", modifiers: [.control, .shift])
            item.tag = index
            item.state = mode == viewSettings.viewMode ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let show = NSMenuItem(title: String(localized: "Show"), action: nil, keyEquivalent: "")
        let showMenu = NSMenu()
        let compact = menuItem(String(localized: "Compact view"), #selector(toggleOption(_:)))
        compact.representedObject = FolderOption.compactView.rawValue
        showMenu.addItem(compact)
        let inWindowMenuBar = menuItem(String(localized: "Menu Bar"), #selector(toggleOption(_:)))
        inWindowMenuBar.representedObject = FolderOption.showMenuBar.rawValue
        showMenu.addItem(inWindowMenuBar)
        showMenu.addItem(menuItem(String(localized: "Navigation pane"), #selector(toggleNavigationPane(_:))))
        showMenu.addItem(menuItem(String(localized: "Preview pane"), #selector(togglePreviewPane(_:)), key: "p", modifiers: [.option]))
        showMenu.addItem(menuItem(String(localized: "Details pane"), #selector(toggleDetailsPane(_:)), key: "p", modifiers: [.option, .shift]))
        let dualPane = NSMenuItem(title: String(localized: "Dual Pane"), action: #selector(AppDelegate.toggleDualPane(_:)), keyEquivalent: "2")
        dualPane.keyEquivalentModifierMask = [.command, .option]
        showMenu.addItem(dualPane)
        showMenu.addItem(.separator())
        let checkBoxes = menuItem(String(localized: "Item check boxes"), #selector(toggleOption(_:)))
        checkBoxes.representedObject = FolderOption.itemCheckBoxes.rawValue
        showMenu.addItem(checkBoxes)
        showMenu.addItem(menuItem(String(localized: "File name extensions"), #selector(toggleFileExtensions(_:))))
        showMenu.addItem(menuItem(String(localized: "Hidden items"), #selector(toggleHiddenItems(_:)), key: ".", modifiers: [.command, .shift]))
        show.image = NSImage.symbol("eye")
        show.submenu = showMenu
        menu.addItem(show)
        return menu
    }

    func sortMenu() -> NSMenu {
        let menu = NSMenu()
        for (index, key) in SortKey.allCases.enumerated() {
            let item = menuItem(key.title, #selector(sortByFromMenu(_:)))
            item.tag = index
            item.state = key == viewSettings.sort.key ? .on : .off
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let ascending = menuItem(String(localized: "Ascending"), #selector(setSortAscending(_:)))
        ascending.state = viewSettings.sort.ascending ? .on : .off
        menu.addItem(ascending)
        let descending = menuItem(String(localized: "Descending"), #selector(setSortDescending(_:)))
        descending.state = viewSettings.sort.ascending ? .off : .on
        menu.addItem(descending)
        menu.addItem(.separator())
        let foldersTop = menuItem(String(localized: "Keep folders on top"), #selector(toggleOption(_:)))
        foldersTop.representedObject = FolderOption.keepFoldersOnTop.rawValue
        foldersTop.state = Preferences.shared[.keepFoldersOnTop] ? .on : .off
        menu.addItem(foldersTop)
        menu.addItem(.separator())
        let group = NSMenuItem(title: String(localized: "Group by"), action: nil, keyEquivalent: "")
        group.image = NSImage.symbol("rectangle.3.group")
        group.submenu = groupByMenu()
        menu.addItem(group)
        return menu
    }

    func groupByMenu() -> NSMenu {
        let menu = NSMenu()
        for (index, key) in GroupKey.allCases.enumerated() {
            let item = menuItem(key.title, #selector(groupByFromMenu(_:)))
            item.tag = index
            item.state = key == viewSettings.groupBy ? .on : .off
            menu.addItem(item)
            if key == .none { menu.addItem(.separator()) }
        }
        return menu
    }

    func moreMenu() -> NSMenu {
        let menu = NSMenu()
        if location.isTrash {
            menu.addItem(menuItem(String(localized: "Put Back"), #selector(putBackSelection(_:)), symbol: "arrow.uturn.backward.circle"))
            menu.addItem(menuItem(String(localized: "Empty Trash…"), #selector(emptyTrash(_:)), symbol: "trash.slash", key: "\u{8}", modifiers: [.command, .shift]))
            menu.addItem(.separator())
        }
        menu.addItem(menuItem(String(localized: "Undo"), Selector(("undo:")), symbol: "arrow.uturn.backward", key: "z"))
        menu.items.last?.target = nil
        menu.addItem(.separator())
        menu.addItem(menuItem(String(localized: "Select all"), #selector(selectAllItemsAction(_:)), symbol: "checkmark.circle", key: "a"))
        menu.addItem(menuItem(String(localized: "Select none"), #selector(selectNone(_:)), symbol: "circle"))
        menu.addItem(menuItem(String(localized: "Invert selection"), #selector(invertSelection(_:)), symbol: "circle.lefthalf.filled"))
        menu.addItem(.separator())
        let selectionURLs = targetURLs(nil)
        if !selectionURLs.isEmpty {
            menu.addItem(compressMenuItem(for: selectionURLs))
        } else {
            menu.addItem(menuItem(String(localized: "Compress to ZIP file"), #selector(compressToZip(_:)), symbol: "doc.zipper"))
        }
        menu.addItem(menuItem(String(localized: "Extract All…"), #selector(extractAll(_:)), symbol: "archivebox"))
        menu.addItem(menuItem(String(localized: "Copy as path"), #selector(copyAsPath(_:)), symbol: "link", key: "c", modifiers: [.command, .option]))
        if otherPaneDestinationFolder != nil {
            menu.addItem(menuItem(String(localized: "Copy to other pane"), #selector(copyToOtherPane(_:)), symbol: "rectangle.split.2x1"))
            menu.addItem(menuItem(String(localized: "Move to other pane"), #selector(moveToOtherPane(_:)), symbol: "arrow.right.square"))
        }
        menu.addItem(menuItem(String(localized: "Open in Terminal"), #selector(openInTerminal(_:)), symbol: "terminal"))
        menu.addItem(.separator())
        menu.addItem(menuItem(String(localized: "Map network drive…"), #selector(mapNetworkDrive(_:)), symbol: "externaldrive.badge.plus"))
        menu.addItem(menuItem(String(localized: "Connect to Server…"), #selector(connectToServer(_:)), symbol: "network", key: "k"))
        menu.addItem(.separator())
        menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", key: "i"))
        let options = NSMenuItem(title: String(localized: "Options"), action: #selector(AppDelegate.showSettings(_:)), keyEquivalent: ",")
        options.image = NSImage.symbol("gearshape")
        menu.addItem(options)
        return menu
    }

    // MARK: Tree, This Mac and history menus

    func treeMenu(for node: TreeNode) -> NSMenu? {
        guard node.kind != .separator else { return nil }
        let menu = NSMenu()
        if node.kind == .thisMac {
            if Preferences.shared.enableTabs {
                menu.addItem(menuItem(String(localized: "Open in new tab"), #selector(openThisMacInNewTab(_:))))
                menu.addItem(.separator())
            }
            menu.addItem(menuItem(String(localized: "Map network drive…"), #selector(mapNetworkDrive(_:)), symbol: "externaldrive.badge.plus"))
            return menu
        }
        if node.kind == .trash, let url = node.url {
            let urls = [url]
            if Preferences.shared.enableTabs {
                menu.addItem(menuItem(String(localized: "Open in new tab"), #selector(openInNewTab(_:)), symbol: "plus.square.on.square", urls: urls))
            }
            menu.addItem(menuItem(String(localized: "Open in new window"), #selector(openInNewWindow(_:)), symbol: "macwindow.badge.plus", urls: urls))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Empty Trash…"), #selector(emptyTrash(_:)), symbol: "trash.slash"))
            menu.addItem(.separator())
            menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", urls: urls))
            return menu
        }
        guard let url = node.url else { return nil }
        let urls = [url]
        if Preferences.shared.enableTabs {
            menu.addItem(menuItem(String(localized: "Open in new tab"), #selector(openInNewTab(_:)), symbol: "plus.square.on.square", urls: urls))
        }
        menu.addItem(menuItem(String(localized: "Open in new window"), #selector(openInNewWindow(_:)), symbol: "macwindow.badge.plus", urls: urls))
        menu.addItem(.separator())
        if node.kind != .volume {
            menu.addItem(menuItem(String(localized: "Cut"), #selector(cut(_:)), symbol: "scissors", urls: urls))
        }
        menu.addItem(menuItem(String(localized: "Copy"), #selector(copy(_:)), symbol: "doc.on.doc", urls: urls))
        menu.addItem(menuItem(String(localized: "Paste"), #selector(paste(_:)), symbol: "doc.on.clipboard", urls: urls))
        menu.addItem(menuItem(String(localized: "Copy as path"), #selector(copyAsPath(_:)), symbol: "link", urls: urls))
        menu.addItem(.separator())
        if [.pinned, .frequent, .folder].contains(node.kind) {
            menu.addItem(menuItem(Preferences.shared.isPinned(url) ? String(localized: "Unpin from Favorites") : String(localized: "Pin to Favorites"), #selector(togglePin(_:)), symbol: "pin", urls: urls))
        }
        if node.kind == .frequent {
            menu.addItem(menuItem(String(localized: "Remove from Recent"), #selector(removeFromQuickAccess(_:)), symbol: "minus.circle", urls: urls))
        }
        menu.addItem(menuItem(String(localized: "Open in Terminal"), #selector(openInTerminal(_:)), symbol: "terminal", urls: urls))
        menu.addItem(menuItem(String(localized: "Show in Finder"), #selector(showInFinder(_:)), symbol: "macwindow", urls: urls))
        if node.kind == .volume, url.pathKey != "/" {
            menu.addItem(menuItem(String(localized: "Eject"), #selector(ejectVolume(_:)), symbol: "eject", urls: urls))
        }
        menu.addItem(.separator())
        menu.addItem(menuItem(String(localized: "Properties"), #selector(showProperties(_:)), symbol: "info.circle", urls: urls))
        return menu
    }

    /// Right-click on a mapped server that isn't connected.
    func networkLocationMenu(for url: URL) -> NSMenu {
        let menu = NSMenu()
        let connect = NSMenuItem(title: String(localized: "Connect"), action: #selector(connectNetworkLocation(_:)), keyEquivalent: "")
        connect.target = self
        connect.representedObject = url
        connect.attributedTitle = NSAttributedString(string: connect.title, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
        menu.addItem(connect)
        menu.addItem(.separator())
        let forget = NSMenuItem(title: String(localized: "Remove from This Mac"), action: #selector(forgetNetworkLocation(_:)), keyEquivalent: "")
        forget.target = self
        forget.representedObject = url
        forget.image = NSImage.symbol("minus.circle")
        menu.addItem(forget)
        return menu
    }

    @objc func openThisMacInNewTab(_ sender: Any?) {
        AppDelegate.shared.openTab(.thisMac, from: view.window)
    }

    func historyMenu(back: Bool) -> NSMenu? {
        let entries = back ? Array(history.backStack.reversed()) : Array(history.forwardStack.reversed())
        guard !entries.isEmpty else { return nil }
        let menu = NSMenu()
        for (index, location) in entries.prefix(15).enumerated() {
            let item = NSMenuItem(title: location.title, action: back ? #selector(goBackInHistory(_:)) : #selector(goForwardInHistory(_:)), keyEquivalent: "")
            item.target = self
            item.tag = index + 1
            item.image = Breadcrumbs.icon(for: location)?.menuSized
            menu.addItem(item)
        }
        return menu
    }

    /// The › menu next to each breadcrumb: that folder's subfolders (or the drives, for This Mac).
    func subfolderMenu(for location: Location) -> NSMenu {
        let menu = NSMenu()
        var entries: [(String, URL)] = []
        switch location {
        case .thisMac:
            entries = VolumeService.visibleVolumes().map { ($0.name, $0.url) }
        case .folder(let url):
            let showHidden = Preferences.shared.showHidden
            let options: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
            let keys: [URLResourceKey] = [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey, .isAliasFileKey, .localizedNameKey]
            let keySet = Set(keys)
            let children = (try? FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: options)) ?? []
            entries = children.compactMap { child -> (String, URL)? in
                guard let values = try? child.resourceValues(forKeys: keySet) else { return nil }
                let isDir = values.isDirectory ?? false
                let isPackage = values.isPackage ?? false
                let isLink = values.isSymbolicLink ?? false
                let isAlias = (values.isAliasFile ?? false) && !isLink
                let title = child.lastPathComponent
                if isDir && !isPackage {
                    return (title, child.normalizedFolder)
                }
                guard isLink || isAlias else { return nil }
                let resolved: URL? = isAlias
                    ? (try? URL(resolvingAliasFileAt: child, options: [.withoutUI, .withoutMounting]))
                    : child.resolvingSymlinksInPath()
                guard let target = resolved,
                      let targetValues = try? target.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
                      targetValues.isDirectory == true, targetValues.isPackage != true else { return nil }
                let folderURL = isAlias ? target.normalizedFolder : child.normalizedFolder
                return (title, folderURL)
            }
            .sorted { $0.0.localizedStandardCompare($1.0) == .orderedAscending }
        case .search, .archive:
            break
        }
        if entries.isEmpty {
            let empty = NSMenuItem(title: String(localized: "No folders"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for (title, url) in entries.prefix(200) {
            let item = NSMenuItem(title: title, action: #selector(goToFolder(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = url
            item.image = IconCache.icon(for: url).menuSized
            if let current = self.location.scopeURL, current.isSameItem(as: url) || current.isDescendant(of: url) {
                item.attributedTitle = NSAttributedString(string: title, attributes: [.font: NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)])
            }
            menu.addItem(item)
        }
        return menu
    }
}
