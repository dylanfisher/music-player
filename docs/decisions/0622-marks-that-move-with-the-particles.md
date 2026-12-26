# 0622. Marks that move with the particles

- **Date:** 2026-12-26
- **Status:** accepted; amends [ADR 0539](0539-the-flash-as-soft-patches.md) and
  [ADR 0588](0588-color-the-particles-hand-on.md), extends
  [ADR 0613](0613-a-strike-without-the-idle-hits.md) and
  [ADR 0620](0620-the-steer-without-what-songs-seldom-have.md)

## Context

After ADR 0620 the pass after the steer took 0.7 to 1.7 ms of a frame in whole songs at 4M on an M1 Max.
Each of its parts was taken out in turn, on the same frames, with a flash, pigments, a growing body and
a drop's act running. Without the flash it took 0.4 to 0.7 ms less, though nothing in the flash cost
that much by itself. Two things did:

- The flash and the older formations' light were the last two functions kept from being inlined. A call
  puts what the kernel holds for a particle out to memory and back, here some twenty values.
- The flash a particle has caught and its pigment were kept by identity, so that a sort left them where
  they were. The sort puts particles beside each other whose identities are far apart, so each step read
  and wrote both buffers all over memory.

## Decision

- **Every pass after the steer is inlined**, the flash and the formations' light too.
- **What a particle keeps beside its motion lies where the particle does** (`ParticleMarks`), and every
  sort moves it by the same places: a whole sort, a slice, the one the splat makes, and the way back to
  the order of the identities. The sort owns the marks, so a new flock starts with none.
- **A strike leaves out the swimmers and the breath's lumps** where there are none, as ADR 0613 does the
  idle hits. It sat just past what the GPU keeps in registers: without any one of its parts it took a
  third less.
- **The steer leaves out the palettes' own colors** (`ownColors`) while the track's scheme gives at
  least 0.999 of the color, 59 to 99% of three songs. The orbs' hues and the melody's gray stay, since
  the scheme hands those back.

| Same frames, 4M, 3456x2234 | before | after |
|---|---|---|
| the pass after the steer | 1.25, 1.30, 1.74, 1.12, 0.73 ms | 0.49, 0.55, 1.19, 0.68, 0.29 |
| a kick's strike on a sixth of the flock | 0.32, 0.33 | 0.21, 0.23 |
| the steer | 1.32, 2.16, 1.57, 1.32, 1.63 | 1.27, 1.97, 1.44, 1.24, 1.55 |

Whole songs, as in ADR 0620, mean / p95 / p99 in ms and the frames over 8.33:

| | before | after |
|---|---|---|
| Beethoven, op. 74 | 8.67 / 11.02 / 11.68, 57% | 7.82 / 9.92 / 10.62, 36% |
| Caspa, Louder | 8.39 / 10.93 / 12.07, 51% | 7.78 / 10.19 / 11.28, 36% |
| Daft Punk, One More Time | 7.00 / 10.53 / 11.54, 22% | 6.33 / 9.76 / 10.62, 13% |

## Tried and dropped

- The growth's field worked out once a grid cell, as ADR 0510 does the flow: under 0.1 ms once the rest
  was inlined.
- Reading the orbs' hue last and working out the piano's notes first, to hold fewer values at once: no
  gain, or slower. The compiler already moves them.
- The two kernels a rift or a cannon splits the pass into (ADR 0534), joined again: the same within 5%.

## Consequences

The marks take one buffer more than before, the sort's spare, 16 MB at 4M. A new thing a particle keeps
from step to step belongs in `ParticleMarks`, not in a buffer by identity. `ParticleSortTests` holds the
marks to their particles through every sort, and `PigmentWiringTests` a sorted flock to an unsorted one.
