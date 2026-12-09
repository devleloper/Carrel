import NotebookData
import NotebookDomain
import PencilKit
import SwiftUI

/// What the editor may do with a page's ink.
enum PageInk {
    case editable(PKDrawing)
    case readOnly(message: String)

    var drawing: PKDrawing? {
        switch self {
        case .editable(let drawing): drawing
        case .readOnly: nil
        }
    }
}

/// One open notebook: its pages and the ink being edited.
///
/// Ink is written by `InkAutosaver`; every change to the page structure is an intent of `NotebookStore`, so the
/// rules for sort keys and modification dates live in one place and are tested there.
@Observable
final class EditorSession: Identifiable {
    let id: Notebook.ID
    let autosaver: InkAutosaver
    let undoManager = UndoManager()
    /// Whether Undo and Redo have anything to do. `UndoManager` is not observable, so the canvas reports every
    /// change to the history through `undoHistoryDidChange()`.
    private(set) var canUndo = false
    private(set) var canRedo = false
    private(set) var notebook: Notebook
    private(set) var pages: [Page] = []
    private(set) var trashedPages: [Page] = []
    private(set) var recoveryNotice: String?
    var errorMessage: String?
    var currentPageIndex = 0
    /// Set by the page overview; the canvas scrolls there and clears it.
    var scrollTarget: Page.ID?
    /// Set by the View menu; the canvas zooms and clears it.
    var zoomCommand: PageStackLayout.ZoomCommand?
    /// Set by the View menu; the canvas turns or scrolls to the page and clears it.
    var pageTurn: PageTurn?
    /// Set once an image from the Insert menu is stored; the canvas places it in the middle of what is in view and
    /// clears it.
    var imageToPlace: ImportedImage?
    /// The image with handles around it, which a finger moves and Delete removes.
    private(set) var selectedImage: ImageSelection?

    private let store: NotebookStore
    private let drawings: DrawingCache
    private let decodedImages = DecodedImages()
    /// Image edits are shown at once and written one after another, in the order they were made.
    @ObservationIgnored private var imageWrites: Task<Void, Never>?
    @ObservationIgnored private var pendingImageWrites = 0
    /// The last image edit that could not be written, until one is written again; closing the editor reports it.
    @ObservationIgnored private var imageWriteError: (any Error)?

    private init(store: NotebookStore, manifest: NotebookManifest, autosavePolicy: AutosavePolicy) {
        let drawings = DrawingCache()
        self.id = manifest.notebook.id
        self.notebook = manifest.notebook
        self.store = store
        self.drawings = drawings
        self.autosaver = InkAutosaver(store: store, policy: autosavePolicy) { drawings.inkData(for: $0) }
        apply(manifest)
    }

    static func open(_ store: NotebookStore, autosavePolicy: AutosavePolicy = AutosavePolicy()) async -> EditorSession {
        EditorSession(store: store, manifest: await store.manifest, autosavePolicy: autosavePolicy)
    }

    var currentPage: Page? {
        pages.indices.contains(currentPageIndex) ? pages[currentPageIndex] : nil
    }

    /// Writes everything now: ink, and image edits still on their way to the store. Returns `false` and sets
    /// `errorMessage` when something could not be saved; the editor then stays open, so unsaved changes are not
    /// thrown away with it.
    func saveAll() async -> Bool {
        await imageEditsSaved()
        await autosaver.flush()
        guard let error = imageWriteError ?? autosaver.lastError else {
            return true
        }
        errorMessage = UserFacingError.message(for: error)
        return false
    }

    // MARK: Ink

    func ink(for pageID: Page.ID) async -> PageInk {
        if let drawing = drawings[pageID] {
            return .editable(drawing)
        }
        let result = await store.ink(for: pageID)
        // While the store was reading, the page may have been loaded by another caller or drawn on; the
        // drawing in memory is newer than the file.
        if let drawing = drawings[pageID] {
            return .editable(drawing)
        }
        switch result {
        case .empty:
            return .editable(PKDrawing())
        case .ink(let ink):
            return decode(ink, for: pageID)
        case .recovered(let ink):
            recoveryNotice = String(localized: "A damaged page was restored from its last saved version.")
            return decode(ink, for: pageID)
        case .damaged:
            recoveryNotice = String(localized: "A damaged page could not be restored. Its files were kept.")
            return .editable(PKDrawing())
        case .missing:
            recoveryNotice = String(localized: "The ink of a page is missing. The page was left blank.")
            return .editable(PKDrawing())
        case .requiresNewerSystem:
            return .readOnly(message: String(localized: "This page was written with a newer version of iPadOS."))
        }
    }

    func undoHistoryDidChange() {
        if canUndo != undoManager.canUndo {
            canUndo = undoManager.canUndo
        }
        if canRedo != undoManager.canRedo {
            canRedo = undoManager.canRedo
        }
    }

    func drawingDidChange(_ drawing: PKDrawing, on pageID: Page.ID) {
        drawings[pageID] = drawing
        autosaver.pageDidChange(pageID)
    }

    func inkImage(for page: Page, scale: CGFloat) -> UIImage? {
        drawings.image(for: page, scale: scale)
    }

    func thumbnail(for page: Page, scale: CGFloat) async -> UIImage? {
        _ = await ink(for: page.id)
        return drawings.image(for: page, scale: scale)
    }

    /// The images of a page on a transparent background, to lie between its paper and its ink in a thumbnail.
    /// `scale` is pixels per page point.
    func imageLayer(for page: Page, scale: CGFloat) async -> UIImage? {
        guard !page.imagePlacements.isEmpty else {
            return nil
        }
        let images = await decodedImages(for: page.imagePlacements, scale: scale)
        let size = CGSize(width: page.size.width, height: page.size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            PageImageRenderer.draw(
                page.imagePlacements,
                images: images,
                pageSize: page.size,
                in: CGRect(origin: .zero, size: size),
                context: context.cgContext
            )
        }
    }

    func dismissRecoveryNotice() {
        recoveryNotice = nil
    }

    /// Read-only pages are exported with their paper and images only: their ink cannot be decoded on this system.
    func exportPDF() async throws -> URL {
        await imageEditsSaved()
        return try await PDFExporter.export(title: notebook.title, pages: pages) { page in
            let drawing = await self.ink(for: page.id).drawing
            let images = await self.exportImages(for: page.imagePlacements)
            return PDFExporter.Content(page: page, drawing: drawing, images: images)
        }
    }

    /// Images for one exported page, decoded at the resolution of the ink: sharp in print, small on disk. They bypass
    /// the cache of the images on screen, which they would push out, and go once their page is written.
    private func exportImages(for placements: [ImagePlacement]) async -> [AssetID: CGImage] {
        var images: [AssetID: CGImage] = [:]
        for (assetID, side) in longestSides(of: placements) {
            guard let url = store.imageURL(for: assetID) else {
                continue
            }
            let size = DecodedImages.bucket(for: side * PDFExporter.rasterScale, largest: 4096)
            images[assetID] = await ImageDecoder.image(at: url, maxPixelSize: size)
        }
        return images
    }

    private func decode(_ ink: InkData, for pageID: Page.ID) -> PageInk {
        guard let drawing = try? InkCodec.drawing(from: ink) else {
            return .readOnly(message: String(localized: "This page could not be read."))
        }
        drawings[pageID] = drawing
        return .editable(drawing)
    }

    // MARK: Images

    /// Stores an image from Photos, Files, the camera, the pasteboard or a drop as an asset of the notebook, ready to
    /// be placed. Returns `nil` and sets `errorMessage` when the image cannot be read or stored.
    func importImage(_ imageData: Data) async -> ImportedImage? {
        do {
            return try await store.importImage(imageData)
        } catch {
            errorMessage = UserFacingError.message(for: error)
            return nil
        }
    }

    /// The asset decoded with its longer side at least `pixelSize`, or `nil` when its file is missing or damaged.
    func image(of assetID: AssetID, pixelSize: CGFloat) async -> CGImage? {
        guard let url = store.imageURL(for: assetID) else {
            return nil
        }
        return await decodedImages.image(of: assetID, at: url, pixelSize: pixelSize)
    }

    func releaseDecodedImages() {
        decodedImages.removeAll()
    }

    func placement(_ selection: ImageSelection) -> ImagePlacement? {
        pages.first { $0.id == selection.pageID }?.imagePlacements.first { $0.id == selection.placementID }
    }

    func select(_ selection: ImageSelection?) {
        guard selectedImage != selection else {
            return
        }
        selectedImage = selection.flatMap { placement($0) == nil ? nil : $0 }
    }

    /// Puts an image on a page, on top of the others, and selects it.
    func addImage(_ placement: ImagePlacement, to pageID: Page.ID) {
        edit(.add(placement, index: nil), on: pageID, actionName: String(localized: "Insert Image"))
    }

    /// Moves, scales or turns an image, as one step of the undo history.
    func setFrame(_ frame: PageRect, rotation: Double, of selection: ImageSelection) {
        guard var placement = placement(selection), placement.frame != frame || placement.rotation != rotation else {
            return
        }
        placement.frame = frame
        placement.rotation = rotation
        edit(.update(placement), on: selection.pageID, actionName: String(localized: "Move Image"))
    }

    func deleteSelectedImage() {
        guard let selection = selectedImage else {
            return
        }
        edit(.remove(selection.placementID), on: selection.pageID, actionName: String(localized: "Delete Image"))
    }

    /// Waits until every image edit made so far is on disk, or has failed.
    func imageEditsSaved() async {
        while let writes = imageWrites, pendingImageWrites > 0 {
            await writes.value
        }
    }

    private enum ImageEdit {
        case add(ImagePlacement, index: Int?)
        case update(ImagePlacement)
        case remove(ImagePlacement.ID)
    }

    /// Shows an image edit at once, registers its inverse for undo, and saves it.
    ///
    /// The inverse is registered before anything is awaited: registered during an undo it lands on the redo stack,
    /// and registered later it would count as a new edit and clear redo. Undo targets the session rather than a
    /// canvas, so discarding a canvas when its page scrolls away keeps the history of the page's images.
    private func edit(_ edit: ImageEdit, on pageID: Page.ID, actionName: String) {
        // A page moved to the Trash keeps its history: undo still edits it, and shows the result once it is restored.
        let isInTrash = !pages.contains { $0.id == pageID }
        guard let page = (isInTrash ? trashedPages : pages).first(where: { $0.id == pageID }) else {
            return
        }
        var placements = page.imagePlacements
        let inverse: ImageEdit
        let selection: ImageSelection?
        switch edit {
        case .add(let placement, let index):
            guard !placements.contains(where: { $0.id == placement.id }) else {
                return
            }
            placements.insert(placement, at: min(max(index ?? placements.count, 0), placements.count))
            inverse = .remove(placement.id)
            selection = ImageSelection(pageID: pageID, placementID: placement.id)
        case .update(let placement):
            guard let index = placements.firstIndex(where: { $0.id == placement.id }) else {
                return
            }
            inverse = .update(placements[index])
            placements[index] = placement
            selection = ImageSelection(pageID: pageID, placementID: placement.id)
        case .remove(let placementID):
            guard let index = placements.firstIndex(where: { $0.id == placementID }) else {
                return
            }
            inverse = .add(placements.remove(at: index), index: index)
            selection = nil
        }
        if isInTrash {
            trashedPages = trashedPages.map { $0.id == pageID ? $0.withImagePlacements(placements) : $0 }
            selectedImage = nil
        } else {
            pages = pages.map { $0.id == pageID ? $0.withImagePlacements(placements) : $0 }
            selectedImage = selection
        }
        undoManager.registerUndo(withTarget: self) { session in
            session.edit(inverse, on: pageID, actionName: actionName)
        }
        undoManager.setActionName(actionName)
        save(edit, on: pageID)
    }

    private func save(_ edit: ImageEdit, on pageID: Page.ID) {
        pendingImageWrites += 1
        let previous = imageWrites
        imageWrites = Task {
            await previous?.value
            do {
                switch edit {
                case .add(let placement, let index):
                    try await store.addImagePlacement(placement, toPage: pageID, at: index)
                case .update(let placement):
                    try await store.updateImagePlacement(
                        placement.id,
                        onPage: pageID,
                        frame: placement.frame,
                        rotation: placement.rotation
                    )
                case .remove(let placementID):
                    try await store.removeImagePlacement(placementID, fromPage: pageID)
                }
                imageWriteError = nil
            } catch {
                imageWriteError = error
                errorMessage = UserFacingError.message(for: error)
                // The history would replay edits on images that were never saved.
                undoManager.removeAllActions(withTarget: self)
                undoHistoryDidChange()
            }
            pendingImageWrites -= 1
            let manifest = await store.manifest
            // An edit made meanwhile is shown but not saved yet; the manifest would take it back until it is.
            if pendingImageWrites == 0 {
                apply(manifest)
            }
        }
    }

    /// Decodes the images the placements show, each asset once, at `scale` pixels per page point.
    private func decodedImages(for placements: [ImagePlacement], scale: CGFloat) async -> [AssetID: CGImage] {
        var images: [AssetID: CGImage] = [:]
        for (assetID, side) in longestSides(of: placements) {
            images[assetID] = await image(of: assetID, pixelSize: side * scale)
        }
        return images
    }

    /// The longest side, in page points, that each asset is shown at.
    private func longestSides(of placements: [ImagePlacement]) -> [AssetID: Double] {
        var sides: [AssetID: Double] = [:]
        for placement in placements {
            let side = max(placement.frame.width, placement.frame.height)
            sides[placement.assetID] = max(sides[placement.assetID] ?? 0, side)
        }
        return sides
    }

    // MARK: Pages

    /// Adds a page after the last one. Returns `nil` and sets `errorMessage` when the page could not be added.
    func appendPage() async -> Page? {
        await perform { try await store.appendPage() }
    }

    func duplicatePage(_ pageID: Page.ID) async {
        // The store copies the page's ink file, so its latest strokes must be on disk first.
        guard await saveAll() else {
            return
        }
        await perform { _ = try await store.duplicatePage(pageID) }
    }

    func movePage(_ pageID: Page.ID, by offset: Int) async {
        await perform { try await store.movePage(pageID, by: offset) }
    }

    func moveToTrash(_ pageID: Page.ID) async {
        await perform { try await store.setPageInTrash(pageID, true) }
    }

    func restore(_ pageID: Page.ID) async {
        await perform { try await store.setPageInTrash(pageID, false) }
    }

    func setPaper(_ paper: Paper, forPage pageID: Page.ID) async {
        await perform { try await store.setPaper(paper, forPage: pageID) }
    }

    func setPaperForAllPages(_ paper: Paper) async {
        await perform { try await store.setPaperForAllPages(paper) }
    }

    func rename(to title: String) async {
        await perform { try await store.rename(to: title) }
    }

    /// Switches between turning pages and scrolling. The editor stays on the current page.
    func setPageNavigation(_ pageNavigation: PageNavigation) async {
        await perform { try await store.setPageNavigation(pageNavigation) }
    }

    /// Runs a change of the notebook and shows the result. A failed change leaves the store as it was.
    @discardableResult
    private func perform<Value>(_ change: () async throws -> Value) async -> Value? {
        do {
            let value = try await change()
            apply(await store.manifest)
            return value
        } catch {
            errorMessage = UserFacingError.message(for: error)
            return nil
        }
    }

    /// Shows the notebook as the store has it. Image edits still on their way to the store stay as they are shown,
    /// so another edit finishing first, such as a change of paper, does not take them back.
    private func apply(_ manifest: NotebookManifest) {
        notebook = manifest.notebook
        guard pendingImageWrites > 0 else {
            pages = manifest.activePages
            trashedPages = manifest.trashedPages
            return finishApplying()
        }
        var shownImages: [Page.ID: [ImagePlacement]] = [:]
        for page in pages + trashedPages {
            shownImages[page.id] = page.imagePlacements
        }
        let keepingShownImages = { (page: Page) in
            page.withImagePlacements(shownImages[page.id] ?? page.imagePlacements)
        }
        pages = manifest.activePages.map(keepingShownImages)
        trashedPages = manifest.trashedPages.map(keepingShownImages)
        finishApplying()
    }

    private func finishApplying() {
        currentPageIndex = min(currentPageIndex, max(pages.count - 1, 0))
        if let selectedImage, placement(selectedImage) == nil {
            self.selectedImage = nil
        }
    }
}

extension Page {
    fileprivate func withImagePlacements(_ placements: [ImagePlacement]) -> Page {
        var page = self
        page.imagePlacements = placements
        return page
    }
}
