import NotebookDomain

/// An image on a page that the user is working with: it shows handles, moves with a finger and is deleted with Delete.
struct ImageSelection: Hashable {
    let pageID: Page.ID
    let placementID: ImagePlacement.ID
}
