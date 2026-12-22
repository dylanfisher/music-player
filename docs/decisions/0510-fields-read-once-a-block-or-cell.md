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

- The tiles' raster leaves each block's light and accent light, from four of its pixels, one in
  each row and column. All sixteen cost the raster twice as much and changed little.
- A block's light is its mean less half the mean distance from it. The old ring's dimmer four of
  eight single pixels fell under the area's mean where the flock is noisy; with this share the
  densest pixels of `denseLightReachesTheTonePass` come down by 7.2 in all, and were 6.8.
- Dense Light's light is taken over four rings, each turned a quarter of a step from the last:
  with two, a hard knot held a faint star (0.039 against `DenseHaloTests`' 0.03).
- Lines drawn by the hardware keep the ring for each pixel.

**The white count is a compute pass of its own** over the counted pixels (`countWhites`), through
the same code as the last pass, so the count reads the light as before.

**The flow, the orbs' pull and their hue are worked out once a grid cell** (`CellForces`), before
the steer, which reads each with one sample. A mingle, which changes the pull by the particle,
and the planets' gravity, which reads its velocity, keep their loops, as do the swimmers.

**Edge Patches and Bound Outline run as one kernel where both run**, no rift or split between: each
loads and stores the whole flock. The result is the two passes', to the bit, and where one lever
is at 0 the other's own kernel runs.

Tried and dropped: four points instead of eight, for each pixel (0.25 to 0.5 ms, less than this
saves, and a coarser measure); one looped copy of the tone for the count (0.05 ms slower); the
counted pixels written to a texture of their own by the raster (the count 0.05 ms faster, the
raster 0.2 slower); the density gradient's two slices read as one 3D sample (within the noise).

## Consequences

- The last pass takes 0.6 ms; the new passes, `whites` and the tiles' `around`, 0.4. The frame's
  mean and 95th percentile fall by 0.4 and 0.55 ms on the sphere, 0.75 and 0.85 in the cells, and
  0.2 and 0.25 on calm music.
- On the sphere, 1.5% of the pixels move by more than 0.01; in the cells 0.8%. The particles
  don't change. With Dense Light at 0 a screen at headroom 1 draws what it did, to the bit; past
  that the accents' hold still reads its ring from the blocks.
- Two textures a sixteenth of the frame's size, 4 bytes a pixel: 4 MB at 3456 by 2234.
- The cells' pass takes 0.05 ms. With the two passes run as one, the frame's mean and 95th
  percentile fall by a further 0.6 and 0.4 ms on the sphere, 0.55 and 0.4 in the cells, and 0.35
  and 0.35 on calm music. The sphere's steer kernel no longer spills.
- Read from the cells, the flow and the hue are within 0.3% of the particle's own, the pull
  within 5%, most of it by an orb's core (`CellForcesTests`). From one start, places differ by
  2e-6 of the flock's radius (rms) after a step and 3e-4 after 60.
