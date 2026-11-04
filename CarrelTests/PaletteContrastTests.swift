import NotebookDomain
import Testing
import UIKit

@testable import Carrel

/// WCAG 2.2 contrast of the interface colors, computed from the colors the app actually resolves.
@MainActor
struct PaletteContrastTests {
    private let dark = UITraitCollection(userInterfaceStyle: .dark)
    private let light = UITraitCollection(userInterfaceStyle: .light)

    /// Red, green and blue in 0...1 of `color` resolved for `traits`, laid over `background` by its alpha.
    private func components(
        of color: UIColor,
        over background: UIColor? = nil,
        in traits: UITraitCollection
    ) -> [CGFloat] {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        color.resolvedColor(with: traits).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let rgb = [red, green, blue]
        guard let background else {
            return rgb
        }
        let below = components(of: background, in: traits)
        return (0..<3).map { rgb[$0] * alpha + below[$0] * (1 - alpha) }
    }

    private func luminance(_ rgb: [CGFloat]) -> CGFloat {
        let linear = rgb.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }

    private func contrast(_ foreground: [CGFloat], _ background: [CGFloat]) -> CGFloat {
        let (first, second) = (luminance(foreground), luminance(background))
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    private func contrast(_ foreground: UIColor, on background: UIColor, in traits: UITraitCollection) -> CGFloat {
        contrast(
            components(of: foreground, over: background, in: traits),
            components(of: background, in: traits)
        )
    }

    private func rounded(_ ratio: CGFloat) -> Double {
        (Double(ratio) * 10).rounded() / 10
    }

    @Test func walnutKeepsTheContrastTheOwnerMeasured() {
        #expect(rounded(contrast(Palette.primaryText, on: Palette.desk, in: dark)) == 12.4)
        #expect(rounded(contrast(Palette.secondaryText, on: Palette.surface, in: dark)) == 6.0)
        #expect(rounded(contrast(Palette.accent, on: Palette.desk, in: dark)) == 7.8)
    }

    /// AA asks 4.5:1 for text; accent and destructive are text too, as button titles and links.
    @Test func darkTextMeetsAAOnEveryBackground() {
        for background in [Palette.desk, Palette.surface, Palette.groupedBackground] {
            for text in [Palette.primaryText, Palette.secondaryText, Palette.accent, Palette.destructive] {
                #expect(contrast(text, on: background, in: dark) >= 4.5)
            }
        }
    }

    @Test func darkGraphicsAndAccentFillsMeetAA() {
        // Stars, indicators and the dashed next-page outline are graphics, which need 3:1.
        #expect(contrast(Palette.secondaryAccent, on: Palette.desk, in: dark) >= 3)
        #expect(contrast(Palette.secondaryText, on: Palette.desk, in: dark) >= 3)
        #expect(contrast(Palette.onAccent, on: Palette.accent, in: dark) >= 4.5)
        #expect(contrast(Palette.onAccent, on: Palette.accent, in: light) >= 4.5)
        // The system's white on the selected row would fail, which is why the row uses On Accent.
        #expect(contrast(.white, on: Palette.accent, in: dark) < 4.5)
    }

    /// Separators are decorative: visible on the rows they divide, never louder than text.
    @Test func darkSeparatorStaysDecorative() {
        let ratio = contrast(Palette.separator, on: Palette.surface, in: dark)

        #expect(ratio >= 1.2 && ratio <= 1.4)
    }

    /// Night paper is darker than the Walnut desk. Its edge must stay lighter than the paper and the desk, a lit edge
    /// rather than the rim of a hole, and about as distinct from the desk as the 8% edge was from the old one (1.4:1).
    @Test func nightPaperKeepsAVisibleEdgeOnTheWalnutDesk() {
        let nightColor = PaperRenderer.colors(for: .night).background
        let night = components(of: nightColor, in: dark)
        let desk = components(of: Palette.desk, in: dark)
        let edge = components(of: Palette.nightPaperEdge, over: nightColor, in: dark)

        #expect(luminance(night) < luminance(desk))
        #expect(luminance(edge) > luminance(desk))
        #expect(contrast(edge, desk) >= 1.35)
    }

    /// Walnut replaced only the dark values; the light theme is the one the proposal specified.
    @Test func lightValuesAreUnchanged() {
        let expected: [(UIColor, UInt32)] = [
            (Palette.desk, 0xE9E1D3),
            (Palette.primaryText, 0x2B241E),
            (Palette.secondaryText, 0x65584B),
            (Palette.accent, 0x2F6B4F),
            (Palette.onAccent, 0xFFFFFF),
            (Palette.secondaryAccent, 0x9A6A2C),
            (Palette.destructive, 0xB3261E),
            (Palette.pageShadow, 0x3B2A1A),
            (Palette.separator, 0xDDD2C2),
        ]
        for (color, hex) in expected {
            #expect(color.resolvedColor(with: light).hexValue == hex)
        }
        // Sheets keep the system's grouped colors in the light theme.
        let systemColors: [(UIColor, UIColor)] = [
            (Palette.groupedBackground, .systemGroupedBackground),
            (Palette.surface, .secondarySystemGroupedBackground),
        ]
        for (color, system) in systemColors {
            #expect(color.resolvedColor(with: light).hexValue == system.resolvedColor(with: light).hexValue)
        }
        #expect(Palette.coverEdge.resolvedColor(with: light).cgColor.alpha == 0)
        #expect(abs(Palette.nightPaperEdge.resolvedColor(with: light).cgColor.alpha - 0.08) < 0.001)
    }
}
