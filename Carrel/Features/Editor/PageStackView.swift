import NotebookDomain
import UIKit

/// A zoomable scroll view of page slots laid out by `PageStackLayout`: every page of the notebook when it scrolls
/// vertically, a single page when it turns pages.
///
/// A pinch scales the document with a transform; when it ends, the pages are laid out again at the new zoom, so ink is
/// re-rendered sharply instead of staying a scaled bitmap.
final class PageStackView: UIScrollView, UIScrollViewDelegate {
    /// Called after the pages were laid out or scrolled, when the pages near the visible area may have changed.
    var onVisibleAreaChange: (() -> Void)?
    /// Called when the zoom changes, during a pinch as well as after it.
    var onZoomChange: (() -> Void)?
    /// Whether a drag of the scroll view's own pan should be left to another gesture, such as turning the page.
    var yieldsPan: ((UIPanGestureRecognizer) -> Bool)?
    /// Whether a pinch should be left to another gesture, such as scaling the selected image, instead of zooming.
    var yieldsPinch: ((UIPinchGestureRecognizer) -> Bool)?

    /// Height of the editor's top bar below the system safe area. Pages scroll under the bar, so it is an inset of
    /// the content rather than of the view.
    var topBarHeight: CGFloat = 0 {
        didSet {
            if topBarHeight != oldValue {
                updateTopInset()
            }
        }
    }

    /// Follows Only Draw with Apple Pencil. When fingers may draw, scrolling needs two and there is no double tap to
    /// zoom, which would be indistinguishable from two dots.
    var fingersDraw = false {
        didSet {
            panGestureRecognizer.minimumNumberOfTouches = fingersDraw ? 2 : 1
            zoomTap.isEnabled = !fingersDraw
        }
    }

    private(set) var pageViews: [PageView] = []
    private(set) var layout: PageStackLayout?
    /// Relative to fitting the widest page to the window's width, within `PageStackLayout.zoomRange`.
    private(set) var zoom: CGFloat = 1
    private let documentView = UIView()
    private let zoomTap = UITapGestureRecognizer()
    private let layoutMetrics = PageStackLayout.Metrics()
    private var laidOutWidth: CGFloat = 0

    static let directTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]

    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        backgroundColor = .clear
        // Delaying touches would add latency to the first point of every stroke.
        delaysContentTouches = false
        contentInsetAdjustmentBehavior = .always
        // Pages scroll under the top bar. The bar is a SwiftUI safe area bar, which registers itself with this
        // scroll view's edge effect; the soft style fades handwriting out progressively under the bar's controls.
        topEdgeEffect.style = .soft
        panGestureRecognizer.allowedTouchTypes = Self.directTouchTypes
        pinchGestureRecognizer?.allowedTouchTypes = Self.directTouchTypes
        accessibilityIdentifier = "pages"
        addSubview(documentView)

        zoomTap.addTarget(self, action: #selector(zoomTapped))
        zoomTap.numberOfTapsRequired = 2
        zoomTap.allowedTouchTypes = Self.directTouchTypes
        addGestureRecognizer(zoomTap)
        zoomDidChange()
        // Pages take their paper's appearance, so they learn the desk's from here when the theme changes.
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (stack: Self, _) in
            stack.layoutPages()
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// The visible area in the coordinates the page frames use.
    var visibleDocumentRect: CGRect {
        documentView.convert(bounds, from: self)
    }

    /// The zoom on screen, including a pinch in progress.
    var effectiveZoom: CGFloat {
        zoom * zoomScale
    }

    func setPageViews(_ pageViews: [PageView]) {
        for pageView in pageViews where pageView.superview !== documentView {
            documentView.addSubview(pageView)
        }
        self.pageViews = pageViews
        layoutPages()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // A scroll view lays out its subviews on every scroll; the pages depend only on the width.
        if bounds.width != laidOutWidth {
            layoutPages()
        }
    }

    func layoutPages() {
        // While a pinch is in progress the document is scaled by a transform; layout resumes when it ends.
        guard zoomScale == 1, bounds.width > 0 else {
            return
        }
        let layout = PageStackLayout(
            pageSizes: pageViews.map(\.pageSize),
            containerWidth: bounds.width,
            zoom: zoom,
            metrics: layoutMetrics
        )
        for (index, pageView) in pageViews.enumerated() {
            pageView.frame = layout.pageFrames[index]
            pageView.showsEdges = layout.showsEdges(ofPageAt: index)
            pageView.deskAppearance = traitCollection.userInterfaceStyle
            pageView.apply(scale: layout.scale)
        }
        documentView.frame = CGRect(origin: .zero, size: layout.contentSize)
        contentSize = layout.contentSize
        laidOutWidth = bounds.width
        self.layout = layout
        onVisibleAreaChange?()
    }

    // MARK: Scrolling

    /// Scrolls so that the page at `index` starts just below the top bar.
    func scroll(toPageAt index: Int, animated: Bool) {
        guard let frames = layout?.pageFrames, frames.indices.contains(index) else {
            return
        }
        let frame = frames[index]
        let target = CGPoint(x: contentOffset.x, y: frame.minY - layoutMetrics.pageSpacing - adjustedContentInset.top)
        setContentOffset(clampedOffset(target), animated: animated)
    }

    func scrollToTop() {
        contentOffset = clampedOffset(CGPoint(x: 0, y: -adjustedContentInset.top))
    }

    /// The bar's height arrives after the first layout; a stack resting at its top stays there, so the first page
    /// starts below the bar instead of under it.
    private func updateTopInset() {
        let wasAtTop = contentOffset.y <= -adjustedContentInset.top
        contentInset.top = topBarHeight
        verticalScrollIndicatorInsets.top = topBarHeight
        if wasAtTop {
            contentOffset.y = -adjustedContentInset.top
        }
    }

    private func clampedOffset(_ offset: CGPoint) -> CGPoint {
        let insets = adjustedContentInset
        let maximumX = max(contentSize.width - bounds.width, 0)
        let maximumY = max(contentSize.height - bounds.height + insets.bottom, -insets.top)
        return CGPoint(
            x: min(max(offset.x, 0), maximumX),
            y: min(max(offset.y, -insets.top), maximumY)
        )
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGestureRecognizer, yieldsPan?(panGestureRecognizer) == true {
            return false
        }
        if let pinch = pinchGestureRecognizer, gestureRecognizer === pinch, yieldsPinch?(pinch) == true {
            return false
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }

    // MARK: Zoom

    /// Zooms as the View menu asks, keeping the spot of paper at the centre of the screen in place.
    func perform(_ command: PageStackLayout.ZoomCommand) {
        let target = PageStackLayout.zoom(after: command, from: zoom)
        guard target != zoom else {
            return
        }
        zoom(to: target, keeping: documentCenter, at: viewportCenter)
    }

    /// Takes over the zoom of another stack, such as the page turned from, without animation.
    func adopt(zoom newZoom: CGFloat) {
        guard newZoom != zoom else {
            return
        }
        setZoom(newZoom, keeping: nil, at: viewportCenter)
    }

    private var viewportCenter: CGPoint {
        CGPoint(x: bounds.width / 2, y: bounds.height / 2)
    }

    private var documentCenter: CGPoint {
        documentView.convert(CGPoint(x: bounds.midX, y: bounds.midY), from: self)
    }

    private func zoomDidChange() {
        minimumZoomScale = PageStackLayout.zoomRange.lowerBound / zoom
        maximumZoomScale = PageStackLayout.zoomRange.upperBound / zoom
        accessibilityValue = Double(zoom).formatted(.percent.precision(.fractionLength(0)))
        onZoomChange?()
    }

    /// Lays the pages out at `newZoom`, a sharp re-render instead of a scaled bitmap, and scrolls so that
    /// `anchor` sits at `viewportPoint`, a point in the scroll view's frame.
    private func setZoom(_ newZoom: CGFloat, keeping anchor: PageStackLayout.Anchor?, at viewportPoint: CGPoint) {
        zoom = PageStackLayout.restingZoom(after: newZoom)
        zoomScale = 1
        zoomDidChange()
        layoutPages()
        guard let anchor, let location = layout?.location(of: anchor) else {
            contentOffset = clampedOffset(contentOffset)
            return
        }
        contentOffset = clampedOffset(CGPoint(x: location.x - viewportPoint.x, y: location.y - viewportPoint.y))
    }

    /// Switches between fitting the width and `PageStackLayout.doubleTapZoom`, keeping the tapped spot under the
    /// finger.
    @objc private func zoomTapped(_ tap: UITapGestureRecognizer) {
        let location = tap.location(in: self)
        zoom(
            to: PageStackLayout.zoomAfterDoubleTap(from: zoom),
            keeping: tap.location(in: documentView),
            at: CGPoint(x: location.x - bounds.minX, y: location.y - bounds.minY)
        )
    }

    /// Zooms so that `documentPoint`, a point in the document, ends up at `viewportPoint`; animated unless Reduce
    /// Motion is on.
    private func zoom(to target: CGFloat, keeping documentPoint: CGPoint, at viewportPoint: CGPoint) {
        guard !UIAccessibility.isReduceMotionEnabled else {
            setZoom(target, keeping: layout?.anchor(at: documentPoint), at: viewportPoint)
            return
        }
        // The animated zoom ends in scrollViewDidEndZooming, which lays the pages out sharply at the new zoom.
        let scale = target / zoom
        let visibleRect = CGRect(
            x: documentPoint.x - viewportPoint.x / scale,
            y: documentPoint.y - viewportPoint.y / scale,
            width: bounds.width / scale,
            height: bounds.height / scale
        )
        zoom(to: visibleRect, animated: true)
    }

    // MARK: UIScrollViewDelegate

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        documentView
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        onVisibleAreaChange?()
    }

    /// Below fit-to-width the scaled document is narrower than the scroll view, which would pin it to the leading
    /// edge for the rest of the pinch.
    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        let margin = max((bounds.width - contentSize.width) / 2, 0)
        documentView.center.x = contentSize.width / 2 + margin
        onZoomChange?()
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        setZoom(zoom * scale, keeping: layout?.anchor(at: documentCenter), at: viewportCenter)
    }
}
