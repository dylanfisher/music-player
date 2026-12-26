# 0610. A quarter of the density grid's sample

- **Date:** 2026-12-26
- **Status:** accepted; changes the sample of [ADR 0247](0247-the-visualizer-follows-the-songs-dynamics.md) and
  the steps of [ADR 0252](0252-light-that-holds.md)

## Context

The flock steers by a grid of its density, 64 cells a side, that each step splats a sample of up to a
million particles into. While the GPU was busy the app thinned it to a half, then a quarter
(`FeatureScale`). The perf lane timed a quarter, so its tables have the splat at 0.16 ms. The owner's
frame log says otherwise: of the 484 lines round its long frames that give the thinning, 389 say the full
million, 20 a half and 75 a quarter. The controller steps back once the GPU has room, and it has room most of the time. At the
full sample the splat takes 0.61 ms at 2M particles and 0.65 at 4M (M1 Max, hard music, 3456x2234).

## Decision

- **The sample is at most 250,000 particles** (`FlockRenderer.largestSplat`). The frame takes 0.47 ms less at
  2M, 3.98 to 3.51, p95 4.85 to 4.28; and 0.53 less at 4M, 6.30 to 5.77, p95 7.67 to 7.20.
- **`FeatureScale` has one step left**, half the sample. A flock of 500,000 or fewer had a sample as thin
  before.
- **The perf lane draws at the app's own thinning**, so its tables show what the owner sees.

The same music at 2M and 1080p, 120 frames, a million against 250,000, and a second run of a million:

| | hard | galaxy | calm |
|---|---|---|---|
| mean light | 0.1102 / 0.1111 / 0.1101 | 0.1050 / 0.1052 / 0.1052 | 0.188 / 0.193 / 0.188 |
| peak light | 0.1408 / 0.1412 / 0.1411 | 0.1410 / 0.1407 / 0.1414 | 0.196 / 0.203 / 0.198 |
| contrast of 4-pixel blocks | 2.878 / 2.868 / 2.873 | 2.863 / 2.858 / 2.857 | 2.07 / 2.07 / 2.11 |
| change a frame, 8-pixel blocks | 0.066 / 0.066 / 0.065 | 0.093 / 0.092 / 0.095 | 0.022 / 0.022 / 0.021 |
| share of the sphere occupied | 0.161 / 0.169 / 0.162 | 0.151 / 0.160 / 0.151 | 0.349 / 0.373 / 0.352 |

Calm music's light is a little higher, within what whole runs of it differed by that night (0.178 to
0.193). The flocks past the edge (ADR 0603) are as many and hold as much: they form in a grid of
their own.

## Alternatives considered

- **`FeatureScale` deleted** — not done here: on an old Mac half the sample may still count.
- **An eighth, or a sample that changes each step** — not tried: under 0.1 ms is left in it.

## Consequences

The occupied share reads up to 0.02 higher, which the camera and the panel take as it is. Snapshots
kept at the million render from 250,000. Tables of the perf lane from before stay comparable, since
the lane was at a quarter already.
