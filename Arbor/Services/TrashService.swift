import AppKit

/// Tracks original locations for items trashed by Arbor (enabling Put Back across restarts)
/// and provides Empty Trash and Trash status checks.
final class TrashService {
    static let shared = TrashService()

    private let defaultsKey = "ArborTrashOriginals"
    private let timestampsKey = "ArborTrashTimestamps"
    private let lock = NSLock()
    private var originals: [String: String]
    private var timestamps: [String: Double]

    private init() {
        originals = (UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: String]) ?? [:]
        timestamps = (UserDefaults.standard.dictionary(forKey: timestampsKey) as? [String: Double]) ?? [:]
    }

    var trashURL: URL { FileManager.default.userTrashURL }

    /// Fast check for whether the user's Trash contains any visible items.
    var isEmpty: Bool {
        let contents = (try? FileManager.default.contentsOfDirectory(atPath: trashURL.path)) ?? []
        return contents.allSatisfy { $0 == ".DS_Store" || $0 == ".localized" }
    }

    /// Remembers where a trashed item originally lived so Put Back can restore it.
    func record(original: URL, trashURL: URL) {
        record([(original: original, trashURL: trashURL)])
    }

    func record(_ pairs: [(original: URL, trashURL: URL)]) {
        guard !pairs.isEmpty else { return }
        let now = Date().timeIntervalSince1970
        lock.withLock {
            for (index, pair) in pairs.enumerated() {
                let key = pair.trashURL.pathKey
                originals[key] = pair.original.pathKey
                timestamps[key] = now + Double(index) * 0.0001
            }
            if originals.count > 2000 {
                let dropCount = originals.count - 1500
                let sortedKeys = originals.keys.sorted { (timestamps[$0] ?? 0) < (timestamps[$1] ?? 0) }
                for key in sortedKeys.prefix(dropCount) {
                    originals.removeValue(forKey: key)
                    timestamps.removeValue(forKey: key)
                }
            }
            UserDefaults.standard.set(originals, forKey: defaultsKey)
            UserDefaults.standard.set(timestamps, forKey: timestampsKey)
        }
    }

    func originalURL(for trashedURL: URL) -> URL? {
        lock.withLock {
            originals[trashedURL.pathKey].map { URL(fileURLWithPath: $0) }
        }
    }

    func deletedDate(for trashedURL: URL) -> Date? {
        lock.withLock {
            timestamps[trashedURL.pathKey].map { Date(timeIntervalSince1970: $0) }
        }
    }

    func forget(_ trashedURLs: [URL]) {
        guard !trashedURLs.isEmpty else { return }
        lock.withLock {
            for url in trashedURLs {
                originals.removeValue(forKey: url.pathKey)
                timestamps.removeValue(forKey: url.pathKey)
            }
            UserDefaults.standard.set(originals, forKey: defaultsKey)
            UserDefaults.standard.set(timestamps, forKey: timestampsKey)
        }
    }

    func clearHistory(under folder: URL) {
        let prefix = folder.pathKey + "/"
        lock.withLock {
            let keys = originals.keys.filter { $0.hasPrefix(prefix) }
            guard !keys.isEmpty else { return }
            for key in keys {
                originals.removeValue(forKey: key)
                timestamps.removeValue(forKey: key)
            }
            UserDefaults.standard.set(originals, forKey: defaultsKey)
            UserDefaults.standard.set(timestamps, forKey: timestampsKey)
        }
    }

    func clearHistory() {
        lock.withLock {
            originals.removeAll()
            timestamps.removeAll()
            UserDefaults.standard.removeObject(forKey: defaultsKey)
            UserDefaults.standard.removeObject(forKey: timestampsKey)
        }
    }

    /// Restores trashed items back to their original paths (or lets the user pick a folder if unknown).
    @MainActor
    func putBack(_ urls: [URL], window: NSWindow?, completion: (() -> Void)? = nil) {
        guard !urls.isEmpty else { return }
        var directMoves: [(source: URL, destination: URL)] = []
        var knownByParent: [String: (folder: URL, items: [URL])] = [:]
        var unknown: [URL] = []

        func pathExists(_ url: URL) -> Bool {
            var st = stat()
            return lstat(url.path, &st) == 0
        }

        var sameNameTargets = Set<String>()
        for url in urls {
            if let orig = originalURL(for: url), orig.lastPathComponent == url.lastPathComponent {
                sameNameTargets.insert(orig.pathKey.lowercased())
            }
        }

        var claimedDirect = Set<String>()
        for url in urls {
            if let orig = originalURL(for: url) {
                let parent = orig.parentFolder
                let key = orig.pathKey.lowercased()
                if orig.lastPathComponent != url.lastPathComponent
                    && !pathExists(orig)
                    && !sameNameTargets.contains(key)
                    && claimedDirect.insert(key).inserted {
                    directMoves.append((source: url, destination: orig))
                } else {
                    var entry = knownByParent[parent.pathKey] ?? (parent, [])
                    entry.items.append(url)
                    knownByParent[parent.pathKey] = entry
                }
            } else {
                unknown.append(url)
            }
        }

        if !unknown.isEmpty {
            let panel = NSOpenPanel()
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.prompt = String(localized: "Restore")
            panel.message = String(localized: "Choose a destination folder to restore the selected items.")
            panel.directoryURL = FileManager.default.userFolderURL(.desktopDirectory) ?? FileManager.default.realHomeDirectory
            if panel.runModal() == .OK, let chosen = panel.url {
                let folder = chosen.normalizedFolder
                var entry = knownByParent[folder.pathKey] ?? (folder, [])
                entry.items.append(contentsOf: unknown)
                knownByParent[folder.pathKey] = entry
            }
        }

        let groups = Array(knownByParent.values)
        var pending = groups.count + (directMoves.isEmpty ? 0 : 1)
        guard pending > 0 else { return }

        func finishBatch(_ items: [URL]) {
            let restored = items.filter { !pathExists($0) }
            self.forget(restored)
            NotificationCenter.default.post(name: .arborTrashChanged, object: nil)
            pending -= 1
            if pending == 0 { completion?() }
        }

        func runGroups() {
            for group in groups {
                let folder = group.folder
                if !FileManager.default.fileExists(atPath: folder.path) {
                    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                }
                FileOperationService.shared.transfer(group.items, to: folder, move: true, window: window) { _ in
                    finishBatch(group.items)
                }
            }
        }

        if !directMoves.isEmpty {
            let ops = directMoves.map { FileOp.move($0.source, $0.destination) }
            let sources = directMoves.map(\.source)
            FileOperationService.shared.run(
                ops,
                actionName: String(localized: "Put Back"),
                progressTitle: String(localized: "Restoring \(Format.items(ops.count))…"),
                window: window
            ) { _, _ in
                finishBatch(sources)
                if !groups.isEmpty {
                    runGroups()
                }
            }
        } else {
            runGroups()
        }
    }

    /// Confirms and permanently deletes all items in the user's Trash.
    @MainActor
    func emptyTrash(window: NSWindow?, confirm: Bool = true, completion: (() -> Void)? = nil) {
        let items = ((try? FileManager.default.contentsOfDirectory(
            at: trashURL,
            includingPropertiesForKeys: nil,
            options: []
        )) ?? []).filter { $0.lastPathComponent != ".DS_Store" && $0.lastPathComponent != ".localized" }

        guard !items.isEmpty else {
            completion?()
            return
        }

        if confirm {
            let alert = NSAlert()
            alert.messageText = String(localized: "Are you sure you want to permanently erase the items in the Trash?")
            alert.informativeText = String(localized: "You can't undo this action.")
            alert.alertStyle = .warning
            alert.addButton(withTitle: String(localized: "Empty Trash"))
            alert.addButton(withTitle: String(localized: "Cancel"))
            guard alert.runModal() == .alertFirstButtonReturn else { return }
        }

        let trash = trashURL
        FileOperationService.shared.run(
            items.map { .remove($0) },
            actionName: String(localized: "Empty Trash"),
            progressTitle: String(localized: "Emptying the Trash…"),
            window: window
        ) { [weak self] _, error in
            if error == nil && self?.isEmpty == true {
                self?.clearHistory(under: trash)
            } else {
                var st = stat()
                let removed = items.filter { lstat($0.path, &st) != 0 }
                self?.forget(removed)
            }
            NotificationCenter.default.post(name: .arborFoldersChanged, object: nil, userInfo: ["folders": [trash]])
            NotificationCenter.default.post(name: .arborTrashChanged, object: nil)
            completion?()
        }
    }
}
