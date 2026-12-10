import NotebookDomain
import SwiftUI

/// The editor: pages fill the window and scroll under the top bar, or turn one at a time; glass controls float above
/// them.
struct NotebookEditorView: View {
    @Bindable var session: EditorSession
    @Environment(ToolPaletteModel.self) private var palette
    @State private var topBarHeight: CGFloat = 0
    @State private var isShowingOverview = false
    @State private var exportedFile: SharedFile?
    @State private var isRenaming = false
    @State private var titleDraft = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            Theme.desk.ignoresSafeArea()
            canvas
                .ignoresSafeArea()
                .overlay { PenTipPaletteLayer(palette: palette) }
        }
        // Inside the top bar's safe area, so the palette centers on the page area and never runs under the bar.
        .overlay { ToolPaletteView(palette: palette) }
        // A safe area bar, unlike an inset, drives the scroll edge effect of the scroll view beneath it, including
        // the canvas's UIKit one. The canvas ignores the safe area to reach under the bar, so it is told the bar's
        // height to keep the first page clear of it.
        .safeAreaBar(edge: .top) {
            EditorTopBar(
                session: session,
                palette: palette,
                onClose: close,
                onShowOverview: { isShowingOverview = true },
                onRename: {
                    // The title field takes the Delete key, which deletes the selected image otherwise.
                    session.select(nil)
                    titleDraft = session.notebook.title
                    isRenaming = true
                },
                onExport: { Task { await exportPDF() } }
            )
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                topBarHeight = height
            }
        }
        .overlay(alignment: .bottom) { recoveryBanner }
        .sheet(isPresented: $isShowingOverview) {
            PageOverviewView(session: session)
        }
        .sheet(item: $exportedFile) { file in
            ActivityView(items: [file.url])
        }
        .alert("Rename Notebook", isPresented: $isRenaming) {
            TextField("Title", text: $titleDraft)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let title = titleDraft
                Task { await session.rename(to: title) }
            }
        }
        .errorAlert($session.errorMessage)
        // The zoom transition would otherwise take a pinch on the pages as a request to close the notebook: it would
        // win the gesture from the canvas's zoom and close the editor without the save that `close()` waits for.
        .interactiveDismissDisabled()
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                saveInBackground()
            }
        }
    }

    /// A notebook's way of moving between pages picks the surface. Switching replaces it, on the same page.
    @ViewBuilder
    private var canvas: some View {
        // The pencil gesture that opens the palette at the pen tip also closes it.
        switch session.notebook.pageNavigation {
        case .pageTurning:
            NotebookCanvas<PageTurningViewController>(
                session: session,
                palette: palette,
                topBarHeight: topBarHeight,
                onShowPalette: palette.togglePenTipPalette(at:)
            )
        case .verticalScroll:
            NotebookCanvas<NotebookCanvasViewController>(
                session: session,
                palette: palette,
                topBarHeight: topBarHeight,
                onShowPalette: palette.togglePenTipPalette(at:)
            )
        }
    }

    /// The editor closes only once everything is on disk; if a write fails it stays open with the error.
    private func close() {
        Task {
            if await session.saveAll() {
                dismiss()
            }
        }
    }

    private func saveInBackground() {
        let session = session
        BackgroundTask.run(named: "Save notebook") {
            await session.imageEditsSaved()
            await session.autosaver.flush()
        }
    }

    private func exportPDF() async {
        do {
            exportedFile = SharedFile(url: try await session.exportPDF())
        } catch {
            session.errorMessage = UserFacingError.message(for: error)
        }
    }

    @ViewBuilder
    private var recoveryBanner: some View {
        if let notice = session.recoveryNotice {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: "bandage")
                Text(notice)
                    .font(.subheadline)
                Button("OK") { session.dismissRecoveryNotice() }
            }
            .padding(Theme.Spacing.m)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, Theme.Spacing.xl)
        }
    }
}

/// Title, page and save status, and the editor's actions.
private struct EditorTopBar: View {
    let session: EditorSession
    @Bindable var palette: ToolPaletteModel
    let onClose: () -> Void
    let onShowOverview: () -> Void
    let onRename: () -> Void
    let onExport: () -> Void

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            Button(action: onClose) {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Library")
            .accessibilityIdentifier("closeEditor")

            VStack(alignment: .leading, spacing: 2) {
                Text(session.notebook.title)
                    .font(.headline)
                    .foregroundStyle(Theme.primaryText)
                    .lineLimit(1)
                Text(statusLine)
                    .font(.subheadline)
                    .foregroundStyle(session.autosaver.status == .notSaved ? Theme.destructive : Theme.secondaryText)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("saveStatus")
            }

            Spacer()

            GlassEffectContainer(spacing: Theme.Spacing.s) {
                HStack(spacing: Theme.Spacing.s) {
                    Button("Undo", systemImage: "arrow.uturn.backward") { session.undoManager.undo() }
                        .disabled(!session.canUndo)
                    Button("Redo", systemImage: "arrow.uturn.forward") { session.undoManager.redo() }
                        .disabled(!session.canRedo)
                    Button("Pages", systemImage: "square.grid.2x2", action: onShowOverview)
                    PaperButton(session: session)
                    InsertMenu(session: session)
                    moreMenu
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                // Round buttons of one size, whatever the proportions of their symbols.
                .buttonBorderShape(.circle)
            }
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, Theme.Spacing.s)
        // Pages lie under the whole bar. Without a shape, only the buttons themselves are hit-testable and every
        // other touch in the bar, including one just beside a button, reaches the canvas and scrolls or draws.
        .contentShape(.rect)
    }

    private var statusLine: String {
        let pageNumber = min(session.currentPageIndex + 1, session.pages.count)
        let page = String(localized: "Page \(pageNumber) of \(session.pages.count)")
        return "\(page) · \(statusText)"
    }

    private var statusText: String {
        switch session.autosaver.status {
        case .saved: String(localized: "Saved")
        case .edited: String(localized: "Edited")
        case .stalled: String(localized: "Saving…")
        case .notSaved: String(localized: "Not Saved")
        }
    }

    private var moreMenu: some View {
        Menu {
            Button("Rename…", systemImage: "pencil", action: onRename)
            Toggle("Ruler", systemImage: "ruler", isOn: $palette.isRulerActive)
            // Also in the View menu, but reachable here without a keyboard.
            PageNavigationPicker(session: session)
            Divider()
            Button("Export PDF", systemImage: "square.and.arrow.up", action: onExport)
        } label: {
            Label {
                Text("More")
            } icon: {
                // The ellipsis is wide and low, and its glass would be a flat pill beside the round buttons. A hidden
                // symbol of their size gives it the same box, which grows with the text size as theirs do.
                Image(systemName: "square.grid.2x2")
                    .hidden()
                    .overlay { Image(systemName: "ellipsis") }
            }
        }
    }

}
