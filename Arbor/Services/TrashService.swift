import AppKit

/// Tracks original locations for items trashed by Arbor (enabling Put Back across restarts)
/// and provides Empty Trash and Trash status checks (with Finder AppleEvents fallback when
/// direct `~/.Trash` directory enumeration is restricted by Full Disk Access).
final class TrashService: @unchecked Sendable {
    static let shared = TrashService()

    private let defaultsKey = "ArborTrashOriginals"
    private let timestampsKey = "ArborTrashTimestamps"
    private let lock = NSLock()
    private let finderQueue = DispatchQueue(label: "io.github.iebb.arbor.finder-trash", qos: .userInitiated)
    private var originals: [String: String]
    private var timestamps: [String: Double]
    private var cachedHasItems: Bool?
    private var customFinderProvider: (() throws -> [URL])?

    /// Overridable in unit tests so tests never send live AppleEvents to Finder.
    var finderTrashURLProvider: (() throws -> [URL])? {
        get { lock.withLock { customFinderProvider } }
        set { lock.withLock { customFinderProvider = newValue } }
    }

    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    private init() {
        originals = (UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: String]) ?? [:]
        timestamps = (UserDefaults.standard.dictionary(forKey: timestampsKey) as? [String: Double]) ?? [:]
    }

    var trashURL: URL { FileManager.default.userTrashURL }

    /// Fast non-prompting check for sidebar Trash icon state.
    var isEmpty: Bool {
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: trashURL.path) {
            let empty = contents.allSatisfy { $0 == ".DS_Store" || $0 == ".localized" }
            lock.withLock { cachedHasItems = !empty }
            return empty
        }
        return lock.withLock {
            if let cachedHasItems { return !cachedHasItems }
            return originals.isEmpty
        }
    }

    /// True when Empty Trash actions should be enabled (never falsely disabled when `~/.Trash` is unread yet).
    var canEmpty: Bool {
        if let contents = try? FileManager.default.contentsOfDirectory(atPath: trashURL.path) {
            let empty = contents.allSatisfy { $0 == ".DS_Store" || $0 == ".localized" }
            lock.withLock { cachedHasItems = !empty }
            return !empty
        }
        return lock.withLock { cachedHasItems ?? true }
    }

    func updateKnownHasItems(_ hasItems: Bool) {
        let changed = lock.withLock { () -> Bool in
            let prev = cachedHasItems
            cachedHasItems = hasItems
            return prev != hasItems
        }
        if changed {
            DispatchQueue.main.async {
                NotificationCenter.default.post(name: .arborTrashChanged, object: self)
            }
        }
    }

    static func isPermissionError(_ error: Error) -> Bool {
        let ns = error as NSError
        if ns.domain == NSCocoaErrorDomain && ns.code == NSFileReadNoPermissionError { return true }
        if ns.domain == NSPOSIXErrorDomain && (ns.code == Int(EPERM) || ns.code == Int(EACCES)) { return true }
        if let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError,
           underlying.domain == NSPOSIXErrorDomain,
           underlying.code == Int(EPERM) || underlying.code == Int(EACCES) {
            return true
        }
        return false
    }

    /// Queries Finder for all item URLs currently in the Trash (triggers macOS's native Automation prompt once).
    func listTrashURLsViaFinder() throws -> [URL] {
        if let provider = finderTrashURLProvider {
            let urls = try provider()
            updateKnownHasItems(!urls.isEmpty)
            return urls
        }
        if Edition.isAppStore || Self.isRunningUnitTests {
            throw CocoaError(.fileReadNoPermission)
        }
        return try finderQueue.sync {
            let source = """
            tell application "Finder"
                set uList to URL of every item of trash
                if (count of uList) is 0 then return ""
                set AppleScript's text item delimiters to linefeed
                return uList as text
            end tell
            """
            var errorDict: NSDictionary?
            guard let script = NSAppleScript(source: source) else {
                throw CocoaError(.fileReadNoPermission)
            }
            let descriptor = script.executeAndReturnError(&errorDict)
            if let errorDict {
                let code = (errorDict[NSAppleScript.errorNumber] as? Int) ?? -1
                // -1743 = errAEEventNotPermitted (user declined Automation access)
                if code == -1743 || code == -10004 {
                    throw CocoaError(.fileReadNoPermission)
                }
                let msg = (errorDict[NSAppleScript.errorMessage] as? String) ?? "Finder error \(code)"
                throw NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError, userInfo: [NSLocalizedDescriptionKey: msg])
            }
            let raw = descriptor.stringValue ?? ""
            let urls: [URL] = raw
                .split(whereSeparator: \.isNewline)
                .compactMap { line in
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmed.isEmpty, let url = URL(string: trimmed), url.isFileURL else { return nil }
                    let fileURL = URL(fileURLWithPath: url.path)
                    let name = fileURL.lastPathComponent
                    guard name != ".DS_Store" && name != ".localized" else { return nil }
                    return fileURL
                }
            updateKnownHasItems(!urls.isEmpty)
            return urls
        }
    }

    /// Asks Finder to empty the entire system Trash (used as fallback when direct unlink fails without Full Disk Access).
    func emptyTrashViaFinder() throws {
        if Edition.isAppStore || Self.isRunningUnitTests {
            throw CocoaError(.fileWriteNoPermission)
        }
        try finderQueue.sync {
            let source = """
            tell application "Finder"
                empty the trash without warns before emptying
            end tell
            """
            var errorDict: NSDictionary?
            guard let script = NSAppleScript(source: source) else {
                throw CocoaError(.fileWriteNoPermission)
            }
            _ = script.executeAndReturnError(&errorDict)
            if let errorDict {
                let msg = (errorDict[NSAppleScript.errorMessage] as? String) ?? String(localized: "Couldn't empty the Trash.")
                throw NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError, userInfo: [NSLocalizedDescriptionKey: msg])
            }
        }
        updateKnownHasItems(false)
    }

    @MainActor
    static func openPrivacySettings(pane: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
            NSWorkspace.shared.open(url)
        }
    }

    /// Remembers where a trashed item originally lived so Put Back can restore it.
    func record(original: URL, trashURL: URL) {
        record([(original: original, trashURL: trashURL)])
    }

    func record(_ pairs: [(original: URL, trashURL: URL)]) {
        guard !pairs.isEmpty else { return }
        let now = Date().timeIntervalSince1970
        lock.withLock {
            cachedHasItems = true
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
        if let directItems = try? FileManager.default.contentsOfDirectory(
            at: trashURL,
            includingPropertiesForKeys: nil,
            options: []
        ) {
            let visible = directItems.filter { $0.lastPathComponent != ".DS_Store" && $0.lastPathComponent != ".localized" }
            performEmptyTrash(items: visible, usedFinderListing: false, window: window, confirm: confirm, completion: completion)
            return
        }

        // Direct `~/.Trash` enumeration was blocked by Full Disk Access; query via Finder off the main thread.
        Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else { return }
            let result: Result<[URL], Error>
            do {
                result = .success(try self.listTrashURLsViaFinder())
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                switch result {
                case .success(let urls):
                    let visible = urls.filter { $0.lastPathComponent != ".DS_Store" && $0.lastPathComponent != ".localized" }
                    self.performEmptyTrash(items: visible, usedFinderListing: true, window: window, confirm: confirm, completion: completion)
                case .failure:
                    let alert = NSAlert()
                    alert.messageText = String(localized: "Arbor needs permission to empty the Trash.")
                    alert.informativeText = Edition.isAppStore
                        ? String(localized: "Choose Arbor › Grant Disk Access… and select your startup disk.")
                        : String(localized: "Allow Arbor to control Finder in System Settings › Privacy & Security › Automation, or grant Full Disk Access.")
                    alert.alertStyle = .warning
                    if Edition.isAppStore {
                        alert.addButton(withTitle: String(localized: "Grant Disk Access…"))
                    } else {
                        alert.addButton(withTitle: String(localized: "Open Privacy Settings…"))
                    }
                    alert.addButton(withTitle: String(localized: "Cancel"))
                    if alert.runModal() == .alertFirstButtonReturn {
                        if Edition.isAppStore {
                            SandboxAccess.requestAccess()
                        } else {
                            Self.openPrivacySettings(pane: "Privacy_Automation")
                        }
                    }
                    completion?()
                }
            }
        }
    }

    @MainActor
    private func performEmptyTrash(items: [URL], usedFinderListing: Bool, window: NSWindow?, confirm: Bool, completion: (() -> Void)?) {
        let trash = trashURL
        guard !items.isEmpty else {
            updateKnownHasItems(false)
            NotificationCenter.default.post(name: .arborTrashChanged, object: nil)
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

        FileOperationService.shared.run(
            items.map { .remove($0) },
            actionName: String(localized: "Empty Trash"),
            progressTitle: String(localized: "Emptying the Trash…"),
            window: window,
            presentErrors: !usedFinderListing
        ) { [weak self] _, error in
            guard let self else { return }
            var st = stat()
            let remaining = items.filter { lstat($0.path, &st) == 0 }
            // Fall back to Finder's `empty trash` only when direct unlink failed with an error (never on user Cancel).
            if error != nil && !remaining.isEmpty && !Edition.isAppStore {
                Task.detached(priority: .userInitiated) {
                    let finderErr: Error?
                    do {
                        try TrashService.shared.emptyTrashViaFinder()
                        finderErr = nil
                    } catch {
                        finderErr = error
                    }
                    await MainActor.run {
                        let service = TrashService.shared
                        if let finderErr {
                            FileOperationService.shared.present(finderErr, window: window)
                        } else {
                            service.clearHistory()
                            service.updateKnownHasItems(false)
                        }
                        NotificationCenter.default.post(name: .arborFoldersChanged, object: nil, userInfo: ["folders": [trash]])
                        NotificationCenter.default.post(name: .arborTrashChanged, object: nil)
                        completion?()
                    }
                }
                return
            }
            if error == nil && remaining.isEmpty {
                self.clearHistory(under: trash)
                self.forget(items)
                self.updateKnownHasItems(false)
            } else {
                let removed = items.filter { lstat($0.path, &st) != 0 }
                self.forget(removed)
                self.updateKnownHasItems(!remaining.isEmpty)
                if let error, usedFinderListing {
                    FileOperationService.shared.present(error, window: window)
                }
            }
            NotificationCenter.default.post(name: .arborFoldersChanged, object: nil, userInfo: ["folders": [trash]])
            NotificationCenter.default.post(name: .arborTrashChanged, object: nil)
            completion?()
        }
    }
}
