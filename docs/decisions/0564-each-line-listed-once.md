# 0564. Each line listed once, and only lit tiles drawn

- **Date:** 2026-12-24
- **Status:** accepted

## Context

With the forces in parts (ADR 0558), drawing was the largest share of the frame: about 2.2 ms of
5.4 at 2M particles on an M1 Max at 3456x2234. The tiles (ADR 0251) took two passes over the
flock, one to work out each line and count it, one to copy it into its tiles' lists, since a
tile's place in the list hung on every other tile's count. The last pass read every pixel of the
scene, dark or not. The density's splat visited all the particles to add one in eight.

## Decision

- **A line goes straight into its tile's list.** The list is laid out from the last frame's
  counts, each tile with room to spare: a quarter of its own, a quarter of the fullest beside it
  and 64. What finds no room goes to a spill of 32,768 entries that the overfull tiles search.
  If that overflows too, as in a first frame or at a cut, the scan lays this frame's own counts
  out and the same pass runs again, by an indirect dispatch of no threads otherwise. No line is
  lost. An entry is 16 bytes, its ends whole 128ths of a pixel from its tile's corner.
- **A tile with nothing in it is neither cleared, blurred nor toned.** Each has a bit that says
  its scene is already black. The last pass draws a quad a lit tile over a cleared target, where
  the trails, an orb or the glow reach; with the scene drawn by the hardware it is one triangle as
  before.
- **The splat runs over its sample alone**, every eighth particle as they lie sorted, which is
  more even over the cells than every eighth by number.
- **The white count runs 30 times a second**, not at each frame. What reads it eases over seconds.
- **At a fast display's rate every other tile of the slow trails rests each frame**
  (`TrailTurns`), by turns, a checkerboard. A tile's turn fades it by both frames and adds
  segments two frames long; the last pass fades a resting tile's light by its step, so no tile
  is brighter than the next. From 1M particles, and not at 60 Hz.

`PassTablePerfTests`, 120 frames, mean / p95 in ms, one after the other:

| | hard | calm | helix | sphere | zoom |
|---|---|---|---|---|---|
| before | 5.39 / 6.18 | 4.78 / 5.14 | 5.43 / 6.04 | 5.37 / 6.05 | 6.52 / 6.95 |
| after | 4.48 / 5.32 | 3.86 / 4.12 | 4.69 / 5.40 | 4.57 / 5.33 | 6.11 / 6.53 |

## Alternatives considered

- **The list pass alone made cheaper** — rejected before (ADR 0530): most of its cost is a second
  visit to two million lines.
- **Dropping what finds no room** — rejected without building it: light would be
  missing wherever a crowd moves into a tile.
- **Trails at half resolution** — rejected without building it: they are drawn a pixel wide.
- **A pass of its own to zero the resting tiles' counts** — rejected: 0.12 ms, most of it a
  dispatch. The scan does it.

## Consequences

The list and its entries take 48 bytes a particle where the lines and their list took 56, and
close views grow it by half. A frame that lists twice costs a second bin pass, about 0.5 ms;
that is a cut or a jump of the camera. Above a million particles the splat's sample hangs
on the order the sort leaves, which the GPU settles by chance within a cell, as the parts already
did (ADR 0536): the same seed gives the same look, not the same bits. At or below a million it
gives the same bits. `trailRests` in the shaders and `TrailTurns` must agree on whose turn it is.
