import NotebookDomain
import SwiftUI

/// Chooses how a notebook moves between pages, as checkmarked items in a menu: the editor's More menu and the View
/// menu.
struct PageNavigationPicker: View {
    @Binding var selection: PageNavigation

    var body: some View {
        Picker("Pages", selection: $selection) {
            ForEach(PageNavigation.allCases, id: \.self) { mode in
                Label(mode.title, systemImage: mode.systemImage).tag(mode)
            }
        }
        .pickerStyle(.inline)
    }
}

extension PageNavigationPicker {
    /// Switches the notebook open in `session`, which stays on its current page.
    init(session: EditorSession) {
        _selection = Binding {
            session.notebook.pageNavigation
        } set: { pageNavigation in
            Task { await session.setPageNavigation(pageNavigation) }
        }
    }
}
