import NotebookDomain
import SwiftUI

/// A notebook as an object on the desk: material, spine, a paper label with the title.
struct NotebookCoverView: View {
    let preset: CoverPreset
    var title: String?
    var isFavorite = false

    private var appearance: CoverAppearance {
        CoverAppearance(preset)
    }

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: 3,
            bottomLeadingRadius: 3,
            bottomTrailingRadius: 8,
            topTrailingRadius: 8
        )
        ZStack(alignment: .leading) {
            shape.fill(appearance.base)
            shape.fill(materialShading)
            Rectangle()
                .fill(appearance.spine)
                .frame(width: 10)
                .overlay(alignment: .trailing) {
                    Rectangle().fill(.white.opacity(0.12)).frame(width: 1)
                }
            if let title {
                label(title)
            }
        }
        // Clear in the light theme, where the shadow already lifts the cover off the desk.
        .overlay(alignment: .top) {
            Rectangle().fill(Theme.coverEdge).frame(height: 0.5)
        }
        .clipShape(shape)
        .overlay(alignment: .topTrailing) {
            if isFavorite {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.secondaryAccent)
                    .padding(Theme.Spacing.s)
                    .accessibilityLabel("Favorite")
            }
        }
        .aspectRatio(0.72, contentMode: .fit)
        .shadow(color: Theme.pageShadow.opacity(Theme.Elevation.cover), radius: 6, x: 0, y: 4)
    }

    private var materialShading: LinearGradient {
        let sheen = appearance.material.sheen
        return LinearGradient(
            colors: [.white.opacity(sheen), .clear, .black.opacity(sheen)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private func label(_ title: String) -> some View {
        Text(title)
            .font(.serifTitle(.subheadline))
            .foregroundStyle(Color(uiColor: Palette.coverLabelText))
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .padding(.horizontal, Theme.Spacing.s)
            .padding(.vertical, Theme.Spacing.s)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: Palette.coverLabelPaper), in: .rect(cornerRadius: 3))
            .padding(.leading, 22)
            .padding(.trailing, 12)
            .frame(maxHeight: .infinity, alignment: .top)
            .padding(.top, 28)
    }
}
