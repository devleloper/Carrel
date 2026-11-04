import Foundation
import NotebookDomain

/// Settings that new notebooks start with. Each notebook keeps its own copy, changed from the editor.
@Observable
final class NewNotebookPreferences {
    /// New notebooks turn pages unless the user chose vertical scroll in Settings.
    static let defaultPageNavigation = PageNavigation.pageTurning

    var pageNavigation: PageNavigation {
        didSet { defaults.set(pageNavigation.rawValue, forKey: Self.pageNavigationKey) }
    }

    @ObservationIgnored private let defaults: UserDefaults

    private static let pageNavigationKey = "newNotebookPageNavigation"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        self.pageNavigation =
            defaults.string(forKey: Self.pageNavigationKey).flatMap(PageNavigation.init(rawValue:))
            ?? Self.defaultPageNavigation
    }
}
