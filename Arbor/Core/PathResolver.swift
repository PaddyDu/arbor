import Foundation

/// Interprets what the user typed in the address bar.
enum PathResolver {
    enum Resolution: Equatable {
        case location(Location)
        case file(URL)
        case web(URL)
        case notFound(String)
    }

    typealias ExistsCheck = (String) -> (exists: Bool, isDirectory: Bool)

    static let fileSystemCheck: ExistsCheck = { path in
        var isDir: ObjCBool = false
        let exists = FileManager.default.fileExists(atPath: path, isDirectory: &isDir)
        guard exists else { return (false, false) }
        if isDir.boolValue {
            let resolvedURL: URL
            if let cPath = realpath(path, nil) {
                defer { free(cPath) }
                resolvedURL = URL(fileURLWithPath: String(cString: cPath))
            } else {
                resolvedURL = URL(fileURLWithPath: path)
            }
            if (try? resolvedURL.resourceValues(forKeys: [.isPackageKey]))?.isPackage == true {
                return (true, false)
            }
        }
        return (true, isDir.boolValue)
    }

    static func resolve(_ input: String, relativeTo base: URL?, check: ExistsCheck = fileSystemCheck) -> Resolution {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count >= 2, text.hasPrefix("\""), text.hasSuffix("\"") {
            text = String(text.dropFirst().dropLast())
        }
        guard !text.isEmpty else { return .notFound(input) }

        let lowered = text.lowercased()
        if ["this mac", "this pc", "computer", String(localized: "This Mac").lowercased()].contains(lowered) { return .location(.thisMac) }
        if ["trash", "recycle bin", String(localized: "Trash").lowercased()].contains(lowered) { return .location(.trash) }
        if lowered == "bin" {
            let hasLocalBin = base.map { check($0.appendingPathComponent("bin").path).exists } ?? false
            if !hasLocalBin { return .location(.trash) }
        }

        if let url = URL(string: text), let scheme = url.scheme?.lowercased(), scheme.count > 1 {
            if scheme == "file" {
                text = url.path
            } else if ["http", "https", "ftp", "smb", "cifs", "afp", "nfs", "webdav", "vnc", "mailto"].contains(scheme) {
                return .web(url)
            }
        }

        var path = text
        if path == "~" {
            path = FileManager.default.realHomeDirectory.pathKey
        } else if path.hasPrefix("~/") {
            path = FileManager.default.realHomeDirectory.pathKey + String(path.dropFirst(1))
        }
        if !path.hasPrefix("/") {
            guard let base else { return .notFound(input) }
            path = base.appendingPathComponent(path).path
        }
        path = (path as NSString).standardizingPath

        let result = check(path)
        if result.exists {
            let rawURL = URL(fileURLWithPath: path, isDirectory: result.isDirectory)
            let canonical = (try? rawURL.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath
            let resolvedPath = (canonical?.caseInsensitiveCompare(path) == .orderedSame) ? canonical! : path
            let url = URL(fileURLWithPath: resolvedPath, isDirectory: result.isDirectory)
            if !result.isDirectory,
               (try? url.resourceValues(forKeys: [.isAliasFileKey]))?.isAliasFile == true,
               let resolved = try? URL(resolvingAliasFileAt: url, options: [.withoutUI, .withoutMounting]),
               let vals = try? resolved.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
               vals.isDirectory == true, vals.isPackage != true {
                return .location(.folder(resolved.normalizedFolder))
            }
            if !result.isDirectory, ArchiveService.isSupportedArchive(url) {
                return .location(.archive(url: url, innerPath: ""))
            }
            return result.isDirectory ? .location(.folder(url.normalizedFolder)) : .file(url)
        }

        // Round-trip `.archive` editable paths such as `/path/to/archive.zip/sub/dir`.
        var cursor = URL(fileURLWithPath: path)
        var trailing: [String] = []
        while cursor.path != "/" {
            let parent = cursor.deletingLastPathComponent()
            trailing.insert(cursor.lastPathComponent, at: 0)
            if ArchiveService.isSupportedArchive(parent) {
                let archiveResult = check(parent.path)
                if archiveResult.exists && !archiveResult.isDirectory {
                    let canonical = (try? parent.resourceValues(forKeys: [.canonicalPathKey]))?.canonicalPath
                    let resolvedArchivePath = (canonical?.caseInsensitiveCompare(parent.path) == .orderedSame) ? canonical! : parent.path
                    let archiveURL = URL(fileURLWithPath: resolvedArchivePath)
                    return .location(.archive(url: archiveURL, innerPath: trailing.joined(separator: "/")))
                }
            }
            cursor = parent
        }

        return .notFound(input)
    }
}
