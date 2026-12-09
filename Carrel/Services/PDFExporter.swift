import NotebookDomain
import PencilKit
import UIKit

/// Exports a notebook as a PDF with paper, images and ink, one PDF page per notebook page.
///
/// Pages are written one at a time, each prepared just before it is drawn, so the decoded images of a long notebook
/// are never in memory all at once.
enum PDFExporter {
    struct Content {
        let page: Page
        let drawing: PKDrawing?
        /// The images the page's placements show; one that could not be loaded is left out of the page.
        var images: [AssetID: CGImage] = [:]
    }

    /// Ink and images are rasterized at three times the page resolution: sharp in print, small on disk.
    static let rasterScale: CGFloat = 3

    static func export(
        title: String,
        pages: [Page],
        content: (Page) async -> Content
    ) async throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(
            path: UUID().uuidString,
            directoryHint: .isDirectory
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "\(fileName(for: title)).pdf")

        let firstSize = pages.first?.size ?? .a4
        var mediaBox = CGRect(x: 0, y: 0, width: firstSize.width, height: firstSize.height)
        let info = [kCGPDFContextTitle as String: title] as CFDictionary
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, info) else {
            throw CocoaError(.fileWriteUnknown)
        }
        for page in pages {
            let content = await content(page)
            draw(content, in: context)
        }
        context.closePDF()
        return url
    }

    private static func draw(_ content: Content, in context: CGContext) {
        let size = content.page.size
        var bounds = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        let mediaBox = Data(bytes: &bounds, count: MemoryLayout<CGRect>.size) as CFData
        context.beginPDFPage([kCGPDFContextMediaBox as String: mediaBox] as CFDictionary)
        // PDF space grows upwards; the renderers draw as UIKit does, from the top left corner down.
        context.saveGState()
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        UIGraphicsPushContext(context)
        PaperRenderer.draw(content.page.paper, pageSize: size, in: bounds, context: context)
        PageImageRenderer.draw(
            content.page.imagePlacements,
            images: content.images,
            pageSize: size,
            in: bounds,
            context: context
        )
        if let drawing = content.drawing, !drawing.strokes.isEmpty {
            InkRenderer.image(of: drawing, on: content.page, scale: rasterScale).draw(in: bounds)
        }
        UIGraphicsPopContext()
        context.restoreGState()
        context.endPDFPage()
    }

    private static func fileName(for title: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:?%*|\"<>")
        let cleaned = title.components(separatedBy: forbidden)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        return cleaned.isEmpty ? String(localized: "Notebook") : cleaned
    }
}
