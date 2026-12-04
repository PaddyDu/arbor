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

    private static func escapeUnzipGlob(_ path: String) -> String {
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
    static func compress(_ sources: [URL], format: ArchiveFormat, into destinationFolder: URL? = nil) throws -> URL {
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
        return try compress(sources, options: options)
    }

    /// Advanced 7-Zip–style compression supporting format, level, method, dictionary, solid mode,
    /// split volumes, password encryption, and macOS metadata exclusion.
    static func compress(_ sources: [URL], options: ArchiveCompressionOptions) throws -> URL {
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
        let resolvedDestFolder = options.destinationFolder.resolvingSymlinksInPath()
        let stagesInsideSource = sources.contains {
            let resolvedSource = $0.resolvingSymlinksInPath()
            return resolvedDestFolder.isSameItem(as: resolvedSource) || resolvedDestFolder.isDescendant(of: resolvedSource)
        }
        let outStagingDir = (stagesInsideSource ? fm.temporaryDirectory : options.destinationFolder)
            .appendingPathComponent(".arbor-tmp-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: outStagingDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: outStagingDir) }

        let tempDestination = outStagingDir.appendingPathComponent(options.archiveName)
        let sevenZip = sevenZipExecutablePath()
        let safe7zNames = inputNames.map { ($0.hasPrefix("-") || $0.hasPrefix("@")) ? "./\($0)" : $0 }
        let safeZipNames = inputNames.map { ($0.hasPrefix("-") || $0.hasPrefix("@")) ? "./\($0)" : $0 }

        switch options.format {
        case .sevenZip:
            if let bin = sevenZip {
                var args = ["a", "-t7z", "-y", "-mx=\(options.level.rawValue)"]
                if options.level != .store && options.method != .copy {
                    args.append("-m0=\(options.method.rawValue)")
                    if !options.dictionarySize.isEmpty, [.lzma2, .lzma, .ppmd].contains(options.method) {
                        args.append("-md=\(options.dictionarySize)")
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
                args += safe7zNames
                try run(bin, args, cwd: workCwd)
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
                args += ["-cf", tempDestination.path, "--"] + inputNames
                var env = ProcessInfo.processInfo.environment
                if options.excludeMacMetadata { env["COPYFILE_DISABLE"] = "1" }
                try run("/usr/bin/tar", args, cwd: workCwd, env: env)
            }

        case .zip:
            let needsAdvanced = options.level != .normal
                || !options.password.isEmpty
                || !options.splitVolumeSize.isEmpty
                || options.method == .copy
            if !needsAdvanced, allSameParent, sources.count == 1, !options.excludeMacMetadata {
                try run("/usr/bin/ditto", ["-c", "-k", "--sequesterRsrc", "--keepParent", sources[0].path, tempDestination.path])
            } else if let bin = sevenZip, !options.password.isEmpty, options.encryptFileNames {
                var args = ["a", "-tzip", "-y", "-mx=\(options.level.rawValue)", "-mem=AES256", "-p\(options.password)"]
                if !options.splitVolumeSize.isEmpty { args.append("-v\(options.splitVolumeSize)") }
                if options.excludeMacMetadata { args += ["-xr!.DS_Store", "-xr!._*"] }
                args.append("--")
                args.append(tempDestination.path)
                args += safe7zNames
                try run(bin, args, cwd: workCwd)
            } else {
                let zipLevel = options.method == .copy ? 0 : options.level.rawValue
                var args = ["-q", "-r", "-y", "-\(zipLevel)"]
                if !options.password.isEmpty { args += ["-P", options.password] }
                if !options.splitVolumeSize.isEmpty { args += ["-s", options.splitVolumeSize] }
                args.append(tempDestination.path)
                args += safeZipNames
                if options.excludeMacMetadata { args += ["-x", "*.DS_Store", "*/._*", "._*"] }
                try run("/usr/bin/zip", args, cwd: workCwd)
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
                args += ["-cf", tempDestination.path, "--"] + inputNames
            case .tarGz:
                args += ["-czf", tempDestination.path, "--"] + inputNames
            case .tarBz2:
                args += ["-cjf", tempDestination.path, "--"] + inputNames
            case .tarXz:
                args += ["-cJf", tempDestination.path, "--"] + inputNames
            default:
                break
            }
            try run("/usr/bin/tar", args, cwd: workCwd, env: env)
        }

        let produced = try fm.contentsOfDirectory(at: outStagingDir, includingPropertiesForKeys: nil, options: [])
        guard !produced.isEmpty else { throw CocoaError(.fileWriteUnknown) }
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

    static func validateArchiveEntries(_ entries: [ArchiveEntryMeta]) throws {
        for entry in entries {
            var stripped = entry.path
            while stripped.hasPrefix("./") { stripped = String(stripped.dropFirst(2)) }
            let normalized = stripped.replacingOccurrences(of: "\\", with: "/")
            let components = normalized.split(separator: "/", omittingEmptySubsequences: false)
            if normalized.hasPrefix("/") || normalized.contains("\0") || components.contains("..") {
                throw CocoaError(.fileReadCorruptFile)
            }
            if let linkTarget = entry.linkTarget, !linkTarget.isEmpty {
                let linkNorm = linkTarget.replacingOccurrences(of: "\\", with: "/")
                if linkNorm.hasPrefix("/") || linkNorm.contains("\0") {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let entryTrimmed = normalized.hasSuffix("/") ? String(normalized.dropLast()) : normalized
                var depth = entry.isHardLink ? 0 : max(0, entryTrimmed.split(separator: "/").filter { $0 != "." }.dropLast().count)
                for part in linkNorm.split(separator: "/") where part != "." {
                    if part == ".." {
                        depth -= 1
                        if depth < 0 { throw CocoaError(.fileReadCorruptFile) }
                    } else {
                        depth += 1
                    }
                }
            }
        }
    }

    /// Extracts an entire archive into `destinationFolder` (creating a subfolder if `createSubfolder` is true).
    static func extract(_ archive: URL, to destinationFolder: URL? = nil, createSubfolder: Bool = true, password: String? = nil) throws -> URL {
        guard let format = ArchiveFormat.detect(for: archive) else { throw CocoaError(.fileReadCorruptFile) }
        let listedEntries: [ArchiveEntryMeta]?
        do {
            listedEntries = try rawEntryPathsAndSizes(archive: archive, format: format, password: password)
        } catch let error as CocoaError where error.code == .fileReadCorruptFile {
            // Encrypted 7z headers fail listing without a password; allow `extract` to trigger the password prompt only in that case.
            let allowEncryptedHeaderRetry = format == .sevenZip && (password == nil || password?.isEmpty == true)
            if !allowEncryptedHeaderRetry { throw error }
            listedEntries = nil
        }
        var validatedEntries: [ArchiveEntryMeta]?
        if let listedEntries {
            try validateArchiveEntries(listedEntries)
            validatedEntries = listedEntries
        }

        let fm = FileManager.default
        let baseDir = destinationFolder ?? archive.parentFolder
        let target: URL
        var createdTarget = false
        if createSubfolder {
            let base = ArchiveFormat.strippedBaseName(for: archive)
            let folderName = NameGenerator.uniqueName(base: base.isEmpty ? "Archive" : base, ext: nil) {
                pathExists(baseDir.appendingPathComponent($0))
            }
            target = baseDir.appendingPathComponent(folderName, isDirectory: true)
            try fm.createDirectory(at: target, withIntermediateDirectories: true)
            createdTarget = true
        } else {
            target = baseDir
        }

        do {
            switch format {
            case .zip:
                if let password, !password.isEmpty {
                    if let bin = sevenZipExecutablePath() {
                        try run(bin, ["x", "-y", "-o\(target.path)", "-p\(password)", "--", archive.path])
                    } else {
                        try run("/usr/bin/unzip", ["-qq", "-o", "-P", password, escapeZipArchivePath(archive.path), "-d", target.path])
                    }
                } else {
                    try run("/usr/bin/ditto", ["-x", "-k", archive.path, target.path])
                }
            case .sevenZip:
                if let bin = sevenZipExecutablePath() {
                    var args = ["x", "-y", "-o\(target.path)"]
                    if let password, !password.isEmpty {
                        args.append("-p\(password)")
                    } else {
                        args.append("-p")
                    }
                    args.append("--")
                    args.append(archive.path)
                    try run(bin, args)
                } else {
                    try run("/usr/bin/tar", ["-xf", archive.path, "-C", target.path])
                }
            case .tar, .tarGz, .tarBz2, .tarXz:
                try run("/usr/bin/tar", ["-xf", archive.path, "-C", target.path])
            }

            let resolvedBase = target.resolvingSymlinksInPath()
            if createdTarget, let enumerator = fm.enumerator(at: target, includingPropertiesForKeys: [.isSymbolicLinkKey], options: []) {
                for case let url as URL in enumerator {
                    let resolved = url.resolvingSymlinksInPath()
                    guard resolved.isSameItem(as: resolvedBase) || resolved.isDescendant(of: resolvedBase) else {
                        throw CocoaError(.fileReadCorruptFile)
                    }
                }
            } else if let validatedEntries {
                for entry in validatedEntries {
                    var clean = entry.path
                    while clean.hasPrefix("./") { clean = String(clean.dropFirst(2)) }
                    while clean.hasPrefix("/") { clean = String(clean.dropFirst()) }
                    if clean.hasSuffix("/") { clean = String(clean.dropLast()) }
                    guard !clean.isEmpty else { continue }
                    let extractedURL = target.appendingPathComponent(clean)
                    if pathExists(extractedURL) {
                        let resolved = extractedURL.resolvingSymlinksInPath()
                        guard resolved.isSameItem(as: resolvedBase) || resolved.isDescendant(of: resolvedBase) else {
                            throw CocoaError(.fileReadCorruptFile)
                        }
                    }
                }
            }
        } catch {
            if createdTarget { try? fm.removeItem(at: target) }
            throw error
        }
        return target
    }

    /// Extracts a single entry (file or folder) from an archive to a temporary directory (for opening / Quick Look)
    /// or to a user-chosen destination folder.
    static func extractSingleEntry(archive: URL, innerPath: String, to destinationFolder: URL? = nil, isDirectory: Bool = false) throws -> URL {
        guard let format = ArchiveFormat.detect(for: archive) else { throw CocoaError(.fileReadCorruptFile) }
        guard isSafeArchiveEntryPath(innerPath) else { throw CocoaError(.fileReadInvalidFileName) }
        let fm = FileManager.default
        let digest = SHA256.hash(data: Data(archive.pathKey.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
        let workDir = destinationFolder ?? fm.temporaryDirectory.appendingPathComponent("ArborArchivePreview/\(digest)", isDirectory: true)
        try fm.createDirectory(at: workDir, withIntermediateDirectories: true)

        let standardizedBase = workDir.standardizedFileURL
        let extracted = workDir.appendingPathComponent(innerPath).standardizedFileURL
        guard extracted.isDescendant(of: standardizedBase) else {
            throw CocoaError(.fileReadInvalidFileName)
        }

        // Preserve `./` prefixes (including implicit directories synthesized from `./Sub/file.txt`).
        var rawEntry = innerPath
        if let entries = try? rawEntryPathsAndSizes(archive: archive, format: format) {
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
        }

        switch format {
        case .zip:
            let escArchive = escapeZipArchivePath(archive.path)
            if isDirectory {
                let res = try runOutputWithStatus("/usr/bin/unzip", ["-qq", "-o", "-P", "", escArchive, escapeUnzipGlob(rawEntry) + "/*", "-d", workDir.path])
                if res.status != 0 && res.status != 11 {
                    throw CocoaError(.fileWriteUnknown)
                }
                if !fm.fileExists(atPath: extracted.path) {
                    try fm.createDirectory(at: extracted, withIntermediateDirectories: true)
                }
            } else {
                try run("/usr/bin/unzip", ["-qq", "-o", "-P", "", escArchive, escapeUnzipGlob(rawEntry), "-d", workDir.path])
            }
        case .sevenZip:
            if let bin = sevenZipExecutablePath() {
                var args = ["x", "-y", "-p", "-o\(workDir.path)"]
                args.append("-i!\(rawEntry)")
                if isDirectory { args.append("-ir!\(rawEntry)/*") }
                args.append("--")
                args.append(archive.path)
                try run(bin, args)
            } else {
                try run("/usr/bin/tar", ["-xf", archive.path, "-C", workDir.path, "--", rawEntry])
            }
        case .tar, .tarGz, .tarBz2, .tarXz:
            try run("/usr/bin/tar", ["-xf", archive.path, "-C", workDir.path, "--", rawEntry])
        }
        let resolvedBase = workDir.resolvingSymlinksInPath()
        let resolvedTarget = extracted.resolvingSymlinksInPath()
        guard resolvedTarget.isDescendant(of: resolvedBase) else {
            try? fm.removeItem(at: extracted)
            throw CocoaError(.fileReadInvalidFileName)
        }
        return extracted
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

    static func rawEntryPathsAndSizes(archive: URL, format: ArchiveFormat, password: String? = nil) throws -> [ArchiveEntryMeta] {
        switch format {
        case .zip:
            // `zipinfo -l` lines look like: "-rw-r--r--  2.1 unx     1234 bx      567 defN 26-Nov-28 01:20 path/to/file.txt"
            let result = try runOutputWithStatus("/usr/bin/zipinfo", ["-l", escapeZipArchivePath(archive.path)])
            if result.status == 1 && (result.stdout.contains("Empty zipfile") || result.stderr.contains("Empty zipfile")) {
                return []
            }
            guard result.status == 0 else { throw CocoaError(.fileReadCorruptFile) }
            var entries: [ArchiveEntryMeta] = []
            for line in result.stdout.split(separator: "\n") {
                let s = String(line)
                guard let first = s.first, "-dl?pbcs".contains(first) else { continue }
                let parts = s.split(separator: " ", maxSplits: 9, omittingEmptySubsequences: true)
                guard parts.count >= 10 else { continue }
                let size = Int64(parts[3]) ?? 0
                var name = String(parts[9])
                if first == "d" && !name.hasSuffix("/") { name += "/" }
                entries.append((name, size, nil, false))
            }
            return entries
        case .sevenZip:
            let passArg = "-p\(password ?? "")"
            if let bin = sevenZipExecutablePath(), let slt = try? runOutput(bin, ["l", "-slt", passArg, archive.path]) {
                return parseSevenZipSLT(slt)
            }
            return try parseTarList(archive)
        case .tar, .tarGz, .tarBz2, .tarXz:
            return try parseTarList(archive)
        }
    }

    static func parseTarList(_ archive: URL) throws -> [ArchiveEntryMeta] {
        let out = try runOutput("/usr/bin/tar", ["-tvf", archive.path])
        return parseTarListOutput(out)
    }

    static func parseTarListOutput(_ out: String) -> [ArchiveEntryMeta] {
        var entries: [ArchiveEntryMeta] = []
        for line in out.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: true)
            guard parts.count >= 9 else { continue }
            let size = Int64(parts[4]) ?? 0
            var name = String(parts[8])
            var linkTarget: String?
            var isHardLink = false
            if parts[0].hasPrefix("l"), let arrow = name.range(of: " -> ") {
                linkTarget = String(name[arrow.upperBound...])
                name = String(name[..<arrow.lowerBound])
            } else if parts[0].hasPrefix("h"), let linkRange = name.range(of: " link to ") {
                linkTarget = String(name[linkRange.upperBound...])
                name = String(name[..<linkRange.lowerBound])
                isHardLink = true
            } else if parts[0].hasPrefix("d") && !name.hasSuffix("/") {
                name += "/"
            }
            entries.append((name, size, linkTarget, isHardLink))
        }
        return entries
    }

    private static func parseSevenZipSLT(_ output: String) -> [ArchiveEntryMeta] {
        var entries: [ArchiveEntryMeta] = []
        var inBody = false
        var currentPath: String?
        var currentSize: Int64 = 0
        var isFolder = false
        var linkTarget: String?
        var isHardLink = false

        func flush() {
            if let p = currentPath, !p.isEmpty {
                entries.append((isFolder && !p.hasSuffix("/") ? p + "/" : p, currentSize, linkTarget, isHardLink))
            }
            currentPath = nil
            currentSize = 0
            isFolder = false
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

    private static func run(_ executable: String, _ arguments: [String], cwd: URL? = nil, env: [String: String]? = nil) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.currentDirectoryURL = cwd
        if let env { process.environment = env }
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static func runOutput(_ executable: String, _ arguments: [String]) throws -> String {
        let result = try runOutputWithStatus(executable, arguments)
        guard result.status == 0 else { throw CocoaError(.fileReadCorruptFile) }
        return result.stdout
    }

    private final class DataBox: @unchecked Sendable {
        var data = Data()
    }

    private static func runOutputWithStatus(_ executable: String, _ arguments: [String]) throws -> (stdout: String, stderr: String, status: Int32) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = outPipe
        process.standardError = errPipe
        try process.run()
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
        return (String(decoding: outData, as: UTF8.self), String(decoding: errBox.data, as: UTF8.self), process.terminationStatus)
    }
}
