import NotebookDomain
import UIKit

extension PaperTone {
    /// The appearance a page and its ink take on this paper, whatever the app's theme. PencilKit keeps ink colors
    /// in their light variant and converts them for the dark appearance, so the same strokes stay readable on
    /// Night paper while the colors stored in the notebook never change.
    var inkAppearance: UIUserInterfaceStyle {
        switch self {
        case .white, .cream, .linen: .light
        case .night: .dark
        }
    }

    /// The line around a page on this paper. Night is darker than the dark desk and casts little visible shadow on
    /// it, so it gets a faint light edge instead, a little stronger there than on the light desk, where the shadow
    /// already separates the page. It is resolved against the desk's appearance, not the paper's.
    var edge: UIColor? {
        switch self {
        case .white, .cream, .linen: nil
        case .night: Palette.nightPaperEdge
        }
    }
}
