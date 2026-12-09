import NotebookDomain
import PencilKit
import UIKit

/// The live `PKCanvasView`s of the editor's pages, whichever way the notebook moves between them.
///
/// A canvas belongs to one page for its whole life and is discarded when its page goes out of reach, so undo can
/// never apply one page's history to another. Drawings never pass through SwiftUI state: every change goes straight
/// to the session.
final class LiveCanvases {
    /// Where the last stroke ended, in the coordinates of `coordinateSpace`; the palette at the pen tip opens there
    /// when the pencil is away from the screen.
    private(set) var lastStrokePoint: CGPoint?
    /// Whether a tool is on a page right now, from the first point of a stroke to its last.
    private(set) var isDrawing = false
    /// Lets the page-turning surface turn its swipes off while a stroke is in progress.
    var onDrawingChange: (() -> Void)?
    /// Follows Settings › Apple Pencil › Only Draw with Apple Pencil, read again when the scene becomes active.
    private(set) var fingersDraw = !UIPencilInteraction.prefersPencilOnlyDrawing

    private let session: EditorSession
    private let palette: ToolPaletteModel
    private weak var coordinateSpace: UIView?
    private var canvases: [PageCanvasView] = []

    // Canvases get a delegate that implements no scroll-view callbacks, so PencilKit keeps full control of its
    // own zooming and scrolling.
    private lazy var inkObserver = InkObserver { [weak self] canvas in
        self?.canvasDrawingDidChange(canvas)
    } onToolUse: { [weak self] isDrawing in
        self?.isDrawing = isDrawing
        self?.onDrawingChange?()
    }

    init(session: EditorSession, palette: ToolPaletteModel, coordinateSpace: UIView) {
        self.session = session
        self.palette = palette
        self.coordinateSpace = coordinateSpace
    }

    var count: Int {
        canvases.count
    }

    func attach(to pageView: PageView) {
        guard pageView.canvas == nil else {
            return
        }
        let canvas = PageCanvasView()
        canvas.pageID = pageView.page?.id
        canvas.delegate = inkObserver
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.showsVerticalScrollIndicator = false
        canvas.showsHorizontalScrollIndicator = false
        canvas.contentInsetAdjustmentBehavior = .never
        canvas.drawingPolicy = drawingPolicy
        canvas.maximumSupportedContentVersion = InkCodec.maximumContentVersion
        canvas.tool = palette.currentTool
        canvas.isRulerActive = palette.isRulerActive
        pageView.attach(canvas)
        canvases.append(canvas)
        if let pageID = canvas.pageID {
            loadInk(of: pageID, into: canvas, on: pageView)
        }
    }

    /// Replaces the page's canvas with an image of its ink and forgets the canvas's undo history.
    ///
    /// Strokes on the next-page outline whose page could not be created live only in its canvas, so the page is
    /// tried once more before the canvas goes; the task keeps the canvas until the strokes reach the session.
    func discard(of pageView: PageView, displayScale: CGFloat) {
        guard let canvas = pageView.canvas else {
            return
        }
        if canvas.holdsInkWithoutPage {
            createPage(from: canvas)
        }
        let image = pageView.page.flatMap { session.inkImage(for: $0, scale: pageView.scale * displayScale) }
        canvas.delegate = nil
        session.undoManager.removeAllActions(withTarget: canvas)
        session.undoHistoryDidChange()
        canvases.removeAll { $0 === canvas }
        pageView.detachCanvas(leaving: image)
    }

    /// Ends the stroke or lasso path a finger has started, without keeping it, when the touch turns out to be for
    /// something else, such as moving an image.
    func cancelToolUse() {
        for canvas in canvases where canvas.drawingGestureRecognizer.state != .possible {
            canvas.drawingGestureRecognizer.isEnabled = false
            canvas.drawingGestureRecognizer.isEnabled = true
        }
    }

    func apply(tool: any PKTool, isRulerActive: Bool) {
        for canvas in canvases {
            canvas.tool = tool
            canvas.isRulerActive = isRulerActive
        }
    }

    /// Reads Only Draw with Apple Pencil again. Returns whether it changed.
    @discardableResult
    func updateInputPolicy() -> Bool {
        let fingersDraw = !UIPencilInteraction.prefersPencilOnlyDrawing
        guard fingersDraw != self.fingersDraw else {
            return false
        }
        self.fingersDraw = fingersDraw
        for canvas in canvases {
            canvas.drawingPolicy = drawingPolicy
        }
        return true
    }

    private var drawingPolicy: PKCanvasViewDrawingPolicy {
        fingersDraw ? .anyInput : .pencilOnly
    }

    private func loadInk(of pageID: Page.ID, into canvas: PageCanvasView, on pageView: PageView) {
        canvas.isLoadingInk = true
        canvas.isDrawingEnabled = false
        Task {
            let ink = await session.ink(for: pageID)
            guard canvas.pageID == pageID, canvas.superview != nil else {
                return
            }
            switch ink {
            case .editable(let drawing):
                canvas.drawing = drawing
                canvas.isDrawingEnabled = true
            case .readOnly(let message):
                // Drawing stays disabled, so ink this system cannot read is never overwritten.
                pageView.showUnavailable(message)
            }
            canvas.isLoadingInk = false
        }
    }

    private func canvasDrawingDidChange(_ canvas: PageCanvasView) {
        guard !canvas.isLoadingInk else {
            return
        }
        if let lastStroke = canvas.drawing.strokes.last, let coordinateSpace {
            let bounds = lastStroke.renderBounds
            let point = CGPoint(x: bounds.maxX * canvas.zoomScale, y: bounds.maxY * canvas.zoomScale)
            lastStrokePoint = canvas.convert(point, to: coordinateSpace)
        }
        if let pageID = canvas.pageID {
            session.drawingDidChange(canvas.drawing, on: pageID)
        } else {
            createPage(from: canvas)
        }
    }

    /// The first stroke on the next-page outline makes it a real page. If that fails, the session shows the
    /// error and the strokes stay on the outline; the next stroke tries again.
    private func createPage(from canvas: PageCanvasView) {
        guard !canvas.isCreatingPage, !canvas.drawing.strokes.isEmpty else {
            return
        }
        canvas.isCreatingPage = true
        Task {
            defer { canvas.isCreatingPage = false }
            guard let page = await session.appendPage() else {
                return
            }
            canvas.pageID = page.id
            session.drawingDidChange(canvas.drawing, on: page.id)
        }
    }
}

private final class InkObserver: NSObject, PKCanvasViewDelegate {
    private let onChange: (PageCanvasView) -> Void
    private let onToolUse: (Bool) -> Void

    init(onChange: @escaping (PageCanvasView) -> Void, onToolUse: @escaping (Bool) -> Void) {
        self.onChange = onChange
        self.onToolUse = onToolUse
    }

    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
        if let canvas = canvasView as? PageCanvasView {
            onChange(canvas)
        }
    }

    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {
        onToolUse(true)
    }

    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {
        onToolUse(false)
    }
}
