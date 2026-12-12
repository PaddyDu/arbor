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
        let prevPreview = Preferences.shared.showPreviewPane
        let prevDetails = Preferences.shared.showDetailsPane
        Preferences.shared.showPreviewPane = false
        Preferences.shared.showDetailsPane = false
        defer {
            Preferences.shared.showPreviewPane = prevPreview
            Preferences.shared.showDetailsPane = prevDetails
        }

        let controller = BrowserWindowController(location: .home)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }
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
        let prefs = Preferences.shared
        let savedPreview = prefs.showPreviewPane
        let savedDetails = prefs.showDetailsPane
        defer {
            prefs.showPreviewPane = savedPreview
            prefs.showDetailsPane = savedDetails
        }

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
        let savedFolderSettings = UserDefaults.standard.object(forKey: "FolderViewSettings")
        defer {
            prefs.defaultViewSettings = savedDefault
            prefs.storedFavoriteFiles = savedFavs
            if let savedFolderSettings {
                UserDefaults.standard.set(savedFolderSettings, forKey: "FolderViewSettings")
            } else {
                UserDefaults.standard.removeObject(forKey: "FolderViewSettings")
            }
            store.reloadFromDefaults()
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
            RecentItems.shared.reloadFromDefaults()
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
        let savedPins = UserDefaults.standard.object(forKey: "PinnedFolders")
        defer {
            if let savedPins {
                UserDefaults.standard.set(savedPins, forKey: "PinnedFolders")
            } else {
                UserDefaults.standard.removeObject(forKey: "PinnedFolders")
            }
            if let savedCounts { UserDefaults.standard.set(savedCounts, forKey: "FrequentFolderCounts") } else { UserDefaults.standard.removeObject(forKey: "FrequentFolderCounts") }
            if let savedDismissed { UserDefaults.standard.set(savedDismissed, forKey: "DismissedFrequentFolders") } else { UserDefaults.standard.removeObject(forKey: "DismissedFrequentFolders") }
            RecentItems.shared.reloadFromDefaults()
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

    @MainActor
    func testCommandDeleteMovesSelectedFileToTrashAndRespectsEditingAndSidebarFocus() throws {
        let fm = FileManager.default
        let suffix = UUID().uuidString
        let temp = fm.realHomeDirectory.appendingPathComponent(".arbor-cmd-delete-\(suffix)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        let sampleName = "sample-\(suffix).txt"
        let sampleFile = temp.appendingPathComponent(sampleName)
        XCTAssertTrue(fm.createFile(atPath: sampleFile.path, contents: Data("hello".utf8)))
        defer {
            let trashURL = TrashService.shared.trashURL
            if let trashed = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) {
                for url in trashed where url.lastPathComponent.contains(suffix) {
                    try? fm.removeItem(at: url)
                }
            }
            try? fm.removeItem(at: temp)
        }

        let controller = BrowserWindowController(location: .folder(temp))
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        let browser = controller.browser
        let loadDeadline = Date().addingTimeInterval(2.0)
        while !browser.items.contains(where: { $0.url.isSameItem(as: sampleFile) }), Date() < loadDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertTrue(browser.items.contains(where: { $0.url.isSameItem(as: sampleFile) }))

        let cmdDelete = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "\u{7f}",
            charactersIgnoringModifiers: "\u{7f}",
            isARepeat: false,
            keyCode: KeyCode.backspace
        ))

        // 1. Nothing selected -> should not handle or delete.
        browser.presenter?.selectNoItems()
        browser.presenter?.focusContent()
        XCTAssertFalse(browser.handleKeyDown(cmdDelete))
        XCTAssertTrue(fm.fileExists(atPath: sampleFile.path))

        // 2. Editing text in the address bar -> let NSText handle ⌘⌫.
        browser.presenter?.select([sampleFile], scroll: false)
        browser.addressBar.beginEditing()
        window.layoutIfNeeded()
        XCTAssertTrue(window.firstResponder is NSText)
        XCTAssertFalse(browser.handleKeyDown(cmdDelete))
        XCTAssertTrue(fm.fileExists(atPath: sampleFile.path))

        // 3. Content focused with file selected -> ⌘⌫ moves file to Trash.
        browser.presenter?.focusContent()
        browser.presenter?.select([sampleFile], scroll: false)
        XCTAssertEqual(browser.presenter?.selectedItems.map(\.url.pathKey), [sampleFile.pathKey])
        XCTAssertTrue(browser.handleKeyDown(cmdDelete))

        let trashDeadline = Date().addingTimeInterval(3.0)
        while fm.fileExists(atPath: sampleFile.path), Date() < trashDeadline {
            RunLoop.main.run(until: Date().addingTimeInterval(0.02))
        }
        XCTAssertFalse(fm.fileExists(atPath: sampleFile.path))

        // 4. Sidebar focused (even with a removable folder selected in sidebar) -> must not delete.
        let outline = browser.navigationPane.outlineView
        for row in 0..<outline.numberOfRows {
            if let node = outline.item(atRow: row) as? TreeNode,
               let url = node.url,
               browser.isRemovable(url) {
                outline.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                window.makeFirstResponder(outline)
                XCTAssertTrue(browser.navigationPane.hasFocus)
                XCTAssertFalse(browser.canPerform(#selector(BrowserViewController.moveToTrash(_:))))
                XCTAssertFalse(browser.handleKeyDown(cmdDelete))
                XCTAssertTrue(fm.fileExists(atPath: url.path))
                break
            }
        }
    }
}

final class Pass3RegressionTests: XCTestCase {
    @MainActor
    func testSidebarInsetColumnFitsViewportWithoutOverflow() throws {
        let controller = BrowserWindowController(location: .home)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        window.setFrame(NSRect(x: 100, y: 100, width: 1000, height: 600), display: true)
        window.layoutIfNeeded()
        defer { window.close() }

        let outline = controller.browser.navigationPane.outlineView
        let scroll = try XCTUnwrap(outline.enclosingScrollView)
        XCTAssertLessThanOrEqual(outline.frame.width, scroll.contentSize.width + 0.5)
        XCTAssertGreaterThan(outline.frame.width, 100)
    }

    func testTransferPlannerMultiSourceFolderCollisionMergesAndSkipsDSStore() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("arbor-multisrc-\(UUID().uuidString)", isDirectory: true)
        let src1 = temp.appendingPathComponent("src1/Photos", isDirectory: true)
        let src2 = temp.appendingPathComponent("src2/Photos", isDirectory: true)
        let dest = temp.appendingPathComponent("dest", isDirectory: true)
        try fm.createDirectory(at: src1, withIntermediateDirectories: true)
        try fm.createDirectory(at: src2, withIntermediateDirectories: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        try Data("1".utf8).write(to: src1.appendingPathComponent("a.txt"))
        try Data("2".utf8).write(to: src2.appendingPathComponent("b.txt"))
        try Data("ds1".utf8).write(to: src1.appendingPathComponent(".DS_Store"))
        try Data("ds2".utf8).write(to: src2.appendingPathComponent(".DS_Store"))

        var askedFolder = 0
        var askedFile = 0
        let planner = TransferPlanner(
            askAboutFile: { _ in
                askedFile += 1
                return (.replace, false)
            },
            askAboutFolder: { _ in
                askedFolder += 1
                return (.merge, false)
            }
        )
        let ops = try planner.plan(sources: [src1, src2], into: dest, move: false).get()
        XCTAssertEqual(askedFolder, 1)
        XCTAssertEqual(askedFile, 0)
        XCTAssertEqual(ops.count, 2)
        if ops.count == 2, case let .copy(from0, to0) = ops[0], case let .copy(from1, to1) = ops[1] {
            XCTAssertTrue(from0.isSameItem(as: src1))
            XCTAssertTrue(to0.isSameItem(as: dest.appendingPathComponent("Photos")))
            XCTAssertEqual(from1.lastPathComponent, "b.txt")
            XCTAssertTrue(to1.isSameItem(as: dest.appendingPathComponent("Photos/b.txt")))
        } else {
            XCTFail("Expected two copy ops, got \(ops)")
        }
    }

    func testArchiveServiceFixesForTarDotSlashZipBracketsEmptyDirAndParseTarDir() async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-archpass3-\(UUID().uuidString)", isDirectory: true)
        let src = temp.appendingPathComponent("src", isDirectory: true)
        let emptyDir = src.appendingPathComponent("EmptyDir", isDirectory: true)
        try fm.createDirectory(at: emptyDir, withIntermediateDirectories: true)
        try Data("hello".utf8).write(to: src.appendingPathComponent("hello.txt"))
        defer { try? fm.removeItem(at: temp) }

        // 1. ./-prefixed tar archive single entry extraction
        let tarURL = temp.appendingPathComponent("dot.tar.gz")
        let tarProc = Process()
        tarProc.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tarProc.currentDirectoryURL = src
        tarProc.arguments = ["-czf", tarURL.path, "./hello.txt"]
        try tarProc.run()
        tarProc.waitUntilExit()
        XCTAssertEqual(tarProc.terminationStatus, 0)

        let extractRoot = temp.appendingPathComponent("single-out", isDirectory: true)
        let extracted = try ArchiveService.extractSingleEntry(archive: tarURL, innerPath: "hello.txt", to: extractRoot)
        XCTAssertEqual(try Data(contentsOf: extracted), Data("hello".utf8))

        // 2. Bracket-named zip vs sibling non-bracket zip
        let zip1 = temp.appendingPathComponent("Report 1.zip")
        let zipBracket = temp.appendingPathComponent("Report [12].zip")
        let workZip1 = temp.appendingPathComponent("z1", isDirectory: true)
        let workZipBracket = temp.appendingPathComponent("z12", isDirectory: true)
        try fm.createDirectory(at: workZip1, withIntermediateDirectories: true)
        try fm.createDirectory(at: workZipBracket.appendingPathComponent("EmptyFolder"), withIntermediateDirectories: true)
        try Data("one".utf8).write(to: workZip1.appendingPathComponent("one.txt"))
        try Data("twelve".utf8).write(to: workZipBracket.appendingPathComponent("twelve.txt"))

        for (dir, dest) in [(workZip1, zip1), (workZipBracket, zipBracket)] {
            let zipProc = Process()
            zipProc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
            zipProc.currentDirectoryURL = dir
            zipProc.arguments = ["-q", "-r", dest.path, "."]
            try zipProc.run()
            zipProc.waitUntilExit()
            XCTAssertEqual(zipProc.terminationStatus, 0)
        }

        let listed = try await ArchiveService.listItems(in: zipBracket, at: "")
        XCTAssertTrue(listed.contains { $0.name == "twelve.txt" })
        XCTAssertFalse(listed.contains { $0.name == "one.txt" })

        let emptyFolderOut = temp.appendingPathComponent("zip-empty-out", isDirectory: true)
        let extractedEmpty = try ArchiveService.extractSingleEntry(
            archive: zipBracket,
            innerPath: "EmptyFolder",
            to: emptyFolderOut,
            isDirectory: true
        )
        var isDir: ObjCBool = false
        XCTAssertTrue(fm.fileExists(atPath: extractedEmpty.path, isDirectory: &isDir) && isDir.boolValue)

        // 3. parseTarListOutput marks `d...` directories without trailing `/` as folders
        let sampleTarOutput = "drwx------  0 user staff       0 Dec  4 10:00 FolderNoSlash\n-rw-r--r--  0 user staff       5 Dec  4 10:00 FolderNoSlash/a.txt\n"
        let parsed = ArchiveService.parseTarListOutput(sampleTarOutput)
        XCTAssertEqual(parsed.first?.path, "FolderNoSlash/")
    }

    func testFileOperationsTrashAndRecentFilesClearIsolation() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-undo-ops-\(UUID().uuidString)", isDirectory: true)
        let empty = temp.appendingPathComponent("EmptySrc", isDirectory: true)
        try fm.createDirectory(at: empty, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let engine = FileOpEngine(fileManager: fm)
        let removed = try engine.apply(.removeEmptyFolder(empty))
        let undoOp = try XCTUnwrap(removed?.inverse)
        XCTAssertEqual(undoOp, .recreateFolder(empty))
        let recreated = try engine.apply(undoOp)
        XCTAssertEqual(recreated?.inverse, .removeEmptyFolder(empty))

        let extTrash = URL(fileURLWithPath: "/Volumes/USB/.Trashes/\(getuid())", isDirectory: true)
        XCTAssertTrue(extTrash.isAnyTrashFolder)

        let defaults = UserDefaults.standard
        let savedCounts = defaults.dictionary(forKey: "FrequentFolderCounts")
        let savedDismissed = defaults.stringArray(forKey: "DismissedFrequentFolders")
        let savedFiles = defaults.stringArray(forKey: "RecentFiles")
        defer {
            if let savedCounts { defaults.set(savedCounts, forKey: "FrequentFolderCounts") } else { defaults.removeObject(forKey: "FrequentFolderCounts") }
            if let savedDismissed { defaults.set(savedDismissed, forKey: "DismissedFrequentFolders") } else { defaults.removeObject(forKey: "DismissedFrequentFolders") }
            if let savedFiles { defaults.set(savedFiles, forKey: "RecentFiles") } else { defaults.removeObject(forKey: "RecentFiles") }
            RecentItems.shared.reloadFromDefaults()
        }

        let freqDir = temp.appendingPathComponent("Freq", isDirectory: true)
        let docFile = temp.appendingPathComponent("doc.txt")
        try fm.createDirectory(at: freqDir, withIntermediateDirectories: true)
        try Data("hi".utf8).write(to: docFile)
        for _ in 0..<4 { RecentItems.shared.recordFolderVisit(freqDir) }
        RecentItems.shared.recordFileOpen(docFile)
        RecentItems.shared.clearRecentFiles()
        XCTAssertTrue(RecentItems.shared.recentFiles().isEmpty)
        XCTAssertTrue(RecentItems.shared.frequentFolders(limit: 50).contains { $0.isSameItem(as: freqDir) })
    }

    func testThumbnailProviderEvictionCleansTrackedPaths() {
        let provider = ThumbnailProvider(countLimit: 2)
        let img = NSImage(size: NSSize(width: 8, height: 8))
        for idx in 1...4 {
            provider.store(img, for: URL(fileURLWithPath: "/tmp/thumb-\(idx).png"), size: 64)
        }
        XCTAssertLessThanOrEqual(provider.trackedPathCount, 2)
    }

    func testSearchServiceFindsInsideSystemDirectorySubfolder() async throws {
        let fm = FileManager.default
        let userLib = fm.realHomeDirectory.appendingPathComponent("Library", isDirectory: true)
        let appSupport = userLib.appendingPathComponent("Application Support", isDirectory: true)
        let skipped = SearchService.skippedSystemDirectories(root: appSupport, includeSystemDirectories: false)
        XCTAssertFalse(skipped.contains(userLib.pathKey))
        XCTAssertTrue(skipped.contains("/System"))

        // Search inside `/var/folders/...` (under system `/private` directory and symlinked via `/var`), verifying
        // both system-ancestor skipping and `isPathHidden` allow matches inside the search root.
        let probeDir = fm.temporaryDirectory.appendingPathComponent("arbor-search-probe-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: probeDir, withIntermediateDirectories: true)
        let token = "arborprobe-\(UUID().uuidString).txt"
        let probeFile = probeDir.appendingPathComponent(token)
        try Data("x".utf8).write(to: probeFile)
        defer { try? fm.removeItem(at: probeDir) }

        let options = SearchOptions(
            showHidden: false,
            hideProtected: true,
            includeSystemDirectories: false,
            includeCompressedFiles: false,
            searchContents: false
        )
        var hits: [FileItem] = []
        for await batch in SearchService.search(root: probeDir, query: token, options: options) {
            hits.append(contentsOf: batch)
        }
        XCTAssertTrue(hits.contains { $0.url.isSameItem(as: probeFile) })
    }
}

final class Pass4RegressionTests: XCTestCase {
    func testEscapeZipArchivePathPreservesBracketsInParentDirectories() async throws {
        XCTAssertEqual(
            ArchiveService.escapeZipArchivePath("/tmp/Projects [2026]/Report [12].zip"),
            "/tmp/Projects [2026]/Report [[]12].zip"
        )
        XCTAssertEqual(
            ArchiveService.escapeZipArchivePath("/tmp/Projects [2026]/a\\b.zip"),
            "/tmp/Projects [2026]/a\\\\b.zip"
        )

        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-zipdir-\(UUID().uuidString)", isDirectory: true)
        let bracketDir = temp.appendingPathComponent("Projects [2026]", isDirectory: true)
        let srcDir = temp.appendingPathComponent("src", isDirectory: true)
        try fm.createDirectory(at: bracketDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try Data("ok".utf8).write(to: srcDir.appendingPathComponent("hello.txt"))
        defer { try? fm.removeItem(at: temp) }

        let zipURL = bracketDir.appendingPathComponent("Report [12].zip")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        proc.currentDirectoryURL = srcDir
        proc.arguments = ["-q", "-r", zipURL.path, "hello.txt"]
        try proc.run()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 0)

        let listed = try await ArchiveService.listItems(in: zipURL, at: "")
        XCTAssertEqual(listed.map(\.name), ["hello.txt"])
    }

    func testValidateHardLinksImplicitDotSlashDirAndMalicious7zExtract() throws {
        // 1. Hard links are archive-root relative, so `../../etc/passwd` inside `a/b/` must fail.
        let hardLinkOutput = "hrw-r--r--  0 user staff       0 Dec  4 10:00 a/b/evil link to ../../etc/passwd\n"
        let parsedHard = ArchiveService.parseTarListOutput(hardLinkOutput)
        XCTAssertEqual(parsedHard.first?.isHardLink, true)
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries(parsedHard))
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries([
            (path: "a/./b/escape", size: 0, linkTarget: "../../../outside", isHardLink: false),
        ]))

        // 2. Implicit `./Sub/` directory without explicit directory entry still extracts `./Sub/a.txt`.
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-dotslash-\(UUID().uuidString)", isDirectory: true)
        let src = temp.appendingPathComponent("src", isDirectory: true)
        let sub = src.appendingPathComponent("Sub", isDirectory: true)
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("inside".utf8).write(to: sub.appendingPathComponent("a.txt"))
        defer { try? fm.removeItem(at: temp) }

        let tarURL = temp.appendingPathComponent("implicit.tar.gz")
        let tarProc = Process()
        tarProc.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        tarProc.currentDirectoryURL = src
        tarProc.arguments = ["-czf", tarURL.path, "./Sub/a.txt"]
        try tarProc.run()
        tarProc.waitUntilExit()
        XCTAssertEqual(tarProc.terminationStatus, 0)

        let outDir = temp.appendingPathComponent("out", isDirectory: true)
        let extractedDir = try ArchiveService.extractSingleEntry(
            archive: tarURL,
            innerPath: "Sub",
            to: outDir,
            isDirectory: true
        )
        XCTAssertEqual(try Data(contentsOf: extractedDir.appendingPathComponent("a.txt")), Data("inside".utf8))

        // 3. Corrupt/traversal .7z archive created with a `../evil.txt` member must be rejected on extract.
        let outsideFile = temp.appendingPathComponent("evil7z.txt")
        try Data("evil".utf8).write(to: outsideFile)
        let traversal7z = src.appendingPathComponent("traversal.7z")
        let mk7z = Process()
        mk7z.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        mk7z.currentDirectoryURL = sub
        mk7z.arguments = ["--format", "7zip", "-cf", traversal7z.path, "../../evil7z.txt"]
        try mk7z.run()
        mk7z.waitUntilExit()
        if mk7z.terminationStatus == 0 {
            let dest7z = temp.appendingPathComponent("dest7z", isDirectory: true)
            XCTAssertThrowsError(try ArchiveService.extract(traversal7z, to: dest7z, createSubfolder: false, password: nil))
        }
    }

    func testThumbnailProviderOverwriteKeepsNewEntryTrackedForInvalidation() {
        let provider = ThumbnailProvider(countLimit: 10)
        let url = URL(fileURLWithPath: "/tmp/overwrite-\(UUID().uuidString).png")
        let img1 = NSImage(size: NSSize(width: 8, height: 8))
        let img2 = NSImage(size: NSSize(width: 12, height: 12))

        provider.store(img1, for: url, size: 64)
        provider.store(img2, for: url, size: 64)
        XCTAssertTrue(provider.cachedThumbnail(for: url, size: 64) === img2)

        provider.invalidate(urls: [url])
        XCTAssertNil(provider.cachedThumbnail(for: url, size: 64))
    }

    func testTransferPlannerPersistsPerFolderPlannedNamesAcrossSiblingMerges() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-perfolder-\(UUID().uuidString)", isDirectory: true)
        let src1 = temp.appendingPathComponent("src1/Photos", isDirectory: true)
        let src2 = temp.appendingPathComponent("src2/Photos", isDirectory: true)
        let destPhotos = temp.appendingPathComponent("dest/Photos", isDirectory: true)
        try fm.createDirectory(at: src1, withIntermediateDirectories: true)
        try fm.createDirectory(at: src2, withIntermediateDirectories: true)
        try fm.createDirectory(at: destPhotos, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        try Data("1".utf8).write(to: src1.appendingPathComponent("a.txt"))
        try Data("2".utf8).write(to: src2.appendingPathComponent("a.txt"))
        try Data("0".utf8).write(to: destPhotos.appendingPathComponent("a.txt"))

        let planner = TransferPlanner(
            askAboutFile: { _ in (.keepBoth, false) },
            askAboutFolder: { _ in (.merge, false) }
        )
        let ops = try planner.plan(sources: [src1, src2], into: temp.appendingPathComponent("dest", isDirectory: true), move: false).get()
        let destinations = ops.compactMap { op -> String? in
            if case .copy(_, let to) = op { return to.lastPathComponent }
            return nil
        }
        XCTAssertEqual(destinations, ["a (2).txt", "a (3).txt"])
    }

    func testTransferPlannerSkippedFolderDoesNotLeakIntoSubsequentMerge() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-skipmerge-\(UUID().uuidString)", isDirectory: true)
        let src1 = temp.appendingPathComponent("src1/Photos", isDirectory: true)
        let src2 = temp.appendingPathComponent("src2/Photos", isDirectory: true)
        let src3 = temp.appendingPathComponent("src3/Photos", isDirectory: true)
        let dest = temp.appendingPathComponent("dest", isDirectory: true)
        try fm.createDirectory(at: src1, withIntermediateDirectories: true)
        try fm.createDirectory(at: src2.appendingPathComponent("Notes"), withIntermediateDirectories: true)
        try fm.createDirectory(at: src3.appendingPathComponent("Notes"), withIntermediateDirectories: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        try Data("notes".utf8).write(to: src1.appendingPathComponent("Notes"))
        try Data("b".utf8).write(to: src2.appendingPathComponent("Notes/b.txt"))
        try Data("c".utf8).write(to: src3.appendingPathComponent("Notes/c.txt"))

        let planner = TransferPlanner(
            askAboutFile: { _ in (.skip, false) },
            askAboutFolder: { _ in (.merge, false) }
        )
        let ops = try planner.plan(sources: [src1, src2, src3], into: dest, move: false).get()
        XCTAssertEqual(ops.count, 1)
        if case let .copy(from, to) = ops[0] {
            XCTAssertTrue(from.isSameItem(as: src1))
            XCTAssertTrue(to.isSameItem(as: dest.appendingPathComponent("Photos")))
        } else {
            XCTFail("Expected single whole copy op, got \(ops)")
        }
    }
}

final class Pass6RegressionTests: XCTestCase {
    @MainActor
    func testPropertiesPanelChecksumCopyButtonMixedStateAndTrashRenameGuard() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-props6-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        let f1 = temp.appendingPathComponent("a.txt")
        let f2 = temp.appendingPathComponent("b.txt")
        try Data("a".utf8).write(to: f1)
        try Data("b".utf8).write(to: f2)
        defer { try? fm.removeItem(at: temp) }

        try fm.setAttributes([.immutable: true], ofItemAtPath: f1.path)
        defer { try? fm.setAttributes([.immutable: false], ofItemAtPath: f1.path) }

        // 1. Mixed locked state across multi-selection must remain `.mixed`
        let multi = PropertiesWindowController(urls: [f1, f2])
        XCTAssertEqual(multi.lockedCheckbox?.state, .mixed)

        // 2. Single file Details tab keeps `copyShaButton` visible after setting 64-char hash
        let single = PropertiesWindowController(urls: [f2])
        let window = try XCTUnwrap(single.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }
        single.tabView.selectTabViewItem(at: 1)
        single.sha256Field.stringValue = String(repeating: "a", count: 64)
        single.copyShaButton.isEnabled = true
        window.contentView?.layoutSubtreeIfNeeded()
        XCTAssertGreaterThan(single.copyShaButton.frame.width, 30)

        // 3. ~/.Trash itself is not editable in Properties
        let trashProps = PropertiesWindowController(urls: [TrashService.shared.trashURL])
        XCTAssertEqual(trashProps.nameField?.isEditable, false)
    }

    @MainActor
    func testProgressPanelFixedWidthCancelSizeAndCancellingTextSticky() throws {
        let progress = OperationProgress(total: 5)
        progress.update(completed: 1, currentName: String(repeating: "very-long-filename-", count: 10) + ".dat")
        let panelController = ProgressWindowController(title: "Copying 5 items", progress: progress)
        let panel = try XCTUnwrap(panelController.window)
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        panel.orderBack(nil)
        defer { panelController.finish() }

        panelController.refresh()
        panel.contentView?.layoutSubtreeIfNeeded()
        XCTAssertEqual(panel.frame.width, 440, accuracy: 2)
        XCTAssertLessThan(panelController.cancelButton.frame.width, 150)

        panelController.cancelPressed()
        XCTAssertFalse(panelController.cancelButton.isEnabled)
        let cancellingText = panelController.detailLabel.stringValue
        panelController.refresh()
        XCTAssertEqual(panelController.detailLabel.stringValue, cancellingText)
    }

    @MainActor
    func testThisMacViewControllerFocusesContentInWindow() throws {
        let controller = BrowserWindowController(location: .thisMac)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        window.makeFirstResponder(controller.browser.navigationPane.outlineView)
        controller.browser.focusContent()
        let responderView = window.firstResponder as? NSView
        XCTAssertNotNil(responderView)
        XCTAssertTrue(responderView?.isDescendant(of: controller.browser.thisMacController.view) == true)
    }

    func testArchiveServiceAtPrefixTarBracketTarEntryAndZipSymlinkEscapes() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-arch6-\(UUID().uuidString)", isDirectory: true)
        let src = temp.appendingPathComponent("src", isDirectory: true)
        try fm.createDirectory(at: src, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let atFile = src.appendingPathComponent("@notes.txt")
        let bracketFile = src.appendingPathComponent("report [2026].txt")
        try Data("at".utf8).write(to: atFile)
        try Data("br".utf8).write(to: bracketFile)

        // 1. Compressing `@notes.txt` into `.tar.gz` via bsdtar succeeds
        let builtTar = try ArchiveService.compress([atFile, bracketFile], format: .tarGz, into: temp)
        XCTAssertTrue(fm.fileExists(atPath: builtTar.path))

        // 2. `extractSingleEntry` on `report [2026].txt` from `.tar.gz` succeeds
        let singleOut = temp.appendingPathComponent("single-out", isDirectory: true)
        let extractedBracket = try ArchiveService.extractSingleEntry(archive: builtTar, innerPath: "report [2026].txt", to: singleOut)
        XCTAssertEqual(try Data(contentsOf: extractedBracket), Data("br".utf8))

        // 3. Symlink-chain in validateArchiveEntries is rejected
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries([
            (path: "a/b/l1", size: 0, linkTarget: "../..", isHardLink: false),
            (path: "a/b/l2", size: 0, linkTarget: "l1/../../..", isHardLink: false),
        ]))

        // 4. `.zip` with dangling escaping symlink fails cleanly with `createSubfolder: false` and leaves destination untouched
        let symSrc = temp.appendingPathComponent("symsrc", isDirectory: true)
        try fm.createDirectory(at: symSrc.appendingPathComponent("Sub"), withIntermediateDirectories: true)
        try Data("safe".utf8).write(to: symSrc.appendingPathComponent("payload.txt"))
        try fm.createSymbolicLink(atPath: symSrc.appendingPathComponent("Sub/evil").path, withDestinationPath: "../../../outside-nonexistent")
        let evilZip = temp.appendingPathComponent("evil.zip")
        let zipProc = Process()
        zipProc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
        zipProc.currentDirectoryURL = symSrc
        zipProc.arguments = ["-q", "-r", "-y", evilZip.path, "."]
        try zipProc.run()
        zipProc.waitUntilExit()
        XCTAssertEqual(zipProc.terminationStatus, 0)

        let cleanDest = temp.appendingPathComponent("clean-dest", isDirectory: true)
        try fm.createDirectory(at: cleanDest, withIntermediateDirectories: true)
        XCTAssertThrowsError(try ArchiveService.extract(evilZip, to: cleanDest, createSubfolder: false))
        XCTAssertTrue(try fm.contentsOfDirectory(atPath: cleanDest.path).isEmpty)

        // 5. `extractSingleEntry` on a folder containing an escaping symlink fails cleanly
        let folderOut = temp.appendingPathComponent("folder-out", isDirectory: true)
        XCTAssertThrowsError(try ArchiveService.extractSingleEntry(archive: evilZip, innerPath: "Sub", to: folderOut, isDirectory: true))
    }

    func testFinderTagsClearsLegacyFinderInfoLabelColor() throws {
        let fm = FileManager.default
        let file = fm.temporaryDirectory.appendingPathComponent("arbor-tag-\(UUID().uuidString).txt")
        try Data("tag".utf8).write(to: file)
        defer { try? fm.removeItem(at: file) }

        // Simulate macOS Finder writing both a custom flag (byte 8) and Red label color (byte 9 = 6 << 1) in FinderInfo.
        var info = [UInt8](repeating: 0, count: 32)
        info[8] = 0x40
        info[9] = UInt8(FinderTagColor.red.rawValue << 1)
        let rc = info.withUnsafeBytes { bytes in
            setxattr(file.path, "com.apple.FinderInfo", bytes.baseAddress, bytes.count, 0, XATTR_NOFOLLOW)
        }
        XCTAssertEqual(rc, 0)
        try FinderTags.setTags([FinderTag(name: "Red", color: .red)], for: file)
        XCTAssertEqual(FinderTags.tags(for: file).map(\.name), ["Red"])

        try FinderTags.setTags([], for: file)
        XCTAssertTrue(FinderTags.tags(for: file).isEmpty)

        // Label bits cleared while preserving unrelated FinderInfo flags
        var after = [UInt8](repeating: 0, count: 32)
        XCTAssertEqual(getxattr(file.path, "com.apple.FinderInfo", &after, after.count, 0, XATTR_NOFOLLOW), 32)
        XCTAssertEqual(after[8], 0x40)
        XCTAssertEqual(after[9] & 0x0E, 0)
    }

    func testTransferPlannerCaseInsensitiveFolderMergeDetectsChildConflict() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-cimerge-\(UUID().uuidString)", isDirectory: true)
        let src1 = temp.appendingPathComponent("src1/docs", isDirectory: true)
        let src2 = temp.appendingPathComponent("src2/DOCS", isDirectory: true)
        let destDocs = temp.appendingPathComponent("dest/Docs", isDirectory: true)
        try fm.createDirectory(at: src1, withIntermediateDirectories: true)
        try fm.createDirectory(at: src2, withIntermediateDirectories: true)
        try fm.createDirectory(at: destDocs, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let caseSensitive = (try? destDocs.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames ?? false
        guard !caseSensitive else { return }

        try Data("1".utf8).write(to: src1.appendingPathComponent("b.txt"))
        try Data("2".utf8).write(to: src2.appendingPathComponent("b.txt"))

        var askedFile = 0
        let planner = TransferPlanner(
            askAboutFile: { _ in
                askedFile += 1
                return (.keepBoth, false)
            },
            askAboutFolder: { _ in (.merge, false) }
        )
        let ops = try planner.plan(sources: [src1, src2], into: temp.appendingPathComponent("dest", isDirectory: true), move: false).get()
        XCTAssertEqual(askedFile, 1)
        let destinations = ops.compactMap { op -> String? in
            if case .copy(_, let to) = op { return to.lastPathComponent }
            return nil
        }
        XCTAssertEqual(Set(destinations), ["b.txt", "b (2).txt"])
    }

    func testArchiveServiceRejectsSymlinkParentCaseChainsAndMergesReadOnlyTarDirs() throws {
        // 1. Symlink-parent bypass and case-insensitive chain bypass
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries([
            (path: "a/b/link", size: 0, linkTarget: "../..", isHardLink: false),
            (path: "a/b/link/evil", size: 0, linkTarget: "../outside", isHardLink: false),
        ]))
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries([
            (path: "a/b/L1", size: 0, linkTarget: "../..", isHardLink: false),
            (path: "a/b/l2", size: 0, linkTarget: "l1/..", isHardLink: false),
        ]))

        // 2. Read-only (`0555`) directory inside archive merges cleanly into existing destination folder
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-rodir-\(UUID().uuidString)", isDirectory: true)
        let src = temp.appendingPathComponent("src", isDirectory: true)
        let roSrc = src.appendingPathComponent("ro_dir", isDirectory: true)
        let dest = temp.appendingPathComponent("dest", isDirectory: true)
        let existingRoDest = dest.appendingPathComponent("ro_dir", isDirectory: true)
        try fm.createDirectory(at: roSrc, withIntermediateDirectories: true)
        try fm.createDirectory(at: existingRoDest, withIntermediateDirectories: true)
        defer {
            _ = chmod(roSrc.path, 0o755)
            _ = chmod(existingRoDest.path, 0o755)
            try? fm.removeItem(at: temp)
        }

        try Data("readonly-payload".utf8).write(to: roSrc.appendingPathComponent("file.txt"))
        try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: roSrc.path)

        let tarURL = temp.appendingPathComponent("ro.tar.gz")
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
        proc.currentDirectoryURL = src
        proc.arguments = ["-czf", tarURL.path, "ro_dir"]
        try proc.run()
        proc.waitUntilExit()
        XCTAssertEqual(proc.terminationStatus, 0)

        let out = try ArchiveService.extract(tarURL, to: dest, createSubfolder: false)
        XCTAssertTrue(out.isSameItem(as: dest))
        XCTAssertEqual(try Data(contentsOf: existingRoDest.appendingPathComponent("file.txt")), Data("readonly-payload".utf8))
        let topEntries = try fm.contentsOfDirectory(atPath: dest.path)
        XCTAssertFalse(topEntries.contains { $0.hasPrefix(".arbor-extract-") })
    }

    func testFinderTagsDoesNotRewriteUnchangedFinderInfoOnLockedFile() throws {
        let fm = FileManager.default
        let file = fm.temporaryDirectory.appendingPathComponent("arbor-lockedtag-\(UUID().uuidString).txt")
        try Data("x".utf8).write(to: file)
        defer {
            try? fm.setAttributes([.immutable: false], ofItemAtPath: file.path)
            try? fm.removeItem(at: file)
        }

        var info = [UInt8](repeating: 0, count: 32)
        info[8] = 0x40
        let rc = info.withUnsafeBytes { bytes in
            setxattr(file.path, "com.apple.FinderInfo", bytes.baseAddress, bytes.count, 0, XATTR_NOFOLLOW)
        }
        XCTAssertEqual(rc, 0)
        try fm.setAttributes([.immutable: true], ofItemAtPath: file.path)

        // Should succeed without throwing EPERM because no tags or label bits need changing.
        XCTAssertNoThrow(try FinderTags.setTags([], for: file))
    }

    func testValidateArchiveEntriesRejectsConflictingDuplicateAndReversedAliasSymlinks() throws {
        // 1. Conflicting duplicate symlink at the same path
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries([
            (path: "a/b/sub", size: 0, linkTarget: "../..", isHardLink: false),
            (path: "a/b/sub/evil", size: 0, linkTarget: "../outside", isHardLink: false),
            (path: "a/b/sub", size: 0, linkTarget: "safe", isHardLink: false),
        ]))

        // 2. Alias-path symlink conflict
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries([
            (path: "alias", size: 0, linkTarget: "dir", isHardLink: false),
            (path: "dir/sub", size: 0, linkTarget: "safe", isHardLink: false),
            (path: "alias/sub", size: 0, linkTarget: "../..", isHardLink: false),
        ]))

        // 3. Reversed-order alias symlink chain resolved across fixed-point passes
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries([
            (path: "alias", size: 0, linkTarget: "dir", isHardLink: false),
            (path: "dir/sub/evil", size: 0, linkTarget: "../outside", isHardLink: false),
            (path: "alias/sub", size: 0, linkTarget: "..", isHardLink: false),
        ]))

        // 4. Identical benign duplicate symlink does not throw
        XCTAssertNoThrow(try ArchiveService.validateArchiveEntries([
            (path: "a/link", size: 0, linkTarget: "target.txt", isHardLink: false),
            (path: "a/link", size: 0, linkTarget: "target.txt", isHardLink: false),
        ]))
    }

    func testEncryptedZipWithValidSymlinkExtractsCleanly() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-enczip-\(UUID().uuidString)", isDirectory: true)
        let src = temp.appendingPathComponent("src", isDirectory: true)
        let sub = src.appendingPathComponent("sub", isDirectory: true)
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let hello = src.appendingPathComponent("hello.txt")
        try Data("encrypted-hello".utf8).write(to: hello)
        let link = sub.appendingPathComponent("link")
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "../hello.txt")

        let options = ArchiveCompressionOptions(
            archiveName: "secret.zip",
            destinationFolder: temp,
            format: .zip,
            level: .normal,
            method: .deflate,
            password: "secret",
            encryptFileNames: true
        )
        let zipURL = try ArchiveService.compress([hello, sub], options: options)
        let outDir = temp.appendingPathComponent("out", isDirectory: true)
        let extracted = try ArchiveService.extract(zipURL, to: outDir, createSubfolder: false, password: "secret")

        XCTAssertEqual(try Data(contentsOf: extracted.appendingPathComponent("hello.txt")), Data("encrypted-hello".utf8))
        let outLink = extracted.appendingPathComponent("sub/link")
        XCTAssertEqual(try fm.destinationOfSymbolicLink(atPath: outLink.path), "../hello.txt")
    }
}

final class Wave1CoreServicesReviewTests: XCTestCase {
    func testSymlinkToTmpResolvesAsFolder() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-tmpsym-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let link = temp.appendingPathComponent("tmp-link")
        try fm.createSymbolicLink(atPath: link.path, withDestinationPath: "/tmp")

        let item = try XCTUnwrap(FileItem(url: link))
        XCTAssertTrue(item.isFolder)
        XCTAssertNotNil(item.folderURL)
    }

    func testPathResolverArchiveRootAndPackageSymlink() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-pathres-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        // 1. Archive root round-trips to `.location(.archive(...))` instead of `.file(...)`
        let file = temp.appendingPathComponent("note.txt")
        try Data("hi".utf8).write(to: file)
        let zipURL = try ArchiveService.compress([file], format: .zip, into: temp)
        let resolvedArchive = PathResolver.resolve(zipURL.path, relativeTo: nil)
        XCTAssertEqual(resolvedArchive, .location(.archive(url: zipURL.resolvingSymlinksInPath(), innerPath: "")))

        // 2. Symlink to a `.app` package resolves as `.file(...)`, not a browsable folder
        let pkgDir = temp.appendingPathComponent("Dummy.app", isDirectory: true)
        try fm.createDirectory(at: pkgDir.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        let pkgLink = temp.appendingPathComponent("DummyLink")
        try fm.createSymbolicLink(at: pkgLink, withDestinationURL: pkgDir)
        let resolvedLink = PathResolver.resolve(pkgLink.path, relativeTo: nil)
        guard case .file = resolvedLink else {
            XCTFail("Expected package symlink to resolve as .file, got \(resolvedLink)")
            return
        }
    }

    func testNonFileURLNotDescendantOfRoot() {
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        let archiveEntry = ArchiveService.entryURL(archive: URL(fileURLWithPath: "/tmp/a.zip"), innerPath: "file.txt", isDirectory: false)
        let smb = URL(string: "smb://server/share")!
        XCTAssertFalse(archiveEntry.isDescendant(of: root))
        XCTAssertFalse(smb.isDescendant(of: root))
    }

    func testArchiveServiceDuplicateZipSymlinkTarParserZeroPermsSingleExtractAndExtensionlessCompress() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-wave1arch-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        // 1. Reject ZIP containing duplicate entry where second is an escaping symlink
        let dupZip = temp.appendingPathComponent("dup.zip")
        let py = Process()
        py.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        py.arguments = ["-c", """
        import sys, zipfile, stat
        z = zipfile.ZipFile(sys.argv[1], 'w')
        z.writestr('x', 'safe')
        zi = zipfile.ZipInfo('x')
        zi.create_system = 3
        zi.external_attr = (stat.S_IFLNK | 0o777) << 16
        z.writestr(zi, '/tmp')
        z.close()
        """, dupZip.path]
        try py.run()
        py.waitUntilExit()
        XCTAssertEqual(py.terminationStatus, 0)
        XCTAssertThrowsError(try ArchiveService.extract(dupZip, to: temp.appendingPathComponent("dup-out", isDirectory: true)))

        // 2. parseTarListOutput handles multi-word group names and flags ambiguous links & device nodes
        let tarSample = """
        -rw-r--r--  0 john Domain Users      12 Dec  4 10:00 hello world.txt
        lrwxr-xr-x  0 user staff              0 Dec  4 10:00 a -> b -> ../outside
        hrw-r--r--  0 user staff              0 Dec  4 10:00 a link to b link to ../outside
        crw-rw-rw-  0 root wheel           1, 3 Dec  4 10:00 null
        """
        let parsed = ArchiveService.parseTarListOutput(tarSample)
        XCTAssertEqual(parsed.first?.path, "hello world.txt")
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries(Array(parsed.dropFirst(1).prefix(1))))
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries(Array(parsed.dropFirst(2).prefix(1))))
        XCTAssertThrowsError(try ArchiveService.validateArchiveEntries(Array(parsed.dropFirst(3).prefix(1))))

        // 3. extract rejects a tar archive with escaping symlink inside a 0o000 directory
        let zeroTar = temp.appendingPathComponent("zero.tar")
        let pyTar = Process()
        pyTar.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        pyTar.arguments = ["-c", """
        import sys, tarfile
        with tarfile.open(sys.argv[1], 'w') as t:
            d = tarfile.TarInfo('locked')
            d.type = tarfile.DIRTYPE
            d.mode = 0o000
            t.addfile(d)
            s = tarfile.TarInfo('locked/evil')
            s.type = tarfile.SYMTYPE
            s.linkname = '../../outside'
            t.addfile(s)
        """, zeroTar.path]
        try pyTar.run()
        pyTar.waitUntilExit()
        XCTAssertEqual(pyTar.terminationStatus, 0)
        let zeroOut = temp.appendingPathComponent("zero-out", isDirectory: true)
        XCTAssertThrowsError(try ArchiveService.extract(zeroTar, to: zeroOut, createSubfolder: false))

        // 4. extractSingleEntry preserves colliding user file & rejects destination symlink intermediate
        let src = temp.appendingPathComponent("src", isDirectory: true)
        let sub = src.appendingPathComponent("Sub", isDirectory: true)
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        try Data("new-content".utf8).write(to: sub.appendingPathComponent("file.txt"))
        let srcTar = try ArchiveService.compress([sub], format: .tar, into: temp)

        let dest = temp.appendingPathComponent("dest", isDirectory: true)
        try fm.createDirectory(at: dest.appendingPathComponent("Sub"), withIntermediateDirectories: true)
        let existingFile = dest.appendingPathComponent("Sub/file.txt")
        try Data("keep-me".utf8).write(to: existingFile)

        let extractedSingle = try ArchiveService.extractSingleEntry(archive: srcTar, innerPath: "Sub/file.txt", to: dest)
        XCTAssertNotEqual(extractedSingle.pathKey, existingFile.pathKey)
        XCTAssertEqual(try Data(contentsOf: existingFile), Data("keep-me".utf8))
        XCTAssertEqual(try Data(contentsOf: extractedSingle), Data("new-content".utf8))

        let symDest = temp.appendingPathComponent("symdest", isDirectory: true)
        let victimDir = temp.appendingPathComponent("victim", isDirectory: true)
        try fm.createDirectory(at: symDest, withIntermediateDirectories: true)
        try fm.createDirectory(at: victimDir, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: symDest.appendingPathComponent("Sub"), withDestinationURL: victimDir)
        XCTAssertThrowsError(try ArchiveService.extractSingleEntry(archive: srcTar, innerPath: "Sub/file.txt", to: symDest))

        // 5. Extensionless archiveName in `.zip` stays at `backup` and does not overwrite existing `backup.zip`
        let existingZip = dest.appendingPathComponent("backup.zip")
        try Data("do-not-overwrite".utf8).write(to: existingZip)
        let compOpts = ArchiveCompressionOptions(archiveName: "backup", destinationFolder: dest, format: .zip)
        let built = try ArchiveService.compress([existingFile], options: compOpts)
        XCTAssertEqual(built.lastPathComponent, "backup")
        XCTAssertTrue(fm.fileExists(atPath: built.path))
        XCTAssertEqual(try Data(contentsOf: existingZip), Data("do-not-overwrite".utf8))
    }

    func testTransferPlannerPruneDescendantsAndTrashHistoryClearUnder() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-prune-\(UUID().uuidString)", isDirectory: true)
        let realDir = temp.appendingPathComponent("RealDir", isDirectory: true)
        let childFile = realDir.appendingPathComponent("child.txt")
        let symDir = temp.appendingPathComponent("SymDir")
        let targetDir = temp.appendingPathComponent("TargetDir", isDirectory: true)
        let targetChild = targetDir.appendingPathComponent("inner.txt")
        let dest = temp.appendingPathComponent("Dest", isDirectory: true)
        try fm.createDirectory(at: realDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: targetDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: dest, withIntermediateDirectories: true)
        try Data("1".utf8).write(to: childFile)
        try Data("2".utf8).write(to: targetChild)
        try fm.createSymbolicLink(at: symDir, withDestinationURL: targetDir)
        defer { try? fm.removeItem(at: temp) }

        let pruned = TransferPlanner.pruneDescendants([realDir, childFile, symDir, symDir.appendingPathComponent("inner.txt")])
        XCTAssertEqual(pruned.map(\.lastPathComponent), ["RealDir", "SymDir", "inner.txt"])

        let planner = TransferPlanner(askAboutFile: { _ in (.skip, false) }, askAboutFolder: { _ in (.merge, false) })
        let ops = try planner.plan(sources: [realDir, childFile], into: dest, move: true).get()
        XCTAssertEqual(ops.count, 1)

        // TrashService.clearHistory(under:) preserves external volume Trash entries
        let uniqueHome = TrashService.shared.trashURL.appendingPathComponent("wave1-\(UUID().uuidString).txt")
        let uniqueExt = URL(fileURLWithPath: "/Volumes/Wave1Disk-\(UUID().uuidString)/.Trashes/501/ext.txt")
        let origHome = temp.appendingPathComponent("orig-home.txt")
        let origExt = temp.appendingPathComponent("orig-ext.txt")
        TrashService.shared.record([
            (original: origHome, trashURL: uniqueHome),
            (original: origExt, trashURL: uniqueExt),
        ])
        defer { TrashService.shared.forget([uniqueHome, uniqueExt]) }

        TrashService.shared.clearHistory(under: TrashService.shared.trashURL)
        XCTAssertNil(TrashService.shared.originalURL(for: uniqueHome))
        XCTAssertEqual(TrashService.shared.originalURL(for: uniqueExt)?.pathKey, origExt.pathKey)
    }

    func testTarSpoofedGnameChainRejectedAndZeroPermsDirMergesCleanly() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-tar-chain-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        // 1. Verifier A bypass: 0o000 dir + spoofed gname symlink + outer escape chain
        let evilTar = temp.appendingPathComponent("chain.tar")
        let py = Process()
        py.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        py.arguments = ["-c", """
        import sys, tarfile
        with tarfile.open(sys.argv[1], 'w') as t:
            d = tarfile.TarInfo('a')
            d.type = tarfile.DIRTYPE
            d.mode = 0o000
            t.addfile(d)
            for sub in ['a/b', 'a/b/c', 'a/b/c/d', 'a/b/c/d/e', 'a/b/c/d/e/f', 'a/b/c/d/e/f/g', 'a/b/c/d/e/f/g/h']:
                sd = tarfile.TarInfo(sub)
                sd.type = tarfile.DIRTYPE
                sd.mode = 0o755
                t.addfile(sd)
            s1 = tarfile.TarInfo('a/b/c/d/e/f/g/h/up')
            s1.type = tarfile.SYMTYPE
            s1.linkname = '../../../../../../../..'
            s1.uname = 'x'
            s1.gname = '0 Jan 1 2020 fake'
            t.addfile(s1)
            s2 = tarfile.TarInfo('escape')
            s2.type = tarfile.SYMTYPE
            s2.linkname = 'a/b/c/d/e/f/g/h/up/../../../../../../../../etc/passwd'
            t.addfile(s2)
        """, evilTar.path]
        try py.run()
        py.waitUntilExit()
        XCTAssertEqual(py.terminationStatus, 0)

        let evilOut = temp.appendingPathComponent("evil-out", isDirectory: true)
        XCTAssertThrowsError(try ArchiveService.extract(evilTar, to: evilOut, createSubfolder: false))
        XCTAssertFalse(fm.fileExists(atPath: evilOut.path))

        // 2. Benign 0o000 directory merges cleanly into existing destination folder
        let mergeTar = temp.appendingPathComponent("zero-merge.tar")
        let py2 = Process()
        py2.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        py2.arguments = ["-c", """
        import sys, tarfile, io
        with tarfile.open(sys.argv[1], 'w') as t:
            d = tarfile.TarInfo('box')
            d.type = tarfile.DIRTYPE
            d.mode = 0o000
            t.addfile(d)
            f = tarfile.TarInfo('box/inner.txt')
            data = b'zero-perm-ok'
            f.size = len(data)
            f.mode = 0o644
            t.addfile(f, io.BytesIO(data))
        """, mergeTar.path]
        try py2.run()
        py2.waitUntilExit()
        XCTAssertEqual(py2.terminationStatus, 0)

        let mergeDest = temp.appendingPathComponent("merge-dest", isDirectory: true)
        let existingBox = mergeDest.appendingPathComponent("box", isDirectory: true)
        try fm.createDirectory(at: existingBox, withIntermediateDirectories: true)
        defer { _ = chmod(existingBox.path, 0o755) }

        _ = try ArchiveService.extract(mergeTar, to: mergeDest, createSubfolder: false)
        XCTAssertEqual(try Data(contentsOf: existingBox.appendingPathComponent("inner.txt")), Data("zero-perm-ok".utf8))
    }
}

final class Wave2UIReviewTests: XCTestCase {
    @MainActor
    func testSelectBaseNameDoesNotDoubleStripHiddenExtension() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-selbase-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let fileURL = temp.appendingPathComponent("quarterly.report.pdf")
        try Data("pdf".utf8).write(to: fileURL)
        let item = try XCTUnwrap(FileItem(url: fileURL))

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let field = NSTextField(frame: NSRect(x: 10, y: 10, width: 200, height: 24))
        field.isEditable = true
        window.contentView?.addSubview(field)
        window.orderBack(nil)

        // With extension hidden, displayed string is "quarterly.report"; select all 16 chars
        let hiddenDisplay = item.displayName(showExtensions: false)
        XCTAssertEqual(hiddenDisplay, "quarterly.report")
        field.stringValue = hiddenDisplay
        XCTAssertTrue(window.makeFirstResponder(field))
        selectBaseName(in: field, item: item, displayed: hiddenDisplay)
        XCTAssertEqual(field.currentEditor()?.selectedRange, NSRange(location: 0, length: (hiddenDisplay as NSString).length))

        // With extension visible, displayed string is "quarterly.report.pdf"; select "quarterly.report" (16 chars)
        let visibleDisplay = item.displayName(showExtensions: true)
        XCTAssertEqual(visibleDisplay, "quarterly.report.pdf")
        field.stringValue = visibleDisplay
        selectBaseName(in: field, item: item, displayed: visibleDisplay)
        XCTAssertEqual(field.currentEditor()?.selectedRange, NSRange(location: 0, length: ("quarterly.report" as NSString).length))
    }

    func testArchiveFolderToolTipNotEmptyFolder() {
        let entryURL = ArchiveService.entryURL(archive: URL(fileURLWithPath: "/tmp/test.zip"), innerPath: "Folder", isDirectory: true)
        let item = FileItem(
            url: entryURL,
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
        let tip = ItemToolTip.text(for: item, includeFolderSize: true)
        XCTAssertFalse(tip.contains("Empty folder"))
        XCTAssertTrue(tip.contains("File folder"))
    }

    @MainActor
    func testIconGridModeSwitchPreservesSelectionAndTabNotSwallowed() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-icongrid-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let f1 = temp.appendingPathComponent("alpha.txt")
        let f2 = temp.appendingPathComponent("beta.txt")
        try Data("a".utf8).write(to: f1)
        try Data("b".utf8).write(to: f2)
        let item1 = try XCTUnwrap(FileItem(url: f1))
        let item2 = try XCTUnwrap(FileItem(url: f2))

        let grid = IconGridViewController()
        grid.loadView()
        grid.view.frame = NSRect(x: 0, y: 0, width: 500, height: 400)
        let ctx = PresentationContext(showExtensions: true, cutPaths: [], isSearch: false, viewMode: .largeIcons, sort: SortOrder())
        grid.show(items: [item1, item2], context: ctx, scrollToTop: false)
        grid.select([f2], scroll: false)
        XCTAssertEqual(grid.selectedItems.map(\.url.lastPathComponent), ["beta.txt"])

        grid.setMode(.mediumIcons)
        XCTAssertEqual(grid.selectedItems.map(\.url.lastPathComponent), ["beta.txt"])

        // Tab (\t) must not invoke typeSelectHandler
        var typed: [String] = []
        grid.collectionView.typeSelectHandler = { typed.append($0) }
        let tabEvent = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            characters: "\t",
            charactersIgnoringModifiers: "\t",
            isARepeat: false,
            keyCode: 48
        ))
        grid.collectionView.keyDown(with: tabEvent)
        XCTAssertTrue(typed.isEmpty)
    }

    @MainActor
    func testBrowserDuplicateGuardsArchivePropertiesAndMixedFavorite() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-bcmd-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let a = temp.appendingPathComponent("favA.txt")
        let b = temp.appendingPathComponent("favB.txt")
        try Data("1".utf8).write(to: a)
        try Data("2".utf8).write(to: b)
        let zipURL = try ArchiveService.compress([a], format: .zip, into: temp)

        let controller = BrowserWindowController(location: .trash)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        XCTAssertFalse(controller.browser.canPerform(#selector(BrowserViewController.duplicate(_:))))

        // showProperties inside an archive targets the archive itself, not its parent folder
        controller.browser.navigate(to: .archive(url: zipURL, innerPath: ""))
        let existingWins = Set(NSApp.windows)
        controller.browser.showProperties(nil)
        let newPropsWindow = NSApp.windows.first { !existingWins.contains($0) && $0.windowController is PropertiesWindowController }
        defer { newPropsWindow?.close() }
        XCTAssertTrue(newPropsWindow?.title.contains(zipURL.lastPathComponent) == true)

        // toggleFavorite on mixed selection keeps existing favorite and adds missing one
        if Preferences.shared.isFavorite(a) { Preferences.shared.toggleFavorite(a) }
        if Preferences.shared.isFavorite(b) { Preferences.shared.toggleFavorite(b) }
        Preferences.shared.toggleFavorite(a)
        defer {
            if Preferences.shared.isFavorite(a) { Preferences.shared.toggleFavorite(a) }
            if Preferences.shared.isFavorite(b) { Preferences.shared.toggleFavorite(b) }
        }
        let menuItem = NSMenuItem()
        menuItem.representedObject = [a, b]
        controller.browser.toggleFavorite(menuItem)
        XCTAssertTrue(Preferences.shared.isFavorite(a))
        XCTAssertTrue(Preferences.shared.isFavorite(b))

        // selectAllItemsAction is disabled by validateMenuItem while an NSText editor has focus
        controller.browser.navigate(to: .folder(temp))
        window.makeFirstResponder(controller.browser.addressBar.searchField)
        let selectAllItem = NSMenuItem(
            title: "Select all",
            action: #selector(BrowserViewController.selectAllItemsAction(_:)),
            keyEquivalent: "a"
        )
        XCTAssertFalse(controller.browser.validateMenuItem(selectAllItem))
    }

    @MainActor
    func testPanelsLayoutAndRestoreDefaults() throws {
        // 1. SettingsWindowController restoreGeneral resets loginBox and languagePopup fits within window
        let settings = SettingsWindowController()
        let sw = try XCTUnwrap(settings.window)
        sw.alphaValue = 0
        sw.ignoresMouseEvents = true
        sw.orderBack(nil)
        defer { sw.close() }
        settings.loginBox.state = .on
        settings.loginBox.sendAction(settings.loginBox.action, to: settings.loginBox.target)
        settings.restoreGeneral()
        XCTAssertEqual(settings.loginBox.state, .off)
        sw.contentView?.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(settings.languagePopup.frame.maxX, sw.frame.width)

        // 2. CompressWindowController engineNote wraps and fits cleanly inside window
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-panel-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        let file = temp.appendingPathComponent("doc.txt")
        try Data("hello".utf8).write(to: file)
        let compress = CompressWindowController(sources: [file])
        let cw = try XCTUnwrap(compress.window)
        cw.alphaValue = 0
        cw.ignoresMouseEvents = true
        cw.orderBack(nil)
        defer { cw.close() }
        XCTAssertEqual(compress.engineNote.maximumNumberOfLines, 0)
        cw.contentView?.layoutSubtreeIfNeeded()
        XCTAssertLessThanOrEqual(compress.engineNote.frame.width, 264)

        // 3. PropertiesWindowController keeps hash/location layout within 460pt panel width
        let deep = temp.appendingPathComponent(String(repeating: "very_long_segment_", count: 6), isDirectory: true)
        try fm.createDirectory(at: deep, withIntermediateDirectories: true)
        let deepFile = deep.appendingPathComponent("item.txt")
        try Data("x".utf8).write(to: deepFile)
        let props = PropertiesWindowController(urls: [deepFile])
        let pw = try XCTUnwrap(props.window)
        pw.setFrameAutosaveName("")
        pw.alphaValue = 0
        pw.ignoresMouseEvents = true
        pw.orderBack(nil)
        defer { pw.close() }
        pw.contentView?.layoutSubtreeIfNeeded()
        XCTAssertEqual(pw.frame.width, 460, accuracy: 2)
    }
}

final class WaveAReviewTests: XCTestCase {
    func testUtf8TarGzCompressListExtractAndSingleEntry() async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-utf8tar-\(UUID().uuidString)", isDirectory: true)
        let src = temp.appendingPathComponent("src", isDirectory: true)
        try fm.createDirectory(at: src, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let names = ["报告.txt", "café.txt", "🎉.txt"]
        var srcFiles: [URL] = []
        for name in names {
            let file = src.appendingPathComponent(name)
            try Data("payload-\(name)".utf8).write(to: file)
            srcFiles.append(file)
        }

        let tarURL = try ArchiveService.compress(srcFiles, format: .tarGz, into: temp)
        let listed = try await ArchiveService.listItems(in: tarURL, at: "")
        XCTAssertEqual(Set(listed.map(\.name)), Set(names))

        let singleOut = temp.appendingPathComponent("single", isDirectory: true)
        let extractedOne = try ArchiveService.extractSingleEntry(archive: tarURL, innerPath: "报告.txt", to: singleOut)
        XCTAssertEqual(try Data(contentsOf: extractedOne), Data("payload-报告.txt".utf8))

        let fullOut = temp.appendingPathComponent("full", isDirectory: true)
        _ = try ArchiveService.extract(tarURL, to: fullOut, createSubfolder: false)
        for name in names {
            XCTAssertEqual(try Data(contentsOf: fullOut.appendingPathComponent(name)), Data("payload-\(name)".utf8))
        }
    }

    func testZipNonUnixVMSEntryValidationAndListing() async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-vmszip-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        // 1. Malicious VMS entry `../../evil.txt` must not be silently skipped — extract must throw
        let evilZip = temp.appendingPathComponent("evil-vms.zip")
        let pyEvil = Process()
        pyEvil.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        pyEvil.arguments = ["-c", """
        import sys, zipfile
        z = zipfile.ZipFile(sys.argv[1], 'w')
        zi = zipfile.ZipInfo('../../evil.txt')
        zi.create_system = 2
        z.writestr(zi, 'bad')
        z.close()
        """, evilZip.path]
        try pyEvil.run()
        pyEvil.waitUntilExit()
        XCTAssertEqual(pyEvil.terminationStatus, 0)
        XCTAssertThrowsError(try ArchiveService.extract(evilZip, to: temp.appendingPathComponent("evil-out", isDirectory: true)))

        // 2. Benign VMS entry is listed and extracted cleanly
        let okZip = temp.appendingPathComponent("ok-vms.zip")
        let pyOk = Process()
        pyOk.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        pyOk.arguments = ["-c", """
        import sys, zipfile
        z = zipfile.ZipFile(sys.argv[1], 'w')
        zi = zipfile.ZipInfo('vms.txt')
        zi.create_system = 2
        z.writestr(zi, 'vms-ok')
        z.close()
        """, okZip.path]
        try pyOk.run()
        pyOk.waitUntilExit()
        XCTAssertEqual(pyOk.terminationStatus, 0)

        let listed = try await ArchiveService.listItems(in: okZip, at: "")
        XCTAssertEqual(listed.map(\.name), ["vms.txt"])
        let okOut = temp.appendingPathComponent("ok-out", isDirectory: true)
        _ = try ArchiveService.extract(okZip, to: okOut, createSubfolder: false)
        XCTAssertEqual(try Data(contentsOf: okOut.appendingPathComponent("vms.txt")), Data("vms-ok".utf8))

        // 3. Zeroed DOS date (80-000-00) ZIP parses and extracts cleanly
        let zeroDateZip = temp.appendingPathComponent("zerodate.zip")
        let pyZero = Process()
        pyZero.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        pyZero.arguments = ["-c", """
        import sys, zipfile
        z = zipfile.ZipFile(sys.argv[1], 'w')
        zi = zipfile.ZipInfo('f0.txt', date_time=(1980, 1, 1, 0, 0, 0))
        z.writestr(zi, 'zdate')
        z.close()
        raw = bytearray(open(sys.argv[1], 'rb').read())
        # Zero DOS date/time fields in local header (bytes 10..13) and central dir (look for 'PK\\x01\\x02')
        raw[10:14] = b'\\x00\\x00\\x00\\x00'
        cd = raw.index(b'PK\\x01\\x02')
        raw[cd+12:cd+16] = b'\\x00\\x00\\x00\\x00'
        open(sys.argv[1], 'wb').write(raw)
        """, zeroDateZip.path]
        try pyZero.run()
        pyZero.waitUntilExit()
        XCTAssertEqual(pyZero.terminationStatus, 0)
        let listedZero = try await ArchiveService.listItems(in: zeroDateZip, at: "")
        XCTAssertEqual(listedZero.map(\.name), ["f0.txt"])
        let zeroOut = temp.appendingPathComponent("zero-out", isDirectory: true)
        _ = try ArchiveService.extract(zeroDateZip, to: zeroOut, createSubfolder: false)
        XCTAssertEqual(try Data(contentsOf: zeroOut.appendingPathComponent("f0.txt")), Data("zdate".utf8))

        // 4. BeOS (create_system = 16) POSIX escaping symlink ZIP is rejected by extract
        let beZip = temp.appendingPathComponent("be-sym.zip")
        let pyBe = Process()
        pyBe.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        pyBe.arguments = ["-c", """
        import sys, zipfile, stat
        z = zipfile.ZipFile(sys.argv[1], 'w')
        zi = zipfile.ZipInfo('be-evil')
        zi.create_system = 16
        zi.external_attr = (stat.S_IFLNK | 0o777) << 16
        z.writestr(zi, '../../outside')
        z.close()
        """, beZip.path]
        try pyBe.run()
        pyBe.waitUntilExit()
        XCTAssertEqual(pyBe.terminationStatus, 0)
        XCTAssertThrowsError(try ArchiveService.extract(beZip, to: temp.appendingPathComponent("be-out", isDirectory: true)))
    }

    func testCaseInsensitiveFileSystemEqualityCancellationClearAndDialogOptions() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-ci-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let caseSensitive = (try? temp.resourceValues(forKeys: [.volumeSupportsCaseSensitiveNamesKey]))?.volumeSupportsCaseSensitiveNames ?? false
        if !caseSensitive {
            let lower = temp.appendingPathComponent("archive.zip")
            try Data("x".utf8).write(to: lower)
            let upper = temp.appendingPathComponent("ARCHIVE.ZIP")
            XCTAssertTrue(lower.isSameFileSystemItem(as: upper))
            let subLower = temp.appendingPathComponent("sub/file.txt")
            let dirUpper = temp.appendingPathComponent("SUB", isDirectory: true)
            try fm.createDirectory(at: dirUpper, withIntermediateDirectories: true)
            XCTAssertTrue(subLower.isFileSystemDescendant(of: dirUpper))
        }

        let flag = CancellationFlag()
        var invoked = 0
        flag.onCancel { invoked += 1 }
        flag.clearCancelHandler()
        flag.cancel()
        XCTAssertEqual(invoked, 0)

        XCTAssertFalse(FolderOption.dialogOptions.contains(.compactView))
        XCTAssertFalse(FolderOption.dialogOptions.contains(.showNavigationPane))
        XCTAssertFalse(FolderOption.dialogOptions.contains(.showPreviewPane))
        XCTAssertFalse(FolderOption.dialogOptions.contains(.showDetailsPane))

        // Final symlink equality and descendant checks across /tmp vs /private/tmp
        let tmp = URL(fileURLWithPath: "/tmp", isDirectory: true)
        let privateTmp = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
        XCTAssertTrue(tmp.isSameFileSystemItem(as: privateTmp))
        XCTAssertTrue(tmp.appendingPathComponent("out.zip").isFileSystemDescendant(of: tmp))
    }
}

final class WaveBReviewTests: XCTestCase {
    @MainActor
    func testHandleKeyDownDvorakLayoutSafeAndSidePaneIsolated() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-keys-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }
        let f = temp.appendingPathComponent("sample.txt")
        try Data("x".utf8).write(to: f)

        let controller = BrowserWindowController(location: .folder(temp), select: [f])
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        controller.browser.focusContent()
        controller.browser.presenter?.select([f], scroll: false)

        // 1. Physical KeyCode.x (7) with Dvorak character "q" must NOT fire Cut or consume ⌘Q
        FileClipboard.shared.write([f], cut: false)
        let dvorakCmdQ = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [.command],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "q",
            charactersIgnoringModifiers: "q",
            isARepeat: false,
            keyCode: 7
        ))
        XCTAssertFalse(controller.browser.handleKeyDown(dvorakCmdQ))
        XCTAssertFalse(FileClipboard.shared.isCut)

        // 2. While firstResponder is inside sidePaneHost, Space/F2/shortcut handling returns false
        let prevPreview = Preferences.shared.showPreviewPane
        let prevDetails = Preferences.shared.showDetailsPane
        defer {
            Preferences.shared.showPreviewPane = prevPreview
            Preferences.shared.showDetailsPane = prevDetails
        }
        controller.browser.setSidePane(.details)
        let focusView = NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        final class ResponderSubview: NSView { override var acceptsFirstResponder: Bool { true } }
        let sideResponder = ResponderSubview(frame: NSRect(x: 0, y: 0, width: 10, height: 10))
        focusView.addSubview(sideResponder)
        controller.browser.sidePaneHost.view.addSubview(focusView)
        defer { focusView.removeFromSuperview() }
        XCTAssertTrue(window.makeFirstResponder(sideResponder))

        let spaceEvent = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: " ",
            charactersIgnoringModifiers: " ",
            isARepeat: false,
            keyCode: 49
        ))
        XCTAssertFalse(controller.browser.handleKeyDown(spaceEvent))
    }

    @MainActor
    func testIconItemViewSingleLineInlineEditForNonGridStyles() {
        for style in [IconItemView.Style.row, .tile, .content] {
            let view = IconItemView(frame: NSRect(x: 0, y: 0, width: 220, height: 48))
            view.style = style
            XCTAssertTrue(view.titleField.usesSingleLineMode)
            XCTAssertFalse(view.titleField.cell?.wraps ?? true)
            view.setEditing(true)
            XCTAssertTrue(view.titleField.cell?.isScrollable ?? false)
            XCTAssertEqual(view.titleField.lineBreakMode, .byClipping)
            view.setEditing(false)
            XCTAssertEqual(view.titleField.lineBreakMode, .byTruncatingTail)
        }
    }

    @MainActor
    func testAddressBarBeginEditingInitialTextAndThisMacTilesInitialFrame() throws {
        let controller = BrowserWindowController(location: .thisMac)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        // 1. ThisMacViewController initializes every TileView with non-zero width/height and lays out cleanly
        controller.browser.thisMacController.view.layoutSubtreeIfNeeded()
        let tile = try XCTUnwrap(controller.browser.thisMacController.tiles.first)
        XCTAssertGreaterThan(tile.frame.width, 0)
        XCTAssertGreaterThan(tile.frame.height, 0)

        // 2. beginEditing(initialText:) populates and selects all of the invalid typed text
        let typed = "/Users/nonexistent/path/with/typo"
        controller.browser.addressBar.beginEditing(initialText: typed)
        XCTAssertEqual(controller.browser.addressBar.pathField.stringValue, typed)
        XCTAssertEqual(
            controller.browser.addressBar.pathField.currentEditor()?.selectedRange,
            NSRange(location: 0, length: (typed as NSString).length)
        )

        // 3. Navigating to This Mac while navigationPane has focus keeps focus in navigationPane
        XCTAssertTrue(window.makeFirstResponder(controller.browser.navigationPane.outlineView))
        controller.browser.displayLocation()
        XCTAssertTrue(controller.browser.navigationPane.hasFocus)
    }

    @MainActor
    func testDualPaneToggleAndDragCollapseKeepWindowTitleInSync() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-dualpane-\(UUID().uuidString)", isDirectory: true)
        let alpha = temp.appendingPathComponent("AlphaPane", isDirectory: true)
        let beta = temp.appendingPathComponent("BetaPane", isDirectory: true)
        try fm.createDirectory(at: alpha, withIntermediateDirectories: true)
        try fm.createDirectory(at: beta, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let prevFullPath = Preferences.shared[.fullPathInTitleBar]
        Preferences.shared[.fullPathInTitleBar] = false
        defer { Preferences.shared[.fullPathInTitleBar] = prevFullPath }

        let controller = BrowserWindowController(location: .folder(alpha))
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        controller.toggleDualPane()
        let secondary = try XCTUnwrap(controller.secondaryBrowser)
        let secondaryItem = try XCTUnwrap(controller.secondaryItem)

        secondary.navigate(to: .folder(beta))
        secondary.focusContent()
        secondary.updateChrome()
        XCTAssertEqual(window.title, "BetaPane")
        XCTAssertEqual(window.tab.title, "BetaPane")

        // Collapse via toggleDualPane() -> focus & title return to primary pane
        controller.toggleDualPane()
        XCTAssertEqual(window.title, "AlphaPane")
        XCTAssertEqual(window.tab.title, "AlphaPane")

        // Expand via toggleDualPane() -> focus & title restore to secondary pane
        controller.toggleDualPane()
        XCTAssertEqual(window.title, "BetaPane")
        XCTAssertEqual(window.tab.title, "BetaPane")

        // Simulate divider drag-collapse while secondary has focus -> focus & title return to primary pane
        secondaryItem.isCollapsed = true
        controller.splitController.splitView.layoutSubtreeIfNeeded()
        NotificationCenter.default.post(name: NSSplitView.didResizeSubviewsNotification, object: controller.splitController.splitView)
        XCTAssertEqual(window.title, "AlphaPane")
        XCTAssertEqual(window.tab.title, "AlphaPane")
    }
}

final class UXImprovementsReviewTests: XCTestCase {
    func testConflictComparisonBadgesAndProgressCopyfileCancellation() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-ux-transfer-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        let incoming = temp.appendingPathComponent("incoming.dat")
        let existing = temp.appendingPathComponent("existing.dat")
        try Data(repeating: 0x41, count: 512 * 1024).write(to: incoming)
        try Data(repeating: 0x42, count: 1024).write(to: existing)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 2_000_000_000)], ofItemAtPath: incoming.path)
        try fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_900_000_000)], ofItemAtPath: existing.path)

        let summary = FileOperationService.conflictComparisonSummary(source: incoming, existing: existing)
        XCTAssertEqual(summary.sourceBadges.count, 2)
        XCTAssertTrue(summary.existingBadges.isEmpty)

        // Byte-level copy via FileOpEngine updates completedBytes, and mid-copy cancellation aborts cleanly
        let progress = OperationProgress(total: 1)
        progress.configure(total: 1, totalBytes: 512 * 1024, indeterminate: false)
        let copyDest = temp.appendingPathComponent("copied.dat")
        let engine = FileOpEngine(fileManager: fm)
        _ = try engine.apply(.copy(incoming, copyDest), progress: progress)
        XCTAssertGreaterThanOrEqual(progress.snapshot.completedBytes, 512 * 1024)
        XCTAssertEqual(try Data(contentsOf: copyDest).count, 512 * 1024)

        let cancelProgress = OperationProgress(total: 1)
        cancelProgress.cancel()
        let cancelledDest = temp.appendingPathComponent("cancelled.dat")
        XCTAssertThrowsError(try engine.apply(.copy(incoming, cancelledDest), progress: cancelProgress))
        XCTAssertFalse(fm.fileExists(atPath: cancelledDest.path))
    }

    func testSearchFilterManipulationAndSpotlightFilterOnlyPredicate() {
        let base = "budget kind:pdf size:>10MB modified:week tag:Red"
        let updatedKind = ParsedSearchQuery.replacingFilter(in: base, category: "kind", replacementToken: "kind:image")
        let reparsed = ParsedSearchQuery.parse(updatedKind)
        XCTAssertEqual(reparsed.textQuery, "budget")
        XCTAssertEqual(reparsed.kind, .image)
        XCTAssertEqual(reparsed.modified, .week)

        let cleared = ParsedSearchQuery.clearingAllFilters(in: updatedKind)
        XCTAssertEqual(cleared, "budget")

        let filterOnly = ParsedSearchQuery.parse("kind:image modified:today")
        let predicate = SearchService.spotlightPredicate(for: filterOnly, searchContents: false)
        XCTAssertNotNil(predicate)
        XCTAssertTrue(predicate?.contains("public.image") == true)
    }

    @MainActor
    func testThisMacSearchOpenFileLocationAndKeepFoldersOnTop() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-ux-search-\(UUID().uuidString)", isDirectory: true)
        let sub = temp.appendingPathComponent("Nested", isDirectory: true)
        try fm.createDirectory(at: sub, withIntermediateDirectories: true)
        let targetFile = sub.appendingPathComponent("found.txt")
        try Data("ok".utf8).write(to: targetFile)
        defer { try? fm.removeItem(at: temp) }

        // 1. Keep folders on top in descending order
        let folderItem = try XCTUnwrap(FileItem(url: sub))
        let fileItem = try XCTUnwrap(FileItem(url: targetFile))
        let keptTop = [fileItem, folderItem].sorted(by: SortOrder(key: .size, ascending: false), foldersOnTop: true)
        XCTAssertEqual(keptTop.first?.url.pathKey, sub.pathKey)

        // 2. This Mac enables search and Open File Location navigates into parent folder selecting target
        let controller = BrowserWindowController(location: .thisMac)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        XCTAssertTrue(controller.browser.addressBar.searchField.isEnabled)
        XCTAssertTrue(controller.browser.canPerform(#selector(BrowserViewController.focusSearch(_:))))

        let item = NSMenuItem()
        item.representedObject = [targetFile]
        controller.browser.openFileLocation(item)
        XCTAssertEqual(controller.browser.location, .folder(sub.normalizedFolder))

        // 3. This Mac keyboard arrow navigation selects tiles
        controller.browser.navigate(to: .thisMac)
        controller.browser.thisMacController.view.layoutSubtreeIfNeeded()
        let rightArrow = try XCTUnwrap(NSEvent.keyEvent(
            with: .keyDown,
            location: .zero,
            modifierFlags: [],
            timestamp: 0,
            windowNumber: window.windowNumber,
            context: nil,
            characters: "",
            charactersIgnoringModifiers: "",
            isARepeat: false,
            keyCode: KeyCode.right
        ))
        XCTAssertTrue(controller.browser.thisMacController.handleKeyDown(rightArrow))
        XCTAssertNotNil(controller.browser.thisMacController.selectedURL)
    }

    @MainActor
    func testPinnedReorderArchiveClipboardTrashContextAndDualPaneFocus() throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-ux-misc-\(UUID().uuidString)", isDirectory: true)
        let p1 = temp.appendingPathComponent("PinOne", isDirectory: true)
        let p2 = temp.appendingPathComponent("PinTwo", isDirectory: true)
        try fm.createDirectory(at: p1, withIntermediateDirectories: true)
        try fm.createDirectory(at: p2, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        // 1. Pinned folder insertion & reordering
        let savedPins = UserDefaults.standard.object(forKey: "PinnedFolders")
        defer {
            if let savedPins {
                UserDefaults.standard.set(savedPins, forKey: "PinnedFolders")
            } else {
                UserDefaults.standard.removeObject(forKey: "PinnedFolders")
            }
        }
        Preferences.shared.pinnedFolders = [p1, p2]
        Preferences.shared.insertPinned(p2, at: 0)
        XCTAssertEqual(Preferences.shared.pinnedFolders.map(\.lastPathComponent), ["PinTwo", "PinOne"])

        // 2. Archive entry clipboard copy + FilePromiseProvider creation
        let clipboard = FileClipboard(pasteboard: .withUniqueName())
        let fakeArchive = temp.appendingPathComponent("demo.zip")
        clipboard.writeArchiveEntries([(archive: fakeArchive, innerPath: "hello.txt", isDirectory: false)])
        XCTAssertTrue(clipboard.hasArchiveEntries)
        XCTAssertTrue(clipboard.hasFiles)
        XCTAssertEqual(clipboard.archiveEntries.count, 1)

        let entryURL = ArchiveService.entryURL(archive: fakeArchive, innerPath: "hello.txt", isDirectory: false)
        let entryItem = FileItem(
            url: entryURL,
            name: "hello.txt",
            isDirectory: false,
            isPackage: false,
            isSymbolicLink: false,
            isAlias: false,
            isHidden: false,
            size: 12,
            modified: nil,
            created: nil,
            kind: "Plain Text",
            contentType: .plainText,
            linkedFolderURL: nil
        )
        XCTAssertNotNil(ArchiveDragPromiseProvider.make(for: entryItem))

        // 3. Trash contextual columns & Dual-Pane visual focus distinction
        let controller = BrowserWindowController(location: .trash)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        window.layoutIfNeeded()
        XCTAssertFalse(controller.browser.contextBanner.isHidden)
        XCTAssertFalse(controller.browser.detailsController.tableView.tableColumn(withIdentifier: DetailsViewController.Column.originalLocation.identifier)?.isHidden ?? true)
        XCTAssertFalse(controller.browser.detailsController.tableView.tableColumn(withIdentifier: DetailsViewController.Column.dateDeleted.identifier)?.isHidden ?? true)

        controller.toggleDualPane()
        controller.syncDualPaneActiveState()
        let secondary = try XCTUnwrap(controller.secondaryBrowser)
        XCTAssertNotEqual(
            controller.browser.addressBar.addressBox.showsDualPaneFocus,
            secondary.addressBar.addressBox.showsDualPaneFocus
        )

        // 4. Accessibility label on HoverButton strips trailing shortcut suffix cleanly
        XCTAssertEqual(controller.browser.addressBar.backButton.accessibilityLabel(), String(localized: "Back"))
        XCTAssertTrue(controller.browser.commandBar.newButton.accessibilityLabel()?.isEmpty == false)
    }

    @MainActor
    func testTrashFinderFallbackPermissionActionsAndMoreMenuEmptyTrash() async throws {
        let fm = FileManager.default
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-trash-fb-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: temp, withIntermediateDirectories: true)
        let mockTrashed = temp.appendingPathComponent("mock-trashed.txt")
        try Data("trashed".utf8).write(to: mockTrashed)
        defer {
            TrashService.shared.finderTrashURLProvider = nil
            try? fm.removeItem(at: temp)
        }

        // 1. Finder Trash URL provider populates TrashService state and DirectoryLoader fallback when ~/.Trash is restricted
        TrashService.shared.finderTrashURLProvider = { [mockTrashed] }
        let viaFinder = try TrashService.shared.listTrashURLsViaFinder()
        XCTAssertEqual(viaFinder.map(\.lastPathComponent), ["mock-trashed.txt"])
        XCTAssertTrue(TrashService.shared.canEmpty)

        // 2. ContentHostViewController renders interactive permission buttons and clears them cleanly
        let host = ContentHostViewController()
        _ = host.view
        var tapped = false
        host.setMessage("Permission required", actions: [("Open Settings", { tapped = true })])
        XCTAssertTrue(host.hasActions)
        host.setMessage(nil)
        XCTAssertFalse(host.hasActions)
        XCTAssertFalse(tapped)

        // 3. Trash view includes Put Back & Empty Trash in moreMenu (`⋯`) and enables Empty Trash
        let controller = BrowserWindowController(location: .trash)
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        let more = controller.browser.moreMenu()
        XCTAssertTrue(more.items.contains { $0.action == #selector(BrowserViewController.emptyTrash(_:)) })
        XCTAssertTrue(more.items.contains { $0.action == #selector(BrowserViewController.putBackSelection(_:)) })
        XCTAssertTrue(controller.browser.canPerform(#selector(BrowserViewController.emptyTrash(_:))))
    }

    @MainActor
    func testFinderAlignedDefaultPinsAndShowPackageContentsNavigation() throws {
        let fm = FileManager.default
        let pinKeys = Set(Preferences.defaultPins.map(\.pathKey))
        if let apps = fm.urls(for: .applicationDirectory, in: .localDomainMask).first {
            XCTAssertTrue(pinKeys.contains(apps.normalizedFolder.pathKey))
        }
        if let pictures = fm.userFolderURL(.picturesDirectory) {
            XCTAssertFalse(pinKeys.contains(pictures.normalizedFolder.pathKey))
        }
        if let music = fm.userFolderURL(.musicDirectory) {
            XCTAssertFalse(pinKeys.contains(music.normalizedFolder.pathKey))
        }
        if let movies = fm.userFolderURL(.moviesDirectory) {
            XCTAssertFalse(pinKeys.contains(movies.normalizedFolder.pathKey))
        }

        // Create a real macOS .app package and verify Show Package Contents + Go Up inside package
        let temp = fm.temporaryDirectory.appendingPathComponent("arbor-pkg-browse-\(UUID().uuidString)", isDirectory: true)
        let appPkg = temp.appendingPathComponent("Demo.app", isDirectory: true)
        let contentsDir = appPkg.appendingPathComponent("Contents", isDirectory: true)
        try fm.createDirectory(at: contentsDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: temp) }

        XCTAssertEqual(FileItem.packageDirectoryURL(for: appPkg)?.pathKey, appPkg.normalizedFolder.pathKey)

        let controller = BrowserWindowController(location: .folder(temp))
        let window = try XCTUnwrap(controller.window)
        window.setFrameAutosaveName("")
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        defer { window.close() }

        let item = NSMenuItem()
        item.representedObject = [appPkg]
        XCTAssertTrue(controller.browser.canPerform(#selector(BrowserViewController.showPackageContents(_:)), sender: item))
        controller.browser.showPackageContents(item)
        XCTAssertEqual(controller.browser.location, .folder(appPkg.normalizedFolder))

        // Navigate deeper into Demo.app/Contents, then Go Up stays inside Demo.app rather than launching it
        controller.browser.navigate(to: .folder(contentsDir))
        XCTAssertEqual(controller.browser.location, .folder(contentsDir.normalizedFolder))
        controller.browser.goUp()
        XCTAssertEqual(controller.browser.location, .folder(appPkg.normalizedFolder))
    }
}
