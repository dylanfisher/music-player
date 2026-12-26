# 0606. Half the lines drawn anew a frame, the other half held

- **Date:** 2026-12-26
- **Status:** accepted

## Context

At 2M particles, 3456x2234 and 120 Hz on an M1 Max, drawing hard music's lines took 1.27 ms of a frame of
3.89: 0.60 to work them out and list them, 0.08 to scan the tiles, 0.43 to add them up and 0.16 for
the light around each block. A line moves little in 8 ms, and lies over where it was: its streak is
some two and a half frames long.

## Decision

- **On a display of 90 Hz or more, a frame draws half of the lines anew** (`LineTurns`) into a picture
  of their own, and the last pass adds the other half's, as the frame before drew it. Every line is
  in every frame. A half is every other block of the steer's, and the one that takes its forces
  in the frame is in it, so what a hit moves is drawn at once.
- **A frame draws both halves where it can't use the last one's**: after a cut, a late frame, a
  redraw, a frame of another size, or a sort, which moves particles from one half to the other. A step
  of 1/50 s or more draws the whole flock.
- **The last pass reads the light around a pixel only where it uses it**, for a pixel past a quarter of
  the knee or one a hit lights.
- **In a frame 2,000 pixels tall or more, the light around is worked out every eight pixels**, not
  four. In a smaller one that is half the rings' reach, and it darkened the body round a knot.

By turns in one process at the same clock, 2M particles, 3456x2234, old way to new, in ms:

| | mean | p95 | worst |
|---|---|---|---|
| hard | 3.81 to 3.52 | 4.54 to 4.29 | 5.54 to 4.77 |
| calm | 2.63 to 2.63 | 2.95 to 2.93 | 4.12 to 2.97 |
| zoom | 4.05 to 3.85 | 4.33 to 4.12 | 5.77 to 4.39 |
| helix | 4.08 to 3.84 | 4.73 to 4.53 | 6.87 to 5.98 |

Both ways have the second and third points' savings but the eight pixels', timed after: the light
around went from 0.16 to 0.09. Hard music's frame was 3.89 before all of it and 3.51 after, in runs apart.

Over 120 frames at 1080p the picture's mean light is within 0.2% of the whole drawing's in hard music,
and its peak within 0.1%. In calm music and a zoom it is no further off than a second whole run is. It
changes no more from a frame to the next: 0.065 against 0.072 of its light in blocks of 8 pixels.

## Alternatives considered

- **Half the lines at twice their light, nothing held** — built first, and faster: 3.41 ms in hard music,
  3.72 in a zoom. The picture changed 3.5 times as much from frame to frame, 0.25 against 0.07 in blocks of
  8 pixels, 6 times in calm music, which is the strobing the owner dislikes.
- **Four bytes a pixel for the lines' picture** — tried: 0.06 ms off the last pass, for a coarser light.
- **A sort that keeps each particle in its half** — not built here;
  [ADR 0611](0611-a-big-flock-sorted-in-slices.md) sorts a big flock so, but for its first sort.
- **Blocks neither drawn nor steered left where they are for a frame** — not built: the steer would
  have to catch them up, for some 0.1 ms.

## Consequences

Two pictures of the lines are kept, 62 MB more at 3456x2234. What reads the particles' tiles reads
`LineTiles.held` beside `scene` where `raster.x` is 2. Half of the flock is drawn 8 ms late. The
last pass takes 0.07 to 0.12 ms more for the second picture. At 60 Hz, and under a million
particles, nothing changes.
