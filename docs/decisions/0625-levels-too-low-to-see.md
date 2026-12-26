# 0625. Levels too low to see are taken as 0

- **Date:** 2026-12-26
- **Status:** accepted; adds to the lean kernels of
  [ADR 0505](0505-steer-kernels-without-the-idle-features-code.md)

## Context

The kernels skip an effect, and leave its code out, only where its level is exactly 0. Most levels fade by an
exponential, which never gets there. Over 20 to 150 s of six songs, these were above 0 and under 0.001, as a
share of the frames:

| | share | what ran |
|---|---|---|
| the mingling of the body with what is round it | 70% | a pass over the flock |
| a build's pull | 63% | its pull, in the steer |
| the flock's parts | 42% | a bound for each part |
| the stereo image's hue and light | 32 to 37% | a group of the steer's code, in every kernel |
| the species | 21% | a splat and a field of their own, their pull and tint |

In Beethoven's op. 74 the species ran at 4e-31.

## Decision

**A step takes a level too low to see as 0** (`FlockUniforms.dropFaint`), before its first pass, and a kick's
wave too faint to see leaves its slot (`FlockWaveShaders.uniform`). The limits are in `FaintLevels`: 0.001 of
a weight, 0.003 of a light or of a turn of its hue, 0.01 of a hit's lean, none where there is no hit to lean.
What fades keeps its own state: only the step's copy is changed, so nothing starts or ends at another time.

**The shocks and the comets are bound with those there first**, and the kernels stop at the first empty slot.
Every particle read all six shocks and both comets, and comets are there in under a tenth of the frames.

Songs at 4M, 3456 by 2234, one frame at a time on an M1 Max, 55 to 95 s, the levels dropped and kept in
turn for 97 frames each. Mean / p95 / p99 in ms:

| | kept | dropped |
|---|---|---|
| Caspa, Louder | 5.91 / 7.05 / 8.06 | 5.57 / 6.60 / 7.14 |
| Daft Punk, One More Time | 5.13 / 6.14 / 6.65 | 4.82 / 5.96 / 6.62 |
| Beethoven, op. 74 | 6.21 / 7.11 / 7.49 | 6.18 / 7.07 / 7.54 |

The slots, bound live first, give 0.04 to 0.1 ms more, which the table leaves out: both of its sides have the
old loops.

Over 80 kicks in three passages the flock's jump, the picture's brightening and its light stay within 1.2%.

## Alternatives considered

- **Forces worked out less often for the particles that change little** — rejected: only 11 to 43% of them
  change by under a tenth, in direction and light, from one turn to the next, so it would save 0.2 to 0.6 ms
  at best, and a sudden move would come late.
- **Fades that end at 0 where each is made** — rejected: some thirty fades in as many files, and the next one
  written would miss it.

## Consequences

A new level that switches a group of the steer's code, or a pass, and that fades, belongs in `dropFaint`, or
its code will run long after it shows. A lane that means something else at 0 than "none" doesn't.
