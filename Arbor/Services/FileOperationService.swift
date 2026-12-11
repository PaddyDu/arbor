import AppKit

/// Runs every file-system change Arbor makes, with one app-wide Undo/Redo stack
/// (Explorer's Ctrl+Z works across windows), conflict prompts and a progress window.
@MainActor
final class FileOperationService {
    static let shared = FileOperationService()

    let undoManager: UndoManager = {
        let manager = UndoManager()
        manager.levelsOfUndo = 100
        return manager
    }()

    private init() {}

    // MARK: - Running operations

    private nonisolated static func isUserCancelled(_ error: Error) -> Bool {
        if let cocoa = error as? CocoaError, cocoa.code == .userCancelled { return true }
        let ns = error as NSError
        return ns.domain == NSCocoaErrorDomain && ns.code == CocoaError.userCancelled.rawValue
    }

    private nonisolated static func totalCopyBytes(for ops: [FileOp], shouldCancel: () -> Bool) -> Int64 {
        var total: Int64 = 0
        let fm = FileManager()
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]
        for op in ops {
            if shouldCancel() { return 0 }
            guard case .copy(let src, _) = op else { continue }
            var st = stat()
            guard lstat(src.path, &st) == 0 else { continue }
            let mode = st.st_mode & S_IFMT
            if mode == S_IFREG {
                total += Int64(st.st_size)
            } else if mode == S_IFDIR {
                guard let enumerator = fm.enumerator(at: src, includingPropertiesForKeys: keys, options: [], errorHandler: { _, _ in true }) else { continue }
                var count = 0
                while let child = enumerator.nextObject() as? URL {
                    count += 1
                    if count & 63 == 0 && shouldCancel() { return 0 }
                    if let vals = try? child.resourceValues(forKeys: Set(keys)),
                       vals.isDirectory != true, vals.isSymbolicLink != true {
                        total += Int64(vals.fileSize ?? 0)
                    }
                }
            }
        }
        return total
    }

    private nonisolated static func runOnMain<T>(_ work: @MainActor () -> T) -> T {
        if Thread.isMainThread {
            return MainActor.assumeIsolated(work)
        }
        return DispatchQueue.main.sync {
            MainActor.assumeIsolated(work)
        }
    }

    /// Runs `ops` in the background, showing progress if it takes a while, then registers Undo.
    func run(
        _ ops: [FileOp],
        actionName: String,
        progressTitle: String,
        window: NSWindow?,
        presentErrors: Bool = true,
        existingProgress: (OperationProgress, ProgressWindowController)? = nil,
        completion: (([FileChange], Error?) -> Void)? = nil
    ) {
        guard !ops.isEmpty else {
            existingProgress?.1.finish()
            completion?([], nil)
            return
        }
        let progress: OperationProgress
        let progressWindow: ProgressWindowController
        if let existingProgress {
            progress = existingProgress.0
            progressWindow = existingProgress.1
        } else {
            progress = OperationProgress(total: ops.count)
            progressWindow = ProgressWindowController(title: progressTitle, progress: progress)
            progressWindow.scheduleShow(after: 0.6, over: window)
        }

        Task.detached(priority: .userInitiated) {
            let hasCopies = ops.contains {
                if case .copy = $0 { return true }
                return false
            }
            let copyBytes = hasCopies ? Self.totalCopyBytes(for: ops, shouldCancel: { progress.isCancelled }) : 0
            progress.configure(total: ops.count, totalBytes: copyBytes, indeterminate: false)

            let engine = FileOpEngine(fileManager: FileManager())
            var changes: [FileChange] = []
            var failure: Error?
            for (index, op) in ops.enumerated() {
                if progress.isCancelled { break }
                progress.update(completed: index, currentName: op.itemName)
                do {
                    if let change = try engine.apply(op, progress: progress) { changes.append(change) }
                } catch {
                    if !Self.isUserCancelled(error) {
                        failure = error
                    }
                    break
                }
            }
            progress.update(completed: ops.count, currentName: "")
            let finalChanges = changes
            let finalError = failure
            await MainActor.run {
                progressWindow.finish()
                let service = FileOperationService.shared
                service.didApply(finalChanges, actionName: actionName)
                if let finalError, presentErrors { service.present(finalError, window: window) }
                completion?(finalChanges, finalError)
            }
        }
    }

    /// Runs quick operations (rename, new folder, undo/redo) right away on the main thread.
    @discardableResult
    func runNow(_ ops: [FileOp], actionName: String, window: NSWindow?) -> [FileChange] {
        let engine = FileOpEngine(fileManager: FileManager.default)
        var changes: [FileChange] = []
        for op in ops {
            do {
                if let change = try engine.apply(op) { changes.append(change) }
            } catch {
                present(error, window: window)
                break
            }
        }
        didApply(changes, actionName: actionName)
        return changes
    }

    private static func pathExists(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0
    }

    private func didApply(_ changes: [FileChange], actionName: String) {
        guard !changes.isEmpty else { return }
        var touchedTrash = false
        var trashedPairs: [(original: URL, trashURL: URL)] = []
        var restoredFromTrash: [URL] = []
        for change in changes {
            switch change {
            case let .trashed(original, trashURL):
                touchedTrash = true
                if let trashURL { trashedPairs.append((original: original, trashURL: trashURL)) }
            case let .moved(from, to):
                if from.parentFolder.isAnyTrashFolder {
                    touchedTrash = true
                    restoredFromTrash.append(from)
                }
                if to.parentFolder.isAnyTrashFolder {
                    touchedTrash = true
                    trashedPairs.append((original: from, trashURL: to))
                }
            default:
                break
            }
        }
        TrashService.shared.record(trashedPairs)
        TrashService.shared.forget(restoredFromTrash)
        registerUndo(for: changes, actionName: actionName)
        var folderKeys = Set(changes.flatMap(\.affectedFolders).map(\.pathKey))
        if touchedTrash {
            folderKeys.insert(FileManager.default.userTrashURL.pathKey)
            NotificationCenter.default.post(name: .arborTrashChanged, object: self)
        }
        let folders = Array(folderKeys).map { URL(fileURLWithPath: $0, isDirectory: true) }
        NotificationCenter.default.post(name: .arborFoldersChanged, object: self, userInfo: ["folders": folders])
    }

    private func registerUndo(for changes: [FileChange], actionName: String) {
        let inverse = changes.reversed().compactMap(\.inverse)
        guard !inverse.isEmpty else { return }
        undoManager.registerUndo(withTarget: self) { service in
            // If a trashed original needed by Undo was permanently deleted, don't trash the replacement before failing.
            let missingMoveSource = inverse.first { op in
                if case .move(let from, _) = op, from.parentFolder.isAnyTrashFolder {
                    return !Self.pathExists(from)
                }
                return false
            }
            if let missingMoveSource {
                service.showAlert(
                    message: String(localized: "Couldn't undo “\(actionName)”."),
                    info: String(localized: "“\(missingMoveSource.itemName)” is no longer in the Trash."),
                    window: NSApp.keyWindow
                )
                return
            }
            // Multi-step `.arbor-rename-*` undos/redos must use atomic rollback so failure never strands dotfiles.
            let isAtomicRenameSequence = inverse.count > 1
                && inverse.allSatisfy { op in
                    if case .move = op { return true }
                    return false
                }
                && inverse.contains { op in
                    if case .move(let from, let to) = op {
                        return from.lastPathComponent.hasPrefix(".arbor-rename-") || to.lastPathComponent.hasPrefix(".arbor-rename-")
                    }
                    return false
                }
            if isAtomicRenameSequence {
                _ = service.runAtomicRenames(inverse, actionName: actionName, window: NSApp.keyWindow)
                return
            }
            // Runs synchronously so NSUndoManager files the reverse action under Redo.
            service.runNow(inverse, actionName: actionName, window: NSApp.keyWindow)
        }
        undoManager.setActionName(actionName)
    }

    // MARK: - Copy / move

    /// Pastes or drops `sources` into `folder`. Calls back with the top-level items that resulted
    /// (a merged folder counts as the folder it was merged into).
    func transfer(_ sources: [URL], to folder: URL, move: Bool, window: NSWindow?, completion: (([URL]) -> Void)? = nil) {
        guard !sources.isEmpty else {
            completion?([])
            return
        }
        let title = move
            ? String(localized: "Moving \(Format.items(sources.count)) to “\(Location.displayName(of: folder))”")
            : String(localized: "Copying \(Format.items(sources.count)) to “\(Location.displayName(of: folder))”")
        let progress = OperationProgress(total: sources.count, indeterminate: true)
        progress.setStatusOverride(String(localized: "Preparing items…"))
        let progressWindow = ProgressWindowController(title: title, progress: progress)
        progressWindow.scheduleShow(after: 0.45, over: window)

        Task.detached(priority: .userInitiated) {
            var planner = TransferPlanner(
                askAboutFile: { conflict in
                    Self.runOnMain { FileOperationService.shared.askAboutFile(conflict) }
                },
                askAboutFolder: { conflict in
                    Self.runOnMain { FileOperationService.shared.askAboutFolder(conflict) }
                },
                fileManager: FileManager()
            )
            planner.shouldCancel = { progress.isCancelled }
            planner.onProgress = { count, name in
                progress.setStatusOverride(String(localized: "Preparing \(Format.items(count))… \(name)"))
            }
            let planResult = planner.plan(sources: sources, into: folder, move: move)
            await MainActor.run {
                let service = FileOperationService.shared
                let ops: [FileOp]
                switch planResult {
                case .success(let planned):
                    ops = planned
                case .failure(.intoItself(let name)):
                    progressWindow.finish()
                    service.showAlert(
                        message: String(localized: "The destination folder is a subfolder of the source folder."),
                        info: move ? String(localized: "“\(name)” can't be moved into itself.") : String(localized: "“\(name)” can't be copied into itself."),
                        window: window
                    )
                    completion?([])
                    return
                case .failure(.cancelled):
                    progressWindow.finish()
                    completion?([])
                    return
                case .failure(.ioError(let message)):
                    progressWindow.finish()
                    service.showAlert(message: message, info: nil, window: window)
                    completion?([])
                    return
                }
                guard !ops.isEmpty, !progress.isCancelled else {
                    progressWindow.finish()
                    completion?([])
                    return
                }
                service.run(
                    ops,
                    actionName: move ? String(localized: "Move") : String(localized: "Copy"),
                    progressTitle: title,
                    window: window,
                    existingProgress: (progress, progressWindow)
                ) { changes, _ in
                    let placed: [URL] = changes.compactMap { change in
                        switch change {
                        case .copied(_, let to), .moved(_, let to): return to.parentFolder.isSameItem(as: folder) ? to : nil
                        default: return nil
                        }
                    }
                    let placedKeys = Set(placed.map(\.pathKey))
                    let mergedInto: [URL] = sources.map { folder.appendingPathComponent($0.lastPathComponent) }.filter { target in
                        guard !placedKeys.contains(target.pathKey) else { return false }
                        return changes.contains { change in
                            switch change {
                            case .copied(_, let to), .moved(_, let to): return to.isDescendant(of: target)
                            default: return false
                            }
                        }
                    }
                    completion?(placed + mergedInto)
                }
            }
        }
    }

    nonisolated static func conflictComparisonSummary(source: URL, existing: URL?) -> (
        sourceDetail: String,
        existingDetail: String,
        sourceBadges: [String],
        existingBadges: [String]
    ) {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey, .isDirectoryKey]
        let srcVals = try? source.resourceValues(forKeys: keys)
        let dstVals = existing.flatMap { try? $0.resourceValues(forKeys: keys) }

        let srcSize: Int64? = srcVals?.isDirectory == true ? nil : srcVals?.fileSize.map(Int64.init)
        let dstSize: Int64? = dstVals?.isDirectory == true ? nil : dstVals?.fileSize.map(Int64.init)
        let srcMod = srcVals?.contentModificationDate
        let dstMod = dstVals?.contentModificationDate

        func detailText(size: Int64?, modified: Date?) -> String {
            var parts: [String] = []
            if let size { parts.append(Format.bytesWithExact(size)) }
            if let modified { parts.append(String(localized: "Modified \(Format.date(modified))")) }
            return parts.isEmpty ? "—" : parts.joined(separator: " · ")
        }

        var srcBadges: [String] = []
        var dstBadges: [String] = []
        if let srcMod, let dstMod, abs(srcMod.timeIntervalSince(dstMod)) >= 1 {
            if srcMod > dstMod {
                srcBadges.append(String(localized: "Newer"))
            } else {
                dstBadges.append(String(localized: "Newer"))
            }
        }
        if let srcSize, let dstSize, srcSize != dstSize {
            if srcSize > dstSize {
                srcBadges.append(String(localized: "Larger"))
            } else {
                dstBadges.append(String(localized: "Larger"))
            }
        }
        return (
            detailText(size: srcSize, modified: srcMod),
            detailText(size: dstSize, modified: dstMod),
            srcBadges,
            dstBadges
        )
    }

    private func buildConflictAccessoryView(for conflict: TransferPlanner.Conflict) -> NSView? {
        guard conflict.sourceURL.path != "/" else { return nil }
        let summary = Self.conflictComparisonSummary(source: conflict.sourceURL, existing: conflict.existingURL)

        func makeCard(heading: String, url: URL?, detail: String, badges: [String]) -> NSView {
            let box = NSBox()
            box.boxType = .custom
            box.cornerRadius = 8
            box.borderWidth = 0.75
            box.borderColor = NSColor.separatorColor.withAlphaComponent(0.45)
            box.fillColor = NSColor.controlBackgroundColor.withAlphaComponent(0.6)
            box.contentViewMargins = .zero
            box.translatesAutoresizingMaskIntoConstraints = false

            let icon = NSImageView(image: url.map { IconCache.icon(for: $0) } ?? NSWorkspace.shared.icon(for: .data))
            icon.imageScaling = .scaleProportionallyUpOrDown
            icon.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                icon.widthAnchor.constraint(equalToConstant: 32),
                icon.heightAnchor.constraint(equalToConstant: 32),
            ])

            let titleLabel = NSTextField.label(heading, size: 12, weight: .semibold)
            let headerStack = NSStackView(views: [titleLabel])
            headerStack.orientation = .horizontal
            headerStack.alignment = .centerY
            headerStack.spacing = 6
            for badge in badges {
                let pillBox = NSBox()
                pillBox.boxType = .custom
                pillBox.cornerRadius = 4
                pillBox.borderWidth = 0
                pillBox.fillColor = NSColor.controlAccentColor.withAlphaComponent(0.14)
                pillBox.contentViewMargins = NSSize(width: 5, height: 1)
                let pill = NSTextField.label(badge, size: 10.5, weight: .semibold, color: .controlAccentColor)
                pillBox.contentView?.addSubview(pill)
                if let pillContent = pillBox.contentView {
                    NSLayoutConstraint.activate([
                        pill.leadingAnchor.constraint(equalTo: pillContent.leadingAnchor),
                        pill.trailingAnchor.constraint(equalTo: pillContent.trailingAnchor),
                        pill.topAnchor.constraint(equalTo: pillContent.topAnchor),
                        pill.bottomAnchor.constraint(equalTo: pillContent.bottomAnchor),
                    ])
                }
                headerStack.addArrangedSubview(pillBox)
            }

            let metaLabel = NSTextField.label(detail, size: 11, color: .secondaryLabelColor)
            metaLabel.lineBreakMode = .byTruncatingTail
            metaLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

            let textCol = NSStackView(views: [headerStack, metaLabel])
            textCol.orientation = .vertical
            textCol.alignment = .leading
            textCol.spacing = 2

            let row = NSStackView(views: [icon, textCol])
            row.orientation = .horizontal
            row.alignment = .centerY
            row.spacing = 10
            row.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
            row.translatesAutoresizingMaskIntoConstraints = false

            if let content = box.contentView {
                content.addSubview(row)
                NSLayoutConstraint.activate([
                    row.leadingAnchor.constraint(equalTo: content.leadingAnchor),
                    row.trailingAnchor.constraint(equalTo: content.trailingAnchor),
                    row.topAnchor.constraint(equalTo: content.topAnchor),
                    row.bottomAnchor.constraint(equalTo: content.bottomAnchor),
                ])
            }
            return box
        }

        let incomingCard = makeCard(
            heading: String(localized: "Incoming file"),
            url: conflict.sourceURL,
            detail: summary.sourceDetail,
            badges: summary.sourceBadges
        )
        let existingCard = makeCard(
            heading: String(localized: "Existing file in destination"),
            url: conflict.existingURL,
            detail: summary.existingDetail,
            badges: summary.existingBadges
        )
        let stack = NSStackView(views: [incomingCard, existingCard])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 6
        stack.frame = NSRect(x: 0, y: 0, width: 380, height: 108)
        NSLayoutConstraint.activate([
            incomingCard.widthAnchor.constraint(equalToConstant: 380),
            existingCard.widthAnchor.constraint(equalToConstant: 380),
        ])
        stack.layoutSubtreeIfNeeded()
        return stack
    }

    private func askAboutFile(_ conflict: TransferPlanner.Conflict) -> (TransferPlanner.FileChoice, applyToAll: Bool) {
        let alert = NSAlert()
        alert.messageText = String(localized: "The destination already has a file named “\(conflict.name)”")
        alert.informativeText = String(localized: "in “\(Location.displayName(of: conflict.destinationFolder))”. Replacing moves the existing file to the Trash.")
        alert.accessoryView = buildConflictAccessoryView(for: conflict)
        alert.addButton(withTitle: String(localized: "Replace"))
        alert.addButton(withTitle: String(localized: "Skip"))
        alert.addButton(withTitle: String(localized: "Keep Both"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        addApplyToAll(alert, remaining: conflict.remaining)
        let response = alert.runModal()
        let applyToAll = alert.suppressionButton?.state == .on
        switch response {
        case .alertFirstButtonReturn: return (.replace, applyToAll)
        case .alertSecondButtonReturn: return (.skip, applyToAll)
        case .alertThirdButtonReturn: return (.keepBoth, applyToAll)
        default: return (.cancel, false)
        }
    }

    /// Explorer's "Confirm Folder Replace": merging keeps everything and only asks about files that clash.
    private func askAboutFolder(_ conflict: TransferPlanner.Conflict) -> (TransferPlanner.FolderChoice, applyToAll: Bool) {
        let alert = NSAlert()
        alert.messageText = String(localized: "This destination already contains a folder named “\(conflict.name)”")
        alert.informativeText = String(localized: "If any files have the same names, you'll be asked whether to replace those files.\n\nDo you want to merge the two folders?")
        alert.addButton(withTitle: String(localized: "Merge"))
        alert.addButton(withTitle: String(localized: "Skip"))
        alert.addButton(withTitle: String(localized: "Keep Both"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        addApplyToAll(alert, remaining: conflict.remaining)
        let response = alert.runModal()
        let applyToAll = alert.suppressionButton?.state == .on
        switch response {
        case .alertFirstButtonReturn: return (.merge, applyToAll)
        case .alertSecondButtonReturn: return (.skip, applyToAll)
        case .alertThirdButtonReturn: return (.keepBoth, applyToAll)
        default: return (.cancel, false)
        }
    }

    private func addApplyToAll(_ alert: NSAlert, remaining: Int) {
        guard remaining > 1 else { return }
        alert.showsSuppressionButton = true
        alert.suppressionButton?.title = remaining - 1 == 1
            ? String(localized: "Do this for the next conflict")
            : String(localized: "Do this for the next \(remaining - 1) conflicts")
    }

    // MARK: - Delete

    func trash(_ urls: [URL], window: NSWindow?) {
        let urls = TransferPlanner.pruneDescendants(urls)
        guard !urls.isEmpty else { return }
        let title = String(localized: "Moving \(Format.items(urls.count)) to the Trash")
        run(urls.map { .trash($0) }, actionName: String(localized: "Delete"), progressTitle: title, window: window, presentErrors: false) { [weak self] changes, error in
            guard let self, let error else { return }
            let done = Set(changes.compactMap { change -> String? in
                if case .trashed(let original, _) = change { return original.pathKey }
                return nil
            })
            let remaining = urls.filter { !done.contains($0.pathKey) }
            let nsError = error as NSError
            let noTrash = nsError.domain == NSCocoaErrorDomain && nsError.code == CocoaError.featureUnsupported.rawValue
            if noTrash, let first = remaining.first {
                let alert = NSAlert()
                alert.messageText = remaining.count == 1
                    ? String(localized: "“\(first.lastPathComponent)” can't be moved to the Trash.")
                    : String(localized: "These \(remaining.count) items can't be moved to the Trash.")
                alert.informativeText = remaining.count == 1
                    ? String(localized: "This drive doesn't have a Trash. Do you want to delete it permanently?")
                    : String(localized: "This drive doesn't have a Trash. Do you want to delete them permanently?")
                alert.alertStyle = .warning
                alert.addButton(withTitle: String(localized: "Delete"))
                alert.addButton(withTitle: String(localized: "Cancel"))
                if alert.runModal() == .alertFirstButtonReturn {
                    self.deletePermanently(remaining, window: window, confirm: false)
                }
            } else {
                self.present(error, window: window)
            }
        }
    }

    /// Shift+Delete: no Trash, no Undo, so Explorer asks first.
    func deletePermanently(_ urls: [URL], window: NSWindow?, confirm: Bool = true) {
        let urls = TransferPlanner.pruneDescendants(urls)
        guard let first = urls.first else { return }
        if confirm {
            let alert = NSAlert()
            alert.messageText = urls.count == 1
                ? String(localized: "Are you sure you want to permanently delete “\(first.lastPathComponent)”?")
                : String(localized: "Are you sure you want to permanently delete these \(urls.count) items?")
            alert.informativeText = String(localized: "You can't undo this action.")
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Delete"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }
        run(urls.map { .remove($0) }, actionName: String(localized: "Delete"), progressTitle: String(localized: "Deleting \(Format.items(urls.count))"), window: window) { _, _ in
            let removed = urls.filter { !Self.pathExists($0) }
            if removed.contains(where: { $0.parentFolder.isAnyTrashFolder }) {
                TrashService.shared.forget(removed)
                NotificationCenter.default.post(name: .arborTrashChanged, object: self)
            }
            let folders = Array(Set(urls.map { $0.parentFolder.pathKey })).map { URL(fileURLWithPath: $0, isDirectory: true) }
            NotificationCenter.default.post(name: .arborFoldersChanged, object: self, userInfo: ["folders": folders])
        }
    }

    // MARK: - Rename and create

    /// Executes a multi-step rename atomically by rolling back completed steps on failure so
    /// temporary `.arbor-rename-*` dotfiles are never left behind.
    private func runAtomicRenames(_ ops: [FileOp], actionName: String, window: NSWindow?) -> [FileChange] {
        let engine = FileOpEngine(fileManager: FileManager.default)
        var changes: [FileChange] = []
        for op in ops {
            do {
                if let change = try engine.apply(op) { changes.append(change) }
            } catch {
                for change in changes.reversed() {
                    if let inverse = change.inverse { _ = try? engine.apply(inverse) }
                }
                present(error, window: window)
                return []
            }
        }
        didApply(changes, actionName: actionName)
        return changes
    }

    /// Renames one item. Returns the new URL, or nil if nothing changed.
    @discardableResult
    func rename(_ url: URL, to newName: String, window: NSWindow?) -> URL? {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != url.lastPathComponent else { return nil }
        if let problem = NameGenerator.validate(trimmed) {
            showAlert(message: problem, info: nil, window: window)
            return nil
        }
        let destination = url.deletingLastPathComponent().appendingPathComponent(trimmed)
        let caseOnly = destination.pathKey.lowercased() == url.pathKey.lowercased()
        if !caseOnly && Self.pathExists(destination) {
            showAlert(message: String(localized: "There is already a file with the same name in this location."), info: String(localized: "“\(trimmed)”"), window: window)
            return nil
        }
        let ops: [FileOp]
        if caseOnly {
            // Case-insensitive volumes need a detour to change only the letter case.
            let temp = url.deletingLastPathComponent().appendingPathComponent(".arbor-rename-\(UUID().uuidString)")
            ops = [.move(url, temp), .move(temp, destination)]
        } else {
            ops = [.move(url, destination)]
        }
        let changes = runAtomicRenames(ops, actionName: String(localized: "Rename"), window: window)
        return changes.count == ops.count ? destination : nil
    }

    /// Explorer's multi-rename: "Holiday (1).jpg", "Holiday (2).jpg" … Returns (old, new) pairs.
    func batchRename(_ urls: [URL], base: String, window: NSWindow?) -> [(from: URL, to: URL)] {
        if let problem = NameGenerator.validate(base) {
            showAlert(message: problem, info: nil, window: window)
            return []
        }
        let originals = urls.map { url -> (name: String, isFolder: Bool) in
            let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            let isFolder = (values?.isDirectory == true) && (values?.isPackage != true)
            return (url.lastPathComponent, isFolder)
        }
        let names = NameGenerator.batchNames(base: base.trimmingCharacters(in: .whitespacesAndNewlines), originals: originals)
        var candidates: [(from: URL, to: URL)] = zip(urls, names)
            .filter { $0.0.lastPathComponent != $0.1 }
            .map { ($0.0, $0.0.deletingLastPathComponent().appendingPathComponent($0.1)) }
        while true {
            let movablePaths = Set(candidates.map { $0.from.pathKey.lowercased() })
            let filtered = candidates.filter { item in
                let destKey = item.to.pathKey.lowercased()
                return !Self.pathExists(item.to) || movablePaths.contains(destKey)
            }
            if filtered.count == candidates.count { break }
            candidates = filtered
        }
        // Two passes through temporary names so items can swap names safely.
        var firstPass: [FileOp] = []
        var secondPass: [FileOp] = []
        var results: [(from: URL, to: URL)] = []
        for candidate in candidates {
            let temp = candidate.from.deletingLastPathComponent().appendingPathComponent(".arbor-rename-\(UUID().uuidString)")
            firstPass.append(.move(candidate.from, temp))
            secondPass.append(.move(temp, candidate.to))
            results.append(candidate)
        }
        let changes = runAtomicRenames(firstPass + secondPass, actionName: String(localized: "Rename"), window: window)
        return changes.count == firstPass.count * 2 ? results : []
    }

    func newFolder(in folder: URL, window: NSWindow?) -> URL? {
        let name = NameGenerator.uniqueName(base: String(localized: "New Folder"), ext: nil) {
            Self.pathExists(folder.appendingPathComponent($0))
        }
        let url = folder.appendingPathComponent(name, isDirectory: true)
        return runNow([.createFolder(url)], actionName: String(localized: "New Folder"), window: window).isEmpty ? nil : url
    }

    func newTextDocument(in folder: URL, window: NSWindow?) -> URL? {
        let name = NameGenerator.uniqueName(base: String(localized: "New Text Document"), ext: "txt") {
            Self.pathExists(folder.appendingPathComponent($0))
        }
        let url = folder.appendingPathComponent(name)
        return runNow([.createFile(url)], actionName: String(localized: "New Text Document"), window: window).isEmpty ? nil : url
    }

    func newFile(from template: NewItemTemplate, in folder: URL, window: NSWindow?) -> URL? {
        do {
            let url = try NewItemTemplates.create(template, in: folder)
            didApply([.created(url)], actionName: template.title)
            return url
        } catch {
            present(error, window: window)
            return nil
        }
    }

    /// Creates a macOS Finder-compatible alias (shortcut) for `url` in `folder`.
    func createAlias(for url: URL, in folder: URL, window: NSWindow?) -> URL? {
        let base = url.lastPathComponent + " " + String(localized: "alias")
        let name = NameGenerator.uniqueName(base: base, ext: nil) {
            Self.pathExists(folder.appendingPathComponent($0))
        }
        let destination = folder.appendingPathComponent(name)
        do {
            let bookmark = try url.bookmarkData(options: .suitableForBookmarkFile, includingResourceValuesForKeys: nil, relativeTo: nil)
            try URL.writeBookmarkData(bookmark, to: destination)
            didApply([.created(destination)], actionName: String(localized: "Create Alias"))
            return destination
        } catch {
            present(error, window: window)
            return nil
        }
    }

    // MARK: - Archives (ZIP / TAR)

    /// Compresses `urls` into an archive of the chosen format. Calls back with the new archive URL.
    func compress(_ urls: [URL], format: ArchiveFormat = .zip, into destinationFolder: URL? = nil, window: NSWindow?, completion: @escaping (URL?) -> Void) {
        guard !urls.isEmpty else { return completion(nil) }
        let title = String(localized: "Compressing \(Format.items(urls.count))")
        let cancelFlag = CancellationFlag()
        let progress = OperationProgress(total: urls.count, indeterminate: true, onCancel: { cancelFlag.cancel() })
        progress.update(completed: 0, currentName: urls.first?.lastPathComponent ?? "")
        let progressWindow = ProgressWindowController(title: title, progress: progress)
        progressWindow.scheduleShow(after: 0.6, over: window)
        Task.detached(priority: .userInitiated) {
            let result: Result<URL, Error>
            do {
                result = .success(try ArchiveService.compress(urls, format: format, into: destinationFolder, cancelFlag: cancelFlag))
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                progressWindow.finish()
                let service = FileOperationService.shared
                switch result {
                case .success(let destination):
                    service.didApply([.created(destination)], actionName: String(localized: "Compress"))
                    completion(destination)
                case .failure(let error) where Self.isUserCancelled(error):
                    completion(nil)
                case .failure(let error):
                    let detail = (error as NSError).localizedFailureReason
                    service.showAlert(
                        message: String(localized: "Arbor couldn't create the archive."),
                        info: detail,
                        window: window
                    )
                    completion(nil)
                }
            }
        }
    }

    /// Compresses `urls` using full 7-Zip–style `ArchiveCompressionOptions`.
    func compress(_ urls: [URL], options: ArchiveCompressionOptions, window: NSWindow?, completion: @escaping (URL?) -> Void) {
        guard !urls.isEmpty else { return completion(nil) }
        let title = String(localized: "Compressing \(Format.items(urls.count))")
        let cancelFlag = CancellationFlag()
        let progress = OperationProgress(total: urls.count, indeterminate: true, onCancel: { cancelFlag.cancel() })
        progress.update(completed: 0, currentName: options.archiveName)
        let progressWindow = ProgressWindowController(title: title, progress: progress)
        progressWindow.scheduleShow(after: 0.6, over: window)
        Task.detached(priority: .userInitiated) {
            let result: Result<URL, Error>
            do {
                result = .success(try ArchiveService.compress(urls, options: options, cancelFlag: cancelFlag))
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                progressWindow.finish()
                let service = FileOperationService.shared
                switch result {
                case .success(let destination):
                    service.didApply([.created(destination)], actionName: String(localized: "Compress"))
                    if options.deleteAfterCompression {
                        let toTrash = urls.filter {
                            !$0.isSameFileSystemItem(as: destination) && !destination.isFileSystemDescendant(of: $0)
                        }
                        if !toTrash.isEmpty { service.trash(toTrash, window: window) }
                    }
                    completion(destination)
                case .failure(let error) where Self.isUserCancelled(error):
                    completion(nil)
                case .failure(let error):
                    let detail = (error as NSError).localizedFailureReason
                    service.showAlert(
                        message: String(localized: "Arbor couldn't create the archive."),
                        info: detail,
                        window: window
                    )
                    completion(nil)
                }
            }
        }
    }

    /// Extracts `archive` (ZIP, 7z, TAR, TAR.GZ, TAR.BZ2, TAR.XZ) into `destinationFolder`.
    /// Prompts for a password automatically if extraction fails on an encrypted archive.
    func extract(_ archive: URL, to destinationFolder: URL? = nil, createSubfolder: Bool = true, password: String? = nil, window: NSWindow?, completion: @escaping (URL?) -> Void) {
        let title = String(localized: "Extracting “\(archive.lastPathComponent)”")
        let cancelFlag = CancellationFlag()
        let progress = OperationProgress(total: 1, indeterminate: true, onCancel: { cancelFlag.cancel() })
        progress.update(completed: 0, currentName: archive.lastPathComponent)
        let progressWindow = ProgressWindowController(title: title, progress: progress)
        progressWindow.scheduleShow(after: 0.6, over: window)
        Task.detached(priority: .userInitiated) {
            let result: Result<URL, Error>
            do {
                result = .success(try ArchiveService.extract(archive, to: destinationFolder, createSubfolder: createSubfolder, password: password, cancelFlag: cancelFlag))
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                progressWindow.finish()
                let service = FileOperationService.shared
                switch result {
                case .success(let destination):
                    if createSubfolder {
                        service.didApply([.created(destination)], actionName: String(localized: "Extract"))
                    } else {
                        NotificationCenter.default.post(name: .arborFoldersChanged, object: service, userInfo: ["folders": [destination]])
                    }
                    completion(destination)
                case .failure(let error) where Self.isUserCancelled(error):
                    completion(nil)
                case .failure(let error):
                    let format = ArchiveFormat.detect(for: archive)
                    if password == nil, format == .zip || (format == .sevenZip && ArchiveService.sevenZipExecutablePath() != nil),
                       let entered = service.promptArchivePassword(for: archive.lastPathComponent) {
                        service.extract(archive, to: destinationFolder, createSubfolder: createSubfolder, password: entered, window: window, completion: completion)
                        return
                    }
                    let detail = (error as NSError).localizedFailureReason
                        ?? String(localized: "The archive may be damaged, password-protected, or use an unsupported format.")
                    service.showAlert(
                        message: String(localized: "Arbor couldn't extract “\(archive.lastPathComponent)”."),
                        info: detail,
                        window: window
                    )
                    completion(nil)
                }
            }
        }
    }

    func promptArchivePassword(for archiveName: String) -> String? {
        let alert = NSAlert()
        alert.messageText = String(localized: "Enter password for “\(archiveName)”")
        alert.informativeText = String(localized: "This archive may be password-protected.")
        alert.addButton(withTitle: String(localized: "OK"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let value = field.stringValue
        return value.isEmpty ? nil : value
    }

    /// Extracts one or more entries from an archive into `destinationFolder`.
    func extractArchiveEntries(_ entries: [(archive: URL, innerPath: String, isDirectory: Bool)], to destinationFolder: URL, password: String? = nil, window: NSWindow?, completion: @escaping ([URL]) -> Void) {
        guard let first = entries.first else { return completion([]) }
        let title = entries.count == 1
            ? String(localized: "Extracting “\((first.innerPath as NSString).lastPathComponent)”")
            : String(localized: "Extracting \(Format.items(entries.count))")
        let cancelFlag = CancellationFlag()
        let progress = OperationProgress(total: entries.count, indeterminate: entries.count == 1, onCancel: { cancelFlag.cancel() })
        progress.update(completed: 0, currentName: (first.innerPath as NSString).lastPathComponent)
        let progressWindow = ProgressWindowController(title: title, progress: progress)
        progressWindow.scheduleShow(after: 0.5, over: window)
        Task.detached(priority: .userInitiated) {
            var extractedURLs: [URL] = []
            var firstError: Error?
            for (index, entry) in entries.enumerated() {
                if cancelFlag.isCancelled { break }
                progress.update(completed: index, currentName: (entry.innerPath as NSString).lastPathComponent)
                do {
                    let out = try ArchiveService.extractSingleEntry(
                        archive: entry.archive,
                        innerPath: entry.innerPath,
                        to: destinationFolder,
                        isDirectory: entry.isDirectory,
                        password: password,
                        cancelFlag: cancelFlag
                    )
                    extractedURLs.append(out)
                } catch {
                    firstError = error
                    break
                }
            }
            let finalExtracted = extractedURLs
            let finalError = firstError
            await MainActor.run {
                progressWindow.finish()
                let service = FileOperationService.shared
                if !finalExtracted.isEmpty {
                    service.didApply(finalExtracted.map { .created($0) }, actionName: String(localized: "Extract"))
                }
                if let finalError, !Self.isUserCancelled(finalError) {
                    let format = ArchiveFormat.detect(for: first.archive)
                    if password == nil, finalExtracted.isEmpty,
                       format == .zip || (format == .sevenZip && ArchiveService.sevenZipExecutablePath() != nil),
                       let entered = service.promptArchivePassword(for: first.archive.lastPathComponent) {
                        service.extractArchiveEntries(entries, to: destinationFolder, password: entered, window: window, completion: completion)
                        return
                    }
                    let entryName = (first.innerPath as NSString).lastPathComponent
                    service.showAlert(
                        message: String(localized: "Arbor couldn't extract “\(entryName)”."),
                        info: (finalError as NSError).localizedFailureReason,
                        window: window
                    )
                }
                completion(finalExtracted)
            }
        }
    }

    /// Extracts a single entry from an archive into `destinationFolder`.
    func extractArchiveEntry(archive: URL, innerPath: String, isDirectory: Bool = false, to destinationFolder: URL, window: NSWindow?, completion: @escaping (URL?) -> Void) {
        extractArchiveEntries([(archive, innerPath, isDirectory)], to: destinationFolder, window: window) { urls in
            completion(urls.first)
        }
    }

    // MARK: - Alerts

    func present(_ error: Error, window: NSWindow?) {
        let alert = NSAlert(error: error)
        if let window, window.attachedSheet == nil {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    func showAlert(message: String, info: String?, window: NSWindow?) {
        let alert = NSAlert()
        alert.messageText = message
        alert.informativeText = info ?? ""
        if let window, window.attachedSheet == nil {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }
}
