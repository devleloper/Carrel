import NotebookData
import NotebookDomain
import PencilKit
import UIKit
import UniformTypeIdentifiers

/// The writing surface of a notebook that turns pages: one page at a time, turned with a page curl that follows the
/// finger, as in a book.
///
/// The curl is `UIPageViewController`'s. Its gestures are moved to this controller's view and filtered by
/// `PageTurnPolicy`: they take only direct touches, so Apple Pencil never turns a page, and stay off while a stroke is
/// in progress or the page is zoomed in. While fingers draw they take only touches in the zones along the outer edges,
/// where `EdgeZoneView`s keep the finger from drawing. Under Reduce Motion the curl is off and a swipe cross-fades to
/// the page instead.
final class PageTurningViewController: UIViewController, WritingSurface {
    typealias Slot = SinglePageViewController.Slot

    var onShowPalette: ((CGPoint?) -> Void)?

    var topBarHeight: CGFloat = 0 {
        didSet {
            for controller in controllers.values {
                controller.stackView.topBarHeight = topBarHeight
            }
        }
    }

    private let session: EditorSession
    private let palette: ToolPaletteModel
    private let pageController = UIPageViewController(
        transitionStyle: .pageCurl,
        navigationOrientation: .horizontal,
        options: [.spineLocation: NSNumber(value: UIPageViewController.SpineLocation.min.rawValue)]
    )
    private var displayedPages: [Page] = []
    private var controllers: [Slot: SinglePageViewController] = [:]
    /// The slots shown last, most recent first. The first `maximumLiveCanvases` keep their canvases, so undo still
    /// works on a page turned away from a moment ago.
    private var recentSlots: [Slot] = []
    private var isTurning = false
    /// Set by a VoiceOver turn. The page VoiceOver was on leaves the screen with the turn, so focus moves to the new
    /// page once it shows; otherwise it would land outside the pages and the next swipe would not turn them.
    private var focusesShownPage = false
    private var curlGestures: [UIGestureRecognizer] = []
    private var swipeFilters: [SwipeFilter] = []
    /// Turns the page with a cross-fade under Reduce Motion, where the curl is off.
    private let fadeSwipe = UIPanGestureRecognizer()
    private let edgeZones = [EdgeZoneView(), EdgeZoneView()]

    private let maximumLiveCanvases = 4
    /// How many of the pages shown last keep their controller, with an image of their ink once the canvas is gone.
    private let maximumCachedPages = 8

    private lazy var canvases = LiveCanvases(session: session, palette: palette, coordinateSpace: view)
    private lazy var undoGestures = UndoGestures(session: session)
    private lazy var imageEditor = ImageEditor(session: session, palette: palette, canvases: canvases)
    private lazy var pencilHandler = PencilInteractionHandler(palette: palette) { [weak self] hoverLocation in
        self?.onShowPalette?(hoverLocation ?? self?.canvases.lastStrokePoint)
    }

    init(session: EditorSession, palette: ToolPaletteModel) {
        self.session = session
        self.palette = palette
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

    override func loadView() {
        let view = PageTurningView()
        view.onAccessibilityScroll = { [weak self] direction in
            self?.turnPage(for: direction) ?? false
        }
        self.view = view
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        addChild(pageController)
        pageController.view.frame = view.bounds
        pageController.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(pageController.view)
        pageController.didMove(toParent: self)
        pageController.dataSource = self
        pageController.delegate = self
        configureSwipes()
        for zone in edgeZones {
            view.addSubview(zone)
        }
        undoGestures.install(on: view)
        canvases.onDrawingChange = { [weak self] in
            self?.drawingDidChange()
        }
        imageEditor.stack = { [weak self] in
            self?.currentController?.stackView
        }
        imageEditor.onSelect = { [weak self] in
            self?.becomeFirstResponder()
        }
        imageEditor.install(on: view)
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
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reduceMotionDidChange),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
        updateSwipes()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = PageTurnPolicy.edgeZoneWidth
        edgeZones[0].frame = CGRect(x: 0, y: 0, width: width, height: view.bounds.height)
        edgeZones[1].frame = CGRect(x: view.bounds.width - width, y: 0, width: width, height: view.bounds.height)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Paste from the keyboard and the Edit menu reaches the surface through the responder chain.
        becomeFirstResponder()
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        for (slot, controller) in controllers where slot != currentController?.slot {
            controller.pageView.releaseInkImage()
            controller.pageView.imagesView.keepsImages = false
        }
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
        imageEditor.show(selectedImage, on: controllers.values.map(\.pageView))
    }

    func place(_ image: ImportedImage) {
        imageEditor.placeInView(image)
        becomeFirstResponder()
    }

    /// Swipes stay off while a stroke is in progress, and writing on the page leaves the image that was selected.
    private func drawingDidChange() {
        updateSwipes()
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

        // The outline's first stroke made a page: its controller shows that page from now on, where it is.
        if let outline = controllers[.outline], let pageID = outline.pageView.canvas?.pageID,
            let page = pages.first(where: { $0.id == pageID })
        {
            controllers[.outline] = nil
            outline.outlineDidBecome(page)
            controllers[.page(pageID)] = outline
            recentSlots = recentSlots.map { $0 == .outline ? .page(pageID) : $0 }
        }
        for (slot, controller) in controllers {
            update(controller, showing: slot)
        }

        guard !isTurning else {
            return
        }
        // The page curl asks the data source for the neighbors whenever a turn starts, so a new order needs no reload.
        if let current = currentController, let index = index(of: current.slot) {
            didShow(current, at: index)
        } else {
            let index = min(session.currentPageIndex, pages.count)
            show(slot(at: index), direction: .forward, animated: false)
        }
    }

    func apply(tool: any PKTool, isRulerActive: Bool) {
        canvases.apply(tool: tool, isRulerActive: isRulerActive)
    }

    func perform(_ command: PageStackLayout.ZoomCommand) {
        currentController?.stackView.perform(command)
    }

    func turn(_ turn: PageTurn) {
        _ = turnPage(turn)
    }

    func show(page pageID: Page.ID) {
        guard
            !isTurning,
            let target = index(of: .page(pageID)),
            let current = currentController.flatMap({ index(of: $0.slot) }),
            target != current
        else {
            return
        }
        show(.page(pageID), direction: target > current ? .forward : .reverse, animated: false)
    }

    func discardCanvases() {
        for controller in controllers.values {
            canvases.discard(of: controller.pageView, displayScale: traitCollection.displayScale)
        }
    }

    // MARK: Pages

    private var currentController: SinglePageViewController? {
        pageController.viewControllers?.first as? SinglePageViewController
    }

    /// The slot at `index` in reading order, where the index after the last page is the outline.
    private func slot(at index: Int) -> Slot {
        displayedPages.indices.contains(index) ? .page(displayedPages[index].id) : .outline
    }

    private func index(of slot: Slot) -> Int? {
        switch slot {
        case .page(let pageID): displayedPages.firstIndex { $0.id == pageID }
        case .outline: displayedPages.count
        }
    }

    private func controller(for slot: Slot) -> SinglePageViewController {
        if let controller = controllers[slot] {
            return controller
        }
        let controller = SinglePageViewController(slot: slot)
        imageEditor.prepare(controller.pageView)
        let stack = controller.stackView
        stack.topBarHeight = topBarHeight
        stack.fingersDraw = canvases.fingersDraw
        // A sideways drag at fit width turns the page; the stack's own pan keeps only the drags up and down.
        stack.yieldsPan = { [weak self] pan in
            guard let self else {
                return false
            }
            if self.imageEditor.holdsSelection(pan) {
                return true
            }
            guard !self.canvases.fingersDraw, self.swipePolicy.allowsSwipes else {
                return false
            }
            return PageTurnPolicy.isTurn(translation: pan.translation(in: self.view))
        }
        stack.yieldsPinch = { [weak self] pinch in
            self?.imageEditor.holdsSelection(pinch) == true
        }
        stack.onZoomChange = { [weak self] in
            self?.updateSwipes()
        }
        controllers[slot] = controller
        update(controller, showing: slot)
        return controller
    }

    /// Gives the controller its page, or the paper and size of the next page for the outline, and drops the controller
    /// of a page that is gone.
    private func update(_ controller: SinglePageViewController, showing slot: Slot) {
        let pageView = controller.pageView
        let oldSize = pageView.pageSize
        switch slot {
        case .page(let pageID):
            guard let page = displayedPages.first(where: { $0.id == pageID }) else {
                remove(slot)
                return
            }
            let wasOutline = pageView.page == nil
            pageView.page = page
            if wasOutline {
                pageView.pageDidMaterialize()
            }
        case .outline:
            pageView.page = nil
            pageView.outlinePaper = displayedPages.last?.paper ?? session.notebook.defaultPaper
            pageView.outlineSize = displayedPages.last?.size ?? session.notebook.defaultPageSize
        }
        if pageView.pageSize != oldSize {
            controller.pageDidChange()
        }
        updateAccessibility(of: controller)
    }

    private func remove(_ slot: Slot) {
        guard let controller = controllers.removeValue(forKey: slot) else {
            return
        }
        canvases.discard(of: controller.pageView, displayScale: traitCollection.displayScale)
        recentSlots.removeAll { $0 == slot }
    }

    /// Readies a page about to be shown: it gets a canvas, the zoom of the page it is turned from and its top in view.
    private func prepare(_ controller: SinglePageViewController) {
        if let current = currentController, current !== controller {
            controller.stackView.adopt(zoom: current.stackView.zoom)
        }
        controller.stackView.scrollToTop()
        canvases.attach(to: controller.pageView)
        controller.pageView.imagesView.keepsImages = true
        // A page turned to for an image placed from the outline shows that image selected straight away.
        imageEditor.show(session.selectedImage, on: [controller.pageView])
    }

    private func show(_ slot: Slot, direction: UIPageViewController.NavigationDirection, animated: Bool) {
        let controller = controller(for: slot)
        prepare(controller)
        guard animated else {
            pageController.setViewControllers([controller], direction: direction, animated: false)
            didShow(controller)
            return
        }
        guard !UIAccessibility.isReduceMotionEnabled else {
            UIView.transition(with: pageController.view, duration: 0.2, options: .transitionCrossDissolve) {
                self.pageController.setViewControllers([controller], direction: direction, animated: false)
            }
            didShow(controller)
            return
        }
        isTurning = true
        pageController.setViewControllers([controller], direction: direction, animated: true) { [weak self] _ in
            self?.isTurning = false
            self?.didShow(controller)
        }
    }

    /// Whether there is a page to turn to: before the first page there is none, and after the outline neither.
    private func canTurn(_ turn: PageTurn) -> Bool {
        guard let current = currentController.flatMap({ index(of: $0.slot) }) else {
            return false
        }
        let target = current + (turn == .next ? 1 : -1)
        return target >= 0 && target <= displayedPages.count
    }

    /// Turns to the neighboring page. Returns `false` when there is none in that direction.
    private func turnPage(_ turn: PageTurn) -> Bool {
        guard !isTurning, let current = currentController.flatMap({ index(of: $0.slot) }) else {
            return false
        }
        let target = current + (turn == .next ? 1 : -1)
        guard target >= 0, target <= displayedPages.count else {
            return false
        }
        show(slot(at: target), direction: turn == .next ? .forward : .reverse, animated: true)
        return true
    }

    private func didShow(_ controller: SinglePageViewController, at knownIndex: Int? = nil) {
        guard let index = knownIndex ?? index(of: controller.slot) else {
            return
        }
        recentSlots.removeAll { $0 == controller.slot }
        recentSlots.insert(controller.slot, at: 0)
        recentSlots = Array(recentSlots.prefix(maximumCachedPages))
        // Pages the data source made for a turn that never happened, or that were turned to long ago, are let go;
        // strokes on the outline whose page is still being created are not.
        let live = Set(recentSlots.prefix(maximumLiveCanvases))
        for (slot, cached) in controllers
        where !live.contains(slot) && cached.pageView.canvas?.holdsInkWithoutPage != true {
            canvases.discard(of: cached.pageView, displayScale: traitCollection.displayScale)
            cached.pageView.imagesView.keepsImages = false
            if !recentSlots.contains(slot) {
                controllers[slot] = nil
            }
        }
        // On the outline the status still counts the pages there are.
        let currentPage = min(index, max(displayedPages.count - 1, 0))
        if session.currentPageIndex != currentPage {
            session.currentPageIndex = currentPage
        }
        // The top bar's soft edge follows the scroll view of the page on screen.
        if contentScrollView(for: .top) !== controller.stackView {
            setContentScrollView(controller.stackView, for: .top)
        }
        updateSwipes()
        if focusesShownPage {
            focusesShownPage = false
            UIAccessibility.post(notification: .layoutChanged, argument: controller.pageView)
        }
    }

    private func updateAccessibility(of controller: SinglePageViewController) {
        let pageView = controller.pageView
        pageView.accessibilityLabel = accessibilityName(of: controller.slot)
        pageView.accessibilityHint = String(localized: "Swipe left or right with three fingers to turn the page.")
    }

    private func accessibilityName(of slot: Slot) -> String {
        switch slot {
        case .page:
            let number = (index(of: slot) ?? 0) + 1
            return String(localized: "Page \(number) of \(displayedPages.count)")
        case .outline:
            return String(localized: "New Page")
        }
    }

    // MARK: Swipes

    private var swipePolicy: PageTurnPolicy {
        PageTurnPolicy(
            fingersDraw: canvases.fingersDraw,
            zoom: currentController?.stackView.effectiveZoom ?? 1,
            isDrawing: canvases.isDrawing
        )
    }

    /// Takes the curl's pan to this view, behind the filter; its tap, which turns the page at a touch near the edge,
    /// stays off, since a finger resting on the page or a tap meant for undo would turn it.
    private func configureSwipes() {
        for gesture in pageController.gestureRecognizers {
            guard let pan = gesture as? UIPanGestureRecognizer else {
                gesture.isEnabled = false
                continue
            }
            pan.allowedTouchTypes = PageStackView.directTouchTypes
            // Two fingers pinch or scroll.
            pan.maximumNumberOfTouches = 1
            installFilter(on: pan)
            view.addGestureRecognizer(pan)
            curlGestures.append(pan)
        }
        fadeSwipe.addTarget(self, action: #selector(fadeSwiped))
        fadeSwipe.allowedTouchTypes = PageStackView.directTouchTypes
        fadeSwipe.maximumNumberOfTouches = 1
        installFilter(on: fadeSwipe)
        view.addGestureRecognizer(fadeSwipe)
    }

    private func installFilter(on pan: UIPanGestureRecognizer) {
        let filter = SwipeFilter(forwardingTo: pan.delegate) { [weak self] touch in
            guard let self else {
                return false
            }
            return self.swipePolicy.allowsSwipe(
                startingAt: touch.location(in: self.view).x,
                width: self.view.bounds.width
            )
        } shouldBegin: { [weak self] pan in
            guard let self else {
                return false
            }
            let translation = pan.translation(in: self.view)
            guard
                self.swipePolicy.allowsSwipes,
                PageTurnPolicy.isTurn(translation: translation),
                !self.imageEditor.holdsSelection(pan)
            else {
                return false
            }
            // The page curl raises an exception when a turn starts toward a page its data source does not have.
            return self.canTurn(translation.x < 0 ? .next : .previous)
        }
        pan.delegate = filter
        swipeFilters.append(filter)
    }

    /// Turning by swipe is on at or below fit width while nothing draws; the edge zones exist only while fingers draw.
    private func updateSwipes() {
        let allowsSwipes = swipePolicy.allowsSwipes
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        for gesture in curlGestures {
            gesture.isEnabled = allowsSwipes && !reduceMotion
        }
        fadeSwipe.isEnabled = allowsSwipes && reduceMotion
        for zone in edgeZones {
            zone.isHidden = !canvases.fingersDraw
        }
    }

    @objc private func fadeSwiped(_ pan: UIPanGestureRecognizer) {
        guard pan.state == .ended else {
            return
        }
        let turn = PageTurnPolicy.turn(
            forSwipe: pan.translation(in: view),
            velocity: pan.velocity(in: view),
            width: view.bounds.width
        )
        if let turn {
            _ = turnPage(turn)
        }
    }

    /// VoiceOver's three-finger swipe to the left goes to the next page, to the right to the previous one.
    private func turnPage(for direction: UIAccessibilityScrollDirection) -> Bool {
        let turn: PageTurn
        switch direction {
        case .left, .next: turn = .next
        case .right, .previous: turn = .previous
        default: return false
        }
        guard turnPage(turn) else {
            return false
        }
        focusesShownPage = true
        return true
    }

    // MARK: Input

    @objc private func sceneDidActivate() {
        if canvases.updateInputPolicy() {
            for controller in controllers.values {
                controller.stackView.fingersDraw = canvases.fingersDraw
            }
            updateSwipes()
        }
    }

    @objc private func reduceMotionDidChange() {
        updateSwipes()
    }
}

extension PageTurningViewController: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerBefore viewController: UIViewController
    ) -> UIViewController? {
        guard
            let slot = (viewController as? SinglePageViewController)?.slot,
            let index = index(of: slot),
            index > 0
        else {
            return nil
        }
        return controller(for: self.slot(at: index - 1))
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        viewControllerAfter viewController: UIViewController
    ) -> UIViewController? {
        guard
            let slot = (viewController as? SinglePageViewController)?.slot,
            let index = index(of: slot),
            index < displayedPages.count
        else {
            return nil
        }
        return controller(for: self.slot(at: index + 1))
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        willTransitionTo pendingViewControllers: [UIViewController]
    ) {
        isTurning = true
        for case let controller as SinglePageViewController in pendingViewControllers {
            prepare(controller)
        }
    }

    func pageViewController(
        _ pageViewController: UIPageViewController,
        didFinishAnimating finished: Bool,
        previousViewControllers: [UIViewController],
        transitionCompleted completed: Bool
    ) {
        isTurning = false
        if let current = currentController {
            didShow(current)
        }
    }
}

/// The surface's view, which turns the page for VoiceOver's three-finger swipes on the page.
private final class PageTurningView: UIView {
    var onAccessibilityScroll: ((UIAccessibilityScrollDirection) -> Bool)?

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        onAccessibilityScroll?(direction) ?? false
    }
}

/// A zone along an outer edge where, while fingers draw, a finger turns the page instead of drawing. It catches
/// finger touches only, so Apple Pencil writes up to the edge.
private final class EdgeZoneView: UIView {
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if event?.allTouches?.contains(where: { $0.type == .pencil }) == true {
            return false
        }
        return super.point(inside: point, with: event)
    }
}

/// Filters the touches a swipe gesture takes and when it may begin, and leaves everything else to the delegate the
/// gesture had, such as `UIPageViewController`'s own, which decides whether there is a page to turn to.
private final class SwipeFilter: NSObject, UIGestureRecognizerDelegate {
    private weak var original: (any UIGestureRecognizerDelegate)?
    private let shouldReceive: (UITouch) -> Bool
    private let shouldBegin: (UIPanGestureRecognizer) -> Bool

    init(
        forwardingTo original: (any UIGestureRecognizerDelegate)?,
        shouldReceive: @escaping (UITouch) -> Bool,
        shouldBegin: @escaping (UIPanGestureRecognizer) -> Bool
    ) {
        self.original = original
        self.shouldReceive = shouldReceive
        self.shouldBegin = shouldBegin
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard shouldReceive(touch) else {
            return false
        }
        return original?.gestureRecognizer?(gestureRecognizer, shouldReceive: touch) ?? true
    }

    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard let pan = gestureRecognizer as? UIPanGestureRecognizer, shouldBegin(pan) else {
            return false
        }
        return original?.gestureRecognizerShouldBegin?(gestureRecognizer) ?? true
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        original?.gestureRecognizer?(gestureRecognizer, shouldRecognizeSimultaneouslyWith: other) ?? false
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRequireFailureOf other: UIGestureRecognizer
    ) -> Bool {
        original?.gestureRecognizer?(gestureRecognizer, shouldRequireFailureOf: other) ?? false
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
        original?.gestureRecognizer?(gestureRecognizer, shouldBeRequiredToFailBy: other) ?? false
    }
}
