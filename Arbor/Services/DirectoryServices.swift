import AppKit
import CoreServices
import UniformTypeIdentifiers

/// Reads folder contents off the main thread.
enum DirectoryLoader {
    static func load(_ url: URL, showHidden: Bool) async throws -> [FileItem] {
        let hideProtected = Preferences.shared[.hideProtectedSystemFiles]
        let isTrash = url.isTrashFolder
        return try await Task.detached(priority: .userInitiated) {
            do {
                let urls = try FileManager().contentsOfDirectory(
                    at: url,
                    includingPropertiesForKeys: FileItem.resourceKeys,
                    options: showHidden ? [] : [.skipsHiddenFiles]
                )
                let items = urls
                    .filter { !(showHidden && hideProtected && ProtectedFiles.isProtected($0)) }
                    .compactMap { FileItem(url: $0) }
                if isTrash {
                    TrashService.shared.updateKnownHasItems(!items.isEmpty)
                }
                return items
            } catch {
                // `~/.Trash` requires Full Disk Access for direct `opendir`, whereas Finder can list Trash items
                // after a one-time native macOS Automation permission prompt ("Arbor wants access to control Finder").
                if isTrash, TrashService.isPermissionError(error), !Edition.isAppStore {
                    let trashURLs = try TrashService.shared.listTrashURLsViaFinder()
                    return trashURLs
                        .filter { entry in
                            let name = entry.lastPathComponent
                            if name == ".DS_Store" || name == ".localized" { return false }
                            if !showHidden && name.hasPrefix(".") { return false }
                            if showHidden && hideProtected && ProtectedFiles.isProtected(entry) { return false }
                            return true
                        }
                        .compactMap { FileItem(url: $0) }
                }
                throw error
            }
        }.value
    }

    /// Child folders only, sorted naturally — what the navigation tree shows.
    static func subfolders(of url: URL, showHidden: Bool) async -> [FileItem] {
        let items = (try? await load(url, showHidden: showHidden)) ?? []
        return items
            .filter(\.isFolder)
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

/// "Hide protected operating system files": macOS bookkeeping files and the Unix folders at the top
/// of the startup disk stay hidden even when hidden items are shown.
enum ProtectedFiles {
    static let names: Set<String> = [
        ".DS_Store", ".localized", "Icon\r", ".fseventsd", ".Spotlight-V100", ".Trashes", ".TemporaryItems",
        ".DocumentRevisions-V100", ".VolumeIcon.icns", ".apdisk", ".com.apple.timemachine.donotpresent",
        ".PKInstallSandboxManager-SystemSoftware", ".vol", ".file", ".nofollow", ".resolve", ".hotfiles.btree",
    ]
    static let rootNames: Set<String> = ["bin", "sbin", "usr", "private", "cores", "dev", "etc", "tmp", "var"]

    static func isProtected(_ url: URL) -> Bool {
        let name = url.lastPathComponent
        if names.contains(name) || name.hasPrefix("._") { return true }
        return url.deletingLastPathComponent().pathKey == "/" && rootNames.contains(name)
    }

    /// Folders skipped when "Include system directories" is off.
    static var systemDirectories: [String] {
        ["/System", "/Library", "/private", "/usr", "/bin", "/sbin", "/cores", "/dev",
         FileManager.default.realHomeDirectory.appendingPathComponent("Library").pathKey]
    }
}

/// Watches one folder for entries being added, removed or renamed.
/// Opens the directory descriptor off the main thread so TCC prompts or slow mounts never stall the UI.
final class DirectoryWatcher {
    var onChange: (() -> Void)?
    private let lock = NSLock()
    private var source: DispatchSourceFileSystemObject?
    private var pending: DispatchWorkItem?
    private var generation = 0

    func watch(_ url: URL?) {
        stop()
        guard let url else { return }
        let expected: Int = lock.withLock {
            generation += 1
            return generation
        }
        let path = url.path
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let descriptor = open(path, O_EVTONLY)
            guard descriptor >= 0 else { return }
            DispatchQueue.main.async {
                guard let self else {
                    close(descriptor)
                    return
                }
                let created = self.lock.withLock { () -> DispatchSourceFileSystemObject? in
                    guard self.generation == expected else { return nil }
                    let source = DispatchSource.makeFileSystemObjectSource(
                        fileDescriptor: descriptor,
                        eventMask: [.write, .delete, .rename, .link, .extend, .attrib],
                        queue: .main
                    )
                    source.setEventHandler { [weak self] in self?.scheduleChange() }
                    source.setCancelHandler { close(descriptor) }
                    self.source = source
                    return source
                }
                if let created {
                    created.resume()
                } else {
                    close(descriptor)
                }
            }
        }
    }

    func stop() {
        let (oldPending, oldSource) = lock.withLock { () -> (DispatchWorkItem?, DispatchSourceFileSystemObject?) in
            generation += 1
            let p = pending
            let s = source
            pending = nil
            source = nil
            return (p, s)
        }
        oldPending?.cancel()
        oldSource?.cancel()
    }

    private func scheduleChange() {
        let work = DispatchWorkItem { [weak self] in self?.onChange?() }
        let oldPending = lock.withLock { () -> DispatchWorkItem? in
            let prev = pending
            pending = work
            return prev
        }
        oldPending?.cancel()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    deinit {
        let (oldPending, oldSource) = lock.withLock { () -> (DispatchWorkItem?, DispatchSourceFileSystemObject?) in
            let p = pending
            let s = source
            pending = nil
            source = nil
            return (p, s)
        }
        oldPending?.cancel()
        oldSource?.cancel()
    }
}

/// A thread-safe cancellation flag for background work.
final class CancellationFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false
    private var cancelHandler: (() -> Void)?
    var isCancelled: Bool { lock.withLock { cancelled } }

    func onCancel(_ handler: @escaping () -> Void) {
        let alreadyCancelled = lock.withLock { () -> Bool in
            if cancelled { return true }
            cancelHandler = handler
            return false
        }
        if alreadyCancelled { handler() }
    }

    func clearCancelHandler() {
        lock.withLock { cancelHandler = nil }
    }

    func cancel() {
        let handler = lock.withLock { () -> (() -> Void)? in
            cancelled = true
            let h = cancelHandler
            cancelHandler = nil
            return h
        }
        handler?()
    }
}

/// Parsed Explorer-style search filters: `kind:image`, `ext:pdf`, `tag:Red`, `size:>10MB`, `size:<100KB`, `modified:today|week|month`.
struct ParsedSearchQuery {
    enum KindFilter: String {
        case image, video, audio, pdf, document, archive, folder
    }

    enum ModifiedFilter: String {
        case today, week, month
    }

    let textQuery: String
    let kind: KindFilter?
    let extensions: [String]
    let tags: [String]
    let minSize: Int64?
    let maxSize: Int64?
    let modified: ModifiedFilter?

    var hasFilters: Bool {
        kind != nil || !extensions.isEmpty || !tags.isEmpty || minSize != nil || maxSize != nil || modified != nil
    }

    var isEmpty: Bool {
        textQuery.isEmpty && !hasFilters
    }

    static func parse(_ raw: String) -> ParsedSearchQuery {
        var textParts: [String] = []
        var kind: KindFilter?
        var extensions: [String] = []
        var tags: [String] = []
        var minSize: Int64?
        var maxSize: Int64?
        var modified: ModifiedFilter?

        for token in raw.split(whereSeparator: \.isWhitespace).map(String.init) {
            let lower = token.lowercased()
            if lower.hasPrefix("kind:") {
                let value = String(lower.dropFirst(5))
                if let parsed = parseKind(value) {
                    kind = parsed
                    continue
                }
            } else if lower.hasPrefix("ext:") {
                let value = String(lower.dropFirst(4)).trimmingCharacters(in: CharacterSet(charactersIn: "."))
                if !value.isEmpty {
                    extensions.append(value)
                    continue
                }
            } else if lower.hasPrefix("tag:") {
                let value = String(token.dropFirst(4)).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
                if !value.isEmpty {
                    tags.append(value)
                    continue
                }
            } else if lower.hasPrefix("size:>") || lower.hasPrefix("size:>=") {
                let rawSize = lower.hasPrefix("size:>=") ? String(lower.dropFirst(7)) : String(lower.dropFirst(6))
                if let bytes = parseByteSize(rawSize) {
                    minSize = bytes
                    continue
                }
            } else if lower.hasPrefix("size:<") || lower.hasPrefix("size:<=") {
                let rawSize = lower.hasPrefix("size:<=") ? String(lower.dropFirst(7)) : String(lower.dropFirst(6))
                if let bytes = parseByteSize(rawSize) {
                    maxSize = bytes
                    continue
                }
            } else if lower.hasPrefix("modified:") {
                let value = String(lower.dropFirst(9))
                if let parsed = ModifiedFilter(rawValue: value) {
                    modified = parsed
                    continue
                }
            }
            textParts.append(token)
        }

        return ParsedSearchQuery(
            textQuery: textParts.joined(separator: " "),
            kind: kind,
            extensions: extensions,
            tags: tags,
            minSize: minSize,
            maxSize: maxSize,
            modified: modified
        )
    }

    func matchesFilters(_ item: FileItem, now: Date = Date()) -> Bool {
        if let kind {
            switch kind {
            case .folder:
                guard item.isFolder else { return false }
            case .image:
                guard item.isImageFile else { return false }
            case .video:
                guard item.contentType?.conforms(to: .movie) == true || item.contentType?.conforms(to: .video) == true else { return false }
            case .audio:
                guard item.contentType?.conforms(to: .audio) == true else { return false }
            case .pdf:
                guard item.fileExtension.lowercased() == "pdf" || item.contentType?.conforms(to: .pdf) == true else { return false }
            case .document:
                let docExts: Set<String> = ["doc", "docx", "rtf", "txt", "md", "pages", "odt", "pdf", "xls", "xlsx", "numbers", "ppt", "pptx", "key"]
                let conforms = item.contentType?.conforms(to: .text) == true || item.contentType?.conforms(to: .pdf) == true
                guard conforms || docExts.contains(item.fileExtension.lowercased()) else { return false }
            case .archive:
                guard item.isSupportedArchive else { return false }
            }
        }
        if !extensions.isEmpty {
            guard extensions.contains(item.fileExtension.lowercased()) else { return false }
        }
        if !tags.isEmpty {
            for wanted in tags {
                let w = wanted.lowercased()
                let has = item.tags.contains {
                    $0.name.lowercased() == w || $0.displayName.lowercased() == w || $0.color.canonicalName.lowercased() == w
                }
                guard has else { return false }
            }
        }
        if let minSize {
            guard !item.isFolder, let size = item.size, size >= minSize else { return false }
        }
        if let maxSize {
            guard !item.isFolder, let size = item.size, size <= maxSize else { return false }
        }
        if let modified {
            guard let date = item.modified else { return false }
            let cal = Calendar.current
            let cutoff: Date
            switch modified {
            case .today: cutoff = cal.startOfDay(for: now)
            case .week: cutoff = cal.date(byAdding: .day, value: -7, to: now) ?? now
            case .month: cutoff = cal.date(byAdding: .month, value: -1, to: now) ?? now
            }
            guard date >= cutoff else { return false }
        }
        return true
    }

    private static func parseKind(_ value: String) -> KindFilter? {
        switch value {
        case "image", "images", "photo", "photos", "picture", "pictures": return .image
        case "video", "videos", "movie", "movies": return .video
        case "audio", "music", "sound": return .audio
        case "pdf": return .pdf
        case "doc", "docs", "document", "documents": return .document
        case "zip", "archive", "archives": return .archive
        case "folder", "folders", "dir", "directory": return .folder
        default: return nil
        }
    }

    static func parseByteSize(_ raw: String) -> Int64? {
        let s = raw.trimmingCharacters(in: .whitespaces).uppercased()
        let suffixes: [(String, Double)] = [
            ("GB", 1_000_000_000), ("G", 1_000_000_000),
            ("MB", 1_000_000), ("M", 1_000_000),
            ("KB", 1_000), ("K", 1_000),
            ("B", 1),
        ]
        for (suffix, mult) in suffixes where s.hasSuffix(suffix) {
            let numStr = String(s.dropLast(suffix.count))
            if let num = Double(numStr) { return clampedInt64(num * mult) }
            return nil
        }
        if let num = Double(s) { return clampedInt64(num) }
        return nil
    }

    private static func isRecognizedFilterToken(_ token: String) -> (key: String, raw: String)? {
        let lower = token.lowercased()
        if lower.hasPrefix("kind:"), parseKind(String(lower.dropFirst(5))) != nil {
            return ("kind", token)
        }
        if lower.hasPrefix("ext:"), !String(lower.dropFirst(4)).trimmingCharacters(in: CharacterSet(charactersIn: ".")).isEmpty {
            return ("ext", token)
        }
        if lower.hasPrefix("tag:"), !String(token.dropFirst(4)).trimmingCharacters(in: CharacterSet(charactersIn: "\"'")).isEmpty {
            return ("tag", token)
        }
        if lower.hasPrefix("size:>=") || lower.hasPrefix("size:>"),
           parseByteSize(String(lower.dropFirst(lower.hasPrefix("size:>=") ? 7 : 6))) != nil {
            return ("size", token)
        }
        if lower.hasPrefix("size:<=") || lower.hasPrefix("size:<"),
           parseByteSize(String(lower.dropFirst(lower.hasPrefix("size:<=") ? 7 : 6))) != nil {
            return ("size", token)
        }
        if lower.hasPrefix("modified:"), ModifiedFilter(rawValue: String(lower.dropFirst(9))) != nil {
            return ("modified", token)
        }
        return nil
    }

    /// Replaces or removes a single filter category (`"kind"`, `"modified"`, `"size"`, `"tag"`) while keeping user text.
    static func replacingFilter(in raw: String, category: String, replacementToken: String?) -> String {
        var kept: [String] = []
        for token in raw.split(whereSeparator: \.isWhitespace).map(String.init) {
            if let recognized = isRecognizedFilterToken(token), recognized.key == category {
                continue
            }
            kept.append(token)
        }
        if let replacementToken, !replacementToken.isEmpty {
            kept.append(replacementToken)
        }
        return kept.joined(separator: " ")
    }

    /// Removes all structured filter tokens (`kind:`, `ext:`, `tag:`, `size:`, `modified:`), keeping plain text terms.
    static func clearingAllFilters(in raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .filter { isRecognizedFilterToken($0) == nil }
            .joined(separator: " ")
    }

    private static func clampedInt64(_ value: Double) -> Int64? {
        // Double(Int64.max) rounds up to 2^63, which traps if passed directly to Int64(_:).
        guard value.isFinite, value >= 0, value < 9_223_372_036_854_775_808.0 else { return nil }
        return Int64(value)
    }
}

/// Matches file names the way Explorer's search box does: substring, or wildcards (`*.txt`, `IMG_???.jpg`).
struct NameMatcher {
    let query: String
    let usesWildcards: Bool

    init(_ query: String) {
        self.query = query.trimmingCharacters(in: .whitespaces)
        usesWildcards = query.contains("*") || query.contains("?")
    }

    func matches(_ name: String) -> Bool {
        guard !query.isEmpty else { return false }
        if usesWildcards {
            return fnmatch(query, name, FNM_CASEFOLD) == 0
        }
        return name.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
}

/// What Explorer's Search tab controls.
struct SearchOptions {
    var showHidden: Bool
    var hideProtected: Bool
    var includeSystemDirectories: Bool
    var includeCompressedFiles: Bool
    var searchContents: Bool

    static var current: SearchOptions {
        let prefs = Preferences.shared
        return SearchOptions(
            showHidden: prefs.showHidden,
            hideProtected: prefs[.hideProtectedSystemFiles],
            includeSystemDirectories: prefs[.searchSystemDirectories],
            includeCompressedFiles: prefs[.searchCompressedFiles],
            searchContents: prefs[.searchFileContents]
        )
    }
}

/// Recursive search below a folder, streaming results in batches. Uses Spotlight (`MDQuery`)
/// when the folder is indexed for instant results, and falls back to filesystem enumeration
/// for unindexed locations, hidden items, or ZIP archive contents.
enum SearchService {
    static let maxContentSize = 16 * 1024 * 1024

    /// Builds a Spotlight (`MDQuery`) predicate string for Explorer's search syntax (including filter-only queries).
    static func spotlightPredicate(for parsed: ParsedSearchQuery, searchContents: Bool) -> String? {
        var clauses: [String] = []
        if !parsed.textQuery.isEmpty, let textClause = spotlightQuery(for: parsed.textQuery, searchContents: searchContents) {
            clauses.append(textClause)
        }
        if let kind = parsed.kind {
            switch kind {
            case .folder:
                clauses.append("kMDItemContentType == 'public.folder'")
            case .image:
                clauses.append("kMDItemContentTypeTree == 'public.image'")
            case .video:
                clauses.append("(kMDItemContentTypeTree == 'public.movie' || kMDItemContentTypeTree == 'public.video')")
            case .audio:
                clauses.append("kMDItemContentTypeTree == 'public.audio'")
            case .pdf:
                clauses.append("kMDItemContentTypeTree == 'com.adobe.pdf'")
            case .document:
                clauses.append("(kMDItemContentTypeTree == 'public.content' || kMDItemContentTypeTree == 'public.text' || kMDItemContentTypeTree == 'public.composite-content')")
            case .archive:
                clauses.append("kMDItemContentTypeTree == 'public.archive'")
            }
        }
        if !parsed.extensions.isEmpty {
            let extClauses = parsed.extensions.map { "kMDItemFSName == '*.\(escapeSpotlight($0, keepWildcards: false))'cd" }
            clauses.append("(" + extClauses.joined(separator: " || ") + ")")
        }
        if !parsed.tags.isEmpty {
            for tag in parsed.tags {
                clauses.append("kMDItemUserTags == '\(escapeSpotlight(tag, keepWildcards: false))'cd")
            }
        }
        if let minSize = parsed.minSize {
            clauses.append("kMDItemFSSize >= \(minSize)")
        }
        if let maxSize = parsed.maxSize {
            clauses.append("kMDItemFSSize <= \(maxSize)")
        }
        if let modified = parsed.modified {
            switch modified {
            case .today:
                clauses.append("kMDItemFSContentChangeDate >= $time.today")
            case .week:
                clauses.append("kMDItemFSContentChangeDate >= $time.today(-7)")
            case .month:
                clauses.append("kMDItemFSContentChangeDate >= $time.today(-31)")
            }
        }
        guard !clauses.isEmpty else { return nil }
        return clauses.count == 1 ? clauses[0] : "(" + clauses.joined(separator: " && ") + ")"
    }
    static func spotlightQuery(for rawQuery: String, searchContents: Bool) -> String? {
        let matcher = NameMatcher(rawQuery)
        guard !matcher.query.isEmpty else { return nil }
        let escaped = escapeSpotlight(matcher.query, keepWildcards: matcher.usesWildcards)
        let namePattern = matcher.usesWildcards ? escaped : "*\(escaped)*"
        let nameClause = "kMDItemFSName == '\(namePattern)'cd"
        if searchContents, !matcher.usesWildcards {
            return "(\(nameClause) || kMDItemTextContent == '*\(escaped)*'cd)"
        }
        return nameClause
    }

    private static func escapeSpotlight(_ text: String, keepWildcards: Bool) -> String {
        var out = ""
        for ch in text {
            if ch.isNewline || ch.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
                out.append(" ")
                continue
            }
            switch ch {
            case "\\", "'", "\"":
                out.append("\\")
                out.append(ch)
            case "*", "?":
                if !keepWildcards { out.append("\\") }
                out.append(ch)
            default:
                out.append(ch)
            }
        }
        return out
    }

    /// True when macOS Spotlight has metadata for this folder (excludes temp dirs and unindexed volumes).
    static func isSpotlightIndexed(_ root: URL) -> Bool {
        let path = root.standardizedFileURL.path
        if path.hasPrefix("/tmp/") || path == "/tmp" || path.hasPrefix("/private/tmp/") || path == "/private/tmp"
            || path.hasPrefix("/var/folders/") || path.hasPrefix("/private/var/folders/") {
            return false
        }
        guard let item = MDItemCreateWithURL(kCFAllocatorDefault, root as CFURL) else { return false }
        return MDItemCopyAttribute(item, kMDItemContentType) != nil
    }

    static func skippedSystemDirectories(root: URL, includeSystemDirectories: Bool) -> [String] {
        guard !includeSystemDirectories else { return [] }
        let rootKey = root.pathKey
        let resolvedRootKey = root.resolvingSymlinksInPath().pathKey
        return ProtectedFiles.systemDirectories.filter {
            $0 != rootKey && !rootKey.hasPrefix($0 + "/")
                && $0 != resolvedRootKey && !resolvedRootKey.hasPrefix($0 + "/")
        }
    }

    static func search(root: URL, query: String, options: SearchOptions) -> AsyncStream<[FileItem]> {
        AsyncStream { continuation in
            let flag = CancellationFlag()
            continuation.onTermination = { _ in flag.cancel() }
            DispatchQueue.global(qos: .userInitiated).async {
                let parsed = ParsedSearchQuery.parse(query)
                guard !parsed.isEmpty else {
                    continuation.finish()
                    return
                }
                let matcher = NameMatcher(parsed.textQuery)
                let skipped = skippedSystemDirectories(root: root, includeSystemDirectories: options.includeSystemDirectories)
                var seen = Set<String>()

                // Fast path: Spotlight index (for both text and structured filter queries).
                let indexed = isSpotlightIndexed(root)
                let hasCustomLocalizedTag = !parsed.tags.isEmpty && parsed.tags.contains { tag in
                    !FinderTagColor.palette.contains { $0.canonicalName.caseInsensitiveCompare(tag) == .orderedSame }
                }
                if indexed, !hasCustomLocalizedTag, let predicate = spotlightPredicate(for: parsed, searchContents: options.searchContents) {
                    let ranSpotlight = runSpotlight(
                        root: root,
                        predicate: predicate,
                        parsed: parsed,
                        options: options,
                        skipped: skipped,
                        flag: flag,
                        seen: &seen,
                        yield: { continuation.yield($0) }
                    )
                    // When Spotlight succeeds and covers the whole query (no ZIP internals, no hidden dotfiles), we're done.
                    if ranSpotlight && (!options.includeCompressedFiles || parsed.textQuery.isEmpty) && !options.showHidden {
                        continuation.finish()
                        return
                    }
                }

                if flag.isCancelled {
                    continuation.finish()
                    return
                }

                // Fallback / supplement: direct filesystem walk.
                var enumerationOptions: FileManager.DirectoryEnumerationOptions = [.skipsPackageDescendants]
                if !options.showHidden { enumerationOptions.insert(.skipsHiddenFiles) }
                let keys = FileItem.resourceKeys + [.fileSizeKey]
                guard let enumerator = FileManager().enumerator(
                    at: root,
                    includingPropertiesForKeys: keys,
                    options: enumerationOptions,
                    errorHandler: { _, _ in true }
                ) else {
                    continuation.finish()
                    return
                }
                var batch: [FileItem] = []
                var lastFlush = Date()
                while let url = enumerator.nextObject() as? URL {
                    if flag.isCancelled { break }
                    if !skipped.isEmpty, skipped.contains(url.pathKey) {
                        enumerator.skipDescendants()
                        continue
                    }
                    if options.showHidden, options.hideProtected, ProtectedFiles.isProtected(url) {
                        enumerator.skipDescendants()
                        continue
                    }
                    let key = url.pathKey
                    if seen.contains(key) { continue }
                    let textMatch = parsed.textQuery.isEmpty || matches(url, matcher: matcher, options: options)
                    if textMatch, let item = FileItem(url: url), parsed.matchesFilters(item) {
                        seen.insert(key)
                        batch.append(item)
                    }
                    if !batch.isEmpty, batch.count >= 250 || Date().timeIntervalSince(lastFlush) > 0.3 {
                        continuation.yield(batch)
                        batch = []
                        lastFlush = Date()
                    }
                }
                if !batch.isEmpty { continuation.yield(batch) }
                continuation.finish()
            }
        }
    }

    private static func runSpotlight(
        root: URL,
        predicate: String,
        parsed: ParsedSearchQuery,
        options: SearchOptions,
        skipped: [String],
        flag: CancellationFlag,
        seen: inout Set<String>,
        yield: ([FileItem]) -> Void
    ) -> Bool {
        guard !flag.isCancelled else { return false }
        guard let mdQuery = MDQueryCreate(kCFAllocatorDefault, predicate as CFString, nil, nil) else { return false }
        MDQuerySetSearchScope(mdQuery, [root.path] as CFArray, 0)
        flag.onCancel { MDQueryStop(mdQuery) }
        defer { flag.clearCancelHandler() }
        guard !flag.isCancelled else { return false }
        guard MDQueryExecute(mdQuery, CFOptionFlags(kMDQuerySynchronous.rawValue)) else { return false }
        flag.clearCancelHandler()
        MDQueryDisableUpdates(mdQuery)
        defer { MDQueryEnableUpdates(mdQuery) }
        let count = MDQueryGetResultCount(mdQuery)
        var batch: [FileItem] = []
        var lastFlush = Date()
        for index in 0..<count {
            if flag.isCancelled { break }
            guard let raw = MDQueryGetResultAtIndex(mdQuery, index) else { continue }
            let mdItem = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let path = MDItemCopyAttribute(mdItem, kMDItemPath) as? String else { continue }
            let url = URL(fileURLWithPath: path)
            let key = url.pathKey
            if seen.contains(key) { continue }
            if !skipped.isEmpty, skipped.contains(where: { key == $0 || key.hasPrefix($0 + "/") }) { continue }
            if options.hideProtected, ProtectedFiles.isProtected(url) { continue }
            if !options.showHidden, isPathHidden(url, below: root) { continue }
            if let item = FileItem(url: url), parsed.matchesFilters(item) {
                seen.insert(key)
                batch.append(item)
            }
            if batch.count >= 250 || (!batch.isEmpty && Date().timeIntervalSince(lastFlush) > 0.25) {
                yield(batch)
                batch = []
                lastFlush = Date()
            }
        }
        if !batch.isEmpty { yield(batch) }
        return true
    }

    private static func isPathHidden(_ url: URL, below root: URL) -> Bool {
        let rootKey = root.pathKey
        let resolvedRootKey = root.resolvingSymlinksInPath().pathKey
        var cursor = url
        while cursor.pathKey != rootKey && cursor.pathKey != resolvedRootKey && cursor.pathKey != "/" {
            if cursor.lastPathComponent.hasPrefix(".") { return true }
            if (try? cursor.resourceValues(forKeys: [.isHiddenKey]))?.isHidden == true { return true }
            cursor = cursor.deletingLastPathComponent()
        }
        return false
    }

    private static func matches(_ url: URL, matcher: NameMatcher, options: SearchOptions) -> Bool {
        if matcher.matches(url.lastPathComponent) { return true }
        let ext = url.pathExtension.lowercased()
        if options.includeCompressedFiles, ext == "zip" {
            return zipEntryNames(url).contains { matcher.matches(($0 as NSString).lastPathComponent) }
        }
        if options.searchContents, !matcher.usesWildcards, isSearchableText(url) {
            return fileContains(url, text: matcher.query)
        }
        return false
    }

    static func isSearchableText(_ url: URL) -> Bool {
        guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentTypeKey]),
              values.isRegularFile == true, (values.fileSize ?? 0) <= maxContentSize else { return false }
        guard let type = values.contentType else { return false }
        return type.conforms(to: .text) || type.conforms(to: .sourceCode) || type.conforms(to: .json) || type.conforms(to: .xml)
    }

    static func fileContains(_ url: URL, text: String) -> Bool {
        guard let data = try? Data(contentsOf: url) else { return false }
        let content = String(decoding: data, as: UTF8.self)
        return content.range(of: text, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }

    /// Entry names in a ZIP archive, read with the system's `zipinfo`.
    static func zipEntryNames(_ url: URL) -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/zipinfo")
        process.arguments = ["-1", ArchiveService.escapeZipArchivePath(url.path)]
        let pipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return [] }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { return [] }
        return String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    }
}

struct VolumeInfo: Hashable {
    let url: URL
    let name: String
    let totalCapacity: Int64
    let availableCapacity: Int64
    let isRoot: Bool
    let isEjectable: Bool
    let isNetwork: Bool

    var usedFraction: Double {
        guard totalCapacity > 0 else { return 0 }
        return Double(totalCapacity - availableCapacity) / Double(totalCapacity)
    }
}

/// Mounted drives — the "Devices and drives" section of This Mac.
/// Cached briefly and invalidated whenever volumes mount/unmount so breadcrumb updates never stall the main thread.
enum VolumeService {
    private static let keys: [URLResourceKey] = [
        .volumeLocalizedNameKey, .volumeTotalCapacityKey, .volumeAvailableCapacityKey,
        .volumeAvailableCapacityForImportantUsageKey, .volumeIsBrowsableKey, .volumeIsRootFileSystemKey,
        .volumeIsEjectableKey, .volumeIsRemovableKey, .volumeIsLocalKey,
    ]
    private static let cacheLock = NSLock()
    private static var cached: (volumes: [VolumeInfo], at: Date)?

    static func invalidateCache() { cacheLock.withLock { cached = nil } }

    static func mountedVolumes(forceRefresh: Bool = false) -> [VolumeInfo] {
        if !forceRefresh, let snapshot = cacheLock.withLock({ cached }), Date().timeIntervalSince(snapshot.at) < 10 {
            return snapshot.volumes
        }
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) else { return [] }
        let volumes: [VolumeInfo] = urls.compactMap { url in
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.volumeIsBrowsable ?? true else { return nil }
            let important = values.volumeAvailableCapacityForImportantUsage
            let available = important.map { $0 } ?? Int64(values.volumeAvailableCapacity ?? 0)
            let isRoot = values.volumeIsRootFileSystem ?? (url.pathKey == "/")
            let isNetwork = !(values.volumeIsLocal ?? true)
            var displayName = values.volumeLocalizedName ?? url.lastPathComponent
            #if DEBUG
            if DemoRedactor.enabled, !isRoot, !isNetwork { displayName = String(localized: "External SSD") }
            #endif
            return VolumeInfo(
                url: url.normalizedFolder,
                name: displayName,
                totalCapacity: Int64(values.volumeTotalCapacity ?? 0),
                availableCapacity: available,
                isRoot: isRoot,
                isEjectable: (values.volumeIsEjectable ?? false) || (values.volumeIsRemovable ?? false),
                isNetwork: isNetwork
            )
        }
        let sorted = volumes.sorted { a, b in
            if a.isRoot != b.isRoot { return a.isRoot }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
        cacheLock.withLock { cached = (sorted, Date()) }
        return sorted
    }

    /// Drives shown on This Mac and in the tree. "Hide empty drives" hides removable drives with nothing on them.
    static func visibleVolumes() -> [VolumeInfo] {
        let volumes = mountedVolumes(forceRefresh: true)
        guard Preferences.shared[.hideEmptyDrives] else { return volumes }
        return volumes.filter { volume in
            guard volume.isEjectable else { return true }
            let entries = (try? FileManager.default.contentsOfDirectory(at: volume.url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            return !entries.isEmpty
        }
    }

    static func volume(containing url: URL, in volumes: [VolumeInfo]) -> VolumeInfo? {
        volumes
            .filter { url.isSameItem(as: $0.url) || url.isDescendant(of: $0.url) }
            .max { $0.url.pathKey.count < $1.url.pathKey.count }
    }
}

/// File icons and Quick Look thumbnails, cached.
/// `fastIcon(for:)` returns immediately without disk I/O; `loadIcon(for:completion:)` resolves the exact file icon asynchronously.
enum IconCache {
    private final class BadgeBox {
        let image: NSImage?
        init(_ image: NSImage?) { self.image = image }
    }

    private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 1000
        return cache
    }()
    private static let typeCache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 256
        return cache
    }()
    private static let badgeCache: NSCache<NSString, BadgeBox> = {
        let cache = NSCache<NSString, BadgeBox>()
        cache.countLimit = 256
        return cache
    }()
    private static let queue = DispatchQueue(label: "io.github.iebb.arbor.icons", qos: .userInitiated)

    static func icon(for url: URL) -> NSImage {
        let key = url.pathKey as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image = resolveIcon(for: url)
        cache.setObject(image, forKey: key)
        return image
    }

    static func cachedIcon(for url: URL) -> NSImage? {
        cache.object(forKey: url.pathKey as NSString)
    }

    /// Instant zero-disk-I/O placeholder icon based on the item's UTType (or cached exact icon if ready).
    static func fastIcon(for item: FileItem) -> NSImage {
        if let cached = cachedIcon(for: item.url) { return cached }
        let type: UTType = item.isFolder ? .folder : (item.contentType ?? .data)
        let typeKey = type.identifier as NSString
        if let cached = typeCache.object(forKey: typeKey) { return cached }
        let image = NSWorkspace.shared.icon(for: type)
        typeCache.setObject(image, forKey: typeKey)
        return image
    }

    /// Cached default-application badge icon keyed by UTType / extension.
    static func appBadgeIcon(for item: FileItem) -> NSImage? {
        guard !item.isFolder, !item.isArchiveEntry else { return nil }
        let rawKey = item.contentType?.identifier ?? item.fileExtension.lowercased()
        guard !rawKey.isEmpty else { return nil }
        let key = rawKey as NSString
        if let box = badgeCache.object(forKey: key) { return box.image }
        let appURL = item.contentType.flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
            ?? NSWorkspace.shared.urlForApplication(toOpen: item.url)
        let icon = appURL.map { NSWorkspace.shared.icon(forFile: $0.path) }
        badgeCache.setObject(BadgeBox(icon), forKey: key)
        return icon
    }

    /// Resolves the exact file icon off the main thread and delivers it on the main queue.
    static func loadIcon(for url: URL, completion: @escaping (NSImage) -> Void) {
        guard url.isFileURL else { return }
        let key = url.pathKey as NSString
        if let cached = cache.object(forKey: key) {
            completion(cached)
            return
        }
        queue.async {
            let image = resolveIcon(for: url)
            cache.setObject(image, forKey: key)
            DispatchQueue.main.async { completion(image) }
        }
    }

    private static func resolveIcon(for url: URL) -> NSImage {
        if let docs = FileManager.default.userFolderURL(.documentDirectory),
           url.isSameItem(as: docs),
           let clean = NSImage(contentsOfFile: "/System/Library/CoreServices/CoreTypes.bundle/Contents/Resources/DocumentsFolderIcon.icns") {
            return clean
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    static func invalidate() {
        cache.removeAllObjects()
        typeCache.removeAllObjects()
        badgeCache.removeAllObjects()
    }
}
