/// How the editor moves between the pages of a notebook. It is a way of reading the notebook, not page content: the
/// pages, their order and their ink are the same in both.
public enum PageNavigation: String, Codable, CaseIterable, Sendable {
    /// One page at a time; a swipe turns it with a page curl.
    case pageTurning
    /// Every page in one vertical stream.
    case verticalScroll

    /// What notebooks written before the choice existed do: they always scrolled vertically.
    public static let unspecified = PageNavigation.verticalScroll
}
