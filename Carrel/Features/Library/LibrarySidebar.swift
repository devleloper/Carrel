import NotebookDomain
import SwiftUI

struct LibrarySidebar: View {
    @Bindable var model: LibraryModel
    @Binding var isShowingSettings: Bool
    @State private var isCreatingFolder = false
    @State private var renamingFolder: Folder?
    @State private var titleDraft = ""

    var body: some View {
        List(selection: $model.section) {
            row(.all)
            row(.favorites)

            Section("Folders") {
                ForEach(model.folders) { folder in
                    row(.folder(folder.id))
                        .contextMenu {
                            Button("Rename…", systemImage: "pencil") {
                                titleDraft = folder.title
                                renamingFolder = folder
                            }
                            Button("Delete Folder", systemImage: "trash", role: .destructive) {
                                Task { await model.deleteFolder(folder) }
                            }
                        }
                }
                Button("New Folder", systemImage: "folder.badge.plus") {
                    titleDraft = ""
                    isCreatingFolder = true
                }
                .foregroundStyle(Theme.accent)
            }

            row(.trash)
        }
        .navigationTitle("Carrel")
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button("Settings", systemImage: "gearshape") {
                    isShowingSettings = true
                }
            }
        }
        .alert("New Folder", isPresented: $isCreatingFolder) {
            TextField("Name", text: $titleDraft)
            Button("Cancel", role: .cancel) {}
            Button("Create") {
                let title = titleDraft
                Task { await model.createFolder(named: title) }
            }
        }
        .alert("Rename Folder", isPresented: Binding(presenting: $renamingFolder)) {
            TextField("Name", text: $titleDraft)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                if let folder = renamingFolder {
                    let title = titleDraft
                    Task { await model.renameFolder(folder, to: title) }
                }
            }
        }
    }

    private func row(_ section: LibraryModel.Section) -> some View {
        SidebarRowLabel(title: model.title(of: section), systemImage: section.systemImage)
            .tag(section)
    }
}

/// A sidebar row. On the accent fill of an emphasized selection the system writes in white, which has 1.9:1 on the
/// light accent of the dark theme, so the row writes in On Accent there instead.
private struct SidebarRowLabel: View {
    let title: String
    let systemImage: String
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        if prominence == .increased {
            Label(title, systemImage: systemImage)
                .foregroundStyle(Theme.onAccent)
        } else {
            Label(title, systemImage: systemImage)
        }
    }
}
