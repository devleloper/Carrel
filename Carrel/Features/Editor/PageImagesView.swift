import NotebookDomain
import UIKit

/// The images of a page, under its ink (ADR-07).
///
/// The view is laid out in page points and scaled with the page, so a placement's frame and rotation apply to its
/// image as they are stored. Images are decoded at the size they are shown, and only while the page is near the
/// visible area.
final class PageImagesView: UIView {
    /// Decodes an asset with its longer side at least the given number of pixels.
    var loadImage: ((AssetID, CGFloat) async -> CGImage?)?
    /// Whether the images are kept decoded. Pages away from the visible area give their images back.
    var keepsImages = false {
        didSet {
            guard keepsImages != oldValue else {
                return
            }
            if keepsImages {
                loadImages()
            } else {
                releaseImages()
            }
        }
    }
    /// Pixels on screen per page point.
    var pixelsPerPoint: CGFloat = 1 {
        didSet {
            if pixelsPerPoint > oldValue, keepsImages {
                loadImages()
            }
        }
    }

    private var imageViews: [ImagePlacement.ID: PlacedImageView] = [:]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        // An image moved over the edge is cut off there, as in an exported page.
        clipsToBounds = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    var isEmpty: Bool {
        imageViews.isEmpty
    }

    func show(_ placements: [ImagePlacement]) {
        let ids = Set(placements.map(\.id))
        for (id, imageView) in imageViews where !ids.contains(id) {
            imageView.cancelLoading()
            imageView.removeFromSuperview()
            imageViews[id] = nil
        }
        for placement in placements {
            let imageView = imageViews[placement.id] ?? PlacedImageView(assetID: placement.assetID)
            imageViews[placement.id] = imageView
            imageView.layOut(placement.frame, rotation: placement.rotation)
            // Subviews are drawn in order, as placements are: a later one covers an earlier one.
            addSubview(imageView)
        }
        if keepsImages {
            loadImages()
        }
    }

    /// Shows an image where a gesture in progress has it, before the edit is saved.
    func preview(_ placementID: ImagePlacement.ID, frame: PageRect, rotation: Double) {
        guard let imageView = imageViews[placementID] else {
            return
        }
        imageView.layOut(frame, rotation: rotation)
        if keepsImages {
            load(imageView)
        }
    }

    func releaseImages() {
        for imageView in imageViews.values {
            imageView.release()
        }
    }

    private func loadImages() {
        for imageView in imageViews.values {
            load(imageView)
        }
    }

    private func load(_ imageView: PlacedImageView) {
        let pixelSize = max(imageView.bounds.width, imageView.bounds.height) * pixelsPerPoint
        guard let loadImage, imageView.needsImage(at: pixelSize) else {
            return
        }
        imageView.load(pixelSize: pixelSize) { assetID in
            await loadImage(assetID, pixelSize)
        }
    }
}

/// One placed image, laid out in page points.
private final class PlacedImageView: UIImageView {
    let assetID: AssetID
    private var loadedPixelSize: CGFloat = 0
    private var loading: Task<Void, Never>?

    init(assetID: AssetID) {
        self.assetID = assetID
        super.init(frame: .zero)
        contentMode = .scaleToFill
        isAccessibilityElement = true
        accessibilityLabel = String(localized: "Image")
        accessibilityTraits = .image
        accessibilityIdentifier = "pageImage"
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    func layOut(_ frame: PageRect, rotation: Double) {
        transform = .identity
        bounds = CGRect(x: 0, y: 0, width: frame.width, height: frame.height)
        center = frame.center
        transform = CGAffineTransform(rotationAngle: rotation)
    }

    /// Whether the image shown is too small for `pixelSize`; a larger one is kept, since it only costs memory, which
    /// the page gives back when it leaves the visible area.
    func needsImage(at pixelSize: CGFloat) -> Bool {
        loading == nil && loadedPixelSize < pixelSize
    }

    func load(pixelSize: CGFloat, using loadImage: @escaping (AssetID) async -> CGImage?) {
        let assetID = assetID
        loading = Task { [weak self] in
            let image = await loadImage(assetID)
            guard let self, !Task.isCancelled else {
                return
            }
            loading = nil
            loadedPixelSize = pixelSize
            if let image {
                self.image = UIImage(cgImage: image)
                backgroundColor = nil
            } else {
                // The asset is missing or damaged: the image keeps its place on the page as a gray area.
                self.image = nil
                backgroundColor = .secondarySystemFill
            }
        }
    }

    func cancelLoading() {
        loading?.cancel()
        loading = nil
    }

    func release() {
        cancelLoading()
        image = nil
        loadedPixelSize = 0
    }
}

/// The frame and corner handles of the selected image, above the ink. It takes no touches: the editor hit-tests the
/// selection itself.
final class ImageSelectionView: UIView {
    private let border = CAShapeLayer()
    private let handles = CAShapeLayer()
    static let handleRadius: CGFloat = 6

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isHidden = true
        border.fillColor = nil
        border.lineWidth = 1.5
        handles.lineWidth = 1.5
        layer.addSublayer(border)
        layer.addSublayer(handles)
        updateColors()
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: Self, _) in
            view.updateColors()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func tintColorDidChange() {
        super.tintColorDidChange()
        updateColors()
    }

    /// Shows the selection around the image's corners, in this view's coordinates; `nil` hides it.
    func show(corners: [CGPoint]?) {
        guard let corners, corners.count == 4 else {
            isHidden = true
            return
        }
        isHidden = false
        let outline = UIBezierPath()
        outline.move(to: corners[0])
        corners.dropFirst().forEach(outline.addLine(to:))
        outline.close()
        let dots = UIBezierPath()
        for corner in corners {
            dots.append(
                UIBezierPath(
                    arcCenter: corner,
                    radius: Self.handleRadius,
                    startAngle: 0,
                    endAngle: .pi * 2,
                    clockwise: true
                )
            )
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        border.frame = bounds
        handles.frame = bounds
        border.path = outline.cgPath
        handles.path = dots.cgPath
        CATransaction.commit()
    }

    private func updateColors() {
        border.strokeColor = tintColor.resolvedColor(with: traitCollection).cgColor
        handles.strokeColor = tintColor.resolvedColor(with: traitCollection).cgColor
        handles.fillColor = UIColor.white.cgColor
    }
}
