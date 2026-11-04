# 10. Use Walnut for the dark theme

- Status: accepted
- Date: 2026-11-04

## Context

[Part 2 of the proposal](../proposal/02-design.md) (6.2) gives Reading Room a dark theme of desk `#1B1815` and
surface `#25211D`, "a library lamp at night". On the iPad the owner found it too dark: the desk reads as black and
the wood is lost. They chose the Walnut palette instead, measured on the owner's side as 12.4:1 for text on the
desk, 6.0:1 for secondary text on the surface and 7.8:1 for the accent on the desk.

A lighter desk changes more than its own color:

- Night paper (`#22211F`) was lighter than the old desk (1.10:1) and is now darker than the Walnut desk (1.06:1).
  Its 1 pt white 8% edge, 1.40:1 against the old desk, has only 1.20:1 against Walnut, so the page could read as a
  hole in the desk rather than a sheet on it.
- The Black Leather cover (`#2A2724`) has 1.02:1 against the Walnut desk.
- The light accent of the dark theme carries white text badly: 2.15:1 for the old accent, 1.95:1 for Walnut's.
  The selected row of the sidebar and the prominent New Notebook button of the empty library wrote in white on it.
- The app has never used Surface: sheets and Settings showed the system's cool grouped grays, which sit darker than
  the Walnut desk and colder than it.
- A page takes the appearance of its paper ([ADR 0007](0007-offer-every-paper-tone-from-the-top-bar.md)), so a
  shadow color read from the page's own traits belongs to the paper, not to the desk the shadow falls on.

## Decision

The dark values of Reading Room become Walnut. Light values do not change.

| Role | 6.2 dark | Walnut | Contrast |
|---|---|---|---|
| Desk | `#1B1815` | `#2A2521` | — |
| Surface | `#25211D` | `#352F29` | — |
| Primary text | `#EEE6DA` | `#EFE7DB` | 12.4:1 on desk, 10.8:1 on surface |
| Secondary text | `#ABA092` | `#B9AE9F` | 6.9:1 on desk, 6.0:1 on surface |
| Accent, and the glass tint | `#84BD9D` | `#8FC6A6` | 7.8:1 on desk, 6.8:1 on surface |
| Separator | `#3A332C` | `#4D443B` | 1.39:1 on surface, decorative |
| Secondary accent | `#D8A866` | kept | 7.0:1 on desk |
| Destructive | `#F28B82` | kept | 6.3:1 on desk, 5.5:1 on surface |
| On accent | `#14211A` | kept | 8.6:1 on the Walnut accent |
| Shadow | `#000000` | kept | — |

- Sheets and Settings take the desk behind their groups and Surface for their rows in the dark theme. In the light
  theme these roles resolve to the system's grouped colors the screens already had, so the light theme stays as
  it is until the light Surface of 6.2 is adopted on its own.
- On Accent is used wherever text sits on an accent fill: the emphasized selection of the sidebar and the empty
  library's New Notebook button. In the light theme it is white, as the system's text was.
- Night paper keeps its edge, lit rather than dark so it reads as the edge of a sheet: white 12% on the dark desk
  (1.38:1 against Walnut, about what 8% had against the old desk) and white 8% on the light desk as before. The
  shadow, the Night edge and the dashed next-page outline are resolved against the desk's appearance, which the
  canvas gives each page, while the paper and its ink keep the paper's. On Walnut the black page shadow is visible
  again, which also sets Night pages off the desk when they are zoomed out. The 12 pt strip of desk between pages
  needs no change: it is lighter than Night and darker than the light tones.
- Covers keep their colors and, in the dark theme, get the 0.5 pt white 8% line along their top edge that 6.2
  describes, so Black Leather stays distinct from the desk.

## Consequences

The contrast table of 6.2 no longer describes the dark theme; `PaletteContrastTests` computes the ratios from the
resolved colors and fails if text or controls drop below AA, if the owner's measured values change, or if a light
value moves. The Increase Contrast dark values in 6.2 were chosen against the old desk and have to be derived
again for Walnut when Increase Contrast variants are built. Studio and Inkwell keep their proposed dark values; if
they ship, the same complaint may apply to them. Sheets in the light theme still use the system's grays rather
than Reading Room's light Surface.
