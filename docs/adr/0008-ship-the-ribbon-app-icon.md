# 8. Ship the Ribbon app icon instead of Lamp Pool

- Status: accepted
- Date: 2026-11-03

## Context

[Part 2 of the proposal](../proposal/02-design.md#7-идея-иконки-приложения), section 7, offers three icon
concepts and recommends A, Lamp Pool: a cream sheet under a glass circle of lamp light. Concept B, Ribbon, is a
closed notebook in green cloth with a brass ribbon bookmark coming out from under the bottom edge, the ribbon
being the glass layer. The proposal lists two weaknesses of Ribbon: a notebook is the most common image in the
category, and the thin ribbon gets lost in monochrome and at small sizes, such as 29 pt in Settings.

The owner compared sketches of the concepts and chose Ribbon. The constraints of section 7 still apply: no
letters, a layered Icon Composer document with Liquid Glass properties, Default, Dark and Mono appearances, and
a silhouette that reads in Mono and at 29 pt.

## Decision

- The app icon is the Ribbon concept, kept faithful to the approved sketch: warm paper background `#E9E1D3`
  (Dark `#14110E`), cloth cover `#2F6B4F` (Dark `#2E5A45`) with a darker spine band and a faint label line,
  and a brass `#D3A25A` ribbon with a swallowtail end.
- The cover keeps the sketch's scale (460 by 596 of 1024 px). To fix the small-size and Mono weakness, the
  ribbon is about twice as wide as in the sketch (165 px) and about 1.6 times as long below the cover
  (164 px); the swallowtail notch grows with it, so the end still reads at 58 px, the size of 29 pt in
  Settings.
- In Mono the cover is a mid tone a step lighter than the tile and the ribbon is pure white, the brightest
  shape, so tinting keeps three clear steps: tile, cover, bookmark.
- The composition sits inside the icon's safe area and is lowered slightly from the geometric center, so the
  heavy cover does not read as floating high.
- The document is `Carrel/Resources/Brand/AppIcon.icon`: a background fill per appearance, a `Cover` group
  (cloth, spine and label, not glass) and a `Ribbon` group whose layer is glass with specular highlights, low
  translucency and a shadow in the layer's color. Clear and Tinted are rendered by the system from the Mono
  (`tinted`) specializations.
- `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` in `Config/Carrel.xcconfig` selects it; the folder-synchronized
  `Carrel` group adds the document to the target without project file changes.

## Consequences

The icon is easy to understand at a glance but looks more like its neighbors than Lamp Pool would. The lamp
and light motif from Reading Room can still return in alternate icons in 1.0 (proposal, section 4.9).

The icon is brand art outside the MIT License ([LICENSE-ASSETS.md](../../LICENSE-ASSETS.md),
[TRADEMARKS.md](../../TRADEMARKS.md)). The comparison next to Goodnotes, Notability and Notes on the owner's iPad,
which the proposal asks for, is still to be done on the device.
