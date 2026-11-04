import SwiftUI

extension View {
    /// The background of a form in a sheet: the system's grouped background in the light theme, the desk in the dark
    /// one, so a sheet stays as warm as the desk it rises from. Its sections take `Theme.surface` as their rows'
    /// background, because a row's background can only be set on the rows.
    func groupedSurfaceBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.groupedBackground)
    }
}
