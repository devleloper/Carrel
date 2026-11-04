import NotebookDomain
import UIKit

/// One page of a notebook that turns pages, in its own zoomable stack: at fit width a page taller than the window
/// scrolls up and down, and a zoomed page pans.
final class SinglePageViewController: UIViewController {
    /// What a controller shows: a page, or the outline of the next page after the last one.
    enum Slot: Hashable {
        case page(Page.ID)
        case outline
    }

    private(set) var slot: Slot
    let pageView = PageView()
    let stackView = PageStackView()

    init(slot: Slot) {
        self.slot = slot
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // The whole view turns with the page, so the desk around it is part of the sheet the curl lifts; a clear view
        // would show the next page through the desk while it turns.
        view.backgroundColor = Palette.desk
        stackView.frame = view.bounds
        stackView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(stackView)
        stackView.setPageViews([pageView])
        // VoiceOver reaches the page as one element, and a three-finger swipe on it turns the page.
        pageView.isAccessibilityElement = true
    }

    /// The outline's first stroke made it a page; the controller shows that page from now on.
    func outlineDidBecome(_ page: Page) {
        slot = .page(page.id)
    }

    /// Lays the page out again after its size changed.
    func pageDidChange() {
        stackView.setPageViews([pageView])
    }
}
