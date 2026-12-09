import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The top bar's "+": puts an image from Photos, Files, the camera or the pasteboard in the middle of the page in view,
/// selected.
struct InsertMenu: View {
    let session: EditorSession
    @State private var isPickingPhoto = false
    @State private var photo: PhotosPickerItem?
    @State private var isImportingFile = false
    @State private var isTakingPhoto = false
    @State private var canPaste = false

    var body: some View {
        Menu {
            Button("Photos", systemImage: "photo.on.rectangle") { isPickingPhoto = true }
            Button("Files", systemImage: "folder") { isImportingFile = true }
            Button("Camera", systemImage: "camera") { isTakingPhoto = true }
                .disabled(!CameraPicker.isAvailable)
            Button("Paste", systemImage: "doc.on.clipboard", action: paste)
                .disabled(!canPaste)
        } label: {
            Label("Insert", systemImage: "plus")
        }
        .accessibilityIdentifier("insertMenu")
        // The pickers run outside the menu, which is gone by the time they are shown.
        .photosPicker(isPresented: $isPickingPhoto, selection: $photo, matching: .images)
        .onChange(of: photo) { _, item in
            guard let item else {
                return
            }
            photo = nil
            Task { await insertPhoto(item) }
        }
        .fileImporter(isPresented: $isImportingFile, allowedContentTypes: [.image]) { result in
            insertFile(result)
        }
        .fullScreenCover(isPresented: $isTakingPhoto) {
            CameraPicker(onCapture: insert)
                .ignoresSafeArea()
        }
        // Whether the pasteboard holds an image is read without asking for permission; its contents are read only
        // when the user chooses Paste. Unlike ⌘V, this button is the app's own, so for an image copied in another app
        // the system asks once whether Carrel may paste.
        .task {
            canPaste = UIPasteboard.general.hasImages
        }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            canPaste = UIPasteboard.general.hasImages
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            canPaste = UIPasteboard.general.hasImages
        }
    }

    /// The photo as it is stored in the library, so it is not encoded twice.
    private func insertPhoto(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                return
            }
            insert(data)
        } catch {
            session.errorMessage = UserFacingError.message(for: error)
        }
    }

    private func insertFile(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let isScoped = url.startAccessingSecurityScopedResource()
            defer {
                if isScoped {
                    url.stopAccessingSecurityScopedResource()
                }
            }
            insert(try Data(contentsOf: url))
        } catch {
            session.errorMessage = UserFacingError.message(for: error)
        }
    }

    /// Takes the first image on the pasteboard as the bytes it was copied in, or as a PNG when an app put only an
    /// image object there.
    private func paste() {
        let pasteboard = UIPasteboard.general
        for type in pasteboard.types where UTType(type)?.conforms(to: .image) == true {
            if let data = pasteboard.data(forPasteboardType: type) {
                insert(data)
                return
            }
        }
        if let data = pasteboard.image?.pngData() {
            insert(data)
        }
    }

    private func insert(_ data: Data) {
        Task {
            if let image = await session.importImage(data) {
                session.imageToPlace = image
            }
        }
    }
}
