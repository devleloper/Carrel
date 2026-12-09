import NotebookData
import NotebookDomain
import UIKit
import UniformTypeIdentifiers

/// Selects, moves, scales, turns and deletes the images on the pages of a writing surface, and places new ones there.
///
/// PencilKit's lasso selects strokes only, so the surface hit-tests the images itself (ADR-07). Every gesture here
/// takes direct touches only: Apple Pencil writes over an image as anywhere else. While fingers draw, a finger edits
/// images only with the lasso; with any other tool it draws, as on the rest of the page.
final class ImageEditor: NSObject {
    /// The stack of pages on screen: every page when the notebook scrolls, the current one when it turns pages.
    var stack: () -> PageStackView? = { nil }
    /// Called when the user selects or places an image, so the surface takes Paste from the keyboard again.
    var onSelect: (() -> Void)?

    private let session: EditorSession
    private let palette: ToolPaletteModel
    private let canvases: LiveCanvases
    private weak var view: UIView?
    private let tap = UITapGestureRecognizer()
    private let pan = UIPanGestureRecognizer()
    private let pinch = UIPinchGestureRecognizer()
    private let rotation = UIRotationGestureRecognizer()
    private var editMenu: UIEditMenuInteraction?
    private var feedback: UICanvasFeedbackGenerator?
    private var drag: Drag?
    /// A finger that came down on the selected image and is still on the screen. While fingers draw with the lasso,
    /// PencilKit starts a lasso path under it before the move begins, and the selection must survive that.
    private weak var selectionTouch: UITouch?
    /// The touches the move, pinch and turn gestures have taken, so that an edit can take them from PencilKit.
    private let editTouches = NSHashTable<UITouch>.weakObjects()

    /// Handles and the image's edge can be touched this far around them, in points on screen.
    private let touchReach: CGFloat = 22
    /// How close, in points on screen, a dragged image's center snaps to the middle of the page.
    private let snapDistance: CGFloat = 8

    /// An image being moved, scaled or turned. The page shows it where the gesture has it; the edit is saved once,
    /// when the gesture ends, as one step of the undo history.
    private struct Drag {
        enum Kind {
            case move
            case resize
            case transform
        }

        let kind: Kind
        let selection: ImageSelection
        let pageView: PageView
        let start: ImagePlacement
        /// Where the finger went down, in page points.
        let startPoint: CGPoint
        var frame: PageRect
        var rotation: Double
        /// The pinch's scale and the turn of a two-finger edit, each kept when its gesture ends before the other.
        var factor: CGFloat = 1
        var angle: CGFloat = 0
        var isSnapped = false
    }

    init(session: EditorSession, palette: ToolPaletteModel, canvases: LiveCanvases) {
        self.session = session
        self.palette = palette
        self.canvases = canvases
        super.init()
    }

    func install(on view: UIView) {
        self.view = view
        for gesture in [tap, pan, pinch, rotation] as [UIGestureRecognizer] {
            gesture.allowedTouchTypes = PageStackView.directTouchTypes
            gesture.delegate = self
            view.addGestureRecognizer(gesture)
        }
        tap.addTarget(self, action: #selector(tapped))
        pan.maximumNumberOfTouches = 1
        pan.addTarget(self, action: #selector(panned))
        pinch.addTarget(self, action: #selector(pinched))
        rotation.addTarget(self, action: #selector(pinched))
        let editMenu = UIEditMenuInteraction(delegate: self)
        view.addInteraction(editMenu)
        self.editMenu = editMenu
        view.addInteraction(UIDropInteraction(delegate: self))
        feedback = UICanvasFeedbackGenerator(view: view)
    }

    /// Gives a page view the means to decode its images.
    func prepare(_ pageView: PageView) {
        pageView.imagesView.loadImage = { [weak session] assetID, pixelSize in
            await session?.image(of: assetID, pixelSize: pixelSize)
        }
    }

    /// Shows the selection on the pages.
    func show(_ selection: ImageSelection?, on pageViews: [PageView]) {
        for pageView in pageViews {
            pageView.selectedPlacementID = pageView.page?.id == selection?.pageID ? selection?.placementID : nil
        }
        if selection == nil {
            editMenu?.dismissMenu()
        }
    }

    /// Whether a finger is on the selected image, so a stroke or lasso path starting now belongs to moving it.
    var isTouchingSelection: Bool {
        guard let phase = selectionTouch?.phase else {
            return false
        }
        return phase != .ended && phase != .cancelled
    }

    /// Whether a gesture of the scroll view or of the page curl, which started on the selected image, should leave
    /// the touch to the image instead of scrolling, zooming or turning the page. A drag with two fingers scrolls,
    /// wherever it starts: it is the only way to scroll while fingers draw.
    func holdsSelection(_ gesture: UIGestureRecognizer) -> Bool {
        guard let view else {
            return false
        }
        if let pan = gesture as? UIPanGestureRecognizer, pan !== self.pan, pan.numberOfTouches > 1 {
            return false
        }
        var start = gesture.location(in: view)
        if let pan = gesture as? UIPanGestureRecognizer {
            let translation = pan.translation(in: view)
            start = CGPoint(x: start.x - translation.x, y: start.y - translation.y)
        }
        return holdsSelection(at: start, in: view)
    }

    /// Whether a gesture starting at `point`, in `coordinateSpace`, belongs to the selected image.
    func holdsSelection(at point: CGPoint, in coordinateSpace: UIView) -> Bool {
        guard let view, isEditingAllowed else {
            return false
        }
        return selectedTarget(at: coordinateSpace.convert(point, to: view), reach: touchReach * 2) != nil
    }

    // MARK: Placing images

    /// Places an image in the middle of what is in view: on the page there, or on a new page when the next-page outline
    /// is there.
    func placeInView(_ image: ImportedImage) {
        guard let stack = stack(), let target = visibleCenter(of: stack) else {
            return
        }
        if let page = target.pageView.page {
            place(image, on: page, center: target.point)
            return
        }
        Task {
            guard let page = await session.appendPage() else {
                return
            }
            place(image, on: page, center: target.point)
            // When pages turn, the outline stays on screen after the page is made; the editor turns back to it.
            session.scrollTarget = page.id
        }
    }

    /// Stores and places the images a paste brings, in the middle of what is in view.
    func paste(_ itemProviders: [NSItemProvider]) {
        for provider in itemProviders where provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            load(provider) { [weak self] image in
                self?.placeInView(image)
            }
        }
    }

    private func place(_ image: ImportedImage, on page: Page, center: CGPoint) {
        let frame = ImagePlacementGeometry.initialFrame(
            pixelWidth: image.pixelWidth,
            pixelHeight: image.pixelHeight,
            pageSize: page.size,
            center: center
        )
        session.addImage(ImagePlacement(assetID: image.assetID, frame: frame), to: page.id)
        onSelect?()
    }

    /// Reads an image from a paste or a drop as the bytes it came in, so a HEIC or a PNG is not encoded twice.
    private func load(_ provider: NSItemProvider, then place: @escaping @MainActor (ImportedImage) -> Void) {
        _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, _ in
            Task { @MainActor in
                guard let self else {
                    return
                }
                guard let data else {
                    self.session.errorMessage = UserFacingError.message(for: NotebookStoreError.imageUnreadable)
                    return
                }
                if let image = await self.session.importImage(data) {
                    place(image)
                }
            }
        }
    }

    /// The middle of the part of the stack that is not under the top bar, on the page vertically nearest to it.
    private func visibleCenter(of stack: PageStackView) -> (pageView: PageView, point: CGPoint)? {
        guard let layout = stack.layout, layout.pageFrames.count == stack.pageViews.count else {
            return nil
        }
        var visible = stack.visibleDocumentRect
        let barHeight = min(stack.adjustedContentInset.top, visible.height / 2)
        visible.origin.y += barHeight
        visible.size.height -= barHeight
        guard let anchor = layout.anchor(at: CGPoint(x: visible.midX, y: visible.midY)) else {
            return nil
        }
        let pageView = stack.pageViews[anchor.pageIndex]
        let size = pageView.pageSize
        let point = CGPoint(
            x: min(max(anchor.point.x, 0), size.width),
            y: min(max(anchor.point.y, 0), size.height)
        )
        return (pageView, point)
    }

    // MARK: Hit testing

    private var isEditingAllowed: Bool {
        !canvases.fingersDraw || palette.selection == .lasso
    }

    /// The page under `point`, in the surface's view, and the point on it in page points.
    private func page(at point: CGPoint) -> (pageView: PageView, point: CGPoint)? {
        guard let view, let stack = stack() else {
            return nil
        }
        for pageView in stack.pageViews where pageView.page != nil {
            let location = view.convert(point, to: pageView)
            if pageView.bounds.contains(location) {
                return (pageView, CGPoint(x: location.x / pageView.scale, y: location.y / pageView.scale))
            }
        }
        return nil
    }

    /// The selected image under `point`, and whether the point is on one of its handles. `reach` is how far around
    /// the image a touch still counts, in points on screen.
    private func selectedTarget(
        at point: CGPoint,
        reach: CGFloat
    ) -> (pageView: PageView, placement: ImagePlacement, kind: Drag.Kind, point: CGPoint)? {
        guard
            let view,
            let selection = session.selectedImage,
            let placement = session.placement(selection),
            let pageView = stack()?.pageViews.first(where: { $0.page?.id == selection.pageID })
        else {
            return nil
        }
        let location = view.convert(point, to: pageView)
        let pagePoint = CGPoint(x: location.x / pageView.scale, y: location.y / pageView.scale)
        let pageReach = reach / pageView.scale
        let corners = ImagePlacementGeometry.corners(of: placement.frame, rotation: placement.rotation)
        if corners.contains(where: { hypot($0.x - pagePoint.x, $0.y - pagePoint.y) <= touchReach / pageView.scale }) {
            return (pageView, placement, .resize, pagePoint)
        }
        guard
            ImagePlacementGeometry.contains(
                pagePoint,
                in: placement.frame,
                rotation: placement.rotation,
                outset: pageReach
            )
        else {
            return nil
        }
        return (pageView, placement, .move, pagePoint)
    }

    // MARK: Gestures

    /// A tap on an image selects it, a tap on the selected one shows what can be done with it, and a tap beside the
    /// images clears the selection.
    @objc private func tapped(_ tap: UITapGestureRecognizer) {
        guard let view else {
            return
        }
        let point = tap.location(in: view)
        guard
            let hit = page(at: point),
            let page = hit.pageView.page,
            let placement = ImagePlacementGeometry.placement(at: hit.point, among: page.imagePlacements)
        else {
            session.select(nil)
            return
        }
        let selection = ImageSelection(pageID: page.id, placementID: placement.id)
        if session.selectedImage == selection {
            editMenu?.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: point))
        } else {
            session.select(selection)
            onSelect?()
        }
    }

    /// One finger moves the selected image, or scales it from a corner handle.
    @objc private func panned(_ pan: UIPanGestureRecognizer) {
        switch pan.state {
        case .began:
            guard let view else {
                return
            }
            let translation = pan.translation(in: view)
            let location = pan.location(in: view)
            beginDrag(at: CGPoint(x: location.x - translation.x, y: location.y - translation.y))
        case .changed:
            guard var drag, drag.kind != .transform else {
                return
            }
            let scale = drag.pageView.scale
            let translation = pan.translation(in: drag.pageView)
            switch drag.kind {
            case .move:
                let moved = drag.start.frame.offsetBy(x: translation.x / scale, y: translation.y / scale)
                let clamped = ImagePlacementGeometry.clamped(moved, to: drag.pageView.pageSize)
                let snapped = ImagePlacementGeometry.snapped(
                    clamped,
                    to: drag.pageView.pageSize,
                    tolerance: snapDistance / scale
                )
                drag.frame = snapped.frame
                noteSnap(snapped.didSnap, of: &drag, at: pan.location(in: view))
            case .resize, .transform:
                let center = drag.start.frame.center
                let current = CGPoint(
                    x: drag.startPoint.x + translation.x / scale,
                    y: drag.startPoint.y + translation.y / scale
                )
                let startDistance = max(hypot(drag.startPoint.x - center.x, drag.startPoint.y - center.y), 1)
                let distance = hypot(current.x - center.x, current.y - center.y)
                drag.frame = ImagePlacementGeometry.scaled(
                    drag.start.frame,
                    by: distance / startDistance,
                    pageSize: drag.pageView.pageSize
                )
            }
            show(drag)
        case .ended:
            endDrag()
        case .cancelled, .failed:
            cancelDrag()
        default:
            break
        }
    }

    /// Two fingers on the selected image scale it and turn it; a turn snaps to quarter turns.
    @objc private func pinched(_ gesture: UIGestureRecognizer) {
        switch gesture.state {
        case .began:
            if drag == nil, let view {
                beginDrag(at: gesture.location(in: view), kind: .transform)
            }
        case .changed:
            guard var drag, drag.kind == .transform else {
                return
            }
            if gesture === pinch {
                drag.factor = pinch.scale
            } else {
                drag.angle = rotation.rotation
            }
            drag.frame = ImagePlacementGeometry.scaled(
                drag.start.frame,
                by: drag.factor,
                pageSize: drag.pageView.pageSize
            )
            // An image that is only scaled keeps its turn, even one close to a quarter turn.
            let snapped = ImagePlacementGeometry.snapped(rotation: drag.start.rotation + drag.angle)
            drag.rotation = drag.angle == 0 ? drag.start.rotation : snapped.rotation
            noteSnap(snapped.didSnap && drag.angle != 0, of: &drag, at: gesture.location(in: view))
            show(drag)
        case .ended, .cancelled, .failed:
            // The edit ends when the last of the two gestures does.
            guard let drag, drag.kind == .transform, !isActive(pinch), !isActive(rotation) else {
                return
            }
            // Two fingers that hardly spread or turned were scrolling, not editing; that leaves no step to undo.
            let isNegligible = abs(drag.factor - 1) < 0.03 && drag.rotation == drag.start.rotation
            if gesture.state == .ended, !isNegligible {
                endDrag()
            } else {
                cancelDrag()
            }
        default:
            break
        }
    }

    private func isActive(_ gesture: UIGestureRecognizer) -> Bool {
        gesture.state == .began || gesture.state == .changed
    }

    private func beginDrag(at point: CGPoint, kind: Drag.Kind? = nil) {
        guard let selection = session.selectedImage, let target = selectedTarget(at: point, reach: touchReach * 2)
        else {
            return
        }
        editMenu?.dismissMenu()
        takeTouchesFromCanvases()
        drag = Drag(
            kind: kind ?? target.kind,
            selection: selection,
            pageView: target.pageView,
            start: target.placement,
            startPoint: target.point,
            frame: target.placement.frame,
            rotation: target.placement.rotation
        )
    }

    private func show(_ drag: Drag) {
        self.drag = drag
        drag.pageView.previewImage(drag.start.id, frame: drag.frame, rotation: drag.rotation)
    }

    private func endDrag() {
        guard let drag else {
            return
        }
        self.drag = nil
        session.setFrame(drag.frame, rotation: drag.rotation, of: drag.selection)
    }

    private func cancelDrag() {
        drag?.pageView.endImagePreview()
        drag = nil
    }

    /// A click from Apple Pencil Pro, where the system offers one, when the image comes to rest on the middle of the
    /// page or on a quarter turn; it fires once on the way in.
    private func noteSnap(_ didSnap: Bool, of drag: inout Drag, at location: CGPoint) {
        if didSnap, !drag.isSnapped {
            feedback?.alignmentOccurred(at: location)
        }
        drag.isSnapped = didSnap
    }
}

extension ImageEditor {
    /// With the lasso and fingers drawing, a finger that moves an image has started a lasso path too. Resetting
    /// PencilKit's gestures takes the touch from them, so the path is dropped and the image follows the finger alone.
    fileprivate func takeTouchesFromCanvases() {
        for touch in editTouches.allObjects {
            for recognizer in touch.gestureRecognizers ?? [] where Self.isInCanvas(recognizer.view) {
                recognizer.isEnabled = false
                recognizer.isEnabled = true
            }
        }
        editTouches.removeAllObjects()
    }

    fileprivate static func isInCanvas(_ view: UIView?) -> Bool {
        var view = view
        while let current = view {
            if current is PageCanvasView {
                return true
            }
            view = current.superview
        }
        return false
    }
}

extension ImageEditor: UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard let view, isEditingAllowed, !canvases.isDrawing || isTouchingSelection else {
            return false
        }
        let point = touch.location(in: view)
        if gestureRecognizer === tap {
            guard let hit = page(at: point), let page = hit.pageView.page else {
                return session.selectedImage != nil
            }
            let hitsImage = ImagePlacementGeometry.placement(at: hit.point, among: page.imagePlacements) != nil
            return hitsImage || session.selectedImage != nil
        }
        if gestureRecognizer === pan {
            guard selectedTarget(at: point, reach: touchReach * 2) != nil else {
                return false
            }
            selectionTouch = touch
            editTouches.add(touch)
            return true
        }
        // The second finger of a pinch may land beside a small image; where the two fingers meet decides.
        guard session.selectedImage != nil, page(at: point)?.pageView.page?.id == session.selectedImage?.pageID else {
            return false
        }
        editTouches.add(touch)
        return true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        gestureRecognizer === tap || holdsSelection(gestureRecognizer)
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        let pair: Set<ObjectIdentifier> = [ObjectIdentifier(pinch), ObjectIdentifier(rotation)]
        if pair.contains(ObjectIdentifier(gestureRecognizer)), pair.contains(ObjectIdentifier(other)) {
            return true
        }
        // While fingers draw with the lasso, PencilKit's gestures start with the same finger: the lasso's own lies in
        // a view inside the canvas. A tap ends before they have drawn anything, and a move or pinch on the selection
        // takes the touch from them as it begins.
        return Self.isInCanvas(other.view)
    }

    /// A single tap on an image waits for the double tap that zooms, so a double tap zooms without selecting.
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRequireFailureOf other: UIGestureRecognizer
    ) -> Bool {
        guard gestureRecognizer === tap, let doubleTap = other as? UITapGestureRecognizer else {
            return false
        }
        return doubleTap.numberOfTapsRequired == 2 && doubleTap.isEnabled && doubleTap.view is PageStackView
    }
}

extension ImageEditor: UIEditMenuInteractionDelegate {
    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        menuFor configuration: UIEditMenuConfiguration,
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        guard session.selectedImage != nil else {
            return nil
        }
        let delete = UIAction(
            title: String(localized: "Delete"),
            image: UIImage(systemName: "trash"),
            attributes: .destructive
        ) { [weak self] _ in
            self?.session.deleteSelectedImage()
        }
        return UIMenu(children: [delete])
    }
}

extension ImageEditor: UIDropInteractionDelegate {
    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        session.hasItemsConforming(toTypeIdentifiers: [UTType.image.identifier])
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        guard let view, page(at: session.location(in: view)) != nil else {
            return UIDropProposal(operation: .forbidden)
        }
        return UIDropProposal(operation: .copy)
    }

    /// Each image lands where it was dropped, a little below and to the right of the one before.
    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        guard let view, let hit = page(at: session.location(in: view)), let page = hit.pageView.page else {
            return
        }
        let point = hit.point
        let providers = session.items.map(\.itemProvider).filter {
            $0.hasItemConformingToTypeIdentifier(UTType.image.identifier)
        }
        for (index, provider) in providers.enumerated() {
            let offset = CGFloat(index) * 24
            load(provider) { [weak self] image in
                self?.place(image, on: page, center: CGPoint(x: point.x + offset, y: point.y + offset))
            }
        }
    }
}

extension PageRect {
    fileprivate func offsetBy(x dx: Double, y dy: Double) -> PageRect {
        PageRect(x: x + dx, y: y + dy, width: width, height: height)
    }
}
