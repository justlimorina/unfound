import AppKit
import Foundation
import QuickLookThumbnailing

@MainActor
public final class IconCache {
    public static let shared = IconCache()

    private let iconCache = NSCache<NSString, NSImage>()
    private let thumbCache = NSCache<NSString, NSImage>()

    private init() {
        iconCache.countLimit = 800
        thumbCache.countLimit = 400
    }

    public func icon(for url: URL, size: CGFloat = 20) -> NSImage {
        let key = "\(url.path)#\(Int(size))" as NSString
        if let cached = iconCache.object(forKey: key) {
            return cached
        }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: size, height: size)
        iconCache.setObject(img, forKey: key)
        return img
    }

    public func thumbnail(for url: URL, size: CGFloat = 64, completion: @escaping @MainActor (NSImage) -> Void) {
        let keyString = "\(url.path)#thumb#\(Int(size))"
        if let cached = thumbCache.object(forKey: keyString as NSString) {
            completion(cached)
            return
        }

        let scale = NSScreen.main?.backingScaleFactor ?? 2.0
        Self.fetchThumbnailCGImageOffMain(url: url, size: size, scale: scale) { cgImage in
            Task { @MainActor in
                if let cgImage {
                    let image = NSImage(cgImage: cgImage, size: NSSize(width: size, height: size))
                    self.thumbCache.setObject(image, forKey: keyString as NSString)
                    completion(image)
                } else {
                    completion(self.icon(for: url, size: size))
                }
            }
        }
    }

    /// Runs QuickLookThumbnailing completely off `@MainActor` and passes Sendable `CGImage?` back,
    /// avoiding Swift 6 main-queue assertion crashes on `QLThumbnailGenerator.response`.
    private nonisolated static func fetchThumbnailCGImageOffMain(
        url: URL,
        size: CGFloat,
        scale: CGFloat,
        completion: @escaping @Sendable (CGImage?) -> Void
    ) {
        let request = QLThumbnailGenerator.Request(
            fileAt: url,
            size: CGSize(width: size, height: size),
            scale: scale,
            representationTypes: .all
        )
        QLThumbnailGenerator.shared.generateBestRepresentation(for: request) { representation, _ in
            completion(representation?.cgImage)
        }
    }
}
