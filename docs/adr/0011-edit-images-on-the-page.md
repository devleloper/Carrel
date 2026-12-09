# 11. Edit images on the page

- Status: accepted
- Date: 2026-12-09

## Context

[ADR-07 of the proposal](../proposal/03-architecture.md) settles how images are stored: downscaled HEIC assets named by
their SHA-256, and placements on a page with a frame in page points and a rotation. Storage shipped in 0.1.0 ([ADR
0003](0003-keep-image-assets-without-a-metadata-table.md)); the editor did not show or place images yet. [Part
2](../proposal/02-design.md) (the editor, 6.6) describes the interaction: an image appears selected in the middle of the
visible area, a finger moves it, a pinch on the selection scales and turns it, a tap selects and a tap beside it clears
the selection, and while fingers draw a tap selects only with the lasso. This record fixes what the proposal left open
and where the code departs from it.

## Decision

- **A layer of the page, under the ink.** `PageView` holds a `PageImagesView` between the paper and the ink, in both
  ways of moving between pages. It is laid out in page points and scaled with the page, so a placement's frame and
  rotation apply to its image as they are stored. It clips to the page: an image moved over the edge is cut off there,
  as on an exported page. The selection's frame and corner handles lie above the ink and the canvas and take no touches.
- **Decoded at the size shown.** An asset can be 4096 px on a side, about 64 MB decoded, so images are never decoded at
  full size for the screen. `ImageDecoder` makes an ImageIO thumbnail off the main actor at the size on screen, rounded
  up to a power of two, once for every placement that shows the asset, and `DecodedImages` keeps them in an `NSCache` of
  96 MB that gives memory back under pressure and on a memory warning. Pages keep their images only near the visible
  area: within a screen of it when the notebook scrolls, and on the live pages when it turns.
- **The surface hit-tests images.** PencilKit's lasso selects strokes only, so `ImageEditor` adds its own gestures to
  the surface's view. They take direct touches only; Apple Pencil always writes, over an image too. While fingers draw,
  a finger edits images only with the lasso and draws with every other tool, as part 2 says.
  - A tap selects the image on top; a tap on the selected image opens a menu with Delete; a tap beside the images clears
    the selection, and so does a stroke.
  - One finger moves the selected image, or scales it from a corner handle. Two fingers scale and turn it. A turn snaps
    to quarter turns and a moved image's center to the middle of the page, with the alignment click of Apple Pencil Pro
    where the system offers it.
  - The scroll view's pan and pinch and the page curl give way to a gesture that starts on the selected image. A drag
    with two fingers still scrolls: while fingers draw it is the only way to.
  - With the lasso and fingers drawing, a finger on the selected image starts a lasso path as well, in a gesture of
    PencilKit's inside the canvas. The selection stays while that finger is down, and when the move begins the image
    takes the touch from PencilKit's gestures, so no path is left behind. A double tap that zooms is not a tap on an
    image.
- **Undo targets the session, not a canvas.** Ink undo stays PencilKit's own, per canvas, as before. Image edits
  register on the same `UndoManager` with the `EditorSession` as target, so discarding a canvas when its page goes out
  of reach drops that page's ink history but keeps its image history. A gesture is one step, saved when it ends. This
  departs from ADR-06 of the proposal, which plans model-level undo for ink as well.
- **Shown at once, written in order.** The session shows an image edit immediately and writes edits to the store one
  after another, re-reading the manifest only once none are pending, so a later edit never flickers back. Undo registers
  the inverse before anything is awaited, which keeps redo intact. A write that fails shows its error, puts the page
  back as the store has it, and clears the image history that relied on the edit. Another edit that finishes first, such
  as a change of paper, keeps the images as they are shown. Closing the editor waits for image writes and stays open if
  one failed, and going to the background finishes them in a background task. An image edit on a page moved to the Trash
  can still be undone there.
- **Putting an image back keeps its place.** `NotebookStore.addImagePlacement` takes an optional index, so undoing a
  deletion restores the image under the images that covered it. Assets stay on disk while the app runs, so undo never
  finds one missing.
- **Inserting.** The "+" in the top bar offers Photos (the out-of-process picker, which needs no permission), Files,
  Camera (`NSCameraUsageDescription`) and Paste, which is enabled while the pasteboard holds an image and reads it only
  when chosen; since it is the app's own button, the system asks once before it reads an image from another app. ⌘V and
  Edit › Paste, which never ask, reach the surface through the responder chain, and images can be dropped onto a page. A
  new image is placed at the size of its pixels, at most half the page in either direction, in the middle of the part of
  the window below the top bar; on the next-page outline a page is made for it first.
- **Delete from the keyboard.** Edit › Delete Image has the Delete key and is enabled only while an image is selected,
  so it never takes the key from a text field; renaming the notebook clears the selection. XCUITest does not deliver the
  Delete key to the app in the simulator outside a text field, so the UI test deletes through the menu on the image and
  the key is on the [device checklist](../device-checklist.md).
- **Outside the editor.** `PageImageRenderer` draws the images for page thumbnails and exported PDFs, between paper and
  ink, at three times the page resolution in a PDF. A PDF is written page by page and decodes a page's images only while
  it draws that page, so a notebook of photos never holds all of them in memory. Images keep their colors on Night
  paper: unlike ink, a photo has no dark variant.

## Consequences

- Images behave the same whether the notebook scrolls or turns pages, and their memory follows what is on screen, not
  the length of the notebook.
- Not in this change: the long-press menu with Paste, Insert Image and Add Page Below; copying and cutting images;
  editing images with VoiceOver (a page that turns announces how many images it holds, and in the vertical stream each
  image is an element named "Image").
- Gestures with fingers drawing and the lasso, the alignment click and the Delete key are checked on the iPad.
