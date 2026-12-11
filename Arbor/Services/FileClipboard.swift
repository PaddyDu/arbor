import AppKit

/// Explorer-style Cut / Copy / Paste of files on the system pasteboard.
///
/// File URLs go on the general pasteboard, so Finder and other apps can paste
/// copies. "Cut" is tracked here, keyed to the pasteboard's change count, so a
/// cut is forgotten as soon as anything else is copied.
final class FileClipboard {
    static let shared = FileClipboard()
    private let pasteboard: NSPasteboard
    private var cutChangeCount: Int?
    private var archiveChangeCount: Int?
    private var copiedArchiveEntries: [(archive: URL, innerPath: String, isDirectory: Bool)] = []
    private var lastSeenChangeCount: Int

    init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
        self.lastSeenChangeCount = pasteboard.changeCount
    }

    private var readOptions: [NSPasteboard.ReadingOptionKey: Any] { [.urlReadingFileURLsOnly: true] }

    func write(_ urls: [URL], cut: Bool) {
        guard !urls.isEmpty else { return }
        pasteboard.clearContents()
        pasteboard.writeObjects(urls as [NSURL])
        cutChangeCount = cut ? pasteboard.changeCount : nil
        archiveChangeCount = nil
        copiedArchiveEntries = []
        lastSeenChangeCount = pasteboard.changeCount
        postChange()
    }

    func writeArchiveEntries(_ entries: [(archive: URL, innerPath: String, isDirectory: Bool)]) {
        guard !entries.isEmpty else { return }
        pasteboard.clearContents()
        let names = entries.map { ($0.innerPath as NSString).lastPathComponent }.joined(separator: "\n")
        pasteboard.setString(names, forType: .string)
        cutChangeCount = nil
        archiveChangeCount = pasteboard.changeCount
        copiedArchiveEntries = entries
        lastSeenChangeCount = pasteboard.changeCount
        postChange()
    }

    var fileURLs: [URL] {
        pasteboard.readObjects(forClasses: [NSURL.self], options: readOptions) as? [URL] ?? []
    }

    var hasArchiveEntries: Bool {
        archiveChangeCount != nil && archiveChangeCount == pasteboard.changeCount && !copiedArchiveEntries.isEmpty
    }

    var archiveEntries: [(archive: URL, innerPath: String, isDirectory: Bool)] {
        hasArchiveEntries ? copiedArchiveEntries : []
    }

    var hasFiles: Bool {
        hasArchiveEntries || pasteboard.canReadObject(forClasses: [NSURL.self], options: readOptions)
    }

    var isCut: Bool { cutChangeCount != nil && cutChangeCount == pasteboard.changeCount }

    /// Paths of items waiting to be moved — shown dimmed, like Explorer.
    var cutPaths: Set<String> { isCut ? Set(fileURLs.map(\.pathKey)) : [] }

    /// After a cut is pasted, Explorer empties the clipboard (unless the user already copied something else).
    func clearAfterMove() {
        let wasCurrentCut = isCut
        cutChangeCount = nil
        archiveChangeCount = nil
        copiedArchiveEntries = []
        if wasCurrentCut {
            pasteboard.clearContents()
            lastSeenChangeCount = pasteboard.changeCount
        }
        postChange()
    }

    /// Cancels a pending Cut (Escape in Explorer) so cut items return to normal opacity.
    func cancelCut() {
        guard isCut else { return }
        cutChangeCount = nil
        postChange()
    }

    func copyText(_ text: String) {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        cutChangeCount = nil
        archiveChangeCount = nil
        copiedArchiveEntries = []
        lastSeenChangeCount = pasteboard.changeCount
        postChange()
    }

    /// Call when the app becomes active, to notice copies made in other apps.
    func checkForExternalChanges() {
        guard pasteboard.changeCount != lastSeenChangeCount else { return }
        lastSeenChangeCount = pasteboard.changeCount
        postChange()
    }

    private func postChange() {
        NotificationCenter.default.post(name: .arborClipboardChanged, object: self)
    }
}
