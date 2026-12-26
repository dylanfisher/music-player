# 0616. Long turns under a comet or a burst

- **Date:** 2026-12-26
- **Status:** accepted; changes one part of [ADR 0612](0612-forces-at-20-a-second.md)

## Context

A big flock takes its forces a part at a time, 20 times a second, and 30 while a burst, a comet or a
flash runs. At 120 Hz that is four parts in place of six, so half as many particles again in each
frame. The rule for bursts and comets dates from when the strikes that carry a hit between two turns
stopped after 0.08 s. They now go on for 0.14 s (ADR 0612).

A comet runs for about a second. In a stretch of hard music with a lead, on an M1 Max at 3456x2234,
36% of the frames had one, and they were the slowest.

## Decision

A burst or a comet leaves the turns at 1/20 s. A flash still shortens them.

Over four seeds of three events each, 131,072 particles, in the second after the event, over what it
was just before:

| | stepped whole | 30 a second | 20 a second |
|---|---|---|---|
| comet: 95th percentile of speed, peak | 2.003 | 1.928 | 1.951 |
| comet: 99th percentile of speed, peak | 1.971 | 1.993 | 2.047 |
| comet: mean light, peak | 3.757 | 3.958 | 4.052 |
| burst: 95th percentile of speed, peak | 2.721 | 2.628 | 2.654 |
| burst: 99th percentile of speed, peak | 2.413 | 2.443 | 2.471 |
| burst: how far out the flock goes, peak | 1.458 | 1.455 | 1.458 |

In the stretch with comets, mean / p95 / worst in ms, 120 frames:

| | before | after |
|---|---|---|
| 2M | 3.45 / 4.02 / 7.49 | 2.91 / 3.50 / 3.59 |
| 4M | 5.94 / 6.97 / 7.48 | 5.03 / 6.15 / 6.42 |

## Alternatives considered

- **Long turns under a flash too**: not done. Its light is taken at the turns alone, and three seeds
  at each rate differed more by where the flock was than by the rate, so they don't say what the front
  would look like.

## Consequences

Frames with none of these take what they did. A comet's light is 2% brighter at its peak than at 30 a
second, and 8% brighter than in a flock stepped whole.
