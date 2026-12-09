import NotebookDomain
import PencilKit
import UIKit

/// A canvas bound to one page for its whole life; `pageID` is `nil` only while it sits on the next-page outline.
final class PageCanvasView: PKCanvasView {
    var pageID: Page.ID?
    var isLoadingInk = false
    var isCreatingPage = false

    /// Strokes on the next-page outline before their page exists; discarding the canvas would lose them.
    var holdsInkWithoutPage: Bool {
        pageID == nil && !drawing.strokes.isEmpty
    }

    /// Shows the page at `scale` while keeping drawing coordinates in page points, independent of the device.
    func fit(_ pageSize: PageSize, scale: CGFloat) {
        minimumZoomScale = scale
        maximumZoomScale = scale
        zoomScale = scale
        contentSize = CGSize(width: pageSize.width * scale, height: pageSize.height * scale)
        contentOffset = .zero
    }
}

/// One page slot in the editor: paper, the page's images, a cached image of the ink, and a live canvas while the page
/// is near the visible area.
final class PageView: UIView {
    var page: Page? {
        didSet {
            if oldValue?.paper != page?.paper || oldValue?.size != page?.size {
                paperDidChange()
            }
            if oldValue?.imagePlacements != page?.imagePlacements {
                imagesView.show(page?.imagePlacements ?? [])
                updateSelection()
                // Read where the page is one element, as when it turns: VoiceOver says "Page 2 of 5, 1 image".
                let count = page?.imagePlacements.count ?? 0
                accessibilityValue = count > 0 ? String(localized: "\(count) images") : nil
            }
            updateOutline()
        }
    }
    /// The image of this page that shows handles; `nil` for none.
    var selectedPlacementID: ImagePlacement.ID? {
        didSet {
            if selectedPlacementID != oldValue {
                updateSelection()
            }
        }
    }
    /// Paper and size the next-page outline previews.
    var outlinePaper = Paper.standard {
        didSet {
            if page == nil, outlinePaper != oldValue {
                paperDidChange()
            }
        }
    }
    var outlineSize = PageSize.a4
    /// Whether the desk shows beside the page. A page that spans the window has no shadow: it would only fall on
    /// the strip of desk between pages and read as a border.
    var showsEdges = true {
        didSet {
            if oldValue != showsEdges {
                updateOutline()
            }
        }
    }
    /// The appearance of the desk around the page. The page itself takes its paper's appearance, so what lies on the
    /// desk, the shadow, the edge of Night paper and the dashed outline, is resolved against this one instead.
    var deskAppearance = UIUserInterfaceStyle.light {
        didSet {
            if oldValue != deskAppearance {
                updateDeskColors()
            }
        }
    }

    private(set) var canvas: PageCanvasView?
    /// Points on screen per point of page.
    private(set) var scale: CGFloat = 1
    private let paperView = PaperView()
    let imagesView = PageImagesView()
    private let inkImageView = UIImageView()
    private let selectionView = ImageSelectionView()
    private let unavailableLabel = UILabel()
    private let outlineLayer = CAShapeLayer()

    var paper: Paper {
        page?.paper ?? outlinePaper
    }

    var pageSize: PageSize {
        page?.size ?? outlineSize
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        paperView.owner = self
        addSubview(paperView)
        addSubview(imagesView)
        inkImageView.contentMode = .scaleToFill
        addSubview(inkImageView)
        unavailableLabel.font = .preferredFont(forTextStyle: .footnote)
        unavailableLabel.textColor = .secondaryLabel
        unavailableLabel.textAlignment = .center
        unavailableLabel.numberOfLines = 0
        unavailableLabel.isHidden = true
        addSubview(unavailableLabel)

        addSubview(selectionView)

        outlineLayer.fillColor = nil
        outlineLayer.lineDashPattern = [6, 6]
        outlineLayer.lineWidth = 1
        layer.addSublayer(outlineLayer)

        layer.shadowRadius = 6
        layer.shadowOffset = CGSize(width: 0, height: 2)
        overrideUserInterfaceStyle = paper.tone.inkAppearance
        updateDeskColors()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        paperView.frame = bounds
        layOutImages()
        inkImageView.frame = bounds
        unavailableLabel.frame = bounds.insetBy(dx: 32, dy: 32)
        canvas?.frame = bounds
        outlineLayer.frame = bounds
        // Inset by half the line width, so the dashes stay whole when the outline spans the window.
        outlineLayer.path = UIBezierPath(rect: bounds.insetBy(dx: 0.5, dy: 0.5)).cgPath
        layer.shadowPath = UIBezierPath(rect: bounds).cgPath
    }

    func apply(scale: CGFloat) {
        self.scale = scale
        canvas?.fit(pageSize, scale: scale)
        layOutImages()
        updateSelection()
    }

    /// Shows an image where a gesture in progress has it, with its handles, before the edit is saved.
    func previewImage(_ placementID: ImagePlacement.ID, frame: PageRect, rotation: Double) {
        imagesView.preview(placementID, frame: frame, rotation: rotation)
        if placementID == selectedPlacementID {
            showSelection(frame: frame, rotation: rotation)
        }
    }

    /// Puts an image back where its page has it, after a gesture was cancelled.
    func endImagePreview() {
        imagesView.show(page?.imagePlacements ?? [])
        updateSelection()
    }

    /// The images are laid out in page points and scaled with the page, like the canvas's drawing.
    private func layOutImages() {
        imagesView.transform = .identity
        imagesView.bounds = CGRect(x: 0, y: 0, width: pageSize.width, height: pageSize.height)
        imagesView.center = CGPoint(x: bounds.midX, y: bounds.midY)
        imagesView.transform = CGAffineTransform(scaleX: scale, y: scale)
        imagesView.pixelsPerPoint = scale * traitCollection.displayScale
        selectionView.frame = bounds
    }

    private func updateSelection() {
        let placement = page?.imagePlacements.first { $0.id == selectedPlacementID }
        guard let placement else {
            selectionView.show(corners: nil)
            return
        }
        showSelection(frame: placement.frame, rotation: placement.rotation)
    }

    private func showSelection(frame: PageRect, rotation: Double) {
        let corners = ImagePlacementGeometry.corners(of: frame, rotation: rotation)
        selectionView.show(corners: corners.map { CGPoint(x: $0.x * scale, y: $0.y * scale) })
    }

    func attach(_ canvas: PageCanvasView) {
        self.canvas = canvas
        canvas.frame = bounds
        canvas.fit(pageSize, scale: scale)
        addSubview(canvas)
        // The handles stay above the ink.
        bringSubviewToFront(selectionView)
        inkImageView.isHidden = true
    }

    func detachCanvas(leaving inkImage: UIImage?) {
        canvas?.removeFromSuperview()
        canvas = nil
        inkImageView.image = inkImage
        inkImageView.isHidden = false
    }

    func showUnavailable(_ message: String) {
        unavailableLabel.text = message
        unavailableLabel.isHidden = false
    }

    func releaseInkImage() {
        if canvas == nil {
            inkImageView.image = nil
        }
    }

    /// The page, its canvas and its labels take the paper's appearance, so PencilKit shows ink converted for
    /// dark paper and keeps it as written on light paper, whatever the app's theme.
    private func paperDidChange() {
        paperView.setNeedsDisplay()
        let appearance = paper.tone.inkAppearance
        guard appearance != overrideUserInterfaceStyle else {
            return
        }
        overrideUserInterfaceStyle = appearance
        // The cached image shows the ink in the other appearance. Only pages away from the visible area keep
        // one, and the canvas they get when they come near renders the ink again.
        releaseInkImage()
    }

    /// The next-page outline is a dashed, faded page; the first stroke turns it into a real page without moving it.
    private func updateOutline() {
        let isOutline = page == nil && canvas?.pageID == nil
        outlineLayer.isHidden = !isOutline
        paperView.alpha = isOutline ? 0.45 : 1
        layer.shadowOpacity = isOutline || !showsEdges ? 0 : Float(Theme.Elevation.page)
        let edge = isOutline ? nil : paper.tone.edge
        layer.borderColor = edge?.resolvedColor(with: deskTraits).cgColor
        layer.borderWidth = edge == nil ? 0 : 1
    }

    private var deskTraits: UITraitCollection {
        UITraitCollection(userInterfaceStyle: deskAppearance)
    }

    private func updateDeskColors() {
        layer.shadowColor = Palette.pageShadow.resolvedColor(with: deskTraits).cgColor
        outlineLayer.strokeColor = Palette.secondaryText.resolvedColor(with: deskTraits).cgColor
        updateOutline()
    }

    func pageDidMaterialize() {
        UIView.animate(withDuration: 0.3) {
            self.updateOutline()
        }
    }
}

/// Draws the paper of its owner page with the shared renderer.
private final class PaperView: UIView {
    weak var owner: PageView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentMode = .redraw
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func draw(_ rect: CGRect) {
        guard let owner, let context = UIGraphicsGetCurrentContext() else {
            return
        }
        PaperRenderer.draw(owner.paper, pageSize: owner.pageSize, in: bounds, context: context)
    }
}
