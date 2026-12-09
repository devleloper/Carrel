import NotebookDomain
import UIKit

/// Draws the images of a page, wherever a page is drawn outside the live editor: thumbnails and exported PDFs.
///
/// Images keep their colors on every paper: unlike ink, a photo has no light and dark variants.
enum PageImageRenderer {
    /// Draws `placements` in order, so a later one covers an earlier one, into `rect`, which shows the whole page.
    /// An image that could not be loaded is left out.
    static func draw(
        _ placements: [ImagePlacement],
        images: [AssetID: CGImage],
        pageSize: PageSize,
        in rect: CGRect,
        context: CGContext
    ) {
        let scale = rect.width / pageSize.width
        UIGraphicsPushContext(context)
        defer { UIGraphicsPopContext() }
        for placement in placements {
            guard let image = images[placement.assetID] else {
                continue
            }
            let frame = placement.frame.cgRect
            context.saveGState()
            context.translateBy(x: rect.minX + frame.midX * scale, y: rect.minY + frame.midY * scale)
            // The context's y axis points down, as on the page, so a positive angle turns clockwise, as stored.
            context.rotate(by: placement.rotation)
            // `UIImage` draws right side up in a context whose y axis points down; a bare `CGImage` would not.
            UIImage(cgImage: image).draw(
                in: CGRect(
                    x: -frame.width * scale / 2,
                    y: -frame.height * scale / 2,
                    width: frame.width * scale,
                    height: frame.height * scale
                )
            )
            context.restoreGState()
        }
    }
}
