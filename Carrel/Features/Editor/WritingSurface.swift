import NotebookData
import NotebookDomain
import PencilKit
import UIKit

/// The UIKit writing surface of the editor, one for each way of moving between pages: `NotebookCanvasViewController`
/// scrolls through every page, `PageTurningViewController` shows one page at a time and turns it.
protocol WritingSurface: UIViewController {
    init(session: EditorSession, palette: ToolPaletteModel)

    /// Opens the palette at the pen tip, at a point in the surface's view or beside the main palette for `nil`.
    var onShowPalette: ((CGPoint?) -> Void)? { get set }
    /// Height of the editor's top bar below the system safe area; pages scroll under it.
    var topBarHeight: CGFloat { get set }

    func show(_ pages: [Page])
    func apply(tool: any PKTool, isRulerActive: Bool)
    func perform(_ command: PageStackLayout.ZoomCommand)
    /// Goes to the next or previous page. Past the last page is the outline of a new one.
    func turn(_ turn: PageTurn)
    /// Goes to a page chosen in the page overview.
    func show(page pageID: Page.ID)
    /// Gives up every live canvas, with its undo history, before the surface goes away.
    func discardCanvases()
    /// Shows the selected image with handles, and none on the other pages.
    func show(selectedImage: ImageSelection?)
    /// Places an imported image in the middle of what is in view, selected.
    func place(_ image: ImportedImage)
}
