import XCTest
@testable import Arbor

final class NameGeneratorTests: XCTestCase {
    func testNewFolderNamesCountFromTwo() {
        var existing: Set<String> = []
        XCTAssertEqual(NameGenerator.uniqueName(base: "New folder", ext: nil) { existing.contains($0) }, "New folder")
        existing = ["New folder"]
        XCTAssertEqual(NameGenerator.uniqueName(base: "New folder", ext: nil) { existing.contains($0) }, "New folder (2)")
        existing = ["New folder", "New folder (2)"]
        XCTAssertEqual(NameGenerator.uniqueName(base: "New folder", ext: nil) { existing.contains($0) }, "New folder (3)")
    }

    func testCopyNamesFollowExplorer() {
        var existing: Set<String> = ["report.txt"]
        XCTAssertEqual(NameGenerator.copyName(for: "report.txt", isFolder: false) { existing.contains($0) }, "report - Copy.txt")
        existing.insert("report - Copy.txt")
        XCTAssertEqual(NameGenerator.copyName(for: "report.txt", isFolder: false) { existing.contains($0) }, "report - Copy (2).txt")
        XCTAssertEqual(NameGenerator.copyName(for: "my.folder", isFolder: true) { _ in false }, "my.folder - Copy")
    }

    func testDotfilesHaveNoExtension() {
        XCTAssertEqual(NameGenerator.split(".gitignore", isFolder: false).ext, nil)
        XCTAssertEqual(NameGenerator.split("archive.tar.gz", isFolder: false).ext, "gz")
    }

    func testBatchNamesKeepEachExtension() {
        let names = NameGenerator.batchNames(base: "Holiday", originals: [("a.jpg", false), ("b.png", false), ("c", true)])
        XCTAssertEqual(names, ["Holiday (1).jpg", "Holiday (2).png", "Holiday (3)"])
    }

    func testValidation() {
        XCTAssertNotNil(NameGenerator.validate("   "))
        XCTAssertNotNil(NameGenerator.validate("a/b"))
        XCTAssertNotNil(NameGenerator.validate("a:b"))
        XCTAssertNil(NameGenerator.validate("Quarterly report.docx"))
    }
}

final class NavigationHistoryTests: XCTestCase {
    private let a = Location.folder(URL(fileURLWithPath: "/a", isDirectory: true))
    private let b = Location.folder(URL(fileURLWithPath: "/b", isDirectory: true))
    private let c = Location.folder(URL(fileURLWithPath: "/c", isDirectory: true))

    func testBackAndForward() {
        var history = NavigationHistory(start: a)
        history.visit(b)
        history.visit(c)
        XCTAssertEqual(history.goBack(), b)
        XCTAssertEqual(history.goBack(), a)
        XCTAssertNil(history.goBack())
        XCTAssertEqual(history.goForward(steps: 2), c)
    }

    func testVisitingClearsForward() {
        var history = NavigationHistory(start: a)
        history.visit(b)
        history.goBack()
        history.visit(c)
        XCTAssertFalse(history.canGoForward)
        XCTAssertEqual(history.backStack, [a])
    }

    func testVisitingSameLocationIsIgnored() {
        var history = NavigationHistory(start: a)
        history.visit(a)
        XCTAssertFalse(history.canGoBack)
    }
}

final class FormatTests: XCTestCase {
    func testDetailsColumnRoundsUpToKilobytes() {
        XCTAssertEqual(Format.kilobytes(0), "0 KB")
        XCTAssertEqual(Format.kilobytes(1), "1 KB")
        XCTAssertEqual(Format.kilobytes(1024), "1 KB")
        XCTAssertEqual(Format.kilobytes(1025), "2 KB")
        XCTAssertEqual(Format.kilobytes(5_000_000), "4,883 KB")
        XCTAssertEqual(Format.kilobytes(nil), "")
    }

    func testStatusBarSizes() {
        XCTAssertEqual(Format.bytes(500), "500 bytes")
        XCTAssertEqual(Format.bytes(1536), "1.50 KB")
        XCTAssertEqual(Format.bytes(10 * 1024 * 1024), "10.0 MB")
        XCTAssertEqual(Format.bytes(200 * 1024 * 1024 * 1024), "200 GB")
    }
}

final class SortingTests: XCTestCase {
    private func item(_ name: String, folder: Bool = false, size: Int64? = nil) -> FileItem {
        FileItem(url: URL(fileURLWithPath: "/tmp/\(name)"), name: name, isDirectory: folder, isPackage: false,
                 isSymbolicLink: false, isAlias: false, isHidden: false, size: size, modified: nil, created: nil,
                 kind: folder ? "File folder" : "File", contentType: nil, linkedFolderURL: nil)
    }

    func testFoldersFirstAndNaturalOrder() {
        let items = [item("file10.txt"), item("Zeta", folder: true), item("file2.txt"), item("alpha", folder: true)]
        let sorted = items.sorted(by: SortOrder(key: .name, ascending: true)).map(\.name)
        XCTAssertEqual(sorted, ["alpha", "Zeta", "file2.txt", "file10.txt"])
    }

    func testDescendingPutsFoldersLast() {
        let items = [item("a", folder: true), item("b.txt")]
        XCTAssertEqual(items.sorted(by: SortOrder(key: .name, ascending: false)).map(\.name), ["b.txt", "a"])
    }

    func testSizeSort() {
        let items = [item("big", size: 900), item("small", size: 10), item("mid", size: 100)]
        XCTAssertEqual(items.sorted(by: SortOrder(key: .size, ascending: true)).map(\.name), ["small", "mid", "big"])
    }

    func testKnownExtensionsAreHidden() {
        XCTAssertEqual(item("photo.jpg").displayName(showExtensions: false), "photo")
        XCTAssertEqual(item("photo.jpg").displayName(showExtensions: true), "photo.jpg")
        XCTAssertEqual(item("data.zzzunknown").displayName(showExtensions: false), "data.zzzunknown")
    }
}

final class PathResolverTests: XCTestCase {
    private let check: PathResolver.ExistsCheck = { path in
        switch path {
        case "/Users/me", "/Users/me/Documents": return (true, true)
        case "/Users/me/notes.txt": return (true, false)
        default: return (false, false)
        }
    }

    func testResolvesFoldersFilesAndSpecialNames() {
        XCTAssertEqual(PathResolver.resolve("This Mac", relativeTo: nil, check: check), .location(.thisMac))
        XCTAssertEqual(PathResolver.resolve("\"/Users/me/Documents\"", relativeTo: nil, check: check),
                       .location(.folder(URL(fileURLWithPath: "/Users/me/Documents", isDirectory: true))))
        XCTAssertEqual(PathResolver.resolve("Documents", relativeTo: URL(fileURLWithPath: "/Users/me", isDirectory: true), check: check),
                       .location(.folder(URL(fileURLWithPath: "/Users/me/Documents", isDirectory: true))))
        XCTAssertEqual(PathResolver.resolve("/Users/me/notes.txt", relativeTo: nil, check: check),
                       .file(URL(fileURLWithPath: "/Users/me/notes.txt", isDirectory: false)))
        XCTAssertEqual(PathResolver.resolve("/nope", relativeTo: nil, check: check), .notFound("/nope"))
        XCTAssertEqual(PathResolver.resolve("https://example.com", relativeTo: nil, check: check), .web(URL(string: "https://example.com")!))
    }
}

final class URLHelperTests: XCTestCase {
    func testFolderChain() {
        let chain = URL(fileURLWithPath: "/Users/me/a/b").folderChain(below: URL(fileURLWithPath: "/Users/me"))
        XCTAssertEqual(chain.map(\.pathKey), ["/Users/me/a", "/Users/me/a/b"])
        let fromRoot = URL(fileURLWithPath: "/Users").folderChain(below: URL(fileURLWithPath: "/"))
        XCTAssertEqual(fromRoot.map(\.pathKey), ["/Users"])
    }

    func testDescendant() {
        XCTAssertTrue(URL(fileURLWithPath: "/a/b").isDescendant(of: URL(fileURLWithPath: "/a")))
        XCTAssertFalse(URL(fileURLWithPath: "/ab").isDescendant(of: URL(fileURLWithPath: "/a")))
        XCTAssertFalse(URL(fileURLWithPath: "/a").isDescendant(of: URL(fileURLWithPath: "/a")))
    }

    func testFileChangeInverse() {
        let a = URL(fileURLWithPath: "/x/a"), b = URL(fileURLWithPath: "/y/a")
        guard case let .move(from, to)? = FileChange.moved(from: a, to: b).inverse else { return XCTFail() }
        XCTAssertEqual(from, b)
        XCTAssertEqual(to, a)
        guard case let .trash(url)? = FileChange.copied(from: a, to: b).inverse else { return XCTFail() }
        XCTAssertEqual(url, b)
        XCTAssertNil(FileChange.trashed(original: a, trashURL: nil).inverse)
    }
}

final class FolderOptionsTests: XCTestCase {
    func testExplorerDefaults() {
        XCTAssertFalse(FolderOption.showExtensions.defaultValue, "known extensions are hidden by default")
        XCTAssertFalse(FolderOption.showHidden.defaultValue)
        XCTAssertTrue(FolderOption.hideProtectedSystemFiles.defaultValue)
        XCTAssertTrue(FolderOption.showStatusBar.defaultValue)
        XCTAssertFalse(FolderOption.singleClickToOpen.defaultValue)
        XCTAssertTrue(FolderOption.searchSystemDirectories.defaultValue)
        XCTAssertFalse(FolderOption.searchFileContents.defaultValue)
        XCTAssertFalse(FolderOption.showDetailsPane.defaultValue)
        XCTAssertFalse(FolderOption.showDetailsPane.postsChange)
    }

    func testEveryDialogOptionBelongsToOneTab() {
        let tabs = FolderOption.generalTab + FolderOption.viewTab + FolderOption.searchTab
        XCTAssertEqual(tabs.count, Set(tabs).count)
    }

    func testSingleClickUnderlineAndCheckBoxRules() {
        var display = DisplayOptions()
        XCTAssertFalse(display.underlines(hovered: true), "double-click mode never underlines")
        display.singleClickToOpen = true
        XCTAssertTrue(display.underlines(hovered: true))
        XCTAssertFalse(display.underlines(hovered: false))
        display.underlineOnlyOnHover = false
        XCTAssertTrue(display.underlines(hovered: false))

        XCTAssertFalse(display.showsCheckBox(selected: true, hovered: true))
        display.checkBoxes = true
        XCTAssertTrue(display.showsCheckBox(selected: true, hovered: false))
        XCTAssertTrue(display.showsCheckBox(selected: false, hovered: true))
        XCTAssertFalse(display.showsCheckBox(selected: false, hovered: false))
    }

    func testProtectedFiles() {
        XCTAssertTrue(ProtectedFiles.isProtected(URL(fileURLWithPath: "/tmp/x/.DS_Store")))
        XCTAssertTrue(ProtectedFiles.isProtected(URL(fileURLWithPath: "/tmp/x/._photo.jpg")))
        XCTAssertTrue(ProtectedFiles.isProtected(URL(fileURLWithPath: "/usr")))
        XCTAssertFalse(ProtectedFiles.isProtected(URL(fileURLWithPath: "/Users")))
        XCTAssertFalse(ProtectedFiles.isProtected(URL(fileURLWithPath: "/Users/me/usr")))
        XCTAssertFalse(ProtectedFiles.isProtected(URL(fileURLWithPath: "/tmp/x/.gitignore")))
    }
}

final class SearchServiceTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("ArborSearch-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("inner"), withIntermediateDirectories: true)
        try "the quarterly budget".write(to: root.appendingPathComponent("notes.txt"), atomically: true, encoding: .utf8)
        try "nothing here".write(to: root.appendingPathComponent("inner/other.txt"), atomically: true, encoding: .utf8)
        try "x".write(to: root.appendingPathComponent("inner/secretplan.txt"), atomically: true, encoding: .utf8)
        let zip = Process()
        zip.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zip.currentDirectoryURL = root
        zip.arguments = ["-q", "bundle.zip", "inner/secretplan.txt"]
        try zip.run()
        zip.waitUntilExit()
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func names(_ query: String, contents: Bool = false, zips: Bool = false) async -> Set<String> {
        let options = SearchOptions(showHidden: false, hideProtected: true, includeSystemDirectories: true, includeCompressedFiles: zips, searchContents: contents)
        var found = Set<String>()
        for await batch in SearchService.search(root: root, query: query, options: options) {
            batch.forEach { found.insert($0.name) }
        }
        return found
    }

    func testNameSearchIgnoresContentsByDefault() async {
        let found = await names("budget")
        XCTAssertEqual(found, [])
    }

    func testContentSearch() async {
        let found = await names("BUDGET", contents: true)
        XCTAssertEqual(found, ["notes.txt"])
    }

    func testZipEntriesMatchTheArchive() async {
        let withoutZips = await names("secretplan")
        XCTAssertEqual(withoutZips, ["secretplan.txt"])
        let withZips = await names("secretplan", zips: true)
        XCTAssertEqual(withZips, ["secretplan.txt", "bundle.zip"])
    }

    func testWildcards() async {
        let found = await names("*.zip")
        XCTAssertEqual(found, ["bundle.zip"])
    }

    func testSpotlightQueryFormatting() {
        XCTAssertNil(SearchService.spotlightQuery(for: "   ", searchContents: false))
        XCTAssertEqual(
            SearchService.spotlightQuery(for: "report", searchContents: false),
            "kMDItemFSName == '*report*'cd"
        )
        XCTAssertEqual(
            SearchService.spotlightQuery(for: "report", searchContents: true),
            "(kMDItemFSName == '*report*'cd || kMDItemTextContent == '*report*'cd)"
        )
        XCTAssertEqual(
            SearchService.spotlightQuery(for: "*.pdf", searchContents: true),
            "kMDItemFSName == '*.pdf'cd"
        )
        XCTAssertEqual(
            SearchService.spotlightQuery(for: "it's", searchContents: false),
            "kMDItemFSName == '*it\\'s*'cd"
        )
        XCTAssertFalse(SearchService.isSpotlightIndexed(root))
    }
}

final class FolderMergeTests: XCTestCase {
    private var root: URL!
    private var trashedURLs: [URL] = []
    private let fm = FileManager.default

    override func setUpWithError() throws {
        root = fm.temporaryDirectory.appendingPathComponent("ArborMerge-\(UUID().uuidString)", isDirectory: true)
        // src/Photos/{a.jpg, same.jpg, Trip/x.jpg}   dst/Photos/{same.jpg, b.jpg, Trip/y.jpg}
        for path in ["src/Photos/Trip", "dst/Photos/Trip"] {
            try fm.createDirectory(at: root.appendingPathComponent(path), withIntermediateDirectories: true)
        }
        for (path, text) in [("src/Photos/a.jpg", "a"), ("src/Photos/same.jpg", "new"), ("src/Photos/Trip/x.jpg", "x"),
                             ("dst/Photos/same.jpg", "old"), ("dst/Photos/b.jpg", "b"), ("dst/Photos/Trip/y.jpg", "y")] {
            try text.write(to: root.appendingPathComponent(path), atomically: true, encoding: .utf8)
        }
    }

    override func tearDownWithError() throws {
        try? fm.removeItem(at: root)
        for trashed in trashedURLs {
            try? fm.removeItem(at: trashed)
        }
        trashedURLs = []
    }

    private func url(_ path: String) -> URL { root.appendingPathComponent(path) }
    private func read(_ path: String) -> String? { try? String(contentsOf: url(path), encoding: .utf8) }

    private func planner(file: TransferPlanner.FileChoice, folder: TransferPlanner.FolderChoice, asked: UnsafeMutablePointer<[String]>? = nil) -> TransferPlanner {
        TransferPlanner(
            askAboutFile: { conflict in asked?.pointee.append("file:\(conflict.name)"); return (file, false) },
            askAboutFolder: { conflict in asked?.pointee.append("folder:\(conflict.name)"); return (folder, false) }
        )
    }

    /// Applies the ops like FileOperationService does and returns the changes (for undo).
    private func apply(_ ops: [FileOp]) throws -> [FileChange] {
        let engine = FileOpEngine(fileManager: fm)
        let changes = try ops.compactMap { try engine.apply($0) }
        for change in changes {
            if case let .trashed(_, trashURL) = change, let trashURL {
                trashedURLs.append(trashURL)
            }
        }
        return changes
    }

    private func undo(_ changes: [FileChange]) throws {
        _ = try apply(changes.reversed().compactMap(\.inverse))
    }

    func testCopyMergeAsksOnlyAboutClashingFiles() throws {
        var asked: [String] = []
        let result = withUnsafeMutablePointer(to: &asked) { pointer in
            planner(file: .replace, folder: .merge, asked: pointer).plan(sources: [url("src/Photos")], into: url("dst"), move: false)
        }
        let changes = try apply(try result.get())
        XCTAssertEqual(asked, ["folder:Photos", "file:same.jpg"], "Trip merges silently; only same.jpg clashes")
        XCTAssertEqual(read("dst/Photos/a.jpg"), "a")
        XCTAssertEqual(read("dst/Photos/b.jpg"), "b", "merge keeps files only in the destination")
        XCTAssertEqual(read("dst/Photos/same.jpg"), "new")
        XCTAssertEqual(read("dst/Photos/Trip/x.jpg"), "x")
        XCTAssertEqual(read("dst/Photos/Trip/y.jpg"), "y")
        XCTAssertEqual(read("src/Photos/a.jpg"), "a", "copy leaves the source alone")

        try undo(changes)
        XCTAssertNil(read("dst/Photos/a.jpg"))
        XCTAssertNil(read("dst/Photos/Trip/x.jpg"))
        XCTAssertEqual(read("dst/Photos/same.jpg"), "old", "undo brings the replaced file back from the Trash")
    }

    func testMoveMergeRemovesTheEmptiedSourceAndUndoes() throws {
        let ops = try planner(file: .keepBoth, folder: .merge).plan(sources: [url("src/Photos")], into: url("dst"), move: true).get()
        let changes = try apply(ops)
        XCTAssertFalse(fm.fileExists(atPath: url("src/Photos").path), "the emptied source folder is removed")
        XCTAssertEqual(read("dst/Photos/same.jpg"), "old")
        XCTAssertEqual(read("dst/Photos/same (2).jpg"), "new")
        XCTAssertEqual(read("dst/Photos/Trip/x.jpg"), "x")

        try undo(changes)
        XCTAssertEqual(read("src/Photos/a.jpg"), "a")
        XCTAssertEqual(read("src/Photos/same.jpg"), "new")
        XCTAssertEqual(read("src/Photos/Trip/x.jpg"), "x")
        XCTAssertNil(read("dst/Photos/a.jpg"))
        XCTAssertNil(read("dst/Photos/same (2).jpg"))
        XCTAssertEqual(read("dst/Photos/same.jpg"), "old")
    }

    func testSkippedFileKeepsSourceFolderOnMove() throws {
        let ops = try planner(file: .skip, folder: .merge).plan(sources: [url("src/Photos")], into: url("dst"), move: true).get()
        _ = try apply(ops)
        XCTAssertEqual(read("src/Photos/same.jpg"), "new", "a skipped file stays behind")
        XCTAssertTrue(fm.fileExists(atPath: url("src/Photos").path), "so its folder isn't removed")
        XCTAssertEqual(read("dst/Photos/same.jpg"), "old")
    }

    func testFolderKeepBothAndSkip() throws {
        _ = try apply(try planner(file: .replace, folder: .keepBoth).plan(sources: [url("src/Photos")], into: url("dst"), move: false).get())
        XCTAssertEqual(read("dst/Photos (2)/same.jpg"), "new")
        XCTAssertEqual(read("dst/Photos/same.jpg"), "old")

        let skipped = try planner(file: .replace, folder: .skip).plan(sources: [url("src/Photos")], into: url("dst"), move: false).get()
        XCTAssertTrue(skipped.isEmpty)
    }

    func testCancelAndIntoItself() {
        XCTAssertEqual(planner(file: .replace, folder: .cancel).plan(sources: [url("src/Photos")], into: url("dst"), move: false), .failure(.cancelled))
        XCTAssertEqual(planner(file: .replace, folder: .merge).plan(sources: [url("src")], into: url("src/Photos"), move: true), .failure(.intoItself(name: "src")))
    }
}

final class GroupingTests: XCTestCase {
    private func item(_ name: String, folder: Bool = false, size: Int64? = nil, modified: Date? = nil, kind: String = "File") -> FileItem {
        FileItem(url: URL(fileURLWithPath: "/tmp/\(name)"), name: name, isDirectory: folder, isPackage: false,
                 isSymbolicLink: false, isAlias: false, isHidden: false, size: folder ? nil : size, modified: modified, created: nil,
                 kind: folder ? "File folder" : kind, contentType: nil, linkedFolderURL: nil)
    }

    func testNameRanges() {
        let groups = FileGrouping.groups([item("apple"), item("2024"), item("zebra"), item("Kiwi"), item("日本")], by: .name)
        XCTAssertEqual(groups.map(\.title), ["0 – 9", "A – H", "I – P", "Q – Z", "Other"])
    }

    func testSizeBucketsBiggestFirstAndFoldersLast() {
        let groups = FileGrouping.groups([item("a", size: 0), item("b", size: 5_000), item("c", size: 5_000_000_000), item("d", folder: true)], by: .size)
        XCTAssertEqual(groups.map(\.title), ["Gigantic (> 4 GB)", "Tiny (0 – 16 KB)", "Empty (0 KB)", "Unspecified"])
    }

    func testDateBucketsNewestFirst() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 12))!  // a Friday
        let day: (Int) -> Date = { calendar.date(byAdding: .day, value: -$0, to: now)! }
        let items = [item("old", modified: day(400)), item("today", modified: day(0)), item("yesterday", modified: day(1)), item("none")]
        let groups = FileGrouping.groups(items, by: .dateModified, now: now, calendar: calendar)
        XCTAssertEqual(groups.map(\.title), ["Today", "Yesterday", "A long time ago", "Unspecified"])
    }

    func testGroupsKeepSortOrderAndTypeGroupsPutFoldersFirst() {
        let items = [item("b.txt", kind: "Text"), item("Docs", folder: true), item("a.txt", kind: "Text"), item("x.pdf", kind: "PDF")]
        let groups = FileGrouping.groups(items, by: .type)
        XCTAssertEqual(groups.map(\.title), ["File folder", "PDF", "Text"])
        XCTAssertEqual(groups[2].items.map(\.name), ["b.txt", "a.txt"], "grouping doesn't re-sort")
    }

    func testOldViewSettingsStillDecode() {
        XCTAssertEqual(FolderViewSettings(encoded: "details|name|1")?.groupBy, GroupKey.none)
        let settings = FolderViewSettings(viewMode: .content, sort: SortOrder(key: .size, ascending: false), groupBy: .type)
        XCTAssertEqual(FolderViewSettings(encoded: settings.encoded), settings)
    }
}

final class NetworkLocationTests: XCTestCase {
    func testServerAddresses() {
        XCTAssertEqual(NetworkLocations.normalizedURL("\\\\nas\\Share\\Photos")?.absoluteString, "smb://nas/Share/Photos")
        XCTAssertEqual(NetworkLocations.normalizedURL("nas.local/Share")?.absoluteString, "smb://nas.local/Share")
        XCTAssertEqual(NetworkLocations.normalizedURL("afp://mac.local/Home")?.scheme, "afp")
        XCTAssertEqual(NetworkLocations.normalizedURL("smb://nas/My Files")?.path, "/My Files")
        XCTAssertNil(NetworkLocations.normalizedURL("  "))
        XCTAssertNil(NetworkLocations.normalizedURL("gopher://old"))
        XCTAssertTrue(NetworkLocations.isMountable(URL(string: "smb://nas/a")!))
        XCTAssertFalse(NetworkLocations.isMountable(URL(string: "https://example.com")!))
    }

    func testDisplayName() {
        XCTAssertEqual(NetworkLocation(address: "smb://nas/Share", reconnectAtLaunch: false).displayName, "Share (nas)")
        XCTAssertEqual(NetworkLocation(address: "smb://nas", reconnectAtLaunch: false).displayName, "nas")
    }
}

final class FileClipboardTests: XCTestCase {
    func testCutCopyCancelAndClear() {
        let clipboard = FileClipboard(pasteboard: .withUniqueName())
        let sample = URL(fileURLWithPath: "/tmp/arbor-clipboard-test.txt")
        clipboard.write([sample], cut: true)
        XCTAssertTrue(clipboard.isCut)
        XCTAssertTrue(clipboard.hasFiles)
        XCTAssertEqual(clipboard.cutPaths, [sample.pathKey])

        clipboard.cancelCut()
        XCTAssertFalse(clipboard.isCut)
        XCTAssertTrue(clipboard.cutPaths.isEmpty)

        clipboard.write([sample], cut: true)
        XCTAssertTrue(clipboard.isCut)
        clipboard.clearAfterMove()
        XCTAssertFalse(clipboard.isCut)
        XCTAssertFalse(clipboard.hasFiles)
    }
}

final class ArchiveAndTemplateTests: XCTestCase {
    private var sandbox: URL!

    override func setUpWithError() throws {
        sandbox = FileManager.default.temporaryDirectory
            .appendingPathComponent("arbor-archive-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: sandbox, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: sandbox)
    }

    func testNewItemTemplatesCreation() throws {
        let templates: [NewItemTemplate] = [
            NewItemTemplate(id: "txt", title: "Text", defaultBaseName: "Note", fileExtension: "txt", source: .emptyText, appBundleID: nil),
            NewItemTemplate(id: "rtf", title: "RTF", defaultBaseName: "Rich", fileExtension: "rtf", source: .rtf, appBundleID: nil),
            NewItemTemplate(id: "md", title: "MD", defaultBaseName: "Doc", fileExtension: "md", source: .markdown, appBundleID: nil),
            NewItemTemplate(id: "sh", title: "SH", defaultBaseName: "Run", fileExtension: "sh", source: .shellScript, appBundleID: nil),
            NewItemTemplate(id: "zip", title: "ZIP", defaultBaseName: "Empty", fileExtension: "zip", source: .emptyZip, appBundleID: nil),
            NewItemTemplate(id: "docx", title: "DOCX", defaultBaseName: "Word", fileExtension: "docx", source: .officeDocx, appBundleID: nil),
            NewItemTemplate(id: "xlsx", title: "XLSX", defaultBaseName: "Excel", fileExtension: "xlsx", source: .officeXlsx, appBundleID: nil),
            NewItemTemplate(id: "pptx", title: "PPTX", defaultBaseName: "Slides", fileExtension: "pptx", source: .officePptx, appBundleID: nil),
            NewItemTemplate(id: "odt", title: "ODT", defaultBaseName: "Writer", fileExtension: "odt", source: .odfText, appBundleID: nil),
            NewItemTemplate(id: "ods", title: "ODS", defaultBaseName: "Calc", fileExtension: "ods", source: .odfSpreadsheet, appBundleID: nil),
            NewItemTemplate(id: "odp", title: "ODP", defaultBaseName: "Impress", fileExtension: "odp", source: .odfPresentation, appBundleID: nil),
        ]
        for template in templates {
            let url = try NewItemTemplates.create(template, in: sandbox)
            XCTAssertTrue(FileManager.default.fileExists(atPath: url.path), "Missing created file for \(template.id)")
            XCTAssertEqual(url.pathExtension.lowercased(), template.fileExtension)
        }
        // Verify valid ZIP magic for generated OOXML docx and ODF odt
        let docxData = try Data(contentsOf: sandbox.appendingPathComponent("Word.docx"))
        XCTAssertEqual(docxData.prefix(2), Data([0x50, 0x4B]))
        let odtData = try Data(contentsOf: sandbox.appendingPathComponent("Writer.odt"))
        XCTAssertEqual(odtData.prefix(2), Data([0x50, 0x4B]))
    }

    func testNewItemTemplatesOnlyShowInstalledApps() {
        let bare = NewItemTemplates.availableTemplates(isAppInstalled: { _ in false })
            .filter { if case .userFile = $0.source { return false }; return true }
            .map(\.id)
        XCTAssertEqual(bare, ["txt", "md", "rtf", "sh", "zip"])

        let wordOnly = NewItemTemplates.availableTemplates(isAppInstalled: { $0 == "com.microsoft.Word" })
            .filter { if case .userFile = $0.source { return false }; return true }
            .map(\.id)
        XCTAssertEqual(wordOnly, ["docx", "txt", "md", "rtf", "sh", "zip"])

        let libre = NewItemTemplates.availableTemplates(isAppInstalled: { $0 == "org.libreoffice.script" })
            .filter { if case .userFile = $0.source { return false }; return true }
            .map(\.id)
        XCTAssertEqual(libre, ["odt", "ods", "odp", "txt", "md", "rtf", "sh", "zip"])
    }

    func testDetailsHitRowOutsideLastColumnIsEmptySpace() {
        let controller = DetailsViewController()
        let scroll = controller.view
        scroll.frame = NSRect(x: 0, y: 0, width: 1200, height: 400)
        scroll.layoutSubtreeIfNeeded()
        let item = FileItem(
            url: sandbox,
            name: "Folder",
            isDirectory: true,
            isPackage: false,
            isSymbolicLink: false,
            isAlias: false,
            isHidden: false,
            size: nil,
            modified: nil,
            created: nil,
            kind: "File folder",
            contentType: .folder,
            linkedFolderURL: nil
        )
        let ctx = PresentationContext(showExtensions: true, cutPaths: [], isSearch: false, viewMode: .details, sort: SortOrder())
        controller.show(items: [item], context: ctx, scrollToTop: true)
        controller.tableView.frame = NSRect(x: 0, y: 0, width: 1200, height: 400)
        controller.tableView.layoutSubtreeIfNeeded()

        let rightEdge = controller.tableView.contentRightEdge
        XCTAssertGreaterThan(rightEdge, 100)
        XCTAssertEqual(controller.tableView.hitRow(at: NSPoint(x: 50, y: 12)), 0)
        XCTAssertEqual(controller.tableView.hitRow(at: NSPoint(x: rightEdge - 2, y: 12)), 0)
        XCTAssertEqual(controller.tableView.hitRow(at: NSPoint(x: rightEdge + 40, y: 12)), -1)
        XCTAssertEqual(controller.tableView.hitRow(at: NSPoint(x: 50, y: 200)), -1)
    }

    func testArchiveCompressListAndExtractZipAndTarGz() async throws {
        let srcDir = sandbox.appendingPathComponent("Sample", isDirectory: true)
        let nestedDir = srcDir.appendingPathComponent("Sub", isDirectory: true)
        try FileManager.default.createDirectory(at: nestedDir, withIntermediateDirectories: true)
        try Data("hello world".utf8).write(to: srcDir.appendingPathComponent("readme.txt"))
        try Data("nested data".utf8).write(to: nestedDir.appendingPathComponent("inner.txt"))

        for format in [ArchiveFormat.zip, ArchiveFormat.sevenZip, ArchiveFormat.tarGz] {
            let archive = try ArchiveService.compress([srcDir], format: format, into: sandbox)
            XCTAssertTrue(FileManager.default.fileExists(atPath: archive.path))
            XCTAssertEqual(ArchiveFormat.detect(for: archive), format)

            let rootItems = try await ArchiveService.listItems(in: archive, at: "")
            XCTAssertTrue(rootItems.contains { $0.name == "Sample" && $0.isFolder })

            let sampleItems = try await ArchiveService.listItems(in: archive, at: "Sample")
            XCTAssertTrue(sampleItems.contains { $0.name == "readme.txt" && !$0.isFolder })
            XCTAssertTrue(sampleItems.contains { $0.name == "Sub" && $0.isFolder })

            let singleOut = try ArchiveService.extractSingleEntry(archive: archive, innerPath: "Sample/Sub/inner.txt", to: sandbox.appendingPathComponent("single-\(format.rawValue)", isDirectory: true))
            XCTAssertEqual(try String(contentsOf: singleOut, encoding: .utf8), "nested data")

            let extracted = try ArchiveService.extract(archive, to: sandbox.appendingPathComponent("out-\(format.rawValue)", isDirectory: true), createSubfolder: true)
            XCTAssertTrue(FileManager.default.fileExists(atPath: extracted.appendingPathComponent("Sample/readme.txt").path))
        }

        // Test 7-Zip advanced options (custom name, Ultra level, LZMA2, metadata exclusion)
        let advOptions = ArchiveCompressionOptions(
            archiveName: "CustomUltra.7z",
            destinationFolder: sandbox,
            format: .sevenZip,
            level: .ultra,
            method: .lzma2,
            solidArchive: true,
            excludeMacMetadata: true
        )
        let custom7z = try ArchiveService.compress([srcDir], options: advOptions)
        XCTAssertEqual(custom7z.lastPathComponent, "CustomUltra.7z")
        XCTAssertTrue(FileManager.default.fileExists(atPath: custom7z.path))
        let advOut = try ArchiveService.extract(custom7z, to: sandbox.appendingPathComponent("out-ultra", isDirectory: true), createSubfolder: true)
        XCTAssertEqual(try String(contentsOf: advOut.appendingPathComponent("Sample/readme.txt"), encoding: .utf8), "hello world")
    }

    func testSearchQueryParser() {
        let q = ParsedSearchQuery.parse("report kind:pdf ext:pdf tag:Red tag:Work size:>2MB size:<50MB modified:week")
        XCTAssertEqual(q.textQuery, "report")
        XCTAssertEqual(q.kind, .pdf)
        XCTAssertEqual(q.extensions, ["pdf"])
        XCTAssertEqual(q.tags, ["Red", "Work"])
        XCTAssertEqual(q.minSize, 2_000_000)
        XCTAssertEqual(q.maxSize, 50_000_000)
        XCTAssertEqual(q.modified, .week)

        XCTAssertEqual(ParsedSearchQuery.parseByteSize("500KB"), 500_000)
        XCTAssertEqual(ParsedSearchQuery.parseByteSize("1.5GB"), 1_500_000_000)
        XCTAssertNil(ParsedSearchQuery.parseByteSize("invalid"))
    }

    func testFinderTagsRoundTripAndTrashResolver() throws {
        let file = sandbox.appendingPathComponent("tagged.txt")
        try Data("hi".utf8).write(to: file)

        XCTAssertTrue(FinderTags.tags(for: file).isEmpty)
        let tags = [
            FinderTag(name: "Red", color: .red),
            FinderTag(name: "Work", color: .blue),
        ]
        try FinderTags.setTags(tags, for: file)
        let readBack = FinderTags.tags(for: file)
        XCTAssertEqual(readBack, tags)

        let item = try XCTUnwrap(FileItem(url: file))
        XCTAssertEqual(item.tags, tags)
        XCTAssertTrue(ParsedSearchQuery.parse("tag:red tag:work").matchesFilters(item))
        XCTAssertFalse(ParsedSearchQuery.parse("tag:green").matchesFilters(item))

        try FinderTags.setTags([], for: file)
        XCTAssertTrue(FinderTags.tags(for: file).isEmpty)

        XCTAssertEqual(PathResolver.resolve("Trash", relativeTo: nil), .location(.trash))
        XCTAssertEqual(PathResolver.resolve("Recycle Bin", relativeTo: nil), .location(.trash))
    }

    func testAll20LanguagesBundled() {
        let concreteLanguages = AppLanguage.allCases.filter { $0 != .system }
        XCTAssertEqual(concreteLanguages.count, 20)
        let appBundle = Bundle(for: AppDelegate.self)
        for lang in concreteLanguages where lang != .en {
            let path = appBundle.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: lang.rawValue)
            XCTAssertNotNil(path, "Missing Localizable.strings for \(lang.rawValue)")
        }
    }
}

final class WindowLayoutTests: XCTestCase {
    @MainActor
    func testWindowShrinksAndIgnoresLongAddressOrSearchText() throws {
        let controller = BrowserWindowController(location: .home)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        window.setFrame(NSRect(x: 100, y: 100, width: 1180, height: 720), display: true)
        window.layoutIfNeeded()

        // 1. Window should be able to shrink down to its minSize (640x400)
        window.setFrame(NSRect(x: 100, y: 100, width: 640, height: 400), display: true)
        window.layoutIfNeeded()
        XCTAssertEqual(window.frame.width, 640, accuracy: 2, "Window min width inflated to \(window.frame.width), contentMinSize=\(window.contentMinSize)")

        // 2. Long path/search strings must never push the window wider
        window.setFrame(NSRect(x: 100, y: 100, width: 800, height: 500), display: true)
        window.layoutIfNeeded()
        let longText = String(repeating: "very-long-segment-", count: 20)
        controller.browser.addressBar.beginEditing()
        controller.browser.addressBar.pathField.stringValue = "/" + longText
        controller.browser.addressBar.searchField.stringValue = longText
        window.layoutIfNeeded()
        XCTAssertEqual(window.frame.width, 800, accuracy: 2, "Long path/search pushed window to \(window.frame.width)")

        // 3. Moving split divider and resizing repeatedly must not grow window width
        let splitView = controller.browser.children.compactMap { $0 as? NSSplitViewController }.first?.splitView
        for pos in [200.0, 320.0, 480.0, 230.0] {
            splitView?.setPosition(pos, ofDividerAt: 0)
            window.setFrame(NSRect(x: 100, y: 100, width: 760, height: 480), display: true)
            window.layoutIfNeeded()
            XCTAssertEqual(window.frame.width, 760, accuracy: 2, "Split divider pos \(pos) pushed window to \(window.frame.width)")
        }

        // 4. Details columns must have finite maxWidth
        let details = controller.browser.detailsController
        _ = details.view
        for col in details.tableView.tableColumns {
            XCTAssertLessThanOrEqual(col.maxWidth, 1200, "Column \(col.identifier.rawValue) has unbounded maxWidth \(col.maxWidth)")
        }

        window.close()
    }

    @MainActor
    func testLongContentHostMessageDoesNotExpandWindow() throws {
        let controller = BrowserWindowController(location: .home)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        window.setFrame(NSRect(x: 100, y: 100, width: 900, height: 500), display: true)
        window.layoutIfNeeded()

        let messages = [
            "You don't currently have permission to access this folder.\n\nTo open it, give Arbor access in System Settings › Privacy & Security › Files and Folders (or Full Disk Access).",
            "你当前没有权限访问此文件夹。\n\n要打开它，请在“系统设置 › 隐私与安全性 › 文件与文件夹”（或“完全磁盘访问权限”）中授予 Arbor 权限。",
        ]
        for message in messages {
            controller.browser.contentHost.setMessage(message)
            window.layoutIfNeeded()
            XCTAssertEqual(window.frame.width, 900, accuracy: 2, "Content message expanded window to \(window.frame.width)")
        }

        controller.browser.setSidePane(.preview)
        window.layoutIfNeeded()
        XCTAssertEqual(window.frame.width, 900, accuracy: 2, "Preview pane expanded window to \(window.frame.width)")

        controller.browser.setSidePane(.details)
        window.layoutIfNeeded()
        XCTAssertEqual(window.frame.width, 900, accuracy: 2, "Details pane expanded window to \(window.frame.width)")

        controller.browser.setSidePane(.none)
        window.close()
    }
}

final class SecurityAndCoreRegressionTests: XCTestCase {
    func testArchiveURLPathKeysAreDistinct() {
        let archive = URL(fileURLWithPath: "/tmp/demo.zip")
        let a = ArchiveService.entryURL(archive: archive, innerPath: "a.txt", isDirectory: false)
        let b = ArchiveService.entryURL(archive: archive, innerPath: "b.txt", isDirectory: false)
        XCTAssertNotEqual(a.pathKey, "")
        XCTAssertNotEqual(a.pathKey, b.pathKey)
        XCTAssertFalse(a.isSameItem(as: b))
    }

    func testParseByteSizeRejectsInfinityAndOverflow() {
        XCTAssertNil(ParsedSearchQuery.parseByteSize("inf"))
        XCTAssertNil(ParsedSearchQuery.parseByteSize("1e20"))
        XCTAssertNil(ParsedSearchQuery.parseByteSize("99999999999GB"))
        XCTAssertEqual(ParsedSearchQuery.parseByteSize("1.5GB"), 1_500_000_000)
    }

    func testArchiveServiceRejectsZipSlipAndInvalidArchiveName() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-sec-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let sample = temp.appendingPathComponent("hello.txt")
        try Data("ok".utf8).write(to: sample)

        XCTAssertFalse(ArchiveService.isSafeArchiveEntryPath("../evil.txt"))
        XCTAssertFalse(ArchiveService.isSafeArchiveEntryPath("a/../../evil.txt"))
        XCTAssertFalse(ArchiveService.isSafeArchiveEntryPath("/etc/passwd"))
        XCTAssertFalse(ArchiveService.isSafeArchiveEntryPath("-flag"))

        let badOptions = ArchiveCompressionOptions(archiveName: "../escape.zip", destinationFolder: temp, format: .zip)
        XCTAssertThrowsError(try ArchiveService.compress([sample], options: badOptions))

        let dashFile = temp.appendingPathComponent("-T")
        try Data("dash".utf8).write(to: dashFile)
        let zipOut = try ArchiveService.compress([dashFile, sample], format: .zip, into: temp)
        XCTAssertTrue(fm.fileExists(atPath: zipOut.path))
    }

    func testRemoveEmptyFolderRefusesNonEmptyDirectory() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-rmdir-test-\(UUID().uuidString)", isDirectory: true)
        let child = temp.appendingPathComponent("keep.txt")
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        try Data("keep".utf8).write(to: child)
        defer { try? fm.removeItem(at: temp) }

        let engine = FileOpEngine(fileManager: fm)
        XCTAssertNil(try engine.apply(.removeEmptyFolder(temp)))
        XCTAssertTrue(fm.fileExists(atPath: child.path))
    }

    func testPathResolverLocalBinAndPackagesAndTilde() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-path-test-\(UUID().uuidString)", isDirectory: true)
        let localBin = temp.appendingPathComponent("bin", isDirectory: true)
        try fm.createDirectory(at: localBin, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        XCTAssertEqual(PathResolver.resolve("bin", relativeTo: temp), .location(.folder(localBin.normalizedFolder)))
        XCTAssertEqual(PathResolver.resolve("~", relativeTo: nil), .location(.folder(fm.realHomeDirectory.normalizedFolder)))

        let appCheck: PathResolver.ExistsCheck = { path in
            if path == "/Applications/Test.app" { return (true, false) }
            return (false, false)
        }
        XCTAssertEqual(PathResolver.resolve("/Applications/Test.app", relativeTo: nil, check: appCheck),
                       .file(URL(fileURLWithPath: "/Applications/Test.app", isDirectory: false)))
    }

    func testFinderTagsDoNotFollowSymlinks() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-tag-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let target = temp.appendingPathComponent("target.txt")
        let link = temp.appendingPathComponent("link.txt")
        try Data("hello".utf8).write(to: target)
        try fm.createSymbolicLink(at: link, withDestinationURL: target)

        try FinderTags.setTags([FinderTag(name: "Red", color: .red)], for: link)
        XCTAssertTrue(FinderTags.tags(for: target).isEmpty)
        XCTAssertEqual(FinderTags.tags(for: link).map(\.name), ["Red"])
    }

    func testPreferencesGroupByAndUnmountedFavorites() {
        let store = FolderViewStore.shared
        let prefs = Preferences.shared
        let savedDefault = prefs.defaultViewSettings
        let savedFavs = prefs.storedFavoriteFiles
        defer {
            prefs.defaultViewSettings = savedDefault
            prefs.storedFavoriteFiles = savedFavs
        }

        let custom = FolderViewSettings(viewMode: .largeIcons, sort: SortOrder(key: .size, ascending: false), groupBy: .type)
        store.applyToAllFolders(custom)
        XCTAssertEqual(prefs.defaultViewSettings.groupBy, .type)

        let missing = URL(fileURLWithPath: "/Volumes/UnmountedDrive/secret.txt")
        prefs.storedFavoriteFiles = [missing]
        XCTAssertTrue(prefs.isFavorite(missing))
        let other = URL(fileURLWithPath: "/tmp")
        prefs.toggleFavorite(other)
        XCTAssertTrue(prefs.storedFavoriteFiles.contains(where: { $0.isSameItem(as: missing) }))
    }
}

final class Batch1CRegressionTests: XCTestCase {
    func testThumbnailProviderKeysAndInvalidation() {
        let provider = ThumbnailProvider()
        let url = URL(fileURLWithPath: "/tmp/photo.png")
        let t1 = Date(timeIntervalSinceReferenceDate: 100)
        let t2 = Date(timeIntervalSinceReferenceDate: 200)
        let img1 = NSImage(size: NSSize(width: 10, height: 10))
        let img2 = NSImage(size: NSSize(width: 12, height: 12))

        provider.store(img1, for: url, size: 96, scale: 2, modified: t1)
        provider.store(img2, for: url, size: 96, scale: 2, modified: t2)

        XCTAssertTrue(provider.cachedThumbnail(for: url, size: 96, scale: 2, modified: t1) === img1)
        XCTAssertTrue(provider.cachedThumbnail(for: url, size: 96, scale: 2, modified: t2) === img2)
        XCTAssertNil(provider.cachedThumbnail(for: url, size: 96, scale: 1, modified: t1))

        let archiveEntry = FileItem(
            url: ArchiveService.entryURL(archive: URL(fileURLWithPath: "/tmp/demo.zip"), innerPath: "pic.png", isDirectory: false),
            name: "pic.png",
            isDirectory: false,
            isPackage: false,
            isSymbolicLink: false,
            isAlias: false,
            isHidden: false,
            size: 100,
            modified: nil,
            created: nil,
            kind: "PNG image",
            contentType: .png,
            linkedFolderURL: nil
        )
        XCTAssertFalse(ThumbnailProvider.wantsThumbnail(archiveEntry))

        provider.invalidate(urls: [url])
        XCTAssertNil(provider.cachedThumbnail(for: url, size: 96, scale: 2, modified: t1))
        XCTAssertNil(provider.cachedThumbnail(for: url, size: 96, scale: 2, modified: t2))

        provider.store(img1, for: url, size: 96, scale: 2, modified: t1)
        provider.invalidateAll()
        XCTAssertNil(provider.cachedThumbnail(for: url, size: 96, scale: 2, modified: t1))
    }

    @MainActor
    func testDetailsControllersHaveIndependentHeaderMenuUpdaters() throws {
        let first = DetailsViewController()
        let second = DetailsViewController()
        _ = first.view
        _ = second.view

        let firstMenu = try XCTUnwrap(first.tableView.headerView?.menu)
        let secondMenu = try XCTUnwrap(second.tableView.headerView?.menu)

        let typeID = DetailsViewController.Column.type.rawValue
        let firstCol = try XCTUnwrap(first.tableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(typeID)))
        let secondCol = try XCTUnwrap(second.tableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(typeID)))
        let prevFirstHidden = firstCol.isHidden
        let prevSecondHidden = secondCol.isHidden
        defer {
            firstCol.isHidden = prevFirstHidden
            secondCol.isHidden = prevSecondHidden
        }

        firstCol.isHidden = true
        secondCol.isHidden = false

        firstMenu.delegate?.menuNeedsUpdate?(firstMenu)
        secondMenu.delegate?.menuNeedsUpdate?(secondMenu)

        let firstItem = try XCTUnwrap(firstMenu.items.first { ($0.representedObject as? String) == typeID })
        let secondItem = try XCTUnwrap(secondMenu.items.first { ($0.representedObject as? String) == typeID })
        XCTAssertEqual(firstItem.state, .off)
        XCTAssertEqual(secondItem.state, .on)
    }

    @MainActor
    func testBrowserWindowControllerDualPaneAndSupplementalTarget() throws {
        let prefs = Preferences.shared
        let savedNav = prefs.showNavigationPane
        defer { prefs.showNavigationPane = savedNav }

        prefs.showNavigationPane = true
        let controller = BrowserWindowController(location: .thisMac)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        controller.toggleDualPane()
        XCTAssertTrue(prefs.showNavigationPane)
        XCTAssertTrue(controller.isDualPaneVisible)

        let target = controller.supplementalTarget(forAction: #selector(BrowserViewController.goUpAction(_:)), sender: nil)
        XCTAssertTrue((target as AnyObject?) === controller.activeBrowser)
    }

    func testFileClipboardClearAfterMovePreservesCopy() {
        let pb = NSPasteboard.withUniqueName()
        let clipboard = FileClipboard(pasteboard: pb)
        let urlA = URL(fileURLWithPath: "/tmp/a.txt")
        let urlB = URL(fileURLWithPath: "/tmp/b.txt")

        clipboard.write([urlA], cut: true)
        XCTAssertTrue(clipboard.isCut)
        clipboard.clearAfterMove()
        XCTAssertFalse(clipboard.isCut)
        XCTAssertFalse(clipboard.hasFiles)

        clipboard.write([urlB], cut: false)
        XCTAssertFalse(clipboard.isCut)
        clipboard.clearAfterMove()
        XCTAssertTrue(clipboard.hasFiles)
        XCTAssertEqual(clipboard.fileURLs.map(\.pathKey), [urlB.pathKey])
    }

    @MainActor
    func testStatusBarSpinnerDoesNotOverlapDetailsButton() {
        let status = StatusBarView(frame: NSRect(x: 0, y: 0, width: 320, height: 26))
        status.update(itemCount: 12345, selectedCount: 6789, selectedSize: 987_654_321)
        status.setBusy(true)
        status.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(status.spinner.frame.maxX, status.detailsButton.frame.minX + 0.5)
    }
}

final class Wave2RegressionTests: XCTestCase {
    func testTransferPlannerPreservesPackageExtensionOnCopyAndKeepBoth() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-pkg-test-\(UUID().uuidString)", isDirectory: true)
        let srcDir = temp.appendingPathComponent("src", isDirectory: true)
        let dstDir = temp.appendingPathComponent("dst", isDirectory: true)
        let appSrc = srcDir.appendingPathComponent("MyApp.app", isDirectory: true)
        let appExisting = dstDir.appendingPathComponent("MyApp.app", isDirectory: true)
        try fm.createDirectory(at: appSrc.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        try fm.createDirectory(at: appExisting.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let planner = TransferPlanner(
            askAboutFile: { _ in (.keepBoth, false) },
            askAboutFolder: { _ in XCTFail("Package should not prompt for folder merge"); return (.keepBoth, false) }
        )

        // Same-folder duplicate preserves .app extension
        let dupOps = try planner.plan(sources: [appSrc], into: srcDir, move: false).get()
        XCTAssertEqual(dupOps, [.copy(appSrc, srcDir.appendingPathComponent("MyApp - Copy.app"))])

        // Keep Both into destination with existing MyApp.app preserves .app extension
        let keepOps = try planner.plan(sources: [appSrc], into: dstDir, move: false).get()
        XCTAssertEqual(keepOps, [.copy(appSrc, dstDir.appendingPathComponent("MyApp (2).app"))])
    }

    func testTransferPlannerIntraBatchReplaceEmitsTrash() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-replace-test-\(UUID().uuidString)", isDirectory: true)
        let dirA = temp.appendingPathComponent("A", isDirectory: true)
        let dirB = temp.appendingPathComponent("B", isDirectory: true)
        let dest = temp.appendingPathComponent("Dest", isDirectory: true)
        try fm.createDirectory(at: dirA, withIntermediateDirectories: true)
        try fm.createDirectory(at: dirB, withIntermediateDirectories: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let fileA = dirA.appendingPathComponent("note.txt")
        let fileB = dirB.appendingPathComponent("note.txt")
        try Data("A".utf8).write(to: fileA)
        try Data("B".utf8).write(to: fileB)

        let planner = TransferPlanner(
            askAboutFile: { _ in (.replace, false) },
            askAboutFolder: { _ in (.skip, false) }
        )
        let ops = try planner.plan(sources: [fileA, fileB], into: dest, move: false).get()
        let destFile = dest.appendingPathComponent("note.txt")
        XCTAssertEqual(ops, [.copy(fileA, destFile), .trash(destFile), .copy(fileB, destFile)])
    }

    func testEmptyZipArchiveListsEmptyWithoutThrowing() async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-emptyzip-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let template = NewItemTemplate(
            id: "zip",
            title: "ZIP",
            defaultBaseName: "Empty",
            fileExtension: "zip",
            source: .emptyZip,
            appBundleID: nil
        )
        let zipURL = try NewItemTemplates.create(template, in: temp)
        let listed = try await ArchiveService.listItems(in: zipURL, at: "")
        XCTAssertTrue(listed.isEmpty)
    }

    func testPathResolverPreservesSymlinks() {
        XCTAssertEqual(
            PathResolver.resolve("/tmp", relativeTo: nil),
            .location(.folder(URL(fileURLWithPath: "/tmp", isDirectory: true).normalizedFolder))
        )
    }

    @MainActor
    func testValidateMenuItemDisablesFileShortcutsWhenEditingText() throws {
        let controller = BrowserWindowController(location: .home)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        let browser = controller.browser
        let tempFile = URL(fileURLWithPath: "/tmp/arbor-dummy-\(UUID().uuidString).txt")
        FileManager.default.createFile(atPath: tempFile.path, contents: Data())
        defer { try? FileManager.default.removeItem(at: tempFile) }

        browser.addressBar.beginEditing()
        window.layoutIfNeeded()
        XCTAssertTrue(window.firstResponder is NSText)

        let trashItem = NSMenuItem(title: "Delete", action: #selector(BrowserViewController.moveToTrash(_:)), keyEquivalent: "\u{8}")
        trashItem.representedObject = nil
        XCTAssertFalse(browser.validateMenuItem(trashItem))

        // Explicit context menu items with representedObject remain enabled as intended
        let contextItem = NSMenuItem(title: "Delete", action: #selector(BrowserViewController.moveToTrash(_:)), keyEquivalent: "")
        contextItem.representedObject = [tempFile]
        XCTAssertTrue(browser.validateMenuItem(contextItem))
    }

    func testFrequentFoldersExcludesICloudDriveAndVolumeRoots() {
        let defaults = UserDefaults.standard
        let saved = defaults.dictionary(forKey: "FrequentFolderCounts")
        defer {
            if let saved {
                defaults.set(saved, forKey: "FrequentFolderCounts")
            } else {
                defaults.removeObject(forKey: "FrequentFolderCounts")
            }
        }

        let fm = FileManager.default
        let iCloud = fm.realHomeDirectory.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        for _ in 0..<4 {
            RecentItems.shared.recordFolderVisit(iCloud)
            RecentItems.shared.recordFolderVisit(URL(fileURLWithPath: "/", isDirectory: true))
        }
        let frequent = Set(RecentItems.shared.frequentFolders().map(\.pathKey))
        XCTAssertFalse(frequent.contains(iCloud.pathKey))
        XCTAssertFalse(frequent.contains("/"))
    }

    func testUnpinningDismissesFrequentFolderAndDefaultIsOff() throws {
        XCTAssertFalse(FolderOption.showFrequentFolders.defaultValue)

        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-freq-test-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        let savedCounts = UserDefaults.standard.dictionary(forKey: "FrequentFolderCounts")
        let savedDismissed = UserDefaults.standard.stringArray(forKey: "DismissedFrequentFolders")
        let savedPins = Preferences.shared.pinnedFolders
        defer {
            RecentItems.shared.unforgetFolder(temp)
            Preferences.shared.pinnedFolders = savedPins
            if let savedCounts { UserDefaults.standard.set(savedCounts, forKey: "FrequentFolderCounts") } else { UserDefaults.standard.removeObject(forKey: "FrequentFolderCounts") }
            if let savedDismissed { UserDefaults.standard.set(savedDismissed, forKey: "DismissedFrequentFolders") } else { UserDefaults.standard.removeObject(forKey: "DismissedFrequentFolders") }
            try? fm.removeItem(at: temp)
        }

        for _ in 0..<4 { RecentItems.shared.recordFolderVisit(temp) }
        XCTAssertTrue(RecentItems.shared.frequentFolders(limit: 50).contains { $0.isSameItem(as: temp) })

        Preferences.shared.pin(temp)
        Preferences.shared.unpin(temp)
        XCTAssertFalse(Preferences.shared.isPinned(temp))
        XCTAssertFalse(RecentItems.shared.frequentFolders(limit: 50).contains { $0.isSameItem(as: temp) })

        RecentItems.shared.unforgetFolder(temp)
        for _ in 0..<4 { RecentItems.shared.recordFolderVisit(temp) }
        XCTAssertTrue(RecentItems.shared.frequentFolders(limit: 50).contains { $0.isSameItem(as: temp) })
    }
}
