import AppKit
import QuartzCore

/// Explorer's Details view: sortable columns, inline rename, type-to-select, drag and drop.
final class DetailsViewController: NSViewController, ItemPresenter, NSTableViewDataSource, NSTableViewDelegate, NSTextFieldDelegate {
    weak var delegate: ItemPresenterDelegate?
    let tableView = ExplorerTableView()
    /// All items, in display order (flattened across groups).
    private var items: [FileItem] = []
    /// Collapsed group titles for the current folder/grouping.
    private var collapsedGroups: Set<String> = []
    /// What each table row shows: an item, or a group header ("Today (3)").
    private var rows: [Row] = []
    private enum Row {
        case header(String, count: Int, collapsed: Bool)
        case item(FileItem)
    }

    private func item(_ row: Int) -> FileItem? {
        guard rows.indices.contains(row), case .item(let item) = rows[row] else { return nil }
        return item
    }

    private func headerTitle(_ row: Int) -> String? {
        guard rows.indices.contains(row), case .header(let title, _, _) = rows[row] else { return nil }
        return title
    }

    private var itemRows: [Int] { rows.indices.filter { item($0) != nil } }

    private func row(of url: URL) -> Int? {
        rows.indices.first { item($0)?.url.isSameItem(as: url) == true }
    }

    private static func buildRows(_ items: [FileItem], groupBy: GroupKey, collapsed: Set<String>) -> [Row] {
        guard groupBy != .none else { return items.map(Row.item) }
        return FileGrouping.groups(items, by: groupBy).flatMap { group in
            let isCollapsed = collapsed.contains(group.title)
            let header = Row.header(group.title, count: group.items.count, collapsed: isCollapsed)
            return isCollapsed ? [header] : [header] + group.items.map(Row.item)
        }
    }
    private var context = PresentationContext(showExtensions: false, cutPaths: [], isSearch: false, viewMode: .details, sort: SortOrder())
    private var suppressSortCallback = false
    private var renamingURL: URL?
    private var renameCancelled = false
    /// A reload that arrived mid-rename; applied when editing ends so the edit isn't destroyed.
    private var deferredShow: (items: [FileItem], context: PresentationContext)?
    private var hoveredRow = -1
    private let pointToSelect = PointToSelect()
    private let headerMenuUpdater = HeaderMenuStateUpdater()
    private var nameColumnIndex: Int? { tableView.tableColumns.firstIndex { $0.identifier == Column.name.identifier } }

    enum Column: String, CaseIterable {
        case name, folder, originalLocation, dateDeleted, dateModified, type, size, tags, dateCreated

        var title: String {
            switch self {
            case .name: return String(localized: "Name")
            case .folder: return String(localized: "Folder")
            case .originalLocation: return String(localized: "Original location")
            case .dateDeleted: return String(localized: "Date deleted")
            case .dateModified: return String(localized: "Date modified")
            case .type: return String(localized: "Type")
            case .size: return String(localized: "Size")
            case .tags: return String(localized: "Tags")
            case .dateCreated: return String(localized: "Date created")
            }
        }

        var width: CGFloat {
            switch self {
            case .name: return 240
            case .folder: return 240
            case .originalLocation: return 190
            case .dateModified, .dateCreated: return 145
            case .dateDeleted: return 135
            case .type: return 135
            case .size: return 85
            case .tags: return 120
            }
        }

        var isContextualOnly: Bool {
            self == .folder || self == .originalLocation || self == .dateDeleted
        }

        var identifier: NSUserInterfaceItemIdentifier { NSUserInterfaceItemIdentifier(rawValue) }
        var sortKey: SortKey? { SortKey(rawValue: rawValue) }
    }

    private static let hiddenColumnsKey = "DetailsHiddenColumns"

    override func loadView() {
        tableView.style = .fullWidth
        tableView.rowHeight = 28
        tableView.intercellSpacing = NSSize(width: 8, height: 0)
        tableView.backgroundColor = ArborTheme.contentCanvasColor(for: tableView.effectiveAppearance)
        tableView.allowsMultipleSelection = true
        tableView.allowsEmptySelection = true
        tableView.allowsColumnReordering = true
        tableView.allowsColumnResizing = true
        tableView.allowsTypeSelect = true
        tableView.columnAutoresizingStyle = .noColumnAutoresizing
        tableView.usesAlternatingRowBackgroundColors = false
        tableView.gridStyleMask = []

        for column in Column.allCases {
            let tableColumn = NSTableColumn(identifier: column.identifier)
            tableColumn.title = column.title
            tableColumn.width = column.width
            tableColumn.minWidth = column == .name ? 120 : 50
            tableColumn.maxWidth = 1200
            if let key = column.sortKey {
                tableColumn.sortDescriptorPrototype = NSSortDescriptor(key: key.rawValue, ascending: true)
            }
            if column == .size { tableColumn.headerCell.alignment = .right }
            tableView.addTableColumn(tableColumn)
        }

        let hidden = Set(UserDefaults.standard.stringArray(forKey: Self.hiddenColumnsKey) ?? [Column.dateCreated.rawValue, Column.tags.rawValue])
        for column in tableView.tableColumns {
            let kind = Column(rawValue: column.identifier.rawValue)
            column.isHidden = hidden.contains(column.identifier.rawValue) || (kind?.isContextualOnly == true)
        }
        tableView.autosaveName = "ArborDetailsColumns"
        tableView.autosaveTableColumns = true

        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(doubleClicked)
        tableView.registerForDraggedTypes([.fileURL, DragDrop.archiveEntryPasteboardType])
        tableView.setDraggingSourceOperationMask([.copy, .move, .generic, .link], forLocal: false)
        tableView.setDraggingSourceOperationMask([.copy, .move, .generic, .link], forLocal: true)
        tableView.draggingDestinationFeedbackStyle = .regular
        tableView.headerView?.menu = makeHeaderMenu()
        tableView.menuProvider = { [weak self] row in
            guard let self else { return nil }
            if row < 0 {
                return self.delegate?.presenter(self, menuFor: [])
            }
            if let title = self.headerTitle(row) {
                return self.groupHeaderMenu(for: title)
            }
            return self.delegate?.presenter(self, menuFor: self.selectedItems)
        }
        tableView.onGroupClick = { [weak self] row in
            guard let self, let title = self.headerTitle(row) else { return }
            self.toggleGroup(title)
        }
        tableView.onMiddleClick = { [weak self] row in
            guard let self, let item = self.item(row), item.isFolder else { return }
            self.delegate?.presenter(self, openInNewTab: [item])
        }
        tableView.onSlowClick = { [weak self] row in
            guard let self, let item = self.item(row) else { return }
            self.delegate?.presenter(self, requestRename: item)
        }
        tableView.isSingleClickMode = { [weak self] in self?.context.display.singleClickToOpen ?? false }
        tableView.onSingleClickOpen = { [weak self] row in
            guard let self, let item = self.item(row) else { return }
            self.delegate?.presenter(self, open: [item])
        }
        tableView.onHover = { [weak self] row in self?.hoverChanged(row) }

        let scroll = ExplorerScrollView(frame: NSRect(x: 0, y: 0, width: 700, height: 500))
        scroll.documentView = tableView
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = true
        scroll.backgroundColor = ArborTheme.contentCanvasColor(for: scroll.effectiveAppearance)
        scroll.borderType = .noBorder
        scroll.backgroundMenuProvider = { [weak self] in
            guard let self else { return nil }
            self.tableView.deselectAll(nil)
            return self.delegate?.presenter(self, menuFor: [])
        }
        view = scroll
    }

    // MARK: ItemPresenter

    var keyView: NSView { tableView }

    var selectedItems: [FileItem] {
        tableView.selectedRowIndexes.compactMap { item($0) }
    }

    var containsFirstResponder: Bool {
        guard let responder = view.window?.firstResponder as? NSView else { return false }
        return responder === tableView || responder.isDescendant(of: tableView)
    }

    var isRenaming: Bool { renamingURL != nil }

    func show(items newItems: [FileItem], context newContext: PresentationContext, scrollToTop: Bool) {
        if let activeURL = renamingURL {
            if !scrollToTop {
                deferredShow = (newItems, newContext)
                return
            }
            renameCancelled = true
            renamingURL = nil
            deferredShow = nil
            if let row = row(of: activeURL), let col = nameColumnIndex,
               let cell = tableView.view(atColumn: col, row: row, makeIfNecessary: false) as? NameCellView {
                cell.setEditing(false)
            }
            view.window?.endEditing(for: nil)
            view.window?.makeFirstResponder(tableView)
            renameCancelled = false
            delegate?.presenterDidCancelRename(self)
        }
        deferredShow = nil
        hoveredRow = -1
        tableView.resetHover()
        pointToSelect.cancel()
        let previouslySelected = Set(selectedItems.map(\.url.pathKey))
        if scrollToTop || newContext.groupBy != context.groupBy {
            collapsedGroups = []
        }
        items = newItems
        rows = Self.buildRows(newItems, groupBy: newContext.groupBy, collapsed: collapsedGroups)
        context = newContext
        tableView.tableColumn(withIdentifier: Column.folder.identifier)?.isHidden = !newContext.isSearch
        tableView.tableColumn(withIdentifier: Column.originalLocation.identifier)?.isHidden = !newContext.isTrash
        tableView.tableColumn(withIdentifier: Column.dateDeleted.identifier)?.isHidden = !newContext.isTrash
        applyRowHeight()
        suppressSortCallback = true
        tableView.sortDescriptors = [NSSortDescriptor(key: newContext.sort.key.rawValue, ascending: newContext.sort.ascending)]
        suppressSortCallback = false
        tableView.reloadData()
        let selectedRows = IndexSet(itemRows.filter { previouslySelected.contains(item($0)!.url.pathKey) })
        tableView.selectRowIndexes(selectedRows, byExtendingSelection: false)
        if scrollToTop { tableView.scrollRowToVisible(0) }
    }

    // MARK: Collapsible groups

    private func toggleGroup(_ title: String) {
        if renamingURL != nil {
            view.window?.makeFirstResponder(tableView)
        }
        if collapsedGroups.contains(title) {
            collapsedGroups.remove(title)
        } else {
            collapsedGroups.insert(title)
        }
        rebuildRowsPreservingSelection()
    }

    private func rebuildRowsPreservingSelection() {
        let previouslySelected = Set(selectedItems.map(\.url.pathKey))
        rows = Self.buildRows(items, groupBy: context.groupBy, collapsed: collapsedGroups)
        tableView.reloadData()
        let selectedRows = IndexSet(itemRows.filter { previouslySelected.contains(item($0)!.url.pathKey) })
        tableView.selectRowIndexes(selectedRows, byExtendingSelection: false)
        delegate?.presenterSelectionDidChange(self)
    }

    private func expandGroupsContaining(_ keys: Set<String>) {
        guard context.groupBy != .none, !collapsedGroups.isEmpty else { return }
        let groups = FileGrouping.groups(items, by: context.groupBy)
        var changed = false
        for group in groups where collapsedGroups.contains(group.title) {
            if group.items.contains(where: { keys.contains($0.url.pathKey) }) {
                collapsedGroups.remove(group.title)
                changed = true
            }
        }
        if changed {
            rows = Self.buildRows(items, groupBy: context.groupBy, collapsed: collapsedGroups)
            tableView.reloadData()
        }
    }

    private func groupHeaderMenu(for title: String) -> NSMenu {
        let menu = NSMenu()
        let isCollapsed = collapsedGroups.contains(title)
        let toggle = NSMenuItem(
            title: isCollapsed ? String(localized: "Expand group") : String(localized: "Collapse group"),
            action: #selector(toggleGroupFromMenu(_:)),
            keyEquivalent: ""
        )
        toggle.target = self
        toggle.representedObject = title
        menu.addItem(toggle)
        menu.addItem(.separator())
        let expandAll = NSMenuItem(title: String(localized: "Expand all groups"), action: #selector(expandAllGroups), keyEquivalent: "")
        expandAll.target = self
        expandAll.isEnabled = !collapsedGroups.isEmpty
        menu.addItem(expandAll)
        let allTitles = Set(FileGrouping.groups(items, by: context.groupBy).map(\.title))
        let collapseAll = NSMenuItem(title: String(localized: "Collapse all groups"), action: #selector(collapseAllGroups), keyEquivalent: "")
        collapseAll.target = self
        collapseAll.isEnabled = collapsedGroups.count < allTitles.count
        menu.addItem(collapseAll)
        return menu
    }

    @objc private func toggleGroupFromMenu(_ sender: NSMenuItem) {
        if let title = sender.representedObject as? String { toggleGroup(title) }
    }

    @objc private func expandAllGroups() {
        if renamingURL != nil {
            view.window?.makeFirstResponder(tableView)
        }
        collapsedGroups = []
        rebuildRowsPreservingSelection()
    }

    @objc private func collapseAllGroups() {
        if renamingURL != nil {
            view.window?.makeFirstResponder(tableView)
        }
        collapsedGroups = Set(FileGrouping.groups(items, by: context.groupBy).map(\.title))
        rebuildRowsPreservingSelection()
    }

    private func applyRowHeight() {
        let height: CGFloat = context.display.compact ? 22 : 28
        if tableView.rowHeight != height { tableView.rowHeight = height }
    }

    func updateDecorations(_ newContext: PresentationContext) {
        context = newContext
        guard !rows.isEmpty, renamingURL == nil else { return }
        applyRowHeight()
        tableView.reloadData(forRowIndexes: IndexSet(rows.indices), columnIndexes: IndexSet(tableView.tableColumns.indices))
    }

    func select(_ urls: Set<URL>, scroll: Bool) {
        guard renamingURL == nil else { return }  // changing selection would end the edit
        let keys = pathKeys(urls)
        expandGroupsContaining(keys)
        let matching = IndexSet(itemRows.filter { keys.contains(item($0)!.url.pathKey) })
        tableView.selectRowIndexes(matching, byExtendingSelection: false)
        if scroll, let first = matching.first { tableView.scrollRowToVisible(first) }
        delegate?.presenterSelectionDidChange(self)
    }

    func selectAllItems() { tableView.selectAll(nil) }
    func selectNoItems() { tableView.deselectAll(nil) }

    func invertSelection() {
        let all = IndexSet(itemRows)
        tableView.selectRowIndexes(all.subtracting(tableView.selectedRowIndexes), byExtendingSelection: false)
    }

    func selectEdge(last: Bool) {
        guard let row = last ? itemRows.last : itemRows.first else { return }
        tableView.selectRowIndexes([row], byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
    }

    func focusContent() {
        view.window?.makeFirstResponder(tableView)
    }

    // MARK: Rename

    func beginRename(_ url: URL) {
        guard let window = view.window else { return }
        if let existing = renamingURL {
            if existing.isSameItem(as: url) { return }
            window.makeFirstResponder(tableView)
        }
        expandGroupsContaining([url.pathKey])
        guard let row = row(of: url), let target = item(row),
              let columnIndex = tableView.tableColumns.firstIndex(where: { $0.identifier == Column.name.identifier }) else { return }
        tableView.selectRowIndexes([row], byExtendingSelection: false)
        tableView.scrollRowToVisible(row)
        guard let cell = tableView.view(atColumn: columnIndex, row: row, makeIfNecessary: true) as? NameCellView,
              let field = cell.textField else { return }
        renamingURL = target.url
        renameCancelled = false
        pointToSelect.cancel()
        field.attributedStringValue = itemTitle(text(for: .name, item: target), underline: false, font: .systemFont(ofSize: 13))
        cell.setEditing(true)
        guard window.makeFirstResponder(field) else {
            cell.setEditing(false)
            renamingURL = nil
            delegate?.presenterDidCancelRename(self)
            return
        }
        selectBaseName(in: field, item: target, displayed: field.stringValue)
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard renamingURL != nil, selector == #selector(NSResponder.cancelOperation(_:)) else { return false }
        renameCancelled = true
        view.window?.makeFirstResponder(tableView)
        return true
    }

    func controlTextDidEndEditing(_ notification: Notification) {
        guard let field = notification.object as? NSTextField, let url = renamingURL else { return }
        renamingURL = nil
        (field.superview as? NameCellView)?.setEditing(false)
        guard let item = items.first(where: { $0.url.isSameItem(as: url) }) else { return }
        let original = item.displayName(showExtensions: context.showExtensions)
        let newName = field.stringValue
        if renameCancelled || newName == original || newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            field.stringValue = original
            delegate?.presenterDidCancelRename(self)
        } else if delegate?.presenter(self, rename: item, to: newName) != true {
            field.stringValue = original
            delegate?.presenterDidCancelRename(self)
        }
        renameCancelled = false
        if let deferred = deferredShow {
            deferredShow = nil
            show(items: deferred.items, context: deferred.context, scrollToTop: false)
        }
        // Return focus to the list only if focus stayed on the closed editor/window.
        DispatchQueue.main.async { [weak self, weak field] in
            guard let self, let window = self.view.window else { return }
            let fr = window.firstResponder
            guard fr == nil || fr === window || fr === field else { return }
            window.makeFirstResponder(self.tableView)
        }
    }

    // MARK: Actions

    @objc private func doubleClicked() {
        guard !context.display.singleClickToOpen else { return }  // the first click already opened it
        let row = tableView.clickedRow
        guard let clicked = item(row) else { return }
        delegate?.presenter(self, open: selectedItems.isEmpty ? [clicked] : selectedItems)
    }

    private func makeHeaderMenu() -> NSMenu {
        let menu = NSMenu()
        for column in Column.allCases where column != .name && !column.isContextualOnly {
            let item = NSMenuItem(title: column.title, action: #selector(toggleColumn(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = column.rawValue
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let fit = NSMenuItem(title: String(localized: "Size All Columns to Fit"), action: #selector(sizeColumnsToFit), keyEquivalent: "")
        fit.target = self
        menu.addItem(fit)
        headerMenuUpdater.tableView = tableView
        menu.delegate = headerMenuUpdater
        return menu
    }

    @objc private func toggleColumn(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let column = tableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(raw)) else { return }
        column.isHidden.toggle()
        let hidden = tableView.tableColumns
            .filter { $0.isHidden && Column(rawValue: $0.identifier.rawValue)?.isContextualOnly != true }
            .map(\.identifier.rawValue)
        UserDefaults.standard.set(hidden, forKey: Self.hiddenColumnsKey)
    }

    @objc private func sizeColumnsToFit() {
        for column in tableView.tableColumns where !column.isHidden {
            guard let kind = Column(rawValue: column.identifier.rawValue) else { continue }
            var width = (column.headerCell.cellSize.width) + 16
            for item in items.prefix(500) {
                width = max(width, (text(for: kind, item: item) as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13)]).width + (kind == .name ? 40 : 16))
            }
            column.width = min(width, 600)
        }
    }

    // MARK: Data source

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        rows.indices.contains(row) && item(row) == nil
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        ExplorerTableRowView()
    }

    func tableViewColumnDidResize(_ notification: Notification) {
        tableView.enumerateAvailableRowViews { rowView, _ in
            rowView.needsDisplay = true
        }
        tableView.needsDisplay = true
    }

    func tableViewColumnDidMove(_ notification: Notification) {
        tableView.enumerateAvailableRowViews { rowView, _ in
            rowView.needsDisplay = true
        }
        tableView.needsDisplay = true
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { item(row) != nil }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        item(row) == nil ? 32 : tableView.rowHeight
    }

    private func text(for column: Column, item: FileItem) -> String {
        switch column {
        case .name: return item.displayName(showExtensions: context.showExtensions)
        case .folder: return item.url.deletingLastPathComponent().path
        case .originalLocation: return TrashService.shared.originalURL(for: item.url)?.deletingLastPathComponent().path ?? "—"
        case .dateDeleted: return Format.date(TrashService.shared.deletedDate(for: item.url) ?? item.modified)
        case .dateModified: return Format.date(item.modified)
        case .dateCreated: return Format.date(item.created)
        case .type: return item.kind
        case .size: return Format.kilobytes(item.size)
        case .tags: return item.tags.map(\.displayName).joined(separator: ", ")
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if rows.indices.contains(row), case .header(let title, let count, let collapsed) = rows[row] {
            let identifier = NSUserInterfaceItemIdentifier("GroupHeader")
            let header = tableView.makeView(withIdentifier: identifier, owner: self) as? GroupHeaderView ?? GroupHeaderView(identifier: identifier)
            header.set(title: title, count: count, collapsed: collapsed)
            return header
        }
        guard let tableColumn, let column = Column(rawValue: tableColumn.identifier.rawValue), let item = item(row) else { return nil }
        let dimmed = context.isDimmed(item)
        if column == .name {
            let cell = tableView.makeView(withIdentifier: tableColumn.identifier, owner: self) as? NameCellView ?? NameCellView(identifier: tableColumn.identifier)
            cell.textField?.delegate = self
            cell.representedURL = item.url
            cell.imageView?.image = IconCache.fastIcon(for: item)
            if !item.isArchiveEntry, IconCache.cachedIcon(for: item.url) == nil {
                let targetURL = item.url
                IconCache.loadIcon(for: targetURL) { [weak cell] image in
                    guard let cell, cell.representedURL?.isSameItem(as: targetURL) == true else { return }
                    cell.imageView?.image = image
                }
            }
            cell.alphaValue = dimmed ? 0.5 : 1
            let display = context.display
            cell.toolTipSource.provider = display.popUpDescriptions ? { display.toolTip(for: item) } : nil
            cell.toolTipSource.install(on: cell)
            cell.onToggle = { [weak self, weak cell] in
                guard let self, let cell else { return }
                let row = self.tableView.row(for: cell)
                guard row >= 0 else { return }
                if self.tableView.isRowSelected(row) {
                    self.tableView.deselectRow(row)
                } else {
                    self.tableView.selectRowIndexes([row], byExtendingSelection: true)
                }
            }
            cell.setTags(item.tags)
            decorate(cell, row: row)
            return cell
        }
        let cell = tableView.makeView(withIdentifier: tableColumn.identifier, owner: self) as? TextCellView ?? TextCellView(identifier: tableColumn.identifier)
        cell.textField?.stringValue = text(for: column, item: item)
        cell.textField?.alignment = column == .size ? .right : .left
        let useTabular = column == .size || column == .dateModified || column == .dateCreated || column == .dateDeleted
        cell.textField?.font = useTabular
            ? .monospacedDigitSystemFont(ofSize: 12.5, weight: .regular)
            : .systemFont(ofSize: 12.5)
        cell.alphaValue = dimmed ? 0.5 : 1
        return cell
    }

    func tableView(_ tableView: NSTableView, typeSelectStringFor tableColumn: NSTableColumn?, row: Int) -> String? {
        guard tableColumn?.identifier == Column.name.identifier, let item = item(row) else { return nil }
        return item.displayName(showExtensions: context.showExtensions)
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        refreshVisibleDecorations()
        delegate?.presenterSelectionDidChange(self)
    }

    // MARK: Hover, underline and check boxes

    /// Sets the name's underline and the check box for one row (skipped while that row is being renamed).
    private func decorate(_ cell: NameCellView, row: Int) {
        guard let item = item(row) else { return }
        if let renamingURL, item.url.isSameItem(as: renamingURL) { return }
        let selected = tableView.isRowSelected(row)
        let hovered = row == hoveredRow
        let display = context.display
        cell.textField?.attributedStringValue = itemTitle(text(for: .name, item: item), underline: display.underlines(hovered: hovered), font: .systemFont(ofSize: 13))
        cell.setCheckBox(reserved: display.checkBoxes, visible: display.showsCheckBox(selected: selected, hovered: hovered), checked: selected)
    }

    private func decorate(row: Int) {
        guard row >= 0, let column = nameColumnIndex,
              let cell = tableView.view(atColumn: column, row: row, makeIfNecessary: false) as? NameCellView else { return }
        decorate(cell, row: row)
    }

    private func refreshVisibleDecorations() {
        let range = tableView.rows(in: tableView.visibleRect)
        guard range.length > 0 else { return }
        for row in range.location..<(range.location + range.length) { decorate(row: row) }
    }

    private func hoverChanged(_ row: Int) {
        guard row != hoveredRow else { return }
        let old = hoveredRow
        hoveredRow = row
        decorate(row: old)
        decorate(row: row)
        guard context.display.singleClickToOpen, row >= 0, renamingURL == nil else { return pointToSelect.cancel() }
        pointToSelect.schedule { [weak self] in
            guard let self, self.hoveredRow == row, self.renamingURL == nil, self.item(row) != nil else { return }
            let extend = NSEvent.modifierFlags.contains(.command)
            if extend || self.tableView.selectedRowIndexes != IndexSet(integer: row) {
                self.tableView.selectRowIndexes([row], byExtendingSelection: extend)
            }
        }
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard !suppressSortCallback, let descriptor = tableView.sortDescriptors.first,
              let raw = descriptor.key, let key = SortKey(rawValue: raw) else { return }
        delegate?.presenter(self, didChangeSort: SortOrder(key: key, ascending: descriptor.ascending))
    }

    // MARK: Drag and drop

    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> NSPasteboardWriting? {
        guard let item = item(row) else { return nil }
        if item.isArchiveEntry { return ArchiveDragPromiseProvider.make(for: item) }
        return item.url as NSURL
    }

    private func dropTarget(row: Int, operation: NSTableView.DropOperation) -> FileItem? {
        guard operation == .on, let target = item(row), target.isFolder else { return nil }
        return target
    }

    func tableView(_ tableView: NSTableView, validateDrop info: NSDraggingInfo, proposedRow row: Int, proposedDropOperation dropOperation: NSTableView.DropOperation) -> NSDragOperation {
        let target = dropTarget(row: row, operation: dropOperation)
        if target == nil { tableView.setDropRow(-1, dropOperation: .on) }
        return delegate?.presenter(self, dropOperationFor: info, onto: target) ?? []
    }

    func tableView(_ tableView: NSTableView, acceptDrop info: NSDraggingInfo, row: Int, dropOperation: NSTableView.DropOperation) -> Bool {
        delegate?.presenter(self, acceptDrop: info, onto: dropTarget(row: row, operation: dropOperation)) ?? false
    }
}

/// Keeps the checkmarks in the column-header menu in sync with the visible columns.
final class HeaderMenuStateUpdater: NSObject, NSMenuDelegate {
    weak var tableView: NSTableView?

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            guard let raw = item.representedObject as? String,
                  let column = tableView?.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(raw)) else { continue }
            item.state = column.isHidden ? .off : .on
        }
    }
}

/// Draws selection highlights bounded to the visible columns (stopping at the last column edge),
/// matching Windows Explorer's Details view so the gutter to the right remains empty folder space.
final class ExplorerTableRowView: NSTableRowView {
    override func drawSelection(in dirtyRect: NSRect) {
        guard selectionHighlightStyle != .none, isSelected else { return }
        var highlightRect = bounds
        if let table = superview as? ExplorerTableView {
            let maxRight = table.contentRightEdge + 4
            if maxRight > 0, highlightRect.width > maxRight {
                highlightRect.size.width = maxRight
            }
        }
        highlightRect = highlightRect.insetBy(dx: 8, dy: 1.5)
        let color: NSColor = isEmphasized ? .selectedContentBackgroundColor : .unemphasizedSelectedContentBackgroundColor
        color.setFill()
        let r = ArborMetrics.selectionCornerRadius
        NSBezierPath(roundedRect: highlightRect, xRadius: r, yRadius: r).fill()
    }
}

/// NSScrollView that guarantees right-clicking any empty background area still opens the folder menu.
final class ExplorerScrollView: NSScrollView {
    var backgroundMenuProvider: (() -> NSMenu?)?

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        backgroundColor = ArborTheme.contentCanvasColor(for: effectiveAppearance)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        if let doc = documentView {
            let docPoint = doc.convert(event.locationInWindow, from: nil)
            if doc.bounds.contains(docPoint) {
                return doc.menu(for: event)
            }
        }
        return backgroundMenuProvider?()
    }
}

/// NSTableView with Explorer mouse behaviour: right-click selects, slow second click renames,
/// clicking outside the last column acts as empty folder space (folder menu & marquee selection).
final class ExplorerTableView: NSTableView {
    var menuProvider: ((Int) -> NSMenu?)?
    var onGroupClick: ((Int) -> Void)?
    var onMiddleClick: ((Int) -> Void)?
    var onSlowClick: ((Int) -> Void)?
    var onSingleClickOpen: ((Int) -> Void)?
    var onHover: ((Int) -> Void)?
    var isSingleClickMode: () -> Bool = { false }
    private var slowClickRow = -1
    private var hoveredRow = -1
    private var hoverArea: NSTrackingArea?
    private let marqueeOverlay = MarqueeOverlayView()

    /// Right edge of the rightmost visible column; everything to the right is empty folder space.
    var contentRightEdge: CGFloat {
        guard let last = tableColumns.lastIndex(where: { !$0.isHidden }) else { return 0 }
        return rect(ofColumn: last).maxX
    }

    /// Returns the row at `point` only when `point` falls within the visible columns (or on a group header).
    /// Returns -1 when clicking past the last column or in empty space below the rows.
    func hitRow(at point: NSPoint) -> Int {
        let r = row(at: point)
        guard r >= 0 else { return -1 }
        if delegate?.tableView?(self, isGroupRow: r) == true { return r }
        return (point.x >= 0 && point.x <= contentRightEdge) ? r : -1
    }

    func rowHighlightRect(for row: Int) -> NSRect {
        var r = rect(ofRow: row)
        let maxRight = contentRightEdge + 4
        if maxRight > 0, r.width > maxRight {
            r.size.width = maxRight
        }
        return r.insetBy(dx: 8, dy: 1.5)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        backgroundColor = ArborTheme.contentCanvasColor(for: effectiveAppearance)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverArea { removeTrackingArea(hoverArea) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self)
        addTrackingArea(area)
        hoverArea = area
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        let next = hitRow(at: convert(event.locationInWindow, from: nil))
        if next != hoveredRow {
            let previous = hoveredRow
            hoveredRow = next
            if previous >= 0 { setNeedsDisplay(rect(ofRow: previous)) }
            if next >= 0 { setNeedsDisplay(rect(ofRow: next)) }
        }
        onHover?(next)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(fireSlowClick), object: nil)
        super.viewWillMove(toWindow: newWindow)
    }

    deinit {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(fireSlowClick), object: nil)
    }

    func resetHover() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(fireSlowClick), object: nil)
        if hoveredRow >= 0 {
            let previous = hoveredRow
            hoveredRow = -1
            setNeedsDisplay(rect(ofRow: previous))
        }
    }

    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        if hoveredRow >= 0 {
            let previous = hoveredRow
            hoveredRow = -1
            setNeedsDisplay(rect(ofRow: previous))
        }
        onHover?(-1)
    }

    override func drawRow(_ row: Int, clipRect: NSRect) {
        if row == hoveredRow, !isRowSelected(row), delegate?.tableView?(self, isGroupRow: row) != true {
            NSColor.labelColor.withAlphaComponent(0.045).setFill()
            let r = ArborMetrics.selectionCornerRadius
            NSBezierPath(roundedRect: rowHighlightRect(for: row), xRadius: r, yRadius: r).fill()
        }
        super.drawRow(row, clipRect: clipRect)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        window?.makeFirstResponder(self)
        let point = convert(event.locationInWindow, from: nil)
        let hit = hitRow(at: point)
        if hit >= 0, delegate?.tableView?(self, isGroupRow: hit) == true {
            return menuProvider?(hit)
        }
        if hit >= 0 {
            if !selectedRowIndexes.contains(hit) { selectRowIndexes([hit], byExtendingSelection: false) }
        } else {
            deselectAll(nil)
        }
        return menuProvider?(hit)
    }

    override func mouseDown(with event: NSEvent) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(fireSlowClick), object: nil)
        let point = convert(event.locationInWindow, from: nil)
        let hit = hitRow(at: point)
        if hit >= 0, delegate?.tableView?(self, isGroupRow: hit) == true {
            onGroupClick?(hit)
            return
        }
        // Clicking outside the last column or in empty space below the rows acts as empty folder space:
        // a plain click clears selection; dragging draws a Windows Explorer marquee selection rectangle.
        if hit < 0 {
            window?.makeFirstResponder(self)
            trackMarqueeSelection(from: point, event: event)
            return
        }
        let column = column(at: point)
        let onName = column >= 0 && tableColumns[column].identifier.rawValue == DetailsViewController.Column.name.rawValue
        let plainClick = event.modifierFlags.intersection([.command, .shift, .option, .control]).isEmpty
        let singleClickMode = isSingleClickMode()
        let wasEditing = window?.firstResponder is NSText
        let startLocation = NSEvent.mouseLocation
        let eligible = !singleClickMode && !wasEditing && event.clickCount == 1 && plainClick && onName && hit >= 0
            && selectedRowIndexes == IndexSet(integer: hit) && window?.firstResponder === self
        let started = Date()
        super.mouseDown(with: event)
        if singleClickMode, !wasEditing, plainClick, event.clickCount == 1, hit >= 0 {
            // Open on click, but not when the click turned into a drag or only finished an inline rename.
            let end = NSEvent.mouseLocation
            if hypot(end.x - startLocation.x, end.y - startLocation.y) < 4 { onSingleClickOpen?(hit) }
            return
        }
        if eligible, selectedRowIndexes == IndexSet(integer: hit), Date().timeIntervalSince(started) < 0.5 {
            slowClickRow = hit
            perform(#selector(fireSlowClick), with: nil, afterDelay: NSEvent.doubleClickInterval + 0.05)
        }
    }

    private func trackMarqueeSelection(from anchor: NSPoint, event: NSEvent) {
        let additive = event.modifierFlags.contains(.command) || event.modifierFlags.contains(.shift)
        let baseSelection = additive ? selectedRowIndexes : IndexSet()
        if !additive { deselectAll(nil) }
        if hoveredRow >= 0 {
            let previous = hoveredRow
            hoveredRow = -1
            setNeedsDisplay(rect(ofRow: previous))
            onHover?(-1)
        }
        let clampedAnchor = NSPoint(
            x: min(max(anchor.x, bounds.minX), bounds.maxX),
            y: min(max(anchor.y, bounds.minY), bounds.maxY)
        )
        var dragged = false
        defer {
            if dragged {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                marqueeOverlay.isHidden = true
                marqueeOverlay.frame = .zero
                CATransaction.commit()
                marqueeOverlay.removeFromSuperview()
            }
        }
        while let next = window?.nextEvent(matching: [.leftMouseDragged, .leftMouseUp]) {
            if next.type == .leftMouseUp { break }
            let rawPoint = convert(next.locationInWindow, from: nil)
            let current = NSPoint(
                x: min(max(rawPoint.x, bounds.minX), bounds.maxX),
                y: min(max(rawPoint.y, bounds.minY), bounds.maxY)
            )
            if !dragged, hypot(current.x - clampedAnchor.x, current.y - clampedAnchor.y) < 4 { continue }
            if !dragged {
                dragged = true
                addSubview(marqueeOverlay, positioned: .above, relativeTo: nil)
            }
            let box = NSRect(
                x: min(clampedAnchor.x, current.x),
                y: min(clampedAnchor.y, current.y),
                width: abs(current.x - clampedAnchor.x),
                height: abs(current.y - clampedAnchor.y)
            )
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            marqueeOverlay.isHidden = false
            marqueeOverlay.frame = box
            CATransaction.commit()
            autoscroll(with: next)
            if marqueeOverlay.superview === self, subviews.last !== marqueeOverlay {
                addSubview(marqueeOverlay, positioned: .above, relativeTo: nil)
            }
            let range = rows(in: box)
            var matched = IndexSet()
            if range.length > 0 {
                for r in range.location..<(range.location + range.length) {
                    guard delegate?.tableView?(self, isGroupRow: r) != true else { continue }
                    if rowHighlightRect(for: r).intersects(box) { matched.insert(r) }
                }
            }
            selectRowIndexes(baseSelection.union(matched), byExtendingSelection: false)
        }
    }

    override func otherMouseUp(with event: NSEvent) {
        if event.buttonNumber == 2 {
            let hit = hitRow(at: convert(event.locationInWindow, from: nil))
            if hit >= 0 { onMiddleClick?(hit) }
            return
        }
        super.otherMouseUp(with: event)
    }

    override func keyDown(with event: NSEvent) {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(fireSlowClick), object: nil)
        super.keyDown(with: event)
    }

    @objc private func fireSlowClick() {
        guard window != nil, selectedRowIndexes == IndexSet(integer: slowClickRow) else { return }
        onSlowClick?(slowClickRow)
    }
}

private final class MarqueeOverlayView: NSView {
    override var wantsUpdateLayer: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func updateLayer() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer?.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.14).cgColor
            layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.65).cgColor
            layer?.borderWidth = 1
        }
        CATransaction.commit()
    }
}

final class NameCellView: NSTableCellView {
    let toolTipSource = LazyToolTip()
    let checkBox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let tagDotsView = NSImageView()
    private var tagDotsWidth: NSLayoutConstraint!
    var representedURL: URL?
    var onToggle: (() -> Void)?
    private var iconAtLeading: NSLayoutConstraint!
    private var iconAfterCheckBox: NSLayoutConstraint!

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        checkBox.translatesAutoresizingMaskIntoConstraints = false
        checkBox.target = self
        checkBox.action = #selector(toggled)
        checkBox.isHidden = true
        addSubview(checkBox)
        let icon = NSImageView()
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.translatesAutoresizingMaskIntoConstraints = false
        let field = NSTextField(labelWithString: "")
        field.font = .systemFont(ofSize: 13)
        field.lineBreakMode = .byTruncatingTail
        field.translatesAutoresizingMaskIntoConstraints = false
        field.cell?.isScrollable = true
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        tagDotsView.imageScaling = .scaleNone
        tagDotsView.translatesAutoresizingMaskIntoConstraints = false
        tagDotsView.isHidden = true
        addSubview(icon)
        addSubview(field)
        addSubview(tagDotsView)
        imageView = icon
        textField = field
        iconAtLeading = icon.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2)
        iconAfterCheckBox = icon.leadingAnchor.constraint(equalTo: checkBox.trailingAnchor, constant: 4)
        tagDotsWidth = tagDotsView.widthAnchor.constraint(equalToConstant: 0)
        NSLayoutConstraint.activate([
            iconAtLeading,
            checkBox.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            checkBox.centerYAnchor.constraint(equalTo: centerYAnchor),
            checkBox.widthAnchor.constraint(equalToConstant: 16),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
            icon.heightAnchor.constraint(equalToConstant: 18),
            field.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            field.trailingAnchor.constraint(lessThanOrEqualTo: tagDotsView.leadingAnchor, constant: -4),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
            tagDotsView.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            tagDotsView.centerYAnchor.constraint(equalTo: centerYAnchor),
            tagDotsWidth,
            tagDotsView.heightAnchor.constraint(equalToConstant: 12),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setTags(_ tags: [FinderTag]) {
        if let dots = FinderTags.dotsImage(for: tags, diameter: 8) {
            tagDotsView.image = dots
            tagDotsView.isHidden = false
            tagDotsWidth.constant = dots.size.width + 2
        } else {
            tagDotsView.image = nil
            tagDotsView.isHidden = true
            tagDotsWidth.constant = 0
        }
    }

    /// `reserved` keeps room for the box on every row so icons don't jump; `visible` shows it.
    func setCheckBox(reserved: Bool, visible: Bool, checked: Bool) {
        if iconAfterCheckBox.isActive != reserved {
            iconAtLeading.isActive = !reserved
            iconAfterCheckBox.isActive = reserved
        }
        checkBox.isHidden = !(reserved && visible)
        checkBox.state = checked ? .on : .off
    }

    @objc private func toggled() { onToggle?() }

    override func layout() {
        super.layout()
        toolTipSource.install(on: self)
    }

    func setEditing(_ editing: Bool) {
        guard let field = textField else { return }
        field.isEditable = editing
        field.isSelectable = editing
        field.drawsBackground = editing
        field.backgroundColor = editing ? .textBackgroundColor : .clear
        field.isBordered = editing
        field.lineBreakMode = editing ? .byClipping : .byTruncatingTail
        tagDotsView.isHidden = editing || (tagDotsView.image == nil)
    }
}

final class TextCellView: NSTableCellView {
    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        let field = NSTextField.label("", size: 12.5, color: .secondaryLabelColor)
        addSubview(field)
        textField = field
        NSLayoutConstraint.activate([
            field.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            field.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            field.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Explorer's collapsible group header: chevron + "Today (3)" followed by a hairline.
final class GroupHeaderView: NSTableCellView {
    private let chevron = NSImageView()
    private let label = NSTextField.label("", size: 12.5, weight: .semibold, color: .secondaryLabelColor)
    private let line = HairlineView(orientation: .horizontal)

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        chevron.translatesAutoresizingMaskIntoConstraints = false
        chevron.contentTintColor = .secondaryLabelColor
        addSubview(chevron)
        addSubview(label)
        addSubview(line)
        NSLayoutConstraint.activate([
            chevron.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            chevron.centerYAnchor.constraint(equalTo: label.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 12),
            chevron.heightAnchor.constraint(equalToConstant: 12),
            label.leadingAnchor.constraint(equalTo: chevron.trailingAnchor, constant: 4),
            label.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -5),
            line.leadingAnchor.constraint(equalTo: label.trailingAnchor, constant: 8),
            line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            line.centerYAnchor.constraint(equalTo: label.centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func set(title: String, count: Int, collapsed: Bool) {
        chevron.image = NSImage.symbol(collapsed ? "chevron.right" : "chevron.down", size: 10, weight: .semibold)
        label.stringValue = "\(title) (\(count))"
    }
}
