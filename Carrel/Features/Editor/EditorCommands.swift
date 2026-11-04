import NotebookDomain
import SwiftUI

/// The editor's items in the View menu. They act on the notebook open in the focused window and are disabled
/// elsewhere; with fingers drawing they are the only way back to fitting the width after a pinch, and with a keyboard
/// the quickest way to turn pages.
struct EditorCommands: Commands {
    @FocusedValue(EditorSession.self) private var session

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Section {
                button("Zoom In", command: .zoomIn, shortcut: "+")
                button("Zoom Out", command: .zoomOut, shortcut: "-")
                button("Fit Width", command: .fitWidth, shortcut: "0")
            }
            // ⌘→ and ⌘← are free in the editor, and in a text field the field keeps them for moving the cursor.
            Section {
                button("Next Page", turn: .next, shortcut: .rightArrow)
                button("Previous Page", turn: .previous, shortcut: .leftArrow)
            }
            Section {
                if let session {
                    PageNavigationPicker(session: session)
                } else {
                    PageNavigationPicker(selection: .constant(.pageTurning))
                        .disabled(true)
                }
            }
        }
    }

    private func button(
        _ title: LocalizedStringKey,
        command: PageStackLayout.ZoomCommand,
        shortcut: KeyEquivalent
    ) -> some View {
        Button(title) { session?.zoomCommand = command }
            .keyboardShortcut(shortcut)
            .disabled(session == nil)
    }

    private func button(_ title: LocalizedStringKey, turn: PageTurn, shortcut: KeyEquivalent) -> some View {
        Button(title) { session?.pageTurn = turn }
            .keyboardShortcut(shortcut)
            .disabled(session == nil)
    }
}
