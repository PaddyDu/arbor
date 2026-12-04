import Foundation

/// Where a browser tab is pointed: a folder, the "This Mac" overview, an archive, or a search.
enum Location: Hashable {
    case thisMac
    case folder(URL)
    case archive(url: URL, innerPath: String)
    case search(root: URL, query: String)

    var folderURL: URL? {
        if case .folder(let url) = self { return url }
        return nil
    }

    /// The folder that scopes this location (the folder itself, the archive's parent, or the search root).
    var scopeURL: URL? {
        switch self {
        case .thisMac: return nil
        case .folder(let url): return url
        case .archive(let url, _): return url.parentFolder
        case .search(let root, _): return root
        }
    }

    var isSearch: Bool {
        if case .search = self { return true }
        return false
    }

    var isArchive: Bool {
        if case .archive = self { return true }
        return false
    }

    var isThisMac: Bool { self == .thisMac }
    var isTrash: Bool { folderURL?.isTrashFolder ?? false }

    /// Folder URLs in one canonical form, so `==` and history work reliably.
    var normalized: Location {
        switch self {
        case .thisMac: return .thisMac
        case .folder(let url): return .folder(url.normalizedFolder)
        case .archive(let url, let inner): return .archive(url: url.standardizedFileURL, innerPath: ArchiveService.normalizeInnerPath(inner))
        case .search(let root, let query): return .search(root: root.normalizedFolder, query: query)
        }
    }

    var title: String {
        switch self {
        case .thisMac: return String(localized: "This Mac")
        case .folder(let url): return Location.displayName(of: url)
        case .archive(let url, let inner):
            if inner.isEmpty { return url.lastPathComponent }
            return (inner as NSString).lastPathComponent
        case .search(let root, let query): return String(localized: "\(query) - Search Results in \(Location.displayName(of: root))")
        }
    }

    /// The text shown when the address bar switches to edit mode.
    var editablePath: String {
        switch self {
        case .thisMac: return String(localized: "This Mac")
        case .folder(let url): return url.pathKey
        case .archive(let url, let inner): return inner.isEmpty ? url.pathKey : "\(url.pathKey)/\(inner)"
        case .search(let root, _): return root.pathKey
        }
    }

    static func displayName(of url: URL) -> String {
        if url.isTrashFolder { return String(localized: "Trash") }
        #if DEBUG
        if let redacted = DemoRedactor.displayName(of: url) { return redacted }
        #endif
        return FileManager.default.displayName(atPath: url.path)
    }

    static var home: Location { .folder(FileManager.default.realHomeDirectory.normalizedFolder) }
    static var trash: Location { .folder(FileManager.default.userTrashURL) }
}

#if DEBUG
/// Redacts personal usernames, external drive names, and demo paths during automated screenshot capture.
enum DemoRedactor {
    static var enabled = false
    static var demoRoot: URL?

    static func displayName(of url: URL) -> String? {
        guard enabled else { return nil }
        if url.isSameItem(as: FileManager.default.realHomeDirectory) { return "Alex" }
        if url.pathKey.hasPrefix("/Volumes/"), url.isVolumeRoot { return String(localized: "External SSD") }
        return nil
    }

    static func redactPath(_ path: String) -> String {
        guard enabled else { return path }
        var result = path
        if let demoRoot {
            let rootKey = demoRoot.pathKey
            if result == rootKey || result.hasPrefix(rootKey + "/") {
                result = "/Users/alex/Workspace" + result.dropFirst(rootKey.count)
            }
            let privateKey = "/private" + rootKey
            if result == privateKey || result.hasPrefix(privateKey + "/") {
                result = "/Users/alex/Workspace" + result.dropFirst(privateKey.count)
            }
        }
        let user = NSUserName()
        if !user.isEmpty {
            result = result.replacingOccurrences(of: "/Users/\(user)", with: "/Users/alex")
        }
        return result
    }
}
#endif

extension URL {
    /// A canonical path string for comparing file URLs (no trailing slash, `.`/`..` resolved).
    /// Non-file URLs (`arbor-archive://`, `smb://`, …) retain their full URL string so distinct items never collide.
    var pathKey: String { isFileURL ? standardizedFileURL.path : absoluteString }

    /// A canonical directory URL (always has the trailing slash).
    var normalizedFolder: URL { URL(fileURLWithPath: standardizedFileURL.path, isDirectory: true) }

    var parentFolder: URL { standardizedFileURL.deletingLastPathComponent().normalizedFolder }

    /// True when `self` is strictly inside `ancestor`.
    func isDescendant(of ancestor: URL) -> Bool {
        guard isFileURL, ancestor.isFileURL else { return false }
        let base = ancestor.pathKey
        let path = pathKey
        if base == "/" { return path != "/" }
        return path.hasPrefix(base + "/")
    }

    func isSameItem(as other: URL) -> Bool { pathKey == other.pathKey }

    private func canonicalFileSystemPath() -> String {
        var cursor = standardizedFileURL
        var trailing: [String] = []
        while cursor.path != "/" {
            if let cPath = realpath(cursor.path, nil) {
                defer { free(cPath) }
                let base = String(cString: cPath)
                if trailing.isEmpty { return base }
                return (base == "/" ? "" : base) + "/" + trailing.joined(separator: "/")
            }
            trailing.insert(cursor.lastPathComponent, at: 0)
            cursor = cursor.deletingLastPathComponent()
        }
        if let cRoot = realpath("/", nil) {
            defer { free(cRoot) }
            let base = String(cString: cRoot)
            if trailing.isEmpty { return base }
            return (base == "/" ? "" : base) + "/" + trailing.joined(separator: "/")
        }
        return standardizedFileURL.path
    }

    /// Case-insensitive-volume and symlink aware equality check for file URLs.
    func isSameFileSystemItem(as other: URL) -> Bool {
        guard isFileURL, other.isFileURL else { return isSameItem(as: other) }
        let a = canonicalFileSystemPath()
        let b = other.canonicalFileSystemPath()
        let resolvedSelf = URL(fileURLWithPath: a)
        let resolvedOther = URL(fileURLWithPath: b)
        if let idA = (try? resolvedSelf.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject,
           let idB = (try? resolvedOther.resourceValues(forKeys: [.fileResourceIdentifierKey]))?.fileResourceIdentifier as? NSObject {
            return idA.isEqual(idB)
        }
        let caseSensitive = (try? resolvedSelf.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames
            ?? (try? resolvedOther.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames
            ?? false
        return caseSensitive ? (a == b) : (a.lowercased() == b.lowercased())
    }

    /// Case-insensitive-volume and symlink aware descendant check for file URLs.
    func isFileSystemDescendant(of ancestor: URL) -> Bool {
        guard isFileURL, ancestor.isFileURL else { return false }
        let child = canonicalFileSystemPath()
        let base = ancestor.canonicalFileSystemPath()
        let caseSensitive = (try? ancestor.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames
            ?? (try? resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames
            ?? false
        let c = caseSensitive ? child : child.lowercased()
        let a = caseSensitive ? base : base.lowercased()
        if a == "/" { return c != "/" }
        return c.hasPrefix(a.hasSuffix("/") ? a : a + "/")
    }

    var isTrashFolder: Bool { pathKey == FileManager.default.userTrashURL.pathKey }

    /// True for the user's home `~/.Trash` or per-volume `/.Trashes/<uid>` directories.
    var isAnyTrashFolder: Bool {
        if isTrashFolder { return true }
        let uidSuffix = "/.Trashes/\(getuid())"
        if pathKey == uidSuffix { return true }
        return pathKey.hasPrefix("/Volumes/") && pathKey.hasSuffix(uidSuffix)
    }

    var isVolumeRoot: Bool {
        if pathKey == "/" { return true }
        return (try? resourceValues(forKeys: [.isVolumeKey]))?.isVolume ?? false
    }

    /// Every folder between `ancestor` (exclusive) and `self` (inclusive), outermost first.
    func folderChain(below ancestor: URL) -> [URL] {
        guard isDescendant(of: ancestor) else { return [] }
        let baseCount = ancestor.pathKey == "/" ? 1 : ancestor.standardizedFileURL.pathComponents.count
        let components = standardizedFileURL.pathComponents
        var chain: [URL] = []
        var current = ancestor.normalizedFolder
        for component in components.dropFirst(baseCount) {
            current = current.appendingPathComponent(component, isDirectory: true)
            chain.append(current)
        }
        return chain
    }
}

extension FileManager {
    private static let cachedRealHomeDirectory: URL = {
        var pwd = passwd()
        var result: UnsafeMutablePointer<passwd>?
        var buffer = [CChar](repeating: 0, count: 4096)
        let status = getpwuid_r(getuid(), &pwd, &buffer, buffer.count, &result)
        if status == 0, let entry = result, let dir = entry.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }()

    /// The user's real home folder. In the sandboxed App Store build, `homeDirectoryForCurrentUser`
    /// points into the app's container instead, which isn't what a file manager should show.
    var realHomeDirectory: URL { Self.cachedRealHomeDirectory }

    /// The user's real Trash folder (`~/.Trash`), avoiding the App Sandbox container.
    var userTrashURL: URL {
        realHomeDirectory.appendingPathComponent(".Trash", isDirectory: true).normalizedFolder
    }

    /// ~/Desktop, ~/Documents… in the real home folder (not the sandbox container).
    func userFolderURL(_ directory: SearchPathDirectory) -> URL? {
        guard let containerURL = urls(for: directory, in: .userDomainMask).first else { return nil }
        return realHomeDirectory.appendingPathComponent(containerURL.lastPathComponent, isDirectory: true)
    }

    /// Writable Application Support directory (sandbox container on App Store, ~/Library/Application Support otherwise).
    var appSupportDirectory: URL {
        #if APPSTORE
        if let container = urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            return container
        }
        #endif
        return realHomeDirectory.appendingPathComponent("Library/Application Support", isDirectory: true)
    }
}
