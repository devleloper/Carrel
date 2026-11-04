import UIKit

/// Reading Room colors: the single source for UIKit views and, through `Theme`, for SwiftUI.
/// Every interface color has a light and a dark value. The dark values are the Walnut palette (ADR 0010).
enum Palette {
    static let desk = UIColor(light: 0xE9E1D3, dark: 0x2A2521)
    static let primaryText = UIColor(light: 0x2B241E, dark: 0xEFE7DB)
    static let secondaryText = UIColor(light: 0x65584B, dark: 0xB9AE9F)
    static let accent = UIColor(light: 0x2F6B4F, dark: 0x8FC6A6)
    /// Text and symbols on a fill of `accent`, such as the selected row of the sidebar.
    static let onAccent = UIColor(light: 0xFFFFFF, dark: 0x14211A)
    static let secondaryAccent = UIColor(light: 0x9A6A2C, dark: 0xD8A866)
    static let destructive = UIColor(light: 0xB3261E, dark: 0xF28B82)
    static let pageShadow = UIColor(light: 0x3B2A1A, dark: 0x000000)
    static let separator = UIColor(light: 0xDDD2C2, dark: 0x4D443B)
    /// Behind the groups of a sheet or settings, and the groups' rows. The light theme keeps the system's grouped
    /// colors; in the dark theme a sheet is the desk with rows of surface, so it stays warm beside the desk.
    static let groupedBackground = UIColor(light: .systemGroupedBackground, dark: 0x2A2521)
    static let surface = UIColor(light: .secondarySystemGroupedBackground, dark: 0x352F29)
    /// Text printed on the paper labels of covers. Covers are objects on the desk and keep their colors in dark mode.
    static let coverLabelText = UIColor(hex: 0x2B241E)
    static let coverLabelPaper = UIColor(hex: 0xF6EEDC)
    /// The light catching the top edge of a cover on the dark desk, which Black Leather would otherwise blend into.
    static let coverEdge = UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.08) : .clear
    }
    /// The edge of Night paper, which looks the same in either theme. Its strength follows the desk rather than the
    /// paper: Night is darker than the Walnut desk, and the edge keeps it reading as a sheet lying on the desk.
    static let nightPaperEdge = UIColor { traits in
        UIColor(white: 1, alpha: traits.userInterfaceStyle == .dark ? 0.12 : 0.08)
    }
}
