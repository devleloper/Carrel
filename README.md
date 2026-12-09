# Carrel

[![CI](https://github.com/devleloper/Carrel/actions/workflows/ci.yml/badge.svg)](https://github.com/devleloper/Carrel/actions/workflows/ci.yml)

A native iPadOS notebook for handwritten notes: a quiet, cozy place to write with Apple Pencil, built for lectures and study first.

> **Status:** 0.1.0, the first MVP release. It is built for personal use and testing on a device and is not on the
> App Store. See the [changelog](CHANGELOG.md) for what it does and [Releases](https://github.com/devleloper/Carrel/releases)
> for tagged versions.

<p align="center">
  <img src="docs/screenshots/library.png" width="49%" alt="The library: notebooks with cloth covers on a warm desk">
  <img src="docs/screenshots/editor.png" width="49%" alt="A page of handwritten notes on cream ruled paper with the palette on the left">
</p>
<p align="center">
  <img src="docs/screenshots/palette.png" width="49%" alt="Pen settings: ink type, color and width">
  <img src="docs/screenshots/editor-night.png" width="49%" alt="The dark Walnut theme with notes on Night paper">
</p>

## What it does

- **Write.** Three favorite pens, highlighter, eraser, lasso and ruler, with watercolor and crayon under More.
  Apple Pencil Pro squeeze opens a palette at the pen tip.
- **Turn pages or scroll.** New notebooks turn pages with a page curl that follows the finger; any notebook can
  scroll its pages in one vertical stream instead. Zoom from 50% to 400%.
- **Add images.** Insert photos, files, camera shots or pasted images, then move, scale and turn them under the
  ink.
- **Choose the paper.** White, Cream, Linen and Night, blank, ruled, grid or dots, for a page or the whole notebook.
- **Keep everything.** Autosave within seconds, recovery of damaged pages, automatic snapshots and a one-file backup
  of the whole library.
- **Organize.** Folders, favorites, search by title and a Trash that keeps notebooks and pages for 30 days.
- **Share.** Export a notebook as PDF.

## Principles

- **The page comes first.** Writing tools stay out of the way; nothing sits on the paper while you write.
- **Your notes are safe.** Every page is saved crash-safely on the device, snapshots are taken automatically, and a one-file backup restores the whole library.
- **Fast at any size.** A notebook with hundreds of pages or a 1000-page PDF opens and scrolls without waiting.
- **The basics are never behind a subscription.** Writing, organizing and getting your notes out of the app are not paywalled.
- **AI is optional.** The app is complete without it, and nothing leaves the device unless you turn it on.

## Platform

- iPadOS 27 or later, Apple Pencil (Pencil Pro features where available)
- Swift 6, SwiftUI, PencilKit
- No third-party runtime dependencies

## Building

Open `Carrel.xcodeproj` in Xcode 27 and run the `Carrel` scheme. There are no third-party dependencies, and the
simulator needs no signing. For a device, put your team in the git-ignored `Config/Local.xcconfig`:

```text
DEVELOPMENT_TEAM = XXXXXXXXXX
```

`Scripts/lint.sh` checks formatting and `Scripts/test.sh` runs the unit and UI tests on an iPad simulator, the same
as CI. [CONTRIBUTING.md](CONTRIBUTING.md) covers the tests, conventions and the [device checklist](docs/device-checklist.md).

## Documentation

- [Architecture](ARCHITECTURE.md): layers, modules, files on disk, saving and recovery.
- [Decisions](docs/adr): why things are the way they are.
- [Product proposal](docs/proposal/README.md) (in Russian): concept, features and priorities, UI/UX, architecture, roadmap and risks.

## License

The source code is available under the [MIT License](LICENSE).

The brand art in `Carrel/Resources/Brand/`, including the app icon, is not: all rights are reserved, as set out
in [LICENSE-ASSETS.md](LICENSE-ASSETS.md). The name, logo and icon are trademarks; [TRADEMARKS.md](TRADEMARKS.md)
explains what a fork must change before it is published.
