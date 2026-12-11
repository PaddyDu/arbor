import Darwin
import Foundation

/// One primitive change to the file system.
enum FileOp {
    case copy(URL, URL)
    case move(URL, URL)
    case trash(URL)
    case createFolder(URL)
    case createFile(URL)
    case remove(URL)
    /// Removes a folder only if it's empty (what's left of a source folder after a merge-move).
    case removeEmptyFolder(URL)
    /// Recreates a folder removed during merge-move so Redo can remove it with `rmdir` rather than trashing.
    case recreateFolder(URL)

    var itemName: String {
        switch self {
        case .copy(let url, _), .move(let url, _), .trash(let url), .createFolder(let url), .createFile(let url), .remove(let url), .removeEmptyFolder(let url), .recreateFolder(let url):
            return url.lastPathComponent
        }
    }
}

/// What an applied `FileOp` actually did — enough information to undo it.
enum FileChange {
    case copied(from: URL, to: URL)
    case moved(from: URL, to: URL)
    case trashed(original: URL, trashURL: URL?)
    case created(URL)
    case removedEmptyFolder(URL)
    case recreatedFolder(URL)

    /// The operation that reverses this change (nil when it can't be undone).
    var inverse: FileOp? {
        switch self {
        case .copied(_, let to): return .trash(to)
        case .moved(let from, let to):
            if from.parentFolder.isAnyTrashFolder && !to.parentFolder.isAnyTrashFolder {
                return .trash(to)
            }
            return .move(to, from)
        case .trashed(let original, let trashURL): return trashURL.map { .move($0, original) }
        case .created(let url): return .trash(url)
        case .removedEmptyFolder(let url): return .recreateFolder(url)
        case .recreatedFolder(let url): return .removeEmptyFolder(url)
        }
    }

    /// The item this change produced, if any (used to select pasted or created items).
    var resultURL: URL? {
        switch self {
        case .copied(_, let to), .moved(_, let to): return to
        case .created(let url), .recreatedFolder(let url): return url
        case .trashed, .removedEmptyFolder: return nil
        }
    }

    var affectedFolders: [URL] {
        switch self {
        case .copied(let from, let to), .moved(let from, let to): return [from.parentFolder, to.parentFolder]
        case .trashed(let original, _): return [original.parentFolder]
        case .created(let url), .removedEmptyFolder(let url), .recreatedFolder(let url): return [url.parentFolder]
        }
    }
}

/// Applies `FileOp`s synchronously. Safe to use from any thread with its own `FileManager`.
struct FileOpEngine {
    let fileManager: FileManager

    func apply(_ op: FileOp, progress: OperationProgress? = nil) throws -> FileChange? {
        switch op {
        case let .copy(source, destination):
            if let progress {
                try copyWithProgress(from: source, to: destination, progress: progress)
            } else {
                try fileManager.copyItem(at: source, to: destination)
            }
            return .copied(from: source, to: destination)
        case let .move(source, destination):
            let parent = destination.deletingLastPathComponent()
            if !fileManager.fileExists(atPath: parent.path) {
                try fileManager.createDirectory(at: parent, withIntermediateDirectories: true)
            }
            try fileManager.moveItem(at: source, to: destination)
            return .moved(from: source, to: destination)
        case let .trash(url):
            var resulting: NSURL?
            try fileManager.trashItem(at: url, resultingItemURL: &resulting)
            return .trashed(original: url, trashURL: resulting as URL?)
        case let .createFolder(url):
            try fileManager.createDirectory(at: url, withIntermediateDirectories: false)
            return .created(url)
        case let .createFile(url):
            try Data().write(to: url, options: .withoutOverwriting)
            return .created(url)
        case let .remove(url):
            try fileManager.removeItem(at: url)
            return nil
        case let .removeEmptyFolder(url):
            let leftovers = try fileManager.contentsOfDirectory(atPath: url.path)
            // Finder's .DS_Store doesn't count as content.
            guard leftovers.allSatisfy({ $0 == ".DS_Store" }) else { return nil }
            if leftovers.contains(".DS_Store") {
                try fileManager.removeItem(at: url.appendingPathComponent(".DS_Store"))
            }
            if rmdir(url.path) != 0 {
                let code = errno
                if code == ENOTEMPTY || code == EEXIST { return nil }
                throw POSIXError(POSIXErrorCode(rawValue: code) ?? .EIO)
            }
            return .removedEmptyFolder(url)
        case let .recreateFolder(url):
            try fileManager.createDirectory(at: url, withIntermediateDirectories: false)
            return .recreatedFolder(url)
        }
    }

    private final class CopyCallbackContext {
        let progress: OperationProgress
        let baseCompletedBytes: Int64
        var currentFileBaseBytes: Int64 = 0
        var lastCurrentFileCopied: Int64 = 0

        init(progress: OperationProgress, baseCompletedBytes: Int64) {
            self.progress = progress
            self.baseCompletedBytes = baseCompletedBytes
        }
    }

    private func copyWithProgress(from source: URL, to destination: URL, progress: OperationProgress) throws {
        if progress.isCancelled { throw CocoaError(.userCancelled) }
        var st = stat()
        guard lstat(source.path, &st) == 0 else {
            try fileManager.copyItem(at: source, to: destination)
            return
        }
        let mode = st.st_mode & S_IFMT
        // Symlinks and tiny files use FileManager directly; large regular files and folders stream via copyfile(3).
        if mode == S_IFLNK || (mode == S_IFREG && st.st_size < 256 * 1024) {
            try fileManager.copyItem(at: source, to: destination)
            if mode == S_IFREG {
                progress.advanceBytes(by: Int64(st.st_size))
            }
            return
        }
        guard let state = copyfile_state_alloc() else {
            try fileManager.copyItem(at: source, to: destination)
            return
        }
        defer { copyfile_state_free(state) }

        let context = CopyCallbackContext(progress: progress, baseCompletedBytes: progress.snapshot.completedBytes)
        let contextPtr = Unmanaged.passUnretained(context).toOpaque()
        let callback: @convention(c) (Int32, Int32, copyfile_state_t?, UnsafePointer<CChar>?, UnsafePointer<CChar>?, UnsafeMutableRawPointer?) -> Int32 = { what, stage, state, srcPath, _, ctx in
            guard let ctx else { return COPYFILE_CONTINUE }
            let box = Unmanaged<CopyCallbackContext>.fromOpaque(ctx).takeUnretainedValue()
            if box.progress.isCancelled {
                return COPYFILE_QUIT
            }
            if what == COPYFILE_RECURSE_FILE, stage == COPYFILE_START {
                box.currentFileBaseBytes += box.lastCurrentFileCopied
                box.lastCurrentFileCopied = 0
                if let srcPath {
                    let name = (String(cString: srcPath) as NSString).lastPathComponent
                    box.progress.updateCurrentName(name)
                }
            } else if what == COPYFILE_RECURSE_FILE, stage == COPYFILE_FINISH {
                if box.lastCurrentFileCopied == 0, let srcPath {
                    var childSt = stat()
                    if lstat(srcPath, &childSt) == 0, (childSt.st_mode & S_IFMT) == S_IFREG {
                        box.currentFileBaseBytes += Int64(childSt.st_size)
                        box.progress.setCompletedBytes(box.baseCompletedBytes + box.currentFileBaseBytes)
                    }
                } else {
                    box.currentFileBaseBytes += box.lastCurrentFileCopied
                    box.lastCurrentFileCopied = 0
                }
            } else if what == COPYFILE_COPY_DATA, let state {
                var copied: off_t = 0
                if copyfile_state_get(state, UInt32(COPYFILE_STATE_COPIED), &copied) == 0 {
                    box.lastCurrentFileCopied = Int64(copied)
                    box.progress.setCompletedBytes(box.baseCompletedBytes + box.currentFileBaseBytes + Int64(copied))
                }
                if stage == COPYFILE_FINISH {
                    box.currentFileBaseBytes += box.lastCurrentFileCopied
                    box.lastCurrentFileCopied = 0
                }
            }
            return box.progress.isCancelled ? COPYFILE_QUIT : COPYFILE_CONTINUE
        }

        let cbRaw = unsafeBitCast(callback, to: UnsafeRawPointer.self)
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CB), cbRaw)
        copyfile_state_set(state, UInt32(COPYFILE_STATE_STATUS_CTX), contextPtr)

        var flags = copyfile_flags_t(COPYFILE_ALL | COPYFILE_NOFOLLOW_SRC | COPYFILE_EXCL)
        if mode == S_IFDIR {
            flags |= copyfile_flags_t(COPYFILE_RECURSIVE)
        }
        let rc = copyfile(source.path, destination.path, state, flags)
        if rc != 0 {
            let err = errno
            try? fileManager.removeItem(at: destination)
            if progress.isCancelled || err == ECANCELED {
                throw CocoaError(.userCancelled)
            }
            throw POSIXError(POSIXErrorCode(rawValue: err) ?? .EIO)
        }
    }
}

/// A thread-safe progress record shared between a background operation and its progress window.
final class OperationProgress: @unchecked Sendable {
    private let lock = NSLock()
    private var totalCount: Int
    private var indeterminate: Bool
    private var cancelled = false
    private var completed = 0
    private var currentName = ""
    private var statusOverride: String?
    private var totalBytes: Int64 = 0
    private var completedBytes: Int64 = 0
    private var onCancelHandler: (() -> Void)?

    var total: Int { lock.withLock { totalCount } }
    var isIndeterminate: Bool { lock.withLock { indeterminate } }

    init(total: Int, indeterminate: Bool = false, onCancel: (() -> Void)? = nil) {
        self.totalCount = total
        self.indeterminate = indeterminate
        self.onCancelHandler = onCancel
    }

    var isCancelled: Bool { lock.withLock { cancelled } }

    func cancel() {
        let handler = lock.withLock { () -> (() -> Void)? in
            cancelled = true
            let h = onCancelHandler
            onCancelHandler = nil
            return h
        }
        handler?()
    }

    func configure(total: Int, totalBytes: Int64 = 0, indeterminate: Bool = false) {
        lock.withLock {
            self.totalCount = total
            self.totalBytes = max(0, totalBytes)
            self.completedBytes = 0
            self.indeterminate = indeterminate
            self.statusOverride = nil
        }
    }

    func setStatusOverride(_ text: String?) {
        lock.withLock { self.statusOverride = text }
    }

    func update(completed: Int, currentName: String) {
        lock.withLock {
            self.completed = completed
            self.currentName = currentName
        }
    }

    func updateCurrentName(_ name: String) {
        lock.withLock { self.currentName = name }
    }

    func setCompletedBytes(_ bytes: Int64) {
        lock.withLock { self.completedBytes = max(0, bytes) }
    }

    func advanceBytes(by delta: Int64) {
        lock.withLock { self.completedBytes += max(0, delta) }
    }

    var snapshot: (
        completed: Int,
        total: Int,
        currentName: String,
        statusOverride: String?,
        completedBytes: Int64,
        totalBytes: Int64,
        indeterminate: Bool
    ) {
        lock.withLock {
            (completed, totalCount, currentName, statusOverride, completedBytes, totalBytes, indeterminate)
        }
    }
}

extension FileOp: Equatable {}
