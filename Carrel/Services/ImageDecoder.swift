import CoreGraphics
import Foundation
import ImageIO

/// Decodes an image asset at the size it is shown, never at its full size: an asset may be 4096 pixels on a side,
/// about 64 MB once decoded.
nonisolated enum ImageDecoder {
    /// The image at `url` with its longer side at most `maxPixelSize`, decoded off the main actor and ready to draw.
    @concurrent
    static func image(at url: URL, maxPixelSize: Int) async -> CGImage? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else {
            return nil
        }
        let options =
            [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                // Decodes here, off the main actor, instead of the first time the image is drawn.
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: max(maxPixelSize, 1),
            ] as CFDictionary
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    }
}
