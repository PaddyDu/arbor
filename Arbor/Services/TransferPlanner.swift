import Foundation

/// Works out the file operations for a copy or move, the Explorer way:
/// - pasting into the same folder makes "name - Copy";
/// - a file name clash asks Replace / Skip / Keep both;
/// - a folder name clash asks whether to **merge** the folders, and merging walks both trees,
///   asking again only for files that clash inside them.
///
/// The questions are asked through closures, so the planner itself is pure and unit-tested.
struct TransferPlanner {
    enum FileChoice { case replace, skip, keepBoth, cancel }
    enum FolderChoice { case merge, skip, keepBoth, cancel }

    struct Conflict {
        let name: String
        let destinationFolder: URL
        /// How many clashes of this kind are still to come (including this one), for "Do this for all".
        let remaining: Int
        let sourceURL: URL
        let existingURL: URL?

        init(
            name: String,
            destinationFolder: URL,
            remaining: Int,
            sourceURL: URL = URL(fileURLWithPath: "/"),
            existingURL: URL? = nil
        ) {
            self.name = name
            self.destinationFolder = destinationFolder
            self.remaining = remaining
            self.sourceURL = sourceURL
            self.existingURL = existingURL
        }
    }

    enum Failure: Error, Equatable {
        case intoItself(name: String)
        case cancelled
        case ioError(String)
    }

    var askAboutFile: (Conflict) -> (FileChoice, applyToAll: Bool)
    var askAboutFolder: (Conflict) -> (FolderChoice, applyToAll: Bool)
    var fileManager = FileManager.default
    var shouldCancel: () -> Bool = { false }
    var onProgress: ((Int, String) -> Void)? = nil

    private struct State {
        var fileChoice: FileChoice?
        var folderChoice: FolderChoice?
        var fileConflictsLeft = 0
        var folderConflictsLeft = 0
        var scannedCount = 0
        /// Per-destination-folder planned item map (`true` = mergeable folder, `false` = file/replaced-by-file)
        /// persisted across separate `planLevel` merges targeting the same destination folder.
        var plannedFolders: [String: [String: Bool]] = [:]
        var plannedFolderSources: [String: [String: [URL]]] = [:]
        var plannedItemSources: [String: [String: URL]] = [:]
    }

    static func pruneDescendants(_ urls: [URL]) -> [URL] {
        var unique: [URL] = []
        var seenKeys = Set<String>()
        for url in urls where seenKeys.insert(url.pathKey).inserted {
            unique.append(url)
        }
        let realDirAncestors: [(raw: URL, resolved: URL)] = unique.compactMap { url in
            var st = stat()
            guard lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR else { return nil }
            return (url, url.resolvingSymlinksInPath())
        }
        guard !realDirAncestors.isEmpty else { return unique }
        return unique.filter { url in
            let resolvedParent = url.parentFolder.resolvingSymlinksInPath()
            return !realDirAncestors.contains { ancestor in
                guard !ancestor.raw.isSameItem(as: url) else { return false }
                return resolvedParent.isSameItem(as: ancestor.resolved) || resolvedParent.isDescendant(of: ancestor.resolved)
            }
        }
    }

    func plan(sources: [URL], into folder: URL, move: Bool) -> Result<[FileOp], Failure> {
        let sources = move ? Self.pruneDescendants(sources) : sources
        for source in sources where isSameFileSystemItem(source, folder) || isDescendantItem(folder, of: source) {
            return .failure(.intoItself(name: source.lastPathComponent))
        }
        var state = State()
        let caseSensitive = isCaseSensitiveVolume(folder)
        var seenNames = Set<String>()
        for source in sources where !isSameFileSystemItem(source.parentFolder, folder) {
            let key = caseSensitive ? source.lastPathComponent : source.lastPathComponent.lowercased()
            let destination = folder.appendingPathComponent(source.lastPathComponent)
            let onDisk = exists(destination)
            if onDisk || !seenNames.insert(key).inserted {
                if isMergeableFolder(source) && (!onDisk || isMergeableFolder(destination)) {
                    state.folderConflictsLeft += 1
                } else {
                    state.fileConflictsLeft += 1
                }
            }
        }
        var ops: [FileOp] = []
        do {
            try planLevel(sources: sources, into: folder, move: move, insideMerge: false, caseSensitive: caseSensitive, state: &state, ops: &ops)
        } catch let failure as Failure {
            return .failure(failure)
        } catch {
            return .failure(.ioError(error.localizedDescription))
        }
        return .success(ops)
    }

    /// `insideMerge`: folders inside a folder being merged merge too, without asking again (as in Explorer).
    private func planLevel(
        sources: [URL],
        into folder: URL,
        move: Bool,
        insideMerge: Bool,
        caseSensitive: Bool,
        virtualExistingFolders: [URL] = [],
        state: inout State,
        ops: inout [FileOp]
    ) throws {
        let folderKey = caseSensitive ? folder.pathKey : folder.pathKey.lowercased()
        func nameKey(_ name: String) -> String { caseSensitive ? name : name.lowercased() }
        func existsInDestination(_ name: String) -> Bool {
            exists(folder.appendingPathComponent(name))
                || virtualExistingFolders.contains { exists($0.appendingPathComponent(name)) }
        }
        func taken(_ name: String) -> Bool {
            state.plannedFolders[folderKey]?[nameKey(name)] != nil || existsInDestination(name)
        }
        func virtualChildFolders(named name: String) -> [URL] {
            virtualExistingFolders
                .map { $0.appendingPathComponent(name) }
                .filter { exists($0) && isMergeableFolder($0) }
        }
        func destinationIsMergeableFolder(name: String, key: String, destination: URL, onDisk: Bool) -> Bool {
            if let planned = state.plannedFolders[folderKey]?[key] { return planned }
            if onDisk { return isMergeableFolder(destination) }
            return !virtualChildFolders(named: name).isEmpty
        }

        for source in sources {
            if shouldCancel() { throw Failure.cancelled }
            state.scannedCount += 1
            if state.scannedCount == 1 || state.scannedCount & 31 == 0 {
                onProgress?(state.scannedCount, source.lastPathComponent)
            }
            let isFolder = isFolderLike(source)

            if isSameFileSystemItem(source.parentFolder, folder) {
                guard !move else { continue }  // Moving onto itself does nothing.
                let name = NameGenerator.copyName(for: source.lastPathComponent, isFolder: isFolder, exists: taken)
                let copyKey = nameKey(name)
                let mergeable = isMergeableFolder(source)
                state.plannedFolders[folderKey, default: [:]][copyKey] = mergeable
                state.plannedItemSources[folderKey, default: [:]][copyKey] = source
                if mergeable { state.plannedFolderSources[folderKey, default: [:]][copyKey, default: []].append(source) }
                ops.append(.copy(source, folder.appendingPathComponent(name)))
                continue
            }

            let destination = folder.appendingPathComponent(source.lastPathComponent)
            let transfer: (URL) -> FileOp = { move ? .move(source, $0) : .copy(source, $0) }
            let key = nameKey(source.lastPathComponent)
            let onDisk = exists(destination)
            let hasVirtualOrPlanned = state.plannedFolders[folderKey]?[key] != nil || existsInDestination(source.lastPathComponent)

            guard hasVirtualOrPlanned else {
                let mergeable = isMergeableFolder(source)
                state.plannedFolders[folderKey, default: [:]][key] = mergeable
                state.plannedItemSources[folderKey, default: [:]][key] = source
                if mergeable { state.plannedFolderSources[folderKey, default: [:]][key, default: []].append(source) }
                ops.append(transfer(destination))
                continue
            }

            func existingItemURL() -> URL? {
                if onDisk { return destination }
                if let plannedSource = state.plannedItemSources[folderKey]?[key] { return plannedSource }
                return virtualExistingFolders
                    .map { $0.appendingPathComponent(source.lastPathComponent) }
                    .first { exists($0) }
            }

            func keepBoth() {
                let (base, ext) = NameGenerator.split(source.lastPathComponent, isFolder: isFolder)
                let name = NameGenerator.uniqueName(base: base, ext: ext, exists: taken)
                let keptKey = nameKey(name)
                let mergeable = isMergeableFolder(source)
                state.plannedFolders[folderKey, default: [:]][keptKey] = mergeable
                state.plannedItemSources[folderKey, default: [:]][keptKey] = source
                if mergeable { state.plannedFolderSources[folderKey, default: [:]][keptKey, default: []].append(source) }
                ops.append(transfer(folder.appendingPathComponent(name)))
            }

            if isMergeableFolder(source) && destinationIsMergeableFolder(name: source.lastPathComponent, key: key, destination: destination, onDisk: onDisk) {
                let choice: FolderChoice
                if insideMerge {
                    choice = .merge
                } else if let remembered = state.folderChoice {
                    choice = remembered
                } else {
                    let answer = askAboutFolder(Conflict(
                        name: source.lastPathComponent,
                        destinationFolder: folder,
                        remaining: max(state.folderConflictsLeft, 1),
                        sourceURL: source,
                        existingURL: existingItemURL()
                    ))
                    choice = answer.0
                    if answer.applyToAll { state.folderChoice = choice }
                }
                if !insideMerge { state.folderConflictsLeft -= 1 }
                switch choice {
                case .cancel:
                    throw Failure.cancelled
                case .skip:
                    continue
                case .keepBoth:
                    keepBoth()
                case .merge:
                    if shouldCancel() { throw Failure.cancelled }
                    let children = try fileManager.contentsOfDirectory(at: source, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey], options: [])
                        .filter { $0.lastPathComponent != ".DS_Store" }
                    let sorted = children.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                    let virtualSources = state.plannedFolderSources[folderKey]?[key] ?? virtualChildFolders(named: source.lastPathComponent)
                    let childDest = destination.normalizedFolder
                    let childDestKey = caseSensitive ? childDest.pathKey : childDest.pathKey.lowercased()
                    // Clashes inside the merged folders count towards "Do this for the next N conflicts".
                    for child in sorted {
                        let childName = child.lastPathComponent
                        let cKey = nameKey(childName)
                        let destChild = destination.appendingPathComponent(childName)
                        let childOnDisk = exists(destChild)
                        let plannedIsFolder = state.plannedFolders[childDestKey]?[cKey]
                        let virtualMatch = virtualSources.map { $0.appendingPathComponent(childName) }.first { exists($0) }
                        if plannedIsFolder != nil || childOnDisk || virtualMatch != nil {
                            let existingIsFolder = plannedIsFolder ?? ((childOnDisk && isMergeableFolder(destChild))
                                || (virtualMatch.map { isMergeableFolder($0) } ?? false))
                            if !(isMergeableFolder(child) && existingIsFolder) {
                                state.fileConflictsLeft += 1
                            }
                        }
                    }
                    try planLevel(sources: sorted, into: childDest, move: move, insideMerge: true, caseSensitive: caseSensitive, virtualExistingFolders: virtualSources, state: &state, ops: &ops)
                    // A move leaves the source folder behind; remove it once it's empty.
                    if move { ops.append(.removeEmptyFolder(source)) }
                }
                continue
            }

            let choice: FileChoice
            if let remembered = state.fileChoice {
                choice = remembered
            } else {
                let answer = askAboutFile(Conflict(
                    name: source.lastPathComponent,
                    destinationFolder: folder,
                    remaining: max(state.fileConflictsLeft, 1),
                    sourceURL: source,
                    existingURL: existingItemURL()
                ))
                choice = answer.0
                if answer.applyToAll { state.fileChoice = choice }
            }
            state.fileConflictsLeft -= 1
            switch choice {
            case .cancel:
                throw Failure.cancelled
            case .skip:
                continue
            case .replace:
                ops.append(.trash(destination))
                let mergeable = isMergeableFolder(source)
                state.plannedFolders[folderKey, default: [:]][key] = mergeable
                state.plannedItemSources[folderKey, default: [:]][key] = source
                state.plannedFolderSources[folderKey, default: [:]][key] = mergeable ? [source] : nil
                ops.append(transfer(destination))
            case .keepBoth:
                keepBoth()
            }
        }
    }

    private func exists(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0
    }

    private func isCaseSensitiveVolume(_ folder: URL) -> Bool {
        (try? folder.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames ?? false
    }

    private func canonicalPath(_ url: URL) -> String {
        if let canon = (try? url.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath {
            return canon
        }
        return url.resolvingSymlinksInPath().standardizedFileURL.path
    }

    private func isSameFileSystemItem(_ a: URL, _ b: URL) -> Bool {
        if let idA = (try? a.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject,
           let idB = (try? b.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject {
            return idA.isEqual(idB)
        }
        return canonicalPath(a) == canonicalPath(b)
    }

    private func isDescendantItem(_ candidate: URL, of ancestor: URL) -> Bool {
        let c = canonicalPath(candidate)
        let a = canonicalPath(ancestor)
        if a == "/" { return c != "/" }
        return c == a || c.hasPrefix(a.hasSuffix("/") ? a : a + "/")
    }

    private func isFolderLike(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else { return false }
        return values.isDirectory == true && values.isPackage != true
    }

    /// Real folders merge; packages such as .app bundles behave like files.
    private func isMergeableFolder(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey, .isSymbolicLinkKey]) else { return false }
        return values.isDirectory == true && values.isPackage != true && values.isSymbolicLink != true
    }
}
