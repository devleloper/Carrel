import CoreGraphics
import Foundation
import NotebookDomain

/// Images of a notebook's assets, decoded at the sizes they are shown, shared by its pages, thumbnails and export.
///
/// Sizes are rounded up to a power of two, so a pinch that changes the size a little reuses the image, and the cache
/// gives memory back under pressure on its own.
final class DecodedImages {
    private let cache = NSCache<NSString, CGImage>()
    /// Decodes under way. An asset shown by several placements is decoded once, and they share the one image.
    private var decoding: [NSString: Task<CGImage?, Never>] = [:]
    private let largestSize = 4096

    init() {
        cache.totalCostLimit = 96 * 1024 * 1024
    }

    /// The asset at `url` with its longer side at least `pixelSize`, as far as the asset has pixels to give.
    func image(of assetID: AssetID, at url: URL, pixelSize: CGFloat) async -> CGImage? {
        let size = Self.bucket(for: pixelSize, largest: largestSize)
        let key = "\(assetID.rawValue)-\(size)" as NSString
        if let image = cache.object(forKey: key) {
            return image
        }
        if let decode = decoding[key] {
            return await decode.value
        }
        let decode = Task { await ImageDecoder.image(at: url, maxPixelSize: size) }
        decoding[key] = decode
        let image = await decode.value
        decoding[key] = nil
        if let image {
            cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        }
        return image
    }

    func removeAll() {
        cache.removeAllObjects()
    }

    /// The smallest power of two from 64 up that is at least `pixelSize`, and at most `largest`.
    static func bucket(for pixelSize: CGFloat, largest: Int) -> Int {
        var size = 64
        while CGFloat(size) < pixelSize, size < largest {
            size *= 2
        }
        return min(size, largest)
    }
}
