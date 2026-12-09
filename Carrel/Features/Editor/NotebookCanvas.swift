import SwiftUI

/// Bridges the UIKit writing surface into SwiftUI. PencilKit drawings never pass through SwiftUI state:
/// only page structure, the current tool and requests to zoom or go to a page do.
struct NotebookCanvas<Surface: WritingSurface>: UIViewControllerRepresentable {
    let session: EditorSession
    let palette: ToolPaletteModel
    let topBarHeight: CGFloat
    let onShowPalette: (CGPoint?) -> Void

    func makeUIViewController(context: Context) -> Surface {
        let controller = Surface(session: session, palette: palette)
        controller.onShowPalette = onShowPalette
        return controller
    }

    func updateUIViewController(_ controller: Surface, context: Context) {
        controller.topBarHeight = topBarHeight
        controller.show(session.pages)
        controller.show(selectedImage: session.selectedImage)
        controller.apply(tool: palette.currentTool, isRulerActive: palette.isRulerActive)
        // State must not change while SwiftUI is updating views, so each request is cleared right after.
        if let command = session.zoomCommand {
            controller.perform(command)
            Task { session.zoomCommand = nil }
        }
        if let turn = session.pageTurn {
            controller.turn(turn)
            Task { session.pageTurn = nil }
        }
        if let target = session.scrollTarget {
            controller.show(page: target)
            Task { session.scrollTarget = nil }
        }
        if let image = session.imageToPlace {
            controller.place(image)
            Task { session.imageToPlace = nil }
        }
    }

    /// Switching between turning and scrolling replaces the surface. Its canvases go with their undo history, which
    /// could otherwise act on canvases that no longer show a page; their drawings are already in the session, and
    /// strokes on the next-page outline get one more try at becoming a page.
    static func dismantleUIViewController(_ controller: Surface, coordinator: ()) {
        controller.discardCanvases()
    }
}
