# 0510. Fields read once a block or a cell

- **Date:** 2026-12-22
- **Status:** accepted

## Context

At 2M particles and 3456 by 2234 on the second Mac, the last pass took 1.9 to 2.0 ms on hard
music, twice what it did when the frame's baseline was recorded, and was the largest rise outside
the steer. It took Dense Light's ring of eight texels (ADR 0285) and the accents' ring of eight
(ADR 0257) for every bright pixel, though both measure an area tens of pixels wide, and it carried
the code that counts one pixel in sixteen for the light ceiling (ADR 0252) in every pixel. The
steer worked out the flow (twice), the orbs' pull and their hue for every particle, though each
is a function of the place alone and there are eight particles a grid cell.

## Decision

**The rings are taken once a block of 4 by 4 pixels, and read smoothly between blocks**
(`LookAround`), where the lines are drawn in tiles.

- The tiles' raster leaves each block's light and accent light, from four of its pixels (all
  sixteen cost it twice as much), none past the frame's edge, where nothing is drawn.
- A block's light is its mean less half the mean distance from it. The old ring's dimmer four of
  eight single pixels fell under the area's mean where the flock is noisy; with this share the
  densest pixels of `denseLightReachesTheTonePass` come down by 7.2 in all, and were 6.8.
- Dense Light's light is taken over four rings, each turned a quarter of a step from the last:
  with two, a hard knot held a faint star (0.039 against `DenseHaloTests`' 0.03).
- Lines drawn by the hardware keep the ring for each pixel.

**The white count is a compute pass of its own** over the counted pixels (`countWhites`), through
the same code as the last pass, so the count reads the light as before.

**The flow, the orbs' pull and their hue are worked out once a grid cell** (`CellForces`), before
the steer, which reads each with one sample. A mingle adds only what it changes for a particle, so
the pull doesn't jump as it starts; the planets' gravity and the swimmers keep their loops.

**Edge Patches and Bound Outline run as one kernel where both run** with no rift, split or cannon
between, to the bit; where one lever is at 0 the other's own kernel runs.

Tried and dropped: four points instead of eight for each pixel (saves less, and is coarser); one
looped copy of the tone for the count (slower); the counted pixels written by the raster (slower).

## Consequences

- GPU mean / p95 ms, both sides in one job, and the mean over two baselines: the plan's recorded
  one, which stands, and its commit 69f676f9 measured again (6.98, 6.69 and 6.06).

  | Row | Before | After | Over recorded | Over re-measured |
  |---|---|---|---|---|
  | sphere | 11.17 / 12.70 | 10.40 / 12.19 | 1.66 | 1.49 |
  | cells | 9.83 / 10.57 | 8.80 / 9.83 | 1.55 | 1.32 |
  | calm | 7.96 / 8.25 | 7.42 / 7.74 | 1.26 | 1.22 |

- **Rule 2 has one exception**: at headroom above 1, Dense Light at 0 is no longer the old picture
  to the bit, as the accents' hold reads the blocks: the owner accepted small differences for a
  cheaper version on 2026-12-22. At its default 1.5% of the sphere's pixels move by over 0.01.
- Two textures a sixteenth of the frame's pixels, 4 bytes each: 4 MB at 3456 by 2234.
- Read from the cells, the flow and the hue are within 0.3% of the particle's own, the pull
  within 5%, most of it by an orb's core (`CellForcesTests`). From one start, places differ by
  2e-6 of the flock's radius (rms) after a step and 3e-4 after 60.
