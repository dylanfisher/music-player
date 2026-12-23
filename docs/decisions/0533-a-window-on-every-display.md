# 0533. A visualizer window on every display

- **Date:** 2026-12-23
- **Status:** accepted, seen on two displays; the picture across them amended by
  [ADR 0538](0538-one-wide-canvas-across-displays.md)

## Context

The visualizer filled one display. Several should show it at once, each with its own size, headroom
and refresh rate, from one simulation: two would differ, and cost twice the steering.

## Decision

**Visualizer on Every Display and Visualizer Across All Displays put a borderless window on each
screen; the flock steps once a frame and each window's view draws it** (`DisplayWindows`,
`FlockRenderer.encodeView`). The first shows the same picture on each, framed for its shape; the
second one picture over the union of the screens, each showing its part (`ViewPart`). Escape in the
window with the keys, or the same command, goes back to the window; the other command switches.

- **The fastest display drives,** of those whose window can be seen, with the flock's view and
  its keys; of equals, the one the window was on. A slower driver would hold the faster ones.
- **No display waits for another.** The driving frame is committed first. Another display is drawn
  when its own refresh is due and at most one of its three drawables waits, so `nextDrawable` never
  blocks; otherwise only its slow trails move on. A covered one isn't drawn.
- **What a display has of its own:** its scene, trails, tiles, eased headroom and last pass. The
  director, camera, exposure and highlight room (ADR 0532) are one, counted on the driving
  display, at the highest headroom of them all. Across displays the director gets no focus
  figure, since one part doesn't say how the whole is composed.
- **Displays that come and go** are followed on AppKit's notice, which also comes with each step of
  the brightness: nothing happens unless a frame, scale, refresh or display changed. Down to one
  display, its window stays up.
- **With one display** either command is the window's own full screen.
- **With one window** no code path differs: no second view, `views` at its defaults.
- **Pacing:** the other views' GPU time counts in the frame's, so `FramePacer` holds frames apart
  when all the displays together are over budget.

## Alternatives considered

- **AppKit's full screen on each display** — rejected: a space and an animation per window, and
  nothing at all where "Displays have separate Spaces" is off.
- **A renderer per display** — rejected: twice the steering and memory, and two flocks.
- **One picture scaled to each display** — rejected: soft pixels on every other size.
- **The slowest drives, or the main display** — rejected: a 60 Hz television would halve a 120 Hz
  laptop.

## Consequences

Another display costs its drawing, not the flock's step: at 2560x1440 with 2M particles on an M1
Max, 1.6 ms of GPU in hard music and 1.75 in calm, beside 12.2 and 6.3 for the first. Its memory
is about 33 bytes a pixel with the slow trails drawn, 17 without (measured), and 24 for its layer's
three drawables: 0.48 GB and 0.35 GB more at 5120x2880. The lines' lists are shared between the
displays, so the particle count adds nothing.
Across displays, what lies between two screens of different height is drawn nowhere, and a dense
area's darkening isn't carried over the seam. The menu bar hides only while the app is in front.
Amended 2026-12-23, after the owner's first look: the driving display drew the whole picture for its
part, since its layer had a pixel a point (`VisualizerView.resizeDrawable`), and an aim across so
wide a frame left one display empty (`CameraRig.kept`).
