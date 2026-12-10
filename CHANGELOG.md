# Changelog

All notable changes to this project are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Added

- Images on pages: the "+" in the editor's top bar inserts a photo from Photos, Files, the camera or the
  pasteboard, ⌘V pastes one, and an image can be dropped onto a page. It appears selected in the middle of the page
  in view.
- A finger moves the selected image, scales it from a corner handle or with a pinch, and turns it with two fingers;
  it snaps to quarter turns and to the middle of the page. Tap an image to select it, tap it again to delete it, or
  press Delete. Every change to an image can be undone.
- Images lie under the ink whether the notebook scrolls or turns pages, and in the page overview and exported PDFs.

### Fixed

- The More button in the editor's top bar is round and the same size as the buttons beside it, not a flat pill.

## [0.1.0] - 2026-12-09

### Added

- Library with folders, favorites, search by title and a Trash that keeps notebooks and pages for 30 days.
- New notebook sheet with 12 covers, six paper styles in White, Cream, Linen and Night shown as real paper
  swatches, A4, Letter and A4 Landscape.
- Night paper for writing in the evening: ink is shown converted for dark paper in the editor, the page overview and
  exported PDFs, while the colors stored in the notebook stay the same.
- Editor with a vertical stream of pages, pinch to zoom, and a next page that appears with the first stroke.
- Paper button in the editor's top bar: pick the tone and style of the current page from swatches, or use its
  paper for all pages.
- Palette with three favorite pens, highlighter, eraser and lasso; tap a selected tool again for its settings.
- Tool settings with three widths for every tool, four ink types and a custom color for pens, and an eraser that
  removes whole strokes or erases pixels.
- Watercolor and crayon inks under More in the palette, next to the ruler.
- The palette collapses into a single button that shows the tool in hand, and docks to the left or right edge
  of the window when dragged there. Tool settings open toward the page.
- Apple Pencil Pro squeeze and double tap open a compact palette at the pen tip: the six tools above five colors
  of the tool in hand, led by the ones it used last. It grows out of the tip above and beside it, away from the
  writing hand and toward the side the palette is docked on, stays clear of the top bar and the palette, and
  closes with a choice, a touch elsewhere or a second squeeze. A squeeze or double tap set to switch to the
  eraser or the previous tool in Settings does that instead.
- Autosave: at most five seconds of writing at risk if the app crashes, nothing when it goes to the background.
- Recovery of damaged or missing pages from the previous version, with the damaged file kept aside.
- The editor closes only once everything is saved, and shows why when a save fails.
- Notebooks that can't be opened are reported in the library; their files are left untouched.
- Page overview with duplicate, reorder, delete and restore.
- PDF export and a one-file library backup that can be restored from Settings.
- Pages scroll under the editor's top bar, which softly fades them out beneath its controls.
- Undo and Redo in the top bar are dimmed when there is nothing to undo or redo.
- Pages fill the width of the window; pinch out to 50% to see them on the desk, or in to 400%.
- With Only Draw with Apple Pencil on, a double tap with a finger switches between the full width and 200%.
- View menu Zoom In (⌘+), Zoom Out (⌘−) and Fit Width (⌘0) in the editor; Fit Width returns to the full width
  after a pinch.
- App icon: a closed notebook in green cloth with a brass ribbon bookmark, in Default, Dark, Clear and Tinted.
- Page turning: new notebooks show one page at a time and turn it with a page curl that follows the finger. Past
  the last page waits a new page that the first stroke keeps. Apple Pencil only writes; with drawing by finger, a
  swipe from the left or right edge turns the page. Under Reduce Motion pages cross-fade instead of curling.
- Settings › Pages chooses whether new notebooks turn pages, the default, or scroll vertically.
- View menu Next Page (⌘→) and Previous Page (⌘←), and a switch between Page Turning and Vertical Scroll for each
  notebook, also under More in the editor. VoiceOver turns pages with a three-finger swipe.

### Changed

- The dark theme uses the lighter, warmer Walnut palette.
- In the dark theme the new notebook sheet and Settings take the Walnut desk and surface instead of the system's
  cool gray.
- On the dark desk covers catch a faint light along their top edge, so Black Leather stays distinct from the desk.

### Fixed

- A tap on the editor's top bar beside its buttons no longer scrolls the page or draws on it, with a finger or
  Apple Pencil.
- A pinch on the pages no longer closes the editor without waiting for the save.
- The palette at the pen tip opens beside the pen instead of further down the page, and never under the top bar.
- Text on the accent color in the dark theme, on the selected sidebar row and the empty library's New Notebook
  button, is dark instead of hard-to-read white.
- On the dark desk every page casts the desk's dark shadow whatever its paper, and Night paper gets a stronger edge,
  so it reads as a sheet on the lighter desk rather than a hole in it.

[Unreleased]: https://github.com/devleloper/Carrel/compare/v0.1.0...HEAD
[0.1.0]: https://github.com/devleloper/Carrel/releases/tag/v0.1.0
