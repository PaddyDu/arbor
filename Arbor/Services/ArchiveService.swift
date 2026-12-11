import AppKit
import CryptoKit
import UniformTypeIdentifiers

/// Supported archive formats for compressing, extracting, and browsing as folders.
enum ArchiveFormat: String, CaseIterable {
    case zip
    case sevenZip
    case tarGz
    case tarBz2
    case tarXz
    case tar

    var fileExtension: String {
        switch self {
        case .zip: return "zip"
        case .sevenZip: return "7z"
        case .tarGz: return "tar.gz"
        case .tarBz2: return "tar.bz2"
        case .tarXz: return "tar.xz"
        case .tar: return "tar"
        }
    }

    var shortName: String {
        switch self {
        case .zip: return "zip"
        case .sevenZip: return "7z"
        case .tarGz: return "tar.gz"
        case .tarBz2: return "tar.bz2"
        case .tarXz: return "tar.xz"
        case .tar: return "tar"
        }
    }

    var title: String {
        switch self {
        case .zip: return String(localized: "ZIP Archive (.zip)")
        case .sevenZip: return String(localized: "7z Archive (.7z)")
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
        if lower.hasSuffix(".7z") { return .sevenZip }
        if lower.hasSuffix(".zip") { return .zip }
        return nil
    }

    static func strippedBaseName(for url: URL) -> String {
        let name = url.lastPathComponent
        let lower = name.lowercased()
        for suffix in [".tar.gz", ".tar.bz2", ".tar.xz", ".tgz", ".tbz2", ".tbz", ".txz", ".tar", ".7z", ".zip"] {
            if lower.hasSuffix(suffix) {
                return String(name.dropLast(suffix.count))
            }
        }
        return url.deletingPathExtension().lastPathComponent
    }
}

enum CompressionLevel: Int, CaseIterable {
    case store = 0
    case fastest = 1
    case fast = 3
    case normal = 5
    case maximum = 7
    case ultra = 9

    var title: String {
        switch self {
        case .store: return String(localized: "0 - Store")
        case .fastest: return String(localized: "1 - Fastest")
        case .fast: return String(localized: "3 - Fast")
        case .normal: return String(localized: "5 - Normal")
        case .maximum: return String(localized: "7 - Maximum")
        case .ultra: return String(localized: "9 - Ultra")
        }
    }
}

enum CompressionMethod: String, CaseIterable {
    case lzma2 = "LZMA2"
    case lzma = "LZMA"
    case bzip2 = "BZip2"
    case deflate = "Deflate"
    case ppmd = "PPMd"
    case copy = "Copy"

    var bsdtar7zName: String {
        switch self {
        case .lzma2: return "lzma2"
        case .lzma: return "lzma1"
        case .bzip2: return "bzip2"
        case .deflate: return "deflate"
        case .ppmd: return "ppmd"
        case .copy: return "store"
        }
    }

    static func supported(for format: ArchiveFormat, has7zCLI: Bool) -> [CompressionMethod] {
        switch format {
        case .sevenZip:
            return has7zCLI ? [.lzma2, .lzma, .ppmd, .bzip2, .deflate, .copy] : [.lzma2, .lzma, .bzip2, .deflate, .copy]
        case .zip:
            return [.deflate, .copy]
        case .tarGz:
            return [.deflate]
        case .tarBz2:
            return [.bzip2]
        case .tarXz:
            return [.lzma2]
        case .tar:
            return [.copy]
        }
    }
}

/// Full 7-Zip–style advanced archive configuration.
struct ArchiveCompressionOptions {
    var archiveName: String
    var destinationFolder: URL
    var format: ArchiveFormat = .sevenZip
    var level: CompressionLevel = .normal
    var method: CompressionMethod = .lzma2
    var dictionarySize: String = ""
    var solidArchive: Bool = true
    var splitVolumeSize: String = ""
    var password: String = ""
    var encryptFileNames: Bool = false
    var deleteAfterCompression: Bool = false
    var excludeMacMetadata: Bool = true

    var destinationURL: URL {
        destinationFolder.appendingPathComponent(archiveName)
    }
}

/// Built-in zipper, unzipper, and virtual folder reader for `.zip`, `.7z`, and `.tar*` archives.
/// Uses native macOS `/usr/bin/tar` (libarchive 7zip + tar), `/usr/bin/ditto`, `/usr/bin/zip`, and
/// automatically upgrades to installed `7zz`/`7z` when available for AES-256 encryption, split volumes, and tuning.
enum ArchiveService {
    /// Synthetic URL scheme used to represent entries inside an archive as `FileItem`s.
    static let entryScheme = "arbor-archive"

    private static let passwordLock = NSLock()
    private static var sessionPasswords: [String: String] = [:]

    static func cachedPassword(for archive: URL) -> String? {
        passwordLock.withLock { sessionPasswords[archive.pathKey] }
    }

    static func setCachedPassword(_ password: String?, for archive: URL) {
        passwordLock.withLock {
            if let password, !password.isEmpty {
                sessionPasswords[archive.pathKey] = password
            } else {
                sessionPasswords.removeValue(forKey: archive.pathKey)
            }
        }
    }

    static func isSupportedArchive(_ url: URL) -> Bool {
        ArchiveFormat.detect(for: url) != nil
    }

    static func isValidVolumeSize(_ value: String) -> Bool {
        value.range(of: #"^\d+[bkmgt]$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// Rejects empty, NUL-containing, absolute, leading-dash, or parent-traversal archive entry paths.
    static func isSafeArchiveEntryPath(_ rawPath: String) -> Bool {
        guard !rawPath.isEmpty,
              !rawPath.contains("\0"),
              !rawPath.hasPrefix("/"),
              !rawPath.hasPrefix("\\"),
              !rawPath.hasPrefix("-") else { return false }
        let normalized = rawPath.replacingOccurrences(of: "\\", with: "/")
        let components = normalized.split(separator: "/", omittingEmptySubsequences: false)
        return !components.contains("..")
    }

    private static func escapeGlobPattern(_ path: String) -> String {
        var escaped = ""
        escaped.reserveCapacity(path.count)
        for ch in path {
            if ch == "\\" || ch == "[" || ch == "]" || ch == "*" || ch == "?" {
                escaped.append("\\")
            }
            escaped.append(ch)
        }
        return escaped
    }

    /// Escapes glob metacharacters and a leading `-` so Info-ZIP `/usr/bin/unzip` never treats an entry name as an option flag.
    private static func escapeUnzipEntrySpec(_ path: String) -> String {
        let escaped = escapeGlobPattern(path)
        return escaped.hasPrefix("-") ? "[-]" + escaped.dropFirst() : escaped
    }

    /// Escapes Info-ZIP archive-filename wildcard metacharacters (`[`, `*`, `?`, and `\` when
    /// wildcard matching is triggered) while leaving parent directories verbatim for `opendir()`.
    static func escapeZipArchivePath(_ path: String) -> String {
        let dirPrefix: Substring
        let fileName: Substring
        if let slash = path.lastIndex(of: "/") {
            dirPrefix = path[...slash]
            fileName = path[path.index(after: slash)...]
        } else {
            dirPrefix = ""
            fileName = path[...]
        }
        let hasWildcard = path.contains { $0 == "[" || $0 == "*" || $0 == "?" }
        var escaped = String(dirPrefix)
        escaped.reserveCapacity(path.count)
        for ch in fileName {
            switch ch {
            case "[": escaped += "[[]"
            case "*": escaped += "[*]"
            case "?": escaped += "[?]"
            case "\\" where hasWildcard: escaped += "\\\\"
            default: escaped.append(ch)
            }
        }
        return escaped
    }

    private static func pathExists(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0
    }

    /// Detects an installed 7-Zip binary (`7zz`, `7z`, or `7za`) outside the App Sandbox.
    static func sevenZipExecutablePath() -> String? {
        #if APPSTORE
        return nil
        #else
        let candidates = [
            "/opt/homebrew/bin/7zz",
            "/opt/homebrew/bin/7z",
            "/usr/local/bin/7zz",
            "/usr/local/bin/7z",
            "/opt/homebrew/bin/7za",
            "/usr/local/bin/7za",
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
        #endif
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

    // MARK: Compress (Quick & Advanced)

    /// Quick one-click compression into `format` using sensible defaults.
    static func compress(_ sources: [URL], format: ArchiveFormat, into destinationFolder: URL? = nil, cancelFlag: CancellationFlag? = nil) throws -> URL {
        guard let first = sources.first else { throw CocoaError(.fileNoSuchFile) }
        let parent = first.parentFolder
        let targetDir = destinationFolder ?? parent
        let isFolder = (try? first.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
        let baseName = sources.count == 1
            ? NameGenerator.split(first.lastPathComponent, isFolder: isFolder).base
            : parent.lastPathComponent
        let archiveName = NameGenerator.uniqueName(base: baseName.isEmpty ? "Archive" : baseName, ext: format.fileExtension) {
            pathExists(targetDir.appendingPathComponent($0))
        }
        let defaultMethod = CompressionMethod.supported(for: format, has7zCLI: sevenZipExecutablePath() != nil).first ?? .deflate
        let options = ArchiveCompressionOptions(
            archiveName: archiveName,
            destinationFolder: targetDir,
            format: format,
            level: .normal,
            method: defaultMethod
        )
        return try compress(sources, options: options, cancelFlag: cancelFlag)
    }

    /// Advanced 7-Zip–style compression supporting format, level, method, dictionary, solid mode,
    /// split volumes, password encryption, and macOS metadata exclusion.
    static func compress(_ sources: [URL], options: ArchiveCompressionOptions, cancelFlag: CancellationFlag? = nil) throws -> URL {
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }
        guard let first = sources.first else { throw CocoaError(.fileNoSuchFile) }
        if NameGenerator.validate(options.archiveName) != nil
            || options.archiveName == "."
            || options.archiveName == ".." {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        if !options.dictionarySize.isEmpty && !isValidVolumeSize(options.dictionarySize) {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        if !options.splitVolumeSize.isEmpty && !isValidVolumeSize(options.splitVolumeSize) {
            throw CocoaError(.fileWriteInvalidFileName)
        }

        let fm = FileManager.default
        try fm.createDirectory(at: options.destinationFolder, withIntermediateDirectories: true)

        // Stage inputs when sources come from multiple folders (e.g. search results) so basenames never pull wrong files.
        let sharedParent = first.parentFolder
        let allSameParent = sources.allSatisfy { $0.parentFolder.isSameItem(as: sharedParent) }
        let workCwd: URL
        let inputNames: [String]
        var inputStagingDir: URL?
        if allSameParent {
            workCwd = sharedParent
            inputNames = sources.map(\.lastPathComponent)
        } else {
            let stage = fm.temporaryDirectory.appendingPathComponent("arbor-inputs-\(UUID().uuidString)", isDirectory: true)
            try fm.createDirectory(at: stage, withIntermediateDirectories: true)
            inputStagingDir = stage
            workCwd = stage
            var usedNames = Set<String>()
            var names: [String] = []
            for source in sources {
                let isDir = (try? source.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false
                let unique = NameGenerator.uniqueName(base: NameGenerator.split(source.lastPathComponent, isFolder: isDir).base,
                                                      ext: isDir ? nil : (source.pathExtension.isEmpty ? nil : source.pathExtension)) {
                    usedNames.contains($0.lowercased())
                }
                usedNames.insert(unique.lowercased())
                let linkURL = stage.appendingPathComponent(unique)
                if (try? fm.linkItem(at: source, to: linkURL)) == nil {
                    try fm.copyItem(at: source, to: linkURL)
                }
                names.append(unique)
            }
            inputNames = names
        }
        defer {
            if let inputStagingDir { try? fm.removeItem(at: inputStagingDir) }
        }

        // Write archive to a temporary staging directory first so existing destination files aren't lost if compression fails.
        // When compressing into a source folder or descendant, stage in system temp to avoid self-archiving recursion.
        let stagesInsideSource = sources.contains {
            options.destinationFolder.isSameFileSystemItem(as: $0) || options.destinationFolder.isFileSystemDescendant(of: $0)
        }
        let outStagingDir = (stagesInsideSource ? fm.temporaryDirectory : options.destinationFolder)
            .appendingPathComponent(".arbor-tmp-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: outStagingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outStagingDir) }

        let tempDestination = outStagingDir.appendingPathComponent(options.archiveName)
        let sevenZip = sevenZipExecutablePath()
        // Both 7zz, zip, and bsdtar interpret leading `-` as flags or `@` as response/archive files even after `--`.
        let safeInputNames = inputNames.map { ($0.hasPrefix("-") || $0.hasPrefix("@")) ? "./\($0)" : $0 }

        switch options.format {
        case .sevenZip:
            if let bin = sevenZip {
                var args = ["a", "-t7z", "-y", "-mx=\(options.level.rawValue)"]
                if options.level != .store && options.method != .copy {
                    args.append("-m0=\(options.method.rawValue)")
                    if !options.dictionarySize.isEmpty, [.lzma2, .lzma, .ppmd].contains(options.method) {
                        args.append(options.method == .ppmd ? "-mmem=\(options.dictionarySize)" : "-md=\(options.dictionarySize)")
                    }
                    args.append(options.solidArchive ? "-ms=on" : "-ms=off")
                } else if options.method == .copy {
                    args.append("-m0=Copy")
                }
                if !options.splitVolumeSize.isEmpty {
                    args.append("-v\(options.splitVolumeSize)")
                }
                if !options.password.isEmpty {
                    args.append("-p\(options.password)")
                    if options.encryptFileNames { args.append("-mhe=on") }
                }
                if options.excludeMacMetadata {
                    args += ["-xr!.DS_Store", "-xr!._*"]
                }
                args.append("--")
                args.append(tempDestination.path)
                args += safeInputNames
                try run(bin, args, cwd: workCwd, cancelFlag: cancelFlag)
            } else {
                // Built-in macOS libarchive (bsdtar) 7zip creation — works everywhere including App Sandbox.
                var optParts: [String] = []
                if options.level == .store || options.method == .copy {
                    optParts.append("7zip:compression=store")
                } else {
                    optParts.append("7zip:compression=\(options.method.bsdtar7zName)")
                    optParts.append("7zip:compression-level=\(options.level.rawValue)")
                }
                var args = ["--format", "7zip", "--options", optParts.joined(separator: ",")]
                if options.excludeMacMetadata {
                    args += ["--exclude", ".DS_Store", "--exclude", "._*"]
                }
                args += ["-cf", tempDestination.path, "--"] + safeInputNames
                var env = ProcessInfo.processInfo.environment
                if options.excludeMacMetadata { env["COPYFILE_DISABLE"] = "1" }
                try run("/usr/bin/tar", args, cwd: workCwd, env: env, cancelFlag: cancelFlag)
            }

        case .zip:
            let needsAdvanced = options.level != .normal
                || !options.password.isEmpty
                || !options.splitVolumeSize.isEmpty
                || options.method == .copy
            if !needsAdvanced, allSameParent, sources.count == 1, !options.excludeMacMetadata {
                try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", sources[0].path, tempDestination.path], cancelFlag: cancelFlag)
            } else if let bin = sevenZip, !options.password.isEmpty, options.encryptFileNames {
                var args = ["a", "-tzip", "-y", "-mx=\(options.level.rawValue)", "-mem=AES256", "-p\(options.password)"]
                if !options.splitVolumeSize.isEmpty { args.append("-v\(options.splitVolumeSize)") }
                if options.excludeMacMetadata { args += ["-xr!.DS_Store", "-xr!._*"] }
                args.append("--")
                args.append(tempDestination.path)
                args += safeInputNames
                try run(bin, args, cwd: workCwd, cancelFlag: cancelFlag)
            } else {
                let zipLevel = options.method == .copy ? 0 : options.level.rawValue
                var args = ["-q", "-r", "-y", "-\(zipLevel)"]
                if !options.password.isEmpty { args += ["-P", options.password] }
                if !options.splitVolumeSize.isEmpty { args += ["-s", options.splitVolumeSize] }
                args.append(tempDestination.path)
                args += safeInputNames
                if options.excludeMacMetadata { args += ["-x", "*.DS_Store", "*/._*", "._*"] }
                try run("/usr/bin/zip", args, cwd: workCwd, cancelFlag: cancelFlag)
            }

        case .tar, .tarGz, .tarBz2, .tarXz:
            var args: [String] = []
            let lvl = max(1, min(9, options.level.rawValue))
            switch options.format {
            case .tar:
                break
            case .tarGz:
                args += ["--options", "gzip:compression-level=\(lvl)"]
            case .tarBz2:
                args += ["--options", "bzip2:compression-level=\(lvl)"]
            case .tarXz:
                args += ["--options", "xz:compression-level=\(lvl)"]
            default:
                break
            }
            if options.excludeMacMetadata {
                args += ["--exclude", ".DS_Store", "--exclude", "._*"]
            }
            var env = ProcessInfo.processInfo.environment
            if options.excludeMacMetadata { env["COPYFILE_DISABLE"] = "1" }
            switch options.format {
            case .tar:
                args += ["-cf", tempDestination.path, "--"] + safeInputNames
            case .tarGz:
                args += ["-czf", tempDestination.path, "--"] + safeInputNames
            case .tarBz2:
                args += ["-cjf", tempDestination.path, "--"] + safeInputNames
            case .tarXz:
                args += ["-cJf", tempDestination.path, "--"] + safeInputNames
            default:
                break
            }
            try run("/usr/bin/tar", args, cwd: workCwd, env: env, cancelFlag: cancelFlag)
        }
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }

        let produced = try fm.contentsOfDirectory(at: outStagingDir, includingPropertiesForKeys: nil, options: [])
        guard !produced.isEmpty else { throw CocoaError(.fileWriteUnknown) }
        if options.splitVolumeSize.isEmpty, produced.count == 1 {
            let destination = options.destinationURL
            var st = stat()
            if lstat(destination.path, &st) == 0 {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: produced[0], to: destination)
            return destination
        }
        for item in produced {
            let finalURL = options.destinationFolder.appendingPathComponent(item.lastPathComponent)
            var st = stat()
            if lstat(finalURL.path, &st) == 0 {
                try fm.removeItem(at: finalURL)
            }
            try fm.moveItem(at: item, to: finalURL)
        }

        let destination = options.destinationURL
        if !fm.fileExists(atPath: destination.path) {
            let firstPart = URL(fileURLWithPath: destination.path + ".001")
            if fm.fileExists(atPath: firstPart.path) { return firstPart }
        }
        return destination
    }

    // MARK: Extract

    typealias ArchiveEntryMeta = (path: String, size: Int64, linkTarget: String?, isHardLink: Bool)

    private static func cleanRelativeComponents(_ rawPath: String) -> [String]? {
        var stripped = rawPath
        while stripped.hasPrefix("./") { stripped = String(stripped.dropFirst(2)) }
        let normalized = stripped.replacingOccurrences(of: "\\", with: "/")
        let components = normalized.split(separator: "/", omittingEmptySubsequences: false)
        if normalized.hasPrefix("/") || normalized.contains("\0") || components.contains("..") {
            return nil
        }
        return components.filter { !$0.isEmpty && $0 != "." }.map(String.init)
    }

    static func validateArchiveEntries(_ entries: [ArchiveEntryMeta]) throws {
        var symlinks: [String: String] = [:]
        var parsedEntries: [(components: [String], linkTarget: String?, isHardLink: Bool)] = []
        parsedEntries.reserveCapacity(entries.count)

        for entry in entries {
            guard let components = cleanRelativeComponents(entry.path) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            if let linkTarget = entry.linkTarget, !linkTarget.isEmpty, !entry.isHardLink {
                let key = components.joined(separator: "/").lowercased()
                if let existing = symlinks[key], existing != linkTarget {
                    throw CocoaError(.fileReadCorruptFile)
                }
                symlinks[key] = linkTarget
            }
            parsedEntries.append((components, entry.linkTarget, entry.isHardLink))
        }

        func resolveTarget(startDir: [String], target: String, hopsLeft: inout Int) -> [String]? {
            let linkNorm = target.replacingOccurrences(of: "\\", with: "/")
            if linkNorm.hasPrefix("/") || linkNorm.contains("\0") { return nil }
            var current = startDir
            for part in linkNorm.split(separator: "/", omittingEmptySubsequences: false) {
                if part.isEmpty || part == "." { continue }
                if part == ".." {
                    if current.isEmpty { return nil }
                    current.removeLast()
                } else {
                    current.append(String(part))
                    if let nestedTarget = symlinks[current.joined(separator: "/").lowercased()] {
                        if hopsLeft <= 0 { return nil }
                        hopsLeft -= 1
                        guard let resolved = resolveTarget(startDir: Array(current.dropLast()), target: nestedTarget, hopsLeft: &hopsLeft) else {
                            return nil
                        }
                        current = resolved
                    }
                }
            }
            return current
        }

        var passCount = 0
        while true {
            passCount += 1
            if passCount > 40 { throw CocoaError(.fileReadCorruptFile) }
            var addedResolvedKey = false
            for entry in parsedEntries {
                var parentHops = 40
                let rawParent = Array(entry.components.dropLast())
                guard let resolvedParent = resolveTarget(startDir: [], target: rawParent.joined(separator: "/"), hopsLeft: &parentHops) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                if let leaf = entry.components.last, let linkTarget = entry.linkTarget, !linkTarget.isEmpty, !entry.isHardLink {
                    let resolvedKey = (resolvedParent + [leaf]).joined(separator: "/").lowercased()
                    if let existing = symlinks[resolvedKey] {
                        if existing != linkTarget {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                    } else {
                        symlinks[resolvedKey] = linkTarget
                        addedResolvedKey = true
                    }
                }
                guard let linkTarget = entry.linkTarget, !linkTarget.isEmpty else { continue }
                var hopsLeft = 40
                let startDir = entry.isHardLink ? [] : resolvedParent
                if resolveTarget(startDir: startDir, target: linkTarget, hopsLeft: &hopsLeft) == nil {
                    throw CocoaError(.fileReadCorruptFile)
                }
            }
            if !addedResolvedKey { break }
        }
    }

    /// Recursively verifies an extracted directory tree contains zero symlinks (even dangling or chained)
    /// resolving outside `root`.
    private static func validateExtractedTree(at root: URL) throws {
        let fm = FileManager.default
        let resolvedRoot = root.resolvingSymlinksInPath()
        let rootParts = resolvedRoot.standardizedFileURL.pathComponents

        func resolveRelatively(_ currentParts: [String], target: String, hopsLeft: inout Int) -> [String]? {
            guard !target.isEmpty, !target.contains("\0"), !target.hasPrefix("/"), !target.hasPrefix("\\") else {
                return nil
            }
            var parts = currentParts
            for component in target.replacingOccurrences(of: "\\", with: "/").split(separator: "/") {
                if component.isEmpty || component == "." { continue }
                if component == ".." {
                    guard parts.count > rootParts.count else { return nil }
                    parts.removeLast()
                } else {
                    parts.append(String(component))
                    let candidate = NSURL.fileURL(withPathComponents: parts)!
                    var candSt = stat()
                    if lstat(candidate.path, &candSt) == 0 {
                        if (candSt.st_mode & S_IFMT) == S_IFLNK {
                            if hopsLeft <= 0 { return nil }
                            hopsLeft -= 1
                            guard let nextTarget = try? fm.destinationOfSymbolicLink(atPath: candidate.path),
                                  let resolved = resolveRelatively(Array(parts.dropLast()), target: nextTarget, hopsLeft: &hopsLeft) else {
                                return nil
                            }
                            parts = resolved
                        }
                    } else if errno != ENOENT && errno != ENOTDIR {
                        return nil
                    }
                }
            }
            guard parts.count >= rootParts.count, Array(parts.prefix(rootParts.count)) == rootParts else {
                return nil
            }
            return parts
        }

        var lockedDirs: [(URL, mode_t)] = []
        defer {
            for (dir, mode) in lockedDirs.reversed() {
                chmod(dir.path, mode)
            }
        }
        var symlinks: [URL] = []

        func collect(_ dir: URL) throws {
            var dirSt = stat()
            guard lstat(dir.path, &dirSt) == 0 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            if (dirSt.st_mode & 0o500) != 0o500 {
                chmod(dir.path, dirSt.st_mode | 0o500)
                lockedDirs.append((dir, dirSt.st_mode))
            }
            let children: [URL]
            do {
                children = try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: [])
            } catch {
                throw CocoaError(.fileReadCorruptFile)
            }
            for url in children {
                var st = stat()
                guard lstat(url.path, &st) == 0 else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let kind = st.st_mode & S_IFMT
                if kind == S_IFLNK {
                    symlinks.append(url)
                } else if kind == S_IFDIR {
                    try collect(url)
                } else if kind != S_IFREG {
                    throw CocoaError(.fileReadCorruptFile)
                }
            }
        }

        try collect(root)

        for url in symlinks {
            let rawTarget = try fm.destinationOfSymbolicLink(atPath: url.path)
            let parentParts = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.pathComponents
            guard parentParts.count >= rootParts.count, Array(parentParts.prefix(rootParts.count)) == rootParts else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var hopsLeft = 40
            guard resolveRelatively(parentParts, target: rawTarget, hopsLeft: &hopsLeft) != nil else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let resolved = url.resolvingSymlinksInPath()
            guard resolved.isSameItem(as: resolvedRoot) || resolved.isDescendant(of: resolvedRoot) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
    }

    private static func removeStagingDirectory(_ dir: URL) {
        let fm = FileManager.default
        if (try? fm.removeItem(at: dir)) != nil { return }
        var rootSt = stat()
        if lstat(dir.path, &rootSt) == 0 {
            chmod(dir.path, rootSt.st_mode | 0o700)
        }
        if let enumerator = fm.enumerator(at: dir, includingPropertiesForKeys: nil, options: []) {
            for case let url as URL in enumerator {
                var st = stat()
                if lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR {
                    chmod(url.path, st.st_mode | 0o700)
                }
            }
        }
        try? fm.removeItem(at: dir)
    }

    private static func moveMergedContents(from srcDir: URL, into dstDir: URL) throws {
        let fm = FileManager.default
        var parentSt = stat()
        if lstat(srcDir.path, &parentSt) == 0, (parentSt.st_mode & 0o700) != 0o700 {
            chmod(srcDir.path, parentSt.st_mode | 0o700)
        }
        for item in try fm.contentsOfDirectory(at: srcDir, includingPropertiesForKeys: nil, options: []) {
            let dst = dstDir.appendingPathComponent(item.lastPathComponent)
            if pathExists(dst) {
                var srcSt = stat()
                var dstSt = stat()
                let srcIsDir = lstat(item.path, &srcSt) == 0 && (srcSt.st_mode & S_IFMT) == S_IFDIR
                let dstIsDir = lstat(dst.path, &dstSt) == 0 && (dstSt.st_mode & S_IFMT) == S_IFDIR
                if srcIsDir && dstIsDir {
                    let restoreSrcMode = (srcSt.st_mode & 0o700) != 0o700
                    let restoreDstMode = (dstSt.st_mode & 0o700) != 0o700
                    if restoreSrcMode { chmod(item.path, srcSt.st_mode | 0o700) }
                    if restoreDstMode { chmod(dst.path, dstSt.st_mode | 0o700) }
                    defer {
                        if restoreDstMode { chmod(dst.path, dstSt.st_mode) }
                    }
                    try moveMergedContents(from: item, into: dst)
                    try fm.removeItem(at: item)
                } else {
                    do {
                        try fm.trashItem(at: dst, resultingItemURL: nil)
                    } catch let err as CocoaError where err.code == .featureUnsupported {
                        try fm.removeItem(at: dst)
                    }
                    try fm.moveItem(at: item, to: dst)
                }
            } else {
                try fm.moveItem(at: item, to: dst)
            }
        }
    }

    /// Extracts an entire archive into `destinationFolder` (creating a subfolder if `createSubfolder` is true).
    static func extract(_ archive: URL, to destinationFolder: URL? = nil, createSubfolder: Bool = true, password: String? = nil, cancelFlag: CancellationFlag? = nil) throws -> URL {
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }
        guard let format = ArchiveFormat.detect(for: archive) else { throw CocoaError(.fileReadCorruptFile) }
        let effectivePassword = password ?? cachedPassword(for: archive)
        let listedEntries: [ArchiveEntryMeta]?
        do {
            listedEntries = try rawEntryPathsAndSizes(archive: archive, format: format, password: effectivePassword, includeLinkTargets: true, cancelFlag: cancelFlag)
        } catch let error as CocoaError where error.code == .fileReadCorruptFile {
            // Encrypted 7z headers fail listing without a password; allow `extract` to trigger the password prompt only in that case.
            let allowEncryptedHeaderRetry = format == .sevenZip && (effectivePassword == nil || effectivePassword?.isEmpty == true)
            if !allowEncryptedHeaderRetry { throw error }
            listedEntries = nil
        }
        if let listedEntries {
            try validateArchiveEntries(listedEntries)
        }

        let fm = FileManager.default
        let baseDir = destinationFolder ?? archive.parentFolder
        try fm.createDirectory(at: baseDir, withIntermediateDirectories: true)

        // Always extract into a private staging directory first so invalid/escaping symlinks cannot touch `baseDir`.
        let staging = baseDir.appendingPathComponent(".arbor-extract-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { removeStagingDirectory(staging) }

        switch format {
        case .zip:
            if let effectivePassword, !effectivePassword.isEmpty {
                if let bin = sevenZipExecutablePath() {
                    try run(bin, ["x", "-y", "-o\(staging.path)", "-p\(effectivePassword)", "--", archive.path], cancelFlag: cancelFlag)
                } else {
                    try run("/usr/bin/unzip", ["-qq", "-o", "-P", effectivePassword, escapeZipArchivePath(archive.path), "-d", staging.path], cancelFlag: cancelFlag)
                }
            } else {
                try run("/usr/bin/ditto", ["-x", "-k", archive.path, staging.path], cancelFlag: cancelFlag)
            }
        case .sevenZip:
            if let bin = sevenZipExecutablePath() {
                var args = ["x", "-y", "-o\(staging.path)"]
                if let effectivePassword, !effectivePassword.isEmpty {
                    args.append("-p\(effectivePassword)")
                } else {
                    args.append("-p")
                }
                args.append("--")
                args.append(archive.path)
                try run(bin, args, cancelFlag: cancelFlag)
            } else {
                try run("/usr/bin/tar", ["-xf", archive.path, "-C", staging.path], cancelFlag: cancelFlag)
            }
        case .tar, .tarGz, .tarBz2, .tarXz:
            try run("/usr/bin/tar", ["-xf", archive.path, "-C", staging.path], cancelFlag: cancelFlag)
        }
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }

        try validateExtractedTree(at: staging)
        if let effectivePassword, !effectivePassword.isEmpty {
            setCachedPassword(effectivePassword, for: archive)
        }

        if createSubfolder {
            let base = ArchiveFormat.strippedBaseName(for: archive)
            let folderName = NameGenerator.uniqueName(base: base.isEmpty ? "Archive" : base, ext: nil) {
                pathExists(baseDir.appendingPathComponent($0))
            }
            let target = baseDir.appendingPathComponent(folderName, isDirectory: true)
            try fm.moveItem(at: staging, to: target)
            return target
        } else {
            try moveMergedContents(from: staging, into: baseDir)
            return baseDir
        }
    }

    /// Extracts a single entry (file or folder) from an archive to a temporary directory (for opening / Quick Look)
    /// or to a user-chosen destination folder.
    static func extractSingleEntry(archive: URL, innerPath: String, to destinationFolder: URL? = nil, isDirectory: Bool = false, password: String? = nil, cancelFlag: CancellationFlag? = nil) throws -> URL {
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }
        guard let format = ArchiveFormat.detect(for: archive) else { throw CocoaError(.fileReadCorruptFile) }
        guard isSafeArchiveEntryPath(innerPath) else { throw CocoaError(.fileReadInvalidFileName) }
        let effectivePassword = password ?? cachedPassword(for: archive)
        let fm = FileManager.default
        let digest = SHA256.hash(data: Data(archive.pathKey.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        let workDir = destinationFolder ?? fm.temporaryDirectory.appendingPathComponent("ArborArchivePreview/\(digest)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)

        let standardizedBase = workDir.standardizedFileURL
        let extracted = workDir.appendingPathComponent(innerPath).standardizedFileURL
        guard extracted.isDescendant(of: standardizedBase) else {
            throw CocoaError(.fileReadInvalidFileName)
        }
        if destinationFolder != nil {
            var probe = workDir
            for component in innerPath.split(separator: "/").dropLast() {
                probe = probe.appendingPathComponent(String(component))
                var st = stat()
                if lstat(probe.path, &st) == 0 && (st.st_mode & S_IFMT) == S_IFLNK {
                    throw CocoaError(.fileReadInvalidFileName)
                }
            }
        }

        let entries = try rawEntryPathsAndSizes(archive: archive, format: format, password: effectivePassword, includeLinkTargets: format == .zip || format == .sevenZip, cancelFlag: cancelFlag)
        try validateArchiveEntries(entries)

        // Preserve `./` prefixes (including implicit directories synthesized from `./Sub/file.txt`).
        var rawEntry = innerPath
        func cleanPath(_ raw: String) -> String {
            var clean = raw
            while clean.hasPrefix("./") { clean = String(clean.dropFirst(2)) }
            while clean.hasPrefix("/") { clean = String(clean.dropFirst()) }
            if clean.hasSuffix("/") { clean = String(clean.dropLast()) }
            return clean
        }
        if let matched = entries.first(where: { cleanPath($0.path) == innerPath }) {
            rawEntry = matched.path.hasSuffix("/") ? String(matched.path.dropLast()) : matched.path
        } else if isDirectory, let descendant = entries.first(where: { cleanPath($0.path).hasPrefix(innerPath + "/") }) {
            var prefix = ""
            var remainder = descendant.path
            while remainder.hasPrefix("./") {
                prefix += "./"
                remainder = String(remainder.dropFirst(2))
            }
            rawEntry = prefix + innerPath
        }

        // Stage inside `workDir` so final move is always a same-volume atomic rename.
        let staging = workDir.appendingPathComponent(".arbor-single-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { removeStagingDirectory(staging) }
        let stagedEntry = staging.appendingPathComponent(innerPath).standardizedFileURL

        switch format {
        case .zip:
            let escArchive = escapeZipArchivePath(archive.path)
            let pass = effectivePassword ?? ""
            if isDirectory {
                let res = try runOutputWithStatus("/usr/bin/unzip", ["-qq", "-o", "-P", pass, escArchive, escapeUnzipEntrySpec(rawEntry) + "/*", "-d", staging.path], cancelFlag: cancelFlag)
                if res.status != 0 && res.status != 11 {
                    if let bin = sevenZipExecutablePath(), !pass.isEmpty {
                        try run(bin, ["x", "-y", "-p\(pass)", "-o\(staging.path)", "-i!\(rawEntry)", "-ir!\(rawEntry)/*", "--", archive.path], cancelFlag: cancelFlag)
                    } else {
                        throw CocoaError(.fileWriteUnknown)
                    }
                }
                if !pathExists(stagedEntry) {
                    try fm.createDirectory(at: stagedEntry, withIntermediateDirectories: true)
                }
            } else {
                do {
                    try run("/usr/bin/unzip", ["-qq", "-o", "-P", pass, escArchive, escapeUnzipEntrySpec(rawEntry), "-d", staging.path], cancelFlag: cancelFlag)
                } catch {
                    if let bin = sevenZipExecutablePath(), !pass.isEmpty {
                        try run(bin, ["x", "-y", "-p\(pass)", "-o\(staging.path)", "-i!\(rawEntry)", "--", archive.path], cancelFlag: cancelFlag)
                    } else {
                        throw error
                    }
                }
            }
        case .sevenZip:
            if let bin = sevenZipExecutablePath() {
                let passArg = (effectivePassword?.isEmpty == false) ? "-p\(effectivePassword!)" : "-p"
                var args = ["x", "-y", passArg, "-o\(staging.path)"]
                args.append("-i!\(rawEntry)")
                if isDirectory { args.append("-ir!\(rawEntry)/*") }
                args.append("--")
                args.append(archive.path)
                try run(bin, args, cancelFlag: cancelFlag)
            } else {
                try run("/usr/bin/tar", ["-xf", archive.path, "-C", staging.path, "--", escapeGlobPattern(rawEntry)], cancelFlag: cancelFlag)
            }
        case .tar, .tarGz, .tarBz2, .tarXz:
            try run("/usr/bin/tar", ["-xf", archive.path, "-C", staging.path, "--", escapeGlobPattern(rawEntry)], cancelFlag: cancelFlag)
        }
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }

        try validateExtractedTree(at: staging)
        if let effectivePassword, !effectivePassword.isEmpty {
            setCachedPassword(effectivePassword, for: archive)
        }
        guard pathExists(stagedEntry) else {
            throw CocoaError(.fileReadNoSuchFile)
        }
        try fm.createDirectory(at: extracted.deletingLastPathComponent(), withIntermediateDirectories: true)
        if destinationFolder != nil {
            let resolvedWorkDir = workDir.resolvingSymlinksInPath()
            let resolvedParent = extracted.deletingLastPathComponent().resolvingSymlinksInPath()
            guard resolvedParent.isSameItem(as: resolvedWorkDir) || resolvedParent.isDescendant(of: resolvedWorkDir) else {
                throw CocoaError(.fileReadInvalidFileName)
            }
        }
        var finalDest = extracted
        if pathExists(finalDest) {
            if destinationFolder != nil {
                let parent = finalDest.deletingLastPathComponent()
                let (base, ext) = NameGenerator.split(finalDest.lastPathComponent, isFolder: isDirectory)
                let unique = NameGenerator.uniqueName(base: base, ext: ext) {
                    pathExists(parent.appendingPathComponent($0))
                }
                finalDest = parent.appendingPathComponent(unique)
            } else {
                try fm.removeItem(at: finalDest)
            }
        }
        try fm.moveItem(at: stagedEntry, to: finalDest)
        return finalDest
    }

    // MARK: Browse as virtual folder

    /// Lists direct children of `innerPath` inside `archive` as `FileItem`s.
    static func listItems(in archive: URL, at innerPath: String, password: String? = nil) async throws -> [FileItem] {
        guard let format = ArchiveFormat.detect(for: archive) else { return [] }
        let effectivePassword = password ?? cachedPassword(for: archive)
        return try await Task.detached(priority: .userInitiated) {
            let rawEntries = try rawEntryPathsAndSizes(archive: archive, format: format, password: effectivePassword)
            if let effectivePassword, !effectivePassword.isEmpty {
                setCachedPassword(effectivePassword, for: archive)
            }
            let prefix = normalizeInnerPath(innerPath)
            let prefixWithSlash = prefix.isEmpty ? "" : prefix + "/"

            var folders = Set<String>()
            var seenFiles = Set<String>()
            var files: [(name: String, fullPath: String, size: Int64)] = []

            for entry in rawEntries {
                var path = entry.path
                while path.hasPrefix("./") { path = String(path.dropFirst(2)) }
                while path.hasPrefix("/") { path = String(path.dropFirst()) }
                let isDirEntry = path.hasSuffix("/")
                if isDirEntry { path = String(path.dropLast()) }
                if path.isEmpty || !isSafeArchiveEntryPath(path) || path.hasPrefix("__MACOSX") || path.contains("/__MACOSX/") { continue }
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
                } else if seenFiles.insert(path).inserted {
                    let full = prefixWithSlash + path
                    files.append((name: path, fullPath: full, size: entry.size))
                }
            }
            files.removeAll { folders.contains($0.name) }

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
        path.split(separator: "/").filter { !$0.isEmpty && $0 != "." && $0 != ".." }.joined(separator: "/")
    }

    private static let zipInfoHeaderRegex = try! NSRegularExpression(
        pattern: #"^Zip file size:\s+\d+\s+bytes,\s+number of entries:\s+(\d+)\s*$"#
    )
    private static let zipInfoFooterRegex = try! NSRegularExpression(
        pattern: #"^\d+\s+files?,\s+\d+\s+bytes uncompressed,\s+\d+\s+bytes compressed:"#
    )
    private static let zipInfoEntryRegex = try! NSRegularExpression(
        pattern: #"^(.+?)\s+\d+\.\d+\s+(\S+)\s+(\d+)\s+\S+\s+\d+\s+\S+\s+(?:\d{2}-(?:[A-Za-z]{3}|\d{3})-\d{2}|\?\?-\?\?\?-\?\?)\s+(?:\d{2}:\d{2}|\?\?:\?\?)\s(.*)$"#
    )
    private static let posixModeRegex = try! NSRegularExpression(
        pattern: #"(?:^|\s)([-dlcbps][rwxstST-]{9})(?:\s|$)"#
    )

    static func rawEntryPathsAndSizes(
        archive: URL,
        format: ArchiveFormat,
        password: String? = nil,
        includeLinkTargets: Bool = false,
        cancelFlag: CancellationFlag? = nil
    ) throws -> [ArchiveEntryMeta] {
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }
        switch format {
        case .zip:
            // `zipinfo -l` lines look like: "-rw-r--r--  2.1 unx     1234 bx      567 defN 26-Nov-28 01:20 path/to/file.txt"
            let escapedArchive = escapeZipArchivePath(archive.path)
            let result = try runOutputWithStatus("/usr/bin/zipinfo", ["-l", escapedArchive], cancelFlag: cancelFlag)
            if result.status == 1 && (result.stdout.contains("Empty zipfile") || result.stderr.contains("Empty zipfile")) {
                return []
            }
            guard result.status == 0 else { throw CocoaError(.fileReadCorruptFile) }
            var expectedCount: Int?
            var reachedFooter = false
            var rawEntries: [(isSymlink: Bool, name: String, size: Int64, normKey: String?)] = []
            var pathCounts: [String: Int] = [:]
            for rawLine in result.stdout.split(separator: "\n", omittingEmptySubsequences: false) {
                let s = String(rawLine)
                if s.trimmingCharacters(in: .whitespaces).isEmpty { continue }
                let fullRange = NSRange(s.startIndex..., in: s)
                if expectedCount == nil {
                    if let hMatch = zipInfoHeaderRegex.firstMatch(in: s, options: [], range: fullRange),
                       hMatch.numberOfRanges == 2,
                       let cRange = Range(hMatch.range(at: 1), in: s),
                       let parsedCount = Int(s[cRange]) {
                        expectedCount = parsedCount
                    }
                    continue
                }
                if reachedFooter { continue }
                if zipInfoFooterRegex.firstMatch(in: s, options: [], range: fullRange) != nil {
                    reachedFooter = true
                    continue
                }
                guard let match = zipInfoEntryRegex.firstMatch(in: s, options: [], range: fullRange),
                      match.numberOfRanges == 5,
                      let attrRange = Range(match.range(at: 1), in: s),
                      let osRange = Range(match.range(at: 2), in: s),
                      let sizeRange = Range(match.range(at: 3), in: s),
                      let nameRange = Range(match.range(at: 4), in: s),
                      let size = Int64(s[sizeRange]) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let attr = String(s[attrRange]).trimmingCharacters(in: .whitespaces)
                let os = String(s[osRange]).lowercased()
                var name = String(s[nameRange])
                let attrNSRange = NSRange(attr.startIndex..., in: attr)
                let isPosixMode = posixModeRegex.firstMatch(in: attr, options: [], range: attrNSRange) != nil
                if isPosixMode, let first = attr.first, "cbps".contains(first) {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let isSymlink = isPosixMode && attr.hasPrefix("l")
                let isDir = name.hasSuffix("/") || (isPosixMode && attr.hasPrefix("d")) || (os == "fat" && attr.hasPrefix("d"))
                if isDir && !name.hasSuffix("/") {
                    name += "/"
                }
                let normKey = cleanRelativeComponents(name)?.joined(separator: "/").lowercased()
                if let normKey {
                    pathCounts[normKey, default: 0] += 1
                }
                rawEntries.append((isSymlink, name, size, normKey))
            }
            guard let expectedCount, rawEntries.count == expectedCount else {
                throw CocoaError(.fileReadCorruptFile)
            }
            var entries: [ArchiveEntryMeta] = []
            entries.reserveCapacity(rawEntries.count)
            for item in rawEntries {
                var linkTarget: String?
                if item.isSymlink && includeLinkTargets {
                    guard let normKey = item.normKey,
                          pathCounts[normKey, default: 0] == 1,
                          item.size > 0,
                          item.size <= Int64(PATH_MAX) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    var targetRes = try runOutputWithStatus(
                        "/usr/bin/unzip",
                        ["-p", "-P", password ?? "", escapedArchive, escapeUnzipEntrySpec(item.name)],
                        cancelFlag: cancelFlag
                    )
                    if targetRes.status != 0, let bin = sevenZipExecutablePath() {
                        var args = ["x", "-so", "-y"]
                        if let password, !password.isEmpty {
                            args.append("-p\(password)")
                        } else {
                            args.append("-p")
                        }
                        args.append("-i!\(item.name)")
                        args.append("--")
                        args.append(archive.path)
                        targetRes = try runOutputWithStatus(bin, args, cancelFlag: cancelFlag)
                    }
                    guard targetRes.status == 0,
                          targetRes.stdoutData.count == Int(item.size),
                          !targetRes.stdoutData.contains(0) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                    linkTarget = targetRes.stdout
                }
                entries.append((item.name, item.size, linkTarget, false))
            }
            return entries
        case .sevenZip:
            let passArg = "-p\(password ?? "")"
            if let bin = sevenZipExecutablePath() {
                do {
                    let slt = try runOutput(bin, ["l", "-slt", passArg, "--", archive.path], cancelFlag: cancelFlag)
                    let parsed = parseSevenZipSLTEntries(slt)
                    guard includeLinkTargets else { return parsed.map(\.meta) }
                    var pathCounts: [String: Int] = [:]
                    for item in parsed {
                        if let key = cleanRelativeComponents(item.meta.path)?.joined(separator: "/").lowercased() {
                            pathCounts[key, default: 0] += 1
                        }
                    }
                    var result: [ArchiveEntryMeta] = []
                    result.reserveCapacity(parsed.count)
                    for item in parsed {
                        var meta = item.meta
                        if item.invalidSpecial {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                        if item.needsTarget {
                            guard let key = cleanRelativeComponents(meta.path)?.joined(separator: "/").lowercased(),
                                  pathCounts[key, default: 0] == 1,
                                  meta.size > 0,
                                  meta.size <= Int64(PATH_MAX) else {
                                throw CocoaError(.fileReadCorruptFile)
                            }
                            let targetRes = try runOutputWithStatus(bin, ["x", "-so", "-y", passArg, "-i!\(meta.path)", "--", archive.path], cancelFlag: cancelFlag)
                            guard targetRes.status == 0,
                                  targetRes.stdoutData.count == Int(meta.size),
                                  !targetRes.stdoutData.contains(0) else {
                                throw CocoaError(.fileReadCorruptFile)
                            }
                            meta.linkTarget = targetRes.stdout
                        }
                        result.append(meta)
                    }
                    return result
                } catch let err as CocoaError where err.code == .userCancelled {
                    throw err
                } catch {
                    if let password, !password.isEmpty { throw error }
                }
            }
            return try parseTarList(archive, cancelFlag: cancelFlag)
        case .tar, .tarGz, .tarBz2, .tarXz:
            return try parseTarList(archive, cancelFlag: cancelFlag)
        }
    }

    private static let tarListRegex = try! NSRegularExpression(
        pattern: #"^([\-dlhcbps]\S+)\s+\d+\s+.+?\s+(\d+|\d+,\s*\d+)\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+\d{1,2}\s+(?:\d{1,2}:\d{2}|\d{4})\s(.*)$"#
    )
    private static let tarNumericListRegex = try! NSRegularExpression(
        pattern: #"^([\-dlhcbps]\S+)\s+\d+\s+-?\d+\s+-?\d+\s+(\d+|\d+,\s*\d+)\s+(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)\s+\d{1,2}\s+(?:\d{1,2}:\d{2}|\d{4})\s(.*)$"#
    )

    static func parseTarList(_ archive: URL, cancelFlag: CancellationFlag? = nil) throws -> [ArchiveEntryMeta] {
        var env = ProcessInfo.processInfo.environment
        env.removeValue(forKey: "LC_ALL")
        env["LC_TIME"] = "C"
        env["LC_MESSAGES"] = "C"
        env["LC_CTYPE"] = "UTF-8"
        let out = try runOutput("/usr/bin/tar", ["--numeric-owner", "-tvf", archive.path], env: env, cancelFlag: cancelFlag)
        return parseTarListOutput(out, numericOwner: true)
    }

    static func parseTarListOutput(_ out: String, numericOwner: Bool = false) -> [ArchiveEntryMeta] {
        let regex = numericOwner ? tarNumericListRegex : tarListRegex
        var entries: [ArchiveEntryMeta] = []
        for rawLine in out.split(separator: "\n") {
            let line = String(rawLine)
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, options: [], range: range),
                  match.numberOfRanges == 4,
                  let modeRange = Range(match.range(at: 1), in: line),
                  let sizeRange = Range(match.range(at: 2), in: line),
                  let nameRange = Range(match.range(at: 3), in: line) else {
                entries.append(("/__invalid_line__", 0, nil, false))
                continue
            }
            let mode = String(line[modeRange])
            let size = Int64(line[sizeRange]) ?? 0
            var name = String(line[nameRange])
            if let first = mode.first, "cbps".contains(first) {
                entries.append(("/__invalid_special__", 0, nil, false))
                continue
            }
            var linkTarget: String?
            var isHardLink = false
            if mode.hasPrefix("l") {
                guard let arrow = name.range(of: " -> "),
                      !name[arrow.upperBound...].contains(" -> ") else {
                    entries.append(("/__invalid_link__", 0, nil, false))
                    continue
                }
                linkTarget = String(name[arrow.upperBound...])
                name = String(name[..<arrow.lowerBound])
            } else if mode.hasPrefix("h") {
                guard let linkRange = name.range(of: " link to "),
                      !name[linkRange.upperBound...].contains(" link to ") else {
                    entries.append(("/__invalid_link__", 0, nil, false))
                    continue
                }
                linkTarget = String(name[linkRange.upperBound...])
                name = String(name[..<linkRange.lowerBound])
                isHardLink = true
            } else if mode.hasPrefix("d") && !name.hasSuffix("/") {
                name += "/"
            }
            entries.append((name, size, linkTarget, isHardLink))
        }
        return entries
    }

    private static func parseSevenZipSLT(_ output: String) -> [ArchiveEntryMeta] {
        parseSevenZipSLTEntries(output).map(\.meta)
    }

    private static func parseSevenZipSLTEntries(_ output: String) -> [(meta: ArchiveEntryMeta, needsTarget: Bool, invalidSpecial: Bool)] {
        var entries: [(meta: ArchiveEntryMeta, needsTarget: Bool, invalidSpecial: Bool)] = []
        var inBody = false
        var currentPath: String?
        var currentSize: Int64 = 0
        var isFolder = false
        var isSymlinkMode = false
        var invalidSpecial = false
        var linkTarget: String?
        var isHardLink = false

        func inspectPosixMode(in rawValue: String) {
            let range = NSRange(rawValue.startIndex..., in: rawValue)
            if let match = posixModeRegex.firstMatch(in: rawValue, options: [], range: range),
               let tokenRange = Range(match.range(at: 1), in: rawValue) {
                let first = rawValue[tokenRange].first
                if let first, "cbps".contains(first) {
                    invalidSpecial = true
                } else if first == "l" {
                    isSymlinkMode = true
                } else if first == "d" {
                    isFolder = true
                }
            }
        }

        func flush() {
            if let p = currentPath, !p.isEmpty {
                let path = isFolder && !p.hasSuffix("/") ? p + "/" : p
                let needsTarget = isSymlinkMode && linkTarget == nil && !isHardLink
                entries.append(((path, currentSize, linkTarget, isHardLink), needsTarget, invalidSpecial))
            }
            currentPath = nil
            currentSize = 0
            isFolder = false
            isSymlinkMode = false
            invalidSpecial = false
            linkTarget = nil
            isHardLink = false
        }

        for rawLine in output.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(rawLine)
            if line == "----------" {
                inBody = true
                continue
            }
            guard inBody else { continue }
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                flush()
                continue
            }
            if line.hasPrefix("Path = ") {
                currentPath = String(line.dropFirst(7))
            } else if line.hasPrefix("Size = ") {
                currentSize = Int64(line.dropFirst(7).trimmingCharacters(in: .whitespaces)) ?? 0
            } else if line.hasPrefix("Folder = +") {
                isFolder = true
            } else if line.hasPrefix("Attributes = ") {
                inspectPosixMode(in: String(line.dropFirst(13)))
            } else if line.hasPrefix("Mode = ") {
                inspectPosixMode(in: String(line.dropFirst(7)))
            } else if line.hasPrefix("Symbolic Link = ") {
                linkTarget = String(line.dropFirst(16))
            } else if line.hasPrefix("Hard Link = ") {
                linkTarget = String(line.dropFirst(12))
                isHardLink = true
            }
        }
        flush()
        return entries
    }

    private static func lastDiagnosticLine(_ stderr: String) -> String? {
        stderr
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .last { !$0.isEmpty }
    }

    private static func run(_ executable: String, _ arguments: [String], cwd: URL? = nil, env: [String: String]? = nil, cancelFlag: CancellationFlag? = nil) throws {
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = cwd
        if let env { process.environment = env }
        let errPipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = errPipe
        try process.run()
        cancelFlag?.onCancel {
            if process.isRunning { process.terminate() }
        }
        defer { cancelFlag?.clearCancelHandler() }
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if cancelFlag?.isCancelled == true {
            throw CocoaError(.userCancelled)
        }
        if process.terminationStatus != 0 {
            let reason = lastDiagnosticLine(String(decoding: errData, as: UTF8.self))
            let info: [String: Any] = reason.map { [NSLocalizedFailureReasonErrorKey: $0] } ?? [:]
            throw CocoaError(.fileWriteUnknown, userInfo: info)
        }
    }

    private static func runOutput(_ executable: String, _ arguments: [String], env: [String: String]? = nil, cancelFlag: CancellationFlag? = nil) throws -> String {
        let result = try runOutputWithStatus(executable, arguments, env: env, cancelFlag: cancelFlag)
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }
        guard result.status == 0 else {
            let reason = lastDiagnosticLine(result.stderr)
            let info: [String: Any] = reason.map { [NSLocalizedFailureReasonErrorKey: $0] } ?? [:]
            throw CocoaError(.fileReadCorruptFile, userInfo: info)
        }
        return result.stdout
    }

    private final class DataBox: @unchecked Sendable {
        var data = Data()
    }

    private static func runOutputWithStatus(_ executable: String, _ arguments: [String], env: [String: String]? = nil, cancelFlag: CancellationFlag? = nil) throws -> (stdout: String, stdoutData: Data, stderr: String, status: Int32) {
        if cancelFlag?.isCancelled == true { throw CocoaError(.userCancelled) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        if let env { process.environment = env }
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
        cancelFlag?.onCancel {
            if process.isRunning { process.terminate() }
        }
        defer { cancelFlag?.clearCancelHandler() }
        let errBox = DataBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .userInteractive).async {
            errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        if cancelFlag?.isCancelled == true {
            throw CocoaError(.userCancelled)
        }
        return (String(decoding: outData, as: UTF8.self), outData, String(decoding: errBox.data, as: UTF8.self), process.terminationStatus)
    }
}
