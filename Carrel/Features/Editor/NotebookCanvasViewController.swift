import NotebookData
import NotebookDomain
import PencilKit
import UIKit
import UniformTypeIdentifiers

/// The writing surface of a notebook that scrolls: pages stacked vertically in a zoomable scroll view.
///
/// Only pages near the visible area get a live `PKCanvasView`, which keeps memory flat for long notebooks.
final class NotebookCanvasViewController: UIViewController, WritingSurface {
    var onShowPalette: ((CGPoint?) -> Void)?

    var topBarHeight: CGFloat {
        get { stackView.topBarHeight }
        set {
            stackView.topBarHeight = newValue
            scrollToInitialPage()
        }
    }

    private let session: EditorSession
    private let palette: ToolPaletteModel
    private let stackView = PageStackView()
    private var pageViews: [PageView] = []
    private var displayedPages: [Page] = []
    /// The page the notebook was on before it switched from turning pages; the stack scrolls there once it is laid
    /// out in the window under the top bar.
    private var initialPageIndex: Int?

    private let maximumLiveCanvases = 4

    private lazy var canvases = LiveCanvases(session: session, palette: palette, coordinateSpace: view)
    private lazy var undoGestures = UndoGestures(session: session)
    private lazy var imageEditor = ImageEditor(session: session, palette: palette, canvases: canvases)
    private lazy var pencilHandler = PencilInteractionHandler(palette: palette) { [weak self] hoverLocation in
        self?.showPalette(near: hoverLocation)
    }

    init(session: EditorSession, palette: ToolPaletteModel) {
        self.session = session
        self.palette = palette
        self.initialPageIndex = session.currentPageIndex > 0 ? session.currentPageIndex : nil
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// PencilKit registers undo with the nearest undo manager in the responder chain; one per notebook keeps
    /// the history scoped to the notebook being edited.
    override var undoManager: UndoManager? {
        session.undoManager
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        stackView.frame = view.bounds
        stackView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        stackView.fingersDraw = canvases.fingersDraw
        stackView.onVisibleAreaChange = { [weak self] in
            self?.updateLiveCanvases()
        }
        view.addSubview(stackView)
        undoGestures.install(on: stackView)

        imageEditor.stack = { [weak self] in
            self?.stackView
        }
        imageEditor.onSelect = { [weak self] in
            self?.becomeFirstResponder()
        }
        imageEditor.install(on: view)
        stackView.yieldsPan = { [weak self] pan in
            self?.imageEditor.holdsSelection(pan) == true
        }
        stackView.yieldsPinch = { [weak self] pinch in
            self?.imageEditor.holdsSelection(pinch) == true
        }
        canvases.onDrawingChange = { [weak self] in
            self?.drawingDidChange()
        }
        pasteConfiguration = UIPasteConfiguration(acceptableTypeIdentifiers: [UTType.image.identifier])

        let pencilInteraction = UIPencilInteraction()
        pencilInteraction.delegate = pencilHandler
        view.addInteraction(pencilInteraction)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(sceneDidActivate),
            name: UIScene.didActivateNotification,
            object: nil
        )
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        scrollToInitialPage()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Paste from the keyboard and the Edit menu reaches the surface through the responder chain.
        becomeFirstResponder()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        pageViews.forEach { $0.releaseInkImage() }
        session.releaseDecodedImages()
    }

    // MARK: Editing images

    override var canBecomeFirstResponder: Bool {
        true
    }

    override func paste(itemProviders: [NSItemProvider]) {
        imageEditor.paste(itemProviders)
    }

    func show(selectedImage: ImageSelection?) {
        imageEditor.show(selectedImage, on: pageViews)
    }

    func place(_ image: ImportedImage) {
        imageEditor.placeInView(image)
        becomeFirstResponder()
    }

    /// Writing on the page leaves the image that was selected.
    private func drawingDidChange() {
        // A lasso path a finger starts on the selected image is the start of moving it.
        if canvases.isDrawing, !imageEditor.isTouchingSelection {
            session.select(nil)
        }
    }

    // MARK: Updates from SwiftUI

    func show(_ pages: [Page]) {
        guard pages != displayedPages else {
            return
        }
        displayedPages = pages

        var existing: [Page.ID: PageView] = [:]
        var outline: PageView?
        for pageView in pageViews {
            if let id = pageView.page?.id ?? pageView.canvas?.pageID {
                existing[id] = pageView
            } else {
                outline = pageView
            }
        }

        var updated: [PageView] = []
        for page in pages {
            let pageView = existing.removeValue(forKey: page.id) ?? makePageView()
            let wasOutline = pageView.page == nil
            pageView.page = page
            if wasOutline {
                pageView.pageDidMaterialize()
            }
            updated.append(pageView)
        }
        for removed in existing.values {
            canvases.discard(of: removed, displayScale: traitCollection.displayScale)
            removed.removeFromSuperview()
        }

        let outlineView = outline ?? makePageView()
        outlineView.page = nil
        outlineView.outlinePaper = pages.last?.paper ?? session.notebook.defaultPaper
        outlineView.outlineSize = pages.last?.size ?? session.notebook.defaultPageSize
        updated.append(outlineView)

        pageViews = updated
        stackView.setPageViews(updated)
    }

    private func makePageView() -> PageView {
        let pageView = PageView()
        imageEditor.prepare(pageView)
        return pageView
    }

    func apply(tool: any PKTool, isRulerActive: Bool) {
        canvases.apply(tool: tool, isRulerActive: isRulerActive)
    }

    /// Zooms as the View menu asks, keeping the spot of paper at the centre of the screen in place.
    func perform(_ command: PageStackLayout.ZoomCommand) {
        stackView.perform(command)
    }

    /// Scrolls to the next or previous page; past the last page is the next-page outline.
    func turn(_ turn: PageTurn) {
        // The session's index never names the next-page outline, so from the outline it would skip the last page.
        let current =
            stackView.layout.flatMap {
                $0.mostVisiblePage(in: stackView.visibleDocumentRect, among: pageViews.count)
            } ?? session.currentPageIndex
        let target = current + (turn == .next ? 1 : -1)
        guard pageViews.indices.contains(target) else {
            return
        }
        stackView.scroll(toPageAt: target, animated: !UIAccessibility.isReduceMotionEnabled)
    }

    func show(page pageID: Page.ID) {
        guard let index = pageViews.firstIndex(where: { $0.page?.id == pageID }) else {
            return
        }
        stackView.scroll(toPageAt: index, animated: true)
    }

    func discardCanvases() {
        for pageView in pageViews {
            canvases.discard(of: pageView, displayScale: traitCollection.displayScale)
        }
    }

    private func scrollToInitialPage() {
        guard
            let index = initialPageIndex,
            pageViews.indices.contains(index),
            stackView.layout != nil,
            view.window != nil,
            topBarHeight > 0
        else {
            return
        }
        initialPageIndex = nil
        stackView.scroll(toPageAt: index, animated: false)
    }

    // MARK: Live canvases

    private func updateLiveCanvases() {
        guard let layout = stackView.layout, layout.pageFrames.count == pageViews.count else {
            return
        }
        let visible = stackView.visibleDocumentRect
        let live = Set(layout.pagesNear(visible, limit: maximumLiveCanvases))
        // Images are decoded a little further out than canvases are made, so they are there when a page scrolls in.
        let withImages = Set(
            layout.pagesNear(visible.insetBy(dx: 0, dy: -visible.height / 2), limit: maximumLiveCanvases * 2)
        )
        for (index, pageView) in pageViews.enumerated() {
            pageView.imagesView.keepsImages = withImages.contains(index)
            if live.contains(index) {
                canvases.attach(to: pageView)
            } else if let canvas = pageView.canvas, !canvas.holdsInkWithoutPage {
                canvases.discard(of: pageView, displayScale: traitCollection.displayScale)
            }
        }
        // Until the stack has scrolled to the page the notebook was on, the first page is in view.
        guard initialPageIndex == nil else {
            return
        }
        let current = layout.mostVisiblePage(in: visible, among: displayedPages.count) ?? 0
        if session.currentPageIndex != current {
            session.currentPageIndex = current
        }
    }

    /// Without a hover position (the pencil is away from the screen) the palette opens where writing stopped.
    /// Before the first stroke there is no such point, and the palette opens beside the main palette.
    private func showPalette(near hoverLocation: CGPoint?) {
        onShowPalette?(hoverLocation ?? canvases.lastStrokePoint)
    }

    // MARK: Input

    @objc private func sceneDidActivate() {
        if canvases.updateInputPolicy() {
            stackView.fingersDraw = canvases.fingersDraw
        }
    }
}
