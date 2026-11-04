# 9. Turn pages with a page curl

- Status: accepted
- Date: 2026-11-04

## Context

[Part 1 of the proposal](../proposal/01-product.md) (4.5) plans horizontal page turning with a page animation for
1.0, chosen for each notebook, while the MVP scrolls pages in one vertical stream. [Part 2](../proposal/02-design.md)
(6.7, "Смена страницы") describes that horizontal mode as a page that slides away under the finger with the next one
and an edge shadow below it, and rules out a 3D curl as expensive and fake-looking.

The owner decided on a real interactive page curl that follows the finger, as in Apple Books: the sheet bends where
the finger holds it and its back shows. There is a default for new notebooks in Settings and a switch for each
notebook in the editor, and new notebooks turn pages. The rules of 6.6 still hold: Apple Pencil writes, fingers
control, and drawing by finger follows the system setting.

## Decision

- **Stored per notebook.** `Notebook.pageNavigation` is stored in `notebook.json` as an optional field,
  `"pageNavigation": "pageTurning"` or `"verticalScroll"`. Older builds ignore it, so the schema version stays 2. A
  manifest without the field, every notebook made before this change, opens with the vertical scroll it had. The raw
  value is kept as written, so a mode a newer app adds is read here as vertical scroll and survives this app rewriting
  the manifest. Switching is a way of reading the notebook rather than an edit and leaves the modification date alone.
- **Settings.** Settings › Pages › New Notebooks offers Page Turning, the default, and Vertical Scroll. The choice is
  kept on the device. The editor switches a notebook in the View menu and, for use without a keyboard, under More; it
  stays on the current page.
- **`UIPageViewController` with `.pageCurl`, not a curl of our own.** A prototype on the iPadOS 27.2 simulator
  settled what it can do:
  - Live `PKCanvasView`s render in the curl, ink included, so the curl uses the canvases rather than rendered ink
    images.
  - Its pan can be moved to another view, the documented way to change where it works, and given a delegate that
    filters touches and decides when it begins. It then takes direct touches only, so Apple Pencil never turns a page,
    and it is off while a stroke is in progress (`canvasViewDidBeginUsingTool` to `…DidEndUsingTool`) and while the
    page is zoomed in past fit width.
  - With fingers drawing and the pan left where it was, a finger swipe drew a stroke and never turned the page:
    PencilKit's drawing gesture begins as the finger lands. So while fingers draw, transparent 24 pt zones along the
    left and right edges of the window catch finger touches, which only turn the page there; Apple Pencil touches pass
    through them.
  - With its pan behind a new delegate, a swipe toward a page that does not exist, such as to the right on the first
    page, raised an exception inside `UIPageViewController`. The filter only lets a turn begin toward a page that is
    there.
  - The fold stays upright in the simulator, also when the turn starts near a bottom corner and with the pan left in
    place: the sheet bends at the finger and shows its back, but does not fold diagonally from a lifted corner as Books
    does. A curl of our own could, at the cost of drawing the page, its back and the shadow at 60 Hz ourselves; the
    owner checks the system curl on the iPad first.
  - The page controller's tap, which turns the page at a touch near the edge, stays off: a finger resting on the page
    or a tap meant for undo would turn it.
- **One page at a time.** Each page sits in its own zoomable `PageStackView`, the same as the vertical stream with
  one page: the 50%–400% range, fit width by default, the top bar inset and soft edge, and the double tap. A swipe
  turns the page only at or below fit width. A drag that moves more sideways than up or down turns the page; any
  other drag scrolls a page taller than the window, and zoomed in every drag pans. A page turned to takes the zoom of
  the page it came from and starts at its top.
- **The next page.** Past the last page lies the outline of a new one, which the first stroke makes a page, as in the
  vertical stream. "Page N of M" counts only real pages, so on the outline it still names the last one.
- **Live canvases.** The four pages shown last keep their canvas, so undo still reaches a page just turned from;
  older ones show an image of their ink and give up their canvas and its undo history, as pages scrolled away from
  do. Eight pages keep their controller.
- **Commands.** The View menu has Next Page (⌘→) and Previous Page (⌘←), also in the vertical stream. The arrows
  without a modifier were left alone: they move keyboard focus, and the system gives text and focus priority over app
  shortcuts. ⌘→ and ⌘← are not taken in the editor, and a text field such as Rename keeps them for moving the cursor.
- **VoiceOver.** A page is one element, "Page 2 of 3" or "New Page". A three-finger swipe to the left turns to the
  next page and to the right to the previous one, and the new page is announced.
- **Reduce Motion.** The curl is off. A swipe that would carry the page a quarter of the window, counting its
  momentum, and the commands cross-fade to the page in 0.2 s.
- **Switching** replaces the writing surface. The canvases of the old one go with their undo history, which could
  otherwise act on canvases that no longer show a page; their drawings are already in the session and saved as usual.

## Consequences

The curl and the choice for each notebook arrive before 1.0, and the curl replaces the slide of 6.7. The proposal
points here from both places.

The curl animates live canvases. In the simulator it ran without visible stutter, but the 60 Hz iPad Air is the
measure: if it drops frames with a full page of ink, the canvases are replaced by images of their ink while a turn is
in progress, which `PageView` already shows for pages without a canvas.

An older build that rewrites a notebook's manifest drops the field, and the notebook then scrolls in this one. Only the
way of reading is lost, never content.

With drawing by finger, the outer 24 pt of the page cannot be written on by finger. Whether Apple Pencil still writes
there depends on the touch type being known when the touch is hit-tested, which only a device shows. In a window, the
bottom-right corner resizes the window instead of turning the page; a turn can start anywhere else along the edge.

Undo does not survive switching between turning and scrolling.
