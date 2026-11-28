import AppKit
import UniformTypeIdentifiers

/// Supported archive formats for compressing, extracting, and browsing as folders.
enum ArchiveFormat: String, CaseIterable {
    case zip
    case tarGz
    case tarBz2
    case tarXz
    case tar

    var fileExtension: String {
        switch self {
        case .zip: return "zip"
        case .tarGz: return "tar.gz"
        case .tarBz2: return "tar.bz2"
        case .tarXz: return "tar.xz"
        case .tar: return "tar"
        }
    }

    var title: String {
        switch self {
        case .zip: return String(localized: "ZIP Archive (.zip)")
        case .tarGz: return String(localized: "TAR.GZ Archive (.tar.gz)")
        case .tarBz2: return String(localized: "TAR.BZ2 Archive (.tar.bz2)")
        case .tarXz: return String(localized: "TAR.XZ Archive (.tar.xz)")
        case .tar: return String(localized: "TAR Archive (.tar)")
        }
    }

    static func detect(for url: URL) -> ArchiveFormat? {
        let lower = url.lastPathComponent.lowercased()
        if lower.hasSuffix(".tar.gz") || lower.hasSuffix(".tgz") { return .tarGz }
        if lower.hasSuffix(".tar.bz2") || lower.hasSuffix(".tbz2") || lower.hasSuffix(".tbz") { return .tarBz2 }
        if lower.hasSuffix(".tar.xz") || lower.hasSuffix(".txz") { return .tarXz }
        if lower.hasSuffix(".tar") { return .tar }
        if lower.hasSuffix(".zip") { return .zip }
        return nil
    }

    static func strippedBaseName(for url: URL) -> String {
        let name = url.lastPathComponent
        let lower = name.lowercased()
        for suffix in [".tar.gz", ".tar.bz2", ".tar.xz", ".tgz", ".tbz2", ".tbz", ".txz", ".tar", ".zip"] {
            if lower.hasSuffix(suffix) {
                return String(name.dropLast(suffix.count))
            }
        }
        return url.deletingPathExtension().lastPathComponent
    }
}

/// Built-in zipper, unzipper, and virtual folder reader for `.zip` and `.tar*` archives.
enum ArchiveService {
    /// Synthetic URL scheme used to represent entries inside an archive as `FileItem`s.
    static let entryScheme = "arbor-archive"

    static func isSupportedArchive(_ url: URL) -> Bool {
        ArchiveFormat.detect(for: url) != nil
    }

    /// Encodes an archive entry as a synthetic URL so it flows through Details/Icon views cleanly.
    static func entryURL(archive: URL, innerPath: String, isDirectory: Bool) -> URL {
        var comps = URLComponents()
        comps.scheme = entryScheme
        comps.host = "entry"
        comps.queryItems = [
            URLQueryItem(name: "archive", value: archive.pathKey),
            URLQueryItem(name: "path", value: innerPath),
            URLQueryItem(name: "dir", value: isDirectory ? "1" : "0"),
        ]
        return comps.url ?? archive
    }

    static func parseEntryURL(_ url: URL) -> (archive: URL, innerPath: String, isDirectory: Bool)? {
        guard url.scheme == entryScheme,
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let archivePath = comps.queryItems?.first(where: { $0.name == "archive" })?.value,
              let innerPath = comps.queryItems?.first(where: { $0.name == "path" })?.value else { return nil }
        let isDir = comps.queryItems?.first(where: { $0.name == "dir" })?.value == "1"
        return (URL(fileURLWithPath: archivePath), innerPath, isDir)
    }

    // MARK: Compress

    /// Compresses `sources` (which must share a parent folder) into a new archive in `destinationFolder`.
    static func compress(_ sources: [URL], format: ArchiveFormat, into destinationFolder: URL? = nil) throws -> URL {
        guard let first = sources.first else { throw CocoaError(.fileNoSuchFile) }
        let parent = first.parentFolder
        let targetDir = destinationFolder ?? parent
        let fm = FileManager.default
        let baseName = sources.count == 1 ? first.deletingPathExtension().lastPathComponent : parent.lastPathComponent
        let archiveName = NameGenerator.uniqueName(base: baseName.isEmpty ? "Archive" : baseName, ext: format.fileExtension) {
            fm.fileExists(atPath: targetDir.appendingPathComponent($0).path)
        }
        let destination = targetDir.appendingPathComponent(archiveName)
        let names = sources.map(\.lastPathComponent)

        switch format {
        case .zip:
            if sources.count == 1 {
                try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", sources[0].path, destination.path])
            } else {
                try run("/usr/bin/zip", ["-q", "-r", destination.path] + names, cwd: parent)
            }
        case .tar:
            try run("/usr/bin/tar", ["-cf", destination.path] + names, cwd: parent)
        case .tarGz:
            try run("/usr/bin/tar", ["-czf", destination.path] + names, cwd: parent)
        case .tarBz2:
            try run("/usr/bin/tar", ["-cjf", destination.path] + names, cwd: parent)
        case .tarXz:
            try run("/usr/bin/tar", ["-cJf", destination.path] + names, cwd: parent)
        }
        return destination
    }

    // MARK: Extract

    /// Extracts an entire archive into `destinationFolder` (creating a subfolder if `createSubfolder` is true).
    static func extract(_ archive: URL, to destinationFolder: URL? = nil, createSubfolder: Bool = true) throws -> URL {
        guard let format = ArchiveFormat.detect(for: archive) else { throw CocoaError(.fileReadCorruptFile) }
        let fm = FileManager.default
        let baseDir = destinationFolder ?? archive.parentFolder
        let target: URL
        if createSubfolder {
            let base = ArchiveFormat.strippedBaseName(for: archive)
            let folderName = NameGenerator.uniqueName(base: base.isEmpty ? "Archive" : base, ext: nil) {
                fm.fileExists(atPath: baseDir.appendingPathComponent($0).path)
            }
            target = baseDir.appendingPathComponent(folderName, isDirectory: true)
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
        } else {
            target = baseDir
        }

        switch format {
        case .zip:
            try run("/usr/bin/ditto", ["-x", "-k", archive.path, target.path])
        case .tar, .tarGz, .tarBz2, .tarXz:
            try run("/usr/bin/tar", ["-xf", archive.path, "-C", target.path])
        }
        return target
    }

    /// Extracts a single file entry from an archive to a temporary directory (for opening / Quick Look)
    /// or to a user-chosen destination folder.
    static func extractSingleEntry(archive: URL, innerPath: String, to destinationFolder: URL? = nil) throws -> URL {
        guard let format = ArchiveFormat.detect(for: archive) else { throw CocoaError(.fileReadCorruptFile) }
        let fm = FileManager.default
        let workDir = destinationFolder ?? fm.temporaryDirectory.appendingPathComponent("ArborArchivePreview/\(abs(archive.pathKey.hashValue))", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)

        switch format {
        case .zip:
            try run("/usr/bin/unzip", ["-qq", "-o", archive.path, innerPath, "-d", workDir.path])
        case .tar, .tarGz, .tarBz2, .tarXz:
            try run("/usr/bin/tar", ["-xf", archive.path, "-C", workDir.path, innerPath])
        }
        return workDir.appendingPathComponent(innerPath)
    }

    // MARK: Browse as virtual folder

    /// Lists direct children of `innerPath` inside `archive` as `FileItem`s.
    static func listItems(in archive: URL, at innerPath: String) async throws -> [FileItem] {
        guard let format = ArchiveFormat.detect(for: archive) else { return [] }
        return try await Task.detached(priority: .userInitiated) {
            let rawEntries = try rawEntryPathsAndSizes(archive: archive, format: format)
            let prefix = normalizeInnerPath(innerPath)
            let prefixWithSlash = prefix.isEmpty ? "" : prefix + "/"

            var folders = Set<String>()
            var files: [(name: String, fullPath: String, size: Int64)] = []

            for entry in rawEntries {
                var path = entry.path
                while path.hasPrefix("./") { path = String(path.dropFirst(2)) }
                while path.hasPrefix("/") { path = String(path.dropFirst()) }
                let isDirEntry = path.hasSuffix("/")
                if isDirEntry { path = String(path.dropLast()) }
                if path.isEmpty || path.hasPrefix("__MACOSX") || path.contains("/__MACOSX/") { continue }
                let lastComponent = (path as NSString).lastPathComponent
                if lastComponent.hasPrefix("._") { continue }
                if !prefixWithSlash.isEmpty {
                    guard path.hasPrefix(prefixWithSlash) else { continue }
                    path = String(path.dropFirst(prefixWithSlash.count))
                }
                guard !path.isEmpty else { continue }
                if let slash = path.firstIndex(of: "/") {
                    let childFolder = String(path[..<slash])
                    if !childFolder.isEmpty { folders.insert(childFolder) }
                } else if isDirEntry {
                    folders.insert(path)
                } else {
                    let full = prefixWithSlash + path
                    files.append((name: path, fullPath: full, size: entry.size))
                }
            }

            var items: [FileItem] = []
            for name in folders.sorted(by: { $0.localizedStandardCompare($1) == .orderedAscending }) {
                let full = prefixWithSlash + name
                let url = entryURL(archive: archive, innerPath: full, isDirectory: true)
                items.append(FileItem(
                    url: url,
                    name: name,
                    isDirectory: true,
                    isPackage: false,
                    isSymbolicLink: false,
                    isAlias: false,
                    isHidden: name.hasPrefix("."),
                    size: nil,
                    modified: nil,
                    created: nil,
                    kind: String(localized: "File folder"),
                    contentType: .folder,
                    linkedFolderURL: nil
                ))
            }
            for file in files {
                let ext = (file.name as NSString).pathExtension
                let type = ext.isEmpty ? nil : UTType(filenameExtension: ext)
                let kind = type?.localizedDescription ?? String(localized: "File")
                let url = entryURL(archive: archive, innerPath: file.fullPath, isDirectory: false)
                items.append(FileItem(
                    url: url,
                    name: file.name,
                    isDirectory: false,
                    isPackage: false,
                    isSymbolicLink: false,
                    isAlias: false,
                    isHidden: file.name.hasPrefix("."),
                    size: file.size,
                    modified: nil,
                    created: nil,
                    kind: kind,
                    contentType: type,
                    linkedFolderURL: nil
                ))
            }
            return items
        }.value
    }

    static func normalizeInnerPath(_ path: String) -> String {
        path.split(separator: "/").filter { !$0.isEmpty }.joined(separator: "/")
    }

    private static func rawEntryPathsAndSizes(archive: URL, format: ArchiveFormat) throws -> [(path: String, size: Int64)] {
        switch format {
        case .zip:
            // `zipinfo -l` lines look like: "-rw-r--r--  2.1 unx     1234 bx      567 defN 26-Nov-28 01:20 path/to/file.txt"
            let out = try runOutput("/usr/bin/zipinfo", ["-l", archive.path])
            var entries: [(String, Int64)] = []
            for line in out.split(separator: "\n") {
                let s = String(line)
                guard s.hasPrefix("-") || s.hasPrefix("d") || s.hasPrefix("l") else { continue }
                let parts = s.split(separator: " ", maxSplits: 9, omittingEmptySubsequences: true)
                guard parts.count >= 10 else { continue }
                let size = Int64(parts[3]) ?? 0
                let name = String(parts[9])
                entries.append((name, size))
            }
            return entries
        case .tar, .tarGz, .tarBz2, .tarXz:
            let out = try runOutput("/usr/bin/tar", ["-tvf", archive.path])
            var entries: [(String, Int64)] = []
            for line in out.split(separator: "\n") {
                let parts = line.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: true)
                guard parts.count >= 9 else { continue }
                let size = Int64(parts[4]) ?? 0
                let name = String(parts[8])
                entries.append((name, size))
            }
            return entries
        }
    }

    private static func run(_ executable: String, _ arguments: [String], cwd: URL? = nil) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = cwd
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static func runOutput(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
        return String(decoding: data, as: UTF8.self)
    }
}
