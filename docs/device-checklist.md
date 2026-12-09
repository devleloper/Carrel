# Device checklist

What the simulator cannot show. Run it on the iPad Air with Apple Pencil Pro before a release, on a Debug build
from Xcode, and note the result of every line in the release notes or an issue. Anything that fails gets an issue
with the label `needs device`.

## Setup

- iPadOS 27 or later; Developer Mode on (Settings › Privacy & Security).
- With a Personal Team, trust the developer certificate (Settings › General › VPN & Device Management). The
  profile expires after 7 days, and deleting the app deletes its notebooks: back up first (Settings › Data ›
  Back Up Now).
- Check once with Settings › Apple Pencil › Only Draw with Apple Pencil on, and once with it off.

## Apple Pencil

- [ ] Writing feels as immediate as in Apple Notes, at 100%, 200% and 400%.
- [ ] Squeeze opens the palette at the pen tip, beside the pen and away from the writing hand; it never opens
  under the top bar or the docked palette. A second squeeze, a choice or a touch elsewhere closes it.
- [ ] Double tap and squeeze follow the system setting: eraser, previous tool or palette.
- [ ] With the palette docked on the left and on the right, the pen-tip palette leans toward that side.
- [ ] The palm resting on the page never draws or scrolls.
- [ ] Swipes with the pen from the bottom corners (screenshot, Quick Note) land on the desk, not the paper, at
  fit width in a wide window.

## Top bar and palette

- [ ] Every top bar button responds to a finger and to Apple Pencil: Library, Undo, Redo, Paper, More and the
  rest.
- [ ] A tap on the bar beside its buttons neither draws nor scrolls.
- [ ] The palette collapses, expands and docks to either edge when dragged there; tool settings open toward the
  page.

## Zoom

- [ ] Pinch zooms from 50% to 400% and the ink stays sharp after the pinch ends.
- [ ] Near the full width the zoom snaps to it; ⌘0 and the double tap with a finger return to it.
- [ ] After changing the paper and after ⌘0 the page starts below the top bar, not under it.

## Page turning

- [ ] A finger swipe curls the page and follows the finger; note whether the fold is diagonal from a corner or
  stays upright, as it does in the simulator.
- [ ] Apple Pencil never turns a page, from any part of the page, including the edges.
- [ ] With drawing by finger on, a swipe in the middle of the page draws, and a swipe from the left or right edge
  turns.
- [ ] A swipe toward a page that does not exist (right on the first page) does nothing and never crashes.
- [ ] A turn with a full page of ink keeps 60 frames per second (Xcode › Debug Navigator › FPS, or Instruments).
- [ ] Under Reduce Motion pages cross-fade instead of curling.
- [ ] ⌘→ and ⌘← turn pages with a hardware keyboard in both modes.
- [ ] With VoiceOver a three-finger swipe turns the page and reads its name; a second swipe turns again.

## Images

- [ ] Insert from Photos, Files and the camera; the camera asks for permission once, with the app's reason.
- [ ] With Apple Pencil only: a finger taps an image to select it, moves it, scales it from a corner and with a
  pinch, and turns it with two fingers; Apple Pencil writes over an image instead of moving it.
- [ ] With drawing by finger on: with a pen a finger draws over an image; with the lasso a finger selects and moves
  it, and no lasso path is left behind.
- [ ] A turn snaps to quarter turns and a moved image to the middle of the page, with a click from Apple Pencil Pro
  while it is held near the screen.
- [ ] With a hardware keyboard, Delete removes the selected image and ⌘V pastes an image copied in another app;
  Delete still erases text in the rename field.
- [ ] A notebook with an image on each of 50 pages scrolls without stalls; memory stays flat while scrolling.

## Paper and theme

- [ ] Ink on Night paper stays readable in every pen color, including black and dark blue.
- [ ] Linen and Night look like their swatches in the paper chooser.
- [ ] The Walnut dark theme: library, editor, new notebook sheet and Settings; Black Leather covers stand out
  from the desk.

## Saving and safety

- [ ] Write, then leave the app within 2 seconds and force-quit it: the strokes are there after relaunch.
- [ ] A notebook of 300 pages opens and scrolls without waiting; memory stays flat while scrolling.
- [ ] Back up the library, delete the app, install it again and restore: every notebook comes back.

## Icon

- [ ] On the home screen next to Goodnotes and Notability, in Default, Dark, Clear and Tinted: the notebook and
  ribbon read at small sizes and the icon does not look like either neighbor.

## Handwriting recognition (spike S2)

- [ ] Open the Recognition Spike debug screen from the `spike/s2-handwriting-recognition` branch, write a line
  in Russian and one in English, and send the transcript; it decides search over handwriting for 1.0.
