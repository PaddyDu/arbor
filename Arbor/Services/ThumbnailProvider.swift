import AppKit
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// Generates Quick Look thumbnails for the larger icon views (photos, videos, PDFs).
final class ThumbnailProvider {
    static let shared = ThumbnailProvider()
    private let cache = NSCache<NSString, NSImage>()
    private let lock = NSLock()
    private var keysByPath: [String: Set<NSString>] = [:]

    init() {
        cache.countLimit = 400
    }

    static func wantsThumbnail(_ item: FileItem) -> Bool {
        guard !item.isArchiveEntry, !item.isFolder, let type = item.contentType else { return false }
        return type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .pdf)
    }

    func cacheKey(for url: URL, size: CGFloat, scale: CGFloat = 2, modified: Date? = nil) -> NSString {
        "\(url.pathKey)#\(Int(size))@\(Int(scale.rounded()))#\(modified?.timeIntervalSinceReferenceDate ?? 0)" as NSString
    }

    func cachedThumbnail(for url: URL, size: CGFloat, scale: CGFloat = 2, modified: Date? = nil) -> NSImage? {
        cache.object(forKey: cacheKey(for: url, size: size, scale: scale, modified: modified))
    }

    func store(_ image: NSImage, for url: URL, size: CGFloat, scale: CGFloat = 2, modified: Date? = nil) {
        let key = cacheKey(for: url, size: size, scale: scale, modified: modified)
        cache.setObject(image, forKey: key)
        lock.lock()
        keysByPath[url.pathKey, default: []].insert(key)
        lock.unlock()
    }

    func invalidate(urls: [URL]) {
        lock.lock()
        let keysToRemove = urls.flatMap { keysByPath.removeValue(forKey: $0.pathKey) ?? [] }
        lock.unlock()
        for key in keysToRemove {
            cache.removeObject(forKey: key)
        }
    }

    func invalidateAll() {
        cache.removeAllObjects()
        lock.lock()
        keysByPath.removeAll()
        lock.unlock()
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
