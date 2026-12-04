import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// Generates Quick Look thumbnails for the larger icon views (photos, videos, PDFs).
final class ThumbnailProvider: NSObject, NSCacheDelegate {
    private final class Entry {
        let id: UInt64
        let image: NSImage
        let pathKey: String
        let cacheKey: NSString

        init(id: UInt64, image: NSImage, pathKey: String, cacheKey: NSString) {
            self.id = id
            self.image = image
            self.pathKey = pathKey
            self.cacheKey = cacheKey
        }
    }

    static let shared = ThumbnailProvider()
    private let cache = NSCache<NSString, Entry>()
    private let lock = NSLock()
    private var entriesByPath: [String: [NSString: UInt64]] = [:]
    private var nextEntryID: UInt64 = 0

    var trackedPathCount: Int { lock.withLock { entriesByPath.count } }

    init(countLimit: Int = 400) {
        super.init()
        cache.countLimit = countLimit
        cache.delegate = self
    }

    func cache(_ cache: NSCache<AnyObject, AnyObject>, willEvictObject obj: Any) {
        guard let entry = obj as? Entry else { return }
        lock.withLock {
            guard var entries = entriesByPath[entry.pathKey],
                  entries[entry.cacheKey] == entry.id else { return }
            entries.removeValue(forKey: entry.cacheKey)
            if entries.isEmpty {
                entriesByPath.removeValue(forKey: entry.pathKey)
            } else {
                entriesByPath[entry.pathKey] = entries
            }
        }
    }

    static func wantsThumbnail(_ item: FileItem) -> Bool {
        guard !item.isArchiveEntry, !item.isFolder, let type = item.contentType else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .pdf)
    }

    func cacheKey(for url: URL, size: CGFloat, scale: CGFloat = 2, modified: Date? = nil) -> NSString {
        "\(url.pathKey)#\(Int(size))@\(Int(scale.rounded()))#\(modified?.timeIntervalSinceReferenceDate ?? 0)" as NSString
    }

    func cachedThumbnail(for url: URL, size: CGFloat, scale: CGFloat = 2, modified: Date? = nil) -> NSImage? {
        cache.object(forKey: cacheKey(for: url, size: size, scale: scale, modified: modified))?.image
    }

    func store(_ image: NSImage, for url: URL, size: CGFloat, scale: CGFloat = 2, modified: Date? = nil) {
        let key = cacheKey(for: url, size: size, scale: scale, modified: modified)
        let pathKey = url.pathKey
        let entryID: UInt64 = lock.withLock {
            nextEntryID &+= 1
            let id = nextEntryID
            entriesByPath[pathKey, default: [:]][key] = id
            return id
        }
        cache.setObject(Entry(id: entryID, image: image, pathKey: pathKey, cacheKey: key), forKey: key)
    }

    func invalidate(urls: [URL]) {
        let keysToRemove = lock.withLock {
            urls.flatMap { entriesByPath.removeValue(forKey: $0.pathKey)?.keys.map { $0 } ?? [] }
        }
        for key in keysToRemove {
            cache.removeObject(forKey: key)
        }
    }

    func invalidateAll() {
        lock.withLock {
            entriesByPath.removeAll()
        }
        cache.removeAllObjects()
    }

    func requestThumbnail(for url: URL, size: CGFloat, scale: CGFloat, modified: Date? = nil, completion: @escaping (NSImage) -> Void) {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: size, height: size),
            scale: scale,
            representationTypes: .thumbnail
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { [weak self] representation, _ in
            guard let image = representation?.nsImage else { return }
            DispatchQueue.main.async {
                self?.store(image, for: url, size: size, scale: scale, modified: modified)
                completion(image)
            }
        }
    }
}
